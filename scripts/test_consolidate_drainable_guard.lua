-- MDFX_ConsolidateDrainableGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_consolidate_drainable_guard.lua [--mutants]
--
-- 以最小 stub 重現 vanilla ISConsolidateDrainable 的 :25/:33/:35（先扣來源、
-- 再填目的物）與 :111（complete 讀來源），驗證：
--   * isServer() 為假時完全不安裝（client／單人零介入）
--   * 兩邊都是 DrainableComboItem 時 update／complete 完全透傳（含扣量、填量、sendItemStats）
--   * 目的物不是 DrainableComboItem 時：**一個位元都不寫**（來源沒被扣）、
--     netAction:forceComplete() 恰一次、診斷一行
--   * 來源不是 DrainableComboItem、任一邊為 nil 時同樣擋下
--     （instanceof 對 nil 回 false — LuaManager.java:2948-2951）
--   * complete 對不合法組合回 false 且不呼叫原函式
--   * 診斷寫出兩邊的物品類型與 Java 類別；不是物品時只寫類別（不呼叫 getFullType）；
--     每種「來源→目的」組合一行，每 session 最多 8 種，第 8 種帶上限說明；不寫原版 .lua 行號
--   * 取類型出錯：動作照樣結束、不寫入，只印一次「could not log」
--   * 原函式因其他原因拋錯時原樣外洩（不吞不認識的錯誤）
--   * 重複載入不疊 wrapper；後載 MOD 整支替換後 OnGameBoot 復查會重新包裝
--   * vanilla 結構缺席／部分缺席時不亂補、不炸
--   * 除了 marker 與兩個被包函式外，不動 ISConsolidateDrainable 任何既有成員
--   * 對照組：vanilla 對不合型別目的物確實拋錯，**而且來源已經被扣**（部分更新）
-- --mutants：逐一抽掉每道防線（含 MDFX_Guard 骨架），確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = {
    fix = readFile(S.SERVER_FIXES .. "MDFX_ConsolidateDrainableGuard.lua"),
    guard = readFile(S.GUARD),
}

-- 假 Java 類別階層：instanceof 照 isInstance 認父類別（LuaManager.java:2975-2989）；nil 一律 false
local PARENT = { DrainableComboItem = "InventoryItem", Moveable = "InventoryItem", Food = "InventoryItem" }
local function hierInstanceof(obj, className)
    if type(obj) ~= "table" then return false end
    local c = obj._class
    while c do
        if c == className then return true end
        c = PARENT[c]
    end
    return false
end

-- typeof：Java 物件回類別簡名，其他回 Lua 型別（LuaManager.typeof）
local function stubTypeof(obj)
    if type(obj) == "table" and obj._class then return obj._class end
    return type(obj)
end

local calls

-- vanilla :13-40 的 server 寫入段
local function vanillaUpdate(self)
    calls.update = calls.update + 1
    if self.drainable:getCurrentUsesFloat() <= 0 then
        if self.netAction then self.netAction:forceComplete() end
    end
    self.drainable:setUsedDelta(self.fromTarget)
    self.intoItem:setUsedDelta(self.intoTarget)
    calls.sendItemStats = calls.sendItemStats + 2
end

-- vanilla :110-116
local function vanillaComplete(self)
    calls.complete = calls.complete + 1
    if self.drainable:getCurrentUsesFloat() <= 0.0001 then
        self.drainable = nil
    end
    return true
end

-- kind: "drainable"（DrainableComboItem）| "plain"（基類物品，沒有 setUsedDelta）| "moveable" | "food"
--       | "string"（解析成不是物品的東西）| "throws"（getFullType 在 Java 端出錯）
local CLASS = { drainable = "DrainableComboItem", plain = "InventoryItem", moveable = "Moveable", food = "Food", throws = "InventoryItem" }
local function newItem(kind, fullType)
    if kind == "string" then return "some string" end
    local it = { _class = CLASS[kind], writes = 0, fullTypeCalls = 0 }
    it.getCurrentUsesFloat = function() return 0.5 end
    it.getFullType = function()
        it.fullTypeCalls = it.fullTypeCalls + 1
        if kind == "throws" then error("boom fullType") end
        return fullType or ("Base." .. kind)
    end
    if kind == "drainable" then
        it.setUsedDelta = function(_, v) it.writes = it.writes + 1; it.lastDelta = v end
    end
    return it
end

