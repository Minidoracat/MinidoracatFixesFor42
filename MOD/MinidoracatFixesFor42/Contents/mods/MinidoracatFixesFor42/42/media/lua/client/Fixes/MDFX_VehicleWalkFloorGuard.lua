--[[
MDFX_VehicleWalkFloorGuard — 在別的樓層自動走過路之後，沒有引擎蓋的車（拖車、燒毀的車）打不開維修介面

【缺陷】（行號為 42.23.0 反編譯快照）
沒有引擎蓋的車按維修時，人物先走到車的四邊之一（ISVehicleMenu.lua:1002-1005 →
PathFindBehavior2.pathToVehicleAdjacent，PathFindBehavior2.java:493-544）。原版檢查那四個位置能不能站時，
樓層用的是 this.targetZ，也就是上一次自動走路的終點，不是車的樓層；有引擎蓋的車走的 pathToVehicleArea
（:559）用 vehicle.getZ()，沒有這個問題。

【後果】
上一次自動走路停在二樓、車在一樓：四個位置在二樓都沒有地板，清單是空的，locations.get(0)（:537）拋
ArrayIndexOutOfBoundsException，新的目的地沒有設進去。人物沿著上一次的路線走（常常是倒退走），維修介面不開。
車的正上方剛好有二樓地板時不拋錯，但會往樓上走。樓層對、四邊全被擋住時也會拋同一個錯。

【本補丁】
包住引擎方法表裡的 pathToVehicleAdjacent。樓層對、四邊至少有一邊站得下人：原樣交給原版。其餘的情況用車的
樓層算出同樣四個位置，和原版一樣只留站得下人的，交給原版的 pathToNearestTable（走到最近、走得到的一個；
ISPathFindAction 的 Nearest 用的就是它），不呼叫會拋錯的那一段。四邊都站不下時四個都給它：走得到擋路的東西旁邊
就走過去，走不到就由原版的走路動作自己失敗收掉。
站不站得下用 IsoGameCharacter.canStandAt（:13410-13414）問，它比原版這裡的檢查嚴（離牆、離站不了的格子 0.3 格內
也算站不下），所以它說有位置時，原版的清單一定不是空的。不能改用 pcall 接：引擎方法裡的例外只會記進 log，不會傳回 Lua。
包在方法表而不是 ISPathFindAction.start，別的 MOD 先把走法換掉（Tesla 的 53 呎拖車）時不會走到這裡，和載入順序
無關；直接呼叫這個引擎方法的 MOD 也一起修到。

【退場條件】
官方讓 pathToVehicleAdjacent 用車的樓層，而且清單是空的時候不再拋錯。Lua 看不到方法內容，遊戲更新後跑
`python scripts/check_vanilla_alignment.py`（本修復登記的是 Java 指紋）。
]]

if MDFX_VehicleWalkFloorGuard then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_VehicleWalkFloorGuard " .. message .. " See docs/fixes.md MDFX_VehicleWalkFloorGuard")
end

local function methodsOf(class)
    local meta = class and __classmetatables and __classmetatables[class.class]
    return meta and meta.__index or {}
end

local methods = methodsOf(PathFindBehavior2)
local original = methods.pathToVehicleAdjacent
if not (original and methods.pathToNearestTable and methods.getTargetZ and methodsOf(IsoGameCharacter).canStandAt
    and methodsOf(BaseVehicle).getWorldPos and Vector3f and Vector3f.new and getPlayer) then
    say("NOT installed: engine API shape changed; vanilla behaviour is unchanged.")
    return
end

local CLEAR = 0.3 -- 格：四個位置離車身多遠，同原版

local G = { hits = 0 }
MDFX_VehicleWalkFloorGuard = G

-- 回傳：車四邊站得下人的位置（x, y, 車的樓層 …；一個都沒有就四個全給）、車的樓層、有沒有一個站得下人
local function spotsOf(vehicle)
    local script = vehicle:getScript()
    local size, center = script:getExtents(), script:getCenterOfMassOffset()
    local dx, dz = size:x() / 2 + CLEAR, size:z() / 2 + CLEAR
    local z = math.floor(vehicle:getZ())
    local player, at = getPlayer(), Vector3f.new()
    local all, free = {}, {}
    for _, side in ipairs({ { -dx, 0 }, { dx, 0 }, { 0, -dz }, { 0, dz } }) do
        local spot = vehicle:getWorldPos(center:x() + side[1], center:y(), center:z() + side[2], at)
        local x, y = spot:x(), spot:y()
        local open = player:canStandAt(x, y, z)
        for _, n in ipairs({ x, y, z }) do
            all[#all + 1] = n
            if open then free[#free + 1] = n end
        end
    end
    local any = #free > 0
    return any and free or all, z, any
end

methods.pathToVehicleAdjacent = function(self, vehicle)
    local ok, spots, z, free = pcall(spotsOf, vehicle)
    if not ok then
        if not G.failed then
            G.failed = true
            say("could not work out the spots around the vehicle; using vanilla: " .. tostring(spots))
        end
        return original(self, vehicle)
    end
    local last = math.floor(self:getTargetZ())
    if free and last == z then return original(self, vehicle) end
    self:pathToNearestTable(spots)
    G.hits = G.hits + 1
    if G.hits == 1 then
        say("sent the player to the " .. tostring(vehicle:getScriptName()) .. " on level " .. z .. " (the last walk ended on level "
            .. last .. (free and "" or ", no free side") .. "); logged once per session.")
    end
end
