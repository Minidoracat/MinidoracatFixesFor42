-- MDFX_UsedUpIngredient 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_used_up_ingredient.lua [--mutants]
--
-- 照載本機遊戲的原版 ISAddItemInRecipe.lua；引擎的 recipe:addItem 只模擬結果：食材剩多少、有沒有被引擎移除、給不給空罐。
-- 驗證：對照組重現缺陷；用完的移除一次、空罐不多不少；還有剩的、設定成留著的、加料沒成功的和原版逐項相同；安裝端別與重複載入。

local S = dofile("scripts/_stub.lua")

local SOURCES = {
    vanilla = S.vanilla("shared/TimedActions/ISAddItemInRecipe.lua"),
    guard = S.readFile(S.GUARD),
    fix = S.readFile(S.SERVER_FIXES .. "MDFX_UsedUpIngredient.lua"),
}

local function runSuite(srcs, check)
    local W, bag

    -- left：加料後的飢餓值（負的＝還有剩）；gone：引擎自己移除；jar：引擎給的空罐
    local function newItem(o)
        o._class = o.class or "Food"
        o.base = o.base or -10
        function o:getFullType() return "Base.TestFood" end
        function o:getContainer() return self.container end
        function o:getHeat() return 1 end
        if o._class == "Food" then
            function o:getBaseHunger() return self.base end
            function o:getHungChange() return self.hunger end
            function o:isKeepOnDeplete() return self.keep == true end
        end
        return o
    end

    local function newBag()
        local c = { items = {} }
        function c:AddItem(item) self.items[#self.items + 1] = item item.container = self end
        function c:Remove(item)
            for i, it in ipairs(self.items) do if it == item then table.remove(self.items, i) break end end
            item.container = nil
        end
        return c
    end

    -- opts：sp＝單人；client＝多人客戶端；fix＝false 不載補丁；before＝載補丁前先動手腳
    local function setup(opts)
        opts = opts or {}
        S.reset({ server = not opts.sp and not opts.client })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { init = {}, packets = {}, errors = 0 }
        isClient = function() return opts.client == true end
        Events = { OnGameBoot = { Add = function() end }, OnInitGlobalModData = { Add = function(fn) W.init[#W.init + 1] = fn end } }
        require = function() end
        ISBaseTimedAction = { derive = function(self) return setmetatable({}, { __index = self }) end }
        sendItemStats = function(item) W.packets[#W.packets + 1] = "stats:" .. (item == W.item and "used" or "dish") end
        sendRemoveItemFromContainer = function(c, item)
            W.packets[#W.packets + 1] = "remove:" .. tostring(c == bag and item == W.item)
        end
        assert(load(srcs.vanilla, "=ISAddItemInRecipe.lua"))()
        if opts.before then opts.before() end
        if opts.fix ~= false then assert(load(srcs.fix, "=MDFX_UsedUpIngredient.lua"))() end
        bag = newBag()
    end

    local function add(item)
        W.item = item
        if not item.container then bag:AddItem(item) end
        local dish = { _class = "Food" }
        function dish:getExtraItems() end
        function dish:getSpices() end
        function dish:isCustomName() return true end
        function dish:getHeat() return 1 end
        function dish:setHeat() end
        local recipe = {}
        function recipe:addItem(base, used)
            used.hunger = used.left
            if used.jar then bag:AddItem({ jar = true }) end
            if used.gone then bag:Remove(used) end
            return base
        end
        return pcall(function()
            local a = setmetatable({ character = { removeFromHands = function() end }, recipe = recipe, baseItem = dish, usedItem = item }, { __index = ISAddItemInRecipe })
            return a:complete()
        end)
    end
    local function dump(ok, ret)
        local jars, kept = 0, 0
        for _, it in ipairs(bag.items) do if it.jar == true then jars = jars + 1 else kept = kept + 1 end end
        return string.format("%s %s kept=%d jars=%d hunger=%s [%s]", tostring(ok), tostring(ret), kept, jars, tostring(W.item.hunger), table.concat(W.packets, ","))
    end

    local sides = { { false, "（伺服器）" }, { true, "（單人）" } }

    -- 0 對照組 ─────────────────────────────────────────────────────
    setup({ fix = false })
    local r = dump(add(newItem({ left = 4 })))
    check("0 原版：用完了還留在物品欄", r == "true true kept=1 jars=0 hunger=4 [stats:dish,stats:used]", r)

    -- 1 用完的移除一次 ─────────────────────────────────────────────
    for _, side in ipairs(sides) do
        local sp, name = side[1], side[2]
        local before = sp and "" or "stats:dish,stats:used,"
        for _, left in ipairs({ 0, 1, 4 }) do
            setup({ sp = sp })
            r = dump(add(newItem({ left = left })))
            check("1 用完（剩餘值 " .. left .. "）：移除、通知一次、回傳照原版" .. name, r == "true true kept=0 jars=0 hunger=" .. left .. " [" .. before .. "remove:true]", r)
            check("1 印一行、帶出處、不寫是哪種食材" .. name, #S.prints == 1 and S.printed("removed a used-up ingredient") and not S.printed("TestFood") and S.printed("See docs/fixes.md MDFX_UsedUpIngredient")
                and not S.printed(".lua:"), S.prints[1])
        end
        add(newItem({ left = 4 }))
        check("1 第二份也移除、不再印" .. name, #S.prints == 1 and #bag.items == 0)
        setup({ sp = sp })
        r = dump(add(newItem({ left = 4, jar = "EmptyJar" })))
        check("1 有空罐的：原版已經給一個，不再給" .. name, r == "true true kept=0 jars=1 hunger=4 [" .. before .. "remove:true]", r)
    end

    -- 2 和原版逐項相同 ─────────────────────────────────────────────
    local function same(name, spec, opts)
        for _, side in ipairs(sides) do
            local out = {}
            for i, fix in ipairs({ false, true }) do
                setup({ sp = side[1], fix = fix, before = opts and opts.before })
                local item = {}
                for k, v in pairs(spec) do item[k] = v end
                out[i] = dump(add(newItem(item))) .. " prints=" .. #S.prints
            end
            check("2 " .. name .. "：和原版逐項相同、不印" .. side[2], out[1] == out[2] and out[1]:find("prints=0", 1, true) ~= nil, out[2] .. " / " .. out[1])
        end
    end
    same("還有剩很多", { left = -7 })
    same("只剩一點點", { left = -0.001 })
    same("原版自己移除的", { left = 0, gone = true })
    same("原版自己移除、給了空罐的", { left = 0, gone = true, jar = true })
    same("設定成用完也留著的", { left = 4, keep = true })
    same("本來就不用飢餓值計量的", { left = 0, base = 0 })
    same("本來的飢餓值就是正的", { left = 4, base = 4 })
    same("不是食物的材料", { left = 0, class = "DrainableComboItem" })
    -- 別的 MOD 先包了一層：照原版做完，再做 after，回傳它的結果
    local function wrapped(after)
        return { before = function()
            local body = ISAddItemInRecipe.complete
            ISAddItemInRecipe.complete = function(self) body(self) return after(self) end
        end }
    end
    same("別的 MOD 說加料沒成功", { left = 4 }, wrapped(function() return false end))
    same("別的 MOD 沒有回傳結果", { left = 4 }, wrapped(function() end))
    for _, side in ipairs(sides) do
        local other
        setup({ sp = side[1], before = wrapped(function(self)
            other = newItem({ hunger = 4 })
            bag:AddItem(other)
            self.usedItem = other
            return true
        end).before })
        r = dump(add(newItem({ left = 4 })))
        check("2 別的 MOD 事後把欄位換成另一份：只移除加料的那一份" .. side[2], #bag.items == 1 and bag.items[1] == other
            and W.packets[#W.packets] == "remove:true" and select(2, r:gsub("remove:", "")) == 1, r)
    end

    -- 3 安裝與錯誤 ─────────────────────────────────────────────────
    local vanilla
    local function remember() vanilla = ISAddItemInRecipe.complete end
    setup({ client = true, before = remember })
    for _, fn in ipairs(W.init) do fn() end
    check("3 多人客戶端不包", ISAddItemInRecipe.complete == vanilla and #S.prints == 0)
    for _, side in ipairs(sides) do
        setup({ sp = side[1], before = remember })
        local mine = ISAddItemInRecipe.complete
        check("3 載入當下就包好" .. side[2], mine ~= vanilla)
        for _, fn in ipairs(W.init) do fn() end
        assert(load(srcs.fix, "=MDFX_UsedUpIngredient.lua"))()
        check("3 重複載入不疊" .. side[2], ISAddItemInRecipe.complete == mine)
        ISAddItemInRecipe.complete = function(self) return mine(self) end
        for _, fn in ipairs(W.init) do fn() end
        add(newItem({ left = 4, jar = true }))
        local removed = 0
        for _, p in ipairs(W.packets) do if p == "remove:true" then removed = removed + 1 end end
        check("3 後載 MOD 包住（守衛變兩層）：只移除一次" .. side[2], ISAddItemInRecipe.complete ~= mine and removed == 1 and #bag.items == 1)
        setup({ sp = side[1], before = remember })
        ISAddItemInRecipe.complete = vanilla
        for _, fn in ipairs(W.init) do fn() end
        add(newItem({ left = 4 }))
        check("3 後載 MOD 換掉整支：復查後照樣移除" .. side[2], #bag.items == 0)
        setup({ sp = side[1] })
        local item = newItem({ left = 4 })
        item.isKeepOnDeplete = function() error("broken item") end
        local ok, ret = add(item)
        check("3 檢查出錯：加料照原版完成、東西留著、印一行" .. side[2], ok and ret == true and #bag.items == 1 and #S.prints == 1 and S.printed("vanilla behavior kept"), S.prints[1])
    end
    setup({ before = function() ISAddItemInRecipe.complete = nil end })
    check("3 形狀不符：不包、印 NOT installed", S.printCount("NOT installed") == 1 and rawget(ISAddItemInRecipe, "complete") == nil)
    setup({ before = function() ISAddItemInRecipe.complete = function() error("future vanilla problem") end end })
    local ok, err = add(newItem({ left = 4 }))
    check("3 原函式的錯原樣外洩、不印", not ok and tostring(err):find("future vanilla problem", 1, true) ~= nil and #S.prints == 0 and #bag.items == 1)
end

local F, G = "fix", "guard"
S.runMain(runSuite, SOURCES, {
    { name = "不載入修正", file = F, whole = true },
    { name = "收走還有剩的", file = F, from = " and item:getHungChange() >= 0 then", to = " then" },
    { name = "只剩一點點也收走", file = F, from = "item:getHungChange() >= 0", to = "item:getHungChange() > -0.01" },
    { name = "剛好用完的不收", file = F, from = "item:getHungChange() >= 0", to = "item:getHungChange() > 0" },
    { name = "不用飢餓值計量的也收", file = F, from = "item:getBaseHunger() < 0", to = "item:getBaseHunger() <= 0" },
    { name = "不看原始飢餓值", file = F, from = "item:getBaseHunger() < 0 and ", to = "" },
    { name = "設定成留著的也收", file = F, from = " or item:isKeepOnDeplete()", to = "" },
    { name = "不看還在不在容器裡", file = F, from = "if not container or", to = "container = container or { Remove = function() end } if" },
    { name = "不看是不是食物", file = F, from = "instanceof(item, \"Food\") and ", to = "" },
    { name = "加料沒成功也收", file = F, from = "if done == true then", to = "if true then" },
    { name = "沒有回傳結果也收", file = F, from = "if done == true then", to = "if done ~= false then" },
    { name = "收走事後換上的那一份", file = F, from = "pcall(takeAway, used)", to = "pcall(takeAway, self.usedItem)" },
    { name = "不移除", file = F, from = "container:Remove(item)", to = "" },
    { name = "移除兩次", file = F, from = "sendRemoveItemFromContainer(container, item)", to = "sendRemoveItemFromContainer(container, item) sendRemoveItemFromContainer(container, item)" },
    { name = "不通知玩家", file = F, from = "sendRemoveItemFromContainer(container, item)", to = "" },
    { name = "不印", file = F, from = "say(\"took\", ", to = "(function() end)(\"took\", " },
    { name = "檢查出錯往外拋", file = F, from = "pcall(takeAway, used)", to = "true, takeAway(used)" },
    { name = "出錯不印", file = F, from = "if not ok then say(", to = "if false then say(" },
    { name = "不回傳原函式的結果", file = F, from = "                return done\n", to = "" },
    { name = "單人不裝", file = F, from = "    solo = true,\n", to = "" },
    { name = "多人客戶端也裝", file = G, from = "if type(isClient) ~= \"function\" or isClient() then return end", to = "" },
    { name = "不復查", file = G, from = "        Events.OnInitGlobalModData.Add(install)\n", to = "" },
    { name = "載入當下不裝", file = G, from = "or isClient() then return end\n    install()\n", to = "or isClient() then return end\n" },
})
