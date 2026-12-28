-- MDFX_BuildingRenumber 離線自我檢查
-- 用法（repo 根目錄）: lua scripts/test_building_renumber.lua [--mutants]
--
-- Java 端用 Lua 照形狀模擬（42.23.0）：
--   * 每份地圖的建築從 0 編號（IsoMetaGrid.java:2295）；getRoomByID 以編號找 IsoBuilding（:398-407），先來的那棟占住編號
--   * BuildingRoomsEditor.Reset() 清掉編輯清單（:485-494）；applyChanges(true) 有待套用的編輯就套用，之後檢查編號、
--     每個不符印一行 ERROR、再依清單順序重新編號（:216-267、:269-323、:326-366）
--   * 引擎方法拋的例外不會傳回 Lua：訊息走 DebugType.General、錯誤計數加 2，清單最後一筆是整段 Java 堆疊（MethodCaller.java 的 logException）
--   * pcall 接到的 Lua 錯誤也讓錯誤計數加 2，清單最後一筆是 Lua 堆疊、不是錯誤內容（KahluaThread.java:878-886）
--   * applyChanges(false) 會碰還沒建立的畫面（BuildingRoomsEditor.java:250-261 的 !bLoading 分支）
--   * DebugType.General 的等級是 Off 時 ERROR 不印（DebugLogStream.isLogEnabled）；Lua 的 print 不受影響
-- 驗證：撞號的兩棟分得開、只在多人客戶端與兩份以上地圖時做、舊編輯不套用、ERROR 不印且等級一定還原、
--       引擎例外與 Lua 錯誤都有一行、log 內容、形狀不符、重複載入。
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local FIX = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_BuildingRenumber.lua"

local realPrint = print

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = { fix = readFile(FIX) }

-- ── 假 Java 端 ─────────────────────────────────────────────────────
local OFF, NORMAL = { "Off" }, { "General" }
local prints, handlers, engineLog, world

