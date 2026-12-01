-- MDFX_HutchGrabEggGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_hutch_grab_egg_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/TimedActions/Animals/ISHutchGrabEgg.lua（PZ_HOME 可改安裝目錄），伺服器拿蛋那一段全部由原版做；
-- Java 端照形狀模擬：巢箱的 removeEgg(0) 對空清單拋 IndexOutOfBounds（IsoHutch.java:1219-1221），
-- Java 方法的例外被記 log 後 Lua 拿到 nil、照樣往下跑（MethodCaller.java:29-43），AddItem(nil) 與 sendAddItemToContainer 各再拋一次。
-- 驗證：
--   * 對照組（不載補丁）：空巢時 3 段例外、經驗 +1、沒拿到東西；有蛋時一次拿一顆
--   * isServer() 為假時完全不安裝
--   * 有 1 顆、3 顆時完全透傳（原函式次數、蛋數、經驗、背包）且不印診斷
--   * 空巢：原函式不被呼叫、0 段例外、經驗不變、hutch:sync() 一次、netAction:forceComplete() 一次、診斷一行（連續 5 次仍一行）
--   * 別的事件、巢箱是 nil、getEggsNb() 讀不到（Java 例外回 nil）時原樣交給原函式；原函式自己的錯原樣外洩
--   * getEggsNb() 在 Lua 拋錯時印一次、原樣交給原函式（原函式照拿）
--   * netAction 或 hutch 是 nil 時不炸
--   * 包在外面、照呼叫前後蛋數計數的 MOD（任務計數）：空巢算 0、有蛋算 1
--   * 重複載入不疊 wrapper；後載 MOD 整支替換後 OnGameBoot 復查重新包裝；形狀不符印 NOT installed；除 marker 外不動既有成員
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
    vanilla = readFile(PZ_HOME .. "/media/lua/shared/TimedActions/Animals/ISHutchGrabEgg.lua"),
    fix = readFile(S.SERVER_FIXES .. "MDFX_HutchGrabEggGuard.lua"),
    guard = readFile(S.GUARD),
}

local W -- 這一輪的假世界：例外數、經驗、同步次數

local function newEgg(n) return { _class = "Food", id = n } end

local function newNest(n)
    local nest = { eggs = {} }
    for i = 1, n do nest.eggs[i] = newEgg(i) end
    function nest:getEggsNb()
        if self.broken then W.javaErrors = W.javaErrors + 1 return nil end -- Java 端例外：Lua 拿到 nil
        return #self.eggs
    end
    function nest:removeEgg(i)
        if #self.eggs == 0 then W.javaErrors = W.javaErrors + 1 return nil end -- IndexOutOfBounds，被記 log 後回 nil
        return table.remove(self.eggs, i + 1)
    end
    return nest
end

