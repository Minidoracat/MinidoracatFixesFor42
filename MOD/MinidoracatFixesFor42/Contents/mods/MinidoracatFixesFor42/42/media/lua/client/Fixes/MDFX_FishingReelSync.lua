--[[
MDFX_FishingReelSync — 多人釣魚時伺服器一律當成沒在收線，釣不到捕食性魚（玩家端）
伺服器那一半是 server/Fixes/MDFX_FishingReelSyncServer.lua；兩支合起來是 docs/fixes.md 的 MDFX_FishingReelSync。

【缺陷】（行號為 42.23.0 原版 Lua）
捕食性魚（北美狗魚、鱷雀鱔、藍鯰、平頭鯰）要在咬鉤那一刻正在收線才會被選中（Fish.lua:97-102），判斷依據是釣線張力
（Bobber.lua:132）。多人遊戲的咬鉤由伺服器決定，但伺服器不更新線長（FishingRod.lua:114 直接返回，線長只在浮標落水時
設一次，:86-88），也不移動浮標（Bobber.lua:193-195），所以伺服器算出的張力一直約為 0。

【後果】
多人遊戲不管有沒有收線，都釣不到捕食性魚；單人遊戲正常。

【本補丁】
玩家的遊戲裡看本機玩家自己的釣線有沒有繃緊（張力 >= TAUT，和原版咬鉤判定同一個門檻），變了就送一則指令給伺服器。
- 在 Bobber.update 一開始讀張力，也就是原版單人判咬鉤的地方：線已經縮短、浮標還沒移動。同一次 update 的最後浮標會往
  玩家移，張力變小；浮標離得遠或 FPS 低時，移動後就不到 0.1，會把正在收線看成放鬆。
- 繃緊時每 RESEND_MS 續報一次，伺服器太久沒收到就當成放鬆：客戶端送指令超過每秒上限時會直接丟掉、不報錯
  （PacketTypes.java:739-748），放鬆那則可能送不到；收竿、取消、換掉手上的釣竿時沒有浮標可更新，也不另外送。
- 指令帶遞增序號：ClientCommand 不保證先後（PacketTypes.java:518），伺服器只收比上一則新的。
- 出錯（別的 MOD 改了釣竿或指令）就記一行，這次連線不再回報；伺服器照原版判定。

【退場條件】
docs/fixes.md MDFX_FishingReelSync：官方讓伺服器選魚時拿得到同一竿的實際繃緊狀態，或取消捕食性魚的收線限制。
]]

if MDFX_FishingReelSync then return end

local MODULE, COMMAND = "MinidoracatFixes", "fishingLine"
local TAUT = 0.1 -- Bobber.lua:132
local RESEND_MS = 2000 -- 伺服器的 VALID_MS 要比它長，容得下一則續報沒送到

local G = { sent = 0 }
MDFX_FishingReelSync = G

local function say(message)
    print("[MinidoracatFixes] MDFX_FishingReelSync " .. message .. " See docs/fixes.md MDFX_FishingReelSync")
end

local function broke(err)
    say("stopped reporting after an internal error (vanilla behaviour from here on): " .. tostring(err) .. ".")
end

local told = {} -- 本機玩家編號 → 最後一則回報的 { taut, at }

local function report(bobber)
    local taut = bobber.fishingRod:getTension() >= TAUT
    local i, now = bobber.player:getPlayerNum(), getTimestampMs()
    local last = told[i]
    -- 系統時鐘被往回調就馬上續報。GameTime.getServerTimeMills 不會倒退，但和伺服器對時成功前回 0，網路抖動大時可能一直是 0
    if taut == (last ~= nil and last.taut) and not (taut and (now < last.at or now - last.at >= RESEND_MS)) then return end
    G.sent = G.sent + 1
    sendClientCommand(bobber.player, MODULE, COMMAND, { n = G.sent, taut = taut })
    told[i] = { taut = taut, at = now }
end

local installed = false
Events.OnGameStart.Add(function()
    if installed or not isClient() then return end
    if not (Fishing and type(Fishing.Bobber) == "table" and type(Fishing.Bobber.update) == "function"
            and type(Fishing.FishingRod) == "table" and type(Fishing.FishingRod.getTension) == "function") then
        say("NOT installed: vanilla fishing shape changed; re-check docs/fixes.md.")
        return
    end
    installed = true
    local update, broken = Fishing.Bobber.update, false
    Fishing.Bobber.update = function(self, ...)
        if not broken then
            local ok, err = pcall(report, self)
            if not ok then
                broken = true
                pcall(broke, err)
            end
        end
        return update(self, ...)
    end
end)
