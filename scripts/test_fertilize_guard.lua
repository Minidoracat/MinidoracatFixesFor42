-- MDFX_FertilizeGuard（玩家端）＋ MDFX_FertilizeGuardServer（伺服器端）離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_fertilize_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 ISFertilizeAction.lua 與 ISFarmingMenu.lua；背包、作物、裝備與佇列是假的。
-- 驗證：對照組重現缺陷（nil 拋錯、空沙袋與鏟子被當肥料用掉、游標亮著卻排進 nil）；沒有肥料的不施不扣回 true；
-- 有肥料時和原版逐項相同；游標與點下去的條件；輪到時沒肥料的立刻接下一個、不送給伺服器；連點時同一袋只排一次「拿到手上」
-- （用原版的 ISTimedActionQueue 與 ISEquipWeaponAction:isValid 跑完整列）；安裝端別與別的 MOD 換過的選單。

local S = dofile("scripts/_stub.lua")

local CLIENT_FIX = (S.SERVER_FIXES:gsub("server/Fixes/$", "client/Fixes/")) .. "MDFX_FertilizeGuard.lua"
local MENU_FILE = "D:\\PZ\\media\\lua\\client\\Farming\\ISUI\\ISFarmingMenu.lua"
local SOURCES = {
    action = S.vanilla("shared/Farming/TimedActions/ISFertilizeAction.lua"),
    menu = S.vanilla("client/Farming/ISUI/ISFarmingMenu.lua"),
    queue = S.vanilla("client/TimedActions/ISTimedActionQueue.lua"),
    equip = S.vanilla("shared/TimedActions/ISEquipWeaponAction.lua"),
    guard = S.readFile(S.GUARD),
    server = S.readFile(S.SERVER_FIXES .. "MDFX_FertilizeGuardServer.lua"),
    client = S.readFile(CLIENT_FIX),
}

