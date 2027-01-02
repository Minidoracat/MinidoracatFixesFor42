-- MDFX_OpenAndEatPortion 離線自我檢查
-- 用法（repo 根目錄，Lua 5.3 以上）： lua scripts/test_open_and_eat_portion.lua [--mutants]
--
-- 照載本機遊戲的原版 ISBaseObject、ISBaseTimedAction、ISTimedActionQueue、ISHandcraftAction、ISEatFoodAction；Java 端照 42.23.0 的形狀模擬：
--   * 單人的 RecipeCodeOnCreate.openAndEat 用整數除法算比例（:1373），包在 protectedCall 裡；伺服器那一支用 100.0（:1362）
--   * 動作到時間：單人先 perform 再 complete（IsoGameCharacter.java:9190-9224）
-- 驗證：對照組重現缺陷；一半、四分之一吃到選的份量；全部、直接打開、一般食物、已飽、多人和原版相同；官方修好後不吃兩次；
--       別的 MOD 先包、後包都一樣；原版出錯時錯誤照拋、不留下任何改動。

local S = dofile("scripts/_stub.lua")

local VANILLA = {
    "shared/ISBaseObject.lua",
    "shared/TimedActions/ISBaseTimedAction.lua",
    "client/TimedActions/ISTimedActionQueue.lua",
    "shared/Entity/TimedActions/ISHandcraftAction.lua",
    "shared/TimedActions/ISEatFoodAction.lua",
}
local SOURCES = {
    guard = S.readFile(S.GUARD),
    fix = S.readFile((S.SERVER_FIXES:gsub("server/Fixes/$", "client/Fixes/")) .. "MDFX_OpenAndEatPortion.lua"),
}
for i, path in ipairs(VANILLA) do SOURCES["vanilla" .. i] = S.vanilla(path) end

local function noop() end
local function no() return false end

