-- MDFX_VehicleActionGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_vehicle_action_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 server/Vehicles/Vehicles.lua（InstallTest.Default、UninstallTest.Default 與 VehicleUtils），
-- 並檢查十四個原版車輛動作檔（PZ_HOME 可改安裝目錄）之欄位指派與被包的方法形狀。
-- Java 端與動作 class 照形狀模擬：角色、背包與地上容器、物品、車輛、零件、車窗。
-- 驗證：
--   [0] 原版形狀（各動作 new() 欄位指派與方法存在、Vehicles.lua 函式存在）
--   [1] isServer() 為假時十四個 class 都不包裝、不留 marker、不印訊息
--   [2] 拆零件（ISUninstallVehiclePart）
--   [3] 裝零件（ISInstallVehiclePart）
--   [4] 抽油（ISTakeGasolineFromVehicle）
--   [5] 加油（ISAddGasolineToVehicle）
--   [6] 打氣（ISInflateTire）
--   [7] 開關車窗（ISOpenCloseVehicleWindow）
--   [8] 打破車窗（ISSmashVehicleWindow）
--   [9] 打破窗戶（ISSmashWindow）
--   [10] 共用：拒絕行完整格式、不含 .lua:、額度、記 log 出錯、檢查出錯、讀不到區域、原函式錯誤外洩、重複載入與後載替換、缺席與成員快照
--   [11] 放氣（ISDeflateTire）  [12] 加油機加油（ISRefuelFromGasPump）  [13] 接線（ISHotwireVehicle）
--   [14] 移除燒毀車（ISRemoveBurntVehicle）  [15] 開門（ISOpenVehicleDoor）  [16] 修警示燈（ISRepairLightbar）
--   [17] 拆裝被拒時寫出是零件表的哪一項
-- --mutants：先跑一次沒突變的套件（要全綠），再逐一抽掉每道防線（含 MDFX_Guard 骨架），確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint

local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = {
    fix = readFile(S.SERVER_FIXES .. "MDFX_VehicleActionGuard.lua"),
    guard = readFile(S.GUARD),
    vehicles = readFile(PZ_HOME .. "/media/lua/server/Vehicles/Vehicles.lua"),
    uninstall = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISUninstallVehiclePart.lua"),
    install = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISInstallVehiclePart.lua"),
    takeGas = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISTakeGasolineFromVehicle.lua"),
    addGas = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISAddGasolineToVehicle.lua"),
    inflate = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISInflateTire.lua"),
    openClose = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISOpenCloseVehicleWindow.lua"),
    smashVehWin = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISSmashVehicleWindow.lua"),
    smashWin = readFile(PZ_HOME .. "/media/lua/shared/TimedActions/ISSmashWindow.lua"),
    deflate = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISDeflateTire.lua"),
    refuel = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISRefuelFromGasPump.lua"),
    hotwire = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISHotwireVehicle.lua"),
    burnt = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISRemoveBurntVehicle.lua"),
    openDoor = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISOpenVehicleDoor.lua"),
    lightbar = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISRepairLightbar.lua"),
}

local ACTION_SPECS = {
    { name = "ISUninstallVehiclePart", methods = { "complete" }, anchor = "complete" },
    { name = "ISInstallVehiclePart", methods = { "complete" }, anchor = "complete" },
    { name = "ISTakeGasolineFromVehicle", methods = { "serverStart", "complete", "serverStop" }, anchor = "serverStart" },
    { name = "ISAddGasolineToVehicle", methods = { "serverStart", "complete", "serverStop" }, anchor = "serverStart" },
    { name = "ISInflateTire", methods = { "complete", "serverStop" }, anchor = "complete" },
    { name = "ISOpenCloseVehicleWindow", methods = { "complete" }, anchor = "complete" },
    { name = "ISSmashVehicleWindow", methods = { "complete" }, anchor = "complete" },
    { name = "ISSmashWindow", methods = { "serverStart", "complete" }, anchor = "complete" },
    { name = "ISDeflateTire", methods = { "complete", "serverStop" }, anchor = "complete" },
    { name = "ISRefuelFromGasPump", methods = { "complete", "serverStop" }, anchor = "complete" },
    { name = "ISHotwireVehicle", methods = { "complete" }, anchor = "complete" },
    { name = "ISRemoveBurntVehicle", methods = { "complete" }, anchor = "complete" },
    { name = "ISOpenVehicleDoor", methods = { "complete" }, anchor = "complete" },
    { name = "ISRepairLightbar", methods = { "complete" }, anchor = "complete" },
}

-- ── 假物件工廠 ───────────────────────────────────────────────────
local function newArrayList(arr)
    local list = arr or {}
    return {
        size = function() return #list end,
        get = function(_, i) return list[i + 1] end,
        isEmpty = function() return #list == 0 end,
        contains = function(_, val)
            for i = 1, #list do
                if list[i] == val then return true end
            end
            return false
        end,
    }
end

