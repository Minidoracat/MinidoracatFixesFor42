-- MDFX_MilkAnimalGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_milk_animal_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 ISMilkAnimal.lua，擠奶、受驚、結束全部由原版函式做；容器、物品欄、動物照反編譯碼模擬：
-- isAvailableFluidContainer 不看滿不滿（InventoryItem.java:5490）、canAddFluid／addFluid（FluidContainer.java:898-945）、
-- milkAnimal 每下最多 0.1 L、沒加進去也給經驗（IsoAnimal.java:1814-1851）。
-- 驗證：對照組重現缺陷；驗收表每一列（單人、伺服器）；四個條件；受驚灑哪一桶；奶量守恆、經驗不重複；
-- 桶子不是流體容器時照舊結束；官方修好、別的 MOD 換掉或包住時不插手；安裝端別與重複載入。

local S = dofile("scripts/_stub.lua")

local VANILLA = "shared/TimedActions/Animals/ISMilkAnimal.lua"
local SOURCES = {
    vanilla = S.vanilla(VANILLA),
    guard = S.readFile(S.GUARD),
    fix = S.readFile(S.SERVER_FIXES .. "MDFX_MilkAnimalGuard.lua"),
}

local JAR, POT, BUCKET = "Base.EmptyJar", "Base.Pot", "Base.BucketEmpty"
local CAPACITY = { [JAR] = 1.0, [POT] = 1.5, [BUCKET] = 10.0 }

local function near(a, b) return math.abs(a - b) < 1e-3 end