-- 一個大格：兩份地圖各兩棟，編號各自從 0 起算
local function newWorld(opts)
    local w = { buildings = {}, errors = 7, errorList = {}, clock = 1000, severity = NORMAL, calls = {}, edits = opts.staleEdits or 0, edited = 0 }
    for map = 1, opts.maps or 2 do
        for i = 0, 1 do w.buildings[#w.buildings + 1] = { id = i, name = "map" .. map .. "-" .. i } end
    end
    -- 進屋：回傳這棟的房間掛到的 IsoBuilding（以編號共用）
    local iso = {}
    function w.enter(index)
        local b = w.buildings[index]
        iso[b.id] = iso[b.id] or b.name
        return iso[b.id], b.name
    end
    return w
end

local function generalError(text)
    if world.severity ~= OFF then engineLog[#engineLog + 1] = text end
end

-- 兩筆依引擎寫入的先後
local function recordError(first, last)
    generalError(first)
    world.errors = world.errors + 2
    world.errorList[#world.errorList + 1] = first
    world.errorList[#world.errorList + 1] = last
end

local function resetEnv(opts)
    opts = opts or {}
    prints, handlers, engineLog = {}, {}, {}
    world = newWorld(opts)
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
        prints[#prints + 1] = table.concat(parts, " ")
    end
    Events = {}
    if not opts.noEvent then
        Events.OnLoadedMapZones = { Add = function(fn) handlers[#handlers + 1] = fn end }
    end
    LogSeverity = { Off = OFF, General = NORMAL }
    DebugType = { General = {
        getLogSeverity = function() return world.severity end,
        setLogSeverity = function(_, v) world.severity = v end,
    } }
    if opts.noSeverity then DebugType.General.getLogSeverity = nil end
    isClient = function() return opts.client ~= false end
    getTimestampMs = function() return world.clock end
    getLuaDebuggerErrorCount = function() return world.errors end
    getLuaDebuggerErrors = function()
        local list = world.errorList
        return { size = function() return #list end, get = function(_, i) return list[i + 1] end }
    end
    getLotDirectories = function()
        world.calls[#world.calls + 1] = "lots"
        return { size = function() return opts.maps or 2 end }
    end
    local editor = {}
    function editor:applyChanges(loading)
        world.calls[#world.calls + 1] = "apply:" .. tostring(loading)
        world.clock = world.clock + 290
        if opts.luaError then
            recordError("java.lang.RuntimeException: Object tried to call nil\r\n\tat zombie.X\r\n", "dumping Lua stack trace\n---\n")
            error("Object tried to call nil")
        end
        if opts.javaError or not loading then
            recordError("dumping Lua stack trace\n---\n", "java.lang.IllegalStateException: boom\r\n\tat zombie.X\r\n")
            return
        end
        world.edited = world.edited + world.edits
        for i, b in ipairs(world.buildings) do
            if b.id ~= i - 1 then generalError("buildingDef.ID=" .. b.id .. " expected=" .. (i - 1)) end
        end
        for i, b in ipairs(world.buildings) do b.id = i - 1 end
    end
    BuildingRoomsEditor = {
        Reset = function() world.calls[#world.calls + 1] = "reset"; world.edits = 0 end,
        getInstance = function() return editor end,
    }
    if opts.noEditor then BuildingRoomsEditor = nil end
    if opts.noErrorCount then getLuaDebuggerErrorCount = nil end
    if opts.noErrorList then getLuaDebuggerErrors = nil end
    if opts.noClock then getTimestampMs = nil end
    MDFX_BuildingRenumber = nil
end

local function fire()
    local errs = {}
    for _, fn in ipairs(handlers) do
        local ok, err = pcall(fn)
        if not ok then errs[#errs + 1] = tostring(err) end
    end
    return errs
end

local function printed(needle)
    local n = 0
    for i = 1, #prints do
        if prints[i]:find(needle, 1, true) then n = n + 1 end
    end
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
    local function loadFix()
        return pcall(function() assert(load(srcs.fix, "=MDFX_BuildingRenumber.lua"))() end)
    end
    local function session(opts)
        resetEnv(opts)
        loadFix()
        return fire()
    end
    -- 依序進每一棟，回傳掛到別棟的棟數
    local function wrongBuildings(order)
        local bad = 0
        for _, i in ipairs(order) do
            local got, want = world.enter(i)
            if got ~= want then bad = bad + 1 end
        end
        return bad
    end

    -- 0. 模擬本身：不修時後進的那棟掛錯，兩種順序都是
    resetEnv()
    check("0 原版：先進地圖一、地圖二的兩棟掛錯", wrongBuildings({ 1, 2, 3, 4 }) == 2)
    resetEnv()
    check("0 原版：順序反過來、地圖一的兩棟掛錯", wrongBuildings({ 3, 4, 1, 2 }) == 2)

    -- 1. 兩份地圖的多人客戶端
    local errs = session()
    check("1 四棟各自獨立", wrongBuildings({ 1, 2, 3, 4 }) == 0)
    check("1 先清編輯清單、再 applyChanges(true)、各一次", table.concat(world.calls, " ") == "lots reset apply:true", table.concat(world.calls, " "))
    check("1 引擎的 ERROR 一行都不印", #engineLog == 0, #engineLog)
    check("1 log 等級還原", world.severity == NORMAL)
    check("1 印一行：地圖數與毫秒", #prints == 1 and printed("[MinidoracatFixes] MDFX_BuildingRenumber renumbered the buildings of 2 maps in 290 ms") == 1,
        table.concat(prints, " | "))
    check("1 處理函式不拋錯", #errs == 0, table.concat(errs, " | "))
    session()
    check("1 順序反過來也各自獨立", wrongBuildings({ 3, 4, 1, 2 }) == 0)

    -- 2. 上一個世界留下的編輯不套用
    session({ staleEdits = 3 })
    check("2 舊編輯不套用、照樣重新編號", world.edited == 0 and wrongBuildings({ 1, 2, 3, 4 }) == 0, world.edited)

    -- 3. 單人與伺服器端：不碰
    session({ client = false })
    check("3 不是多人客戶端：零呼叫、零 log", #world.calls == 0 and #prints == 0, table.concat(world.calls, " "))

    -- 4. 只有一份地圖：不碰
    session({ maps = 1 })
    check("4 一份地圖：不重新編號、零 log", table.concat(world.calls, " ") == "lots" and #prints == 0, table.concat(world.calls, " "))

    -- 4b. 兩個資料夾但同一個大格沒有兩份檔（West Point, KY 帶出 Muldraugh, KY）：編號和原樣相同
    resetEnv({ maps = 2 })
    world.buildings = { { id = 0, name = "a" }, { id = 1, name = "b" }, { id = 2, name = "c" } }
    loadFix()
    fire()
    check("4b 沒有同號時編號不變", world.buildings[1].id == 0 and world.buildings[2].id == 1 and world.buildings[3].id == 2 and #engineLog == 0)

    -- 5. 引擎方法拋例外（不會傳回 Lua、訊息被關掉的等級蓋住）
    errs = session({ javaError = true })
    check("5 引擎例外：印一行、帶最後一筆錯誤內容", #prints == 1 and printed("could not renumber") == 1 and printed("IllegalStateException: boom") == 1,
        table.concat(prints, " | "))
    check("5 引擎例外：印出來沒有換行", not (prints[1] or "\n"):find("[\r\n]"))
    check("5 引擎例外：等級還原、處理函式不外拋", world.severity == NORMAL and #errs == 0)

    -- 6. Lua 端拋錯（方法不見了）
    errs = session({ luaError = true })
    check("6 Lua 錯誤：印一行、帶錯誤內容", #prints == 1 and printed("could not renumber") == 1 and printed("tried to call nil") == 1,
        table.concat(prints, " | "))
    check("6 Lua 錯誤：等級還原、處理函式不外拋", world.severity == NORMAL and #errs == 0, table.concat(errs, " | "))

    -- 7. 形狀
    for _, key in ipairs({ "noEvent", "noEditor", "noSeverity", "noErrorCount", "noErrorList", "noClock" }) do
        resetEnv({ [key] = true })
        local ok = loadFix()
        check("7 " .. key .. "：印 NOT installed、不登記、不拋錯", ok and printed("NOT installed") == 1 and #handlers == 0,
            table.concat(prints, " | "))
    end

    -- 8. 載入
    resetEnv()
    loadFix()
    loadFix()
    check("8 重複載入只登記一個處理函式", #handlers == 1, #handlers)
    check("8 載入當下不印、不呼叫引擎", #prints == 0 and #world.calls == 0)

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = true },
    { name = "不看是不是多人客戶端", from = "if not isClient() then return end", to = "" },
    { name = "一份地圖也做", from = "if maps < 2 then return end", to = "" },
    { name = "兩份地圖不做", from = "if maps < 2 then", to = "if maps < 3 then" },
    { name = "不清編輯清單", from = "    BuildingRoomsEditor.Reset()\n", to = "" },
    { name = "不是載入模式", from = "getInstance():applyChanges(true)", to = "getInstance():applyChanges(false)" },
    { name = "不關 log 等級", from = "general:setLogSeverity(LogSeverity.Off)", to = "" },
    { name = "不還原 log 等級", from = "general:setLogSeverity(severity)", to = "" },
    { name = "不包 pcall", from = "local ok, err = pcall(renumber)", to = "local ok, err = true, renumber()" },
    { name = "不看引擎錯誤計數", from = "if getLuaDebuggerErrorCount() == errors then", to = "if ok then" },
    { name = "Lua 錯誤也拿引擎清單最後一筆", from = "    if ok then\n        local list", to = "    if true then\n        local list" },
    { name = "整段堆疊都印", from = ":match(\"[^\\r\\n]*\")", to = "" },
    { name = "錯誤內容拿第一筆", from = "err = list:get(list:size() - 1)", to = "err = list:get(0)" },
    { name = "成功不印", from = "say(\"renumbered the buildings of \" .. maps .. \" maps in \" .. (getTimestampMs() - started) .. \" ms.\")", to = "" },
    { name = "拆形狀檢查", from = "    say(\"NOT installed: engine API shape changed; re-check docs/fixes.md.\")\n    return\n", to = "" },
    { name = "拆重複載入保護", from = "if MDFX_BuildingRenumber then return end\n", to = "" },
    { name = "不寫全域", from = "MDFX_BuildingRenumber = true", to = "" },
}

local function mutate(m)
    if m.whole then return { fix = "" } end
    local src = SOURCES.fix
    local s, e = src:find(m.from, 1, true)
    if not s then return nil, "pattern not found: " .. m.from end
    if src:find(m.from, e + 1, true) then return nil, "pattern not unique: " .. m.from end
    return { fix = src:sub(1, s - 1) .. m.to .. src:sub(e + 1) }
end

if arg and arg[1] == "--mutants" then
    local survived, broken = 0, 0
    local _, red = runSuite(SOURCES, true)
    print = realPrint
    if red > 0 then
        realPrint("未突變的套件就有 " .. red .. " 項紅，先修好再跑突變")
        os.exit(1)
    end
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
                realPrint("  BROKEN    " .. m.name .. " — 套件自己拋錯 " .. tostring(checks))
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