local function newContainer(parent)
    local c = { _parent = parent, direct = {}, bags = {}, keys = {} }
    function c:add(item)
        item._container = self
        self.direct[#self.direct + 1] = item
        return item
    end
    function c:addBag(sub)
        sub._parent = self
        self.bags[#self.bags + 1] = sub
        return sub
    end
    function c:outermost()
        local cur = self
        while cur._parent do cur = cur._parent end
        return cur
    end
    function c:getItems()
        return newArrayList(self.direct)
    end
    local function collectRecurse(cont, pred, out)
        for i = 1, #cont.direct do
            local it = cont.direct[i]
            if not pred or pred(it) then out[#out + 1] = it end
        end
        for i = 1, #cont.bags do
            collectRecurse(cont.bags[i], pred, out)
        end
    end
    function c:getAllEvalRecurse(pred)
        local out = {}
        collectRecurse(self, pred, out)
        return newArrayList(out)
    end
    function c:getFirstTagRecurse(tag)
        for i = 1, #self.direct do
            if self.direct[i]:hasTag(tag) then return self.direct[i] end
        end
        for i = 1, #self.bags do
            local found = self.bags[i]:getFirstTagRecurse(tag)
            if found ~= nil then return found end
        end
        return nil
    end
    function c:contains(shortType, recurse)
        for i = 1, #self.direct do
            if self.direct[i]:getType() == shortType then return true end
        end
        if recurse then
            for i = 1, #self.bags do
                if self.bags[i]:contains(shortType, true) then return true end
            end
        end
        return false
    end
    function c:haveThisKeyId(id)
        return self.keys[id] == true
    end
    function c:containsEvalRecurse(pred)
        local out = {}
        collectRecurse(self, pred, out)
        return #out > 0
    end
    function c:getFirstTagEvalRecurse(tag, pred)
        local out = {}
        collectRecurse(self, function(it) return it:hasTag(tag) and pred(it) end, out)
        return out[1]
    end
    return c
end

local function newItem(o)
    o = o or {}
    local isSet = { InventoryItem = true }
    if o.is then
        isSet = {}
        for k, v in pairs(o.is) do isSet[k] = v end
    elseif o.moveable then
        isSet.Moveable = true
    end
    local fullType = o.fullType or "Base.LugWrench"
    local shortType = o.shortType or fullType:match("%.([^%.]+)$") or fullType
    local scriptName = o.scriptFullName or fullType
    local tags = o.tags or {}
    local cond = o.cond ~= nil and o.cond or 10
    local fc = nil
    if o.fluid ~= nil then
        fc = {
            isEmpty = function() return o.fluid == "empty" end,
            contains = function(_, fl) return o.fluid == fl end,
        }
    end
    local item = { _is = isSet, _container = o.container }
    function item:getFullType() return fullType end
    function item:getType() return shortType end
    function item:getTags()
        if o.noScript then error("no script item") end
        return { toArray = function() return tags end }
    end
    function item:hasTag(tag)
        for i = 1, #tags do
            if tags[i] == tag then return true end
        end
        return false
    end
    function item:getCondition() return cond end
    function item:isBroken() return o.broken == true end
    function item:getContainer() return self._container end
    function item:getOutermostContainer()
        if not self._container then return nil end
        return self._container:outermost()
    end
    function item:getFluidContainer() return fc end
    function item:getWorldSprite() return o.worldSprite end
    function item:getScriptItem()
        if o.noScript then return nil end
        return { getFullName = function() return scriptName end }
    end
    function item:getDisplayName() return o.displayName or shortType end
    return item
end

-- 車預設在 (100,100,0)，每區 w=2, h=2（半對角線 sqrt(2) + 2 ≈ 3.4142）；車身 2×4（半對角線 sqrt(5) ≈ 2.2361）
local function newVehicle(o)
    o = o or {}
    local vx, vy, vz = o.vx or 100, o.vy or 100, o.vz or 0
    local areas = o.areas or {
        TireFrontLeft = { dx = 0, dy = 0, w = o.areaW or 2, h = o.areaH or 2 },
        Engine = { dx = 10, dy = 0, w = o.areaW or 2, h = o.areaH or 2 },
    }
    local noAreas = o.noAreas or {}
    local script = {
        getName = function() return o.scriptName or "CarNormal" end,
        getFullName = function() return (o.module or "Base") .. "." .. (o.scriptName or "CarNormal") end,
        getAreaById = function(_, id)
            if o.areaError then error("boom area") end
            if noAreas[id] then return nil end
            local ar = areas[id]
            if not ar then return nil end
            return { getW = function() return ar.w end, getH = function() return ar.h end }
        end,
        getExtents = function()
            return { x = function() return o.extX or 2 end, z = function() return o.extZ or 4 end }
        end,
        getEngineRepairLevel = function() return o.repairLevel or 3 end,
    }
    local v = { _class = "BaseVehicle" }
    function v:getScript() return script end
    function v:getAreaCenter(id)
        if noAreas[id] then return nil end
        local ar = areas[id]
        if not ar then return nil end
        return { getX = function() return vx + ar.dx end, getY = function() return vy + ar.dy end }
    end
    function v:getId() return o.id or 7 end
    function v:getX() return vx end
    function v:getY() return vy end
    function v:getZ() return vz end
    function v:getPartById(id) return o.parts and o.parts[id] or nil end
    function v:getCharacter(n)
        if o.seatError then error("boom seat") end
        return o.occupants and o.occupants[n] or nil
    end
    -- 同引擎：座位上有人，或放的東西夠重（BaseVehicle.java:2244-2260）
    function v:isSeatOccupied(n) return (o.heavySeats and o.heavySeats[n] == true) or (o.occupants and o.occupants[n] ~= nil) or false end
    function v:getKeyId() return o.keyId or 99 end
    function v:isEngineStarted() return o.engineStarted == true end
    function v:isEngineRunning() return o.engineRunning == true end
    function v:isDriver(chr) return self._driver == chr end
    function v:isRemovedFromWorld() return o.removed == true end
    function v:getPartCount() return 0 end
    function v:getPartByIndex() return nil end
    v.partSyncs = {}
    function v:transmitPartModData(part)
        if o.syncError then error("boom sync") end
        table.insert(self.partSyncs, part)
    end
    return v
end

local function newWindow(part, o)
    o = o or {}
    local w = { _is = { VehicleWindow = true } }
    function w:isOpenable() return o.openable ~= false end
    function w:isDestroyed() return o.destroyed == true end
    function w:isHittable() return o.hittable ~= false end
    function w:getPart() return part end
    return w
end

local function newPart(v, o)
    o = o or {}
    local tables = o.tables or {}
    local part = { _is = { VehiclePart = true } }
    local win = o.window
    if o.hasWindow and win == nil then
        win = newWindow(part, o.windowOpts)
    end
    local itemTypes = o.itemTypes
    if o.noItemTypes then
        itemTypes = nil
    elseif itemTypes == nil then
        itemTypes = newArrayList({ "Base.OldTire1", "Base.NormalTire1" })
    end
    function part:getId() return o.id or "TireFrontLeft" end
    function part:getArea() return o.area or "TireFrontLeft" end
    function part:getVehicle() return v end
    function part:getTable(name) return tables[name] end
    function part:getInventoryItem() return o.invItem end
    function part:getItemType() return itemTypes end
    function part:isContainer() return o.isContainer == true end
    function part:getContainerContentType() return o.contentType end
    function part:getContainerCapacity() return o.capacity or 35 end
    function part:getContainerContentAmount() return o.contentAmount or 0 end
    function part:setContainerContentAmount(val) o.contentAmount = val end
    function part:getItemContainer() return o.itemContainer end
    function part:getContainerSeatNumber() return o.seatNumber or -1 end
    function part:getDoor() return o.door end
    function part:getCondition() return o.condition or 100 end
    function part:getWindow()
        if o.windowError then error("boom window") end
        return win
    end
    function part:getScriptPart()
        return { isMechanicRequireKey = function() return o.requireKey == true end }
    end
    return part
end

local function newPlayer(o)
    o = o or {}
    local inv = newContainer(nil)
    local bag = newContainer(inv)
    inv:addBag(bag)
    local floor = newContainer(nil)
    local px, py = o.px or 100, o.py or 101
    local desc = {
        isCharacterProfession = function(_, prof)
            return o.profession == prof
        end,
    }
    local p = {
        inv = inv, bag = bag, floor = floor,
        x = px, y = py,
        hasCard = o.hasCard,
    }
    function p:getVehicle() return o.seated end
    function p:isMechanicsCheat() return o.mechanicsCheat == true end
    function p:getInventory() return self.inv end
    function p:getPlayerNum() return o.playerNum or 0 end
    function p:getDescriptor() return desc end
    function p:isRecipeActuallyKnown(r) return o.recipes and o.recipes[r] == true or false end
    function p:hasTrait(t) return o.traits and o.traits[t] == true or false end
    function p:getPerkLevel(perk) return o.perks and o.perks[perk] or 0 end
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getUsername() return o.name or "tester" end
    function p:getOnlineID() return o.onlineID or 3 end
    function p:getSteamID()
        if o.steamError then error("boom steam") end
        return o.steam ~= nil and o.steam or 76561198000000000
    end
    return p
end

-- ── 測試套件（--mutants 以突變後的原始碼重跑同一套）──────────────────
local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if cond then
            if not quiet then realPrint("  PASS  " .. label) end
        else
            failures = failures + 1
            if not quiet then realPrint("  FAIL  " .. label .. (detail and ("  — " .. tostring(detail)) or "")) end
        end
    end
    local function section(title)
        if not quiet then realPrint(title) end
    end

    local origCalls, origFns, origGetItems
    local serverOption = {} -- value＝開門距離看的那個伺服器設定的現值，err＝讀的時候出錯

    local function myInstanceof(obj, cls)
        return type(obj) == "table" and obj._is ~= nil and obj._is[cls] == true
    end

    local function resetEnv(asServer)
        S.reset({ server = asServer, instanceof = myInstanceof })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()

        serverOption = { value = "2" }
        getServerOptions = function()
            return {
                -- 同引擎：回字串，沒有這個選項回 nil（ServerOptions.java:332-335）
                getOption = function(_, name)
                    if serverOption.err then error("boom option") end
                    return name == "AntiCheatPlayer" and serverOption.value or nil
                end,
            }
        end
        LuaEventManager = { AddEvent = function() end }
        Events.OnUseVehicle = { Add = function() end }
        Events.OnVehicleHorn = { Add = function() end }

        ItemTag = { SIPHON_GAS = "SiphonGas", WELDING_MASK = "WeldingMask", LIGHTBAR = "Lightbar",
            SCREWDRIVER = "Screwdriver", get = function(x) return x end }
        CharacterTrait = { BURGLAR = "Burglar" }
        ResourceLocation = { of = function(s) return s end }
        Fluid = { Petrol = "Petrol", Water = "Water" }
        SandboxVars = { VehicleEasyUse = false }
        Perks = { Electricity = "Electricity", Mechanics = "Mechanics" }
        round = function(x, n)
            local m = 10 ^ (n or 0)
            return math.floor(x * m + 0.5) / m
        end
        getFilenameOfClosure = function(fn)
            return debug.getinfo(fn, "S").source == "=Vehicles.lua" and "C:\\PZ\\media\\lua\\server\\Vehicles\\Vehicles.lua"
                or "C:/PZ/steamapps/workshop/mods/Some/42/media/lua/server/Vehicles/Vehicles.lua"
        end
        luautils = {
            tableContains = function(tbl, val)
                for _, v in ipairs(tbl) do
                    if v == val then return true end
                end
                return false
            end,
        }
        getPlayerInventory = function()
            return { inventoryPane = { inventoryPage = { backpacks = {} } } }
        end
        getPlayerLoot = function()
            return { inventoryPane = { inventoryPage = { backpacks = {} } } }
        end
        string.split = function(s, sep)
            local pat = sep == "\\." and "." or sep
            local res = {}
            local start = 1
            while true do
                local i, j = s:find(pat, start, true)
                if not i then
                    res[#res + 1] = s:sub(start)
                    break
                end
                res[#res + 1] = s:sub(start, i - 1)
                start = j + 1
            end
            return res
        end

        ISVehicleMechanics = nil
        TeslaCardTest = nil
        NilResultTest = nil
        BoomTest = nil
        Vehicles = nil
        VehicleUtils = nil
        assert(load(srcs.vehicles, "=Vehicles.lua"))()
        origGetItems = VehicleUtils.getItems

        origCalls = {}
        origFns = {}
        for _, spec in ipairs(ACTION_SPECS) do
            local cls = { Type = spec.name, someOtherMember = "keep" }
            cls.__index = cls
            origCalls[spec.name] = {}
            origFns[spec.name] = {}
            for _, m in ipairs(spec.methods) do
                origCalls[spec.name][m] = 0
                local retVal = (m == "complete") and true or nil
                local fn = function()
                    origCalls[spec.name][m] = origCalls[spec.name][m] + 1
                    return retVal
                end
                cls[m] = fn
                origFns[spec.name][m] = fn
            end
            _G[spec.name] = cls
        end
    end

    local function loadFix()
        assert(load(srcs.fix, "=MDFX_VehicleActionGuard.lua"))()
    end

    local function newAction(clsName, fields)
        local a = {}
        if fields then
            for k, v in pairs(fields) do a[k] = v end
        end
        if fields and fields.noNetAction then
            a.netAction = nil
        elseif a.netAction == nil then
            a._forceCompleteCount = 0
            a.netAction = {
                forceComplete = function()
                    a._forceCompleteCount = a._forceCompleteCount + 1
                end,
            }
        end
        return setmetatable(a, _G[clsName])
    end

    local function refusals()
        return S.printCount("MDFX_VehicleActionGuard refused")
    end

    local function dump()
        return table.concat(S.prints, " | ")
    end

    local function callMethod(clsName, method, a)
        return pcall(_G[clsName][method], a)
    end

    local function assertRefused(label, clsName, method, a, why)
        local before = refusals()
        local calls0 = origCalls[clsName][method]
        local ok, ret = callMethod(clsName, method, a)
        check(label .. "：回 false、原函式沒跑",
            ok and ret == false and origCalls[clsName][method] == calls0,
            tostring(ret) .. " calls=" .. origCalls[clsName][method])
        check(label .. "：記一行、原因是 " .. why,
            refusals() == before + 1 and (S.prints[#S.prints] or ""):find("(" .. why, 1, true) ~= nil, dump())
    end

    local function assertPassed(label, clsName, method, a)
        local calls0 = origCalls[clsName][method]
        local ok, ret = callMethod(clsName, method, a)
        check(label .. "：放行並呼叫原函式一次",
            ok and ret == true and origCalls[clsName][method] == calls0 + 1,
            tostring(ret) .. " calls=" .. origCalls[clsName][method])
    end

    -- 幫拆零件做預設 table
    local function makeUninstallEnv(o)
        o = o or {}
        local v = newVehicle(o.veh)
        local p = newPlayer(o.chr)
        if not o.noWrench then
            local w = newItem({ fullType = "Base.LugWrench", tags = o.wrenchTags, cond = o.wrenchCond, moveable = o.wrenchMoveable,
                worldSprite = o.wrenchSprite, scriptFullName = o.wrenchScript })
            if o.wrenchWhere == "bag" then
                p.bag:add(w)
            elseif o.wrenchWhere == "floor" then
                p.floor:add(w)
            else
                p.inv:add(w)
            end
        end
        local tbl = nil
        if not o.noTable then
            tbl = {
                test = o.test ~= nil and o.test or "Vehicles.UninstallTest.Default",
                items = o.items or { { type = "Base.LugWrench" } },
                professions = o.professions,
                area = o.tableArea,
            }
        end
        if o.rawTable then tbl = o.rawTable end
        local installedItem = nil
        if not o.noInstalled then installedItem = newItem({ fullType = "Base.OldTire1" }) end
        local part = nil
        if not o.noPart then
            part = newPart(v, {
                id = o.partId or "TireFrontLeft",
                area = o.partArea or "TireFrontLeft",
                invItem = installedItem,
                requireKey = o.requireKey,
                tables = { uninstall = tbl },
                contentAmount = o.contentAmount,
                itemContainer = o.itemContainer,
                seatNumber = o.seatNumber,
            })
        end
        if o.hasKey and part then p.inv.keys[v:getKeyId()] = true end
        local a = newAction("ISUninstallVehiclePart", {
            character = p,
            part = part,
            vehicle = not o.noVehicle and v or nil,
        })
        return a, p, v, part
    end

    local function makeInstallEnv(o)
        o = o or {}
        local v = newVehicle(o.veh)
        local p = newPlayer(o.chr)
        if not o.noWrench then
            local w = newItem({ fullType = "Base.LugWrench" })
            p.inv:add(w)
        end
        local item = o.item
        if not o.noItem and item == nil then
            item = newItem({
                fullType = o.itemType or "Base.OldTire1",
                moveable = o.itemMoveable,
                worldSprite = o.itemSprite,
                scriptFullName = o.itemScript,
                noScript = o.itemNoScript,
                is = o.itemIs,
            })
            if o.itemWhere == "bag" then
                p.bag:add(item)
            elseif o.itemWhere == "floor" then
                p.floor:add(item)
            elseif o.itemWhere ~= "detached" then
                p.inv:add(item)
            end
        end
        local tbl = nil
        if not o.noTable then
            tbl = {
                test = o.test ~= nil and o.test or "Vehicles.InstallTest.Default",
                items = o.items or { { type = "Base.LugWrench" } },
                area = o.tableArea,
            }
        end
        if o.rawTable then tbl = o.rawTable end
        local part = nil
        if not o.noPart then
            part = newPart(v, {
                id = o.partId or "TireFrontLeft",
                area = o.partArea or "TireFrontLeft",
                invItem = o.slotOccupied and newItem({ fullType = "Base.OldTire1" }) or nil,
                noItemTypes = o.noItemTypes,
                tables = { install = tbl },
            })
        end
        local a = newAction("ISInstallVehiclePart", {
            character = p,
            part = part,
            vehicle = not o.noVehicle and v or nil,
            item = item,
        })
        return a, p, v, part
    end

    local function makeGasEnv(clsName, o)
        o = o or {}
        local v = newVehicle(o.veh)
        local p = newPlayer(o.chr)
        if not o.noSiphon then
            local hose = newItem({ fullType = "Base.SiphonHose", tags = { "SiphonGas" } })
            if o.siphonWhere == "bag" then p.bag:add(hose) else p.inv:add(hose) end
        end
        local item = o.item
        if not o.noItem and item == nil then
            local fl = o.fluid or "empty"
            if o.fluid == "none" then fl = nil end
            item = newItem({
                fullType = "Base.PetrolCan",
                fluid = fl,
                is = o.itemIs,
            })
            if o.itemWhere == "bag" then
                p.bag:add(item)
            elseif o.itemWhere == "floor" then
                p.floor:add(item)
            elseif o.itemWhere ~= "detached" then
                p.inv:add(item)
            end
        end
        local part = nil
        if not o.noPart then
            local ct = o.contentType or "Gasoline"
            if o.contentType == "nil" then ct = nil end
            part = newPart(v, {
                id = o.partId or "GasTank",
                area = o.partArea or "TireFrontLeft",
                isContainer = o.isContainer ~= false,
                contentType = ct,
            })
        end
        local a = newAction(clsName, {
            character = p,
            part = part,
            vehicle = not o.noVehicle and v or nil,
            item = item,
            noNetAction = o.noNetAction,
        })
        return a, p, v, part
    end

    local function makeInflateEnv(o)
        o = o or {}
        local v = newVehicle(o.veh)
        local p = newPlayer(o.chr)
        if not o.noPump then
            local pump = newItem({ fullType = "Base.TirePump", shortType = "TirePump" })
            if o.pumpWhere == "bag" then p.bag:add(pump) else p.inv:add(pump) end
        end
        local part = nil
        if not o.noPart then
            local ct = o.contentType or "Air"
            if o.contentType == "nil" then ct = nil end
            local tireItem = nil
            if not o.noTire then tireItem = newItem({ fullType = "Base.OldTire1" }) end
            part = newPart(v, {
                id = o.partId or "TireFrontLeft",
                area = o.partArea or "TireFrontLeft",
                isContainer = o.isContainer ~= false,
                contentType = ct,
                capacity = o.capacity or 35,
                invItem = tireItem,
            })
        end
        local psiTarget = o.psiTarget
        if not o.nilPsi and psiTarget == nil then psiTarget = 35 end
        local a = newAction(o.cls or "ISInflateTire", {
            character = p,
            part = part,
            vehicle = not o.noVehicle and v or nil,
            psiTarget = psiTarget,
        })
        return a, p, v, part
    end

    -- 加油機預設在 (103,100)，格子中心到車心約 3.54；門檻 sqrt(5)＋7 ≈ 9.2361
    local function makeRefuelEnv(o)
        o = o or {}
        local v = newVehicle(o.veh)
        local p = newPlayer(o.chr)
        local part = nil
        if not o.noPart then
            local ct = o.contentType or "Gasoline"
            part = newPart(o.partVehicle or v, { id = o.partId or "GasTank", area = "TireFrontLeft", isContainer = true, contentType = ct })
        end
        local station = nil
        if not o.noStation then
            local sx, sy = o.sx or 103, o.sy or 100
            station = {
                getSquare = function()
                    if o.stationGone then return nil end
                    return { getX = function() return sx end, getY = function() return sy end }
                end,
                -- 移除物件時引擎保留它的格子參照、只從格子的物件清單拿掉（IsoObject.java:4451-4456）
                getObjectIndex = function() return (o.stationGone or o.stationRemoved) and -1 or 3 end,
                getPipedFuelAmount = function() return o.pipedNow or 77 end,
                writes = {},
            }
            function station:setPipedFuelAmount(n) self.writes[#self.writes + 1] = n end
        end
        local a = newAction("ISRefuelFromGasPump", {
            character = p,
            part = part,
            vehicle = not o.noVehicle and v or nil,
            fuelStation = station,
            pumpStart = o.pumpStart or (not o.noPumpStart and 80 or nil),
            pumpTarget = 70,
            netAction = { getProgress = function() return o.progress or 0.5 end },
        })
        return a, p, v, part
    end

    -- 預設坐在駕駛座、電子 1、機械 2
    local function makeHotwireEnv(o)
        o = o or {}
        local v = newVehicle(o.veh)
        local chrOpts = o.chr or {}
        if not o.outside then chrOpts.seated = v end
        chrOpts.perks = chrOpts.perks or { Electricity = o.elec or 1, Mechanics = o.mech or 2 }
        local p = newPlayer(chrOpts)
        if not o.outside and not o.passenger then v._driver = p end
        local a = newAction("ISHotwireVehicle", { character = p, anycar = o.anycar })
        return a, p, v
    end

    -- 門檻 sqrt(5)＋3 ≈ 5.2361
    local function makeBurntEnv(o)
        o = o or {}
        local v = newVehicle(o.veh)
        local p = newPlayer(o.chr)
        if not o.noMask then
            local m = newItem({ fullType = o.maskType or "Base.WeldingMask", tags = o.maskTags or {} })
            if o.maskWhere == "bag" then p.bag:add(m) else p.inv:add(m) end
        end
        local a = newAction("ISRemoveBurntVehicle", { character = p, vehicle = not o.noVehicle and v or nil })
        return a, p, v
    end

    -- 引擎蓋（Engine 區在 (110,100)）；門檻 sqrt(5)＋6 ≈ 8.2361（伺服器設定是 4 時 sqrt(5)＋11）
    local function makeDoorEnv(o)
        o = o or {}
        local v = newVehicle(o.veh)
        local chrOpts = o.chr or {}
        if o.seatedSame then chrOpts.seated = v end
        if o.seatedOther then chrOpts.seated = newVehicle({ id = 88 }) end
        local p = newPlayer(chrOpts)
        local part = nil
        if not o.noPart then
            part = newPart(o.otherVehicle and newVehicle({ id = 55 }) or v, {
                id = o.partId or "EngineDoor", area = "Engine", door = (not o.noDoor) and {} or nil,
            })
        end
        local a = newAction("ISOpenVehicleDoor", { character = p, vehicle = not o.noVehicle and v or nil, part = part })
        return a, p, v, part
    end

    -- 預設：車況 50、機械 3（車種維修等級 3）、主背包有警示燈物品與螺絲起子；門檻 sqrt(5)＋6 ≈ 8.2361
    local function makeLightbarEnv(o)
        o = o or {}
        local v = newVehicle(o.veh)
        local chrOpts = o.chr or {}
        chrOpts.perks = chrOpts.perks or { Mechanics = o.mech or 3 }
        local p = newPlayer(chrOpts)
        local item = nil
        if not o.noItem then
            item = newItem({ fullType = o.itemType or "Base.LightBar", tags = o.itemTags or { "Lightbar" }, is = o.itemIs })
            if o.itemWhere == "bag" then
                p.bag:add(item)
            elseif o.itemWhere == "floor" then
                p.floor:add(item)
            elseif o.itemWhere ~= "detached" then
                p.inv:add(item)
            end
        end
        if not o.noScrewdriver then
            local sd = newItem({ fullType = "Base.Screwdriver", tags = { "Screwdriver" }, broken = o.screwdriverBroken })
            if o.screwdriverWhere == "bag" then p.bag:add(sd) else p.inv:add(sd) end
        end
        local part = nil
        if not o.noPart then
            part = newPart(v, { id = o.partId or "lightbar", area = "SeatFrontLeft", condition = o.condition or 50 })
        end
        local a = newAction("ISRepairLightbar", {
            character = p, part = part, vehicle = not o.noVehicle and v or nil, item = item,
        })
        return a, p, v, part
    end

    local function makeWindowEnv(clsName, o)
        o = o or {}
        local v = newVehicle(o.veh)
        local chrOpts = o.chr or {}
        if o.seatedSame then chrOpts.seated = v end
        if o.seatedOther then chrOpts.seated = newVehicle({ id = 88 }) end
        local p = newPlayer(chrOpts)
        local part = nil
        if not o.noPart then
            local winItem = nil
            if not o.noInstalled then winItem = newItem({ fullType = "Base.FrontWindow1" }) end
            part = newPart(v, {
                id = o.partId or "WindowFrontLeft",
                area = o.partArea or "TireFrontLeft",
                hasWindow = o.hasWindow ~= false,
                windowOpts = o.windowOpts,
                windowError = o.windowError,
                noItemTypes = o.noItemTypes,
                invItem = winItem,
            })
        end
        local a = newAction(clsName, {
            character = p,
            part = part,
            vehicle = not o.noVehicle and v or nil,
            window = part and not o.windowError and part:getWindow() or nil,
        })
        return a, p, v, part
    end

    -- ── [0] 原版形狀 ───────────────────────────────────────────────
    section("[0] 原版形狀")
    check("0 Vehicles.lua InstallTest.Default",
        SOURCES.vehicles:find("function Vehicles%.InstallTest%.Default%(vehicle, part, chr%)") ~= nil)
    check("0 Vehicles.lua UninstallTest.Default",
        SOURCES.vehicles:find("function Vehicles%.UninstallTest%.Default%(vehicle, part, chr%)") ~= nil)
    check("0 Vehicles.lua VehicleUtils.getItems",
        SOURCES.vehicles:find("function VehicleUtils%.getItems%(playerNum%)") ~= nil)

    check("0 ISUninstallVehiclePart new() 欄位與 complete",
        SOURCES.uninstall:find("o%.part = part") ~= nil
            and SOURCES.uninstall:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.uninstall:find("function ISUninstallVehiclePart:complete%(%)") ~= nil)
    check("0 ISInstallVehiclePart new() 欄位與 complete",
        SOURCES.install:find("o%.part = part") ~= nil
            and SOURCES.install:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.install:find("o%.item = item") ~= nil
            and SOURCES.install:find("function ISInstallVehiclePart:complete%(%)") ~= nil)
    check("0 ISTakeGasolineFromVehicle new() 欄位與 serverStart/complete",
        SOURCES.takeGas:find("o%.part = part") ~= nil
            and SOURCES.takeGas:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.takeGas:find("o%.item = item") ~= nil
            and SOURCES.takeGas:find("function ISTakeGasolineFromVehicle:serverStart%(%)") ~= nil
            and SOURCES.takeGas:find("function ISTakeGasolineFromVehicle:complete%(%)") ~= nil)
    check("0 ISAddGasolineToVehicle new() 欄位與 serverStart/complete",
        SOURCES.addGas:find("o%.part = part") ~= nil
            and SOURCES.addGas:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.addGas:find("o%.item = item") ~= nil
            and SOURCES.addGas:find("function ISAddGasolineToVehicle:serverStart%(%)") ~= nil
            and SOURCES.addGas:find("function ISAddGasolineToVehicle:complete%(%)") ~= nil)
    check("0 ISInflateTire new() 欄位與 complete/serverStop",
        SOURCES.inflate:find("o%.part = part") ~= nil
            and SOURCES.inflate:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.inflate:find("o%.psiTarget = psiTarget") ~= nil
            and SOURCES.inflate:find("function ISInflateTire:complete%(%)") ~= nil
            and SOURCES.inflate:find("function ISInflateTire:serverStop%(%)") ~= nil)
    check("0 ISOpenCloseVehicleWindow new() 欄位與 complete",
        SOURCES.openClose:find("o%.part = part") ~= nil
            and SOURCES.openClose:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.openClose:find("o%.window = part:getWindow%(%)") ~= nil
            and SOURCES.openClose:find("function ISOpenCloseVehicleWindow:complete%(%)") ~= nil)
    check("0 ISSmashVehicleWindow new() 欄位與 complete",
        SOURCES.smashVehWin:find("o%.part = part") ~= nil
            and SOURCES.smashVehWin:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.smashVehWin:find("o%.window = part:getWindow%(%)") ~= nil
            and SOURCES.smashVehWin:find("function ISSmashVehicleWindow:complete%(%)") ~= nil)
    check("0 ISSmashWindow new() 欄位與 complete",
        SOURCES.smashWin:find("o%.vehiclePart = vehiclePart") ~= nil
            and SOURCES.smashWin:find("o%.window = window") ~= nil
            and SOURCES.smashWin:find("function ISSmashWindow:complete%(%)") ~= nil)
    check("0 ISDeflateTire new() 欄位與 complete/serverStop",
        SOURCES.deflate:find("o%.part = part") ~= nil
            and SOURCES.deflate:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.deflate:find("function ISDeflateTire:complete%(%)") ~= nil
            and SOURCES.deflate:find("function ISDeflateTire:serverStop%(%)") ~= nil)
    check("0 ISRefuelFromGasPump new() 欄位與 complete/serverStop",
        SOURCES.refuel:find("o%.part = part") ~= nil
            and SOURCES.refuel:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.refuel:find("o%.fuelStation = fuelStation") ~= nil
            and SOURCES.refuel:find("function ISRefuelFromGasPump:complete%(%)") ~= nil
            and SOURCES.refuel:find("function ISRefuelFromGasPump:serverStop%(%)") ~= nil)
    check("0 ISHotwireVehicle new(character) 與 complete 用角色坐的車",
        SOURCES.hotwire:find("function ISHotwireVehicle:new%(character%)") ~= nil
            and SOURCES.hotwire:find("self%.character:getVehicle%(%):tryHotwire%(") ~= nil)
    check("0 ISRemoveBurntVehicle new() 欄位與 complete",
        SOURCES.burnt:find("o%.vehicle = vehicle") ~= nil
            and SOURCES.burnt:find("function ISRemoveBurntVehicle:complete%(%)") ~= nil)
    check("0 ISOpenVehicleDoor new() 欄位與 complete",
        SOURCES.openDoor:find("function ISOpenVehicleDoor:new%(character, vehicle, part%)") ~= nil
            and SOURCES.openDoor:find("o%.vehicle = vehicle") ~= nil
            and SOURCES.openDoor:find("o%.part = part") ~= nil
            and SOURCES.openDoor:find("function ISOpenVehicleDoor:complete%(%)") ~= nil)
    check("0 ISRepairLightbar new() 欄位與 complete 只修 lightbar",
        SOURCES.lightbar:find("o%.part = part") ~= nil
            and SOURCES.lightbar:find("o%.vehicle = part:getVehicle%(%)") ~= nil
            and SOURCES.lightbar:find("o%.item = item") ~= nil
            and SOURCES.lightbar:find('self%.part:getId%(%) ~= "lightbar"') ~= nil)

    -- ── [1] isServer() 為假 ────────────────────────────────────────
    section("[1] isServer() 為假時零介入")
    resetEnv(false)
    loadFix()
    S.fireBoot()
    local noWrap = true
    local noMarker = true
    for _, spec in ipairs(ACTION_SPECS) do
        local cls = _G[spec.name]
        for _, m in ipairs(spec.methods) do
            if cls[m] ~= origFns[spec.name][m] then noWrap = false end
        end
        if cls["MDFX_vehicleActionGuard" .. spec.name] ~= nil then noMarker = false end
    end
    check("1 十四個 class 都不包裝", noWrap)
    check("1 不留 marker", noMarker)
    check("1 不印訊息", #S.prints == 0, dump())

    -- ── [2] 拆零件 ─────────────────────────────────────────────────
    section("[2] 拆零件（ISUninstallVehiclePart）")
    resetEnv(true)
    loadFix()
    assertPassed("2 預設（主背包有扳手、車外、在區域附近）", "ISUninstallVehiclePart", "complete", makeUninstallEnv({}))
    assertPassed("2 扳手在袋子裡也放行", "ISUninstallVehiclePart", "complete", makeUninstallEnv({ wrenchWhere = "bag" }))
    assertPassed("2 Moveable 工具靠腳本型別也放行", "ISUninstallVehiclePart", "complete", makeUninstallEnv({
        wrenchMoveable = true, wrenchSprite = "carpentry_01_0", wrenchScript = "Base.LugWrench",
        items = { { type = "Base.LugWrench" } },
    }))
    -- Moveable 工具改不同 fullType 測真正的 scriptType 索引
    do
        local a, p = makeUninstallEnv({ noWrench = true })
        p.inv:add(newItem({ fullType = "Base.MovedItem", moveable = true, worldSprite = "sprite_1", scriptFullName = "Base.LugWrench" }))
        assertPassed("2 Moveable 工具（fullType 不同、有 worldSprite）", "ISUninstallVehiclePart", "complete", a)
    end
    assertPassed("2 距離剛好在界內（3.41）", "ISUninstallVehiclePart", "complete", makeUninstallEnv({ chr = { py = 103.41 } }))
    assertPassed("2 機械作弊：坐車、遠處、沒工具也放行", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ noWrench = true, chr = { mechanicsCheat = true, seated = {}, py = 150 } }))
    check("2 放行過程不印訊息", #S.prints == 0, dump())

    assertRefused("2 沒工具", "ISUninstallVehiclePart", "complete", makeUninstallEnv({ noWrench = true }), "part requirements not met")
    assertRefused("2 工具只在地上", "ISUninstallVehiclePart", "complete", makeUninstallEnv({ wrenchWhere = "floor" }), "part requirements not met")
    assertRefused("2 工具耐久 0", "ISUninstallVehiclePart", "complete", makeUninstallEnv({ wrenchCond = 0 }), "part requirements not met")
    assertRefused("2 職業不符", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ professions = "mechanics", chr = { profession = "unemployed" } }), "part requirements not met")
    assertPassed("2 職業符合放行", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ professions = "mechanics", chr = { profession = "mechanics" } }))
    assertRefused("2 需要鑰匙而身上沒有", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ requireKey = true }), "part requirements not met")
    assertPassed("2 需要鑰匙且身上有鑰匙放行", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ requireKey = true, hasKey = true }))

    assertRefused("2 沒有 uninstall 表", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ noTable = true }), "the part cannot be uninstalled")
    assertRefused("2 test 名稱不是字串", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ test = 123 }), "the part cannot be uninstalled")
    assertRefused("2 test 名稱找不到函式", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ test = "Vehicles.UninstallTest.Missing" }), "the part cannot be uninstalled")

    assertRefused("2 坐在車上", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ chr = { seated = {} } }), "seated in a vehicle")
    assertRefused("2 距離剛好超出界外（3.42）", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ chr = { py = 103.42 } }), "too far from the part")
    check("2 拒絕行附距離與門檻（兩位小數）", S.printed("(too far from the part: 3.42 > 3.41)"), dump())

    assertPassed("2 零件表指定 area：站在該區中心附近放行", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ tableArea = "Engine", chr = { px = 110, py = 101 } }))
    assertRefused("2 零件表指定 area：站在零件原區域拒絕", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ tableArea = "Engine", chr = { px = 100, py = 101 } }), "too far from the part")

    TeslaCardTest = { Uninstall = function(_, _, c) return c.hasCard == true end }
    assertPassed("2 MOD 自訂 test：有卡放行", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ test = "TeslaCardTest.Uninstall", chr = { hasCard = true } }))
    assertRefused("2 MOD 自訂 test：沒卡拒絕", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ test = "TeslaCardTest.Uninstall", chr = { hasCard = false } }), "part requirements not met")
    NilResultTest = { Run = function() return nil end }
    assertRefused("2 test 回 nil 拒絕", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ test = "NilResultTest.Run" }), "part requirements not met")
    do
        local a, p = makeUninstallEnv({ noWrench = true })
        p.inv:add(newItem({ fullType = "Base.Unscripted", noScript = true }))
        assertRefused("2 身上有沒有腳本物品的東西、沒工具", "ISUninstallVehiclePart", "complete", a, "part requirements not met")
        local a2, p2 = makeUninstallEnv({})
        p2.inv:add(newItem({ fullType = "Base.Unscripted", noScript = true }))
        assertPassed("2 身上有沒有腳本物品的東西、有工具", "ISUninstallVehiclePart", "complete", a2)
        check("2 沒有腳本物品的東西不讓 test 出錯", S.printCount("could not run the part test") == 0, dump())
    end

    -- test 呼叫前後的全域狀態
    local seenMech, seenGetItems
    InspectTest = {
        Run = function()
            seenMech = ISVehicleMechanics
            seenGetItems = VehicleUtils.getItems
            return true
        end,
    }
    ISVehicleMechanics = nil
    callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({ test = "InspectTest.Run" }))
    check("2 test 呼叫後全域狀態還原（一）",
        type(seenMech) == "table" and seenMech.cheat == false and ISVehicleMechanics == nil)
    check("2 test 呼叫後全域狀態還原（二）",
        seenGetItems ~= origGetItems and VehicleUtils.getItems == origGetItems)

    local existingMech = { keep = 1 }
    ISVehicleMechanics = existingMech
    callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({ test = "InspectTest.Run" }))
    check("2 全域原本有值時呼叫完不變", ISVehicleMechanics == existingMech and existingMech.keep == 1)
    ISVehicleMechanics = nil

    local boomCalls = 0
    BoomTest = {
        Run = function(_, part)
            boomCalls = boomCalls + 1
            if part:getId() == "TireFrontLeft" then error("boom test") end
            return false
        end,
    }
    local function boomRun(label, o)
        o.test = "BoomTest.Run"
        local c0 = origCalls.ISUninstallVehiclePart.complete
        local ok, r = callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv(o))
        check(label, ok and r == true and origCalls.ISUninstallVehiclePart.complete == c0 + 1, tostring(r))
    end
    boomRun("2 異常診斷（一）", {})
    check("2 異常診斷後全域狀態照樣還原",
        ISVehicleMechanics == nil and VehicleUtils.getItems == origGetItems)
    boomRun("2 異常診斷（二，同車種同零件）", {})
    check("2 異常診斷去重（同車種同零件）",
        boomCalls == 1 and S.printCount("could not run the part test BoomTest.Run on the server") == 1, dump())
    assertRefused("2 BoomTest 零件在遠處", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ test = "BoomTest.Run", chr = { py = 140 } }), "too far from the part")
    assertRefused("2 同名 test 在別的零件照常呼叫", "ISUninstallVehiclePart", "complete",
        makeUninstallEnv({ test = "BoomTest.Run", partId = "TireFrontRight" }), "part requirements not met")
    boomRun("2 異常診斷（三，別模組的同名車種）", { veh = { module = "ModX" } })
    boomRun("2 異常診斷（四，同模組的別車種）", { veh = { scriptName = "Van" } })
    check("2 異常診斷去重：別的零件、別模組、別車種各呼叫一次，只印一次",
        boomCalls == 4 and S.printCount("could not run the part test BoomTest.Run on the server") == 1, dump())

    do
        local c0 = origCalls.ISUninstallVehiclePart.complete
        local ok1, r1 = callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({ noPart = true }))
        local ok2, r2 = callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({ noVehicle = true }))
        check("2 part 或 vehicle 是 nil 交給原函式", ok1 and r1 and ok2 and r2 and origCalls.ISUninstallVehiclePart.complete == c0 + 2)
    end

    -- ── [3] 裝零件 ─────────────────────────────────────────────────
    section("[3] 裝零件（ISInstallVehiclePart）")
    resetEnv(true)
    loadFix()
    assertPassed("3 預設（主背包有物品、型別符合）", "ISInstallVehiclePart", "complete", makeInstallEnv({}))
    assertPassed("3 Moveable 物品靠腳本型別與 worldSprite 放行", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ itemType = "Base.MovedTire", itemMoveable = true, itemSprite = "veh_01", itemScript = "Base.OldTire1" }))
    assertPassed("3 表有 area 時站在該區附近放行", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ tableArea = "Engine", chr = { px = 110, py = 101 } }))

    assertRefused("3 槽位已有零件", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ slotOccupied = true }), "slot already has a part")
    assertRefused("3 物品在袋子裡", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ itemWhere = "bag" }), "item not in the main inventory")
    assertRefused("3 物品在地上", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ itemWhere = "floor" }), "item not in the main inventory")
    do
        local a, p = makeInstallEnv({ noItem = true })
        a.item = { getContainer = function() return p:getInventory() end, getFullType = function() return "Base.OldTire1" end }
        assertRefused("3 不是 InventoryItem", "ISInstallVehiclePart", "complete", a, "item not in the main inventory")
    end
    assertRefused("3 型別不在清單", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ itemType = "Base.WrongPart" }), "item does not fit this slot")
    assertRefused("3 getItemType() 是 nil", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ noItemTypes = true }), "item does not fit this slot")
    assertRefused("3 Moveable 無 worldSprite 且 fullType 不符", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ itemType = "Base.MovedTire", itemMoveable = true, itemSprite = nil, itemScript = "Base.OldTire1" }),
        "item does not fit this slot")
    assertRefused("3 Moveable 有 worldSprite 但沒有腳本物品", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ itemType = "Base.MovedTire", itemMoveable = true, itemSprite = "veh_01", itemNoScript = true }),
        "item does not fit this slot")
    assertRefused("3 沒工具", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ noWrench = true }), "part requirements not met")
    assertRefused("3 無 install 表", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ noTable = true }), "the part cannot be installed")
    assertRefused("3 坐在車上", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ chr = { seated = {} } }), "seated in a vehicle")
    assertRefused("3 遠處拒絕", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ chr = { py = 140 } }), "too far from the part")
    assertRefused("3 表有 area 時站在零件原區域拒絕", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ tableArea = "Engine", chr = { px = 100, py = 101 } }), "too far from the part")

    assertPassed("3 機械作弊整支放行", "ISInstallVehiclePart", "complete",
        makeInstallEnv({ slotOccupied = true, itemWhere = "floor", noWrench = true, chr = { mechanicsCheat = true, seated = {}, py = 150 } }))
    do
        local c0 = origCalls.ISInstallVehiclePart.complete
        local ok1, r1 = callMethod("ISInstallVehiclePart", "complete", makeInstallEnv({ noItem = true }))
        local ok2, r2 = callMethod("ISInstallVehiclePart", "complete", makeInstallEnv({ noPart = true }))
        local ok3, r3 = callMethod("ISInstallVehiclePart", "complete", makeInstallEnv({ noVehicle = true }))
        check("3 item/part/vehicle 是 nil 交給原函式",
            ok1 and r1 and ok2 and r2 and ok3 and r3 and origCalls.ISInstallVehiclePart.complete == c0 + 3)
    end

    -- ── [4] 抽油 ───────────────────────────────────────────────────
    section("[4] 抽油（ISTakeGasolineFromVehicle）")
    resetEnv(true)
    loadFix()
    local function gasPass(label, o)
        local a = makeGasEnv("ISTakeGasolineFromVehicle", o)
        local s0, c0 = origCalls.ISTakeGasolineFromVehicle.serverStart, origCalls.ISTakeGasolineFromVehicle.complete
        local ok1 = callMethod("ISTakeGasolineFromVehicle", "serverStart", a)
        local ok2, ret2 = callMethod("ISTakeGasolineFromVehicle", "complete", a)
        check(label .. "：serverStart 與 complete 各一次、無 forceComplete",
            ok1 and ok2 and ret2 == true
                and origCalls.ISTakeGasolineFromVehicle.serverStart == s0 + 1
                and origCalls.ISTakeGasolineFromVehicle.complete == c0 + 1
                and a._forceCompleteCount == 0,
            "s=" .. origCalls.ISTakeGasolineFromVehicle.serverStart .. " c=" .. origCalls.ISTakeGasolineFromVehicle.complete)
    end
    local function gasRefuse(clsName, label, o, why)
        local before = refusals()
        local a = makeGasEnv(clsName, o)
        local s0, c0 = origCalls[clsName].serverStart, origCalls[clsName].complete
        local ok1 = callMethod(clsName, "serverStart", a)
        local ok2, ret2 = callMethod(clsName, "complete", a)
        check(label .. "：serverStart 沒跑、forceComplete 一次、complete 回 false 且沒跑",
            ok1 and ok2 and ret2 == false
                and origCalls[clsName].serverStart == s0
                and a._forceCompleteCount == 1
                and origCalls[clsName].complete == c0,
            "fc=" .. tostring(a._forceCompleteCount) .. " ret=" .. tostring(ret2))
        check(label .. "：整個動作只記一行且原因是 " .. why,
            refusals() == before + 1 and (S.prints[#S.prints] or ""):find("(" .. why, 1, true) ~= nil, dump())
    end

    gasPass("4 空油桶放行", { fluid = "empty" })
    gasPass("4 裝汽油油桶放行", { fluid = "Petrol" })
    gasPass("4 油桶與虹吸管在袋子裡放行", { fluid = "empty", itemWhere = "bag", siphonWhere = "bag" })
    gasPass("4 MOD 油罐（Gasoline Storage）", { fluid = "empty", contentType = "Gasoline Storage" })
    check("4 放行不印訊息", #S.prints == 0, dump())

    gasRefuse("ISTakeGasolineFromVehicle", "4 不是容器", { isContainer = false }, "not a fuel tank")
    gasRefuse("ISTakeGasolineFromVehicle", "4 內容不是汽油", { contentType = "Air" }, "not a fuel tank")
    gasRefuse("ISTakeGasolineFromVehicle", "4 油桶裝水", { fluid = "Water" }, "no usable fuel container")
    gasRefuse("ISTakeGasolineFromVehicle", "4 油桶在地上", { itemWhere = "floor" }, "no usable fuel container")
    gasRefuse("ISTakeGasolineFromVehicle", "4 物品無流體容器", { fluid = "none" }, "no usable fuel container")
    gasRefuse("ISTakeGasolineFromVehicle", "4 沒有虹吸管", { noSiphon = true }, "no siphon hose")
    gasRefuse("ISTakeGasolineFromVehicle", "4 坐在車上", { chr = { seated = {} } }, "seated in a vehicle")
    gasRefuse("ISTakeGasolineFromVehicle", "4 遠處", { chr = { py = 140 } }, "too far from the part")

    do
        local a = makeGasEnv("ISTakeGasolineFromVehicle", { noSiphon = true, noNetAction = true })
        local ok1 = callMethod("ISTakeGasolineFromVehicle", "serverStart", a)
        local ok2, ret2 = callMethod("ISTakeGasolineFromVehicle", "complete", a)
        check("4 沒有 netAction 時拒絕不拋錯", ok1 and ok2 and ret2 == false)
    end
    do
        local s0, c0 = origCalls.ISTakeGasolineFromVehicle.serverStart, origCalls.ISTakeGasolineFromVehicle.complete
        for _, opt in ipairs({ { noItem = true }, { noPart = true }, { noVehicle = true } }) do
            local a = makeGasEnv("ISTakeGasolineFromVehicle", opt)
            callMethod("ISTakeGasolineFromVehicle", "serverStart", a)
            callMethod("ISTakeGasolineFromVehicle", "complete", a)
        end
        check("4 item/part/vehicle 是 nil：serverStart 與 complete 都交給原函式",
            origCalls.ISTakeGasolineFromVehicle.serverStart == s0 + 3
                and origCalls.ISTakeGasolineFromVehicle.complete == c0 + 3)
    end
    check("4 serverStop 沒被包", ISTakeGasolineFromVehicle.serverStop == origFns.ISTakeGasolineFromVehicle.serverStop)

    -- ── [5] 加油 ───────────────────────────────────────────────────
    section("[5] 加油（ISAddGasolineToVehicle）")
    resetEnv(true)
    loadFix()
    do
        local a = makeGasEnv("ISAddGasolineToVehicle", { fluid = "Petrol", itemWhere = "bag" })
        local s0, c0 = origCalls.ISAddGasolineToVehicle.serverStart, origCalls.ISAddGasolineToVehicle.complete
        local ok1 = callMethod("ISAddGasolineToVehicle", "serverStart", a)
        local ok2, ret2 = callMethod("ISAddGasolineToVehicle", "complete", a)
        check("5 裝汽油油桶（袋子裡也算）放行",
            ok1 and ok2 and ret2 == true
                and origCalls.ISAddGasolineToVehicle.serverStart == s0 + 1
                and origCalls.ISAddGasolineToVehicle.complete == c0 + 1
                and a._forceCompleteCount == 0)
    end
    do
        local a = makeGasEnv("ISAddGasolineToVehicle", { fluid = "Petrol", contentType = "Gasoline Storage" })
        local s0, c0 = origCalls.ISAddGasolineToVehicle.serverStart, origCalls.ISAddGasolineToVehicle.complete
        callMethod("ISAddGasolineToVehicle", "serverStart", a)
        local ok, ret = callMethod("ISAddGasolineToVehicle", "complete", a)
        check("5 MOD 油罐（Gasoline Storage）照油箱放行",
            ok and ret == true and a._forceCompleteCount == 0
                and origCalls.ISAddGasolineToVehicle.serverStart == s0 + 1
                and origCalls.ISAddGasolineToVehicle.complete == c0 + 1, dump())
    end
    gasRefuse("ISAddGasolineToVehicle", "5 空油桶", { fluid = "empty" }, "no fuel container with gasoline")
    gasRefuse("ISAddGasolineToVehicle", "5 裝水油桶", { fluid = "Water" }, "no fuel container with gasoline")
    gasRefuse("ISAddGasolineToVehicle", "5 油桶在地上", { fluid = "Petrol", itemWhere = "floor" }, "no fuel container with gasoline")
    gasRefuse("ISAddGasolineToVehicle", "5 不是油箱", { fluid = "Petrol", contentType = "Air" }, "not a fuel tank")
    gasRefuse("ISAddGasolineToVehicle", "5 坐在車上", { fluid = "Petrol", chr = { seated = {} } }, "seated in a vehicle")
    gasRefuse("ISAddGasolineToVehicle", "5 遠處", { fluid = "Petrol", chr = { py = 140 } }, "too far from the part")
    do
        local s0, c0 = origCalls.ISAddGasolineToVehicle.serverStart, origCalls.ISAddGasolineToVehicle.complete
        for _, opt in ipairs({ { noItem = true }, { noPart = true }, { noVehicle = true } }) do
            local a = makeGasEnv("ISAddGasolineToVehicle", opt)
            callMethod("ISAddGasolineToVehicle", "serverStart", a)
            callMethod("ISAddGasolineToVehicle", "complete", a)
        end
        check("5 item/part/vehicle 是 nil：serverStart 與 complete 都交給原函式",
            origCalls.ISAddGasolineToVehicle.serverStart == s0 + 3
                and origCalls.ISAddGasolineToVehicle.complete == c0 + 3)
    end
    check("5 serverStop 沒被包", ISAddGasolineToVehicle.serverStop == origFns.ISAddGasolineToVehicle.serverStop)

    -- ── [6] 打氣 ───────────────────────────────────────────────────
    section("[6] 打氣（ISInflateTire）")
    resetEnv(true)
    loadFix()
    assertPassed("6 預設（psi=容量）", "ISInflateTire", "complete", makeInflateEnv({}))
    assertPassed("6 打氣筒在袋子裡、psi=容量+5", "ISInflateTire", "complete",
        makeInflateEnv({ pumpWhere = "bag", psiTarget = 40 }))
    assertPassed("6 邊界：psi=0", "ISInflateTire", "complete", makeInflateEnv({ psiTarget = 0 }))
    assertPassed("6 邊界：距離剛好在界內", "ISInflateTire", "complete", makeInflateEnv({ chr = { py = 103.41 } }))

    assertRefused("6 不是容器", "ISInflateTire", "complete", makeInflateEnv({ isContainer = false }), "not an inflatable tire")
    assertRefused("6 不是 Air 容器", "ISInflateTire", "complete", makeInflateEnv({ contentType = "Gasoline" }), "not an inflatable tire")
    assertRefused("6 沒裝輪胎", "ISInflateTire", "complete", makeInflateEnv({ noTire = true }), "not an inflatable tire")
    assertRefused("6 沒有打氣筒", "ISInflateTire", "complete", makeInflateEnv({ noPump = true }), "no tire pump")
    assertRefused("6 psi 超出上限（容量+5.01）", "ISInflateTire", "complete",
        makeInflateEnv({ psiTarget = 40.01 }), "pressure target out of range")
    assertRefused("6 psi 為負（-1）", "ISInflateTire", "complete",
        makeInflateEnv({ psiTarget = -1 }), "pressure target out of range")
    assertRefused("6 psi 為 NaN", "ISInflateTire", "complete",
        makeInflateEnv({ psiTarget = 0 / 0 }), "pressure target out of range")
    assertRefused("6 psi 為 nil", "ISInflateTire", "complete",
        makeInflateEnv({ nilPsi = true }), "pressure target out of range")
    assertRefused("6 psi 為字串", "ISInflateTire", "complete",
        makeInflateEnv({ psiTarget = "35" }), "pressure target out of range")
    assertRefused("6 坐在車上", "ISInflateTire", "complete",
        makeInflateEnv({ chr = { seated = {} } }), "seated in a vehicle")
    assertRefused("6 遠處", "ISInflateTire", "complete",
        makeInflateEnv({ chr = { py = 140 } }), "too far from the part")
    do
        local a, _, v, part = makeInflateEnv({ noPump = true })
        callMethod("ISInflateTire", "complete", a)
        check("6 complete 拒絕時把胎壓送回客戶端", #v.partSyncs == 1 and v.partSyncs[1] == part)
        local a2, _, v2 = makeInflateEnv({ noPump = true })
        callMethod("ISInflateTire", "serverStop", a2)
        check("6 serverStop 拒絕時把胎壓送回客戶端", #v2.partSyncs == 1)
        local a3, _, v3 = makeInflateEnv({})
        callMethod("ISInflateTire", "complete", a3)
        callMethod("ISInflateTire", "serverStop", a3)
        check("6 放行時不另送胎壓", #v3.partSyncs == 0)
        local ok4, r4 = callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true, veh = { syncError = true } }))
        callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true, veh = { syncError = true } }))
        check("6 送回胎壓出錯：照樣拒絕、印一次",
            ok4 and r4 == false and S.printCount("could not send the server state back after refusing inflating a tire.") == 1, dump())
    end

    -- serverStop 與「只判一次」
    do
        local st0 = origCalls.ISInflateTire.serverStop
        local aBad = makeInflateEnv({ noPump = true })
        local before = refusals()
        local ok1 = callMethod("ISInflateTire", "serverStop", aBad)
        local ok2, ret2 = callMethod("ISInflateTire", "complete", aBad)
        check("6 serverStop 拒絕不呼叫原函式，之後 complete 也回 false 且只記一行",
            ok1 and ok2 and ret2 == false and origCalls.ISInflateTire.serverStop == st0 and refusals() == before + 1)

        local aGood, pGood = makeInflateEnv({})
        local c0 = origCalls.ISInflateTire.complete
        local ok3, ret3 = callMethod("ISInflateTire", "complete", aGood)
        pGood.y = 150 -- complete 放行後角色走遠
        local before2 = refusals()
        local ok4 = callMethod("ISInflateTire", "serverStop", aGood)
        check("6 complete 放行後走遠，serverStop 照樣呼叫原函式且不再記一行",
            ok3 and ret3 == true and ok4
                and origCalls.ISInflateTire.complete == c0 + 1
                and origCalls.ISInflateTire.serverStop == st0 + 1
                and refusals() == before2)
    end
    do
        local c0, st0 = origCalls.ISInflateTire.complete, origCalls.ISInflateTire.serverStop
        for _, opt in ipairs({ { noPart = true }, { noVehicle = true } }) do
            local a = makeInflateEnv(opt)
            callMethod("ISInflateTire", "complete", a)
            callMethod("ISInflateTire", "serverStop", a)
        end
        check("6 part 或 vehicle 是 nil：complete 與 serverStop 都交給原函式",
            origCalls.ISInflateTire.complete == c0 + 2 and origCalls.ISInflateTire.serverStop == st0 + 2)
    end

    -- ── [7] 開關車窗 ───────────────────────────────────────────────
    section("[7] 開關車窗（ISOpenCloseVehicleWindow）")
    resetEnv(true)
    loadFix()
    assertPassed("7 坐在這台車上、可開關、沒破、已安裝", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", { seatedSame = true }))
    assertPassed("7 沒有物品槽位而 getInventoryItem() nil 也放行", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", { seatedSame = true, noItemTypes = true, noInstalled = true }))

    assertRefused("7 零件沒有車窗", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", { seatedSame = true, hasWindow = false }), "the part has no window")
    assertRefused("7 先查車窗再查坐車（沒窗又沒坐車）", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", { hasWindow = false }), "the part has no window")
    assertRefused("7 沒坐車", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", {}), "not seated in this vehicle")
    assertRefused("7 坐別台車", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", { seatedOther = true }), "not seated in this vehicle")
    assertRefused("7 不能開關", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", { seatedSame = true, windowOpts = { openable = false } }), "the window cannot be operated")
    assertRefused("7 已破", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", { seatedSame = true, windowOpts = { destroyed = true } }), "the window cannot be operated")
    assertRefused("7 有槽位但沒裝", "ISOpenCloseVehicleWindow", "complete",
        makeWindowEnv("ISOpenCloseVehicleWindow", { seatedSame = true, noInstalled = true }), "the window cannot be operated")
    do
        local c0 = origCalls.ISOpenCloseVehicleWindow.complete
        local ok1, r1 = callMethod("ISOpenCloseVehicleWindow", "complete", makeWindowEnv("ISOpenCloseVehicleWindow", { noPart = true }))
        local ok2, r2 = callMethod("ISOpenCloseVehicleWindow", "complete", makeWindowEnv("ISOpenCloseVehicleWindow", { noVehicle = true }))
        check("7 part 或 vehicle 是 nil 交給原函式",
            ok1 and r1 and ok2 and r2 and origCalls.ISOpenCloseVehicleWindow.complete == c0 + 2)
    end

    -- ── [8] 打破車窗 ───────────────────────────────────────────────
    section("[8] 打破車窗（ISSmashVehicleWindow）")
    resetEnv(true)
    loadFix()
    assertPassed("8 坐在這台車上（遠處也放行）", "ISSmashVehicleWindow", "complete",
        makeWindowEnv("ISSmashVehicleWindow", { seatedSame = true, chr = { py = 150 } }))
    assertPassed("8 車外近處放行", "ISSmashVehicleWindow", "complete",
        makeWindowEnv("ISSmashVehicleWindow", {}))

    assertRefused("8 零件沒有車窗", "ISSmashVehicleWindow", "complete",
        makeWindowEnv("ISSmashVehicleWindow", { hasWindow = false }), "the part has no window")
    assertRefused("8 isHittable() 為假", "ISSmashVehicleWindow", "complete",
        makeWindowEnv("ISSmashVehicleWindow", { windowOpts = { hittable = false } }), "the window cannot be smashed")
    assertRefused("8 坐在別台車上", "ISSmashVehicleWindow", "complete",
        makeWindowEnv("ISSmashVehicleWindow", { seatedOther = true }), "seated in a vehicle")
    assertRefused("8 車外遠處", "ISSmashVehicleWindow", "complete",
        makeWindowEnv("ISSmashVehicleWindow", { chr = { py = 140 } }), "too far from the part")

    do
        local c0 = origCalls.ISSmashVehicleWindow.complete
        local ok1, r1 = callMethod("ISSmashVehicleWindow", "complete", makeWindowEnv("ISSmashVehicleWindow", { noPart = true }))
        check("8 part 是 nil 交給原函式", ok1 and r1 and origCalls.ISSmashVehicleWindow.complete == c0 + 1)
        assertRefused("8 vehicle 是 nil 但 part 在：照查且車取自零件", "ISSmashVehicleWindow", "complete",
            makeWindowEnv("ISSmashVehicleWindow", { noVehicle = true, chr = { py = 140 } }), "too far from the part")
    end

    -- ── [9] 打破窗戶（ISSmashWindow）────────────────────────────────
    section("[9] 打破窗戶（ISSmashWindow）")
    resetEnv(true)
    loadFix()
    do
        local c0 = origCalls.ISSmashWindow.complete
        local buildingWin = { _is = {}, isDestroyed = function() return false end }
        local a = newAction("ISSmashWindow", { character = newPlayer({ py = 140 }), window = buildingWin })
        local ok, ret = callMethod("ISSmashWindow", "complete", a)
        check("9 建築窗戶交給原函式、不印", ok and ret == true and origCalls.ISSmashWindow.complete == c0 + 1 and #S.prints == 0, dump())

        local v = newVehicle({})
        local realPart = newPart(v, { id = "WindowFrontLeft", hasWindow = true, windowOpts = { destroyed = true } })
        local aDest = newAction("ISSmashWindow", { character = newPlayer({ py = 140 }), window = realPart:getWindow() })
        ok, ret = callMethod("ISSmashWindow", "complete", aDest)
        check("9 已破車窗交給原函式、不印", ok and ret == true and origCalls.ISSmashWindow.complete == c0 + 2 and #S.prints == 0, dump())

        local intactPart = newPart(v, { id = "WindowRearRight", area = "TireFrontLeft", hasWindow = true })
        local decoyPart = newPart(v, { id = "DecoyPartId", area = "TireFrontLeft", hasWindow = true })
        local aFar = newAction("ISSmashWindow", {
            character = newPlayer({ py = 140 }),
            window = intactPart:getWindow(),
            vehiclePart = decoyPart,
        })
        assertRefused("9 未破車窗車外遠處拒絕", "ISSmashWindow", "complete", aFar, "too far from the part")
        check("9 拒絕行取自 window:getPart()（非 vehiclePart）",
            (S.prints[#S.prints] or ""):find("on WindowRearRight of CarNormal", 1, true) ~= nil, dump())

        local aSeat = newAction("ISSmashWindow", {
            character = newPlayer({ seated = v, py = 140 }),
            window = intactPart:getWindow(),
        })
        assertPassed("9 坐在這台車上放行", "ISSmashWindow", "complete", aSeat)

        local aNear = newAction("ISSmashWindow", {
            character = newPlayer({}),
            window = intactPart:getWindow(),
        })
        assertPassed("9 車外近處放行", "ISSmashWindow", "complete", aNear)
    end

    -- ── [10] 共用：格式、額度、容錯、載入與快照 ────────────────────
    section("[10] 共用（格式、額度、容錯、載入、快照）")
    resetEnv(true)
    loadFix()
    assertRefused("10 格式檢查", "ISInflateTire", "complete", makeInflateEnv({ noPump = true }), "no tire pump")
    check("10 拒絕行完整格式正確",
        S.prints[#S.prints] == '[MinidoracatFixes] MDFX_VehicleActionGuard refused inflating a tire (no tire pump) on TireFrontLeft of CarNormal id=7 at 100,100,0 by player="tester" onlineID=3 steamid~76561198000000000 (#1). See docs/fixes.md MDFX_VehicleActionGuard',
        dump())
    local hasLuaLine = false
    for i = 1, #S.prints do
        if S.prints[i]:find(".lua:", 1, true) then hasLuaLine = true end
    end
    check("10 輸出的訊息都不含 .lua:", not hasLuaLine, dump())

    -- 額度測試（不同動作共用同一個連線額度）
    resetEnv(true)
    loadFix()
    for i = 1, 22 do
        if i % 2 == 0 then
            callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true }))
        else
            callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({ noWrench = true }))
        end
    end
    check("10 同連線不同動作共用：20 行＋1 行提示＋之後不記",
        refusals() == 20 and S.printCount("further refused vehicle actions from this connection") == 1
            and S.printCount("could not log a refused vehicle action") == 0,
        refusals() .. " | " .. dump())
    callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true, chr = { onlineID = 4 } }))
    check("10 別的 onlineID 照記",
        refusals() == 21 and S.printed("onlineID=4 steamid~76561198000000000 (#1)"), dump())

    resetEnv(true)
    loadFix()
    for _ = 1, 21 do
        callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true }))
    end
    for i = 1, 499 do
        callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true, chr = { onlineID = 1000 + i } }))
    end
    local n0 = refusals()
    callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true }))
    check("10 記住 500 個連線時額度照舊", refusals() == n0, dump())
    callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true, chr = { onlineID = 1500 } }))
    callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true }))
    check("10 第 501 個連線觸發整表重來，原連線重記 (#1)",
        (S.prints[#S.prints] or ""):find('onlineID=3 steamid~76561198000000000 (#1)', 1, true) ~= nil, dump())

    -- 記 log 出錯
    resetEnv(true)
    loadFix()
    do
        local a1 = makeInflateEnv({ noPump = true, chr = { steamError = true } })
        local a2 = makeInflateEnv({ noPump = true, chr = { steamError = true } })
        local ok1, r1 = callMethod("ISInflateTire", "complete", a1)
        local ok2, r2 = callMethod("ISInflateTire", "complete", a2)
        check("10 記 log 出錯：照樣拒絕且印一次",
            ok1 and r1 == false and ok2 and r2 == false
                and S.printCount("could not log a refused vehicle action") == 1, dump())
    end

    -- 檢查本身出錯
    resetEnv(true)
    loadFix()
    do
        local c0 = origCalls.ISOpenCloseVehicleWindow.complete
        local ok1, r1 = callMethod("ISOpenCloseVehicleWindow", "complete",
            makeWindowEnv("ISOpenCloseVehicleWindow", { windowError = true }))
        local ok2, r2 = callMethod("ISOpenCloseVehicleWindow", "complete",
            makeWindowEnv("ISOpenCloseVehicleWindow", { windowError = true }))
        check("10 檢查出錯：同 class 只印一次",
            ok1 and r1 == true and ok2 and r2 == true
                and origCalls.ISOpenCloseVehicleWindow.complete == c0 + 2
                and S.printCount("could not check operating a window") == 1, dump())

        local s0 = origCalls.ISSmashVehicleWindow.complete
        local ok3, r3 = callMethod("ISSmashVehicleWindow", "complete",
            makeWindowEnv("ISSmashVehicleWindow", { windowError = true }))
        check("10 不同 class 檢查出錯各印一次",
            ok3 and r3 == true and origCalls.ISSmashVehicleWindow.complete == s0 + 1
                and S.printCount("could not check smashing a window") == 1, dump())
    end

    -- 讀不到區域
    resetEnv(true)
    loadFix()
    do
        local noAreas = { TireFrontLeft = true, Engine = true }
        assertPassed("10 讀不到區域：印一次（第一次）", "ISInflateTire", "complete",
            makeInflateEnv({ veh = { noAreas = noAreas }, chr = { py = 200 } }))
        assertPassed("10 同車種同區只印一次", "ISInflateTire", "complete",
            makeInflateEnv({ veh = { noAreas = noAreas }, chr = { py = 200 } }))
        check("10 讀不到區域提示正確且只印一次",
            S.printCount("could not find the TireFrontLeft area of a CarNormal.") == 1, dump())
        assertPassed("10 同車種別區另印一次", "ISInflateTire", "complete",
            makeInflateEnv({ partArea = "Engine", veh = { noAreas = noAreas }, chr = { py = 200 } }))
        check("10 別區另印",
            S.printCount("could not find the Engine area of a CarNormal.") == 1, dump())
        assertRefused("10 讀不到區域時坐車照樣拒絕", "ISInflateTire", "complete",
            makeInflateEnv({ veh = { noAreas = noAreas }, chr = { seated = {} } }), "seated in a vehicle")
    end

    -- 原函式拋錯原樣外洩
    resetEnv(true)
    ISInflateTire.complete = function() error("some future vanilla problem") end
    loadFix()
    do
        local ok, err = callMethod("ISInflateTire", "complete", makeInflateEnv({}))
        check("10 原函式拋錯原樣外洩且不印診斷",
            not ok and tostring(err):find("some future vanilla problem", 1, true) ~= nil and not S.printed("[MinidoracatFixes]"),
            tostring(err) .. " | " .. dump())
    end

    -- 重複載入與後載替換
    resetEnv(true)
    loadFix()
    local wrappedInflate = ISInflateTire.complete
    loadFix()
    S.fireBoot()
    check("10 重複載入不疊第二層",
        ISInflateTire.complete == wrappedInflate and ISInflateTire.MDFX_vehicleActionGuardISInflateTire == wrappedInflate)
    do
        local otherCalls = 0
        ISInflateTire.complete = function() otherCalls = otherCalls + 1 return true end
        S.fireBoot()
        local ok1, r1 = callMethod("ISInflateTire", "complete", makeInflateEnv({ noPump = true }))
        check("10 後載替換後重新包裝：拒絕不呼叫新函式", ok1 and r1 == false and otherCalls == 0)
        local ok2, r2 = callMethod("ISInflateTire", "complete", makeInflateEnv({}))
        check("10 後載替換後重新包裝：放行傳到新函式", ok2 and r2 == true and otherCalls == 1)
    end
    do
        resetEnv(true)
        loadFix()
        local firstComplete = ISInflateTire.complete
        local first = MDFX_Guard.installed.MDFX_vehicleActionGuardISInflateTire
        local origComplete = first and first.originals.complete
        local stopCalls = 0
        local newStop = function() stopCalls = stopCalls + 1 end
        ISInflateTire.serverStop = newStop
        S.fireBoot()
        local ok1 = callMethod("ISInflateTire", "serverStop", makeInflateEnv({ noPump = true }))
        check("10 後載只換掉 serverStop：重新包裝、拒絕不呼叫新函式", ok1 and stopCalls == 0)
        local ok2 = callMethod("ISInflateTire", "serverStop", makeInflateEnv({}))
        check("10 後載只換掉 serverStop：放行傳到新函式", ok2 and stopCalls == 1)
        local c0 = origCalls.ISInflateTire.complete
        local ok3, r3 = callMethod("ISInflateTire", "complete", makeInflateEnv({}))
        check("10 後載只換掉 serverStop：complete 照原本的原函式",
            ok3 and r3 == true and origCalls.ISInflateTire.complete == c0 + 1)
        local now = MDFX_Guard.installed.MDFX_vehicleActionGuardISInflateTire
        check("10 後載只換掉 serverStop：complete 重包時只包一層",
            now ~= nil and ISInflateTire.complete ~= firstComplete and ISInflateTire.complete == now.wrappers.complete
                and now.originals.complete == origComplete and now.originals.serverStop == newStop)
        local wrapped = ISInflateTire.complete
        S.fireBoot()
        check("10 沒有再被換掉時復查不重包",
            ISInflateTire.complete == wrapped and MDFX_Guard.installed.MDFX_vehicleActionGuardISInflateTire == now)
    end

    -- 某 class 不存在
    resetEnv(true)
    ISInflateTire = nil
    do
        local ok = pcall(loadFix)
        check("10 某 class 不存在：印 NOT installed、其餘照包",
            ok and S.printed("vehicleActionGuardISInflateTire NOT installed")
                and ISUninstallVehiclePart.MDFX_vehicleActionGuardISUninstallVehiclePart ~= nil
                and ISSmashWindow.MDFX_vehicleActionGuardISSmashWindow ~= nil, dump())
    end

    -- 成員快照
    resetEnv(true)
    local snaps = {}
    for _, spec in ipairs(ACTION_SPECS) do
        snaps[spec.name] = S.snapshotKeys(_G[spec.name])
    end
    loadFix()
    local snapOk = true
    for _, spec in ipairs(ACTION_SPECS) do
        local cls = _G[spec.name]
        local marker = "MDFX_vehicleActionGuard" .. spec.name
        local extra = S.extraKeys(cls, snaps[spec.name], marker)
        if #extra ~= 0 or cls.someOtherMember ~= "keep" or cls[marker] ~= cls[spec.anchor] then
            snapOk = false
        end
    end
    check("10 成員快照：只新增 marker 且 someOtherMember 保留", snapOk)

    -- 沒有零件的動作：拒絕行只寫車，沒坐車時連車都不寫
    resetEnv(true)
    loadFix()
    assertRefused("10 接線格式（坐副駕）", "ISHotwireVehicle", "complete", makeHotwireEnv({ passenger = true }), "not the driver")
    check("10 接線拒絕行只寫車",
        S.prints[#S.prints] == '[MinidoracatFixes] MDFX_VehicleActionGuard refused hotwiring a vehicle (not the driver) on CarNormal id=7 at 100,100,0 by player="tester" onlineID=3 steamid~76561198000000000 (#1). See docs/fixes.md MDFX_VehicleActionGuard',
        dump())
    assertRefused("10 接線格式（不在車上）", "ISHotwireVehicle", "complete", makeHotwireEnv({ outside = true }), "not the driver")
    check("10 不在車上的接線拒絕行不寫車",
        S.prints[#S.prints] == '[MinidoracatFixes] MDFX_VehicleActionGuard refused hotwiring a vehicle (not the driver) by player="tester" onlineID=3 steamid~76561198000000000 (#2). See docs/fixes.md MDFX_VehicleActionGuard',
        dump())
    assertRefused("10 燒毀車格式", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ chr = { py = 106 } }), "too far from the vehicle")
    check("10 燒毀車拒絕行只寫車且附距離",
        (S.prints[#S.prints] or ""):find("(too far from the vehicle: 6.00 > 5.24) on CarNormal id=7 at 100,100,0 by", 1, true) ~= nil,
        dump())

    -- ── [11] 放氣 ──────────────────────────────────────────────────
    section("[11] 放氣（ISDeflateTire）")
    resetEnv(true)
    loadFix()
    assertPassed("11 車外在輪胎附近（不需要打氣筒）", "ISDeflateTire", "complete",
        makeInflateEnv({ cls = "ISDeflateTire", noPump = true, psiTarget = 0 }))
    assertRefused("11 不是 Air 容器", "ISDeflateTire", "complete",
        makeInflateEnv({ cls = "ISDeflateTire", contentType = "Gasoline" }), "not an inflatable tire")
    assertRefused("11 沒裝輪胎", "ISDeflateTire", "complete",
        makeInflateEnv({ cls = "ISDeflateTire", noTire = true }), "not an inflatable tire")
    assertRefused("11 不是容器", "ISDeflateTire", "complete",
        makeInflateEnv({ cls = "ISDeflateTire", isContainer = false }), "not an inflatable tire")
    assertRefused("11 坐在車上", "ISDeflateTire", "complete",
        makeInflateEnv({ cls = "ISDeflateTire", chr = { seated = {} } }), "seated in a vehicle")
    do
        local a, _, v = makeInflateEnv({ cls = "ISDeflateTire", chr = { py = 140 } })
        assertRefused("11 遠處", "ISDeflateTire", "complete", a, "too far from the part")
        check("11 complete 拒絕時把胎壓送回客戶端", #v.partSyncs == 1)
        local st0 = origCalls.ISDeflateTire.serverStop
        local a2, _, v2 = makeInflateEnv({ cls = "ISDeflateTire", chr = { py = 140 } })
        local ok = callMethod("ISDeflateTire", "serverStop", a2)
        check("11 serverStop 遠處不寫入、送回胎壓", ok and origCalls.ISDeflateTire.serverStop == st0 and #v2.partSyncs == 1)
        local ok2 = callMethod("ISDeflateTire", "serverStop", makeInflateEnv({ cls = "ISDeflateTire" }))
        check("11 serverStop 近處照原版", ok2 and origCalls.ISDeflateTire.serverStop == st0 + 1)
    end
    assertPassed("11 part 是 nil 交給原函式", "ISDeflateTire", "complete", makeInflateEnv({ cls = "ISDeflateTire", noPart = true }))
    assertPassed("11 vehicle 是 nil 交給原函式", "ISDeflateTire", "complete",
        makeInflateEnv({ cls = "ISDeflateTire", noVehicle = true, chr = { py = 140 } }))
    check("11 過程中沒有檢查出錯", not S.printed("could not"), dump())

    -- ── [12] 加油機加油 ────────────────────────────────────────────
    section("[12] 加油機加油（ISRefuelFromGasPump）")
    resetEnv(true)
    loadFix()
    assertPassed("12 加油機在車旁、人在油箱口", "ISRefuelFromGasPump", "complete", makeRefuelEnv({}))
    assertPassed("12 MOD 油罐（Gasoline Storage）", "ISRefuelFromGasPump", "complete",
        makeRefuelEnv({ contentType = "Gasoline Storage", partId = "500FuelTank" }))
    assertPassed("12 加油機剛好在界內（8.51 ≤ 9.24）", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ sx = 108 }))
    assertPassed("12 長車：加油機在車身外 5 格也放行", "ISRefuelFromGasPump", "complete",
        makeRefuelEnv({ veh = { extZ = 12 }, sy = 110 }))
    assertRefused("12 不是油箱", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ contentType = "Water" }), "not a fuel tank")
    assertRefused("12 加油機不在了", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ stationGone = true }), "the fuel pump is gone")
    assertRefused("12 加油機已從格子移除（格子參照還在）", "ISRefuelFromGasPump", "complete",
        makeRefuelEnv({ stationRemoved = true }), "the fuel pump is gone")
    do
        -- 不是加油機的物件 getPipedFuelAmount 回 -1（IsoObject.java:2556）
        local a = makeRefuelEnv({ pumpStart = -1 })
        assertRefused("12 不是加油機（開始存量 -1）", "ISRefuelFromGasPump", "complete", a, "the fuel pump had no fuel")
        check("12 不是加油機：拒絕但不寫那個物件", #a.fuelStation.writes == 0)
        local b = makeRefuelEnv({ pumpStart = 0 })
        callMethod("ISRefuelFromGasPump", "serverStop", b)
        check("12 加油機開始就沒油：serverStop 拒絕、不寫加油機", #b.fuelStation.writes == 0 and S.printed("the fuel pump had no fuel"))
    end
    assertRefused("12 沒有開始存量、加油機現在也沒油", "ISRefuelFromGasPump", "complete",
        makeRefuelEnv({ noPumpStart = true, pipedNow = -1 }), "the fuel pump had no fuel")
    assertPassed("12 沒有開始存量、加油機現在有油", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ noPumpStart = true }))
    assertRefused("12 加油機離車太遠", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ sx = 110 }),
        "the fuel pump is too far from the vehicle")
    check("12 加油機距離附在拒絕行", (S.prints[#S.prints] or ""):find(": 10.51 > 9.24)", 1, true) ~= nil, dump())
    assertRefused("12 坐在車上", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ chr = { seated = {} } }), "seated in a vehicle")
    do
        local a, _, v = makeRefuelEnv({ chr = { py = 140 } })
        assertRefused("12 人離油箱口太遠", "ISRefuelFromGasPump", "complete", a, "too far from the part")
        check("12 complete 拒絕時把油量送回客戶端", #v.partSyncs == 1)
        check("12 complete 拒絕時加油機放回開始的存量", #a.fuelStation.writes == 1 and a.fuelStation.writes[1] == 80)
        local st0 = origCalls.ISRefuelFromGasPump.serverStop
        local a2, _, v2 = makeRefuelEnv({ chr = { py = 140 } })
        local ok = callMethod("ISRefuelFromGasPump", "serverStop", a2)
        check("12 serverStop 拒絕不寫入、送回油量", ok and origCalls.ISRefuelFromGasPump.serverStop == st0 and #v2.partSyncs == 1)
        check("12 serverStop 拒絕時加油機放回開始的存量", #a2.fuelStation.writes == 1 and a2.fuelStation.writes[1] == 80)
        local a3 = makeRefuelEnv({})
        local ok2 = callMethod("ISRefuelFromGasPump", "serverStop", a3)
        check("12 serverStop 放行照原版、守衛不寫加油機", ok2 and origCalls.ISRefuelFromGasPump.serverStop == st0 + 1 and #a3.fuelStation.writes == 0)
        local a4 = makeRefuelEnv({ stationRemoved = true })
        callMethod("ISRefuelFromGasPump", "serverStop", a4)
        check("12 加油機已從格子移除：拒絕但不寫加油機", #a4.fuelStation.writes == 0)
        local a6 = makeRefuelEnv({ stationGone = true })
        callMethod("ISRefuelFromGasPump", "serverStop", a6)
        check("12 加油機不在了：拒絕但不寫加油機", #a6.fuelStation.writes == 0)
        -- 別人同時從同一台加油機取油：只加回這個動作扣的（complete 10、serverStop 進度一半 5）
        local a7 = makeRefuelEnv({ chr = { py = 140 }, pipedNow = 50 })
        callMethod("ISRefuelFromGasPump", "complete", a7)
        check("12 complete 拒絕：別人取走的油不補回（50＋10）", a7.fuelStation.writes[1] == 60)
        local a8 = makeRefuelEnv({ chr = { py = 140 }, pipedNow = 60 })
        callMethod("ISRefuelFromGasPump", "serverStop", a8)
        check("12 serverStop 拒絕：照進度加回（60＋5）", a8.fuelStation.writes[1] == 65)
        local a9 = makeRefuelEnv({ chr = { py = 140 }, pipedNow = 79, progress = 0.2 })
        callMethod("ISRefuelFromGasPump", "serverStop", a9)
        check("12 加回最多到開始的存量", a9.fuelStation.writes[1] == 80)
        local a10 = makeRefuelEnv({ chr = { py = 140 }, pipedNow = 90, progress = 0 })
        callMethod("ISRefuelFromGasPump", "serverStop", a10)
        check("12 還沒扣就停下：不動加油機（現值高於開始也不壓低）", #a10.fuelStation.writes == 0)
        local a5 = makeRefuelEnv({ chr = { py = 140 }, noPumpStart = true })
        callMethod("ISRefuelFromGasPump", "serverStop", a5)
        check("12 沒有開始存量：拒絕但不寫加油機", #a5.fuelStation.writes == 0)
    end
    assertPassed("12 加油機是 nil 交給原函式", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ noStation = true, sx = 999 }))
    assertPassed("12 part 是 nil 交給原函式", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ noPart = true }))
    assertPassed("12 vehicle 是 nil 交給原函式", "ISRefuelFromGasPump", "complete",
        makeRefuelEnv({ noVehicle = true, sx = 999, chr = { py = 140 } }))
    check("12 過程中沒有檢查出錯", not S.printed("could not"), dump())

    -- ── [13] 接線 ──────────────────────────────────────────────────
    section("[13] 接線（ISHotwireVehicle）")
    resetEnv(true)
    loadFix()
    assertPassed("13 駕駛、電子 1 機械 2", "ISHotwireVehicle", "complete", makeHotwireEnv({}))
    assertPassed("13 駕駛、技能 0 但有竊賊特質", "ISHotwireVehicle", "complete",
        makeHotwireEnv({ elec = 0, mech = 0, chr = { traits = { Burglar = true } } }))
    assertRefused("13 電子 0", "ISHotwireVehicle", "complete", makeHotwireEnv({ elec = 0 }), "not skilled enough to hotwire")
    assertRefused("13 機械 1", "ISHotwireVehicle", "complete", makeHotwireEnv({ mech = 1 }), "not skilled enough to hotwire")
    assertRefused("13 副駕", "ISHotwireVehicle", "complete", makeHotwireEnv({ passenger = true }), "not the driver")
    assertRefused("13 不在車上", "ISHotwireVehicle", "complete", makeHotwireEnv({ outside = true }), "not the driver")
    assertPassed("13 帶 anycar 欄位（MOD 的配鑰匙）交給原函式", "ISHotwireVehicle", "complete",
        makeHotwireEnv({ outside = true, elec = 0, mech = 0, anycar = { job = "make" } }))
    check("13 過程中沒有檢查出錯", not S.printed("could not"), dump())

    -- ── [14] 移除燒毀車 ────────────────────────────────────────────
    section("[14] 移除燒毀車（ISRemoveBurntVehicle）")
    resetEnv(true)
    loadFix()
    assertPassed("14 身上有面罩、在車旁", "ISRemoveBurntVehicle", "complete", makeBurntEnv({}))
    assertPassed("14 面罩在袋子裡", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ maskWhere = "bag" }))
    assertPassed("14 面罩只靠標籤", "ISRemoveBurntVehicle", "complete",
        makeBurntEnv({ maskType = "Base.ModMask", maskTags = { "WeldingMask" } }))
    assertPassed("14 剛好在界內（5.20 ≤ 5.24）", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ chr = { py = 105.2 } }))
    assertRefused("14 沒面罩", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ noMask = true }), "no welding mask")
    assertRefused("14 別的東西不算面罩", "ISRemoveBurntVehicle", "complete",
        makeBurntEnv({ maskType = "Base.GasMask" }), "no welding mask")
    assertRefused("14 車已經被移除", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ veh = { removed = true } }), "the vehicle is gone")
    assertRefused("14 遠處", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ chr = { py = 106 } }), "too far from the vehicle")
    assertRefused("14 坐在車上", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ chr = { seated = {} } }), "seated in a vehicle")
    assertPassed("14 vehicle 是 nil 交給原函式", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ noVehicle = true, noMask = true }))
    check("14 過程中沒有檢查出錯", not S.printed("could not"), dump())

    -- ── [15] 開門 ──────────────────────────────────────────────────
    section("[15] 開門（ISOpenVehicleDoor）")
    resetEnv(true)
    loadFix()
    assertPassed("15 車外在車旁", "ISOpenVehicleDoor", "complete", makeDoorEnv({}))
    assertPassed("15 在車尾開引擎蓋（不在 Engine 區也放行）", "ISOpenVehicleDoor", "complete",
        makeDoorEnv({ chr = { px = 100, py = 106 } }))
    assertPassed("15 剛好在界內（8.20 ≤ 8.24）", "ISOpenVehicleDoor", "complete", makeDoorEnv({ chr = { py = 108.2 } }))
    assertPassed("15 坐在這台車上（任何門）", "ISOpenVehicleDoor", "complete",
        makeDoorEnv({ seatedSame = true, partId = "DoorRearRight", chr = { py = 140 } }))
    assertRefused("15 遠處", "ISOpenVehicleDoor", "complete", makeDoorEnv({ chr = { py = 109 } }), "too far from the vehicle")
    assertRefused("15 坐在別台車上", "ISOpenVehicleDoor", "complete", makeDoorEnv({ seatedOther = true }), "seated in a vehicle")
    assertRefused("15 零件沒有門", "ISOpenVehicleDoor", "complete", makeDoorEnv({ noDoor = true }), "the part has no door")
    assertRefused("15 零件屬於別台車", "ISOpenVehicleDoor", "complete", makeDoorEnv({ otherVehicle = true }),
        "the part is not on this vehicle")
    check("15 拒絕行寫零件所屬的車", (S.prints[#S.prints] or ""):find("on EngineDoor of CarNormal id=55", 1, true) ~= nil, dump())
    assertPassed("15 part 是 nil 交給原函式", "ISOpenVehicleDoor", "complete", makeDoorEnv({ noPart = true }))
    assertPassed("15 vehicle 是 nil 交給原函式", "ISOpenVehicleDoor", "complete", makeDoorEnv({ noVehicle = true }))
    check("15 過程中沒有檢查出錯", not S.printed("could not"), dump())
    do
        -- 車身 6×8：半對角線剛好 5，門檻是整數
        local BOX = { extX = 6, extZ = 8 }
        local function door(d) return makeDoorEnv({ veh = BOX, chr = { px = 100, py = 100 + d } }) end
        local function limit(label, reach)
            assertPassed("15 " .. label .. "：剛好 " .. reach, "ISOpenVehicleDoor", "complete", door(reach))
            assertRefused("15 " .. label .. "：超過 " .. reach .. " 一點", "ISOpenVehicleDoor", "complete", door(reach + 0.01),
                string.format("too far from the vehicle: %.2f > %.2f)", reach + 0.01, reach))
        end
        -- 載入後才改設定：每次判定都要讀現值
        for _, c in ipairs({ { "1", 11 }, { "4", 16 }, { "2", 11 }, { "3", 11 } }) do
            serverOption.value = c[1]
            limit("設定 " .. c[1], c[2])
        end
        serverOption.value = nil
        limit("沒有這個設定", 11)
        serverOption.err = true
        limit("讀設定時出錯", 11)
        serverOption.err = nil
        local get = getServerOptions
        getServerOptions = nil
        limit("沒有讀設定的函式", 11)
        getServerOptions = get
        serverOption.value = "4"
        limit("讀得到之後", 16)
        check("15 讀設定出錯不算檢查出錯", not S.printed("could not"), dump())

        -- 其他車輛動作的距離不看這個設定
        local function chr(d) return { px = 100, py = 100 + d } end
        assertPassed("15 設定 4：修警示燈剛好 11", "ISRepairLightbar", "complete", makeLightbarEnv({ veh = BOX, chr = chr(11) }))
        assertRefused("15 設定 4：修警示燈超過 11 一點", "ISRepairLightbar", "complete", makeLightbarEnv({ veh = BOX, chr = chr(11.01) }),
            "too far from the vehicle: 11.01 > 11.00)")
        assertPassed("15 設定 4：移除燒毀車剛好 8", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ veh = BOX, chr = chr(8) }))
        assertRefused("15 設定 4：移除燒毀車超過 8 一點", "ISRemoveBurntVehicle", "complete", makeBurntEnv({ veh = BOX, chr = chr(8.01) }),
            "too far from the vehicle: 8.01 > 8.00)")
        assertPassed("15 設定 4：加油機剛好 12", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ veh = BOX, sx = 111.5, sy = 99.5 }))
        assertRefused("15 設定 4：加油機超過 12 一點", "ISRefuelFromGasPump", "complete", makeRefuelEnv({ veh = BOX, sx = 111.51, sy = 99.5 }),
            "the fuel pump is too far from the vehicle: 12.01 > 12.00)")
        -- 零件區 6×8：半對角線 5＋2
        local AREA = { areaW = 6, areaH = 8 }
        assertPassed("15 設定 4：拆零件剛好 7", "ISUninstallVehiclePart", "complete", (makeUninstallEnv({ veh = AREA, chr = chr(7) })))
        assertRefused("15 設定 4：拆零件超過 7 一點", "ISUninstallVehiclePart", "complete", (makeUninstallEnv({ veh = AREA, chr = chr(7.01) })),
            "too far from the part: 7.01 > 7.00)")
    end

    -- ── [16] 修警示燈 ──────────────────────────────────────────────
    section("[16] 修警示燈（ISRepairLightbar）")
    resetEnv(true)
    loadFix()
    assertPassed("16 條件都符合、車旁", "ISRepairLightbar", "complete", makeLightbarEnv({}))
    assertPassed("16 螺絲起子在袋子裡", "ISRepairLightbar", "complete", makeLightbarEnv({ screwdriverWhere = "bag" }))
    assertPassed("16 剛好在界內（8.20 ≤ 8.24）", "ISRepairLightbar", "complete", makeLightbarEnv({ chr = { py = 108.2 } }))
    assertPassed("16 機械剛好等於維修等級", "ISRepairLightbar", "complete", makeLightbarEnv({ mech = 3 }))
    assertRefused("16 車況已滿", "ISRepairLightbar", "complete", makeLightbarEnv({ condition = 100 }),
        "lightbar already at full condition")
    assertRefused("16 物品沒有警示燈標籤", "ISRepairLightbar", "complete",
        makeLightbarEnv({ itemType = "Base.Pencil", itemTags = {} }), "no lightbar item in the main inventory")
    assertRefused("16 物品在袋子裡", "ISRepairLightbar", "complete", makeLightbarEnv({ itemWhere = "bag" }),
        "no lightbar item in the main inventory")
    assertRefused("16 物品在地上", "ISRepairLightbar", "complete", makeLightbarEnv({ itemWhere = "floor" }),
        "no lightbar item in the main inventory")
    assertRefused("16 物品不是 InventoryItem", "ISRepairLightbar", "complete",
        makeLightbarEnv({ itemIs = {} }), "no lightbar item in the main inventory")
    assertRefused("16 機械不足", "ISRepairLightbar", "complete", makeLightbarEnv({ mech = 2 }), "mechanics skill too low")
    assertRefused("16 機械作弊也照查", "ISRepairLightbar", "complete",
        makeLightbarEnv({ mech = 0, chr = { mechanicsCheat = true, perks = { Mechanics = 0 } } }), "mechanics skill too low")
    assertRefused("16 沒螺絲起子", "ISRepairLightbar", "complete", makeLightbarEnv({ noScrewdriver = true }), "no screwdriver")
    assertRefused("16 螺絲起子壞了", "ISRepairLightbar", "complete", makeLightbarEnv({ screwdriverBroken = true }), "no screwdriver")
    assertRefused("16 遠處", "ISRepairLightbar", "complete", makeLightbarEnv({ chr = { py = 109 } }), "too far from the vehicle")
    assertRefused("16 坐在車上", "ISRepairLightbar", "complete", makeLightbarEnv({ chr = { seated = {}, perks = { Mechanics = 3 } } }),
        "seated in a vehicle")
    assertPassed("16 不是 lightbar 零件交給原函式", "ISRepairLightbar", "complete",
        makeLightbarEnv({ partId = "Engine", noScrewdriver = true, chr = { py = 140 } }))
    assertPassed("16 item 是 nil 交給原函式", "ISRepairLightbar", "complete", makeLightbarEnv({ noItem = true, chr = { py = 140 } }))
    assertPassed("16 part 是 nil 交給原函式", "ISRepairLightbar", "complete", makeLightbarEnv({ noPart = true, chr = { py = 140 } }))
    assertPassed("16 vehicle 是 nil 交給原函式", "ISRepairLightbar", "complete", makeLightbarEnv({ noVehicle = true, chr = { py = 140 } }))
    do
        local a = makeLightbarEnv({ chr = { py = 140 } })
        a.part = { getId = function() return "lightbar" end } -- 有 getId 但不是 VehiclePart 的物件
        local c0 = origCalls.ISRepairLightbar.complete
        local ok = callMethod("ISRepairLightbar", "complete", a)
        check("16 part 不是 VehiclePart 交給原函式", ok and origCalls.ISRepairLightbar.complete == c0 + 1, dump())
    end
    check("16 過程中沒有檢查出錯", not S.printed("could not"), dump())

    -- ── [17] 拆裝被拒時寫出是哪一項 ────────────────────────────────
    section("[17] 拆裝被拒時寫出是零件表的哪一項")
    resetEnv(true)
    loadFix()
    local DEFAULT, BATTERY = "Vehicles.UninstallTest.Default", "Vehicles.UninstallTest.Battery"
    local function causeIs(label, clsName, a, want)
        local c0, n0 = origCalls[clsName].complete, refusals()
        local ok, ret = callMethod(clsName, "complete", a)
        local got = (S.prints[#S.prints] or ""):match(" %(part requirements not met: (.-)%) on ")
        check("17 " .. label .. "：拒絕、寫「" .. want .. "」",
            ok and ret == false and origCalls[clsName].complete == c0 and refusals() == n0 + 1 and got == want, dump())
        check("17 " .. label .. "：全域狀態還原", ISVehicleMechanics == nil and VehicleUtils.getItems == origGetItems)
    end
    local function box(n)
        return { isEmpty = function() return n == 0 end }
    end
    -- tbl＝零件表另外要的條件；o＝其他佈置
    local function cause(label, want, tbl, o)
        o = o or {}
        o.chr = o.chr or {}
        o.chr.onlineID = refusals() + 100 -- 每案一個連線，不碰額度
        tbl.test = tbl.test or DEFAULT
        o.rawTable = tbl
        causeIs(label, "ISUninstallVehiclePart", makeUninstallEnv(o), want)
    end
    local installed = { getInventoryItem = function() return {} end }
    local removed = { getInventoryItem = function() return nil end }

    cause("缺指定型別", "missing item Base.Jack", { items = { { type = "Base.LugWrench" }, { type = "Base.Jack" } } })
    cause("缺標籤", "missing item base:screwdriver", { items = { { tags = "base:screwdriver" } } })
    cause("型別或標籤都可以時一起寫", "missing item Base.Wrench or base:wrench;base:big", { items = { { type = "Base.Wrench", tags = "base:wrench;base:big" } } })
    cause("不會的配方只寫不會的那個", "unknown recipe Advanced Mechanics",
        { recipes = "Basic Mechanics;Advanced Mechanics" }, { chr = { recipes = { ["Basic Mechanics"] = true } } })
    cause("職業", "needs profession mechanics;engineer", { professions = "mechanics;engineer" }, { chr = { profession = "chef" } })
    cause("特質", "missing trait Handy", { traits = "Handy;Lucky" }, { chr = { traits = { Lucky = true } } })
    cause("零件已拆", "already uninstalled", {}, { noInstalled = true })
    cause("要先拆的零件還在", "part still installed TireFrontLeft", { requireUninstalled = "TireFrontLeft" },
        { partId = "BrakeFrontLeft", veh = { parts = { TireFrontLeft = installed } } })
    cause("座位有東西（輕）", "not empty", { requireEmpty = true }, { seatNumber = 2, itemContainer = box(1) })
    cause("座位有東西（重），沒有人", "not empty", { requireEmpty = true },
        { seatNumber = 2, itemContainer = box(1), veh = { heavySeats = { [2] = true } } })
    cause("座位有人、沒東西", "seat occupied", { requireEmpty = true },
        { seatNumber = 2, itemContainer = box(0), veh = { occupants = { [2] = {} } } })
    cause("油箱有油", "not empty", { requireEmpty = true }, { contentAmount = 0.5 })
    cause("引擎沒停（啟動中）", "engine not stopped", { test = BATTERY }, { veh = { engineStarted = true } })
    cause("引擎沒停（運轉中）", "engine not stopped", { test = BATTERY }, { veh = { engineRunning = true } })
    cause("缺鑰匙", "missing vehicle key", {}, { requireKey = true })
    cause("兩項同時不符", "missing item base:screwdriver, not empty", { requireEmpty = true, items = { { tags = "base:screwdriver" } } },
        { seatNumber = 2, itemContainer = box(3) })
    cause("沒寫 requireEmpty 時不提座位", "missing item Base.Jack", { items = { { type = "Base.Jack" } } },
        { seatNumber = 2, itemContainer = box(1), contentAmount = 1, veh = { occupants = { [2] = {} } } })
    cause("一般零件不提引擎", "missing item Base.Jack", { items = { { type = "Base.Jack" } } }, { veh = { engineRunning = true } })
    cause("少於捨入門檻的量不算有東西", "missing item Base.Jack", { requireEmpty = true, items = { { type = "Base.Jack" } } },
        { contentAmount = 0.0004 })
    cause("長名稱截到 64 字", "unknown recipe " .. ("x"):rep(64), { recipes = ("x"):rep(80) })
    cause("有標籤工具時只寫缺的那樣", "missing item Base.Jack", { items = { { tags = "base:lugwrench" }, { type = "Base.Jack" } } },
        { wrenchTags = { "base:lugwrench" } })
    ModTest = { Run = function() return false end }
    cause("MOD 自訂的 test", "cause unknown", { test = "ModTest.Run", items = { { type = "Base.Jack" } } })
    -- 來自原版檔案、但不是拆裝用的那三支
    local filename0 = getFilenameOfClosure
    getFilenameOfClosure = function(fn) return fn == ModTest.Run and filename0(Vehicles.InstallTest.Default) or filename0(fn) end
    cause("零件表指到同檔的其他函式", "cause unknown", { test = "ModTest.Run", items = { { type = "Base.Jack" } } }, { veh = { engineRunning = true } })
    cause("拆零件用裝零件的 test", "cause unknown", { test = "Vehicles.InstallTest.Default", items = { { type = "Base.Jack" } } }, { veh = { engineRunning = true } })
    getFilenameOfClosure = function(fn)
        return fn == Vehicles.UninstallTest.Default and "C:\\PZ\\media\\lua\\server\\Farming\\SFarmingSystem.lua" or filename0(fn)
    end
    cause("同名 test 來自原版的另一個檔", "cause unknown", { items = { { type = "Base.Jack" } } })
    getFilenameOfClosure = filename0
    do
        local a = makeUninstallEnv({ noWrench = true, chr = { onlineID = 900 } })
        callMethod("ISUninstallVehiclePart", "complete", a)
        check("17 整行格式", S.printed("[MinidoracatFixes] MDFX_VehicleActionGuard refused uninstalling a part (part requirements not met: "
            .. "missing item Base.LugWrench) on TireFrontLeft of CarNormal id=7 at 100,100,0 by player="), dump())
    end

    -- 裝零件：看 requireInstalled，不看 requireEmpty、requireUninstalled
    local function installCause(label, want, tbl, o)
        o = o or {}
        o.chr = { onlineID = refusals() + 100 }
        tbl.test = "Vehicles.InstallTest.Default"
        o.rawTable = tbl
        causeIs(label, "ISInstallVehiclePart", makeInstallEnv(o), want)
    end
    installCause("裝零件缺工具", "missing item Base.Jack", { items = { { type = "Base.Jack" } }, requireUninstalled = "TireFrontLeft" },
        { veh = { parts = { TireFrontLeft = installed } } })
    installCause("裝零件要先裝的還沒裝", "part not installed Brake, part not installed Hub", { requireInstalled = "Axle;Brake;Hub" },
        { veh = { parts = { Axle = installed, Brake = removed } } })
    causeIs("裝零件用拆電池的 test", "ISInstallVehiclePart", makeInstallEnv({ chr = { onlineID = refusals() + 100 },
        rawTable = { test = BATTERY, items = { { type = "Base.Jack" } } }, veh = { engineRunning = true } }), "cause unknown")

    -- 同名的 test 被 MOD 換掉：不拿原版條件猜
    local vanillaDefault = Vehicles.UninstallTest.Default
    Vehicles.UninstallTest.Default = function() return false end
    cause("同名 test 被換掉、原版條件也不符", "cause unknown", { items = { { type = "Base.Jack" } } })
    cause("電池的 test 轉呼叫的那支被換掉", "cause unknown", { test = BATTERY }, { veh = { engineRunning = true } })
    Vehicles.UninstallTest.Default = vanillaDefault
    -- 名稱指到同檔的另一支：照實際那支的條件寫
    local vanillaBattery = Vehicles.UninstallTest.Battery
    Vehicles.UninstallTest.Battery = vanillaDefault
    cause("電池的 test 換成一般那支時不提引擎", "missing item Base.Jack", { test = BATTERY, items = { { type = "Base.Jack" } } },
        { veh = { engineRunning = true } })
    Vehicles.UninstallTest.Battery = function() return false end
    cause("電池的 test 被換掉", "cause unknown", { test = BATTERY, items = { { type = "Base.Jack" } } })
    Vehicles.UninstallTest.Battery = vanillaBattery
    -- test 用到的函式被 MOD 換掉：不為了寫紀錄多呼叫它
    for _, name in ipairs({ "testProfession", "testRecipes", "testTraits", "testItems" }) do
        local original, calls = VehicleUtils[name], 0
        VehicleUtils[name] = function() calls = calls + 1 return false end
        cause(name .. " 被換掉", "cause unknown", { items = { { type = "Base.Jack" } } })
        check("17 " .. name .. " 被換掉時只有原本那次檢查叫到它", calls == 1, calls)
        VehicleUtils[name] = original
    end
    -- 鑰匙規則被 MOD 包住（例：Tesla 的車卡）：其他原因照寫，鑰匙照包過的答案
    local vanillaKey, card = VehicleUtils.RequiredKeyNotFound, true
    VehicleUtils.RequiredKeyNotFound = function(part, chr) return vanillaKey(part, chr) and not card end
    cause("鑰匙規則被包住、有車卡", "missing item Base.Jack", { items = { { type = "Base.Jack" } } }, { requireKey = true })
    card = false
    cause("鑰匙規則被包住、沒車卡", "missing item Base.Jack, missing vehicle key", { items = { { type = "Base.Jack" } } }, { requireKey = true })
    VehicleUtils.RequiredKeyNotFound = vanillaKey
    cause("工具那一格沒寫型別也沒寫標籤", "missing item ?", { items = { { count = 1 } } })
    local filename = getFilenameOfClosure
    getFilenameOfClosure = nil
    cause("引擎沒有函式出處", "cause unknown", { items = { { type = "Base.Jack" } } })
    getFilenameOfClosure = filename

    -- 找原因時出錯：照樣拒絕；同車同零件的下一次照常判
    cause("找原因時出錯", "cause unknown", { requireEmpty = true, items = { { type = "Base.Jack" } } },
        { seatNumber = 2, veh = { seatError = true } })
    cause("出錯之後同車同零件", "missing item Base.Jack", { items = { { type = "Base.Jack" } } })
    check("17 找原因出錯不當成 test 出錯", not S.printed("could not"), dump())

    -- 只在要印的時候才找：第 21 次起不找；放行與距離不符也不找
    resetEnv(true)
    loadFix()
    local asked, name0 = 0, getFilenameOfClosure
    getFilenameOfClosure = function(fn) asked = asked + 1 return name0(fn) end
    callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({}))
    callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({ chr = { py = 140, onlineID = 8 } }))
    check("17 放行與距離不符時不找原因", asked == 0 and refusals() == 1, asked)
    for _ = 1, 20 do callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({ noWrench = true })) end
    local at20 = asked
    local ok21, ret21 = callMethod("ISUninstallVehiclePart", "complete", makeUninstallEnv({ noWrench = true }))
    check("17 超過 20 行之後照樣拒絕、不再找原因", at20 > 0 and asked == at20 and ok21 and ret21 == false, asked)

    return checks, failures
