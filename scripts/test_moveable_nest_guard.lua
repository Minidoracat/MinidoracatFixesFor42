-- MDFX_MoveableNestGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_moveable_nest_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/Moveables/ISMoveableSpriteProps.lua（PZ_HOME 可改安裝目錄），撿起與放下全部由原版
-- pickUpMoveable、placeMoveable 做；Java 端用 Lua 照形狀模擬：圖塊屬性、格子、角色背包、物品、IsoThumpable。
-- 驗證：
--   * 對照組（不載補丁）：同一件家具每搬一次就多一層舊紀錄
--   * 修正組：搬 20 次始終不超過 2 層；名稱、耐久、鎖頭、密碼、顏色、燈、別的 MOD 的資料，每一次都和原版相同
--   * 已經包了 30 層的家具，下一次搬就回到 2 層以內；第一次搬之前的資料一直留在最裡面那份
--   * 牆類家具（原版放下時不攤回）每一次原版讀得到的資料相同
--   * 別的 MOD 自己叫 modData 的鍵不動；別的 MOD 也包同一個函式時，誰先誰後結果相同
--   * 物品最上層有 movableData 時（原版放下走另一條路）和原版相同
--   * 撿起時不改世界上的家具；原函式的錯誤原樣外洩；自己出錯時搬動照原版完成；診斷行恰一次
--   * 形狀不符印 NOT installed；重複載入不疊；後載 MOD 替換後 OnGameBoot 再包一層
--   * 官方修好時補丁不介入
-- 上過漆的家具（存檔照 KahluaTableImpl.canSave：只留字串、數字、布林與表）：
--   * 對照組：同場次放下顏色還在；存檔重讀後放下，顏色不見
--   * 修正組：存檔重讀後放下，四個色值都和漆的時候一樣；同場次由原版自己還原，補丁不介入
--   * 沒上過漆的、以前已經掉色的、別的 MOD 自己寫 color 或自己上色的，都和沒裝時一樣
--   * 重漆或清掉顏色後再搬，不會跑回舊的顏色
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"
local VANILLA = PZ_HOME .. "/media/lua/shared/Moveables/ISMoveableSpriteProps.lua"
local FIX = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/shared/Fixes/MDFX_MoveableNestGuard.lua"
local TRIPS = 20

local realPrint = print

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = { vanilla = readFile(VANILLA), fix = readFile(FIX) }
local VANILLA_SAVE = "_table.modData = copyTable(_object:getModData())"

-- ── 假 Java 端 ─────────────────────────────────────────────────────
local prints, bootHandlers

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
local COLOR = color(0.1, 0.2, 0.3, 0.4)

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

-- 補丁自己加的欄位（最上層與每一層舊紀錄）拿掉，其餘和原版逐鍵比
local function withoutPaint(md)
    md = deepCopy(md)
    local layer = md
    while type(layer) == "table" do layer.MDFX_paint, layer = nil, layer.modData end
    return md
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
        getSpriteGrid = function() end, getType = function() return "none" end }
    return sprites[name]
end

local function withModData(o)
    local md
    function o:hasModData() return md ~= nil and next(md) ~= nil end
    function o:getModData() md = md or {}; return md end
    return o
end

-- get／set 照原版 Lua 呼叫的名字
local function thumpable(spr)
    local f = { name = nil, health = 500, maxHealth = 500, thumpSound = "ZombieThumpGeneric", keyId = -1, code = 0, life = 0, fuel = nil }
    local o = withModData({ _class = "IsoThumpable", fields = f })
    local function field(key, get, set)
        o[get] = function() return f[key] end
        if set then o[set] = function(_, v) f[key] = v end end
    end
    field("name", "getName", "setName")
    field("health", "getHealth", "setHealth")
    field("maxHealth", "getMaxHealth", "setMaxHealth")
    field("thumpSound", "getThumpSound", "setThumpSound")
    field("color", "getCustomColor")
    o.colourSet = 0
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
    field("canLock", "canBeLockByPadlock", "setCanBeLockByPadlock")
    field("locked", "isLockedByPadlock", "setLockedByPadlock")
    field("keyId", "getKeyId", "setKeyId")
    field("code", "getLockedByCode", "setLockedByCode")
    field("life", "getLifeLeft", "setLifeLeft")
    field("fuel", "getLightSourceFuel")
    function o:getLightSourceRadius() return f.radius or 0 end
    function o:getLightSourceXOffset() return f.lx end
    function o:getLightSourceYOffset() return f.ly end
    function o:createLightSource(radius, x, y, _, _, fuel) f.radius, f.lx, f.ly, f.fuel = radius, x, y, fuel end
    function o:setHaveFuel(v) f.haveFuel = v end
    function o:getSprite() return spr end
    function o:getProperties() return spr:getProperties() end
    function o:getContainerCount() return 0 end
    for _, k in ipairs({ "setThumpDmg", "setIsThumpable", "setBlockAllTheSquare", "setCanPassThrough", "setHoppable", "setBreakSound",
        "afterRotated", "createContainersFromSpriteProperties" }) do o[k] = function() end end
    return o
