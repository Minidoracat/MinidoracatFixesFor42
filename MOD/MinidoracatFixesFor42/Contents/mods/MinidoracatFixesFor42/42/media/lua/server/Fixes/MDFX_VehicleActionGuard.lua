--[[
MDFX_VehicleActionGuard — 強化伺服器端驗證：車輛零件、油料、輪胎、車門、車窗的動作照原版選單的條件檢查

【缺陷】（前八列的行號為 42.22.2 原版 Lua，後六列為 42.23.0）
多人遊戲的下列車輛動作由伺服器執行完成的那一步（shared/Vehicles/TimedActions/ 與 shared/TimedActions/ISSmashWindow.lua）。
本補丁讓伺服器完成這些動作時，照原版選單給那個選項的條件再檢查一次（各項依據見下表）。
【後果】屬攻擊面分析，依家族保密規則只寫在本機知識庫（fixes-dev 的 references/timed-actions.md）。

【本補丁】（只在 `isServer()`；每個 class 一個 `MDFX_Guard.wrap`）
| 動作 | 包的函式 | 依序檢查（第一項不符就拒絕） | 原版選單依據 |
|---|---|---|---|
| ISUninstallVehiclePart | complete | 機械作弊帳號整支放行 → 零件表有 uninstall.test → 那支 test 回 true → 車外、在零件區附近 | ISVehiclePartMenu.lua:201-232、ISVehicleMechanics.lua:233-239 |
| ISInstallVehiclePart | complete | 機械作弊帳號整支放行 → 槽位是空的 → 物品在主背包 → 物品型別裝得進這個槽位 → install.test 回 true → 車外、在零件區附近 | ISVehiclePartMenu.lua:163-199、ISVehicleMechanics.lua:241-270 |
| ISTakeGasolineFromVehicle | serverStart、complete | 零件是油箱 → 身上的油桶是空的或裝汽油 → 身上有虹吸管 → 車外、在油箱口附近 | ISVehicleMenu.lua:1064-1081、ISVehiclePartMenu.lua:270-284 |
| ISAddGasolineToVehicle | serverStart、complete | 零件是油箱 → 身上的油桶裝著汽油 → 車外、在油箱口附近 | ISVehicleMenu.lua:1064-1065、ISVehiclePartMenu.lua:256-268 |
| ISInflateTire | complete、serverStop | 零件是裝著輪胎的胎壓容器 → 身上有打氣筒 → 目標胎壓在 0～容量＋5 → 車外、在輪胎附近 | ISVehicleMechanics.lua:290-296、ISVehiclePartMenu.lua:290-303 |
| ISOpenCloseVehicleWindow | complete | 零件有車窗 → 坐在這台車上 → 車窗可開關、沒破、已安裝 | ISVehicleMenu.lua:160-170、ISVehiclePartMenu.lua:346-357 |
| ISSmashVehicleWindow | complete | 零件有車窗 → 車窗打得破 → 坐在這台車上，或車外、在車窗附近 | 位置同下一列 |
| ISSmashWindow（只管車窗） | complete | 目標不是車窗、或車窗已經破了，交給原函式；其餘照上一列的位置規則 | ISVehicleMenu.lua:346-353、ISVehiclePartMenu.lua:367-377、ISVehicleMechanics.lua:285-286 |
| ISDeflateTire | complete、serverStop | 零件是裝著輪胎的胎壓容器 → 車外、在輪胎附近 | ISVehicleMechanics.lua:309、ISVehiclePartMenu.lua:311-317 |
| ISRefuelFromGasPump | complete、serverStop | 零件是油箱 → 加油機還在 → 加油機開始時有油 → 加油機在車旁（到車心 ≤ 車身半對角線＋7 格）→ 車外、在油箱口附近 | ISVehicleMenu.lua:1086-1094、ISVehiclePartMenu.lua:25-47、:234-247 |
| ISHotwireVehicle | complete | 坐在駕駛座 → 電子 ≥1 且機械 ≥2，或有竊賊特質 | ISVehicleMenu.lua:109-117 |
| ISRemoveBurntVehicle | complete | 車還在世界上 → 身上有焊接面罩 → 車外、在車旁（到車心 ≤ 車身半對角線＋3 格） | ISVehicleMenu.lua:618-648、:883-891 |
| ISOpenVehicleDoor | complete | 零件有門 → 零件屬於這台車 → 坐在這台車上，或車外、在車旁（到車心 ≤ 車身半對角線＋6 格或 11 格，照伺服器設定決定） | ISVehicleMenu.lua:318-331、:1225-1238、:1462-1476、:1593-1603 |
| ISRepairLightbar（只管 lightbar 零件） | complete | 車況未滿 → 主背包裡的警示燈物品 → 機械等級 ≥ 車種的引擎維修等級 → 身上有沒壞的螺絲起子 → 車外、在車旁（到車心 ≤ 車身半對角線＋6 格） | ISVehicleMechanics.lua:20-22、:343-344、:451-460、:1567-1569 |
- 「車外、在附近」＝沒坐在任何車上，而且到那一區中心的水平距離 ≤ 區域半對角線＋2 格（`MDFX_Guard.areaReach`，
  同 MDFX_TakeEnginePartsGuard）。拆裝用零件表自帶的區域（沒有就用零件的區域），其餘用零件的區域。原版選單會先下車、
  走到這一區中心（ISVehiclePartMenu.lua:165-174、:203-209 等處）。
- 「車外、在車旁」＝沒坐在任何車上，而且到車心的水平距離 ≤ 車身半對角線＋N 格（`MDFX_Guard.vehicleReach`）。原版選單在這幾個
  動作不一定走到零件那一區：開門可能是為了在另一區拆裝零件（例：在車尾換消音器先開引擎蓋），修警示燈只下車、不走位
  （機械視窗離車心超過 6 格自動關），移除燒毀車走到車心那格旁邊。
  開門的 N 照伺服器設定的現值決定，每次判定時讀；讀不到就用 6 格。拒絕行印的是當次實際用的門檻。
- 接線沿用原版動作的 MOD 用法（例：MinidoracatAnyCar 的配鑰匙、拆短接）帶著自己的欄位時交給它，由它在伺服器上自己檢查；
  沿用移除燒毀車的 MOD 用法（例：MinidoracatAnyCar 拆完好的車）條件和原版相同，照樣檢查。
- 拆裝的 test 由伺服器照零件表的名稱呼叫（同 BaseVehicle.canInstallPart／canUninstallPart），工具、配方、職業、特質、
  鑰匙都由它判，MOD 車輛的自訂 test 與包了鑰匙規則的 MOD（例：Tesla 的車卡）照樣生效。
- 拆裝的 test 拒絕時，log 另寫出當下不符的是零件表的哪幾項（`unmet`）。只在真的要印那一行時才找，不影響放行或拒絕；
  test 不是原版的、找不到或找的時候出錯就寫 cause unknown。技能不在其中：原版的 test 不會因為技能不足拒絕。
- 「油箱」＝內容型別以 Gasoline 開頭的容器零件：原版油箱是 Gasoline，MOD 的油罐（例：Tsar's Common Library 的
  Gasoline Storage）也用這個開頭，它們走的是原版的加油、抽油選單。
- 每個動作只判一次，結論存在動作表上，之後的函式沿用。抽油、加油在開始時判，拒絕時讓動作立刻結束，完成那一步回 false。
  打氣、放氣、加油機加油拒絕時把伺服器上的胎壓或油量再同步一次給客戶端（客戶端在動作進行中自己先改了畫面上的量）；
  加油機加油另把這次從加油機扣掉的量加回去。
- 動作的參數是 nil、原版自己就回 false 或不做事的情況交給原函式。拒絕時不呼叫原函式、回 false。
- 拒絕的 log 以連線計額度（每個連線最多 LOG_LIMIT 行，記住的連線超過 MAX_TRACKED 個就整表重算；`MDFX_Guard.refusalLog`）。
  其他診斷行見 docs/fixes.md 的 Log 節。

【行為差異】（前八個動作使用者 2026-12-06 同意）
- 拆、裝、打氣、破窗完成時角色已不在那一區附近（例：車被別人開走）就拒絕；拆、裝（機械作弊帳號除外）、抽油、加油、打氣
  時坐在車上就拒絕。
- 兩人同時把零件裝進同一個槽位時，後完成的那位被拒絕，物品留在他身上。
- 開關車窗要坐在這台車上。原版選單只有一條路徑受影響：管理員、moderator 或 debug 模式坐在別台車上時，從機械視窗開關這台車的窗。
- 打氣中途停下時，不符合條件的不寫入胎壓。
- 拆裝的工具、配方、職業、鑰匙在完成時由伺服器再判一次。
（以下是 42.23.0 新增的六個動作）
- 放氣、加油機加油、移除燒毀車、開門、修警示燈完成時已不在附近就拒絕；放氣、加油機加油、移除燒毀車、修警示燈時坐在車上就拒絕；
  坐在別台車上開這台車的門被拒絕。
- 放氣、加油機加油中途停下時，不符合條件的不寫入。
- 修警示燈的物品、技能、螺絲起子與移除燒毀車的面罩在完成時再判一次；兩人同修一個警示燈、先完成的那位已修滿時，
  後完成的那位被拒絕；兩人同拆一台燒毀車時後完成的那位被拒絕（車已不在）。
- 加油機加油被拒時，把這次從加油機扣掉的量加回去（最多回到開始時的存量）；做完那一刻才被拒時，
  客戶端收到拒絕前的最後一次 update 可能再扣一些。
照原版選單操作的其他情況與原版相同。機械作弊帳號拆裝零件時照原版選單放行，其他動作照查。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`：`isServer()` 閘門、形狀檢查、marker 冪等、`OnGameBoot` 復查、診斷節流、log 額度與距離。
在 shared/ 包這些函式的 MOD 先載入，本補丁包到它的版本；開服之後才包上來的 MOD（例：VehicleManager 的權限檢查）在外層，
它拒絕時本補丁不會跑。

【退場條件】
官方調整這些車輛動作的規則時重新評估。遊戲更新後跑 `python scripts/check_vanilla_alignment.py`：
它在官方改了這些函式或原版選單的條件時轉紅。
]]

local NAME = "MDFX_VehicleActionGuard"
local LOG_LIMIT = 20   -- 每個連線記幾行拒絕
local MAX_TRACKED = 500 -- 記住幾個連線的額度；超過就整表重來，長時間不重啟也不會一直長

local function warnOnce(key, message)
    MDFX_Guard.warnOnce("vehicleActionGuard:" .. key, NAME .. " " .. message .. " See docs/fixes.md " .. NAME)
end

-- 車外、在那一區附近。nil＝沒有拒絕原因
local function outside(chr, vehicle, areaId)
    if chr:getVehicle() ~= nil then return "seated in a vehicle" end
    local dist, reach = MDFX_Guard.areaReach(vehicle, areaId, chr)
    if dist == nil then
        local name = tostring(vehicle:getScript():getName())
        warnOnce("area:" .. name .. ":" .. tostring(areaId),
            "could not find the " .. MDFX_Guard.clip(areaId) .. " area of a " .. MDFX_Guard.clip(name) .. ".")
        return nil
    end
    if dist > reach then return "too far from the part", dist, reach end
    return nil
end

-- 照原版 VehicleUtils.getItems（server/Vehicles/Vehicles.lua:1026-1052）的內文收物品，容器只看角色身上（含袋子）。
-- 沒有腳本物品的不收：它們讀標籤會出錯，也不會是工具
local function itemsOn(chr)
    local typeToItem, tagToItem = {}, {}
    local items = chr:getInventory():getAllEvalRecurse(function(item) return item:getCondition() > 0 end)
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        local script = item:getScriptItem()
        if script ~= nil then
            local fullType = item:getFullType()
            typeToItem[fullType] = typeToItem[fullType] or {}
            table.insert(typeToItem[fullType], item)
            for _, tag in ipairs(item:getTags():toArray()) do
                tagToItem[tag] = tagToItem[tag] or {}
                table.insert(tagToItem[tag], item)
            end
            if instanceof(item, "Moveable") and item:getWorldSprite() then
                local scriptType = script:getFullName()
                if scriptType ~= fullType then
                    typeToItem[scriptType] = typeToItem[scriptType] or {}
                    table.insert(typeToItem[scriptType], item)
                end
            end
        end
    end
    return typeToItem, tagToItem
end

-- 沿 _G 找點號名稱的函式（同 LuaManager.getFunctionObject 與 VehicleUtils.callLua 的走法）
local function resolve(name)
    local t, i = _G, 1
    while type(t) == "table" do
        local dot = string.find(name, ".", i, true)
        if not dot then return t[string.sub(name, i)] end
        t = t[string.sub(name, i, dot - 1)]
        i = dot + 1
    end
    return nil
end

local NOT_MET = "part requirements not met"

-- 呼叫拆裝的 test，前後全域狀態不變。同 pcall 回 ok, 結果
local function runTest(fn, vehicle, part, chr)
    local mechanics, getItems = ISVehicleMechanics, VehicleUtils.getItems
    if mechanics == nil then ISVehicleMechanics = { cheat = false } end
    VehicleUtils.getItems = function() return itemsOn(chr) end
    local ok, result = pcall(fn, vehicle, part, chr)
    ISVehicleMechanics, VehicleUtils.getItems = mechanics, getItems
    return ok, result
end

local brokenTests = {} -- 在伺服器上出錯過的「test|車種|零件」組合（Kahlua 連 pcall 接住的錯也每次印堆疊）

-- 零件表的 install／uninstall 那一節的 test。回 nil 或拒絕原因
local function partTest(tbl, missing, vehicle, part, chr)
    local name = tbl and tbl.test
    if type(name) ~= "string" then return missing end
    local key = name .. "|" .. tostring(vehicle:getScript():getFullName()) .. "|" .. tostring(part:getId())
    if brokenTests[key] then return nil end
    local fn = resolve(name)
    if type(fn) ~= "function" then return missing end
    local ok, result = runTest(fn, vehicle, part, chr)
    if not ok then
        brokenTests[key] = true
        warnOnce("test:" .. name, "could not run the part test " .. MDFX_Guard.clipTo(name, 64) .. " on the server ("
            .. MDFX_Guard.clipTo(result, 120) .. ").")
        return nil
    end
    if result ~= true then return NOT_MET end
    return nil
end

local function vanillaTest(name)
    local ok, file = pcall(getFilenameOfClosure, resolve(name))
    if not ok or type(file) ~= "string" then return false end
    local path = string.lower((string.gsub(file, "\\", "/")))
    return string.find(path, "/mods/", 1, true) == nil and string.sub(path, -21) == "vehicles/vehicles.lua"
end

-- 找原因時會再呼叫一次的原版函式。RequiredKeyNotFound 不列：有 MOD 換它來加自己的鑰匙（例：Tesla 的車卡），照現在那支的答案寫
local HELPERS = { "VehicleUtils.testProfession", "VehicleUtils.testRecipes", "VehicleUtils.testTraits", "VehicleUtils.testItems" }

-- 只供 log：當下不符的是零件表的哪幾項，條件與順序照原版 test（Vehicles.lua:894-958）。用到的函式不是原版的就回空表
local function unmet(vehicle, part, chr, kind)
    local tbl, list = part:getTable(kind), {}
    -- 拆電池的 test 會再呼叫 UninstallTest.Default，兩支都要是原版的
    local default = kind == "install" and "Vehicles.InstallTest.Default" or "Vehicles.UninstallTest.Default"
    if not vanillaTest(tbl.test) or not vanillaTest(default) then return list end
    -- 同檔的其他函式不套這份條件
    local test = resolve(tbl.test)
    local battery = kind == "uninstall" and test == Vehicles.UninstallTest.Battery and test ~= resolve(default)
    if not battery and test ~= resolve(default) then return list end
    for _, name in ipairs(HELPERS) do
        if not vanillaTest(name) then return list end
    end
    local function add(text, value)
        list[#list + 1] = text .. (value and MDFX_Guard.clipTo(value, 64) or "")
    end
    local function installed(id)
        local other = vehicle:getPartById(id)
        return other ~= nil and other:getInventoryItem() ~= nil
    end
    local function each(names, test, text)
        if not names or names == "" then return end
        for _, name in ipairs(names:split(";")) do
            if not test(chr, name) then add(text, name) end
        end
    end

    if kind == "install" then
        each(tbl.requireInstalled, function(_, id) return installed(id) end, "part not installed ")
    else
        if part:getInventoryItem() == nil then add("already uninstalled", nil) end
        if tbl.requireUninstalled and installed(tbl.requireUninstalled) then
            add("part still installed ", tbl.requireUninstalled)
        end
    end
    if not VehicleUtils.testProfession(chr, tbl.professions) then add("needs profession ", tbl.professions) end
    each(tbl.recipes, VehicleUtils.testRecipes, "unknown recipe ")
    each(tbl.traits, VehicleUtils.testTraits, "missing trait ")
    local types, tags = itemsOn(chr)
    for _, item in pairs(tbl.items or {}) do
        if not VehicleUtils.testItems(chr, { item }, types, tags) then
            local name = (item.type or "") .. (item.type and item.tags and " or " or "") .. (item.tags or "")
            add("missing item ", name ~= "" and name or "?") -- 零件表那一格沒寫型別也沒寫標籤
        end
    end
    if kind == "uninstall" and tbl.requireEmpty then
        local container, seat = part:getItemContainer(), part:getContainerSeatNumber()
        if round(part:getContainerContentAmount(), 3) > 0 or (container and not container:isEmpty()) then add("not empty", nil) end
        if seat ~= -1 and vehicle:getCharacter(seat) ~= nil then add("seat occupied", nil) end
    end
    if VehicleUtils.RequiredKeyNotFound(part, chr) then add("missing vehicle key", nil) end
    if battery and (vehicle:isEngineStarted() or vehicle:isEngineRunning()) then
        add("engine not stopped", nil)
    end
    return list
end

-- 找不到或找的時候出錯都回 cause unknown
local function causes(a, kind)
    local ok, list = runTest(function(v, part, chr) return unmet(v, part, chr, kind) end, a.vehicle, a.part, a.character)
    return ok and #list > 0 and table.concat(list, ", ") or "cause unknown"
end

-- 原版油箱是 Gasoline；MOD 的油罐也用這個開頭（例：Tsar's Common Library 的 Gasoline Storage）
local function fuelTank(part)
    local kind = part:isContainer() and part:getContainerContentType()
    return type(kind) == "string" and string.find(kind, "Gasoline", 1, true) == 1
end

-- 裝著輪胎的胎壓容器（打氣、放氣）
local function inflatable(part)
    return part:isContainer() and part:getContainerContentType() == "Air" and part:getInventoryItem() ~= nil
end

-- 拒絕後把伺服器上的胎壓或油量送回客戶端
local function sendPart(a)
    a.vehicle:transmitPartModData(a.part)
end

-- 加油機加油拒絕後：先把油箱送回客戶端，再把客戶端照進度從加油機扣掉的量加回去（扣法同原版 update，
-- ISRefuelFromGasPump.lua:41-43；complete 算全部、serverStop 照伺服器上的進度）。只加回這個動作扣的，
-- 別人同時從這台加油機取的油照算；最多回到開始時的存量。pumpStart／pumpTarget 是伺服器開始動作時自己算的
-- （getDuration）；沒扣到（不是有油的加油機時也是）或加油機不在格子上就不寫
local function restorePump(a, hook)
    sendPart(a)
    local pump, start, target = a.fuelStation, a.pumpStart, a.pumpTarget
    if type(start) ~= "number" or type(target) ~= "number" or pump:getObjectIndex() == -1 then return end
    local progress = hook == "complete" and 1 or a.netAction:getProgress()
    local taken = start - math.ceil(start + (target - start) * progress)
    if taken <= 0 then return end
    pump:setPipedFuelAmount(math.min(start, pump:getPipedFuelAmount() + taken))
end

-- 身上（含袋子）的流體容器；不是就回 nil
local function carriedFluid(item, chr)
    if not instanceof(item, "InventoryItem") or item:getOutermostContainer() ~= chr:getInventory() then return nil end
    return item:getFluidContainer()
end

local function fits(types, item)
    if types:contains(item:getFullType()) then return true end
    -- 原版選單也收搬運中家具的腳本型別（Vehicles.lua:1040-1046）
    local script = instanceof(item, "Moveable") and item:getWorldSprite() ~= nil and item:getScriptItem()
    return script ~= nil and script ~= false and types:contains(script:getFullName())
end

local function smashPlace(chr, part)
    local v = part:getVehicle()
    if chr:getVehicle() == v then return nil end
    return outside(chr, v, part:getArea())
end

-- 車身半對角線之外再容許幾格（依據見檔頭）
local LIGHTBAR_RANGE, BURNT_RANGE, PUMP_RANGE = 6, 3, 7
local DOOR_RANGE, DOOR_RANGE_WIDE = 6, 11

-- 開門容許幾格，照伺服器設定的現值。讀取出錯在這裡接住，當成讀不到
local function doorRange()
    local ok, wide = pcall(function() return getServerOptions():getOption("AntiCheatPlayer") == "4" end)
    return ok and wide and DOOR_RANGE_WIDE or DOOR_RANGE
end

-- 車外、在車旁。nil＝沒有拒絕原因
local function nearVehicle(chr, vehicle, range)
    if chr:getVehicle() ~= nil then return "seated in a vehicle" end
    local dist, reach = MDFX_Guard.vehicleReach(vehicle, chr:getX(), chr:getY(), range)
    if dist > reach then return "too far from the vehicle", dist, reach end
    return nil
end

-- 同原版 ISVehicleMenu 的 predicateWeldingMask
local function isWeldingMask(item)
    return item:hasTag(ItemTag.WELDING_MASK) or item:getType() == "WeldingMask"
end

local function notBroken(item)
    return not item:isBroken()
end

-- 每個 class 一條規則：skip＝交給原函式（參數不齊、原版自己就不做事），check＝nil 或拒絕原因（距離那一道另回距離與門檻）
local RULES = {
    {
        class = "ISUninstallVehiclePart", what = "uninstalling a part", hooks = "complete", tbl = "uninstall",
        skip = function(a) return a.part == nil or a.vehicle == nil end,
        check = function(a)
            local part, chr, v = a.part, a.character, a.vehicle
            if chr:isMechanicsCheat() then return nil end
            local tbl = part:getTable("uninstall")
            local why = partTest(tbl, "the part cannot be uninstalled", v, part, chr)
            if why then return why end
            return outside(chr, v, tbl.area or part:getArea())
        end,
    },
    {
        class = "ISInstallVehiclePart", what = "installing a part", hooks = "complete", tbl = "install",
        skip = function(a) return a.item == nil or a.part == nil or a.vehicle == nil end,
        check = function(a)
            local part, item, chr, v = a.part, a.item, a.character, a.vehicle
            if chr:isMechanicsCheat() then return nil end
            if part:getInventoryItem() ~= nil then return "slot already has a part" end
            -- 原版完成時從主背包移除這個物品，不找袋子
            if not instanceof(item, "InventoryItem") or item:getContainer() ~= chr:getInventory() then
                return "item not in the main inventory"
            end
            local types = part:getItemType()
            if types == nil or not fits(types, item) then return "item does not fit this slot" end
            local tbl = part:getTable("install")
            local why = partTest(tbl, "the part cannot be installed", v, part, chr)
            if why then return why end
            return outside(chr, v, tbl.area or part:getArea())
        end,
    },
    {
        class = "ISTakeGasolineFromVehicle", what = "siphoning fuel", hooks = "start",
        skip = function(a) return a.item == nil or a.part == nil or a.vehicle == nil end,
        check = function(a)
            local part, chr = a.part, a.character
            if not fuelTank(part) then return "not a fuel tank" end
            local fc = carriedFluid(a.item, chr)
            if not fc or not (fc:isEmpty() or fc:contains(Fluid.Petrol)) then return "no usable fuel container" end
            if chr:getInventory():getFirstTagRecurse(ItemTag.SIPHON_GAS) == nil then return "no siphon hose" end
            return outside(chr, a.vehicle, part:getArea())
        end,
    },
    {
        class = "ISAddGasolineToVehicle", what = "adding fuel", hooks = "start",
        skip = function(a) return a.item == nil or a.part == nil or a.vehicle == nil end,
        check = function(a)
            local part, chr = a.part, a.character
            if not fuelTank(part) then return "not a fuel tank" end
            local fc = carriedFluid(a.item, chr)
            if not fc or not fc:contains(Fluid.Petrol) then return "no fuel container with gasoline" end
            return outside(chr, a.vehicle, part:getArea())
        end,
    },
    {
        class = "ISInflateTire", what = "inflating a tire", hooks = "stop",
        resync = sendPart,
        skip = function(a) return a.part == nil or a.vehicle == nil end,
        check = function(a)
            local part, chr, psi = a.part, a.character, a.psiTarget
            if not inflatable(part) then return "not an inflatable tire" end
            if not chr:getInventory():contains("TirePump", true) then return "no tire pump" end
            -- 原版選單的目標是容量或容量＋5；反過來寫才擋得到 NaN
            if type(psi) ~= "number" or not (psi >= 0 and psi <= part:getContainerCapacity() + 5) then
                return "pressure target out of range"
            end
            return outside(chr, a.vehicle, part:getArea())
        end,
    },
    {
        class = "ISOpenCloseVehicleWindow", what = "operating a window", hooks = "complete",
        skip = function(a) return a.part == nil or a.vehicle == nil end,
        check = function(a)
            local part = a.part
            local w = part:getWindow()
            if w == nil then return "the part has no window" end
            if a.character:getVehicle() ~= a.vehicle then return "not seated in this vehicle" end
            if not w:isOpenable() or w:isDestroyed() or (part:getItemType() ~= nil and part:getInventoryItem() == nil) then
                return "the window cannot be operated"
            end
            return nil
        end,
    },
    {
        class = "ISSmashVehicleWindow", what = "smashing a window", hooks = "complete",
        skip = function(a) return a.part == nil end,
        check = function(a)
            local w = a.part:getWindow()
            if w == nil then return "the part has no window" end
            if not w:isHittable() then return "the window cannot be smashed" end
            return smashPlace(a.character, a.part)
        end,
    },
    {
        -- 建築窗戶照原版；車窗的零件取自車窗本身，不看動作表上的另一個欄位
        class = "ISSmashWindow", what = "smashing a window", hooks = "complete",
        skip = function(a) return not instanceof(a.window, "VehicleWindow") or a.window:isDestroyed() end,
        part = function(a) return a.window:getPart() end,
        check = function(a) return smashPlace(a.character, a.window:getPart()) end,
    },
    {
        class = "ISDeflateTire", what = "deflating a tire", hooks = "stop",
        resync = sendPart,
        skip = function(a) return a.part == nil or a.vehicle == nil end,
        check = function(a)
            if not inflatable(a.part) then return "not an inflatable tire" end
            return outside(a.character, a.vehicle, a.part:getArea())
        end,
    },
    {
        -- 加油機以車心量：MOD 的油罐車可能在另一個油箱區旁找加油機（例：Tsar's Common Library）
        class = "ISRefuelFromGasPump", what = "refueling from a fuel pump", hooks = "stop",
        resync = restorePump,
        skip = function(a) return a.part == nil or a.vehicle == nil or a.fuelStation == nil end,
        check = function(a)
            local part, v = a.part, a.vehicle
            if not fuelTank(part) then return "not a fuel tank" end
            local sq = a.fuelStation:getSquare()
            if sq == nil or a.fuelStation:getObjectIndex() == -1 then return "the fuel pump is gone" end
            -- 原版選單只找有油的加油機（ISVehiclePartMenu.lua:41）；完成時可能剛好加光，所以看開始時的存量
            local start = type(a.pumpStart) == "number" and a.pumpStart or a.fuelStation:getPipedFuelAmount()
            if start <= 0 then return "the fuel pump had no fuel" end
            local dist, reach = MDFX_Guard.vehicleReach(v, sq:getX() + 0.5, sq:getY() + 0.5, PUMP_RANGE)
            if dist > reach then return "the fuel pump is too far from the vehicle", dist, reach end
            return outside(a.character, v, part:getArea())
        end,
    },
    {
        class = "ISHotwireVehicle", what = "hotwiring a vehicle", hooks = "complete",
        skip = function(a) return a.anycar ~= nil end,
        check = function(a)
            local chr = a.character
            local v = chr:getVehicle()
            if v == nil or not v:isDriver(chr) then return "not the driver" end
            if not ((chr:getPerkLevel(Perks.Electricity) >= 1 and chr:getPerkLevel(Perks.Mechanics) >= 2)
                or chr:hasTrait(CharacterTrait.BURGLAR)) then
                return "not skilled enough to hotwire"
            end
            return nil
        end,
    },
    {
        class = "ISRemoveBurntVehicle", what = "removing a burnt vehicle", hooks = "complete",
        skip = function(a) return a.vehicle == nil end,
        check = function(a)
            local chr, v = a.character, a.vehicle
            if v:isRemovedFromWorld() then return "the vehicle is gone" end
            if not chr:getInventory():containsEvalRecurse(isWeldingMask) then return "no welding mask" end
            return nearVehicle(chr, v, BURNT_RANGE)
        end,
    },
    {
        class = "ISOpenVehicleDoor", what = "opening a door", hooks = "complete",
        skip = function(a) return a.part == nil or a.vehicle == nil end,
        check = function(a)
            local part, v = a.part, a.vehicle
            if part:getDoor() == nil then return "the part has no door" end
            if part:getVehicle() ~= v then return "the part is not on this vehicle" end
            -- 下車流程換座後開的是新座位的門，不綁自己的座位
            if a.character:getVehicle() == v then return nil end
            return nearVehicle(a.character, v, doorRange())
        end,
    },
    {
        class = "ISRepairLightbar", what = "repairing a lightbar", hooks = "complete",
        skip = function(a)
            return a.item == nil or a.vehicle == nil or not instanceof(a.part, "VehiclePart") or a.part:getId() ~= "lightbar"
        end,
        check = function(a)
            local part, item, chr, v = a.part, a.item, a.character, a.vehicle
            if part:getCondition() >= 100 then return "lightbar already at full condition" end
            -- 原版完成時從主背包移除這個物品，選單也只看主背包
            if not instanceof(item, "InventoryItem") or item:getContainer() ~= chr:getInventory()
                or not item:hasTag(ItemTag.LIGHTBAR) then
                return "no lightbar item in the main inventory"
            end
            if chr:getPerkLevel(Perks.Mechanics) < v:getScript():getEngineRepairLevel() then return "mechanics skill too low" end
            if chr:getInventory():getFirstTagEvalRecurse(ItemTag.SCREWDRIVER, notBroken) == nil then return "no screwdriver" end
            return nearVehicle(chr, v, LIGHTBAR_RANGE)
        end,
    },
}

local count = MDFX_Guard.refusalLog(LOG_LIMIT, MAX_TRACKED)
local function logRefusal(a, rule, why, dist, reach)
    local n, who = count(a.character)
    if n == nil then return end
    if n > LOG_LIMIT then
        print("[MinidoracatFixes] " .. NAME .. " reached LOG_LIMIT for " .. who
            .. "; further refused vehicle actions from this connection are not logged until the counters reset. See docs/fixes.md " .. NAME)
        return
    end
    -- 接線沒有零件，車取角色坐的那台（可能沒有）
    local part = rule.part and rule.part(a) or a.part
    local v = part and part:getVehicle() or a.vehicle or a.character:getVehicle()
    local clip = MDFX_Guard.clip
    local detail = dist and string.format(": %.2f > %.2f", dist, reach) or ""
    if why == NOT_MET then detail = ": " .. causes(a, rule.tbl) end
    local target = ""
    if v then
        target = " on " .. (part and clip(part:getId()) .. " of " or "") .. clip(v:getScript():getName())
            .. " id=" .. tostring(v:getId())
            .. " at " .. math.floor(v:getX()) .. "," .. math.floor(v:getY()) .. "," .. math.floor(v:getZ())
    end
    print("[MinidoracatFixes] " .. NAME .. " refused " .. rule.what .. " (" .. why .. detail .. ")" .. target
        .. " by " .. who .. " (#" .. n .. "). See docs/fixes.md " .. NAME)
end

-- true＝拒絕。每個動作只判一次，結論存在動作表上
local function refused(a, rule)
    if a.mdfxRefused ~= nil then return a.mdfxRefused end
    local ok, why, dist, reach = pcall(rule.check, a)
    if not ok then
        warnOnce("check:" .. rule.class, "could not check " .. rule.what .. ": " .. tostring(why) .. ".")
        why = nil
    end
    a.mdfxRefused = why ~= nil
    if why ~= nil and not pcall(logRefusal, a, rule, why, dist, reach) then
        warnOnce("log", "could not log a refused vehicle action.")
    end
    return a.mdfxRefused
end

local HOOKS = {
    complete = { "complete" },
    start = { "serverStart", "complete" },
    stop = { "complete", "serverStop" },
}

-- 客戶端在打氣、放氣、加油機加油進行中自己先改了畫面上的量（各自的 update）；拒絕時把伺服器上的量再同步一次
local function resync(self, rule, hook)
    if not pcall(rule.resync, self, hook) then
        warnOnce("resync:" .. rule.class, "could not send the server state back after refusing " .. rule.what .. ".")
    end
end

for _, rule in ipairs(RULES) do
    MDFX_Guard.wrap({
        name = "vehicleActionGuard" .. rule.class,
        class = rule.class,
        methods = HOOKS[rule.hooks],
        build = function(originals)
            local w = {}
            if rule.hooks == "start" then
                -- 拒絕時不開始（不註冊每秒的抽／加油），讓動作下一輪就走到完成那一步、回 false
                w.serverStart = function(self)
                    if rule.skip(self) or not refused(self, rule) then return originals.serverStart(self) end
                    if self.netAction then self.netAction:forceComplete() end
                end
                -- 開始時沒判到（參數不齊）就照原版
                w.complete = function(self)
                    if self.mdfxRefused then return false end
                    return originals.complete(self)
                end
                return w
            end
            w.complete = function(self)
                if rule.skip(self) or not refused(self, rule) then return originals.complete(self) end
                if rule.resync then resync(self, rule, "complete") end
                return false
            end
            if rule.hooks == "stop" then
                w.serverStop = function(self)
                    if rule.skip(self) or not refused(self, rule) then return originals.serverStop(self) end
                    if rule.resync then resync(self, rule, "serverStop") end
                end
            end
            return w
        end,
    })
end
