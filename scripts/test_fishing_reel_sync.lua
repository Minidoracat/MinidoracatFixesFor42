-- MDFX_FishingReelSync 離線自我檢查（玩家端＋伺服器端一起測往返）
-- 用法（repo 根目錄）： lua scripts/test_fishing_reel_sync.lua [--mutants]
--
-- 假環境照 42.23.0 的形狀：
--   * 浮標物件帶著自己的 player 與 fishingRod；有浮標時每幀呼叫一次 Bobber.update（Bobber.lua:9-17、FishingRod.lua:91-107）
--   * 單人在 Bobber:update 一開始判咬鉤，同一次 update 的最後才移動浮標（Bobber.lua:127-132、193-195），移動後張力變小
--   * 伺服器咬鉤呼叫 Fishing.Fish:new(玩家, 餌, 張力 >= 0.1, x, y)，張力一直約為 0（Bobber.lua:132）
--   * 指令的 player 由寄件者的連線解析（GameServer.java:2184）；重新登入、重生是新的角色物件，onlineID 可能重複使用
local MOD_LUA = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/"
local PATHS = {
    client = MOD_LUA .. "client/Fixes/MDFX_FishingReelSync.lua",
    server = MOD_LUA .. "server/Fixes/MDFX_FishingReelSyncServer.lua",
}

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCES = { client = readFile(PATHS.client), server = readFile(PATHS.server) }
local GUARD = readFile(MOD_LUA .. "shared/Fixes/MDFX_Guard.lua")
local realPrint = print
local loadSource = loadstring or load

local W
local escaped = 0 -- 從 MOD 漏出來的錯誤（遊戲裡會進紅字錯誤）；正常要是 0

local function guarded(fn, ...)
    local r = { pcall(fn, ...) }
    if not r[1] then escaped = escaped + 1; return nil end
    return r[2]
end