end

local function square()
    local objs = {}
    local objects = list(objs)
    local sq = { _class = "IsoGridSquare", objs = objs }
    function sq:getObjects() return objects end
    function sq:getCountertopObject() end
    function sq:has() return false end
    function sq:RecalcProperties() end
    function sq:RecalcAllWithNeighbours() end
    function sq:transmitRemoveItemFromSquare(o)
        for i = 1, #objs do if objs[i] == o then table.remove(objs, i) return end end
    end
    function sq:AddSpecialObject(o) objs[#objs + 1] = o end
    return sq
end

local function player()
    local items = {}
    local inv = { items = items, getItems = function() return list(items) end }
    function inv:AddItem(item) items[#items + 1] = item end
    function inv:Remove(item) for i = 1, #items do if items[i] == item then table.remove(items, i) return end end end
    return { _class = "IsoGameCharacter", inv = inv, getInventory = function() return inv end,
        getPrimaryHandItem = function() end, getSecondaryHandItem = function() end }
end

-- 重設全域、載原版（vanillaSrc 可換成改過的），再視需要載補丁
local function setup(srcs, withFix, vanillaSrc)
    prints, bootHandlers = {}, {}
    print = function(...)
        local t = {}
        for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
        prints[#prints + 1] = table.concat(t, " ")
    end
    local names = setmetatable({}, { __index = function(_, k) return k end })
    IsoFlagType, IsoPropertyType, IsoObjectType, ComponentType = names, names, names, names
    IsoGridSquare = { ignoreBlockingSprites = { add = function() end } }
    IsoGenerator = { updateGenerator = function() end }
    IsoThumpable = { new = function(_, _, name) return thumpable(sprites[name]) end, GetBreakFurnitureSound = function() end }
    GameEntityFactory = { TransferComponents = function() end, CreateIsoEntityFromCellLoading = function() end }
    ISMoveableCursor = { clearCacheForAllPlayers = function() end }
    ISMoveableDefinitions = { cheat = false, getInstance = function() return { getHealthDefinition = function() return 1 end } end }
    luautils = { stringStarts = function(s, p) return string.sub(s, 1, #p) == p end }
    getCore = function() return { getGoodHighlitedColor = function() end, getBadHighlitedColor = function() end } end
    getCell, isClient, isServer, triggerEvent, sendAddItemToContainer, sendRemoveItemFromContainer =
        function() end, function() end, function() end, function() end, function() end, function() end
    getTileOverlays = function() return { fixTableTopOverlays = function() end } end
    getSprite = function(name) return sprites[name] end
    copyTable = deepCopy
    instanceof = function(o, class) return (type(o) == "table" and o._class or o ~= nil and classOf[o]) == class end
    instanceItem = function()
        local item, world = withModData({ _class = "Moveable" }), nil
        function item:ReadFromWorldSprite(name) world = name; return true end
        function item:getWorldSprite() return world end
        function item:setActualWeight() end
        function item:getConditionMax() return 0 end
        function item:hasComponents() return false end
        return item
    end
    Events = { OnGameBoot = { Add = function(f) bootHandlers[#bootHandlers + 1] = f end }, OnDynamicMovableRecipe = { Add = function() end } }
    ISMoveableSpriteProps, ISThumpableSpriteProps = nil, nil
    assert(load(vanillaSrc or srcs.vanilla, "=ISMoveableSpriteProps.lua"))()
    ISMoveableSpriteProps.getTopTable = function() end -- 沒有放在桌上
    ISMoveableSpriteProps.canPlaceMoveableInternal = function() return true end -- 能不能放不在這支測試的範圍
    if withFix then assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))() end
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

local crateSprite = sprite("carpentry_01_16", { IsMoveAble = "", MoveType = "Object", PickUpWeight = "200", solidtrans = "" })
local paintedSprite = sprite("carpentry_02_104", { IsMoveAble = "", MoveType = "Object", PickUpWeight = "200", solidtrans = "" }) -- 二級木箱上漆後換的圖塊（ISPaintAction.lua:40-42）
local wallSprite = sprite("walls_test_01_1", { IsMoveAble = "", MoveType = "WallObject", PickUpWeight = "50", WallN = "" })

-- 鎖頭、密碼、燈、自訂名稱與別的 MOD 的資料都有的一件家具
local function furniture(spr)
    local o = thumpable(spr)
    local f = o.fields
    f.name, f.health, f.maxHealth, f.thumpSound, f.color = "Tool crate", 321, 640, "ZombieThumpWood", COLOR
    f.canLock, f.locked, f.keyId, f.code = true, true, 4711, 305
    f.radius, f.lx, f.ly, f.life, f.fuel = 10, 5, 5, 0.75, "Base.Battery"
    local md = o:getModData()
    md.crate_customContainerName = "Tool crate"
    md.need_Base_Plank = 3
    md.SomeMod = { owner = "x", list = { 1, 2, 3 } }
    md.movableData = { Machinery = { parts = { blade = { condition = 80 } } } }
    return o
end

local function layers(md)
    local n = 0
    while type(md.modData) == "table" do n, md = n + 1, md.modData end
    return n
end

-- 原版讀得到的：家具本身的欄位、最上層的資料、第一層紀錄的資料
local function readable(o)
    local top = withoutPaint(o:getModData())
    local record = top.modData
    top.modData = nil
    if record then record.modData = nil end
    return { fields = o.fields, top = top, record = record }
end

-- 用原版的撿起、放下搬一個來回；回傳放好的家具與中間那件物品的資料。carried(item)：拿在手上時別的 MOD 做的事
local function trip(spr, sq, chr, carried)
    ISMoveableSpriteProps.new(spr):pickUpMoveable(chr, sq, true, true)
    assert(#sq.objs == 0 and #chr.inv.items == 1, "vanilla did not pick the furniture up")
    if carried then carried(chr.inv.items[1]) end
    local itemData = deepCopy(chr.inv.items[1]:getModData())
    ISMoveableSpriteProps.new(spr):placeMoveable(chr, sq, spr:getName(), true)
    assert(#sq.objs == 1 and #chr.inv.items == 0, "vanilla did not put the furniture down")
    return sq.objs[1], itemData
end

-- 搬 n 個來回，回傳每一次放好後原版讀得到的、家具與物品的最多層數、最後那件
local function haul(o, spr, n, carried)
    local sq, chr = square(), player()
    sq.objs[1] = o
    local seen, most, itemData = {}, 0, nil
    for i = 1, n do
        o, itemData = trip(spr, sq, chr, carried)
        seen[i] = deepCopy(readable(o))
        most = math.max(most, layers(o:getModData()), layers(itemData))
    end
    return seen, most, o
end

-- ── 檢查 ───────────────────────────────────────────────────────────
local function runAll(srcs, quiet)
    local checks, failures = 0, 0
    local function check(cond, label)
        checks = checks + 1
        if not cond then
            failures = failures + 1
            if not quiet then realPrint("FAIL " .. label) end
        end
    end
    local function scenario(fn)
        local ok, err = pcall(fn)
        check(ok, "scenario threw: " .. tostring(err))
    end

    for _, case in ipairs({ { crateSprite, "crate" }, { wallSprite, "wall furniture" } }) do
        local spr, name = case[1], case[2]
        scenario(function()
            setup(srcs, false)
            local vanillaSeen, vanillaMost, last = haul(furniture(spr), spr, TRIPS)
            check(vanillaMost == TRIPS and layers(last:getModData()) == TRIPS, "control: " .. name .. " gains one layer per trip")

            setup(srcs, true)
            local seen, most, last = haul(furniture(spr), spr, TRIPS)
            check(most <= 2, "fix: " .. name .. " never has more than 2 layers, got " .. most)
            check(same(last:getModData().modData.modData, furniture(spr):getModData()), "fix: " .. name .. " still carries what it had before the first move")
            for i = 1, TRIPS do
                check(same(seen[i], vanillaSeen[i]), "fix: " .. name .. " trip " .. i .. " keeps everything vanilla reads")
            end
            check(printCount("MDFX_MoveableNestGuard: dropped the leftover records of earlier moves from " .. spr:getName()) == 1
                and printCount("MDFX_MoveableNestGuard") == 1, "fix: " .. name .. " logs exactly one line")
        end)
    end

    -- 搬前搬後：家具本身的狀態與別的 MOD 的資料（不是只和原版比）
    scenario(function()
        setup(srcs, true)
        local before = furniture(crateSprite)
        local fields, md = deepCopy(before.fields), deepCopy(before:getModData())
        local _, _, after = haul(before, crateSprite, TRIPS)
        after.fields.haveFuel = nil
        check(same(after.fields, fields), "fix: name, health, padlock, code, colour and light are unchanged after all trips")
        for k, v in pairs(md) do check(same(after:getModData()[k], v), "fix: furniture data " .. k .. " is unchanged after all trips") end
    end)

    -- 已經包了很多層的家具
    scenario(function()
        setup(srcs, false)
        local _, _, old = haul(furniture(crateSprite), crateSprite, 30)
        check(layers(old:getModData()) == 30, "control: 30 layers to start with")
        local was = deepCopy(readable(old))
        assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
        local seen, most = haul(old, crateSprite, 5)
        check(most <= 2, "fix: 30 layers are gone after the next move, got " .. most)
        check(same(seen[5].fields, was.fields) and same(seen[5].top, was.top), "fix: nothing else changed on the 30-layer crate")
    end)

    -- 前兩次搬動沒有舊紀錄可拿：和原版逐鍵相同（含所有層），不印
    scenario(function()
        setup(srcs, false)
        local _, _, vanillaLast = haul(furniture(crateSprite), crateSprite, 2)
        setup(srcs, true)
        local _, _, last = haul(furniture(crateSprite), crateSprite, 2)
        check(same(withoutPaint(last:getModData()), vanillaLast:getModData()), "fix: the first two trips are identical to vanilla in every layer")
        check(printCount("MDFX_MoveableNestGuard") == 0, "fix: nothing logged when there is nothing to drop")
    end)

    -- 物品最上層有 movableData 時，原版放下只攤回紀錄那份、不抄整份（:2427-2431）：搬過 6 次的家具接著這樣搬。
    -- 家具上剩下的那份紀錄不是前一次的（原版），而是最早那份；最上層的資料相同
    scenario(function()
        local function carried(item) item:getModData().movableData = { Machinery = { parts = { blade = { condition = 41 } } } } end
        local results = {}
        for i = 1, 2 do
            setup(srcs, i == 2)
            local _, _, o = haul(furniture(crateSprite), crateSprite, 6)
            local seen, most, last = haul(o, crateSprite, 4, carried)
            for _, s in ipairs(seen) do s.record = nil end
            check(seen[4].top.movableData.Machinery.parts.blade.condition == 41, "control: the carried movableData reached the furniture")
            if i == 2 then
                check(most <= 2, "fix: item with movableData: never more than 2 layers, got " .. most)
                check(same(last:getModData().modData, furniture(crateSprite):getModData()), "fix: item with movableData: the record left is the oldest one")
            end
            results[i] = seen
        end
        check(same(results[1], results[2]), "fix: item with movableData: furniture and its top data are the same as vanilla")
    end)

    -- 只拿原版寫的、裡面還包著一份的紀錄；撿起時不改世界上的家具
    scenario(function()
        setup(srcs, true)
        local FIRST = { crate = 1, SomeMod = { x = 1 } }
        local RECORD = { name = "", health = 5, maxHealth = 9, modData = { name = "b", health = 6, maxHealth = 9, modData = FIRST } }
        local function save(md)
            local o, t = thumpable(crateSprite), {}
            for k, v in pairs(md) do o:getModData()[k] = v end
            local world = deepCopy(o:getModData())
            ISMoveableSpriteProps.new(crateSprite):saveThumpableParameters(t, o)
            check(same(o:getModData(), world), "fix: the furniture in the world is not touched")
            return t.modData
        end
        local moved = { name = "a", health = 5, maxHealth = 9, modData = deepCopy(RECORD), keep = 1 }
        local saved = save(moved)
        check(same(saved.modData, FIRST) and saved.keep == 1 and saved.name == "a", "fix: only the records in between are dropped")
        check(same(save({ modData = deepCopy(RECORD) }).modData, RECORD), "fix: a mod's own modData on never-moved furniture stays")
        for _, key in ipairs({ "name", "health", "maxHealth" }) do
            local other = deepCopy(moved)
            other.modData[key] = nil
            check(same(save(other).modData, other.modData), "fix: a table without " .. key .. " is not a vanilla record and stays")
            other.modData[key] = key == "name" and 5 or "5"
            check(same(save(other).modData, other.modData), "fix: a table with a different kind of " .. key .. " is not a vanilla record and stays")
        end
        local motor = { name = "a", health = 5, maxHealth = 9, modData = { name = "motor", health = 7, maxHealth = 10, serial = "A" } }
        check(same(save(motor), motor), "fix: a mod's own table that looks like a vanilla record stays")
        local text = deepCopy(moved)
        text.modData = "text"
        check(save(text).modData == "text", "fix: a mod's non-table modData stays")
        text.modData = { name = "b", health = 6, maxHealth = 9, modData = "text" }
        check(same(save(text).modData, text.modData), "fix: a record holding a mod's non-table modData stays")
    end)

    -- 沒有 modData 的家具
    scenario(function()
        setup(srcs, true)
        local t = {}
        ISMoveableSpriteProps.new(crateSprite):saveThumpableParameters(t, thumpable(crateSprite))
        check(t.modData == nil and t.maxHealth == 500, "fix: furniture without data is saved as vanilla does")
    end)

    -- 別的 MOD 也包同一個函式（照 KnoxPass：改物品紀錄的耐久、拿掉自己的鍵），先後都試
    scenario(function()
        local function other()
            local save = ISMoveableSpriteProps.saveThumpableParameters
            function ISMoveableSpriteProps:saveThumpableParameters(t, obj)
                save(self, t, obj)
                t.health = 100
                if type(t.modData) == "table" then t.modData.OtherMod = nil end
            end
        end
        local results = {}
        for i, order in ipairs({ "vanilla", "guard first", "guard last" }) do
            setup(srcs, order == "guard first")
            other()
            if order == "guard last" then assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))() end
            fireBoot()
            local o = furniture(crateSprite)
            o:getModData().OtherMod = 1
            local seen, most = haul(o, crateSprite, 6)
            results[i] = seen
            if i > 1 then
                check(most <= 2, "fix: " .. order .. ": never more than 2 layers with another wrapper")
                check(same(seen, results[1]), "fix: " .. order .. ": same result as vanilla with the other wrapper")
                check(printCount("MDFX_MoveableNestGuard") == 1, "fix: " .. order .. ": one line")
            end
        end
    end)

    -- 原函式的錯誤與回傳值
    scenario(function()
        setup(srcs, false)
        local saw
        ISMoveableSpriteProps.saveThumpableParameters = function(self, t, o)
            if o == "boom" then error("boom") end
            saw = { self, t, o }
            return "value"
        end
        assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
        local t = {}
        check(ISMoveableSpriteProps.saveThumpableParameters("s", t, "o") == "value" and saw[1] == "s" and saw[2] == t and saw[3] == "o",
            "fix: arguments and return value are passed through")
        local ok, err = pcall(ISMoveableSpriteProps.saveThumpableParameters, "s", t, "boom")
        check(not ok and string.find(tostring(err), "boom", 1, true) ~= nil, "fix: an error from the original is not swallowed")
    end)

    -- 自己那段出錯：搬動照原版完成、印一行
    scenario(function()
        setup(srcs, false)
        ISMoveableSpriteProps.saveThumpableParameters = function(_, t)
            t.modData = setmetatable({}, { __index = function() error("strict") end })
            return "value"
        end
        assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
        for _ = 1, 2 do
            local t = { color = COLOR }
            local ok, value = pcall(ISMoveableSpriteProps.saveThumpableParameters, crateSprite, t, "o")
            check(ok and value == "value", "fix: an error in the guard does not break the move")
            check(t.MDFX_paint and t.MDFX_paint.r == 0.1, "fix: an error in one step does not stop the paint colour from being noted")
        end
        check(printCount("could not check the saved furniture data") == 1 and printCount("strict") == 1, "fix: that error is logged once")
    end)

    -- 安裝：形狀不符、重複載入、後載 MOD 替換
    scenario(function()
        for _, case in ipairs({ { 2, function() ISMoveableSpriteProps = nil end },
            { 1, function() ISMoveableSpriteProps.saveThumpableParameters = nil end },
            { 1, function() ISMoveableSpriteProps.restoreThumpableParameters = nil end } }) do
            setup(srcs, false)
            case[2]()
            local ok = pcall(function() assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))() end)
            ok = pcall(fireBoot) and ok
            check(ok and printCount("MDFX_MoveableNestGuard NOT installed") == case[1], "shape changed: NOT installed once per function, no error")
        end
        local function record(inner) return { name = "", health = 1, maxHealth = 1, modData = inner } end
        local t, o = {}, furniture(crateSprite)
        for k, v in pairs(record(record({ first = true }))) do o:getModData()[k] = v end
        ISMoveableSpriteProps.new(crateSprite):saveThumpableParameters(t, o)
        check(layers(t) == 2 and t.modData.modData.first, "shape changed: without restore the leftover records are still dropped")
    end)
    scenario(function()
        setup(srcs, true)
        local save, restore = ISMoveableSpriteProps.saveThumpableParameters, ISMoveableSpriteProps.restoreThumpableParameters
        assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
        fireBoot()
        check(ISMoveableSpriteProps.saveThumpableParameters == save and ISMoveableSpriteProps.restoreThumpableParameters == restore,
            "loading twice does not stack a second wrapper")
    end)
    scenario(function()
        setup(srcs, false)
        local vanilla = ISMoveableSpriteProps.saveThumpableParameters
        assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
        ISMoveableSpriteProps.saveThumpableParameters = vanilla
        local _, most = haul(furniture(crateSprite), crateSprite, 5)
        check(most == 5, "a later mod replacing the function removes the guard")
        fireBoot()
        _, most = haul(furniture(crateSprite), crateSprite, 5)
        check(most <= 2, "OnGameBoot wraps the replacement again")
    end)

    -- 官方修好時不介入
    scenario(function()
        local s, e = string.find(srcs.vanilla, VANILLA_SAVE, 1, true)
        check(s ~= nil and not string.find(srcs.vanilla, VANILLA_SAVE, e + 1, true), "retire: the vanilla copy line was found once")
        local patched = string.sub(srcs.vanilla, 1, e) .. "; _table.modData.modData = nil" .. string.sub(srcs.vanilla, e + 1)
        setup(srcs, true, patched)
        local _, most = haul(furniture(crateSprite), crateSprite, TRIPS)
        check(most <= 2 and printCount("MDFX_MoveableNestGuard") == 0, "retire: with vanilla fixed the guard stays out")
    end)

    -- ── 上過漆的家具 ────────────────────────────────────────────────
    local function painted(c)
        local o = thumpable(paintedSprite)
        o:getModData().need_Base_Plank = 4
        if c then o:setCustomColor(c) end
        return o
    end
    -- 撿起、（存檔重讀、）放下；meanwhile(item)：拿在手上時別的 MOD 做的事。回傳放好的家具與放下前那件物品的資料
    local function carry(o, reload, meanwhile)
        local sq, chr = square(), player()
        sq.objs[1] = o
        ISMoveableSpriteProps.new(paintedSprite):pickUpMoveable(chr, sq, true, true)
        assert(#sq.objs == 0 and #chr.inv.items == 1, "vanilla did not pick the furniture up")
        if reload then
            local again = instanceItem()
            again:ReadFromWorldSprite(paintedSprite:getName())
            for k, v in pairs(saved(chr.inv.items[1]:getModData())) do again:getModData()[k] = v end
            chr.inv.items[1] = again
        end
        if meanwhile then meanwhile(chr.inv.items[1]) end
        local md = deepCopy(chr.inv.items[1]:getModData())
        ISMoveableSpriteProps.new(paintedSprite):placeMoveable(chr, sq, paintedSprite:getName(), true)
        assert(#sq.objs == 1 and #chr.inv.items == 0, "vanilla did not put the furniture down")
        return sq.objs[1], md
    end
    local function colour(o)
        local c = o:getCustomColor()
        return c and table.concat({ c:getR(), c:getG(), c:getB(), c:getA() }, " ") or "none"
    end
    local BLUE, RED = "0.35 0.36 0.8 0.9", "0.63 0.1 0.11 1.0"
    local function blue() return color(0.35, 0.36, 0.8, 0.9) end
    local function red() return color(0.63, 0.1, 0.11, 1.0) end
    local PAINT_LINE = "MDFX_MoveableNestGuard: put the paint back on carpentry_02_104"

    scenario(function()
        setup(srcs, false)
        check(colour((carry(painted(blue()), false))) == BLUE, "control: the colour survives a move in the same session")
        local o, md = carry(painted(blue()), true)
        check(colour(o) == "none" and md.color == nil, "control: the colour is gone after saving and loading")
        local _, lost = carry(painted(blue()), true)
        assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
        o = carry(painted(), true, function(item) for k in pairs(item:getModData()) do item:getModData()[k] = lost[k] end end)
        check(colour(o) == "none" and printCount("MDFX_MoveableNestGuard") == 0, "fix: furniture that lost its colour before stays as it is")
    end)
    scenario(function()
        setup(srcs, true)
        local c = blue()
        local o, md = carry(painted(c), false)
        check(o:getCustomColor() == c and o.colourSet == 1 and md.color == c and printCount("MDFX_MoveableNestGuard") == 0, "fix: the same session is left to vanilla")
        o, md = carry(painted(blue()), true)
        check(colour(o) == BLUE and o.colourSet == 1 and md.color == nil, "fix: all four colour values are back after saving and loading")
        check(colour((carry(painted(color(0, 1, 0, 1)), true))) == "0 1 0 1", "fix: 0 and 1 are valid colour values")
        for i = 1, 5 do o = carry(o, i % 2 == 1) end
        check(colour(o) == BLUE and layers(o:getModData()) <= 2, "fix: the colour stays through more moves and reloads")
        check(printCount(PAINT_LINE) == 1, "fix: putting the paint back logs one line")
        o:setCustomColor(red())
        check(colour((carry(o, true))) == RED, "fix: repainted furniture keeps the new colour")
        o:setCustomColor(nil)
        check(colour((carry(o, true))) == "none", "fix: a colour that was taken off does not come back")
        o = carry(painted(blue()), true, function(item) item:getModData().movableData = { Machinery = {} } end)
        check(colour(o) == BLUE, "fix: furniture carrying movableData gets its colour back")
    end)
    -- 沒上過漆的：物品與家具的資料和原版逐鍵相同，不印
    scenario(function()
        local results = {}
        for i = 1, 2 do
            setup(srcs, i == 2)
            local o, md = carry(painted(), true)
            local again, md2 = carry(o, true)
            results[i] = { md, md2, deepCopy(again:getModData()), colour(again) }
        end
        check(same(results[1], results[2]) and results[2][4] == "none", "fix: unpainted furniture is identical to vanilla")
        check(printCount("MDFX_MoveableNestGuard") == 0, "fix: unpainted furniture logs nothing")
    end)
    -- 別的 MOD 自己處理顏色
    scenario(function()
        setup(srcs, true)
        for _, own in ipairs({ "red", { 1, 0, 0 } }) do
            local o, md = carry(painted(blue()), true, function(item) item:getModData().color = own end)
            check(colour(o) == "none" and same(md.color, own), "fix: another mod's own color value is left alone")
        end
        for _, order in ipairs({ "guard first", "guard last" }) do
            for _, always in ipairs({ true, false }) do -- 別的 MOD 一律上色／只替還沒有顏色的上色
                setup(srcs, order == "guard first")
                local restore = ISMoveableSpriteProps.restoreThumpableParameters
                function ISMoveableSpriteProps:restoreThumpableParameters(md, obj)
                    restore(self, md, obj)
                    if always or obj:getCustomColor() == nil then obj:setCustomColor(red()) end
                end
                if order == "guard last" then assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))() end
                fireBoot()
                check(colour((carry(painted(blue()), true))) == RED and printCount(PAINT_LINE) == 0,
                    "fix: " .. order .. ": a colour another mod put on stays")
            end
        end
        for _, case in ipairs({ { nil, "none" }, { red(), RED } }) do
            setup(srcs, false)
            local save = ISMoveableSpriteProps.saveThumpableParameters
            function ISMoveableSpriteProps:saveThumpableParameters(t, obj)
                save(self, t, obj)
                t.color = case[1]
            end
            assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
            check(colour((carry(painted(blue()), true))) == case[2], "fix: what another mod saved as the colour is what counts")
        end
        -- 有人拿同一張表再存一次：沒上漆的、讀不到顏色的
        setup(srcs, true)
        local unreadable = userdata("ColorInfo", { getR = function() error("no getter") end })
        for _, next_ in ipairs({ false, unreadable }) do
            local t = {}
            ISMoveableSpriteProps.new(paintedSprite):saveThumpableParameters(t, painted(blue()))
            check(t.MDFX_paint.r == 0.35, "fix: the colour is noted")
            ISMoveableSpriteProps.new(paintedSprite):saveThumpableParameters(t, painted(next_))
            check(t.MDFX_paint == nil, "fix: no colour is left over from the previous save")
        end
    end)
    -- 不是 0～1 的四個數字：不記、不還原、不出錯
    scenario(function()
        setup(srcs, true)
        local props = ISMoveableSpriteProps.new(paintedSprite)
        local good = { 0.1, 0.2, 0.3, 0.4 }
        for i, key in ipairs({ "r", "g", "b", "a" }) do
            for _, bad in ipairs({ -0.1, 1.5, 1 / 0, 0 / 0, "0.5", true, false }) do
                local c = { good[1], good[2], good[3], good[4] }
                c[i] = bad or nil -- false 代表缺這一個
                local t = {}
                props:saveThumpableParameters(t, painted(color(c[1], c[2], c[3], c[4])))
                check(t.MDFX_paint == nil, "fix: a bad " .. key .. " (" .. tostring(bad) .. ") is not noted")
                local target = painted()
                props:restoreThumpableParameters({ name = "", health = 1, maxHealth = 1, MDFX_paint = { r = c[1], g = c[2], b = c[3], a = c[4] } }, target)
                check(target.colourSet == 0, "fix: a bad " .. key .. " (" .. tostring(bad) .. ") is not put on")
            end
        end
        local target = painted()
        props:restoreThumpableParameters({ name = "", health = 1, maxHealth = 1, MDFX_paint = "blue" }, target)
        local t = {}
        ISMoveableSpriteProps.saveThumpableParameters(props, t, setmetatable({ getCustomColor = function() return color(0.1, 0.2, 0.3, 0.4, "Color") end }, { __index = painted() }))
        check(target.colourSet == 0 and t.color ~= nil and t.MDFX_paint == nil, "fix: other kinds of data are left alone")
        check(printCount("MDFX_MoveableNestGuard") == 0, "fix: bad values are not errors")
    end)
    -- 出錯：搬動照原版完成、各印一行、不影響另一項
    scenario(function()
        setup(srcs, true)
        local bad = userdata("ColorInfo", { getR = function() error("no getter") end })
        local o = painted(bad)
        for _ = 1, 4 do o = carry(o, false) end
        check(o:getCustomColor() == bad and layers(o:getModData()) <= 2, "fix: a colour that cannot be read does not break the move or the other fix")
        check(printCount("could not note the paint colour") == 1 and printCount("no getter") == 1, "fix: that error is logged once")
        local target = thumpable(paintedSprite)
        target.setCustomColor = function() error("no setter") end
        for _ = 1, 2 do
            check(pcall(ISMoveableSpriteProps.restoreThumpableParameters, ISMoveableSpriteProps.new(paintedSprite),
                { name = "", health = 1, maxHealth = 1, MDFX_paint = { r = 1, g = 1, b = 1, a = 1 } }, target),
                "fix: failing to put the paint back does not break the move")
        end
        check(printCount("could not put the paint back") == 1 and printCount("no setter") == 1, "fix: that error is logged once too")
    end)
    -- 原還原函式的錯誤與回傳值；只有還原被後載 MOD 換掉
    scenario(function()
        setup(srcs, false)
        local vanilla = ISMoveableSpriteProps.restoreThumpableParameters
        ISMoveableSpriteProps.restoreThumpableParameters = function(_, md)
            if md.boom then error("boom") end
            return "value"
        end
        assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
        check(ISMoveableSpriteProps.restoreThumpableParameters("s", {}, thumpable(crateSprite)) == "value", "fix: restore's return value is passed through")
        local ok, err = pcall(ISMoveableSpriteProps.restoreThumpableParameters, "s", { boom = true }, thumpable(crateSprite))
        check(not ok and string.find(tostring(err), "boom", 1, true) ~= nil, "fix: an error from the original restore is not swallowed")
        ISMoveableSpriteProps.restoreThumpableParameters = vanilla
        check(colour((carry(painted(blue()), true))) == "none", "a later mod replacing restore removes the colour fix")
        fireBoot()
        check(colour((carry(painted(blue()), true))) == BLUE, "OnGameBoot wraps the replacement again")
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
        local o, md = carry(painted(blue()), true)
        check(colour(o) == BLUE and md.MDFX_paint == nil and printCount("MDFX_MoveableNestGuard") == 0, "retire: with vanilla saving the colour the fix stays out")
    end)

    return checks, failures
end

-- ── 突變 ───────────────────────────────────────────────────────────
local MUTANTS = {
    { "never drop", "saved.modData = oldest", "" },
    { "drop the oldest one too", "saved.modData = oldest", "saved.modData = nil" },
    { "drop only one per move", "while isRecord(oldest) and type(oldest.modData) == \"table\" do oldest = oldest.modData end",
        "if isRecord(oldest) and type(oldest.modData) == \"table\" then oldest = oldest.modData end" },
    { "drop without checking the furniture was moved", "if not isRecord(saved) then return end", "if type(saved) ~= \"table\" then return end" },
    { "drop whatever is called modData", "while isRecord(oldest) and", "while type(oldest) == \"table\" and" },
    { "walk into non-table data", 'type(oldest.modData) == "table"', "oldest.modData ~= nil" },
    { "log when nothing was dropped", "if oldest == saved.modData then return end", "" },
    { "record check without table", 'type(t) == "table" and ', "" },
    { "record check without name", 'type(t.name) == "string" and ', "" },
    { "record check without health", 'type(t.health) == "number" and ', "" },
    { "record check without maxHealth", ' and type(t.maxHealth) == "number"', "" },
    { "any kind of name", 'type(t.name) == "string"', "t.name ~= nil" },
    { "any kind of health", 'type(t.health) == "number"', "t.health ~= nil" },
    { "any kind of maxHealth", 'type(t.maxHealth) == "number"', "t.maxHealth ~= nil" },
    { "drop the whole saved data", "saved.modData = oldest", "record.modData = nil" },
    { "own errors break the move", "local ok, err = pcall(step, props, record, object)", "local ok, err = true, step(props, record, object)" },
    { "own errors not logged", "if not ok and not warned[message] then", "if false then" },
    { "log every own error", "warned[message] = true", "" },
    { "change the furniture in the world", "local result = original(self, record, object)",
        "if object.getModData then object:getModData().modData = nil end local result = original(self, record, object)" },
    { "lose the return value", "return result", "" },
    { "log every drop", "warnedTrimmed = true", "" },
    { "no shape check", 'if type(props) ~= "table" or type(props[name]) ~= "function" then', "if false then" },
    { "log NOT installed every time", "warned[name] = true", "" },
    { "no sentinel check", "if props[marker] == props[name] then", "if false then" },
    { "sentinel never stored", "props[marker] = wrapper", "" },
    { "wrapper never installed", "props[name] = wrapper", "" },
    { "no OnGameBoot re-check", "Events.OnGameBoot.Add(install)", "" },
    { "colour never noted", 'attempt(savePaint, "could not note the paint colour", props, record, object)', "" },
    { "colour never put back", 'attempt(restorePaint, "could not put the paint back", props, record, object)', "" },
    { "note any kind of object", 'if not instanceof(c, "ColorInfo") then return end', "if c == nil then return end" },
    { "red and blue swapped", "r = c:getR(), g = c:getG(), b = c:getB()", "r = c:getB(), g = c:getG(), b = c:getR()" },
    { "alpha forced to 1", "a = c:getA()", "a = 1" },
    { "leftover note kept", "record.MDFX_paint = nil", "" },
    { "bad values noted", "if isPaint(paint) then record.MDFX_paint = paint end", "record.MDFX_paint = paint" },
    { "bad values put on", "if not isPaint(paint) or", "if paint == nil or" },
    { "any type counts as a value", 'type(v) == "number" and v >= 0', "v and v >= 0" },
    { "negative values allowed", "v >= 0 and ", "" },
    { "values over 1 allowed", " and v <= 1", "" },
    { "alpha not checked", '{ "r", "g", "b", "a" }', '{ "r", "g", "b" }' },
    { "note not checked to be a table", 'if type(t) ~= "table" then return false end', "" },
    { "vanilla's color replaced", "local c = record.color", "local c = record.color record.color = nil" },
    { "steps run in the inner wrapper too", "if props[marker] ~= wrapper then", "if false then" },
    { "old records count as the colour", "local paint = record.MDFX_paint",
        "local paint = record.MDFX_paint or type(record.modData) == \"table\" and record.modData.MDFX_paint or nil" },
    { "another mod's color ignored", "record.color ~= nil or ", "" },
    { "a colour already on the furniture ignored", " or object:getCustomColor() ~= nil then return end", " then return end" },
    { "log every repaint", "warnedPainted = true", "" },
    { "restore not wrapped", 'wrap("restoreThumpableParameters", "MDFX_paintedMoveGuard", afterRestore)', "" },
    { "both wrappers share a marker", '"MDFX_paintedMoveGuard"', '"MDFX_moveableNestGuard"' },
}

local function mutate(src, from, to)
    local s, e = string.find(src, from, 1, true)
    assert(s, "mutant target not found: " .. from)
    assert(not string.find(src, from, e + 1, true), "mutant target not unique: " .. from)
    return string.sub(src, 1, s - 1) .. to .. string.sub(src, e + 1)
end

local checks, failures = runAll(SOURCES, false)
print = realPrint
print(string.format("MDFX_MoveableNestGuard: %d checks, %d failed", checks, failures))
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
