-- MDFX_StaleFallGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_stale_fall_guard.lua [--mutants]
-- 先跑不帶 --mutants 的確認全綠：基準有紅的時候 mutants 會全部顯示 KILLED，是假的。
-- 假引擎照 42.22.2 反編譯快照，伺服器對遠端玩家每 tick 的先後：
--   updateRemotePlayer（IsoPlayer.java:6779-6782：z 與 lastZ 拉回 realz）
--   → IsoGameCharacter.updateInternal（:9079 setLastZ(getZ())）→ updateFalling（:9573-9615；setZ 同時 setLastZ，
--     IsoMovingObject.java:529-535，所以 :9613 llz 記到的是這一 tick 下墜後的高度）
--   → :9235 setLastZ(getZ()) → 所有玩家更新完才 OnTick（IngameState.java:1535 IsoWorld.update → :1562 onTick）。
-- 每 tick 的下墜增量照實測：timeDelta × 0.16 ≈ 0.0156，速度每 tick 加約 0.078；newWorld({ dt = … }) 可模擬慢伺服器。
local SRC_PATH = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/"
    .. "42/media/lua/server/Fixes/MDFX_StaleFallGuard.lua"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCE = readFile(SRC_PATH)
local realPrint = print
local loadSource = loadstring or load

local ISO_G = 5.0010414
local DT, INC
local function threshold(h) return ISO_G * math.sqrt(h * 2 / ISO_G) end
local LIGHT, LETHAL = threshold(0.35), threshold(3.5)

local W

