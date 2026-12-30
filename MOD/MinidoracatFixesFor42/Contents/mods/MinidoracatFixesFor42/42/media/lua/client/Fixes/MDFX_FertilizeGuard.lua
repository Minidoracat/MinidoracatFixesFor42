--[[
MDFX_FertilizeGuard — 沒有肥料可用時，施肥游標不亮、點了不排動作（玩家端＋單人）
伺服器端那一半是 server/Fixes/MDFX_FertilizeGuardServer.lua；兩支合起來是 docs/fixes.md 的 MDFX_FertilizeGuard。

【缺陷】（行號為 42.23.0 原版 Lua）
施肥游標只要身上有堆肥就亮（client/Farming/ISUI/ISFarmingMenu.lua:1368），點下去卻只會去拿化肥（:1408-1410）。
化肥用完、身上只剩堆肥時拿不到，就把手上那件（或 nil）排進去（:1412）。手上是空的時，動作在 `start`、`update` 每幀拋錯。
袋子還沒拿到手上就連點幾株時，每點一次都再排一次「拿到手上」。袋子在前一株用完後，多排的那次找不到袋子，
後面整列都會被取消（ISEquipWeaponAction.lua:5-12、ISTimedActionQueue.lua:134-146）。施肥與堆肥兩個選項都是。

【後果】
游標顯示可以施、點了沒反應，點一次玩家電腦噴四、五百個錯誤（動作期間每幀一個）。手上是鏟子時鏟子會被當成肥料用掉。

【本補丁】
- 游標與點下去的那兩支（右鍵選單的第一株、之後用游標點的）：身上有化肥，或手上那件本身就是化肥，才照原版；否則游標不亮、不排動作。
  堆肥用原版的「堆肥」選項，那兩支同理只認堆肥。
- 先排好幾株、輪到時已經沒有肥料的：不做倒肥料的動作、不送給伺服器，立刻接下一個
  （單人緊接著的那一株會在扣料之前就開始，動作照樣做完，由伺服器端那支擋下、不施也不扣）。
  為了施肥而排的「拿到手上」也一樣：那一袋已經用完就跳過，不讓它變成無效的動作。

【零行為差異】
拿得到肥料時完全照原版：排進去的動作、次序與時間都不變。

【不遮蔽不認識的錯誤】
只做前置判斷，不包 pcall。

【安裝機制】
檔案載入時包（原版 client 檔先於所有 MOD 執行），marker 存 wrapper 本身，重複載入不再包。選單那五支只包原版自己的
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

-- 原版會用到的那件：身上有這個類型就拿它，否則是手上那件（ISFarmingMenu.lua:1323-1325、1340-1344、1406-1410、1424-1428）
local function canUse(kind, player, handItem)
    return player:getInventory():containsTypeRecurse(kind) or MDFX_Guard.isFertilizer(handItem, kind)
end

-- 直接算做完，不送給伺服器：沒裝本 MOD 的伺服器會把空沙袋當肥料用掉
local function skip(self)
    self.action:setCustomRemoteTimedActionSync(true)
    self:forceComplete()
end

if type(action) ~= "table" or type(action.start) ~= "function" then
    MDFX_Guard.warnOnce(NAME .. ":shape", NAME .. " NOT installed: vanilla ISFertilizeAction shape changed. See docs/fixes.md " .. NAME)
elseif action[NAME] ~= action.start then
    local start = action.start
    action.start = function(self)
        if self.item and not MDFX_Guard.isFertilizer(self.item, nil) then return skip(self) end
        return start(self)
    end
    action[NAME] = action.start
end

if type(menu) == "table" and menu[NAME] ~= nil and menu[NAME] == menu.onFertilize then return end
if not (fromVanilla("isFertilizeValid") and fromVanilla("onFertilizeSquareSelected") and fromVanilla("onFertilize")
    and fromVanilla("onCompostSquareSelected") and fromVanilla("onCompost")) then
    MDFX_Guard.warnOnce(NAME .. ":menu", NAME .. " NOT installed on the farming menu: ISFarmingMenu is missing or replaced by another mod. See docs/fixes.md " .. NAME)
    return
end

-- 輪到時那一袋已經用完就跳過。原版那時是無效的動作，引擎會把後面排的全部清掉。
-- 四支各自看當下：單人會先開始這個動作、才扣完前一株的肥料（IsoGameCharacter.java:9205-9212），原版後兩支會去碰用完的那袋
local function skipWhenSpent(equip)
    local isValid, start, perform, complete = equip.isValid, equip.start, equip.perform, equip.complete
    local function left(self) return MDFX_Guard.isFertilizer(self.item, nil) end
    equip.isValid = function(self) return not left(self) or isValid(self) end
    equip.start = function(self) return (left(self) and start or skip)(self) end
    equip.perform = function(self) return (left(self) and perform or ISBaseTimedAction.perform)(self) end
    equip.complete = function(self) return not left(self) or complete(self) end
end

-- 排一株，只處理這次排進來、把肥料「拿到手上」的動作（搬進背包的那個動作，原版自己會處理東西不在的情況）
local function queue(player, run)
    local list, old = ISTimedActionQueue.getTimedActionQueue(player).queue, {}
    for i = 1, #list do old[list[i]] = true end
    run()
    for i = 1, #list do
        local act = list[i]
        if not old[act] and act.Type == "ISEquipWeaponAction" and MDFX_Guard.isFertilizer(act.item, nil) then skipWhenSpent(act) end
    end
end

local isValid, onSquare, onFertilize = menu.isFertilizeValid, menu.onFertilizeSquareSelected, menu.onFertilize
local onCompostSquare, onCompost = menu.onCompostSquareSelected, menu.onCompost

menu.isFertilizeValid = function(self)
    if not isValid(self) then return false end
    local player = menu.cursor.character
    return canUse("Fertilizer", player, player:getPrimaryHandItem())
end

menu.onFertilizeSquareSelected = function(self)
    local player = menu.cursor.character
    if canUse("Fertilizer", player, player:getPrimaryHandItem()) then queue(player, function() onSquare(self) end) end
end

menu.onCompostSquareSelected = function(self)
    local player = menu.cursor.character
    if canUse("CompostBag", player, player:getPrimaryHandItem()) then queue(player, function() onCompostSquare(self) end) end
end

-- 選單帶的是打開選單那一刻手上的東西，照原版核對那一件
menu.onFertilize = function(worldobjects, handItem, plant, sq, player)
    if canUse("Fertilizer", player, handItem) then
        queue(player, function() onFertilize(worldobjects, handItem, plant, sq, player) end)
    end
end

menu.onCompost = function(worldobjects, handItem, plant, sq, player)
    if canUse("CompostBag", player, handItem) then
        queue(player, function() onCompost(worldobjects, handItem, plant, sq, player) end)
    end
end
menu[NAME] = menu.onFertilize
