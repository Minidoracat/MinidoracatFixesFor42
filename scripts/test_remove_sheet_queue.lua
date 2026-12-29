-- MDFX_RemoveSheetQueue 離線自我檢查（玩家端＋伺服器端）
-- 用法（repo 根目錄，Lua 5.2 以上）： lua scripts/test_remove_sheet_queue.lua [--mutants]
--
-- 照載本機遊戲的原版 ISBaseObject、ISBaseTimedAction、ISTimedActionQueue、ISRemoveSheetAction（PZ_HOME 可改安裝目錄）；Java 端照 42.23.0 的形狀模擬：
--   * 每位玩家一條 characterActions。每個 tick 先問 isValid；沒開始就 waitToStart；不成立而且已開始才叫 stop，之後把舊動作移出（IsoGameCharacter.java:9190-9226）
--   * StartAction 清空 characterActions、放進新動作，成立就馬上開始，在 stop 裡面也一樣（:5471-5477）；走開是 stop 之後整條清空（:5533-5549）
--   * stop 先跑 Lua，再通知伺服器取消舊的那一個（LuaTimedActionNew.java:143-155）；伺服器接受新動作時先停掉那位玩家的舊動作，拒絕時不動（NetTimedActionPacket.java:65-86）
--   * 伺服器到時間直接 complete，不再問 isValid，回 true 送做完、回 false 送拒絕（ActionManager.java:69-112）；床單移除、給床單、結果三則依序到，門的那一則走另一個通道
--   * 窗簾的 removeSheet 不看還在不在就給床單（IsoCurtain.java:56-61）；門會看（IsoDoor.java:2381-2382）
--   * Java 方法出錯時 Lua 只看到 nil（MethodCaller.java:35-43）
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。
local FIXES = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/"
local VANILLA = (os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid") .. "/media/lua/"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("a"):gsub("\r\n", "\n")
    f:close()
    return s
end
local SOURCE = {
    client = readFile(FIXES .. "client/Fixes/MDFX_RemoveSheetQueue.lua"),
    server = readFile(FIXES .. "server/Fixes/MDFX_RemoveSheetQueueServer.lua"),
}
local GUARD = readFile(FIXES .. "shared/Fixes/MDFX_Guard.lua")
local ENGINE = {
    readFile(VANILLA .. "shared/ISBaseObject.lua"),
    readFile(VANILLA .. "shared/TimedActions/ISBaseTimedAction.lua"),
    readFile(VANILLA .. "client/TimedActions/ISTimedActionQueue.lua"),
    readFile(VANILLA .. "shared/TimedActions/ISRemoveSheetAction.lua"),
}
local LENGTH = 5 -- 拆一片幾個 tick

local function noop() end
local function newEvent()
    local ev = { fns = {} }
    function ev.Add(fn) ev.fns[#ev.fns + 1] = fn end
    function ev.fire() for _, fn in ipairs(ev.fns) do fn() end end
    return ev
end

-- 一端的 Lua 環境：client 或 server
local function newEnv(g, side, exists)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        g.prints[#g.prints + 1] = side .. " " .. table.concat(parts, " ")
    end
    env.require, env.noise = noop, noop
    env.Events = { OnGameStart = newEvent(), OnGameBoot = newEvent(), OnTick = newEvent() }
    env.isClient = function() return side == "client" end
    env.isServer = function() return side == "server" end
    env.getModStorage = function() return { exists = function(_, name) g.asked = name return exists end } end
    env.instanceof = function(o, kind) return type(o) == "table" and o.kind == kind end
    env.ISLogSystem = { logAction = noop }
    env.DebugType = { Action = { warn = noop } }
    env.table = setmetatable({ wipe = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = table })
    for _, state in ipairs({ "ClimbThroughWindowState", "ClimbOverFenceState", "ClimbOverWallState", "ClimbState", "ClimbDownState",
        "CloseWindowState", "OpenWindowState", "ForceOpenState", "PlayerHitReactionState", "PlayerHitReactionPVPState" }) do
        env[state] = { instance = function() return state end }
    end
    for i, code in ipairs(ENGINE) do assert(load(code, "@vanilla" .. i, "t", env))() end
    env.ISBaseTimedAction.adjustMaxTime = function(_, time) return time end -- 心情與傷勢
    return env
end

-- opt：client（預設 true；false＝單人）、exists／serverExists（停用檔）、doorLag／lag（門狀態、其餘訊息晚幾個 tick 到）、
--      cancelLag（客戶端的取消晚幾個 tick 到伺服器）、before（改原版環境）、beforeServer
local function newGame(src, opt)
    opt = opt or {}
    local g = { prints = {}, tick = 0, down = {}, up = {}, server = {}, players = {}, nextId = 0 }
    local lag, doorLag, cancelLag = opt.lag or 1, opt.doorLag or 1, opt.cancelLag or 1
    local env = newEnv(g, "client", opt.exists)
    if opt.client == false then env.isClient = function() return false end end
    local far = newEnv(g, "server", opt.serverExists)
    g.env, g.far = env, far

    local function post(list, wait, fn) list[#list + 1] = { at = g.tick + wait, fn = fn } end
    local function deliver(name)
        local list = g[name]
        g[name] = {}
        for _, m in ipairs(list) do
            if m.at <= g.tick then m.fn() else g[name][#g[name] + 1] = m end
        end
    end

    -- 門窗的床單：here＝客戶端看到的，there＝伺服器的
    function g.curtain()
        local c = { here = true, there = true }
        c.near = { kind = "IsoCurtain", getObjectIndex = function() return c.here and 3 or -1 end }
        c.near.pair = c
        c.away = { kind = "IsoCurtain", getObjectIndex = function() return c.there and 3 or -1 end }
        c.away.removeSheet = function(_, chr)
            if c.there then c.there = false post(g.down, lag, function() c.here = false end) end
            chr.sheets = chr.sheets + 1
        end
        return c
    end
    function g.door()
        local d = { here = true, there = true, index = 2 }
        d.near = { kind = "IsoDoor", getObjectIndex = function() return d.index end }
        d.near.HasCurtains = function() return d.here and d.near or nil end
        d.near.pair = d
        d.away = { kind = "IsoDoor", getObjectIndex = function() return d.index end }
        d.away.removeSheet = function(_, chr)
            if not d.there then return end
            d.there = false
            post(g.down, doorLag, function() d.here = false end)
            chr.sheets = chr.sheets + 1
        end
        return d
    end

    function g.join()
        local p = { sheets = 0, actions = {}, performed = {}, stopped = 0, begun = 0, farming = 0 }
        p.setTimedActionToRetrigger, p.getTimedActionToRetrigger, p.faceThisObjectAlt, p.setMetabolicTarget, p.playSound = noop, noop, noop, noop, noop
        p.setIsFarming = function(_, on) assert(on == false) p.farming = p.farming + 1 end
        p.isTimedActionInstant = function() return false end
        p.isCurrentState = function(_, state) return p.state == state end
        p.shouldBeTurning = function() return p.turning end
        p.getCharacterActions = function() return { contains = function(_, a) return a ~= nil and p.actions[1] == a end } end
        p.StartAction = function(_, a)
            p.actions = { a }
            if a.valid() then a.waitToStart() end
        end
        g.players[#g.players + 1] = p
        return p
    end
    g.player = g.join()

    env.Metabolics = { HeavyDomestic = 1 }
    env.LuaTimedActionNew = { new = function(t, chr)
        local a = {}
        a.setActionAnim, a.setOverrideHandModelsObject = noop, noop
        a.isStarted = function() return a.started end
        a.hasStalled = function() return false end
        a.forceStop = function() a.stopNow = true end
        a.valid = function()
            local ok, valid = pcall(t.isValid, t)
            if not ok then g.threw = tostring(valid) end
            return ok and valid == true
        end
        a.waitToStart = function()
            if t:waitToStart() then return end
            a.started = true
            chr.begun = chr.begun + 1
            t:start()
            g.nextId = g.nextId + 1
            local id = g.nextId
            a.id = id
            local pair = t.item and t.item.pair
            post(g.up, 0, function()
                if opt.reject == true or opt.reject == id then post(g.down, lag, function() a.rejected = true end) return end
                for i = #g.server, 1, -1 do if g.server[i].chr == chr then table.remove(g.server, i) end end
                local job = { id = id, chr = chr, ends = g.tick + LENGTH }
                job.done = function(ok) post(g.down, lag, function() if ok then a.done = true else a.rejected = true end end) end
                if pair then
                    local copy = setmetatable({ character = chr, item = pair.away }, far.ISRemoveSheetAction)
                    far.ISRemoveSheetAction.__index = far.ISRemoveSheetAction
                    job.run = function() return copy:complete() end
                else
                    job.run = function() return true end
                end
                g.server[#g.server + 1] = job
            end)
        end
        a.stop = function()
            chr.stopped = chr.stopped + 1
            local ok, err = pcall(t.stop, t)
            if not ok then g.threw = tostring(err) end
            post(g.up, cancelLag, function()
                for i = #g.server, 1, -1 do if g.server[i].id == a.id then table.remove(g.server, i) end end
            end)
        end
        a.perform = function() chr.performed[#chr.performed + 1] = t t:perform() end
        return a
    end }

    function g.step(n)
        for _ = 1, n or 1 do
            g.tick = g.tick + 1
            deliver("up")
            local rest = {}
            for _, job in ipairs(g.server) do
                if job.ends <= g.tick then
                    g.results = g.results or {}
                    g.results[#g.results + 1] = job.run()
                    job.done(g.results[#g.results])
                else
                    rest[#rest + 1] = job
                end
            end
            g.server = rest
            deliver("down")
            for _, p in ipairs(g.players) do
                local a = p.actions[1]
                if a then
                    local valid = a.valid()
                    if valid and not a.started then
                        a.waitToStart()
                    elseif valid then
                        if a.done then a.complete = true elseif a.rejected then a.stopNow = true end
                    end
                    if not valid or a.complete or a.stopNow then
                        if a.complete then a.perform() elseif a.started then a.stop() end
                        if p.actions[1] == a then table.remove(p.actions, 1) end
                    end
                end
            end
            env.ISTimedActionQueue.onTickQueues()
        end
    end
    -- 原版的 onTick 還管遊戲速度，這裡只要它巡每條佇列的那一半
    env.ISTimedActionQueue.onTickQueues = function()
        for _, queue in pairs(env.ISTimedActionQueue.queues) do queue:tick() end
    end
    function g.walk(p) -- StopAllActionQueueWalking
        local a = p.actions[1]
        if not a then return end
        if a.started then a.stop() end
        p.actions = {}
    end

    g.vanilla = { isValid = env.ISRemoveSheetAction.isValid, stop = env.ISRemoveSheetAction.stop }
    g.vanillaComplete = far.ISRemoveSheetAction.complete
    if opt.before then opt.before(env, g) end
    if opt.beforeServer then opt.beforeServer(far, g) end
    g.load = function() assert(load(src.client, "client", "t", env))() end
    g.load()
    env.Events.OnGameStart.fire()
    assert(load(GUARD, "guard", "t", far))()
    g.loadServer = function() assert(load(src.server, "server", "t", far))() end
    g.loadServer()
    far.Events.OnGameBoot.fire()

    function g.take(p, ...)
        for _, o in ipairs({ ... }) do env.ISTimedActionQueue.add(env.ISRemoveSheetAction:new(p, o.near)) end
    end
    function g.other(p, class) -- 排在後面的別種動作
        local act = class or env.ISBaseTimedAction:derive("Other")
        act.isValid = act.isValid ~= env.ISBaseTimedAction.isValid and act.isValid or function() return true end
        act.complete = noop
        local o = act:new(p)
        env.ISTimedActionQueue.add(o)
        return o
    end
    function g.waiting(p) return #env.ISTimedActionQueue.getTimedActionQueue(p).queue end
    function g.printed(needle)
        local n = 0
        for _, line in ipairs(g.prints) do if line:find(needle, 1, true) then n = n + 1 end end
        return n
    end
    return g
end

local VANILLA_ONLY = { client = "local x = 1", server = "local x = 1" }

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then print(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label, (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or "")) end
    end
    local function game(extra, from)
        local opt = { exists = false, serverExists = false }
        for k, v in pairs(extra or {}) do opt[k] = v end
        return newGame(from or src, opt)
    end

    -- 對照：沒有修正時真的只拆第一片，兩人同時拆會多一張
    local g = game(nil, VANILLA_ONLY)
    local p = g.player
    local a, b, c = g.curtain(), g.door(), g.curtain()
    g.take(p, a, b, c)
    g.step(80)
    check("對照：原版連拆三片只拆第一片，佇列被清空", not a.there and b.there and c.there and p.sheets == 1 and p.stopped == 1 and g.waiting(p) == 0, p.sheets)
    g = game(nil, VANILLA_ONLY)
    local q = g.join()
    a = g.curtain()
    g.take(g.player, a) g.take(q, a)
    g.step(40)
    check("對照：原版兩人同時拆同一片窗簾，合計多兩張", g.player.sheets + q.sheets == 2, g.player.sheets + q.sheets)

    -- 連拆，訊息的各種先後
    for _, lags in ipairs({ { 1, 1 }, { 1, 4 }, { 4, 1 }, { 0, 0 }, { 6, 2 } }) do
        g = game({ lag = lags[1], doorLag = lags[2] })
        p = g.player
        a, b, c = g.curtain(), g.door(), g.curtain()
        local d = g.curtain()
        g.take(p, a, b, c, d)
        local after = g.other(p)
        g.step(120)
        check("連拆窗、門、窗、窗，再接別的動作：全部做完（門晚 " .. lags[2] .. "、其餘晚 " .. lags[1] .. " 個 tick）",
            not a.there and not b.there and not c.there and not d.there and p.performed[#p.performed] == after and g.waiting(p) == 0, #p.performed)
        check("　剛好拿回四張，每個動作只開始一次", p.sheets == 4 and p.begun == 5, p.sheets .. "/" .. p.begun)
    end
    check("一個 session 只記一行", g.printed("kept the action queue") == 1 and #g.prints == 1, #g.prints)
    check("動作結束時照原版把耕作狀態關掉", p.farming >= 5, p.farming)
    check("沒有錯誤漏出來", g.threw == nil, g.threw)

    g = game()
    p = g.player
    g.take(p, g.curtain())
    g.step(20)
    check("後面沒有排東西：佇列清空，狀態正常", g.waiting(p) == 0 and #p.actions == 0 and p.sheets == 1 and g.env.ISTimedActionQueue.getTimedActionQueue(p).current == nil)

    -- 兩人拆同一片：先後差幾個 tick 都只多一張
    for gap = 0, LENGTH + 2 do
        for _, kind in ipairs({ "curtain", "door" }) do
            g = game({ cancelLag = 3 })
            p, q = g.player, g.join()
            a, b = g[kind](), g.curtain()
            g.take(p, a)
            g.step(gap)
            g.take(q, a, b)
            g.step(60)
            check("兩人拆同一片（" .. kind .. "，差 " .. gap .. " 個 tick）：合計剛好一張，沒有人卡住",
                not a.there and p.sheets + q.sheets - (b.there and 0 or 1) == 1 and g.waiting(p) == 0 and g.waiting(q) == 0 and #p.actions == 0 and #q.actions == 0,
                p.sheets .. "+" .. q.sheets)
        end
    end
    g = game()
    p, q = g.player, g.join()
    a, b = g.curtain(), g.curtain()
    g.take(p, a)
    g.step(2)
    g.take(q, a, b)
    g.step(5)
    check("被別人先拆走：馬上通知伺服器取消自己那一個，接著拆下一片", q.stopped == 1 and q.sheets == 0 and q.begun == 2 and #g.server == 1 and g.printed("no sheet given") == 0, #g.server)
    g.step(20)
    check("　下一片照樣拆到", not b.there and q.sheets == 1)
    g = game({ cancelLag = 3 })
    p, q = g.player, g.join()
    a = g.curtain()
    g.take(p, a) g.take(q, a)
    g.step(30)
    check("同時拆同一片窗簾：伺服器記一行、後做完的那位照樣算做完", g.printed("server [MinidoracatFixes] MDFX_RemoveSheetQueue: a curtain was already down") == 1 and g.results[1] == true and g.results[2] == true)

    -- 照原版中斷
    g = game()
    p = g.player
    a, b = g.curtain(), g.curtain()
    g.take(p, a, b)
    g.step(3)
    g.walk(p)
    g.step(20)
    check("拆到一半走開：兩片都還在、沒拿到床單、後面的不做", a.there and b.there and p.sheets == 0 and g.waiting(p) == 0 and p.begun == 1, p.begun)
    g = game({ lag = 3 })
    p = g.player
    a, b = g.curtain(), g.curtain()
    g.take(p, a, b)
    g.step(LENGTH + 2)
    a.here = false
    g.walk(p)
    g.step(20)
    check("床單剛好不見的那一刻走開（還沒問過成不成立）：照原版中斷，下一片不做", b.there and g.waiting(p) == 0 and p.begun == 1, p.begun)
    g = game({ reject = true })
    p = g.player
    a, b = g.curtain(), g.curtain()
    g.take(p, a, b)
    g.step(20)
    check("床單還在時被伺服器拒絕：照原版中斷", a.there and b.there and p.stopped == 1 and g.waiting(p) == 0)
    local refused
    g = game({ beforeServer = function(env)
        local complete = env.ISRemoveSheetAction.complete
        env.ISRemoveSheetAction.complete = function(self) return complete(self) and self.item ~= refused end
    end })
    p = g.player
    a, b = g.door(), g.curtain()
    refused = a.away
    g.take(p, a, b)
    g.step(40)
    check("拆掉了、伺服器卻回拒絕，兩則同一刻到：看到床單不見，接著拆下一片", not a.there and not b.there and p.sheets == 2 and g.results[1] == false and g.waiting(p) == 0)
    -- 被別人先拆走而接著做的下一個被伺服器拒絕：舊的那一個靠自己的取消通知停掉，不靠新動作
    g = game({ reject = 3 })
    p, q = g.player, g.join()
    a, b = g.curtain(), g.curtain()
    g.take(p, a)
    g.step(2)
    g.take(q, a, b)
    g.step(20)
    check("接著做的下一個被拒絕：舊的照樣取消、合計一張、沒有人卡住", b.there and p.sheets + q.sheets == 1 and #g.server == 0 and g.waiting(q) == 0 and #g.results == 1, g.results and #g.results)
    g = game()
    p = g.player
    a, b = g.door(), g.curtain()
    g.take(p, a, b)
    g.step(3)
    a.index = -1
    g.step(20)
    check("門在拆到一半時被打掉：照原版中斷", b.there and g.waiting(p) == 0 and p.begun == 1)
    g = game()
    p = g.player
    p.turning = true
    a, b = g.curtain(), g.curtain()
    g.take(p, a, b)
    g.step(2)
    a.here, a.there = false, false
    g.step(1)
    p.turning = false
    g.step(20)
    check("還沒開始就被別人拆走：照原版整條取消", b.there and p.begun == 0 and p.stopped == 0 and g.waiting(p) == 0)
    -- 沒開始就不成立的動作，之後被別的程式直接叫 stop
    g = game()
    p = g.player
    p.turning = true
    a, b = g.curtain(), g.curtain()
    g.take(p, a, b)
    a.here = false
    local first = g.env.ISTimedActionQueue.getTimedActionQueue(p).queue[1]
    first:isValid()
    first:stop()
    check("沒開始的動作被叫停：照原版清掉整條", g.waiting(p) == 0)
    g = game({ before = function(env)
        local isValid = env.ISRemoveSheetAction.isValid
        env.ISRemoveSheetAction.isValid = function(self, ...) if self.item.banned then return false end return isValid(self, ...) end
    end })
    p = g.player
    a, b = g.curtain(), g.curtain()
    g.take(p, a, b)
    g.step(3)
    a.near.banned = true
    g.step(20)
    check("別的 MOD 加的條件不成立：照它的中斷", b.there and g.waiting(p) == 0)
    -- 不是排在最前面的動作
    g = game()
    p = g.player
    a, b = g.curtain(), g.curtain()
    g.take(p, a, b)
    g.step(3)
    local queue, running = g.env.ISTimedActionQueue.getTimedActionQueue(p), p.actions[1]
    table.insert(queue.queue, 1, table.remove(queue.queue, 2))
    a.here, a.there = false, false
    check("自己不在佇列最前面：照原版清掉整條", running.valid() == false and running.stop() == nil and g.waiting(p) == 0 and p.begun == 1)
    -- 床單不見的同一刻受擊
    for _, state in ipairs({ "PlayerHitReactionState", "PlayerHitReactionPVPState" }) do
        g = game({ lag = 3 })
        p = g.player
        a, b = g.curtain(), g.curtain()
        g.take(p, a, b)
        g.step(LENGTH + 2)
        a.here, p.state = false, state
        p.actions[1].forceStop()
        g.step(20)
        check("床單不見的同一刻受擊（" .. state .. "）：照原版中斷，下一片不做", b.there and g.waiting(p) == 0 and p.begun == 1 and #g.prints == 0, p.begun)
    end

    -- 兩位本機玩家（分割畫面）
    g = game()
    p, q = g.player, g.join()
    a, b, c = g.curtain(), g.curtain(), g.curtain()
    local d = g.curtain()
    g.take(p, a, b) g.take(q, c, d)
    g.step(60)
    check("兩位玩家同時各拆各的：都拆完，各拿回兩張", not a.there and not b.there and not c.there and not d.there and p.sheets == 2 and q.sheets == 2)

    -- 沿用這個類別的別種動作，自己判斷成不成立（CoverAny 的撕遮布）
    g = game()
    p = g.player
    local tear = g.env.ISRemoveSheetAction:derive("Tear")
    tear.isValid = function() return not p.stopTear end
    a, b = g.curtain(), g.curtain()
    local t1 = tear:new(p, a.near)
    t1.item = a.near
    g.env.ISTimedActionQueue.add(t1)
    g.take(p, b)
    g.step(3)
    a.here, p.stopTear = false, true
    g.step(20)
    check("有自己 isValid 的衍生動作中斷：照原版清掉整條", b.there and g.waiting(p) == 0)

    -- 下一個動作一開始就出錯：不吞、不停用
    g = game()
    p = g.player
    local bad = g.env.ISBaseTimedAction:derive("Bad")
    bad.isValidStart = function() error("someone else's bug") end
    a = g.curtain()
    g.take(p, a)
    g.other(p, bad)
    g.step(20)
    check("下一個動作自己出錯：錯誤照樣往外丟，不怪到這一項", g.threw and g.threw:find("someone else's bug", 1, true) and g.printed("turned itself off") == 0, g.threw)

    -- 原樣傳遞
    local seen, stops
    g = game({ before = function(env)
        env.ISRemoveSheetAction.isValid = function(...) seen = { n = select("#", ...), ... } return seen[3] end
        env.ISRemoveSheetAction.stop = function(...) stops = { n = select("#", ...), ... } return "stopped" end
    end })
    local act = { isStarted = function() return false end }
    local class = g.env.ISRemoveSheetAction
    check("成立時照原函式回的值", class.isValid(act, "x", "yes") == "yes")
    check("參數原樣傳進去", seen.n == 3 and seen[1] == act and seen[2] == "x")
    check("原函式回 nil 就回 nil", class.isValid(act) == nil)
    check("照原版的 stop：參數與回傳原樣", class.stop(act, "y") == "stopped" and stops.n == 2 and stops[1] == act and stops[2] == "y")

    -- 自己的判斷出錯
    g = game()
    p = g.player
    a, b = g.curtain(), g.curtain()
    local index = a.near.getObjectIndex
    a.near.getObjectIndex = function() if a.here then return index() end if a.once then error("boom") end a.once = true return -1 end
    g.take(p, a, b)
    g.step(20)
    check("自己的判斷出錯：錯誤不外漏、記一行、照原版中斷", g.threw == nil and g.printed("turned itself off") == 1 and b.there and g.waiting(p) == 0, g.threw)
    c = g.curtain()
    g.take(p, b, c)
    g.step(40)
    check("出錯後整個 session 停用", not b.there and c.there and #g.prints == 1, #g.prints)
    g = game()
    p = g.player
    b, c = g.door(), g.curtain()
    g.take(p, b, c)
    g.step(3)
    b.index = nil
    g.step(20)
    check("讀不到門的編號：不當成床單不見", c.there and g.waiting(p) == 0 and g.printed("kept the action queue") == 0)

    -- 不裝：玩家端
    local function untouched() return g.env.ISRemoveSheetAction.isValid == g.vanilla.isValid and g.env.ISRemoveSheetAction.stop == g.vanilla.stop end
    g = game({ client = false })
    check("單人：玩家端不包裝、不印", untouched() and #g.prints == 0)
    g = game({ exists = true })
    check("玩家有停用檔：不包裝、記一行", untouched() and g.printed("client [MinidoracatFixes] MDFX_RemoveSheetQueue is turned off by MDFX_RemoveSheetQueue_off.txt") == 1 and #g.prints == 1)
    g = newGame(src, { serverExists = false })
    check("看不出有沒有停用檔：不包裝、印 NOT installed", untouched() and g.printed("client [MinidoracatFixes] MDFX_RemoveSheetQueue NOT installed") == 1)
    g = game({ before = function(env) env.getModStorage = function() error("no storage") end end })
    check("查停用檔拋錯：不包裝、印 NOT installed", untouched() and g.printed("NOT installed") == 1)
    for _, s in ipairs({
        { "ISRemoveSheetAction 不在", function(env) env.ISRemoveSheetAction = nil end },
        { "isValid 不在", function(env) env.ISRemoveSheetAction.isValid = false end },
        { "stop 不在", function(env) env.ISRemoveSheetAction.stop = false end },
        { "isStarted 不在", function(env) env.ISBaseTimedAction.isStarted = nil end },
        { "ISTimedActionQueue 不在", function(env) env.ISTimedActionQueue = nil end },
        { "getTimedActionQueue 不在", function(env) env.ISTimedActionQueue.getTimedActionQueue = nil end },
        { "onCompleted 不在", function(env) env.ISTimedActionQueue.onCompleted = nil end },
    }) do
        local ok
        ok, g = pcall(newGame, src, { exists = false, serverExists = false, before = s[2] })
        check("形狀不符（" .. s[1] .. "）：不包裝、印 NOT installed", ok and g.printed("shape changed") == 1 and #g.prints == 1, ok or g)
    end
    g = game()
    local wrapped = g.env.ISRemoveSheetAction.stop
    g.env.Events.OnGameStart.fire()
    g.load()
    g.env.Events.OnGameStart.fire()
    check("重複載入、再觸發都不重複包裝", wrapped ~= g.vanilla.stop and g.env.ISRemoveSheetAction.stop == wrapped)

    -- 伺服器端
    check("伺服器：開機復查不再多登記一次", #g.far.Events.OnGameBoot.fns == 2, #g.far.Events.OnGameBoot.fns)
    g = game({ serverExists = true })
    check("伺服器有停用檔：不包裝、記一行", g.far.ISRemoveSheetAction.complete == g.vanillaComplete
        and g.printed("server [MinidoracatFixes] MDFX_RemoveSheetQueue is turned off by MDFX_RemoveSheetQueue_off.txt") == 1 and #g.prints == 1)
    check("停用檔名稱", g.asked == "MDFX_RemoveSheetQueue_off.txt", g.asked)
    g = newGame(src, { exists = false })
    check("伺服器看不出有沒有停用檔：不包裝、印 NOT installed", g.far.ISRemoveSheetAction.complete == g.vanillaComplete and g.printed("server [MinidoracatFixes] MDFX_RemoveSheetQueue NOT installed") == 1)
    g = game({ beforeServer = function(env) env.getModStorage = function() error("no storage") end end })
    check("伺服器查停用檔拋錯：不包裝、不外漏", g.far.ISRemoveSheetAction.complete == g.vanillaComplete and g.printed("NOT installed") == 1)
    g = game({ beforeServer = function(env) env.isServer = function() return false end end })
    check("不是伺服器：伺服器端那一半不包裝", g.far.ISRemoveSheetAction.complete == g.vanillaComplete and #g.prints == 0)
    g = game({ beforeServer = function(env)
        env.ISRemoveSheetAction.complete = function(...) seen = { n = select("#", ...), ... } return "from vanilla" end
    end })
    local complete = g.far.ISRemoveSheetAction.complete
    a, b = g.curtain(), g.door()
    check("伺服器：窗簾還在，參數與回傳原樣", complete({ item = a.away }, "z") == "from vanilla" and seen.n == 2 and seen[2] == "z")
    b.index, seen = -1, nil
    check("伺服器：門不管，照原函式", complete({ item = b.away }) == "from vanilla" and seen ~= nil)
    check("伺服器：沒有目標，照原函式", complete({}) == "from vanilla")
    a.there, seen = false, nil
    check("伺服器：窗簾已經不在，不叫原函式、回 true", complete({ item = a.away }) == true and seen == nil)
    g.far.MinidoracatCoverAny = {}
    check("伺服器：CoverAny 停用時照樣擋", complete({ item = a.away }) == true and seen == nil)
    g.far.MinidoracatCoverAny.coverOf = function(o) return o == b.away and {} or nil end
    check("伺服器：不見的不是 CoverAny 的遮布，照樣擋", complete({ item = a.away }) == true and seen == nil)
    g.far.MinidoracatCoverAny.coverOf = function(o) return o == a.away and {} or nil end
    check("伺服器：不見的是 CoverAny 的遮布，交給它判斷", complete({ item = a.away }) == "from vanilla" and seen ~= nil)
    g.loadServer()
    g.far.Events.OnGameBoot.fire()
    check("伺服器重複載入不重複包裝", g.far.ISRemoveSheetAction.complete == complete)
    return checks, failures
end

local MUTANTS = {
    { "client", "拿掉防重複載入", "if MDFX_RemoveSheetQueue then return end", "" },
    { "client", "單人也裝", "if installed or not isClient() then return end", "if installed then return end" },
    { "client", "再觸發重複包裝", "if installed or not isClient() then return end", "if not isClient() then return end" },
    { "client", "不看停用檔", "if not ok or isOff ~= false then", "if not ok then" },
    { "client", "看不出停用檔也裝", "isOff ~= false", "isOff" },
    { "client", "查停用檔拋錯也裝", "if not ok or isOff ~= false then", "if ok and isOff ~= false then" },
    { "client", "拿掉查停用檔的 pcall", "pcall(function() return getModStorage():exists(OFF_FILE) end)", "true, getModStorage():exists(OFF_FILE)" },
    { "client", "形狀檢查不看類別", 'type(class) ~= "table" or ', "" },
    { "client", "形狀檢查不看 isValid", 'type(class.isValid) ~= "function" or ', "" },
    { "client", "形狀檢查不看 stop", 'type(class.stop) ~= "function" or ', "" },
    { "client", "形狀檢查不看 isStarted", 'type(class.isStarted) ~= "function"', "false" },
    { "client", "形狀檢查不看佇列", 'type(queues) ~= "table" or ', "" },
    { "client", "形狀檢查不看 getTimedActionQueue", 'type(queues.getTimedActionQueue) ~= "function" or ', "" },
    { "client", "形狀檢查不看 onCompleted", 'type(queues.onCompleted) ~= "function"', "false" },
    { "client", "不看開始了沒", "    if not self:isStarted() then return false end\n", "" },
    { "client", "被殭屍打到也接著做", "character:isCurrentState(PlayerHitReactionState.instance()) or ", "" },
    { "client", "被玩家打到也接著做", " or character:isCurrentState(PlayerHitReactionPVPState.instance())", "" },
    { "client", "窗簾不放行", "return item:getObjectIndex() == -1 end", "return false end" },
    { "client", "窗簾還在也放行", "return item:getObjectIndex() == -1 end", "return true end" },
    { "client", "門不放行", "return item:getObjectIndex() >= 0 and item:HasCurtains() == nil", "return false" },
    { "client", "門被打掉也放行", "item:getObjectIndex() >= 0 and ", "" },
    { "client", "讀不到門的編號也放行", "item:getObjectIndex() >= 0", "item:getObjectIndex() ~= -1" },
    { "client", "一律回 true 等伺服器", "            gone = self\n", "            gone = self\n            return true\n" },
    { "client", "不記", "            gone = self\n", "" },
    { "client", "成立時改回 true", "if valid or broken then return valid end", "if valid or broken then return valid and true end" },
    { "client", "出錯後照樣判斷", "if valid or broken then return valid end", "if valid then return valid end" },
    { "client", "拿掉判斷的 pcall", "local fine, isGone = pcall(sheetGone, self)", "local fine, isGone = true, sheetGone(self)" },
    { "client", "出錯不停用", "            broken = true\n", "" },
    { "client", "isValid 不傳後面的參數", "local valid = isValid(self, ...)", "local valid = isValid(self)" },
    { "client", "不成立時一律回 false", "        return valid\n    end\n    class.stop", "        return false\n    end\n    class.stop" },
    { "client", "什麼原因都放行", "gone == self and queues", "queues" },
    { "client", "不看自己是不是排在最前面", "if not queue or queue.queue[1] ~= self then", "if not queue then" },
    { "client", "stop 不傳後面的參數", "return stop(self, ...)", "return stop(self)" },
    { "client", "不接著做", "        queue:onCompleted(self)\n", "" },
    { "client", "不關耕作狀態", "        self.character:setIsFarming(false)\n", "" },
    { "client", "每次都記", "    if told[key] then return end\n", "" },
    { "server", "不看停用檔", "if off ~= false then", "if not ok then" },
    { "server", "看不出停用檔也裝", "if off ~= false then", "if off then" },
    { "server", "拿掉查停用檔的 pcall", "pcall(function() return getModStorage():exists(OFF_FILE) end)", "true, getModStorage():exists(OFF_FILE)" },
    { "server", "復查時重複登記", "    decided = true\n", "" },
    { "server", "門也管", 'instanceof(self.item, "IsoCurtain") and ', "self.item and " },
    { "server", "窗簾還在也攔", " and self.item:getObjectIndex() == -1", "" },
    { "server", "不攔", 'if instanceof(self.item, "IsoCurtain")', "if false" },
    { "server", "遮布也攔", " and not (cover and cover.coverOf and cover.coverOf(self.item))", "" },
    { "server", "沒裝 CoverAny 時出錯", "cover and cover.coverOf and", "cover.coverOf and" },
    { "server", "CoverAny 停用時出錯", "cover and cover.coverOf and", "cover and" },
    { "server", "回 false", "return true", "return false" },
    { "server", "complete 不傳後面的參數", "originals.complete(self, ...)", "originals.complete(self)" },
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
        local side, name = m[1], m[2]
        local code, why = mutate(SOURCE[side], m[3], m[4])
        if code and not load(code, "fix") then code, why = nil, "does not compile" end
        if not code then
            broken = broken + 1
            print("  BROKEN    " .. name .. " — " .. why)
        else
            local src = { client = SOURCE.client, server = SOURCE.server }
            src[side] = code
            local ok, checks, failures = pcall(runSuite, src, true)
            if not ok then
                print("  KILLED    " .. side .. " " .. name .. "（套件拋錯：" .. tostring(checks) .. "）")
            elseif failures == 0 then
                survived = survived + 1
                print(string.format("  SURVIVED  %s %s（%d 項全綠）", side, name, checks))
            else
                print(string.format("  KILLED    %s %s（%d/%d 項轉紅）", side, name, failures, checks))
            end
        end
    end
    print(string.format("\n%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCE, false)
print(string.format("\n%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