end

-- ── Mutants ────────────────────────────────────────────────────────
local OUTSIDE_CHECK = 'local function outside(chr, vehicle, areaId)\n'
    .. '    if chr:getVehicle() ~= nil then return "seated in a vehicle" end\n'
local ITEMS_CALL = '    local items = chr:getInventory():getAllEvalRecurse(function(item) return item:getCondition() > 0 end)\n'
local UNINSTALL_CHECK = '        class = "ISUninstallVehiclePart", what = "uninstalling a part", hooks = "complete", tbl = "uninstall",\n'
    .. '        skip = function(a) return a.part == nil or a.vehicle == nil end,\n'
    .. '        check = function(a)\n'
    .. '            local part, chr, v = a.part, a.character, a.vehicle\n'
    .. '            if chr:isMechanicsCheat() then return nil end\n'
    .. '            local tbl = part:getTable("uninstall")\n'
    .. '            local why = partTest(tbl, "the part cannot be uninstalled", v, part, chr)\n'
    .. '            if why then return why end\n'
    .. '            return outside(chr, v, tbl.area or part:getArea())\n'
    .. '        end,'
local TAKE_GAS_RULE = '        class = "ISTakeGasolineFromVehicle", what = "siphoning fuel", hooks = "start",\n'
    .. '        skip = function(a) return a.item == nil or a.part == nil or a.vehicle == nil end,\n'
    .. '        check = function(a)\n'
    .. '            local part, chr = a.part, a.character\n'
    .. '            if not fuelTank(part) then return "not a fuel tank" end\n'
    .. '            local fc = carriedFluid(a.item, chr)\n'
    .. '            if not fc or not (fc:isEmpty() or fc:contains(Fluid.Petrol)) then return "no usable fuel container" end\n'
    .. '            if chr:getInventory():getFirstTagRecurse(ItemTag.SIPHON_GAS) == nil then return "no siphon hose" end\n'
    .. '            return outside(chr, a.vehicle, part:getArea())\n'
    .. '        end,'

