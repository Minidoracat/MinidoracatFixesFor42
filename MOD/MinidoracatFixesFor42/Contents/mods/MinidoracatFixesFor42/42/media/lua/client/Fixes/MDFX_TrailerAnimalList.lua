--[[
MDFX_TrailerAnimalList — 多人遊戲從拖車卸下動物後，玩家電腦上的車內名單還留著牠（多人客戶端）

【缺陷】（行號為 42.23.0 反編譯快照）
伺服器固定替車上的動物送「在這台車上」，活的大約每秒一次。卸下的那一則走另一條通道，兩條不保證先後
（AnimalCommandPacket.java:40-46、AnimalUpdateReliablePacket.java:6-12）。玩家的電腦先照卸下那則把牠移出名單、換一個新物件
放到地上（:303-325），再收到晚到的「在車上」，看這個新物件不在任何車上，就加回名單（NetworkPlayerAI.java:492-494）。
之後的「在地上」只把牠放回世界，不清車內名單（:502-514）。
【後果】
伺服器是對的，玩家電腦上拖車多一頭已經卸下的動物：名單多一頭、空間少一份，
牠在地上的位置每幀被拉回拖車（BaseVehicle.java:3276-3283）。
【本補丁】
玩家端每 0.25 秒看一次附近車輛的名單。同一個編號在同一台車裡換成了另一個物件（卸下、抓取都會換新的，:311-320、:341-347），
可能是多出來的，也可能是又裝回來的，光看自己的電腦分不出來，所以等伺服器說：
1. 先放 1 秒，讓還在路上的封包到齊。
2. 把牠的車清成空的，名單不動。真的在車上，伺服器下一則「在車上」會照原版再設回來，同時在名單多加一筆（:492-494），把多的那筆拿掉。
3. 看滿 4 秒都沒有設回來，才移出名單，空間照剩下的重算（同 BaseVehicle.java:10764-10770）。
這段時間名單裡一直有牠，接著的卸下、抓取（:305、:334 要名單裡有牠）照常。等待數的是看過的次數，電腦卡住時只會等更久。
另外兩種直接移除：名單裡的物件已經不是這個編號現在的那個（之後的通知用不到它）、同一個物件有兩筆。
死掉的動物伺服器不固定送，不處理。只看、只改自己電腦上的名單，不送任何東西。單人沒有封包，不做。
【退場條件】
官方讓玩家端在收到「在地上」時把牠移出車內名單，或卸下之後不再收舊的「在車上」。
]]

local NAME = "MDFX_TrailerAnimalList"
local EVERY = 250
local WAIT, SETTLE = 16, 4 -- 次；× 0.25 秒

local lastAt, scans, disabled = 0, 0, false
local seen, list = {}, nil -- seen[車][編號] = { animal = 物件, at = 第幾次看到, left = 還要看幾次 }

local function remove(vehicle, animals, animal)
    animals:remove(animal)
    local size = 0
    for i = 0, animals:size() - 1 do size = size + animals:get(i):getAnimalTrailerSize() end
    vehicle:setCurrentTotalAnimalSize(size)
end

-- 回 true：看滿了，伺服器一直沒說牠在這台車上
local function unclaimed(vehicle, entry)
    local animal = entry.animal
    if not entry.left or animal:isDead() then return false end
    local here = animal:getVehicle() == vehicle
    if entry.left < WAIT and here then
        entry.left = nil
        return false
    end
    if entry.left == WAIT and here then animal:setVehicle(nil) end
    entry.left = entry.left - 1
    return entry.left < 0
end

local function check(vehicle, animals, known)
    for i = animals:size() - 1, 0, -1 do
        local animal = animals:get(i)
        local id = animal:getOnlineID()
        local entry, current = known[id], getAnimal(id)
        if current and current ~= animal or entry and entry.animal == animal and entry.at == scans then
            remove(vehicle, animals, animal)
        else
            if not entry or entry.animal ~= animal then
                entry = { animal = animal, left = entry and WAIT + SETTLE }
                known[id] = entry
            end
            entry.at = scans
            if unclaimed(vehicle, entry) then
                remove(vehicle, animals, animal)
                known[id] = {}
                MDFX_Guard.warnOnce(NAME, NAME .. ": an unloaded animal was still listed in the trailer on this client; removed it."
                    .. " Further occurrences not logged this session. See docs/fixes.md " .. NAME)
            end
        end
    end
    return known
end

local function scan(cell)
    scans = scans + 1
    list = list or ArrayList.new()
    list:clear()
    list:addAll(cell:getVehicles())
    local now = {}
    for i = 0, list:size() - 1 do
        local vehicle = list:get(i)
        local animals, known = vehicle:getAnimals(), seen[vehicle]
        if known or animals:size() > 0 then now[vehicle] = check(vehicle, animals, known or {}) end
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
