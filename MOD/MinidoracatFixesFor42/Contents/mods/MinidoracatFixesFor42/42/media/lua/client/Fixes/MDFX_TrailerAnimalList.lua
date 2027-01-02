--[[
MDFX_TrailerAnimalList — 多人遊戲從拖車卸下動物後，玩家電腦上的車內名單還留著牠（多人客戶端）

【缺陷】（行號為 42.23.0 反編譯快照）
伺服器固定替車上的動物送「在這台車上」。卸下的那一則走另一條通道，兩條不保證先後（AnimalCommandPacket.java:40-46、
AnimalUpdateReliablePacket.java:6-12）。玩家的電腦先照卸下那則把牠移出名單、換一個新物件放到地上（:303-325），再收到晚到的
「在車上」，看這個新物件不在任何車上，就加回名單（NetworkPlayerAI.java:492-494）。之後的「在地上」只把牠放回世界，
不清車內名單（:502-514）。
【後果】
伺服器是對的，玩家電腦上拖車多一頭已經卸下的動物：名單多一頭、空間少一份，
牠在地上的位置每幀被拉回拖車（BaseVehicle.java:3276-3283）。
【本補丁】
玩家端每 0.25 秒看一次附近車輛的名單。兩件事都成立才移除，空間照剩下的重算（同 BaseVehicle.java:10764-10770）：
1. 剛在這台電腦上卸下過：同一個編號在這台車裡換成了另一個物件，原本那個不在了（卸下、抓取都會換新物件，:311-320、:341-347），
   而且中間不到 1.5 秒。再裝回車上的動作最短 1.6 秒（ISAddAnimalInTrailer.lua:84-89 的 80 × 20 毫秒），不會算進來。
2. 牠現在站在地上，或拿在玩家手上。
只看第 2 點不夠：晚到的「在地上」也會讓剛裝上車的動物出現在地上，這時移走牠，接著的抓取就拿不到（:330-333 要名單裡有牠）。
只看、只改自己電腦上的名單，不送任何東西。單人沒有封包，不做。
【退場條件】
官方讓玩家端在收到「在地上」時把牠移出車內名單，或卸下之後不再收舊的「在車上」。
]]

local NAME = "MDFX_TrailerAnimalList"
local EVERY = 250
local GAP = 6 -- 次；6 × 0.25 秒

local lastAt, scans, disabled = 0, 0, false
local seen, list = {}, nil -- seen[車][編號] = { animal = 物件, at = 第幾次看到, back = 卸下後又回來的 }

-- 玩家手上拿著的動物編號
local function heldIds()
    local held, players = {}, getOnlinePlayers()
    for i = 0, players:size() - 1 do
        local item = players:get(i):getPrimaryHandItem()
        local animal = item and instanceof(item, "AnimalInventoryItem") and item:getAnimal()
        if animal then held[animal:getOnlineID()] = true end
    end
    return held
end

local function drop(vehicle, animals, animal)
    animals:remove(animal)
    if animal:getVehicle() == vehicle then animal:setVehicle(nil) end
    local size = 0
    for i = 0, animals:size() - 1 do size = size + animals:get(i):getAnimalTrailerSize() end
    vehicle:setCurrentTotalAnimalSize(size)
    MDFX_Guard.warnOnce(NAME, NAME .. ": an unloaded animal was still listed in the trailer on this client; removed it."
        .. " Further occurrences not logged this session. See docs/fixes.md " .. NAME)
end

local function check(vehicle, animals, before)
    local entries = {}
    for id, entry in pairs(before or {}) do
        if scans - entry.at <= GAP then entries[id] = entry end
    end
    for i = animals:size() - 1, 0, -1 do
        local animal = animals:get(i)
        local id = animal:getOnlineID()
        local entry = entries[id]
        if not entry or entry.animal ~= animal then
            entry = { animal = animal, back = entry ~= nil and not animals:contains(entry.animal) }
            entries[id] = entry
        end
        entry.at = scans
        if entry.back and (animal:isExistInTheWorld() or heldIds()[id]) then drop(vehicle, animals, animal) end
    end
    return entries
end

local function scan(cell)
    scans = scans + 1
    list = list or ArrayList.new()
    list:clear()
    list:addAll(cell:getVehicles())
    local now = {}
    for i = 0, list:size() - 1 do
        local vehicle = list:get(i)
        local animals = vehicle:getAnimals()
        if seen[vehicle] or animals:size() > 0 then now[vehicle] = check(vehicle, animals, seen[vehicle]) end
    end
    seen = now
end

Events.OnTick.Add(function()
    if disabled or not isClient() then return end
    local now, cell = getTimestampMs(), getCell()
    if math.abs(now - lastAt) < EVERY or not cell then return end -- abs：電腦時間往回調也照常
    lastAt = now
    local ok, why = pcall(scan, cell)
    if not ok then
        disabled, seen, list = true, nil, nil
        MDFX_Guard.warnOnce(NAME .. ":error", NAME .. " turned itself off after an error (vanilla behaviour from here on): " .. tostring(why))
    end
end)