local function runSuite(srcs, check)
    -- opt：client／server＝端別；fix＝false 不載補丁；official＝官方修好（比例用浮點除）；before(g)／after(g)＝補丁安裝前／後動手腳
    local function newGame(opt)
        opt = opt or {}
        local g = { eats = {}, prints = {}, start = {}, fedUp = 0 }
        local env = setmetatable({}, { __index = _G })
        g.env, env._G = env, env
        env.print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
            g.prints[#g.prints + 1] = table.concat(parts, " ")
        end
        env.require = noop
        env.Events = { OnTick = { Add = noop }, OnGameBoot = { Add = noop }, OnInitGlobalModData = { Add = noop },
            OnGameStart = { Add = function(fn) g.start[#g.start + 1] = fn end } }
        env.isClient = function() return opt.client == true end
        env.isServer = function() return opt.server == true end
        env.instanceof = function(o, kind) return type(o) == "table" and o.kind == kind end
        env.table = setmetatable({ wipe = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = table })
        env.log, env.isDebugEnabled, env.getText = noop, no, function(key) return key end
        env.DebugType = { Action = { warn = noop } }
        env.ISLogSystem, env.ISInventoryPage = { logAction = noop }, { dirtyUI = noop }
        env.MoodleType, env.ItemTag = { FOOD_EATEN = "fed", UNHAPPY = "sad", DRUNK = "drunk" }, { SMOKABLE = "s", SPOON = "sp", FORK = "f" }
        env.convertToPZNetTable = function(t) return t end
        env.HaloTextHelper = { addBadText = noop }
        for _, state in ipairs({ "ClimbThroughWindow", "ClimbOverFence", "ClimbOverWall", "Climb", "ClimbDown", "CloseWindow", "OpenWindow", "ForceOpen" }) do
            env[state .. "State"] = { instance = function() return state end }
        end
        -- Java 的 ArrayList：只有這裡用得到的
        local function list(items)
            return { size = function() return #items end, get = function(_, i) return items[i + 1] end, add = function(_, v) items[#items + 1] = v end }
        end
        env.ArrayList = { new = function() return list({}) end }
        env.Actions = { addOrDropItem = function(_, item) g.inv:AddItem(item) end }

        g.inv = { items = {}, setDrawDirty = noop, getFirstTagEvalRecurse = noop, getFirstTypeEvalRecurse = noop }
        function g.inv:AddItem(item) self.items[item] = true item.container = self end
        function g.inv:contains(item) return self.items[item] == true end

        -- 一份食物：飢餓 -15、熱量 250（實機量的什錦水果罐頭）；吃掉的份量對原始值算
        function g.food(name)
            local f = { name = name, hunger = -15, calories = 250, modData = {}, setJobDelta = noop, setJobType = noop, hasTag = no,
                getEatType = noop, getCustomMenuOption = noop, getCustomEatSound = noop, getEatTime = function() return 0 end }
            function f:getContainer() return self.container end
            function f:getModData() return self.modData end
            function f:getFullType() return self.name end
            function f:getBaseHunger() return -0.15 end
            function f:getHungerChange() return self.hunger / 100 end
            function f:getHungChange() return self.hunger / 100 end
            return f
        end

        local running
        local player = { kind = "IsoPlayer", isAsleep = no, isLocalPlayer = function() return true end, isDraggingCorpse = no, isFarming = no, setIsFarming = noop,
            hasAwkwardHands = no, isTimedActionInstant = no, getTimedActionToRetrigger = noop, setTimedActionToRetrigger = noop, getVehicle = noop,
            getInventory = function() return g.inv end, getTimedActionTimeModifier = function() return 1 end, playSound = function() return 0 end }
        player.getMoodles = function() return { getMoodleLevel = function(_, m) return m == "fed" and g.fedUp or 0 end } end
        player.getEmitter = function() return { isPlaying = no } end
        player.StartAction = function(_, a) running = a end
        player.StopAllActionQueue = function() running = nil end
        function player:Eat(item, percentage)
            g.eats[#g.eats + 1] = item.name .. ":" .. percentage
            item.hunger = item.hunger + 15 * percentage
            item.calories = item.calories - 250 * percentage
        end
        g.player = player
        env.LuaTimedActionNew = { new = function(tbl) return { table = tbl, hasStalled = no, getJobDelta = function() return 0 end } end }
        function g.run()
            while running do
                local action = running.table
                running = nil
                action:perform()
                action:complete()
                if action.Type == "ISEatFoodAction" then g.maxTime = action.maxTime end
            end
        end

        for i, path in ipairs(VANILLA) do assert(load(srcs["vanilla" .. i], "@" .. path, "t", env))() end
        env.ISHandcraftAction.clearItemsProgressBar = noop -- 介面進度條
        env.ISBaseTimedAction.adjustMaxTime = function(_, time) return time end -- 心情與傷勢

        -- 引擎的 openAndEat：單人兩步都包在 pcall 裡
        local function openAndEat(data)
            if data.eatPercentage <= 0 or g.fedUp >= 3 then return end
            if opt.server then
                g.packet = data.eatPercentage / 100
                return
            end
            local part = opt.official and data.eatPercentage / 100 or data.eatPercentage // 100
            local ok, eat = pcall(env.ISEatFoodAction.new, env.ISEatFoodAction, player, data.created[1], part)
            if ok then pcall(env.ISTimedActionQueue.add, eat) end
        end

        -- 開罐配方：portion＝選單給的 100／50／25，直接打開不給
        function g.craft(portion, name, recipe)
            recipe = recipe or {}
            local data = { created = {}, eatPercentage = 0 }
            function data:setEatPercentage(n) self.eatPercentage = n end
            function data:getFirstCreatedItem() return self.created[1] end
            function data:getAllConsumedItems() return list({}) end
            function data:luaCallOnCreate() (recipe.onCreate or openAndEat)(self) end
            data.processDestroyAndUsedItems = noop
            local script = { getTimedActionScript = noop, getTags = noop, getTime = function() return 10 end }
            local action = env.ISHandcraftAction:new(player, script, nil, nil, nil, false, nil, nil, 1, portion)
            action.logic = {
                getRecipeData = function() return data end,
                getCreatedOutputItems = function(_, out) for _, item in ipairs(data.created) do out:add(item) end end,
                performCurrentRecipe = function()
                    if recipe.refused then return false end
                    data.created[1] = g.food(name or "can")
                    g.can = data.created[1]
                    return true
                end,
            }
            return action
        end
        function g.open(portion, name, recipe)
            env.ISTimedActionQueue.add(g.craft(portion, name, recipe))
            g.run()
        end
        function g.queue() return env.ISTimedActionQueue.getTimedActionQueue(player).queue end
        function g.left() return g.can.hunger .. "/" .. g.can.calories end
        function g.printed(needle)
            local n = 0
            for _, line in ipairs(g.prints) do if line:find(needle, 1, true) then n = n + 1 end end
            return n
        end

        assert(load(srcs.guard, "=MDFX_Guard.lua", "t", env))()
        if opt.before then opt.before(g) end
        g.eatNew, g.performRecipe = env.ISEatFoodAction.new, env.ISHandcraftAction.performRecipe
        function g.load() assert(load(srcs.fix, "=MDFX_OpenAndEatPortion.lua", "t", env))() end
        function g.begin() for _, fn in ipairs(g.start) do fn() end end
        if opt.fix ~= false then g.load() end
        g.begin()
        if opt.after then opt.after(g) end
        return g
    end
    local function is(label, got, want) check(label, got == want, tostring(got) .. "，應該是 " .. tostring(want)) end

    -- 對照組：原版
    local g = newGame({ fix = false })
    g.open(100) is("原版單人：全部，吃完整罐", g.left(), "0/0")
    g.open(50) is("原版單人：一半，重現缺陷（一口都沒吃到）", g.left(), "-15/250")
    g.open(25) is("原版單人：四分之一，重現缺陷", g.left(), "-15/250")
    is("原版單人：一半仍然排了一次吃的動作", #g.eats, 3)

    -- 修正
    g = newGame()
    g.open(50)
    is("一半：剩一半", g.left(), "-7.5/125.0")
    is("一半：只吃一次", table.concat(g.eats, ","), "can:0.5")
    is("一半：吃的時間和一般食物吃一半相同", g.maxTime, g.env.ISEatFoodAction:new(g.player, g.food("plain"), 0.5).maxTime)
    g.open(25)
    is("四分之一：剩四分之三", g.left(), "-11.25/187.5")
    is("四分之一：只吃一次", table.concat(g.eats, ","), "can:0.5,can:0.25")
    is("診斷行整個 session 只印一次", g.printed("MDFX_OpenAndEatPortion"), 1)
    is("做完後佇列是空的", #g.queue(), 0)
    is("沒有動到 ISEatFoodAction.new", g.env.ISEatFoodAction.new, g.eatNew)

    -- 和原版相同的
    g = newGame()
    g.open(100) is("全部：吃完整罐", g.left(), "0/0")
    is("全部：只吃一次、比例 1", table.concat(g.eats, ","), "can:1")
    g.open(nil) is("直接打開：不吃", g.left() .. "|" .. #g.eats, "-15/250|1")
    g.fedUp = 3
    g.open(50) is("已經很飽：不硬吃", g.left() .. "|" .. #g.eats .. "|" .. #g.queue(), "-15/250|1|0")
    g.fedUp = 0
    for _, part in ipairs({ 1, 0.5, 0.25 }) do
        local plain = g.food("plain")
        g.inv:AddItem(plain)
        g.env.ISTimedActionQueue.add(g.env.ISEatFoodAction:new(g.player, plain, part))
        g.run()
        is("一般食物吃 " .. part .. "：照原版", g.eats[#g.eats], "plain:" .. part)
    end
    is("以上都不印診斷行", g.printed("MDFX_OpenAndEatPortion"), 0)
    g.open(50, "can", { refused = true })
    is("配方沒做成：不吃、不出錯", #g.eats .. "|" .. g.printed("MDFX_OpenAndEatPortion"), "4|0")

    -- 官方修好之後
    g = newGame({ official = true })
    g.open(50) is("官方修好後：一半", g.left() .. "|" .. table.concat(g.eats, ","), "-7.5/125.0|can:0.5")
    g.open(25) is("官方修好後：四分之一", g.left() .. "|" .. #g.eats, "-11.25/187.5|2")
    is("官方修好後：不介入、不印", g.printed("MDFX_OpenAndEatPortion"), 0)

    -- 佇列裡還有別的動作
    g = newGame()
    g.env.ISTimedActionQueue.add(g.craft(50, "first"))
    g.env.ISTimedActionQueue.add(g.craft(25, "second"))
    g.run()
    is("連開兩罐、份量不同：各吃各的", table.concat(g.eats, ","), "first:0.5,second:0.25")
    g = newGame({ after = function(game)
        local add = game.env.ISHandcraftAction.performRecipe
        game.env.ISHandcraftAction.performRecipe = function(self) add(self) end
    end, before = function(game)
        local inner = game.env.ISHandcraftAction.performRecipe
        game.env.ISHandcraftAction.performRecipe = function(self)
            inner(self)
            local other = game.food("other")
            game.inv:AddItem(other)
            game.env.ISTimedActionQueue.add(game.env.ISEatFoodAction:new(self.character, other, 0))
            game.wrapped = (game.wrapped or 0) + 1
        end
    end })
    g.open(50)
    is("別的 MOD 先包一層、後包一層：只吃一次對的份量；它自己排的吃動作不碰", table.concat(g.eats, ","), "can:0.5,other:0")
    is("別的 MOD 那一層只跑一次", g.wrapped, 1)
    -- 別的 MOD 先包一層，替同一罐再排一個動作
    local function alsoQueues(kind, percentage)
        return { before = function(game)
            local inner = game.env.ISHandcraftAction.performRecipe
            game.env.ISHandcraftAction.performRecipe = function(self)
                inner(self)
                local more = game.env.ISEatFoodAction:new(self.character, game.can, percentage)
                more.Type = kind
                table.insert(game.queue(), 2, more)
            end
        end }
    end
    g = newGame(alsoQueues("ISEatFoodAction", 0.5))
    g.open(50)
    is("別的 MOD 已經自己排了對的份量：不會吃兩次一半", table.concat(g.eats, ","), "can:0.5,can:0")
    g = newGame(alsoQueues("OtherAction", 0))
    g.open(50)
    is("同一罐、份量 0 的別種動作不碰", table.concat(g.eats, ","), "can:0,can:0.5")
    g = newGame()
    local earlier = g.food("earlier")
    g.inv:AddItem(earlier)
    g.env.ISTimedActionQueue.add(g.craft(50))
    g.env.ISTimedActionQueue.add(g.env.ISEatFoodAction:new(g.player, earlier, 0))
    g.run()
    is("前面已經排著別的 0 份量：只換剛開的那一罐", table.concat(g.eats, ","), "earlier:0,can:0.5")
    g = newGame({ before = function(game)
        game.env.ISHandcraftAction.performRecipe = function(self, a, b) game.args = tostring(a) .. tostring(b) return "x", "y" end
    end })
    local r1, r2 = g.env.ISHandcraftAction.performRecipe(g.craft(50), 1, 2)
    is("參數與回傳值原樣透傳", g.args .. tostring(r1) .. tostring(r2), "12xy")
    g = newGame({ before = function(game)
        local new = game.env.ISEatFoodAction.new
        game.env.ISEatFoodAction.new = function(self, character, item, percentage)
            local o = new(self, character, item, percentage)
            o.maxTime = 7 + percentage
            return o
        end
    end })
    g.open(50) is("別的 MOD 改過吃東西的時間：拿到正確的比例", g.maxTime, 7.5)

    -- 已經開始的動作不換：performRecipe 不在佇列裡執行時，吃的動作一排進去就開始
    g = newGame()
    local craft = g.craft(50)
    craft.logic:getRecipeData():setEatPercentage(50)
    craft:performRecipe()
    local started = g.queue()[1]
    check("已經開始的動作不換掉", started.action ~= nil and started.action.table == started)

    -- 選的不是一半或四分之一時，別的 MOD 的配方自己排一個 0 的吃動作：不碰
    for _, portion in ipairs({ 0, 100 }) do
        g = newGame()
        g.open(portion, "can", { onCreate = function(data)
            g.env.ISTimedActionQueue.add(g.env.ISEatFoodAction:new(g.player, data.created[1], 0))
        end })
        is("份量 " .. portion .. "：不介入", g.eats[1] .. "|" .. g.printed("MDFX_OpenAndEatPortion"), "can:0|0")
    end

    -- 出錯
    g = newGame()
    g = newGame({ before = function(game)
        local inner = game.env.ISHandcraftAction.performRecipe
        game.env.ISHandcraftAction.performRecipe = function(self) inner(self) error("inner boom", 0) end
    end })
    local ok, err = pcall(g.env.ISHandcraftAction.performRecipe, g.craft(50))
    is("包在裡面的那一層出錯：錯誤原樣拋出", tostring(ok) .. tostring(err), "falseinner boom")
    is("包在裡面的那一層出錯：ISEatFoodAction.new 沒有被動過", g.env.ISEatFoodAction.new, g.eatNew)
    ok = pcall(newGame().env.ISHandcraftAction.performRecipe, {})
    check("沒有份量這一欄的製作動作：和原版一樣不出錯", ok)
    g = newGame({ before = function(game)
        local new = game.env.ISEatFoodAction.new
        game.env.ISEatFoodAction.new = function(self, character, item, percentage)
            if percentage ~= 0 then error("mod boom", 0) end
            return new(self, character, item, percentage)
        end
    end })
    ok = pcall(g.open, 50)
    is("重建時出錯：不往外拋，照原版做完", tostring(ok) .. "|" .. g.left() .. "|" .. table.concat(g.eats, ",") .. "|" .. #g.queue(), "true|-15/250|can:0|0")
    is("重建時出錯：印一行", g.printed("mod boom"), 1)
    for _, refusal in ipairs({ "nil", "ignoreAction" }) do
        g = newGame({ before = function(game)
            local new = game.env.ISEatFoodAction.new
            game.env.ISEatFoodAction.new = function(self, character, item, percentage)
                if percentage ~= 0 and refusal == "nil" then return nil end
                local o = new(self, character, item, percentage)
                o.ignoreAction = percentage ~= 0
                return o
            end
        end })
        g.open(50)
        is("別的 MOD 不讓吃（" .. refusal .. "）：留著原版排的、不印", table.concat(g.eats, ",") .. "|" .. g.printed("MDFX_OpenAndEatPortion"), "can:0|0")
    end

    -- 安裝端別與重複安裝
    for _, side in ipairs({ "client", "server" }) do
        g = newGame({ [side] = true })
        is("多人（" .. side .. "）：不安裝", g.env.ISHandcraftAction.performRecipe, g.performRecipe)
        is("多人（" .. side .. "）：不印", #g.prints, 0)
    end
    is("多人伺服器：比例照原版送給玩家端", (function() local s = newGame({ server = true }) s.craft(50):complete() return s.packet end)(), 0.5)
    g = newGame()
    local once = g.env.ISHandcraftAction.performRecipe
    check("單人：有安裝", once ~= g.performRecipe)
    g.load() g.begin()
    is("重複載入、重進世界：只包一次", g.env.ISHandcraftAction.performRecipe, once)
    for _, shape in ipairs({ { "ISHandcraftAction", "performRecipe" }, { "ISEatFoodAction", "new" }, { "ISTimedActionQueue", "queues" } }) do
        ok, g = pcall(newGame, { before = function(game) rawset(game.env[shape[1]], shape[2], false) end })
        is("原版換了形狀（" .. shape[2] .. "）：不裝、印一行", ok and g.env.ISHandcraftAction.performRecipe == g.performRecipe and g.printed("NOT installed"), 1)
    end
end

S.runMain(runSuite, SOURCES, {
    { name = "整支不載入", file = "fix", whole = true },
    { name = "拿掉單人限制（玩家端）", file = "fix", from = "isClient() or isServer()", to = "isServer()" },
    { name = "拿掉單人限制（伺服器）", file = "fix", from = "isClient() or isServer()", to = "isClient()" },
    { name = "拿掉「不是全部」限制", file = "fix", from = "portion > 0 and portion < 100", to = "portion > 0" },
    { name = "拿掉「有選份量」限制", file = "fix", from = "portion > 0 and portion < 100", to = "portion < 100" },
    { name = "比例算錯", file = "fix", from = "portion / 100", to = "portion / 50" },
    { name = "整數除法", file = "fix", from = "portion / 100", to = "portion // 100" },
    { name = "不看是不是 0（官方修好後也介入）", file = "fix", from = "eat.percentage ~= 0 or ", to = "" },
    { name = "不看是不是剛開的那一罐", file = "fix", from = " and list[i].item == item", to = "" },
    { name = "不看是不是吃的動作", file = "fix", from = "list[i].Type == \"ISEatFoodAction\" and ", to = "" },
    { name = "同一份已經排了兩次還換", file = "fix", from = "if eat then return end", to = "" },
    { name = "重建拿到 nil 也放進去", file = "fix", from = "not new or new.ignoreAction", to = "new and new.ignoreAction" },
    { name = "不讓吃的也放進去", file = "fix", from = "not new or new.ignoreAction", to = "not new" },
    { name = "沒有份量那一欄就出錯", file = "fix", from = "action.eatPercentage or 0", to = "action.eatPercentage" },
    { name = "已經開始的也換", file = "fix", from = " or eat.action", to = "" },
    { name = "多排一次而不是換掉", file = "fix", from = "list[at] = ", to = "list[#list + 1] = " },
    { name = "出錯往外拋", file = "fix", from = "pcall(resize, action, portion)", to = "true, resize(action, portion)" },
    { name = "回傳值沒有透傳", file = "fix", from = "return ...\n", to = "return nil\n" },
    { name = "重進世界再包一次", file = "fix", from = "    if ISHandcraftAction[NAME] then return end\n", to = "" },
    { name = "不驗形狀", file = "fix", from = "if not shapeOk() then", to = "if false then" },
})
