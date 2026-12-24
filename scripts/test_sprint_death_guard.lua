-- MDFX_SprintDeathGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_sprint_death_guard.lua [--mutants | --bench]
-- 先跑不帶 --mutants 的確認全綠：基準有紅的時候 mutants 會全部顯示 KILLED，是假的。
-- --bench：量線上人數多時每個 tick 的時間（標準 Lua，不是遊戲的 Kahlua；只比人數的影響）。
-- 假引擎照 42.23.0 反編譯快照與 media/actiongroups/player/，伺服器對遠端玩家每 tick 的先後：
--   收封包：死掉的客戶端還會再送 isSprinting=true（NetworkPlayerAI.java:44,303、NetworkPlayerVariables.java:52）
--   → 更新：每 tick 走一個動作轉換，條件多的先比（ActionState.java:30-32）。衝刺只能到 movement／run／idle（都要 isSprinting()
--     為 false 或 isMoving 為 false）；站、走、跑先看 to_sprint（3 個條件）再看 bDead（2 個條件）；其他動作看到 bDead 就到
--     falldown，播完到 onground，onground 對死者呼叫 die()（PlayerOnGroundState.java:29-31）
--   → 所有玩家更新完才 OnTick。
local LUA_ROOT = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCE = readFile(LUA_ROOT .. "server/Fixes/MDFX_SprintDeathGuard.lua")
local DEATH_SYNC = readFile(LUA_ROOT .. "shared/Fixes/MDFX_DeathSync.lua")
local realPrint = print
local loadSource = loadstring or load

local W

