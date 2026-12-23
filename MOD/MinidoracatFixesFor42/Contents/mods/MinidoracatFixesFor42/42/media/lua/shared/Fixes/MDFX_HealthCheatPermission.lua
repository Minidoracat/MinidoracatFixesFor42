--[[
MDFX_HealthCheatPermission — 強化多人伺服器對健康作弊（管理員功能）的驗證（42.21 起；42.23 核對）

【缺陷】原版 media/lua/server/ClientCommands.lua（42.21.0，:474-627）處理健康作弊的伺服器端驗證不完整，參數不對時也會丟錯。
細節屬攻擊面分析，依家族保密規則只寫在本機知識庫（fixes-dev 的 references/server-commands.md）。
合法流程：管理員對自己作弊時送 onHealthCheatCurrentPlayer，對別人作弊時送 onHealthCheat（ISHealthPanel.lua:191-195、329-332）。
42.22 起伺服器收到 onHealthCheat 直接改目標；42.21 是轉給目標的客戶端，由它替自己送 onHealthCheatCurrentPlayer，下面的轉送票是為了那一筆。

【本補丁】只在伺服器生效。
- 掛點：原版的 Commands 是檔內 local，拿不到單一指令，改包整支 OnClientCommand 分派器（:1296-1307），由 MDFX_Guard.screenCommands
  攔登記（做法與啟用條件見那裡）；原版檔恰好註冊一支才啟用，否則印 NOT installed，包裝原樣轉交。
- 包裝只看 player 模組的兩個指令，其餘原樣交給原版：
  - 寄件者的角色有 UseHealthCheat（MDFX_Guard.hasCapability）照原版，onHealthCheat 另給目標記一張轉送票；沒有就拒絕，不改任何人。
  - 例外：沒有權限的人送 onHealthCheatCurrentPlayer，而且是「管理員轉給他的那一筆」時放行：args.id 是自己、部位與 action
    和票上的相同、TICKET_MS 內。票只用一次，寄件者有權限時也照樣用掉。
  - 參數不合法（args 不是表、args.id 不是在線玩家的 onlineID、bodyPartIndex 不是 0～部位數-1 的整數）一律拒絕，不丟錯，有權限也一樣。
- 自己的檢查包在 pcall 裡：檢查本身出錯時拒絕（各印一次）；原版的錯誤原樣外洩。
- 每次拒絕記一行（名稱、onlineID、SteamID、目標 args.id、action、部位）。額度以連線計：Steam 伺服器用 SteamID 加 onlineID
  （SteamID 是捨入值，相鄰的帳號會相同），否則用 onlineID 加名稱（onlineID 斷線後會給下一個人）；每個連線每 session 最多 LOG_LIMIT 行，
  超過印一次提示。名稱由客戶端提供，不能當身分（認人看 SteamID）；名稱與參數輸出前都去掉控制字元與引號、截長。
  SteamID 是 getSteamID() 的 long 轉成 Lua double 後的值（KahluaNumberConverter.java:106、113），SteamID64 會被捨入到 16 的倍數，
  所以寫成 steamid~；精確值看同一秒 Logs/*_cmd.txt 的那一行（GameServer.java:2290-2305，開頭是連線的 SteamID）。

【已知限制】
- 攔不到原版的登記（印 NOT installed、照原版）：別的 MOD 整份蓋掉原版 ClientCommands.lua；別的 MOD 在本檔載入前就 require 原版檔；
  晚於本檔的 shared/ 檔換掉 Events.OnClientCommand.Add 又不轉交給換掉前的函式。伺服器中途重載 Lua 後沒有再觸發 OnGameBoot 時不啟用。
- 原版轉送路徑仍信任目標客戶端回送的那一筆；票只放行管理員剛轉送的同一部位、同一 action。
- 管理員對分割畫面的第 2～4 位玩家作弊時，原版客戶端用第 1 位玩家回送（ISHealthPanel.lua:1967），本補丁拒絕並記成那位玩家的 denied；
  回送晚於 TICKET_MS 時也記成 denied。

【退場條件】
官方讓這兩個指令自己驗證權限與參數。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`。
]]

if MDFX_HealthCheatPermission then return end
if not (type(isServer) == "function" and isServer()) then return end

local MODULE, CHEAT, RELAY = "player", "onHealthCheatCurrentPlayer", "onHealthCheat"
local LOG_LIMIT = 20     -- 每個連線身分每 session 的拒絕 log 行數
local TICKET_MS = 30000  -- 管理員轉送後，目標客戶端回送的期限（真實時間）

local function say(message)
    print("[MinidoracatFixes] MDFX_HealthCheatPermission " .. message .. " See docs/fixes.md MDFX_HealthCheatPermission")
end

local event = Events and Events.OnClientCommand
if not (event and event.Add and Events.OnGameBoot and Events.OnGameBoot.Add and getFilenameOfClosure
        and getPlayerByOnlineID and getTimestampMs and Capability and Capability.UseHealthCheat) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local G = { denied = 0, bad = 0, relayed = 0 }
MDFX_HealthCheatPermission = G

local tickets = {} -- 目標 IsoPlayer → { { part, action, at }, ... }
-- 每連線的拒絕行額度（MDFX_Guard.lua 依路徑排序先於本檔載入，LuaManager.java:1188）
local count = MDFX_Guard.refusalLog(LOG_LIMIT, nil)
local warned = {}

local function permitted(player)
    return MDFX_Guard.hasCapability(player, Capability.UseHealthCheat)
end

local function prune(now)
    local empty = {}
    for target, list in pairs(tickets) do
        for i = #list, 1, -1 do
            local age = now - list[i].at
            if age < 0 or age > TICKET_MS then table.remove(list, i) end
        end
        if #list == 0 then empty[#empty + 1] = target end
    end
    for i = 1, #empty do tickets[empty[i]] = nil end
end

local function takeTicket(player, args)
    prune(getTimestampMs())
    local list = tickets[player]
    if not list then return false end
    for i = 1, #list do
        if list[i].part == args.bodyPartIndex and list[i].action == args.action then
            table.remove(list, i)
            return true
        end
    end
    return false
end

local function isIndex(v, size)
    return type(v) == "number" and v == math.floor(v) and v >= 0 and v < size
end

-- nil＝交給原版；否則回 "denied"／"bad" 與原因
local function judge(command, player, args)
    if type(args) ~= "table" then return "bad", "args is not a table" end
    -- 管理員轉來的那一筆：寄件者有沒有權限都把票用掉，票不能留到之後（例如被撤權後）再用
    local relayed = command == CHEAT and args.id == player:getOnlineID() and takeTicket(player, args)
    local allowed = permitted(player)
    if not allowed and not relayed then return "denied", "no UseHealthCheat" end
    local target = type(args.id) == "number" and getPlayerByOnlineID(args.id) or nil
    if not target or target:getOnlineID() ~= args.id then return "bad", "no online player with this onlineID" end
    if not isIndex(args.bodyPartIndex, target:getBodyDamage():getBodyParts():size()) then
        return "bad", "body part index out of range"
    end
    if relayed and not allowed then G.relayed = G.relayed + 1 end
    if command == RELAY then
        prune(getTimestampMs())
        local list = tickets[target] or {}
        tickets[target] = list
        list[#list + 1] = { part = args.bodyPartIndex, action = args.action, at = getTimestampMs() }
    end
    return nil
end

local function note(command, kind, why, player, args)
    local n, who = count(player)
    if n == nil then return end
    if n > LOG_LIMIT then
        say("reached LOG_LIMIT for " .. who .. "; further rejections are not logged this session.")
        return
    end
    local t, clip = type(args) == "table" and args or {}, MDFX_Guard.clip
    say(string.format("%s %s (%s): %s target=%s action=%s part=%s.", kind, command, why, who,
        clip(t.id), clip(t.action), clip(t.bodyPartIndex)))
end

-- 回 true＝交給原版
local function screen(command, player, args)
    local kind, why = judge(command, player, args)
    if not kind then return true end
    G[kind] = G[kind] + 1
    note(command, kind, why, player, args)
    return false
end

MDFX_Guard.screenCommands("ClientCommands.lua", function(module, command, player, args)
    if module ~= MODULE or (command ~= CHEAT and command ~= RELAY) then return true end
    local ok, pass = pcall(screen, command, player, args)
    if not ok then
        if not warned[command] then
            warned[command] = true
            say(string.format("check for %s failed (%s); rejecting it.", command, tostring(pass)))
        end
        return false
    end
    return pass
end, function(seen)
    if seen ~= 1 then
        say("NOT installed: expected 1 OnClientCommand registration from vanilla server/ClientCommands.lua, saw "
            .. seen .. "; re-check docs/fixes.md.")
        return
    end
    say("installed (vanilla OnClientCommand dispatcher wrapped).")
end)