local function runSuite(srcs, check)
    local W

    local function list(t)
        return { size = function() return #t end, get = function(_, i) return t[i + 1] end }
    end

    -- ── 流體 ──
    local fluids = {}
    for _, name in ipairs({ "CowMilk", "SheepMilk", "Water", "Petrol" }) do fluids[name] = { name = name } end
    local function blend(a, b) return a == b or (a.name ~= "Petrol" and b.name ~= "Petrol") end

    local function container(capacity, contents)
        local c = { capacity = capacity, fluids = {}, canEmpty = true }
        for name, amount in pairs(contents or {}) do c.fluids[#c.fluids + 1] = { fluid = fluids[name], amount = amount } end
        -- 引擎把差不到 0.001 的貼齊成滿的，牛少多少也照貼齊後的量算（FluidContainer.java:604-605、IsoAnimal.java:1826-1834）
        function c:getAmount()
            local n = 0
            for _, f in ipairs(self.fluids) do n = n + f.amount end
            return self.capacity - n < 1e-3 and self.capacity or n
        end
        function c:isEmpty() return self:getAmount() == 0 end
        function c:isFull() return math.abs(self:getAmount() - self.capacity) < 1e-4 end
        function c:primary()
            local top
            for _, f in ipairs(self.fluids) do if not top or f.amount > top.amount then top = f end end
            return top.fluid
        end
        function c:canPlayerEmpty() return not self.multiTile and self.canEmpty end
        function c:isPureFluid(fluid) return #self.fluids == 1 and self.fluids[1].fluid == fluid end
        function c:canAddFluid(fluid)
            if self.inputLocked or not self.canEmpty then return false end
            for _, f in ipairs(self.fluids) do if not blend(f.fluid, fluid) then return false end end
            return self.only == nil or self.only == fluid.name
        end
        function c:addFluid(name, amount)
            local fluid = fluids[name]
            if not self:canAddFluid(fluid) then return end
            amount = math.min(amount, self.capacity - self:getAmount())
            for _, f in ipairs(self.fluids) do
                if f.fluid == fluid then f.amount = f.amount + amount return end
            end
            self.fluids[#self.fluids + 1] = { fluid = fluid, amount = amount }
        end
        function c:removeFluid()
            W.spilled[#W.spilled + 1] = { container = self, amount = self:getAmount() }
            self.fluids = {}
        end
        return c
    end

    local function item(kind, contents, extra)
        local it = { kind = kind, fc = container(CAPACITY[kind] or 1, contents), synced = 0, delta = 1 }
        for k, v in pairs(extra or {}) do it.fc[k] = v end
        function it:getFullType() return self.kind end
        function it:getFluidContainer() return self.fc end
        function it:setJobDelta(v) self.delta = v end
        function it:setJobType() end
        function it:sendSyncEntity() self.synced, W.synced = self.synced + 1, W.synced + 1 end
        function it:available(milk)
            local c = self.fc
            return c ~= nil and (c:isEmpty() or c:primary().name:lower() == tostring(milk):lower())
        end
        return it
    end
    local function milkOf(it)
        for _, f in ipairs(it.fc.fluids) do if f.fluid.name == W.milkType then return f.amount end end
        return 0
    end

    -- ── 世界 ──
    -- opts：sp＝單人；client＝多人客戶端；fix＝false 不載補丁；before＝載補丁前先動手腳
    local function setup(opts)
        opts = opts or {}
        S.reset({ server = not opts.sp and not opts.client })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { init = {}, spilled = {}, synced = 0, milkType = opts.milkType or "CowMilk" }
        isClient = function() return opts.client == true end
        Events = { OnGameBoot = { Add = function() end }, OnInitGlobalModData = { Add = function(fn) W.init[#W.init + 1] = fn end } }
        require = function() end
        getFilenameOfClosure = function(fn) return (debug.getinfo(fn, "S").source:gsub("^@", "")) end
        Perks = { Husbandry = "Husbandry" }
        ZombRand = function(a) return a end
        getSquare = function() return W.square end
        sendRemoveItemFromContainer = function() end
        sendServerCommandV = function() end
        emulateAnimEvent = function() end
        Fluid = { Get = function(name) return fluids[name] end }
        ISBaseTimedAction = { stop = function() end, perform = function() end }
        function ISBaseTimedAction:derive(kind) return setmetatable({ Type = kind }, { __index = self }) end
        function ISBaseTimedAction.new(self, character)
            self.__index = self
            return setmetatable({ character = character }, self)
        end
        assert(load(opts.vanilla or srcs.vanilla, "@D:\\Games\\ProjectZomboid\\media\\lua\\shared\\TimedActions\\Animals\\ISMilkAnimal.lua"))()
        if opts.before then opts.before() end
        if opts.fix ~= false then assert(load(srcs.fix, "@C:/Zomboid/mods/Fixes/42/media/lua/server/Fixes/MDFX_MilkAnimalGuard.lua"))() end

        W.square = { ground = {}, getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end }
        function W.square:AddWorldInventoryItem(it) self.ground[#self.ground + 1] = it end

        local inv = { items = {} }
        function inv:getAvailableFluidContainer(milk)
            local out = {}
            for _, it in ipairs(self.items) do if it:available(milk) then out[#out + 1] = it end end
            return list(out)
        end
        function inv:getFirstAvailableFluidContainer(milk)
            local l = self:getAvailableFluidContainer(milk)
            return l:get(0)
        end
        function inv:getItemsFromFullType(kind)
            local out = {}
            for _, it in ipairs(self.items) do if it.kind == kind then out[#out + 1] = it end end
            return list(out)
        end
        function inv:Remove(it) for i, v in ipairs(self.items) do if v == it then table.remove(self.items, i) return end end end
        function inv:setDrawDirty() end
        W.inv = inv

        local p = { free = opts.free or 100, xp = 0 }
        function p:getInventory() return inv end
        function p:hasFullInventory() return self.free <= 0 end
        function p:getPerkLevel() return 0 end
        function p:setVariable() end
        W.player = p

        local data = { milk = opts.milk or 30 }
        function data:getMilkQuantity() return self.milk end
        function data:getBreed() return { getMilkType = function() return W.milkType end } end
        local a = { data = data, stress = opts.stress or 0, fled = 0, calls = 0, wasted = 0 }
        function a:getData() return self.data end
        function a:getStress() W.judged = (W.judged or 0) + 1 return self.stress end
        function a:changeStress(v) self.stress = self.stress + v end
        function a:getAcceptanceLevel() return 0 end
        function a:getDZone() return nil end
        function a:getSquare() return W.square end
        function a:fleeTo() self.fled = self.fled + 1 end
        function a:playStressedSound() end
        function a:getMilkAnimPreset() return "Cow" end
        function a:getBehavior() return { setBlockMovement = function() end } end
        function a:milkAnimal(chr, bucket)
            local qty = math.min(0.1, chr.free)
            if self.data.milk < qty or bucket.fc:isFull() or qty <= 0 then return nil end
            local before = bucket.fc:getAmount()
            bucket.fc:addFluid(W.milkType, qty)
            local got = bucket.fc:getAmount() - before
            self.data.milk, self.calls, chr.xp = self.data.milk - got, self.calls + 1, chr.xp + 1
            if got <= 0 then self.wasted = self.wasted + 1 end
            return bucket
        end
        W.cow = a
    end
    local function give(...)
        for _, it in ipairs({ ... }) do W.inv.items[#W.inv.items + 1] = it end
        return ...
    end

    -- entry：wheel＝圓形選單與動物面板（第一個可用的，全部）；menu＝右鍵「全部」（沒有桶子）；給物品＝右鍵指定那一個
    local function start(entry, sp)
        local bucket, all = entry, false
        if entry == "wheel" then bucket, all = W.inv:getFirstAvailableFluidContainer(W.milkType), true end
        if entry == "menu" then bucket, all = nil, true end
        local action = ISMilkAnimal:new(W.player, W.cow, bucket, true, all)
        W.ended, W.badEnd = 0, 0
        action.action = { forceStop = function() W.ended = W.ended + 1 if not sp then W.badEnd = W.badEnd + 1 end end }
        if not sp then action.netAction = { forceComplete = function() W.ended = W.ended + 1 end } end
        return action
    end
    local function drive(action, each)
        for i = 1, 400 do
            if each then each(i, action) end
            local calls, xp, synced = W.cow.calls, W.player.xp, W.synced
            local ok, err = pcall(action.milk, action)
            if not ok then return false, err end
            if W.cow.calls - calls > 1 or W.player.xp - xp > 1 or W.synced - synced > 1 then return false, "第 " .. i .. " 下擠了不只一次" end
            if W.ended > 0 then return true end
        end
        return false, "沒有停下來"
    end
    local function amounts(items)
        local out = {}
        for i, it in ipairs(items) do out[i] = string.format("%.2f", milkOf(it)) end
        return table.concat(out, " ")
    end
    -- 牛少的奶＝容器多的奶＋灑掉的奶；每一下都有奶進去才給一次經驗
    local function conserved(items, before, milkBefore)
        local gained = 0
        for i, it in ipairs(items) do gained = gained + milkOf(it) - before[i] end
        for _, s in ipairs(W.spilled) do gained = gained + s.amount end
        return near(milkBefore - W.cow.data.milk, gained) and W.player.xp == W.cow.calls and W.cow.wasted == 0
    end

    local SIDES = { { false, "伺服器" }, { true, "單人" } }

    -- 一案：make() 回物品、entry 是入口（或第幾件）、expect 是每件結束時的奶
    local function case(name, make, entries, expect, opts)
        for _, side in ipairs(SIDES) do
            for _, entry in ipairs(entries) do
                local o = { sp = side[1] }
                for k, v in pairs(opts or {}) do o[k] = v end
                setup(o)
                local items = make()
                give(table.unpack(items))
                local before, milkBefore = {}, W.cow.data.milk
                for i, it in ipairs(items) do before[i] = milkOf(it) end
                local action = start(type(entry) == "number" and items[entry] or entry, side[1])
                local ok, err = drive(action)
                local label = string.format("%s／%s／%s", name, side[2], tostring(entry))
                check(label .. "：裝的量", ok and amounts(items) == expect, tostring(err) .. " " .. amounts(items))
                check(label .. "：只用該端的方式結束一次", W.ended == 1 and W.badEnd == 0)
                if not (opts and opts.fix == false) then
                    check(label .. "：奶量守恆、經驗不重複、沒有空擠", conserved(items, before, milkBefore), W.cow.data.milk .. " " .. W.player.xp .. " " .. W.cow.calls)
                end
                if opts and opts.also then opts.also(label, items, action) end
            end
        end
    end
    local function jars(...)
        local out = {}
        for i, v in ipairs({ ... }) do out[i] = type(v) == "table" and v or item(v) end
        return out
    end

    -- 0 對照組：原版的樣子 ─────────────────────────────────────────
    local VAN = { fix = false }
    case("0 原版 罐罐鍋桶", function() return jars(JAR, JAR, POT, BUCKET) end, { "wheel", "menu" }, "1.00 1.00 0.00 0.00", VAN)
    case("0 原版 鍋罐罐", function() return jars(POT, JAR, JAR) end, { "wheel" }, "1.50 0.00 0.00", VAN)
    case("0 原版 滿罐空鍋", function() return jars(item(JAR, { CowMilk = 1 }), POT) end, { "wheel", "menu" }, "1.00 0.00", VAN)
    case("0 原版 第二罐有水", function() return jars(item(JAR, { CowMilk = 0.8 }), item(JAR, { Water = 0.5 }), POT) end, { "wheel" }, "1.00 0.50 0.00", VAN)
    setup({ fix = false, stress = 50 })
    give(item(JAR))
    check("0 原版：右鍵「全部」第一下就受驚會拋錯", not pcall(ISMilkAnimal.milk, start("menu")))
    setup({ fix = false })
    local broken = item(JAR)
    broken.fc = nil
    check("0 原版：桶子不是流體容器會拋錯", not pcall(ISMilkAnimal.milk, start(broken)))

    -- 1 驗收表 ─────────────────────────────────────────────────────
    case("1 罐罐鍋桶", function() return jars(JAR, JAR, POT, BUCKET) end, { "wheel", "menu" }, "1.00 1.00 1.50 10.00", { also = function(label, items, action)
        check(label .. "：每一桶裝完都清掉進度條、都有同步", items[1].delta == 0 and items[2].delta == 0 and items[3].delta == 0 and items[4].delta == 0
            and items[1].synced == 10 and items[3].synced == 15)
        check(label .. "：只印一行診斷，帶類型、不帶原版檔名行號", S.printCount("[MinidoracatFixes]") == 1 and S.printed("Base.Pot") and not S.printed(".lua:"), S.prints[1])
        check(label .. "：每一下只判一次受驚", W.judged == W.cow.calls + 1, tostring(W.judged))
        check(label .. "：動作上不留記號", rawget(action, "mdfxMilk") == nil)
    end })
    case("1 鍋罐罐", function() return jars(POT, JAR, JAR) end, { "wheel" }, "1.50 1.00 1.00")
    case("1 滿罐空鍋", function() return jars(item(JAR, { CowMilk = 1 }), POT) end, { "wheel", "menu" }, "1.00 1.50")
    case("1 第二罐有水", function() return jars(item(JAR, { CowMilk = 0.8 }), item(JAR, { Water = 0.5 }), POT) end, { "wheel" }, "1.00 0.00 1.50", { also = function(label, items)
        check(label .. "：水罐原樣", near(items[2].fc:getAmount(), 0.5) and #items[2].fc.fluids == 1)
    end })
    case("1 只剩水罐", function() return jars(item(JAR, { CowMilk = 0.8 }), item(JAR, { Water = 0.5 })) end, { "wheel", "menu", 1 }, "1.00 0.00", { also = function(label, items)
        check(label .. "：停下、水罐原樣、印一行", near(items[2].fc:getAmount(), 0.5) and #S.prints == 1 and S.printed("milking stopped") and S.printed(JAR) and not S.printed(".lua:"))
    end })
    case("1 指定第一罐", function() return jars(JAR, JAR, POT) end, { 1 }, "1.00 1.00 0.00", { also = function(label)
        check(label .. "：原版自己挑得對就不印", #S.prints == 0)
    end })
    case("1 指定第一罐、第二罐有水", function() return jars(JAR, item(JAR, { Water = 0.5 }), JAR, POT) end, { 1 }, "1.00 0.00 1.00 0.00")
    case("1 鍋裡已經有半鍋奶", function() return jars(item(JAR, { CowMilk = 1 }), item(POT, { CowMilk = 0.5 })) end, { "wheel", "menu" }, "1.00 1.50")
    case("1 一開始的那罐就混了水：照原版裝滿它，再換鍋", function() return jars(item(JAR, { CowMilk = 0.5, Water = 0.2 }), POT) end, { "wheel" }, "0.80 1.50")
    case("1 指定第二罐、奶只夠一罐", function() return jars(JAR, JAR) end, { 2 }, "0.00 1.00", { milk = 1.05 })
    case("1 全滿", function() return jars(item(JAR, { CowMilk = 1 }), item(POT, { CowMilk = 1.5 })) end, { "wheel", "menu" }, "1.00 1.50", { also = function(label)
        check(label .. "：牛的奶不變、沒有經驗、不印", W.cow.data.milk == 30 and W.player.xp == 0 and #S.prints == 0)
    end })
    case("1 什麼都沒有", function() return {} end, { "menu" }, "")
    case("1 先同款再別種", function() return jars(item(JAR, { CowMilk = 1 }), POT, BUCKET, POT) end, { "wheel" }, "1.00 1.50 0.20 1.50", { milk = 3.25 })
    case("1 牛的奶先擠完", function() return jars(JAR, POT, BUCKET) end, { "wheel", "menu" }, "1.00 1.00 0.00", { milk = 2.05 })
    case("1 換桶當下剛好沒奶", function() return jars(JAR, POT) end, { "wheel" }, "1.00 0.00", { milk = 1.05, also = function(label)
        check(label .. "：不印", #S.prints == 0)
    end })
    case("1 貼齊成滿的那一下多扣一點、剩的不夠一下", function() return jars(item(JAR, { CowMilk = 0.8995 }), POT) end, { "wheel" }, "1.00 0.00", { milk = 0.20025, also = function(label)
        check(label .. "：只擠一下", W.cow.calls == 1 and W.player.xp == 1 and math.abs(W.cow.data.milk - 0.09975) < 1e-6 and #S.prints == 0, tostring(W.cow.data.milk))
    end })
    case("1 羊奶", function() return jars(item(JAR, { SheepMilk = 0.5 }), item(JAR, { CowMilk = 0.5 }), POT) end, { "wheel" }, "1.00 0.00 1.50", { milkType = "SheepMilk", also = function(label, items)
        check(label .. "：牛奶罐原樣", near(items[2].fc:getAmount(), 0.5))
    end })

    -- 2 四個條件：前一罐滿了之後，不合格的跳過、裝進後面的鍋 ─────────
    for _, c in ipairs({
        { "滿的別種", item, POT, { CowMilk = 1.5 } },
        { "鎖住不能加", item, POT, nil, { inputLocked = true } },
        { "沒開封（不能倒出）", item, POT, nil, { canEmpty = false } },
        { "多格搬運物", item, POT, nil, { multiTile = true } },
        { "只准裝水", item, POT, nil, { only = "Water" } },
        { "奶多於水的混合", item, POT, { CowMilk = 0.6, Water = 0.2 } },
        { "同款裝了汽油", item, JAR, { Petrol = 0.3 } },
        { "同款只准裝水", item, JAR, nil, { only = "Water" } },
        { "同款鎖住", item, JAR, nil, { inputLocked = true } },
        { "同款是多格搬運物", item, JAR, nil, { multiTile = true } },
    }) do
        local odd
        for _, side in ipairs(SIDES) do
            setup({ sp = side[1] })
            odd = item(c[3], c[4], c[5])
            local jar, bucket = item(JAR), item(BUCKET)
            give(jar, odd, bucket)
            local before = odd.fc:getAmount()
            local ok, err = drive(start("wheel", side[1]))
            check("2 " .. c[1] .. "／" .. side[2] .. "：跳過，裝進桶子", ok and near(odd.fc:getAmount(), before) and near(milkOf(jar), 1) and near(milkOf(bucket), 10), tostring(err))
            check("2 " .. c[1] .. "／" .. side[2] .. "：沒有空擠、奶量守恆", W.cow.wasted == 0 and near(30 - W.cow.data.milk, 11))
            setup({ sp = side[1] })
            odd = item(c[3], c[4], c[5])
            before = odd.fc:getAmount()
            give(item(JAR, { CowMilk = 1 }), odd)
            ok, err = drive(start("wheel", side[1]))
            check("2 " .. c[1] .. "／" .. side[2] .. "：沒有別的可裝就停", ok and near(odd.fc:getAmount(), before) and W.cow.data.milk == 30 and W.player.xp == 0, tostring(err))
        end
    end

    -- 3 受驚 ───────────────────────────────────────────────────────
    for _, side in ipairs(SIDES) do
        local sp, name = side[1], "／" .. side[2]
        setup({ sp = sp })
        local jar, pot = item(JAR), item(POT)
        give(jar, pot)
        -- 第 10 下裝滿罐子，第 11 下要換桶時牛受驚
        local ok, err = drive(start("wheel", sp), function(i) if i == 11 then W.cow.stress = 50 end end)
        check("3 換桶當下受驚" .. name .. "：只灑手上那罐、只有它掉到地上", ok and #W.spilled == 1 and W.spilled[1].container == jar.fc
            and #W.square.ground == 1 and W.square.ground[1] == jar and W.inv.items[1] == pot and #W.inv.items == 1, tostring(err))
        check("3 換桶當下受驚" .. name .. "：鍋子沒動、只判一次、結束一次", pot.fc:isEmpty() and W.cow.fled == 1 and W.ended == 1 and W.badEnd == 0)
        check("3 換桶當下受驚" .. name .. "：灑掉的就是擠出來的", near(W.spilled[1].amount, 1) and near(W.cow.data.milk, 29) and W.player.xp == 10)

        setup({ sp = sp })
        jar, pot = item(JAR), item(POT)
        give(jar, pot)
        ok = drive(start("wheel", sp), function(i) if i == 14 then W.cow.stress = 50 end end)
        check("3 換桶後受驚" .. name .. "：灑的是正在裝的鍋、罐子留著", ok and #W.spilled == 1 and W.spilled[1].container == pot.fc and near(W.spilled[1].amount, 0.3)
            and near(milkOf(jar), 1) and W.inv.items[1] == jar and W.square.ground[1] == pot)

        setup({ sp = sp, stress = 50 })
        local full
        full, pot = item(JAR, { CowMilk = 1 }), item(POT)
        give(full, pot)
        ok, err = drive(start("menu", sp))
        check("3 右鍵「全部」第一下就受驚" .. name .. "：不拋錯、掉的是要裝的那個空鍋、滿罐不動", ok and W.square.ground[1] == pot and #W.square.ground == 1
            and near(milkOf(full), 1) and W.cow.fled == 1 and W.ended == 1 and W.cow.data.milk == 30, tostring(err))

        -- 擠不出東西時不挑：挑了，受驚會把那半鍋灑掉
        for _, c in ipairs({ { "牛沒奶", milk = 0.05 }, { "背不動", free = 0 } }) do
            setup({ sp = sp, stress = 50, milk = c.milk, free = c.free })
            pot = item(POT, { CowMilk = 0.5 })
            give(pot)
            ok, err = drive(start("menu", sp))
            check("3 右鍵「全部」、" .. c[1] .. "、牛正受驚" .. name .. "：半鍋奶不動、不給經驗、結束一次", ok and near(milkOf(pot), 0.5) and W.inv.items[1] == pot
                and #W.square.ground == 0 and #W.spilled == 0 and W.player.xp == 0 and W.ended == 1, tostring(err))
        end
    end

    -- 遊戲裡沒有這種奶（別的 MOD 的動物，流體拿掉了或大小寫不同）：不能對空容器一直空擠
    for _, side in ipairs(SIDES) do
        setup({ sp = side[1], milkType = "cowmilk" })
        local pot = item(POT)
        give(item(JAR, { CowMilk = 1 }), pot)
        local ok, err = drive(start("wheel", side[1]))
        check("3 沒有登記的奶種／" .. side[2] .. "：停下、沒有經驗", ok and pot.fc:isEmpty() and W.player.xp == 0 and W.ended == 1, tostring(err))
    end

    -- 4 擠到一半身上的東西變了 ─────────────────────────────────────
    for _, side in ipairs(SIDES) do
        local sp, name = side[1], "／" .. side[2]
        setup({ sp = sp })
        local jar, pot, bucket = item(JAR), item(POT), item(BUCKET)
        give(jar, pot, bucket)
        local ok = drive(start("wheel", sp), function(i) if i == 5 then W.inv:Remove(pot) end end)
        check("4 還沒輪到的鍋不見" .. name .. "：接著裝桶子", ok and pot.fc:isEmpty() and near(milkOf(jar), 1) and near(milkOf(bucket), 10))
        setup({ sp = sp })
        jar, pot = item(JAR), item(POT)
        give(jar, pot)
        ok = drive(start("wheel", sp), function(i) if i == 5 then W.inv:Remove(jar) end end)
        check("4 正在裝的罐子不見" .. name .. "：照原版裝完它，再換鍋", ok and near(milkOf(jar), 1) and near(milkOf(pot), 1.5) and near(W.cow.data.milk, 27.5))
        setup({ sp = sp })
        jar, pot = item(JAR), item(POT)
        give(jar, pot)
        ok = drive(start("wheel", sp), function(i) if i == 11 then W.player.free = 0 end end)
        check("4 換桶當下背不動了" .. name .. "：停下、鍋子沒動", ok and W.ended == 1 and pot.fc:isEmpty() and W.player.xp == 10 and #S.prints == 0)
    end

    -- 5 桶子不是流體容器：照舊直接結束 ─────────────────────────────
    for _, side in ipairs(SIDES) do
        local sp, name = side[1], "／" .. side[2]
        for _, stress in ipairs({ 0, 50 }) do
            setup({ sp = sp, stress = stress })
            local bad, pot = item(JAR), item(POT)
            bad.fc = nil
            give(bad, pot)
            local action = start(bad, sp)
            action.all = true
            local ok, err = pcall(action.milk, action)
            check("5 壓力 " .. stress .. name .. "：不拋錯、結束一次、清進度條、不碰牛", ok and W.ended == 1 and W.badEnd == 0 and bad.delta == 0
                and W.judged == nil and pot.fc:isEmpty() and W.cow.fled == 0, tostring(err))
            check("5 壓力 " .. stress .. name .. "：印一行", #S.prints == 1 and S.printed("bucket has no fluid container"))
            pcall(action.milk, action)
            check("5 壓力 " .. stress .. name .. "：再來不印", #S.prints == 1)
        end
    end
    -- 同款裡有一件不是流體容器，它不是手上那個：跳過它，這個 session 之後照樣換桶
    for _, side in ipairs(SIDES) do
        local sp, name = side[1], "／" .. side[2]
        setup({ sp = sp, stress = 50 })
        local broken, jar, pot = item(JAR), item(JAR), item(POT)
        broken.fc = nil
        give(broken, jar, pot)
        local ok, err = drive(start("menu", sp))
        check("5 身上有壞罐、第一下就受驚" .. name .. "：不拋錯，掉的是要裝的那罐", ok and W.ended == 1 and W.cow.fled == 1 and W.square.ground[1] == jar and #W.square.ground == 1, tostring(err))
        W.cow.stress = 0
        W.inv.items = { broken, jar, pot }
        ok, err = drive(start("menu", sp))
        check("5 身上有壞罐、再擠一次" .. name .. "：罐和鍋都裝滿", ok and near(milkOf(jar), 1) and near(milkOf(pot), 1.5) and not S.printed("NOT choosing"), tostring(err))
    end
    setup()
    local bad = item(JAR)
    bad.fc = nil
    local action = start(bad)
    action.netAction = nil
    check("5 伺服器沒有 netAction 也不拋錯", pcall(action.milk, action) and W.badEnd == 0)
    setup()
    bad = item(JAR)
    bad.getFluidContainer = function() error("probe blew up") end
    local ok, err = pcall(ISMilkAnimal.milk, start(bad))
    check("5 判準自己拋錯就原樣外洩、不印", not ok and tostring(err):find("probe blew up", 1, true) ~= nil and #S.prints == 0)
    setup({ before = function() ISMilkAnimal.milk = function() error("some future vanilla problem") end end })
    ok, err = pcall(ISMilkAnimal.milk, start(item(JAR)))
    check("5 原函式的錯原樣外洩、只有不替它挑那行", not ok and tostring(err):find("some future vanilla problem", 1, true) ~= nil and #S.prints == 1 and S.printed("another mod"))
    setup({ before = function() ISMilkAnimal.stress = function() error("some future stress problem") end end })
    ok, err = pcall(ISMilkAnimal.milk, start(item(JAR)))
    check("5 受驚那段的錯也原樣外洩", not ok and tostring(err):find("some future stress problem", 1, true) ~= nil)

    -- 6 官方修好：照官方挑的，不插手也不印 ─────────────────────────
    local function patched(from, to)
        local s, e = srcs.vanilla:find(from, 1, true)
        assert(s, "原版檔裡找不到：" .. from)
        return srcs.vanilla:sub(1, s - 1) .. to .. srcs.vanilla:sub(e + 1)
    end
    -- 用的還是同一批方法：挑同款的最後一個（和我們的順序不同，看得出用的是誰挑的）
    local SAME = patched("if not newBucket:getFluidContainer():isFull() then", "if not newBucket:getFluidContainer():isFull() and i == list:size() - 1 then")
    -- 換了新寫法：倒著找第一個沒滿的
    local OTHER = patched("if self.all then", [[if self.all then
			local free = self.character:getInventory():getAvailableFluidContainer(self.animal:getData():getBreed():getMilkType())
			self.bucket = nil
			for i = 0, free:size() - 1 do
				local it = free:get(free:size() - 1 - i)
				if not self.bucket and not it:getFluidContainer():isFull() then self.bucket = it end
			end
			self.animal:getBehavior():setBlockMovement(true)
		end
		if false then]])
    for _, side in ipairs(SIDES) do
        setup({ sp = side[1], vanilla = SAME, milk = 2.05 })
        local items = jars(JAR, JAR, JAR)
        give(table.unpack(items))
        ok, err = drive(start("wheel", side[1]))
        check("6 官方修好、方法沒換／" .. side[2] .. "：照官方挑的、不印", ok and amounts(items) == "1.00 0.00 1.00" and #S.prints == 0, tostring(err) .. amounts(items))

        local tries = 0
        setup({ sp = side[1], vanilla = OTHER, milk = 11.55 })
        items = jars(JAR, POT, BUCKET)
        give(table.unpack(items))
        local real = pcall
        pcall = function(fn, arg, ...)
            if type(arg) == "table" and arg.netAction and rawget(arg, "stress") then tries = tries + 1 end
            return real(fn, arg, ...)
        end
        ok, err = drive(start("wheel", side[1]))
        pcall = real
        check("6 官方換了寫法／" .. side[2] .. "：整個交回原版，照官方的順序", ok and amounts(items) == "1.00 0.50 10.00", tostring(err) .. amounts(items))
        check("6 官方換了寫法／" .. side[2] .. "：只試一次、只印一行說明", tries == 1 and #S.prints == 1 and S.printed("NOT choosing containers any more"), tries .. " " .. tostring(S.prints[1]))
        setup({ sp = side[1], vanilla = OTHER })
        items = jars(item(JAR, { CowMilk = 1 }), POT)
        give(table.unpack(items))
        ok, err = drive(start("menu", side[1]))
        check("6 官方換了寫法／" .. side[2] .. "：右鍵「全部」一開始沒有桶子也交回原版", ok and amounts(items) == "1.00 1.50" and W.ended == 1, tostring(err) .. amounts(items))
    end
    -- 官方只讓那個找容器的函式不看滿的，還是會倒進水罐：水罐那次仍由我們挑
    setup()
    function W.inv:getFirstAvailableFluidContainer(milk)
        for _, it in ipairs(self.items) do if it:available(milk) and not it.fc:isFull() then return it end end
        return nil
    end
    local items = jars(item(JAR, { CowMilk = 0.8 }), item(JAR, { Water = 0.5 }), JAR, POT)
    give(table.unpack(items))
    ok = drive(start("wheel"))
    check("6 官方只修一半：水罐照樣跳過", ok and amounts(items) == "1.00 0.00 1.00 1.50" and near(items[2].fc:getAmount(), 0.5), amounts(items))
    -- 原版的錯不能被試挑吃掉：選桶那段壞了，交回去照樣拋
    setup({ vanilla = patched("--print(\"all selected\")", "error(\"some future pick problem\")") })
    give(item(JAR), item(POT))
    ok, err = drive(start("wheel"))
    check("6 選桶那段拋錯：原樣外洩", not ok and tostring(err):find("some future pick problem", 1, true) ~= nil, tostring(err))

    -- 7 別的 MOD ───────────────────────────────────────────────────
    -- 整支換掉 milk（自己從背包找容器）：換桶照它的，桶子不是流體容器仍擋
    setup({ before = function()
        ISMilkAnimal.milk = assert(load([[return function(self)
            if self:stress() then self.netAction:forceComplete() return end
            if self.bucket:getFluidContainer():isFull() then self.bucket = self.fromBag end
            if self.bucket:getFluidContainer():isFull() then self.netAction:forceComplete() return end
            self.animal:milkAnimal(self.character, self.bucket)
        end]], "@C:/Zomboid/mods/Other/42/media/lua/shared/Other.lua"))()
    end })
    local jar, pot, bagged = item(JAR), item(POT), item(JAR)
    give(jar, pot)
    action = start("wheel")
    action.fromBag = bagged
    ok = drive(action)
    check("7 別的 MOD 換掉 milk：用它挑的、印一行不替它挑", ok and near(milkOf(bagged), 1) and pot.fc:isEmpty() and #S.prints == 1 and S.printed("another mod"), amounts({ jar, pot, bagged }))
    -- 同名檔整支覆寫
    setup({ before = function()
        ISMilkAnimal = nil
        assert(load(srcs.vanilla, "@C:/Zomboid/mods/Other/42/media/lua/shared/TimedActions/Animals/ISMilkAnimal.lua"))()
    end })
    jar, pot = item(JAR), item(POT)
    give(jar, pot)
    ok = drive(start("wheel"))
    check("7 別的 MOD 覆寫整個檔：換桶照它的", ok and pot.fc:isEmpty() and #S.prints == 1 and S.printed("another mod"))
    -- 後載 MOD 包住（任務 MOD 數奶量那種）：復查後守衛變兩層
    for _, side in ipairs(SIDES) do
        for _, method in ipairs({ "milk", "stress" }) do
            setup({ sp = side[1] })
            local inner, seen = ISMilkAnimal[method], 0
            ISMilkAnimal[method] = function(self) seen = seen + 1 return inner(self) end
            for _, fn in ipairs(W.init) do fn() end
            items = jars(JAR, item(JAR, { Water = 0.5 }), POT, BUCKET)
            give(table.unpack(items))
            ok, err = drive(start("menu", side[1]))
            check("7 後載 MOD 包住 " .. method .. "／" .. side[2] .. "：照樣換桶、每下只判一次受驚", ok and ISMilkAnimal[method] ~= inner and amounts(items) == "1.00 0.00 1.50 10.00"
                and W.judged == W.cow.calls + 1 and seen == W.cow.calls + 1 and W.ended == 1 and W.cow.wasted == 0, tostring(err) .. amounts(items))
            setup({ sp = side[1] })
            inner = ISMilkAnimal[method]
            ISMilkAnimal[method] = function(self) return inner(self) end
            for _, fn in ipairs(W.init) do fn() end
            jar, pot = item(JAR), item(POT)
            give(jar, pot)
            drive(start("wheel", side[1]), function(i) if i == 11 then W.cow.stress = 50 end end)
            check("7 後載 MOD 包住 " .. method .. "／" .. side[2] .. "：換桶當下受驚仍只灑一桶", #W.spilled == 1 and W.spilled[1].container == jar.fc and W.cow.fled == 1 and pot.fc:isEmpty())
        end
    end
    for _, side in ipairs(SIDES) do -- milk 與 stress 都被後載 MOD 包住
        setup({ sp = side[1] })
        local milk, stress = ISMilkAnimal.milk, ISMilkAnimal.stress
        ISMilkAnimal.milk = function(self) return milk(self) end
        ISMilkAnimal.stress = function(self) return stress(self) end
        for _, fn in ipairs(W.init) do fn() end
        items = jars(JAR, item(JAR, { Water = 0.5 }), POT)
        give(table.unpack(items))
        ok, err = drive(start("wheel", side[1]))
        check("7 後載 MOD 兩個都包／" .. side[2] .. "：照樣換桶、每下只判一次", ok and amounts(items) == "1.00 0.00 1.50" and W.judged == W.cow.calls + 1 and S.printCount("picked the next") == 1
            and S.printCount("another mod") == 0, tostring(err) .. amounts(items))
    end
    setup()
    local others = 0
    ISMilkAnimal.milk = function() others = others + 1 end
    for _, fn in ipairs(W.init) do fn() end
    bad = item(JAR)
    bad.fc = nil
    ok = pcall(ISMilkAnimal.milk, start(bad))
    check("7 後載 MOD 換掉後，壞桶子仍擋下", ok and others == 0 and W.ended == 1)
    ISMilkAnimal.milk(start(item(JAR)))
    check("7 後載 MOD 換掉後，正常的交給它", others == 1)

    -- 8 安裝 ───────────────────────────────────────────────────────
    local vanillaMilk, vanillaStress
    local function remember() vanillaMilk, vanillaStress = ISMilkAnimal.milk, ISMilkAnimal.stress end
    setup({ client = true, before = remember })
    for _, fn in ipairs(W.init) do fn() end
    check("8 多人客戶端不包、不印、不留記號", ISMilkAnimal.milk == vanillaMilk and ISMilkAnimal.stress == vanillaStress and #S.prints == 0 and rawget(ISMilkAnimal, "MDFX_milkAnimalGuard") == nil)
    for _, side in ipairs(SIDES) do
        local keys
        setup({ sp = side[1], before = function() remember() keys = S.snapshotKeys(ISMilkAnimal) end })
        local milk, stress = ISMilkAnimal.milk, ISMilkAnimal.stress
        check("8 載入當下就包好／" .. side[2], milk ~= vanillaMilk and stress ~= vanillaStress)
        for _, fn in ipairs(W.init) do fn() end
        assert(load(srcs.fix, "=MDFX_MilkAnimalGuard.lua"))()
        check("8 重複載入與復查不疊／" .. side[2], ISMilkAnimal.milk == milk and ISMilkAnimal.stress == stress)
        check("8 類別表只多一個記號／" .. side[2], #S.extraKeys(ISMilkAnimal, keys, "MDFX_milkAnimalGuard") == 0)
    end
    for _, gone in ipairs({ "milk", "stress" }) do
        setup({ before = function() ISMilkAnimal[gone] = nil remember() end })
        check("8 原版少了 " .. gone .. "：不包、印 NOT installed", ISMilkAnimal.milk == vanillaMilk and ISMilkAnimal.stress == vanillaStress and S.printCount("NOT installed") == 1)
    end
    setup({ before = function() ISMilkAnimal = nil end })
    check("8 原版整個不見：不拋錯、不建假表", ISMilkAnimal == nil and S.printCount("NOT installed") == 1)
end

local F, G = "fix", "guard"
S.runMain(runSuite, SOURCES, {
    { name = "不載入修正", file = F, whole = true },
    { name = "不看滿不滿", file = F, from = " and not fc:isFull() and fc:canPlayerEmpty()", to = " and fc:canPlayerEmpty()" },
    { name = "不看能不能倒進倒出", file = F, from = " and fc:canPlayerEmpty()", to = "" },
    { name = "不看裝不裝得進這種奶", file = F, from = " and fc:canAddFluid(milk)", to = "" },
    { name = "不看裡面是不是只有這種奶", file = F, from = "\n        and (fc:isEmpty() or fc:isPureFluid(milk))", to = "" },
    { name = "空的才算", file = F, from = "(fc:isEmpty() or fc:isPureFluid(milk))", to = "fc:isEmpty()" },
    { name = "沒有這種流體也挑", file = F, from = "if not milk or data", to = "if data" },
    { name = "牛沒奶也挑", file = F, from = "data:getMilkQuantity() < 0.1 or self.character", to = "self.character" },
    { name = "背不動也挑", file = F, from = " < 0.1 or self.character:hasFullInventory() then", to = " < 0.1 then" },
    { name = "不問原版會挑哪個", file = F, from = "if theirs and fits(theirs, milk) then return true, theirs end", to = "" },
    { name = "原版挑的不檢查就用", file = F, from = "if theirs and fits(theirs, milk) then", to = "if theirs then" },
    { name = "不先找同款", file = F, from = "if item:getFullType() == kind then", to = "if false then" },
    { name = "指定單一容器也換別種", file = F, from = "if self.all and not found then", to = "if not found then" },
    { name = "別種挑最後一個", file = F, from = "if self.all and not found then", to = "if self.all then" },
    { name = "選「全部」也只找同款", file = F, from = "if self.all and not found then", to = "if false then" },
    { name = "先換桶再判受驚（灑到新的那桶）", file = F, from = "                if old then\n                    if originals.stress(self) then return true end\n", to = "                if old then\n                    if old:getFluidContainer():isFull() then local _, n = nextBucket(self, milk) self.bucket = n or old end\n                    if originals.stress(self) then return true end\n" },
    { name = "換桶後再判一次受驚", file = F, from = "if old then return false end", to = "" },
    { name = "一開始沒桶子時不判受驚", file = F, from = "if old then return false end\n                return originals.stress(self)", to = "return false" },
    { name = "挑不到就交回原版換桶", file = F, from = "if not new then return true end", to = "if not new then return false end" },
    { name = "沒滿也換", file = F, from = "if not old:getFluidContainer():isFull() then return false end", to = "" },
    { name = "試挑時真的擠", file = F, from = "            picked = bucket\n", to = "            picked = bucket\n            self.animal:milkAnimal(self.character, bucket)\n" },
    { name = "指定同款換桶時多擠一次", file = F, from = "                    self.bucket = new\n", to = "                    self.bucket = new\n                    if not self.all then self.animal:milkAnimal(self.character, new) end\n" },
    { name = "試挑時真的結束動作", file = F, from = "forceStop = nothing, netAction = { forceComplete = nothing } }", to = "forceStop = function() self:forceStop() end, netAction = self.netAction }" },
    { name = "試挑碰到同款壞罐就當成換了寫法", file = F, from = "if all:get(i):getFluidContainer() then good", to = "if true then good" },
    { name = "試挑時真的判受驚", file = F, from = "stress = never,", to = "stress = function() return self.animal:getStress() > 40 end," },
    { name = "試挑的錯外洩", file = F, from = "local ok, err = pcall(vanillaMilk, probe)", to = "local ok, err = true, vanillaMilk(probe)" },
    { name = "試挑跑不完就停下不擠", file = F, from = "See docs/fixes.md MDFX_MilkAnimalGuard\")\n        return false\n", to = "See docs/fixes.md MDFX_MilkAnimalGuard\")\n        return true\n" },
    { name = "試挑跑不完還一直試", file = F, from = "        retired = true\n", to = "" },
    { name = "別的 MOD 換掉的 milk 也替它挑", file = F, from = "isVanilla(originals.milk) and originals.milk or nil", to = "originals.milk" },
    { name = "不看路徑裡的 mods", file = F, from = " and string.find(path, \"/mods/\", 1, true) == nil", to = "" },
    { name = "記號不收掉", file = F, from = "                self.mdfxMilk = nil\n", to = "" },
    { name = "晚包住的 MOD 也說不替它挑", file = F, from = "            chooses = true\n", to = "" },
    { name = "不擋沒有流體容器的桶子", file = F, from = "if not self.bucket or self.bucket:getFluidContainer() then", to = "if true then" },
    { name = "單人用伺服器的方式結束", file = F, from = "if not isServer() then\n                    self:forceStop()\n                elseif", to = "if" },
    { name = "換桶不印", file = F, from = "MDFX_Guard.warnOnce(\"milkAnimalGuard:next\", ", to = "(function() end)(" },
    { name = "停在水罐前不印", file = F, from = "    elseif theirs then\n", to = "    elseif false then\n" },
    { name = "單人不裝", file = F, from = "    solo = true,\n", to = "" },
    { name = "多人客戶端也裝", file = G, from = "if type(isClient) ~= \"function\" or isClient() then return end", to = "" },
    { name = "不復查", file = G, from = "        Events.OnInitGlobalModData.Add(install)\n", to = "" },
    { name = "診斷不節流", file = G, from = "    if warned[key] then\n        return false\n    end\n", to = "" },
})
