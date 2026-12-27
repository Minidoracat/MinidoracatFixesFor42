--[[
MDFX_PaintSync — 多人遊戲剛漆完家具，誰都看不到顏色（玩家端）
伺服器那一半是 server/Fixes/MDFX_PaintSyncServer.lua（缺陷與後果寫在那支的檔頭）；兩支合起來是 docs/fixes.md 的 MDFX_PaintSync。

【本補丁】只在多人遊戲的玩家端（isClient()）
收伺服器送來的「哪一格、第幾件、什麼圖塊、什麼顏色」，把自己畫面上的那件換成一樣。只改畫面，不送任何東西；
重新登入、走遠再回來由原版的地圖資料帶顏色，不經過這裡。
- 對圖塊才上色：同一件的圖塊要等於伺服器現在的（s），或漆之前的（from，只有二級木箱帶，這時順便換圖塊）。不找同一格的其他同款家具。
- 指令不保證照順序到（PacketTypes.java:518）：每一則都是完整的現況，同一件只留序號最大的，連漆、兩個人搶著漆都停在伺服器最後的顏色。
- 那一格正在載入（人剛走進範圍）：地圖資料可能是漆之前寄出的，等載入完再上色。畫面範圍外的不等，走近時地圖資料已經是新的。
- 圖塊對不上：別的更新可能還沒到，再試 5 秒，還是不對就放棄、記一行；走遠再回來就會看到。
- 伺服器沒裝或停用時收不到指令，什麼都不做。
]]

if MDFX_PaintSync then return end
MDFX_PaintSync = true

local MODULE, COMMAND = "MinidoracatFixes", "paint"
local RETRY_MS = 250
local LOADING_TRIES, MISMATCH_TRIES = 240, 20 -- 等那一格載入最多 60 秒；格子在、圖塊對不上最多 5 秒
local REMEMBER = 1000 -- 記到這麼多件就忘掉最舊的一半，不讓表一直長

local newest, count = {}, 0 -- "x,y,z,第幾件" → 那一件序號最大的指令
local waiting = {}

local told = false
local function say(message)
    if told then return end
    told = true
    print("[MinidoracatFixes] MDFX_PaintSync " .. message .. " It shows once the area reloads. Further cases not logged this session."
        .. " See docs/fixes.md MDFX_PaintSync")
end

-- 回 true＝這一則處理完了：上好色，或不用再試
local function apply(a)
    a.tries = a.tries - 1
    local cell = getCell()
    local square = cell:getGridSquare(a.x, a.y, a.z)
    if not square then return a.tries <= 0 or not cell:isInChunkMap(a.x, a.y) end
    local objects = square:getObjects()
    local object = a.i < objects:size() and objects:get(a.i) or nil
    local sprite = object and object:getSprite()
    local tile = sprite and sprite:getName()
    if tile and (tile == a.s or tile == a.from) then
        if tile ~= a.s then object:setSpriteFromName(a.s) end
        object:setCustomColor(a.r, a.g, a.b, 1)
        return true
    end
    a.tries = math.min(a.tries, MISMATCH_TRIES)
    if a.tries > 0 then return false end
    say("could not show a new colour: expected " .. tostring(a.s) .. " at " .. a.x .. "," .. a.y .. "," .. a.z .. ", found " .. tostring(tile) .. ".")
    return true
end

-- 出錯記一行，當成處理完了，不再試
local function guarded(fn, a)
    local ok, result = pcall(fn, a)
    if not ok then say("could not show a new colour: " .. tostring(result) .. ".") end
    return not ok or result
end

local function finished(a)
    a.done = guarded(apply, a)
    return a.done
end

-- 還在等的不忘：忘了的話，之後更新的那則不會叫它停，它會把舊顏色蓋回來
local function forget(n)
    local keep = {}
    count = 0
    for key, a in pairs(newest) do
        if a.n > n or not a.done then
            keep[key] = a
            count = count + 1
        end
    end
    newest = keep
end

local function receive(a)
    local key = a.x .. "," .. a.y .. "," .. a.z .. "," .. a.i
    local last = newest[key]
    if last then
        if a.n <= last.n then return end
        last.done = true
    else
        if count >= REMEMBER then forget(a.n - REMEMBER / 2) end
        count = count + 1
    end
    newest[key] = a
    a.tries = LOADING_TRIES
    if not finished(a) then waiting[#waiting + 1] = a end
end

local triedAt = 0
local function retry()
    if #waiting == 0 then return end
    local now = getTimestampMs()
    if math.abs(now - triedAt) < RETRY_MS then return end -- 系統時鐘被往回調也照樣試
    triedAt = now
    for i = #waiting, 1, -1 do
        if waiting[i].done or finished(waiting[i]) then table.remove(waiting, i) end
    end
end

local installed = false
Events.OnGameStart.Add(function()
    if installed or not isClient() then return end
    installed = true
    Events.OnServerCommand.Add(function(module, command, args)
        if module == MODULE and command == COMMAND then guarded(receive, args) end
    end)
    Events.OnTick.Add(retry)
end)
