-- MDFX_PaintDoorFence 離線自我檢查
-- 用法（repo 根目錄，Lua 5.2 以上）： lua scripts/test_paint_door_fence.lua [--mutants]
--
-- 照載本機遊戲的原版 ISPaintMenu.lua、ISPaintCursor.lua、ISPaintSignAction.lua（PZ_HOME 可改安裝目錄）；Java 端照 42.23.0 的形狀模擬：
--   * 引擎類別的方法表每個類別各一張、含繼承來的方法（LuaJavaClassExposer.java）；IsoWindow 自己一張，本 MOD 不包
--   * 高亮開關與顏色每位玩家各一份（IsoObject.java:4899-4974）；getHighlightColor 每次回同一個物件；關亮不會重設顏色
--   * 頂點光 ABGR 整數、每個角與每位玩家都不同；最高位是 1，Lua 看到負數（LightingJNI.java:1456-1469）
--   * 滑鼠指鑰匙照 Key.java:46-109；招牌的顏色照 BuildLogic.java:133-150，三個值是不能做算術的 Java Float
--   * 讀檔時先送地圖物件、後送 OnGameStart（IngameState.java:744-765）
--   * Java 方法出錯時 Lua 只看到 nil（MethodCaller.java:35-43）
--   * Kahlua 的 % 往零取整，負數取餘數是負的（KahluaThread.java MOD）：載入前把三個「% 256」換成 kmod
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。
local MOD_FILE = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_PaintDoorFence.lua"
local VANILLA = (os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid") .. "/media/lua/"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("a"):gsub("\r\n", "\n")
    f:close()
    return s
end
local SOURCE = readFile(MOD_FILE)
local PAINT_MENU = readFile(VANILLA .. "shared/BuildingObjects/ISPaintMenu.lua")
local PAINT_CURSOR = readFile(VANILLA .. "server/BuildingObjects/ISPaintCursor.lua")
local SIGN_ACTION = readFile(VANILLA .. "shared/BuildingObjects/TimedActions/ISPaintSignAction.lua")
local realPrint = print

local DOOR, OPEN_DOOR, FENCE_N, FENCE_W, FENCE_NW, CRATE = "carpentry_01_53", "carpentry_01_59", "carpentry_02_49", "carpentry_02_48", "carpentry_02_50", "carpentry_01_16"
local BLUE, RED = { .35, .35, .8 }, { .63, .1, .1 }
local CORNERS = { [FENCE_N] = { 0, 1, 4, 5 }, [FENCE_W] = { 0, 3, 4, 7 }, [FENCE_NW] = { 0, 1, 3, 4, 5, 7 } }

local function color(r, g, b, a)
    local c = { r, g, b, a or 1 }
    return { v = c, getR = function() return c[1] end, getG = function() return c[2] end, getB = function() return c[3] end, getA = function() return c[4] end }
end
-- 直接拿來算就錯，和 Java Float 一樣要先轉字串
local function float(v) return setmetatable({}, { __tostring = function() return tostring(v) end }) end
local function newEvent()
    local ev = { fns = {} }
    function ev.Add(fn) ev.fns[#ev.fns + 1] = fn end
    return ev
end

-- 每個角、每位玩家、每格都不同的光（0-255）
local function corner(x, i, n) return 40 + i * 9 + n * 5 + x % 3, 60 + i * 11 + n * 7, 90 + i * 13 + n * 3 end
local function light(x, n) return .5 + n * .1 + (x % 3) * .01, .6 - n * .1, .7 - n * .05 end

local function newGame(src, opt)
    opt = opt or {}
    local g = { prints = {}, clock = 1000000, escaped = 0, players = {}, doors = { [0] = {}, {}, {}, {} }, calls = {}, screens = 0, version = "42.23.0", exists = false }
    local env = setmetatable({}, { __index = _G })
    g.env, env._G = env, env
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        g.prints[#g.prints + 1] = table.concat(parts, " ")
    end
    env.Events = { OnObjectAdded = newEvent(), OnTick = newEvent(), OnGameStart = newEvent() }
    g.loaders = {}
    env.MapObjects = { OnLoadWithSprite = function(names, fn, priority) g.loaders[#g.loaders + 1] = { names = names, fn = fn, priority = priority } end }
    env.getCore = function() return { getVersionNumber = function() return g.version end, getZoom = function(_, n) return g.players[n].zoom end } end
    env.getModStorage = function() return { exists = function(_, name) g.asked = name return g.exists end } end
    env.getTimestampMs = function() return g.clock end
    env.getSpecificPlayer = function(n) g.screens = g.screens + 1 return g.players[n] end
    -- 每位玩家各看各的：自己站的點在自己那塊畫面的正中央
    env.getPlayerScreenLeft = function(n) return n * 960 end
    env.getPlayerScreenTop = function(n) return n * 100 end
    env.getPlayerScreenWidth = function() return 960 end
    env.getPlayerScreenHeight = function() return 1080 end
    env.isoToScreenX = function(n, x, y) local p = g.players[n] return ((x - y) - (p.x - p.y)) * 64 / p.zoom + 480 + n * 960 end
    env.isoToScreenY = function(n, x, y, z) local p = g.players[n] return (((x + y) - (p.x + p.y)) * 32 - (z - p.z) * 192) / p.zoom + 540 + n * 100 end
    function g.player(n, x, y, z)
        local p = { x = x or 100, y = y or 100, z = z or 0, zoom = 1 }
        p.getX, p.getY, p.getZ = function() return p.x end, function() return p.y end, function() return p.z end
        p.getCurrentSquare = function() return p.square end
        g.players[n] = p
        return p
    end
    g.player(0)

    -- 引擎類別
    env.__classmetatables = {}
    local function class(name, methods)
        local token = { name = name }
        env.__classmetatables[token] = { __index = methods }
        env[name] = { class = token }
        return methods
    end
    g.classes = {}
    for _, name in ipairs({ "IsoObject", "IsoThumpable", "IsoDoor", "IsoWindow" }) do
        g.classes[name] = class(name, {
            getSquare = function(o) return o.square end,
            getSprite = function(o) return o.sprite end,
            getObjectIndex = function(o) o.asked = o.asked + 1 return o.gone and -1 or 1 end,
            getCustomColor = function(o) return o.paint end,
            setCustomColor = function(o, r, ...)
                g.calls[#g.calls + 1] = select("#", ...) + 1
                o.paint = type(r) == "number" and color(r, ...) or r
            end,
            isHighlighted = function(o, n) return o.on[n] == true end,
            setHighlighted = function(o, n, on, once) o.on[n] = on o.once[n] = once ~= false end,
            getHighlightColor = function(o, n) o.hc[n] = o.hc[n] or color(.9, 1, 0, 1) return o.hc[n] end,
            setHighlightColor = function(o, n, r, gg, b, a)
                if g.failColor == o then error("boom") end
                local c = o:getHighlightColor(n).v
                c[1], c[2], c[3], c[4] = r, gg, b, a
            end,
        })
    end
    g.classes.IsoDoor.HasCurtains = function(o) return o.curtain and o or nil end
    g.classes.IsoThumpable.HasCurtains = function() error("looks through both squares") end
    g.classes.IsoGridSquare = class("IsoGridSquare", {
        getX = function(s) s.reads = (s.reads or 0) + 1 return s.x end, getY = function(s) return s.y end, getZ = function(s) return s.z end,
        getChunk = function(s) return not s.away and s or nil end,
        getRoom = function(s) return s.room end,
        isCouldSee = function(s, n) return s.seen == n end,
        getLightInfo = function(s, n) if not s.dark then return color(light(s.x, n)) end end,
        getVertLight = function(s, i, n) if s.dark then return -16777216 end local r, gg, b = corner(s.x, i, n) return r + gg * 256 + b * 65536 + 255 * 16777216 - 4294967296 end,
    })
    env.instanceof = function(o, name) return o.kind == name end
    function g.square(x, y, z) return setmetatable({ x = x or 100, y = y or 100, z = z or 0 }, { __index = g.classes.IsoGridSquare }) end
    function g.object(tile, paint, square, kind)
        local o = { kind = kind or "IsoThumpable", sprite = { getName = function() return tile end, tile = tile }, square = square or g.square(), on = {}, once = {}, hc = {}, asked = 0 }
        if paint then o.paint = color(table.unpack(paint)) end
        return setmetatable(o, { __index = g.classes[o.kind] })
    end
    function g.tile(o, tile) o.sprite = { getName = function() return tile end, tile = tile } end

    -- 滑鼠指鑰匙（Key.java:46-109）：先收掉上次的，再改附近每扇門的顏色、只點亮對得上的
    env.Key = { setHighlightDoors = function(n, item, ...)
        g.hoverArgs = select("#", ...)
        for _, d in ipairs(g.doors[n]) do d:setHighlighted(n, false) end
        g.doors[n] = {}
        if item and item.kind == "Key" and not item.padlock and not item.digital then
            for _, d in ipairs(g.nearDoors or {}) do
                d:setHighlightColor(n, 0, 1, 0, 1)
                if d.id == item.id then d:setHighlighted(n, true) end
                table.insert(g.doors[n], d)
            end
        end
        return "hovered", nil, 3
    end }
    function g.key(id, lock)
        return { kind = "Key", id = id, padlock = lock == "padlock", digital = lock == "digital",
            isPadlock = function(k) return k.padlock end, isDigitalPadlock = function(k) return k.digital end }
    end

    -- 招牌
    env.require = function() end
    env.showDebugInfoInChat = function() end
    env.isMultiplayer = function() return false end
    env.ISBuildMenu = { cheat = true }
    env.ISBuildingObject = { derive = function() return { init = function() end } end }
    env.ISBaseTimedAction = { derive = function() local c = {} c.__index = c return c end, new = function(self, character) return setmetatable({ character = character }, self) end }
    function g.run(code, name) return assert(load(code, "=" .. name, "t", env))() end
    g.run(PAINT_MENU, "ISPaintMenu.lua")
    g.run(SIGN_ACTION, "ISPaintSignAction.lua")
    if opt.before then opt.before(g) end
    if not opt.noCursor then g.run(PAINT_CURSOR, "ISPaintCursor.lua") end -- 進遊戲時才載 server/，比本檔晚；這裡先載不影響本檔載入時不碰它
    -- BuildLogic.getPaintColor：名稱第一筆符合、第 1、2 格是數字就用；藍色重讀第 2 格
    function g.sign(paint, change)
        local args = { actionType = "paintSign", sign = 1, paintType = paint }
        for _, item in ipairs(env.ISPaintMenu.PaintMenuItems) do
            local c = item.color
            if item.paint == paint and type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" then
                args.r, args.g, args.b = float(c[1]), float(c[2]), float(c[2])
                break
            end
        end
        if change then change(args) end
        local character = { getPlayerNum = function() return 0 end, isTimedActionInstant = function() return false end }
        local cursor = env.ISPaintCursor:new(character, args.actionType, args)
        assert(cursor.args == args and cursor.character == character and getmetatable(cursor) == env.ISPaintCursor)
        -- 之後照原版畫上去（ISPaintCursor.lua:38 → ISPaintSignAction.lua:35）
        local shown
        local wall = { getProperties = function() return { has = function() return false end } end,
            setOverlaySprite = function(_, _, r, gg, b) shown = { tonumber(tostring(r)), tonumber(tostring(gg)), tonumber(tostring(b)) } end }
        env.ISPaintSignAction:new(character, wall, nil, args.sign, args.r, args.g, args.b):complete()
        return shown, args
    end

    -- 事件裡丟出來的錯由遊戲接住、記進錯誤清單
    local function event(fn, ...) if not pcall(fn, ...) then g.escaped = g.escaped + 1 end end
    function g.load(o) for _, l in ipairs(g.loaders) do event(l.fn, o) end return o end
    function g.fire(name, ...) for _, fn in ipairs(env.Events[name].fns) do event(fn, ...) end end
    function g.tick(count) for _ = 1, count or 4 do g.clock = g.clock + 16 g.fire("OnTick") end end
    function g.printed(needle)
        local n = 0
        for _, line in ipairs(g.prints) do if line:find(needle, 1, true) then n = n + 1 end end
        return n
    end
    if opt.after then opt.after(g) end
    env.kmod = function(a, b) local q = a / b return a - (q < 0 and math.ceil(q) or math.floor(q)) * b end
    local plain, floored
    src, plain = src:gsub("c %% 256", "kmod(c, 256)")
    src, floored = src:gsub("(math%.floor%b()) %% 256", "kmod(%1, 256)")
    assert(plain == 1 and floored == 2)
    g.run(src, "fix")
    if not opt.waiting then g.fire("OnGameStart") end
    return g
end

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label, (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or ""))
        end
    end
    local function hc(o, n) return o:getHighlightColor(n or 0).v end
    local function is(o, n, r, gg, b, a)
        local c = hc(o, n)
        return o.on[n] == true and math.abs(c[1] - r) < 1e-6 and math.abs(c[2] - gg) < 1e-6 and math.abs(c[3] - b) < 1e-6 and math.abs(c[4] - a) < 1e-6
    end
    -- 門：光 × 漆色、整個取代
    local function doorIs(o, paint, n)
        n = n or 0
        local r, gg, b = light(o.square.x, n)
        return is(o, n, r * paint[1], gg * paint[2], b * paint[3], 1)
    end
    -- 柵欄：四角平均的光，混色之後要等於「光 × 漆色」（Color.tintABGR）
    local function fenceIs(o, paint, n)
        n = n or 0
        local sum, k = { 0, 0, 0 }, CORNERS[o.sprite.tile]
        for _, i in ipairs(k) do
            local c = { corner(o.square.x, i, n) }
            for j = 1, 3 do sum[j] = sum[j] + c[j] / 255 / #k end
        end
        local c = hc(o, n)
        if not o.on[n] or math.abs(c[4] - (1 - math.min(table.unpack(paint)))) > 1e-6 then return false end
        for j = 1, 3 do
            if math.abs(sum[j] * (1 - c[4]) + c[j] * c[4] - sum[j] * paint[j]) > 1e-6 then return false end
        end
        return true
    end
    local function default(o, n)
        local c = hc(o, n)
        return not o.on[n or 0] and c[1] == .9 and c[2] == 1 and c[3] == 0 and c[4] == 1
    end
    local function show(o, n) local c = hc(o, n) return tostring(o.on[n or 0]) .. " " .. table.concat(c, ",") end

    -- ── 進場 ──
    local g = newGame(src, { waiting = true })
    local door, fence, plain, crate = g.object(DOOR, BLUE), g.object(FENCE_N, BLUE), g.object(DOOR), g.object(CRATE, BLUE)
    for _, o in ipairs({ door, fence, plain, crate }) do g.load(o) end
    g.tick(8)
    check("讀檔時地圖先到、還沒進遊戲：先收件，不點亮", default(door) and default(fence) and g.screens == 0)
    g.fire("OnGameStart")
    g.tick()
    check("進遊戲後漆過的門：光 × 漆色", doorIs(door, BLUE), show(door))
    check("漆過的矮柵欄：混色後等於光 × 漆色", fenceIs(fence, BLUE), show(fence))
    check("沒漆的門、漆過但畫得出顏色的木箱不碰", default(plain) and default(crate))
    check("高亮一直開著，不是只閃一次", door.once[0] == false and fence.once[0] == false)
    check("登記 23 種圖塊、優先序 7430，只登記一次", #g.loaders == 1 and #g.loaders[1].names == 23 and g.loaders[1].priority == 7430)
    check("第一次生效印一行，之後不再印", g.printed("showing the paint on") == 1 and #g.prints == 1, #g.prints)
    local set = g.classes.IsoDoor.setCustomColor
    g.fire("OnGameStart")
    g.run(src, "fix")
    g.fire("OnGameStart")
    check("重複進遊戲、同一個環境重跑檔案：不重複登記、不重複包", #g.loaders == 1 and #g.env.Events.OnTick.fns == 1 and g.classes.IsoDoor.setCustomColor == set)

    -- 全部 23 種圖塊：門 8、柵欄三個方向
    g = newGame(src)
    local all = { door = 0, fence = 0 }
    for _, name in ipairs(g.loaders[1].names) do
        local o = g.load(g.object(name, BLUE))
        g.tick()
        local kind = name:find("carpentry_01_5", 1, true) and "door" or "fence"
        if kind == "door" and doorIs(o, BLUE) or kind == "fence" and o.on[0] and math.abs(hc(o)[4] - .65) < 1e-6 then all[kind] = all[kind] + 1 end
    end
    check("8 張門、15 張矮柵欄都接手", all.door == 8 and all.fence == 15, all.door .. "/" .. all.fence)
    local w, nw = g.load(g.object(FENCE_W, RED)), g.load(g.object(FENCE_NW, RED))
    g.tick()
    check("西側、轉角的柵欄各用自己那一邊的光", fenceIs(w, RED) and fenceIs(nw, RED), show(w))
    local added = g.object(DOOR, RED)
    g.fire("OnObjectAdded", added)
    g.tick()
    check("進場後別人蓋好的（OnObjectAdded）也接手", doorIs(added, RED))
    local white = g.load(g.object(FENCE_N, { 1, 1, 1 }))
    g.tick()
    check("純白的柵欄不用點（不除以零）", default(white))

    -- ── 兩位玩家各看各的 ──
    g = newGame(src)
    g.player(1, 130, 100)
    local mid, right = g.load(g.object(DOOR, BLUE, g.square(100))), g.load(g.object(FENCE_N, BLUE, g.square(131)))
    g.tick()
    check("分割畫面：各自畫面上的才點", doorIs(mid, BLUE, 0) and default(mid, 1) and fenceIs(right, BLUE, 1) and default(right, 0))
    g.players[1].x = 102
    g.tick()
    check("兩人都看得到同一件：各用各的光", doorIs(mid, BLUE, 0) and doorIs(mid, BLUE, 1), show(mid, 1))
    g.players[1] = nil
    g.tick()
    check("玩家離開：收掉他的，另一位不變", default(mid, 1) and doorIs(mid, BLUE, 0))

    -- ── 看不到的不點 ──
    g = newGame(src)
    local near
    local up, far, low = g.load(g.object(DOOR, BLUE, g.square(100, 100, 1))), g.load(g.object(DOOR, BLUE, g.square(120))), g.load(g.object(DOOR, BLUE, g.square(130, 130)))
    g.tick()
    check("比玩家高的樓層、畫面左右外、畫面上下外的不點", default(up) and default(far) and default(low))
    g.players[0].z = 1
    g.players[0].zoom = 2.5
    g.tick()
    check("走上樓、拉遠：都看得到了", doorIs(up, BLUE) and doorIs(far, BLUE) and doorIs(low, BLUE))
    g.players[0].z = 0
    g.players[0].zoom = 1
    g.tick()
    check("走下樓、拉近：收掉並換回預設色", default(up) and default(far))
    far.gone = true
    far.asked = 0
    g.tick(8)
    check("畫面外被拆掉：放手，不再追", far.asked == 1, far.asked)
    -- 放大到 25%：一格 256 像素、門 768 像素高。(105,105) 的底在畫面下緣外 740，上半截還露得出來；(107,107) 完全看不到
    g = newGame(src)
    g.players[0].zoom = .25
    near, far = g.load(g.object(DOOR, BLUE, g.square(105, 105))), g.load(g.object(DOOR, BLUE, g.square(107, 107)))
    g.tick()
    check("放大到 25%：露出上半截的門還點著，完全在外面的不點", doorIs(near, BLUE) and default(far), show(near))
    g = newGame(src)
    fence = g.load(g.object(FENCE_N, BLUE))
    fence.square.dark = true
    g.tick()
    check("那一格的光還沒算好：柵欄先不點，不會閃黑", default(fence), show(fence))
    fence.square.dark = nil
    g.tick()
    check("光算好了：柵欄點上", fenceIs(fence, BLUE))
    g = newGame(src)
    fence, door = g.load(g.object(FENCE_N, BLUE)), g.load(g.object(DOOR, BLUE))
    door.square = fence.square
    g.load(door)
    g.tick()
    fence.square.room, fence.square.seen = {}, 1
    g.tick()
    check("看不到的房間裡：柵欄收掉、門照舊", default(fence) and doorIs(door, BLUE))
    fence.square.seen = 0
    g.tick()
    check("看得到那個房間了：柵欄接回", fenceIs(fence, BLUE))
    fence.square.seen = 1
    g.players[0].square = g.square(103)
    g.players[0].square.room = fence.square.room
    g.tick()
    check("自己就在那個房間、柵欄被轉角擋住：照點", fenceIs(fence, BLUE))

    -- ── 讓路與接回 ──
    g = newGame(src)
    door = g.load(g.object(DOOR, BLUE))
    g.tick()
    door:setHighlightColor(0, 1, 1, 1, .5)
    g.tick()
    check("別人換顏色（先設色或先點亮都一樣）：讓路", is(door, 0, 1, 1, 1, .5))
    door:setHighlighted(0, false)
    g.tick()
    check("對方放掉：接回", doorIs(door, BLUE))
    local mine = { table.unpack(hc(door)) }
    door:setHighlightColor(0, 1, 0, 0, 1)
    g.tick()
    door:setHighlightColor(0, table.unpack(mine))
    door.square.x = 101
    g.tick()
    check("讓路後對方換成和我們上次一樣的顏色：還是他的", is(door, 0, table.unpack(mine)))
    door:setHighlighted(0, false)
    g.tick()
    door:setHighlightColor(0, hc(door)[1] + .001, hc(door)[2], hc(door)[3], 1)
    mine = { table.unpack(hc(door)) }
    g.tick()
    check("只差 0.001 的顏色也是別人的", is(door, 0, table.unpack(mine)))
    door:setHighlighted(0, false)
    g.tick()
    door:setHighlighted(0, false)
    door.paint = nil
    g.tick()
    check("對方只關掉、接著漆色沒了：漆色換回預設", default(door), show(door))
    local other = g.load(g.object(DOOR, BLUE))
    other:setHighlightColor(0, .2, .2, .2, 1)
    other:setHighlighted(0, true)
    g.tick()
    check("一開始就被別人點著：不搶", is(other, 0, .2, .2, .2, 1))
    other.paint = nil
    g.tick()
    check("別人點著的時候漆色沒了：不關別人的", is(other, 0, .2, .2, .2, 1))

    -- ── 上色、換圖塊、搬走、重用 ──
    g = newGame(src)
    local made = { g.object(DOOR, nil, nil, "IsoThumpable"), g.object(DOOR, nil, nil, "IsoDoor"), g.object(FENCE_N, nil, nil, "IsoObject") }
    for _, o in ipairs(made) do o:setCustomColor(color(table.unpack(RED))) end
    g.tick()
    check("Lua 上色之後立刻接手：玩家蓋的、地圖門、一般圖塊", doorIs(made[1], RED) and doorIs(made[2], RED) and fenceIs(made[3], RED))
    made[1]:setCustomColor(.35, .35, .8, 1)
    check("上色照原樣傳參數（一個、四個）", g.calls[1] == 1 and g.calls[4] == 4, table.concat(g.calls, ","))
    g.tick()
    check("改漆別的顏色", doorIs(made[1], BLUE))
    made[1].paint.v[3] = .5
    made[1]:setCustomColor(made[1].paint)
    g.tick()
    check("Java 重用同一個顏色物件也看得到", doorIs(made[1], { .35, .35, .5 }))
    made[1]:setCustomColor(nil)
    g.tick()
    made[1].asked = 0
    g.tick(8)
    check("退漆：收掉、換回預設、不再追", default(made[1]) and made[1].asked == 0 and g.calls[#g.calls] == 1)
    g.tile(made[2], OPEN_DOOR)
    g.tick()
    check("開門換圖塊：照樣", doorIs(made[2], RED))
    g.tile(made[2], FENCE_W)
    g.tick()
    check("換成柵欄的圖塊：光與混色跟著換", fenceIs(made[2], RED))
    g.tile(made[2], CRATE)
    g.tick()
    check("換成畫得出顏色的圖塊：收掉", default(made[2]))
    made[3].gone = true
    g.tick()
    check("拆掉：收掉", default(made[3]))

    g = newGame(src)
    local moved = g.load(g.object(DOOR, BLUE))
    g.tick()
    moved.square = g.square(101)
    g.tick(8)
    check("物件換到別的格子：用新格子的光", doorIs(moved, BLUE), show(moved))
    moved.square.reads = 0
    g.tick(8)
    check("位置只讀一次", moved.square.reads == 0)
    moved.square.x = 160
    g.load(moved)
    g.tick()
    check("物件與格子都被重用（地圖再通知一次）：重讀位置", default(moved), show(moved))
    moved.square.x = 100
    g.load(moved)
    g.tick()
    moved.square.away = true
    mine = { table.unpack(hc(moved)) }
    moved.asked = 0
    g.tick(8)
    check("地塊卸載：不再碰", is(moved, 0, table.unpack(mine)) and moved.asked == 0)

    -- ── 門簾 ──
    g = newGame(src)
    local veiled, thump = g.load(g.object(DOOR, BLUE, nil, "IsoDoor")), g.load(g.object(DOOR, BLUE, nil, "IsoThumpable"))
    g.tick()
    veiled.curtain = true
    g.tick()
    check("掛上門簾：不點，免得門簾整片變色", default(veiled))
    veiled.curtain = nil
    g.tick()
    check("拆掉門簾：漆色回來；玩家蓋的門不查門簾", doorIs(veiled, BLUE) and doorIs(thump, BLUE) and #g.prints == 1, g.prints[2])

    -- ── 指著鑰匙 ──
    g = newGame(src)
    local match, rest, raw, rail = g.load(g.object(DOOR, RED)), g.load(g.object(DOOR, BLUE)), g.object(DOOR), g.load(g.object(FENCE_N, BLUE))
    match.id, raw.id = 7, 8
    g.nearDoors = { match, rest, raw }
    g.tick()
    local good = true
    for _ = 1, 3 do
        g.env.Key.setHighlightDoors(0, g.key(7))
        good = good and is(match, 0, 0, 1, 0, 1) and doorIs(rest, BLUE) and not raw.on[0]
        g.tick()
        good = good and is(match, 0, 0, 1, 0, 1) and doorIs(rest, BLUE)
    end
    check("指著鑰匙：只有對得上的門亮提示色，其他漆門維持漆色", good, show(rest))
    g.env.Key.setHighlightDoors(0, nil)
    check("移開：當下就回漆色", doorIs(match, RED) and doorIs(rest, BLUE))
    rest.asked = 0
    g.env.Key.setHighlightDoors(0, nil)
    g.env.Key.setHighlightDoors(0, { kind = "Axe" })
    check("沒指著鑰匙時直接轉原版", rest.asked == 0)
    for _, lock in ipairs({ "padlock", "digital" }) do
        g.env.Key.setHighlightDoors(0, g.key(7))
        g.env.Key.setHighlightDoors(0, g.key(7, lock))
        good = doorIs(match, RED) and doorIs(rest, BLUE)
        rest.asked = 0
        g.env.Key.setHighlightDoors(0, g.key(7, lock))
        check("換成鎖的鑰匙（" .. lock .. "）：先收尾，之後直接轉原版", good and rest.asked == 0)
    end
    g.tick()
    rail.asked = 0
    g.env.Key.setHighlightDoors(0, g.key(7))
    check("指著鑰匙時不碰柵欄", rail.asked == 0 and fenceIs(rail, BLUE))
    local a, b, c = g.env.Key.setHighlightDoors(0, g.key(7), "extra")
    check("鑰匙：多的參數、回傳值（中間有 nil）原樣傳", a == "hovered" and b == nil and c == 3 and g.hoverArgs == 1)

    -- ── 更新頻率 ──
    g = newGame(src)
    door = g.load(g.object(DOOR, BLUE))
    g.tick()
    door.asked = 0
    for _ = 1, 8 do g.clock = g.clock + 4 g.fire("OnTick") end
    check("每秒兩百多格時不必每格都算", door.asked <= 1, door.asked)
    door:setHighlighted(0, false)
    g.clock = g.clock - 1000000
    g.tick()
    check("系統時間往回調：照常更新", doorIs(door, BLUE))
    good = true
    for k = 1, 40 do
        g.load(g.object(FENCE_N, BLUE))
        if k % 4 == 1 then door.asked = 0 end
        g.tick(1)
        if k % 4 == 0 and door.asked == 0 then good = false end
    end
    check("一直有新的進來：舊的仍在 4 輪內更新到", good)
    g = newGame(src)
    g.tick(8)
    check("附近一件都沒漆：連玩家位置都不讀", g.screens == 0)
    door = g.load(g.object(DOOR, BLUE))
    door.square.dark = true
    g.tick()
    check("那一格還沒有光線資料：等下一輪，不算出錯", default(door) and #g.prints == 0)

    g = newGame(src)
    local eight, busy = {}, 0
    for i = 1, 8 do eight[i] = g.load(g.object(DOOR, BLUE)) end
    g.tick(1)
    for _, o in ipairs(eight) do if o.asked > 0 then busy = busy + 1 end end
    check("平均分四組輪流：8 件每次只算 2 件", busy == 2, busy)

    -- ── 招牌 ──
    g = newGame(src)
    local fixed, same = 0, 0
    for _, item in ipairs(g.env.ISPaintMenu.PaintMenuItems) do
        local shown, args = g.sign(item.paint)
        local want = item.color
        if math.abs(shown[1] - want[1]) + math.abs(shown[2] - want[2]) + math.abs(shown[3] - want[3]) < 1e-6 then
            if want[2] == want[3] then same = same + (type(args.b) == "table" and 1 or 0) else fixed = fixed + 1 end
        end
    end
    check("招牌 15 色：9 色換回正確的藍色，6 色原樣", fixed == 9 and same == 6, fixed .. "/" .. same)
    check("招牌只在第一次印一行", g.printed("sign its blue value back") == 1 and #g.prints == 1)
    local function blueOf(paint, change) local _, args = g.sign(paint, change) return tonumber(tostring(args.b)) end
    check("官方修好（藍色已經對）：不碰", blueOf("PaintBlue", function(x) x.b = float(.8) end) == .8)
    check("別的功能給的顏色（藍和綠不同、或紅綠對不上）：不碰", blueOf("PaintBlue", function(x) x.b = float(.5) end) == .5
        and blueOf("PaintBlue", function(x) x.r = float(.9) end) == .35 and blueOf("PaintBlue", function(x) x.g, x.b = float(.4), float(.4) end) == .4)
    check("漆的不是招牌、沒有顏色、油漆表沒有這種漆：不碰", blueOf("PaintBlue", function(x) x.actionType = "paintThump" end) == .35
        and blueOf("PaintBlue", function(x) x.r, x.g, x.b = nil, nil, nil end) == nil and blueOf("NoSuchPaint", function(x) x.r, x.g, x.b = 1, 1, 1 end) == 1)
    local items = g.env.ISPaintMenu.PaintMenuItems
    items[#items + 1] = { paint = "ModShort", color = { .3, .4 } }
    items[#items + 1] = { paint = "ModBad", color = { .3, .4, 80 } }
    items[#items + 1] = { paint = "PaintBlue", color = { .35, .35, .1 } }
    check("油漆表少一格、數字不合理、同名第二筆：不寫壞", blueOf("ModShort") == .4 and blueOf("ModBad") == .4 and blueOf("PaintBlue") == .8)
    table.insert(items, 1, { paint = "PaintBlue", color = 5 })
    local okSign, broken = pcall(blueOf, "PaintBlue", function(x) x.r, x.g, x.b = float(.35), float(.35), float(.35) end)
    pcall(blueOf, "PaintBlue", function(x) x.r, x.g, x.b = float(.35), float(.35), float(.35) end)
    check("看顏色那段出錯：游標照開、顏色照原版、記一行", okSign and broken == .35 and g.printed("could not check the colour") == 1, broken)
    door = g.load(g.object(DOOR, BLUE))
    g.tick()
    check("招牌那段出錯不影響門", doorIs(door, BLUE))
    g = newGame(src, { before = function(x) x.env.ISPaintCursor = { new = function(...) x.newArgs = select("#", ...) return "cursor", nil, 9 end } end, noCursor = true })
    a, b, c = g.env.ISPaintCursor:new({}, "plaster", nil, "extra")
    check("游標：多的參數、回傳值原樣傳", a == "cursor" and b == nil and c == 9 and g.newArgs == 5)
    g.env.ISPaintCursor:new({}, "plaster")
    check("游標：少傳的照樣少傳", g.newArgs == 3 and #g.prints == 0)

    -- ── 別的 MOD 先包過 ──
    g = newGame(src, { after = function(x)
        local inner = x.classes.IsoThumpable.setCustomColor
        x.classes.IsoThumpable.setCustomColor = function(...) inner(...) return true, nil, "done" end
    end })
    door = g.object(DOOR)
    a, b, c = door:setCustomColor(color(table.unpack(BLUE)))
    check("上色：回傳值（中間有 nil）原樣傳", a == true and b == nil and c == "done")
    g = newGame(src, { after = function(x) x.classes.IsoThumpable.setCustomColor = function() error("their bug") end end })
    door = g.object(DOOR)
    local okSet, err = pcall(door.setCustomColor, door, 1)
    check("上色的原函式出錯：照樣往外丟，我們不停用", not okSet and tostring(err):find("their bug", 1, true) ~= nil and #g.prints == 0)

    -- ── 出錯自動停用 ──
    g = newGame(src)
    door, fence, other = g.load(g.object(DOOR, BLUE)), g.load(g.object(FENCE_N, BLUE)), g.load(g.object(DOOR, RED))
    g.nearDoors = { door, other }
    g.tick()
    local bad = g.load(g.object(DOOR, BLUE))
    door:setHighlighted(0, false) -- 剛好被別人關掉，顏色還是漆色
    other:setHighlightColor(0, 0, 0, 1, 1)
    g.classes.IsoGridSquare.getLightInfo = function() error("boom") end
    g.tick()
    check("更新出錯：全部收掉、換回預設色；別人點著的不關", default(door) and default(fence) and default(bad) and is(other, 0, 0, 0, 1, 1), show(door))
    check("更新出錯：不往外丟、印一行，帶階段與條目", g.escaped == 0 and g.printed("turned itself off after an error (update)") == 1 and g.prints[#g.prints]:find("See docs/fixes.md MDFX_PaintDoorFence", 1, true) ~= nil)
    g.classes.IsoGridSquare.getLightInfo = function(s, n) return color(light(s.x, n)) end
    door.asked = 0
    g.load(g.object(DOOR, BLUE))
    door:setCustomColor(.63, .1, .1, 1)
    g.tick(8)
    g.fire("OnGameStart")
    a, b, c = g.env.Key.setHighlightDoors(0, g.key(7))
    g.tick()
    check("停用後不出錯", g.escaped == 0, g.escaped)
    check("門柵停用後，招牌照樣換回藍色", g.sign("PaintBlue")[3] == .8)
    check("停用後不再做事，也不會因為再進一次遊戲就復活；上色、鑰匙照原版", door.asked == 0 and default(fence) and door.paint.v[1] == .63 and c == 3 and g.printed("turned itself off") == 1)

    g = newGame(src)
    door, fence = g.load(g.object(DOOR, BLUE)), g.load(g.object(FENCE_N, BLUE))
    g.tick()
    door.square.getLightInfo = function() return color(1, 1, 1) end
    g.failColor = door
    g.tick()
    check("設顏色時出錯：柵欄收掉，出錯那件也關掉", default(fence) and not door.on[0], show(door))

    g = newGame(src)
    door = g.load(g.object(DOOR, BLUE))
    g.nearDoors = { door }
    g.tick()
    g.env.getSpecificPlayer = function() error("boom") end
    local okKey
    okKey, a, b, c = pcall(g.env.Key.setHighlightDoors, 0, g.key(7))
    check("鑰匙那段出錯：原版照跑、回傳照給、整支停用", okKey and a == "hovered" and c == 3 and g.printed("turned itself off after an error (key)") == 1 and not door.on[0])

    g = newGame(src, { waiting = true })
    door = g.object(DOOR, BLUE)
    door.getCustomColor = function() error("boom") end
    g.load(door)
    g.load(g.object(DOOR, BLUE))
    set = g.classes.IsoDoor.setCustomColor
    g.fire("OnGameStart")
    g.tick()
    check("進遊戲前收件就出錯：停用、不再安裝", g.printed("turned itself off after an error (new object)") == 1 and g.classes.IsoDoor.setCustomColor == set and #g.prints == 1)

    -- ── 不安裝 ──
    local function untouched(label, needle, opts)
        local x = newGame(src, opts)
        local thing = x.object(DOOR, BLUE)
        x.load(thing)
        x.fire("OnGameStart")
        x.tick()
        check(label, default(thing) and x.printed(needle) == 1 and #x.prints == 1 and x.escaped == 0, x.prints[1] or "沒印")
        return x
    end
    for _, version in ipairs({ "42.23.1", "42.23.0-rc", "42.24.0" }) do
        g = untouched("遊戲版本 " .. version .. "：不裝", "only checked against game version 42.23.0, this is " .. version, { after = function(x) x.version = version end })
        check("遊戲版本 " .. version .. "：什麼都沒登記，招牌照原版", #g.loaders == 0 and #g.env.Events.OnTick.fns == 0 and g.sign("PaintBlue")[3] == .35)
    end
    g = untouched("放了停用檔：不裝", "is turned off by MDFX_PaintDoorFence_off.txt", { after = function(x) x.exists = true end })
    check("看的是自己的停用檔", g.asked == "MDFX_PaintDoorFence_off.txt" and #g.loaders == 0)
    untouched("查停用檔時引擎出錯（只看到 nil）：不裝", "could not check for MDFX_PaintDoorFence_off.txt", { after = function(x) x.exists = nil end })
    untouched("查停用檔時丟出 false：不裝", "NOT installed: false", { after = function(x) x.env.getModStorage = function() error(false) end end })
    for _, case in ipairs({
        { "IsoObject.setCustomColor", function(x) x.classes.IsoObject.setCustomColor = nil end },
        { "IsoThumpable.setHighlightColor", function(x) x.classes.IsoThumpable.setHighlightColor = nil end },
        { "IsoDoor.HasCurtains", function(x) x.classes.IsoDoor.HasCurtains = nil end },
        { "IsoGridSquare.getVertLight", function(x) x.classes.IsoGridSquare.getVertLight = nil end },
        { "shape changed", function(x) x.env.IsoDoor = nil end },
        { "Key.setHighlightDoors", function(x) x.env.Key = {} end },
        { "ISPaintCursor.new", function(x) x.env.ISPaintCursor = {} end },
        { "ISPaintMenu.PaintMenuItems", function(x) x.env.ISPaintMenu = {} end },
        { "isoToScreenX", function(x) x.env.isoToScreenX = nil end },
    }) do
        local before = {}
        g = untouched("少了 " .. case[1] .. "：不裝", case[1], { waiting = true, after = function(x)
            case[2](x)
            for name, methods in pairs(x.classes) do before[name] = methods.setCustomColor end
            before.hover, before.new = x.env.Key.setHighlightDoors, x.env.ISPaintCursor.new
        end })
        good = g.env.Key.setHighlightDoors == before.hover and g.env.ISPaintCursor.new == before.new and g.printed("shape changed") == 1
        for name, methods in pairs(g.classes) do good = good and methods.setCustomColor == before[name] end
        check("少了 " .. case[1] .. "：一支都沒換", good)
    end
    return checks, failures
end

local MUTANTS = {
    { "重跑檔案再登記", "if MDFX_PaintDoorFence then return end\n", "" },
    { "不鎖版本", "if version ~= GAME then", "if false then" },
    { "版本只比前面", "if version ~= GAME then", "if not version:find(GAME, 1, true) then" },
    { "不看停用檔", "if isOff then return", "if false then return" },
    { "查不了停用檔也裝", "if isOff ~= false then return", "if false then return" },
    { "停用檔查詢沒保護", "if not ok or why then stop", "if why then stop" },
    { "重複進遊戲就再裝", "if enabled or stopped then return end\n    local ok, missing", "if stopped then return end\n    local ok, missing" },
    { "停用後再進遊戲就復活", "if enabled or stopped then return end\n    local ok, missing", "if enabled then return end\n    local ok, missing" },
    { "還沒進遊戲就更新", "if stopped or not enabled then return end", "if stopped then return end" },
    { "安裝沒保護", "local ok, missing = pcall(install)", "local ok, missing = true, install()" },
    { "形狀不符照樣啟用", "enabled = ok and not missing", "enabled = ok" },
    { "不查全域函式", 'if type(_G[name]) ~= "function" then return name end', "" },
    { "不查方法", 'if type(found[class][method]) ~= "function" then return class .. "." .. method end', "" },
    { "不查 HasCurtains", '    if type(found.IsoDoor.HasCurtains) ~= "function" then return "IsoDoor.HasCurtains" end\n', "" },
    { "不查 Key", '    if type(Key.setHighlightDoors) ~= "function" then return "Key.setHighlightDoors" end\n', "" },
    { "不查游標", '    if type(ISPaintCursor.new) ~= "function" then return "ISPaintCursor.new" end\n', "" },
    { "不查油漆表", '    if type(ISPaintMenu.PaintMenuItems) ~= "table" then return "ISPaintMenu.PaintMenuItems" end\n', "" },
    { "出錯不停用", "local function stop(message)\n    stopped = true", "local function stop(message)" },
    { "停用時不收高亮", "for n = 0, 3 do pcall(off, e, n) end -- 一件收不掉，其他照收", "" },
    { "停用時一件收不掉就停", "for n = 0, 3 do pcall(off, e, n) end -- 一件收不掉，其他照收", "for n = 0, 3 do off(e, n) end" },
    { "自己的部分沒保護", "local ok, result = pcall(fn, ...)", "local ok, result = true, fn(...)" },
    { "每次都印", "    told[key] = true\n", "" },
    { "顏色只比到 0.002", "math.abs(c:getR() - w[1]) < 1e-6", "math.abs(c:getR() - w[1]) < 0.002" },
    { "收掉前不看是不是自己的", "if same(e.o:getHighlightColor(n), e[n]) then", "if true then" },
    { "關著的不換回預設色", "if same(e.o:getHighlightColor(n), e[n]) then", "if e.o:isHighlighted(n) and same(e.o:getHighlightColor(n), e[n]) then" },
    { "不換回預設色", "        e.o:setHighlightColor(n, 0.9, 1, 0, 1) -- 遊戲的預設高亮色：只開關、不設顏色的功能才不會吃到漆色\n", "" },
    { "收掉不關亮", "if e.o:isHighlighted(n) then e.o:setHighlighted(n, false, false) end", "" },
    { "讓路後還當成自己的", "then e[n] = nil return end -- 別人正在用高亮", "then return end -- 別人正在用高亮" },
    { "不讓路", "if on and not (mine and same(o:getHighlightColor(n), mine)) then", "if false then" },
    { "先記再設色", "    o:setHighlightColor(n, r, g, b, e.a)\n    if not mine then mine = {} e[n] = mine end\n    mine[1], mine[2], mine[3], mine[4] = r, g, b, e.a",
        "    if not mine then mine = {} e[n] = mine end\n    mine[1], mine[2], mine[3], mine[4] = r, g, b, e.a\n    o:setHighlightColor(n, r, g, b, e.a)" },
    { "只閃一次", "o:setHighlighted(n, true, false)", "o:setHighlighted(n, true)" },
    { "再通知時不重讀位置", "if sq then place(e, sq) end", "" },
    { "重讀位置時不重算漆色", "sq:getX(), sq:getY(), sq:getZ(), nil", "sq:getX(), sq:getY(), sq:getZ(), e.paint" },
    { "沒漆的也收", "if not sq or not o:getCustomColor() then return end", "if not sq then return end" },
    { "門簾照點", "e.curtains and o:HasCurtains()", "false" },
    { "玩家蓋的門也查門簾", 'curtains = instanceof(o, "IsoDoor")', "curtains = true" },
    { "樓上照點", "    if e.z > v.z then return false end\n", "" },
    { "不看左右", "sx > -v.pad and sx < v.w and ", "" },
    { "不看上下", " and sy > -v.pad and sy < v.h", "" },
    { "不看縮放", "64 / getCore():getZoom(n)", "64" },
    { "放大時邊距不跟著變", "math.max(200, v.tile * 2)", "200" },
    { "分割畫面不扣左邊", "- getPlayerScreenLeft(n)", "" },
    { "負數不補", "        if c < 0 then c = c + 4294967296 end\n", "" },
    { "紅藍對調", "r + c % 256, g + math.floor(c / 256) % 256, b + math.floor(c / 65536) % 256", "r + math.floor(c / 65536) % 256, g + math.floor(c / 256) % 256, b + c % 256" },
    { "南北西東對調", "local N, W, NW = { 0, 1, 4, 5 }, { 0, 3, 4, 7 }", "local W, N, NW = { 0, 1, 4, 5 }, { 0, 3, 4, 7 }" },
    { "轉角只用一邊", "{ 0, 1, 3, 4, 5, 7 }", "{ 0, 1, 4, 5 }" },
    { "柵欄光用錯玩家", "sq:getVertLight(i, n)", "sq:getVertLight(i, 0)" },
    { "門光用錯玩家", "sq:getLightInfo(n)", "sq:getLightInfo(0)" },
    { "少了開門圖", "for i = 52, 59 do", "for i = 52, 58 do" },
    { "拆掉的不放手", "o:getObjectIndex() >= 0 and o:getCustomColor()", "o:getCustomColor()" },
    { "畫面外拆掉不放手", "if ok == nil then ok = e.o:getObjectIndex() >= 0 end", "if ok == nil then ok = true end" },
    { "換圖塊不重算", "    if s ~= e.sprite then e.sprite, e.kind, e.paint = s, TILES[s:getName()], nil end\n", "    if not e.sprite then e.sprite, e.kind = s, TILES[s:getName()] end\n" },
    { "門柵種類不跟著換", "    e.door = e.kind == true\n    if paint", "    if paint" },
    { "柵欄用整個取代", "a = 1 - m\n", "a, m = 1, 0\n" },
    { "純白照點", "if e.a < 0.01 or ", "if " },
    { "暗房間的柵欄照點", "or room and room ~= view[n].room and not sq:isCouldSee(n) ", "" },
    { "暗房間的門也收", "local room = not e.door and sq:getRoom()", "local room = sq:getRoom()" },
    { "自己這間看不到的也收", "room ~= view[n].room and ", "" },
    { "看得見用錯玩家", "sq:isCouldSee(n)", "sq:isCouldSee(1)" },
    { "沒有光線資料就出錯", "    if not light then return end -- 遊戲還沒算過這一格的光：四角的光這時是全黑\n", "" },
    { "光還沒算好柵欄就點", "    if not light then return end -- ", "    if not light and e.door then return end -- " },
    { "卸載了照碰", "if not loaded or moved or not visit(e, 0, 3) then", "if moved or not visit(e, 0, 3) then" },
    { "換格子不重接", "            if moved then watch(o) end\n", "" },
    { "換格子不收", "        if moved then for n = 0, 3 do off(e, n) end end -- 物件換到別的格子：先收掉自己點的，再重新接手\n", "" },
    { "每格都算", "    if now >= last and now - last < 15 then return end -- 每秒兩百多格時不必每格都算；系統時間往回調也不會停住\n", "" },
    { "時間往回調就停住", "if now >= last and now - last < 15", "if now - last < 15" },
    { "一件都沒漆也讀玩家", "if #groups[turn] > 0 then guarded", "if true then guarded" },
    { "全放同一組", "added % 4 + 1]", "1]" },
    { "上色後不接手", '    guarded("painted", watch, o)\n', "" },
    { "上色不傳回結果", '    guarded("painted", watch, o)\n    return ...\n', '    guarded("painted", watch, o)\n' },
    { "上色固定四個參數", "methods.setCustomColor = function(o, ...) return painted(o, set(o, ...)) end", "methods.setCustomColor = function(o, r, g, b, a) return painted(o, set(o, r, g, b, a)) end" },
    { "只包一類", '{ "IsoObject", "IsoThumpable", "IsoDoor" }', '{ "IsoThumpable" }' },
    { "鑰匙前不收", "    eachDoor(off, n)\n", "" },
    { "鑰匙後不補", "    eachDoor(repaint, n)\n", "" },
    { "掛鎖也當鑰匙", " and not item:isPadlock()", "" },
    { "電子鎖也當鑰匙", " and not item:isDigitalPadlock()", "" },
    { "沒指鑰匙也重畫", "    if not key and not hovering[n] then return end\n", "" },
    { "移開時不收尾", "if not key and not hovering[n] then", "if not key then" },
    { "移開後一直重畫", "    hovering[n] = key\n", "    hovering[n] = true\n" },
    { "柵欄也跟著鑰匙", "do if e.door then fn(e, n) end end", "do fn(e, n) end" },
    { "鑰匙不傳回結果", 'if n then guarded("key", keyAfter, n) end\n    return ...', 'if n then guarded("key", keyAfter, n) end' },
    { "招牌不看動作", 'if action ~= "paintSign" or not args', "if not args" },
    { "招牌不看藍是不是等於綠", "if not b or b ~= g then return end", "if not b then return end" },
    { "招牌不看紅", "near(r, c[1]) and ", "" },
    { "招牌不看綠", "near(g, c[2]) and ", "" },
    { "招牌藍色沒有也寫", "and blue and blue >= 0 and blue <= 1 and not near(b, blue) then", "then" },
    { "招牌藍色超過 1 也寫", " and blue <= 1", "" },
    { "招牌已經對的也換型別", " and not near(b, blue)", "" },
    { "招牌用最後一筆", "            end\n            return\n", "            end\n" },
    { "招牌直接拿 Java Float 算", "tonumber(tostring(args.r))", "args.r" },
    { "招牌出錯就開不了游標", "local ok, err = pcall(signBlue, ...)", "local ok, err = true, signBlue(...)" },
    { "招牌固定三個參數", "        return new(...)\n", "        local s, h, t, q = ...\n        return new(s, h, t, q)\n" },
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
                broken = broken + 1
                print("  BROKEN    " .. m[1] .. " — 套件拋錯：" .. tostring(checks))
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
