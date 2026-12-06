--[[
MDFX_VehicleActionGuard — 強化伺服器端驗證：車輛零件、油料、輪胎、車窗的動作照原版選單的條件檢查

【缺陷】（行號為 42.22.2 原版 Lua）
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
- 「車外、在附近」＝沒坐在任何車上，而且到那一區中心的水平距離 ≤ 區域半對角線＋2 格（`MDFX_Guard.areaReach`，
  同 MDFX_TakeEnginePartsGuard）。拆裝用零件表自帶的區域（沒有就用零件的區域），其餘用零件的區域。原版選單會先下車、
  走到這一區中心（ISVehiclePartMenu.lua:165-174、:203-209 等處）。
- 拆裝的 test 由伺服器照零件表的名稱呼叫（同 BaseVehicle.canInstallPart／canUninstallPart），工具、配方、職業、特質、
  鑰匙都由它判，MOD 車輛的自訂 test 與包了鑰匙規則的 MOD（例：Tesla 的車卡）照樣生效。
- 「油箱」＝內容型別以 Gasoline 開頭的容器零件：原版油箱是 Gasoline，MOD 的油罐（例：Tsar's Common Library 的
  Gasoline Storage）也用這個開頭，它們走的是原版的加油、抽油選單。
- 每個動作只判一次，結論存在動作表上，之後的函式沿用。抽油、加油在開始時判，拒絕時讓動作立刻結束，完成那一步回 false。
  打氣、開關車窗拒絕時把伺服器上的胎壓、車窗狀態送回客戶端（客戶端在動作進行中自己先改了畫面上的值）。
- 動作的參數是 nil、原版自己就回 false 或不做事的情況交給原函式。拒絕時不呼叫原函式、回 false。
- 拒絕的 log 以連線計額度（每個連線最多 LOG_LIMIT 行，記住的連線超過 MAX_TRACKED 個就整表重算；`MDFX_Guard.refusalLog`）。
  其他診斷行見 docs/fixes.md 的 Log 節。

【行為差異】（使用者 2026-12-06 同意）
- 拆、裝、打氣、破窗完成時角色已不在那一區附近（例：車被別人開走）就拒絕；拆、裝（機械作弊帳號除外）、抽油、加油、打氣
  時坐在車上就拒絕。
- 兩人同時把零件裝進同一個槽位時，後完成的那位被拒絕，物品留在他身上。
- 開關車窗要坐在這台車上（原版機械視窗只讓管理員坐在別台車上時開這個選項）。
- 打氣中途停下時，不符合條件的不寫入胎壓。
- 拆裝的工具、配方、職業、鑰匙在完成時由伺服器再判一次。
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

local brokenTests = {} -- 在伺服器上出錯過的「test|車種|零件」組合（Kahlua 連 pcall 接住的錯也每次印堆疊）

-- 零件表的 install／uninstall 那一節的 test。回 nil 或拒絕原因
local function partTest(tbl, missing, vehicle, part, chr)
    local name = tbl and tbl.test
    if type(name) ~= "string" then return missing end
    local key = name .. "|" .. tostring(vehicle:getScript():getName()) .. "|" .. tostring(part:getId())
    if brokenTests[key] then return nil end
    local fn = resolve(name)
    if type(fn) ~= "function" then return missing end
    local mechanics, getItems = ISVehicleMechanics, VehicleUtils.getItems
    if mechanics == nil then ISVehicleMechanics = { cheat = false } end
    VehicleUtils.getItems = function() return itemsOn(chr) end
    local ok, result = pcall(fn, vehicle, part, chr)
    ISVehicleMechanics, VehicleUtils.getItems = mechanics, getItems
    if not ok then
        brokenTests[key] = true
        warnOnce("test:" .. name, "could not run the part test " .. MDFX_Guard.clipTo(name, 64) .. " on the server ("
            .. MDFX_Guard.clipTo(result, 120) .. ").")
        return nil
    end
    if result ~= true then return "part requirements not met" end
    return nil
end

-- 原版油箱是 Gasoline；MOD 的油罐也用這個開頭（例：Tsar's Common Library 的 Gasoline Storage）
local function fuelTank(part)
    local kind = part:isContainer() and part:getContainerContentType()
    return type(kind) == "string" and string.find(kind, "Gasoline", 1, true) == 1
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

-- 每個 class 一條規則：skip＝交給原函式（參數不齊、原版自己就不做事），check＝nil 或拒絕原因（距離那一道另回距離與門檻）
local RULES = {
    {
        class = "ISUninstallVehiclePart", what = "uninstalling a part", hooks = "complete",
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
        class = "ISInstallVehiclePart", what = "installing a part", hooks = "complete",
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
        resync = function(a) a.vehicle:transmitPartModData(a.part) end,
        skip = function(a) return a.part == nil or a.vehicle == nil end,
        check = function(a)
            local part, chr, psi = a.part, a.character, a.psiTarget
            if not part:isContainer() or part:getContainerContentType() ~= "Air" or part:getInventoryItem() == nil then
                return "not an inflatable tire"
            end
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
        resync = function(a) a.vehicle:transmitPartWindow(a.part) end,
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
    local part = rule.part and rule.part(a) or a.part
    local v, clip = part:getVehicle(), MDFX_Guard.clip
    local detail = dist and string.format(": %.2f > %.2f", dist, reach) or ""
    print("[MinidoracatFixes] " .. NAME .. " refused " .. rule.what .. " (" .. why .. detail .. ") on " .. clip(part:getId())
        .. " of " .. clip(v:getScript():getName()) .. " id=" .. tostring(v:getId())
        .. " at " .. math.floor(v:getX()) .. "," .. math.floor(v:getY()) .. "," .. math.floor(v:getZ())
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

-- 客戶端在動作進行中自己先改了畫面上的值（ISInflateTire:update 的胎壓、ISOpenCloseVehicleWindow:update 的車窗開度）；
-- 拒絕時把伺服器上的值送回去
local function resync(self, rule)
    if not pcall(rule.resync, self) then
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
                if rule.resync then resync(self, rule) end
                return false
            end
            if rule.hooks == "stop" then
                w.serverStop = function(self)
                    if rule.skip(self) or not refused(self, rule) then return originals.serverStop(self) end
                    if rule.resync then resync(self, rule) end
                end
            end
            return w
        end,
    })
end
