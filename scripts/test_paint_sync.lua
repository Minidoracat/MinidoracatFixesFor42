-- MDFX_PaintSync 離線自我檢查（伺服器端＋玩家端一起測往返）
-- 用法（repo 根目錄，Lua 5.2 以上）： lua scripts/test_paint_sync.lua [--mutants]
--
-- 照載本機遊戲的原版 ISPaintAction.lua（PZ_HOME 可改安裝目錄），漆的動作由原版 complete 做；Java 端照 42.23.0 的形狀模擬：
--   * 引擎類別的方法表每個類別各一張、含繼承來的方法（LuaJavaClassExposer.java）
--   * transmitCustomColorToClients＝原版那則讀不對的訊息，只記次數
--   * 伺服器指令不保證先後（PacketTypes.java:518）：由測試決定哪一則先到
--   * 還沒載入的格子 getGridSquare 回 nil；isInChunkMap 看的是畫面範圍
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。
local MOD_LUA = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/"
local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCES = {
    client = readFile(MOD_LUA .. "client/Fixes/MDFX_PaintSync.lua"),
    server = readFile(MOD_LUA .. "server/Fixes/MDFX_PaintSyncServer.lua"),
}
local GUARD = readFile(MOD_LUA .. "shared/Fixes/MDFX_Guard.lua")
local VANILLA = readFile(PZ_HOME .. "/media/lua/shared/BuildingObjects/TimedActions/ISPaintAction.lua")
local realPrint = print

local COLOURS = { PaintRed = { r = 0.63, g = 0.10, b = 0.10 }, PaintBlue = { r = 0.35, g = 0.35, b = 0.80 }, PaintGreen = { r = 0.41, g = 0.80, b = 0.41 } }
local CHAIR, CRATE, WHITE, WALL = "carpentry_01_44", "carpentry_01_16", "carpentry_02_104", "walls_interior_house_02_49"
local KIND = { [CHAIR] = "chair", [CRATE] = "crates", [WHITE] = "crates", [WALL] = "wall" }

