--[[
MDFX_PaintDoorFence — 木門、矮柵欄漆了看不出顏色；藍、黃等 9 色油漆畫的招牌顏色不對（玩家端，單人與多人）

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
- 門：漆色有存（IsoObject.customColor），但門用 3D 模型畫，IsoObject.renderModel（IsoObject.java:6144-6228）只拿那一格的光，不看漆色。
- 矮柵欄：照牆的畫法，漆色先乘上去，接著 WallShaper.accept（WallShaper.java:16-21）用四角的光整個蓋掉（Color.blendBGR）。
- 招牌：BuildLogic.getPaintColor（BuildLogic.java:142-144）的藍色分量重讀第 2 格（綠色）。油漆表 15 色裡綠藍不同的 9 色都畫錯，藍色變灰。

【後果】
漆門、漆矮柵欄花了油漆，看起來和沒漆一樣。藍色招牌是灰的、黃色招牌偏白。

【本補丁】只改玩家自己的畫面，不送任何東西、不多存任何資料
- 門與矮柵欄這兩種畫法都會看高亮色：把高亮色設成「光 × 漆色」，畫出來就等於漆過。每位玩家各算各的光，分四組輪流，每件約 0.07 秒更新一次。
- 高亮是大家共用的：別的功能正在用（顏色不是自己上次設的）就讓路，它放掉再接回。滑鼠指著鑰匙時遊戲會改附近每扇門的高亮色，先收掉、問完再上色。
- 不點的：比玩家高的樓層（可能收起來了，點了會浮在半空）、畫面外、別的房間裡看不到的柵欄、掛著門簾的門（門簾和門共用高亮色，會整片變成漆色；原版掛不上，IsoDoor.java:2244-2253）。
- 招牌：建造游標建立時，只在看得出是這個錯（藍＝綠，紅綠和油漆表相同）才把藍色換回油漆表的值。已經畫好的舊招牌存的就是錯的顏色，要重畫。
- 門柵那段出錯：收掉所有自己點的，那一段停用到重開遊戲，記一行；包裝留著，只轉呼叫原函式。招牌那段不受影響；它自己出錯時那一次照原版。
- 只認 GAME 這一版（本 MOD 其他修復不鎖版本）：官方補上漆色後，方法名稱都不會變，這裡會再乘一次、顏色變太暗，沒有任何錯誤可看。
- 停用：玩家在自己電腦放一個空檔 OFF_FILE（位置見 docs/fixes.md），重開遊戲。

【退場條件】
docs/fixes.md MDFX_PaintDoorFence：官方畫門、畫矮柵欄時用漆色，而且招牌讀第 3 格。
]]

if MDFX_PaintDoorFence then return end
MDFX_PaintDoorFence = true

local GAME = "42.23.0"
local OFF_FILE = "MDFX_PaintDoorFence_off.txt"

-- 走這兩種畫法、又會有漆色的圖塊。true＝門（59 是 57 的開門圖）；柵欄記它那一邊的頂點光編號（IsoGridSquare.getVertLight）
local N, W, NW = { 0, 1, 4, 5 }, { 0, 3, 4, 7 }, { 0, 1, 3, 4, 5, 7 }
local TILES = { carpentry_02_48 = W, carpentry_02_49 = N, carpentry_02_50 = NW,
    fencing_damaged_01_160 = N, fencing_damaged_01_162 = N, fencing_damaged_01_163 = W, fencing_damaged_01_165 = W,
    fencing_damaged_01_166 = NW, fencing_damaged_01_167 = NW, fencing_damaged_03_152 = N, fencing_damaged_03_154 = N,
    fencing_damaged_03_155 = W, fencing_damaged_03_157 = W, fencing_damaged_03_158 = NW, fencing_damaged_03_159 = NW }
for i = 52, 59 do TILES["carpentry_01_" .. i] = true end

-- 進遊戲前（enabled 還是 false）就要收件：讀檔時的地圖物件比 OnGameStart 早到。停用後（stopped）不再復活
local enabled, stopped = false, false
local groups = { {}, {}, {}, {} } -- 每次輪一組
local known, turn, added, last, hovering, view = {}, 0, 0, 0, {}, {}

local told = {}
local function say(key, message)
    if told[key] then return end
    told[key] = true
    print("[MinidoracatFixes] MDFX_PaintDoorFence" .. message .. " See docs/fixes.md MDFX_PaintDoorFence")
end

local function same(c, w)
    return math.abs(c:getR() - w[1]) < 1e-6 and math.abs(c:getG() - w[2]) < 1e-6
        and math.abs(c:getB() - w[3]) < 1e-6 and math.abs(c:getA() - w[4]) < 1e-6
