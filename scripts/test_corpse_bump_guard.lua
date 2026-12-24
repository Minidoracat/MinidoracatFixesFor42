-- MDFX_CorpseBumpGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_corpse_bump_guard.lua [--mutants]
--
-- 假引擎照 42.23.0 反編譯快照的順序跑每一幀：物理步（0.01 秒一步，推力每次重算後最多套一次，車的座標跟著變）
-- → 車的 update（清掉推力、breakingObjects 掃格子重算）→ OnTick。驗證：
--   * 45～240 FPS（含忽快忽慢、有些幀沒有物理步）每秒推的次數等於 30 FPS，每次都是原版力道；30 FPS 以下、停車、
--     沒人開、引擎沒開都照原版；停很久或卡頓之後不會連推好幾次
--   * 屍體的 corpseSize 還原（原本沒有的還是沒有），呼叫原版出錯時也還原
--   * 不放行的那一幀每一具都歸零，剛倒下的也算；掛在後面的車（看它自己的車速）、分割畫面的兩台車都處理
--   * 裝了 Mass Matters 或 Stable Corpse Driving 時不啟用；引擎形狀不符時不安裝；自己出錯時停用、只印一次
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local SRC_PATH = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/"
    .. "42/media/lua/client/Fixes/MDFX_CorpseBumpGuard.lua"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCE = readFile(SRC_PATH)
local realPrint = print

-- ── 假引擎 ─────────────────────────────────────────────────────
local W

local function f32(x) return (string.unpack("f", string.pack("f", x))) end
local F001 = f32(0.01)
local function squareKey(x, y, z) return x .. "," .. y .. "," .. z end

