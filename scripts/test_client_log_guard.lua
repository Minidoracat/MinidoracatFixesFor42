-- MDFX_ClientLogGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_client_log_guard.lua [--mutants]
-- 載入本機遊戲的原版 ISLogSystem.lua（PZ_HOME 可改路徑），判定都看最後寫進檔案的內容。
--
-- Java 端用 Lua 照 42.23.0 的形狀模擬：
--   * 事件的 Add／Remove（Event.java:81-125）：依序呼叫，Remove 拿掉相同的那支
--   * writeLog 與紀錄檔（LuaManager.java:9121、LoggerManager.java、ZLogger.java）
-- 驗證：
--   * 只在伺服器安裝、原版那支要是原版檔定義的、一行只寫一次、重複載入不重裝、欄位指到登記的那支
--   * 原版兩個檔照寫（沒改到的參數原表交給原版）；大小寫不同也進原版那個檔；伺服器自己的檔與不合格的名稱不寫；其他名稱加前綴
--   * 新檔名每人、全場有上限；內容一筆一行、過長截斷
--   * 行數與字數額度：用完不寫、隨時間回補、每人分開、Steam 重新連線不重算，沒有 SteamID 時以連線槽計；一個人一整天的總量有上限
--   * 只收 writeLog；拒絕記一行，每個連線與全場都有上限；自己出錯時不寫，原版的錯原樣外洩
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
    vanilla = readFile(PZ_HOME .. "/media/lua/shared/Logs/ISLogSystem.lua"),
    fix = readFile(S.SERVER_FIXES .. "MDFX_ClientLogGuard.lua"),
}

local function limit(name)
    return assert(tonumber(SOURCES.fix:match("%f[%w_]" .. name .. " = (%d+)")), name)
end
local function pair(names)
    local a, b = SOURCES.fix:match("local " .. names .. " = (%d+), (%d+)")
    return assert(tonumber(a), names), tonumber(b)
end
local NAME_MAX, NAMES_EACH, NAMES_TOTAL, TEXT_MAX = limit("NAME_MAX"), limit("NAMES_EACH"), limit("NAMES_TOTAL"), limit("TEXT_MAX")
local LOG_LIMIT, LOG_TOTAL = limit("LOG_LIMIT"), limit("LOG_TOTAL")
local LINE_BURST, LINES_PER_MINUTE = pair("LINE_BURST, LINES_PER_MINUTE")
local CHAR_BURST, CHARS_PER_HOUR = pair("CHAR_BURST, CHARS_PER_HOUR")
local LINE_CHARS = limit("LINE_CHARS")
local VANILLA_PATH = "C:\\Game\\media\\lua\\shared\\Logs\\ISLogSystem.lua"

local realPcall = pcall
local W -- 這一輪的假世界

