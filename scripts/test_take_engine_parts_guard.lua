-- MDFX_TakeEnginePartsGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_take_engine_parts_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/Vehicles/TimedActions/ISTakeEngineParts.lua（PZ_HOME 可改安裝目錄），complete 本體全部由原版做；
-- Java 端照形狀模擬：零件（VehiclePart）、車與車輛腳本、引擎區（getAreaById 的長寬、getAreaCenter 的中心）、
-- 物品（最外層容器、標籤、耐久）、玩家（機械等級、主背包、位置、SteamID）。
-- 驗證：
--   * 原版 complete 開頭的形狀（對版前提）
--   * isServer() 為假時完全不安裝
--   * 五項都符合時透傳（原函式一次、零件與車況照原版、不印任何訊息）；邊界：車況 11、等級剛好等於要求、距離剛好在界內（沿 X 與沿 Y）
--   * 距離門檻跟著引擎區大小走：同一個距離，大的引擎區放行、小的拒絕；距離量到引擎區中心，不是車身原點
--   * 五項各自不符時：回 false、原函式不被呼叫、零件數、經驗、車況、同步都不變，記一行（原因、零件、車、玩家、SteamID）
--   * 先查零件再查物品；物品、零件或車是 nil 時交給原函式；物品要在主背包（巢狀袋子算），已不在身上的袋子不算
--   * 檢查本身出錯與讀不到引擎區時各印一次（引擎區以車種計；讀不到引擎區時其他項照查）；ItemTag 或 ItemTag.WRENCH 不在時另印一次、其他項照查
--   * log 額度以連線計（SteamID|onlineID，非 Steam 用 onlineID|名稱；改名不換額度），名稱去掉控制字元與引號、截長；記 log 出錯
--     （含格式化距離出錯）照樣拒絕；記住的連線到上限前額度照舊，超過就整表重來；距離那一道附上距離與門檻
--   * 原函式自己的錯原樣外洩；重複載入不疊 wrapper；後載 MOD 整支替換後 OnGameBoot 復查重新包裝；形狀不符印 NOT installed
-- --mutants：先跑一次沒突變的套件（要全綠），再逐一抽掉每道防線（含 MDFX_Guard 骨架），確認至少一項檢查轉紅；
-- 突變後套件本身拋錯算 BROKEN。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint

local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = {
    vanilla = readFile(PZ_HOME .. "/media/lua/shared/Vehicles/TimedActions/ISTakeEngineParts.lua"),
    fix = readFile(S.SERVER_FIXES .. "MDFX_TakeEnginePartsGuard.lua"),
    guard = readFile(S.GUARD),
}

local W -- 這一輪的假世界：原函式次數、給出的零件數、經驗、車況同步次數

-- 車在 (100,100)；引擎區中心 (100,97)（cdx 可把中心沿 X 移開），長寬預設 6×8：半對角線 5，加 2 格餘裕＝7
local function newVehicle(o)
    local v = { _class = "BaseVehicle", x = o.vx or 100, y = o.vy or 100, z = 0 }
    local area = { getW = function() return o.areaW or 6 end, getH = function() return o.areaH or 8 end }
    local script = {}
    function script:getEngineRepairLevel() return 4 end
    function script:getName() return o.scriptName or "Base.CarNormal" end
    function script:getAreaById(id)
        if o.areaError then error("boom area") end
        if id == "Engine" and not o.noArea then return area end
    end
    function v:getScript() return script end
    function v:getMechanicalID() return "M1" end
    function v:getId() return 7 end
    function v:getX() return self.x end
    function v:getY() return self.y end
    function v:getZ() return self.z end
    function v:transmitPartCondition() W.transmits = W.transmits + 1 end
    function v:getAreaCenter(id)
        if id == "Engine" and not o.noArea then
            return { getX = function() return v.x + (o.cdx or 0) end, getY = function() return v.y - 3 end }
        end
    end
    return v
end

local function newPart(id, cond, v)
    local part = { _class = "VehiclePart", id = id, cond = cond }
    function part:getId() return self.id end
    function part:getCondition() return self.cond end
    function part:setCondition(c) self.cond = c end
    function part:getArea() return id == "Engine" and "Engine" or "SeatFrontLeft" end
    function part:getVehicle() return v end
    return part