local function arrayList(items)
    return { size = function() return #items end, get = function(_, i) return items[i + 1] end }
end

local function square(x, y, z)
    local key = squareKey(x, y, z)
    local s = W.squares[key]
    if not s then
        s = { bodies = {} }
        s.list = arrayList(s.bodies)
        function s:getStaticMovingObjects() return self.list end
        function s:getDeadBody()
            for _, b in ipairs(self.bodies) do if b.class == "IsoDeadBody" then return b end end
        end
        W.squares[key] = s
    end
    return s
end

-- 屍體：data 是 modData；angle 只給橫躺（沿 x）或直躺（沿 y）
local Body = {}
Body.__index = Body
function Body:getModData() W.modDataReads = W.modDataReads + 1 return self.data end
local function body(x, y, data, opts)
    opts = opts or {}
    local b = setmetatable({ x = x, y = y, data = data or {}, class = opts.class or "IsoDeadBody" }, Body)
    local list = square(math.floor(x), math.floor(y), opts.z or 0).bodies
    list[#list + 1] = b
    return b
end

local MASS = 1000

local Veh = {}
Veh.__index = Veh
function Veh:getScript() return self.script end
function Veh:getScriptName() return self.name end
function Veh:getX() return self.x end
function Veh:getY() return self.y end
function Veh:getZ() return self.z end
function Veh:isDriver(p) return self.driver == p end
function Veh:getVehicleTowing() return self.towing end
function Veh:getCurrentAbsoluteSpeedKmHour() return self.speed end
function Veh:shouldCollideWithObjects() -- BaseVehicle.java:2962-2964
    if self.towedBy then return self.towedBy:shouldCollideWithObjects() end
    return self.engine
end
function Veh:testCollisionWithCorpse(b, doSound) -- :5318-5418（屍體當成一個點，接觸半徑 1 格）
    self.tests = self.tests + 1
    if self.failOn == b then
        if self.failSilently then return end -- Java 例外：反射呼叫記一筆後正常返回、零個回傳值（MethodCaller.java:34-49）
        error("boom")
    end
    if self.speed < 3 then return 0 end
    local size = b.data.corpseSize
    if size == nil then size = 1 elseif type(size) ~= "number" then size = -1 end -- rawgetFloat
    local hit = 0
    for i, w in ipairs(self.wheels) do
        if (self.x + w[1] - b.x) ^ 2 + (self.y + w[2] - b.y) ^ 2 <= 1 then
            if doSound then W.sounds = W.sounds + 1 end
            self.imp[i] = { k = 0.065 * MASS * math.max(self.speed, 10) / 10 * size, by = b, enable = true, applied = false }
            hit = hit + 1
        end
    end
    return hit
end
function Veh:radius() -- :2972-2973：float 相加再無條件進位
    local ext = self.script.ext
    return math.ceil(f32(f32(math.max(ext[1], ext[2]) / 2 + f32(0.3)) + 1))
end
function Veh:update() -- :3502-3511
    for _, imp in pairs(self.imp) do imp.enable = false end
    if not self:shouldCollideWithObjects() then return end
    local r = self:radius()
    for yy = -r, r - 1 do
        for xx = -r, r - 1 do
            local s = W.squares[squareKey(math.floor(self.x + xx), math.floor(self.y + yy), math.floor(self.z))]
            for _, b in ipairs(s and s.bodies or {}) do
                if b.class == "IsoDeadBody" then self:testCollisionWithCorpse(b, true) end
            end
        end
    end
end
function Veh:physicsStep() -- :3683-3712 的力矩（力的上限另算，不影響力矩）
    if self.speed > 0 and self.axis then self[self.axis] = self[self.axis] + 1e-5 end -- 座標只有物理步會改；只移一點點，輪子壓著的屍體不變
    for i, imp in pairs(self.imp) do
        if imp.enable and not imp.applied then
            self.total[i] = (self.total[i] or 0) + imp.k
            if imp.k ~= 0 then self.pushes[i] = (self.pushes[i] or 0) + 1 end
            imp.applied = true
        end
    end
end

local function script(w, l)
    local ext = { w, l }
    return { ext = ext, getExtents = function() return { x = function() return ext[1] end, z = function() return ext[2] end } end }
end

-- 預設：車頭朝 +y、四輪在 (±1, ±2)、時速 30、引擎開著
local function vehicle(opts)
    opts = opts or {}
    local v = setmetatable({ axis = "x", name = opts.name or "Base.StepVan", x = opts.x or 100.5, y = opts.y or 200.5, z = opts.z or 0,
        speed = opts.speed or 30, engine = opts.engine ~= false, driver = opts.driver, imp = {}, total = {}, pushes = {}, tests = 0,
        wheels = opts.wheels or { { 1, 2 }, { -1, 2 }, { 1, -2 }, { -1, -2 } }, script = script(opts.w or 2, opts.l or 6) }, Veh)
    W.vehicles[#W.vehicles + 1] = v
    return v
end

local Player = {}
Player.__index = Player
function Player:getVehicle() return self.vehicle end
local function player(v)
    local p = setmetatable({ vehicle = v }, Player)
    if v and not v.driver then v.driver = p end
    W.players[#W.players + 1] = p
    return p
end

local function frame(fps)
    W.dt = f32(math.min(1 / fps, 1 / 12)) -- FPSTracking：fpsMultiplier 上限 5
    W.acc = f32(W.acc + W.dt) -- WorldSimulation.updatePhysic（:80-94）：float 累加、一次扣掉整數步
    if W.acc >= F001 then
        local steps = math.floor(f32(W.acc / F001))
        W.acc = f32(W.acc - f32(steps * F001))
        for _ = 1, steps do
            for _, v in ipairs(W.vehicles) do v:physicsStep() end
        end
    end
    for _, v in ipairs(W.vehicles) do v:update() end
    W.engineTests = 0
    for _, v in ipairs(W.vehicles) do W.engineTests = W.engineTests + v.tests; v.tests = 0 end
    for _, fn in ipairs(W.ticks) do fn() end
end

local function printed(needle)
    local n = 0
    for _, line in ipairs(W.prints) do
        if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
end

local function newWorld(mods, client)
    W = { ticks = {}, prints = {}, vehicles = {}, squares = {}, players = {}, acc = 0, dt = 1 / 60, lookups = 0, sounds = 0, modDataReads = 0 }
    MDFX_CorpseBumpGuard = nil
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        W.prints[#W.prints + 1] = table.concat(parts, "\t")
    end
    Events = { OnTick = { Add = function(fn) W.ticks[#W.ticks + 1] = fn end } }
    getActivatedMods = function()
        return { contains = function(_, id)
            for _, m in ipairs(mods or {}) do if m == id then return true end end
            return false
        end }
    end
    isClient = function() return client == true end
    getGameTime = function() return { getPhysicsSecondsSinceLastUpdate = function() return W.dt end } end
    getNumActivePlayers = function() return W.numPlayers or #W.players end
    getSpecificPlayer = function(i) return W.players[i + 1] end
    instanceof = function(o, class) return o.class == class end
    getCell = function()
        return { getGridSquare = function(_, x, y, z)
            W.lookups = W.lookups + 1
            W.minX, W.maxX = math.min(W.minX or x, x), math.max(W.maxX or x, x)
            return W.squares[squareKey(x, y, z)]
        end }
    end
end

local function close(a, b, eps) return a ~= nil and b ~= nil and math.abs(a - b) <= (eps or 1e-9) * math.max(1, math.abs(b)) end

-- ── 測試套件（mutant 模式重跑同一套）────────────────────────────
local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label,
                (not cond and detail) and ("  — " .. tostring(detail)) or ""))
        end
    end
    local function section(title) if not quiet then realPrint(title) end end
    local function load()
        local chunk, err = _G.load(src, "=MDFX_CorpseBumpGuard.lua")
        if not chunk then error(err) end
        chunk()
    end
    local FULL = 0.065 * MASS * 3 -- 時速 30、corpseSize 1 的原版推力
    -- 一台車、右前輪正下方一具屍體
    local function one(opts)
        newWorld(opts and opts.mods, opts and opts.client)
        load()
        local v = vehicle(opts)
        local p = player(v)
        return v, body(v.x + 1, v.y + 2, opts and opts.data), p
    end
    local function k(v, i) return v.imp[i or 1] and v.imp[i or 1].enable and v.imp[i or 1].k or nil end

    -- 60 FPS 時一幀不推、一幀照原版，輪流；one() 之後的第一幀不推
    section("1 60 FPS 時隔一幀推一次，屍體資料不留痕跡")
    local v, b = one()
    frame(60)
    check("1 第一幀不推", k(v) == 0, k(v))
    check("1 只動壓到的輪子", k(v, 2) == nil and k(v, 3) == nil and k(v, 4) == nil)
    check("1 modData 沒有多出欄位", next(b.data) == nil, b.data.corpseSize)
    check("1 輾過的聲音只有原版那一次", W.sounds == 1, W.sounds)
    W.lookups = 0
    frame(60)
    check("1 第二幀照原版的力道", close(k(v), FULL), k(v))
    check("1 放行的那一幀什麼都不做", v.tests == 0 and W.lookups == 0, W.lookups)
    frame(60)
    check("1 第三幀又不推", k(v) == 0, k(v))

    section("2 30 FPS 以下照原版")
    for _, fps in ipairs({ 10, 20, 30 }) do
        v = one()
        local same = true
        for _ = 1, 50 do
            frame(fps)
            same = same and close(k(v), FULL) and v.tests == 0
        end
        check("2 " .. fps .. " FPS 每一幀都不動", same and W.lookups == 0, W.lookups)
    end

    section("3 每秒推幾次")
    -- 跑 n 幀，回傳對 30 FPS 的倍數；每次的力道都要是原版的
    local function rate(ms, n)
        v = one()
        local t = 0
        for i = 1, n do
            local dt = ms[(i - 1) % #ms + 1] / 1000
            frame(1 / dt)
            t = t + dt
        end
        return v.pushes[1] / (30 * t), close(v.total[1], FULL * v.pushes[1])
    end
    for _, fps in ipairs({ 30, 45, 60, 75, 90, 100, 108, 120, 144, 165, 240, 500 }) do
        local got, full = rate({ 1000 / fps }, fps * 8)
        check("3 " .. fps .. " FPS 和 30 FPS 相差 2% 內、每次力道不變", close(got, 1, 0.02) and full, got)
    end
    for _, ms in ipairs({ { 12, 20 }, { 20, 33 }, { 5, 15 }, { 15, 5 }, { 4, 7, 11 }, { 3, 3, 3, 30 } }) do
        local got, full = rate(ms, 1200)
        check("3 幀長輪流 " .. table.concat(ms, "、") .. " 毫秒", close(got, 1, 0.02) and full, got)
    end
    for _, fps in ipairs({ 60, 120, 144, 240 }) do -- 只沿 y 走
        v = one()
        v.axis = "y"
        for _ = 1, fps * 8 do frame(fps) end
        check("3 往南北開也一樣，" .. fps .. " FPS", close(v.pushes[1] / 240, 1, 0.02), v.pushes[1] / 240)
    end
    for _, fps in ipairs({ 101, 120, 144, 240 }) do -- 上下彈跳：車速夠、水平座標不變，靠等待上限（剛過 100 FPS 時約 2 倍，原版 3.3 倍）
        v = one()
        v.axis = nil
        for _ = 1, fps * 8 do frame(fps) end
        check("3 水平座標不變時也不會每幀推，" .. fps .. " FPS", v.pushes[1] >= 240 * 0.98 and v.pushes[1] <= 240 * 2, v.pushes[1] / 240)
    end
    for _, c in ipairs({ { 31, 35.667, 30 }, { 28, 38.667, 12 }, { 20, 46.667, 4 } }) do -- 平均 30 FPS、成段快慢：少推一點，不多推
        local ms = {}
        for i = 1, 2 * c[3] do ms[i] = i <= c[3] and c[1] or c[2] end
        local got, full = rate(ms, 1440)
        check("3 " .. c[1] .. " 與 " .. c[2] .. " 毫秒各 " .. c[3] .. " 幀", got >= 0.85 and got <= 1.01 and full, got)
    end
    v = one()
    W.ticks = {}
    for _ = 1, 960 do frame(120) end
    check("3 對照：沒有補丁時 120 FPS 是 3.3 倍", close(v.pushes[1] / 240, 100 / 30, 0.03), v.pushes[1] / 240)
    -- 100 毫秒內最多推幾次：30 FPS 是 3 次，前面欠著的最多再多 2 次
    local function burst(v3, fps)
        v3.pushes = {}
        for _ = 1, fps // 10 do frame(fps) end
        return v3.pushes[1]
    end
    for _, fps in ipairs({ 60, 120, 240 }) do
        v = one()
        v.speed = 0
        for _ = 1, 600 do frame(60) end -- 停著 10 秒
        v.speed = 30
        local n = burst(v, fps)
        check("3 停很久再開，不會連推好幾次，" .. fps .. " FPS", n >= 2 and n <= 4, n)
        v = one()
        for _ = 1, 100 do frame(20) end
        n = burst(v, fps)
        check("3 低 FPS 之後回到 " .. fps .. " FPS，不會連推好幾次", n >= 3 and n <= 5, n)
    end

    section("4 corpseSize 的原值")
    for _, c in ipairs({ { 4, FULL * 4, "牛（4）" }, { 0, 0, "小動物（0）" }, { "big", -FULL, "不認識的值" } }) do
        v, b = one({ data = { corpseSize = c[1], meatRatio = 7 } })
        frame(60)
        check("4 " .. c[3] .. "：不推，欄位還原、別的不動", k(v) == 0 and b.data.corpseSize == c[1] and b.data.meatRatio == 7, k(v))
        frame(60)
        check("4 " .. c[3] .. "：下一幀照原版", close(k(v), c[2]) and printed("disabled") == 0, k(v))
    end

    section("5 壓到好幾具")
    v = one()
    body(v.x + 2.1, v.y - 2) -- 同一格兩具，前面這具沒碰到右後輪
    body(v.x + 1.7, v.y - 2)
    frame(60)
    check("5 同一格排在後面那具也算", k(v, 3) == 0, k(v, 3))
    v = one()
    body(v.x + 1, v.y + 2, { corpseSize = 0.7 })                -- 和第一具同格
    local last = body(v.x + 1.4, v.y + 2.6, { corpseSize = 3 }) -- 下一列格子，原版最後掃到
    frame(60)
    check("5 同一個輪子壓到三具：不推", k(v) == 0, k(v))
    frame(60)
    check("5 下一幀照原版以最後一具為準", v.imp[1].by == last and close(k(v), FULL * 3), k(v))
    frame(60)
    frame(60)
    body(v.x - 1, v.y - 2) -- 剛倒在一直空著的格子、還沒壓到東西的左後輪
    frame(60)
    check("5 剛倒下的那具當幀也算", k(v, 4) == 0 and v.imp[4].enable, k(v, 4))
    v = one()
    for _, w in ipairs({ { -1, 2 }, { 1, -2 }, { -1, -2 } }) do body(v.x + w[1], v.y + w[2]) end
    frame(60)
    check("5 四個輪子都不推", k(v, 1) == 0 and k(v, 2) == 0 and k(v, 3) == 0 and k(v, 4) == 0)
    frame(60)
    check("5 下一幀四個輪子都照原版", close(k(v, 1), FULL) and close(k(v, 2), FULL) and close(k(v, 3), FULL) and close(k(v, 4), FULL))

    section("6 不該動的情況")
    -- 連跑 3 幀，補丁都沒有動手
    local function idle(v3, want)
        for _ = 1, 3 do
            frame(60)
            if v3.tests ~= 0 or W.lookups ~= 0 or not (want == nil and k(v3) == nil or close(k(v3), want)) then return false end
        end
        return true
    end
    v = one({ speed = 2.9 })
    check("6 車速 2.9 不做事", idle(v))
    v = one({ speed = 3 })
    frame(60)
    check("6 車速 3 照做", k(v) == 0, k(v))
    v = one({ engine = false })
    check("6 引擎沒開：原版不推，補丁也不做事", idle(v))
    v = one({ driver = {} })
    check("6 坐在副駕不處理", idle(v, FULL))
    newWorld()
    load()
    v = vehicle({ driver = {} })
    player(nil)
    body(v.x + 1, v.y + 2)
    check("6 走路的人不處理別人的車", idle(v, FULL))
    newWorld()
    load()
    W.numPlayers = 1
    check("6 還沒有玩家時不出錯", pcall(frame, 60) and pcall(frame, 60) and printed("disabled") == 0)
    v = one()
    local notBody = body(v.x + 1, v.y + 2, nil, { class = "IsoMannequin" }) -- 和屍體同一格
    notBody.getModData = function() error("not a corpse") end
    frame(60)
    check("6 躺在地上的其他東西跳過", k(v) == 0 and printed("disabled") == 0)

    section("7 掛在後面的車、分割畫面")
    v = one()
    local trailer = vehicle({ y = 210.5, engine = false, driver = {} })
    trailer.towedBy, v.towing = v, trailer
    body(trailer.x - 1, trailer.y - 2)
    frame(60)
    check("7 拖著的車也不推", k(trailer, 4) == 0 and k(v) == 0, k(trailer, 4))
    frame(60)
    check("7 下一幀兩台都照原版", close(k(trailer, 4), FULL) and close(k(v), FULL), k(trailer, 4))
    v.speed, trailer.speed = 2, 10
    frame(60)
    check("7 前車急煞、後車還在滑：後車照樣處理", k(trailer, 4) == 0 and k(v) == nil, k(trailer, 4))
    frame(60)
    v.speed, trailer.speed = 10, 2
    frame(60)
    check("7 前車在動、後車沒動：只處理前車", k(v) == 0 and trailer.tests == 0, trailer.tests)
    frame(60)
    v.speed, trailer.speed = 30, 30
    v.towing, trailer.towedBy, trailer.engine = nil, nil, true
    frame(60)
    check("7 放開之後不再處理", k(v) == 0 and trailer.tests == 0 and close(k(trailer, 4), FULL))
    for _, fps in ipairs({ 60, 120, 144, 240 }) do
        v = one()
        trailer = vehicle({ y = 210.5, engine = false, driver = {}, speed = 10 })
        trailer.towedBy, v.towing, v.speed = v, trailer, 0
        body(trailer.x - 1, trailer.y - 2)
        for _ = 1, fps * 8 do frame(fps) end
        check("7 前車停住、後車還在滑，" .. fps .. " FPS：後車每秒還是 30 次", close(trailer.pushes[4] / 240, 1, 0.02), trailer.pushes[4] / 240)
    end
    v = one()
    local v2 = vehicle({ x = 150.5 })
    player(v2)
    body(v2.x + 1, v2.y + 2)
    frame(60)
    check("7 兩個本機玩家各開一台都不推", k(v) == 0 and k(v2) == 0, k(v2))
    frame(60)
    check("7 下一幀兩台都照原版", close(k(v), FULL) and close(k(v2), FULL), k(v2))
    for _, stopped in ipairs({ 1, 2 }) do
        v = one()
        v2 = vehicle({ x = 150.5 })
        player(v2)
        body(v2.x + 1, v2.y + 2)
        local still, moving = stopped == 1 and v or v2, stopped == 1 and v2 or v
        still.speed = 0
        for _ = 1, 144 * 8 do frame(144) end
        check("7 第 " .. stopped .. " 台停著時，另一台每秒還是 30 次", close(moving.pushes[1] / 240, 1, 0.02), moving.pushes[1] / 240)
    end

    section("8 掃描範圍")
    v = one({ z = 1 })
    body(v.x - 1, v.y - 2, nil, { z = 1 })
    frame(60)
    check("8 看車所在的樓層", k(v, 4) == 0, k(v, 4))
    v = one()
    frame(60)
    check("8 整片掃一次，不重複", W.lookups == (2 * v:radius()) ^ 2, W.lookups)
    local short, wide
    for i = 40, 160 do
        local v3 = one({ l = f32(i * 0.05), wheels = {} })
        W.lookups, W.minX, W.maxX = 0, nil, nil
        frame(60)
        local r = v3:radius()
        if 100 - W.minX < r or W.maxX - 100 < r - 1 then short = i * 0.05 end
        if W.lookups > (2 * r) ^ 2 then wide = (wide or 0) + 1 end
    end
    check("8 車長 2～8 都不比原版少掃一圈", short == nil, short)
    check("8 只有剛好落在整數的車長才可能多掃一圈", (wide or 0) <= 4, wide)

    section("9 和別的 MOD")
    for _, c in ipairs({ { "DoomedRoadkillPhysics", true }, { "StableCorpseDriving", true }, { "StableCorpseDriving", false } }) do
        local id, client = c[1], c[2]
        local where = client and "多人" or "單人"
        v = one({ mods = { "Other", id }, client = client })
        frame(60)
        check("9 " .. where .. "裝了 " .. id .. " 就不啟用", #W.ticks == 0 and close(k(v), FULL) and MDFX_CorpseBumpGuard == nil)
        check("9 印一行說明讓給誰", printed("stands aside: mod " .. id) == 1 and #W.prints == 1, table.concat(W.prints, " | "))
    end
    v = one({ mods = { "DoomedRoadkillPhysics" }, client = false })
    frame(60)
    check("9 單人裝了 Mass Matters 照修（它在單人沒有作用）", k(v) == 0 and printed("stands aside") == 0, k(v))
    v = one({ mods = { "DoomedRoadkillPhysics", "StableCorpseDriving" }, client = false })
    frame(60)
    check("9 單人兩個都裝時讓給 Stable Corpse Driving", #W.ticks == 0 and printed("stands aside: mod StableCorpseDriving") == 1)
    v = one({ mods = { "MinidoracatFixesFor42", "Other" } })
    frame(60)
    check("9 其他 MOD 不影響", k(v) == 0)

    section("10 安裝與診斷")
    v = one()
    load()
    check("10 重複載入不疊", #W.ticks == 1)
    for _ = 1, 4 do frame(60) end
    check("10 第一次擋下推力記一行、只記一次", printed("limits corpse bumps under Base.StepVan to 30 per second") == 1 and #W.prints == 1, table.concat(W.prints, " | "))
    check("10 計數", MDFX_CorpseBumpGuard.hits == 2, MDFX_CorpseBumpGuard.hits)
    v = one()
    v.wheels = {}
    frame(60)
    check("10 附近有屍體但沒壓到，不記", #W.prints == 0 and MDFX_CorpseBumpGuard.hits == 0)
    for _, name in ipairs({ "Events", "getActivatedMods", "isClient", "getGameTime", "getCell", "getNumActivePlayers", "getSpecificPlayer", "instanceof" }) do
        newWorld()
        local ticks = W.ticks
        _G[name] = nil
        local ok = pcall(load)
        check("10 缺 " .. name .. " 時不安裝", ok and #ticks == 0 and printed("NOT installed") == 1, table.concat(W.prints, " | "))
    end

    section("11 自己出錯")
    for _, size in ipairs({ false, 4 }) do
        v, b = one({ data = { corpseSize = size or nil } })
        frame(60)
        frame(60)
        v.update = function(self) self.imp = {} end -- 只讓補丁那次呼叫出錯
        v.failOn = b
        local ok = pcall(frame, 60)
        check("11 錯誤不外洩（原值 " .. tostring(size or nil) .. "）", ok)
        check("11 欄位還原", b.data.corpseSize == (size or nil), b.data.corpseSize)
        check("11 印一行 disabled", printed("disabled after an internal error") == 1, table.concat(W.prints, " | "))
        v.failOn, v.tests, W.lookups = nil, 0, 0
        for _ = 1, 3 do frame(60) end
        check("11 之後不再執行（照原版）", v.tests == 0 and W.lookups == 0 and printed("disabled") == 1)
    end
    v, b = one({ data = { corpseSize = 4 } })
    v.update = function(self) self.imp = {} end
    v.failOn, v.failSilently = b, true
    check("11 原版內部出錯（沒有回傳值）也還原、停用、只印一次", pcall(frame, 60) and pcall(frame, 60) and pcall(frame, 60) and b.data.corpseSize == 4
        and printed("disabled after an internal error") == 1, table.concat(W.prints, " | "))
    v, b = one({ data = { corpseSize = 4 } })
    frame(60)
    b.data.corpseSize = 2 -- 上一幀已經還原過；之後別處出錯不能把舊值寫回去
    v.getX = function() error("boom") end
    v.update = function() end
    frame(60)
    check("11 不是暫改途中出錯時不動屍體", b.data.corpseSize == 2 and printed("disabled") == 1, b.data.corpseSize)

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "拿掉防重複載入", subs = { { "if MDFX_CorpseBumpGuard then return end", "" } } },
    { name = "形狀檢查不看 getActivatedMods", subs = { { " and getActivatedMods and", " and" } } },
    { name = "形狀檢查不看 instanceof", subs = { { "\n        and getNumActivePlayers and getSpecificPlayer and instanceof)", "\n        and getNumActivePlayers and getSpecificPlayer)" } } },
    { name = "不讓給 Mass Matters", subs = { { '"DoomedRoadkillPhysics", ', "" } } },
    { name = "不讓給 Stable Corpse Driving", subs = { { ', "StableCorpseDriving"', "" } } },
    { name = "單人也讓給 Mass Matters", subs = { { ' and (isClient() or id ~= "DoomedRoadkillPhysics") then', " then" } } },
    { name = "單人都不讓", subs = { { ' and (isClient() or id ~= "DoomedRoadkillPhysics") then', " and isClient() then" } } },
    { name = "形狀檢查不看 isClient", subs = { { " and isClient and getGameTime", " and getGameTime" } } },
    { name = "放行的那一幀也歸零", subs = { { "    if due then return end\n", "" } } },
    { name = "放行只維持一幀，不等物理步", subs = { { "if moved(v, i) then due = false end", "due = false" } } },
    { name = "放行不看前車座標", subs = { { "            if moved(v, i) then due = false end\n", "" } } },
    { name = "放行不看後車座標", subs = { { "            if towed and moved(towed, -1 - i) then due = false end\n", "" } } },
    { name = "前後車共用一格座標", subs = { { "moved(towed, -1 - i)", "moved(towed, i)" } } },
    { name = "放行沒有等待上限", subs = { { "    if waited >= STEP then due = false end\n", "" } } },
    { name = "等待的秒數不歸零", subs = { { "        waited = 0\n", "" } } },
    { name = "等待不累計", subs = { { "    waited = waited + dt\n", "" } } },
    { name = "等太久", subs = { { "local STEP = 0.01 ", "local STEP = 0.03 " } } },
    { name = "不看 x", subs = { { "x ~= lastX[key] or y ~= lastY[key]", "y ~= lastY[key]" } } },
    { name = "不看 y", subs = { { "x ~= lastX[key] or y ~= lastY[key]", "x ~= lastX[key]" } } },
    { name = "不記座標", subs = { { "    lastX[key], lastY[key] = x, y\n", "" } } },
    { name = "記住空的格子", subs = {
        { "if sq and sq:getDeadBody() then", "G.empty = G.empty or {} local key = xx .. ',' .. yy if not (sq and sq:getDeadBody()) then G.empty[key] = true end if not G.empty[key] then" } } },
    { name = "每秒 60 次", subs = { { "local PERIOD = 1 / 30 ", "local PERIOD = 1 / 60 " } } },
    { name = "每秒 25 次", subs = { { "local PERIOD = 1 / 30 ", "local PERIOD = 1 / 25 " } } },
    { name = "還沒套用就再換一次放行", subs = { { "if not due and credit >= PERIOD then", "if credit >= PERIOD then" } } },
    { name = "累計的秒數沒有上限", subs = { { "credit = min(credit + dt, 2 * PERIOD)", "credit = credit + dt" } } },
    { name = "放行後多出來的秒數丟掉", subs = { { "        credit = credit - PERIOD\n", "        credit = 0\n" } } },
    { name = "不看 FPS", subs = { { "getGameTime():getPhysicsSecondsSinceLastUpdate()", "1 / 60" } } },
    { name = "不看是不是駕駛", subs = { { "return v and v:isDriver(p) and v or nil", "return v or nil" } } },
    { name = "不看車速", subs = { { "v:getCurrentAbsoluteSpeedKmHour() < MIN_SPEED or ", "" } } },
    { name = "車速剛好 3 不算", subs = { { "KmHour() < MIN_SPEED", "KmHour() <= MIN_SPEED" } } },
    { name = "不看引擎", subs = { { " or not v:shouldCollideWithObjects() then", " then" } } },
    { name = "不管拖著的車", subs = { { "            if towed then mute(towed) end\n", "" } } },
    { name = "拖著的車看前車的車速", subs = { { "            mute(v)\n", "            mute(v)\n            if v:getCurrentAbsoluteSpeedKmHour() < MIN_SPEED then return end\n" } } },
    { name = "只看第一個本機玩家", subs = { { "local last = getNumActivePlayers() - 1", "local last = 0" } } },
    { name = "玩家還沒建好就出錯", subs = { { "local v = p and p:getVehicle()", "local v = p:getVehicle()" } } },
    { name = "只看地面層", subs = { { "cell:getGridSquare(xx, yy, z)", "cell:getGridSquare(xx, yy, 0)" } } },
    { name = "半徑少一圈", subs = { { "/ 2 + 1.3)", "/ 2 + 0.3)" } } },
    { name = "半徑多一圈", subs = { { "/ 2 + 1.3)", "/ 2 + 2.3)" } } },
    { name = "半徑只看車寬", subs = { { "max(ext:x(), ext:z())", "ext:x()" } } },
    { name = "只處理每一格的第一具", subs = { { "for j = 0, list:size() - 1 do", "for j = 0, 0 do" } } },
    { name = "不看是不是屍體", subs = { { 'if instanceof(body, "IsoDeadBody") then', "if body then" } } },
    { name = "縮小而不是歸零", subs = { { "data.corpseSize = 0\n", "data.corpseSize = 0.3\n" } } },
    { name = "不還原", subs = { { "                        data.corpseSize = heldSize\n", "" } } },
    { name = "還原成 1 而不是拿掉", subs = { { "                        data.corpseSize = heldSize\n", "                        data.corpseSize = heldSize or 1\n" } } },
    { name = "聲音多放一次", subs = { { "testCollisionWithCorpse(body, false)", "testCollisionWithCorpse(body, true)" } } },
    { name = "沒壓到也記", subs = { { "if wheels > 0 then", "if true then" } } },
    { name = "每次都記", subs = { { "if G.hits == 1 then", "if true then" } } },
    { name = "拿掉 pcall", subs = { { "local ok, err = pcall(tick)", "local ok, err = true, tick()" } } },
    { name = "出錯時不還原", subs = { { "        if held then held.corpseSize = heldSize end\n", "" } } },
    { name = "出錯時不管有沒有在改", subs = { { "                        held = nil\n", "" } } },
    { name = "出錯後不停用", subs = { { "        disabled = true\n", "" } } },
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
    print = realPrint
    if baseFailures > 0 then
        realPrint(string.format("沒有突變的套件就有 %d/%d 項轉紅，先修好再跑突變", baseFailures, baseChecks))
        os.exit(1)
    end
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