local function newEvent()
    local ev = { fns = {} }
    function ev.Add(fn) ev.fns[#ev.fns + 1] = fn end
    return ev
end

local function list(t)
    return { size = function() return #t end, get = function(_, i) assert(i >= 0 and i < #t, "index out of bounds") return t[i + 1] end }
end

local function color(r, g, b, a)
    return { getR = function() return r end, getG = function() return g end, getB = function() return b end, getA = function() return a end }
end

local function sprite(name)
    local props = { has = function() return false end, get = function(_, k) return k == "PaintingType" and KIND[name] or nil end }
    return { name = name, getName = function() return name end, getProperties = function() return props end }
end
local sprites = setmetatable({}, { __index = function(t, k) t[k] = sprite(k) return t[k] end })

-- 一端的遊戲：自己的全域、自己的世界
local function newSide(role)
    local side = { role = role, prints = {}, clock = 1000000, loaded = {}, looks = 0, vanillaSent = {}, tileSent = 0, sent = {}, players = {}, escaped = 0,
        inMap = function() return true end }
    local env = setmetatable({}, { __index = _G })
    side.env, env._G = env, env
    env.Events = { OnGameBoot = newEvent(), OnGameStart = newEvent(), OnServerCommand = newEvent(), OnTick = newEvent() }
    env.isServer = function() return role == "server" end
    env.isClient = function() return role == "client" end
    env.getTimestampMs = function() return side.clock end
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        side.prints[#side.prints + 1] = table.concat(parts, " ")
    end

    -- 物件：方法在類別的表上，IsoThumpable 有自己的一份
    side.classes = {}
    for _, class in ipairs({ "IsoObject", "IsoThumpable" }) do
        side.classes[class] = {
            getSprite = function(o) return o.sprite end,
            setSpriteFromName = function(o, name) o.sprite = sprites[name] o.swaps = (o.swaps or 0) + 1 end,
            getCustomColor = function(o) return o.color end,
            setCustomColor = function(o, r, g, b, a)
                o.color = type(r) == "table" and r or color(r, g, b, a)
                o.painted = (o.painted or 0) + 1
            end,
            getSquare = function(o) return o.square end,
            getObjectIndex = function(o)
                for i, other in ipairs(o.square and o.square.list or {}) do if other == o then return i - 1 end end
                return -1
            end,
            getModData = function() return {} end,
            getNorth = function() return false end,
            transmitCustomColorToClients = function(o) side.vanillaSent[#side.vanillaSent + 1] = o end,
            transmitUpdatedSpriteToClients = function() side.tileSent = side.tileSent + 1 end,
        }
    end
    function side.load(x, y, z, tiles)
        local square = { list = {}, getX = function() return x end, getY = function() return y end, getZ = function() return z end }
        square.getObjects = function() return list(square.list) end
        for i, tile in ipairs(tiles) do
            square.list[i] = setmetatable({ sprite = sprites[tile], square = square }, { __index = side.classes[tile == CHAIR and "IsoObject" or "IsoThumpable"] })
        end
        side.loaded[x .. "," .. y .. "," .. z] = square
        return square.list
    end
    local cell = {}
    function cell:getGridSquare(x, y, z) side.looks = side.looks + 1 return side.loaded[x .. "," .. y .. "," .. z] end
    function cell:isInChunkMap(x, y) return side.inMap(x, y) end
    env.getCell = function() return cell end

    -- 原版漆的動作要用到的
    env.require = function() end
    env.ISBaseTimedAction = { derive = function() local c = {} c.__index = c return c end }
    env.getSprite = function(name) return sprites[name] end
    env.instanceof = function(o, class) return getmetatable(o).__index == side.classes[class] end
    env.ISPaintMenu = { getWallType = function(o) return KIND[o.sprite.name] end }
    env.ISBuildMenu = { cheat = false }
    env.IsoFlagType = {}
    env.ColorInfo = { new = color }
    env.Painting = { wall = { PaintRed = "wall_red", PaintBlue = "wall_blue" } }
    env.OtherPainting = { chair = COLOURS, crates = COLOURS }
    env.getOnlinePlayers = function() return list(side.players) end
    env.sendServerCommand = function(player, module, command, args)
        local copy = {}
        for k, v in pairs(args) do
            assert(type(v) == "string" or type(v) == "number", "cannot travel: " .. k)
            copy[k] = v
        end
        side.sent[#side.sent + 1] = { to = player, module = module, command = command, args = copy }
    end
    side.offFile = false
    env.getModStorage = function()
        return { exists = function(_, name) return side.offFile == name end }
    end
    function side.run(src, name) return assert(load(src, "=" .. name, "t", env))() end
    function side.fire(ev, ...)
        for _, fn in ipairs(env.Events[ev].fns) do
            local ok = pcall(fn, ...)
            if not ok then side.escaped = side.escaped + 1 end
        end
    end
    function side.printed(needle)
        local n = 0
        for _, line in ipairs(side.prints) do if line:find(needle, 1, true) then n = n + 1 end end
        return n
    end
    side.run(VANILLA, "ISPaintAction.lua")
    side.run(GUARD, "MDFX_Guard.lua")
    return side
end

local function look(o)
    local c = o.color
    return o.sprite.name .. (c and string.format(" %.2f,%.2f,%.2f", c.getR(), c.getG(), c.getB()) or " -")
end

local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label, (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or ""))
        end
    end
    local function at(x, y) return { getX = function() return x end, getY = function() return y end } end

    -- ── 伺服器端 ──
    local function server(before)
        local s = newSide("server")
        s.players = { at(100, 100) }
        if before then before(s) end
        s.run(srcs.server, "server")
        return s
    end
    local function paint(s, object, name)
        local pot = { used = 0, UseAndSync = function(p) p.used = p.used + 1 if s.onUse then s.onUse() end end }
        local thump = object ~= nil and s.env.instanceof(object, "IsoThumpable")
        local ok, result = pcall(s.env.ISPaintAction.complete, { thumpable = object, painting = name, paintPot = pot, isThump = thump })
        return ok, result, pot.used
    end
    local function engines(s) return s.classes.IsoObject.transmitCustomColorToClients, s.classes.IsoThumpable.transmitCustomColorToClients end

    local s = newSide("server")
    local objects = s.load(100, 100, 0, { "floor", CHAIR })
    paint(s, objects[2], "PaintRed")
    check("對照（沒裝）：伺服器有顏色，只送原版那一則", look(objects[2]) == CHAIR .. " 0.63,0.10,0.10" and #s.vanillaSent == 1 and #s.sent == 0)

    s = server()
    objects = s.load(100, 100, 0, { "floor", CHAIR })
    local e1, e2 = engines(s)
    local ok, result, used = paint(s, objects[2], "PaintRed")
    local a = s.sent[1] and s.sent[1].args or {}
    check("漆椅子：原版做完一次、回傳與扣漆照舊", ok and result == true and used == 1 and look(objects[2]) == CHAIR .. " 0.63,0.10,0.10")
    check("漆椅子：不送原版那一則，改送一則指令", #s.vanillaSent == 0 and #s.sent == 1, #s.vanillaSent .. "/" .. #s.sent)
    check("指令：哪一格、第幾件、圖塊、顏色都是伺服器那件的", s.sent[1] and s.sent[1].module == "MinidoracatFixes" and s.sent[1].command == "paint"
        and a.x == 100 and a.y == 100 and a.z == 0 and a.i == 1 and a.s == CHAIR and a.from == nil and a.r == 0.63 and a.g == 0.10 and a.b == 0.10 and a.n == 1)
    local n1, n2 = engines(s)
    check("做完就換回引擎的方法", n1 == e1 and n2 == e2)
    paint(s, objects[2], "PaintBlue")
    check("序號遞增；診斷只記一行", s.sent[2].args.n == 2 and #s.prints == 1 and s.printed("sent the new colour of " .. CHAIR .. " to 1 nearby player(s)") == 1, s.prints[1])

    s = server()
    objects = s.load(100, 100, -1, { "floor", CRATE })
    paint(s, objects[2], "PaintBlue")
    a = s.sent[1].args
    check("二級木箱：帶新圖塊與漆之前的圖塊", a.s == WHITE and a.from == CRATE and a.z == -1, tostring(a.from))
    paint(s, objects[2], "PaintRed")
    check("重漆木箱：照樣帶漆之前的圖塊，這一則單獨也用得了", s.sent[2].args.from == CRATE and s.sent[2].args.s == WHITE and s.sent[2].args.r == 0.63)

    s = server()
    objects = s.load(100, 100, 0, { "floor", WALL })
    e1, e2 = engines(s)
    paint(s, objects[2], "PaintRed")
    n1, n2 = engines(s)
    check("漆牆（換整張圖塊的那種）：照原版，不送指令、不印、方法換回", #s.sent == 0 and s.tileSent == 1 and #s.prints == 0 and n1 == e1 and n2 == e2)

    s = server(function(side) side.players = { at(100, 100), at(220, -20), at(220.5, 100), at(100, 220.5), at(100, -21) } end)
    objects = s.load(100, 100, 0, { CHAIR })
    paint(s, objects[1], "PaintRed")
    check("兩軸各 120 格內才送，超過一軸就不送", #s.sent == 2 and s.sent[1].to == s.players[1] and s.sent[2].to == s.players[2], #s.sent)
    check("同一件送給每個人的序號相同", s.sent[1].args.n == 1 and s.sent[2] and s.sent[2].args.n == 1)
    s.players = {}
    ok = paint(s, objects[1], "PaintBlue")
    check("附近沒有人：照樣漆好、不送", ok and #s.sent == 2 and look(objects[1]) == CHAIR .. " 0.35,0.35,0.80")

    s = server()
    objects = s.load(100, 100, 0, { CHAIR, CHAIR })
    s.onUse = function() objects[2]:transmitCustomColorToClients() end
    paint(s, objects[1], "PaintRed")
    check("同一段時間別的物件送顏色：照原方法，不當成這一件", #s.sent == 1 and #s.vanillaSent == 1 and s.vanillaSent[1] == objects[2])
    s.onUse = function() objects[1]:transmitCustomColorToClients("someone") end
    paint(s, objects[1], "PaintRed")
    check("帶參數的呼叫不是原版那一種：照原方法", #s.sent == 2 and #s.vanillaSent == 2 and s.vanillaSent[2] == objects[1])

    s = server()
    objects = s.load(100, 100, 0, { CHAIR })
    e1 = engines(s)
    s.onUse = function() error("pot broke", 0) end
    ok, result = paint(s, objects[1], "PaintRed")
    check("原版中途出錯：錯誤原樣往外丟、不印", not ok and result == "pot broke" and s.printed("could not") == 0, result)
    s.onUse = nil
    paint(s, objects[1], "PaintBlue")
    check("下一次照常送，方法換回引擎那支", #s.sent == 2 and #s.vanillaSent == 0 and engines(s) == e1, #s.sent)

    s = server()
    ok, result = paint(s, nil, "PaintRed")
    check("物件已經不在：原版的錯誤照舊，不多印", not ok and result:find("ISPaintAction.lua", 1, true) and #s.prints == 0, result)

    s = server()
    objects = s.load(100, 100, 0, { CHAIR })
    s.env.sendServerCommand = function() error("call failed") end
    ok, result, used = paint(s, objects[1], "PaintRed")
    paint(s, objects[1], "PaintRed")
    check("自己送不出去：漆照樣完成、記一行、不退回原版那一則", ok and result == true and used == 1 and #s.vanillaSent == 0 and #s.prints == 1
        and s.printed("could not send a new colour") == 1, #s.prints)

    s = server()
    objects = s.load(100, 100, 0, { CHAIR })
    s.classes.IsoObject.transmitCustomColorToClients = nil
    ok = paint(s, objects[1], "PaintRed")
    check("引擎拿掉那個方法：記一行，不自己補一個", not ok and s.printed("no transmitCustomColorToClients") == 1 and s.classes.IsoObject.transmitCustomColorToClients == nil)

    s = server()
    objects = s.load(100, 100, 0, { CHAIR })
    objects[1].square = nil
    ok = paint(s, objects[1], "PaintRed")
    objects = s.load(100, 100, 0, { CHAIR })
    local gone = table.remove(objects, 1)
    ok = ok and paint(s, gone, "PaintRed")
    check("物件已經離開那一格：不送、不出錯", ok and #s.sent == 0 and #s.vanillaSent == 0 and #s.prints == 0, s.prints[1])

    -- 安裝與停用
    for _, role in ipairs({ "client", "single" }) do
        s = newSide(role)
        local complete = s.env.ISPaintAction.complete
        s.env.getModStorage = function() error("must not be asked") end
        s.run(srcs.server, "server")
        s.fire("OnGameBoot")
        check("不是伺服器（" .. role .. "）：不包裝、不查檔案、不印", s.env.ISPaintAction.complete == complete and #s.prints == 0)
    end
    s = newSide("server")
    local complete = s.env.ISPaintAction.complete
    s.offFile = "MDFX_PaintSync_off.txt"
    s.run(srcs.server, "server")
    s.fire("OnGameBoot")
    objects = s.load(100, 100, 0, { CHAIR })
    paint(s, objects[1], "PaintRed")
    check("放了停用檔：完全照原版、印一行", s.env.ISPaintAction.complete == complete and #s.vanillaSent == 1 and #s.sent == 0 and #s.prints == 1
        and s.printed("turned off by MDFX_PaintSync_off.txt") == 1, s.prints[1])
    s = newSide("server")
    complete = s.env.ISPaintAction.complete
    s.env.getModStorage = nil
    s.run(srcs.server, "server")
    s.fire("OnGameBoot")
    check("查不了停用檔：不裝、印一行 NOT installed", s.env.ISPaintAction.complete == complete and #s.prints == 1 and s.printed("NOT installed: could not check") == 1, s.prints[1])
    s = newSide("server")
    complete = s.env.ISPaintAction.complete
    s.env.getModStorage = function() return { exists = function() end } end
    s.run(srcs.server, "server")
    check("引擎查檔案時出錯（Kahlua 回 nil、不丟錯）：不裝、印一行 NOT installed", s.env.ISPaintAction.complete == complete and #s.prints == 1
        and s.printed("NOT installed: could not check") == 1, s.prints[1])
    for _, gone in ipairs({ "ISPaintAction", "complete" }) do
        s = server(function(side) if gone == "complete" then side.env.ISPaintAction.complete = nil else side.env.ISPaintAction = nil end end)
        s.fire("OnGameBoot")
        check("原版形狀變了（" .. gone .. "）：印一行 NOT installed", #s.prints == 1 and s.printed("NOT installed: vanilla ISPaintAction shape changed") == 1)
    end

    s = server()
    complete = s.env.ISPaintAction.complete
    s.fire("OnGameBoot")
    objects = s.load(100, 100, 0, { CHAIR })
    paint(s, objects[1], "PaintRed")
    s.run(srcs.server, "server")
    paint(s, objects[1], "PaintRed")
    check("開機復查、重新載入這個檔：不再包一層，序號接續", s.env.ISPaintAction.complete == complete and #s.sent == 2 and s.sent[2].args.n == 2)
    s.run(VANILLA, "ISPaintAction.lua")
    s.env.MDFX_Guard.installed = {}
    s.run(srcs.server, "server")
    paint(s, objects[1], "PaintRed")
    check("原版檔與這個檔都重新載入：重新包裝，序號接著數", s.env.ISPaintAction.complete ~= complete and #s.sent == 3 and s.sent[3].args.n == 3, #s.sent)
    for _, calls in ipairs({ true, false }) do
        s = server()
        local ours, own = s.env.ISPaintAction.complete, 0
        s.env.ISPaintAction.complete = function(self)
            own = own + 1
            if calls then ours(self) end
            self.thumpable:setCustomColor(color(0.1, 0.2, 0.3, 1))
            self.thumpable:transmitCustomColorToClients()
            return true
        end
        s.fire("OnGameBoot")
        objects = s.load(100, 100, 0, { CHAIR })
        e1 = engines(s)
        paint(s, objects[1], "PaintRed")
        a = s.sent[1] and s.sent[#s.sent].args or {}
        check("別的 MOD 後來換掉 complete（" .. (calls and "先呼叫原本的再改色" or "整支自己做") .. "）：最後送的是它的顏色，沒有原版那一則",
            own == 1 and #s.sent == (calls and 2 or 1) and #s.vanillaSent == 0 and engines(s) == e1 and a.r == 0.1 and a.n == #s.sent, #s.sent .. "/" .. #s.vanillaSent)
    end

    -- ── 玩家端 ──
    local function client(before)
        local c = newSide("client")
        if before then before(c) end
        c.run(srcs.client, "client")
        c.fire("OnGameStart")
        return c
    end
    local function get(c, args, module, command)
        local copy = {}
        for k, v in pairs(args) do copy[k] = v end
        c.fire("OnServerCommand", module or "MinidoracatFixes", command or "paint", copy)
    end
    local function wait(c, ms) for _ = 1, math.floor(ms / 50) do c.clock = c.clock + 50 c.fire("OnTick") end end
    local function msg(n, name, tile, from, i, x)
        local rgb = COLOURS[name]
        return { n = n, x = x or 100, y = 100, z = 0, i = i or 1, s = tile, from = from, r = rgb.r, g = rgb.g, b = rgb.b }
    end
    local RED, BLUE = " 0.63,0.10,0.10", " 0.35,0.35,0.80"

    local c = newSide("single")
    c.run(srcs.client, "client")
    c.fire("OnGameStart")
    check("單人：不收指令、每幀不做事", #c.env.Events.OnServerCommand.fns == 0 and #c.env.Events.OnTick.fns == 0 and #c.prints == 0)
    c = client()
    c.fire("OnGameStart")
    c.run(srcs.client, "client")
    c.fire("OnGameStart")
    check("再進一次遊戲、重新載入：只登記一次", #c.env.Events.OnServerCommand.fns == 1 and #c.env.Events.OnTick.fns == 1)

    objects = c.load(100, 100, 0, { "floor", CHAIR, CRATE, CHAIR })
    get(c, msg(1, "PaintRed", CHAIR))
    get(c, msg(2, "PaintBlue", WHITE, CRATE, 2))
    check("椅子當場有顏色，木箱連圖塊一起換", look(objects[2]) == CHAIR .. RED and look(objects[3]) == WHITE .. BLUE, look(objects[3]))
    check("地板、同一格另一張同款椅子沒動；沒換圖塊的不重設圖塊", look(objects[1]) == "floor -" and look(objects[4]) == CHAIR .. " -" and objects[2].swaps == nil)
    check("兩件各自的顏色物件", objects[2].color ~= objects[3].color)
    get(c, msg(9, "PaintBlue", CHAIR), "OtherMod")
    get(c, msg(9, "PaintBlue", CHAIR), nil, "fishingLine")
    check("別的 module、別的指令：不理", look(objects[2]) == CHAIR .. RED)
    get(c, msg(1, "PaintRed", CHAIR))
    check("分割畫面收到第二份：不重做", objects[2].painted == 1, objects[2].painted)

    c = client()
    objects = c.load(100, 100, 0, { "floor", CHAIR })
    get(c, msg(11, "PaintBlue", CHAIR))
    get(c, msg(10, "PaintRed", CHAIR))
    check("連漆，舊的那則晚到：停在最後的顏色", look(objects[2]) == CHAIR .. BLUE)
    get(c, msg(12, "PaintRed", CHAIR))
    check("更新的照收", look(objects[2]) == CHAIR .. RED)

    c = client()
    objects = c.load(100, 100, 0, { "floor", CRATE })
    get(c, msg(11, "PaintBlue", WHITE, CRATE))
    get(c, msg(10, "PaintRed", WHITE, CRATE))
    check("木箱第二次漆的那則先到：圖塊換好、停在最後的顏色", look(objects[2]) == WHITE .. BLUE and objects[2].painted == 1, look(objects[2]))

    -- 人剛走進範圍：那一格的資料是漆之前寄出的
    c = client()
    get(c, msg(10, "PaintRed", WHITE, CRATE))
    get(c, msg(11, "PaintBlue", WHITE, CRATE))
    wait(c, 50000)
    objects = c.load(100, 100, 0, { "floor", CRATE })
    wait(c, 300)
    check("等了 50 秒才載入，兩則都到了：圖塊換好、停在最後的顏色、只上一次", look(objects[2]) == WHITE .. BLUE and objects[2].painted == 1, look(objects[2]))
    local looks = c.looks
    wait(c, 5000)
    check("處理完就不再看", c.looks == looks and #c.prints == 0)
    c = client()
    get(c, msg(1, "PaintRed", CHAIR))
    wait(c, 70000)
    looks = c.looks
    wait(c, 5000)
    objects = c.load(100, 100, 0, { "floor", CHAIR })
    wait(c, 5000)
    check("一直沒載入：60 秒後放棄，不再看", c.looks == looks and look(objects[2]) == CHAIR .. " -")

    c = client(function(side) side.inMap = function(x) return x < 200 end end)
    get(c, msg(1, "PaintRed", CHAIR, nil, 1, 210))
    looks = c.looks
    wait(c, 5000)
    check("畫面範圍外：不等", c.looks == looks and looks == 1)
    get(c, msg(2, "PaintRed", CHAIR))
    wait(c, 1000)
    c.inMap = function() return false end
    wait(c, 1000)
    looks = c.looks
    wait(c, 1000)
    check("等的時候走遠了：不再等", c.looks == looks)

    c = client()
    objects = c.load(100, 100, 0, { "floor", "other_tile" })
    get(c, msg(1, "PaintRed", CHAIR))
    looks = c.looks
    wait(c, 1000)
    check("對不上時每 250 毫秒試一次，不是每幀", c.looks - looks == 4, c.looks - looks)
    wait(c, 3000)
    table.remove(objects, 2)
    objects[2] = c.load(300, 300, 0, { CHAIR })[1]
    wait(c, 300)
    check("4 秒後別的更新才到：補上顏色，不印", look(objects[2]) == CHAIR .. RED and #c.prints == 0, look(objects[2]))
    for _, tiles in ipairs({ { "floor", "other_tile" }, { "floor" } }) do
        c = client()
        c.load(100, 100, 0, tiles)
        get(c, msg(1, "PaintRed", CHAIR))
        wait(c, 6000)
        looks = c.looks
        objects = c.load(100, 100, 0, { "floor", CHAIR })
        wait(c, 6000)
        check("5 秒還對不上（" .. #tiles .. " 件）：放棄、印一行", c.looks == looks and look(objects[2]) == CHAIR .. " -" and #c.prints == 1
            and c.printed("expected " .. CHAIR .. " at 100,100,0, found " .. (tiles[2] or "nil")) == 1 and c.escaped == 0, c.prints[1])
    end
    c.load(100, 100, 0, { "floor" })
    get(c, msg(2, "PaintRed", CHAIR))
    wait(c, 6000)
    check("第二次不再印", #c.prints == 1)

    c = client()
    c.load(100, 100, 0, { "floor", "other_tile" })
    get(c, msg(1, "PaintRed", CHAIR))
    wait(c, 1000)
    c.clock = c.clock - 3600000
    looks = c.looks
    wait(c, 1000)
    check("系統時鐘往回調一小時：照樣試", c.looks > looks)

    c = client()
    objects = c.load(100, 100, 0, { "floor", CHAIR })
    objects[2].setCustomColor = function() error("boom") end
    get(c, msg(1, "PaintRed", CHAIR))
    get(c, msg(2, "PaintRed", CHAIR))
    looks = c.looks
    wait(c, 1000)
    check("上色時出錯：不再試", c.looks == looks)
    objects[2].setCustomColor = nil
    get(c, msg(3, "PaintBlue", CHAIR))
    check("上色時出錯：不往外丟、印一行、之後照常", c.escaped == 0 and #c.prints == 1 and c.printed("boom") == 1 and look(objects[2]) == CHAIR .. BLUE, #c.prints)

    c = client()
    get(c, msg(1, "PaintRed", CHAIR))
    objects = c.load(100, 100, 0, { "floor", CHAIR })
    objects[2].setCustomColor = function() error("boom") end
    wait(c, 300)
    looks = c.looks
    wait(c, 1000)
    check("等到載入才出錯：一樣不往外丟、不再試", c.escaped == 0 and c.looks == looks and c.printed("boom") == 1, c.escaped)

    c = client()
    c.fire("OnServerCommand", "MinidoracatFixes", "paint", nil)
    check("指令沒帶內容（伺服器是別的版本）：不往外丟、印一行", c.escaped == 0 and #c.prints == 1, #c.prints)

    -- 記住的件數有上限：滿了忘掉最舊的一半。剛收到的、還在等的不忘，不然舊顏色會蓋回來
    c = client()
    local function chair(i)
        objects = c.load(1000 + i, 100, 0, { "floor", CHAIR })
        get(c, msg(100 + i, "PaintBlue", CHAIR, nil, 1, 1000 + i))
        return objects[2]
    end
    get(c, msg(50, "PaintRed", CHAIR))                 -- 這一格還沒載入，等著
    local first, recent = chair(1), nil
    for i = 2, 1005 do
        local o = chair(i)
        if i == 999 then recent = o end
    end
    get(c, msg(1, "PaintRed", CHAIR, nil, 1, 1001))
    get(c, msg(2, "PaintRed", CHAIR, nil, 1, 1999))
    check("超過 1000 件：最舊的忘了，剛收到的還記得", look(first) == CHAIR .. RED and look(recent) == CHAIR .. BLUE, look(first) .. " | " .. look(recent))
    objects = c.load(100, 100, 0, { "floor", CHAIR })
    get(c, msg(2000, "PaintBlue", CHAIR))
    wait(c, 300)
    check("忘掉舊的時候，還在等的那一則不會漏掉：更新的來了就不再上舊顏色", look(objects[2]) == CHAIR .. BLUE, look(objects[2]))

    -- ── 兩端接起來：伺服器漆，玩家端照指令上色 ──
    s, c = server(), client()
    local so, co = s.load(100, 100, 0, { "floor", CHAIR, CRATE }), c.load(100, 100, 0, { "floor", CHAIR, CRATE })
    paint(s, so[2], "PaintRed")
    paint(s, so[3], "PaintBlue")
    paint(s, so[2], "PaintGreen")
    paint(s, so[3], "PaintRed")
    for i = #s.sent, 1, -1 do get(c, s.sent[i].args) end
    wait(c, 300)
    check("四次漆、指令倒著到：兩件都和伺服器一樣", look(co[2]) == look(so[2]) and look(co[3]) == look(so[3]) and look(co[3]) == WHITE .. RED,
        look(co[2]) .. " | " .. look(co[3]))
    return checks, failures
end

local MUTANTS = {
    { "server", "不擋原版那一則", "        if not ok then complain(err) end\n    end\nend\n\nlocal decided", "        if not ok then complain(err) end\n        engine(other, ...)\n    end\nend\n\nlocal decided" },
    { "server", "出錯就退回原版那一則", "local ok, err = pcall(send, object)\n        if not ok then complain(err) end", "local ok, err = pcall(send, object)\n        if not ok then complain(err) engine(other, ...) end" },
    { "server", "別的物件也攔", "other ~= object or select", "select" },
    { "server", "帶參數的也攔", ' or select("#", ...) > 0', "" },
    { "server", "內層也換方法", "                if hooked and hooked.action == self then return originals.complete(self, ...) end\n", "" },
    { "server", "上次留下的當成同一次", "hooked and hooked.action == self", "hooked" },
    { "server", "做完不換回", "return unhook(originals.complete(self, ...))", "return originals.complete(self, ...)" },
    { "server", "開始時不先換回上次留下的", "                unhook()\n                if self", "                if self" },
    { "server", "不傳回原版的結果", "    return ...\nend\n\nlocal function hook", "end\n\nlocal function hook" },
    { "server", "拿掉送出的 pcall", "local ok, err = pcall(send, object)", "local ok, err = true, send(object)" },
    { "server", "物件不在也硬換", "if self.thumpable then", "if true then" },
    { "server", "引擎沒有那個方法也補一個", '    if type(engine) ~= "function" then return complain("no transmitCustomColorToClients") end\n', "" },
    { "server", "不帶漆之前的圖塊", "from = BEFORE[tile],", "" },
    { "server", "離開格子也送", "index < 0 or ", "" },
    { "server", "全服都送", "if math.abs(player:getX() - x) <= AREA and math.abs(player:getY() - y) <= AREA then", "if true then" },
    { "server", "只看東西向", " and math.abs(player:getY() - y) <= AREA", "" },
    { "server", "只看南北向", "math.abs(player:getX() - x) <= AREA and ", "" },
    { "server", "剛好 120 格不送", "math.abs(player:getX() - x) <= AREA", "math.abs(player:getX() - x) < AREA" },
    { "server", "序號不遞增", "PaintSyncServer.n + 1", "PaintSyncServer.n * 0 + 1" },
    { "server", "重新載入從頭數", "MDFX_PaintSyncServer = MDFX_PaintSyncServer or { n = 0 }", "MDFX_PaintSyncServer = { n = 0 }" },
    { "server", "不看停用檔", "if off ~= false then", "if not ok then" },
    { "server", "查不了停用檔也裝", "if off ~= false then", "if ok and off ~= false then" },
    { "server", "引擎查檔案出錯也裝", "if off ~= false then", "if off then" },
    { "server", "單人、玩家端也裝", "MDFX_Guard.onServer(function()", "(function(f) f() end)(function()" },
    { "client", "不看圖塊", "if tile and (tile == a.s or tile == a.from) then", "if tile then" },
    { "client", "不認漆之前的圖塊", " or tile == a.from) then", ") then" },
    { "client", "不換圖塊", "        if tile ~= a.s then object:setSpriteFromName(a.s) end\n", "" },
    { "client", "每次都重設圖塊", "if tile ~= a.s then object:setSpriteFromName(a.s) end", "object:setSpriteFromName(a.s)" },
    { "client", "不查件數", "a.i < objects:size() and objects:get(a.i) or nil", "objects:get(a.i)" },
    { "client", "收舊的", "a.n <= last.n", "false" },
    { "client", "同一則再做一次", "a.n <= last.n", "a.n < last.n" },
    { "client", "被取代的還在等", "        last.done = true\n", "" },
    { "client", "還沒載入就放棄", "if not square then return a.tries <= 0 or not cell:isInChunkMap(a.x, a.y) end", "if not square then return true end" },
    { "client", "範圍外也等", " or not cell:isInChunkMap(a.x, a.y)", "" },
    { "client", "一直等下去", "return a.tries <= 0 or not cell", "return not cell" },
    { "client", "只等 30 秒", "LOADING_TRIES, MISMATCH_TRIES = 240", "LOADING_TRIES, MISMATCH_TRIES = 120" },
    { "client", "對不上馬上放棄", "    if a.tries > 0 then return false end\n", "" },
    { "client", "對不上也等 60 秒", "    a.tries = math.min(a.tries, MISMATCH_TRIES)\n", "" },
    { "client", "每幀都試", "    if math.abs(now - triedAt) < RETRY_MS then return end -- 系統時鐘被往回調也照樣試\n", "" },
    { "client", "時鐘往回調就停住", "math.abs(now - triedAt)", "(now - triedAt)" },
    { "client", "拿掉上色的 pcall", "local ok, result = pcall(fn, a)", "local ok, result = true, fn(a)" },
    { "client", "出錯的一直重試", "return not ok or result", "return ok and result" },
    { "client", "每次都印", "    told = true\n", "" },
    { "client", "一直記不清", "        if count >= REMEMBER then forget(a.n - REMEMBER / 2) end\n", "" },
    { "client", "滿了全部忘掉", "a.n > n or not a.done", "not a.done" },
    { "client", "還在等的也忘", "a.n > n or not a.done", "a.n > n" },
    { "client", "收指令沒有保護", "guarded(receive, args)", "receive(args)" },
    { "client", "單人也收", "if installed or not isClient() then return end", "if installed then return end" },
    { "client", "每次進遊戲都登記", "if installed or not isClient() then return end", "if not isClient() then return end" },
    { "client", "重新載入再登記", "if MDFX_PaintSync then return end\n", "" },
    { "client", "不看 module", "module == MODULE and ", "" },
    { "client", "不看指令", " and command == COMMAND", "" },
}

local function mutate(src, from, to)
    local s, e = src:find(from, 1, true)
    if not s then return nil, "pattern not found: " .. from end
    if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
    return src:sub(1, s - 1) .. to .. src:sub(e + 1)
end

if arg and arg[1] == "--mutants" then
    local okBase, baseChecks, baseFailures = pcall(runSuite, SOURCES, true)
    if not okBase or baseFailures ~= 0 then
        print("BASELINE FAILED — " .. (okBase and (baseFailures .. "/" .. baseChecks .. " 項失敗") or tostring(baseChecks)))
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local side, name = m[1], m[1] .. "：" .. m[2]
        local src, why = mutate(SOURCES[side], m[3], m[4])
        if src and not load(src, side) then src, why = nil, "does not compile" end
        if not src then
            broken = broken + 1
            print("  BROKEN    " .. name .. " — " .. why)
        else
            local srcs = { client = SOURCES.client, server = SOURCES.server }
            srcs[side] = src
            local ok, checks, failures = pcall(runSuite, srcs, true)
            if not ok then
                broken = broken + 1
                print("  BROKEN    " .. name .. " — 套件拋錯：" .. tostring(checks))
            elseif failures == 0 then
                survived = survived + 1
                print(string.format("  SURVIVED  %s（%d 項全綠）", name, checks))
            else
                print(string.format("  KILLED    %s（%d/%d 項轉紅）", name, failures, checks))
            end
        end
    end
    print(string.format("\n%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCES, false)
print(string.format("\n%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