local function reset(srcs, opts)
    opts = opts or {}
    S.reset({ server = opts.server })
    W = { now = 5000000, files = {}, loggers = {}, opens = {}, callbacks = {}, badCalls = 0, path = opts.path or VANILLA_PATH }
    Events.OnClientCommand = {
        Add = function(fn) W.callbacks[#W.callbacks + 1] = fn end,
        Remove = function(fn)
            for i = 1, #W.callbacks do
                if W.callbacks[i] == fn then table.remove(W.callbacks, i) return end
            end
        end,
    }
    GameTime = { getServerTimeMills = function() return W.now end }
    isClient = function() return not S.onServer end
    getCurrentUserSteamID = function() return "0" end
    getFilenameOfClosure = function(fn)
        if type(fn) ~= "function" then W.badCalls = W.badCalls + 1 error("expected a closure") end
        return fn == W.vanilla and W.path or "C:/Zomboid/mods/Other/42/media/lua/shared/Other.lua"
    end
    writeLog = function(name, text)
        assert(type(name) == "string" and type(text) == "string", "writeLog takes two strings")
        name = name:gsub('[\\/:*?"<>|%c]', "_"):gsub("[.%s]+$", "") -- FileName.sanitize
        if name == "" then name = "_" end
        local file = string.lower(name)
        if not W.loggers[name] then
            W.loggers[name] = true
            W.files[file], W.opens[file] = { size = 0, lines = {} }, (W.opens[file] or 0) + 1
        end
        if text == "" then S.prints[#S.prints + 1] = "engine error" return end
        text = text:gsub("\n$", "")
        local f = W.files[file]
        for line in (text .. "\n"):gmatch("(.-)\r?\n") do f.lines[#f.lines + 1] = line end
        f.size = f.size + 28 + #text * 3 -- 最壞情況：每個字 3 個位元組
        if f.size >= 10001 * 1024 then W.files[file], W.opens[file] = { size = 0, lines = {} }, W.opens[file] + 1 end
    end
    pcall = function(fn, ...) -- 引擎會把 pcall 接住的錯也記進錯誤清單，所以連試都不該試
        if type(fn) ~= "function" then W.badCalls = W.badCalls + 1 end
        return realPcall(fn, ...)
    end
    MDFX_ClientLogGuard, ISLogSystem = nil, nil
    assert(load(srcs.vanilla, "=ISLogSystem.lua"))()
    if opts.server == false then W.callbacks[1] = ISLogSystem.OnClientCommand end
    W.vanilla = ISLogSystem.OnClientCommand
    if opts.before then opts.before() end
    if srcs.fix ~= "" then assert(load(srcs.fix, "=MDFX_ClientLogGuard.lua"))() end
end

local function newPlayer(name, id, steam)
    local p = { name = name, id = id, steam = steam or 0 }
    function p:getUsername() return self.name end
    function p:getOnlineID() return self.id end
    function p:getSteamID() return self.steam end
    return p
end

local function fire(player, command, args, module)
    for i = 1, #W.callbacks do W.callbacks[i](module or "ISLogSystem", command, player, args) end
end
local function send(player, name, text)
    fire(player, "writeLog", { loggerName = name, logText = text })
end
local function lines(name)
    local f = W.files[string.lower(name)]
    return f and f.lines or {}
end
local function fileCount()
    local n = 0
    for _ in pairs(W.files) do n = n + 1 end
    return n
end
local function denials()
    return S.printCount("MDFX_ClientLogGuard denied")
end

local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label, (not cond and detail) and ("  — " .. tostring(detail)) or ""))
        end
    end
    local STEAM = 76561198000000000

    -- ── 安裝 ──
    reset(srcs)
    local a = newPlayer("Alice", 4, STEAM)
    check("裝好會印 installed", S.printCount("MDFX_ClientLogGuard installed.") == 1)
    check("只剩一支分派器", #W.callbacks == 1, #W.callbacks)
    check("全域欄位指到登記的那支，別的 MOD 照原本寫法 Remove 得掉", ISLogSystem.OnClientCommand == W.callbacks[1])
    send(a, "PerkLog", "[1][Alice][Login]")
    check("一行只寫一次", #lines("PerkLog") == 1 and lines("PerkLog")[1] == "[1][Alice][Login]", #lines("PerkLog"))
    local before = #W.callbacks
    assert(load(srcs.fix, "=again"))()
    check("重複載入不重裝", #W.callbacks == before and S.printCount("MDFX_ClientLogGuard") == 1)

    reset(srcs, { server = false })
    check("客戶端與單人不安裝", #W.callbacks == 1 and W.callbacks[1] == W.vanilla and not S.printed("MDFX_ClientLogGuard"))

    reset(srcs, { path = "C:/Zomboid/mods/X/42/media/lua/shared/Logs/ISLogSystem.lua" })
    send(a, "PerkLog", "x")
    check("原版檔被 MOD 蓋掉：NOT installed、照樣只寫一次", S.printed("NOT installed") and #lines("PerkLog") == 1)
    reset(srcs, { path = "C:/Game/media/lua/shared/Other/Other.lua" })
    check("不是原版檔定義的：NOT installed", S.printed("NOT installed") and W.callbacks[1] == W.vanilla)
    reset(srcs, { before = function() ISLogSystem = nil end })
    check("原版表不見：NOT installed、不丟錯", S.printed("NOT installed") and W.badCalls == 0, W.badCalls)
    reset(srcs, { before = function() getFilenameOfClosure = nil end })
    check("引擎查不到函式出處：NOT installed、不丟錯", S.printed("NOT installed") and W.callbacks[1] == W.vanilla and W.badCalls == 0, W.badCalls)
    reset(srcs, { before = function() Events.OnClientCommand.Remove = nil end })
    check("引擎沒有 Remove：NOT installed", S.printed("NOT installed") and #W.callbacks == 1)

    reset(srcs, { before = function() GameTime.getServerTimeMills = nil end })
    check("引擎沒有伺服器時鐘：NOT installed", S.printed("NOT installed") and W.callbacks[1] == W.vanilla)

    -- ── 原版的紀錄 ──
    reset(srcs)
    local got
    local vanillaWrite = ISLogSystem.writeLog
    ISLogSystem.writeLog = function(player, packet) got = packet return vanillaWrite(player, packet) end
    local packet = { loggerName = "ClientActionLog", logText = "[1][ISEnterVehicle][Alice][1,2,0]", extra = 1 }
    fire(a, "writeLog", packet)
    check("沒改到的參數原表交給原版（別的 MOD 包的 writeLog 照樣收得到）", got == packet)
    check("ClientActionLog 照寫", lines("ClientActionLog")[1] == packet.logText)
    send(a, "PerkLog", "[1][Alice][1,2,0][木工=3][小明]")
    check("非 ASCII 內容照寫", lines("PerkLog")[1] == "[1][Alice][1,2,0][木工=3][小明]")
    send(a, "PerkLog", "tail\n")
    check("結尾的換行和原版一樣去掉", lines("PerkLog")[2] == "tail" and #lines("PerkLog") == 2)
    check("沒有拒絕", denials() == 0 and MDFX_ClientLogGuard.denied == 0)
    fire(a, "anything", { x = 1 }, "OtherModule")
    check("其他模組的指令不管", MDFX_ClientLogGuard.denied == 0)

    -- ── 檔名 ──
    reset(srcs)
    send(a, "PerkLog", "genuine")
    send(a, "perklog", "variant")
    send(a, "PERKLOG", "variant2")
    check("大小寫不同也寫進原版那個檔", W.opens.perklog == 1 and #lines("PerkLog") == 3, W.opens.perklog)
    writeLog("user", "server line")
    writeLog("ServerMod", "server mod line")
    local names = { "user", "USER", "cmd", "admin", "Admin", "chat", "item", "map", "pvp", "connections", "checksum", "checksum-123", "CheckSum-1",
        "DebugLog-server", "debuglog-SERVER", "DebugLog" }
    for i = 1, #names do send(newPlayer("p" .. i, i, STEAM + i * 1000), names[i], "forged") end
    check("伺服器自己的檔都不寫", #lines("user") == 1 and fileCount() == 3, fileCount())
    check("每筆都記一行", denials() == #names, denials())
    check("寫出原因與檔名", S.printed('denied server file "USER" player="p2" onlineID=2 steamid~'))
    send(a, "ServerMod", "client line")
    send(a, "servermod", "client line 2")
    check("伺服器端 MOD 的檔不受影響，客戶端的另外放", #lines("ServerMod") == 1 and W.opens.servermod == 1
        and #lines("FromClient_ServerMod") == 2 and W.opens.fromclient_servermod == 1)
    reset(srcs)
    local bad = { "", "../user", "a.", "a ", ". .", "a/b", "a\\b", "a:b", "a*b", "a?b", 'a"b', "a<b", "a>b", "a|b", "a\nb", "a\0b", "a%b", "日誌",
        "ＵＳＥＲ", string.rep("n", NAME_MAX + 1) }
    for i = 1, #bad do send(newPlayer("p" .. i, i, STEAM + i * 1000), bad[i], "x") end
    check("不合格的名稱都不寫、各記一行", fileCount() == 0 and denials() == #bad, fileCount() .. "/" .. denials())
    check("記的檔名去掉控制字元", S.printed('denied bad file name "a?b"') and not S.printed("a\nb"))
    local good = { "a", "My Mod.log-2_x", string.rep("n", NAME_MAX) }
    for i = 1, #good do send(newPlayer("q" .. i, 100 + i, STEAM - i * 1000), good[i], "x") end
    check("一般名稱照寫", #lines("FromClient_a") == 1 and #lines("FromClient_My Mod.log-2_x") == 1 and #lines("FromClient_" .. good[3]) == 1)

    -- ── 新檔名的數量 ──
    reset(srcs)
    for i = 1, NAMES_EACH + 3 do send(a, "File" .. i, "x") end
    check("每人能開的新檔有上限", fileCount() == NAMES_EACH and MDFX_ClientLogGuard.files == NAMES_EACH, fileCount())
    send(a, "FILE1", "again")
    send(a, "PerkLog", "x")
    check("到了上限，開過的和原版的檔照寫", #lines("FromClient_File1") == 2 and #lines("PerkLog") == 1)
    local b = newPlayer("Bob", 8, STEAM + 160)
    send(b, "File2", "bob")
    for i = 1, NAMES_EACH + 1 do send(b, "BobFile" .. i, "x") end
    check("別人開過的檔不佔名額，名額各算各的", #lines("FromClient_File2") == 2 and #lines("FromClient_BobFile" .. NAMES_EACH) == 1
        and #lines("FromClient_BobFile" .. (NAMES_EACH + 1)) == 0)
    for i = 1, NAMES_TOTAL * 2 do send(newPlayer("n" .. i, i, STEAM + 1000 * i), "Total" .. i, "x") end
    check("全場的新檔有上限", MDFX_ClientLogGuard.files == NAMES_TOTAL and fileCount() == NAMES_TOTAL + 1, fileCount())
    reset(srcs)
    for i = 1, LINE_BURST do send(a, "PerkLog", "x") end
    send(a, "Late", "x")
    check("沒寫成的那行不佔新檔名", MDFX_ClientLogGuard.files == 0 and fileCount() == 1)
    W.now = W.now + 60000
    for i = 1, NAMES_EACH + 1 do send(a, "After" .. i, "x") end
    check("行數補回來後，自己的新檔名額都還在", MDFX_ClientLogGuard.files == NAMES_EACH, MDFX_ClientLogGuard.files)

    -- ── 內容 ──
    reset(srcs)
    send(a, "PerkLog", "one\ntwo\r\nthree")
    check("一筆就是一行", #lines("PerkLog") == 1 and lines("PerkLog")[1] == "one two  three", lines("PerkLog")[1])
    send(a, "PerkLog", "four\n\n")
    check("結尾連續換行也只有一行", #lines("PerkLog") == 2)
    send(a, "PerkLog", string.rep("x", TEXT_MAX))
    check("剛好到上限不截", lines("PerkLog")[3] == string.rep("x", TEXT_MAX))
    send(a, "ClientActionLog", string.rep("x", TEXT_MAX) .. "\n")
    check("結尾的換行不算長度", lines("ClientActionLog")[1] == string.rep("x", TEXT_MAX) and MDFX_ClientLogGuard.cut == 0)
    send(a, "PerkLog", string.rep("x", TEXT_MAX + 5))
    check("過長的截斷並註明", #lines("PerkLog")[4] == TEXT_MAX and lines("PerkLog")[4]:find("^x+ %[truncated%]$") and MDFX_ClientLogGuard.cut == 1)
    local byte = string.byte -- 遊戲的字串一格是一個 UTF-16 單位，表情符號占兩格；這裡用 \237、\238 代表前後半格
    string.byte = function(s, i) local c = byte(s, i) return c == 237 and 0xD83D or c == 238 and 0xDE42 or c end
    send(a, "PerkLog", string.rep("x", TEXT_MAX - 13) .. "\237\238" .. string.rep("x", 12))
    send(a, "PerkLog", string.rep("x", TEXT_MAX - 14) .. "\237\238" .. string.rep("x", 13))
    string.byte = byte
    check("截斷不把表情符號切成一半", not lines("PerkLog")[5]:find("\237") and #lines("PerkLog")[5] == TEXT_MAX - 1
        and lines("PerkLog")[6]:find("\237\238 %[truncated%]$"))
    local clean = #lines("PerkLog")
    for _, args in ipairs({ { loggerName = "PerkLog" }, { logText = "x" }, { loggerName = "PerkLog", logText = 5 }, { loggerName = {}, logText = "x" },
        { loggerName = "PerkLog", logText = "" }, { loggerName = "PerkLog", logText = "\n" }, {} }) do
        fire(a, "writeLog", args)
    end
    fire(a, "writeLog", nil)
    fire(a, "writeLog", "text")
    check("沒有檔名時記 nil", S.printed('denied bad arguments "nil"') and not S.printed('"false"'))
    check("壞參數都不寫、不丟錯、各記一行", #lines("PerkLog") == clean and denials() == 9 and not S.printed("engine error")
        and not S.printed("check failed"), denials())

    -- ── 用量 ──
    reset(srcs)
    for _ = 1, LINE_BURST + 50 do send(a, "ClientActionLog", "x") end
    check("行數額度用完就不寫", #lines("ClientActionLog") == LINE_BURST, #lines("ClientActionLog"))
    check("原因是行數", S.printed('denied too many lines "ClientActionLog"'))
    send(b, "ClientActionLog", "bob")
    check("別人的額度另算", #lines("ClientActionLog") == LINE_BURST + 1)
    send(newPlayer("Alice2", 12, STEAM), "ClientActionLog", "again")
    check("Steam 重新連線、改名都不重算", #lines("ClientActionLog") == LINE_BURST + 1)
    W.now = W.now + 60000
    for _ = 1, LINES_PER_MINUTE + 50 do send(a, "ClientActionLog", "y") end
    check("一分鐘後補回的行數", #lines("ClientActionLog") == LINE_BURST + 1 + LINES_PER_MINUTE, #lines("ClientActionLog"))
    W.now = W.now + 86400000
    for _ = 1, LINE_BURST + 50 do send(a, "ClientActionLog", "z") end
    check("放再久也只補到上限", #lines("ClientActionLog") == 2 * LINE_BURST + 1 + LINES_PER_MINUTE)
    local wrote = #lines("ClientActionLog")
    W.now = W.now + 30000
    for _ = 1, LINES_PER_MINUTE do send(a, "ClientActionLog", "h") end
    check("半分鐘只補回一半", #lines("ClientActionLog") == wrote + LINES_PER_MINUTE / 2, #lines("ClientActionLog") - wrote)
    wrote = #lines("ClientActionLog")
    for _, ms in ipairs({ 70, 20, 10 }) do
        W.now = W.now + ms
        send(a, "ClientActionLog", "t")
    end
    check("補滿一行的時間分幾次算也一樣", #lines("ClientActionLog") == wrote + 1)

    reset(srcs)
    for _ = 1, LINE_BURST do send(newPlayer("Same", 4), "PerkLog", "x") end
    send(newPlayer("Renamed", 4), "PerkLog", "x")
    send(newPlayer("Second", 7), "PerkLog", "x")
    check("沒有 SteamID：同一條連線共用一份，換名稱不重算", #lines("PerkLog") == LINE_BURST and denials() == 2, #lines("PerkLog"))
    send(newPlayer("Same", 8), "PerkLog", "y")
    check("沒有 SteamID：別的連線另算", #lines("PerkLog") == LINE_BURST + 1)

    reset(srcs)
    local long = string.rep("x", TEXT_MAX)
    local fits = math.floor(CHAR_BURST / (TEXT_MAX + LINE_CHARS))
    for _ = 1, fits + 3 do send(a, "PerkLog", long) end
    check("字數額度用完就不寫", #lines("PerkLog") == fits and S.printed('denied too much text "PerkLog"'), #lines("PerkLog"))
    W.now = W.now + 3600000
    for _ = 1, fits do send(a, "PerkLog", long) end
    local left = CHAR_BURST - fits * (TEXT_MAX + LINE_CHARS) + CHARS_PER_HOUR
    check("一小時後補回的字數", #lines("PerkLog") == fits + math.floor(left / (TEXT_MAX + LINE_CHARS)), #lines("PerkLog"))
    wrote = #lines("PerkLog")
    W.now = W.now + 86400000
    for _ = 1, fits + 3 do send(a, "PerkLog", long) end
    check("字數放再久也只補到上限", #lines("PerkLog") == wrote + fits, #lines("PerkLog") - wrote)

    -- 行數快用完、字數先用完：之後的長行被拒
    reset(srcs)
    for _ = 1, LINE_BURST - fits - 5 do send(a, "PerkLog", "x") end
    for _ = 1, fits do send(a, "PerkLog", long) end
    local refused = denials()
    for _ = 1, 3 do send(a, "NoRoom", long .. "x") end
    check("字數不夠時不佔新檔名、不算截斷", refused > 0 and denials() == refused + 3 and fileCount() == 1
        and MDFX_ClientLogGuard.files == 0 and MDFX_ClientLogGuard.cut == 0, denials())
    for _ = 1, 20 do send(a, "PerkLog", "x") end
    check("字數不夠時不扣行數", #lines("PerkLog") == LINE_BURST and S.printed("denied too many lines"), #lines("PerkLog"))
    W.now = W.now + 60000
    for i = 1, NAMES_EACH + 1 do send(a, "After" .. i, "x") end
    check("字數補回來後，自己的新檔名額都還在", MDFX_ClientLogGuard.files == NAMES_EACH, MDFX_ClientLogGuard.files)

    reset(srcs)
    for _ = 1, fits do send(a, "PerkLog", long) end
    send(a, "PerkLog", string.rep("x", CHAR_BURST - fits * (TEXT_MAX + LINE_CHARS) - LINE_CHARS)) -- 剛好用完
    local wait = math.ceil((1 + LINE_CHARS) * 3600000 / CHARS_PER_HOUR) -- 補回一行一個字要幾毫秒
    W.now = W.now + wait - 1
    send(a, "PerkLog", "x")
    local early = #lines("PerkLog")
    W.now = W.now + 1
    send(a, "PerkLog", "x")
    check("字數分幾次回補也一樣", early == fits + 1 and #lines("PerkLog") == fits + 2, early .. "/" .. #lines("PerkLog"))

    reset(srcs)
    send(b, "PerkLog", "genuine")
    for _ = 1, 24 * 60 do
        for _ = 1, 3 do send(a, "PerkLog", long) end
        W.now = W.now + 60000
    end
    check("一個人寫滿一整天，檔案仍在大小上限內", W.opens.perklog == 1 and lines("PerkLog")[1] == "genuine", W.opens.perklog)

    -- ── 只收 writeLog ──
    reset(srcs)
    local called = 0
    ISLogSystem.other = function() called = called + 1 end
    fire(a, "other", {})
    fire(a, "noSuchCommand\nfake", {})
    fire(a, "WriteLog", { loggerName = "PerkLog", logText = "x" })
    check("其他指令不執行，也不走原版的錯誤訊息", called == 0 and fileCount() == 0 and not S.printed("aborted function call"))
    check("各記一行、去掉換行", denials() == 3 and S.printed('denied command "noSuchCommand?fake"') and not S.printed("\n"))

    -- ── 拒絕紀錄的上限 ──
    reset(srcs)
    for _ = 1, LOG_LIMIT + 30 do send(a, "user", string.rep("S", 40)) end
    check("每個連線的拒絕行有上限，另加一行提示", denials() == LOG_LIMIT and S.printCount("reached LOG_LIMIT") == 1, denials())
    check("不印內容", not S.printed("SSSS"))
    check("計數照算", MDFX_ClientLogGuard.denied == LOG_LIMIT + 30)
    for i = 1, LOG_TOTAL do
        for _ = 1, 2 do send(newPlayer("new" .. i, i), "user", "x") end
    end
    check("全場的拒絕行有上限，另加一行提示", #S.prints == LOG_TOTAL + 2 and S.printCount("reached LOG_TOTAL") == 1, #S.prints)
    send(b, "PerkLog", "x")
    check("到了上限，正常的照寫", #lines("PerkLog") == 1)

    -- ── 出錯時 ──
    reset(srcs)
    local broken = newPlayer("Broken", 3, STEAM)
    broken.getSteamID = function() error("no id") end
    local ok = pcall(function() for _ = 1, 3 do send(broken, "PerkLog", "x") end end)
    check("自己的檢查出錯：不丟錯、不寫、各印一次", ok and #lines("PerkLog") == 0 and S.printCount("check failed (") == 1
        and S.printCount("could not log a rejection") == 1)
    ISLogSystem.writeLog = function() error("vanilla boom") end
    local passed, err = pcall(send, a, "PerkLog", "x")
    check("原版的錯原樣外洩", not passed and tostring(err):find("vanilla boom", 1, true) ~= nil)

    return checks, failures
end

local MUTANTS = {
    { name = "不載入修正", whole = true },
    { name = "拆掉重複載入防護", from = "if MDFX_ClientLogGuard then return end", to = "" },
    { name = "拆掉伺服器閘門", from = 'if not (type(isServer) == "function" and isServer()) then return end', to = "" },
    { name = "不拿掉原版那支", from = "event.Remove(vanilla)", to = "" },
    { name = "欄位不換", from = "ISLogSystem.OnClientCommand = dispatch", to = "" },
    { name = "不排除 MOD 蓋掉的原版檔", from = ' or string.find(file, "/mods/", 1, true)', to = "" },
    { name = "不看是不是原版檔", from = "or string.sub(file, -#VANILLA_LUA) ~= VANILLA_LUA", to = "" },
    { name = "不看引擎有沒有函式出處", from = 'type(getFilenameOfClosure) == "function" and ', to = "" },
    { name = "不看原版那支是不是函式", from = ' and type(vanilla) == "function" then', to = " then" },
    { name = "不查引擎有沒有 Remove", from = "event.Remove and GameTime", to = "GameTime" },
    { name = "不查引擎的時鐘", from = "GameTime and GameTime.getServerTimeMills) or", to = "true) or" },
    { name = "指令不限", from = "if command == WRITE then", to = "if true then" },
    { name = "不驗參數表", from = 'if type(args) ~= "table" then return nil, "bad arguments" end', to = "" },
    { name = "不驗欄位型別", from = 'if type(name) ~= "string" or type(text) ~= "string" then', to = "if false then" },
    { name = "不限檔名長度", from = "#name > NAME_MAX or ", to = "" },
    { name = "不限檔名字元", from = ' or not string.find(name, "^[A-Za-z0-9 _.%-]*[A-Za-z0-9_%-]$")', to = "" },
    { name = "結尾可以是點或空白", from = '*[A-Za-z0-9_%-]$', to = "+$" },
    { name = "比對分大小寫", from = "local key = string.lower(name)", to = "local key = name" },
    { name = "不擋伺服器自己的檔", from = "if SERVER_FILES[key] or", to = "if" },
    { name = "不擋 checksum-", from = ' or string.sub(key, 1, 9) == "checksum-"', to = "" },
    { name = "不去結尾換行", from = 'if string.sub(text, -1) == "\\n" then text = string.sub(text, 1, -2) end', to = "" },
    { name = "不擋空字串", from = 'if text == "" then return nil, "bad arguments" end', to = "" },
    { name = "不換掉換行", from = 'if string.find(text, "%c") then', to = "if false then" },
    { name = "不截斷", from = "local long = #text > TEXT_MAX", to = "local long = false" },
    { name = "剛好到上限也截", from = "local long = #text > TEXT_MAX", to = "local long = #text >= TEXT_MAX" },
    { name = "截斷標記不算在上限內", from = "TEXT_MAX - #CUT", to = "TEXT_MAX" },
    { name = "不限每人新檔", from = "a.names >= NAMES_EACH or ", to = "" },
    { name = "不限全場新檔", from = " or G.files >= NAMES_TOTAL", to = "" },
    { name = "不加前綴", from = "target = PREFIX .. name", to = "target = name" },
    { name = "同名不同寫法另開", from = "opened[key] = target", to = "" },
    { name = "原版檔不換回原版寫法", from = "local target = VANILLA_FILES[key] or", to = "local target = VANILLA_FILES[key] and name or" },
    { name = "原版檔當成新檔", from = "local target = VANILLA_FILES[key] or opened[key]", to = "local target = opened[key]" },
    { name = "不限行數", from = 'if a.lines < MINUTE then return nil, "too many lines" end', to = "" },
    { name = "不限字數", from = 'if a.chars < cost then return nil, "too much text" end', to = "" },
    { name = "行數不扣", from = "a.lines, a.chars = a.lines - MINUTE, a.chars - cost", to = "a.chars = a.chars - cost" },
    { name = "字數不扣", from = "a.lines, a.chars = a.lines - MINUTE, a.chars - cost", to = "a.lines = a.lines - MINUTE" },
    { name = "別人開過的檔也佔名額", from = "    a.lines, a.chars = a.lines - MINUTE,", to = "    if opened[key] then a.names = a.names + 1 end\n    a.lines, a.chars = a.lines - MINUTE," },
    { name = "行數不回補", from = "passed * LINES_PER_MINUTE", to = "0" },
    { name = "行數回補快十倍", from = "passed * LINES_PER_MINUTE", to = "passed * LINES_PER_MINUTE * 10" },
    { name = "字數不回補", from = "passed * CHARS_PER_HOUR", to = "0" },
    { name = "行數補過頭", from = "a.lines = math.min(LINE_BURST * MINUTE, a.lines + passed * LINES_PER_MINUTE)", to = "a.lines = a.lines + passed * LINES_PER_MINUTE" },
    { name = "字數補過頭", from = "a.chars = math.min(CHAR_BURST * HOUR, a.chars + passed * CHARS_PER_HOUR)", to = "a.chars = a.chars + passed * CHARS_PER_HOUR" },
    { name = "用小數記帳", from = "a.lines + passed * LINES_PER_MINUTE", to = "(a.lines / MINUTE + passed * LINES_PER_MINUTE / MINUTE) * MINUTE" },
    { name = "字數回補快十倍", from = "passed * CHARS_PER_HOUR", to = "passed * CHARS_PER_HOUR * 10" },
    { name = "不記上次時間", from = "    a.at = now\n", to = "" },
    { name = "全場共用一份額度", from = "local key = MDFX_Guard.steamText(player)", to = 'local key = "all"' },
    { name = "Steam 也以連線槽計", from = 'if key == "none" then', to = "if true then" },
    { name = "沒有 SteamID 的共用一份", from = 'key = "slot" .. tostring(id - id % 4)', to = 'key = "slot"' },
    { name = "分割畫面各算一份", from = "tostring(id - id % 4)", to = "tostring(id)" },
    { name = "名稱當身分", from = "tostring(id - id % 4)", to = "tostring(id - id % 4) .. player:getUsername()" },
    { name = "字數不夠也佔新檔名", from = 'if a.chars < cost then return',
        to = "if a.chars < cost then if target == nil then a.names, G.files = a.names + 1, G.files + 1 end return" },
    { name = "行數不夠也佔新檔名", from = 'if a.lines < MINUTE then return',
        to = "if a.lines < MINUTE then if target == nil then a.names, G.files = a.names + 1, G.files + 1 end return" },
    { name = "字數不夠只扣自己的名額", from = 'if a.chars < cost then return', to = "if a.chars < cost then if target == nil then a.names = a.names + 1 end return" },
    { name = "行數不夠只扣自己的名額", from = 'if a.lines < MINUTE then return', to = "if a.lines < MINUTE then if target == nil then a.names = a.names + 1 end return" },
    { name = "字數不夠也算截斷", from = 'if a.chars < cost then return', to = "if a.chars < cost then if long then G.cut = G.cut + 1 end return" },
    { name = "字數不夠也扣行數", from = 'if a.chars < cost then return', to = "if a.chars < cost then a.lines = a.lines - MINUTE return" },
    { name = "先截斷再去結尾換行", from = 'if string.sub(text, -1) == "\\n" then', to = 'if #text <= TEXT_MAX and string.sub(text, -1) == "\\n" then' },
    { name = "沒有檔名時記 false", from = "args.loggerName or nil", to = "args.loggerName" },
    { name = "後半格也退一格", from = "last <= 56319", to = "last <= 57343" },
    { name = "字數每次取整", from = "passed * CHARS_PER_HOUR", to = "math.floor(passed * CHARS_PER_HOUR / HOUR) * HOUR" },
    { name = "截斷時切開表情符號", from = "keep = keep - 1", to = "" },
    { name = "一律另建參數表", from = "if target == name and text == args.logText then return args end", to = "" },
    { name = "改過的也交原表", from = "if target == name and text == args.logText then return args end", to = "do return args end" },
    { name = "拒絕行不限每連線", from = "if n == nil then return end", to = 'if n == nil then n, who = 1, "x" end' },
    { name = "拒絕行不限全場", from = "if logged >= LOG_TOTAL then return end", to = "" },
    { name = "記的字不清", from = "MDFX_Guard.clipTo(what, 48)", to = "tostring(what)" },
    { name = "檢查不包 pcall", from = "ok, packet, why = pcall(check, player, args)", to = "ok, packet, why = true, check(player, args)" },
    { name = "檢查出錯照寫", from = 'packet, why = nil, "check failed"', to = "packet = args" },
    { name = "記錄不包 pcall", from = "local noted, err = pcall(note, player, why, what)", to = "local noted, err = true, note(player, why, what)" },
    { name = "吞掉原版的錯", from = "if packet then return vanilla(module, command, player, packet) end",
        to = "if packet then pcall(vanilla, module, command, player, packet) return end" },
}

local function mutate(m)
    if m.whole then return { vanilla = SOURCES.vanilla, fix = "" } end
    local s, e = SOURCES.fix:find(m.from, 1, true)
    if not s then return nil, "pattern not found" end
    if SOURCES.fix:find(m.from, e + 1, true) then return nil, "pattern not unique" end
    return { vanilla = SOURCES.vanilla, fix = SOURCES.fix:sub(1, s - 1) .. m.to .. SOURCES.fix:sub(e + 1) }
end

if arg and arg[1] == "--mutants" then
    local _, base = runSuite(SOURCES, true)
    print = realPrint
    if base > 0 then realPrint("baseline has " .. base .. " failed checks") os.exit(1) end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if srcs and not load(srcs.fix) then srcs, why = nil, "mutant does not compile" end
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
