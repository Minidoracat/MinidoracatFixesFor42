--[[
MDFX_ClientLogGuard — 強化多人伺服器對客戶端送來的紀錄的驗證（42.23.0 核對）

【缺陷】多人遊戲的動作紀錄（ClientActionLog）與技能紀錄（PerkLog）由客戶端送來、伺服器寫檔（media/lua/shared/Logs/ISLogSystem.lua:75-92），
原版伺服器對它們的驗證不完整。
【後果】伺服器的紀錄檔不可靠。
細節屬攻擊面分析，依家族保密規則只寫在本機知識庫（fixes-dev 的 references/server-commands.md）。

【本補丁】只在多人伺服器生效；通過的照樣交給原版分派器寫。
- 掛點：原版 shared/ 檔已經登記 ISLogSystem.OnClientCommand（:94），MDFX_Guard.screenCommands 只攔之後才登記的 server/ 檔，用不上；
  改成先登記包裝、再移除原版那支。原版那支要是原版檔定義的才裝，否則 Remove 拿不掉、同一行會寫兩次。
- 指令只收 writeLog；參數要是表，檔名與內容要是字串。
- 檔名只收 ASCII 英數、空白、底線、點、連字號，1～NAME_MAX 字，結尾不能是點或空白。
  - ClientActionLog、PerkLog 照寫，大小寫寫法不同時一律用原版的寫法。
  - 伺服器自己的檔（SERVER_FILES）拒絕。
  - 其他名稱寫到 FromClient_<名稱>：伺服器端 MOD 的檔名沒有清單可查，分開放就不會混在一起。新名稱每人、全場各有上限。
- 內容：換行與其他控制字元改成空白，一筆就是一行；超過 TEXT_MAX 字截斷並在結尾註明。
- 用量：每人各有行數與字數兩個額度，隨時間回補，用完的那一行不寫。「每人」在 Steam 伺服器是 SteamID，重新連線不會重算；
  沒有 SteamID 時是連線槽。
- 拒絕記一行，每個連線最多 LOG_LIMIT 行、全場最多 LOG_TOTAL 行；不印內容。
- 自己的檢查包在 pcall 裡，出錯時不寫（印一次）；原版的錯誤原樣外洩。

【上限怎麼定】2026-12-23 依一台多人伺服器兩週的紀錄（數字在本機知識庫）
- 平常最長的一行、最忙的人用掉的行數與字數，各留 7.6、6.2、15 倍；自訂檔名平常沒有人用到，只留少量給需要的 MOD。
- 伺服器把搬物品也列入 ClientActionLogs 時，測試機用程式連續搬 1 分鐘寫 596 行，沒用完（一直維持這個速率，推算約 7 分鐘會先用完字數）。

【已知限制】
- 內容由客戶端產生，伺服器沒辦法核對；這裡只管寫到哪個檔、寫多少。
- 別的 MOD 蓋掉原版 ISLogSystem.lua 或換掉 ISLogSystem.OnClientCommand 時不安裝（印 NOT installed）；別的 MOD 自己登記的 OnClientCommand 不經過這裡。
- 額度用完時 ClientActionLog、PerkLog 也不寫。額度是每人各自算，不是整個檔案的上限。
- 沒有 SteamID 時，下一個用同一個連線槽的人接著用剩下的額度。

【退場條件】官方讓伺服器自己限制客戶端能寫的檔名與用量。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`。
]]

if MDFX_ClientLogGuard then return end
if not (type(isServer) == "function" and isServer()) then return end

local MODULE, WRITE = "ISLogSystem", "writeLog"
local VANILLA_LUA = "/media/lua/shared/logs/islogsystem.lua"
local PREFIX = "FromClient_"
local NAME_MAX = 64          -- 字
local NAMES_EACH = 3         -- 每人每次開機能開幾個新檔
local NAMES_TOTAL = 20       -- 全場每次開機
local TEXT_MAX = 4096        -- 字，含截斷標記
local CUT = " [truncated]"
local LINE_BURST, LINES_PER_MINUTE = 600, 600
local CHAR_BURST, CHARS_PER_HOUR = 500000, 100000
local MINUTE, HOUR = 60000, 3600000 -- 毫秒
local LINE_CHARS = 32        -- 引擎每行另加的時間戳與標點（ZLogger.java:56-74）
local LOG_LIMIT = 20         -- 每個連線的拒絕 log 行數
local LOG_TOTAL = 500        -- 全場的拒絕 log 行數

-- 比對用的小寫名稱
local VANILLA_FILES = { clientactionlog = "ClientActionLog", perklog = "PerkLog" }
-- 引擎自己開的紀錄檔（LoggerManager.getLogger 的呼叫處）；另有 checksum-<連線>
local SERVER_FILES = {
    user = true, cmd = true, admin = true, chat = true, item = true, map = true, pvp = true, connections = true, checksum = true,
    debuglog = true, ["debuglog-server"] = true,
}

local function say(message)
    print("[MinidoracatFixes] MDFX_ClientLogGuard " .. message .. " See docs/fixes.md MDFX_ClientLogGuard")
end

local event = Events and Events.OnClientCommand
local vanilla = type(ISLogSystem) == "table" and ISLogSystem.OnClientCommand
local okFile, file = false, nil
if type(getFilenameOfClosure) == "function" and type(vanilla) == "function" then okFile, file = pcall(getFilenameOfClosure, vanilla) end
file = okFile and type(file) == "string" and string.lower((string.gsub(file, "\\", "/"))) or ""
if not (event and event.Add and event.Remove and GameTime and GameTime.getServerTimeMills) or string.find(file, "/mods/", 1, true)
    or string.sub(file, -#VANILLA_LUA) ~= VANILLA_LUA then
    say("NOT installed: vanilla ISLogSystem shape changed; re-check docs/fixes.md.")
    return
end

local G = { denied = 0, cut = 0, files = 0 }
MDFX_ClientLogGuard = G

local opened = {}   -- 小寫名稱 → 實際檔名
local accounts = {} -- 每人的額度
local logged = 0
local count = MDFX_Guard.refusalLog(LOG_LIMIT, nil)

-- 額度用整數記帳（行 × MINUTE、字 × HOUR）：用小數反覆相加會差一點點，剛補滿的那一行會寫不進去
local function account(player, now)
    local key = MDFX_Guard.steamText(player)
    if key == "none" then -- 名稱由客戶端提供、不能當身分；onlineID＝連線槽×4＋分割畫面的第幾位
        local id = player:getOnlineID()
        key = "slot" .. tostring(id - id % 4)
    end
    local a = accounts[key]
    if a == nil then
        a = { at = now, lines = LINE_BURST * MINUTE, chars = CHAR_BURST * HOUR, names = 0 }
        accounts[key] = a
    end
    local passed = now - a.at
    a.at = now
    a.lines = math.min(LINE_BURST * MINUTE, a.lines + passed * LINES_PER_MINUTE)
    a.chars = math.min(CHAR_BURST * HOUR, a.chars + passed * CHARS_PER_HOUR)
    return a
end

-- 回要交給原版的參數；不寫的話回 nil, 原因
local function check(player, args)
    if type(args) ~= "table" then return nil, "bad arguments" end
    local name, text = args.loggerName, args.logText
    if type(name) ~= "string" or type(text) ~= "string" then return nil, "bad arguments" end
    if #name > NAME_MAX or not string.find(name, "^[A-Za-z0-9 _.%-]*[A-Za-z0-9_%-]$") then return nil, "bad file name" end
    local key = string.lower(name)
    if SERVER_FILES[key] or string.sub(key, 1, 9) == "checksum-" then return nil, "server file" end
    if string.sub(text, -1) == "\n" then text = string.sub(text, 1, -2) end -- 引擎本來就去掉結尾那個換行（ZLogger.java:64-66）
    if text == "" then return nil, "bad arguments" end

    local a = account(player, GameTime.getServerTimeMills())
    local target = VANILLA_FILES[key] or opened[key]
    if target == nil and (a.names >= NAMES_EACH or G.files >= NAMES_TOTAL) then return nil, "too many new files" end
    if a.lines < MINUTE then return nil, "too many lines" end
    -- 先截斷再清理：清理是逐字做的
    local long = #text > TEXT_MAX
    if long then
        local keep = TEXT_MAX - #CUT
        local last = string.byte(text, keep)
        if last >= 55296 and last <= 56319 then keep = keep - 1 end -- 表情符號占兩格，不切成一半
        text = string.sub(text, 1, keep) .. CUT
    end
    local cost = (#text + LINE_CHARS) * HOUR
    if a.chars < cost then return nil, "too much text" end
    if string.find(text, "%c") then text = string.gsub(text, "%c", " ") end
    a.lines, a.chars = a.lines - MINUTE, a.chars - cost
    if long then G.cut = G.cut + 1 end
    if target == nil then
        target = PREFIX .. name
        opened[key] = target
        a.names, G.files = a.names + 1, G.files + 1
    end
    if target == name and text == args.logText then return args end
    return { loggerName = target, logText = text }
end

local function note(player, why, what)
    if logged >= LOG_TOTAL then return end
    local n, who = count(player)
    if n == nil then return end
    logged = logged + 1
    if n > LOG_LIMIT then
        say("reached LOG_LIMIT for " .. who .. "; further rejections are not logged this session.")
    else
        say("denied " .. why .. " \"" .. MDFX_Guard.clipTo(what, 48) .. "\" " .. who .. ".")
    end
    if logged == LOG_TOTAL then say("reached LOG_TOTAL; further rejections are not logged this session.") end
end

local function warn(key, message)
    pcall(MDFX_Guard.warnOnce, "clientLogGuard:" .. key, "MDFX_ClientLogGuard " .. message .. " See docs/fixes.md MDFX_ClientLogGuard")
end

local function dispatch(module, command, player, args)
    if module ~= MODULE then return end
    local what = command
    local ok, packet, why = true, nil, "command"
    if command == WRITE then
        ok, packet, why = pcall(check, player, args)
        if not ok then
            warn("check", "check failed (" .. tostring(packet) .. "); not writing that line.")
            packet, why = nil, "check failed"
        end
        what = type(args) == "table" and args.loggerName or nil
    end
    if packet then return vanilla(module, command, player, packet) end
    G.denied = G.denied + 1
    local noted, err = pcall(note, player, why, what)
    if not noted then warn("note", "could not log a rejection (" .. tostring(err) .. "); still rejecting.") end
end

event.Add(dispatch)
event.Remove(vanilla)
ISLogSystem.OnClientCommand = dispatch
say("installed.")
