--[[
MDFX_TrailerAnimalList — 多人遊戲從拖車卸下動物後，玩家電腦上的車內名單還留著牠（伺服器與多人客戶端）

【缺陷】（行號為 42.23.0 反編譯快照）
伺服器每隔一下就替車上的動物送一次「在這台車上」（BaseVehicle.java:3256-3272）。卸下的那一則走另一條通道、優先較高
（AnimalCommandPacket.java:40-46），可能比先送出的「在車上」早到。玩家的電腦先照卸下那則把牠移出名單、放到地上（:303-325），
再收到晚到的「在車上」，看牠不在任何車上，就又加回名單（NetworkPlayerAI.java:492-494）。之後的「在地上」只把牠放回世界，
不清車內名單（:502-514）。
【後果】
伺服器是對的，玩家電腦上拖車多一頭已經卸下的動物：名單多一頭、空間少一份，
牠在地上的位置每幀被拉回拖車（BaseVehicle.java:3276-3283）。對多出來的那頭再按「卸下」，畫面上會再多一隻。
【本補丁】
伺服器：包 `ISRemoveAnimalFromTrailer.complete`，做完記下車和動物的編號，過 DELAY 毫秒（晚到的那幾則都到了）再看一次自己的名單，
牠不在這台車上才通知玩家。這段時間又被裝回來就不通知。
玩家端：收到通知，這台車的名單裡還有同編號的才移除，並照剩下的重算空間（同 BaseVehicle.java:10764-10770）。
不碰世界裡的動物：牠要是還沒放到地上，伺服器下一則「在地上」會放（NetworkPlayerAI.java:503-504）。
單人沒有封包，不做。
【安裝機制】
`shared/Fixes/MDFX_Guard.lua` 的 `wrap`（只在專用伺服器）。`MDFX_TrailerAnimalWaterGuard` 也包 `complete`，開機復查時兩支可能互相
多包一層；同一頭重複記只算一筆。被它擋下的動物還在車上，到時候不會通知。
【退場條件】
官方讓玩家端在收到「在地上」時把牠移出車內名單，或卸下之後不再收舊的「在車上」。
]]

local NAME = "MDFX_TrailerAnimalList"
local DELAY = 2000

local function find(vehicle, id)
    local animals = vehicle:getAnimals()
    for i = 0, animals:size() - 1 do
        if animals:get(i):getOnlineID() == id then return animals:get(i) end
    end
end

if isClient() then
    Events.OnServerCommand.Add(function(module, command, args)
        if module ~= NAME or command ~= "gone" then return end
        local vehicle = getVehicleById(args.vehicle)
        local animal = vehicle and find(vehicle, args.animal)
        if not animal then return end
        local animals, size = vehicle:getAnimals(), 0
        animals:remove(animal)
        -- 已經在別台車上的，只從這台的名單拿掉
        if animal:getVehicle() == vehicle then animal:setVehicle(nil) end
        for i = 0, animals:size() - 1 do size = size + animals:get(i):getAnimalTrailerSize() end
        vehicle:setCurrentTotalAnimalSize(size)
        MDFX_Guard.warnOnce(NAME, NAME .. ": an unloaded animal was still listed in the trailer on this client; removed it."
            .. " Further occurrences not logged this session. See docs/fixes.md " .. NAME)
    end)
    return
end

local waiting = {}

local function watch(vehicle, id)
    local at = getTimestampMs() + DELAY
    for i = 1, #waiting do
        local w = waiting[i]
        if w.vehicle == vehicle and w.id == id then
            w.at = at
            return
        end
    end
    waiting[#waiting + 1] = { vehicle = vehicle, id = id, at = at }
end

local function onTick()
    if #waiting == 0 then return end
    local now, all = getTimestampMs(), waiting
    waiting = {}
    for i = 1, #all do
        local w = all[i]
        if w.at > now then
            waiting[#waiting + 1] = w
        else
            local vid = w.vehicle:getId()
            -- 車已經卸載或換人用這個編號：玩家那邊的那台也不是它了
            if getVehicleById(vid) == w.vehicle and not find(w.vehicle, w.id) then
                sendServerCommand(NAME, "gone", { vehicle = vid, animal = w.id })
            end
        end
    end
end

MDFX_Guard.wrap({
    name = "trailerAnimalList",
    class = "ISRemoveAnimalFromTrailer",
    methods = { "complete" },
    build = function(originals)
        return {
            complete = function(self)
                local vehicle, id = self.vehicle, self.animal and self.animal:getOnlineID()
                local result = originals.complete(self)
                if vehicle and id then watch(vehicle, id) end
                return result
            end,
        }
    end,
})
if isServer() then Events.OnTick.Add(onTick) end
