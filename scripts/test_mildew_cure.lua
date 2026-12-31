-- MDFX_MildewCure 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_mildew_cure.lua [--mutants]
--
-- 照載本機遊戲的原版 ISFarmingMenu.lua 與 ISCurePlantAction.lua；背包、作物、裝備與佇列是假的，排進去的動作逐一跑原版 complete。
-- 驗證：對照組重現缺陷（滑鼠第二株起、手把第一株起治成蠅害）；修好後每株都治白粉病、其餘參數與步驟和原版逐項相同；
-- 蠅害、蛞蝓、蚜蟲不受影響；官方改好後原樣轉交；別的 MOD 換過的函式不碰；重複載入不疊；沒有動到別人會認的函式。

local S = dofile("scripts/_stub.lua")

local MENU_FILE = "D:\\PZ\\media\\lua\\client\\Farming\\ISUI\\ISFarmingMenu.lua"
local SOURCES = {
    menu = S.vanilla("client/Farming/ISUI/ISFarmingMenu.lua"),
    action = S.vanilla("shared/Farming/TimedActions/ISCurePlantAction.lua"),
    client = S.readFile((S.SERVER_FIXES:gsub("server/Fixes/$", "client/Fixes/")) .. "MDFX_MildewCure.lua"),
}

-- Kahlua 的 setfenv／getfenv 只換這一個 closure 的 env；Lua 5.2 以上用 _ENV upvalue 模擬（同 test_farming_sync_dedupe.lua）
local function envSlot(fn)
    for i = 1, 255 do
        local name = debug.getupvalue(fn, i)
        if name == "_ENV" or name == nil then return name and i end
    end
end
local function kahluaSetfenv(fn, env)
    debug.upvaluejoin(fn, envSlot(fn), function() return env end, 1)
    return fn
end
local function kahluaGetfenv(fn) return select(2, debug.getupvalue(fn, envSlot(fn))) end

