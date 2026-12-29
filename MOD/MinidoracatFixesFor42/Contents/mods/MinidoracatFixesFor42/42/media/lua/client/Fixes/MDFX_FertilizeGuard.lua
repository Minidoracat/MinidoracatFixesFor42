--[[
MDFX_FertilizeGuard — 沒有肥料可用時，施肥游標不亮、點了不排動作（玩家端＋單人）
伺服器端那一半是 server/Fixes/MDFX_FertilizeGuardServer.lua；兩支合起來是 docs/fixes.md 的 MDFX_FertilizeGuard。

【缺陷】（行號為 42.23.0 原版 Lua）
施肥游標只要身上有堆肥就亮（client/Farming/ISUI/ISFarmingMenu.lua:1368），點下去卻只會去拿化肥（:1408-1410）。
化肥用完、身上只剩堆肥時拿不到，就把手上那件（或 nil）排進去（:1412）。手上是空的時，動作在 `start`、`update` 每幀拋錯。

【後果】
游標顯示可以施、點了沒反應，點一次玩家電腦噴約 500 個錯誤。手上是鏟子時鏟子會被當成肥料用掉。

【本補丁】
- 游標與點下去的那兩支（右鍵選單的第一株、之後用游標點的）：身上有化肥，或手上那件本身就是肥料或堆肥，才照原版；否則游標不亮、不排動作。
  堆肥照舊用原版的「堆肥」選項。
- 先排好幾株、輪到時已經沒有肥料的：不做倒肥料的動作，立刻接下一個。

【零行為差異】
拿得到肥料時完全照原版。

【不遮蔽不認識的錯誤】
只做前置判斷，不包 pcall。

【安裝機制】
檔案載入時包（原版 client 檔先於所有 MOD 執行），marker 存 wrapper 本身，重複載入不再包。選單那三支只包原版自己的
（getFilenameOfClosure 指向原版 ISFarmingMenu.lua、路徑不含 /mods/）：別的 MOD 換掉時可能自己加了肥料，不替它判斷。

【退場條件】
官方讓施肥游標在只有堆肥時不亮，而且沒有肥料時不排 `ISFertilizeAction`。
]]

local NAME = "MDFX_FertilizeGuard"
local VANILLA_FILE = "/media/lua/client/farming/isui/isfarmingmenu.lua"

local menu, action = ISFarmingMenu, ISFertilizeAction

local function fromVanilla(name)
    local fn = type(menu) == "table" and menu[name]
    if type(fn) ~= "function" or type(getFilenameOfClosure) ~= "function" then return false end
    local ok, file = pcall(getFilenameOfClosure, fn)
    local path = ok and type(file) == "string" and string.lower((string.gsub(file, "\\", "/"))) or ""
    return string.sub(path, -#VANILLA_FILE) == VANILLA_FILE and not string.find(path, "/mods/", 1, true)
end

-- 原版會用到的那件：身上有化肥就拿化肥，否則是手上那件（ISFarmingMenu.lua:1323-1325、1406-1410）
local function canFertilize(player, handItem)
    return player:getInventory():containsTypeRecurse("Fertilizer") or MDFX_Guard.isFertilizer(handItem)
end

if type(action) ~= "table" or type(action.start) ~= "function" then
    MDFX_Guard.warnOnce(NAME .. ":shape", NAME .. " NOT installed: vanilla ISFertilizeAction shape changed. See docs/fixes.md " .. NAME)
elseif action[NAME] ~= action.start then
    local start = action.start
    action.start = function(self)
        if self.item and not MDFX_Guard.isFertilizer(self.item) then
            self:forceComplete()
            return
        end
        return start(self)
    end
    action[NAME] = action.start
end

if type(menu) == "table" and menu[NAME] ~= nil and menu[NAME] == menu.onFertilize then return end
if not (fromVanilla("isFertilizeValid") and fromVanilla("onFertilizeSquareSelected") and fromVanilla("onFertilize")) then
    MDFX_Guard.warnOnce(NAME .. ":menu", NAME .. " NOT installed on the farming menu: ISFarmingMenu is missing or replaced by another mod. See docs/fixes.md " .. NAME)
    return
end

local isValid, onSquare, onFertilize = menu.isFertilizeValid, menu.onFertilizeSquareSelected, menu.onFertilize

menu.isFertilizeValid = function(self)
    if not isValid(self) then return false end
    local player = menu.cursor.character
    return canFertilize(player, player:getPrimaryHandItem())
end

menu.onFertilizeSquareSelected = function(self)
    local player = menu.cursor.character
    if canFertilize(player, player:getPrimaryHandItem()) then onSquare(self) end
end

-- 選單帶的是打開選單那一刻手上的東西，照原版核對那一件
menu.onFertilize = function(worldobjects, handItem, plant, sq, player)
    if canFertilize(player, handItem) then onFertilize(worldobjects, handItem, plant, sq, player) end
end
menu[NAME] = menu.onFertilize
