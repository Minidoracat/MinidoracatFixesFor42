--[[
MDFX_TrailerAnimalList — 多人遊戲從拖車卸下動物後，玩家電腦上的車內名單還留著牠（多人客戶端）

【缺陷】（行號為 42.23.0 反編譯快照）
伺服器每隔一下就替車上的動物送一次「在這台車上」（BaseVehicle.java:3256-3272）。卸下的那一則走另一條通道、優先較高
（AnimalCommandPacket.java:40-46），可能比先送出的「在車上」早到。玩家的電腦先照卸下那則把牠移出名單、放到地上（:303-325），
再收到晚到的「在車上」，看牠不在任何車上，就又加回名單（NetworkPlayerAI.java:492-494）。之後的「在地上」只把牠放回世界，
不清車內名單（:502-514）。
【後果】
伺服器是對的，玩家電腦上拖車多一頭已經卸下的動物：名單多一頭、空間少一份，
牠在地上的位置每幀被拉回拖車（BaseVehicle.java:3276-3283）。
【本補丁】
玩家端每秒看一次附近車輛的名單。名單裡的動物同時又在別處，就是多出來的：牠站在地上、拿在玩家手上，或這個編號已經換成
另一頭（放到地上會換成新的物件，AnimalCommandPacket.java:311-320）。連續兩次都這樣才移除，空間照剩下的重算（同 BaseVehicle.java:10764-10770）。
車上真的動物不會同時在別處：裝上車時原版就把牠移出世界、移出背包（BaseVehicle.java:10742-10755、AnimalCommandPacket.java:280-300）。
萬一移錯也會自己回來：牠的車清成空的，伺服器下一則「在車上」會照原版加回。
只看、只改自己電腦上的名單，不送任何東西；卸下、抓取與還沒處理到的卸下通知都不受影響。單人沒有封包，不做。
【退場條件】
官方讓玩家端在收到「在地上」時把牠移出車內名單，或卸下之後不再收舊的「在車上」。
]]

local NAME = "MDFX_TrailerAnimalList"
local EVERY = 1000

local nextAt, disabled = 0, false
local suspects = {} -- 上一次就同時在別處的
local list

-- 玩家手上拿著的動物編號
local function heldIds()
    local held, players = {}, getOnlinePlayers()
    for i = 0, players:size() - 1 do
        local item = players:get(i):getPrimaryHandItem()
        if item and instanceof(item, "AnimalInventoryItem") then held[item:getAnimal():getOnlineID()] = true end
    end
    return held
end

local function elsewhere(animal, held)
    if animal:isExistInTheWorld() then return true end
    local id = animal:getOnlineID()
    local current = getAnimal(id)
    return held[id] or current ~= nil and current ~= animal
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

local function scan(cell)
    local found, held = {}, nil
    list = list or ArrayList.new()
    list:addAll(cell:getVehicles())
    for i = 0, list:size() - 1 do
        local vehicle = list:get(i)
        local animals = vehicle:getAnimals()
        for j = animals:size() - 1, 0, -1 do
            local animal = animals:get(j)
            held = held or heldIds()
            if elsewhere(animal, held) then
                if suspects[animal] then drop(vehicle, animals, animal) else found[animal] = true end
            end
        end
    end
    list:clear()
    suspects = found
end

Events.OnTick.Add(function()
    if disabled or not isClient() then return end
    local now, cell = getTimestampMs(), getCell()
    if now < nextAt or not cell then return end
    nextAt = now + EVERY
    local ok, why = pcall(scan, cell)
    if not ok then
        disabled = true
        MDFX_Guard.warnOnce(NAME .. ":error", NAME .. " turned itself off after an error (vanilla behaviour from here on): " .. tostring(why))
    end
end)