local function newWorld(o)
    o = o or {}
    local mode = o.mode or "server"
    -- sprintFixed＝官方替衝刺補上死亡轉換；packetEvery＝幾個 tick 收到一次死者的旗標
    W = { prints = {}, players = {}, handlers = {}, commands = {}, tick = 0, sprintFixed = o.sprintFixed, packetEvery = o.packetEvery or 2 }
    MDFX_SprintDeathGuard, MDFX_DeathSync = nil, nil
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        W.prints[#W.prints + 1] = table.concat(parts, "\t")
    end
    isServer = function() return mode == "server" end
    isClient = function() return mode == "client" end
    sendClientCommand = function() end
    getGameTime = function() return { getMinutesPerDay = function() return 60 end } end
    Events = {
        OnTick = not o.noEvent and { Add = not o.noAdd and function(fn) W.handlers[#W.handlers + 1] = fn end or nil } or nil,
        OnPlayerDeath = { Add = function() end },
        OnClientCommand = { Add = function(fn) W.commands[#W.commands + 1] = fn end },
    }
    getOnlinePlayers = not o.noPlayersApi and function()
        local list = {}
        function list:size() return #W.players end
        function list:get(i) return W.players[i + 1] end
        function list:contains(p)
            for _, q in ipairs(W.players) do if q == p then return true end end
            return false
        end
        return list
    end or nil
end

-- wants＝客戶端送來的旗標（死後不變）；state＝伺服器上的動作
local function player(name, o)
    o = o or {}
    local p = { name = name or "alice", x = 10589.6, y = 9908.9, z = 0, dead = false, done = false, corpses = 0,
        wants = o.wants or "sprint", moving = true, sprinting = false, running = false,
        allow = o.allow ~= false, state = o.state or "movement", downFor = 0, writes = 0, reads = 0 }
    function p:getUsername() return self.name end
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getZ() return self.z end
    function p:isDead() self.reads = self.reads + 1; return self.dead end
    function p:isOnDeathDone() return self.done end
    function p:isSprinting() return self.sprinting and self.allow end -- IsoGameCharacter.java:13436-13447
    function p:setAllowSprint(v) self.allow = v; self.writes = self.writes + 1 end
    function p:getCurrentActionContextStateName() return self.state end
    -- MDFX_DeathSync 用到的
    function p:isGodMod() return false end
    function p:getHoursSurvived() return 100 end
    function p:Kill() self.dead = true end
    function p:die()
        if self.done then return end
        self.done = true
        self.corpses = self.corpses + 1
    end
    W.players[#W.players + 1] = p
    return p
end

local function update(p)
    if not p.dead or W.tick % W.packetEvery == 0 then
        p.sprinting, p.running = p.wants == "sprint", p.wants == "run"
    end
    local s = p.state
    if s == "sprint" then
        if p.dead and W.sprintFixed then p.state = "falldown"
        elseif not p.moving then p.state = "idle"
        elseif not p:isSprinting() then p.state = p.running and "run" or "movement" end
    elseif s == "falldown" then
        p.downFor = p.downFor + 1
        if p.downFor >= 8 then p.state = "onground" end
    elseif s == "onground" then
        if p.dead then p:die() end
    elseif p.moving and p:isSprinting() and s ~= "hitreaction" then p.state = "sprint"
    elseif p.dead then
        p.state, p.downFor = "falldown", 0
    elseif not p.moving then p.state = "idle"
    else p.state = p.running and "run" or "movement" end
end

local function step(n)
    for _ = 1, n or 1 do
        W.tick = W.tick + 1
        for _, p in ipairs(W.players) do update(p) end
        for _, h in ipairs(W.handlers) do h() end
    end
end

local function leave(p)
    for i, q in ipairs(W.players) do if q == p then table.remove(W.players, i) return end end
end

local function printed(needle)
    local n = 0
    for _, line in ipairs(W.prints) do
        if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
end

local STOP, BACK = "let a character who died while sprinting fall down", "gave sprinting back to a revived character"

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if cond then
            if not quiet then realPrint("  PASS  " .. label) end
        else
            failures = failures + 1
            if not quiet then realPrint("  FAIL  " .. label .. (detail ~= nil and ("  — " .. tostring(detail)) or "")) end
        end
    end
    local function load(o)
        newWorld(o)
        assert(loadSource(src, "MDFX_SprintDeathGuard"))()
    end

    -- 1 只在多人伺服器安裝
    for _, mode in ipairs({ "client", "sp" }) do
        load({ mode = mode })
        check("1 " .. mode .. " 不掛事件、不印", #W.handlers == 0 and #W.prints == 0 and MDFX_SprintDeathGuard == nil)
    end

    -- 2 形狀不符：不安裝、印一行
    for _, o in ipairs({ { noEvent = true }, { noAdd = true }, { noPlayersApi = true } }) do
        load(o)
        check("2 缺 " .. (o.noEvent and "OnTick" or o.noAdd and "OnTick.Add" or "getOnlinePlayers") .. "：印 NOT installed、不安裝",
            printed("NOT installed") == 1 and #W.handlers == 0 and MDFX_SprintDeathGuard == nil, W.prints[1])
    end

    -- 3 掛一個 OnTick；重複載入不再掛
    load()
    check("3 掛一個 OnTick、不印", #W.handlers == 1 and #W.prints == 0)
    assert(loadSource(src, "MDFX_SprintDeathGuard"))()
    check("3 重複載入不再掛", #W.handlers == 1)

    -- 4 假引擎的原版：衝刺中死亡沒有屍體，走路、跑步有
    for _, wants in ipairs({ "sprint", "walk", "run" }) do
        newWorld()
        local p = player("alice", { wants = wants })
        step(5)
        p.dead = true
        step(100)
        check("4 原版 " .. wants .. " 死亡：" .. (wants == "sprint" and "沒有屍體" or "一具屍體"),
            p.corpses == (wants == "sprint" and 0 or 1) and p.done == (wants ~= "sprint"), p.state)
    end

    -- 5 衝刺中死亡：倒地、一具屍體；記一行。packetEvery 1＝伺服器變慢，每個 tick 都先收到 true
    for _, every in ipairs({ 2, 1 }) do
        load({ packetEvery = every })
        local p = player()
        step(5)
        check("5 每 " .. every .. " tick 一包：死前真的在衝刺、沒被動過", p.state == "sprint" and p.writes == 0)
        p.dead = true
        step(1)
        local back = false
        for _ = 1, 30 do
            step(1)
            if p.state == "sprint" then back = true end
        end
        check("5 每 " .. every .. " tick 一包：一具屍體、沒有再回到衝刺", p.corpses == 1 and not back, p.state)
        check("5 每 " .. every .. " tick 一包：關一次許可、記一行帶玩家與座標", p.writes == 1 and MDFX_SprintDeathGuard.stopped == 1
            and #W.prints == 1 and printed('[MinidoracatFixes] MDFX_SprintDeathGuard ' .. STOP .. ': player="alice" x=10589 y=9908 z=0 n=1.') == 1,
            W.prints[1])
        check("5 每 " .. every .. " tick 一包：沒有歸還", MDFX_SprintDeathGuard.restored == 0 and p.allow == false)
    end

    -- 6 旗標還是真、動作不是 sprint（例如被咬的反應）：一樣關掉
    load()
    local p = player("alice", { state = "hitreaction" })
    p.dead, p.sprinting = true, true
    W.handlers[1]()
    check("6 別的動作也關", p.allow == false and MDFX_SprintDeathGuard.stopped == 1)

    -- 7 已經倒下：不介入、不印（官方修好之後就是這樣）
    for _, state in ipairs({ "falldown", "onground" }) do
        load()
        p = player("alice", { state = state })
        p.dead, p.sprinting = true, true
        W.handlers[1]()
        check("7 已在 " .. state .. "：不介入、不印", p.writes == 0 and #W.prints == 0)
    end
    load({ sprintFixed = true })
    p = player()
    step(5)
    p.dead = true
    step(30)
    check("7 官方補上衝刺的死亡轉換：一具屍體、不介入、不印", p.corpses == 1 and p.writes == 0 and #W.prints == 0, W.prints[1])

    load()
    p = player("alice", { state = "sprint" })
    p.dead, p.done, p.sprinting = true, true, true
    W.handlers[1]()
    check("7 屍體已建好、動作還停在衝刺（黑畫面修復直接 die 的情況）：不介入、不印", p.writes == 0 and #W.prints == 0)

    -- 8 走路、跑步、站著、開車死亡：不介入
    for _, c in ipairs({ { "walk", true }, { "run", true }, { "stand", false } }) do
        load()
        p = player("alice", { wants = c[1] })
        p.moving = c[2]
        step(5)
        p.dead = true
        step(30)
        check("8 " .. c[1] .. "：一具屍體、不介入", p.corpses == 1 and p.writes == 0 and #W.prints == 0)
    end

    -- 9 活人衝刺：不寫
    load()
    p = player()
    step(50)
    check("9 活人衝刺不寫、照樣在衝刺", p.writes == 0 and p.state == "sprint" and MDFX_SprintDeathGuard.stopped == 0)

    -- 10 還沒倒地就被救活：許可還回去、能再衝刺；之後再衝刺死一次照樣有屍體
    load()
    p = player()
    step(5)
    p.dead = true
    W.handlers[1]()
    check("10 死後許可關掉", p.allow == false)
    p.dead = false
    W.handlers[1]()
    check("10 救活後許可還回去、記一行", p.allow == true and MDFX_SprintDeathGuard.restored == 1
        and printed(BACK .. ': player="alice" x=10589 y=9908 z=0 n=1.') == 1, W.prints[2])
    step(5)
    check("10 能再衝刺、不再寫", p.state == "sprint" and p.writes == 2)
    p.dead = true
    step(30)
    check("10 再衝刺死一次：一具屍體、第二次介入", p.corpses == 1 and MDFX_SprintDeathGuard.stopped == 2 and MDFX_SprintDeathGuard.restored == 1)

    -- 進了 falldown 才被救活也一樣
    load()
    p = player()
    step(5)
    p.dead = true
    step(4)
    local down = p.state
    p.dead = false
    W.handlers[1]()
    check("10 倒到一半才救活，許可照樣還", down == "falldown" and p.allow == true and MDFX_SprintDeathGuard.restored == 1, down)

    -- 11 許可原本就是關的（別的 MOD 或原版）：死亡、救活都不碰。直接叫守衛，動作還沒倒下，擋住它的只有許可
    load()
    p = player("alice", { allow = false })
    p.dead, p.sprinting = true, true
    W.handlers[1]()
    p.dead = false
    W.handlers[1]()
    check("11 原本沒有許可的人不多拿到", p.allow == false and p.writes == 0 and #W.prints == 0 and p.state == "movement")
    p.dead = true
    step(30)
    check("11 原本沒有許可的人死了照原版有屍體", p.corpses == 1 and p.writes == 0 and #W.prints == 0)

    -- 12 屍體建好就不再追蹤；重生的新角色不受影響
    load()
    p = player()
    step(5)
    p.dead = true
    step(30)
    p.reads = 0
    step(1)
    check("12 屍體建好後不再追蹤（每 tick 只在掃描時看一次）", p.done and p.reads == 1, p.reads)
    leave(p)
    local fresh = player()
    step(5)
    check("12 重生的新角色照樣衝刺、沒被動過", fresh.state == "sprint" and fresh.writes == 0 and p.writes == 1)

    -- 13 建屍體前離線：不再追蹤、不留著舊角色
    load()
    p = player()
    step(5)
    p.dead = true
    step(1)
    leave(p)
    step(1)
    p.reads = 0
    step(3)
    check("13 離線後不再碰舊角色", p.reads == 0 and p.writes == 1, p.reads)

    -- 14 三位玩家各算各的：一位衝刺死亡、一位活著衝刺、一位救活
    load()
    local a, b, c = player("alice"), player("bob"), player("carol")
    step(5)
    a.dead, c.dead = true, true
    W.handlers[1]()
    c.dead = false
    step(30)
    check("14 死的有屍體、活的沒被動過、救活的拿回許可", a.corpses == 1 and b.writes == 0 and b.state == "sprint" and c.allow and c.state == "sprint")

    -- 別的 MOD 一直把死者的許可打開：每次都再關，只算一次、只還一次
    load()
    p = player()
    p.dead, p.sprinting = true, true
    for _ = 1, 5 do
        p.allow = true
        W.handlers[1]()
    end
    check("14 許可被別的 MOD 重開：照樣關、只算一次", p.allow == false and MDFX_SprintDeathGuard.stopped == 1 and #W.prints == 1)
    p.dead = false
    W.handlers[1]()
    check("14 許可被別的 MOD 重開：救活只還一次", p.allow and MDFX_SprintDeathGuard.restored == 1 and #W.prints == 2)

    -- 15 介入與歸還各自每次開機 LOG_LIMIT 行；超過照樣處理
    load()
    local ok15 = true
    for i = 1, 25 do
        p = player("s" .. i)
        p.dead, p.sprinting = true, true
        W.handlers[1]()
        ok15 = ok15 and p.allow == false
    end
    check("15 介入 25 次都處理、記 20 行、上限提示一次", ok15 and printed(STOP .. ": player=") == 20
        and printed('reached LOG_LIMIT for "' .. STOP .. '"') == 1, printed(STOP))
    p.dead = false
    W.handlers[1]()
    check("15 介入滿了，歸還照樣記", p.allow and printed(BACK .. ": player=") == 1)
    for _, q in ipairs(W.players) do q.dead = false end
    W.handlers[1]()
    check("15 歸還 25 次都還、記 20 行、上限提示一次", MDFX_SprintDeathGuard.restored == 25 and W.players[1].allow and printed(BACK .. ": player=") == 20
        and printed('reached LOG_LIMIT for "' .. BACK .. '"') == 1, printed(BACK))

    -- 16 出錯：停用、記一行、還沒歸還的許可還回去；不連累黑畫面修復
    load()
    assert(loadSource(DEATH_SYNC, "MDFX_DeathSync"))()
    a, c = player("alice"), player("carol")
    step(5)
    a.dead, c.dead = true, true
    W.handlers[1]()
    a.setAllowSprint = function() error("gone") end
    local weak = setmetatable({ player("erin") }, { __mode = "v" })
    weak[1].dead, weak[1].sprinting = true, true
    W.handlers[1]()
    b = player("bob")
    local calls = 0
    b.isDead = function() calls = calls + 1; error("boom") end
    local ok = pcall(W.handlers[1])
    pcall(W.handlers[1])
    check("16 錯誤不外洩、停用、只記一行", ok and calls == 1 and printed("disabled after an internal error") == 1, calls)
    check("16 停用時把關掉的許可還回去；其中一位還不了，不影響其他人", c.allow == true and weak[1].allow == true)
    leave(weak[1])
    collectgarbage()
    check("16 停用後不留著舊角色", weak[1] == nil)
    local other = player("dave")
    for i = 1, 3 do W.commands[1]("MinidoracatFixes", "clientDied", i == 1 and other or player("d" .. i)) end
    check("16 黑畫面修復照常補處理、照常記", other.corpses == 1 and printed("MDFX_DeathSync processed a death the server missed") == 3)

    return checks, failures
end

local MUTANTS = {
    { name = "拿掉防重複載入", subs = { { "if MDFX_SprintDeathGuard then return end", "" } } },
    { name = "不是伺服器也安裝", subs = { { ' or not isServer() then return end', ' then return end' } } },
    { name = "形狀檢查不看事件", subs = { { "if not (event and event.Add and getOnlinePlayers) then", "if not getOnlinePlayers then" } } },
    { name = "形狀檢查不看 Add", subs = { { "if not (event and event.Add and getOnlinePlayers) then", "if not (event and getOnlinePlayers) then" } } },
    { name = "形狀檢查不看 getOnlinePlayers", subs = { { "if not (event and event.Add and getOnlinePlayers) then", "if not (event and event.Add) then" } } },
    { name = "活人也關", subs = { { "if p:isDead() and p:isSprinting()", "if p:isSprinting()" } } },
    { name = "不看旗標與許可", subs = { { "if p:isDead() and p:isSprinting() and", "if p:isDead() and" } } },
    { name = "只看旗標、不看許可", subs = { { "if p:isDead() and p:isSprinting() and", "if p:isDead() and p.sprinting and" } } },
    { name = "屍體建好了也介入", subs = { { " and not p:isOnDeathDone()\n", "\n" } } },
    { name = "已在 falldown 也介入", subs = { { "falldown = true, ", "" } } },
    { name = "已在 onground 也介入", subs = { { ", onground = true", "" } } },
    { name = "只在 sprint 動作介入", subs = { { "not DOWN[p:getCurrentActionContextStateName()]", 'p:getCurrentActionContextStateName() == "sprint"' } } },
    { name = "不關許可", subs = { { "            p:setAllowSprint(false)\n", "" } } },
    { name = "只清旗標、不關許可（慢伺服器會衝回去）", subs = { { "p:setAllowSprint(false)", "p.sprinting = false" } } },
    { name = "不記名單（救活不歸還）", subs = { { "                revoked[#revoked + 1] = p\n", "" } } },
    { name = "同一人重複進名單", subs = { { "if not held(p) then", "if true then" } } },
    { name = "已在名單就不再關許可", subs = { { "            p:setAllowSprint(false)\n            if not held(p) then", "            if not held(p) then p:setAllowSprint(false)" } } },
    { name = "救活不歸還", subs = { { "            p:setAllowSprint(true)\n", "" } } },
    { name = "歸還後不移出名單", subs = { { "            p:setAllowSprint(true)\n            table.remove(revoked, i)\n", "            p:setAllowSprint(true)\n" } } },
    { name = "屍體建好後不移出名單", subs = { { "elseif p:isOnDeathDone() or not players:contains(p) then", "elseif not players:contains(p) then" } } },
    { name = "離線後不移出名單", subs = { { "elseif p:isOnDeathDone() or not players:contains(p) then", "elseif p:isOnDeathDone() then" } } },
    { name = "還沒倒地就移出名單", subs = { { "elseif p:isOnDeathDone() or not players:contains(p) then", "else" } } },
    { name = "不計介入次數", subs = { { "                G.stopped = G.stopped + 1\n", "" } } },
    { name = "不計歸還次數", subs = { { "            G.restored = G.restored + 1\n", "" } } },
    { name = "介入不記", subs = { { 'note(G.stopped, "let a character', 'type(G.stopped, "let a character' } } },
    { name = "歸還不記", subs = { { 'note(G.restored, "gave', 'type(G.restored, "gave' } } },
    { name = "兩種共用上限", subs = { { "note(G.restored, ", "note(G.stopped + G.restored, " } } },
    { name = "不設上限", subs = { { "    if n <= LOG_LIMIT then", "    if true then" } } },
    { name = "不印上限提示", subs = { { "    elseif n == LOG_LIMIT + 1 then", "    elseif false then" } } },
    { name = "拿掉 pcall", subs = { { "local ok, err = pcall(tick)", "local ok, err = true, tick()" } } },
    { name = "出錯後不停用", subs = { { "        disabled = true\n", "" } } },
    { name = "停用後照樣執行", subs = { { "    if disabled then return end\n", "" } } },
    { name = "停用時不歸還", subs = { { "        for _, p in ipairs(revoked) do pcall(p.setAllowSprint, p, true) end\n", "" } } },
    { name = "停用時一位還不了就全部不還", subs = { { "do pcall(p.setAllowSprint, p, true) end", "do p:setAllowSprint(true) end" } } },
    { name = "停用後留著舊角色", subs = { { "        revoked = {} -- 不留著舊角色\n", "" } } },
    { name = "停用時不印", subs = { { '        say("disabled after', '        type("disabled after' } } },
}

local function applySubs(src, subs)
    for _, sub in ipairs(subs) do
        local from, to = sub[1], sub[2]
        local s, e = src:find(from, 1, true)
        if not s then return nil, "pattern not found: " .. from end
        if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
        src = src:sub(1, s - 1) .. to .. src:sub(e + 1)
    end
    return src
end

if arg and arg[1] == "--bench" then
    local TICKS = 20000
    for _, case in ipairs({ { 1, 0 }, { 32, 0 }, { 100, 0 }, { 100, 5 } }) do
        newWorld({ packetEvery = 1 })
        local list = getOnlinePlayers() -- 只量守衛：清單用同一個，不算建清單
        getOnlinePlayers = function() return list end
        assert(loadSource(SOURCE, "MDFX_SprintDeathGuard"))()
        for i = 1, case[1] do
            local p = player("p" .. i)
            p.sprinting = true
            p.dead = i <= case[2]
        end
        local t0 = os.clock()
        for _ = 1, TICKS do W.handlers[1]() end
        realPrint(string.format("線上 %3d 人、其中 %d 人衝刺死亡還沒倒地：每 tick %.2f 微秒", case[1], case[2], (os.clock() - t0) / TICKS * 1e6))
    end
    os.exit(0)
end

if arg and arg[1] == "--mutants" then
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local src, why = applySubs(SOURCE, m.subs)
        if not src then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, src, true)
            print = realPrint
            if ok and failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m.name, checks))
            else
                realPrint(string.format("  KILLED    %s（%s）", m.name,
                    ok and (failures .. "/" .. checks .. " 項轉紅") or ("拋錯 " .. tostring(checks))))
            end
        end
    end
    realPrint("")
    realPrint(string.format("%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCE, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