local function runSuite(srcs, check)
    local W

    -- tag：FERT／COMP／nil。放進背包時 container 才有值
    local function newItem(kind, tag, uses)
        local it = { kind = kind, tag = tag, uses = uses or 1 }
        function it:getID() return self end
        function it:getType() return self.kind end
        function it:getFullType() return "Base." .. self.kind end
        function it:getContainer() return self.container end
        function it:getWorldItem() return self.worldItem end
        function it:hasTag(t) return self.tag == t end
        function it:isBroken() return false end
        function it:getPourType() return nil end
        function it:getEquipSound() return nil end
        function it:IsInventoryContainer() return false end
        function it:getName() return self.kind end
        function it:isRequiresEquippedBothHands() return false end
        function it:canBeActivated() return false end
        function it:getCurrentUsesFloat() return 1 end
        function it:isForceDropHeavyItem() return false end
        function it:setJobType() end
        function it:setJobDelta() end
        function it:UseAndSync()
            self.uses = self.uses - 1
            if self.uses <= 0 and self.container then
                for i, o in ipairs(self.container.items) do if o == self then table.remove(self.container.items, i) break end end
                local owner = self.container.owner
                if owner and owner.primary == self then owner.primary = nil end
                self.container = nil
            end
        end
        return it
    end

    local function newPlayer(...)
        local p = {}
        p.queue = ISTimedActionQueue.getTimedActionQueue(p).queue
        local inv = { items = { ... } }
        for _, it in ipairs(inv.items) do it.container = inv end
        local function find(test)
            for _, it in ipairs(inv.items) do if test(it) then return it end end
            return nil
        end
        function inv:containsTypeRecurse(kind) return find(function(it) return it.kind == kind end) ~= nil end
        function inv:containsTagRecurse(tag) return find(function(it) return it.tag == tag end) ~= nil end
        function inv:first(kind) return find(function(it) return it.kind == kind end) end
        function inv:getItemWithID(id) return find(function(it) return it == id end) end
        function inv:Find() return nil end
        function inv:setDrawDirty() end
        p.inv, inv.owner = inv, p
        function p:getInventory() return inv end
        function p:getPrimaryHandItem() return self.primary end
        function p:getSecondaryHandItem() return self.secondary end
        function p:setPrimaryHandItem(it) self.primary = it end
        function p:setSecondaryHandItem(it) self.secondary = it end
        function p:getClothingItem_Back() return nil end
        function p:isEquippedClothing() return false end
        function p:getCurrentSquare() return nil end
        function p:reportEvent() end
        function p:getPlayerNum() return 0 end
        function p:getPerkLevel() return 3 end
        function p:playSound() return 0 end
        return p
    end

    -- opts：side＝server／sp／client；fix＝false 不載補丁；menuFile＝選單函式來自哪個檔
    local function setup(opts)
        opts = opts or {}
        local side = opts.side or "sp"
        S.reset({ server = side == "server" })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { init = {}, plants = {}, fertilized = {}, unsent = {}, starts = 0, equips = 0 }
        isClient = function() return side == "client" end
        Events = setmetatable({ OnInitGlobalModData = { Add = function(fn) W.init[#W.init + 1] = fn end } },
            { __index = function() return { Add = function() end } end })
        require = function() end
        ItemTag = { FERTILIZER = "FERT", COMPOST = "COMP", WEARABLE = "WEAR" }
        CharacterActionAnims, Perks, Metabolics = {}, {}, {}
        getText = function(k) return k end
        ISBaseTimedAction = {}
        function ISBaseTimedAction:derive(kind)
            local cls = setmetatable({ Type = kind }, { __index = self })
            cls.__index = cls
            return cls
        end
        function ISBaseTimedAction.new(self, character) return setmetatable({ character = character }, self) end
        function ISBaseTimedAction:begin()
            self.action = { setCustomRemoteTimedActionSync = function(_, on) self.unsent = on end }
            if W.live and self:isValid() then W.startNow(self) end -- 引擎當下就開始（IsoGameCharacter.java:5471-5476）
        end
        function ISBaseTimedAction:waitToStart() return false end
        function ISBaseTimedAction:isValidStart() return true end
        function ISBaseTimedAction:start() end
        function ISBaseTimedAction:isStarted() return self.started end
        function ISBaseTimedAction:forceCancel() end
        function ISBaseTimedAction:forceComplete() self.completed = true end
        function ISBaseTimedAction:perform() ISTimedActionQueue.getTimedActionQueue(self.character):onCompleted(self) end
        function ISBaseTimedAction:restoreWeaponType() end
        function ISBaseTimedAction:setActionAnim() W.starts = W.starts + 1 end
        function ISBaseTimedAction:setAnimVariable() end
        function ISBaseTimedAction:setOverrideHandModels() end
        SFarmingSystem = { instance = { getLuaObjectAt = function(_, x)
            return { fertilize = function(_, args) W.fertilized[#W.fertilized + 1] = x .. (args.compost and "compost" or "fertilizer") end }
        end } }
        CFarmingSystem = { instance = { getLuaObjectOnSquare = function(_, sq) return sq.plant end } }
        table.wipe = function(t) for k in pairs(t) do t[k] = nil end end
        DebugType = { Action = { warn = function() W.bugged = true end } }
        ISBaseObject = ISBaseTimedAction
        for _, name in ipairs({ "ClimbThroughWindow", "ClimbOverFence", "ClimbOverWall", "Climb", "ClimbDown", "CloseWindow", "OpenWindow", "ForceOpen" }) do
            _G[name .. "State"] = { instance = function() return name end }
        end
        assert(load(srcs.queue, "=ISTimedActionQueue.lua"))()
        assert(load(srcs.equip, "=ISEquipWeaponAction.lua"))()
        ISEquipWeaponAction.new = function(self, character, item, _, primary)
            local o = ISBaseTimedAction.new(self, character)
            o.item, o.primary = item, primary
            return o
        end
        local equipStart = ISEquipWeaponAction.start
        ISEquipWeaponAction.start = function(self) W.equips = W.equips + 1 return equipStart(self) end
        sendEquip = function() end
        getPlayerInventory = function() return { refreshBackpacks = function() end } end
        ISWorldObjectContextMenu = { equip = function(player, hand, kind) -- ISWorldObjectContextMenu.lua:2454-2482 的字串分支
            if not hand or hand.kind ~= kind then
                hand = player.inv:first(kind)
                if hand and hand.packed then ISTimedActionQueue.add(setmetatable({ Type = "ISInventoryTransferAction", character = player, item = hand, isValid = function() return true end, complete = function() hand.packed = nil end }, { __index = ISBaseTimedAction })) end
                if hand then ISTimedActionQueue.add(ISEquipWeaponAction:new(player, hand, 50, true)) end
            end
            return hand
        end }
        ISFarmingCursorMouse = { new = function(_, character, onSquare, isValid)
            return { character = character, onSquareSelected = onSquare, isValid = isValid }
        end }
        getCell = function() return { setDrag = function(_, c) W.drag = c end } end
        JoypadState = { players = { opts.joypad and {} or nil } }
        ISFertilizeAction = nil
        assert(load(srcs.action, "=ISFertilizeAction.lua"))()
        assert(load(srcs.menu, "=ISFarmingMenu.lua"))()
        ISFarmingMenu.walkToPlant = function() W.walks = (W.walks or 0) + 1 return true end
        ISFarmingMenu.isValidPlant = function(plant) return plant ~= nil end
        ISFarmingMenu.getPlantName = function() return "plant" end
        getFilenameOfClosure = function() return opts.menuFile or MENU_FILE end
        W.vanillaComplete, W.vanillaValid = ISFertilizeAction.complete, ISFarmingMenu.isFertilizeValid
        if opts.before then opts.before() end
        if opts.fix ~= false then
            assert(load(srcs.client, "=MDFX_FertilizeGuard.lua"))()
            assert(load(srcs.server, "=MDFX_FertilizeGuardServer.lua"))()
        end
    end
    local function complete(p, item, x)
        return pcall(function() return ISFertilizeAction:new(p, item, { x = x or 1, y = 1, z = 0 }, 100):complete() end)
    end
    local function skipped() return S.printCount("skipped a crop") end

    -- 0 對照組 ─────────────────────────────────────────────────────
    setup({ side = "server", fix = false })
    local ok = complete(newPlayer(), nil)
    check("0 原版：伺服器找不到肥料就拋錯", not ok)
    local shovel = newItem("Shovel")
    local p = newPlayer(shovel)
    ok = complete(p, shovel)
    check("0 原版：鏟子被當成化肥施下去、然後不見", ok and W.fertilized[1] == "1fertilizer" and #p.inv.items == 0)

    -- 1 完成那一刻 ─────────────────────────────────────────────────
    for _, side in ipairs({ "server", "sp" }) do
        local function skip(name, item, player, shown)
            setup({ side = side })
            local pl = player or newPlayer()
            local n = #pl.inv.items
            local o, r = complete(pl, item)
            check("1 " .. side .. " " .. name .. "：不施、不扣、回 true", o and r == true and #W.fertilized == 0 and #pl.inv.items == n, tostring(r))
            complete(pl, item)
            check("1 " .. side .. " " .. name .. "：印一行、寫是什麼", #S.prints == 1 and skipped() == 1 and S.printed("(item=" .. shown .. ")")
                and S.printed("See docs/fixes.md MDFX_FertilizeGuard") and not S.printed(".lua:"), S.prints[1])
        end
        skip("找不到物品", nil, nil, "none")
        skip("用完的化肥", newItem("Fertilizer", "FERT"), nil, "Base.Fertilizer")
        local sack, tool = newItem("EmptySandbag"), newItem("Shovel")
        skip("堆肥用完變成的空沙袋", sack, newPlayer(sack), "Base.EmptySandbag")
        skip("鏟子", tool, newPlayer(tool), "Base.Shovel")

        local function same(name, make, want)
            local out = {}
            for i, fix in ipairs({ false, true }) do
                setup({ side = side, fix = fix })
                local item = make()
                local pl = newPlayer(item)
                local o, r = complete(pl, item)
                out[i] = table.concat({ tostring(o), tostring(r), tostring(W.fertilized[1]), item.uses, #pl.inv.items, #S.prints }, ",")
            end
            check("1 " .. side .. " " .. name .. "：和原版逐項相同", out[1] == out[2] and out[2]:find(want, 1, true), out[1] .. " / " .. out[2])
        end
        same("化肥", function() return newItem("Fertilizer", "FERT", 8) end, "1fertilizer,7,1")
        same("最後一份化肥", function() return newItem("Fertilizer", "FERT", 1) end, "1fertilizer,0,0")
        same("堆肥", function() return newItem("CompostBag", "COMP", 4) end, "1compost,3,1")
        same("MOD 的肥料（只有標籤）", function() return newItem("SuperGrow", "FERT", 4) end, "1fertilizer,3,1")
        same("MOD 的堆肥（只有標籤）", function() return newItem("SuperRot", "COMP", 4) end, "1compost,3,1")
        same("MOD 拿掉標籤的化肥", function() return newItem("Fertilizer", nil, 4) end, "1fertilizer,3,1")
        same("MOD 拿掉標籤的堆肥袋", function() return newItem("CompostBag", nil, 4) end, "1fertilizer,3,1")

        setup({ side = side })
        local bag = newItem("Fertilizer", "FERT", 1)
        p = newPlayer(bag)
        local done = 0
        for x = 1, 3 do
            local o, r = complete(p, bag, x)
            if o and r == true then done = done + 1 end
        end
        check("1 " .. side .. " 剩一份排三株：只施第一株，三個都回 true", #W.fertilized == 1 and done == 3)
        setup({ side = side })
        local ground = newItem("Fertilizer", "FERT", 4)
        local index = 0
        ground.worldItem = { getWorldObjectIndex = function() return index end }
        ok = complete(newPlayer(), ground)
        check("1 " .. side .. " 地上的肥料：照原版", ok and #W.fertilized == 1 and #S.prints == 0)
        index = -1
        ok = complete(newPlayer(), ground)
        check("1 " .. side .. " 已經從地上移除、還留著參照的肥料：不施", ok and #W.fertilized == 1 and skipped() == 1)
    end

    -- 2 游標與點下去 ───────────────────────────────────────────────
    local function cursor(name, items, hand, lit, queued, opts)
        setup({ side = "client", fix = opts and opts.fix, joypad = opts and opts.joypad })
        local pl = newPlayer(table.unpack(items))
        pl.primary = hand
        ISFarmingMenu.cursor = { character = pl, sq = { plant = { x = 1, y = 1, z = 0 } } }
        check("2 " .. name .. "：游標" .. (lit and "亮" or "不亮"), ISFarmingMenu:isFertilizeValid() == lit)
        ISFarmingMenu:onFertilizeSquareSelected()
        local function sown()
            local n, last = 0, nil
            for _, a in ipairs(pl.queue) do if a.Type == "ISFertilizeAction" then n, last = n + 1, a.item end end
            return n, last
        end
        local n, viaCursor = sown()
        check("2 " .. name .. "：點游標" .. (queued and "排一個" or "不排、不走過去"), n == (queued and 1 or 0) and (queued or #pl.queue == 0) and (W.walks or 0) == (queued and 1 or 0))
        table.wipe(pl.queue)
        W.walks = 0
        ISFarmingMenu.onFertilize(nil, hand, { x = 1 }, {}, pl)
        check("2 " .. name .. "：點選單" .. (queued and "排一個、開游標" or "不排、不開游標"), sown() == (queued and 1 or 0) and (queued or #pl.queue == 0) and (W.drag ~= nil) == queued)
        return viaCursor, pl
    end
    local compost, fert, spade = newItem("CompostBag", "COMP", 4), newItem("Fertilizer", "FERT", 8), newItem("Shovel")
    cursor("原版：空手、只剩堆肥", { compost }, nil, true, true, { fix = false })
    check("2 原版：空手、只剩堆肥排進去的是 nil", ISFarmingMenu.cursor ~= nil and select(1, cursor("原版：再一次", { compost }, nil, true, true, { fix = false })) == nil)
    cursor("空手、只剩堆肥", { compost }, nil, false, false)
    cursor("拿鏟子、只剩堆肥", { compost, spade }, spade, false, false)
    cursor("什麼都沒有", {}, nil, false, false)
    check("2 空手、有化肥：拿到化肥", cursor("空手、有化肥", { fert }, nil, true, true) == fert)
    check("2 拿鏟子、有化肥與堆肥：拿到化肥", cursor("拿鏟子、有化肥與堆肥", { spade, compost, fert }, spade, true, true) == fert)
    cursor("手上就是堆肥、沒有化肥：用「堆肥」選項", { compost }, compost, false, false)
    local super = newItem("SuperGrow", "FERT", 4)
    check("2 手上是 MOD 的肥料：用它", cursor("手上是 MOD 的肥料", { super }, super, true, true) == super)
    cursor("MOD 的肥料在背包、沒拿在手上（原版也拿不到）", { super }, nil, false, false)
    setup({ side = "client" })
    p = newPlayer(super)
    p.primary = super
    ISFarmingMenu.onFertilize(nil, newItem("Fertilizer", "FERT"), { x = 1 }, {}, p)
    check("2 開選單之後那一袋用完了：原版會用開選單時那袋，不排", #p.queue == 0)
    -- 堆肥的兩個入口：選單開著時最後一袋用完、或 MOD 的堆肥只有標籤而沒拿在手上，原版會排進 nil
    local function composting(name, items, hand, want, fix)
        for _, entry in ipairs({ "onCompost", "onCompostSquareSelected" }) do
            setup({ side = "client", fix = fix })
            local pl = newPlayer(table.unpack(items))
            pl.primary = hand
            local sq = { plant = { x = 1, y = 1, z = 0 } }
            ISFarmingMenu.cursor = { character = pl, sq = sq }
            if entry == "onCompost" then ISFarmingMenu.onCompost(nil, hand, sq.plant, sq, pl) else ISFarmingMenu:onCompostSquareSelected() end
            local n, last = 0, nil
            for _, a in ipairs(pl.queue) do if a.Type == "ISFertilizeAction" then n, last = n + 1, a.item end end
            check("2 " .. name .. "／" .. entry, n == (want == nil and 0 or 1) and last == (want or nil) and (W.walks or 0) == n and (want ~= nil or W.drag == nil), n .. " " .. tostring(last))
        end
    end
    composting("原版：空手、沒有堆肥，排進 nil", {}, nil, false, false)
    composting("空手、沒有堆肥：不排、不走過去", {}, nil, nil)
    composting("拿鏟子、沒有堆肥：不排、不走過去", { spade }, spade, nil)
    composting("拿鏟子、有堆肥：拿到堆肥", { spade, compost }, spade, compost)
    local rot = newItem("SuperRot", "COMP", 4)
    composting("手上是 MOD 的堆肥：照原版用它", { rot }, rot, rot)
    composting("手上是化肥、沒有堆肥：不排、不走過去", { fert }, fert, nil)
    setup({ side = "client", joypad = true })
    p = newPlayer(fert)
    ISFarmingMenu.onFertilize(nil, nil, { x = 1 }, {}, p)
    check("2 手把：照原版只開游標", #p.queue == 0 and W.drag ~= nil)
    setup({ side = "client" })
    ISFarmingMenu.cursor = { character = newPlayer(fert), sq = {} }
    check("2 沒有作物的格子照原版不亮", ISFarmingMenu:isFertilizeValid() == false)
    ISFarmingMenu.cursor = nil
    local calm, lit = pcall(ISFarmingMenu.isFertilizeValid, ISFarmingMenu)
    check("2 沒有游標照原版不亮", calm and lit == false)

    -- 3 輪到時已經沒有肥料 ─────────────────────────────────────────
    for _, side in ipairs({ "client", "sp" }) do
        setup({ side = side })
        local a = ISFertilizeAction:new(newPlayer(), newItem("Fertilizer", "FERT"), {}, 100)
        a:begin()
        a:start()
        check("3 " .. side .. " 用完的化肥：不做動作、不送給伺服器、立刻做完", a.completed == true and a.unsent == true and W.starts == 0)
        local sack = newItem("EmptySandbag")
        a = ISFertilizeAction:new(newPlayer(sack), sack, {}, 100)
        a:begin()
        a:start()
        check("3 " .. side .. " 空沙袋：不做動作、立刻做完", a.completed == true and W.starts == 0)
        local good = newItem("Fertilizer", "FERT", 3)
        a = ISFertilizeAction:new(newPlayer(good), good, {}, 100)
        a:begin()
        a:start()
        check("3 " .. side .. " 有肥料：照原版", a.completed == nil and a.unsent == nil and W.starts == 1)
        a = ISFertilizeAction:new(newPlayer(), nil, {}, 100)
        a:begin()
        check("3 " .. side .. " 別的 MOD 排進 nil：照原版拋錯，不遮蔽", not pcall(a.start, a))
    end

    -- 袋子還沒拿到手上就連點 ──────────────────────────────────────
    -- 四個入口：右鍵選單與游標，施肥與堆肥
    local function click(pl, entry, x)
        local sq = { plant = { x = x, y = 1, z = 0 } }
        if entry == "onFertilize" or entry == "onCompost" then
            ISFarmingMenu[entry](nil, pl.primary, sq.plant, sq, pl)
        else
            ISFarmingMenu.cursor = { character = pl, sq = sq }
            ISFarmingMenu[entry](ISFarmingMenu)
        end
    end
    local function types(pl)
        local out = {}
        for i, a in ipairs(pl.queue) do out[i] = a.Type end
        return table.concat(out, " ")
    end
    -- 照 IsoGameCharacter.java:9190-9217 與 ISTimedActionQueue:tick 跑完整列：輪到時無效就整列清掉。
    -- 單人先 perform（下一個動作當場開始）才 complete；多人是伺服器先 complete，客戶端才 perform
    local function play(pl)
        local q = ISTimedActionQueue.getTimedActionQueue(pl)
        local function call(a, name, fn)
            local ok, err = pcall(fn, a)
            if not ok then W.bugged = name .. ": " .. tostring(err) end
        end
        for _ = 1, 80 do
            local a = q.queue[1]
            if W.bugged or not a then return q:resetQueue() end
            if not a:isValid() then W.bugged = true
            else
                if not a.started then W.startNow(a) end
                if W.mp and not a.unsent then call(a, "complete", (_G[a.Type] or a).complete) end
                call(a, "perform", a.perform)
                if not W.mp then call(a, "complete", a.complete) end
            end
        end
        error("queue never ends")
    end
    local function live(mp, fix)
        setup({ side = "sp", fix = fix })
        ISFertilizeAction.isValid = function() return true end
        W.live, W.mp = true, mp
        W.startNow = function(a)
            a.started = true
            local ok, err = pcall(a.start, a)
            if not ok then W.bugged = "start: " .. tostring(err) end
            if a.unsent then W.unsent[#W.unsent + 1] = a.Type end
        end
    end
    local function has(pl, tool)
        tool.container = pl.inv
        pl.inv.items[#pl.inv.items + 1] = tool
        return tool
    end
    local E, A = "ISEquipWeaponAction", "ISFertilizeAction"
    for _, kind in ipairs({ { "Fertilizer", "FERT", "onFertilize", "onFertilizeSquareSelected" }, { "CompostBag", "COMP", "onCompost", "onCompostSquareSelected" } }) do
        for _, second in ipairs({ kind[3], kind[4] }) do for _, mp in ipairs({ false, true }) do
            -- 在第一個動作做完之前連點三株，between 在第一株與第二株之間動手；最後排一個別的動作看它有沒有被取消
            local function round(fix, uses, between, packed)
                live(mp, fix)
                local item = newItem(kind[1], kind[2], uses)
                item.packed = packed
                local pl = newPlayer(item)
                W.player = pl
                click(pl, kind[3], 1)
                if between then between(pl) end
                click(pl, second, 2)
                click(pl, second, 3)
                local queued = types(pl)
                local after = setmetatable({ Type = "Other", character = pl, isValid = function() return true end }, { __index = ISBaseTimedAction })
                after.complete = function() W.after = true end
                ISTimedActionQueue.add(after)
                play(pl)
                return table.concat({ queued, #W.fertilized, W.equips, W.starts, tostring(W.bugged), tostring(W.after) }, ",")
            end
            local function other(primary)
                return function(pl)
                    W.tool = has(pl, newItem("Shovel"))
                    ISTimedActionQueue.add(ISEquipWeaponAction:new(pl, W.tool, 50, primary))
                end
            end
            local tag = "3 " .. (mp and "多人" or "單人") .. "連點 " .. second .. "："
            round(false, 1)
            check(tag .. "原版剩一份時，後面排好的動作全部取消", #W.fertilized == 1 and W.bugged and not W.after)
            local got = round(nil, 1)
            check(tag .. "剩一份時只施一株、用完的那袋沒有再拿到手上、後面的動作照做", #W.fertilized == 1 and not W.bugged and W.after == true and W.player.primary == nil, got)
            check(tag .. "剩一份時第三株的兩個動作不送給伺服器", W.unsent[#W.unsent] == A and W.unsent[#W.unsent - 1] == E and (not mp or #W.unsent == 4), table.concat(W.unsent, " "))
            got = round(nil, 1, other(false))
            check(tag .. "剩一份、中間副手拿別的：只施一株、副手拿著、後面照做", #W.fertilized == 1 and not W.bugged and W.after == true and W.player.secondary == W.tool and W.player.primary == nil, got)
            got = round(nil, 1, other(true))
            check(tag .. "剩一份、中間主手改拿別的：只施一株、主手還是那件、後面照做", #W.fertilized == 1 and not W.bugged and W.after == true and W.player.primary == W.tool, got)
            got = round(nil, 1, nil, true)
            check(tag .. "剩一份、袋子在背包裡：只施一株、後面照做", #W.fertilized == 1 and not W.bugged and W.after == true and W.player.primary == nil, got)
            for name, args in pairs({ ["夠用"] = { 8 }, ["夠用、中間副手拿別的"] = { 8, other(false) }, ["夠用、中間主手改拿別的"] = { 8, other(true) }, ["夠用、袋子在背包裡"] = { 8, nil, true } }) do
                local want = round(false, args[1], args[2], args[3])
                got = round(nil, args[1], args[2], args[3])
                check(tag .. name .. "：排的動作、次數、結果和原版逐項相同", got == want and #W.fertilized == 3 and W.after == true and #W.unsent == 0, got .. " / " .. want)
            end
            for _, fix in ipairs({ false, true }) do
                live(mp, fix)
                local item = newItem(kind[1], kind[2], 8)
                local pl = newPlayer(item)
                click(pl, kind[3], 1)
                table.remove(pl.inv.items, 1) -- 還有剩，但被放到別的箱子
                item.container = { setDrawDirty = function() end }
                play(pl)
                check(tag .. "袋子還有剩但不在身上：" .. (fix and "照" or "") .. "原版無效", W.bugged == true and #W.fertilized == 0, tostring(W.bugged))
            end
            live(mp)
            local item = newItem(kind[1], kind[2], 1)
            local pl = newPlayer(item)
            local mine = ISEquipWeaponAction:new(pl, item, 50, true)
            ISTimedActionQueue.add(mine)
            local equip, torch = ISWorldObjectContextMenu.equip, has(pl, newItem("Torch"))
            ISWorldObjectContextMenu.equip = function(...)
                ISTimedActionQueue.add(ISEquipWeaponAction:new(pl, torch, 50, false))
                return equip(...)
            end
            click(pl, second, 1)
            local extra, ours = pl.queue[2], pl.queue[3]
            check(tag .. "別人先排的、排的時候插進來拿別的東西的，都不動", rawget(mine, "start") == nil and extra ~= nil and extra.item == torch and rawget(extra, "start") == nil and ours ~= nil and rawget(ours, "start") ~= nil)
            play(pl)
            check(tag .. "插進來的手電筒照樣拿到副手", pl.secondary == torch and #W.fertilized == 1 and not W.bugged, tostring(W.bugged))
        end end
    end

    -- 4 安裝 ───────────────────────────────────────────────────────
    setup({ side = "client" })
    check("4 多人客戶端不包 complete", ISFertilizeAction.complete == W.vanillaComplete and #S.prints == 0)
    for _, side in ipairs({ "server", "sp" }) do
        setup({ side = side })
        local fns = { ISFertilizeAction.complete, ISFertilizeAction.start, ISFarmingMenu.isFertilizeValid, ISFarmingMenu.onFertilizeSquareSelected, ISFarmingMenu.onFertilize }
        assert(load(srcs.client, "=MDFX_FertilizeGuard.lua"))()
        assert(load(srcs.server, "=MDFX_FertilizeGuardServer.lua"))()
        for _, fn in ipairs(W.init) do fn() end
        local now = { ISFertilizeAction.complete, ISFertilizeAction.start, ISFarmingMenu.isFertilizeValid, ISFarmingMenu.onFertilizeSquareSelected, ISFarmingMenu.onFertilize }
        local same = fns[1] ~= W.vanillaComplete
        for i = 1, 5 do same = same and fns[i] == now[i] end
        check("4 " .. side .. " 載入就包好、重複載入不疊", same and #S.prints == 0, table.concat(S.prints, " | "))
    end
    for name, file in pairs({ ["在 mods 底下"] = "D:/x/mods/Foo/media/lua/client/Farming/ISUI/ISFarmingMenu.lua", ["別的檔名"] = "D:/PZ/media/lua/client/Foo.lua" }) do
        setup({ side = "client", menuFile = file })
        check("4 選單被別的 MOD 換掉（" .. name .. "）：不包選單、印一行", ISFarmingMenu.isFertilizeValid == W.vanillaValid and S.printCount("NOT installed") == 1)
    end
    setup({ side = "client", before = function() ISFarmingMenu = nil end })
    check("4 沒有選單：不炸、印一行", ISFarmingMenu == nil and S.printCount("NOT installed") == 1)
    setup({ side = "sp", before = function() ISFertilizeAction = nil end })
    check("4 沒有 ISFertilizeAction：不炸、兩支各印一行", S.printCount("NOT installed") == 2 and ISFertilizeAction == nil)
    setup({ side = "server", before = function() ISFertilizeAction.complete = function() error("future vanilla problem") end end })
    local err
    ok, err = complete(newPlayer(fert), fert)
    fert.container = nil
    check("4 原函式的錯原樣外洩", not ok and tostring(err):find("future vanilla problem", 1, true) ~= nil and #S.prints == 0)
end

local C, V, G = "client", "server", "guard"
S.runMain(runSuite, SOURCES, {
    { name = "不載入伺服器端", file = V, whole = true },
    { name = "不載入玩家端", file = C, whole = true },
    { name = "跳過時回 false（後面的會被取消）", file = V, from = "                return true\n", to = "                return false\n" },
    { name = "跳過不印", file = V, from = "MDFX_Guard.warnOnce(NAME .. \":skipped\", ", to = "(function() end)(1, " },
    { name = "單人不裝", file = V, from = "    solo = true,\n", to = "" },
    { name = "不看還在不在", file = G, from = "if item:getContainer() == nil and (onGround == nil or onGround:getWorldObjectIndex() == -1) then return false end", to = "" },
    { name = "地上的肥料也當成用完", file = G, from = " and (onGround == nil or onGround:getWorldObjectIndex() == -1)", to = "" },
    { name = "地上那件已經移除也當成還在", file = G, from = " or onGround:getWorldObjectIndex() == -1", to = "" },
    { name = "不認化肥標籤", file = G, from = "(kind == \"Fertilizer\" or item:hasTag(ItemTag.FERTILIZER))", to = "kind == \"Fertilizer\"" },
    { name = "不認堆肥標籤", file = G, from = "(kind == \"CompostBag\" or item:hasTag(ItemTag.COMPOST))", to = "kind == \"CompostBag\"" },
    { name = "不認化肥類型名", file = G, from = "kind == \"Fertilizer\" or ", to = "" },
    { name = "不認堆肥類型名", file = G, from = "kind == \"CompostBag\" or ", to = "" },
    { name = "堆肥選項也用化肥", file = G, from = "only ~= \"CompostBag\" and ", to = "" },
    { name = "施肥選項也用堆肥", file = G, from = "only ~= \"Fertilizer\" and ", to = "" },
    { name = "多人客戶端也包 complete", file = G, from = "if type(isClient) ~= \"function\" or isClient() then return end", to = "" },
    { name = "游標不加條件", file = C, from = "    return canUse(\"Fertilizer\", player, player:getPrimaryHandItem())\n", to = "    return true\n" },
    { name = "游標不先問原版", file = C, from = "    if not isValid(self) then return false end\n", to = "" },
    { name = "點游標不加條件", file = C, from = "if canUse(\"Fertilizer\", player, player:getPrimaryHandItem()) then queue", to = "if true then queue" },
    { name = "點選單不加條件", file = C, from = "if canUse(\"Fertilizer\", player, handItem) then", to = "if true then" },
    { name = "點選單看現在手上的", file = C, from = "if canUse(\"Fertilizer\", player, handItem) then", to = "if canUse(\"Fertilizer\", player, player:getPrimaryHandItem()) then" },
    { name = "堆肥游標不加條件", file = C, from = "if canUse(\"CompostBag\", player, player:getPrimaryHandItem()) then", to = "if true then" },
    { name = "堆肥選單不加條件", file = C, from = "if canUse(\"CompostBag\", player, handItem) then", to = "if true then" },
    { name = "不看身上的", file = C, from = "player:getInventory():containsTypeRecurse(kind) or ", to = "" },
    { name = "不看手上那件", file = C, from = " or MDFX_Guard.isFertilizer(handItem, kind)", to = "" },
    { name = "不分化肥與堆肥", file = C, from = "isFertilizer(handItem, kind)", to = "isFertilizer(handItem, nil)" },
    { name = "略過的照樣送給伺服器", file = C, from = "    self.action:setCustomRemoteTimedActionSync(true)\n", to = "" },
    { name = "沒肥料也做動作", file = C, from = "        if self.item and not MDFX_Guard.isFertilizer(self.item, nil) then return skip(self) end\n", to = "" },
    { name = "有肥料也直接做完", file = C, from = "if self.item and not MDFX_Guard.isFertilizer(self.item, nil) then", to = "if self.item then" },
    { name = "nil 也吞掉", file = C, from = "if self.item and not MDFX_Guard", to = "if not MDFX_Guard" },
    { name = "用完時不跳過拿到手上", file = C, from = "then skipWhenSpent(act) end", to = "then end" },
    { name = "別人先排的也改", file = C, from = "not old[act] and ", to = "" },
    { name = "插進來拿別的東西的也改", file = C, from = " and MDFX_Guard.isFertilizer(act.item, nil) then", to = " then" },
    { name = "拿到手上一律當有效", file = C, from = "return not left(self) or isValid(self)", to = "return true" },
    { name = "用完的還是算無效", file = C, from = "return not left(self) or isValid(self)", to = "return isValid(self)" },
    { name = "用完時照做原版的 start", file = C, from = "(left(self) and start or skip)", to = "start" },
    { name = "還有剩也跳過 start", file = C, from = "(left(self) and start or skip)", to = "skip" },
    { name = "用完時照做原版的 perform", file = C, from = "(left(self) and perform or ISBaseTimedAction.perform)", to = "perform" },
    { name = "用完時照做原版的 complete", file = C, from = "return not left(self) or complete(self)", to = "return complete(self)" },
    { name = "還有剩也不做 complete", file = C, from = "return not left(self) or complete(self)", to = "return true" },
    { name = "施肥游標沒接上", file = C, from = "queue(player, function() onSquare(self) end)", to = "onSquare(self)" },
    { name = "施肥選單沒接上", file = C, from = "queue(player, function() onFertilize(worldobjects, handItem, plant, sq, player) end)", to = "onFertilize(worldobjects, handItem, plant, sq, player)" },
    { name = "堆肥游標沒接上", file = C, from = "queue(player, function() onCompostSquare(self) end)", to = "onCompostSquare(self)" },
    { name = "堆肥選單沒接上", file = C, from = "queue(player, function() onCompost(worldobjects, handItem, plant, sq, player) end)", to = "onCompost(worldobjects, handItem, plant, sq, player)" },
    { name = "start 重複包", file = C, from = "elseif action[NAME] ~= action.start then", to = "else" },
    { name = "選單重複包", file = C, from = "if type(menu) == \"table\" and menu[NAME] ~= nil and menu[NAME] == menu.onFertilize then return end\n", to = "" },
    { name = "不排除 mods 底下的檔", file = C, from = " and not string.find(path, \"/mods/\", 1, true)", to = "" },
    { name = "不比對檔名", file = C, from = "string.sub(path, -#VANILLA_FILE) == VANILLA_FILE and ", to = "" },
})
