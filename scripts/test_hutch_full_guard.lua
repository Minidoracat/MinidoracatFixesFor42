-- MDFX_HutchFullGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_hutch_full_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/TimedActions/Animals/ISPutAnimalInHutch.lua（PZ_HOME 可改安裝目錄），放雞那一段全部由原版做；
-- 雞舍照反編譯碼模擬：addAnimalInside 找不到空位時回 false、什麼都不放，但會先替沒有偏好格的動物抽一格
-- （IsoHutch.java:775-805），占用規則是動物、屍體、巢箱裡母雞留著的格（:807-809）。
-- 驗證：
--   * 對照組（不載補丁）：20／20、19 隻＋巢箱 1 隻，動物都從手上消失、也不在雞舍
--   * 沒有空位：回 false、原函式不被呼叫、手上、背包、動物與雞舍的資料逐項不變、診斷一行（連續 5 次仍一行）
--   * 被擋下之後騰出一格，同一隻放得進去
--   * 還有空位（含只剩一格、偏好格超出範圍但沒人）：和不載補丁的結果逐項相同
--   * 屍體占的格、巢箱母雞留的格不算空；母雞留的格剛好只剩那一格時也不放；上限 0 的雞舍和引擎一樣看第 0 格
--   * 手上不是動物、不是雞舍、同一隻已經在雞舍裡、檢查拋錯時原樣交給原函式；原函式自己的錯與回傳值原樣外洩
--   * 讀不到座標時照樣擋下、照樣印
--   * 擋下時提示一次：單人直接顯示；多人只送給那位玩家，由他的遊戲顯示原版那一句；有空位不提示，提示出錯照樣擋下
--   * 單人（isServer() 為假）同樣生效、多人客戶端不包裝；重複載入不疊；後載 MOD 替換或再包一層都照樣有效；形狀不符印 NOT installed
-- --mutants：先確認沒突變時全綠，再逐一抽掉每道防線，確認至少一項檢查轉紅。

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
    vanilla = readFile(PZ_HOME .. "/media/lua/shared/TimedActions/Animals/ISPutAnimalInHutch.lua"),
    fix = readFile(S.SERVER_FIXES .. "MDFX_HutchFullGuard.lua"),
}

local MAX, NEST = 20, 3 -- HutchDefinitions：maxAnimals 20、maxNestBox 3（0 起算，4 個巢箱）

local nextId = 0
local function newAnimal(preferred)
    nextId = nextId + 1
    local a = { _class = "IsoAnimal", id = nextId, preferred = preferred or -1, hutchPos = -1, itemId = 0, stay = 0 }
    local data = {
        getPreferredHutchPosition = function() return a.preferred end,
        setPreferredHutchPosition = function(_, p) a.preferred = p end,
    }
    function a:getData() return data end
    function a:getBehavior() return { setHourBeforeLeavingHutch = function(_, h) a.stay = h end } end
    return a
end

local function newHutch(max)
    max = max or MAX
    local h = { _class = "IsoHutch", inside = {}, dead = {}, nest = {}, syncs = 0 }
    function h:getX() return 100 end
    function h:getY() return 200 end
    function h:getZ() return 0 end
    function h:getMaxAnimals() return max end
    function h:holds(a)
        for _, other in pairs(self.inside) do
            if other == a then return true end
        end
        return false
    end
    function h:getAnimalInside() return { containsValue = function(_, a) return h:holds(a) end } end
    function h:getMaxNestBox() return NEST end
    function h:getAnimal(i) return self.inside[i] end
    function h:getDeadBody(i) return self.dead[i] end
    function h:getAnimalInNestBox(i) return self.nest[i] end
    function h:occupied(p)
        if self.inside[p] or self.dead[p] then return true end
        for i = 0, NEST do
            if self.nest[i] and self.nest[i].preferred == p then return true end
        end
        return false
    end
    function h:addAnimalInside(a)
        if self:holds(a) then return false end
        if a.preferred == -1 then a.preferred = max > 7 and 7 or 0 end -- Rand.Next(0, max)：固定一格，兩組可比對；max 0 也回 0
        if self:occupied(a.preferred) then
            local free
            for p = 0, max - 1 do
                if not self:occupied(p) then free = p break end
            end
            if not free then return false end
            a.preferred = free
        end
        self.inside[a.preferred] = a
        a.hutch, a.hutchPos = self, a.preferred
        a.itemId = 0 -- :796
        self.syncs = self.syncs + 1
        return true
    end
    function h:count()
        local n = 0
        for _ in pairs(self.inside) do n = n + 1 end
        for _ in pairs(self.nest) do n = n + 1 end
        return n
    end
    return h