local function newEvent()
    local ev = { fns = {} }
    function ev.Add(fn) ev.fns[#ev.fns + 1] = fn end
    return ev
end

local function fire(ev, ...)
    for _, fn in ipairs(ev.fns) do guarded(fn, ...) end
end

local function reset(mode)
    W = { prints = {}, sent = {}, rods = {}, updates = {}, clock = 1000000, back = 0 }
    Events = { OnGameStart = newEvent(), OnGameBoot = newEvent(), OnClientCommand = newEvent() }
    isClient = function() return mode == "client" end
    isServer = function() return mode == "server" end
    getTimestampMs = function() return 1700000000000 + W.clock - W.back end -- 系統時鐘：起點和伺服器時間不同，會被往回調
    GameTime = { getServerTimeMills = function() return mode == "server" and W.clock or 0 end } -- 玩家端：還沒和伺服器對時
    sendClientCommand = function(player, module, command, args)
        W.sent[#W.sent + 1] = { player = player, module = module, command = command, args = args, at = W.clock }
    end
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        W.prints[#W.prints + 1] = table.concat(parts, " ")
    end
    Fishing = { FishingRod = { getTension = function() end }, Fish = {}, Bobber = {} }
    -- 原版 Bobber:update 的結尾：浮標往玩家移，張力跟著變（rod.move）
    function Fishing.Bobber.update(self, ...)
        W.updates[#W.updates + 1] = { self = self, rest = { ... } }
        local rod = self.fishingRod
        if rod.move then rod.tension = rod.move(rod.tension) end
        return "vanilla"
    end
    -- 原版 Fish:new 只存欄位（Fish.lua:7-30）；其他參數一併記下來，看有沒有原樣傳進來
    function Fishing.Fish.new(self, character, lure, isReel, ...)
        return { class = self, character = character, lure = lure, isReel = isReel, rest = { ... }, restN = select("#", ...) }
    end
    MDFX_Guard, MDFX_FishingReelSync, MDFX_FishingReelSyncServer = nil, nil, nil
end

local function printed(needle)
    local n = 0
    for _, line in ipairs(W.prints) do
        if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
end

local function player(name, id, num)
    return { getUsername = function() return name end, getOnlineID = function() return id or 0 end, getPlayerNum = function() return num or 0 end }
end

-- 拿著竿、浮標在水上的本機玩家
local function newRod(tension, p)
    local rod = { tension = tension, calls = 0 }
    rod.bobber = { fishingRod = rod, player = p }
    function rod:getTension()
        self.calls = self.calls + 1
        return self.tension
    end
    return rod
end

local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label,
                (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or ""))
        end
    end
    local function run(name) guarded(assert(loadSource(srcs[name], name))) end
    escaped = 0

    -- ── 玩家端 ──
    local function client(mode)
        reset(mode or "client")
        run("client")
    end
    local function hold(tension, p)
        local rod = newRod(tension, p)
        W.rods[#W.rods + 1] = rod
        return rod
    end
    local alice = player("alice", 3, 0)
    local function start(tension)
        client()
        fire(Events.OnGameStart)
        return hold(tension, alice)
    end
    -- n 幀（60 FPS）：有浮標的竿各更新一次浮標
    local function tick(n)
        for _ = 1, n or 1 do
            W.clock = W.clock + 16
            for _, rod in ipairs(W.rods) do
                if rod.bobber then guarded(Fishing.Bobber.update, rod.bobber) end
            end
        end
    end
    local function last() return W.sent[#W.sent] or { args = {}, at = 0 } end

    client("single")
    local plain = Fishing.Bobber.update
    fire(Events.OnGameStart)
    check("單人：不包裝、不印", Fishing.Bobber.update == plain and #W.prints == 0)

    for _, c in ipairs({
        { "Fishing 不在", function() Fishing = nil end },
        { "Bobber 不在", function() Fishing.Bobber = nil end },
        { "Bobber.update 不在", function() Fishing.Bobber.update = nil end },
        { "FishingRod 不在", function() Fishing.FishingRod = nil end },
        { "getTension 不在", function() Fishing.FishingRod.getTension = nil end },
    }) do
        client()
        plain = Fishing.Bobber.update
        c[2]()
        fire(Events.OnGameStart)
        local now = Fishing and Fishing.Bobber and Fishing.Bobber.update
        check("形狀不符（" .. c[1] .. "）：不包裝、印 NOT installed", (now == nil or now == plain) and printed("NOT installed") == 1)
    end

    client()
    run("client")
    fire(Events.OnGameStart)
    local once = Fishing.Bobber.update
    fire(Events.OnGameStart)
    hold(0.3, alice)
    tick()
    check("重複載入、再進一次遊戲：只包一層", Fishing.Bobber.update == once and #W.sent == 1, #W.sent)

    local rod = start(0.0999)
    tick(5)
    check("張力 0.0999：不送，每幀只讀一次張力", #W.sent == 0 and rod.calls == 5, #W.sent .. "/" .. rod.calls)
    rod.tension = 0.1
    tick(5)
    check("張力到 0.1：只送一則繃緊", #W.sent == 1 and last().args.taut == true and last().args.n == 1, #W.sent)
    check("繃緊的那一幀就送，不等下一幀", W.clock - last().at == 4 * 16, W.clock - last().at)
    check("指令的 module、command、寄件者", last().module == "MinidoracatFixes" and last().command == "fishingLine" and last().player == alice)
    rod.tension = 0.05
    tick(5)
    check("放鬆：送一則放鬆，序號遞增", #W.sent == 2 and last().args.taut == false and last().args.n == 2, #W.sent)
    check("計數等於送出的則數", MDFX_FishingReelSync.sent == 2)
    W.clock = W.clock + 60000
    tick(5)
    check("放鬆不續報", #W.sent == 2, #W.sent)
    rod.tension = 0.3
    tick()
    rod.tension = 0 / 0
    tick(5)
    check("張力是 NaN：和原版的比較一樣算放鬆", #W.sent == 4 and last().args.taut == false and #W.prints == 0, #W.sent)

    rod = start(0.3)
    tick()
    W.clock = W.clock + 2000 - 16 - 1
    tick()
    check("繃緊 1999 毫秒：還不續報", #W.sent == 1, #W.sent)
    W.clock = W.clock + 1 - 16
    tick()
    check("繃緊滿 2000 毫秒：續報一則，序號遞增", #W.sent == 2 and last().args.taut == true and last().args.n == 2, #W.sent)
    tick(3)
    check("續報後重新計時", #W.sent == 2, #W.sent)
    W.back = 10000
    tick(3)
    check("系統時鐘往回調 10 秒：馬上續報一則，之後照常計時", #W.sent == 3, #W.sent)
    local at = last().at
    tick(100)
    W.back = W.back + 1500
    while #W.sent == 3 and W.clock - at < 10000 do tick() end
    check("系統時鐘往回調 1.5 秒：兩則續報隔不到 5 秒", W.clock - at < 5000, W.clock - at)

    rod = start(0.3)
    local result = guarded(Fishing.Bobber.update, rod.bobber, "x")
    check("原版 update 照樣執行一次，參數與回傳原樣", result == "vanilla" and #W.updates == 1 and W.updates[1].self == rod.bobber and W.updates[1].rest[1] == "x")

    -- 30 FPS（每幀 1.6 個計時單位）、浮標 12 格遠：每幀縮線 0.04*1.6，再往玩家移 張力*0.025*1.6*12
    rod = start(0)
    local judged, moved = 0, 0
    rod.move = function(before) judged, moved = before, before * (1 - 0.025 * 1.6 * 12); return moved end
    for _ = 1, 40 do
        rod.tension = rod.tension + 0.04 * 1.6
        tick()
    end
    check("遠拋、低 FPS：判定當下 >= 0.1、移動後 < 0.1，仍算繃緊且不來回送", judged >= 0.1 and moved < 0.1 and #W.sent == 1 and last().args.taut == true,
        string.format("%.4f %.4f %d", judged, moved, #W.sent))

    -- 分割畫面：各看各的釣線，指令由各自的玩家送
    rod = start(0.3)
    local bob = player("bob", 4, 1)
    local rod2 = hold(0, bob)
    tick(3)
    check("分割畫面：只有繃緊的那位送", #W.sent == 1 and last().player == alice, #W.sent)
    rod2.tension = 0.3
    tick(3)
    check("第二位繃緊：由第二位送、序號接續", #W.sent == 2 and last().player == bob and last().args.n == 2 and last().args.taut == true, #W.sent)

    -- 出錯：原版照跑、記一行、之後不再回報
    rod = start(0.3)
    rod2 = hold(0.3, bob)
    tick()
    rod.getTension = function(self) self.calls = self.calls + 1; error("boom") end
    rod2.tension = 0
    local updates = #W.updates
    tick(5)
    check("讀張力出錯：記一行、只試一次、兩位都停止回報", printed("stopped reporting after an internal error") == 1 and #W.prints == 1 and rod.calls == 2 and #W.sent == 2, rod.calls)
    check("讀張力出錯：原版 update 照跑", #W.updates == updates + 10, #W.updates)
    rod = start(0.3)
    local tries = 0
    sendClientCommand = function() tries = tries + 1; error("no connection") end
    tick(5)
    check("送出時出錯：記一行、只試一次、原版照跑", tries == 1 and #W.prints == 1 and #W.updates == 5, tries)
    rod = start(0.3)
    sendClientCommand = function() error(setmetatable({}, { __tostring = function() error("no text") end })) end
    tick(5)
    check("錯誤物件轉不成文字：原版照跑、不拋錯", #W.updates == 5 and #W.sent == 0, #W.updates)
    rod = start(0.3)
    sendClientCommand = function() error("no connection") end
    print = function() error("no console") end
    tick(5)
    check("連 log 都印不出來：原版照跑", #W.updates == 5, #W.updates)

    -- ── 伺服器端 ──
    local function server(before)
        reset("server")
        assert(loadSource(GUARD, "MDFX_Guard"))()
        if before then before() end
        run("server")
    end
    local function send(p, args, module, command)
        fire(Events.OnClientCommand, module or "MinidoracatFixes", command or "fishingLine", p, args)
    end
    local function bite(p, isReel)
        return guarded(Fishing.Fish.new, Fishing.Fish, p, "Base.BaitFish", isReel or false, 10.5, 20.5) or {}
    end

    reset("client")
    assert(loadSource(GUARD, "MDFX_Guard"))()
    local vanilla = Fishing.Fish.new
    run("server")
    fire(Events.OnGameBoot)
    check("不是伺服器：不包裝、不收指令、不印", Fishing.Fish.new == vanilla and #Events.OnClientCommand.fns == 0 and #W.prints == 0)

    for _, c in ipairs({
        { "Fishing 不在", function() Fishing = nil end },
        { "Fish 不在", function() Fishing.Fish = nil end },
        { "new 不在", function() Fishing.Fish.new = nil end },
    }) do
        server(c[2])
        check("伺服器形狀不符（" .. c[1] .. "）：不收指令、印 NOT installed", #Events.OnClientCommand.fns == 0 and printed("NOT installed") == 1)
    end

    local a = alice
    server()
    local wrapped = Fishing.Fish.new
    fire(Events.OnGameBoot)
    check("OnGameBoot 復查不重複包裝、不重複收指令", Fishing.Fish.new == wrapped and #Events.OnClientCommand.fns == 1)
    run("server")
    fire(Events.OnGameBoot)
    check("reloadlua 重新載入：不再包一層、不重複收指令", Fishing.Fish.new == wrapped and #Events.OnClientCommand.fns == 1)
    check("沒回報過：照原版當成沒在收線", bite(a).isReel == false and #W.prints == 0)
    send(a, { n = 1, taut = true })
    local f = bite(a)
    check("回報繃緊：改成正在收線", f.isReel == true)
    check("其他參數原樣傳給原版", f.class == Fishing.Fish and f.character == a and f.lure == "Base.BaitFish"
        and f.restN == 2 and f.rest[1] == 10.5 and f.rest[2] == 20.5)
    check("記一行，帶玩家名稱", #W.prints == 1 and printed('MDFX_FishingReelSync: a fish bit while player="alice"') == 1, W.prints[1])
    bite(a)
    check("第二次不再記", #W.prints == 1, #W.prints)
    check("別的 MOD 多傳的參數也照傳", Fishing.Fish:new(a, "x", false, 1, 2, "extra").rest[3] == "extra")
    check("別的玩家不受影響", bite(player("bob", 4)).isReel == false)
    send(a, { n = 2, taut = false })
    check("回報放鬆：回到原版判定", bite(a).isReel == false)
    server()
    send(a, { n = 1, taut = true })
    check("原版已判定正在收線：不動、不記", bite(a, true).isReel == true and #W.prints == 0, W.prints[1])

    -- 指令不保證先後
    server()
    send(a, { n = 2, taut = false })
    send(a, { n = 1, taut = true })
    check("繃緊晚到（序號較舊）：不採用", bite(a).isReel == false)
    send(a, { n = 2, taut = true })
    check("同一個序號：不採用", bite(a).isReel == false)
    send(a, { n = 3, taut = true })
    check("較新的序號：採用", bite(a).isReel == true)

    -- 重新登入、重生：同一個 onlineID 換了角色物件
    server()
    send(a, { n = 50, taut = true })
    local reborn = player("alice", 3)
    check("新角色不沿用舊角色的繃緊", bite(reborn).isReel == false)
    send(reborn, { n = 1, taut = true })
    check("新角色的序號重新算", bite(reborn).isReel == true)
    check("舊角色的紀錄已被蓋掉", bite(a).isReel == false)

    -- 繃緊只算 5 秒，續報才延長
    server()
    send(a, { n = 5, taut = true })
    W.clock = W.clock + 4999
    check("繃緊後 4999 毫秒：還算收線", bite(a).isReel == true)
    W.clock = W.clock + 1
    check("繃緊後 5000 毫秒沒有續報：回到原版判定", bite(a).isReel == false)
    send(a, { n = 4, taut = true })
    check("過期後遲到的舊繃緊（序號較舊）：不採用", bite(a).isReel == false)
    send(a, { n = 6, taut = true })
    check("過期後續報：又算收線", bite(a).isReel == true)
    W.back = 10000
    W.clock = W.clock + 5000
    check("系統時鐘往回調 10 秒：照樣 5 秒到期", bite(a).isReel == false)

    -- 壞掉的、別人的指令
    server()
    for _, c in ipairs({
        { "參數是 nil（空表到伺服器變 nil）", a, nil }, { "參數不是表", a, "x" }, { "沒有序號", a, { taut = true } },
        { "序號是字串", a, { n = "9", taut = true } }, { "沒有 taut", a, { n = 9 } }, { "taut 不是布林", a, { n = 9, taut = "yes" } },
        { "序號 0", a, { n = 0, taut = true } }, { "序號是負數", a, { n = -1, taut = true } }, { "序號是 NaN", a, { n = 0 / 0, taut = true } },
        { "別的 module", a, { n = 9, taut = true }, "OtherMod" }, { "別的 command", a, { n = 9, taut = true }, nil, "clientDied" },
        { "寄件者是 nil", nil, { n = 9, taut = true } },
    }) do
        local before = escaped
        send(c[2], c[3], c[4], c[5])
        check("不採用、不拋錯：" .. c[1], bite(a).isReel == false and escaped == before)
    end
    send(a, { n = 1, taut = true })
    check("壞指令不影響後面正常的回報", bite(a).isReel == true)

    -- 和會包 Fish.new 的釣魚 MOD 並存（先包、後包）
    local function modWrap()
        local orig = Fishing.Fish.new
        Fishing.Fish.new = function(self, ...)
            local r = orig(self, ...)
            r.modSaw = r.isReel
            return r
        end
    end
    server(modWrap)
    send(a, { n = 1, taut = true })
    check("別的 MOD 先包：兩邊都生效", bite(a).isReel == true and bite(a).modSaw == true and printed("NOT installed") == 0)
    server()
    modWrap()
    fire(Events.OnGameBoot)
    send(a, { n = 1, taut = true })
    check("別的 MOD 後包：兩邊都生效", bite(a).isReel == true and bite(a).modSaw == true)

    -- 查不到玩家時照原版，記一行
    server()
    local odd = { getUsername = function() return "odd" end }
    local r1 = bite(odd)
    bite(odd)
    check("查詢出錯：照原版判定、記一行", r1.isReel == false and printed("could not look up") == 1 and #W.prints == 1, #W.prints)
    server()
    local nameless = { getOnlineID = function() return 7 end, getUsername = function() error("no name") end }
    send(nameless, { n = 1, taut = true })
    check("寫 log 時出錯：照原版判定、不拋錯、記一行", bite(nameless).isReel == false and printed("could not look up") == 1, #W.prints)

    server()
    send(a, { n = 1, taut = true })
    print = function() error("no console") end
    check("連 log 都印不出來：不拋錯、照原版判定", bite(a).isReel == false)

    -- 原版或別的 MOD 的 Fish.new 自己拋錯：不攔
    server(function() Fishing.Fish.new = function() error("vanilla boom") end end)
    send(a, { n = 1, taut = true })
    for _, isReel in ipairs({ false, true }) do
        local ok, err = pcall(Fishing.Fish.new, Fishing.Fish, a, "x", isReel, 1, 2)
        check("原版拋錯照樣往外拋（isReel=" .. tostring(isReel) .. "）", not ok and tostring(err):find("vanilla boom", 1, true) ~= nil and printed("could not look up") == 0)
    end

    -- 往返：玩家端送出的指令照送出的時間交給伺服器，每 250 毫秒咬一次。回傳算收線的次數與總次數
    local function replay(cmds, from, to)
        server()
        local reel, total, k = 0, 0, 1
        for now = from, to, 250 do
            while cmds[k] and cmds[k].at <= now do
                W.clock = cmds[k].at
                if not cmds[k].lost then send(a, cmds[k].args, cmds[k].module, cmds[k].command) end
                k = k + 1
            end
            W.clock = now
            total = total + 1
            if bite(a).isReel then reel = reel + 1 end
        end
        return reel, total
    end
    rod = start(0.3)
    tick(750) -- 繃緊 12 秒
    local released = W.clock
    rod.tension = 0
    tick(1250) -- 放鬆 20 秒
    local cmds, ended = W.sent, W.clock
    local reel, total = replay(cmds, cmds[1].at, released)
    check("往返：一直收線 12 秒，每次咬鉤都算收線", reel == total and total == 48, reel .. "/" .. total)
    reel = replay(cmds, released + 16, ended)
    check("往返：放鬆後沒有一次算收線", reel == 0, reel)
    cmds[#cmds].lost = true
    reel = replay(cmds, released + 16, ended)
    local due = math.ceil(((cmds[#cmds - 1] or cmds[1]).at + 5000 - (released + 16)) / 250)
    check("往返：放鬆那則沒送到，伺服器最後收到繃緊的 5 秒後失效", reel == due and due > 0, reel .. "/" .. due)

    check("整套跑下來沒有錯誤從 MOD 漏出來", escaped == 0, escaped)

    return checks, failures
end

local REPORT = [[
        if not broken then
            local ok, err = pcall(report, self)
            if not ok then
                broken = true
                pcall(broke, err)
            end
        end
]]

local MUTANTS = {
    { "client", "拿掉防重複載入", "if MDFX_FishingReelSync then return end", "" },
    { "client", "單人也掛", "if installed or not isClient() then return end", "if installed then return end" },
    { "client", "再進遊戲重複掛", "if installed or not isClient() then return end", "if not isClient() then return end" },
    { "client", "形狀檢查不看 Fishing", "if not (Fishing and type", "if not (type" },
    { "client", "形狀檢查不看 Bobber", 'type(Fishing.Bobber) == "table" and ', "" },
    { "client", "形狀檢查不看 Bobber.update", ' and type(Fishing.Bobber.update) == "function"', "" },
    { "client", "形狀檢查不看 FishingRod", 'type(Fishing.FishingRod) == "table" and ', "" },
    { "client", "形狀檢查不看 getTension", ' and type(Fishing.FishingRod.getTension) == "function"', "" },
    { "client", "門檻寫錯", "local TAUT = 0.1 ", "local TAUT = 0.2 " },
    { "client", "剛好到門檻不算", "getTension() >= TAUT", "getTension() > TAUT" },
    { "client", "浮標移動後才讀", REPORT .. "        return update(self, ...)\n", "        local r = update(self, ...)\n" .. REPORT .. "        return r\n" },
    { "client", "不呼叫原版 update", "        return update(self, ...)\n", "" },
    { "client", "不傳後面的參數給 update", "return update(self, ...)", "return update(self)" },
    { "client", "拿掉回報的 pcall", "local ok, err = pcall(report, self)", "local ok, err = true, report(self)" },
    { "client", "拿掉寫 log 的 pcall", "pcall(broke, err)", "broke(err)" },
    { "client", "在 pcall 外組錯誤文字", "pcall(broke, err)", "pcall(broke, tostring(err))" },
    { "client", "續報用還沒對時的伺服器時間", "getTimestampMs()\n", "GameTime.getServerTimeMills()\n" },
    { "client", "時鐘往回調時不續報", "now < last.at or ", "" },
    { "client", "出錯後照樣回報", "broken = true\n", "\n" },
    { "client", "每幀都送", "if taut == (last ~= nil and last.taut) and not (taut and (now < last.at or now - last.at >= RESEND_MS)) then return end\n", "" },
    { "client", "只送繃緊", "if taut == (last ~= nil and last.taut) and", "if taut == (last ~= nil and last.taut) or not taut and" },
    { "client", "初值不當放鬆", "(last ~= nil and last.taut)", "(last and last.taut)" },
    { "client", "不續報", " and not (taut and (now < last.at or now - last.at >= RESEND_MS))", "" },
    { "client", "放鬆也續報", "(taut and (now < last.at", "(last and (now < last.at" },
    { "client", "續報剛好到時間不送", "now - last.at >= RESEND_MS", "now - last.at > RESEND_MS" },
    { "client", "續報太慢", "local RESEND_MS = 2000", "local RESEND_MS = 6000" },
    { "client", "所有本機玩家共用一份", "bobber.player:getPlayerNum()", "0" },
    { "client", "續報後不重新計時", "told[i] = { taut = taut, at = now }", "told[i] = { taut = taut, at = last and last.taut and last.at or now }" },
    { "client", "不記送過的狀態", "    told[i] = { taut = taut, at = now }\n", "" },
    { "client", "序號不遞增", "G.sent = G.sent + 1", "G.sent = 1" },
    { "server", "拿掉防重複載入", "if MDFX_FishingReelSyncServer then return end", "" },
    { "server", "OnGameBoot 重複包裝", "if installed then return end", "" },
    { "server", "形狀檢查不看 Fishing", "local fish = Fishing and Fishing.Fish", "local fish = Fishing.Fish" },
    { "server", "形狀檢查不看 Fish", 'type(fish) ~= "table" or ', "" },
    { "server", "形狀檢查不看 new", ' or type(fish.new) ~= "function"', "" },
    { "server", "不看 module", "module ~= MODULE or ", "" },
    { "server", "不看 command", "command ~= COMMAND or ", "" },
    { "server", "不看寄件者", " or not player then return end", " then return end" },
    { "server", "不驗參數是表", 'type(args) ~= "table" or ', "" },
    { "server", "不驗序號型別", ' or type(args.n) ~= "number"', "" },
    { "server", "不驗 taut 型別", ' or type(args.taut) ~= "boolean"', "" },
    { "server", "換了角色物件沿用舊紀錄", "if not line or line.player ~= player then", "if not line then" },
    { "server", "查詢不看角色物件", "line and line.player == character and line.taut", "line and line.taut" },
    { "server", "查詢不看有沒有紀錄", "line and line.player == character and line.taut", "line.player == character and line.taut" },
    { "server", "不看序號", "if args.n > line.n then", "if true then" },
    { "server", "同一個序號也收", "if args.n > line.n then", "if args.n >= line.n then" },
    { "server", "不記序號", "line.n, line.taut, line.at = args.n, args.taut, GameTime.getServerTimeMills()", "line.taut, line.at = args.taut, GameTime.getServerTimeMills()" },
    { "server", "不記狀態", "line.n, line.taut, line.at = args.n, args.taut, GameTime.getServerTimeMills()", "line.n, line.at = args.n, GameTime.getServerTimeMills()" },
    { "server", "續報不延長時間", "line.n, line.taut, line.at = args.n, args.taut, GameTime.getServerTimeMills()", "line.n, line.taut, line.at = args.n, args.taut, line.at or GameTime.getServerTimeMills()" },
    { "server", "繃緊永遠有效", " and GameTime.getServerTimeMills() - line.at < VALID_MS", "" },
    { "server", "收到時記系統時鐘", "args.taut, GameTime.getServerTimeMills()", "args.taut, getTimestampMs()" },
    { "server", "到期用系統時鐘算", "line.taut and GameTime.getServerTimeMills()", "line.taut and getTimestampMs()" },
    { "server", "剛好到期也算", "GameTime.getServerTimeMills() - line.at < VALID_MS", "GameTime.getServerTimeMills() - line.at <= VALID_MS" },
    { "server", "有效時間比續報間隔短", "local VALID_MS = 5000", "local VALID_MS = 1500" },
    { "server", "有效時間太長", "local VALID_MS = 5000", "local VALID_MS = 60000" },
    { "server", "拿掉寫 log 的 pcall", "pcall(complain, taut)", "complain(taut)" },
    { "server", "一律當成正在收線", "elseif taut then", "elseif true then" },
    { "server", "不改判定", "                isReel = true\n", "" },
    { "server", "原版已判定收線時也查", "if not isReel then", "if true then" },
    { "server", "拿掉查詢的 pcall", "local ok, taut = pcall(reportedTaut, character)", "local ok, taut = true, reportedTaut(character)" },
    { "server", "不傳後面的參數", "return original(self, character, lure, isReel, ...)", "return original(self, character, lure, isReel)" },
    { "server", "不收指令", "    Events.OnClientCommand.Add(onClientCommand)\n", "" },
    { "server", "單人、玩家端也裝", "MDFX_Guard.onServer(function()", "(function(f) f() end)(function()" },
}

local function mutate(src, from, to)
    local s, e = src:find(from, 1, true)
    if not s then return nil, "pattern not found: " .. from end
    if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
    return src:sub(1, s - 1) .. to .. src:sub(e + 1)
end

if arg and arg[1] == "--mutants" then
    -- 先確認沒突變的套件全綠：共同的失敗會讓每個突變都被算成抓到
    local okBase, baseChecks, baseFailures = pcall(runSuite, SOURCES, true)
    print = realPrint
    if not okBase or baseFailures ~= 0 then
        realPrint("BASELINE FAILED — " .. (okBase and (baseFailures .. "/" .. baseChecks .. " 項失敗") or ("套件拋錯：" .. tostring(baseChecks))))
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local side, name = m[1], m[1] .. "：" .. m[2]
        local src, why = mutate(SOURCES[side], m[3], m[4])
        if src and not loadSource(src, side) then src, why = nil, "does not compile" end
        if not src then
            broken = broken + 1
            realPrint("  BROKEN    " .. name .. " — " .. why)
        else
            local srcs = { client = SOURCES.client, server = SOURCES.server }
            srcs[side] = src
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if not ok then
                broken = broken + 1
                realPrint("  BROKEN    " .. name .. " — 套件拋錯：" .. tostring(checks))
            elseif failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", name, checks))
            else
                realPrint(string.format("  KILLED    %s（%d/%d 項轉紅）", name, failures, checks))
            end
        end
    end
    realPrint("")
    realPrint(string.format("%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCES, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
