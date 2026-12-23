-- MDFX_LiteratureCooldown 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_literature_cooldown.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/TimedActions/ISReadABook.lua（PZ_HOME 可改安裝目錄），給不給效果、學配方、寫紀錄全部由原版 complete 做；
-- Java 端照形狀模擬：閱讀紀錄（IsoGameCharacter.java:15115-15133：書名 → 讀的那天，現在 < 那天＋冷卻天數才算讀過）與
-- ReadLiterature（:4905-4921：情緒效果、學配方、讀完就消耗）。
-- 驗證：
--   * 對照組（不載補丁）：伺服器只跑 complete，冷卻內重讀照樣全額；單人先跑 perform 再跑 complete，重讀 0
--   * isServer() 為假時完全不安裝
--   * 第一次讀照給、不印診斷；冷卻內重讀 3 次都是 0、不送效果指令、診斷一行；冷卻最後一天擋、滿天數恢復全額並重新計算
--   * 配方雜誌：第一次學到、重讀不多學也不少學；learnedRecipe 照原版每次處理；閱讀紀錄由原版照寫
--   * 沒有 modData、沒有書名、讀完就消耗的物品照原版；技能書（含其他 MOD 給了書名的）加成照原版
--   * 別的書名、別的角色不受影響
--   * isLiteratureRead 已是 true／false 不覆蓋；forceStopped 照原版提早結束
--   * 查紀錄拋錯：印一次、帶原因、照原版給效果；原函式的錯原樣外洩、回傳值原樣透傳
--   * 重複載入不疊 wrapper；後載 MOD 整支替換或在外面再包一層後，OnGameBoot 復查照樣有效；形狀不符印 NOT installed；除 marker 外不動既有成員
-- --mutants：逐一抽掉每道防線（含 MDFX_Guard 骨架），確認至少一項檢查轉紅。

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
    fix = readFile(S.SERVER_FIXES .. "MDFX_LiteratureCooldown.lua"),
    guard = readFile(S.GUARD),
}

local W -- 這一輪的假世界：日數、冷卻天數、送出的效果指令、加成次數