end

local function fill(h, n)
    for i = 0, n - 1 do h.inside[i] = newAnimal(i) end
    return h
end

-- 抱著一隻動物的玩家（原版抱動物是兩手同一個物品）
local function newPlayer(animal, class)
    local item = animal and { _class = class or "AnimalInventoryItem", id = "item", getAnimal = function() return animal end } or nil
    local p = { _class = "IsoPlayer", primary = item, secondary = item, items = {}, removed = 0 }
    if item then
        p.items[item] = true
        animal.itemId = 77 -- 抱在手上時是那個物品的編號（AnimalInventoryItem.java:117-120）
    end
    local inv = {}
    function inv:Remove(i) p.items[i] = nil p.removed = p.removed + 1 end
    function p:getInventory() return inv end
    function p:getPrimaryHandItem() return self.primary end
    function p:setPrimaryHandItem(i) self.primary = i end
    function p:setSecondaryHandItem(i) self.secondary = i end
    function p:getPlayerNum() return self.num or 0 end
    p.item = item
    return p
end

-- 動物、玩家、雞舍的全部可見狀態，兩次相同才算沒動過
local function state(a, p, h)
    local function hand(i) return i == nil and "empty" or i == p.item and "item" or "other" end
    local parts = { a.preferred, a.hutchPos, a.itemId, a.stay, tostring(a.hutch ~= nil), hand(p.primary), hand(p.secondary),
        p.removed, tostring(p.item ~= nil and p.items[p.item] == true), h.syncs, h:count() }
    for i = 0, MAX do parts[#parts + 1] = h.inside[i] and (h.inside[i] == a and "me" or "x") or "-" end
    for i = 1, #parts do parts[i] = tostring(parts[i]) end
    return table.concat(parts, ",")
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

    local W, vanillaComplete
    local function resetEnv(asServer)
        S.reset({ server = asServer ~= false })
        isClient = function() return false end
        W = { original = 0, removePackets = 0, init = {}, sent = {}, halo = {}, commands = {} }
        Events = { OnInitGlobalModData = { Add = function(fn) W.init[#W.init + 1] = fn end },
            OnServerCommand = { Add = function(fn) W.commands[#W.commands + 1] = fn end } }
        sendServerCommand = function(player, module, command, args)
            W.sent[#W.sent + 1] = { player = player, module = module, command = command, args = args }
        end
        getText = function(key) return "<" .. key .. ">" end
        HaloTextHelper = { addBadText = function(player, text) W.halo[#W.halo + 1] = { player = player, text = text } end }
        require = function() end
        sendRemoveItemFromContainer = function() W.removePackets = W.removePackets + 1 end
        ISBaseTimedAction = {}
        function ISBaseTimedAction:derive(type)
            local cls = { Type = type }
            cls.__index = cls
            return cls
        end
        ISPutAnimalInHutch = nil
        assert(load(srcs.vanilla, "=ISPutAnimalInHutch.lua"))()
        local body = ISPutAnimalInHutch.complete
        vanillaComplete = function(self)
            W.original = W.original + 1
            return body(self)
        end
        ISPutAnimalInHutch.complete = vanillaComplete
    end
    local function loadFix() assert(load(srcs.fix, "=MDFX_HutchFullGuard.lua"))() end
    local function fireInit()
        for i = 1, #W.init do W.init[i]() end
    end
    local function put(p, h)
        return pcall(ISPutAnimalInHutch.complete, setmetatable({ character = p, hutch = h }, ISPutAnimalInHutch))
    end
    local function full() return S.printCount("had no free place left") end

    -- 0 ───────────────────────────────────────────────────────────
    section("[0] 對照組：原版")
    resetEnv()
    local h, a = fill(newHutch(), MAX), newAnimal()
    local p = newPlayer(a)
    local ok, ret = put(p, h)
    check("0 20／20：手上空了、雞舍還是 20、那隻不在任何地方", ok and ret == true and p.primary == nil and h:count() == 20 and a.hutch == nil)
    h, a = fill(newHutch(), MAX - 1), newAnimal()
    h.nest[0] = newAnimal(MAX - 1)
    p = newPlayer(a)
    put(p, h)
    check("0 19 隻＋巢箱 1 隻：同樣不見", p.primary == nil and h:count() == 20 and a.hutch == nil)
    check("0 原版形狀：不看 addAnimalInside 的回傳值就移除物品",
        SOURCES.vanilla:find("%s+self%.hutch:addAnimalInside%(animal:getAnimal%(%)%);%s+sendRemoveItemFromContainer") ~= nil)

    -- 1 ───────────────────────────────────────────────────────────
    for _, side in ipairs({ { true, "伺服器" }, { false, "單人" } }) do
        section("[1] 沒有空位：" .. side[2])
        resetEnv(side[1])
        loadFix()
        fireInit()
        for _, preferred in ipairs({ -1, 5 }) do
            h, a = fill(newHutch(), MAX), newAnimal(preferred)
            p = newPlayer(a)
            p.num = preferred == 5 and 1 or 0 -- 第二次由分割畫面的第二位玩家放
            local before = state(a, p, h)
            ok, ret = put(p, h)
            check("1 偏好格 " .. preferred .. "：回 false、原函式不被呼叫", ok and ret == false and W.original == 0, tostring(ret))
            check("1 偏好格 " .. preferred .. "：動物、手上、背包、雞舍逐項不變、不送移除封包",
                state(a, p, h) == before and W.removePackets == 0, state(a, p, h))
        end
        if side[1] then
            check("1 每次擋下送一次提示、只給那位玩家，伺服器自己不顯示", #W.sent == 2 and #W.halo == 0 and W.sent[2].player == p
                and W.sent[2].module == "MDFX_HutchFullGuard" and W.sent[2].command == "full"
                and W.sent[1].args.player == 0 and W.sent[2].args.player == 1)
        else
            check("1 每次擋下在那位玩家頭上顯示一次原版那句，不送指令", #W.halo == 2 and #W.sent == 0 and W.halo[2].player == p
                and W.halo[2].text == "<IGUI_PutAnimalInHutch_HutchFull>")
        end
        check("1 診斷一行、帶座標與條目名", full() == 1 and S.printed("100,200,0") and S.printed("See docs/fixes.md MDFX_HutchFullGuard"),
            table.concat(S.prints, " | "))
        for _ = 1, 5 do put(newPlayer(newAnimal()), fill(newHutch(), MAX)) end
        check("1 連續被擋仍只印一行", full() == 1 and #S.prints == 1)
        local hasLine = false
        for i = 1, #S.prints do
            if S.prints[i]:find(".lua:", 1, true) then hasLine = true end
        end
        check("1 診斷不寫原版 <檔名>.lua:<行號>", not hasLine)
        h.inside[3] = nil -- 騰出一格，同一隻再放一次
        ok, ret = put(p, h)
        check("1 騰出一格後放得進去", ok and ret == true and h.inside[3] == a and p.primary == nil and p.secondary == nil and h:count() == 20)
    end

    -- 2 ───────────────────────────────────────────────────────────
    section("[2] 還有空位：和原版逐項相同")
    local function scenario(name, build)
        local function run(withFix)
            nextId = 0
            resetEnv()
            if withFix then loadFix() end
            local hut, an = build()
            local pl = newPlayer(an)
            local o, r = put(pl, hut)
            return state(an, pl, hut) .. "|" .. tostring(o) .. "|" .. tostring(r) .. "|" .. W.removePackets, W.original, #S.prints, an, hut
        end
        local want = run(false)
        local got, calls, lines, an, hut = run(true)
        check("2 " .. name, got == want and calls == 1 and lines == 0 and #W.sent + #W.halo == 0 and an.hutch == hut and an.stay == 1, got .. " / " .. want)
    end
    scenario("空雞舍", function() return newHutch(), newAnimal() end)
    scenario("只剩一格（最後一格）", function() return fill(newHutch(), MAX - 1), newAnimal() end)
    scenario("只剩一格（第一格）", function()
        local hut = fill(newHutch(), MAX)
        hut.inside[0] = nil
        return hut, newAnimal(4)
    end)
    scenario("偏好格沒人", function() return fill(newHutch(), 3), newAnimal(12) end)
    scenario("偏好格超出範圍但沒人（MOD 雞舍換過大小）", function() return fill(newHutch(), MAX), newAnimal(MAX) end)
    scenario("巢箱有母雞、另外還有一格", function()
        local hut = fill(newHutch(), MAX - 2)
        hut.nest[NEST] = newAnimal(MAX - 2)
        return hut, newAnimal()
    end)
    scenario("巢箱裡的母雞沒有偏好格", function()
        local hut = fill(newHutch(), MAX - 1)
        hut.nest[1] = newAnimal(-1)
        return hut, newAnimal()
    end)
    scenario("上限 0 的 MOD 雞舍，第 0 格空著", function() return newHutch(0), newAnimal() end)
    scenario("滿的雞舍，手上那隻已經在裡面", function()
        local hut, an = fill(newHutch(), MAX), newAnimal(5)
        hut.inside[5], an.hutch = an, hut
        return hut, an
    end)

    -- 3 ───────────────────────────────────────────────────────────
    section("[3] 占著格子的不只棲架上的動物")
    local function blocked(name, build)
        resetEnv()
        loadFix()
        local hut, an = build()
        local pl = newPlayer(an)
        local before = state(an, pl, hut)
        local o, r = put(pl, hut)
        check("3 " .. name, o and r == false and state(an, pl, hut) == before and W.original == 0 and not hut:addAnimalInside(an))
    end
    for i = 0, NEST do
        blocked("19 隻＋巢箱 " .. i .. " 的母雞", function()
            local hut = fill(newHutch(), MAX - 1)
            hut.nest[i] = newAnimal(MAX - 1)
            return hut, newAnimal()
        end)
    end
    blocked("19 隻＋1 具屍體", function()
        local hut = fill(newHutch(), MAX - 1)
        hut.dead[MAX - 1] = {}
        return hut, newAnimal()
    end)
    blocked("偏好格是巢箱母雞留著的那一格", function()
        local hut = fill(newHutch(), MAX - 1)
        hut.nest[0] = newAnimal(MAX - 1)
        return hut, newAnimal(MAX - 1)
    end)
    blocked("上限 0 的 MOD 雞舍，第 0 格有動物", function() return fill(newHutch(0), 1), newAnimal() end)
    blocked("偏好格上是屍體", function()
        local hut = fill(newHutch(), MAX - 1)
        hut.dead[MAX - 1] = {}
        return hut, newAnimal(MAX - 1)
    end)

    -- 4 ───────────────────────────────────────────────────────────
    section("[4] 不是這個形狀就交給原函式")
    resetEnv()
    loadFix()
    p = newPlayer(nil)
    local err
    ok, err = put(p, fill(newHutch(), MAX))
    check("4 手上沒東西：交給原版，原版的錯外洩", not ok and W.original == 1 and #S.prints == 0, tostring(err))
    p = newPlayer(newAnimal(), "InventoryItem")
    put(p, fill(newHutch(), MAX))
    check("4 手上不是動物物品：交給原版", W.original == 2 and #S.prints == 0, table.concat(S.prints, " | "))
    ok = put(newPlayer(newAnimal()), nil)
    check("4 沒有雞舍：交給原版，原版的錯外洩", not ok and W.original == 3 and #S.prints == 0, table.concat(S.prints, " | "))
    ok = put(newPlayer(newAnimal()), { _class = "IsoObject" })
    check("4 不是雞舍的物件：交給原版，原版的錯外洩", not ok and W.original == 4 and #S.prints == 0, table.concat(S.prints, " | "))
    h, a = fill(newHutch(), 3), newAnimal()
    h.getDeadBody = function() error("boom check") end
    p = newPlayer(a)
    ok, ret = put(p, h)
    check("4 檢查拋錯：照原版放進去", ok and ret == true and W.original == 5 and a.hutch == h and p.primary == nil)
    put(newPlayer(newAnimal()), h)
    check("4 檢查拋錯：印一次、帶原因", S.printCount("could not check the hen house") == 1 and S.printed("boom check") and #S.prints == 1,
        table.concat(S.prints, " | "))

    resetEnv()
    loadFix()
    h, a = fill(newHutch(), MAX), newAnimal()
    h.getX = function() error("boom where") end
    p = newPlayer(a)
    local held = state(a, p, h)
    ok, ret = put(p, h)
    check("4 讀不到座標：照樣擋下、印一行帶原因", ok and ret == false and state(a, p, h) == held and full() == 1 and S.printed("boom where"),
        table.concat(S.prints, " | "))

    for _, side in ipairs({ { true, "伺服器" }, { false, "單人" } }) do
        resetEnv(side[1])
        loadFix()
        sendServerCommand, HaloTextHelper = nil, nil
        h, a = fill(newHutch(), MAX), newAnimal()
        p = newPlayer(a)
        held = state(a, p, h)
        ok, ret = put(p, h)
        put(p, h)
        check("4 提示出錯（" .. side[2] .. "）：照樣擋下、印一次", ok and ret == false and state(a, p, h) == held
            and S.printCount("could not show that the hen house is full") == 1 and full() == 1, table.concat(S.prints, " | "))
    end

    -- 5 ───────────────────────────────────────────────────────────
    section("[5] 不吞不認識的錯誤與回傳值")
    resetEnv()
    ISPutAnimalInHutch.complete = function(self)
        if self.boom then error("some future vanilla problem") end
        return "other"
    end
    loadFix()
    ok, ret = put(newPlayer(newAnimal()), newHutch())
    check("5 回傳值原樣", ok and ret == "other")
    ISPutAnimalInHutch.boom = true
    ok, err = put(newPlayer(newAnimal()), newHutch())
    check("5 原函式的錯原樣外洩、不印診斷", not ok and tostring(err):find("some future vanilla problem", 1, true) ~= nil and #S.prints == 0)

    -- 6 ───────────────────────────────────────────────────────────
    section("[6] 重複載入與後載替換")
    resetEnv()
    local before = S.snapshotKeys(ISPutAnimalInHutch)
    loadFix()
    local wrapped = ISPutAnimalInHutch.complete
    check("6 載入當下就包好（單人進場時 OnGameBoot 已經過了）", wrapped ~= vanillaComplete)
    check("6 只新增 marker", #S.extraKeys(ISPutAnimalInHutch, before, "MDFX_HutchFullGuard") == 0)
    loadFix()
    fireInit()
    check("6 不疊第二層", ISPutAnimalInHutch.complete == wrapped)
    local others = 0
    ISPutAnimalInHutch.complete = function() others = others + 1 return true end
    fireInit()
    ok, ret = put(newPlayer(newAnimal()), fill(newHutch(), MAX))
    check("6 被別的 MOD 換掉後，沒有空位仍擋下", ok and ret == false and others == 0)
    put(newPlayer(newAnimal()), newHutch())
    check("6 有空位時交給那個 MOD 的版本", others == 1)
    resetEnv()
    loadFix()
    local inner = ISPutAnimalInHutch.complete
    ISPutAnimalInHutch.complete = function(self) return inner(self) end
    fireInit()
    h, a = fill(newHutch(), MAX), newAnimal()
    p = newPlayer(a)
    ok, ret = put(p, h)
    check("6 後載 MOD 包一層再呼叫：沒有空位擋下、印一行", ok and ret == false and p.primary == p.item and W.original == 0 and full() == 1)
    h, a = fill(newHutch(), 3), newAnimal()
    p = newPlayer(a)
    ok, ret = put(p, h)
    check("6 後載 MOD 包一層再呼叫：有空位只放一次", ok and ret == true and W.original == 1 and h:count() == 4 and p.removed == 1)

    resetEnv(false)
    isClient = function() return true end
    local locals = { [0] = {}, [1] = {} }
    getSpecificPlayer = function(num) return locals[num] end
    loadFix()
    check("6 多人客戶端：不包裝、只接指令", ISPutAnimalInHutch.complete == vanillaComplete and #W.init == 0 and #W.commands == 1)
    local receive = W.commands[1] or function() end
    receive("MDFX_HutchFullGuard", "full", { player = 1 })
    check("6 多人客戶端收到指令：在那位玩家頭上顯示原版那句", #W.halo == 1 and W.halo[1].player == locals[1]
        and W.halo[1].text == "<IGUI_PutAnimalInHutch_HutchFull>")
    receive("ui", "full", { player = 0 })
    receive("MDFX_HutchFullGuard", "other", { player = 0 })
    check("6 多人客戶端：別的指令不理", #W.halo == 1)
    ok = pcall(receive, "MDFX_HutchFullGuard", "full", { player = 2 })
    check("6 多人客戶端：座位空著（剛死、還沒重生）就不顯示", ok and #W.halo == 1)

    -- 7 ───────────────────────────────────────────────────────────
    section("[7] vanilla 形狀不符")
    resetEnv()
    ISPutAnimalInHutch = nil
    ok = pcall(loadFix)
    fireInit()
    check("7 表不存在：不炸、印一次 NOT installed、不建假表", ok and S.printCount("NOT installed: vanilla") == 1 and ISPutAnimalInHutch == nil)
    resetEnv()
    ISPutAnimalInHutch.complete = nil
    ok = pcall(loadFix)
    check("7 方法不在：不炸、不包裝", ok and ISPutAnimalInHutch.complete == nil and S.printed("NOT installed: vanilla"))

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = true },
    { name = "沒有空位也交給原版", from = "                return false\n            end\n        end\n", to = "            end\n        end\n" },
    { name = "擋下時回 true", from = "                return false\n            end\n        end\n", to = "                return true\n            end\n        end\n" },
    { name = "不算巢箱裡的母雞", from = "return not reserved[pos] and ", to = "return " },
    { name = "少看最後一個巢箱", from = "for i = 0, hutch:getMaxNestBox() do", to = "for i = 0, hutch:getMaxNestBox() - 1 do" },
    { name = "少看第一個巢箱", from = "for i = 0, hutch:getMaxNestBox() do", to = "for i = 1, hutch:getMaxNestBox() do" },
    { name = "不算棲架上的動物", from = "not hutch:getAnimal(pos) and ", to = "" },
    { name = "不算屍體", from = " and not hutch:getDeadBody(pos)", to = "" },
    { name = "不看偏好格", from = "    if isFree(preferred) then return true end\n", to = "" },
    { name = "沒有偏好格也當成有空位", from = "    if preferred == -1 then preferred = 0 end\n", to = "" },
    { name = "已經在裡面也當成沒有空位", from = "    if hutch:getAnimalInside():containsValue(animal) then return true end\n", to = "" },
    { name = "讀座標不包 pcall", from = "pcall(where, hutch)", to = "true, where(hutch)" },
    { name = "多人客戶端也安裝", from = "    end)\n    return\nend\n", to = "    end)\nend\n" },
    { name = "不提示", from = "pcall(tell, self.character)", to = "true" },
    { name = "提示不包 pcall", from = "pcall(tell, self.character)", to = "true, tell(self.character)" },
    { name = "提示出錯不印", from = 'warnOnce("tell", ', to = '(function() end)("tell", ' },
    { name = "伺服器自己顯示（伺服器的語言）", from = "    if isServer() then\n", to = "    if false then\n" },
    { name = "送給所有人", from = "sendServerCommand(player, NAME", to = "sendServerCommand(NAME" },
    { name = "客戶端不分模組", from = "module == NAME and command", to = "command" },
    { name = "客戶端不分指令", from = 'module == NAME and command == "full"', to = "module == NAME" },
    { name = "一律顯示在第一位玩家頭上", from = "getSpecificPlayer(args.player)", to = "getSpecificPlayer(0)" },
    { name = "一律送第一位玩家的編號", from = "player:getPlayerNum()", to = "0" },
    { name = "座位空著也顯示", from = "        if player then show(player) end", to = "        if player ~= false then show(player) end" },
    { name = "顯示別的字", from = 'getText("IGUI_PutAnimalInHutch_HutchFull")', to = '"full"' },
    { name = "漏看第一格", from = "for pos = 0, hutch:getMaxAnimals() - 1 do", to = "for pos = 1, hutch:getMaxAnimals() - 1 do" },
    { name = "漏看最後一格", from = "for pos = 0, hutch:getMaxAnimals() - 1 do", to = "for pos = 0, hutch:getMaxAnimals() - 2 do" },
    { name = "多看一格", from = "for pos = 0, hutch:getMaxAnimals() - 1 do", to = "for pos = 0, hutch:getMaxAnimals() do" },
    { name = "檢查不包 pcall", from = "pcall(hasRoom, hutch, item:getAnimal())", to = "true, hasRoom(hutch, item:getAnimal())" },
    { name = "檢查出錯當成滿了", from = "elseif not room then", to = "end if not ok or not room then" },
    { name = "不看是不是雞舍", from = 'if instanceof(hutch, "IsoHutch") and ', to = "if " },
    { name = "不看是不是動物物品", from = ' and instanceof(item, "AnimalInventoryItem")', to = "" },
    { name = "不印診斷", from = 'warnOnce("full", ', to = '(function() end)("full", ' },
    { name = "檢查出錯不印", from = 'warnOnce("check", ', to = '(function() end)("check", ' },
    { name = "重複載入再包一層", from = "if cls[NAME] == cls.complete then return end", to = "" },
    { name = "不復查", from = "    Events.OnInitGlobalModData.Add(install)\n", to = "" },
    { name = "載入當下不包", from = "\ninstall()\n", to = "\n" },
    { name = "不驗形狀", from = 'if type(cls) ~= "table" or type(cls.complete) ~= "function" then', to = "if false then" },
    { name = "只在伺服器安裝", from = "local function install()\n", to = "local function install()\n    if not isServer() then return end\n" },
}

local function mutate(m)
    if m.whole then return { vanilla = SOURCES.vanilla, fix = "" } end
    local src = SOURCES.fix
    local s, e = src:find(m.from, 1, true)
    if not s then return nil, "pattern not found: " .. m.from end
    if src:find(m.from, e + 1, true) then return nil, "pattern not unique: " .. m.from end
    return { vanilla = SOURCES.vanilla, fix = src:sub(1, s - 1) .. m.to .. src:sub(e + 1) }
end

if arg and arg[1] == "--mutants" then
    -- 先確認沒突變的套件全綠：共同的失敗會讓每個突變都被算成抓到
    local okBase, baseChecks, baseFailures = pcall(runSuite, SOURCES, true)
    print = realPrint
    if not okBase or baseFailures ~= 0 then
        realPrint("BASELINE FAILED — " .. (okBase and (baseFailures .. "/" .. baseChecks .. " 項失敗") or ("套件拋錯：" .. tostring(baseChecks))))
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if not srcs then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if not ok then
                broken = broken + 1
                realPrint("  BROKEN    " .. m.name .. " — 套件拋錯：" .. tostring(checks))
            elseif failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m.name, checks))
            else
                realPrint(string.format("  KILLED    %s（%d/%d 項轉紅）", m.name, failures, checks))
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