end

local function newPlayer(o)
    local p = { _class = "IsoPlayer", x = o.px or 100, y = o.py or 96, z = 0, level = o.level or 5, mech = {},
        name = o.name or "tester", onlineID = o.onlineID or 3, steam = o.steam or 76561198000000000 }
    p.inv = { AddItems = function(_, _, n) W.parts = W.parts + n return {} end }
    function p:getInventory() return self.inv end
    function p:getPerkLevel() return self.level end
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getZ() return self.z end
    function p:sendObjectChange() end
    function p:addMechanicsItem(k) self.mech[k] = true end
    function p:getMechanicsItem(k) return self.mech[k] end
    function p:getUsername() return self.name end
    function p:getOnlineID() return self.onlineID end
    function p:getSteamID()
        if o.steamError then error("boom steam") end
        return self.steam
    end
    return p
end

-- where：player（主背包，最外層容器就是角色的 getInventory()）、other（別的角色身上）、floor（地上，最外層容器是 nil）、
-- stale（已不在身上的袋子：最外層容器是袋子自己的，parent 還指著這個角色）
local function newItem(p, o)
    local item = { _class = "InventoryItem" }
    local other = newPlayer({})
    function item:getOutermostContainer()
        if o.where == "floor" then return nil end
        if o.where == "other" then return other:getInventory() end
        if o.where == "stale" then return { getParent = function() return p end } end
        return p:getInventory()
    end
    function item:hasTag(t) return t == "Wrench" and o.tag ~= false end
    function item:getCondition() return o.icond or 5 end
    function item:getID() return 42 end
    return item
end

-- 伺服器上的拿取引擎零件動作（原版 new() 由零件取車）
local function newAction(o)
    o = o or {}
    local v = newVehicle(o)
    local p = newPlayer(o)
    local part = o.part or newPart(o.partId or "Engine", o.cond or 100, v)
    local item = o.item
    if item == nil and not o.noItem then item = newItem(p, o) end
    local a = ISTakeEngineParts:new(p, part, item, 300)
    if o.noVehicle then a.vehicle = nil end
    return a
end

