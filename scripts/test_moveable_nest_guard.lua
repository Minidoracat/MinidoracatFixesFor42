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
local COLOR = io.stdout -- 原版用 type(color) == "userdata" 判斷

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
    field("color", "getCustomColor", "setCustomColor")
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
    instanceof = function(o, class) return type(o) == "table" and o._class == class end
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
    local top = deepCopy(o:getModData())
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
        check(same(last:getModData(), vanillaLast:getModData()), "fix: the first two trips are identical to vanilla in every layer")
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
            local ok, value = pcall(ISMoveableSpriteProps.saveThumpableParameters, crateSprite, {}, "o")
            check(ok and value == "value", "fix: an error in the guard does not break the move")
        end
        check(printCount("could not check the saved furniture data") == 1 and printCount("strict") == 1, "fix: that error is logged once")
    end)

    -- 安裝：形狀不符、重複載入、後載 MOD 替換
    scenario(function()
        for _, break_ in ipairs({ function() ISMoveableSpriteProps = nil end,
            function() ISMoveableSpriteProps.saveThumpableParameters = nil end }) do
            setup(srcs, false)
            break_()
            local ok = pcall(function() assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))() end)
            ok = pcall(fireBoot) and ok
            check(ok and printCount("MDFX_MoveableNestGuard NOT installed") == 1, "shape changed: NOT installed once, no error")
        end
    end)
    scenario(function()
        setup(srcs, true)
        local wrapped = ISMoveableSpriteProps.saveThumpableParameters
        assert(load(srcs.fix, "=MDFX_MoveableNestGuard.lua"))()
        fireBoot()
        check(ISMoveableSpriteProps.saveThumpableParameters == wrapped, "loading twice does not stack a second wrapper")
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
    { "own errors break the move", "local ok, err = pcall(trim, self, record)", "local ok, err = true, trim(self, record)" },
    { "own errors not logged", "if not ok and not warnedFailed then", "if false then" },
    { "log every own error", "warnedFailed = true", "" },
    { "change the furniture in the world", "local result = original(self, record, object)",
        "if object.getModData then object:getModData().modData = nil end local result = original(self, record, object)" },
    { "lose the return value", "return result", "" },
    { "log every drop", "warnedTrimmed = true", "" },
    { "no shape check", 'if type(props) ~= "table" or type(props.saveThumpableParameters) ~= "function" then', "if false then" },
    { "log NOT installed every time", "warnedNotInstalled = true", "" },
    { "no sentinel check", "if props.MDFX_moveableNestGuard == props.saveThumpableParameters then", "if false then" },
    { "sentinel never stored", "props.MDFX_moveableNestGuard = wrapper", "" },
    { "wrapper never installed", "props.saveThumpableParameters = wrapper", "" },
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
    print(string.format("mutants: %d, survived %d", #MUTANTS, survived))
    if survived > 0 then os.exit(1) end
end
