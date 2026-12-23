--[[
MDFX_TrailerAnimalWaterGuard — 車尾在水上時不能從拖車卸下動物，動物留在車上（三端）

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
從載動物的拖車卸下動物（右鍵選單、拖車動物面板的「移除」與「抓取」）全部走 `ISRemoveAnimalFromTrailer`
（shared/TimedActions/Animals/ISRemoveAnimalFromTrailer.lua）。`isValid`（:5-7）固定回 true，`complete`（:31-32）
第一行就呼叫 `BaseVehicle.removeAnimalFromTrailer`（BaseVehicle.java:10772-10806）：先把動物從車上的清單拿掉，
再放到車尾出口（`AnimalEntry` 區中心）那一格。這一路都沒有先看那一格能不能放動物，而水上放不了。

【後果】
車尾出口在水上時，動物離開了拖車，卻沒有正常放到地上。

【本補丁】
包裝 `ISRemoveAnimalFromTrailer` 的兩支函式，在動物離開拖車之前先看出口那一格：

1. `isValid`（玩家端與單人，動作開始前與進行中每幀）：出口是水就回 false，動作不開始或中斷，頭上顯示一次原因。
2. `complete`（伺服器與單人）：出口是水就回 false，不呼叫原函式。伺服器不跑 Lua 的 `isValid`
   （NetTimedAction.java:117-120），所以這裡一定要自己再看一次；回 false 走原版的 Reject，玩家端取消動作。

出口那一格用 `getSquareForArea("AnimalEntry")`（BaseVehicle.java:11671-11676），取整與高度的算法和
`removeAnimalFromTrailer` 相同；是不是水用引擎放動物時自己用的 `isWaterSquare()`（IsoAnimal.java:295-297）。
那一格沒載入時引擎不當成水，這裡也照原版。

顯示的字用原版已有的兩句（各語言都有）組成：「門被擋住了. (水)」。

【和原版的差異】
只有出口那一格是水時不同：原版會卸下，現在不卸、動物留在車上；把車移到出口不是水的地方就能照常卸。
出口不是水的一律原樣呼叫原函式，貼牆、圍欄裡能不能卸都照原版。

【不遮蔽不認識的錯誤】
只有看出口那一步包 `pcall`，出錯時印一次、照原版做；原函式不包，它的錯與回傳值原樣外洩。

【安裝機制】
兩個 wrapper 記在 class 表的 `MDFX_trailerAnimalWaterGuard`：重複載入不再包；後載 MOD 換掉其中一支時，
`OnGameBoot` 復查把「他的版本」當新 original 再包一層。比本補丁更晚的替換不在保證範圍。
不走 `MDFX_Guard.wrap`：那支只在專用伺服器安裝，這裡三端都要。

【退場條件】
官方在卸下之前自己檢查出口那一格（`ISRemoveAnimalFromTrailer` 或 `removeAnimalFromTrailer`），或水上改成放得了動物。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

local NAME = "MDFX_TrailerAnimalWaterGuard"

local function readExit(vehicle)
    local sq = vehicle:getSquareForArea("AnimalEntry")
    return sq ~= nil and sq:isWaterSquare()
end

local function exitIsWater(vehicle)
    if vehicle == nil then return false end
    local ok, water = pcall(readExit, vehicle)
    if not ok then
        MDFX_Guard.warnOnce(NAME .. ":check", NAME .. " could not check the square behind the trailer; vanilla behavior kept: "
            .. tostring(water) .. ". See docs/fixes.md " .. NAME)
        return false
    end
    return water
end

local function logKept(vehicle)
    MDFX_Guard.warnOnce(NAME, NAME .. ": the square behind " .. tostring(vehicle:getScriptName()) .. " at "
        .. math.floor(vehicle:getX()) .. "," .. math.floor(vehicle:getY()) .. "," .. math.floor(vehicle:getZ())
        .. " is water; the animal stays in the trailer. Further occurrences not logged this session. See docs/fixes.md " .. NAME)
end

local function wrapIsValid(original)
    return function(self)
        local result = original(self)
        if not result or not exitIsWater(self.vehicle) then return result end
        -- 動作被拿掉之前引擎會再問一次，字只顯示一次
        if not self.mdfxWaterShown then
            self.mdfxWaterShown = true
            logKept(self.vehicle)
            HaloTextHelper.addBadText(self.character,
                getText("IGUI_PlayerText_DoorBlocked") .. " (" .. getText("Fluid_Name_Water") .. ")")
        end
        return false
    end
end

local function wrapComplete(original)
    return function(self)
        if not exitIsWater(self.vehicle) then return original(self) end
        logKept(self.vehicle)
        return false
    end
end

local function install()
    local cls = ISRemoveAnimalFromTrailer
    if type(cls) ~= "table" or type(cls.isValid) ~= "function" or type(cls.complete) ~= "function" then
        MDFX_Guard.warnOnce(NAME .. ":shape", NAME
            .. " NOT installed: vanilla ISRemoveAnimalFromTrailer shape changed; re-check docs/fixes.md")
        return
    end
    local mine = cls.MDFX_trailerAnimalWaterGuard or {}
    cls.MDFX_trailerAnimalWaterGuard = mine
    if cls.isValid ~= mine.isValid then
        mine.isValid = wrapIsValid(cls.isValid)
        cls.isValid = mine.isValid
    end
    if cls.complete ~= mine.complete then
        mine.complete = wrapComplete(cls.complete)
        cls.complete = mine.complete
    end
end

install()
if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(install)
end
