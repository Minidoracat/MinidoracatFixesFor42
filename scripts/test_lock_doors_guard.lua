-- MDFX_LockDoorsGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_lock_doors_guard.lua [--mutants]
--
-- 以最小 stub 重現 vanilla ISLockDoors:complete 的乘客門迴圈（:37-51，含 :46
-- 對 VehiclePart 做 .. 的爆點與邊走邊寫的部分更新），驗證：
--   * isServer() 為假時完全不安裝（client／單人零介入）
--   * 坐在這台車上、所有乘客門都有門時完全透傳（每扇門都上鎖、回傳值原樣、不印診斷）
--   * 有部件沒有門時：原函式不被呼叫、回 false、**一扇門都沒被動**（無部分更新）、
--     診斷恰一次、訊息用 getId()／getScriptName() 而不是對 userdata 做 ..；最後一個座位也查到
--   * 沒坐在這台車上（沒坐車、坐別台）：回 false、原函式不被呼叫、一扇門都沒動，記一行（車、玩家、SteamID）；
--     先查坐車再預掃；每個連線 20 行＋一行額度提示，記住的連線到 500 個整表重來；記 log 出錯照樣拒絕、印一次
--   * vehicle 為 nil 時原樣透傳（vanilla :34-36 自己回 false）
--   * 原函式因其他原因拋錯時原樣外洩（不吞不認識的錯誤）
--   * 重複載入不疊 wrapper；後載 MOD 整支替換後 OnGameBoot 復查會重新包裝
--   * vanilla 結構缺席時不亂補、不炸
--   * 除了 marker 與 complete 外，不動 ISLockDoors 任何既有成員
--   * 對照組：stub vanilla 對無門部件確實拋 __concat，且之前的門已經被鎖（部分更新）
-- --mutants：先跑一次沒突變的套件（要全綠），再逐一抽掉每道防線（含 MDFX_Guard 骨架），確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = {
    fix = readFile(S.SERVER_FIXES .. "MDFX_LockDoorsGuard.lua"),
    guard = readFile(S.GUARD),
}

local calls

-- vanilla :33-67 的乘客門迴圈（保留邊走邊寫與 :46 的 concat 爆點）
local function vanillaComplete(self)
    calls.complete = calls.complete + 1
    if self.vehicle == nil then
        return false
    end
    for seat = 1, self.vehicle:getMaxPassengers() do
        local part = self.vehicle:getPassengerDoor(seat - 1)
        if part then
            if not part:getDoor() then
                -- vanilla :46：對 VehiclePart 做 .. → __concat not defined
                print('part ' .. part .. ' has no door')
                return
            end
            if not part:getDoor():isLockBroken() then
                part:getDoor():setLocked(self.locked)
            end
            self.vehicle:transmitPartDoor(part)
        end
    end
    return true
end

-- VehiclePart stub：hasDoor=false 重現「有部件、沒有門」；
-- 對它做 .. 會像 Kahlua 的 userdata 一樣拋錯（Lua 5.4 對無 __concat 的 table 同樣拋）
local function newPart(id, hasDoor)
    local p = { lockedTo = nil, transmits = 0 }
    p.getId = function() return id end
    if hasDoor then
        local door = {}
        door.isLockBroken = function() return false end
        door.setLocked = function(_, v) p.lockedTo = v end
        p.getDoor = function() return door end
    else
        p.getDoor = function() return nil end
    end
    return p
end

-- parts: array of VehiclePart stub or false（該座位沒有門部件）
-- o.seat：nil＝坐在這台車上，"none"＝沒坐車，"other"＝坐在別台車上；其餘是玩家身分
local function newAction(parts, o)
    o = o or {}
    local a = { locked = true }
    if parts then
        a.vehicle = {
            getMaxPassengers = function() return #parts end,
            getPassengerDoor = function(_, seat)
                local p = parts[seat + 1]
                if p == false then return nil end
                return p
            end,
            transmitPartDoor = function(_, part) part.transmits = part.transmits + 1 end,
            getScriptName = function() return "W900" end,
            getScript = function() return { getName = function() return "Base.W900" end } end,
            getId = function() return 7 end,
            getX = function() return 100.5 end,
            getY = function() return 200.5 end,
            getZ = function() return 0 end,
        }
    end
    local seated = a.vehicle
    if o.seat == "none" then seated = nil elseif o.seat == "other" then seated = {} end
    a.character = {
        getVehicle = function() return seated end,
        getUsername = function() return o.name or "tester" end,
        getOnlineID = function() return o.onlineID or 3 end,
        getSteamID = function()
            if o.steamError then error("boom steam") end
            return o.steam or 76561198000000000
        end,
    }
    return a