local function newWorld(o)
    o = o or {}
    local mode = o.mode or "server"
    W = { prints = {}, players = {}, handlers = {} }
    DT = o.dt or 0.0156
    INC = ISO_G * DT
    MDFX_StaleFallGuard = nil
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        W.prints[#W.prints + 1] = table.concat(parts, "\t")
    end
    isServer = function() return mode == "server" end
    Events = o.noEvent and {} or { OnTick = { Add = function(fn) W.handlers[#W.handlers + 1] = fn end } }
    getOnlinePlayers = not o.noPlayersApi and function()
        local list = {}
        function list:size() return #W.players end
        function list:get(i) return W.players[i + 1] end
        return list
    end or nil
end

-- 遠端玩家：realz＝最後收到的封包高度，floor＝伺服器在那個位置找到的地板高度
local function player(name)
    local p = { name = name or "alice", dead = false, realz = 0, floor = 0, climbing = false,
        z = 0, lz = 0, llz = 0, lfs = 0, ft = 0, lands = {}, writes = 0 }
    function p:getUsername() return self.name end
    function p:isDead() return self.dead end
    function p:getLlz() return self.llz end
    function p:getLastFallSpeed() return self.lfs end
    function p:setLastFallSpeed(v) self.lfs = v; self.writes = self.writes + 1 end
    function p:setFallTime(v) self.ft = v; self.writes = self.writes + 1 end
    W.players[#W.players + 1] = p
    return p
end

-- 原版伺服器這一 tick 對遠端玩家做的事（欄位直接寫，不算守衛的寫入）
local function vanilla(p)
    p.z, p.lz = p.realz, p.realz
    p.lz = p.z
    if p.climbing then
        p.ft, p.lfs = 0, 0
        return
    end
    local fallSpeed = p.lfs + INC
    local fallDelta = p.lfs * DT + 2.5005207 * DT * DT
    local newZ = p.z - fallDelta
    local h = p.z - p.floor
    if newZ < p.floor then
        local impact = p.lfs + INC * (h / fallDelta)
        if impact > 1e-6 then p.lands[#p.lands + 1] = impact end
        p.z, p.ft, p.lfs = p.floor, 0, 0
    else
        p.z, p.ft, p.lfs = newZ, fallSpeed / ISO_G, fallSpeed
    end
    p.llz = p.z -- setZ 同時 setLastZ：:9613 記到的是下墜後的高度
    p.lz = p.z
end

local function step()
    for _, p in ipairs(W.players) do
        if not p.dead then vanilla(p) end
    end
    for _, h in ipairs(W.handlers) do h() end
end

local function set(p, realz, floor, climbing)
    p.realz, p.floor, p.climbing = realz, floor, climbing or false
end

-- 站在地面 → 爬繩上一層 → 翻欄杆時 stale 個 tick 收不到新位置 → 站上平台
local function ropeHop(p, stale)
    set(p, 0, 0)
    for _ = 1, 3 do step() end
    for i = 1, 10 do
        set(p, i * 0.0996, 0, true)
        step()
    end
    local seen, seenFt = 0, 0
    for _ = 1, stale do
        set(p, 0.996, 0)
        step()
        seen, seenFt = math.max(seen, p.lfs), math.max(seenFt, p.ft)
    end
    set(p, 1, 1)
    for _ = 1, 2 do step() end
    return seen, seenFt
end

local function maxLand(p)
    local m = 0
    for _, v in ipairs(p.lands) do m = math.max(m, v) end
    return m
end

local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end

local function printed(needle)
    local n = 0
    for _, line in ipairs(W.prints) do
        if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
end

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label,
                (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or ""))
        end
    end
    local function load(o)
        newWorld(o)
        assert(loadSource(src, "MDFX_StaleFallGuard"))()
    end

    -- 0 假引擎重現原版：卡 80 tick（約 8 秒）在平台上摔死、正常翻欄杆 7 tick 不受傷
    newWorld()
    local p = player()
    ropeHop(p, 80)
    check("0 原版卡 80 tick 落地是致命等級", maxLand(p) >= LETHAL and near(maxLand(p), 80 * INC, 1e-3), maxLand(p))
    newWorld()
    p = player()
    ropeHop(p, 7)
    check("0 原版正常翻欄杆落地不到輕摔", maxLand(p) > 0.5 and maxLand(p) < LIGHT, maxLand(p))

    -- 1 單人與多人客戶端：不安裝
    load({ mode = "client" })
    check("1 不是伺服器：不掛事件、不印", #W.handlers == 0 and #W.prints == 0)

    -- 2 引擎形狀不符：不安裝、印一行
    for _, opt in ipairs({ "noEvent", "noPlayersApi" }) do
        load({ [opt] = true })
        check("2 " .. opt .. "：不安裝、印 NOT installed", #W.handlers == 0 and printed("NOT installed") == 1)
    end

    -- 3 伺服器掛一個 OnTick；重複載入不再掛
    load()
    check("3 掛一個 OnTick、不印", #W.handlers == 1 and #W.prints == 0)
    assert(loadSource(src, "MDFX_StaleFallGuard"))()
    check("3 重複載入不再掛", #W.handlers == 1)

    -- 4 卡 80 tick：每個 OnTick 都歸零，落地不受傷；記一行原版會落地的速度與等級
    load()
    p = player()
    local seen, seenFt = ropeHop(p, 80)
    check("4 卡住期間每個 OnTick 後下墜速度都是 0", seen == 0, seen)
    check("4 卡住期間每個 OnTick 後下墜時間都是 0", seenFt == 0, seenFt)
    check("4 落地不受傷", maxLand(p) < LIGHT, maxLand(p))
    check("4 歸零 80 次", MDFX_StaleFallGuard.cleared == 80, MDFX_StaleFallGuard.cleared)
    check("4 記一行：帳號、擋下的速度、等級", printed("alice, " .. string.format("%.2f", 80 * INC) .. " held back (vanilla could have landed at up to Lethal)") == 1
        and printed("[MinidoracatFixes] MDFX_StaleFallGuard ") == 1, W.prints[1])

    -- 5 每次開機只記一行；連續兩次卡住
    ropeHop(p, 70)
    check("5 第二次卡住照樣歸零、不再記", maxLand(p) < LIGHT and #W.prints == 1, #W.prints)

    -- 6 原版的落地等級（每個等級各開一次機）
    for _, c in ipairs({ { 25, "Light" }, { 45, "Light" }, { 50, "Hard" }, { 63, "Hard" }, { 65, "Severe" }, { 76, "Lethal" } }) do
        load()
        p = player()
        ropeHop(p, c[1])
        check(string.format("6 卡 %d tick 記成 %s", c[1], c[2]), printed("up to " .. c[2] .. ")") == 1, W.prints[1])
    end
    load()
    p = player()
    ropeHop(p, 23)
    check("6 卡 23 tick（原版 1.79，差一點到輕摔）不記", #W.prints == 0, W.prints[1])

    -- 7 正常翻欄杆反覆多次：不記（加總每次落地重算）
    load()
    p = player()
    for _ = 1, 6 do ropeHop(p, 7) end
    check("7 正常翻欄杆 6 次：落地都更輕、不記", maxLand(p) < LIGHT and #W.prints == 0, W.prints[1])

    -- 8 站著、走動、爬繩：不寫任何東西
    load()
    p = player()
    set(p, 0, 0)
    for _ = 1, 20 do step() end
    for i = 1, 10 do
        set(p, i * 0.1, 0, true)
        step()
    end
    set(p, 1, 1)
    for _ = 1, 20 do step() end
    check("8 沒在掉的時候不寫", p.writes == 0 and MDFX_StaleFallGuard.cleared == 0, p.writes)

    -- 9 真的從平台走下去（一層）：用戶端高度一跨過整數層就是 0，伺服器不累積；扣血照用戶端送來的衝擊
    load()
    p = player()
    set(p, 1, 1)
    for _ = 1, 5 do step() end
    set(p, 0, 0)
    for _ = 1, 10 do step() end
    p.lands[#p.lands + 1] = 2.9 -- PlayerFallingState.processOnExit：DoLand(用戶端的衝擊)
    check("9 一層：守衛不寫、只有用戶端那一次落地", p.writes == 0 and #p.lands == 1 and p.lands[1] == 2.9, p.writes)

    -- 10 真的連摔三層：跨過整數層的那一 tick 不歸零，其餘歸零
    load()
    p = player()
    set(p, 3, 3)
    for _ = 1, 3 do step() end
    local keptOnDrop, clearedBetween = true, true
    for _, seg in ipairs({ { 2, 4 }, { 1, 4 } }) do
        for i = 1, seg[2] do
            set(p, seg[1], 0)
            step()
            if i == 1 and not (p.lfs > 0) then keptOnDrop = false end
            if i > 1 and p.lfs ~= 0 then clearedBetween = false end
        end
    end
    check("10 跨層那一 tick 留著原版的速度", keptOnDrop)
    check("10 同一層的其他 tick 歸零", clearedBetween)
    set(p, 0, 0)
    step()
    check("10 落地不受傷、不記", maxLand(p) < LIGHT and #W.prints == 0, maxLand(p))

    -- 11 第一次看到的玩家：沒有上一 tick 可比，不歸零；下一 tick 起歸零
    load()
    p = player()
    set(p, 0.996, 0)
    step()
    local first = p.lfs
    step()
    check("11 第一 tick 不歸零、第二 tick 歸零", near(first, INC) and p.lfs == 0, first)

    -- 12 高度往上（爬上來）也算沒往下掉
    load()
    p = player()
    set(p, 0, 0)
    step()
    set(p, 0.5, 0)
    step()
    check("12 高度變高：歸零", p.lfs == 0 and p.writes == 2, p.lfs)

    -- 13 死掉的玩家不碰
    load()
    p = player()
    set(p, 0.996, 0)
    step()
    step()
    p.dead, p.lfs, p.writes = true, 3, 0
    step()
    check("13 死掉的不寫", p.writes == 0 and p.lfs == 3)

    -- 14 兩位玩家各算各的：一位卡住、一位真的在摔
    load()
    local a, b = player("alice"), player("bob")
    set(a, 0.996, 0)
    set(b, 3, 3)
    step()
    step()
    set(b, 2, 0)
    step()
    check("14 卡住的歸零、跨層的留著", a.lfs == 0 and b.lfs > 0, string.format("%s %s", a.lfs, b.lfs))
    for _ = 1, 30 do step() end
    set(a, 1, 1)
    set(b, 2, 2)
    step()
    step()
    check("14 記的是卡住的那位", printed("alice, ") == 1 and printed("bob") == 0, W.prints[1])

    -- 15 出錯：停用、記一行，之後不再呼叫
    load()
    p = player()
    set(p, 0.996, 0)
    step()
    local calls = 0
    p.getLlz = function() calls = calls + 1; error("boom") end
    local ok = pcall(step)
    step()
    step()
    check("15 錯誤不外洩、停用、只記一行", ok and calls == 1 and printed("disabled after an internal error") == 1, calls)

    -- 16 慢伺服器（dt 0.08，約 2 tps）：跨層或第一次看到的那一 tick 沒歸零，下一 tick 多低 5 × dt²（0.03），照樣要歸零
    for _, start in ipairs({ "跨層", "第一次看到" }) do
        load({ dt = 0.08 })
        p = player()
        if start == "跨層" then
            set(p, 3, 3)
            for _ = 1, 3 do step() end
        end
        for _ = 1, 80 do
            set(p, 2, 0)
            step()
        end
        set(p, 2, 2)
        step()
        check("16 慢伺服器從" .. start .. "開始卡 80 tick：落地不受傷", maxLand(p) < LIGHT, maxLand(p))
    end

    return checks, failures
end

local MUTANTS = {
    { name = "拿掉防重複載入", subs = { { "if MDFX_StaleFallGuard then return end", "" } } },
    { name = "不是伺服器也安裝", subs = { { ' or not isServer() then return end', ' then return end' } } },
    { name = "形狀檢查不看事件", subs = { { "if not (event and event.Add and getOnlinePlayers) then", "if not getOnlinePlayers then" } } },
    { name = "形狀檢查不看 getOnlinePlayers", subs = { { "if not (event and event.Add and getOnlinePlayers) then", "if not (event and event.Add) then" } } },
    { name = "往下掉的容差是 0", subs = { { "local DROP = 0.5", "local DROP = 0" } } },
    { name = "往下掉的容差小到慢伺服器失效", subs = { { "local DROP = 0.5", "local DROP = 0.01" } } },
    { name = "往下掉的容差大到吞掉跨層", subs = { { "local DROP = 0.5", "local DROP = 1.5" } } },
    { name = "速度是 0 也寫", subs = { { "if v > 0 and prev and z > prev - DROP then", "if v >= 0 and prev and z > prev - DROP then" } } },
    { name = "不看第一次", subs = { { "if v > 0 and prev and z > prev - DROP then", "if v > 0 and z > (prev or 0) - DROP then" } } },
    { name = "高度往上不算", subs = { { "if v > 0 and prev and z > prev - DROP then", "if v > 0 and prev and math.abs(z - prev) < DROP then" } } },
    { name = "跨層也歸零", subs = { { "if v > 0 and prev and z > prev - DROP then", "if v > 0 and prev then" } } },
    { name = "不歸零速度", subs = { { "                p:setLastFallSpeed(0)\n", "" } } },
    { name = "不歸零下墜時間", subs = { { "                p:setFallTime(0)\n", "" } } },
    { name = "不記上一 tick 的高度", subs = { { "            lastZ[k] = z\n", "" } } },
    { name = "所有玩家共用一份", subs = { { "local k = p:getUsername()", "local k = \"all\"" } } },
    { name = "死掉的也處理", subs = { { "if p and not p:isDead() then", "if p then" } } },
    { name = "加總只記最後一次", subs = { { "held[k] = (held[k] or 0) + v", "held[k] = v" } } },
    { name = "一段結束不清加總", subs = { { "                held[k] = nil\n", "" } } },
    { name = "每次都記", subs = { { "if not logged and held[k] >= LIGHT then", "if held[k] >= LIGHT then" } } },
    { name = "沒到輕摔也記", subs = { { "if not logged and held[k] >= LIGHT then", "if not logged then" } } },
    { name = "等級順序顛倒", subs = { { 'local SEVERITY = { { speedFromHeight(3.5), "Lethal" }, { speedFromHeight(2.5), "Severe" },\n    { speedFromHeight(1.5), "Hard" }, { speedFromHeight(0.35), "Light" } }',
        'local SEVERITY = { { speedFromHeight(0.35), "Light" }, { speedFromHeight(1.5), "Hard" },\n    { speedFromHeight(2.5), "Severe" }, { speedFromHeight(3.5), "Lethal" } }' } } },
    { name = "致命門檻高度寫錯", subs = { { "speedFromHeight(3.5)", "speedFromHeight(4.5)" } } },
    { name = "重摔門檻高度寫錯", subs = { { "speedFromHeight(2.5)", "speedFromHeight(2.0)" } } },
    { name = "較重門檻高度寫錯", subs = { { "speedFromHeight(1.5)", "speedFromHeight(1.0)" } } },
    { name = "輕摔門檻高度寫錯", subs = { { "speedFromHeight(0.35)", "speedFromHeight(0.5)" } } },
    { name = "門檻公式少開根號", subs = { { "return 5.0010414 * math.sqrt(h * 2 / 5.0010414)", "return 5.0010414 * (h * 2 / 5.0010414)" } } },
    { name = "不計歸零次數", subs = { { "                G.cleared = G.cleared + 1\n", "" } } },
    { name = "拿掉 pcall", subs = { { "local ok, err = pcall(tick)", "local ok, err = true, tick()" } } },
    { name = "出錯後不停用", subs = { { "        disabled = true\n", "" } } },
    { name = "停用後照樣執行", subs = { { "    if disabled then return end\n", "" } } },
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
