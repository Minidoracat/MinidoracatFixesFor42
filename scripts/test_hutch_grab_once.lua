-- MDFX_HutchGrabOnce 離線自我檢查
-- 用法（repo 根目錄，Lua 5.2 以上）： lua scripts/test_hutch_grab_once.lua [--mutants]
--
-- 照載本機遊戲的原版 ISBaseObject、ISBaseTimedAction、ISTimedActionQueue、ISUnequipAction、ISHutchGrabAnimal、ISHutchGrabCorpseAction、
-- ISHutchUI（PZ_HOME 可改安裝目錄），按的是原版 ISHutchRoost:onButtonGrab；Java 端照 42.23.0 的形狀模擬：
--   * 排到就馬上問一次 isValid，成立當場開始（:5471-5477）；之後每個 tick 先問，不成立就 stop；到時間單人先 perform 再 complete（IsoGameCharacter.java:9190-9224）
--   * 多人由伺服器依背包裡的物品編號找東西來做 complete，找不到就拒絕，客戶端收到拒絕就 stop（ActionManager.java、LuaTimedActionNew.java:92-149）
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。
local MOD_FILE = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_HutchGrabOnce.lua"
local VANILLA = (os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid") .. "/media/lua/"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return s
end
local SOURCE = readFile(MOD_FILE)
local ENGINE = {
    readFile(VANILLA .. "shared/ISBaseObject.lua"),
    readFile(VANILLA .. "shared/TimedActions/ISBaseTimedAction.lua"),
    readFile(VANILLA .. "client/TimedActions/ISTimedActionQueue.lua"),
    readFile(VANILLA .. "shared/TimedActions/ISUnequipAction.lua"),
    readFile(VANILLA .. "shared/TimedActions/Animals/ISHutchGrabAnimal.lua"),
    readFile(VANILLA .. "shared/TimedActions/Animals/ISHutchGrabCorpseAction.lua"),
    readFile(VANILLA .. "client/ISUI/Hutch/ISHutchUI.lua"),
}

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

-- opt：client（多人）、exists（停用檔）、far（要先走過去）、before(env, g)（載入本補丁之前）
local function newGame(src, opt)
    opt = opt or {}
    local g = { prints = {}, ground = {}, stopped = 0, drops = 0, missing = 0, far = opt.far }
    local env = setmetatable({}, { __index = function(_, k)
        local v = _G[k]
        if v == nil and k ~= "MDFX_HutchGrabOnce" then return STUB end
        return v
    end })
    g.env, env._G = env, env
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        g.prints[#g.prints + 1] = table.concat(parts, " ")
    end
    env.require = noop
    env.Events = { OnGameStart = newEvent(), OnTick = newEvent() }
    env.isClient = function() return opt.client == true end
    env.isServer = no
    env.getModStorage = function() return { exists = function(_, name) g.asked = name return opt.exists end } end
    env.instanceof = function(o, kind) return type(o) == "table" and (o.kind == kind or (kind == "IsoGameCharacter" and o.kind == "IsoPlayer")) end
    env.table = setmetatable({ wipe = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = table })
    env.ISLogSystem = { logAction = noop }
    env.ISInventoryPage = {}
    env.ISWearClothing = { isStopOnWalk = no }
    env.ISTransferAction = { GetDropItemOffset = function() return 0, 0, 0 end }
    env.isForceDropHeavyItem = function(item) return item ~= nil and item.heavy == true end
    env.forceDropHeavyItems = noop
    env.sendEquip, env.sendRemoveItemFromContainer, env.sendAddItemToContainer, env.triggerEvent = noop, noop, noop, noop
    env.getPlayerData = function() return nil end
    env.HaloTextHelper = { addBadText = noop }
    env.ISCollapsableWindowJoypad = { derive = function(self) return setmetatable({}, { __index = self }) end }
    env.ISPanel, env.ISPanelJoypad, env.ISUI3DModel = env.ISCollapsableWindowJoypad, env.ISCollapsableWindowJoypad, env.ISCollapsableWindowJoypad

    local inv = { items = {} }
    inv.Remove = function(_, item) inv.items[item.id] = nil end
    inv.AddItem = function(_, item) inv.items[item.id] = item item.container = inv end
    inv.setDrawDirty = noop
    local ids = 0
    function g.item(o)
        ids = ids + 1
        o = o or {}
        o.id = ids
        o.getName, o.getUnequipSound = function() return "item" end, function() return nil end
        o.setJobDelta, o.setJobType = noop, noop
        o.IsClothing, o.IsInventoryContainer, o.canBeActivated, o.isActivated, o.hasTag = no, no, no, no, no
        o.isTwoHandWeapon = function() return o.twoHand == true end
        o.isRequiresEquippedBothHands = function() return o.both == true end
        o.getContainer = function() return o.container end
        o.setAnimal = function(self, a) self.animal = a end
        return o
    end
    env.instanceItem = function() return g.item({ heavy = true }) end

    local running
    local player = { kind = "IsoPlayer", setIsFarming = noop, isFarming = no, setTimedActionToRetrigger = noop, getTimedActionToRetrigger = function() return nil end,
        isTimedActionInstant = no, isLocalPlayer = function() return true end, getPlayerNum = function() return 0 end, removeWornItem = noop,
        isAsleep = function() return g.asleep == true end, isDraggingCorpse = function() return g.dragging == true end }
    player.getPrimaryHandItem = function() return player.primary end
    player.getSecondaryHandItem = function() return player.secondary end
    player.setPrimaryHandItem = function(_, i) player.primary = i end
    player.setSecondaryHandItem = function(_, i) player.secondary = i end
    player.getInventory = function() return inv end
    player.getWornItems = function() return { contains = no } end
    player.getCurrentSquare = function() return { AddWorldInventoryItem = function(_, item) g.ground[#g.ground + 1] = item end } end
    player.StartAction = function(_, a) running = a a.started = a.table:isValid() == true end
    player.StopAllActionQueue = function() local a = running running = nil if a and a.started then a.table:stop() end end
    player.getCharacterActions = function() return { contains = function(_, a) return a == running end, isEmpty = function() return running == nil end } end
    g.player = player
    env.getPlayerHotbar = function() return { isItemAttached = no, chr = player } end
    env.getSpecificPlayer = function() return player end

    env.LuaTimedActionNew = { new = function(tbl)
        local a = { table = tbl, ticks = 0 }
        a.isStarted = function() return a.started == true end
        a.hasStalled = no
        a.getJobDelta = function() return 0 end
        return a
    end }
    local function complete(t)
        if t.Type == "ISUnequipAction" then g.drops = g.drops + 1 end
        t:complete()
    end
    function g.step(n)
        for _ = 1, n or 1 do
            local a = running
            if a then
                local t = a.table
                if not t:isValid() then
                    running = nil
                    if a.started then g.stopped = g.stopped + 1 t:stop() end
                else
                    a.ticks = a.ticks + 1
                    if a.ticks >= 3 then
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

    for i, code in ipairs(ENGINE) do assert(load(code, "@vanilla" .. i, "t", env))() end
    env.ISBaseTimedAction.adjustMaxTime = function(_, time) return time end -- 心情與傷勢
    env.ISTimedActionQueue.onTick = noop
    env.Events.OnTick.fns = { function() for _, q in pairs(env.ISTimedActionQueue.queues) do q:tick() end end }
    -- 走過去：同一個類別名稱
    env.ISWalkToTimedAction = env.ISBaseTimedAction:derive("ISWalkToTimedAction")
    env.ISWalkToTimedAction.isValid = function() return true end
    env.ISWalkToTimedAction.complete = noop
    env.luautils = { walkAdj = function(p)
        env.ISTimedActionQueue.clear(p)
        if g.far then env.ISTimedActionQueue.add(env.ISWalkToTimedAction:new(p)) end
        return not g.unreachable
    end }
    env.DebugType = { Action = { warn = noop } }

    -- 雞舍：0 號格活的、1 號格死的有屍體、2 號格死的還沒有屍體、3 號格空的
    local animals = { [0] = { id = "a0" }, [1] = { id = "a1", dead = true }, [2] = { id = "a2", dead = true } }
    local body = g.item({ heavy = true })
    for _, a in pairs(animals) do a.isDead = function() return a.dead == true end a.playBreedSound = noop end
    g.animals, g.body = animals, body
    g.hutch = { getAnimal = function(_, i) return animals[i] end, getEntrySq = noop, sync = noop, getDeadBody = function(_, i)
        if i == 1 and animals[1] then return { getItem = function() return body end } end
        return nil
    end, removeAnimal = function(_, a) for i, b in pairs(animals) do if a == b then animals[i] = nil end end end }

    g.vanilla = env.ISHutchRoost.onButtonGrab
    if opt.before then opt.before(env, g) end
    g.load = function() assert(load(src, "fix", "t", env))() end
    g.load()
    function g.begin() for _, fn in ipairs(env.Events.OnGameStart.fns) do fn() end end
    g.begin()

    function g.hold(a, b)
        player.primary, player.secondary = a, b
        if a then inv:AddItem(a) end
        if b then inv:AddItem(b) end
    end
    function g.roost(index) return setmetatable({ index = index or 0, playerObj = player, hutchUI = { hutch = g.hutch } }, { __index = env.ISHutchRoost }) end
    function g.press(index) return g.roost(index):onButtonGrab() end
    function g.queue() return env.ISTimedActionQueue.getTimedActionQueue(player).queue end
    function g.types()
        local t = {}
        for i, a in ipairs(g.queue()) do t[i] = a.Type:gsub("^IS", ""):gsub("Action$", ""):gsub("TimedAction$", ""):gsub("^Timed$", "?") end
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
local function heavy(g) return g.item({ heavy = true }) end

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then print(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label, (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or "")) end
    end

    -- 對照：沒有修正
    for _, mp in ipairs({ false, true }) do
        local who = mp and "多人" or "單人"
        local g = newGame(VANILLA_ONLY, { client = mp })
        local bird = heavy(g)
        g.hold(bird, bird)
        g.press(0)
        check("對照：" .. who .. "抱著動物按，原版排兩次放下", g.types() == "Unequip>Unequip>HutchGrabAnimal", g.types())
        g.step(60)
        check("　做完第一次放下就中斷，沒抱到", g.player.primary == nil and g.animals[0] ~= nil and #g.ground == 1 and #g.queue() == 0 and g.drops == 1, g.drops)
        check("　多人的第二次在伺服器找不到東西", g.missing == (mp and 1 or 0), g.missing)
    end

    for _, mp in ipairs({ false, true }) do
        local who = mp and "多人" or "單人"
        local function game(o)
            o = o or {}
            o.client, o.exists = mp, false
            return newGame(src, o)
        end
        -- 抱著同一件
        for _, c in ipairs({ { "動物或屍體", { heavy = true } }, { "雙手武器", { twoHand = true } }, { "要用兩手拿的東西", { both = true } }, { "用兩手拿的一般東西", {} } }) do
            local g = game()
            local item = g.item(c[2])
            g.hold(item, item)
            g.press(0)
            local queue = g.queue()
            check(who .. "兩手拿著同一件" .. c[1] .. "：只排一次放下", g.types() == "Unequip>HutchGrabAnimal" and queue[1].item == item, g.types())
            g.step(60)
            local now = g.player.primary
            check("　放下一次，接著抱起雞舍裡那隻", g.drops == 1 and g.stopped == 0 and now ~= nil and now == g.player.secondary and now.animal and now.animal.id == "a0"
                and g.animals[0] == nil and #g.ground == (c[2].heavy and 1 or 0), g.drops .. "/" .. g.stopped)
        end
        local g = game({ far = true })
        local bird = heavy(g)
        g.hold(bird, bird)
        g.press(0)
        check(who .. "從遠處按：先走過去，只排一次放下", g.types() == "WalkToTimed>Unequip>HutchGrabAnimal", g.types())
        g.step(60)
        check("　抱起雞舍裡那隻", g.player.primary ~= nil and g.player.primary ~= bird and g.animals[0] == nil)
        g = game()
        bird = heavy(g)
        g.hold(bird, bird)
        g.press(1)
        check(who .. "目標是屍體：只排一次放下", g.types() == "Unequip>HutchGrabCorpse", g.types())
        g.step(60)
        check("　抱起那具屍體", g.player.primary == g.body and g.player.secondary == g.body and g.animals[1] == nil)
        g = game()
        bird = heavy(g)
        g.hold(bird, bird)
        g.press(2)
        check(who .. "死了還沒有屍體：照原版改抱那隻，只排一次放下", g.types() == "Unequip>HutchGrabAnimal", g.types())

        -- 照原版
        g = game()
        local a, b = g.item(), g.item()
        g.hold(a, b)
        g.press(0)
        check(who .. "兩手拿不同東西：兩次都排", g.types() == "Unequip>Unequip>HutchGrabAnimal" and g.queue()[1].item == a and g.queue()[2].item == b, g.types())
        g.step(60)
        check("　兩件都放下，抱起雞舍裡那隻", g.drops == 2 and g.stopped == 0 and g.player.primary ~= nil and g.player.primary.animal ~= nil, g.drops)
        check("　沒有記錄", #g.prints == 0, g.prints[1])
        for _, c in ipairs({ { "主手", true, false }, { "副手", false, true } }) do
            g = game()
            a = g.item()
            g.hold(c[2] and a or nil, c[3] and a or nil)
            g.press(0)
            check(who .. "只有" .. c[1] .. "有東西：排一次", g.types() == "Unequip>HutchGrabAnimal" and g.queue()[1].item == a, g.types())
        end
        g = game()
        g.press(0)
        check(who .. "空手：直接抱", g.types() == "HutchGrabAnimal", g.types())
        g.step(60)
        check("　抱起來", g.player.primary ~= nil and g.animals[0] == nil and #g.prints == 0)
    end

    -- 一個 session 一行
    local g = newGame(src, { exists = false })
    for _ = 1, 3 do
        local bird = heavy(g)
        g.hold(bird, bird)
        g.press(0)
        g.press(0)
    end
    check("連按也只排一次；一個 session 只記一行", g.types() == "Unequip>HutchGrabAnimal" and g.printed("queued one drop") == 1 and #g.prints == 1, g.types())

    -- 不是這次排的，不碰
    g = newGame(src, { exists = false })
    local bird = heavy(g)
    g.hold(bird, bird)
    g.vanilla(g.roost(0)) -- 佇列裡留著原版排的「放下、放下、抱起」
    g.press(3)
    check("那一格剛空掉、原版什麼都沒排：舊的佇列不動", g.types() == "Unequip>Unequip>HutchGrabAnimal" and #g.prints == 0, g.types())
    g.press(0)
    check("　再按有雞的那格，長度一樣也認得出是新排的", g.types() == "Unequip>HutchGrabAnimal", g.types())
    g = newGame(src, { exists = false })
    g.unreachable = true
    bird = heavy(g)
    g.hold(bird, bird)
    g.env.ISTimedActionQueue.add(g.env.ISWalkToTimedAction:new(g.player))
    g.press(0)
    check("走不到：原本的動作照原版清掉，什麼都沒排，不出錯", #g.queue() == 0 and #g.prints == 0)
    for _, key in ipairs({ "asleep", "dragging" }) do
        g = newGame(src, { exists = false })
        g[key] = true
        bird = heavy(g)
        g.hold(bird, bird)
        g.press(0)
        check((key == "asleep" and "睡著" or "拖著屍體") .. "排不進去：不出錯、不補排", #g.queue() == 0 and #g.prints == 0)
    end
    g = newGame(src, { exists = false })
    bird = heavy(g)
    g.hold(bird, bird)
    local current = g.env.ISWalkToTimedAction:new(g.player)
    g.env.ISTimedActionQueue.add(current)
    current:beginAddingActions()
    g.press(0)
    check("插隊中：不動，計數對得上", #g.queue() == 1 + current._numAddedActions and current._numAddedActions == 3, g.types())

    -- 和別的 MOD
    local function withExtra(place)
        return newGame(src, { exists = false, before = function(env)
            local grab = env.ISHutchRoost.onButtonGrab
            env.ISHutchRoost.onButtonGrab = function(self)
                grab(self)
                table.insert(env.ISTimedActionQueue.queues[self.playerObj].queue, place, env.ISWalkToTimedAction:new(self.playerObj))
            end
        end })
    end
    for _, place in ipairs({ 2, 3, 4 }) do
        g = withExtra(place)
        bird = heavy(g)
        g.hold(bird, bird)
        g.press(0)
        check("別的 MOD 在第 " .. place .. " 個插了動作：照它排的", #g.queue() == 4 and #g.prints == 0, g.types())
    end
    -- 原函式換成照 fields 排；兩手拿著同一件，item = true 就是它
    local function withFields(fields, last)
        local game
        game = newGame(src, { exists = false, before = function(env)
            env.ISHutchRoost.onButtonGrab = function(self)
                for _, f in ipairs(fields) do if f.item == true then f.item = game.held end end
                local queue = env.ISTimedActionQueue.getTimedActionQueue(self.playerObj).queue
                for _, f in ipairs(fields) do queue[#queue + 1] = f end
                queue[#queue + 1] = last or { Type = "ISHutchGrabAnimal" }
            end
        end })
        game.held = heavy(game)
        game.hold(game.held, game.held)
        return game
    end
    for _, c in ipairs({
        { "對照：放下、放下、抱起：拿掉一個", { { Type = "ISUnequipAction", item = true }, { Type = "ISUnequipAction", item = true } }, nil, 2 },
        { "前面放下的是別件：不動", { { Type = "ISUnequipAction", item = 1 }, { Type = "ISUnequipAction", item = true } }, nil, 3 },
        { "後面放下的是別件：不動", { { Type = "ISUnequipAction", item = true }, { Type = "ISUnequipAction", item = 1 } }, nil, 3 },
        { "第二次已經開始：不動", { { Type = "ISUnequipAction", item = true }, { Type = "ISUnequipAction", item = true, action = {} } }, nil, 3 },
        { "前面那個不是放下：不動", { { Type = "Other", item = true }, { Type = "ISUnequipAction", item = true } }, nil, 3 },
        { "後面那個不是放下：不動", { { Type = "ISUnequipAction", item = true }, { Type = "Other", item = true } }, nil, 3 },
        { "最後不是抱起：不動", { { Type = "ISUnequipAction", item = true }, { Type = "ISUnequipAction", item = true } }, { Type = "Other" }, 3 },
        { "只有兩個動作：不動", { { Type = "ISUnequipAction", item = true } }, nil, 2 },
    }) do
        g = withFields(c[2], c[3])
        g.press(0)
        check(c[1], #g.queue() == c[4] and g.printed("turned itself off") == 0, #g.queue())
    end
    g = withFields({ { Type = "ISUnequipAction" }, { Type = "ISUnequipAction" } })
    g.hold(nil, nil)
    g.press(0)
    check("空手：別的 MOD 排了沒寫是哪一件的放下，不動", #g.queue() == 3)
    -- 別的 MOD 沒清舊佇列：舊的是把同一件擺好，這次只有一手拿著，新排的放下不能少
    g = newGame(src, { exists = false, before = function(env) env.luautils.walkAdj = function() return true end end })
    local pot = heavy(g)
    g.hold(pot, nil)
    g.env.ISTimedActionQueue.add(g.env.ISWalkToTimedAction:new(g.player))
    g.env.ISTimedActionQueue.add(g.env.ISUnequipAction:new(g.player, pot, 50, "place"))
    g.press(0)
    check("舊佇列留著同一件的動作、這次只有一手：不動", #g.queue() == 4, g.types())

    -- 原樣傳遞
    local seen, ok, err
    for _, held in ipairs({ true, false }) do
        g = newGame(src, { exists = false, before = function(env) env.ISHutchRoost.onButtonGrab = function() return nil, "why", nil end end })
        if held then local both = heavy(g) g.hold(both, both) end
        local got = { n = select("#", g.press(0)), g.press(0) }
        check("三個回傳值含 nil 原樣傳回" .. (held and "（兩手同一件）" or "（空手）"), got.n == 3 and got[1] == nil and got[2] == "why", got.n)
        g = newGame(src, { exists = false, before = function(env) env.ISHutchRoost.onButtonGrab = function() end end })
        if held then local both = heavy(g) g.hold(both, both) end
        check("沒有回傳值就沒有", select("#", g.press(0)) == 0 and #g.prints == 0)
    end
    g = newGame(src, { exists = false, before = function(env)
        env.ISHutchRoost.onButtonGrab = function(...) seen = { n = select("#", ...), ... } return "yes" end
    end })
    local roost = g.roost(0)
    check("參數與回傳值原樣傳遞", g.env.ISHutchRoost.onButtonGrab(roost, "x", nil) == "yes" and seen.n == 3 and seen[1] == roost and seen[2] == "x")
    g = newGame(src, { exists = false, before = function(env) env.ISHutchRoost.onButtonGrab = function() error("theirs") end end })
    ok, err = pcall(g.press, 0)
    check("原函式拋的錯照樣往外拋", not ok and tostring(err):find("theirs", 1, true) ~= nil and #g.prints == 0)

    -- 自己出錯
    g = newGame(src, { exists = false })
    g.env.ISTimedActionQueue.isCurrentActionAddingOtherActions = function() error("boom") end
    g.env.ISTimedActionQueue.clear = function(p) g.env.ISTimedActionQueue.getTimedActionQueue(p).queue = {} end
    g.env.ISTimedActionQueue.add = function(a) table.insert(g.env.ISTimedActionQueue.queues[a.character].queue, a) end
    bird = heavy(g)
    g.hold(bird, bird)
    ok = pcall(g.press, 0)
    check("自己的判斷出錯：錯誤不外漏、記一行、照原版", ok and g.printed("turned itself off") == 1 and #g.queue() == 3, g.types())
    g.env.ISTimedActionQueue.isCurrentActionAddingOtherActions = no
    g.press(0)
    check("出錯後整個 session 停用", #g.queue() == 3 and #g.prints == 1, g.types())
    g = newGame(src, { exists = false, before = function(env) env.ISHutchRoost.onButtonGrab = function() return "kept" end end })
    ok, err = pcall(g.env.ISHutchRoost.onButtonGrab, setmetatable({}, { __index = function() error("not bound") end }))
    check("按之前的判斷出錯：錯誤不外漏、回傳值照舊、記一行", ok and err == "kept" and g.printed("turned itself off") == 1, err)

    -- 不裝
    g = newGame(src, { exists = true })
    check("有停用檔：不包裝、記一行", g.env.ISHutchRoost.onButtonGrab == g.vanilla and g.printed("turned off by MDFX_HutchGrabOnce_off.txt") == 1 and #g.prints == 1)
    check("停用檔名稱", g.asked == "MDFX_HutchGrabOnce_off.txt", g.asked)
    g = newGame(src, {})
    check("看不出有沒有停用檔：不包裝、印 NOT installed", g.env.ISHutchRoost.onButtonGrab == g.vanilla and g.printed("NOT installed") == 1)
    g = newGame(src, { before = function(env) env.getModStorage = function() error("no storage") end end })
    check("查停用檔拋錯：不包裝、印 NOT installed", g.env.ISHutchRoost.onButtonGrab == g.vanilla and g.printed("NOT installed") == 1)
    for _, c in ipairs({
        { "ISHutchRoost 不在", function(env) env.ISHutchRoost = false end },
        { "onButtonGrab 不在", function(env) env.ISHutchRoost.onButtonGrab = false end },
        { "ISTimedActionQueue 不在", function(env) env.ISTimedActionQueue = false end },
        { "queues 不在", function(env) env.ISTimedActionQueue.queues = false end },
        { "isCurrentActionAddingOtherActions 不在", function(env) env.ISTimedActionQueue.isCurrentActionAddingOtherActions = false end },
    }) do
        ok, g = pcall(newGame, src, { exists = false, before = c[2] })
        check("形狀不符（" .. c[1] .. "）：不包裝、印 NOT installed", ok and g.printed("shape changed") == 1 and #g.prints == 1, ok or g)
    end
    g = newGame(src, { exists = false })
    local wrapped = g.env.ISHutchRoost.onButtonGrab
    g.begin()
    g.load()
    g.begin()
    check("重複載入、再觸發都不重複包裝", wrapped ~= g.vanilla and g.env.ISHutchRoost.onButtonGrab == wrapped)
    return checks, failures
end

local MUTANTS = {
    { "拿掉防重複載入", "if MDFX_HutchGrabOnce then return end", "" },
    { "再觸發重複包裝", "    if installed then return end\n", "" },
    { "不看停用檔", "if not ok or isOff ~= false then", "if not ok then" },
    { "看不出停用檔也裝", "isOff ~= false", "isOff" },
    { "查停用檔拋錯也裝", "if not ok or isOff ~= false then", "if ok and isOff ~= false then" },
    { "拿掉查停用檔的 pcall", "pcall(function() return getModStorage():exists(OFF_FILE) end)", "true, getModStorage():exists(OFF_FILE)" },
    { "形狀檢查不看 ISHutchRoost", 'type(ISHutchRoost) ~= "table" or ', "" },
    { "形狀檢查不看 onButtonGrab", 'type(ISHutchRoost.onButtonGrab) ~= "function" or ', "" },
    { "形狀檢查不看 ISTimedActionQueue", 'type(ISTimedActionQueue) ~= "table"\n        or ', "" },
    { "形狀檢查不看 queues", 'type(ISTimedActionQueue.queues) ~= "table" or ', "" },
    { "形狀檢查不看插隊判斷", ' or type(ISTimedActionQueue.isCurrentActionAddingOtherActions) ~= "function"', "" },
    { "佇列空的也往下看", "last == nil or ", "" },
    { "只有一手也管", "item ~= player:getSecondaryHandItem()", "false" },
    { "空手也往下看", "item == nil or ", "" },
    { "舊的佇列也動", "last == seen.last or ", "" },
    { "最後不是抱起也動", " or not GRAB[last.Type]", "" },
    { "不管抱活的", "ISHutchGrabAnimal = true, ", "" },
    { "不管抱屍體", ", ISHutchGrabCorpseAction = true", "" },
    { "插隊中也動", "    if queue:isCurrentActionAddingOtherActions() then return end", "" },
    { "不看前面那個是不是放下", 'first == nil or first.Type ~= "ISUnequipAction" or ', "first == nil or " },
    { "只有兩個動作時拋錯", "first == nil or first.Type", "first.Type" },
    { "不看後面那個是不是放下", ' or second.Type ~= "ISUnequipAction"', "" },
    { "不看前面放下的是哪一件", "first.item ~= seen.item or ", "" },
    { "不看後面放下的是哪一件", "second.item ~= seen.item or ", "" },
    { "已經開始的也拿掉", " or second.action ~= nil", "" },
    { "拿掉的是第一次", "table.remove(list, n - 1)", "table.remove(list, n - 2)" },
    { "拿掉的是抱起", "table.remove(list, n - 1)", "table.remove(list, n)" },
    { "不拿掉", "    table.remove(list, n - 1)\n", "" },
    { "不傳後面的參數", "onButtonGrab(self, ...)", "onButtonGrab(self)" },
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
