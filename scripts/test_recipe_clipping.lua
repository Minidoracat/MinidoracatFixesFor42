-- MDFX_RecipeClipping 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_recipe_clipping.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/TimedActions/ISReadABook.lua（PZ_HOME 可改安裝目錄）、MDFX_LiteratureCooldown 與產生的名稱表；
-- Java 端照形狀模擬：剪報存伺服器語言的名稱（ItemCodeOnCreate.java:352-358）、已知配方是真清單、learnRecipe 已經會了就回 false
-- （IsoGameCharacter.java:11767-11784）、玩家端拿代號或自己語言的名稱判斷會不會做（:11734-11742）、同步只加不刪（SyncPlayerFieldsPacket.java）。
-- 真的語言檔、封包與存檔由 E2E recipe-clipping 驗。
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint
local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = {
    vanilla = readFile(PZ_HOME .. "/media/lua/shared/TimedActions/ISReadABook.lua"),
    guard = readFile(S.GUARD),
    cooldown = readFile(S.SERVER_FIXES .. "MDFX_LiteratureCooldown.lua"),
    fix = readFile(S.SERVER_FIXES .. "MDFX_RecipeClipping.lua"),
    names = readFile(S.SERVER_FIXES .. "MDFX_RecipeClippingNames.lua"),
}

local EN = { MakeSushi = "Prepare Sushi", MakePizza = "Prepare Pizza", MakeCakeBatter = "Make Cake Batter", MakePieDough = "Prepare Pie Dough" }
local FR = { MakeSushi = "Pr\195\169parer des sushis" }

local W -- 這一輪的假世界