local function newPlayer()
    local inv = { items = {} }
    function inv:AddItem(item)
        if item == nil then W.javaErrors = W.javaErrors + 1 return nil end -- FindItem NPE
        self.items[#self.items + 1] = item
        return item
    end
    return { _class = "IsoPlayer", inv = inv, getInventory = function(self) return self.inv end }
end

-- 伺服器上的撿蛋動作：nestbox 已是伺服器的巢箱（原版 new() :84-85）
local function newAction(eggs, o)
    o = o or {}
    local a = { forceCompleteCalls = 0, character = newPlayer() }
    if not o.noNest then a.nestbox = newNest(eggs) end
    if not o.noHutch then a.hutch = { sync = function() W.syncs = W.syncs + 1 end } end
    if not o.noNet then a.netAction = { forceComplete = function() a.forceCompleteCalls = a.forceCompleteCalls + 1 end } end
    return setmetatable(a, ISHutchGrabEgg)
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

    local vanillaAnimEvent
    -- 重設全域、照載原版；原函式外面包一層計數（等同原版本體，只多記呼叫次數）
    local function resetEnv(asServer)
        S.reset({ server = asServer })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { javaErrors = 0, xp = 0, syncs = 0, original = 0 }
        require = function() end
        Perks = { Husbandry = "Husbandry" }
        addXp = function() W.xp = W.xp + 1 end
        sendAddItemToContainer = function(_, item) if item == nil then W.javaErrors = W.javaErrors + 1 end end
        emulateAnimEvent = function() end
        ISBaseTimedAction = {}
        function ISBaseTimedAction:derive(type)
            local cls = { Type = type }
            cls.__index = cls
            return cls
        end
        ISHutchGrabEgg = nil
        assert(load(srcs.vanilla, "=ISHutchGrabEgg.lua"))()
        local body = ISHutchGrabEgg.animEvent
        vanillaAnimEvent = function(self, event, parameter)
            W.original = W.original + 1
            return body(self, event, parameter)
        end
        ISHutchGrabEgg.animEvent = vanillaAnimEvent
        ISHutchGrabEgg.someOtherMember = "keep"
    end
    local function loadFix()
        assert(load(srcs.fix, "=MDFX_HutchGrabEggGuard.lua"))()
    end
    local function diag() return S.printCount("MDFX_HutchGrabEggGuard: the nest box was already empty") end
    local function grab(a, event) return pcall(ISHutchGrabEgg.animEvent, a, event or "update") end

    -- 0 ───────────────────────────────────────────────────────────
    section("[0] 對照組：原版")
    resetEnv(true)
    local a = newAction(0)
    grab(a)
    check("0 空巢：原版 3 段例外、白給一次經驗、沒拿到東西",
        W.javaErrors == 3 and W.xp == 1 and #a.character.inv.items == 0 and W.syncs == 1 and a.forceCompleteCalls == 0,
        string.format("errors=%d xp=%d items=%d", W.javaErrors, W.xp, #a.character.inv.items))
    resetEnv(true)
    a = newAction(1)
    grab(a)
    check("0 有蛋：原版拿一顆、一次經驗、0 例外", W.javaErrors == 0 and W.xp == 1 and #a.character.inv.items == 1 and a.nestbox:getEggsNb() == 0)
    check("0 原版形狀：animEvent 照 event 與 isServer 分派",
        SOURCES.vanilla:find('if event == "update" then%s+local egg = self.nestbox:removeEgg%(0%)') ~= nil)

    -- 1 ───────────────────────────────────────────────────────────
    section("[1] isServer() 為假時零介入")
    resetEnv(false)
    loadFix()
    S.fireBoot()
    check("1 不包裝 animEvent", ISHutchGrabEgg.animEvent == vanillaAnimEvent)
    check("1 不留 marker", ISHutchGrabEgg.MDFX_hutchGrabEggGuard == nil)
    check("1 不印訊息", #S.prints == 0, table.concat(S.prints, " | "))

    -- 2 ───────────────────────────────────────────────────────────
    section("[2] 有蛋時透傳")
    resetEnv(true)
    loadFix()
    a = newAction(1)
    local ok = grab(a)
    check("2 1 顆：原函式一次、拿到一顆、一次經驗、0 例外",
        ok and W.original == 1 and #a.character.inv.items == 1 and W.xp == 1 and W.javaErrors == 0 and a.forceCompleteCalls == 0)
    a = newAction(3)
    for _ = 1, 3 do grab(a) end
    check("2 3 顆：三次都照原版拿", W.original == 4 and #a.character.inv.items == 3 and a.nestbox:getEggsNb() == 0 and W.xp == 4)
    check("2 不印診斷", not S.printed("[MinidoracatFixes]"), table.concat(S.prints, " | "))

    -- 3 ───────────────────────────────────────────────────────────
    section("[3] 空巢：結束動作、不拿、不給經驗")
    resetEnv(true)
    loadFix()
    a = newAction(0)
    ok = grab(a)
    check("3 不拋例外", ok)
    check("3 原函式不被呼叫", W.original == 0)
    check("3 0 段例外、經驗不變、沒拿到東西", W.javaErrors == 0 and W.xp == 0 and #a.character.inv.items == 0)
    check("3 照原版那一刻同步雞舍一次", W.syncs == 1)
    check("3 forceComplete 一次", a.forceCompleteCalls == 1)
    check("3 診斷一行、帶條目名", diag() == 1 and S.printed("See docs/fixes.md MDFX_HutchGrabEggGuard"), table.concat(S.prints, " | "))
    local hasLine = false
    for i = 1, #S.prints do
        if S.prints[i]:find(".lua:", 1, true) then hasLine = true end
    end
    check("3 診斷不寫原版 <檔名>.lua:<行號>", not hasLine)
    for _ = 1, 5 do grab(newAction(0)) end
    check("3 連續空巢仍只印一行", diag() == 1 and S.printCount("[MinidoracatFixes]") == 1)
    a = newAction(3)
    grab(a)
    a.nestbox.eggs = {} -- 撿到一半巢被清空
    grab(a)
    check("3 撿到一半被清空：第一下照拿，第二下改道", #a.character.inv.items == 1 and a.forceCompleteCalls == 1 and W.javaErrors == 0)

    -- 4 ───────────────────────────────────────────────────────────
    section("[4] 不是這個形狀就交給原函式")
    resetEnv(true)
    loadFix()
    a = newAction(0)
    ok = grab(a, "PlaySound")
    check("4 別的事件透傳", ok and W.original == 1 and a.forceCompleteCalls == 0 and W.syncs == 0)
    a = newAction(0, { noNest = true })
    local err
    ok, err = grab(a)
    check("4 巢箱是 nil：交給原版，原版的錯外洩", not ok and W.original == 2 and a.forceCompleteCalls == 0, tostring(err))
    check("4 巢箱是 nil：不印任何訊息", #S.prints == 0, table.concat(S.prints, " | "))
    a = newAction(1)
    a.nestbox.broken = true
    ok = grab(a)
    check("4 getEggsNb() 讀不到：交給原版", ok and W.original == 3 and a.forceCompleteCalls == 0)
    check("4 這三種都不印診斷", diag() == 0)
    a = newAction(1)
    a.nestbox.getEggsNb = function() error("boom count") end
    ok = grab(a)
    grab(newAction(1))
    check("4 getEggsNb() 拋錯：交給原版、原版照拿",
        ok and W.original == 5 and #a.character.inv.items == 1 and a.forceCompleteCalls == 0)
    check("4 getEggsNb() 拋錯：印一次、帶原因", S.printCount("could not read the nest box egg count") == 1 and S.printed("boom count"),
        table.concat(S.prints, " | "))
    a = newAction(1)
    a.nestbox.getEggsNb = function() error("boom again") end
    grab(a)
    check("4 getEggsNb() 再拋錯仍只印一行", S.printCount("could not read the nest box egg count") == 1 and diag() == 0)

    -- 5 ───────────────────────────────────────────────────────────
    section("[5] netAction 或 hutch 是 nil")
    resetEnv(true)
    loadFix()
    ok = grab(newAction(0, { noNet = true }))
    check("5 netAction 是 nil 不炸、仍同步", ok and W.syncs == 1 and W.original == 0)
    ok = grab(newAction(0, { noHutch = true }))
    check("5 hutch 是 nil 不炸", ok and W.original == 0)

    -- 6 ───────────────────────────────────────────────────────────
    section("[6] 不吞不認識的錯誤")
    resetEnv(true)
    ISHutchGrabEgg.animEvent = function() error("some future vanilla problem") end
    loadFix()
    ok, err = grab(newAction(1))
    check("6 有蛋時原函式的錯原樣外洩", not ok and tostring(err):find("some future vanilla problem", 1, true) ~= nil)
    check("6 不印診斷", not S.printed("[MinidoracatFixes]"))

    -- 7 ───────────────────────────────────────────────────────────
    section("[7] 外層照前後蛋數計數的 MOD")
    resetEnv(true)
    loadFix()
    local inner, counted = ISHutchGrabEgg.animEvent, 0
    ISHutchGrabEgg.animEvent = function(self, event, parameter)
        local before = self.nestbox and self.nestbox:getEggsNb() or 0
        inner(self, event, parameter)
        local after = self.nestbox and self.nestbox:getEggsNb() or 0
        if before > after then counted = counted + (before - after) end
    end
    grab(newAction(0))
    grab(newAction(1))
    check("7 空巢算 0、有蛋算 1", counted == 1)

    -- 8 ───────────────────────────────────────────────────────────
    section("[8] 重複載入與後載替換")
    resetEnv(true)
    loadFix()
    local wrapped = ISHutchGrabEgg.animEvent
    loadFix()
    S.fireBoot()
    check("8 不疊第二層", ISHutchGrabEgg.animEvent == wrapped and ISHutchGrabEgg.MDFX_hutchGrabEggGuard == wrapped)
    local otherCalls = 0
    ISHutchGrabEgg.animEvent = function() otherCalls = otherCalls + 1 end
    S.fireBoot()
    grab(newAction(0))
    check("8 替換後空巢仍被擋下", otherCalls == 0 and W.syncs == 1)
    grab(newAction(1))
    check("8 替換後有蛋透傳到後載 MOD 的版本", otherCalls == 1)

    -- 9 ───────────────────────────────────────────────────────────
    section("[9] vanilla 缺席與成員快照")
    resetEnv(true)
    ISHutchGrabEgg = nil
    ok = pcall(loadFix)
    check("9 表不存在時不炸、印 NOT installed、不建假表", ok and S.printed("NOT installed") and ISHutchGrabEgg == nil)
    resetEnv(true)
    ISHutchGrabEgg.animEvent = nil
    ok = pcall(loadFix)
    check("9 方法不在時不炸、不包裝", ok and ISHutchGrabEgg.animEvent == nil and S.printed("NOT installed"))
    resetEnv(true)
    local before = S.snapshotKeys(ISHutchGrabEgg)
    loadFix()
    local extra = S.extraKeys(ISHutchGrabEgg, before, "MDFX_hutchGrabEggGuard")
    check("9 只新增 marker", #extra == 0, table.concat(extra, ","))
    check("9 既有成員保留", ISHutchGrabEgg.someOtherMember == "keep" and type(ISHutchGrabEgg.complete) == "function")

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = "fix" },
    { name = "不看事件種類", file = "fix", from = 'event ~= "update" or ', to = "" },
    { name = "不看巢箱是不是 nil", file = "fix", from = " or nest == nil then", to = " then" },
    { name = "巢箱讀不到蛋數也改道", file = "fix", from = "if eggs ~= 0 then", to = "if (eggs or 0) ~= 0 then" },
    { name = "有蛋也改道", file = "fix", from = "if eggs ~= 0 then", to = "if eggs ~= nil and eggs < 0 then" },
    { name = "讀蛋數不包 pcall", file = "fix", from = "local ok, eggs = pcall(function() return nest:getEggsNb() end)", to = "local ok, eggs = true, nest:getEggsNb()" },
    { name = "讀蛋數出錯時當成空巢", file = "fix", from = "                    return originals.animEvent(self, event, parameter)\n", to = "                    eggs = 0\n" },
    { name = "讀蛋數出錯不印", file = "fix", from = 'MDFX_Guard.warnOnce("hutchGrabEggGuard:count", ', to = '(function() end)("hutchGrabEggGuard:count", ' },
    { name = "不同步雞舍", file = "fix", from = "                if self.hutch then self.hutch:sync() end\n", to = "" },
    { name = "hutch 是 nil 也同步", file = "fix", from = "if self.hutch then self.hutch:sync() end", to = "self.hutch:sync()" },
    { name = "不結束動作", file = "fix", from = "                if self.netAction then self.netAction:forceComplete() end\n", to = "" },
    { name = "netAction 是 nil 也結束", file = "fix", from = "if self.netAction then self.netAction:forceComplete() end", to = "self.netAction:forceComplete()" },
    { name = "改道後仍呼叫原函式", file = "fix",
        from = "                if self.netAction then self.netAction:forceComplete() end\n",
        to = "                if self.netAction then self.netAction:forceComplete() end\n                originals.animEvent(self, event, parameter)\n" },
    { name = "不印診斷", file = "fix", from = 'MDFX_Guard.warnOnce("hutchGrabEggGuard", ', to = '(function() end)("hutchGrabEggGuard", ' },
    { name = "MDFX_Guard 拆掉 isServer() 閘門", file = "guard",
        from = 'if type(isServer) == "function" and isServer() then', to = "if true then" },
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
