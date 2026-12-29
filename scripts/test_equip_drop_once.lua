-- MDFX_EquipDropOnce 離線自我檢查
-- 用法（repo 根目錄，Lua 5.2 以上）： lua scripts/test_equip_drop_once.lua [--mutants]
--
-- 照載本機遊戲的原版 ISBaseObject、ISBaseTimedAction、ISTimedActionQueue、ISUnequipAction、ISEquipWeaponAction、ISTakeFuel、
-- ISInventoryPaneContextMenu、ISWorldObjectContextMenu、ISVehiclePartMenu（PZ_HOME 可改安裝目錄），叫的是原版的八個選單函式。
-- CleanUI 有訂閱（CLEANUI 可改檔案路徑）就再用它那份 ISInventoryPaneContextMenu 跑一遍，沒有就印 SKIP。
-- Java 端照 42.23.0 的形狀模擬：
--   * 排到就馬上問一次 isValid，成立當場開始；之後每個 tick 先問，不成立就 stop；到時間單人先 perform 再 complete（IsoGameCharacter.java:9190-9224）
--   * 多人由伺服器依背包裡的物品編號找東西來做 complete，找不到就拒絕，客戶端收到拒絕就 stop（ActionManager.java、LuaTimedActionNew.java:92-149）
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。
local MOD_FILE = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_EquipDropOnce.lua"
local VANILLA = (os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid") .. "/media/lua/"
local CLEANUI = os.getenv("CLEANUI")
    or "D:/SteamLibrary/steamapps/workshop/content/108600/3437629766/mods/CleanUI/42.23/media/lua/client/ISUI/ISInventoryPaneContextMenu.lua"

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return s
end
local SOURCE = assert(readFile(MOD_FILE))
local MENU = "client/ISUI/ISInventoryPaneContextMenu.lua"
local FILES = { "shared/ISBaseObject.lua", "shared/TimedActions/ISBaseTimedAction.lua", "client/TimedActions/ISTimedActionQueue.lua",
    "shared/TimedActions/ISUnequipAction.lua", "shared/TimedActions/ISEquipWeaponAction.lua", "shared/TimedActions/ISTakeFuel.lua",
    MENU, "client/ISUI/ISWorldObjectContextMenu.lua", "client/Vehicles/ISUI/ISVehiclePartMenu.lua" }
local ENGINE = {}
local function compile(code, name) return string.dump(assert(load(code, "@" .. name))) end
for i, name in ipairs(FILES) do ENGINE[i] = compile(assert(readFile(VANILLA .. name), name), name) end
local CLEAN = readFile(CLEANUI)
CLEAN = CLEAN and compile(CLEAN, "CleanUI")

local function noop() end
local function no() return false end
local function newEvent()
    local ev = { fns = {} }
    function ev.Add(fn) ev.fns[#ev.fns + 1] = fn end
    return ev
end
-- 介面、常數這些測不到的全域：讀什麼、叫什麼都回自己
local STUB = setmetatable({}, { __index = function(t) return t end, __call = function(t) return t end, __add = function() return 1 end,
    __sub = function() return 1 end, __mul = function() return 1 end, __div = function() return 1 end, __concat = function() return "" end })
local function names() return setmetatable({}, { __index = function(_, k) return k end }) end

-- opt：client（多人）、clean（用 CleanUI 的選單檔）、exists（停用檔）、before(env, g)（載入本補丁之前）
local function newGame(src, opt)
    opt = opt or {}
    local g = { prints = {}, ground = {}, stopped = 0, drops = 0, missing = 0, did = {} }
    local env = setmetatable({}, { __index = function(_, k)
        local v = _G[k]
        if v == nil and k ~= "MDFX_EquipDropOnce" then return STUB end
        return v
    end })
    g.env, env._G = env, env
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        g.prints[#g.prints + 1] = table.concat(parts, " ")
    end
    env.require = noop
    env.Events = setmetatable({ OnGameStart = newEvent(), OnTick = newEvent() }, { __index = function() return newEvent() end })
    env.isClient = function() return opt.client == true end
    env.isServer = no
    env.getModStorage = function() return { exists = function(_, name) g.asked = name return opt.exists end } end
    env.instanceof = function(o, kind)
        return type(o) == "table" and (o.kind == kind or (kind == "IsoGameCharacter" and o.kind == "IsoPlayer") or (kind == "InventoryItem" and o.isItem == true))
    end
    env.table = setmetatable({ wipe = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = table })
    env.ItemTag, env.Fluid, env.ComponentType = names(), names(), names()
    env.ZomboidGlobals = { CleanBloodBleachAmount = 0.3, EquippedOrWornEncumbranceMultiplier = 0.3 }
    env.ISLogSystem = { logAction = noop }
    env.ISInventoryPage = {}
    env.ISWearClothing = { isStopOnWalk = no }
    env.ISTransferAction = { GetDropItemOffset = function() return 0, 0, 0 end }
    env.sendEquip, env.sendRemoveItemFromContainer, env.sendAddItemToContainer, env.triggerEvent = noop, noop, noop, noop
    env.syncItemFields, env.sendItemStats, env.syncItemActivated = noop, noop, noop
    env.getPlayerData = function() return nil end
    env.getPlayerInventory = function() return { refreshBackpacks = noop } end
    env.HaloTextHelper = { addBadText = noop }
    env.getText = function(k) return k end

    local function container(o)
        local c = o or {}
        c.items = {}
        c.Remove = function(_, item) c.items[item.id] = nil end
        c.AddItem = function(_, item)
            if item.container then item.container.items[item.id] = nil end
            c.items[item.id] = item
            item.container = c
            return item
        end
        c.getItemWithID = function(_, id) return c.items[id] end
        c.setDrawDirty = noop
        c.getType = function() return "bag" end
        c.isInCharacterInventory = function() return true end
        return c
    end
    local inv, bag = container(), container()
    g.inv, g.bag = inv, bag
    local function find(fits)
        local best
        for _, c in ipairs({ inv, bag }) do
            for _, item in pairs(c.items) do if fits(item) and (not best or item.id < best.id) then best = item end end
        end
        return best
    end
    inv.getFirstEvalRecurse = function(_, fn) return find(fn) end
    inv.getFirstTagEvalRecurse = function(_, tag, fn) return find(function(i) return i:hasTag(tag) and fn(i) end) end
    local ids = 0
    -- o：heavy、twoHand、tag、fluid、bag（放在背包裡）、floor（在地上）
    function g.item(o)
        ids = ids + 1
        o = o or {}
        o.id, o.isItem = ids, true
        o.getID, o.getName = function() return o.id end, function() return "item" end
        o.getUnequipSound, o.getEquipSound = function() return nil end, function() return nil end
        o.setJobDelta, o.setJobType, o.setActivated, o.syncItemFields = noop, noop, noop, noop
        o.IsClothing, o.IsInventoryContainer, o.canBeActivated, o.isActivated, o.isBroken, o.isFavorite = no, no, no, no, no, no
        o.isForceDropHeavyItem = function() return o.heavy == true end
        o.isTwoHandWeapon = function() return o.twoHand == true end
        o.isRequiresEquippedBothHands = function() return o.heavy == true end
        o.hasTag = function(_, tag) return o.tag == tag end
        o.getContainer = function() return o.container end
        o.getWorldItem = function() return o.floor end
        o.getSwingAnim = function() return "Bat" end
        o.getCurrentUsesFloat = function() return 1 end
        o.getScriptItem, o.getStaticModel = function() return STUB end, function() return "model" end
        o.hasComponent = function() return o.fluid ~= nil end
        o.amount = 1
        local fluid = { contains = function(_, f) return f == o.fluid end, getAmount = function() return o.amount end,
            getFreeCapacity = function() return 5 end, addFluid = function(_, _, n) o.amount = o.amount + n end }
        o.getFluidContainer = function() return o.fluid and fluid or nil end
        if o.floor then container():AddItem(o) else (o.bag and bag or inv):AddItem(o) end
        return o
    end

    local running
    local player = { kind = "IsoPlayer", setIsFarming = noop, isFarming = no, setTimedActionToRetrigger = noop, getTimedActionToRetrigger = function() return nil end,
        isTimedActionInstant = no, isLocalPlayer = function() return true end, getPlayerNum = function() return 0 end, removeWornItem = noop, getVehicle = function() return nil end,
        isAsleep = function() return g.asleep == true end, isDraggingCorpse = function() return g.dragging == true end, isEquippedClothing = no, hasFullInventory = no,
        getClothingItem_Back = function() return nil end, faceLocation = noop, shouldBeTurning = no, setMetabolicTarget = noop, playSound = function() return nil end,
        stopOrTriggerSound = noop, reportEvent = noop, setVariable = noop, getFreeInventoryCapacity = function() return 50 end }
    player.getPrimaryHandItem = function() return player.primary end
    player.getSecondaryHandItem = function() return player.secondary end
    player.setPrimaryHandItem = function(_, i) player.primary = i end
    player.setSecondaryHandItem = function(_, i) player.secondary = i end
    player.removeFromHands = function(_, i)
        if player.primary == i then player.primary = nil end
        if player.secondary == i then player.secondary = nil end
    end
    player.isHandItem = function(_, i) return player.primary == i or player.secondary == i end
    player.getInventory = function() return inv end
    player.getWornItems = function() return { contains = no } end
    player.getCurrentSquare = function() return { AddWorldInventoryItem = function(_, item) g.ground[#g.ground + 1] = item end } end
    player.StartAction = function(_, a) running = a a.started = a.table:isValid() == true if a.started then a.table:start() end end
    player.StopAllActionQueue = function() local a = running running = nil if a and a.started then a.table:stop() end end
    player.getCharacterActions = function() return { contains = function(_, a) return a == running end, isEmpty = function() return running == nil end } end
    g.player = player
    env.getPlayerHotbar = function() return { isItemAttached = no, chr = player } end
    env.getSpecificPlayer = function(n) return n == 0 and player or nil end

    env.LuaTimedActionNew = { new = function(tbl)
        local a = { table = tbl, ticks = 0, forced = false, started = false }
        a.isStarted = function() return a.started == true end
        a.hasStalled = no
        a.getJobDelta = function() return 0 end
        a.forceComplete = function() a.forced = true end
        return setmetatable(a, { __index = function() return noop end })
    end }
    local function complete(t)
        if t.Type == "ISUnequipAction" then g.drops = g.drops + 1 end
        g.did[#g.did + 1] = t.Type
        t:complete()
    end
    function g.step(n)
        for _ = 1, n or 1 do
            local a = running
            if a then
                local t = a.table
                if not a.forced and not t:isValid() then
                    running = nil
                    if a.started then g.stopped = g.stopped + 1 t:stop() end
                else
                    a.ticks = a.ticks + 1
                    if a.forced or a.ticks >= 3 then
                        running = nil
                        if not opt.client then
                            t:perform()
                            complete(t)
                        elseif t.Type == "ISUnequipAction" and not inv.items[t.item.id] then
                            g.missing = g.missing + 1
                            g.stopped = g.stopped + 1
                            t:stop()
                        else
                            complete(t)
                            t:perform()
                        end
                    end
                end
            end
            for _, fn in ipairs(env.Events.OnTick.fns) do fn() end
        end
    end

    for i, code in ipairs(ENGINE) do
        if opt.clean and FILES[i] == MENU then code = CLEAN end
        assert(load(code, FILES[i], "b", env))()
    end
    env.ISBaseTimedAction.adjustMaxTime = function(_, time) return time end -- 心情與傷勢
    env.ISTimedActionQueue.onTick = noop
    env.Events.OnTick.fns = { function() for _, q in pairs(env.ISTimedActionQueue.queues) do q:tick() end end }
    env.DebugType = { Action = { warn = noop } }
    -- 其他動作：只看有沒有輪到它
    local function plain(name)
        local class = env.ISBaseTimedAction:derive(name)
        class.isValid = function() return true end
        class.start, class.complete = noop, noop
        env[name] = class
        return class
    end
    for _, name in ipairs({ "ISCleanBlood", "ISCleanGraffiti", "AIAttachLureAction", "AIRemoveLureAction", "ISChangeFishingRodEquip", "ISUpgradeWeapon",
        "ISTakeGasolineFromVehicle", "ISWalkToTimedAction", "ISPathFindAction", "OtherAction" }) do plain(name) end
    env.ISPathFindAction.pathToVehicleArea = function(_, p) return env.ISPathFindAction:new(p) end
    -- 拿回重物（ISEquipHeavyItem 的樣子）
    plain("ISEquipHeavyItem").new = function(self, p, item)
        local o = env.ISBaseTimedAction.new(self, p)
        o.item = item
        return o
    end
    env.ISEquipHeavyItem.complete = function(self)
        inv:AddItem(self.item)
        player.primary, player.secondary = self.item, self.item
    end
    local transfer = plain("ISInventoryTransferAction")
    transfer.new = function(self, p, item, from, to)
        local o = env.ISBaseTimedAction.new(self, p)
        o.item, o.srcContainer, o.destContainer = item, from, to
        return o
    end
    transfer.isValid = function(self) return self.item.container == self.srcContainer or self.item.container == self.destContainer end
    transfer.complete = function(self) self.item.floor = nil self.destContainer:AddItem(self.item) end
    env.ISInventoryTransferUtil = { newInventoryTransferAction = function(p, item, from, to) return transfer:new(p, item, from, to) end }
    env.luautils = { walkAdj = function(p) env.ISTimedActionQueue.clear(p) return true end,
        haveToBeTransfered = function(p, item) return item ~= nil and item.container ~= p:getInventory() end }
    env.VehicleUtils = { getItems = function() return {}, { SIPHON_GAS = { find(function(i) return i.tag == "SIPHON_GAS" end) } } end }

    g.menu = env.ISInventoryPaneContextMenu
    g.vanilla = g.menu.equipWeapon
    if opt.before then opt.before(env, g) end
    g.load = function() assert(load(src, "fix", "t", env))() end
    g.load()
    function g.begin() for _, fn in ipairs(env.Events.OnGameStart.fns) do fn() end end
    g.begin()

    function g.hold(a, b) player.primary, player.secondary = a, b end
    function g.heavy()
        local item = g.item({ heavy = true })
        g.hold(item, item)
        return item
    end
    function g.equip(item, primary, twoHands) return g.menu.equipWeapon(item, primary ~= false, twoHands == true, 0) end
    function g.add(name, ...)
        local action = env[name]:new(player, ...)
        env.ISTimedActionQueue.add(action)
        return action
    end
    function g.queue() return env.ISTimedActionQueue.getTimedActionQueue(player).queue end
    function g.types()
        local t = {}
        for i, a in ipairs(g.queue()) do t[i] = a.Type:gsub("^IS", ""):gsub("Action$", ""):gsub("TimedAction$", "") end
        return table.concat(t, ">")
    end
    function g.printed(needle)
        local n = 0
        for _, line in ipairs(g.prints) do if line:find(needle, 1, true) then n = n + 1 end end
        return n
    end
    return g
end

local VANILLA_ONLY = "local x = 1"
-- 八個選單：名稱、最後動作、怎麼叫。東西都放在背包裡，要先拿出來
local MENUS = {
    { "清血跡", "ISCleanBlood", function(g)
        g.item({ bag = true, tag = "CLEAN_STAINS" }) g.item({ bag = true, fluid = "Bleach" })
        g.env.ISWorldObjectContextMenu.doCleanBlood(g.player, {})
    end },
    { "清塗鴉", "ISCleanGraffiti", function(g)
        g.item({ bag = true, tag = "CLEAN_STAINS" }) g.item({ bag = true, fluid = "Petrol" })
        g.env.ISWorldObjectContextMenu.doCleanGraffiti(g.player, {})
    end },
    { "上魚餌", "AIAttachLureAction", function(g) g.menu.addLure(0, g.item({ bag = true }), g.item({ bag = true })) end },
    { "拆魚餌", "AIRemoveLureAction", function(g) g.menu.removeLure(0, g.item({ bag = true })) end },
    { "換魚鉤", "ISChangeFishingRodEquip", function(g) g.menu.changeHook(0, g.item({ bag = true }), g.item({ bag = true })) end },
    { "換釣線", "ISChangeFishingRodEquip", function(g) g.menu.changeLine(0, g.item({ bag = true }), g.item({ bag = true })) end },
    { "改裝武器", "ISUpgradeWeapon", function(g)
        g.item({ bag = true, tag = "SCREWDRIVER" })
        g.menu.onUpgradeWeapon(g.item({ bag = true }), g.item({ bag = true }), g.player)
    end },
    { "從車抽油", "ISTakeGasolineFromVehicle", function(g)
        g.item({ bag = true, tag = "SIPHON_GAS" })
        g.env.ISVehiclePartMenu.onTakeGasoline(g.player, { getVehicle = noop, getArea = noop }, g.item({ bag = true, fluid = "Petrol" }))
    end },
}
local function countDrops(g)
    local n = 0
    for _, a in ipairs(g.queue()) do if a.Type == "ISUnequipAction" then n = n + 1 end end
    return n
end

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then print(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label, (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or "")) end
    end
    local kinds = { { "原版", false } }
    if CLEAN then kinds[2] = { "CleanUI", true } elseif not quiet then print("  SKIP  沒有 CleanUI：" .. CLEANUI) end

    for _, kind in ipairs(kinds) do
        for _, mp in ipairs({ false, true }) do
            local who = kind[1] .. (mp and "多人" or "單人")
            local function game(code, o)
                o = o or {}
                o.client, o.clean, o.exists = mp, kind[2], false
                return newGame(code, o)
            end
            for _, m in ipairs(MENUS) do
                local g = game(VANILLA_ONLY)
                g.heavy()
                m[3](g)
                local drops, before = countDrops(g), #g.queue()
                g.step(80)
                check("對照：" .. who .. "抱重物" .. m[1] .. "，沒有修正時排兩次放下、事情沒做",
                    drops == 2 and g.did[#g.did] ~= m[2] and #g.ground == 1 and #g.queue() == 0 and g.missing == (mp and 1 or 0), drops .. "/" .. tostring(g.did[#g.did]))
                g = game(src)
                local held = g.heavy()
                m[3](g)
                check(who .. "抱重物" .. m[1] .. "：只少排一次放下", countDrops(g) == 1 and #g.queue() == before - 1, g.types())
                g.step(80)
                check("　放下一次，做到最後", g.drops == 1 and g.stopped == 0 and g.missing == 0 and g.did[#g.did] == m[2] and g.ground[1] == held and #g.ground == 1, g.did[#g.did])
                -- 空手：和沒有修正時一樣
                local a, b = game(VANILLA_ONLY), game(src)
                m[3](a) m[3](b)
                local same = a.types() == b.types() and countDrops(b) == 0
                a.step(80) b.step(80)
                check("　空手：排的動作和沒有修正時一樣，也做到最後", same and #b.prints == 0 and table.concat(a.did, ">") == table.concat(b.did, ">") and b.did[#b.did] == m[2], b.types())
            end

            -- 平常換武器：排的動作、做完手上的東西，都和沒有修正時一樣
            for _, c in ipairs({
                { "空手拿單手武器", function(g) g.equip(g.item()) end },
                { "手上是普通單手武器", function(g) g.hold(g.item(), nil) g.equip(g.item()) end },
                { "手上是普通雙手武器", function(g) local w = g.item({ twoHand = true }) g.hold(w, w) g.equip(g.item()) g.equip(g.item(), false) end },
                { "兩手拿不同東西", function(g) g.hold(g.item(), g.item()) g.equip(g.item({ twoHand = true }), true, true) end },
                { "裝備背包裡的", function(g) g.equip(g.item({ bag = true })) end },
                { "裝備地上的", function(g) g.equip(g.item({ floor = {} })) end },
                { "抱重物換一把武器", function(g) g.heavy() g.equip(g.item()) end },
                { "抱重物換背包裡的武器", function(g) g.heavy() g.equip(g.item({ bag = true })) end },
                { "抱重物拿地上的", function(g) g.heavy() g.equip(g.item({ floor = {} })) end },
                { "佇列本來有別的動作，抱重物換武器", function(g) g.heavy() g.add("OtherAction") g.equip(g.item()) end },
                { "普通武器連換三把", function(g) g.hold(g.item(), nil) g.equip(g.item()) g.equip(g.item({ bag = true })) g.equip(g.item()) end },
            }) do
                local a, b = game(VANILLA_ONLY), game(src)
                c[2](a) c[2](b)
                local qa, qb = a.types(), b.types()
                a.step(80) b.step(80)
                local function result(g) return table.concat(g.did, ">") .. "|" .. (g.player.primary and g.player.primary.id or 0) .. "|" .. (g.player.secondary and g.player.secondary.id or 0) .. "|" .. #g.ground end
                check(who .. c[1] .. "：和沒有修正時一樣", qa == qb and result(a) == result(b) and #b.prints == 0, qa .. " / " .. qb)
            end

            -- 抱重物快速連點兩把：兩把都裝備，重物只放下一次
            local g = game(src)
            local held = g.heavy()
            local one, two = g.item(), g.item({ floor = {} })
            g.equip(one)
            g.step(1)
            check(who .. "第一次放下已經開始", g.queue()[1].action ~= nil and g.queue()[1].action:isStarted())
            g.equip(two, false)
            check("　連點第二把（在地上）：不再放下一次，其他照排", g.types() == "Unequip>EquipWeapon>InventoryTransfer>EquipWeapon", g.types())
            g.step(80)
            check("　兩把都裝備了，重物放下一次", g.player.primary == one and g.player.secondary == two and g.drops == 1 and g.ground[1] == held and #g.ground == 1)
            g = game(src)
            g.heavy()
            g.equip(g.item())
            g.step(80)
            g.equip(g.item())
            check(who .. "第一次放下已經做完才換第二把：手上不是重物，照原版", g.types() == "EquipWeapon" and #g.prints == 0, g.types())
            -- 放下 → 再拿起 → 再放下：第二次不能少
            g = game(src)
            held = g.heavy()
            one = g.item()
            g.equip(one)
            g.add("ISEquipHeavyItem", held)
            two = g.item()
            g.equip(two)
            check(who .. "放下、再拿起、再放下：第二次放下照排", countDrops(g) == 2 and #g.prints == 0, g.types())
            g.step(80)
            check("　重物最後在地上，手上是第二把", g.player.primary == two and g.drops == 2 and #g.queue() == 0)
        end
    end

    local function game(o)
        o = o or {}
        o.exists = false
        return newGame(src, o)
    end
    -- 中間隔著什麼
    for _, c in ipairs({
        { "沒見過的動作", false, function(g) g.add("OtherAction") end },
        { "先排、到時候才決定做什麼的動作", false, function(g) local a = g.add("OtherAction") a.Type = "ISQueueActionsAction" end },
        { "用裝備動作再拿起同一件", false, function(g, held) g.add("ISEquipWeaponAction", held, 50, true, true) end },
        { "搬動同一件", false, function(g, held) g.add("ISInventoryTransferAction", held, g.bag, g.inv) end },
        { "搬完會再叫別的函式的搬動", false, function(g) g.add("ISInventoryTransferAction", g.item({ bag = true }), g.bag, g.inv).onCompleteFunc = noop end },
        { "沒寫是哪一件的搬動", false, function(g) g.add("ISInventoryTransferAction", nil, g.bag, g.inv) end },
        { "放下別件", false, function(g) g.add("ISUnequipAction", g.item(), 50) end },
        { "搬動別件", true, function(g) g.add("ISInventoryTransferAction", g.item({ bag = true }), g.bag, g.inv) end },
    }) do
        local g = game()
        local held = g.heavy()
        g.equip(g.item())
        c[3](g, held)
        g.equip(g.item())
        check("中間隔著" .. c[1] .. (c[2] and "：不再放下一次" or "：照原版"), countDrops(g) - (c[1] == "放下別件" and 1 or 0) == (c[2] and 1 or 2), g.types())
    end
    -- 前面那次放下要是真的會落地的
    for _, c in ipairs({ { "drop" }, { "place" } }) do
        local g = game()
        local held = g.heavy()
        g.add("ISUnequipAction", held, 1, c[1])
        g.equip(g.item())
        check("前面是「" .. c[1] .. "」的離手（後面的動作才落地）：照原版", countDrops(g) == 2 and #g.prints == 0, g.types())
    end
    local g = game()
    local held = g.heavy()
    g.add("ISUnequipAction", g.item(), 50)
    g.equip(g.item())
    check("前面放下的是別件：照原版", countDrops(g) == 2 and #g.prints == 0, g.types())
    g = game()
    g.heavy()
    g.add("OtherAction")
    g.equip(g.item())
    g.equip(g.item())
    check("排在別的動作後面，連換兩把：只放下一次", g.types() == "Other>Unequip>EquipWeapon>EquipWeapon", g.types())
    g = game()
    held = g.heavy()
    g.equip(g.item())
    g.equip(held)
    check("再裝備的就是手上那件：照原版", g.types() == "Unequip>EquipWeapon>Unequip>EquipWeapon" and #g.prints == 0, g.types())
    g = game()
    g.heavy()
    for _ = 1, 4 do g.equip(g.item()) end
    check("連換四把：只放下一次；一個 session 只記一行", g.types() == "Unequip>EquipWeapon>EquipWeapon>EquipWeapon>EquipWeapon" and g.printed("already queued") == 1 and #g.prints == 1, g.types())
    -- 取消到一半
    g = game()
    held = g.heavy()
    g.equip(g.item())
    g.step(1)
    g.env.ISTimedActionQueue.clear(g.player)
    check("放下做到一半取消：佇列全清、重物還在手上", #g.queue() == 0 and g.player.primary == held)
    g.equip(g.item())
    check("　再換武器：照排一次放下", g.types() == "Unequip>EquipWeapon" and #g.prints == 0, g.types())
    -- 加油機一次裝三桶：每桶裝備一次，中間隔著裝油
    g = game()
    held = g.heavy()
    local cans = { g.item({ fluid = "Petrol", bag = true }), g.item({ fluid = "Petrol" }), g.item({ fluid = "Petrol" }) }
    local pump = { getSquare = function() return { getX = noop, getY = noop } end, getPipedFuelAmount = function() return 100 end, setPipedFuelAmount = noop }
    g.env.ISWorldObjectContextMenu.onTakeFuelNew(nil, pump, cans, nil, 0)
    check("加油機一次裝三桶：只放下一次", countDrops(g) == 1, g.types())
    g.step(120)
    local filled = 0
    for _, name in ipairs(g.did) do if name == "ISTakeFuel" then filled = filled + 1 end end
    check("　三桶都裝了", filled == 3 and g.ground[1] == held, filled)
    -- 排不進去、清掉、插隊
    for _, key in ipairs({ "asleep", "dragging" }) do
        g = game()
        g.heavy()
        g.equip(g.item())
        g[key] = true
        g.equip(g.item())
        check((key == "asleep" and "睡著" or "拖著屍體") .. "排不進去：原本的不動、不出錯", g.types() == "Unequip>EquipWeapon" and #g.prints == 0, g.types())
    end
    g = game()
    g.heavy()
    local current = g.add("OtherAction")
    current:beginAddingActions()
    g.equip(g.item())
    g.equip(g.item())
    check("插隊中：照原版，計數對得上", #g.queue() == 5 and current._numAddedActions == 4 and #g.prints == 0, g.types())
    -- 取用遠處容器裡的東西，原版會先清掉佇列、排走路
    g = game()
    g.heavy()
    g.equip(g.item())
    g.env.luautils.haveToBeTransfered = function(p) g.env.ISTimedActionQueue.clear(p) g.add("ISWalkToTimedAction") return true end
    g.equip(g.item({ bag = true }))
    check("排的途中佇列被清掉重排：照原版", g.types() == "WalkToTimed>InventoryTransfer>EquipWeapon" and #g.prints == 0, g.types())
    g = game({ before = function(env) -- 清掉後排回一樣多，位置對得上但不是同一批
        local equip = env.ISInventoryPaneContextMenu.equipWeapon
        env.ISInventoryPaneContextMenu.equipWeapon = function(weapon, ...)
            if weapon.again then
                local item = env.getSpecificPlayer(0).primary
                env.ISTimedActionQueue.clear(env.getSpecificPlayer(0))
                env.ISTimedActionQueue.add(env.ISUnequipAction:new(env.getSpecificPlayer(0), item, 50))
                env.ISTimedActionQueue.add(env.ISEquipWeaponAction:new(env.getSpecificPlayer(0), { getName = function() return "other" end, isRequiresEquippedBothHands = no }, 50))
            end
            return equip(weapon, ...)
        end
    end })
    g.heavy()
    g.equip(g.item())
    g.equip(g.item({ again = true }))
    check("排的途中佇列換了一批：照它排的", countDrops(g) == 2 and #g.prints == 0, g.types())

    -- 和別的 MOD
    local function wrap(extra)
        local made
        made = game({ before = function(env)
            local equip = env.ISInventoryPaneContextMenu.equipWeapon
            env.ISInventoryPaneContextMenu.equipWeapon = function(...)
                local queue = env.ISTimedActionQueue.queues[made and made.player]
                local n = queue and #queue.queue or 0
                equip(...)
                if n > 0 then extra(env, env.ISTimedActionQueue.queues[made.player].queue, n, made) end
            end
        end })
        made.held = made.heavy()
        return made
    end
    for _, c in ipairs({
        { "只是包一層", 1, noop },
        { "在這次的放下前面插了動作", 2, function(env, q, n, m) table.insert(q, n + 1, env.OtherAction:new(m.player)) end },
        { "在這次的放下後面插了動作", 2, function(env, q, n, m) table.insert(q, n + 2, env.OtherAction:new(m.player)) end },
        { "在放下後面多排一個搬別件", 2, function(env, q, n, m) table.insert(q, n + 2, env.ISInventoryTransferAction:new(m.player, m.item(), m.bag, m.inv)) end },
        { "多排了兩個動作", 2, function(env, q, n, m) for _ = 1, 2 do table.insert(q, n + 2, env.OtherAction:new(m.player)) end end },
        { "最後多排了動作", 2, function(env, q, _, m) q[#q + 1] = env.OtherAction:new(m.player) end },
        { "中間那個不是搬動", 2, function(env, q, n, m) local a = env.OtherAction:new(m.player) a.item = q[#q].item table.insert(q, n + 2, a) end },
        { "最後那個不是裝備", 2, function(env, q, _, m) local a = env.OtherAction:new(m.player) a.item = q[#q].item q[#q] = a end },
        { "改裝備了別件", 2, function(_, q, _, m) q[#q].item = m.item() end },
        { "只排了放下、沒排裝備", 2, function(_, q) q[#q] = nil end },
        { "這次的放下改成帶原因的", 2, function(_, q, n) q[n + 1].reason = "drop" end },
        { "這次的放下已經開始", 2, function(_, q, n) q[n + 1].action = { isStarted = no } end },
        { "用 addAfter 在前面插了再拿起", 2, function(env, q, _, m) table.insert(q, 2, env.ISEquipHeavyItem:new(m.player, m.held)) end },
        { "把前面的放下拿掉", 1, function(_, q) table.remove(q, 1) end },
    }) do
        g = wrap(c[3])
        g.equip(g.item())
        g.equip(g.item())
        check("別的 MOD " .. c[1] .. (c[2] == 1 and "：放下一次" or "：照它排的"), countDrops(g) == c[2] and g.printed("turned itself off") == 0, g.types())
    end
    local cancelled = {}
    g = wrap(function(_, q, n) q[n + 1].forceCancel = function(a) cancelled[#cancelled + 1] = a end end)
    g.equip(g.item())
    g.equip(g.item())
    check("拿掉的那次放下收到一次取消通知", #cancelled == 1 and cancelled[1].item == g.held and countDrops(g) == 1, #cancelled)
    g = wrap(function(_, q, n) q[n + 1].forceCancel = function() error("boom") end end)
    g.equip(g.item())
    g.equip(g.item())
    check("取消通知出錯：佇列照樣只放下一次，記一行", countDrops(g) == 1 and g.printed("turned itself off") == 1, g.types())
    g = game({ before = function(env) -- 普通武器也先放下再換
        local equip = env.ISInventoryPaneContextMenu.equipWeapon
        env.ISInventoryPaneContextMenu.equipWeapon = function(...)
            local p = env.getSpecificPlayer(0)
            env.ISTimedActionQueue.add(env.ISUnequipAction:new(p, p.primary, 50))
            equip(...)
        end
    end })
    g.hold(g.item(), nil)
    g.equip(g.item())
    g.equip(g.item())
    check("別的 MOD 對普通武器也排放下：手上不是重物，不管", countDrops(g) == 2 and #g.prints == 0, g.types())
    g = game({ before = function(env)
        env.ISInventoryPaneContextMenu.equipWeapon = function(weapon)
            local q = env.ISTimedActionQueue.getTimedActionQueue(env.getSpecificPlayer(0)).queue
            q[#q + 1] = { Type = "OtherAction", item = env.getSpecificPlayer(0).primary }
            q[#q + 1] = { Type = "ISEquipWeaponAction", item = weapon }
        end
    end })
    held = g.heavy()
    g.queue()[1] = { Type = "ISUnequipAction", item = held }
    g.equip(g.item())
    check("別的 MOD 這次沒排放下，第一個是別的動作：不動", #g.queue() == 3 and #g.prints == 0, #g.queue())

    -- 原樣傳遞
    local seen, ok, err
    for _, busy in ipairs({ true, false }) do
        g = game({ before = function(env) env.ISInventoryPaneContextMenu.equipWeapon = function(...) seen = { n = select("#", ...), ... } return nil, "why", nil end end })
        if busy then g.heavy() g.add("OtherAction") end
        local weapon = g.item()
        local got = table.pack(g.menu.equipWeapon(weapon, true, false, 0, "on", nil))
        check("參數、三個回傳值含 nil 原樣傳遞" .. (busy and "（有事可管）" or "（沒事可管）"),
            seen.n == 6 and seen[1] == weapon and seen[2] == true and seen[3] == false and seen[4] == 0 and seen[5] == "on" and got.n == 3 and got[1] == nil and got[2] == "why", got.n)
        g = game({ before = function(env) env.ISInventoryPaneContextMenu.equipWeapon = function() end end })
        if busy then g.heavy() g.add("OtherAction") end
        check("　沒有回傳值就沒有", select("#", g.equip(g.item())) == 0 and #g.prints == 0)
        g = game({ before = function(env) env.ISInventoryPaneContextMenu.equipWeapon = function() error("theirs") end end })
        if busy then g.heavy() g.add("OtherAction") end
        ok, err = pcall(g.equip, g.item())
        check("　原函式拋的錯照樣往外拋", not ok and tostring(err):find("theirs", 1, true) ~= nil and #g.prints == 0)
    end
    g = game({ before = function(env) env.ISInventoryPaneContextMenu.equipWeapon = function() return "kept" end end })
    ok, err = pcall(g.menu.equipWeapon, g.item(), true, false, 3)
    check("沒有這個玩家：不出錯、不停用", ok and err == "kept" and #g.prints == 0, err)

    -- 自己出錯
    g = game()
    g.heavy()
    g.equip(g.item())
    local works = g.env.ISTimedActionQueue.isCurrentActionAddingOtherActions
    g.env.ISTimedActionQueue.queues[g.player].isCurrentActionAddingOtherActions = function()
        if debug.getinfo(2, "S").source:find("ISTimedActionQueue", 1, true) then return false end
        error("boom")
    end
    ok = pcall(g.equip, g.item())
    check("自己的判斷出錯：錯誤不外漏、記一行、照原版", ok and g.printed("turned itself off") == 1 and countDrops(g) == 2, g.types())
    g.env.ISTimedActionQueue.queues[g.player].isCurrentActionAddingOtherActions = works
    g.equip(g.item())
    check("出錯後整個 session 停用", countDrops(g) == 3 and #g.prints == 1, g.types())
    g = game({ before = function(env) env.ISInventoryPaneContextMenu.equipWeapon = function() return "kept" end end })
    g.env.getSpecificPlayer = function() error("no player") end
    ok, err = pcall(g.menu.equipWeapon, g.item(), true, false, 0)
    check("排之前的判斷出錯：錯誤不外漏、回傳值照舊、記一行", ok and err == "kept" and g.printed("turned itself off") == 1, err)

    -- 不裝
    g = newGame(src, { exists = true })
    check("有停用檔：不包裝、記一行", g.menu.equipWeapon == g.vanilla and g.printed("turned off by MDFX_EquipDropOnce_off.txt") == 1 and #g.prints == 1)
    check("停用檔名稱", g.asked == "MDFX_EquipDropOnce_off.txt", g.asked)
    g = newGame(src, {})
    check("看不出有沒有停用檔：不包裝、印 NOT installed", g.menu.equipWeapon == g.vanilla and g.printed("NOT installed") == 1)
    g = newGame(src, { before = function(env) env.getModStorage = function() error("no storage") end end })
    check("查停用檔拋錯：不包裝、印 NOT installed", g.menu.equipWeapon == g.vanilla and g.printed("NOT installed") == 1)
    for _, c in ipairs({
        { "ISInventoryPaneContextMenu 不在", function(env) env.ISInventoryPaneContextMenu = false end },
        { "equipWeapon 不在", function(env) env.ISInventoryPaneContextMenu.equipWeapon = false end },
        { "isForceDropHeavyItem 不在", function(env) env.isForceDropHeavyItem = false end },
        { "ISTimedActionQueue 不在", function(env) env.ISTimedActionQueue = false end },
        { "queues 不在", function(env) env.ISTimedActionQueue.queues = false end },
        { "isCurrentActionAddingOtherActions 不在", function(env) env.ISTimedActionQueue.isCurrentActionAddingOtherActions = false end },
    }) do
        ok, g = pcall(newGame, src, { exists = false, before = c[2] })
        check("形狀不符（" .. c[1] .. "）：不包裝、印 NOT installed", ok and g.printed("shape changed") == 1 and #g.prints == 1, ok or g)
    end
    g = game()
    local wrapped = g.menu.equipWeapon
    g.begin()
    g.load()
    g.begin()
    check("重複載入、再觸發都不重複包裝", wrapped ~= g.vanilla and g.menu.equipWeapon == wrapped)
    return checks, failures
end

local MUTANTS = {
    { "拿掉防重複載入", "if MDFX_EquipDropOnce then return end", "" },
    { "再觸發重複包裝", "    if installed then return end\n", "" },
    { "不看停用檔", "if not ok or isOff ~= false then", "if not ok then" },
    { "看不出停用檔也裝", "isOff ~= false", "isOff" },
    { "查停用檔拋錯也裝", "if not ok or isOff ~= false then", "if ok and isOff ~= false then" },
    { "拿掉查停用檔的 pcall", "pcall(function() return getModStorage():exists(OFF_FILE) end)", "true, getModStorage():exists(OFF_FILE)" },
    { "形狀檢查不看 ISInventoryPaneContextMenu", 'type(ISInventoryPaneContextMenu) ~= "table" or ', "" },
    { "形狀檢查不看 equipWeapon", 'type(ISInventoryPaneContextMenu.equipWeapon) ~= "function" or ', "" },
    { "形狀檢查不看 isForceDropHeavyItem", ' or type(isForceDropHeavyItem) ~= "function"', "" },
    { "形狀檢查不看 ISTimedActionQueue", 'type(ISTimedActionQueue) ~= "table" or ', "" },
    { "形狀檢查不看 queues", 'type(ISTimedActionQueue.queues) ~= "table"\n        or ', "" },
    { "形狀檢查不看插隊判斷", '\n        or type(ISTimedActionQueue.isCurrentActionAddingOtherActions) ~= "function"', "" },
    { "不管有沒有這個玩家", "player and player:getPrimaryHandItem()", "player:getPrimaryHandItem()" },
    { "裝備的就是手上那件也管", "held == weapon or ", "" },
    { "不是重物也管", " or not isForceDropHeavyItem(held)", "" },
    { "佇列空的也往下看", "    if n == 0 then return nil end\n", "" },
    { "沒有佇列時拋錯", "queue and #queue.queue or 0", "#queue.queue" },
    { "放下的是哪一件都算", " and action.item == held and action.reason", " and action.reason" },
    { "帶原因的離手也算", " and action.reason == nil", "" },
    { "別的動作也當放下", 'action.Type == "ISUnequipAction" and ', "" },
    { "插隊中也動", "    if seen.queue:isCurrentActionAddingOtherActions() then return end", "" },
    { "佇列換過也動", "    if list[n] ~= seen.last then return end\n", "" },
    { "這次排的第一個不是放下也動", "not isDrop(drop, held) or drop.action", "drop and drop.action" },
    { "已經開始的也拿掉", " or drop.action ~= nil", "" },
    { "最後不是裝備也動", 'equip.Type ~= "ISEquipWeaponAction" or ', "" },
    { "裝備的是別件也動", " or equip.item ~= seen.weapon", "" },
    { "中間不是搬動也動", 'list[n + 2].Type ~= "ISInventoryTransferAction" or ', "" },
    { "中間搬別件也動", " or list[n + 2].item ~= seen.weapon", "" },
    { "多排了動作也動", "    elseif #list ~= n + 2 then\n        return\n", "" },
    { "中間隔著搬動就不管", "if #list == n + 3 then", "if false then" },
    { "隔著裝備就不管", 'ISEquipWeaponAction = "item", ', "" },
    { "隔著搬動就不管", 'ISInventoryTransferAction = "item", ', "" },
    { "隔著加油就不管", ', ISTakeFuel = "petrolCan"', "" },
    { "沒見過的動作也跨過", "item == nil or ", "" },
    { "再拿起同一件也跨過", "item == held or ", "" },
    { "會再叫別的函式的也跨過", " or action.onCompleteFunc", "" },
    { "拿掉的是前一個", "table.remove(list, n + 1)", "table.remove(list, i)" },
    { "拿掉的是裝備", "table.remove(list, n + 1)", "table.remove(list, #list)" },
    { "不拿掉", "            table.remove(list, n + 1)\n", "" },
    { "不通知取消", "            drop:forceCancel()", "            --" },
    { "少傳一個參數", "equipWeapon(weapon, primary, twoHands, player, ...)", "equipWeapon(weapon, primary, twoHands, player)" },
    { "不回傳值", "        return ...\n", "" },
    { "只回傳第一個值", "        return ...\n", "        return (...)\n" },
    { "出錯後還是照做", "        if broken then return nil end\n", "" },
    { "拿掉判斷的 pcall", "local fine, result = pcall(fn, ...)", "local fine, result = true, fn(...)" },
    { "出錯不停用", "        broken = true\n", "" },
    { "每次都記", "    if told[key] then return end\n", "" },
}

local function mutate(src, from, to)
    local s, e = src:find(from, 1, true)
    if not s then return nil, "pattern not found: " .. from end
    if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
    return src:sub(1, s - 1) .. to .. src:sub(e + 1)
end

if arg and arg[1] == "--mutants" then
    local okBase, baseChecks, baseFailures = pcall(runSuite, SOURCE, true)
    if not okBase or baseFailures ~= 0 then
        print("BASELINE FAILED — " .. (okBase and (baseFailures .. "/" .. baseChecks .. " 項失敗") or tostring(baseChecks)))
        os.exit(1)
    end
    CLEAN = nil -- 突變只跑原版選單，省一半時間
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local src, why = mutate(SOURCE, m[2], m[3])
        if src and not load(src, "fix") then src, why = nil, "does not compile" end
        if not src then
            broken = broken + 1
            print("  BROKEN    " .. m[1] .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, src, true)
            if not ok then
                print("  KILLED    " .. m[1] .. "（套件拋錯：" .. tostring(checks) .. "）")
            elseif failures == 0 then
                survived = survived + 1
                print(string.format("  SURVIVED  %s（%d 項全綠）", m[1], checks))
            else
                print(string.format("  KILLED    %s（%d/%d 項轉紅）", m[1], failures, checks))
            end
        end
    end
    print(string.format("\n%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCE, false)
print(string.format("\n%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
