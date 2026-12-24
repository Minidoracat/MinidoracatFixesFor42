-- MDFX_CorpseBumpGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_corpse_bump_guard.lua [--mutants]
--
-- 假引擎照 42.23.0 反編譯快照的順序跑每一幀：物理步（0.01 秒一步，推力每次重算後最多套一次）→ 車的 update
-- （清掉推力、breakingObjects 掃格子重算）→ OnTick。驗證：
--   * 60～240 FPS 每秒推力總量等於 30 FPS（FPS 穩定時）；30 FPS 以下、停車、沒人開、引擎沒開都照原版
--   * 屍體的 corpseSize 還原（原本沒有的還是沒有），呼叫原版出錯時也還原
--   * 同一個輪子壓到好幾具時和原版一樣以最後一具為準，剛倒下的也算；掛在後面的車（看它自己的車速）、分割畫面的兩台車都處理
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
    for i, imp in pairs(self.imp) do
        if imp.enable and not imp.applied then
            self.total[i] = (self.total[i] or 0) + imp.k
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
    local v = setmetatable({ name = opts.name or "Base.StepVan", x = opts.x or 100.5, y = opts.y or 200.5, z = opts.z or 0,
        speed = opts.speed or 30, engine = opts.engine ~= false, driver = opts.driver, imp = {}, total = {}, tests = 0,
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
    local dt = 1 / fps
    W.dt = math.min(dt, 1 / 12) -- FPSTracking：fpsMultiplier 上限 5
    W.acc = W.acc + W.dt
    while W.acc >= 0.01 do
        for _, v in ipairs(W.vehicles) do v:physicsStep() end
        W.acc = W.acc - 0.01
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

    section("1 60 FPS 的推力減半，屍體資料不留痕跡")
    local v, b = one()
    frame(60)
    check("1 推力是原版的一半", close(k(v), FULL / 2), k(v))
    check("1 只有壓到的輪子有推力", k(v, 2) == nil and k(v, 3) == nil and k(v, 4) == nil)
    check("1 modData 沒有多出欄位", next(b.data) == nil, b.data.corpseSize)
    check("1 輾過的聲音只有原版那一次", W.sounds == 1, W.sounds)
    frame(60)
    check("1 下一幀照樣減半（不會越乘越小）", close(k(v), FULL / 2), k(v))

    section("2 各種 FPS 的倍率")
    for _, c in ipairs({ { 20, 1 }, { 30, 1 }, { 45, 2 / 3 }, { 60, 0.5 }, { 75, 0.4 }, { 100, 0.3 }, { 120, 0.3 }, { 240, 0.3 } }) do
        v = one()
        frame(c[1])
        check("2 " .. c[1] .. " FPS", close(k(v), FULL * c[2], 1e-6), k(v) / FULL)
        if c[1] < 30 then check("2 " .. c[1] .. " FPS 什麼都不做", v.tests == 0 and W.lookups == 0) end
    end

    section("3 每秒推力總量")
    local function perSecond(fps)
        v = one()
        for _ = 1, fps * 4 do frame(fps) end
        return v.total[1] / 4
    end
    local ref = perSecond(30)
    check("3 30 FPS 的基準", close(ref, FULL * 30, 0.02), ref)
    for _, fps in ipairs({ 60, 75, 90, 100, 120, 144, 240 }) do
        local got = perSecond(fps)
        check("3 " .. fps .. " FPS 和 30 FPS 相差 3% 內", close(got, ref, 0.03), got / ref)
    end
    v = one()
    W.ticks = {}
    for _ = 1, 240 do frame(120) end
    check("3 對照：沒有補丁時 120 FPS 是 3.3 倍", close(v.total[1] / 2, ref * 100 / 30, 0.03), v.total[1] / 2 / ref)
    -- FPS 忽高忽低：{ 兩種幀長（毫秒）, 下限, 上限 }（對 30 FPS 的倍數；短於 10 毫秒的幀見檔頭已知限制）
    for _, c in ipairs({ { 12, 20, 0.95, 1.05 }, { 20, 33, 0.95, 1.05 }, { 5, 15, 0.45, 1.3 }, { 15, 5, 0.45, 1.3 } }) do
        v = one()
        for i = 1, 400 do frame(1000 / c[i % 2 == 1 and 1 or 2]) end
        local got = v.total[1] / (200 * (c[1] + c[2]) / 1000) / ref
        check(string.format("3 %d 與 %d 毫秒交替", c[1], c[2]), got >= c[3] and got <= c[4], got)
    end

    section("4 corpseSize 的原值")
    v, b = one({ data = { corpseSize = 4, meatRatio = 7 } })
    frame(60)
    check("4 牛（4）乘一半", close(k(v), FULL * 2), k(v))
    check("4 還原成 4、別的欄位不動", b.data.corpseSize == 4 and b.data.meatRatio == 7)
    v, b = one({ data = { corpseSize = 0 } })
    frame(60)
    check("4 小動物（0）還是 0", k(v) == 0 and b.data.corpseSize == 0, k(v))
    v, b = one({ data = { corpseSize = "big" } })
    frame(60)
    check("4 不認識的值照原版", close(k(v), -FULL) and b.data.corpseSize == "big" and printed("disabled") == 0, k(v))

    section("5 同一個輪子壓到好幾具")
    v, b = one()
    local last = body(v.x + 1.4, v.y + 2.6, { corpseSize = 3 }) -- 下一列格子，原版後掃到
    body(v.x + 1, v.y + 2, { corpseSize = 0.7 })               -- 和第一具同格，排在它後面
    v:update()
    local vanilla = v.imp[1].by
    check("5 前提：原版以最後掃到的為準", vanilla == last)
    frame(60)
    check("5 以同一具為準、乘一半", v.imp[1].by == vanilla and close(k(v), FULL * 3 / 2), k(v))
    v, b = one()
    last = body(v.x + 1, v.y + 2, { corpseSize = 2 })
    frame(60)
    check("5 同一格裡也以後面那具為準", v.imp[1].by == last and close(k(v), FULL), k(v))
    -- 原版先掃完一列（x）再換下一列（y）：左上那具（下一列）在右下那具之後
    v = one({ data = { corpseSize = 9 } })
    body(v.x + 1.6, v.y + 1.7, { corpseSize = 2 })
    last = body(v.x + 0.7, v.y + 2.6, { corpseSize = 3 })
    frame(60)
    check("5 先掃 x 再掃 y", v.imp[1].by == last and close(k(v), FULL * 3 / 2), k(v))
    v = one({ data = { corpseSize = 9 } })
    body(v.x + 0.4, v.y + 2)
    last = body(v.x + 1.6, v.y + 2, { corpseSize = 3 })
    frame(60)
    check("5 同一列由小到大", v.imp[1].by == last and close(k(v), FULL * 3 / 2), k(v))
    v = one({ data = { corpseSize = 4 } })
    frame(60)
    last = body(v.x + 1.4, v.y + 2.6, { corpseSize = 0 }) -- 剛倒在上一幀還是空的格子、原版後掃到
    frame(60)
    check("5 剛倒下的那具在後面時，當幀就以它為準", v.imp[1].by == last and k(v) == 0, k(v))
    v = one({ data = { corpseSize = 4 } })
    last = body(v.x + 1.4, v.y + 2.6, { corpseSize = "big" })
    frame(60)
    check("5 後面那具的值不認識時，照原版以它為準", v.imp[1].by == last and close(k(v), -FULL) and last.data.corpseSize == "big", k(v))
    v = one()
    for _, w in ipairs({ { -1, 2 }, { 1, -2 }, { -1, -2 } }) do body(v.x + w[1], v.y + w[2]) end
    frame(60)
    check("5 四個輪子都減半", close(k(v, 1), FULL / 2) and close(k(v, 2), FULL / 2) and close(k(v, 3), FULL / 2) and close(k(v, 4), FULL / 2))

    section("6 不該動的情況")
    v = one({ speed = 2.9 })
    frame(60)
    check("6 車速 2.9 不做事", v.tests == 0 and W.lookups == 0)
    v = one({ speed = 3 })
    frame(60)
    check("6 車速 3 照做", close(k(v), 0.065 * MASS / 2), k(v))
    v = one({ engine = false })
    frame(60)
    check("6 引擎沒開：原版不推，補丁也不推", v.tests == 0 and k(v) == nil)
    v = one({ driver = {} })
    frame(60)
    check("6 坐在副駕不處理", v.tests == 0 and close(k(v), FULL))
    newWorld()
    load()
    v = vehicle({ driver = {} })
    player(nil)
    body(v.x + 1, v.y + 2)
    frame(60)
    check("6 走路的人不處理別人的車", v.tests == 0 and close(k(v), FULL))
    newWorld()
    load()
    W.numPlayers = 1
    check("6 還沒有玩家時不出錯", pcall(frame, 60) and printed("disabled") == 0)
    v = one()
    local notBody = body(v.x + 1, v.y + 2, nil, { class = "IsoMannequin" }) -- 和屍體同一格
    notBody.getModData = function() error("not a corpse") end
    frame(60)
    check("6 躺在地上的其他東西跳過", close(k(v), FULL / 2) and printed("disabled") == 0)

    section("7 掛在後面的車、分割畫面")
    v = one()
    local trailer = vehicle({ y = 210.5, engine = false, driver = {} })
    trailer.towedBy, v.towing = v, trailer
    body(trailer.x - 1, trailer.y - 2)
    frame(60)
    check("7 拖著的車也減半", close(k(trailer, 4), FULL / 2) and close(k(v), FULL / 2), k(trailer, 4))
    v.speed, trailer.speed = 2, 10
    frame(60)
    check("7 前車急煞、後車還在滑：後車照樣減半", close(k(trailer, 4), 0.065 * MASS / 2) and k(v) == nil, k(trailer, 4))
    v.speed, trailer.speed = 10, 2
    frame(60)
    check("7 前車在動、後車沒動：只處理前車", close(k(v), 0.065 * MASS / 2) and trailer.tests == 0, trailer.tests)
    v.speed, trailer.speed = 30, 30
    v.towing, trailer.towedBy, trailer.engine = nil, nil, true
    frame(60)
    check("7 放開之後不再處理", trailer.tests == 0 and close(k(trailer, 4), FULL))
    v = one()
    local v2 = vehicle({ x = 150.5 })
    player(v2)
    body(v2.x + 1, v2.y + 2)
    frame(60)
    check("7 兩個本機玩家各開一台都減半", close(k(v), FULL / 2) and close(k(v2), FULL / 2), k(v2))

    section("8 掃描範圍")
    v = one({ z = 1 })
    body(v.x - 1, v.y - 2, nil, { z = 1 })
    frame(60)
    check("8 看車所在的樓層", close(k(v, 4), FULL / 2), k(v, 4))
    v = one()
    frame(60)
    check("8 每幀整片掃一次，不重複", W.lookups == (2 * v:radius()) ^ 2, W.lookups)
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
    check("9 單人裝了 Mass Matters 照修（它在單人沒有作用）", close(k(v), FULL / 2) and printed("stands aside") == 0, k(v))
    v = one({ mods = { "DoomedRoadkillPhysics", "StableCorpseDriving" }, client = false })
    frame(60)
    check("9 單人兩個都裝時讓給 Stable Corpse Driving", #W.ticks == 0 and printed("stands aside: mod StableCorpseDriving") == 1)
    v = one({ mods = { "MinidoracatFixesFor42", "Other" } })
    frame(60)
    check("9 其他 MOD 不影響", close(k(v), FULL / 2))

    section("10 安裝與診斷")
    v = one()
    load()
    check("10 重複載入不疊", #W.ticks == 1)
    frame(60)
    frame(60)
    check("10 第一次調整記一行、只記一次", printed("scaled a corpse bump under Base.StepVan to 50%") == 1 and #W.prints == 1, table.concat(W.prints, " | "))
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
        local tests
        v.update = function(self) self.imp = {} end -- 只讓補丁那次呼叫出錯
        v.failOn = b
        local ok = pcall(frame, 60)
        check("11 錯誤不外洩（原值 " .. tostring(size or nil) .. "）", ok)
        check("11 欄位還原", b.data.corpseSize == (size or nil), b.data.corpseSize)
        check("11 印一行 disabled", printed("disabled after an internal error") == 1, table.concat(W.prints, " | "))
        v.failOn, v.tests = nil, 0
        frame(60)
        check("11 之後不再執行（照原版）", v.tests == 0 and printed("disabled") == 1)
    end
    v, b = one({ data = { corpseSize = 4 } })
    v.update = function(self) self.imp = {} end
    v.failOn, v.failSilently = b, true
    check("11 原版內部出錯（沒有回傳值）也還原、停用、只印一次", pcall(frame, 60) and pcall(frame, 60) and b.data.corpseSize == 4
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
    { name = "30 FPS 以下也做事", subs = { { "    if scale >= 1 then return end\n", "" } } },
    { name = "倍率沒有下限", subs = { { "    scale = max(scale, MIN_SCALE)\n", "" } } },
    { name = "下限寫成 0.25", subs = { { "local MIN_SCALE = 0.3 ", "local MIN_SCALE = 0.25 " } } },
    { name = "倍率不看 FPS", subs = { { "local scale = 30 * getGameTime():getPhysicsSecondsSinceLastUpdate()", "local scale = 0.5" } } },
    { name = "不看是不是駕駛", subs = { { "if v and v:isDriver(p) then", "if v then" } } },
    { name = "不看車速", subs = { { "v:getCurrentAbsoluteSpeedKmHour() < MIN_SPEED or ", "" } } },
    { name = "車速剛好 3 不算", subs = { { "KmHour() < MIN_SPEED", "KmHour() <= MIN_SPEED" } } },
    { name = "不看引擎", subs = { { " or not v:shouldCollideWithObjects() then", " then" } } },
    { name = "不管拖著的車", subs = { { "            if towed then soften(towed, scale) end\n", "" } } },
    { name = "拖著的車看前車的車速", subs = { { "            soften(v, scale)\n", "            soften(v, scale)\n            if v:getCurrentAbsoluteSpeedKmHour() < MIN_SPEED then return end\n" } } },
    { name = "只看第一個本機玩家", subs = { { "for i = 0, getNumActivePlayers() - 1 do", "for i = 0, 0 do" } } },
    { name = "玩家還沒建好就出錯", subs = { { "local v = p and p:getVehicle()", "local v = p:getVehicle()" } } },
    { name = "只看地面層", subs = { { "cell:getGridSquare(xx, yy, z)", "cell:getGridSquare(xx, yy, 0)" } } },
    { name = "半徑少一圈", subs = { { "/ 2 + 1.3)", "/ 2 + 0.3)" } } },
    { name = "半徑多一圈", subs = { { "/ 2 + 1.3)", "/ 2 + 2.3)" } } },
    { name = "半徑只看車寬", subs = { { "max(ext:x(), ext:z())", "ext:x()" } } },
    { name = "先掃 y 再掃 x", subs = {
        { "for yy = y - r, y + r - 1 do\n        for xx = x - r, x + r - 1 do", "for xx = x - r, x + r - 1 do\n        for yy = y - r, y + r - 1 do" } } },
    { name = "y 由大到小", subs = { { "for yy = y - r, y + r - 1 do", "for yy = y + r - 1, y - r, -1 do" } } },
    { name = "x 由大到小", subs = { { "for xx = x - r, x + r - 1 do", "for xx = x + r - 1, x - r, -1 do" } } },
    { name = "同一格由後往前", subs = { { "for j = 0, list:size() - 1 do", "for j = list:size() - 1, 0, -1 do" } } },
    { name = "不看是不是屍體", subs = { { 'if instanceof(body, "IsoDeadBody") then', "if body then" } } },
    { name = "不認識的 corpseSize 也算", subs = { { 'if size == nil or type(size) == "number" then', "if true then" } } },
    { name = "不認識的 corpseSize 整具跳過", subs = { { "                        local data = body:getModData()\n", '                        local data = body:getModData()\n                        if type(data.corpseSize) == "string" then break end\n' } } },
    { name = "沒有欄位的屍體跳過", subs = { { 'if size == nil or type(size) == "number" then', 'if type(size) == "number" then' } } },
    { name = "不管原本的 corpseSize", subs = { { "(size or 1) * scale", "scale" } } },
    { name = "不還原", subs = { { "                        data.corpseSize = size\n", "" } } },
    { name = "還原成 1 而不是拿掉", subs = { { "                        data.corpseSize = size\n", "                        data.corpseSize = size or 1\n" } } },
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