local function runSuite(srcs, check)
    local W

    -- opts：fix＝false 不載補丁；joypad；menuFile＝游標那支函式來自哪個檔；menuFrom／menuTo＝改原版選單的一處；before＝載補丁前做什麼
    local function setup(opts)
        S.reset({ server = false })
        W = { queue = {}, cured = {}, used = 0, walks = 0, equips = 0, engineErrors = 0 }
        setfenv, getfenv = kahluaSetfenv, kahluaGetfenv
        require = function() end
        Events = setmetatable({}, { __index = function() return { Add = function() end } end })
        ItemTag, Perks = {}, { Farming = "Farming" }
        ISBaseTimedAction = {}
        function ISBaseTimedAction:derive(kind)
            local cls = setmetatable({ Type = kind }, { __index = self })
            cls.__index = cls
            return cls
        end
        function ISBaseTimedAction.new(self, character) return setmetatable({ character = character }, self) end
        ISTimedActionQueue = { add = function(a) W.queue[#W.queue + 1] = a end }
        W.plants = {}
        for x = 1, 3 do
            local plant = { x = x, y = 1, z = 0 }
            for _, cure in ipairs({ "Mildew", "Flies", "Slugs", "Aphids" }) do
                plant["cure" .. cure] = function(_, _, uses, skill) W.cured[#W.cured + 1] = x .. ":" .. cure .. uses .. "/" .. skill end
            end
            W.plants[x] = plant
        end
        CFarmingSystem = { instance = { getLuaObjectOnSquare = function(_, sq) return W.plants[sq.x] end } }
        SFarmingSystem = { instance = { getLuaObjectAt = function(_, x) return W.plants[x] end } }
        ISWorldObjectContextMenu = { equip = function(player, _, item)
            W.equips = W.equips + 1
            player.primary = item
            return item
        end }
        ISFarmingCursorMouse = { new = function(_, character, onSquare) return { character = character, onSquareSelected = onSquare } end }
        getCell = function() return { setDrag = function() end } end
        JoypadState = { players = { opts.joypad and {} or nil } }
        assert(load(srcs.action, "=ISCurePlantAction.lua"))()
        local menu = srcs.menu
        if opts.menuFrom then
            local s, e = menu:find(opts.menuFrom, 1, true)
            menu = menu:sub(1, s - 1) .. opts.menuTo .. menu:sub(e + 1)
        end
        assert(load(menu, "=ISFarmingMenu.lua"))()
        ISFarmingMenu.walkToPlant = function() W.walks = W.walks + 1 return true end
        getFilenameOfClosure = function(fn) -- 照引擎：nil 回 nil；不是函式就先記一筆錯誤再拋，pcall 撤不掉那一筆
            if fn == nil then return nil end
            if type(fn) ~= "function" then W.engineErrors = W.engineErrors + 1 error("not a closure") end
            return opts.menuFile or MENU_FILE
        end
        W.onCure, W.onSquare, W.new = ISFarmingMenu.onMildewCure, ISFarmingMenu.onMildewCureSquareSelected, ISCurePlantAction.new
        if opts.before then opts.before() end
        if opts.fix ~= false then assert(load(srcs.client, "=MDFX_MildewCure.lua"))() end
    end

    -- 身上只有這一種噴霧的玩家
    local function newPlayer(kind)
        local item = { getType = function() return kind end, getCurrentUses = function() return 10 - W.used end, UseAndSync = function() W.used = W.used + 1 end }
        local inv = { getFirstTypeEvalArgRecurse = function(_, t, test, n) return t == kind and test(item, n) and item or nil end }
        return {
            getInventory = function() return inv end, getPlayerNum = function() return 0 end, getPerkLevel = function() return 3 end,
            getPrimaryHandItem = function(self) return self.primary end, isTimedActionInstant = function() return false end,
        }, item
    end
    local SPRAY = { Mildew = "GardeningSprayMilk", Flies = "GardeningSprayCigarettes", Slugs = "SlugRepellent", Aphids = "GardeningSprayAphids" }

    -- 選單點第一株、游標再點第二、三株（手把三株都用游標），跑完整列。回哪一株治了什麼、其餘看得到的每一項、印了幾行
    local function treat(cure, uses, opts)
        setup(opts)
        local player, item = newPlayer(SPRAY[cure])
        ISFarmingMenu[SPRAY[cure]] = item
        ISFarmingMenu["on" .. cure .. "Cure"](nil, uses, { x = 1 }, player)
        for x = opts.joypad and 1 or 2, 3 do
            ISFarmingMenu.cursor.sq = { x = x }
            ISFarmingMenu.cursor:onSquareSelected()
        end
        local rest = {}
        for i, a in ipairs(W.queue) do
            a:complete()
            rest[i] = table.concat({ a.Type, tostring(a.character == player), tostring(a.item == item), a.uses, tostring(a.plant == W.plants[i]), a.maxTime, a.maxTimeInit }, " ")
        end
        return table.concat(W.cured, " "), table.concat(rest, "; ") .. "; used=" .. W.used .. " walks=" .. W.walks .. " equips=" .. W.equips, #S.prints
    end
    local function each(first, rest) return "1:" .. first .. " 2:" .. rest .. " 3:" .. rest end

    local MODES = { { "滑鼠", nil, each("Mildew2/3", "Flies2/3") }, { "手把", true, each("Flies2/3", "Flies2/3") } }
    for _, m in ipairs(MODES) do
        local name, pad, wrong = m[1], m[2], m[3]
        local before, restBefore = treat("Mildew", 2, { fix = false, joypad = pad })
        check("0 原版" .. name .. "：游標點的治成蠅害", before == wrong, before)
        local after, restAfter, prints = treat("Mildew", 2, { joypad = pad })
        check("1 " .. name .. "：三株各治到自己的白粉病", after == each("Mildew2/3", "Mildew2/3"), after)
        check("1 " .. name .. "：動作、次數、時間、走路、裝備、噴霧用量和原版逐項相同", restAfter == restBefore and restAfter:find("used=6 walks=", 1, true), restAfter)
        for _, cure in ipairs({ "Flies", "Slugs", "Aphids" }) do
            local c, r, n = treat(cure, 2, { joypad = pad })
            prints = prints + n
            local _, r0 = treat(cure, 2, { joypad = pad, fix = false })
            check("2 " .. name .. " " .. cure .. "：不受影響", c == each(cure .. "2/3", cure .. "2/3") and r == r0, c)
        end
        check("2 " .. name .. "：正常操作沒印東西", prints == 0, tostring(prints))
    end

    -- 官方改過之後：原樣轉交
    local LINE = 'ISTimedActionQueue.add(ISCurePlantAction:new(cursor.character, ISFarmingMenu.GardeningSprayMilk, cursor.uses, plant, 10 * (cursor.uses * 10), "Flies"))'
    local fixed = treat("Mildew", 1, { menuFrom = LINE, menuTo = (LINE:gsub('"Flies"', '"Mildew"')) })
    check("3 官方改成 Mildew：照樣治白粉病", fixed == each("Mildew1/3", "Mildew1/3"), fixed)
    treat("Mildew", 1, { menuFrom = LINE, menuTo = (LINE:gsub('"Flies"', '"Powder"')) })
    check("3 官方改成別的名稱：原樣轉交", W.queue[2].cure == "Powder", W.queue[2].cure)
    treat("Mildew", 1, { menuFrom = LINE, menuTo = "MDFX_TEST_GLOBAL = true " .. LINE })
    check("3 函式裡寫的全域變數照樣寫進全域", rawget(_G, "MDFX_TEST_GLOBAL") == true)
    MDFX_TEST_GLOBAL = nil

    -- 不碰別人的
    for _, file in ipairs({ "D:\\Workshop\\mods\\Other\\42\\media\\lua\\client\\Farming\\ISUI\\ISFarmingMenu.lua", "D:\\PZ\\media\\lua\\client\\Other.lua" }) do
        local c = treat("Mildew", 1, { menuFile = file })
        check("4 函式不是原版檔（" .. file .. "）：不碰", c == each("Mildew1/3", "Flies1/3") and ISFarmingMenu.MDFX_MildewCure == nil, c)
        check("4 印一行 NOT installed", #S.prints == 1 and S.printed("[MinidoracatFixes] MDFX_MildewCure NOT installed: ") and S.printed("See docs/fixes.md MDFX_MildewCure") and not S.printed(".lua:"), S.prints[1])
    end
    local calm = pcall(setup, { before = function() ISFarmingMenu.onMildewCureSquareSelected = nil end })
    check("4 函式不見了：不拋錯、引擎沒記錯誤、印一行", calm and W.engineErrors == 0 and #S.prints == 1 and S.printed("NOT installed"), S.prints[1])
    calm = pcall(setup, { before = function() ISFarmingMenu = nil end })
    check("4 選單整張不見了：不拋錯、引擎沒記錯誤、印一行", calm and W.engineErrors == 0 and #S.prints == 1 and S.printed("NOT installed"), S.prints[1])

    setup({})
    check("5 函式本身都沒換：安全屋用 onMildewCure 認選項", ISFarmingMenu.onMildewCure == W.onCure and ISFarmingMenu.onMildewCureSquareSelected == W.onSquare and ISCurePlantAction.new == W.new)
    local direct = ISCurePlantAction:new(newPlayer("GardeningSprayMilk"), nil, 1, W.plants[1], 10, "Flies")
    check("5 別處直接排的治蠅害：不變", direct.cure == "Flies")
    local env = kahluaGetfenv(W.onSquare)
    assert(load(srcs.client, "=MDFX_MildewCure.lua"))()
    check("5 重複載入不疊", kahluaGetfenv(W.onSquare) == env and #S.prints == 0)
    ISFarmingMenu.cursor = nil
    check("5 沒有游標：照原版拋錯，不遮蔽", not pcall(ISFarmingMenu.onMildewCureSquareSelected))
    local seen
    treat("Mildew", 1, { before = function()
        local new = ISCurePlantAction.new
        ISCurePlantAction.new = function(self, ...) seen = self return new(self, ...) end
    end })
    check("5 別的 MOD 包過動作的 new：照樣經過它，self 是真的類別", seen == ISCurePlantAction and W.queue[2].cure == "Mildew")
end

local MUTANTS = {
    { name = "整支不載入", file = "client", whole = true },
    { name = "不改藥別", file = "client", from = 'cure == "Flies" and "Mildew" or cure', to = "cure" },
    { name = "不管原本是什麼都改成白粉病", file = "client", from = 'cure == "Flies" and "Mildew" or cure', to = '"Mildew"' },
    { name = "次數寫死 1", file = "client", from = "item, uses, plant, maxTime, cure ==", to = "item, 1, plant, maxTime, cure ==" },
    { name = "治到前一次的作物", file = "client", from = "        return ISCurePlantAction:new(", to = "        LAST, plant = plant, LAST or plant return ISCurePlantAction:new(" },
    { name = "每次治療都印一行", file = "client", from = "        return ISCurePlantAction:new(", to = "        print(cure) return ISCurePlantAction:new(" },
    { name = "不看是不是函式就問來源檔", file = "client", from = 'type(onSquare) == "function" and ', to = "" },
    { name = "時間寫死", file = "client", from = "plant, maxTime, cure ==", to = "plant, 100, cure ==" },
    { name = "不看是不是原版檔", file = "client", from = "string.sub(path, -#VANILLA_FILE) ~= VANILLA_FILE or ", to = "" },
    { name = "不看是不是在 mods 底下", file = "client", from = ' or string.find(path, "/mods/", 1, true)', to = "" },
    { name = "不印診斷", file = "client", from = "MDFX_Guard.warnOnce(NAME, ", to = "tostring(" },
    { name = "重複載入再裝一次", file = "client", from = "if onSquare and menu[NAME] == onSquare then return end", to = "" },
    { name = "寫的全域留在自己這層", file = "client", from = ", __newindex = env", to = "" },
    { name = "選單不見了照樣去讀", file = "client", from = 'type(menu) == "table" and ', to = "" },
    { name = "直接改動作類別", file = "client", from = "setfenv(onSquare,", to = 'local new = ISCurePlantAction.new ISCurePlantAction.new = function(self, c, i, u, p, t) return new(self, c, i, u, p, t, "Mildew") end setfenv(onSquare,' },
}

S.runMain(runSuite, SOURCES, MUTANTS)
