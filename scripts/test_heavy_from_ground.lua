-- MDFX_HeavyFromGround 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_heavy_from_ground.lua [--mutants]
--
-- 照載本機遊戲的原版 ISEquipHeavyItem.lua、ISTransferAction.lua、ISEquipWeaponAction.lua，搬動全部由原版函式做；
-- 物品、容器、格子照反編譯碼模擬：AddItem 遇到同編號就不加（ItemContainer.java:516-540）、DoRemoveItem 一律清掉容器、
-- 伺服器解析到的地上物品沒有容器、單人的在「地面」那一欄。
-- 驗證：對照組重現缺陷；從地上搬成功且物品不多不少；每一種拒絕都逐項不變；不在地上的和原版逐項相同；安裝端別與重複載入。

local S = dofile("scripts/_stub.lua")

local SOURCES = {
    heavy = S.vanilla("shared/TimedActions/ISEquipHeavyItem.lua"),
    transfer = S.vanilla("shared/TimedActions/ISTransferAction.lua"),
    equip = S.vanilla("shared/TimedActions/ISEquipWeaponAction.lua"),
    guard = S.readFile(S.GUARD),
    fix = S.readFile(S.SERVER_FIXES .. "MDFX_HeavyFromGround.lua"),
}

local function runSuite(srcs, check)
    local W

    local function container(kind, parent)
        local c = { _class = "ItemContainer", kind = kind, parent = parent, items = {} }
        W.containers[#W.containers + 1] = c
        function c:getType() return self.kind end
        function c:getParent() return self.parent end
        function c:contains(item)
            for _, it in ipairs(self.items) do if it == item then return true end end
            return false
        end
        function c:containsID(id)
            for _, it in ipairs(self.items) do if it.id == id then return true end end
            return false
        end
        function c:DoRemoveItem(item)
            for i, it in ipairs(self.items) do if it == item then table.remove(self.items, i) break end end
            item.container = nil
        end
        c.Remove = c.DoRemoveItem
        function c:AddItem(item)
            if self:containsID(item.id) then return nil end
            if item.container then item.container:DoRemoveItem(item) end
            item.container = self
            self.items[#self.items + 1] = item
            return item
        end
        return c
    end

    local function square(x, y)
        local sq = { _class = "IsoGridSquare", x = x, y = y, world = {}, walls = {}, allowed = true }
        W.squares[#W.squares + 1] = sq
        function sq:canReachTo(other)
            return math.abs(other.x - self.x) <= 1 and math.abs(other.y - self.y) <= 1 and not self.walls[other]
        end
        function sq:AddWorldInventoryItem(item)
            local w = { _class = "IsoWorldInventoryObject", square = self, item = item }
            function w:getSquare() return self.square end
            function w:getWorldObjectIndex()
                for i, o in ipairs(self.square and self.square.world or {}) do if o == self then return i - 1 end end
                return -1
            end
            self.world[#self.world + 1] = w
            item.worldItem, item.container = w, nil
            return item
        end
        function sq:transmitRemoveItemFromSquare(w)
            for i, o in ipairs(self.world) do if o == w then table.remove(self.world, i) break end end
        end
        function sq:removeWorldObject(w) self:transmitRemoveItemFromSquare(w) end
        return sq
    end

    local function newItem(kind, light)
        W.nextId = W.nextId + 1
        local it = { _class = "InventoryItem", id = W.nextId, kind = kind or "Base.IronOre", heavy = not light }
        function it:getID() return self.id end
        function it:getFullType() return self.kind end
        function it:getType() return self.kind end
        function it:getContainer() return self.container end
        function it:getWorldItem() return self.worldItem end
        function it:setWorldItem(w) self.worldItem = w end
        function it:isForceDropHeavyItem() return self.heavy end
        function it:getOutermostContainer()
            local c = self.container
            if c == nil or c.kind == "floor" then return nil end
            while c.bag and c.bag.container do c = c.bag.container end
            return c
        end
        return it
    end

    local function newBag(into)
        local bag = newItem("Base.Bag_Schoolbag", true)
        bag.inv = container("bag")
        bag.inv.bag = bag
        if into then into:AddItem(bag) end
        return bag.inv
    end

    local function newPlayer(sq)
        local p = { _class = "IsoPlayer", square = sq }
        p.inv = container("none", p)
        W.players[#W.players + 1] = p
        function p:getInventory() return self.inv end
        function p:getCurrentSquare() return self.square end
        function p:getVehicle() return self.vehicle end
        function p:getPrimaryHandItem() return self.primary end
        function p:getSecondaryHandItem() return self.secondary end
        function p:setPrimaryHandItem(i) self.primary = i end
        function p:setSecondaryHandItem(i) self.secondary = i end
        function p:removeFromHands(i)
            if self.primary == i then self.primary = nil end
            if self.secondary == i then self.secondary = nil end
            return true
        end
        function p:isTimedActionInstant() return false end
        return p
    end

    -- opts：sp＝單人；client＝多人客戶端；fix＝false 不載補丁；break_＝載補丁前先動手腳
    local function setup(opts)
        opts = opts or {}
        S.reset({ server = not opts.sp and not opts.client })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { nextId = 0, containers = {}, squares = {}, players = {}, init = {}, packets = {}, original = 0 }
        isClient = function() return opts.client == true end
        Events = { OnGameBoot = { Add = function() end }, OnInitGlobalModData = { Add = function(fn) W.init[#W.init + 1] = fn end } }
        require = function() end
        ISBaseObject = { derive = function(self, kind) return setmetatable({ Type = kind }, { __index = self }) end }
        ISBaseTimedAction = ISBaseObject:derive("ISBaseTimedAction")
        function ISBaseTimedAction.new(self, character)
            self.__index = self
            return setmetatable({ character = character }, self)
        end
        CharacterActionAnims, ItemTag, ISInventoryPage = {}, {}, {}
        SafeHouse = { isSafehouseAllowLoot = function(sq) return sq.allowed end }
        DesignationZoneAnimal = { removeItemFromGround = function() end }
        ItemContainer = { chainContainsContainingItem = function() return false end, new = function(kind) return container(kind) end }
        local function packet(name)
            return function(c, item) W.packets[#W.packets + 1] = { name = name, container = c, item = item } end
        end
        sendRemoveItemFromContainer, sendAddItemToContainer, sendEquip = packet("remove"), packet("add"), packet("equip")
        assert(load(srcs.transfer, "=ISTransferAction.lua"))()
        ISTransferAction.GetDropItemOffset = function() return 0.5, 0.5, 0 end
        assert(load(srcs.equip, "=ISEquipWeaponAction.lua"))()
        ISEquipHeavyItem = nil
        assert(load(srcs.heavy, "=ISEquipHeavyItem.lua"))()
        local body = ISEquipHeavyItem.complete
        ISEquipHeavyItem.complete = function(self) W.original = W.original + 1 return body(self) end
        if opts.before then opts.before() end
        if opts.fix ~= false then assert(load(srcs.fix, "=MDFX_HeavyFromGround.lua"))() end
        W.home, W.near, W.far = square(10, 10), square(11, 10), square(20, 10)
    end

    local function put(item, sq, sp)
        sq:AddWorldInventoryItem(item)
        if sp then
            W.floor = W.floor or container("floor")
            W.floor:AddItem(item) -- 物品欄「地面」那一欄
        end
        return item
    end
    local function hold(p, item)
        p.inv:AddItem(item)
        p.primary, p.secondary = item, item
        return item
    end
    local function run(action) return pcall(function() return action:complete() end) end

    -- 這件現在出現在幾個地方（每個容器與每一格；「地面」那一欄只是畫面，不算）
    local function count(item)
        local n = 0
        for _, c in ipairs(W.containers) do
            if c.kind ~= "floor" then
                for _, it in ipairs(c.items) do if it.id == item.id then n = n + 1 end end
            end
        end
        for _, sq in ipairs(W.squares) do
            for _, w in ipairs(sq.world) do if w.item.id == item.id then n = n + 1 end end
        end
        return n
    end
    local function dump()
        local ids, parts = {}, {}
        local function ref(o) return tostring(type(o) == "table" and (ids[o] or o.id) or o) end
        for i, c in ipairs(W.containers) do ids[c] = "c" .. i end
        for i, sq in ipairs(W.squares) do ids[sq] = "s" .. i end
        for i, p in ipairs(W.players) do ids[p] = "p" .. i end
        for i, c in ipairs(W.containers) do
            for _, it in ipairs(c.items) do parts[#parts + 1] = "c" .. i .. ":" .. it.id .. "@" .. ref(it.container) end
        end
        for i, sq in ipairs(W.squares) do
            for _, w in ipairs(sq.world) do parts[#parts + 1] = "s" .. i .. ":" .. w.item.id .. "/" .. tostring(w.item.worldItem == w) end
        end
        for i, p in ipairs(W.players) do parts[#parts + 1] = "p" .. i .. ":" .. ref(p.primary) .. "," .. ref(p.secondary) end
        for _, k in ipairs(W.packets) do parts[#parts + 1] = k.name .. ref(k.container) .. ref(k.item) end
        return table.concat(parts, " ")
    end
    local function packets(name)
        local n = 0
        for _, k in ipairs(W.packets) do if k.name == name then n = n + 1 end end
        return n
    end

    -- 0 對照組 ─────────────────────────────────────────────────────
    setup({ fix = false })
    local p = newPlayer(W.home)
    local old, ore = hold(p, newItem("Base.CopperOre")), put(newItem(), W.near)
    local ok = run(ISEquipHeavyItem:new(p, ore))
    check("0 原版伺服器：從地上搬報錯，東西還在地上、手上原本那件已經放下", not ok and count(ore) == 1 and p.primary == nil and #W.home.world == 1)
    setup({ sp = true, fix = false })
    p = newPlayer(W.home)
    ore = put(newItem(), W.near, true)
    ok = run(ISEquipHeavyItem:new(p, ore))
    check("0 原版單人：格子上那個沒有移除（之後「地面」欄更新會把手上的收回去）", ok and p.primary == ore and count(ore) == 2)

    -- 1 從地上搬 ───────────────────────────────────────────────────
    for _, side in ipairs({ { false, "伺服器" }, { true, "單人" } }) do
        local sp, name = side[1], side[2]
        for _, at in ipairs({ "near", "home" }) do
            setup({ sp = sp })
            p = newPlayer(W.home)
            ore = put(newItem(), W[at], sp)
            local ret
            ok, ret = run(ISEquipHeavyItem:new(p, ore))
            check("1 " .. name .. "／" .. at .. "：拿到兩手、在主背包、地上沒有了、全世界只有一件", ok and ret == true and p.primary == ore and p.secondary == ore
                and ore.container == p.inv and ore.worldItem == nil and count(ore) == 1 and #W[at].world == 0, dump())
            check("1 " .. name .. "／" .. at .. "：只通知加一件、一行診斷帶物品類型", packets("add") == 1 and packets("equip") == (sp and 0 or 1)
                and #S.prints == 1 and S.printed("picked Base.IronOre up from the ground") and S.printed("See docs/fixes.md MDFX_HeavyFromGround"), S.prints[1])
        end
        setup({ sp = sp })
        p = newPlayer(W.home)
        old, ore = hold(p, newItem("Base.CopperOre")), put(newItem(), W.near, sp)
        ok = run(ISEquipHeavyItem:new(p, ore))
        check("1 " .. name .. "：手上原本的重物放到腳下，兩件各一", ok and p.primary == ore and count(ore) == 1 and count(old) == 1
            and #W.home.world == 1 and W.home.world[1].item == old and old.container == nil, dump())
        ore = put(newItem(), W.near, sp)
        run(ISEquipHeavyItem:new(p, ore))
        check("1 " .. name .. "：第二次成功不再印", #S.prints == 1 and p.primary == ore)
    end

    for _, sp in ipairs({ false, true }) do
        setup({ sp = sp, before = function() ISTransferAction.transferItem = function() end end })
        p = newPlayer(W.home)
        old, ore = hold(p, newItem("Base.CopperOre")), put(newItem(), W.near, sp)
        local before, ret = dump(), nil
        ok, ret = run(ISEquipHeavyItem:new(p, ore))
        check("1 別的 MOD 讓 transferItem 不搬：不交給原函式、逐項不變、印一行" .. (sp and "（單人）" or "（伺服器）"),
            ok and ret == false and W.original == 0 and dump() == before and #S.prints == 1 and S.printed("ISTransferAction did not move it"), dump())
    end

    -- 2 拒絕：這個動作什麼都不動 ───────────────────────────────────
    -- change(p, ore, action) 在動作建立之後、完成之前動手；回傳別的動作就改用那個
    local function refused(name, why, change, opts)
        for _, sp in ipairs({ false, true }) do
            if not (opts and opts.mpOnly and sp) then
                setup({ sp = sp })
                local pl = newPlayer(W.home)
                hold(pl, newItem("Base.CopperOre"))
                local it = put(newItem(opts and opts.kind, opts and opts.light), W.near, sp)
                local action = ISEquipHeavyItem:new(pl, it)
                action = change(pl, it, action, sp) or action
                local before = dump()
                local o, r = run(action)
                check("2 " .. name .. (sp and "（單人）" or "（伺服器）") .. "：回 false、逐項不變、不呼叫原函式",
                    o and r == false and dump() == before and W.original == 0, tostring(r) .. " " .. dump() .. " / " .. before)
                run(action)
                check("2 " .. name .. "：印一行說明原因", #S.prints == 1 and S.printed(why) and not S.printed(".lua:"), table.concat(S.prints, " | "))
            end
        end
    end
    local function take(pl, it) -- 別的玩家先從地上拿走
        ISTransferAction:transferItem(pl, it, it.container or ItemContainer.new("floor"), pl.inv, nil)
        W.packets = {}
    end
    refused("被別的玩家拿走", "was taken or moved first", function(_, it) take(newPlayer(W.home), it) end)
    refused("被拿走後放進箱子", "was taken or moved first", function(_, it)
        local other = newPlayer(W.home)
        take(other, it)
        container("crate"):AddItem(it)
    end)
    refused("被拿走後放到別的地方", "was taken or moved first", function(_, it)
        local other = newPlayer(W.home)
        take(other, it)
        other.inv:DoRemoveItem(it)
        put(it, W.home)
    end)
    refused("世界物件已經不在格子上", "was taken or moved first", function(_, it) W.near.world = {} end)
    refused("世界物件還在格子上，但物品已經不認它", "was taken or moved first", function(_, it) it.worldItem = nil end)
    refused("從箱子搬、做到一半箱子沒了、東西掉到地上", "was taken or moved first", function(pl, it, _, sp)
        W.near.world, it.worldItem = {}, nil
        local crate = container("crate")
        crate:AddItem(it)
        local action = ISEquipHeavyItem:new(pl, it)
        crate:DoRemoveItem(it)
        put(it, W.near, sp)
        return action
    end)
    refused("還在地上，同時又在箱子裡（壞掉的狀態）", "was taken or moved first", function(_, it)
        local crate = container("crate")
        crate.items[1], it.container = it, crate
    end)
    refused("玩家所在的格子沒載入", "may not take it", function(pl) pl.square = nil end)
    refused("隔著牆", "may not take it", function() W.home.walls[W.near] = true end)
    refused("走遠了", "may not take it", function(pl) pl.square = W.far end)
    refused("在車上", "may not take it", function(pl) pl.vehicle = {} end)
    refused("不准拿東西的安全屋", "may not take it", function() W.near.allowed = false end)
    refused("不是重物", "may not take it", function() end, { light = true, kind = "Base.Hammer" })
    refused("背包已有同編號的物品", "same id", function(pl, it)
        local twin = newItem()
        twin.id = it.id
        pl.inv:AddItem(twin)
    end)
    refused("伺服器找不到那件", "no longer there", function(pl) return ISEquipHeavyItem:new(pl, nil) end)
    refused("剛從地上移走、還沒進任何容器", "no longer there", function(pl, it)
        W.near.world = {}
        it.worldItem, it.container = nil, nil
        return ISEquipHeavyItem:new(pl, it)
    end)
    refused("從箱子搬、已經在別的玩家身上", "another player is carrying it", function(pl, it)
        W.near.world = {}
        it.worldItem = nil
        container("crate"):AddItem(it)
        local action = ISEquipHeavyItem:new(pl, it)
        newPlayer(W.home).inv:AddItem(it)
        return action
    end)
    refused("從箱子搬、已經在別的玩家的袋子裡", "another player is carrying it", function(pl, it)
        W.near.world = {}
        it.worldItem = nil
        newBag(newPlayer(W.home).inv):AddItem(it)
        return ISEquipHeavyItem:new(pl, it)
    end)

    -- 3 兩個玩家同時搬同一塊 ───────────────────────────────────────
    setup()
    local a, b = newPlayer(W.home), newPlayer(W.near)
    ore = put(newItem(), W.near)
    local first, second = ISEquipHeavyItem:new(a, ore), ISEquipHeavyItem:new(b, ore)
    local _, r1 = run(first)
    local _, r2 = run(second)
    check("3 同一塊：先做完的拿到，另一個 false、兩手空", r1 == true and r2 == false and a.primary == ore and b.primary == nil and count(ore) == 1, dump())

    -- 4 不在地上的：和原版逐項相同 ─────────────────────────────────
    local function same(name, build)
        for _, sp in ipairs({ false, true }) do
            local out = {}
            for i, fix in ipairs({ false, true }) do
                setup({ sp = sp, fix = fix })
                local pl = newPlayer(W.home)
                hold(pl, newItem("Base.CopperOre"))
                local it = newItem()
                build(pl, it)
                local o, r = run(ISEquipHeavyItem:new(pl, it))
                out[i] = tostring(o) .. tostring(r) .. " " .. dump() .. " " .. W.original .. " " .. #S.prints
                if fix then check("4 " .. name .. (sp and "（單人）" or "（伺服器）") .. "：拿到、只有一件", o and r == true and pl.primary == it and count(it) == 1) end
            end
            check("4 " .. name .. (sp and "（單人）" or "（伺服器）") .. "：和原版逐項相同、不印", out[1] == out[2], out[2] .. " / " .. out[1])
        end
    end
    same("從主背包", function(pl, it) pl.inv:AddItem(it) end)
    same("從自己的袋子", function(pl, it) newBag(pl.inv):AddItem(it) end)
    same("從箱子", function(_, it) container("crate", { _class = "IsoObject" }):AddItem(it) end)
    same("在箱子裡、還留著已經移出格子的世界物件", function(_, it)
        put(it, W.near)
        W.near.world = {}
        container("crate", { _class = "IsoObject" }):AddItem(it)
    end)
    same("從地上的袋子", function(_, it)
        local bag = newBag()
        put(bag.bag, W.near)
        bag:AddItem(it)
    end)
    same("從別的玩家脫下來、丟在地上的袋子（袋子還記著原主）", function(_, it)
        local bag = newBag()
        bag.parent = newPlayer(W.home)
        put(bag.bag, W.near)
        bag:AddItem(it)
    end)
    local extra
    setup({ before = function()
        local new = ISEquipHeavyItem.new
        ISEquipHeavyItem.new = function(self, c, i, more) extra = more return new(self, c, i) end
    end })
    ISEquipHeavyItem:new(newPlayer(W.home), newItem(), 50)
    check("4 多給的參數原樣轉交", extra == 50)

    -- 5 安裝 ───────────────────────────────────────────────────────
    setup({ client = true, before = function() W.vanillaNew = ISEquipHeavyItem.new W.vanillaComplete = ISEquipHeavyItem.complete end })
    for _, fn in ipairs(W.init) do fn() end
    check("5 多人客戶端不包（new 的參數名要給引擎打包）", ISEquipHeavyItem.new == W.vanillaNew and ISEquipHeavyItem.complete == W.vanillaComplete and #S.prints == 0)
    for _, sp in ipairs({ false, true }) do
        setup({ sp = sp, before = function() W.vanillaNew = ISEquipHeavyItem.new end })
        local new, complete = ISEquipHeavyItem.new, ISEquipHeavyItem.complete
        check("5 載入當下就包好" .. (sp and "（單人）" or "（伺服器）"), new ~= W.vanillaNew)
        for _, fn in ipairs(W.init) do fn() end
        assert(load(srcs.fix, "=MDFX_HeavyFromGround.lua"))()
        check("5 重複載入不疊" .. (sp and "（單人）" or "（伺服器）"), ISEquipHeavyItem.new == new and ISEquipHeavyItem.complete == complete)
        local other = 0
        ISEquipHeavyItem.complete = function(self) other = other + 1 return true end
        for _, fn in ipairs(W.init) do fn() end
        ore = put(newItem(), W.near, sp)
        p = newPlayer(W.home)
        run(ISEquipHeavyItem:new(p, ore))
        check("5 後載 MOD 換掉 complete：復查後照樣先從地上撿起、再交給他" .. (sp and "（單人）" or "（伺服器）"), other == 1 and ore.container == p.inv and count(ore) == 1)
        setup({ sp = sp })
        local inner = ISEquipHeavyItem.complete
        ISEquipHeavyItem.complete = function(self) return inner(self) end
        for _, fn in ipairs(W.init) do fn() end
        ore = put(newItem(), W.near, sp)
        p = newPlayer(W.home)
        ok = run(ISEquipHeavyItem:new(p, ore))
        check("5 後載 MOD 包住 complete（守衛變兩層）：照樣拿到手上" .. (sp and "（單人）" or "（伺服器）"),
            ok and ISEquipHeavyItem.complete ~= inner and p.primary == ore and count(ore) == 1 and S.printCount("did not equip") == 0)
    end
    setup({ before = function() ISEquipHeavyItem.complete = nil end })
    check("5 形狀不符：不包、印 NOT installed", S.printCount("NOT installed") == 1 and rawget(ISEquipHeavyItem, "complete") == nil)
    setup({ before = function() ISEquipHeavyItem.complete = function() error("future vanilla problem") end end })
    p = newPlayer(W.home)
    p.inv:AddItem(newItem())
    local good, err = run(ISEquipHeavyItem:new(p, p.inv.items[1]))
    check("5 原函式的錯原樣外洩、不印", not good and tostring(err):find("future vanilla problem", 1, true) ~= nil and #S.prints == 0)
end

local F, G = "fix", "guard"
S.runMain(runSuite, SOURCES, {
    { name = "不載入修正", file = F, whole = true },
    { name = "不記地上的來源", file = F, from = "o.mdfxGround = worldObject(item)", to = "" },
    { name = "已移出格子的世界物件也算在地上", file = F, from = "o and o:getWorldObjectIndex() >= 0 and o or nil", to = "o" },
    { name = "不核對是不是同一個世界物件", file = F, from = "if worldObject(item) ~= onGround or ", to = "if " },
    { name = "只核對原本在地上的", file = F, from = "if worldObject(item) ~= onGround or ", to = "if onGround and worldObject(item) ~= onGround or " },
    { name = "同時在別的容器裡也搬", file = F, from = " or onGround and container and container:getType() ~= \"floor\" then", to = " then" },
    { name = "不看所在的格子有沒有載入", file = F, from = "not here or ", to = "" },
    { name = "丟在地上的袋子也算原主拿著", file = F, from = " and owner:getInventory() == outer", to = "" },
    { name = "不看是不是重物", file = F, from = "not isForceDropHeavyItem(item) or ", to = "" },
    { name = "不看在不在車上", file = F, from = "character:getVehicle() or ", to = "" },
    { name = "不看牆與距離", file = F, from = "not here:canReachTo(square)", to = "false" },
    { name = "不看安全屋", file = F, from = "not SafeHouse.isSafehouseAllowLoot(square, character)", to = "false" },
    { name = "不看同編號", file = F, from = "if inventory:containsID(item:getID()) then", to = "if false then" },
    { name = "不看有沒有容器", file = F, from = "if not container then", to = "if false then" },
    { name = "不看別人是不是拿著", file = F, from = "if carriedByOther(container, item, character) then", to = "if false then" },
    { name = "自己身上的也當成別人的", file = F, from = " and owner ~= character", to = "" },
    { name = "只看最近的容器", file = F, from = "item:getOutermostContainer() or container", to = "container" },
    { name = "拒絕時回 true", file = F, from = "    return false\nend\n\n-- 還在格子上", to = "    return true\nend\n\n-- 還在格子上" },
    { name = "不搬就交給原函式", file = F, from = "ISTransferAction:transferItem(character, item, container or ItemContainer.new(\"floor\", square, nil), inventory, nil)", to = "" },
    { name = "兩層時裡面那層又當成在地上", file = F, from = "self.mdfxGround = nil", to = "self.other = nil" },
    { name = "不確認有沒有搬進背包", file = F, from = "if item:getContainer() ~= inventory then", to = "if false then" },
    { name = "搬完不交給原函式", file = F, from = "vanilla does not.\")\n                return originals.complete(self)", to = "vanilla does not.\")\n                return true" },
    { name = "成功不印", file = F, from = "say(\"moved\", ", to = "(function() end)(\"moved\", " },
    { name = "拒絕不印", file = F, from = "say(why, ", to = "(function() end)(why, " },
    { name = "多給的參數丟掉", file = F, from = "originals.new(self, character, item, ...)", to = "originals.new(self, character, item)" },
    { name = "單人不裝", file = F, from = "    solo = true,\n", to = "" },
    { name = "多人客戶端也裝", file = G, from = "if type(isClient) ~= \"function\" or isClient() then return end", to = "" },
    { name = "不復查", file = G, from = "        Events.OnInitGlobalModData.Add(install)\n", to = "" },
    { name = "載入當下不裝", file = G, from = "or isClient() then return end\n    install()\n", to = "or isClient() then return end\n" },
})