-- ── 測試套件（--mutants 以突變後的原始碼重跑同一套）──────────────────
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

    local vanillaComplete
    -- 重設全域、照載原版；原函式外面包一層計數（等同原版本體，只多記呼叫次數）
    local function resetEnv(asServer)
        S.reset({ server = asServer })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { original = 0, parts = 0, xp = 0, transmits = 0 }
        require = function() end
        Perks = { Mechanics = "Mechanics" }
        ItemTag = { WRENCH = "Wrench" }
        IsoObjectChange = { MECHANIC_ACTION_DONE = "done" }
        ZombRand = function(a) return math.max(1, math.floor(a)) end
        addXp = function(_, _, n) W.xp = W.xp + n end
        sendAddItemsToContainer = function() end
        getText = function(s) return s end
        getGameTime = function()
            return { getCalender = function() return { getTimeInMillis = function() return 0 end } end }
        end
        ISBaseTimedAction = {}
        function ISBaseTimedAction:derive(type)
            local cls = { Type = type }
            cls.__index = cls
            return cls
        end
        function ISBaseTimedAction.new(cls, character) return setmetatable({ character = character }, cls) end
        ISTakeEngineParts = nil
        assert(load(srcs.vanilla, "=ISTakeEngineParts.lua"))()
        local body = ISTakeEngineParts.complete
        vanillaComplete = function(self)
            W.original = W.original + 1
            return body(self)
        end
        ISTakeEngineParts.complete = vanillaComplete
        ISTakeEngineParts.someOtherMember = "keep"
    end
    local function loadFix()
        assert(load(srcs.fix, "=MDFX_TakeEnginePartsGuard.lua"))()
    end
    local function run(a) return pcall(ISTakeEngineParts.complete, a) end
    local function refusals() return S.printCount("MDFX_TakeEnginePartsGuard refused taking engine parts") end
    local function dump() return table.concat(S.prints, " | ") end
    -- 拒絕：回 false、原函式沒跑、什麼都沒變、記了一行帶原因
    local function refused(label, o, why)
        local before = refusals()
        local a = newAction(o)
        local cond = a.part:getCondition()
        local w0 = { original = W.original, parts = W.parts, xp = W.xp, transmits = W.transmits }
        local ok, ret = run(a)
        check(label .. "：回 false、原函式沒跑",
            ok and ret == false and W.original == w0.original, tostring(ret) .. " original=" .. W.original)
        check(label .. "：零件數、經驗、車況、同步都不變",
            W.parts == w0.parts and W.xp == w0.xp and a.part:getCondition() == cond and W.transmits == w0.transmits)
        check(label .. "：記一行、原因是 " .. why,
            refusals() == before + 1 and S.prints[#S.prints]:find("(" .. why, 1, true) ~= nil, dump())
    end
    local function passed(label, o)
        local w0 = { original = W.original, parts = W.parts }
        local a = newAction(o)
        local ok, ret = run(a)
        check(label .. "：原函式一次、給零件、引擎車況歸 0",
            ok and ret == true and W.original == w0.original + 1 and W.parts > w0.parts and a.part:getCondition() == 0,
            tostring(ret) .. " original=" .. W.original .. " parts=" .. W.parts)
    end

    -- 0 ───────────────────────────────────────────────────────────
    section("[0] 原版形狀")
    resetEnv(true)
    check("0 原版 complete 開頭的形狀",
        SOURCES.vanilla:find("if not self.part then%s+print%('no such part Engine'%)%s+return false%s+end%s+local cond = self.part:getCondition%(%);") ~= nil)
    local a, ok, ret

    -- 1 ───────────────────────────────────────────────────────────
    section("[1] isServer() 為假時零介入")
    resetEnv(false)
    loadFix()
    S.fireBoot()
    check("1 不包裝 complete", ISTakeEngineParts.complete == vanillaComplete)
    check("1 不留 marker", ISTakeEngineParts.MDFX_takeEnginePartsGuard == nil)
    check("1 不印訊息", #S.prints == 0, dump())

    -- 2 ───────────────────────────────────────────────────────────
    section("[2] 五項都符合時透傳")
    resetEnv(true)
    loadFix()
    passed("2 引擎、扳手、車況 100、等級 5、離中心 1 格", {})
    passed("2 邊界：車況 11", { cond = 11 })
    passed("2 邊界：等級剛好等於要求", { level = 4 })
    passed("2 邊界：距離剛好在界內", { py = 104 })
    passed("2 邊界：沿 X 剛好在界內", { px = 107, py = 97 })
    passed("2 引擎區大的車：離中心 6 格放行", { px = 106, py = 97, areaW = 8, areaH = 8 })
    passed("2 引擎區中心不在車身原點：站在引擎區中心", { cdx = 10, px = 110, py = 97 })
    passed("2 邊界：扳手耐久 1", { icond = 1 })
    check("2 不印任何訊息", #S.prints == 0, dump())

    -- 3 ───────────────────────────────────────────────────────────
    section("[3] 五項各自不符：拒絕")
    resetEnv(true)
    loadFix()
    refused("3 車門", { partId = "DoorFrontLeft" }, "not the engine")
    refused("3 輪胎", { partId = "TireFrontLeft" }, "not the engine")
    refused("3 不是 VehiclePart", { part = { getId = function() return "Engine" end, getVehicle = function() return newVehicle({}) end,
        getCondition = function() return 100 end } }, "not the engine")
    refused("3 不是引擎又沒扳手：先報零件", { partId = "DoorFrontLeft", tag = false }, "not the engine")
    refused("3 物品在地上", { where = "floor" }, "no usable wrench")
    refused("3 物品在別的角色身上", { where = "other" }, "no usable wrench")
    refused("3 物品在已不在身上的袋子裡", { where = "stale" }, "no usable wrench")
    refused("3 物品沒有扳手標籤", { tag = false }, "no usable wrench")
    refused("3 扳手耐久 0", { icond = 0 }, "no usable wrench")
    refused("3 物品型別不符", { item = 5 }, "no usable wrench")
    refused("3 車況 10", { cond = 10 }, "engine condition too low")
    refused("3 車況 0", { cond = 0 }, "engine condition too low")
    refused("3 等級 3（要 4）", { level = 3 }, "mechanics skill too low")
    refused("3 距離剛好超出界外", { py = 104.01 }, "too far from the engine")
    check("3 距離那一道附上距離與門檻", S.printed("(too far from the engine: 7.01 > 7.00)"), dump())
    refused("3 沿 X 剛好超出界外", { px = 107.01, py = 97 }, "too far from the engine")
    refused("3 引擎區小的車：離中心 6 格拒絕", { px = 106, py = 97, areaW = 2, areaH = 2 }, "too far from the engine")
    refused("3 引擎區中心不在車身原點：站在車身原點旁", { cdx = 10, px = 100, py = 97 }, "too far from the engine")
    refused("3 遠處的車", { py = 140 }, "too far from the engine")
    check("3 拒絕行帶零件、車、玩家、SteamID、條目名",
        S.printed('from DoorFrontLeft of Base.CarNormal id=7 at 100,100,0 by player="tester" onlineID=3 steamid~76561198000000000 (#1). See docs/fixes.md MDFX_TakeEnginePartsGuard'),
        dump())
    local hasLine = false
    for i = 1, #S.prints do
        if S.prints[i]:find(".lua:", 1, true) then hasLine = true end
    end
    check("3 log 不寫原版 <檔名>.lua:<行號>", not hasLine)

    -- 4 ───────────────────────────────────────────────────────────
    section("[4] 物品、零件或車是 nil：交給原函式")
    resetEnv(true)
    loadFix()
    ok, ret = run(newAction({ noItem = true }))
    check("4 物品是 nil：原函式一次、回 false", ok and ret == false and W.original == 1)
    a = ISTakeEngineParts:new(newPlayer({}), nil, newItem(newPlayer({}), {}), 300)
    a.vehicle = newVehicle({}) -- 車在、只有零件是 nil
    ok, ret = run(a)
    check("4 零件是 nil：原函式一次、回 false", ok and ret == false and W.original == 2)
    ok, ret = run(newAction({ noVehicle = true }))
    check("4 車是 nil：原函式一次、回 false", ok and ret == false and W.original == 3)
    check("4 這三種都不記拒絕、不印診斷", refusals() == 0 and not S.printed("[MinidoracatFixes]"), dump())

    -- 5 ───────────────────────────────────────────────────────────
    section("[5] 檢查出錯與讀不到引擎區：印一次")
    local function through(o)
        local w0 = { original = W.original, parts = W.parts }
        local ok2, ret2 = run(newAction(o))
        return ok2 and ret2 == true and W.original == w0.original + 1 and W.parts > w0.parts
    end
    resetEnv(true)
    loadFix()
    local t1, t2 = through({ areaError = true }), through({ areaError = true })
    check("5 讀引擎區拋錯兩次：印一次、帶原因",
        t1 and t2 and S.printCount("could not check taking engine parts") == 1 and S.printed("boom area"), dump())
    resetEnv(true)
    loadFix()
    ItemTag = {}
    check("5 ItemTag.WRENCH 不在：印一次",
        through({}) and through({}) and S.printCount("could not check taking engine parts") == 1 and S.printed("ItemTag.WRENCH is missing"), dump())
    refused("5 ItemTag.WRENCH 不在：其他項照查（物品在地上）", { where = "floor" }, "no usable wrench")
    refused("5 ItemTag.WRENCH 不在：其他項照查（車況 0）", { cond = 0 }, "engine condition too low")
    through({ areaError = true })
    check("5 ItemTag.WRENCH 不在之後，別的檢查出錯另印一次", S.printCount("could not check taking engine parts") == 2 and S.printed("boom area"), dump())
    resetEnv(true)
    loadFix()
    ItemTag = nil
    check("5 ItemTag 整個不在：印一次",
        through({}) and through({}) and S.printCount("could not check taking engine parts") == 1 and S.printed("ItemTag.WRENCH is missing"), dump())
    resetEnv(true)
    loadFix()
    check("5 讀不到引擎區：同一種車印一次",
        through({ noArea = true }) and through({ noArea = true }) and S.printCount("could not find the engine area of a Base.CarNormal.") == 1, dump())
    check("5 讀不到引擎區：別種車另印一次",
        through({ noArea = true, scriptName = "Base.Van" }) and S.printCount("could not find the engine area of a") == 2
            and S.printed("of a Base.Van."), dump())
    refused("5 讀不到引擎區：零件照查", { noArea = true, partId = "DoorFrontLeft" }, "not the engine")
    refused("5 讀不到引擎區：扳手照查", { noArea = true, where = "floor" }, "no usable wrench")
    refused("5 讀不到引擎區：車況照查", { noArea = true, cond = 0 }, "engine condition too low")
    refused("5 讀不到引擎區：等級照查", { noArea = true, level = 3 }, "mechanics skill too low")

    -- 6 ───────────────────────────────────────────────────────────
    section("[6] 拒絕 log 的額度與清理")
    resetEnv(true)
    loadFix()
    for _ = 1, 22 do run(newAction({ partId = "DoorFrontLeft" })) end
    check("6 同一個連線：20 行、一行額度提示、之後不記",
        refusals() == 20 and S.printCount("reached LOG_LIMIT for player=\"tester\"") == 1, refusals() .. " | " .. dump())
    run(newAction({ partId = "DoorFrontLeft", name = "renamed" }))
    check("6 同一個 Steam 連線改名：仍是同一份額度", refusals() == 20, dump())
    run(newAction({ partId = "DoorFrontLeft", onlineID = 4 }))
    check("6 同一個 SteamID、別的 onlineID（重連）照記", refusals() == 21 and S.printed("onlineID=4 steamid~76561198000000000 (#1)"), dump())
    run(newAction({ partId = "DoorFrontLeft", steam = 76561198000000016 }))
    check("6 別的 SteamID、同一個 onlineID 照記", refusals() == 22 and S.printed("onlineID=3 steamid~76561198000000016 (#1)"), dump())
    for _ = 1, 21 do run(newAction({ partId = "DoorFrontLeft", steam = 0, onlineID = 6, name = "alice" })) end
    run(newAction({ partId = "DoorFrontLeft", steam = 0, onlineID = 6, name = "bob" }))
    check("6 非 Steam：同一個 onlineID 換人照記", S.printed('player="bob" onlineID=6 steamid~none (#1)'), dump())
    run(newAction({ partId = "DoorFrontLeft", steam = 0, name = "a\"b\nc" .. string.rep("x", 40) }))
    check("6 非 Steam 伺服器以 onlineID|名稱計，名稱去掉控制字元與引號、截 32 字",
        S.printed('player="a?b?c' .. string.rep("x", 27) .. '" onlineID=3 steamid~none (#1)'), dump())
    a = newAction({ partId = "DoorFrontLeft", steamError = true })
    ok, ret = run(a)
    check("6 記 log 出錯：照樣拒絕、印一次", ok and ret == false and S.printCount("could not log a refused engine part take") == 1, dump())
    resetEnv(true)
    loadFix()
    local realFormat = string.format
    string.format = function() error("boom format") end
    local w0 = W.original
    ok, ret = run(newAction({ py = 140 }))
    string.format = realFormat
    check("6 格式化距離出錯：照樣拒絕、原函式沒跑、印一次",
        ok and ret == false and W.original == w0 and S.printCount("could not log a refused engine part take") == 1, dump())
    resetEnv(true)
    loadFix()
    for _ = 1, 21 do run(newAction({ partId = "DoorFrontLeft" })) end
    for i = 1, 499 do run(newAction({ partId = "DoorFrontLeft", onlineID = 1000 + i })) end
    local n0 = refusals()
    run(newAction({ partId = "DoorFrontLeft" }))
    check("6 記住 500 個連線時額度照舊", refusals() == n0, S.prints[#S.prints])
    run(newAction({ partId = "DoorFrontLeft", onlineID = 1500 }))
    run(newAction({ partId = "DoorFrontLeft" }))
    local last = S.prints[#S.prints] or ""
    check("6 記住的連線超過 500 個就整表重來，額度跟著重算", last:find('onlineID=3 steamid~76561198000000000 (#1)', 1, true) ~= nil, last)

    -- 7 ───────────────────────────────────────────────────────────
    section("[7] 不吞不認識的錯誤")
    resetEnv(true)
    ISTakeEngineParts.complete = function() error("some future vanilla problem") end
    loadFix()
    local err
    ok, err = run(newAction({}))
    check("7 放行時原函式的錯原樣外洩", not ok and tostring(err):find("some future vanilla problem", 1, true) ~= nil)
    check("7 不印診斷", not S.printed("[MinidoracatFixes]"))

    -- 8 ───────────────────────────────────────────────────────────
    section("[8] 重複載入與後載替換")
    resetEnv(true)
    loadFix()
    local wrapped = ISTakeEngineParts.complete
    loadFix()
    S.fireBoot()
    check("8 不疊第二層", ISTakeEngineParts.complete == wrapped and ISTakeEngineParts.MDFX_takeEnginePartsGuard == wrapped)
    local otherCalls = 0
    ISTakeEngineParts.complete = function() otherCalls = otherCalls + 1 return true end
    S.fireBoot()
    ok, ret = run(newAction({ partId = "DoorFrontLeft" }))
    check("8 替換後不是引擎仍被擋下", ok and ret == false and otherCalls == 0)
    run(newAction({}))
    check("8 替換後正常的透傳到後載 MOD 的版本", otherCalls == 1)

    -- 9 ───────────────────────────────────────────────────────────
    section("[9] vanilla 缺席與成員快照")
    resetEnv(true)
    ISTakeEngineParts = nil
    ok = pcall(loadFix)
    check("9 表不存在時不炸、印 NOT installed、不建假表", ok and S.printed("NOT installed") and ISTakeEngineParts == nil)
    resetEnv(true)
    ISTakeEngineParts.complete = nil
    ok = pcall(loadFix)
    check("9 方法不在時不炸、不包裝", ok and ISTakeEngineParts.complete == nil and S.printed("NOT installed"))
    resetEnv(true)
    local before = S.snapshotKeys(ISTakeEngineParts)
    loadFix()
    local extra = S.extraKeys(ISTakeEngineParts, before, "MDFX_takeEnginePartsGuard")
    check("9 只新增 marker", #extra == 0, table.concat(extra, ","))
    check("9 既有成員保留", ISTakeEngineParts.someOtherMember == "keep" and type(ISTakeEngineParts.new) == "function")

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local ENGINE_LINE = 'if not instanceof(part, "VehiclePart") or part:getId() ~= "Engine" then return "not the engine" end\n'
local AREA_BLOCK = "    local area = v:getScript():getAreaById(part:getArea())\n"
    .. "    local center = area and v:getAreaCenter(part:getArea())\n"
    .. "    if center == nil then\n"
    .. "        local name = tostring(v:getScript():getName())\n"
    .. '        warnOnce("area:" .. name, "could not find the engine area of a " .. name .. ".")\n'
    .. "        return nil\n"
    .. "    end\n"
local MUTANTS = {
    { name = "不載入修正", whole = "fix" },
    { name = "物品是 nil 不交給原函式", file = "fix", from = "if self.item == nil or self.part", to = "if self.part" },
    { name = "零件是 nil 不交給原函式", file = "fix", from = " or self.part == nil or ", to = " or " },
    { name = "車是 nil 不交給原函式", file = "fix", from = " or self.vehicle == nil then", to = " then" },
    { name = "零件不驗型別", file = "fix", from = 'not instanceof(part, "VehiclePart") or part:getId()', to = "part:getId()" },
    { name = "不看零件是不是引擎", file = "fix", from = ' or part:getId() ~= "Engine" then return "not the engine"', to = ' then return "not the engine"' },
    { name = "先查物品再查零件", file = "fix", edits = {
        { from = ENGINE_LINE, to = "" },
        { from = '        return "no usable wrench"\n    end\n', to = '        return "no usable wrench"\n    end\n    ' .. ENGINE_LINE } } },
    { name = "ItemTag.WRENCH 不在時不印", file = "fix", from = "    if wrench == nil then\n", to = "    if false then\n" },
    { name = "ItemTag 不在時直接索引", file = "fix", from = "local wrench = ItemTag and ItemTag.WRENCH", to = "local wrench = ItemTag.WRENCH" },
    { name = "ItemTag.WRENCH 不在時整個跳過", file = "fix", from = 'ItemTag.WRENCH is missing.")\n    end\n', to = 'ItemTag.WRENCH is missing.")\n        return nil\n    end\n' },
    { name = "ItemTag.WRENCH 不在時當成沒扳手", file = "fix", from = "(wrench ~= nil and not item:hasTag(wrench))", to = "(wrench == nil or not item:hasTag(wrench))" },
    { name = "標籤與檢查出錯共用印一次的 key", file = "fix", from = 'warnOnce("tag", ', to = 'warnOnce("check", ' },
    { name = "先查引擎區", file = "fix", edits = {
        { from = AREA_BLOCK, to = "" },
        { from = ENGINE_LINE, to = ENGINE_LINE .. AREA_BLOCK } } },
    { name = "物品不驗型別", file = "fix", from = 'local outer = instanceof(item, "InventoryItem") and item:getOutermostContainer() or nil',
        to = "local outer = item:getOutermostContainer()" },
    { name = "不看最外層容器是不是主背包", file = "fix", from = "outer ~= chr:getInventory() or ", to = "" },
    { name = "用容器的 parent 認人", file = "fix", from = "outer ~= chr:getInventory()", to = "outer:getParent() ~= chr" },
    { name = "只看有沒有容器", file = "fix", from = "outer ~= chr:getInventory()", to = "outer == nil" },
    { name = "不看扳手標籤", file = "fix", from = "(wrench ~= nil and not item:hasTag(wrench)) or ", to = "" },
    { name = "耐久 0 的扳手也算", file = "fix", from = "item:getCondition() <= 0", to = "item:getCondition() < 0" },
    { name = "車況剛好 10 也放行", file = "fix", from = "part:getCondition() <= 10", to = "part:getCondition() < 10" },
    { name = "車況 11 也拒絕", file = "fix", from = "part:getCondition() <= 10", to = "part:getCondition() <= 11" },
    { name = "不看車況", file = "fix", from = '    if part:getCondition() <= 10 then return "engine condition too low" end\n', to = "" },
    { name = "等級剛好等於要求也拒絕", file = "fix", from = "getPerkLevel(Perks.Mechanics) < v:getScript()", to = "getPerkLevel(Perks.Mechanics) <= v:getScript()" },
    { name = "不看等級", file = "fix", from = 'then return "mechanics skill too low" end', to = "then end" },
    { name = "不看距離", file = "fix", from = 'if dist > reach then return "too far from the engine"', to = 'if false then return "too far from the engine"' },
    { name = "拒絕行不附距離", file = "fix", from = '.. why .. detail .. ") from "', to = '.. why .. ") from "' },
    { name = "距離在 refusal 裡格式化", file = "fix", from = 'if dist > reach then return "too far from the engine", dist, reach end',
        to = 'if dist > reach then string.format("%.2f", dist) return "too far from the engine", dist, reach end' },
    { name = "X 量到車身原點", file = "fix", from = "chr:getX() - center:getX()", to = "chr:getX() - v:getX()" },
    { name = "Y 量到車身原點", file = "fix", from = "chr:getY() - center:getY()", to = "chr:getY() - v:getY()" },
    { name = "沒有餘裕", file = "fix", from = "local REACH_MARGIN = 2 ", to = "local REACH_MARGIN = 0 " },
    { name = "不加半對角線", file = "fix", from = "math.sqrt(w * w + h * h) / 2 + REACH_MARGIN", to = "REACH_MARGIN" },
    { name = "門檻寫死 7 格", file = "fix", from = "math.sqrt(w * w + h * h) / 2 + REACH_MARGIN", to = "7" },
    { name = "漏算 X 距離", file = "fix", from = "math.sqrt(dx * dx + dy * dy)", to = "math.sqrt(dy * dy)" },
    { name = "漏算 Y 距離", file = "fix", from = "math.sqrt(dx * dx + dy * dy)", to = "math.sqrt(dx * dx)" },
    { name = "讀不到引擎區那一案的結果改變", file = "fix", from = 'the engine area of a " .. name .. ".")\n        return nil', to = 'the engine area of a " .. name .. ".")\n        return "too far from the engine"' },
    { name = "讀不到引擎區不印", file = "fix", from = 'warnOnce("area:" .. name, ', to = '(function() end)("area:" .. name, ' },
    { name = "讀不到引擎區全機只印一次", file = "fix", from = 'warnOnce("area:" .. name, ', to = 'warnOnce("area", ' },
    { name = "檢查出錯那一案的結果改變", file = "fix", from = 'could not check taking engine parts: " .. tostring(why) .. ".")\n                    return originals.complete(self)',
        to = 'could not check taking engine parts: " .. tostring(why) .. ".")\n                    return false' },
    { name = "檢查出錯不印", file = "fix", from = 'warnOnce("check", "could not check taking engine parts: " .. tostring(why)', to = '(function() end)("check", "could not check taking engine parts: " .. tostring(why)' },
    { name = "拒絕後仍呼叫原函式", file = "fix", from = "                return false\n            end,", to = "                return originals.complete(self)\n            end," },
    { name = "拒絕回 true", file = "fix", from = "                return false\n            end,", to = "                return true\n            end," },
    { name = "拒絕不記 log", file = "fix", from = "if not pcall(logRefusal, self, why, dist, reach) then", to = "if false then" },
    { name = "記 log 不包 pcall", file = "fix", from = 'if not pcall(logRefusal, self, why, dist, reach) then warnOnce("log", "could not log a refused engine part take.") end',
        to = "logRefusal(self, why, dist, reach)" },
    { name = "記 log 出錯不印", file = "fix", from = 'warnOnce("log", ', to = '(function() end)("log", ' },
    { name = "額度全機共用", file = "fix", from = 'local key = sid ~= "none" and (sid .. "|" .. id) or (id .. "|" .. tostring(p:getUsername()))', to = 'local key = "all"' },
    { name = "Steam 鍵只看 SteamID", file = "fix", from = 'sid ~= "none" and (sid .. "|" .. id) or', to = 'sid ~= "none" and sid or' },
    { name = "Steam 鍵只看 onlineID", file = "fix", from = 'sid ~= "none" and (sid .. "|" .. id) or', to = 'sid ~= "none" and id or' },
    { name = "Steam 鍵用名稱", file = "fix", from = 'sid ~= "none" and (sid .. "|" .. id) or', to = 'sid ~= "none" and (sid .. "|" .. tostring(p:getUsername())) or' },
    { name = "非 Steam 鍵只看 onlineID", file = "fix", from = 'or (id .. "|" .. tostring(p:getUsername()))', to = "or id" },
    { name = "超過額度仍記", file = "fix", from = "    if n > LOG_LIMIT + 1 then return end\n", to = "" },
    { name = "記住的連線不設上限", file = "fix", from = "        if tracked >= MAX_TRACKED then logged, tracked = {}, 0 end\n", to = "" },
    { name = "記住的連線提早重來", file = "fix", from = "if tracked >= MAX_TRACKED then", to = "if tracked >= MAX_TRACKED - 1 then" },
    { name = "不印額度提示", file = "fix", from = 'print("[MinidoracatFixes] " .. NAME .. " reached LOG_LIMIT for "', to = '(function() end)("[MinidoracatFixes] " .. NAME .. " reached LOG_LIMIT for "' },
    { name = "名稱不清理", file = "fix", from = 'clip(p:getUsername()) .. "\\" onlineID="', to = 'tostring(p:getUsername()) .. "\\" onlineID="' },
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
    local srcs = { vanilla = SOURCES.vanilla, fix = SOURCES.fix, guard = SOURCES.guard }
    if m.whole then
        srcs[m.whole] = ""
        return srcs
    end
    for _, edit in ipairs(m.edits or { { from = m.from, to = m.to } }) do
        local src, why = replaceOnce(srcs[m.file], edit.from, edit.to)
        if not src then return nil, why end
        srcs[m.file] = src
    end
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
