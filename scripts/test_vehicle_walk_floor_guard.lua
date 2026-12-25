-- MDFX_VehicleWalkFloorGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_vehicle_walk_floor_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 client/Vehicles/TimedActions/ISPathFindAction.lua（PZ_HOME 可改安裝目錄），走路動作由原版的
-- start 呼叫引擎。假引擎照 42.23.0 反編譯快照寫（PathFindBehavior2.java:493-544、:262-309，IsoGameCharacter.java:13410-13414），
-- 引擎方法裡的例外和 MethodCaller 一樣只記下來、不傳回 Lua。驗證：
--   * 對照組（不載補丁）：上次停在二樓、或四邊全被擋，都拋錯而且目的地沒換；二樓剛好有地板時往樓上走
--   * 裝了之後同樣的情況都不拋錯，走的是車的樓層，位置和原版在樓層對的時候算的逐項相同（含轉了角度、傾斜的車），
--     只給站得下人的，一個都沒有才四個全給
--   * 樓層對、四邊至少有一邊站得下：原樣交給原版一次，不改走法、不印 log；上次的終點在樓梯半路（帶小數）也算同一層
--   * 樓層對、四邊都離牆太近：不拋錯，改走 Nearest
--   * 有引擎蓋的車、Tesla 自己換掉走法的車都不經過本補丁，和載入順序無關
--   * log 一次 session 一行；重複載入不疊；形狀不符印 NOT installed、方法表不動；自己算錯時照原版
-- --mutants：先確認沒突變時全綠，再逐一抽掉每道防線，確認至少一項檢查轉紅。

local SRC_PATH = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/"
    .. "42/media/lua/client/Fixes/MDFX_VehicleWalkFloorGuard.lua"
local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCE = readFile(SRC_PATH)
local VANILLA = readFile(PZ_HOME .. "/media/lua/client/Vehicles/TimedActions/ISPathFindAction.lua")
local realPrint = print
local floor = math.floor

-- ── 假引擎 ─────────────────────────────────────────────────────
local function vec(x, y, z)
    local v = { vx = x or 0, vy = y or 0, vz = z or 0 }
    function v:x() return self.vx end
    function v:y() return self.vy end
    function v:z() return self.vz end
    return v
end

-- 一台車：車身 2×4、重心不在正中間；angle 是車頭方向、roll 是側傾（弧度）
local function newVehicle(o)
    local v = { x = o.x or 100, y = o.y or 200, z = o.z or 0, angle = o.angle or 0, roll = o.roll or 0 }
    local script = {}
    function script:getExtents() return vec(2, 1.5, 4) end
    function script:getCenterOfMassOffset() return vec(0.1, 0.4, 0.25) end
    function v:getScript() return script end
    function v:getScriptName() return "Base.Trailer" end
    function v:getZ() return self.z end
    function v:getWorldPos(lx, ly, lz, out)
        local c, s, cr, sr = math.cos(self.angle), math.sin(self.angle), math.cos(self.roll), math.sin(self.roll)
        lx, ly = lx * cr - ly * sr, lx * sr + ly * cr
        out.vx, out.vy, out.vz = self.x + lx * c - lz * s, self.y + lx * s + lz * c, self.z + ly
        return out
    end
    return v
end