end

local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if cond then
            if not quiet then realPrint("  PASS  " .. label) end
        else
            failures = failures + 1
            if not quiet then realPrint("  FAIL  " .. label .. (detail and ("  — " .. tostring(detail)) or "")) end
        end
    end
    local function section(title)
        if not quiet then realPrint(title) end
    end

    local function resetEnv(asServer)
        S.reset({ server = asServer })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        calls = { complete = 0 }
        ISLockDoors = {
            complete = vanillaComplete,
            someOtherMember = "keep",
        }
    end
    local function loadFix()
        assert(load(srcs.fix, "=MDFX_LockDoorsGuard.lua"))()
    end
    local function run(a) return pcall(ISLockDoors.complete, a) end
    local function refusals() return S.printCount("MDFX_LockDoorsGuard refused locking or unlocking the doors") end
    local function dump() return table.concat(S.prints, " | ") end

    -- ── 1. client／單人：完全不安裝 ────────────────────────────────
    section("[1] isServer() 為假時零介入")
    resetEnv(false)
    loadFix()
    check("1 不包裝 complete", ISLockDoors.complete == vanillaComplete)
    check("1 不留 marker", ISLockDoors.MDFX_lockDoorsGuard == nil)

    -- ── 2. 全部有門：完全透傳 ──────────────────────────────────────
    section("[2] 坐在這台車上、每個乘客門都有門 → 透傳")
    resetEnv(true)
    loadFix()
    local p1, p2 = newPart("door1", true), newPart("door2", true)
    local ok, ret = run(newAction({ p1, p2 }))
    check("2 不拋例外", ok)
    check("2 原函式恰一次", calls.complete == 1)
    check("2 回傳值原樣", ret == true)
    check("2 兩扇門都上鎖並同步", p1.lockedTo == true and p2.lockedTo == true
        and p1.transmits == 1 and p2.transmits == 1)
    check("2 不印診斷", not S.printed("[MinidoracatFixes]"), dump())

    resetEnv(true)
    loadFix()
    p1 = newPart("door1", true)
    ok, ret = run(newAction({ false, p1, false }))
    check("2 座位沒有門部件時照樣透傳", ok and ret == true and p1.lockedTo == true)
    check("2 不印診斷", not S.printed("[MinidoracatFixes]"), dump())

    -- ── 3. 有部件沒有門：主閘 ──────────────────────────────────────
    section("[3] 部件沒有門")
    resetEnv(true)
    loadFix()
    p1 = newPart("door1", true)
    local bad = newPart("trunkdoor", false)
    p2 = newPart("door2", true)
    ok, ret = run(newAction({ p1, bad, p2 }))
    check("3 不拋例外", ok)
    check("3 回 false（vanilla :47 的中止語意）", ret == false)
    check("3 原函式未被呼叫", calls.complete == 0)
    check("3 一扇門都沒被動（無部分更新）",
        p1.lockedTo == nil and p2.lockedTo == nil and p1.transmits == 0 and p2.transmits == 0)
    check("3 印診斷", S.printed("[MinidoracatFixes]") and S.printed("ISLockDoors"))
    check("3 診斷帶定位資訊（part id ＋ 車型）", S.printed("trunkdoor@W900"))
    run(newAction({ newPart("x", false) }))
    check("3 診斷每 session 只印一次", S.printCount("[MinidoracatFixes]") == 1)
    resetEnv(true)
    loadFix()
    p1 = newPart("door1", true)
    ok, ret = run(newAction({ p1, newPart("last", false) }))
    check("3 沒有門的是最後一個座位：照樣擋下、一扇門都沒動",
        ok and ret == false and calls.complete == 0 and p1.lockedTo == nil and S.printed("last@W900"), dump())

    -- 對照組：同一形狀直打 stub vanilla → 拋錯，且第一扇門已經被鎖（部分更新）
    resetEnv(true)
    p1 = newPart("door1", true)
    ok = pcall(vanillaComplete, newAction({ p1, newPart("trunkdoor", false) }))
    check("3 對照組：vanilla :46 確實拋錯", not ok)
    check("3 對照組：之前的門已被鎖 → 這就是要防的部分更新", p1.lockedTo == true)

    -- ── 4. vehicle 為 nil：原樣透傳 ───────────────────────────────
    section("[4] vehicle 為 nil")
    resetEnv(true)
    loadFix()
    ok, ret = run(newAction(nil))
    check("4 交還 vanilla（vanilla :34-36 自己回 false）", ok and ret == false and calls.complete == 1)
    check("4 不印診斷", not S.printed("[MinidoracatFixes]"), dump())

    -- ── 5. 原函式因其他原因拋錯 → 原樣外洩 ───────────────────────
    section("[5] 不吞不認識的錯誤")
    resetEnv(true)
    ISLockDoors.complete = function() error("some future vanilla problem") end
    loadFix()
    local err
    ok, err = run(newAction({ newPart("door1", true) }))
    check("5 錯誤原樣外洩", not ok and tostring(err):find("some future vanilla problem", 1, true) ~= nil)
    check("5 不印診斷", not S.printed("[MinidoracatFixes]"))

    -- ── 6. 重複載入／後載 MOD 替換 ─────────────────────────────────
    section("[6] 重複載入與後載替換")
    resetEnv(true)
    loadFix()
    local wrapped = ISLockDoors.complete
    loadFix()
    check("6 不再包裝", ISLockDoors.complete == wrapped)
    S.fireBoot()
    check("6 OnGameBoot 復查也不重複包裝", ISLockDoors.complete == wrapped)
    run(newAction({ newPart("door1", true) }))
    check("6 原函式仍恰被呼叫一次", calls.complete == 1)

    -- 後載 MOD 整支替換（例如 W900 Semi-Truck 的 complete 包裝）
    local otherModCalls = 0
    ISLockDoors.complete = function() otherModCalls = otherModCalls + 1 return true end
    S.fireBoot()
    ok, ret = run(newAction({ newPart("x", false) }))
    check("6 替換後壞形狀仍被擋下", ok and ret == false and otherModCalls == 0)
    ok, ret = run(newAction({ newPart("door1", true) }, { seat = "none" }))
    check("6 替換後沒坐車仍被擋下", ok and ret == false and otherModCalls == 0)
    run(newAction({ newPart("door1", true) }))
    check("6 替換後正常路徑透傳到後載 MOD 的版本", otherModCalls == 1)

    -- ── 7. vanilla 缺席：不亂補、不炸 ──────────────────────────────
    section("[7] vanilla 缺席")
    resetEnv(true)
    ISLockDoors = nil
    ok = pcall(loadFix)
    check("7 表不存在時不炸", ok)
    check("7 印未安裝警告", S.printed("NOT installed"))
    check("7 不建立假表", ISLockDoors == nil)

    resetEnv(true)
    ISLockDoors.complete = nil
    ok = pcall(loadFix)
    check("7 complete 缺席時不炸也不亂補", ok and ISLockDoors.complete == nil)

    -- ── 8. 不動其他成員 ────────────────────────────────────────────
    section("[8] 成員快照")
    resetEnv(true)
    local before = S.snapshotKeys(ISLockDoors)
    loadFix()
    local extra = S.extraKeys(ISLockDoors, before, "MDFX_lockDoorsGuard")
    check("8 只新增 marker", #extra == 0, table.concat(extra, ","))
    check("8 既有成員保留", ISLockDoors.someOtherMember == "keep")

    -- ── 9. 沒坐在這台車上：拒絕 ───────────────────────────────────
    section("[9] 沒坐在這台車上")
    local function refused(label, parts, o)
        local n0 = refusals()
        local c0 = calls.complete
        local ok2, ret2 = run(newAction(parts, o))
        check(label .. "：回 false、原函式沒跑、記一行", ok2 and ret2 == false and calls.complete == c0 and refusals() == n0 + 1, dump())
    end
    resetEnv(true)
    loadFix()
    p1 = newPart("door1", true)
    refused("9 沒坐車", { p1 }, { seat = "none" })
    check("9 沒坐車：門沒動", p1.lockedTo == nil and p1.transmits == 0)
    refused("9 坐在別台車上", { newPart("door1", true) }, { seat = "other" })
    refused("9 沒坐車又有沒有門的部件：先報坐車", { newPart("x", false) }, { seat = "none" })
    check("9 先報坐車就不印無門診斷", not S.printed("has no door"), dump())
    check("9 拒絕行帶車、位置、玩家、SteamID、條目名",
        S.printed('[MinidoracatFixes] MDFX_LockDoorsGuard refused locking or unlocking the doors (not seated in this vehicle) of Base.W900 id=7 at 100,200,0 by player="tester" onlineID=3 steamid~76561198000000000 (#1). See docs/fixes.md MDFX_LockDoorsGuard'),
        dump())
    local hasLine = false
    for i = 1, #S.prints do
        if S.prints[i]:find("refused", 1, true) and S.prints[i]:find(".lua:", 1, true) then hasLine = true end
    end
    check("9 拒絕行不寫原版 <檔名>.lua:<行號>", not hasLine)

    resetEnv(true)
    loadFix()
    for _ = 1, 22 do run(newAction({ newPart("door1", true) }, { seat = "none" })) end
    check("9 同一個連線：20 行、一行額度提示、之後不記",
        refusals() == 20 and S.printCount("reached LOG_LIMIT for player=\"tester\"") == 1
            and S.printed("further refused door locks from this connection") and not S.printed("could not log"), dump())
    run(newAction({ newPart("door1", true) }, { seat = "none", onlineID = 4 }))
    check("9 別的連線照記", refusals() == 21 and S.printed("onlineID=4 steamid~76561198000000000 (#1)"), dump())
    for i = 1, 498 do run(newAction({ newPart("door1", true) }, { seat = "none", onlineID = 1000 + i })) end -- 連同 onlineID 3、4 共 500 個
    local n0 = refusals()
    run(newAction({ newPart("door1", true) }, { seat = "none" }))
    check("9 記住 500 個連線時額度照舊", refusals() == n0, S.prints[#S.prints])
    run(newAction({ newPart("door1", true) }, { seat = "none", onlineID = 1500 }))
    run(newAction({ newPart("door1", true) }, { seat = "none" }))
    local last = S.prints[#S.prints] or ""
    check("9 記住的連線超過 500 個就整表重來，額度跟著重算", last:find("onlineID=3 steamid~76561198000000000 (#1)", 1, true) ~= nil, last)

    resetEnv(true)
    loadFix()
    run(newAction({ newPart("x", false) }))
    p1 = newPart("door1", true)
    ok, ret = run(newAction({ p1 }, { seat = "none", steamError = true }))
    run(newAction({ newPart("door1", true) }, { seat = "none", steamError = true }))
    check("9 記 log 出錯：照樣拒絕、門沒動、印一次，和無門診斷分開印",
        ok and ret == false and calls.complete == 0 and p1.lockedTo == nil
            and S.printCount("could not log a refused door lock") == 1 and S.printed("has no door"), dump())

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local SEAT_BLOCK_END = "                    return false\n                end\n                local doorless"
local MUTANTS = {
    { name = "不載入修正", whole = "fix" },
    { name = "車是 nil 不先交給原函式", file = "fix", from = "                if self.vehicle == nil then return originals.complete(self) end\n", to = "" },
    { name = "不看坐車", file = "fix", from = "if self.character:getVehicle() ~= self.vehicle then", to = "if false then" },
    { name = "只看有沒有坐車", file = "fix", from = "if self.character:getVehicle() ~= self.vehicle then", to = "if self.character:getVehicle() == nil then" },
    { name = "沒坐車的拒絕回 true", file = "fix", from = SEAT_BLOCK_END, to = "                    return true\n                end\n                local doorless" },
    { name = "沒坐車仍呼叫原函式", file = "fix", from = SEAT_BLOCK_END, to = "                    return originals.complete(self)\n                end\n                local doorless" },
    { name = "拒絕不記 log", file = "fix", from = "if not pcall(logRefusal, self) then", to = "if false then" },
    { name = "記 log 不包 pcall", file = "fix", from = "if not pcall(logRefusal, self) then", to = "if not (logRefusal(self) or true) then" },
    { name = "記 log 出錯不印", file = "fix", from = 'MDFX_Guard.warnOnce("lockDoorsGuard:log", ', to = '(function() end)("lockDoorsGuard:log", ' },
    { name = "記 log 出錯與無門診斷共用 key", file = "fix", from = 'MDFX_Guard.warnOnce("lockDoorsGuard:log", ', to = 'MDFX_Guard.warnOnce("lockDoorsGuard", ' },
    { name = "封頂後仍往下算", file = "fix", from = "    if n == nil then return end\n", to = "" },
    { name = "不印額度提示", file = "fix", from = 'print("[MinidoracatFixes] " .. NAME .. " reached LOG_LIMIT for "', to = '(function() end)("[MinidoracatFixes] " .. NAME .. " reached LOG_LIMIT for "' },
    { name = "額度少一行", file = "fix", from = "if n > LOG_LIMIT then", to = "if n >= LOG_LIMIT then" },
    { name = "不傳記住連線的上限", file = "fix", from = "MDFX_Guard.refusalLog(LOG_LIMIT, MAX_TRACKED)", to = "MDFX_Guard.refusalLog(LOG_LIMIT)" },
    { name = "不預掃", file = "fix", from = "if not doorless then return originals.complete(self) end", to = "if true then return originals.complete(self) end" },
    { name = "預掃漏最後一個座位", file = "fix", from = "for seat = 1, vehicle:getMaxPassengers() do", to = "for seat = 1, vehicle:getMaxPassengers() - 1 do" },
    { name = "無門回 true", file = "fix", from = "                return false\n            end,", to = "                return true\n            end," },
    { name = "無門不印", file = "fix", from = 'MDFX_Guard.warnOnce("lockDoorsGuard", ', to = '(function() end)("lockDoorsGuard", ' },
    { name = "額度全機共用", file = "guard", from = 'local key = sid ~= "none" and (sid .. "|" .. id) or (id .. "|" .. tostring(p:getUsername()))', to = 'local key = "all"' },
    { name = "MDFX_Guard 拆掉 isServer() 閘門", file = "guard",
        from = 'if type(isServer) == "function" and isServer() then', to = "if true then" },
    { name = "MDFX_Guard 拆掉冪等 marker", file = "guard", from = "if cls[marker] == cls[anchor] then", to = "if false then" },
    { name = "MDFX_Guard 拆掉診斷節流", file = "guard", from = "if warned[key] then", to = "if false then" },
}

local function replaceOnce(src, from, to)
    local s, e = src:find(from, 1, true)
    if not s then return nil, "pattern not found: " .. from end
    if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
    return src:sub(1, s - 1) .. to .. src:sub(e + 1)
end

local function mutate(m)
    local srcs = { fix = SOURCES.fix, guard = SOURCES.guard }
    if m.whole then
        srcs[m.whole] = ""
        return srcs
    end
    local src, why = replaceOnce(srcs[m.file], m.from, m.to)
    if not src then return nil, why end
    srcs[m.file] = src
    return srcs
end

if arg and arg[1] == "--mutants" then
    -- 先確認沒突變的套件全綠：共同的失敗會讓每個突變都被算成抓到
    local okBase, baseChecks, baseFailures = pcall(runSuite, SOURCES, true)
    print = realPrint
    if not okBase or baseFailures ~= 0 then
        realPrint("BASELINE FAILED — " .. (okBase and (baseFailures .. "/" .. baseChecks .. " 項失敗") or ("套件拋錯：" .. tostring(baseChecks))))
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if not srcs then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if not ok then
                broken = broken + 1
                realPrint("  BROKEN    " .. m.name .. " — 套件拋錯：" .. tostring(checks))
            elseif failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m.name, checks))
            else
                realPrint(string.format("  KILLED    %s（%d/%d 項轉紅）", m.name, failures, checks))
            end
        end
    end
    realPrint("")
    realPrint(string.format("%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCES, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