local function list(t)
    return {
        items = t,
        size = function(self) return #self.items end,
        get = function(self, i) return assert(self.items[i + 1], "index out of range") end,
        isEmpty = function(self) return #self.items == 0 end,
        contains = function(self, v)
            for _, x in ipairs(self.items) do if x == v then return true end end
            return false
        end,
        add = function(self, v) self.items[#self.items + 1] = v end,
    }
end

local function count(l, v)
    local n = 0
    for _, x in ipairs(l.items) do if x == v then n = n + 1 end end
    return n
end

local function newItem(type, recipes)
    local it = {}
    function it:hasModData() return false end
    function it:getModData() return {} end
    function it:getFullType() return type end
    function it:getType() return "Clipping" end
    function it:getID() return 7 end
    function it:getSkillTrained() return "" end
    function it:getLearnedRecipes() return recipes and list(recipes) or nil end
    function it:getNumberOfPages() return -1 end
    function it:getAlreadyReadPages() return 0 end
    function it:setAlreadyReadPages() end
    function it:setJobDelta() end
    function it:hasTag() return false end
    return it
end
local function clipping(name) return newItem("Base.RecipeClipping", { name }) end

-- known＝伺服器存的已知配方；client＝玩家端手上的（登入時整份帶下去，之後只靠同步）；books＝讀過的書刊（給了 known 就當讀過剪報）
local function newPlayer(id, known, books)
    local p = { _class = "IsoPlayer", known = list(known or {}), client = list({}), books = list(books or { known and "Base.RecipeClipping" }) }
    for _, r in ipairs(p.known.items) do p.client:add(r) end
    function p:getKnownRecipes() return self.known end
    function p:learnRecipe(r)
        if self.known:contains(r) then return false end
        self.known:add(r)
        return true
    end
    function p:ReadLiterature(item)
        local recipes = item:getLearnedRecipes()
        for i = 0, (recipes and recipes:size() or 0) - 1 do self:learnRecipe(recipes:get(i)) end
    end
    function p:canMake(code, lang) return self.client:contains(code) or self.client:contains(lang[code] or code) end
    function p:isLiteratureRead() return false end
    function p:getAlreadyReadBook() return self.books end
    function p:hasTrait() return false end
    function p:getOnlineID() return id end
    p.heardAt = 1 -- 伺服器最後收到位置的時間；0＝玩家端還沒進世界（IsoPlayer.java:314、PlayerPacket.java:197）
    function p:getLastRemoteUpdate() return self.heardAt end
    return p
end

local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint((cond and "  PASS  " or "  FAIL  ") .. label .. ((not cond and detail ~= nil) and ("  — " .. tostring(detail)) or ""))
        end
    end

    local function reset(asServer, lang)
        S.reset({ server = asServer })
        MDFX_Guard, MDFX_RecipeClipping, MDFX_RecipeClippingNames = nil, nil, nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { lang = lang or EN, synced = {}, now = 1000, online = {}, polls = 0, ticks = {} }
        require = function() end
        CharacterTrait, ItemTag, SkillBook = {}, {}, {}
        Translator = { getRecipeName = function(code) return W.lang[code] or code end }
        GameTime = { getServerTimeMills = function() return W.now end }
        getOnlinePlayers = function() W.polls = W.polls + 1 return list(W.online) end
        Events.OnTick = { Add = function(fn) W.ticks[#W.ticks + 1] = fn end }
        sendServerCommand = function() end
        syncItemFields = function() end
        sendSyncPlayerFields = function(p, mask)
            W.synced[#W.synced + 1] = { player = p, mask = mask }
            if mask % 2 == 1 then
                for _, r in ipairs(p.known.items) do if not p.client:contains(r) then p.client:add(r) end end
            end
        end
        ISBaseTimedAction = { perform = function() end }
        function ISBaseTimedAction:derive(type)
            local cls = { Type = type }
            cls.__index = cls
            return cls
        end
        ISReadABook = nil
        assert(load(srcs.vanilla, "=ISReadABook.lua"))()
    end
    local function loadFix()
        assert(load(srcs.cooldown, "=MDFX_LiteratureCooldown.lua"))()
        assert(load(srcs.fix, "=MDFX_RecipeClipping.lua"))()
        assert(load(srcs.names, "=MDFX_RecipeClippingNames.lua"))()
        S.fireBoot()
    end
    local function read(p, item, fields)
        local a = setmetatable({ character = p, item = item }, ISReadABook)
        for k, v in pairs(fields or {}) do a[k] = v end
        local ok, ret = pcall(ISReadABook.complete, a)
        if not (ok and ret == true) then check("complete 正常跑完、回 true", false, ret) end
    end
    local function syncs(mask) -- 送過幾次這個欄位組合：7＝原版讀完那次，1＝本修復送的
        local n = 0
        for _, s in ipairs(W.synced) do if s.mask == mask then n = n + 1 end end
        return n
    end
    local function tick(ms)
        W.now = W.now + ms
        for _, fn in ipairs(W.ticks) do fn() end
    end
    local function mine() return S.printCount("[MinidoracatFixes]") end

    -- 0 對照組 ─────────────────────────────────────────────────────
    reset(true)
    local p = newPlayer(1)
    read(p, clipping("Prepare Sushi"))
    check("0 原版：英文伺服器的剪報，英文玩家會做、法文玩家不會", p:canMake("MakeSushi", EN) and not p:canMake("MakeSushi", FR))

    -- 1 不是伺服器 ─────────────────────────────────────────────────
    reset(false)
    loadFix()
    p = newPlayer(1)
    read(p, clipping("Prepare Sushi"))
    check("1 單人、玩家端：不補代號、不掛 OnTick、不印", not p.known:contains("MakeSushi") and #W.ticks == 0 and #S.prints == 0)

    -- 2 讀完當場會 ─────────────────────────────────────────────────
    reset(true)
    loadFix()
    p = newPlayer(1)
    read(p, clipping("Prepare Sushi"))
    check("2 法文玩家讀完就會做：原版同步一次、本修復再送一次", p:canMake("MakeSushi", FR) and #W.synced == 2 and syncs(7) == 1 and syncs(1) == 1
        and W.synced[2].player == p, #W.synced)
    check("2 原版學到的名稱照留、代號只加一次", count(p.known, "Prepare Sushi") == 1 and count(p.known, "MakeSushi") == 1 and p.known:size() == 2)
    check("2 其他配方不受影響", not p:canMake("MakePizza", FR))
    read(p, clipping("Prepare Sushi"))
    check("2 重讀：不重複加、只有原版的同步", p.known:size() == 2 and syncs(7) == 2 and syncs(1) == 1, p.known:size())
    read(p, clipping("Prepare Pizza"))
    check("2 別張剪報照補", p.known:size() == 4 and count(p.known, "MakePizza") == 1, p.known:size())
    check("2 診斷一行、帶代號、不寫原版 <檔名>.lua:<行號>", mine() == 1 and S.printed("taught MakeSushi") and S.printed("See docs/fixes.md MDFX_RecipeClipping")
        and not S.printed(".lua:"), table.concat(S.prints, " | "))
    reset(true, FR)
    loadFix()
    p = newPlayer(1)
    read(p, clipping(FR.MakeSushi))
    check("2 法文伺服器的剪報，英文玩家也會做", p:canMake("MakeSushi", EN))

    -- 3 名稱表：每個名稱只教唯一對得上的那個配方 ─────────────────────
    local owners, wrong, shared, total = {}, {}, 0, 0
    for code, names in pairs(MDFX_RecipeClippingNames) do
        for _, name in ipairs(names) do
            owners[name] = owners[name] or {}
            owners[name][code] = true
        end
    end
    for name, codes in pairs(owners) do
        total = total + 1
        local expected, n = nil, 0
        for code in pairs(codes) do expected, n = code, n + 1 end
        if n > 1 then shared = shared + 1 expected = nil end
        p = newPlayer(1)
        read(p, clipping(name))
        if p.known.items[2] ~= expected or p.known:size() > 2 then wrong[#wrong + 1] = name end
    end
    check("3 名稱表逐個名稱：" .. total .. " 個裡 " .. shared .. " 個同名不補、其餘補對", total > 400 and shared > 0 and #wrong == 0, table.concat(wrong, " | "))

    -- 4 同名 ───────────────────────────────────────────────────────
    reset(true, { MakeCakeBatter = "Kuchenteig zubereiten", MakePieDough = "Kuchenteig zubereiten" })
    loadFix()
    p = newPlayer(1)
    read(p, clipping("Kuchenteig zubereiten"))
    check("4 德文兩個配方同名：不補、照原版只留名稱、印一行", p.known:size() == 1 and mine() == 1 and S.printed("share the name"), p.known:size())
    reset(true, { MakeCakeBatter = "Preparar masa para tarta" })
    loadFix()
    p = newPlayer(1)
    read(p, clipping("Preparar masa para tarta"))
    check("4 伺服器語言只有一個、別種語言另有一個：也不補", p.known:size() == 1)
    reset(true, { MakeSushi = "House Special" })
    loadFix()
    p = newPlayer(1)
    read(p, clipping("House Special"))
    check("4 翻譯 MOD 改過的名稱：從伺服器目前的語言認得", p.known:contains("MakeSushi"))
    reset(true, { MakePizza = "Prepare Sushi" })
    loadFix()
    p = newPlayer(1)
    read(p, clipping("Prepare Sushi"))
    check("4 翻譯 MOD 讓兩個配方撞名：不補", p.known:size() == 1)

    -- 5 不該動的 ───────────────────────────────────────────────────
    reset(true)
    loadFix()
    p = newPlayer(1)
    read(p, newItem("Base.SmithingMag1", { "Prepare Sushi" }))
    check("5 不是剪報：照原版", p.known:size() == 1 and mine() == 0)
    p = newPlayer(1)
    read(p, clipping("Prepare Sushi"), { forceStopped = true })
    check("5 中途停下：原版不教、也不補", p.known:size() == 0)
    p = newPlayer(1)
    read(p, clipping("Prepare Sushi"), { isLiteratureRead = true })
    check("5 其他 MOD 說讀過了：原版不教、也不補", p.known:size() == 0)
    read(p, newItem("Base.RecipeClipping", nil))
    check("5 沒有配方的剪報：不炸、不印", p.known:size() == 0 and mine() == 0, table.concat(S.prints, " | "))
    read(p, clipping("Some Mod Recipe"))
    check("5 不認得的名稱：照原版、印一行", p.known:size() == 1 and mine() == 1 and S.printed("not in the vanilla name list"))
    reset(true)
    loadFix()
    p = newPlayer(1)
    read(p, clipping("MakeSushi"))
    check("5 剪報存的已經是代號：原版就教了，不重複加、不多送、不印", p.known:size() == 1 and p.known:contains("MakeSushi") and syncs(1) == 0 and mine() == 0)
    for _, answer in ipairs({ false, "other", 0, "拋錯" }) do -- 引擎只認布林 true 是讀完
        reset(true)
        ISReadABook.complete = function() -- 比本修復早包的其他 MOD
            if answer == "拋錯" then error("boom inner") end
            return answer
        end
        loadFix()
        p = newPlayer(1)
        local ok, ret = pcall(ISReadABook.complete, setmetatable({ character = p, item = clipping("Prepare Sushi") }, ISReadABook))
        check("5 其他 MOD 沒讓這次閱讀完成（" .. tostring(answer) .. "）：不教，結果原樣傳出去", p.known:size() == 0 and #W.synced == 0
            and (ok and ret == answer or not ok and tostring(ret):find("boom inner", 1, true) ~= nil), tostring(ret))
    end

    -- 6 登入後補一次 ───────────────────────────────────────────────
    reset(true)
    loadFix()
    check("6 OnTick 只掛一個", #W.ticks == 1, #W.ticks)
    local old = { "R1", "Prepare Sushi", "Prepare Pizza", "Kuchenteig zubereiten" }
    p = newPlayer(3, old)
    p.heardAt = 0
    W.online = { p }
    for _ = 1, 3 do tick(5000) end
    check("6 玩家端還沒進世界：先不補、不送", p.known:size() == 4 and #W.synced == 0)
    p.heardAt = 123
    tick(100)
    check("6 間隔內不看名單", W.polls == 3 and #W.synced == 0, W.polls)
    tick(5000)
    check("6 收到他的位置之後：補上兩個、同名的不補，送給本人一次", p.known:size() == 6 and p:canMake("MakeSushi", FR) and p:canMake("MakePizza", FR)
        and not p:canMake("MakePieDough", FR) and #W.synced == 1 and W.synced[1].mask == 1, p.known:size())
    check("6 診斷一行、帶數量", mine() == 1 and S.printed("added 2 recipe"), table.concat(S.prints, " | "))
    p.known:add("Make Cake Batter") -- 只看一次：之後才出現的名稱不補
    for _ = 1, 5 do tick(5000) end
    check("6 之後不再動", p.known:size() == 7 and #W.synced == 1, p.known:size())
    table.remove(p.known.items)
    W.online = {}
    tick(5000)
    local again = newPlayer(3, p.known.items)
    W.online = { again }
    for _ = 1, 4 do tick(5000) end
    check("6 再登入：一筆都沒多、不送同步", again.known:size() == 6 and #W.synced == 1, again.known:size())
    local next_ = newPlayer(3, { "Prepare Sushi" })
    W.online = { next_, newPlayer(4, { "R1" }) }
    for _ = 1, 3 do tick(5000) end
    check("6 同一個編號換成別的角色：重新看一次", next_.known:contains("MakeSushi") and #W.synced == 2, #W.synced)
    local never = newPlayer(5, { "Prepare Sushi" }, { "Base.CookingMag1" })
    W.online = { never }
    for _ = 1, 3 do tick(5000) end
    check("6 沒讀過剪報的角色：不看", never.known:size() == 1 and #W.synced == 2)
    local driver = newPlayer(6, { "Prepare Sushi" })
    driver.heardAt = 0
    W.online = { driver }
    for _ = 1, 11 do tick(5000) end
    check("6 坐在車上登入的（不送位置）：一分鐘內先等", driver.known:size() == 1 and #W.synced == 2, #W.synced)
    for _ = 1, 3 do tick(5000) end
    check("6 坐在車上登入的：滿一分鐘照補、只補一次", driver:canMake("MakeSushi", FR) and #W.synced == 3, #W.synced)
    assert(load(srcs.fix, "=MDFX_RecipeClipping.lua"))()
    S.fireBoot()
    check("6 重載檔案：不多掛 OnTick", #W.ticks == 1, #W.ticks)
    reset(true)
    loadFix()
    W.now = -9000000 -- System.nanoTime 的起點不定，可能是負的
    p = newPlayer(1, { "Prepare Sushi" })
    W.online = { p }
    tick(5000)
    tick(4000)
    check("6 時鐘是負的：間隔照算", W.polls == 1, W.polls)
    tick(1000)
    check("6 時鐘是負的：照補", p.known:contains("MakeSushi") and W.polls == 2, W.polls)

    -- 7 出錯 ───────────────────────────────────────────────────────
    reset(true)
    loadFix()
    Translator.getRecipeName = function() error("boom name") end
    p = newPlayer(1)
    read(p, clipping("Prepare Sushi"))
    read(p, clipping("Prepare Sushi"))
    check("7 查名稱出錯：照原版學名稱、印一次、帶原因", p.known:size() == 1 and mine() == 1 and S.printed("boom name"), table.concat(S.prints, " | "))
    reset(true)
    loadFix()
    local bad = newPlayer(1, {})
    bad.getKnownRecipes = function() error("boom known") end
    p = newPlayer(2, { "Prepare Sushi" })
    W.online = { bad, p }
    local ok = pcall(function() for _ = 1, 3 do tick(5000) end end)
    check("7 一個角色出錯：不影響下一個、印一次", ok and p.known:contains("MakeSushi") and S.printCount("boom known") == 1, table.concat(S.prints, " | "))
    getOnlinePlayers = function() error("boom online") end
    ok = pcall(function() for _ = 1, 3 do tick(5000) end end)
    check("7 取線上名單出錯：不外洩、印一次", ok and S.printCount("boom online") == 1, table.concat(S.prints, " | "))
    for _, name in ipairs({ "GameTime", "Translator", "getOnlinePlayers", "sendSyncPlayerFields", "getServerTimeMills", "getRecipeName" }) do
        reset(true)
        local keep = _G[name]
        if name == "getServerTimeMills" then GameTime = {} elseif name == "getRecipeName" then Translator = {} else _G[name] = nil end
        loadFix()
        check("7 引擎少了 " .. name .. "：印一行 NOT installed、不掛 OnTick、不教", S.printCount("NOT installed") == 1 and #W.ticks == 0 and MDFX_RecipeClipping == nil,
            table.concat(S.prints, " | "))
        _G[name] = keep
    end
    reset(true)
    assert(load(srcs.cooldown, "=MDFX_LiteratureCooldown.lua"))()
    p = newPlayer(1)
    read(p, clipping("Prepare Sushi"))
    check("7 這支沒載入時，重讀冷卻那支照原版", p.known:size() == 1 and #S.prints == 0)

    return checks, failures
end

local MUTANTS = {
    { name = "complete 不呼叫 learn", file = "cooldown", from = "if done == true and MDFX_RecipeClipping then MDFX_RecipeClipping.learn(self) end", to = "" },
    { name = "不看 learn 有沒有載入", file = "cooldown", from = "if done == true and MDFX_RecipeClipping then", to = "if done == true then" },
    { name = "原函式沒成功也教", file = "cooldown", from = "if done == true and MDFX_RecipeClipping then", to = "if MDFX_RecipeClipping then" },
    { name = "不是布林的真值也教", file = "cooldown", from = "if done == true and", to = "if done and" },
    { name = "原函式之前就教", file = "cooldown", from = "local done = originals.complete(self)", to = "if MDFX_RecipeClipping then MDFX_RecipeClipping.learn(self) end local done = originals.complete(self)" },
    { name = "讀完不送同步", file = "fix", from = "if added then sendSyncPlayerFields(action.character, 1) end", to = "" },
    { name = "讀完沒新學也送", file = "fix", from = "if added then sendSyncPlayerFields(action.character, 1) end", to = "sendSyncPlayerFields(action.character, 1)" },
    { name = "沒讀過剪報也補", file = "fix", from = "if not player:getAlreadyReadBook():contains(CLIPPING) then return end", to = "" },
    { name = "不驗引擎形狀", file = "fix", from = "if not (GameTime and GameTime.getServerTimeMills and Translator and Translator.getRecipeName and getOnlinePlayers and sendSyncPlayerFields) then", to = "if false then" },
    { name = "不驗伺服器時鐘", file = "fix", from = " and GameTime.getServerTimeMills and", to = " and" },
    { name = "不驗查配方名稱", file = "fix", from = " and Translator.getRecipeName and", to = " and" },
    { name = "OnTick 不包 pcall", file = "fix", from = 'guarded("look at who is online", poll, nil)', to = "poll()" },
    { name = "時鐘和 0 比", file = "fix", from = "if lastAt and now - lastAt < CHECK_MS then", to = "if now - (lastAt or 0) < CHECK_MS then" },
    { name = "重載檔案重複掛", file = "fix", from = "if MDFX_RecipeClipping then return end\n\nlocal CLIPPING", to = "MDFX_RecipeClipping = nil\nlocal CLIPPING" },
    { name = "同名取第一個", file = "fix", from = "map[text] = false", to = "" },
    { name = "同名取最後一個", file = "fix", from = "map[text] = false", to = "map[text] = code" },
    { name = "不加目前語言的名稱", file = "fix", from = "add(Translator.getRecipeName(code), code)", to = "" },
    { name = "不加代號本身", file = "fix", from = "            add(code, code)\n", to = "" },
    { name = "不加各語言的名稱", file = "fix", from = "for i = 1, #names do add(names[i], code) end", to = "" },
    { name = "不看物品類型", file = "fix", from = " or action.item:getFullType() ~= CLIPPING", to = "" },
    { name = "中途停下也教", file = "fix", from = "action.forceStopped or ", to = "" },
    { name = "讀過也教", file = "fix", from = "action.isLiteratureRead or ", to = "" },
    { name = "不看有沒有配方清單", file = "fix", from = "if not names then return end", to = "" },
    { name = "讀剪報不包 pcall", file = "fix", from = "local ok, err = pcall(fn, arg)", to = "local ok, err = true, fn(arg)" },
    { name = "讀剪報不補代號", file = "fix", from = "elseif action.character:learnRecipe(code) then", to = "elseif false then" },
    { name = "名單不節流", file = "fix", from = "if lastAt and now - lastAt < CHECK_MS then return end", to = "" },
    { name = "不等玩家端進世界", file = "fix", from = " and (player:getLastRemoteUpdate() > 0 or st.times >= LAST_CHECK) then", to = " then" },
    { name = "收到位置也等滿一分鐘", file = "fix", from = "player:getLastRemoteUpdate() > 0 or ", to = "" },
    { name = "坐車登入的不補", file = "fix", from = " or st.times >= LAST_CHECK) then", to = ") then" },
    { name = "每次都檢查", file = "fix", from = "if not st.done and (", to = "if (" },
    { name = "不認換了角色物件", file = "fix", from = "if not st or st.player ~= player then", to = "if not st then" },
    { name = "不記住看過誰", file = "fix", from = "    seen = current\n", to = "" },
    { name = "沒補到也送同步", file = "fix", from = "if added == 0 then return end", to = "" },
    { name = "補了不送同步", file = "fix", from = "sendSyncPlayerFields(player, 1) -- PF_Recipes", to = "" },
    { name = "同步送錯欄位", file = "fix", from = "sendSyncPlayerFields(player, 1) -- PF_Recipes", to = "sendSyncPlayerFields(player, 2)" },
    { name = "補登入的不補", file = "fix", from = "if player:learnRecipe(codes[i]) then added = added + 1 end", to = "" },
    { name = "重複掛 OnTick", file = "fix", from = "    if MDFX_RecipeClipping then return end\n", to = "" },
    { name = "MDFX_Guard 拆掉 isServer() 閘門", file = "guard", from = 'if type(isServer) == "function" and isServer() then', to = "if true then" },
    { name = "MDFX_Guard 拆掉診斷節流", file = "guard", from = "if warned[key] then", to = "if false then" },
}

local function mutate(m)
    local srcs = {}
    for k, v in pairs(SOURCES) do srcs[k] = v end
    local src = srcs[m.file]
    local s, e = src:find(m.from, 1, true)
    if not s then return nil, "pattern not found: " .. m.from end
    if src:find(m.from, e + 1, true) then return nil, "pattern not unique: " .. m.from end
    srcs[m.file] = src:sub(1, s - 1) .. m.to .. src:sub(e + 1)
    if not load(srcs[m.file]) then return nil, "mutant does not compile" end
    return srcs
end

if arg and arg[1] == "--mutants" then
    local _, base = runSuite(SOURCES, true)
    print = realPrint
    if base > 0 then realPrint("baseline has " .. base .. " failed checks") os.exit(1) end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if not srcs then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if ok and failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m.name, checks))
            else
                realPrint(string.format("  KILLED    %s（%s）", m.name, ok and (failures .. "/" .. checks .. " 項轉紅") or ("拋錯 " .. tostring(checks))))
            end
        end
    end
    realPrint("")
    realPrint(string.format("%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCES, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