-- 世界：floorAt[z]＝那一層有沒有地板；blocked／nearWall 是第幾個位置（1..4，照原版順序）在車那一層被佔住／離牆太近
local function newSession(src, o)
    o = o or {}
    local s = { logs = {}, errors = {}, originals = 0, nearest = 0, floors = o.floors or { [0] = true } }
    s.vehicle = newVehicle(o)
    s.blocked, s.nearWall = o.blocked or {}, o.nearWall or {}
    local function side(x, y)
        local best, at = math.huge, nil
        for i, q in ipairs(s.truth) do
            local d = (q[1] - x) ^ 2 + (q[2] - y) ^ 2
            if d < best then best, at = d, i end
        end
        return at
    end
    function s.loose(x, y, z) -- PolygonalMap2.canStandAt(…, vehicle, false, closeToWalls=true)
        return s.floors[z] == true and not (z == floor(s.vehicle.z) and s.blocked[side(x, y)])
    end
    function s.strict(x, y, z) -- IsoGameCharacter.canStandAt：離牆 0.3 格內也算站不下
        return s.loose(x, y, z) and not (z == floor(s.vehicle.z) and s.nearWall[side(x, y)])
    end

    -- 引擎方法：例外記下來、不傳回 Lua（MethodCaller.java:29-43）
    local function java(fn)
        return function(...)
            local ok, ret = pcall(fn, ...)
            if ok then return ret end
            s.errors[#s.errors + 1] = tostring(ret)
        end
    end
    local function spotsOf(v)
        local e, c = v:getScript():getExtents(), v:getScript():getCenterOfMassOffset()
        local out = {}
        for _, q in ipairs({ { c:x() - e:x() / 2 - 0.3, c:z() }, { c:x() + e:x() / 2 + 0.3, c:z() },
            { c:x(), c:z() - e:z() / 2 - 0.3 }, { c:x(), c:z() + e:z() / 2 + 0.3 } }) do
            local w = v:getWorldPos(q[1], c:y(), q[2], vec())
            out[#out + 1] = { w:x(), w:y() }
        end
        return out
    end
    s.truth = spotsOf(s.vehicle)

    local methods = {}
    s.methods = methods
    local function setTargets(self, list)
        if #list == 0 then error("java.lang.ArrayIndexOutOfBoundsException: Array index out of range: 0") end
        self.targets, self.targetZ = list, list[1][3]
    end
    methods.getTargetZ = java(function(self) return self.targetZ end)
    methods.pathToVehicleAdjacent = java(function(self, v)
        s.originals = s.originals + 1
        self.goal = "VehicleAdjacent"
        local list = {}
        for _, q in ipairs(spotsOf(v)) do
            if s.loose(q[1], q[2], floor(self.targetZ)) then list[#list + 1] = { q[1], q[2], self.targetZ } end
        end
        setTargets(self, list)
    end)
    methods.pathToNearestTable = java(function(self, t)
        s.nearest = s.nearest + 1
        if #t == 0 or #t % 3 ~= 0 then error("java.lang.IllegalArgumentException") end
        self.goal = "Location"
        local list = {}
        for i = 1, #t, 3 do
            assert(type(t[i]) == "number" and type(t[i + 1]) == "number" and type(t[i + 2]) == "number", "not Double")
            list[#list + 1] = { t[i], t[i + 1], t[i + 2] }
        end
        setTargets(self, list)
    end)
    methods.pathToVehicleArea = java(function(self, v)
        self.goal = "VehicleArea"
        setTargets(self, { { v.x, v.y, floor(v.z) } })
    end)
    s.behavior = setmetatable({ targetZ = o.last or 0, targets = "previous walk", goal = "None" }, { __index = methods })

    local class, human, car = {}, {}, {}
    s.human, s.car = { canStandAt = true }, { getWorldPos = true }
    s.player = {
        getPathFindBehavior2 = function() return s.behavior end,
        canStandAt = function(_, x, y, z) return s.strict(x, y, z) end,
    }
    local env = setmetatable({
        PathFindBehavior2 = { class = class }, IsoGameCharacter = { class = human }, BaseVehicle = { class = car },
        __classmetatables = { [class] = { __index = methods }, [human] = { __index = s.human }, [car] = { __index = s.car } },
        Vector3f = { new = function() return vec() end },
        getPlayer = function() return s.player end,
        print = function(m) s.logs[#s.logs + 1] = tostring(m) end,
        require = function() end,
    }, { __index = _G })
    s.env = env
    local base = { derive = function(self) return setmetatable({}, { __index = self }) end }
    env.ISBaseTimedAction = base
    assert(load(VANILLA, "@ISPathFindAction.lua", "t", env))()
    if o.before then o.before(env, s) end
    function s.install() if src then assert(load(src, "@MDFX_VehicleWalkFloorGuard.lua", "t", env))() end end
    s.install()
    if o.after then o.after(env, s) end

    -- 原版走路動作的 start（ISPathFindAction.lua:39-66）
    function s.start(...)
        s.behavior.targets, s.behavior.goal = "previous walk", "None"
        local action = setmetatable({ character = s.player, goal = { ... },
            action = { setPathfinding = function() end, setAllowedWhileDraggingCorpses = function() end } }, { __index = env.ISPathFindAction })
        action:start()
        return action
    end
    function s.adjacent() return s.start("VehicleAdjacent", s.vehicle) end
    return s
end

-- 目的地是不是車的樓層上站得下人的那幾個位置（照原版順序；一個都沒有就是四個全部）
local function onOwnFloor(s)
    local t, want = s.behavior.targets, {}
    for _, q in ipairs(s.truth) do
        if s.strict(q[1], q[2], floor(s.vehicle.z)) then want[#want + 1] = q end
    end
    if #want == 0 then want = s.truth end
    if type(t) ~= "table" or #t ~= #want then return false end
    for i, q in ipairs(want) do
        if math.abs(t[i][1] - q[1]) > 1e-9 or math.abs(t[i][2] - q[2]) > 1e-9 or t[i][3] ~= floor(s.vehicle.z) then return false end
    end
    return true
end

-- Tesla SemiHitch.lua:145-153 的寫法：start 先把自己拖車的走法換成 Nearest
local function teslaLike(env)
    local origStart = env.ISPathFindAction.start
    function env.ISPathFindAction:start()
        if self.goal[1] == "VehicleAdjacent" then self.goal = { "Nearest", { 1, 2, 0 } } end
        return origStart(self)
    end
end

local ALL = { true, true, true, true }

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(name, ok)
        checks = checks + 1
        if not ok then failures = failures + 1 end
        if not quiet then realPrint((ok and "  ok   " or "  FAIL ") .. name) end
    end

    -- 對照組：不載補丁
    local s = newSession(nil, { last = 1 })
    s.adjacent()
    check("對照：上次停在二樓，原版拋錯", #s.errors == 1 and s.errors[1]:find("out of range: 0", 1, true) ~= nil)
    check("對照：目的地還是上一次的", s.behavior.targets == "previous walk")
    s = newSession(nil, { blocked = ALL })
    s.adjacent()
    check("對照：四邊全被擋，原版拋錯", #s.errors == 1 and s.behavior.targets == "previous walk")
    s = newSession(nil, { last = 1, floors = { [0] = true, [1] = true } })
    s.adjacent()
    check("對照：車的上方有二樓地板，原版走去二樓", #s.errors == 0 and s.behavior.targetZ == 1)

    -- 樓層不對
    for _, angle in ipairs({ 0, 0.7, math.pi / 2, -2.4 }) do
        s = newSession(src, { last = 1, angle = angle })
        s.adjacent()
        check("上次停在二樓、車頭 " .. angle .. "：走到車的樓層那四個位置", #s.errors == 0 and onOwnFloor(s))
        check("　不呼叫原版那一段", s.originals == 0 and s.nearest == 1)
    end
    s = newSession(src, { last = 1, roll = 0.5 })
    s.adjacent()
    check("上次停在二樓、車側傾 0.5：位置跟著重心高度偏", #s.errors == 0 and onOwnFloor(s) and s.nearest == 1)
    s = newSession(src, { last = 1, blocked = { true, false, true, false } })
    s.adjacent()
    check("上次停在二樓、兩邊被擋：只給另外兩邊", #s.errors == 0 and onOwnFloor(s) and #s.behavior.targets == 2 and s.nearest == 1)
    for _, c in ipairs({ { last = 1, floors = { [0] = true, [1] = true } }, { last = -1 }, { last = 2 },
        { last = 0, z = 1, floors = { [0] = true, [1] = true } }, { last = 0, z = -1, floors = { [-1] = true } }, { last = 1, z = 0.2 } }) do
        s = newSession(src, c)
        s.adjacent()
        check("上次停在 " .. c.last .. " 樓、車在 " .. (c.z or 0) .. " 樓：走到車的樓層",
            #s.errors == 0 and onOwnFloor(s) and s.originals == 0)
    end

    -- 樓層對
    s = newSession(src)
    s.adjacent()
    check("樓層對：原樣交給原版一次", s.originals == 1 and s.nearest == 0 and s.behavior.goal == "VehicleAdjacent" and onOwnFloor(s))
    check("　不印 log、不計次", #s.logs == 0 and s.env.MDFX_VehicleWalkFloorGuard.hits == 0 and #s.errors == 0)
    s = newSession(src, { last = 0.6 })
    s.adjacent()
    check("上次停在樓梯半路 0.6：算同一層，照原版", s.originals == 1 and s.nearest == 0)
    s = newSession(src, { last = -0.5, z = -1, floors = { [-1] = true } })
    s.adjacent()
    check("車和上次都在地下一層（-0.5）：照原版", s.originals == 1 and s.nearest == 0 and #s.errors == 0)
    for i = 1, 4 do
        local blocked = { true, true, true, true }
        blocked[i] = false
        s = newSession(src, { blocked = blocked })
        s.adjacent()
        check("樓層對、只剩第 " .. i .. " 邊：照原版", s.originals == 1 and s.nearest == 0 and #s.errors == 0 and #s.behavior.targets == 1)
    end
    s = newSession(src, { blocked = ALL })
    s.adjacent()
    check("樓層對、四邊全被擋：不拋錯，交給 Nearest", #s.errors == 0 and s.originals == 0 and onOwnFloor(s))
    check("　log 寫明沒有空的一邊", #s.logs == 1 and s.logs[1]:find("no free side", 1, true) ~= nil)
    s = newSession(src, { nearWall = ALL })
    s.adjacent()
    check("樓層對、四邊都離牆太近：不拋錯，改走 Nearest", #s.errors == 0 and onOwnFloor(s) and s.originals == 0 and s.nearest == 1)
    s = newSession(src, { last = 1, blocked = ALL })
    s.adjacent()
    check("樓層不對、四邊全被擋：不拋錯", #s.errors == 0 and onOwnFloor(s))

    -- 不經過本補丁的走法
    s = newSession(src, { last = 1 })
    s.start("VehicleArea", s.vehicle, "Engine")
    check("有引擎蓋的車（VehicleArea）不經過", s.behavior.goal == "VehicleArea" and s.nearest == 0 and #s.logs == 0)
    for _, order in ipairs({ "before", "after" }) do
        s = newSession(src, { last = 1, [order] = teslaLike })
        s.adjacent()
        check("Tesla 換掉走法（" .. (order == "before" and "Tesla 先載入" or "Fixes 先載入") .. "）：站位是它的",
            s.originals == 0 and s.nearest == 1 and #s.logs == 0 and #s.behavior.targets == 1 and s.behavior.targets[1][1] == 1)
    end
    s = newSession(src, { last = 1 })
    s.behavior:pathToVehicleAdjacent(s.vehicle)
    check("直接呼叫引擎方法的 MOD 一起修到", #s.errors == 0 and onOwnFloor(s))

    -- log 與重複載入
    s = newSession(src, { last = 1 })
    for _ = 1, 5 do s.behavior.targetZ = 1; s.adjacent() end
    check("連續 5 次只印一行", #s.logs == 1 and s.env.MDFX_VehicleWalkFloorGuard.hits == 5)
    local line = s.logs[1] or ""
    check("　寫出車型與兩個樓層", line:find("[MinidoracatFixes] MDFX_VehicleWalkFloorGuard", 1, true) == 1
        and line:find("Base.Trailer on level 0 (the last walk ended on level 1)", 1, true) ~= nil)
    check("　不寫成原版檔的行號", line ~= "" and not line:find("%.lua:%d"))
    local wrapped = s.methods.pathToVehicleAdjacent
    s.install()
    check("重複載入不再包一層", s.methods.pathToVehicleAdjacent == wrapped and #s.logs == 1)

    -- 形狀不符
    for _, c in ipairs({
        { "PathFindBehavior2 沒開放", function(e) e.PathFindBehavior2 = nil end },
        { "沒有 class", function(e) e.PathFindBehavior2 = {} end },
        { "沒有方法表", function(e) e.__classmetatables = nil end },
        { "方法表沒有這個類別", function(e) e.__classmetatables = {} end },
        { "pathToVehicleAdjacent 不在", function(_, x) x.methods.pathToVehicleAdjacent = nil end },
        { "pathToNearestTable 不在", function(_, x) x.methods.pathToNearestTable = nil end },
        { "getTargetZ 不在", function(_, x) x.methods.getTargetZ = nil end },
        { "Vector3f 不在", function(e) e.Vector3f = nil end },
        { "Vector3f.new 不在", function(e) e.Vector3f = {} end },
        { "getPlayer 不在", function(e) e.getPlayer = nil end },
        { "IsoGameCharacter 沒開放", function(e) e.IsoGameCharacter = nil end },
        { "canStandAt 不在", function(_, x) x.human.canStandAt = nil end },
        { "getWorldPos 不在", function(_, x) x.car.getWorldPos = nil end },
    }) do
        local before
        s = newSession(src, { before = function(e, x)
            c[2](e, x)
            setmetatable(e, { __index = function(_, k) if k ~= "PathFindBehavior2" then return _G[k] end end })
            before = x.methods.pathToVehicleAdjacent
        end })
        check(c[1] .. "：NOT installed、方法表不動", #s.logs == 1 and s.logs[1]:find("NOT installed: engine API shape changed", 1, true) ~= nil
            and s.methods.pathToVehicleAdjacent == before and s.env.MDFX_VehicleWalkFloorGuard == nil)
    end

    -- 自己算錯
    s = newSession(src)
    s.player.canStandAt = nil
    s.adjacent()
    s.adjacent()
    check("自己算錯：照原版，印一行", s.originals == 2 and s.nearest == 0 and #s.logs == 1
        and s.logs[1]:find("using vanilla", 1, true) ~= nil and s.behavior.goal == "VehicleAdjacent")
    -- 引擎方法自己拋錯時只記 log、什麼都不回：不能拿上一邊的座標去走
    s = newSession(src, { last = 1, floors = { [0] = true, [1] = true } })
    local worldPos, calls = s.vehicle.getWorldPos, 0
    s.vehicle.getWorldPos = function(...)
        calls = calls + 1
        if calls ~= 2 then return worldPos(...) end
    end
    s.adjacent()
    check("其中一邊的座標讀不到：照原版", s.originals == 1 and s.nearest == 0)
    -- 先走再寫 log：寫 log 出錯也已經換了目的地
    s = newSession(src, { last = 1 })
    s.vehicle.getScriptName = nil
    pcall(s.adjacent)
    check("寫 log 出錯：人已經往車走", s.nearest == 1 and onOwnFloor(s))

    return checks, failures
end

-- ── 突變 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不防重複載入", subs = { { "if MDFX_VehicleWalkFloorGuard then return end", "" } } },
    { name = "不檢查類別有沒有開放", subs = { { "local meta = class and ", "local meta = " } } },
    { name = "不檢查 __classmetatables", subs = { { "class and __classmetatables and ", "class and " } } },
    { name = "不檢查方法表", subs = { { "return meta and meta.__index or {}", "return meta.__index" } } },
    { name = "不檢查 pathToVehicleAdjacent", subs = { { "if not (original and methods.pathToNearestTable", "if not (methods.pathToNearestTable" } } },
    { name = "不檢查 canStandAt", subs = { { " and methodsOf(IsoGameCharacter).canStandAt", "" } } },
    { name = "不檢查 getWorldPos", subs = { { " and methodsOf(BaseVehicle).getWorldPos", "" } } },
    { name = "不檢查 pathToNearestTable", subs = { { " and methods.pathToNearestTable", "" } } },
    { name = "不檢查 getTargetZ", subs = { { " and methods.getTargetZ", "" } } },
    { name = "不檢查 Vector3f", subs = { { " and Vector3f and Vector3f.new", " and Vector3f.new" } } },
    { name = "不檢查 Vector3f.new", subs = { { " and Vector3f and Vector3f.new", " and Vector3f" } } },
    { name = "不檢查 getPlayer", subs = { { " and getPlayer) then", ") then" } } },
    { name = "離車身的距離不對", subs = { { "local CLEAR = 0.3", "local CLEAR = 0.5" } } },
    { name = "不加重心偏移", subs = { { "center:x() + side[1], center:y(), center:z() + side[2]", "side[1], center:y(), side[2]" } } },
    { name = "不看重心高度", subs = { { "side[1], center:y(), center:z()", "side[1], 0, center:z()" } } },
    { name = "不看 getWorldPos 有沒有回傳", subs = { { "local spot = vehicle:getWorldPos", "local spot = at; vehicle:getWorldPos" } } },
    { name = "在別的樓層問站不站得下", subs = { { "player:canStandAt(x, y, z)", "player:canStandAt(x, y, 0)" } } },
    { name = "寬和長對調", subs = { { "size:x() / 2 + CLEAR, size:z() / 2 + CLEAR", "size:z() / 2 + CLEAR, size:x() / 2 + CLEAR" } } },
    { name = "車的樓層不取整數", subs = { { "local z = math.floor(vehicle:getZ())", "local z = vehicle:getZ()" } } },
    { name = "少算一邊", subs = { { ", { 0, dz } }", " }" } } },
    { name = "照原版用上一次的樓層", subs = { { "if free and last == z then", "if free then" } } },
    { name = "不看有沒有空的一邊", subs = { { "if free and last == z then", "if last == z then" } } },
    { name = "一律不走原版", subs = { { "if free and last == z then", "if false then" } } },
    { name = "上次的樓層不取整數", subs = { { "math.floor(self:getTargetZ())", "self:getTargetZ()" } } },
    { name = "要四邊都空才算", subs = { { "local any = #free > 0", "local any = #free == 12" } } },
    { name = "被擋的邊也給", subs = { { "return any and free or all, z, any", "return all, z, any" } } },
    { name = "都被擋時什麼都不給", subs = { { "return any and free or all, z, any", "return free, z, any" } } },
    { name = "先寫 log 再走", subs = { { "    self:pathToNearestTable(spots)\n", "" }, { "logged once per session.\")\n    end\n", "logged once per session.\")\n    end\n    self:pathToNearestTable(spots)\n" } } },
    { name = "什麼都不走", subs = { { "    self:pathToNearestTable(spots)\n", "" } } },
    { name = "走完又叫原版", subs = { { "    self:pathToNearestTable(spots)\n", "    self:pathToNearestTable(spots)\n    original(self, vehicle)\n" } } },
    { name = "每次都印", subs = { { "if G.hits == 1 then", "if true then" } } },
    { name = "不計次", subs = { { "    G.hits = G.hits + 1\n", "" } } },
    { name = "log 不分原因", subs = { { '(free and "" or ", no free side")', '""' } } },
    { name = "拿掉 pcall", subs = { { "pcall(spotsOf, vehicle)", "true, spotsOf(vehicle)" } } },
    { name = "算錯時每次都印", subs = { { "            G.failed = true\n", "" } } },
    { name = "算錯時不走原版", subs = { { "        end\n        return original(self, vehicle)\n    end\n", "        end\n        return\n    end\n" } } },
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

if arg and arg[1] == "--mutants" then
    local baseChecks, baseFailures = runSuite(SOURCE, true)
    if baseFailures > 0 then
        realPrint(string.format("沒有突變的套件就有 %d/%d 項轉紅，先修好再跑突變", baseFailures, baseChecks))
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local src, why = applySubs(SOURCE, m.subs)
        if not src or not load(src) then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. tostring(why))
        else
            local ok, checks, failures = pcall(runSuite, src, true)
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
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