local MUTANTS = {
    { name = "不載入修正", whole = "fix" },
    { name = "MDFX_Guard 拆掉 isServer() 閘門", file = "guard",
        from = 'if type(isServer) == "function" and isServer() then', to = "if true then" },
    { name = "MDFX_Guard 拆掉冪等 marker", file = "guard", from = "if cls[marker] == cls[anchor] then", to = "if false then" },
    { name = "MDFX_Guard 拆掉診斷節流", file = "guard", from = "if warned[key] then", to = "if false then" },
    { name = "MDFX_Guard 只換掉非錨的那支時不重包", file = "guard",
        from = '                if w ~= nil then stale = true end\n', to = "" },
    { name = "MDFX_Guard 重包時沒換掉的那支包住舊 wrapper", file = "guard",
        from = '                originals[name] = mine.originals[name]\n', to = '                originals[name] = fn\n' },

    -- outside
    { name = "outside 不看坐車", file = "fix",
        from = OUTSIDE_CHECK, to = 'local function outside(chr, vehicle, areaId)\n' },
    { name = "outside 不看距離", file = "fix",
        from = '    if dist > reach then return "too far from the part", dist, reach end',
        to = '    if false then return "too far from the part", dist, reach end' },
    { name = "outside 區域診斷分支回傳值改變", file = "fix",
        from = ' .. MDFX_Guard.clip(name) .. ".")\n        return nil',
        to = ' .. MDFX_Guard.clip(name) .. ".")\n        return "too far from the part"' },
    { name = "outside 區域診斷不印", file = "fix",
        from = '        warnOnce("area:" .. name .. ":" .. tostring(areaId),',
        to = '        ;(function() end)("area:" .. name .. ":" .. tostring(areaId),' },
    { name = "outside 印一次的 key 不含區域名", file = "fix",
        from = 'warnOnce("area:" .. name .. ":" .. tostring(areaId),',
        to = 'warnOnce("area:" .. name,' },

    -- itemsOn
    { name = "itemsOn 不遞迴（只看主背包）", file = "fix",
        from = ITEMS_CALL,
        to = '    local items = chr:getInventory():getItems()\n' },
    { name = "itemsOn 耐久 0 也收", file = "fix",
        from = 'return item:getCondition() > 0', to = 'return item:getCondition() >= 0' },
    { name = "itemsOn 不收 Moveable 腳本型別", file = "fix",
        from = '        if instanceof(item, "Moveable") and item:getWorldSprite() then',
        to = '        if false and instanceof(item, "Moveable") and item:getWorldSprite() then' },
    { name = "itemsOn 不略過沒有腳本物品的東西", file = "fix",
        from = '        if script ~= nil then\n', to = '        if true then\n' },

    -- partTest
    { name = "partTest 呼叫前的全域準備（一）拿掉", file = "fix",
        from = '    if mechanics == nil then ISVehicleMechanics = { cheat = false } end\n', to = "" },
    { name = "partTest 全域還原（一）拿掉", file = "fix",
        from = '    ISVehicleMechanics, VehicleUtils.getItems = mechanics, getItems\n',
        to = '    VehicleUtils.getItems = getItems\n' },
    { name = "partTest 呼叫前的全域準備（二）拿掉", file = "fix",
        from = '    VehicleUtils.getItems = function() return itemsOn(chr) end\n', to = "" },
    { name = "partTest 全域還原（二）拿掉", file = "fix",
        from = '    ISVehicleMechanics, VehicleUtils.getItems = mechanics, getItems\n',
        to = '    ISVehicleMechanics = mechanics\n' },
    { name = "partTest 異常診斷去重拿掉", file = "fix",
        from = '        brokenTests[key] = true\n', to = "" },
    { name = "partTest 診斷去重的 key 只用名稱", file = "fix",
        from = 'local key = name .. "|" .. tostring(vehicle:getScript():getFullName()) .. "|" .. tostring(part:getId())',
        to = 'local key = name' },
    { name = "partTest 診斷去重的 key 用車種短名", file = "fix",
        from = 'tostring(vehicle:getScript():getFullName()) .. "|" .. tostring(part:getId())',
        to = 'tostring(vehicle:getScript():getName()) .. "|" .. tostring(part:getId())' },
    { name = "partTest 出錯不印", file = "fix",
        from = '        warnOnce("test:" .. name, "could not run the part test "',
        to = '        ;(function() end)("test:" .. name, "could not run the part test "' },
    { name = "partTest result ~= true 改成 result == false", file = "fix",
        from = '    if result ~= true then return NOT_MET end',
        to = '    if result == false then return NOT_MET end' },
    { name = "partTest 表裡沒 test 時放行", file = "fix",
        from = '    if type(name) ~= "string" then return missing end',
        to = '    if type(name) ~= "string" then return nil end' },
    -- 拒絕原因（unmet、causes）
    { name = "原因：不找", file = "fix", from = '    if why == NOT_MET then detail', to = '    if false then detail' },
    { name = "原因：出錯時外洩", file = "fix",
        from = '    return ok and #list > 0 and table.concat', to = '    return #list > 0 and table.concat' },
    { name = "原因：找不到時寫空的", file = "fix", from = 'return ok and #list > 0 and', to = 'return ok and' },
    { name = "原因：不看 test 的出處", file = "fix",
        from = 'return string.find(path, "/mods/", 1, true) == nil and string.sub(path, -21) == "vehicles/vehicles.lua"', to = 'return true' },
    { name = "原因：不看是不是車輛那個檔", file = "fix", from = ' and string.sub(path, -21) == "vehicles/vehicles.lua"', to = '' },
    { name = "原因：不看 /mods/", file = "fix", from = 'return string.find(path, "/mods/", 1, true) == nil and ', to = 'return ' },
    { name = "原因：電池不看轉呼叫的那支", file = "fix", from = ' or not vanillaTest(default) then', to = ' then' },
    { name = "原因：不看零件表那支", file = "fix", from = 'if not vanillaTest(tbl.test) or ', to = 'if ' },
    { name = "原因：要先裝的不逐項", file = "fix", from = '        each(tbl.requireInstalled, ', to = '        ;(function() end)(tbl.requireInstalled, ' },
    { name = "原因：裝零件也看要先拆的", file = "fix", from = '    if kind == "install" then\n        each(', to = '    if false then\n        each(' },
    { name = "原因：不寫已拆", file = "fix", from = 'if part:getInventoryItem() == nil then add(', to = 'if false then add(' },
    { name = "原因：不寫要先拆的", file = "fix", from = 'if tbl.requireUninstalled and installed(', to = 'if false and installed(' },
    { name = "原因：不寫職業", file = "fix", from = 'if not VehicleUtils.testProfession(chr, tbl.professions) then', to = 'if false then' },
    { name = "原因：不寫配方", file = "fix", from = 'each(tbl.recipes, VehicleUtils.testRecipes', to = 'each(nil, VehicleUtils.testRecipes' },
    { name = "原因：不寫特質", file = "fix", from = 'each(tbl.traits, VehicleUtils.testTraits', to = 'each(nil, VehicleUtils.testTraits' },
    { name = "原因：會的配方也寫", file = "fix", from = 'if not test(chr, name) then add(text, name) end', to = 'add(text, name)' },
    { name = "原因：有的工具也寫", file = "fix", from = 'if not VehicleUtils.testItems(chr, { item }, types, tags) then', to = 'if true then' },
    { name = "原因：工具不看標籤", file = "fix", from = 'testItems(chr, { item }, types, tags)', to = 'testItems(chr, { item }, types, {})' },
    { name = "原因：沒寫 requireEmpty 也查", file = "fix", from = 'if kind == "uninstall" and tbl.requireEmpty then', to = 'if kind == "uninstall" then' },
    { name = "原因：不捨入", file = "fix", from = 'round(part:getContainerContentAmount(), 3) > 0', to = 'part:getContainerContentAmount() > 0' },
    { name = "原因：不看容器量", file = "fix", from = 'round(part:getContainerContentAmount(), 3) > 0 or ', to = '' },
    { name = "原因：不看座位上的東西", file = "fix", from = ' or (container and not container:isEmpty()) then', to = ' then' },
    { name = "原因：座位有重物也說有人", file = "fix", from = 'vehicle:getCharacter(seat) ~= nil then', to = 'vehicle:isSeatOccupied(seat) then' },
    { name = "原因：不寫有人坐", file = "fix", from = 'if seat ~= -1 and vehicle', to = 'if false and vehicle' },
    { name = "原因：不寫鑰匙", file = "fix", from = 'if VehicleUtils.RequiredKeyNotFound(part, chr) then', to = 'if false then' },
    { name = "原因：引擎不分零件", file = "fix", from = 'if battery and (', to = 'if (' },
    { name = "原因：引擎只看名稱", file = "fix", from = 'local battery = kind == "uninstall" and test == Vehicles.UninstallTest.Battery and test ~= resolve(default)',
        to = 'local battery = tbl.test == "Vehicles.UninstallTest.Battery"' },
    { name = "原因：裝零件也收拆電池的 test", file = "fix", from = 'local battery = kind == "uninstall" and ', to = 'local battery = ' },
    { name = "原因：同檔的其他函式也套條件", file = "fix", from = 'if not battery and test ~= resolve(default) then return list end', to = '' },
    { name = "原因：不看用到的函式的出處", file = "fix", from = 'if not vanillaTest(name) then return list end', to = '' },
    { name = "原因：鑰匙規則被包住就不找", file = "fix", from = '"VehicleUtils.testItems" }',
        to = '"VehicleUtils.testItems", "VehicleUtils.RequiredKeyNotFound" }' },
    { name = "原因：空的工具名稱照印", file = "fix", from = 'name ~= "" and name or "?"', to = 'name' },
    { name = "原因：引擎只看運轉", file = "fix", from = '(vehicle:isEngineStarted() or vehicle:isEngineRunning())', to = 'vehicle:isEngineRunning()' },
    { name = "原因：引擎只看啟動", file = "fix", from = '(vehicle:isEngineStarted() or vehicle:isEngineRunning())', to = 'vehicle:isEngineStarted()' },
    { name = "原因：不截長名稱", file = "fix", from = 'MDFX_Guard.clipTo(value, 64) or ""', to = 'tostring(value) or ""' },

    -- 拆零件
    { name = "拆零件不看作弊", file = "fix",
        from = UNINSTALL_CHECK,
        to = UNINSTALL_CHECK:gsub('            if chr:isMechanicsCheat%(%) then return nil end\n', "") },
    { name = "拆零件用零件區域不看表的 area", file = "fix",
        from = '            local why = partTest(tbl, "the part cannot be uninstalled", v, part, chr)\n'
            .. '            if why then return why end\n'
            .. '            return outside(chr, v, tbl.area or part:getArea())',
        to = '            local why = partTest(tbl, "the part cannot be uninstalled", v, part, chr)\n'
            .. '            if why then return why end\n'
            .. '            return outside(chr, v, part:getArea())' },

    -- 裝零件
    { name = "裝零件不看槽位已有零件", file = "fix",
        from = '            if part:getInventoryItem() ~= nil then return "slot already has a part" end\n', to = "" },
    { name = "裝零件用 getOutermostContainer 代替 getContainer", file = "fix",
        from = 'or item:getContainer() ~= chr:getInventory() then',
        to = 'or item:getOutermostContainer() ~= chr:getInventory() then' },
    { name = "裝零件不驗物品型別", file = "fix",
        from = 'if not instanceof(item, "InventoryItem") or item:getContainer() ~= chr:getInventory() then',
        to = 'if item:getContainer() ~= chr:getInventory() then' },
    { name = "裝零件 fits 不收 Moveable 腳本型別", file = "fix",
        from = '    return script ~= nil and script ~= false and types:contains(script:getFullName())',
        to = '    return false' },
    { name = "裝零件 fits 不看 worldSprite", file = "fix",
        from = 'instanceof(item, "Moveable") and item:getWorldSprite() ~= nil and item:getScriptItem()',
        to = 'instanceof(item, "Moveable") and item:getScriptItem()' },
    { name = "裝零件 fits 不防沒有腳本物品", file = "fix",
        from = 'return script ~= nil and script ~= false and', to = 'return script ~= false and' },
    { name = "裝零件不看作弊", file = "fix",
        from = '            if chr:isMechanicsCheat() then return nil end\n            if part:getInventoryItem()',
        to = '            if part:getInventoryItem()' },
    { name = "裝零件用零件區域不看表的 area", file = "fix",
        from = '            local why = partTest(tbl, "the part cannot be installed", v, part, chr)\n'
            .. '            if why then return why end\n'
            .. '            return outside(chr, v, tbl.area or part:getArea())',
        to = '            local why = partTest(tbl, "the part cannot be installed", v, part, chr)\n'
            .. '            if why then return why end\n'
            .. '            return outside(chr, v, part:getArea())' },

    -- 油料
    { name = "fuelTank 不看內容型別", file = "fix",
        from = 'string.find(kind, "Gasoline", 1, true) == 1', to = 'true' },
    { name = "fuelTank 只收 Gasoline 本身", file = "fix",
        from = 'string.find(kind, "Gasoline", 1, true) == 1', to = 'kind == "Gasoline"' },
    { name = "carriedFluid 不看最外層容器", file = "fix",
        from = 'if not instanceof(item, "InventoryItem") or item:getOutermostContainer() ~= chr:getInventory() then return nil end',
        to = 'if not instanceof(item, "InventoryItem") then return nil end' },
    { name = "抽油拿掉 fc:isEmpty() or", file = "fix",
        from = 'if not fc or not (fc:isEmpty() or fc:contains(Fluid.Petrol)) then return "no usable fuel container" end',
        to = 'if not fc or not (fc:contains(Fluid.Petrol)) then return "no usable fuel container" end' },
    { name = "抽油拿掉 or fc:contains(Fluid.Petrol)", file = "fix",
        from = 'if not fc or not (fc:isEmpty() or fc:contains(Fluid.Petrol)) then return "no usable fuel container" end',
        to = 'if not fc or not (fc:isEmpty()) then return "no usable fuel container" end' },
    { name = "抽油接受裝水的油桶", file = "fix",
        from = 'if not fc or not (fc:isEmpty() or fc:contains(Fluid.Petrol)) then return "no usable fuel container" end',
        to = 'if not fc then return "no usable fuel container" end' },
    { name = "抽油不看虹吸管", file = "fix",
        from = '            if chr:getInventory():getFirstTagRecurse(ItemTag.SIPHON_GAS) == nil then return "no siphon hose" end\n', to = "" },
    { name = "加油接受空油桶", file = "fix",
        from = 'if not fc or not fc:contains(Fluid.Petrol) then return "no fuel container with gasoline" end',
        to = 'if not fc or not (fc:isEmpty() or fc:contains(Fluid.Petrol)) then return "no fuel container with gasoline" end' },
    { name = "油料拒絕時仍呼叫原 serverStart", file = "fix",
        from = '                    if rule.skip(self) or not refused(self, rule) then return originals.serverStart(self) end\n'
            .. '                    if self.netAction then self.netAction:forceComplete() end',
        to = '                    if not rule.skip(self) then refused(self, rule) end\n'
            .. '                    return originals.serverStart(self)' },
    { name = "油料拒絕時不 forceComplete", file = "fix",
        from = '                    if self.netAction then self.netAction:forceComplete() end\n', to = "" },
    { name = "油料 complete 不看 mdfxRefused", file = "fix",
        from = '                    if self.mdfxRefused then return false end\n', to = "" },
    { name = "油料拿掉 if self.netAction then", file = "fix",
        from = '                    if self.netAction then self.netAction:forceComplete() end',
        to = '                    self.netAction:forceComplete()' },

    -- 打氣
    { name = "胎壓容器不看 Air", file = "fix",
        from = ' and part:getContainerContentType() == "Air"', to = "" },
    { name = "胎壓容器不看有沒有裝輪胎", file = "fix",
        from = ' and part:getInventoryItem() ~= nil', to = "" },
    { name = "胎壓容器不看是不是容器", file = "fix",
        from = 'return part:isContainer() and part:getContainerContentType() == "Air"',
        to = 'return part:getContainerContentType() == "Air"' },
    { name = "打氣不看胎壓容器", file = "fix",
        from = 'if not inflatable(part) then', to = 'if false then' },
    { name = "打氣不看打氣筒", file = "fix",
        from = '            if not chr:getInventory():contains("TirePump", true) then return "no tire pump" end\n', to = "" },
    { name = "打氣上限少 5", file = "fix",
        from = 'part:getContainerCapacity() + 5', to = 'part:getContainerCapacity()' },
    { name = "打氣拿掉下限", file = "fix",
        from = 'psi >= 0 and psi <= part:getContainerCapacity() + 5',
        to = 'psi <= part:getContainerCapacity() + 5' },
    { name = "打氣改成 psi < 0 or psi > cap + 5", file = "fix",
        from = 'not (psi >= 0 and psi <= part:getContainerCapacity() + 5)',
        to = '(psi < 0 or psi > part:getContainerCapacity() + 5)' },
    { name = "打氣 serverStop 拒絕時仍呼叫原函式", file = "fix",
        from = '            if rule.hooks == "stop" then\n'
            .. '                w.serverStop = function(self)\n'
            .. '                    if rule.skip(self) or not refused(self, rule) then return originals.serverStop(self) end\n'
            .. '                    if rule.resync then resync(self, rule, "serverStop") end\n'
            .. '                end\n'
            .. '            end',
        to = '            if rule.hooks == "stop" then\n'
            .. '                w.serverStop = function(self)\n'
            .. '                    if not rule.skip(self) then refused(self, rule) end\n'
            .. '                    return originals.serverStop(self)\n'
            .. '                end\n'
            .. '            end' },
    { name = "complete 拒絕時不送回客戶端", file = "fix",
        from = '                if rule.resync then resync(self, rule, "complete") end\n                return false',
        to = '                return false' },
    { name = "serverStop 拒絕時不送回客戶端", file = "fix",
        from = '                    if rule.resync then resync(self, rule, "serverStop") end\n                end',
        to = '                end' },
    { name = "送回客戶端不包 pcall", file = "fix",
        from = '    if not pcall(rule.resync, self, hook) then\n'
            .. '        warnOnce("resync:" .. rule.class, "could not send the server state back after refusing " .. rule.what .. ".")\n'
            .. '    end',
        to = '    rule.resync(self, hook)' },
    { name = "打氣不送回胎壓", file = "fix",
        from = 'what = "inflating a tire", hooks = "stop",\n        resync = sendPart,\n',
        to = 'what = "inflating a tire", hooks = "stop",\n' },

    -- 開關車窗
    { name = "開關車窗不看坐車", file = "fix",
        from = '            if a.character:getVehicle() ~= a.vehicle then return "not seated in this vehicle" end\n', to = "" },
    { name = "開關車窗只看有沒有坐車", file = "fix",
        from = 'if a.character:getVehicle() ~= a.vehicle then',
        to = 'if a.character:getVehicle() == nil then' },
    { name = "開關車窗不看 openable", file = "fix",
        from = 'not w:isOpenable() or ', to = "" },
    { name = "開關車窗不看 destroyed", file = "fix",
        from = 'w:isDestroyed() or ', to = "" },
    { name = "開關車窗不看已安裝", file = "fix",
        from = ' or (part:getItemType() ~= nil and part:getInventoryItem() == nil)', to = "" },

    -- 破窗與 ISSmashWindow
    { name = "打破車窗不看 hittable", file = "fix",
        from = '            if not w:isHittable() then return "the window cannot be smashed" end\n', to = "" },
    { name = "破窗坐在這台車上也要查距離", file = "fix",
        from = '    if chr:getVehicle() == v then return nil end\n', to = "" },
    { name = "ISSmashWindow 建築窗戶也查", file = "fix",
        from = 'not instanceof(a.window, "VehicleWindow") or ', to = "" },
    { name = "ISSmashWindow 已破車窗也查", file = "fix",
        from = ' or a.window:isDestroyed()', to = "" },
    { name = "ISSmashWindow 零件改用 a.vehiclePart", file = "fix",
        from = '        part = function(a) return a.window:getPart() end,\n'
            .. '        check = function(a) return smashPlace(a.character, a.window:getPart()) end,',
        to = '        part = function(a) return a.vehiclePart end,\n'
            .. '        check = function(a) return smashPlace(a.character, a.vehiclePart) end,' },

    -- refused
    { name = "refused 不快取", file = "fix",
        from = '    if a.mdfxRefused ~= nil then return a.mdfxRefused end\n', to = "" },
    { name = "refused 檢查出錯時拒絕", file = "fix",
        from = '        warnOnce("check:" .. rule.class, "could not check " .. rule.what .. ": " .. tostring(why) .. ".")\n        why = nil',
        to = '        warnOnce("check:" .. rule.class, "could not check " .. rule.what .. ": " .. tostring(why) .. ".")' },
    { name = "refused 檢查出錯不印", file = "fix",
        from = '        warnOnce("check:" .. rule.class, ', to = '        ;(function() end)("check:" .. rule.class, ' },
    { name = "refused 出錯的 key 不分 class", file = "fix",
        from = 'warnOnce("check:" .. rule.class, ', to = 'warnOnce("check", ' },
    { name = "refused 記 log 不包 pcall", file = "fix",
        from = '    if why ~= nil and not pcall(logRefusal, a, rule, why, dist, reach) then\n'
            .. '        warnOnce("log", "could not log a refused vehicle action.")\n'
            .. '    end',
        to = '    if why ~= nil then logRefusal(a, rule, why, dist, reach) end' },
    { name = "refused 記 log 出錯不印", file = "fix",
        from = '        warnOnce("log", ', to = '        ;(function() end)("log", ' },

    -- logRefusal
    { name = "logRefusal 封頂後仍印", file = "fix",
        from = '    if n == nil then return end\n', to = "" },
    { name = "logRefusal 不印額度提示", file = "fix",
        from = '    if n > LOG_LIMIT then\n'
            .. '        print("[MinidoracatFixes] " .. NAME .. " reached LOG_LIMIT for " .. who\n'
            .. '            .. "; further refused vehicle actions from this connection are not logged until the counters reset. See docs/fixes.md " .. NAME)\n'
            .. '        return\n'
            .. '    end',
        to = '    if n > LOG_LIMIT then return end' },
    { name = "logRefusal 拒絕行不附距離", file = "fix",
        from = '    local detail = dist and string.format(": %.2f > %.2f", dist, reach) or ""',
        to = '    local detail = ""' },
    { name = "logRefusal 不傳 MAX_TRACKED", file = "fix",
        from = 'MDFX_Guard.refusalLog(LOG_LIMIT, MAX_TRACKED)',
        to = 'MDFX_Guard.refusalLog(LOG_LIMIT)' },
    { name = "logRefusal 沒零件時不找角色坐的車", file = "fix",
        from = ' or a.vehicle or a.character:getVehicle()', to = ' or a.vehicle' },
    { name = "logRefusal 沒車時照寫車", file = "fix",
        from = '    if v then\n        target = ', to = '    do\n        target = ' },
    { name = "logRefusal 沒零件時寫佔位", file = "fix",
        from = '(part and clip(part:getId()) .. " of " or "")', to = '(part and clip(part:getId()) .. " of " or "- of ")' },

    -- 車旁（nearVehicle、vehicleReach、各動作的格數）
    { name = "vehicleReach 不加車身半對角線", file = "guard", from = '/ 2 + range', to = '* 0 + range' },
    { name = "vehicleReach 用全長代半對角線", file = "guard", from = '/ 2 + range', to = '+ range' },
    { name = "nearVehicle 不看坐車", file = "fix",
        from = '    if chr:getVehicle() ~= nil then return "seated in a vehicle" end\n    local dist, reach = MDFX_Guard.vehicleReach',
        to = '    local dist, reach = MDFX_Guard.vehicleReach' },
    { name = "nearVehicle 不看距離", file = "fix",
        from = 'if dist > reach then return "too far from the vehicle", dist, reach end',
        to = 'if false then return "too far from the vehicle", dist, reach end' },
    { name = "開門格數少 1", file = "fix",
        from = 'DOOR_RANGE_WIDE = 6, 11', to = 'DOOR_RANGE_WIDE = 5, 11' },
    { name = "開門放寬的格數少 1", file = "fix",
        from = 'DOOR_RANGE_WIDE = 6, 11', to = 'DOOR_RANGE_WIDE = 6, 10' },
    { name = "開門放寬的格數多 1", file = "fix",
        from = 'DOOR_RANGE_WIDE = 6, 11', to = 'DOOR_RANGE_WIDE = 6, 12' },
    { name = "修警示燈格數少 1", file = "fix",
        from = 'PUMP_RANGE = 6, 3, 7', to = 'PUMP_RANGE = 5, 3, 7' },
    { name = "燒毀車格數少 1", file = "fix",
        from = 'PUMP_RANGE = 6, 3, 7', to = 'PUMP_RANGE = 6, 2, 7' },
    { name = "加油機格數少 1", file = "fix",
        from = 'PUMP_RANGE = 6, 3, 7', to = 'PUMP_RANGE = 6, 3, 6' },

    -- 放氣、加油機加油
    { name = "放氣不看胎壓容器", file = "fix",
        from = '            if not inflatable(a.part) then return "not an inflatable tire" end\n', to = "" },
    { name = "放氣不看位置", file = "fix",
        from = 'return outside(a.character, a.vehicle, a.part:getArea())', to = 'return nil' },
    { name = "放氣不送回胎壓", file = "fix",
        from = 'what = "deflating a tire", hooks = "stop",\n        resync = sendPart,\n',
        to = 'what = "deflating a tire", hooks = "stop",\n' },
    { name = "放氣只包 complete", file = "fix",
        from = 'what = "deflating a tire", hooks = "stop",', to = 'what = "deflating a tire", hooks = "complete",' },
    { name = "放氣 skip 不看 part", file = "fix",
        from = '        skip = function(a) return a.part == nil or a.vehicle == nil end,\n        check = function(a)\n'
            .. '            if not inflatable(a.part)',
        to = '        skip = function(a) return a.vehicle == nil end,\n        check = function(a)\n'
            .. '            if not inflatable(a.part)' },
    { name = "加油機加油不看油箱", file = "fix",
        from = '            local part, v = a.part, a.vehicle\n            if not fuelTank(part) then return "not a fuel tank" end\n',
        to = '            local part, v = a.part, a.vehicle\n' },
    { name = "加油機不在了不擋", file = "fix",
        from = '            if sq == nil or a.fuelStation:getObjectIndex() == -1 then return "the fuel pump is gone" end\n', to = "" },
    { name = "加油機拒絕時不放回存量", file = "fix",
        from = '    pump:setPipedFuelAmount(math.min(start, pump:getPipedFuelAmount() + taken))\n', to = '' },
    { name = "加油機已移除也寫存量", file = "fix",
        from = ' or pump:getObjectIndex() == -1 then return end', to = ' then return end' },
    { name = "加油機沒扣也寫", file = "fix",
        from = '    if taken <= 0 then return end\n', to = '' },
    { name = "加油機放回整個開始存量", file = "fix",
        from = 'pump:setPipedFuelAmount(math.min(start, pump:getPipedFuelAmount() + taken))', to = 'pump:setPipedFuelAmount(start)' },
    { name = "加油機加回不設上限", file = "fix",
        from = 'pump:setPipedFuelAmount(math.min(start, pump:getPipedFuelAmount() + taken))',
        to = 'pump:setPipedFuelAmount(pump:getPipedFuelAmount() + taken)' },
    { name = "serverStop 加回當成做完", file = "fix",
        from = 'local progress = hook == "complete" and 1 or a.netAction:getProgress()', to = 'local progress = 1' },
    { name = "complete 加回也照進度", file = "fix",
        from = 'local progress = hook == "complete" and 1 or a.netAction:getProgress()', to = 'local progress = a.netAction:getProgress()' },
    { name = "加油機沒油也放行", file = "fix",
        from = '            if start <= 0 then return "the fuel pump had no fuel" end\n', to = '' },
    { name = "加油機只看現在存量", file = "fix",
        from = 'local start = type(a.pumpStart) == "number" and a.pumpStart or a.fuelStation:getPipedFuelAmount()',
        to = 'local start = a.fuelStation:getPipedFuelAmount()' },
    { name = "加油機從格子移除不擋", file = "fix",
        from = 'if sq == nil or a.fuelStation:getObjectIndex() == -1 then', to = 'if sq == nil then' },
    { name = "加油機離車多遠都放行", file = "fix",
        from = 'if dist > reach then return "the fuel pump is too far from the vehicle", dist, reach end',
        to = 'if false then return "the fuel pump is too far from the vehicle", dist, reach end' },
    { name = "加油機加油不看人的位置", file = "fix",
        from = '            return outside(a.character, v, part:getArea())\n', to = '            return nil\n' },
    { name = "加油機加油拒絕時不送回也不放回", file = "fix",
        from = 'what = "refueling from a fuel pump", hooks = "stop",\n        resync = restorePump,\n',
        to = 'what = "refueling from a fuel pump", hooks = "stop",\n' },
    { name = "加油機加油不送回油量", file = "fix",
        from = 'local function restorePump(a, hook)\n    sendPart(a)\n', to = 'local function restorePump(a, hook)\n' },
    { name = "加油機加油只包 complete", file = "fix",
        from = 'what = "refueling from a fuel pump", hooks = "stop",', to = 'what = "refueling from a fuel pump", hooks = "complete",' },
    { name = "加油機加油 skip 不看加油機", file = "fix",
        from = ' or a.fuelStation == nil end', to = ' end' },

    -- 接線
    { name = "接線不看駕駛座", file = "fix",
        from = 'if v == nil or not v:isDriver(chr) then', to = 'if v == nil then' },
    { name = "接線不在車上也放行", file = "fix",
        from = 'if v == nil or not v:isDriver(chr) then', to = 'if v ~= nil and not v:isDriver(chr) then' },
    { name = "接線不看技能", file = "fix",
        from = 'if not ((chr:getPerkLevel(Perks.Electricity) >= 1', to = 'if false and not ((chr:getPerkLevel(Perks.Electricity) >= 1' },
    { name = "接線不看竊賊特質", file = "fix",
        from = '\n                or chr:hasTrait(CharacterTrait.BURGLAR)) then', to = ') then' },
    { name = "接線電子門檻改 2", file = "fix",
        from = 'Perks.Electricity) >= 1 and', to = 'Perks.Electricity) >= 2 and' },
    { name = "接線機械門檻改 3", file = "fix",
        from = 'Perks.Mechanics) >= 2)', to = 'Perks.Mechanics) >= 3)' },
    { name = "接線不略過 anycar", file = "fix",
        from = 'skip = function(a) return a.anycar ~= nil end', to = 'skip = function(a) return false end' },

    -- 移除燒毀車
    { name = "燒毀車不看已移除", file = "fix",
        from = '            if v:isRemovedFromWorld() then return "the vehicle is gone" end\n', to = "" },
    { name = "燒毀車不看面罩", file = "fix",
        from = '            if not chr:getInventory():containsEvalRecurse(isWeldingMask) then return "no welding mask" end\n', to = "" },
    { name = "面罩不看標籤", file = "fix",
        from = 'return item:hasTag(ItemTag.WELDING_MASK) or ', to = 'return ' },
    { name = "面罩不看型別", file = "fix",
        from = ' or item:getType() == "WeldingMask"', to = '' },
    { name = "燒毀車不看位置", file = "fix",
        from = 'return nearVehicle(chr, v, BURNT_RANGE)', to = 'return nil' },
    { name = "燒毀車 skip 不看 vehicle", file = "fix",
        from = 'what = "removing a burnt vehicle", hooks = "complete",\n        skip = function(a) return a.vehicle == nil end,',
        to = 'what = "removing a burnt vehicle", hooks = "complete",\n        skip = function(a) return false end,' },

    -- 開門
    { name = "開門不看有門", file = "fix",
        from = '            if part:getDoor() == nil then return "the part has no door" end\n', to = "" },
    { name = "開門不看零件所屬", file = "fix",
        from = '            if part:getVehicle() ~= v then return "the part is not on this vehicle" end\n', to = "" },
    { name = "開門坐在這台車上也查", file = "fix",
        from = '            if a.character:getVehicle() == v then return nil end\n', to = "" },
    { name = "開門不看位置", file = "fix",
        from = 'return nearVehicle(a.character, v, doorRange())', to = 'return nil' },
    { name = "開門一律不放寬", file = "fix",
        from = 'nearVehicle(a.character, v, doorRange())', to = 'nearVehicle(a.character, v, DOOR_RANGE)' },
    { name = "開門一律放寬", file = "fix",
        from = 'nearVehicle(a.character, v, doorRange())', to = 'nearVehicle(a.character, v, DOOR_RANGE_WIDE)' },
    { name = "開門：設定 1 也放寬", file = "fix",
        from = 'getOption("AntiCheatPlayer") == "4" end)', to = 'getOption("AntiCheatPlayer"):find("[14]") ~= nil end)' },
    { name = "開門：設定 2 也放寬", file = "fix",
        from = 'getOption("AntiCheatPlayer") == "4" end)', to = 'getOption("AntiCheatPlayer"):find("[24]") ~= nil end)' },
    { name = "開門：設定 3 也放寬", file = "fix",
        from = 'getOption("AntiCheatPlayer") == "4" end)', to = 'getOption("AntiCheatPlayer"):find("[34]") ~= nil end)' },
    { name = "開門：沒有這個設定也放寬", file = "fix",
        from = 'return getServerOptions():getOption("AntiCheatPlayer") == "4" end)',
        to = 'local v = getServerOptions():getOption("AntiCheatPlayer") return v == nil or v == "4" end)' },
    { name = "開門：讀設定出錯就放寬", file = "fix",
        from = 'return ok and wide and DOOR_RANGE_WIDE or DOOR_RANGE', to = 'return (not ok or wide) and DOOR_RANGE_WIDE or DOOR_RANGE' },
    { name = "開門：讀設定出錯不接住", file = "fix",
        from = 'local ok, wide = pcall(function() return getServerOptions():getOption("AntiCheatPlayer") == "4" end)',
        to = 'local ok, wide = true, getServerOptions():getOption("AntiCheatPlayer") == "4"' },
    { name = "開門：只在載入時讀一次設定", file = "fix", edits = {
        { from = '-- 車外、在車旁。nil', to = 'local fixedRange = doorRange()\n-- 車外、在車旁。nil' },
        { from = 'nearVehicle(a.character, v, doorRange())', to = 'nearVehicle(a.character, v, fixedRange)' },
    } },

    -- 修警示燈
    { name = "修警示燈不看車況", file = "fix",
        from = '            if part:getCondition() >= 100 then return "lightbar already at full condition" end\n', to = "" },
    { name = "修警示燈物品不驗型別", file = "fix",
        from = 'if not instanceof(item, "InventoryItem") or item:getContainer() ~= chr:getInventory()\n',
        to = 'if item:getContainer() ~= chr:getInventory()\n' },
    { name = "修警示燈物品可在袋子裡", file = "fix",
        from = 'item:getContainer() ~= chr:getInventory()\n', to = 'item:getOutermostContainer() ~= chr:getInventory()\n' },
    { name = "修警示燈物品不看標籤", file = "fix",
        from = '                or not item:hasTag(ItemTag.LIGHTBAR) then', to = '                then' },
    { name = "修警示燈不看機械", file = "fix",
        from = '            if chr:getPerkLevel(Perks.Mechanics) < v:getScript():getEngineRepairLevel() then return "mechanics skill too low" end\n',
        to = "" },
    { name = "修警示燈機械門檻多 1", file = "fix",
        from = 'chr:getPerkLevel(Perks.Mechanics) < v:getScript():getEngineRepairLevel()',
        to = 'chr:getPerkLevel(Perks.Mechanics) <= v:getScript():getEngineRepairLevel()' },
    { name = "修警示燈不看螺絲起子", file = "fix",
        from = '            if chr:getInventory():getFirstTagEvalRecurse(ItemTag.SCREWDRIVER, notBroken) == nil then return "no screwdriver" end\n',
        to = "" },
    { name = "修警示燈螺絲起子不看壞", file = "fix",
        from = 'getFirstTagEvalRecurse(ItemTag.SCREWDRIVER, notBroken)', to = 'getFirstTagRecurse(ItemTag.SCREWDRIVER)' },
    { name = "修警示燈不看位置", file = "fix",
        from = 'return nearVehicle(chr, v, LIGHTBAR_RANGE)', to = 'return nil' },
    { name = "修警示燈跟著開門放寬", file = "fix",
        from = 'nearVehicle(chr, v, LIGHTBAR_RANGE)', to = 'nearVehicle(chr, v, doorRange())' },
    { name = "燒毀車跟著開門放寬", file = "fix",
        from = 'nearVehicle(chr, v, BURNT_RANGE)', to = 'nearVehicle(chr, v, doorRange() == DOOR_RANGE and BURNT_RANGE or DOOR_RANGE_WIDE)' },
    { name = "加油機跟著開門放寬", file = "fix",
        from = 'sq:getY() + 0.5, PUMP_RANGE)', to = 'sq:getY() + 0.5, doorRange() == DOOR_RANGE and PUMP_RANGE or DOOR_RANGE_WIDE)' },
    { name = "修警示燈不只管 lightbar", file = "fix",
        from = ' or a.part:getId() ~= "lightbar"\n', to = '\n' },
    { name = "修警示燈不驗零件型別", file = "fix",
        from = ' or not instanceof(a.part, "VehiclePart") or ', to = ' or a.part == nil or ' },
}

