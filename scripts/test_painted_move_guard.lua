-- MDFX_PaintedMoveGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_painted_move_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/Moveables/ISMoveableSpriteProps.lua（PZ_HOME 可改安裝目錄），撿起、放下、原地轉向全部由原版
-- pickUpMoveable、placeMoveable、rotateMoveable 做；Java 端用 Lua 照形狀模擬：圖塊、圖塊組、格子、背包、物品、家具。
-- 存檔照 KahluaTableImpl.canSave：只留字串、數字、布林與表。
-- 驗證：
--   * 對照組（不載補丁）：玩家蓋的單格家具只有存檔重讀後掉色；牆上層架、地圖上的家具搬一次就掉色；大桌只剩一格有色，點另一格
--     撿時還會塗錯格
--   * 修正組：上面每一種，同場次與存檔重讀後，每一格的四個色值都和漆的時候一樣，送給其他玩家的那份也是；沒漆的格子不冒色
--   * 原地轉向、反覆搬、重漆、清掉顏色後再搬
--   * 沒上過漆的：物品與家具的資料和原版逐鍵相同，不印
--   * 以前已經掉色的、別的 MOD 自己寫 color 或自己上色的、附著在牆上的圖，都和沒裝時一樣
--   * 玩家端那份資料寫回伺服器（設成最愛、禁止用於配方）之後，顏色還在
--   * 自己出錯時搬動照原版完成；原函式的參數、回傳個數、錯誤原樣透傳；診斷行恰一次
--   * 形狀不符印 NOT installed、一支都不裝；重複載入不疊；後載 MOD 替換後 OnGameBoot 再包一層
--   * 官方改存成存得進檔的形式時補丁不介入
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"
local VANILLA = PZ_HOME .. "/media/lua/shared/Moveables/ISMoveableSpriteProps.lua"
local FIX = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/shared/Fixes/MDFX_PaintedMoveGuard.lua"
local FUNCTIONS = { "pickUpMoveable", "pickUpMoveableInternal", "instanceItem", "placeMoveable", "placeMoveableInternal", "restoreComponentsAfterPlacing" }

local realPrint = print

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = { vanilla = readFile(VANILLA), fix = readFile(FIX) }

-- ── 假 Java 端 ─────────────────────────────────────────────────────
local prints, bootHandlers, world, onEvent, onSend

-- Java 物件：借檔案物件當 userdata；先關檔再換 metatable，不然突變測試會把檔案代碼用完、變成假的轉紅
local classOf = setmetatable({}, { __mode = "k" })
local function userdata(class, methods)
    local u = assert(io.open(VANILLA, "rb"))
    u:close()
    classOf[u] = class
    return debug.setmetatable(u, { __index = methods })
end
local function color(r, g, b, a, class) -- Lua 只拿得到 getter
    return userdata(class or "ColorInfo", { getR = function() return r end, getG = function() return g end,
        getB = function() return b end, getA = function() return a end })
end
local function blue() return color(0.35, 0.36, 0.8, 0.9) end
local function red() return color(0.63, 0.1, 0.11, 1.0) end
local BLUE, RED, NONE = "0.35 0.36 0.8 0.9", "0.63 0.1 0.11 1.0", "none"
local function colour(o)
    local c = o:getCustomColor()
    return c and table.concat({ c:getR(), c:getG(), c:getB(), c:getA() }, " ") or NONE
end

-- KahluaTableImpl.save／canSave（:212-、:417）：別的型別整格略過
local function saved(from)
    local to = {}
    for k, v in pairs(from) do
        local t = type(v)
        if t == "table" then to[k] = saved(v) elseif t == "string" or t == "number" or t == "boolean" then to[k] = v end
    end
    return to
end

