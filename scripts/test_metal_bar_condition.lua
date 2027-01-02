-- MDFX_MetalBarCondition 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_metal_bar_condition.lua [--mutants]（要 Lua 5.3 以上：string.pack 模擬 Java float）
--
-- 照載本機遊戲的原版 ISUnbarricadeAction.lua（第二、三根照抄第一根就是它做的）；引擎的 IsoBarricade 照 42.23.0 反編譯重寫：
-- 釘 addMetalBar（:153-171）、拆 removeMetalBar（:173-191）、木板（:104-116）、金屬片（:215-222）、getHealth（:567）。
-- 每一根的耐久都在「送出封包的當下」記一次：伺服器送出去之後才改，玩家看到的就是舊的。

local S = dofile("scripts/_stub.lua")

local SOURCES = {
    vanilla = S.vanilla("shared/TimedActions/ISUnbarricadeAction.lua"),
    guard = S.readFile(S.GUARD),
    fix = S.readFile(S.SERVER_FIXES .. "MDFX_MetalBarCondition.lua"),
}
local BAR, PLANK, SHEET = "Base.MetalBar", "Base.Plank", "Base.SheetMetal"
local MAX = { [BAR] = 8, [PLANK] = 10, [SHEET] = 10 }
local int = math.floor -- 引擎的 (int)，這裡都是正數
local function f32(x) return (string.unpack("f", string.pack("f", x))) end

-- 拆鐵棒的三種引擎：原版；官方以後只改 min → max；官方連除數一起改對
local ENGINES = {
    vanilla = function(max, h) return int(math.min(max * math.min(h / 3000, 1), 1)) end,
    fixed3000 = function(max, h) return int(math.max(max * math.min(h / 3000, 1), 1)) end,
    fixed5000 = function(max, h) return int(math.max(max * math.min(h / 5000, 1), 1)) end,
}