local function replaceOnce(src, from, to)
    local s, e = src:find(from, 1, true)
    if not s then return nil, "pattern not found: " .. from end
    if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
    return src:sub(1, s - 1) .. to .. src:sub(e + 1)
end

local function mutate(m)
    local srcs = {}
    for k, v in pairs(SOURCES) do srcs[k] = v end
    if m.whole then
        srcs[m.whole] = ""
        return srcs
    end
    for _, edit in ipairs(m.edits or { { from = m.from, to = m.to } }) do
        local src, why = replaceOnce(srcs[m.file], edit.from, edit.to)
        if not src then return nil, why end
        srcs[m.file] = src
    end
    return srcs
end

if arg and arg[1] == "--mutants" then
    local okBase, baseChecks, baseFailures = pcall(runSuite, SOURCES, true)
    print = realPrint
    if not okBase or baseFailures ~= 0 then
        realPrint("BASELINE FAILED — " .. (okBase and (baseFailures .. "/" .. baseChecks .. " 項失敗") or ("套件拋錯：" .. tostring(baseChecks))))
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if not srcs then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if not ok then
                broken = broken + 1
                realPrint("  BROKEN    " .. m.name .. " — 套件拋錯：" .. tostring(checks))
            elseif failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m.name, checks))
            else
                realPrint(string.format("  KILLED    %s（%d/%d 項轉紅）", m.name, failures, checks))
            end
        end
    end
    realPrint("")
    realPrint(string.format("%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCES, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