local function list(t)
    return {
        items = t,
        isEmpty = function(self) return #self.items == 0 end,
        contains = function(self, v)
            for i = 1, #self.items do if self.items[i] == v then return true end end
            return false
        end,
        add = function(self, v) self.items[#self.items + 1] = v end,
    }
end

-- 書刊：o.title＝書名、o.mood＝無聊的變化、o.recipes＝教的配方、o.skill＝技能書、o.md＝modData 其他欄位
local function newItem(o)
    local md = o.md or (o.title and {})
    if md then md.literatureTitle = o.title end
    local it = { o = o, uses = 0, pages = 0, created = 0 }
    function it:hasModData() return md ~= nil and next(md) ~= nil end
    function it:getModData() -- 同原版（InventoryItem.java:451-457）：沒有就當場建一張
        if not md then md = {} self.created = self.created + 1 end
        return md
    end
    function it:getFullType() return o.type or "Base.Book" end
    function it:getType() return "Book" end
    function it:getID() return 7 end
    function it:getSkillTrained() return o.skill or "" end
    function it:getLvlSkillTrained() return 1 end
    function it:getMaxLevelTrained() return 2 end
    function it:getLearnedRecipes() return o.recipes and list(o.recipes) or nil end
    function it:getNumberOfPages() return o.skill and 220 or -1 end
    function it:getAlreadyReadPages() return self.pages end
    function it:setAlreadyReadPages(n) self.pages = n end
    function it:setJobDelta() end
    function it:hasTag() return false end
    function it:getContainer() return { setDrawDirty = function() end } end
    return it
end

local function newPlayer()
    local p = { _class = "IsoPlayer", mood = 0, read = {}, known = {}, books = list({}), mult = 0, asked = 0 }
    local function recent(self, name)
        local day = name and self.read[name]
        return day ~= nil and W.day < day + W.cooldown
    end
    function p:isLiteratureRead(name)
        assert(name == nil or type(name) == "string", "expected a string") -- Java 參數是 String：nil 傳得進去，false 會拋
        self.asked = self.asked + 1
        return recent(self, name)
    end
    function p:addReadLiterature(name)
        if not recent(self, name) then self.read[name] = W.day end
    end
    function p:learnRecipe(r) self.known[r] = (self.known[r] or 0) + 1 end
    function p:ReadLiterature(item)
        self.mood = self.mood + (item.o.mood or 0)
        for _, r in ipairs(item.o.recipes or {}) do
            if not self.known[r] then self:learnRecipe(r) end
        end
        if item.o.consumed then item.uses = item.uses + 1 end
    end
    function p:getAlreadyReadBook() return self.books end
    function p:getXp() return { getMultiplier = function() return self.mult end } end
    function p:hasTrait() return false end
    function p:getOnlineID() return 3 end
    function p:setReading() end
    function p:playSound() end
    return p
end

local function knownCount(p)
    local n = 0
    for _ in pairs(p.known) do n = n + 1 end
    return n
end

-- ── 測試套件（--mutants 以突變後的原始碼重跑同一套）──────────────────
local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if cond then
            if not quiet then realPrint("  PASS  " .. label) end
        else
            failures = failures + 1
            if not quiet then realPrint("  FAIL  " .. label .. (detail and ("  — " .. tostring(detail)) or "")) end
        end
    end
    local function section(title)
        if not quiet then realPrint(title) end
    end

    local vanillaComplete
    local function resetEnv(asServer)
        S.reset({ server = asServer })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { day = 10, cooldown = 90, sent = 0, addXp = 0, synced = 0 }
        require = function() end
        CharacterTrait = {}
        ItemTag = {}
        SkillBook = { Carpentry = { perk = "Woodwork" } }
        sendServerCommand = function(_, module, command)
            if module == "literature" and command == "readLiterature" then W.sent = W.sent + 1 end
        end
        addXpMultiplier = function(p, _, m) p.mult = m W.addXp = W.addXp + 1 end
        sendSyncPlayerFields = function() W.synced = W.synced + 1 end
        syncItemFields = function() end
        ISBaseTimedAction = { perform = function() end }
        function ISBaseTimedAction:derive(type)
            local cls = { Type = type }
            cls.__index = cls
            return cls
        end
        ISReadABook = nil
        assert(load(srcs.vanilla, "=ISReadABook.lua"))()
        vanillaComplete = ISReadABook.complete
        ISReadABook.someOtherMember = "keep"
    end
    local function loadFix()
        assert(load(srcs.fix, "=MDFX_LiteratureCooldown.lua"))()
    end
    local function diag() return S.printCount("was read again within the sandbox cooldown") end
    -- 讀完一次。多人伺服器每次都是新的動作、只跑 complete；o.single＝單人：先 perform 再 complete。回情緒變化、動作、pcall 結果。
    -- complete 沒有正常跑完（拋錯或不是回 true）直接算失敗，免得「效果 0」其實是沒跑完；o.raw＝這次本來就不該回 true
    local function read(p, item, o)
        o = o or {}
        local a = setmetatable({ character = p, item = item, maxMultiplier = 3, isLiteratureRead = o.flag, forceStopped = o.forceStopped }, ISReadABook)
        local before = p.mood
        if o.single then ISReadABook.perform(a) end
        local ok, ret = pcall(ISReadABook.complete, a)
        if not o.raw and not (ok and ret == true) then check("complete 正常跑完、回 true", false, ret) end
        return p.mood - before, a, ok, ret
    end
    local function book(title) return newItem({ title = title or "Book_A", mood = -50 }) end

    -- 0 ───────────────────────────────────────────────────────────
    section("[0] 對照組：原版")
    resetEnv(true)
    local p, it = newPlayer(), book()
    check("0 多人伺服器：第一次與冷卻內重讀都全額、各送一次效果指令",
        read(p, it) == -50 and read(p, it) == -50 and W.sent == 2 and p:isLiteratureRead("Book_A"), p.mood)
    resetEnv(false)
    p, it = newPlayer(), book()
    check("0 單人：第一次全額、重讀 0", read(p, it, { single = true }) == -50 and read(p, it, { single = true }) == 0)

    -- 1 ───────────────────────────────────────────────────────────
    section("[1] isServer() 為假時零介入")
    resetEnv(false)
    loadFix()
    S.fireBoot()
    check("1 不包裝 complete、不留 marker", ISReadABook.complete == vanillaComplete and ISReadABook.MDFX_literatureCooldown == nil)
    check("1 不印訊息", #S.prints == 0, table.concat(S.prints, " | "))

    -- 2 ───────────────────────────────────────────────────────────
    section("[2] 有書名的書刊")
    resetEnv(true)
    loadFix()
    p, it = newPlayer(), book()
    local mood, a, ok, ret = read(p, it)
    check("2 第一次：全額、送一次效果指令、記下書名", mood == -50 and W.sent == 1 and p.read.Book_A == 10)
    check("2 第一次：動作上不留值、回傳 true、不印診斷", a.isLiteratureRead == nil and ok and ret == true and #S.prints == 0)
    local total = 0
    for _ = 1, 3 do total = total + math.abs((read(p, it))) end
    check("2 冷卻內重讀 3 次：0、不送效果指令", total == 0 and W.sent == 1, total)
    mood, a, ok, ret = read(p, it)
    check("2 重讀：回傳 true、照原版同步", ok and ret == true and W.synced == 5, W.synced)
    check("2 同名的另一本也算重讀", read(p, book()) == 0)
    check("2 診斷一行、帶物品類型與條目名", diag() == 1 and S.printCount("[MinidoracatFixes]") == 1 and S.printed("Base.Book")
        and S.printed("See docs/fixes.md MDFX_LiteratureCooldown"), table.concat(S.prints, " | "))
    check("2 診斷不寫原版 <檔名>.lua:<行號>", not S.printed(".lua:"))
    check("2 別的書名照給", read(p, book("Book_B")) == -50)
    check("2 別的角色照給", read(newPlayer(), it) == -50)
    W.day = 99
    check("2 第 89 天仍擋下", read(p, it) == 0 and p.read.Book_A == 10)
    W.day = 100
    check("2 滿 90 天恢復全額、重新計算", read(p, it) == -50 and p.read.Book_A == 100 and read(p, it) == 0)
    W.cooldown = 1
    W.day = 101
    check("2 冷卻 1 天：隔天就恢復", read(p, it) == -50 and read(p, it) == 0)
    W.cooldown = 0
    check("2 冷卻 0 天（沙盒下限是 1，只有 MOD 或手改檔案才會有）：每次都全額", read(p, it) == -50 and read(p, it) == -50)

    -- 3 ───────────────────────────────────────────────────────────
    section("[3] 配方雜誌")
    resetEnv(true)
    loadFix()
    p = newPlayer()
    it = newItem({ type = "Base.SmithingMag1", title = "Base.SmithingMag1", mood = -20, recipes = { "R1", "R2", "R3" } })
    check("3 第一次：學到 3 個、全額", read(p, it) == -20 and knownCount(p) == 3)
    check("3 重讀：0、不多學也不少學", read(p, it) == 0 and knownCount(p) == 3 and p.known.R1 == 1)
    it = newItem({ title = "Clip", mood = 0, md = { learnedRecipe = "R9" } })
    read(p, it)
    read(p, it)
    check("3 modData 的 learnedRecipe 照原版每次處理", p.known.R9 == 2)

    -- 4 ───────────────────────────────────────────────────────────
    section("[4] 照原版的物品")
    resetEnv(true)
    loadFix()
    p = newPlayer()
    it = newItem({ mood = -5 })
    check("4 沒有 modData：每次全額", read(p, it) == -5 and read(p, it) == -5)
    check("4 沒有 modData：不查紀錄、不替物品建 modData", p.asked == 0 and it.created == 0, p.asked .. "/" .. it.created)
    it = newItem({ mood = -5, md = { other = 1 } })
    check("4 有 modData、沒有書名：每次全額、不查紀錄", read(p, it) == -5 and read(p, it) == -5 and p.asked == 0, p.asked)
    it = newItem({ mood = -5, consumed = true })
    check("4 讀完就消耗、沒有書名：照樣消耗", read(p, it) == -5 and it.uses == 1)
    it = newItem({ type = "Base.BookCarpentry1", skill = "Carpentry" })
    read(p, it)
    local first = p.mult
    p.mult = 0.5
    read(p, it)
    check("4 技能書：重讀把加成補回", first == 3 and p.mult == 3 and it.pages == 220)
    check("4 以上都不印訊息", #S.prints == 0, table.concat(S.prints, " | "))
    it = newItem({ type = "Mod.SkillBook", skill = "Carpentry", title = "ModSkill" })
    read(p, it)
    p.mult = 0.5
    read(p, it)
    check("4 其他 MOD 給了書名的技能書：加成一樣補回", p.mult == 3 and it.pages == 220)

    -- 5 ───────────────────────────────────────────────────────────
    section("[5] 已經有值、提早結束")
    resetEnv(true)
    loadFix()
    p, it = newPlayer(), book()
    read(p, it)
    p.asked = 0
    check("5 其他 MOD 設成 false：不覆蓋、照給", read(p, it, { flag = false }) == -50)
    check("5 其他 MOD 設成 true：不覆蓋、照原版不給", read(p, it, { flag = true }) == 0 and read(p, book("Book_C"), { flag = true }) == 0)
    check("5 這兩種都不查紀錄、不印診斷", p.asked == 0 and #S.prints == 0, p.asked .. " " .. table.concat(S.prints, " | "))
    mood, a, ok, ret = read(newPlayer(), it, { forceStopped = true })
    check("5 forceStopped：照原版提早結束、回 true、不給效果", ok and ret == true and mood == 0)

    -- 6 ───────────────────────────────────────────────────────────
    section("[6] 查紀錄出錯、原函式的錯與回傳值")
    resetEnv(true)
    loadFix()
    p, it = newPlayer(), book()
    p.isLiteratureRead = function() error("boom record") end
    p.addReadLiterature = function() end
    mood, a, ok, ret = read(p, it)
    read(p, it)
    check("6 查紀錄拋錯：照原版給效果", ok and ret == true and mood == -50 and a.isLiteratureRead == nil)
    check("6 查紀錄拋錯：印一次、帶原因", S.printCount("could not check the player's reading record") == 1 and S.printed("boom record")
        and S.printCount("[MinidoracatFixes]") == 1, table.concat(S.prints, " | "))
    resetEnv(true)
    ISReadABook.complete = function() error("some future vanilla problem") end
    loadFix()
    mood, a, ok, ret = read(newPlayer(), book(), { raw = true })
    check("6 原函式的錯原樣外洩", not ok and tostring(ret):find("some future vanilla problem", 1, true) ~= nil and #S.prints == 0)
    resetEnv(true)
    ISReadABook.complete = function() return "other" end
    loadFix()
    mood, a, ok, ret = read(newPlayer(), book(), { raw = true })
    check("6 回傳值原樣透傳", ok and ret == "other")

    -- 7 ───────────────────────────────────────────────────────────
    section("[7] 重複載入、後載替換與外層包裝")
    resetEnv(true)
    loadFix()
    local wrapped = ISReadABook.complete
    loadFix()
    S.fireBoot()
    check("7 不疊第二層", ISReadABook.complete == wrapped and ISReadABook.MDFX_literatureCooldown == wrapped)
    local flags = {}
    ISReadABook.complete = function(self) flags[#flags + 1] = tostring(self.isLiteratureRead) return vanillaComplete(self) end
    S.fireBoot()
    p, it = newPlayer(), book()
    check("7 整支替換後復查：第一次照給、重讀擋下", read(p, it) == -50 and read(p, it) == 0 and flags[1] == "nil" and flags[2] == "true")
    resetEnv(true)
    loadFix()
    local inner, counted = ISReadABook.complete, 0
    ISReadABook.complete = function(self)
        local r = inner(self)
        if r and not self.forceStopped then counted = counted + 1 end
        return r
    end
    S.fireBoot()
    p, it = newPlayer(), book()
    check("7 外層照回傳值計數的 MOD：第一次照給、重讀擋下、兩次都計數", read(p, it) == -50 and read(p, it) == 0 and counted == 2)

    -- 8 ───────────────────────────────────────────────────────────
    section("[8] vanilla 缺席與成員快照")
    resetEnv(true)
    ISReadABook = nil
    ok = pcall(loadFix)
    check("8 表不存在時不炸、印 NOT installed、不建假表", ok and S.printed("NOT installed") and ISReadABook == nil)
    resetEnv(true)
    ISReadABook.complete = nil
    ok = pcall(loadFix)
    check("8 方法不在時不炸、不包裝", ok and ISReadABook.complete == nil and S.printed("NOT installed"))
    resetEnv(true)
    ISReadABook.complete = "not a function"
    ok = pcall(loadFix)
    check("8 方法不是函式時不炸、不包裝", ok and ISReadABook.complete == "not a function" and S.printed("NOT installed"))
    resetEnv(true)
    local before = S.snapshotKeys(ISReadABook)
    loadFix()
    local extra = S.extraKeys(ISReadABook, before, "MDFX_literatureCooldown")
    check("8 只新增 marker、既有成員保留", #extra == 0 and ISReadABook.someOtherMember == "keep" and type(ISReadABook.perform) == "function", table.concat(extra, ","))

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = "fix" },
    { name = "已經有值也重查", file = "fix", from = "if self.isLiteratureRead == nil then", to = "if true then" },
    { name = "把 false 當成沒有值", file = "fix", from = "if self.isLiteratureRead == nil then", to = "if not self.isLiteratureRead then" },
    { name = "已經是 true 也重查", file = "fix", from = "if self.isLiteratureRead == nil then", to = "if self.isLiteratureRead ~= false then" },
    { name = "不看有沒有 modData", file = "fix", from = "self.item:hasModData() and self.item:getModData().literatureTitle", to = "self.item:getModData().literatureTitle" },
    { name = "沒有書名也查", file = "fix", from = "return title and self.character", to = "return self.character" },
    { name = "有書名就算讀過", file = "fix", from = "self.character:isLiteratureRead(title) and ", to = "" },
    { name = "查紀錄不包 pcall", file = "fix", from = "local ok, reread = pcall(function()", to = "local ok, reread = true, (function(f) return f() end)(function()" },
    { name = "查紀錄出錯當成讀過", file = "fix", from = "if not ok then", to = "if not ok then self.isLiteratureRead = true" },
    { name = "查紀錄出錯不印", file = "fix", from = 'MDFX_Guard.warnOnce("literatureCooldown:check", ', to = '(function() end)("literatureCooldown:check", ' },
    { name = "查到讀過卻不設", file = "fix", from = "                        self.isLiteratureRead = true\n", to = "" },
    { name = "不印診斷", file = "fix", from = 'MDFX_Guard.warnOnce("literatureCooldown", ', to = '(function() end)("literatureCooldown", ' },
    { name = "重讀就不呼叫原函式", file = "fix", from = "                        self.isLiteratureRead = true\n", to = "                        self.isLiteratureRead = true\n                        if true then return true end\n" },
    { name = "吞掉原函式的錯", file = "fix", from = "return originals.complete(self)", to = "local _, r = pcall(originals.complete, self) return r" },
    { name = "不傳回原函式的值", file = "fix", from = "return originals.complete(self)", to = "originals.complete(self) return true" },
    { name = "MDFX_Guard 拆掉 isServer() 閘門", file = "guard",
        from = 'if type(isServer) == "function" and isServer() then', to = "if true then" },
    { name = "MDFX_Guard 只看方法存不存在", file = "guard", from = 'if type(fn) ~= "function" then', to = "if fn == nil then" },
    { name = "MDFX_Guard 拆掉冪等 marker", file = "guard", from = "if cls[marker] == cls[anchor] then", to = "if false then" },
    { name = "MDFX_Guard 拆掉診斷節流", file = "guard", from = "if warned[key] then", to = "if false then" },
}

local function mutate(m)
    local srcs = { vanilla = SOURCES.vanilla, fix = SOURCES.fix, guard = SOURCES.guard }
    if m.whole then
        srcs[m.whole] = ""
        return srcs
    end
    local src = srcs[m.file]
    local s, e = src:find(m.from, 1, true)
    if not s then return nil, "pattern not found: " .. m.from end
    if src:find(m.from, e + 1, true) then return nil, "pattern not unique: " .. m.from end
    srcs[m.file] = src:sub(1, s - 1) .. m.to .. src:sub(e + 1)
    return srcs
end

if arg and arg[1] == "--mutants" then
    local _, base = runSuite(SOURCES, true)
    print = realPrint
    if base > 0 then realPrint("baseline has " .. base .. " failed checks") os.exit(1) end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if srcs and not m.whole and not load(srcs[m.file]) then srcs, why = nil, "mutant does not compile" end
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
                realPrint(string.format("  KILLED    %s（%s）", m.name,
                    ok and (failures .. "/" .. checks .. " 項轉紅") or ("拋錯 " .. tostring(checks))))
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