end

-- 收掉自己點的；現在的顏色不是自己設的就不碰。對方只關掉、沒換顏色時，也要把漆色換回預設
local function off(e, n)
    if not e[n] then return end
    if same(e.o:getHighlightColor(n), e[n]) then
        if e.o:isHighlighted(n) then e.o:setHighlighted(n, false, false) end
        e.o:setHighlightColor(n, 0.9, 1, 0, 1) -- 遊戲的預設高亮色：只開關、不設顏色的功能才不會吃到漆色
    end
    e[n] = nil
end

local function stop(message)
    stopped = true
    for _, g in ipairs(groups) do
        for _, e in ipairs(g) do
            for n = 0, 3 do pcall(off, e, n) end -- 一件收不掉，其他照收
        end
    end
    groups, known, hovering, view = {}, {}, {}, {}
    say("stop", message)
end

local function guarded(stage, fn, ...)
    if stopped then return end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    stop(" turned itself off after an error (" .. stage .. "): " .. tostring(result) .. ". Painted doors and low fences look unpainted until the game restarts.")
end

local function place(e, sq)
    e.sq, e.x, e.y, e.z, e.paint = sq, sq:getX(), sq:getY(), sq:getZ(), nil
end

local function watch(o)
    local e, sq = known[o], o:getSquare()
    if e then
        if sq then place(e, sq) end -- 遊戲會把舊物件、舊格子拿來重用，再通知一次就重讀
        return
    end
    if not sq or not o:getCustomColor() then return end
    local s = o:getSprite()
    local kind = s and TILES[s:getName()]
    if not kind then return end
    -- 每件每位玩家記自己上次設的顏色：[玩家] = {r,g,b,a}
    e = { o = o, door = kind == true, curtains = instanceof(o, "IsoDoor") }
    place(e, sq)
    known[o], added = e, added + 1
    local g = groups[added % 4 + 1]
    g[#g + 1] = e
end

local function onObject(o)
    guarded("new object", watch, o)
end

-- 這位玩家的畫面：自己站的點在哪、一格幾個像素。每件只要加減乘除就知道在不在畫面上（IsoUtils.java:71-75、99-103）
local function look(n)
    local p = getSpecificPlayer(n)
    if not p then view[n] = nil return end
    local v, sq = view[n] or {}, p:getCurrentSquare()
    view[n] = v
    v.room = sq and sq:getRoom()
    v.x, v.y, v.z = p:getX(), p:getY(), p:getZ()
    v.sx, v.sy = isoToScreenX(n, v.x, v.y, v.z) - getPlayerScreenLeft(n), isoToScreenY(n, v.x, v.y, v.z) - getPlayerScreenTop(n)
    v.tile = 64 / getCore():getZoom(n)
    v.pad = math.max(200, v.tile * 2) -- 門有三格寬那麼高：放大到 25% 時，下緣外 768 像素的門還露得出上半截
    v.w, v.h = getPlayerScreenWidth(n) + v.pad, getPlayerScreenHeight(n) + v.pad * 2
end

-- 比玩家高的樓層可能收起來了，點亮會浮在半空
local function inView(e, v)
    if e.z > v.z then return false end
    local dx, dy = e.x - v.x, e.y - v.y
    local sx, sy = v.sx + (dx - dy) * v.tile, v.sy + ((dx + dy) / 2 - (e.z - v.z) * 3) * v.tile
    return sx > -v.pad and sx < v.w and sy > -v.pad and sy < v.h
end

local function edgeLight(sq, n, corners)
    local r, g, b, k = 0, 0, 0, 255 * #corners
    for _, i in ipairs(corners) do
        local c = sq:getVertLight(i, n) -- ABGR 整數；最高位是 1 時 Lua 看到負數，而 Kahlua 的 % 往零取整（KahluaThread.java MOD），負數要先補
        if c < 0 then c = c + 4294967296 end
        r, g, b = r + c % 256, g + math.floor(c / 256) % 256, b + math.floor(c / 65536) % 256
    end
    return r / k, g / k, b / k
end

-- 還在、還有漆色才回 true；圖塊與漆色沒換就沿用上次算好的
local function alive(e)
    local o = e.o
    local paint, s = o:getObjectIndex() >= 0 and o:getCustomColor(), o:getSprite()
    if not paint or not s then return false end
    if s ~= e.sprite then e.sprite, e.kind, e.paint = s, TILES[s:getName()], nil end
    if not e.kind then return false end
    e.door = e.kind == true
    if paint ~= e.paint then
        local r, g, b, a = paint:getR(), paint:getG(), paint:getB(), 1
        if not e.door then -- 矮柵欄四角光線不同：混色只補漆色造成的差，留住明暗。白漆 a＝0，update 不會用到這三個值
            local m = math.min(r, g, b)
            a = 1 - m
            r, g, b = (r - m) / a, (g - m) / a, (b - m) / a
        end
        e.paint, e.r, e.g, e.b, e.a = paint, r, g, b, a
    end
    return true
end

local function update(e, n)
    local o, sq, mine = e.o, e.sq, e[n]
    local room = not e.door and sq:getRoom()
    if e.a < 0.01 or e.curtains and o:HasCurtains()
        or room and room ~= view[n].room and not sq:isCouldSee(n) then return off(e, n) end -- 看不到的房間是黑的，柵欄會發亮；自己站的那間不會黑
    local on = o:isHighlighted(n)
    if on and not (mine and same(o:getHighlightColor(n), mine)) then e[n] = nil return end -- 別人正在用高亮：讓路，等它放掉
    local light = sq:getLightInfo(n)
    if not light then return end -- 遊戲還沒算過這一格的光：四角的光這時是全黑
    local r, g, b
    if e.door then
        r, g, b = light:getR(), light:getG(), light:getB()
    else
        r, g, b = edgeLight(sq, n, e.kind)
    end
    r, g, b = r * e.r, g * e.g, b * e.b
    o:setHighlightColor(n, r, g, b, e.a)
    if not mine then mine = {} e[n] = mine end
    mine[1], mine[2], mine[3], mine[4] = r, g, b, e.a -- 設好才記：設的時候出錯，記的還是上一個，收得回來
    if not on then o:setHighlighted(n, true, false) end
    if not told.shown then
        say("shown", ": showing the paint on " .. e.sprite:getName() .. ", vanilla leaves it out on wooden doors and low fences. Further ones not logged this session.")
    end
end

local function visit(e, from, to)
    local ok
    for n = from, to do
        if view[n] and inView(e, view[n]) then
            if ok == nil then ok = alive(e) end
            if ok then update(e, n) else off(e, n) end
        else
            off(e, n)
        end
    end
    if ok == nil then ok = e.o:getObjectIndex() >= 0 end -- 誰都看不到的：被拆掉了也要放手
    return ok
end

local function refresh(g)
    for n = 0, 3 do look(n) end
    for i = #g, 1, -1 do
        local e = g[i]
        local o = e.o
        local sq = o:getSquare()
        local loaded = sq and sq:getChunk() -- 地塊卸載時遊戲自己會收掉高亮，不再碰
        local moved = loaded and sq ~= e.sq
        if moved then for n = 0, 3 do off(e, n) end end -- 物件換到別的格子：先收掉自己點的，再重新接手
        if not loaded or moved or not visit(e, 0, 3) then
            known[o] = nil
            g[i] = g[#g]
            g[#g] = nil
            if moved then watch(o) end
        end
    end
end

local function onTick()
    if stopped or not enabled then return end
    local now = getTimestampMs()
    if now >= last and now - last < 15 then return end -- 每秒兩百多格時不必每格都算；系統時間往回調也不會停住
    last, turn = now, turn % 4 + 1
    if #groups[turn] > 0 then guarded("update", refresh, groups[turn]) end
end

-- 上色的原函式做完之後立刻接手；它的回傳值原樣傳回（下面的 keyDone 一樣）
local function painted(o, ...)
    guarded("painted", watch, o)
    return ...
end

-- 滑鼠指著鑰匙時，遊戲先把附近每扇門的高亮色改掉，再只點亮對得上的那扇（Key.java:46-99）；它以為其他門都沒亮，所以先收掉、問完再上色
local function eachDoor(fn, n)
    for _, g in ipairs(groups) do
        for _, e in ipairs(g) do if e.door then fn(e, n) end end
    end
end

local function keyBefore(...)
    local n, item = ... -- 呼叫端少傳時要是 nil：Kahlua 不替固定參數補
    local key = item ~= nil and instanceof(item, "Key") and not item:isPadlock() and not item:isDigitalPadlock()
    if not key and not hovering[n] then return end
    hovering[n] = key
    eachDoor(off, n)
    return n
end

local function repaint(e, n)
    if e.o:getSquare() == e.sq and e.sq:getChunk() then visit(e, n, n) end
end

local function keyAfter(n)
    look(n)
    eachDoor(repaint, n)
end

local function keyDone(n, ...)
    if n then guarded("key", keyAfter, n) end
    return ...
end

local function near(a, b)
    return a and b and math.abs(a - b) < 1e-6
end

-- 參數照 ISPaintCursor:new 的順序。確定要改才寫 args.b，其他情形一個字都不動
local function signBlue(...)
    local _, _, action, args = ...
    if action ~= "paintSign" or not args or not args.paintType then return end
    -- 這三個值是 Java 的 Float，Lua 不能直接拿來算，先轉成數字
    local r, g, b = tonumber(tostring(args.r)), tonumber(tostring(args.g)), tonumber(tostring(args.b))
    if not b or b ~= g then return end
    for _, item in ipairs(ISPaintMenu.PaintMenuItems) do
        local c = item.paint == args.paintType and item.color
        if c then -- 遊戲也只用第一筆
            local blue = tonumber(c[3])
            if near(r, c[1]) and near(g, c[2]) and blue and blue >= 0 and blue <= 1 and not near(b, blue) then
                args.b = blue
                say("sign", ": gave a " .. args.paintType .. " sign its blue value back, vanilla copies green into it. Further ones not logged this session.")
            end
            return
        end
    end
end

local GLOBALS = { "getSpecificPlayer", "getTimestampMs", "instanceof", "isoToScreenX", "isoToScreenY",
    "getPlayerScreenLeft", "getPlayerScreenTop", "getPlayerScreenWidth", "getPlayerScreenHeight" }
local OBJECT = { "getSquare", "getSprite", "getObjectIndex", "getCustomColor", "setCustomColor",
    "isHighlighted", "setHighlighted", "getHighlightColor", "setHighlightColor" }
local METHODS = { IsoObject = OBJECT, IsoThumpable = OBJECT, IsoDoor = OBJECT,
    IsoGridSquare = { "getX", "getY", "getZ", "getChunk", "getRoom", "isCouldSee", "getLightInfo", "getVertLight" } }

-- 全部查過才開始換；回字串＝缺了什麼
local function install()
    for _, name in ipairs(GLOBALS) do
        if type(_G[name]) ~= "function" then return name end
    end
    local found = {}
    for class, wanted in pairs(METHODS) do
        found[class] = __classmetatables[_G[class].class].__index
        for _, method in ipairs(wanted) do
            if type(found[class][method]) ~= "function" then return class .. "." .. method end
        end
    end
    if type(found.IsoDoor.HasCurtains) ~= "function" then return "IsoDoor.HasCurtains" end
    if type(Key.setHighlightDoors) ~= "function" then return "Key.setHighlightDoors" end
    if type(ISPaintCursor.new) ~= "function" then return "ISPaintCursor.new" end
    if type(ISPaintMenu.PaintMenuItems) ~= "table" then return "ISPaintMenu.PaintMenuItems" end

    -- 任何 Lua 上色（單人漆完、多人補色、放下漆過的家具）都經過這裡
    for _, class in ipairs({ "IsoObject", "IsoThumpable", "IsoDoor" }) do
        local methods = found[class]
        local set = methods.setCustomColor
        methods.setCustomColor = function(o, ...) return painted(o, set(o, ...)) end
    end
    local hover = Key.setHighlightDoors
    Key.setHighlightDoors = function(...) return keyDone(guarded("key", keyBefore, ...), hover(...)) end
    local new = ISPaintCursor.new
    ISPaintCursor.new = function(...)
        local ok, err = pcall(signBlue, ...)
        if not ok then say("signError", " could not check the colour of a sign, it is painted as in vanilla: " .. tostring(err) .. ".") end
        return new(...)
    end
end

local function onGameStart()
    if enabled or stopped then return end
    local ok, missing = pcall(install)
    enabled = ok and not missing
    if not enabled then stop(" NOT installed: engine or vanilla shape changed (" .. tostring(missing) .. "). Doors, low fences and signs work as in vanilla.") end
end

local ok, why = pcall(function()
    local version = getCore():getVersionNumber()
    if version ~= GAME then return " NOT installed: only checked against game version " .. GAME .. ", this is " .. tostring(version) end
    local isOff = getModStorage():exists(OFF_FILE)
    if isOff then return " is turned off by " .. OFF_FILE end
    if isOff ~= false then return " NOT installed: could not check for " .. OFF_FILE end -- Java 出錯時 pcall 照樣回 true、結果是 nil（MethodCaller.java:35-43）
    local names = {}
    for name in pairs(TILES) do names[#names + 1] = name end
    MapObjects.OnLoadWithSprite(names, onObject, 7430)
    Events.OnObjectAdded.Add(onObject)
    Events.OnTick.Add(onTick)
    Events.OnGameStart.Add(onGameStart)
end)
if not ok or why then stop((ok and why or " NOT installed: " .. tostring(why)) .. ". Doors, low fences and signs work as in vanilla.") end