local function newAction(drainableKind, intoKind, srcType, dstType)
    local a = { forceCompleteCalls = 0, fromTarget = 0.2, intoTarget = 0.8 }
    a.netAction = { forceComplete = function() a.forceCompleteCalls = a.forceCompleteCalls + 1 end }
    if drainableKind then a.drainable = newItem(drainableKind, srcType) end
    if intoKind then a.intoItem = newItem(intoKind, dstType) end
    return a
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

    local function resetEnv(asServer)
        S.reset({ server = asServer, instanceof = hierInstanceof })
        typeof = stubTypeof
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        calls = { update = 0, complete = 0, sendItemStats = 0 }
        ISConsolidateDrainable = { update = vanillaUpdate, complete = vanillaComplete, someOtherMember = "keep" }
    end
    local function loadFix()
        assert(load(srcs.fix, "=MDFX_ConsolidateDrainableGuard.lua"))()
    end
    local function lines() return S.printCount("[MinidoracatFixes] ISConsolidateDrainable: source or target is not a DrainableComboItem (source=") end

    -- 1 ───────────────────────────────────────────────────────────
    section("[1] isServer() 為假時零介入")
    resetEnv(false)
    loadFix()
    S.fireBoot()
    check("1 不包裝 update", ISConsolidateDrainable.update == vanillaUpdate)
    check("1 不包裝 complete", ISConsolidateDrainable.complete == vanillaComplete)
    check("1 不留 marker", ISConsolidateDrainable.MDFX_consolidateDrainableGuard == nil)

    -- 2 ───────────────────────────────────────────────────────────
    section("[2] 兩邊都是 DrainableComboItem → 透傳")
    resetEnv(true)
    loadFix()
    local act = newAction("drainable", "drainable")
    local ok = pcall(ISConsolidateDrainable.update, act)
    check("2 update 不拋例外", ok)
    check("2 原 update 恰一次", calls.update == 1)
    check("2 來源扣量", act.drainable.writes == 1 and act.drainable.lastDelta == 0.2)
    check("2 目的物填量", act.intoItem.writes == 1 and act.intoItem.lastDelta == 0.8)
    check("2 sendItemStats 兩邊都送", calls.sendItemStats == 2)
    local ret
    ok, ret = pcall(ISConsolidateDrainable.complete, act)
    check("2 complete 透傳回 true", ok and ret == true and calls.complete == 1)
    check("2 不印診斷", not S.printed("[MinidoracatFixes]"), table.concat(S.prints, " | "))
    check("2 正常路徑不取類型", act.drainable.fullTypeCalls == 0 and act.intoItem.fullTypeCalls == 0)

    -- 3 ───────────────────────────────────────────────────────────
    section("[3] 目的物不是 DrainableComboItem")
    resetEnv(true)
    loadFix()
    act = newAction("drainable", "moveable", "Base.WaterBottle", "Base.Mov_Sink")
    ok = pcall(ISConsolidateDrainable.update, act)
    check("3 不拋例外", ok)
    check("3 原函式未被呼叫", calls.update == 0)
    check("3 來源一個位元都沒被扣（無部分更新）", act.drainable.writes == 0)
    check("3 forceComplete 恰一次", act.forceCompleteCalls == 1)
    check("3 診斷寫出兩邊類型與類別",
        S.printed("[MinidoracatFixes] ISConsolidateDrainable: source or target is not a DrainableComboItem (source=Base.WaterBottle(DrainableComboItem) target=Base.Mov_Sink(Moveable)); aborting"),
        S.prints[1])
    check("3 診斷帶條目名", S.printed("See docs/fixes.md MDFX_ConsolidateDrainableGuard"))
    pcall(ISConsolidateDrainable.update, newAction("drainable", "moveable", "Base.WaterBottle", "Base.Mov_Sink"))
    pcall(ISConsolidateDrainable.complete, newAction("drainable", "moveable", "Base.WaterBottle", "Base.Mov_Sink"))
    check("3 同一組合（update 與 complete 共用）只印一行", S.printCount("[MinidoracatFixes]") == 1, table.concat(S.prints, " | "))

    resetEnv(true)
    act = newAction("drainable", "plain")
    ok = pcall(vanillaUpdate, act)
    check("3 對照組：vanilla 確實拋錯", not ok)
    check("3 對照組：來源已被扣 → 這就是要防的部分更新", act.drainable.writes == 1)

    -- 4 ───────────────────────────────────────────────────────────
    section("[4] 其他不合法組合")
    resetEnv(true)
    loadFix()
    act = newAction("plain", "drainable")
    ok = pcall(ISConsolidateDrainable.update, act)
    check("4 來源不合型別擋下", ok and calls.update == 0 and act.forceCompleteCalls == 1)
    act = newAction(nil, "drainable", nil, "Base.Pot")
    ok = pcall(ISConsolidateDrainable.update, act)
    check("4 來源為 nil 擋下（instanceof 對 nil 回 false）", ok and calls.update == 0)
    check("4 nil 那邊印 nil", S.printed("(source=nil target=Base.Pot(DrainableComboItem));"), table.concat(S.prints, " | "))
    act = newAction("drainable", nil, "Base.Pot")
    ok = pcall(ISConsolidateDrainable.update, act)
    check("4 目的物為 nil 擋下", ok and calls.update == 0)
    check("4 目的物 nil 也印出", S.printed("(source=Base.Pot(DrainableComboItem) target=nil);"))
    act = newAction("drainable", "string", "Base.Pot")
    ok = pcall(ISConsolidateDrainable.update, act)
    check("4 解析成不是物品的東西也擋下", ok and calls.update == 0 and act.forceCompleteCalls == 1)
    check("4 不是物品時只寫類別、不呼叫 getFullType", S.printed("target=string);"), table.concat(S.prints, " | "))

    -- 5 ───────────────────────────────────────────────────────────
    section("[5] complete")
    resetEnv(true)
    loadFix()
    act = newAction("drainable", "plain")
    ok, ret = pcall(ISConsolidateDrainable.complete, act)
    check("5 不拋例外", ok)
    check("5 回 false（ISButcherAnimal:51 先例）", ret == false)
    check("5 原函式未被呼叫", calls.complete == 0)
    check("5 complete 先攔到也印診斷", lines() == 1, table.concat(S.prints, " | "))
    act = newAction(nil, "drainable")
    ok, ret = pcall(ISConsolidateDrainable.complete, act)
    check("5 來源為 nil 也回 false（vanilla :111 會炸）", ok and ret == false)
    resetEnv(true)
    ok = pcall(vanillaComplete, newAction(nil, "drainable"))
    check("5 對照組：vanilla :111 對 nil 來源確實拋錯", not ok)

    -- 6 ───────────────────────────────────────────────────────────
    section("[6] 診斷：每種組合一行、上限 8 種、不寫原版行號")
    resetEnv(true)
    loadFix()
    pcall(ISConsolidateDrainable.update, newAction("drainable", "moveable", "Base.A", "Base.M"))
    pcall(ISConsolidateDrainable.update, newAction("drainable", "food", "Base.A", "Base.F"))
    check("6 兩種組合印兩行", lines() == 2, table.concat(S.prints, " | "))
    pcall(ISConsolidateDrainable.update, newAction("drainable", "food", "Base.F", "Base.A"))
    check("6 來源與目的對調算另一種", lines() == 3 and S.printed("source=Base.F(DrainableComboItem) target=Base.A(Food)"))
    for i = 4, 9 do
        pcall(ISConsolidateDrainable.update, newAction("drainable", "plain", "Base.A", "Base.P" .. i))
    end
    check("6 9 種組合只印 8 行", lines() == 8, tostring(lines()))
    check("6 第 8 行帶上限說明", S.printCount("Reached LOG_LIMIT=8 item type pairs") == 1
        and S.prints[#S.prints]:find("target=Base.P8(InventoryItem)", 1, true) ~= nil, S.prints[#S.prints])
    check("6 其他行說明同組合不再印", S.printCount("Further occurrences of this pair suppressed this session.") == 7)
    local hasLine = false
    for i = 1, #S.prints do
        if S.prints[i]:find(".lua:", 1, true) then hasLine = true end
    end
    check("6 不寫原版 <檔名>.lua:<行號>", not hasLine)

    -- 7 ───────────────────────────────────────────────────────────
    section("[7] 取類型出錯：照樣擋下，只少一行 log")
    resetEnv(true)
    loadFix()
    act = newAction("drainable", "throws")
    ok = pcall(ISConsolidateDrainable.update, act)
    check("7 不拋例外", ok)
    check("7 照樣結束、不寫入", calls.update == 0 and act.forceCompleteCalls == 1 and act.drainable.writes == 0)
    ok, ret = pcall(ISConsolidateDrainable.complete, newAction("drainable", "throws"))
    check("7 complete 照樣回 false", ok and ret == false and calls.complete == 0)
    check("7 只印一次 could not log", S.printCount("could not log the item types") == 1 and lines() == 0, table.concat(S.prints, " | "))

    -- 8 ───────────────────────────────────────────────────────────
    section("[8] 不吞不認識的錯誤")
    resetEnv(true)
    ISConsolidateDrainable.update = function() error("some future vanilla problem") end
    loadFix()
    local err
    ok, err = pcall(ISConsolidateDrainable.update, newAction("drainable", "drainable"))
    check("8 錯誤原樣外洩", not ok and tostring(err):find("some future vanilla problem", 1, true) ~= nil)
    check("8 不印診斷", not S.printed("[MinidoracatFixes]"))

    -- 9 ───────────────────────────────────────────────────────────
    section("[9] 重複載入與後載替換")
    resetEnv(true)
    loadFix()
    local wrappedUpdate, wrappedComplete = ISConsolidateDrainable.update, ISConsolidateDrainable.complete
    loadFix()
    check("9 update 不再包裝", ISConsolidateDrainable.update == wrappedUpdate)
    check("9 complete 不再包裝", ISConsolidateDrainable.complete == wrappedComplete)
    S.fireBoot()
    check("9 OnGameBoot 復查也不重複包裝", ISConsolidateDrainable.update == wrappedUpdate)
    pcall(ISConsolidateDrainable.update, newAction("drainable", "drainable"))
    check("9 原函式仍恰被呼叫一次", calls.update == 1)
    local otherModCalls = 0
    ISConsolidateDrainable.update = function() otherModCalls = otherModCalls + 1 end
    S.fireBoot()
    ok = pcall(ISConsolidateDrainable.update, newAction("drainable", "plain"))
    check("9 替換後壞形狀仍被擋下", ok and otherModCalls == 0)
    pcall(ISConsolidateDrainable.update, newAction("drainable", "drainable"))
    check("9 替換後正常路徑透傳到後載 MOD 的版本", otherModCalls == 1)

    -- 10 ──────────────────────────────────────────────────────────
    section("[10] vanilla 缺席")
    resetEnv(true)
    ISConsolidateDrainable = nil
    ok = pcall(loadFix)
    check("10 表不存在時不炸", ok)
    check("10 印未安裝警告", S.printed("NOT installed"))
    check("10 不建立假表", ISConsolidateDrainable == nil)
    resetEnv(true)
    ISConsolidateDrainable.complete = nil -- 部分缺席
    ok = pcall(loadFix)
    check("10 部分缺席時不炸", ok)
    check("10 部分缺席時不包裝", ISConsolidateDrainable.update == vanillaUpdate)

    -- 11 ──────────────────────────────────────────────────────────
    section("[11] 成員快照")
    resetEnv(true)
    local before = S.snapshotKeys(ISConsolidateDrainable)
    loadFix()
    local extra = S.extraKeys(ISConsolidateDrainable, before, "MDFX_consolidateDrainableGuard")
    check("11 只新增 marker", #extra == 0, table.concat(extra, ","))
    check("11 既有成員保留", ISConsolidateDrainable.someOtherMember == "keep")

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = "fix" },
    { name = "只看目的物", file = "fix",
        from = 'instanceof(self.drainable, "DrainableComboItem")\n                and ', to = "" },
    { name = "update 不結束動作", file = "fix",
        from = "                if self.netAction then self.netAction:forceComplete() end\n", to = "" },
    { name = "complete 回 true", file = "fix", from = "                return false\n", to = "                return true\n" },
    { name = "complete 不記診斷", file = "fix", from = "                logged(self)\n                return false\n", to = "                return false\n" },
    { name = "不看是不是物品就取類型", file = "fix", from = 'if instanceof(x, "InventoryItem") then', to = "if true then" },
    { name = "不寫類別", file = "fix", from = ' .. "(" .. class .. ")"', to = "" },
    { name = "來源與目的對調", file = "fix",
        from = "local src, dst = kind(self.drainable), kind(self.intoItem)", to = "local src, dst = kind(self.intoItem), kind(self.drainable)" },
    { name = "同組合不節流", file = "fix", from = "    if seen[key] then return end\n", to = "" },
    { name = "沒有組合上限", file = "fix", from = "    if kinds >= LOG_LIMIT then return end\n", to = "" },
    { name = "沒有上限說明", file = "fix", from = "(kinds == LOG_LIMIT and", to = "(false and" },
    { name = "取類型不包 pcall", file = "fix", from = "if not pcall(report, self) then", to = "if report(self) then" },
    { name = "MDFX_Guard 拆掉 isServer() 閘門", file = "guard",
        from = 'if type(isServer) == "function" and isServer() then', to = "if true then" },
    { name = "MDFX_Guard 拆掉冪等 marker", file = "guard", from = "if cls[marker] == cls[anchor] then", to = "if false then" },
}

local function mutate(m)
    local srcs = { fix = SOURCES.fix, guard = SOURCES.guard }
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