-- LuaManager.copyTable（LuaManager.java:1694-1724）：逐層複製
local function deepCopy(from)
    local to = {}
    for k, v in pairs(from) do to[k] = type(v) == "table" and deepCopy(v) or v end
    return to
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function list(t)
    return { size = function() return #t end, get = function(_, i) return t[i + 1] end }
end

local sprites = {}
local function sprite(name, values)
    local props = { has = function(_, k) return values[k] ~= nil end, get = function(_, k) return values[k] end }
    sprites[name] = { getName = function() return name end, getProperties = function() return props end,
        getSpriteGrid = function(self) return self.grid end, getType = function() return "none" end }
end

-- IsoSpriteGrid：Java 的索引是 x + y * width；cells[y][x]
local function grid(cells)
    local g = {}
    function g:getWidth() return #cells[1] end
    function g:getHeight() return #cells end
    function g:getSprite(x, y) return cells[y + 1] and sprites[cells[y + 1][x + 1]] end
    function g:getSpriteIndex(spr) return self:getSpriteGridPosY(spr) * #cells[1] + self:getSpriteGridPosX(spr) end
    function g:getAnchorSprite() return sprites[cells[1][1]] end
    local function pos(spr)
        for y, row in ipairs(cells) do
            for x, name in ipairs(row) do if sprites[name] == spr then return x - 1, y - 1 end end
        end
        return -1, -1
    end
    function g:getSpriteGridPosX(spr) return (pos(spr)) end
    function g:getSpriteGridPosY(spr) return (select(2, pos(spr))) end
    for _, row in ipairs(cells) do for _, name in ipairs(row) do sprites[name].grid = g end end
end

local CRATE, CHAIR, SHELF = "carpentry_02_104", "carpentry_01_44", "carpentry_02_69"
sprite(CRATE, { IsMoveAble = "", MoveType = "Object", PickUpWeight = "75", solidtrans = "" })
sprite(CHAIR, { IsMoveAble = "", PickUpWeight = "75", solidtrans = "" })
sprite(SHELF, { IsMoveAble = "", MoveType = "WallObject", PickUpWeight = "50" })
-- 三級大桌：橫的是 _32、_33，直的是 _35、_34（newtiledefinitions.tiles.txt 的 SpriteGridPos）
local BIG, TALL = { "carpentry_01_32", "carpentry_01_33" }, { "carpentry_01_35", "carpentry_01_34" }
local bigProps = { IsMoveAble = "", ForceSingleItem = "", GroupName = "Exceptional Large", CustomName = "Table", IsTable = "", Surface = "34",
    PickUpWeight = "150", solidtrans = "" }
for _, name in ipairs({ BIG[1], BIG[2], TALL[1], TALL[2] }) do sprite(name, bigProps) end
grid({ BIG })
grid({ { TALL[1] }, { TALL[2] } })
-- 假想的 2x2 整件：原版走格子的順序（x 在外圈）和 Java 的索引（y 在外圈）不同
local QUAD = { "carpentry_09_1", "carpentry_09_2", "carpentry_09_3", "carpentry_09_4" }
for _, name in ipairs(QUAD) do
    sprite(name, { IsMoveAble = "", ForceSingleItem = "", CustomName = "Quad", PickUpWeight = "150", solidtrans = "" })
end
grid({ { QUAD[1], QUAD[2] }, { QUAD[3], QUAD[4] } })

local function withModData(o)
    local md
    function o:hasModData() return md ~= nil and next(md) ~= nil end
    function o:getModData() md = md or {}; return md end
    function o:setSaved(t) md = t end
    return o
end

-- 家具：class 是 IsoObject（地圖上的、牆上的）或 IsoThumpable（玩家蓋的）。get／set 照原版 Lua 呼叫的名字
local function furniture(class, name, sq)
    local spr, f = sprites[name], { health = 500, maxHealth = 500 }
    local o = withModData({ _class = class, fields = f, colourSet = 0, square = sq })
    function o:getCustomColor() return f.color end
    function o:setCustomColor(...) -- IsoObject.java:4277（ColorInfo 或 null）、:4284（四個 float，不檢查範圍）
        o.colourSet = o.colourSet + 1
        if select("#", ...) == 4 then
            for i = 1, 4 do assert(type((select(i, ...))) == "number", "setCustomColor wants numbers") end
            f.color = color(...)
        else
            assert(select("#", ...) == 1 and ((...) == nil or classOf[(...)] == "ColorInfo"), "setCustomColor wants a ColorInfo")
            f.color = (...)
        end
    end
    function o:transmitCompleteItemToClients() o.sent = select(2, pcall(colour, o)) end
    function o:getSprite() return spr end
    function o:getProperties() return spr:getProperties() end
    function o:getContainerCount() return 0 end
    function o:getFluidContainer() end
    function o:getChildSprites() end
    function o:getRenderYOffset() return 0 end
    function o:setRenderYOffset() end
    function o:createContainersFromSpriteProperties() end
    if class == "IsoThumpable" then
        for _, key in ipairs({ "Name", "Health", "MaxHealth", "ThumpSound" }) do
            local field = string.lower(string.sub(key, 1, 1)) .. string.sub(key, 2)
            o["get" .. key] = function() return f[field] end
            o["set" .. key] = function(_, v) f[field] = v end
        end
        function o:getLightSourceRadius() return 0 end
        function o:canBeLockByPadlock() return false end
        function o:isLockedByPadlock() return false end
        function o:getLockedByCode() return 0 end
        for _, k in ipairs({ "setThumpDmg", "setIsThumpable", "setBlockAllTheSquare", "setCanPassThrough", "setHoppable",
            "setBreakSound", "afterRotated" }) do o[k] = function() end end
    end
    return o
end

local function squareAt(x, y)
    local key = x .. "," .. y
    if world[key] then return world[key] end
    local objs = {}
    local objects = list(objs)
    local sq = { _class = "IsoGridSquare", objs = objs }
    world[key] = sq
    function sq:getX() return x end
    function sq:getY() return y end
    function sq:getZ() return 0 end
    function sq:getObjects() return objects end
    function sq:getCountertopObject() end
    function sq:has() return false end
    function sq:RecalcProperties() end
    function sq:RecalcAllWithNeighbours() end
    local function remove(o)
        for i = 1, #objs do if objs[i] == o then table.remove(objs, i) return end end
    end
    sq.remove = remove
    -- 多格家具一次整組拿掉（IsoGridSquare.java:5892-5918）：後面幾格撿的時候，物件已經不在地圖上
    function sq:transmitRemoveItemFromSquare(o)
        local g = o:getSprite().grid
        if not g then return remove(o) end
        local ox, oy = x - g:getSpriteGridPosX(o:getSprite()), y - g:getSpriteGridPosY(o:getSprite())
        for dx = 0, g:getWidth() - 1 do
            for dy = 0, g:getHeight() - 1 do
                local at = squareAt(ox + dx, oy + dy)
                for i = #at.objs, 1, -1 do
                    if at.objs[i]:getSprite() == g:getSprite(dx, dy) then at.remove(at.objs[i]) end
                end
            end
        end
    end
    function sq:AddSpecialObject(o) objs[#objs + 1] = o end
    return sq
end

local function player()
    local items = {}
    local inv = { items = items, getItems = function() return list(items) end }
    function inv:AddItem(item) items[#items + 1] = item end
    function inv:Remove(item) for i = 1, #items do if items[i] == item then table.remove(items, i) return end end end
    return { _class = "IsoGameCharacter", inv = inv, getInventory = function() return inv end, isMovablesCheat = function() return true end,
        getPrimaryHandItem = function() end, getSecondaryHandItem = function() end, getSquare = function() end }
end

local function newItem()
    local item, name = withModData({ _class = "Moveable" }), nil
    function item:ReadFromWorldSprite(n) -- Moveable.java:135-184：整組的家具在物品上寫 Flatpack
        name = n
        if sprites[n].grid then item:getModData().Flatpack = "true" end
        return true
    end
    function item:getWorldSprite() return name end
    function item:getCustomNameFull()
        local p = name and sprites[name]:getProperties()
        if p and sprites[name].grid then return (p:has("GroupName") and p:get("GroupName") .. " " or "") .. p:get("CustomName") .. " (1/1)" end
    end
    function item:setActualWeight() end
    function item:getConditionMax() return 0 end
    function item:hasComponents() return false end
    return item
end

-- 重設全域、載原版（vanillaSrc 可換成改過的），再視需要載補丁
local function setup(srcs, withFix, vanillaSrc)
    prints, bootHandlers, world, onEvent, onSend = {}, {}, {}, nil, nil
    print = function(...)
        local t = {}
        for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
        prints[#prints + 1] = table.concat(t, " ")
    end
    local names = setmetatable({}, { __index = function(_, k) return k end })
    IsoFlagType, IsoPropertyType, IsoObjectType, ComponentType = names, names, names, names
    IsoGridSquare = { ignoreBlockingSprites = { add = function() end } }
    IsoGenerator = { updateGenerator = function() end }
    IsoThumpable = { new = function(_, sq, name) return furniture("IsoThumpable", name, sq) end, GetBreakFurnitureSound = function() end }
    IsoObject = { new = function(_, sq, name) return furniture("IsoObject", name, sq) end }
    GameEntityFactory = { TransferComponents = function() end, CreateIsoEntityFromCellLoading = function() end }
    ISMoveableCursor = { clearCacheForAllPlayers = function() end }
    ISMoveableDefinitions = { cheat = false, getInstance = function() return { getHealthDefinition = function() return 1 end } end }
    luautils = { stringStarts = function(s, p) return string.sub(s, 1, #p) == p end }
    getCore = function() return { getGoodHighlitedColor = function() end, getBadHighlitedColor = function() end } end
    getCell = function() return { getGridSquare = function(_, x, y) return squareAt(x, y) end } end
    isClient, isServer = function() return false end, function() return true end
    triggerEvent = function(...) if onEvent then onEvent(...) end end
    sendAddItemToContainer = function(_, item) if onSend then onSend(item) end end
    sendRemoveItemFromContainer = function() end
    getTileOverlays = function() return { fixTableTopOverlays = function() end } end
    getSprite = function(name) return sprites[name] end
    copyTable = deepCopy
    instanceof = function(o, class) return (type(o) == "table" and o._class or o ~= nil and classOf[o]) == class end
    instanceItem = newItem
    Events = { OnGameBoot = { Add = function(f) bootHandlers[#bootHandlers + 1] = f end }, OnDynamicMovableRecipe = { Add = function() end } }
    ISMoveableSpriteProps, ISThumpableSpriteProps = nil, nil
    assert(load(vanillaSrc or srcs.vanilla, "=ISMoveableSpriteProps.lua"))()
    ISMoveableSpriteProps.canPlaceMoveableInternal = function() return true end -- 能不能放不在這支測試的範圍
    if withFix then assert(load(srcs.fix, "=MDFX_PaintedMoveGuard.lua"))() end
end

local function fireBoot()
    for i = 1, #bootHandlers do bootHandlers[i]() end
end

local function printCount(needle)
    local n = 0
    for i = 1, #prints do
        if string.find(prints[i], needle, 1, true) then n = n + 1 end
    end
    return n
end

-- ── 搬動 ───────────────────────────────────────────────────────────
-- names：這件家具各格的圖塊，照格子順序（x 在外圈）；第一格放在 (10,10)
local function cells(names)
    local out, g = {}, sprites[names[1]].grid
    if not g then return { squareAt(10, 10) } end
    for x = 0, g:getWidth() - 1 do for y = 0, g:getHeight() - 1 do out[#out + 1] = squareAt(10 + x, 10 + y) end end
    return out
end

local function build(class, names, colours)
    for i, sq in ipairs(cells(names)) do
        local o = furniture(class, names[i], sq)
        if colours[i] then o:setCustomColor(colours[i]) end
        if class == "IsoThumpable" then o:getModData().need_Base_Plank = 4 end
        sq.objs[1] = o
    end
end

-- 每一格剛好一件，回傳那些家具
local function standing(names)
    local out = {}
    for i, sq in ipairs(cells(names)) do
        assert(#sq.objs == 1 and sq.objs[1]:getSprite():getName() == names[i], "the furniture is not standing")
        out[i] = sq.objs[1]
    end
    return out
end

local function colours(names, key)
    local out = {}
    for i, o in ipairs(standing(names)) do out[i] = key and o[key] or colour(o) end
    return table.concat(out, " | ")
end

local function pickUp(chr, names, at)
    ISMoveableSpriteProps.new(names[at or 1]):pickUpMoveableViaCursor(chr, cells(names)[at or 1])
    assert(#chr.inv.items == 1 and #cells(names)[1].objs == 0, "vanilla did not pick the furniture up")
    return chr.inv.items[1]
end

local function reload(chr) -- 物品存檔再讀回來
    for i, item in ipairs(chr.inv.items) do
        local again = newItem()
        again:ReadFromWorldSprite(item:getWorldSprite())
        again:setSaved(saved(item:getModData()))
        chr.inv.items[i] = again
    end
end

local function putDown(chr, names, orig)
    local before = #chr.inv.items
    ISMoveableSpriteProps.new(names[1]):placeMoveableViaCursor(chr, cells(names)[1], orig or names[1])
    assert(#chr.inv.items == before - 1, "vanilla did not put the furniture down")
    return standing(names)
end

-- 撿起、（存檔重讀、）放下；opts：at 點第幾格、to 放成哪組圖塊、meanwhile(item) 拿在手上時別的 MOD 做的事
local function carry(names, again, opts)
    opts = opts or {}
    local chr = player()
    pickUp(chr, names, opts.at)
    if again then reload(chr) end
    if opts.meanwhile then opts.meanwhile(chr.inv.items[1]) end
    local md = deepCopy(chr.inv.items[1]:getModData())
    return putDown(chr, opts.to or names, names[1]), md
end

local function rotate(names, to)
    ISMoveableSpriteProps.new(to[1]):rotateMoveableViaCursor(player(), cells(names)[1], names[1])
    return standing(to)
end

local function layers(md)
    local n = 0
    while type(md.modData) == "table" do n, md = n + 1, md.modData end
    return n
end

-- ── 檢查 ───────────────────────────────────────────────────────────
local PAINT_LINE = "MDFX_PaintedMoveGuard: put the paint back on "
local function runAll(srcs, quiet)
    local checks, failures = 0, 0
    local function check(cond, label)
        checks = checks + 1
        if not cond then
            failures = failures + 1
            if not quiet then realPrint("FAIL " .. label) end
        end
    end
    local function eq(got, want, label) check(got == want, label .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
    local function scenario(fn)
        local ok, err = pcall(fn)
        check(ok, "scenario threw: " .. tostring(err))
    end
    local function loadFix() assert(load(srcs.fix, "=MDFX_PaintedMoveGuard.lua"))() end

    -- 對照組：原版掉色的四種樣子
    scenario(function()
        setup(srcs, false)
        build("IsoThumpable", { CRATE }, { blue() })
        carry({ CRATE }, false)
        eq(colours({ CRATE }), BLUE, "control: a built crate keeps its colour in the same session")
        carry({ CRATE }, true)
        eq(colours({ CRATE }), NONE, "control: ... and loses it after saving and loading")
        for _, case in ipairs({ { "IsoThumpable", SHELF }, { "IsoObject", SHELF }, { "IsoObject", CRATE }, { "IsoObject", CHAIR } }) do
            setup(srcs, false)
            build(case[1], { case[2] }, { blue() })
            carry({ case[2] }, false)
            eq(colours({ case[2] }), NONE, "control: " .. case[1] .. " " .. case[2] .. " loses its colour in one move")
        end
        for at, want in ipairs({ BLUE .. " | none", RED .. " | none" }) do
            setup(srcs, false)
            build("IsoThumpable", BIG, { blue(), red() })
            carry(BIG, false, { at = at })
            eq(colours(BIG), want, "control: the big table picked up by part " .. at)
        end
        setup(srcs, false)
        build("IsoThumpable", BIG, { blue(), red() })
        rotate(BIG, TALL)
        eq(colours(TALL), BLUE .. " | " .. RED, "control: turning a built big table keeps both colours")
        setup(srcs, false)
        build("IsoObject", BIG, { blue(), red() })
        rotate(BIG, TALL)
        eq(colours(TALL), "none | none", "control: turning a big table from the map loses both")
    end)

    -- 單格家具
    for _, case in ipairs({ { "IsoThumpable", CRATE }, { "IsoThumpable", CHAIR }, { "IsoThumpable", SHELF },
        { "IsoObject", CRATE }, { "IsoObject", CHAIR }, { "IsoObject", SHELF } }) do
        local class, name = case[1], case[2]
        local names, what = { name }, "fix: " .. class .. " " .. name
        scenario(function()
            for _, again in ipairs({ false, true }) do
                setup(srcs, true)
                build(class, names, { blue() })
                local placed = carry(names, again)
                eq(colours(names), BLUE, what .. " keeps all four values, reloaded=" .. tostring(again))
                eq(colours(names, "sent"), BLUE, what .. ": the other players are sent the colour, reloaded=" .. tostring(again))
                eq(placed[1].colourSet, 1, what .. ": the colour is put on once")
            end
            local vanillaDid = class == "IsoThumpable" and name ~= SHELF
            setup(srcs, true)
            build(class, names, { blue() })
            carry(names, false)
            eq(printCount(PAINT_LINE), vanillaDid and 0 or 1, what .. ": logs only what vanilla does not do itself")
            for i = 1, 5 do carry(names, i % 2 == 1) end
            eq(colours(names), BLUE, what .. " keeps it through more moves and reloads")
            eq(printCount(PAINT_LINE .. name), 1, what .. ": one line per session")
            check(layers(standing(names)[1]:getModData()) <= 6, what .. ": nothing extra is nested")
            standing(names)[1]:setCustomColor(red())
            carry(names, true)
            eq(colours(names), RED, what .. " keeps a new colour")
            standing(names)[1]:setCustomColor(nil)
            carry(names, true)
            eq(colours(names), NONE, what .. ": a colour that was taken off does not come back")
            rotate(names, names)
            eq(colours(names), NONE, what .. ": nor when it is turned")
            standing(names)[1]:setCustomColor(blue())
            rotate(names, names)
            eq(colours(names), BLUE, what .. " keeps its colour when it is turned")
        end)
    end
    scenario(function()
        setup(srcs, true)
        build("IsoObject", { CHAIR }, { color(0, 1, 0, 1) })
        carry({ CHAIR }, true)
        eq(colours({ CHAIR }), "0 1 0 1", "fix: 0 and 1 are valid colour values")
        build("IsoThumpable", { CRATE }, { blue() })
        carry({ CRATE }, true, { meanwhile = function(item) item:getModData().movableData = { Machinery = {} } end })
        eq(colours({ CRATE }), BLUE, "fix: furniture carrying movableData gets its colour back")
    end)

    -- 收成一件的大桌：兩格各自的顏色、點哪一格撿、放成哪個方向、存檔重讀
    local PAINTS = { [BLUE] = blue, [RED] = red }
    for _, class in ipairs({ "IsoThumpable", "IsoObject" }) do
        for _, c in ipairs({ { BLUE, RED }, { RED, RED }, { BLUE, NONE }, { NONE, RED } }) do
            local want = c[1] .. " | " .. c[2]
            for at = 1, 2 do
                for _, to in ipairs({ BIG, TALL }) do
                    for _, again in ipairs({ false, true }) do
                        scenario(function()
                            local what = "fix: " .. class .. " big table " .. want .. " at=" .. at .. " to=" .. to[1] .. " reloaded=" .. tostring(again)
                            setup(srcs, true)
                            build(class, BIG, { PAINTS[c[1]] and PAINTS[c[1]](), PAINTS[c[2]] and PAINTS[c[2]]() })
                            local _, md = carry(BIG, again, { at = at, to = to })
                            eq(colours(to), want, what)
                            eq(colours(to, "sent"), want, what .. ": sent to the other players")
                            check(md.MDFX_paint == nil and printCount(PAINT_LINE) <= 1, what .. ": noted per part, one line")
                            rotate(to, to == BIG and TALL or BIG)
                            eq(colours(to == BIG and TALL or BIG), want, what .. ": then turned")
                            carry(to == BIG and TALL or BIG, true, { at = 3 - at })
                            eq(colours(to == BIG and TALL or BIG), want, what .. ": then moved again")
                            for _, o in ipairs(standing(to == BIG and TALL or BIG)) do o:setCustomColor(nil) end
                            rotate(to == BIG and TALL or BIG, to)
                            eq(colours(to), "none | none", what .. ": colours taken off do not come back when it is turned")
                        end)
                    end
                end
            end
        end
    end
    scenario(function()
        setup(srcs, true)
        build("IsoThumpable", QUAD, {}) -- QUAD 照 Java 索引排（y 在外圈），格子順序是 1、3、2、4
        local order = { QUAD[1], QUAD[3], QUAD[2], QUAD[4] }
        for i, sq in ipairs(cells(QUAD)) do
            sq.objs[1] = furniture("IsoThumpable", order[i], sq)
            sq.objs[1]:setCustomColor(color(i / 10, 0, 0, 1))
        end
        carry(order, true)
        eq(colours(order), "0.1 0 0 1 | 0.2 0 0 1 | 0.3 0 0 1 | 0.4 0 0 1", "fix: every part of a 2x2 piece gets its own colour")
    end)

    -- 各格的顏色只給同一次放置用
    scenario(function()
        setup(srcs, true)
        local props, chr = ISMoveableSpriteProps.new(BIG[1]), player()
        for i, c in ipairs({ { blue(), red() }, {}, { nil, red() } }) do
            build("IsoThumpable", BIG, c)
            pickUp(chr, BIG)
            props:placeMoveable(chr, squareAt(10, 10), BIG[1])
            eq(colours(BIG), ({ BLUE .. " | " .. RED, "none | none", "none | " .. RED })[i], "fix: the same props used again, table " .. i)
        end
        -- 放完之後直接用同一個 props 放單獨一格、補元件：不能沾到前一張的顏色
        build("IsoThumpable", BIG, { blue(), red() })
        pickUp(chr, BIG)
        props:placeMoveable(chr, squareAt(10, 10), BIG[1])
        for i, name in ipairs(BIG) do
            local o = props:placeMoveableInternal(chr, squareAt(30 + i, 10), newItem(), name)
            props:restoreComponentsAfterPlacing(o, {})
            eq(colour(o), NONE, "fix: part " .. i .. " placed on its own after the table")
        end
        -- 讀第一格的資料時出錯：整張照原版，不能拿到前一張的
        build("IsoThumpable", BIG, { red(), blue() })
        local broken = pickUp(chr, BIG)
        broken:setSaved(saved(broken:getModData()))
        local has, asked = broken.hasModData, 0
        broken.hasModData = function(...)
            asked = asked + 1
            if asked == 1 then error("no data") end
            return has(...)
        end
        props:placeMoveable(chr, squareAt(10, 10), BIG[1])
        check(colours(BIG) == "none | none" and printCount("no data") == 1, "fix: a table whose data cannot be read gets nothing from the one before")
        -- 放下第一格的事件裡，別的 MOD 又放了另一張（另一個 props、同一個 props 都試）
        for _, reuse in ipairs({ false, true }) do
        world = {}
        local other = player()
        build("IsoThumpable", BIG, { red() })
        pickUp(other, BIG)
        build("IsoThumpable", BIG, { blue(), blue() })
        pickUp(chr, BIG)
        local placedOther
        onEvent = function(name)
            if name ~= "OnObjectAdded" or placedOther then return end
            placedOther = true
            (reuse and props or ISMoveableSpriteProps.new(BIG[1])):placeMoveable(other, squareAt(20, 10), BIG[1])
        end
        props:placeMoveable(chr, squareAt(10, 10), BIG[1])
        eq(colours(BIG), BLUE .. " | " .. BLUE, "fix: another table placed in between: this one")
        eq(colour(squareAt(20, 10).objs[1]) .. " | " .. colour(squareAt(21, 10).objs[1]), RED .. " | none", "fix: another table placed in between: that one")
        onEvent = nil
        end
        -- 放下第一格的事件裡，用同一個 props 轉另一張沒漆的
        world = {}
        build("IsoThumpable", BIG, { blue(), red() })
        pickUp(chr, BIG)
        for i, name in ipairs(TALL) do
            local sq = squareAt(20, 9 + i)
            sq.objs[1] = furniture("IsoThumpable", name, sq)
        end
        local turned
        onEvent = function(name)
            if name ~= "OnObjectAdded" or turned then return end
            turned = true
            props:rotateMoveableViaCursor(chr, squareAt(20, 10), TALL[1])
        end
        props:placeMoveable(chr, squareAt(10, 10), BIG[1])
        eq(colours(BIG), BLUE .. " | " .. RED, "fix: another table turned in between: this one")
        -- 放下的事件裡，用同一個 props 替別的家具補元件
        build("IsoThumpable", BIG, { blue(), red() })
        pickUp(chr, BIG)
        local bystander = furniture("IsoObject", CHAIR, squareAt(30, 30))
        onEvent = function(name) if name == "OnObjectAdded" then props:restoreComponentsAfterPlacing(bystander, {}) end end
        props:placeMoveable(chr, squareAt(10, 10), BIG[1])
        check(colour(bystander) == NONE and colours(BIG) == BLUE .. " | " .. RED, "fix: the colour is put on the placed part only")
        eq(colour(squareAt(20, 10).objs[1]) .. " | " .. colour(squareAt(21, 10).objs[1]), "none | none", "fix: another table turned in between: that one")
        onEvent = nil
    end)

    -- 沒上過漆的：物品與家具的資料和原版逐鍵相同，不印
    scenario(function()
        for _, class in ipairs({ "IsoThumpable", "IsoObject" }) do
            for _, names in ipairs({ { CRATE }, { SHELF }, BIG }) do
                local results = {}
                for i = 1, 2 do
                    setup(srcs, i == 2)
                    build(class, names, {})
                    local _, md = carry(names, true, { at = #names })
                    local placed, md2 = carry(names, false)
                    local after = {}
                    for j, o in ipairs(placed) do after[j] = { deepCopy(o:getModData()), o:hasModData(), colour(o) } end
                    results[i] = { md, md2, after }
                end
                check(same(results[1], results[2]) and results[2][3][1][3] == NONE, "fix: unpainted " .. class .. " " .. names[1] .. " is identical to vanilla")
                eq(printCount("MDFX_PaintedMoveGuard"), 0, "fix: unpainted furniture logs nothing")
            end
        end
    end)

    -- 更新前撿起、已經掉色的舊物品；拿材料呼叫放置的別處（ISBrushToolTileCursor.lua:17、ISBuildIsoEntity.lua:616）
    scenario(function()
        for _, names in ipairs({ { CRATE }, BIG }) do
            setup(srcs, false)
            build("IsoThumpable", names, { blue(), red() })
            local chr = player()
            pickUp(chr, names)
            reload(chr)
            loadFix()
            putDown(chr, names)
            eq(colours(names), names == BIG and "none | none" or NONE, "fix: " .. names[1] .. " that lost its colour before the update stays as it is")
        end
        for _, name in ipairs({ CRATE, SHELF, BIG[1], BIG[2] }) do
            local plank = newItem()
            plank._class = "InventoryItem"
            local o = ISMoveableSpriteProps.new(name):placeMoveableInternal(player(), squareAt(30, 30), plank, name)
            check(colour(o) == NONE and not o:hasModData(), "fix: placing " .. name .. " from a plank stays as vanilla")
        end
        eq(printCount("MDFX_PaintedMoveGuard"), 0, "fix: nothing logged for either")
    end)

    -- 附著在牆上的圖：拿到的是那面牆，牆的顏色不是它的
    scenario(function()
        setup(srcs, true)
        for _, class in ipairs({ "IsoObject", "IsoThumpable" }) do
            local wall = furniture(class, CRATE, squareAt(10, 10))
            wall:setCustomColor(blue())
            local item = ISMoveableSpriteProps.new(CHAIR):pickUpMoveableInternal(player(), squareAt(10, 10), wall, {}, CHAIR, false, true)
            check(item and item:getModData().MDFX_paint == nil, "fix: the wall's colour is not noted for what hangs on it")
        end
    end)

    -- 別的 MOD 自己處理顏色
    scenario(function()
        for _, own in ipairs({ "red", { 1, 0, 0 } }) do
            for _, case in ipairs({ { "IsoThumpable", { CRATE } }, { "IsoObject", { SHELF } }, { "IsoThumpable", BIG } }) do
                setup(srcs, true)
                build(case[1], case[2], { blue(), red() })
                local _, md = carry(case[2], true, { meanwhile = function(item) item:getModData().color = own end })
                eq(colours(case[2]), case[2] == BIG and "none | none" or NONE, "fix: another mod's own color value is left alone on " .. case[2][1])
                check(same(md.color, own), "fix: another mod's own color value is not changed")
            end
        end
        -- 家具已經有顏色，不蓋掉（先後都試）
        for _, order in ipairs({ "guard first", "guard last" }) do
            setup(srcs, order == "guard first")
            local place = ISMoveableSpriteProps.restoreComponentsAfterPlacing
            function ISMoveableSpriteProps:restoreComponentsAfterPlacing(obj, components)
                if order == "guard first" then obj:setCustomColor(red()) end
                place(self, obj, components)
                if order == "guard last" then obj:setCustomColor(red()) end
            end
            if order == "guard last" then loadFix() end
            fireBoot()
            build("IsoObject", { SHELF }, { blue() })
            carry({ SHELF }, true)
            check(colours({ SHELF }) == RED and printCount(PAINT_LINE) == 0, "fix: " .. order .. ": a colour another mod put on stays")
        end
        -- 原版收成那件之後，別的 MOD 又放了別的東西進背包（連同款的大桌也算）
        for _, extra in ipairs({ CRATE, BIG[1], false }) do
            setup(srcs, false)
            local pick = ISMoveableSpriteProps.pickUpMoveable
            local added = newItem()
            if extra then added:ReadFromWorldSprite(extra) else added._class, added.getWorldSprite = "InventoryItem", nil end
            function ISMoveableSpriteProps:pickUpMoveable(chr, sq, create)
                local items = pick(self, chr, sq, create)
                chr.inv:AddItem(added)
                return items
            end
            loadFix()
            build("IsoThumpable", BIG, { blue(), red() })
            local chr = player()
            ISMoveableSpriteProps.new(BIG[1]):pickUpMoveable(chr, squareAt(10, 10), true)
            check(#chr.inv.items == 2 and added:getModData().MDFX_paintParts == nil, "fix: another mod's item is not mistaken for the table")
            putDown(chr, BIG)
            eq(colours(BIG), BLUE .. " | " .. RED, "fix: ... and the table keeps its colours")
        end
        -- 別的 MOD 在半路用同一個 props 另外做物品：只有原版做的那件記顏色
        for _, case in ipairs({ { "pickUpMoveable", BIG[1] }, { "pickUpMoveable", BIG[2] }, { "pickUpMoveableInternal", BIG[1] },
            { "pickUpMoveableInternal", CHAIR }, { "pickUpMoveableInternal", CHAIR, "before" }, { "event", BIG[1] }, { "event", BIG[2] } }) do
            setup(srcs, false)
            local extra = {}
            if case[1] ~= "event" then
                local vanilla = ISMoveableSpriteProps[case[1]]
                ISMoveableSpriteProps[case[1]] = function(self, ...)
                    if case[3] then extra[#extra + 1] = self:instanceItem(case[2]) end
                    local r = vanilla(self, ...)
                    if not case[3] then extra[#extra + 1] = self:instanceItem(case[2]) end
                    return r
                end
            end
            loadFix()
            local props, chr = ISMoveableSpriteProps.new(BIG[1]), player()
            if case[1] == "event" then onEvent = function() extra[#extra + 1] = props:instanceItem(case[2]) end end
            build("IsoThumpable", BIG, { blue(), red() })
            props:pickUpMoveable(chr, squareAt(10, 10), true)
            local clean = #extra > 0
            for _, item in ipairs(extra) do clean = clean and item:getModData().MDFX_paint == nil and item:getModData().MDFX_paintParts == nil end
            check(clean, "fix: an extra " .. case[2] .. " made inside " .. case[1] .. " gets no colour")
            onEvent = nil
            putDown(chr, BIG)
            eq(colours(BIG), BLUE .. " | " .. RED, "fix: ... and the table keeps its colours")
        end
        -- 別的 MOD 在原版做出物品之前，用同一個 props 先撿起另一張
        setup(srcs, false)
        local pickOne, nested = ISMoveableSpriteProps.pickUpMoveableInternal, false
        function ISMoveableSpriteProps:pickUpMoveableInternal(chr, ...)
            if not nested then
                nested = true
                local sq = squareAt(20, 10)
                self:pickUpMoveableInternal(chr, sq, sq.objs[1], nil, CHAIR, true, true)
            end
            return pickOne(self, chr, ...)
        end
        loadFix()
        squareAt(20, 10).objs[1] = furniture("IsoObject", CHAIR, squareAt(20, 10))
        squareAt(20, 10).objs[1]:setCustomColor(red())
        build("IsoObject", { CHAIR }, { blue() })
        local both = player()
        ISMoveableSpriteProps.new(CHAIR):pickUpMoveable(both, squareAt(10, 10), true)
        check(both.inv.items[1]:getModData().MDFX_paint.r == 0.63 and both.inv.items[2]:getModData().MDFX_paint.r == 0.35,
            "fix: another chair picked up in between: each item has its own colour")
        -- 別的 MOD 讓其中一格不回傳暫時物品：剩下那格的顏色不能錯位
        setup(srcs, false)
        local pickPart = ISMoveableSpriteProps.pickUpMoveableInternal
        function ISMoveableSpriteProps:pickUpMoveableInternal(chr, sq, obj, spr, name, ...)
            local item = pickPart(self, chr, sq, obj, spr, name, ...)
            return name ~= BIG[1] and item or nil
        end
        loadFix()
        build("IsoObject", BIG, { nil, red() })
        carry(BIG, true)
        eq(colours(BIG), "none | " .. RED, "fix: a missing part item does not shift the colours")
    end)

    -- 多人：玩家端收到的是送出當下存得進檔的那份；設成最愛、禁止用於配方時整份寫回伺服器
    scenario(function()
        for _, class in ipairs({ "IsoThumpable", "IsoObject" }) do
            for _, names in ipairs({ { CRATE }, { SHELF }, BIG }) do
                setup(srcs, true)
                build(class, names, { blue(), red() })
                local client
                onSend = function(item) client = saved(item:getModData()) end
                carry(names, false, { at = #names, meanwhile = function(item) item:setSaved(client) end })
                eq(colours(names), names == BIG and BLUE .. " | " .. RED or BLUE, "fix: " .. class .. " " .. names[1] .. " keeps its colours when the client writes the item back")
            end
        end
    end)

    -- 身上帶著一張沒漆的大桌，原地轉另一張漆過的：身上那張不能沾到顏色
    scenario(function()
        setup(srcs, true)
        build("IsoThumpable", BIG, {})
        local chr = player()
        local carried = pickUp(chr, BIG)
        build("IsoThumpable", BIG, { blue(), red() })
        ISMoveableSpriteProps.new(TALL[1]):rotateMoveableViaCursor(chr, cells(BIG)[1], BIG[1])
        eq(colours(TALL), BLUE .. " | " .. RED, "fix: the turned table keeps its colours")
        check(#chr.inv.items == 1 and carried:getModData().MDFX_paintParts == nil, "fix: the table being carried is not touched")
    end)

    -- 不是 0～1 的四個數字：不記、不上色、不出錯
    scenario(function()
        setup(srcs, true)
        local good = { 0.1, 0.2, 0.3, 0.4 }
        for i, key in ipairs({ "r", "g", "b", "a" }) do
            for _, bad in ipairs({ -0.1, 1.5, 1 / 0, 0 / 0, "0.5", true, false }) do
                local c = { good[1], good[2], good[3], good[4] }
                c[i] = bad or nil -- false 代表缺這一個
                build("IsoObject", { SHELF }, { color(c[1], c[2], c[3], c[4]) })
                local _, md = carry({ SHELF }, false)
                check(md.MDFX_paint == nil, "fix: a bad " .. key .. " (" .. tostring(bad) .. ") is not noted")
                build("IsoObject", { SHELF }, {})
                local placed = carry({ SHELF }, false, { meanwhile = function(item)
                    item:getModData().MDFX_paint = { r = c[1], g = c[2], b = c[3], a = c[4] }
                end })
                eq(placed[1].colourSet, 0, "fix: a bad " .. key .. " (" .. tostring(bad) .. ") is not put on")
            end
        end
        build("IsoObject", { SHELF }, {})
        carry({ SHELF }, false, { meanwhile = function(item) item:getModData().MDFX_paint = true end })
        eq(colours({ SHELF }), NONE, "fix: a note that is not a table is left alone")
        eq(printCount("could not"), 0, "fix: bad values are not errors")
    end)

    -- 自己出錯：搬動照原版完成、各印一行
    scenario(function()
        setup(srcs, true)
        local function bad() return userdata("ColorInfo", { getR = function() error("no getter") end }) end
        build("IsoObject", { SHELF }, { bad() })
        carry({ SHELF }, false)
        build("IsoThumpable", { CRATE }, { bad() })
        carry({ CRATE }, false)
        check(printCount("could not note the paint colour") == 1 and printCount("no getter") == 1, "fix: a colour that cannot be read does not break the move, logged once")
        -- 大桌有一格讀不到、放下時算不出第幾格、紀錄不是表：原版還原得了的那格不能弄丟
        for _, case in ipairs({ "first part", "second part", "index", "record" }) do
            setup(srcs, true)
            build("IsoThumpable", BIG, { case == "first part" and bad() or blue(), case == "second part" and bad() or red() })
            local chr = player()
            local item = pickUp(chr, BIG, case == "first part" and 2 or 1)
            local index = sprites[BIG[1]].grid.getSpriteIndex
            if case == "index" then sprites[BIG[1]].grid.getSpriteIndex = function() error("no index") end end
            if case == "record" then item:getModData().MDFX_paintParts = true end
            local ok = pcall(putDown, chr, BIG)
            sprites[BIG[1]].grid.getSpriteIndex = index
            check(ok and colours(BIG) == (case == "first part" and RED or BLUE) .. " | none", "fix: vanilla's own colour survives when we fail: " .. case)
            check(case == "record" or printCount("could not") == 1, "fix: ... logged once: " .. case)
        end
        setup(srcs, true)
        local make = IsoObject.new
        IsoObject.new = function(...)
            local o = make(...)
            o.setCustomColor = function() error("no setter") end
            return o
        end
        for _ = 1, 2 do
            build("IsoObject", { SHELF }, { blue() })
            carry({ SHELF }, false)
        end
        check(printCount("could not put the paint back") == 1 and printCount("no setter") == 1, "fix: failing to put the paint back does not break the move, logged once")
    end)

    -- 原函式的參數、回傳值與錯誤
    scenario(function()
        for _, name in ipairs(FUNCTIONS) do
            setup(srcs, false)
            local saw, count, give
            ISMoveableSpriteProps[name] = function(...)
                saw, count = { ... }, select("#", ...)
                if saw[2] == "boom" then error("boom") end
                return give()
            end
            loadFix()
            local props, item = ISMoveableSpriteProps.new(SHELF), newItem()
            give = function() return item, nil, 9, nil end
            local got = { n = select("#", props[name](props, 1, 2, 3, nil, SHELF, 7, nil)), props[name](props, 1, 2, 3, nil, SHELF, 7, nil) }
            check(saw[1] == props and saw[2] == 1 and saw[3] == 2 and saw[4] == 3 and saw[5] == nil and saw[6] == SHELF and saw[7] == 7 and count == 8,
                "fix: " .. name .. " passes every argument through")
            check(got[1] == item and got[3] == 9 and got.n == 4, "fix: " .. name .. " passes the return values through")
            if name == "pickUpMoveable" or name == "placeMoveable" then -- Kahlua 不會把沒傳到的 _forceAllow 補成 nil
                props[name](props, 1, 2, 3)
                check(count == 5 and saw[5] == nil, "fix: " .. name .. " hands on a nil for the argument vanilla leaves out")
            end
            give = function() end
            check(select("#", props[name](props, 1, 2, item, nil, SHELF)) == 0, "fix: " .. name .. " returning nothing stays that way")
            local ok, err = pcall(props[name], props, "boom", 2, item, SHELF, SHELF)
            check(not ok and string.find(tostring(err), "boom", 1, true) ~= nil, "fix: an error from the original " .. name .. " is not swallowed")
        end
        setup(srcs, true)
        build("IsoObject", { SHELF }, { blue() })
        local props, chr = ISMoveableSpriteProps.new(SHELF), player()
        check(type(props:pickUpMoveable(chr, squareAt(10, 10), true)) == "table", "fix: picking up returns what vanilla returns")
        check(props:placeMoveableInternal(chr, squareAt(10, 10), chr.inv.items[1], SHELF) == squareAt(10, 10).objs[1], "fix: placing returns the furniture")
        check(ISMoveableSpriteProps.new(BIG[1]):pickUpMoveable(chr, squareAt(50, 50), true) == nil and printCount("could not") == 0,
            "fix: nothing to pick up is no error")
    end)

    -- 安裝：形狀不符、重複載入、後載 MOD 替換
    scenario(function()
        for _, missing in ipairs({ "table", table.unpack(FUNCTIONS) }) do
            setup(srcs, false)
            local before = {}
            if missing == "table" then ISMoveableSpriteProps = nil else ISMoveableSpriteProps[missing] = nil end
            for _, name in ipairs(FUNCTIONS) do before[name] = ISMoveableSpriteProps and ISMoveableSpriteProps[name] end
            local ok = pcall(loadFix)
            ok = pcall(fireBoot) and ok
            local untouched = true
            for _, name in ipairs(FUNCTIONS) do untouched = untouched and (ISMoveableSpriteProps and ISMoveableSpriteProps[name]) == before[name] end
            check(ok and untouched and printCount("MDFX_PaintedMoveGuard NOT installed") == 1, "shape changed (" .. missing .. "): one line, nothing wrapped, no error")
        end
        -- 裝好之後才少一支：剩下的也停，不能記了卻放不回去；補回來就恢復
        setup(srcs, true)
        local restore = ISMoveableSpriteProps.restoreComponentsAfterPlacing
        ISMoveableSpriteProps.restoreComponentsAfterPlacing = nil
        fireBoot()
        build("IsoObject", { SHELF }, { blue() })
        local chr = player()
        check(not pickUp(chr, { SHELF }):hasModData() and printCount("NOT installed") == 1, "a function that goes missing later turns the rest off")
        ISMoveableSpriteProps.restoreComponentsAfterPlacing = restore
        fireBoot()
        build("IsoObject", { SHELF }, { blue() })
        carry({ SHELF }, true)
        eq(colours({ SHELF }), BLUE, "... and back on when it returns")
    end)
    scenario(function()
        setup(srcs, true)
        local wrapped = {}
        for _, name in ipairs(FUNCTIONS) do wrapped[name] = ISMoveableSpriteProps[name] end
        loadFix()
        fireBoot()
        for _, name in ipairs(FUNCTIONS) do check(ISMoveableSpriteProps[name] == wrapped[name], "loading twice does not stack a second wrapper: " .. name) end
    end)
    scenario(function()
        for _, name in ipairs(FUNCTIONS) do
            setup(srcs, false)
            local vanilla = ISMoveableSpriteProps[name]
            loadFix()
            ISMoveableSpriteProps[name] = vanilla
            build("IsoObject", BIG, { blue(), red() })
            carry(BIG, true)
            check(colours(BIG) ~= BLUE .. " | " .. RED, "a later mod replacing " .. name .. " removes the guard")
            fireBoot()
            build("IsoObject", BIG, { blue(), red() })
            carry(BIG, true)
            eq(colours(BIG), BLUE .. " | " .. RED, "OnGameBoot wraps the replacement again: " .. name)
        end
    end)
    -- 別的 MOD 包在中間、OnGameBoot 又在外面包一層：裡面那層只轉呼叫
    scenario(function()
        setup(srcs, true)
        for _, name in ipairs(FUNCTIONS) do
            local inner = ISMoveableSpriteProps[name]
            ISMoveableSpriteProps[name] = function(...) return inner(...) end
        end
        fireBoot()
        local reads, c = 0, nil
        c = userdata("ColorInfo", { getR = function() reads = reads + 1 return 0.35 end, getG = function() return 0.36 end,
            getB = function() return 0.8 end, getA = function() return 0.9 end })
        build("IsoObject", { SHELF }, { c })
        carry({ SHELF }, true)
        check(colours({ SHELF }) == BLUE and reads == 1, "fix: with another mod's wrapper in between the work is done once")
        build("IsoThumpable", BIG, { blue(), red() })
        carry(BIG, true)
        eq(colours(BIG), BLUE .. " | " .. RED, "fix: ... also for the big table")
    end)

    -- 官方改存成存得進檔的形式：不介入
    scenario(function()
        local patched = srcs.vanilla
        for _, edit in ipairs({
            { "_table.color = _object:getCustomColor()",
                "local c = _object:getCustomColor(); _table.color = c and { c:getR(), c:getG(), c:getB(), c:getA() } or nil" },
            { 'if type(modData.color) == "userdata" then', 'if type(modData.color) == "table" then' },
            { "obj:setCustomColor(modData.color);", "obj:setCustomColor(modData.color[1], modData.color[2], modData.color[3], modData.color[4]);" },
        }) do
            local s, e = string.find(patched, edit[1], 1, true)
            check(s ~= nil and not string.find(patched, edit[1], e + 1, true), "retire: vanilla colour line found once: " .. edit[1])
            patched = string.sub(patched, 1, s - 1) .. edit[2] .. string.sub(patched, e + 1)
        end
        setup(srcs, true, patched)
        build("IsoThumpable", { CRATE }, { blue() })
        carry({ CRATE }, true)
        check(colours({ CRATE }) == BLUE and printCount("MDFX_PaintedMoveGuard") == 0, "retire: with vanilla saving the colour the fix puts nothing on")
    end)

    return checks, failures
end

-- ── 突變 ───────────────────────────────────────────────────────────
local MUTANTS = {
    { "nothing noted", "if item then attempt(NOTE, note, props, item, spriteName) end", "" },
    { "nothing worked out when placing", "paint = attempt(PUT, paintFor, self, item, spriteName)", "" },
    { "nothing put back", "attempt(PUT, putBack, props, object, step.paint)", "" },
    { "wall behind an attached sprite", "object = sprInstance == nil and object or nil", "object = object" },
    { "any item made meanwhile is noted", "object and step.name == spriteName", "object" },
    { "the piece can be noted twice", "        step.object = nil\n", "" },
    { "the whole can be noted twice", "        step.collected = nil\n", "" },
    { "inner steps see the outer pickup", 'self.MDFX_step = { object = sprInstance', 'outer = nil self.MDFX_step = { object = sprInstance' },
    { "outer step not put back", "    props.MDFX_step = outer\n", "" },
    { "outer step cleared instead", "    props.MDFX_step = outer\n", "    props.MDFX_step = nil\n" },
    { "outer list stays visible while placing", "self.MDFX_step = { paint = attempt(PUT, paintFor, self, item, spriteName) }",
        "self.MDFX_step = { paint = attempt(PUT, paintFor, self, item, spriteName), placing = outer and outer.placing, parts = outer and outer.parts }" },
    { "colour can be put on twice", "        step.paint = nil\n", "" },
    { "a part that cannot be read is skipped", "if whole then whole.collected = nil end", "" },
    { "the list is lost after an unpainted part", "        if whole then whole.collected = parts end\n", "        if whole and c then whole.collected = parts end\n" },
    { "vanilla's colour taken off before our own reads", "        local cell = cellOf(spriteName)\n", "        if record.MDFX_paintParts then record.color = nil end\n        local cell = cellOf(spriteName)\n" },
    { "a list that is not a table", 'type(record.MDFX_paintParts) == "table"', "record.MDFX_paintParts" },
    { "red and blue swapped", "r = c:getR(), g = c:getG(), b = c:getB()", "r = c:getB(), g = c:getG(), b = c:getR()" },
    { "alpha forced to 1", "a = c:getA()", "a = 1" },
    { "bad values noted", "            if not isPaint(paint) then return end\n", "" },
    { "bad values put on", "if not isPaint(paint) or", "if paint == nil or" },
    { "any type counts as a value", 'type(v) == "number" and v >= 0', "v and v >= 0" },
    { "negative values allowed", "v >= 0 and ", "" },
    { "values over 1 allowed", " and v <= 1", "" },
    { "alpha not checked", '{ "r", "g", "b", "a" }', '{ "r", "g", "b" }' },
    { "note not checked to be a table", 'if type(t) ~= "table" then return false end', "" },
    { "parts not collected", "parts[cellOf(spriteName)] = paint", "" },
    { "parts in the order they come", "parts[cellOf(spriteName)] = paint", "parts[#parts + 1] = paint" },
    { "unpainted tables get a list", "elseif step.painted and step.collected then", "elseif step.collected then" },
    { "whole never noted", "item:getModData().MDFX_paintParts = step.collected", "" },
    { "colour of the clicked part kept", "            record.color = nil\n", "" },
    { "another mod's color ignored", 'if record.color ~= nil and not instanceof(record.color, "ColorInfo") then return end', "" },
    { "every part gets the first colour", "return placing.parts[cell] end", "return placing.parts[0] end" },
    { "old records count as the colour", "return record.MDFX_paint\n",
        "return record.MDFX_paint or type(record.modData) == \"table\" and record.modData.MDFX_paint or nil\n" },
    { "a colour already on the furniture ignored", " or object:getCustomColor() ~= nil then return end", " then return end" },
    { "log every repaint", "warnedPainted = true", "" },
    { "log nothing", "if not warnedPainted then", "if false then" },
    { "own errors break the move", "local ok, result = pcall(step, a, b, c)", "local ok, result = true, step(a, b, c)" },
    { "own errors not logged", "if not warned[message] then", "if false then" },
    { "log every own error", "warned[message] = true", "" },
    { "return values lost", "    props.MDFX_step = outer\n    return ...\n", "    props.MDFX_step = outer\n    return (...)\n" },
    { "return values lost after placing", "        step.paint = nil\n    end\n    return ...\n", "        step.paint = nil\n    end\n    return (...)\n" },
    { "return values lost after making the item", "item, spriteName) end\n    return ...\n", "item, spriteName) end\n    return (...)\n" },
    { "the argument vanilla leaves out not filled in", "third, forceAllow, select(5, ...))", "select(3, ...))" },
    { "further arguments lost", ", select(5, ...))", ")" },
    { "no shape check", 'if type(props) ~= "table" or type(props[name]) ~= "function" then', "if false then" },
    { "log NOT installed every time", "warned.install = true", "" },
    { "installed by halves", "            return\n        end\n    end\n    for name, around in pairs(AROUND) do wrap(props, name, around) end",
        "        end\n    end\n    for name, around in pairs(AROUND) do if props and props[name] then wrap(props, name, around) end end" },
    { "the rest keeps working by halves", "if not active or ", "if " },
    { "never back on", "    active = false\n", "    active = false install = function() end\n" },
    { "no sentinel check", "if props[marker] == props[name] then return end", "" },
    { "steps run in the inner wrapper too", " or props[marker] ~= wrapper then", " then" },
    { "sentinel never stored", "props[marker] = wrapper", "" },
    { "wrapper never installed", "props[name] = wrapper", "" },
    { "no OnGameBoot re-check", "Events.OnGameBoot.Add(install)", "" },
}

local function mutate(src, from, to)
    local s, e = string.find(src, from, 1, true)
    assert(s, "mutant target not found: " .. from)
    assert(not string.find(src, from, e + 1, true), "mutant target not unique: " .. from)
    return string.sub(src, 1, s - 1) .. to .. string.sub(src, e + 1)
end

local checks, failures = runAll(SOURCES, false)
print = realPrint
print(string.format("MDFX_PaintedMoveGuard: %d checks, %d failed", checks, failures))
if failures > 0 then os.exit(1) end

if arg[1] == "--mutants" then
    local survived = 0
    for _, m in ipairs(MUTANTS) do
        local _, failed = runAll({ vanilla = SOURCES.vanilla, fix = mutate(SOURCES.fix, m[2], m[3]) }, true)
        print = realPrint
        if failed == 0 then
            survived = survived + 1
            print("SURVIVED " .. m[1])
        end
    end
    -- 沒有突變的再跑一次：前面的轉紅是突變造成的，不是環境跑壞了
    local _, failed = runAll(SOURCES, true)
    print = realPrint
    print(string.format("mutants: %d, survived %d, unmutated rerun %d failed", #MUTANTS, survived, failed))
    if survived > 0 or failed > 0 then os.exit(1) end
end