local function runSuite(srcs, check)
    local W

    local function newItem(kind)
        local it = { kind = kind, cond = MAX[kind], sets = 0 }
        function it:getConditionMax() return MAX[self.kind] end
        function it:getCondition() return self.cond end
        function it:setCondition(n) -- 夾在 0～滿耐久（InventoryItem.java:2813-2827）
            assert(n == int(n), "setCondition 要整數：" .. tostring(n))
            self.cond, self.sets = math.max(0, math.min(n, MAX[self.kind])), self.sets + 1
        end
        return it
    end
    -- Cover Any（42.23.0-0.5.0 起）包同一個方法、用同一個算法；careful＝它也只改不超過 1 的（現在的寫法）
    local function coverAny(careful)
        local methods = __classmetatables[IsoBarricade.class].__index
        local inner = methods.removeMetalBar
        methods.removeMetalBar = function(self, chr)
            local health = self:getHealth()
            local bar = inner(self, chr)
            if bar and (not careful or bar:getCondition() <= 1) then
                bar:setCondition(int(math.max(bar:getConditionMax() * math.min(health / 5000, 1), 1)))
            end
            return bar
        end
    end
    -- side：server／sp／client。engine：ENGINES 的鍵。before／after：修正載入之前、之後跑。fix = false：不裝。barMax：鐵棒的滿耐久
    local function setup(o)
        o = o or {}
        local side = o.side or "server"
        S.reset({ server = side == "server" })
        MDFX_Guard, MDFX_MetalBarCondition = nil, nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { init = {}, args = {} }
        MAX[BAR] = o.barMax or 8
        isClient = function() return side == "client" end
        Events = { OnGameBoot = { Add = function() end }, OnInitGlobalModData = { Add = function(fn) W.init[#W.init + 1] = fn end } }
        require = function() end
        instanceItem = newItem
        sendAddItemToContainer = function(_, it) W.sent[#W.sent + 1] = it.cond end
        addXp, addXpNoMultiplier = function() end, function() end
        Perks, buildUtil = {}, { setHaveConstruction = function() end }
        ISBaseTimedAction = {}
        function ISBaseTimedAction:derive() local cls = setmetatable({}, { __index = self }) cls.__index = cls return cls end
        local engine = ENGINES[o.engine or "vanilla"]
        local methods = {}
        function methods:getHealth() return self.metal > 0 and self.metal or self.bar > 0 and self.bar or self.plank end
        function methods:isMetal() return self.metal > 0 end
        function methods:isMetalBar() return self.bar > 0 end
        function methods:getNumPlanks() return self.plank > 0 and 1 or 0 end
        function methods.removeMetalBar(self, ...)
            W.args[#W.args + 1] = select("#", ...)
            if self.bar <= 0 then return nil end
            local it = newItem(BAR)
            it.cond = engine(MAX[BAR], self.bar)
            self.bar = 0
            return it
        end
        function methods:removeMetal()
            local it = newItem(SHEET)
            it.cond, self.metal = int(math.max(MAX[SHEET] * math.min(self.metal / 5000, 1), 1)), 0
            return it
        end
        function methods:removePlank()
            local it = newItem(PLANK)
            it.cond, self.plank = int(math.max(MAX[PLANK] * math.min(self.plank / 1000, 1), 1)), 0
            return it
        end
        W.methods = methods
        IsoBarricade = { class = "class zombie.iso.objects.IsoBarricade" }
        __classmetatables = { [IsoBarricade.class] = { __index = methods } }
        ISUnbarricadeAction = nil
        assert(load(srcs.vanilla, "=ISUnbarricadeAction.lua"))()
        if o.before then o.before(methods) end
        W.engine = methods.removeMetalBar
        if o.fix ~= false then assert(load(srcs.fix, "=MDFX_MetalBarCondition.lua"))() end
        if o.after then o.after(methods) end
    end
    -- 引擎釘的公式：耐久 ÷ 滿耐久 × 5,000 × 技能（:159、:163，技能那一乘是 float）；cond 不給＝地圖自己放的（3,000）
    local function nailed(cond, mod) return int(f32((cond and int(cond / MAX[BAR] * 5000) or 3000) * f32(mod or 1))) end
    -- 走原版拆除那條路。health：{ bar = 血量 }、{ metal = }、{ plank = }
    local function take(health)
        local b = setmetatable({ bar = health.bar or 0, metal = health.metal or 0, plank = health.plank or 0 },
            __classmetatables[IsoBarricade.class])
        local inv = { items = {} }
        function inv:AddItem(it) self.items[#self.items + 1] = it end
        W.sent, W.items = {}, inv.items
        local window = { isBarricaded = function() return true end, getBarricadeForCharacter = function() return b end, getSquare = function() end }
        local act = setmetatable({ item = window, character = { getInventory = function() return inv end } }, { __index = ISUnbarricadeAction })
        local ok, err = pcall(act.complete, act)
        local conds = {}
        for i, it in ipairs(inv.items) do conds[i] = it.cond end
        W.first = inv.items[1] or { cond = -1, sets = -1 } -- 沒拿到東西也要能比，不拋錯
        return table.concat(conds, ","), table.concat(W.sent, ","), ok and "" or type(err) == "string" and err or type(err)
    end
    local function same(label, health, want)
        local got, sent, err = take(health)
        check(label .. "：" .. want, got == want and sent == want and err == "", "背包 " .. got .. "｜封包 " .. sent .. " " .. err)
    end

    -- 交接檔要驗的五種，血量不含技能加成
    local TABLE = {
        { "耐久 8、沒打過", nailed(8), "8,8,8", "1,1,1" },
        { "耐久 8、打到剩 2,500", 2500, "4,4,4", "1,1,1" },
        { "耐久 8、打到剩 100", 100, "1,1,1", "0,0,0" },
        { "耐久 5、沒打過", nailed(5), "5,5,5", "1,1,1" },
        { "地圖自己放的", nailed(nil), "4,4,4", "1,1,1" },
    }

    -- 0 原版重現
    setup({ fix = false })
    for _, t in ipairs(TABLE) do same("0 原版 " .. t[1], { bar = t[2] }, t[4]) end
    check("0 夾具的血量和交接檔一樣", nailed(8) == 5000 and nailed(5) == 3125 and nailed(nil) == 3000, nailed(5))
    check("0 夾具的技能加成和引擎一樣", nailed(8, 1.14) == 5700 and nailed(5, 1.14) == 3562 and nailed(8, 1.5) == 7500 and nailed(5, 1.5) == 4687, nailed(8, 1.14))

    -- 1 安裝：伺服器與單人裝、多人客戶端不裝；復查與重複載入不再包一層；形狀不對印一行、不動
    for _, side in ipairs({ "server", "sp" }) do
        setup({ side = side })
        local wrapped = W.methods.removeMetalBar
        for _, fn in ipairs(W.init) do fn() end
        assert(load(srcs.fix, "=MDFX_MetalBarCondition.lua"))()
        check("1 " .. side .. "：裝一層，復查、重複載入都不再包", wrapped ~= W.engine and W.methods.removeMetalBar == wrapped
            and MDFX_MetalBarCondition.original == W.engine and #S.prints == 0, S.prints[1])
    end
    setup({ side = "client" })
    check("1 多人客戶端：不裝、不印", W.methods.removeMetalBar == W.engine and MDFX_MetalBarCondition == nil and #S.prints == 0, S.prints[1])
    for label, change in pairs({
        ["沒有 IsoBarricade"] = function() IsoBarricade = nil end,
        ["沒有 __classmetatables"] = function() __classmetatables = nil end,
        ["方法表換了位置"] = function() __classmetatables = {} end,
        ["沒有 removeMetalBar"] = function(m) m.removeMetalBar = nil end,
        ["沒有 getHealth"] = function(m) m.getHealth = nil end,
    }) do
        local ok, err = pcall(setup, { before = change })
        for _, fn in ipairs(W.init) do fn() end
        check("1 " .. label .. "：印一行 NOT installed、不裝", ok and #S.prints == 1 and S.printed("[MinidoracatFixes] MDFX_MetalBarCondition NOT installed")
            and S.printed("shape changed") and MDFX_MetalBarCondition == nil and W.methods.removeMetalBar == W.engine, ok and S.prints[1] or err)
    end

    -- 2 修好後：三根都對，封包送出去的也對；每一根只設一次
    for _, side in ipairs({ "server", "sp" }) do
        setup({ side = side })
        for _, t in ipairs(TABLE) do same("2 " .. side .. " " .. t[1], { bar = t[2] }, t[3]) end
    end
    setup()
    take({ bar = 5000 })
    check("2 第一根只設一次耐久，參數照原樣轉給原版", W.first.sets == 1 and W.args[1] == 1, W.first.sets .. " " .. tostring(W.args[1]))

    -- 3 耐久 1～8 × 引擎的每一種技能加成：不超過 8、不低於 1；沒有加成時拿回來的和釘上去的一樣，加成 1.14（金工 3 級，釘鐵棒的最低等級）也一樣
    setup()
    local bad = {}
    for cond = 1, 8 do
        for _, mod in ipairs({ 1, 1.1, 1.14, 1.18, 1.22, 1.26, 1.3, 1.34, 1.4, 1.5 }) do
            take({ bar = nailed(cond, mod) })
            for i = 1, 3 do
                local got = W.items[i] and W.items[i].cond or -1
                if got < cond or got > 8 or (mod <= 1.14 and got ~= cond) then bad[#bad + 1] = cond .. "×" .. mod .. "→" .. got end
            end
        end
    end
    check("3 耐久 1～8、技能加成 1～1.5：都在 1～8，沒有加成時一樣", #bad == 0, table.concat(bad, " "))
    same("3 金工 10 級釘滿耐久的（7,500 血）", { bar = nailed(8, 1.5) }, "8,8,8")
    same("3 每 625 血一點：1,249 血是 1 點", { bar = 1249 }, "1,1,1")
    same("3 每 625 血一點：1,250 血是 2 點", { bar = 1250 }, "2,2,2")
    same("3 剩 1 血", { bar = 1 }, "1,1,1")
    setup({ barMax = 16 })
    same("3 別的 MOD 把滿耐久改成 16、打掉一半", { bar = 2500 }, "8,8,8")

    -- 4 木板、金屬片：和原版一模一樣
    local others = { { plank = 1000 }, { plank = 500 }, { plank = 30 }, { metal = 5000 }, { metal = 2500 }, { metal = 60 } }
    local vanilla = {}
    setup({ fix = false })
    for i, h in ipairs(others) do vanilla[i] = take(h) end
    setup()
    for i, h in ipairs(others) do same("4 " .. (h.plank and "木板" or "金屬片") .. "剩 " .. (h.plank or h.metal), h, vanilla[i]) end
    check("4 木板、金屬片的數字本來就會變、不印 log", vanilla[1] == "10" and vanilla[2] == "5" and vanilla[4] == "10" and vanilla[5] == "5" and #S.prints == 0, vanilla[2])

    -- 5 官方修好後：每一種血量都照官方的，不蓋掉
    for _, engine in ipairs({ "fixed3000", "fixed5000" }) do
        setup({ engine = engine })
        bad = {}
        for h = 1, 7500 do
            take({ bar = h })
            if W.first.cond ~= ENGINES[engine](8, h) or W.first.sets ~= 0 then bad[#bad + 1] = h end
        end
        check("5 " .. engine .. "：血量 1～7,500 都不動、不印", #bad == 0 and #S.prints == 0, bad[1])
    end

    -- 6 和 Cover Any 一起裝：先後順序、它有沒有看「不超過 1」，三根都和只裝一個一樣
    setup()
    local alone = {}
    for h = 1, 7500, 7 do alone[h] = take({ bar = h }) end
    for _, first in ipairs({ "before", "after" }) do
        for _, careful in ipairs({ true, false }) do
            setup({ [first] = function() coverAny(careful) end })
            bad = {}
            for h = 1, 7500, 7 do
                local got, sent = take({ bar = h })
                if got ~= alone[h] or sent ~= got then bad[#bad + 1] = h .. ":" .. got end
            end
            check("6 Cover Any " .. (first == "before" and "先" or "後") .. "載入、" .. (careful and "只改不超過 1 的" or "每次都設") .. "：結果一樣", #bad == 0, bad[1])
        end
    end

    -- 7 沒有鐵棒時照原版回 nil；算不出來就照原版的、印一行、東西不會不見
    setup()
    local none = setmetatable({ bar = 0, metal = 0, plank = 500 }, __classmetatables[IsoBarricade.class])
    local okNil, bar = pcall(none.removeMetalBar, none, nil)
    check("7 沒有鐵棒：回 nil、不拋錯、不印", okNil and bar == nil and #S.prints == 0, bar)
    setup({ before = function(m) m.getHealth = function() return nil end end })
    same("7 讀不到血量：照原版還", { bar = 5000 }, "1,1,1")
    take({ bar = 5000 })
    check("7 讀不到血量：印一行，不逐次印", #S.prints == 1 and S.printed("using vanilla"), S.prints[1])
    local function broken(m) m.getHealth = function() error("health boom") end end
    setup({ before = broken })
    same("7 讀血量會拋錯：照原版還", { bar = 5000 }, "1,1,1")
    take({ bar = 5000 })
    check("7 讀血量會拋錯：印一行、寫得出原因", #S.prints == 1 and S.printed("using vanilla") and S.printed("health boom"), S.prints[1])
    setup({ before = function(m) m.getHealth = function() error(setmetatable({}, { __tostring = function() error("format boom") end })) end end })
    same("7 拋的是一轉字串就再拋錯的物件：三根照樣拿得到", { bar = 5000 }, "1,1,1")
    setup({ after = broken })
    same("7 裝好之後別人才把讀血量換壞：照樣還對", { bar = 5000 }, "8,8,8")

    -- 8 log：改了才印、一個 session 一行、不含「檔名.lua:行號」
    setup()
    take({ bar = 900 })
    check("8 算出來和原版一樣（1 點）：不設、不印", W.first.sets == 0 and #S.prints == 0, S.prints[1])
    take({ bar = 2500 })
    take({ bar = 5000 })
    check("8 一個 session 一行", #S.prints == 1 and S.printed("[MinidoracatFixes] MDFX_MetalBarCondition: gave back metal bars at condition 4 instead of 1 (the barricade had 2500 health)")
        and not S.prints[1]:find("%.lua:%d"), S.prints[1])
    setup()
    take({ bar = 7500 })
    check("8 血量超過 5,000：設的、印的都是滿耐久 8，不是 12", S.printed("at condition 8 instead of 1 (the barricade had 7500 health)"), S.prints[1])
end

local MUTANTS = {
    { name = "整支不載入", file = "fix", whole = true },
    { name = "除以原版的 3,000", file = "fix", from = "local FULL = 5000", to = "local FULL = 3000" },
    { name = "拆完才讀血量", file = "fix", from = "        local read, health = pcall(getHealth, self) -- 拆掉之後就讀不到\n        local bar = original(self, ...)",
        to = "        local bar = original(self, ...)\n        local read, health = pcall(getHealth, self)" },
    { name = "讀血量沒有 pcall", file = "fix", from = "pcall(getHealth, self)", to = "true, getHealth(self)" },
    { name = "對錯誤物件叫 tostring", file = "fix", from = "(type(err) == \"string\" and err or type(err))", to = "tostring(err)" },
    { name = "不看讀血量有沒有成功", file = "fix", from = "if read then ok, err = pcall(correct, bar, health) end", to = "ok, err = pcall(correct, bar, health)" },
    { name = "不看原版給的是不是錯的", file = "fix", from = "    if was > 1 then return end\n", to = "" },
    { name = "門檻寫成 0", file = "fix", from = "if was > 1 then", to = "if was > 0 then" },
    { name = "用加的不是用設的", file = "fix", from = "bar:setCondition(now)", to = "bar:setCondition(was + now)" },
    { name = "不捨去", file = "fix", from = "math.floor(math.max(", to = "math.ceil(math.max(" },
    { name = "沒有下限 1", file = "fix", from = "math.max(bar:getConditionMax() * math.min(health / FULL, 1), 1)", to = "bar:getConditionMax() * math.min(health / FULL, 1)" },
    { name = "不看血量", file = "fix", from = "bar:getConditionMax() * math.min(health / FULL, 1)", to = "bar:getConditionMax()" },
    { name = "滿耐久寫死 8", file = "fix", from = "bar:getConditionMax() * math.min(", to = "8 * math.min(" },
    { name = "血量比例沒有上限", file = "fix", from = "math.min(health / FULL, 1)", to = "(health / FULL)" },
    { name = "一樣也設一次、也印", file = "fix", from = "    if now == was then return end\n", to = "" },
    { name = "不看 bar 是不是 nil", file = "fix", from = "        if bar then\n", to = "        if true then\n" },
    { name = "忘了回傳", file = "fix", from = "        return bar\n", to = "" },
    { name = "不轉參數", file = "fix", from = "original(self, ...)", to = "original(self)" },
    { name = "拿掉 pcall", file = "fix", from = "pcall(correct, bar, health)", to = "true, correct(bar, health)" },
    { name = "不看 IsoBarricade 在不在", file = "fix", from = "local meta = IsoBarricade and ", to = "local meta = " },
    { name = "不看 __classmetatables 在不在", file = "fix", from = "and __classmetatables and __classmetatables[", to = "and __classmetatables[" },
    { name = "不看方法表在不在", file = "fix", from = "local original = methods and methods.removeMetalBar", to = "local original = methods.removeMetalBar" },
    { name = "不看 removeMetalBar 在不在", file = "fix", from = "if not (original and getHealth) then", to = "if not getHealth then" },
    { name = "不看 getHealth 在不在", file = "fix", from = "if not (original and getHealth) then", to = "if not original then" },
    { name = "拿掉防重複包裝", file = "fix", from = "    if MDFX_MetalBarCondition then return end\n", to = "" },
    { name = "多人客戶端也裝", file = "fix", from = "MDFX_Guard.onHost(function()", to = "local function now(f) f() end\nnow(function()" },
    { name = "只在專用伺服器裝", file = "fix", from = "MDFX_Guard.onHost(function()", to = "MDFX_Guard.onServer(function()" },
    { name = "每次都印", file = "fix", from = "    MDFX_Guard.warnOnce(NAME, NAME", to = "    print(\"[MinidoracatFixes] \" .. NAME" },
}

S.runMain(runSuite, SOURCES, MUTANTS)
