-- MDFX_ServerCommandGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_server_command_guard.lua [--mutants]
--
-- Java 端用 Lua 照 42.23.0 的形狀模擬：
--   * Events.X.Add 是一般表上的函式（Event.java:78-83），引擎依序呼叫登記的函式，每個都拿到同一張參數表
--   * 四支原版分派器只處理自己的模組（ClientCommands.lua:1336-1349、VehicleCommands.lua:400-413、camping_tent.lua:183-199、
--     forageServer.lua:56-68，最後一支宣告 5 個參數）；GlobalObject 系統是全域表或全域函式
--   * getPlayerByOnlineID／getVehicleById／getAnimal 照編號查表；getClosestPointOnExtents 回傳距離平方
--   * 權限有兩份：角色（p.caps，getRole 讀它）與 checkPermissions；p.otherSource 讓兩邊不一致，補丁只看角色
-- 驗證：
--   * WANT 是期望的規則清單，和補丁的規則表各寫各的；每條指令都測「該擋的擋、該過的過」
--   * 本人、權限（只有那一個權限才過）、手邊、車邊、載入範圍、分割畫面、動物的四種位置、拖掛狀態、伺服器選項、遙控器編號
--   * 沒列的指令與伺服器自己的呼叫照原版（同一張參數表）；原版的錯原樣外洩；檢查出錯時嚴格的拒絕、其餘照原版
--   * 每支原版檔各自恰好登記一支才啟用；和 MDFX_HealthCheatPermission 共用同一次攔截；OnGameBoot 換回 Add
--   * 拒絕爐子時座標作廢；log 的欄位、額度與清理；寫 log 出錯照樣拒絕
--   * 每次送出都檢查：沒有預期外的錯誤、原版最多執行一次（env.trouble）
-- --mutants：先確認基準全綠，再抽掉每一條規則、每一道防線，確認至少一項檢查轉紅。

local LUA = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/shared/Fixes/"
local GAME = "C:/Zomboid_e2e_pz/ProjectZomboid/media/lua/server/"
local FILES = { "ClientCommands.lua", "Vehicles/VehicleCommands.lua", "Camping/camping_tent.lua", "Foraging/forageServer.lua" }
local OWNER = { vehicle = FILES[2], camping = FILES[3], forageData = FILES[4] } -- 其餘模組歸 ClientCommands.lua

local realPrint = print

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("a")
    f:close()
    return s
end

local SOURCE = readFile(LUA .. "MDFX_ServerCommandGuard.lua")
local HEALTH = readFile(LUA .. "MDFX_HealthCheatPermission.lua")
local GUARD_SOURCE = readFile(LUA .. "MDFX_Guard.lua")
local guardSrc = GUARD_SOURCE

local CAPS = { "AddItem", "AnimalCheats", "ClimateManager", "ConnectWithDebug", "UseDebugContextMenu", "UseFarmingCheat",
    "UseMechanicsCheat", "UseHealthCheat" }

-- 期望的規則：{ 模組或系統, 指令, 種類, 權限 }
local WANT = {
    { "player", "onDropHeavyItem", "self" }, { "player", "onVehicleSleep", "self" }, { "deadBody", "addBody", "self" },
    { "object", "addFluidDebug", "cap", "ConnectWithDebug" }, { "object", "updateOverlaySprite", "cap", "AddItem" },
    { "object", "setWaterAmount", "cap", "AddItem" }, { "object", "addWaterContainer", "cap", "AddItem" },
    { "object", "removeFluidContainer", "cap", "AddItem" }, { "object", "plumbObject", "cap", "AddItem" },
    { "object", "removeBush", "cap", "AddItem" }, { "object", "shovelGround", "cap", "AddItem" },
    { "fireplace", "setFuel", "cap", "UseDebugContextMenu" }, { "bbq", "setFuel", "cap", "UseDebugContextMenu" },
    { "hutch", "dirt", "cap", "AnimalCheats" }, { "hutch", "nestBoxDirt", "cap", "AnimalCheats" },
    { "event", "thunder", "cap", "ClimateManager" },
    { "vehicle", "setHSV", "cap", "UseMechanicsCheat" }, { "vehicle", "setBloodIntensity", "cap", "UseMechanicsCheat" },
    { "vehicle", "putKeyOnDoor", "cap", "AddItem" }, { "camping", "removeTent", "cap", "AddItem" },
    { "forageData", "clearData", "cap", "AddItem" }, { "forageData", "anythingElse", "cap", "AddItem" },
    { "object", "emptyTrash", "hand" }, { "stove", "setOvenParamsAndToggle", "hand" },
    { "object", "openCloseCurtain", "area" }, { "object", "rotate", "area" }, { "erosion", "disableForSquare", "area" },
    { "vehicle", "attachTrailer", "car" }, { "vehicle", "configHeadlight", "car" }, { "vehicle", "setSkinIndex", "car" },
    { "vehicle", "detachTrailer", "car", towed = true },
    { "vehicle", "damageWindow", "carArea" }, { "vehicle", "removeKeyFromDoor", "carArea" },
    { "vehicle", "detachTrailerSpontaneous", "carArea", towed = true },
    { "SFarmingSystemCommands", "cheat", "cap", "UseFarmingCheat" }, { "SFarmingSystemCommands", "water", "hand", "UseFarmingCheat" },
    { "SFarmingSystemCommands", "destroy", "area" },
    { "SCampfireSystemCommand", "setFuel", "cap", "UseDebugContextMenu" },
}
for name, commands in pairs({
    SFarmingSystemCommands = { "kill", "removePlant", "plow", "harvest", "seed", "fertilize", "cureFlies", "cureMildew", "cureAphids", "cureSlugs" },
    STrapSystemCommands = { "remove", "removeAnimal", "addBait", "removeBait", "destroy" },
    SCampfireSystemCommand = { "addFuel", "lightFire", "putOutCampfire", "removeCampfire" },
    SFeedingTroughSystemCommand = { "addFeed", "addWater" },
}) do
    for _, command in ipairs(commands) do WANT[#WANT + 1] = { name, command, "cap", "AddItem" } end
end
local FREE = { -- 規則表沒列的（虛構的名稱）：原樣交給原版
    { "object", "notListed" }, { "vehicle", "notListed" }, { "otherModule", "notListed" }, { "STrapSystemCommands", "notListed" },
    { "SCampfireSystemCommand", "notListed" },
}

-- ── 假 Java 端 ─────────────────────────────────────────────────────
local env

local function newPlayer(name, id, x, y, z, caps)
    local p = { name = name, id = id, x = x, y = y, z = z or 0, caps = caps or {}, steam = 0 }
    function p:getUsername() return self.name end
    function p:getOnlineID() return self.id end
    function p:getSteamID() return self.steam end
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getZ() return self.z end
    function p:getVehicle() return self.vehicle end
    function p:getBodyDamage() return { getBodyParts = function() return { size = function() return 17 end } end } end
    function p:getRole()
        return { hasCapability = function(_, capability)
            assert(capability ~= nil, "nil capability")
            return self.caps[capability] == true
        end }
    end
    env.players[id] = p
    return p
end

-- 車身＝以 x,y 為中心、寬 w 長 h 的矩形（不轉向）
local function newCar(id, x, y, w, h, z)
    local v = { id = id, x = x, y = y, z = z or 0 }
    function v:getX() return self.x end
    function v:getY() return self.y end
    function v:getZ() return self.z end
    function v:getSquare() return { getZ = function() return self.z end } end
    function v:getMovingSquare() return self.moving and { getZ = function() return self.moving end } end
    function v:getVehicleTowing() return self.front end
    function v:getVehicleTowedBy() return self.back end
    function v:getClosestPointOnExtents(px, py, out)
        assert(out ~= nil and out.vector2f, "needs a Vector2f")
        local dx = math.max(math.abs(px - self.x) - w / 2, 0)
        local dy = math.max(math.abs(py - self.y) - h / 2, 0)
        return dx * dx + dy * dy
    end
    env.cars[id] = v
    return v
end

local function record(name, command, player, args, n)
    env.applied[#env.applied + 1] = { name = name, command = command, player = player, args = args, n = n,
        x = type(args) == "table" and args.x or nil }
    if command == env.boom then error("vanilla boom") end
end

local function resetEnv(opts)
    opts = opts or {}
    env = { prints = {}, engine = {}, boot = {}, files = {}, applied = {}, heard = {}, players = {}, cars = {}, animals = {},
        trash = true }
    env.engineAdd = function(fn)
        assert(type(fn) == "function", "engine Add takes a closure")
        env.engine[#env.engine + 1] = fn
    end
    Events = {
        OnClientCommand = { Add = env.engineAdd },
        OnGameBoot = { Add = function(fn) env.boot[#env.boot + 1] = fn end },
    }
    isServer = function() return opts.server ~= false end
    getFilenameOfClosure = function(fn) return env.files[fn] end
    Capability = {}
    for _, c in ipairs(CAPS) do Capability[c] = c end
    checkPermissions = function(player, capability)
        return player.otherSource == true or player.caps[capability] == true
    end
    getPlayerByOnlineID = function(id) return env.players[id] end
    getVehicleById = function(id)
        assert(type(id) == "number", "getVehicleById takes a number")
        return env.cars[id]
    end
    getAnimal = function(id) return env.animals[id] end
    getServerOptions = function()
        return { getBoolean = function(_, name)
            assert(name == "TrashDeleteAll")
            return env.trash
        end }
    end
    getTimestampMs = function() return 1000 end
    Vector2f = { new = function() return { vector2f = true } end }
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
        env.prints[#env.prints + 1] = table.concat(parts, " ")
    end
    MDFX_Guard, MDFX_HealthCheatPermission, MDFX_ServerCommandGuard = nil, nil, nil
    assert(_G.load(guardSrc, "=MDFX_Guard.lua"))()
end

local function registerFrom(path, fn)
    env.files[fn] = path
    Events.OnClientCommand.Add(fn)
end

local function dispatcher(file)
    if file == FILES[4] then
        return function(...)
            local module, command, player, args = ...
            if module == "forageData" then record(module, command, player, args, select("#", ...)) end
        end
    end
    return function(module, command, player, args)
        if (OWNER[module] or FILES[1]) == file then record(module, command, player, args) end
    end
end

-- 標準安裝：shared/ 兩支守衛 → 原版四支分派器與四個系統 → 別的 MOD 的監聽 → OnGameBoot
local function install(src, opts)
    opts = opts or {}
    resetEnv(opts)
    assert(_G.load(HEALTH, "=MDFX_HealthCheatPermission.lua"))()
    assert(_G.load(src, "=MDFX_ServerCommandGuard.lua"))()
    for _, file in ipairs(FILES) do
        for _ = 1, (opts.count and opts.count[file] or 1) do
            registerFrom((opts.dir and opts.dir[file] or GAME) .. file, dispatcher(file))
        end
    end
    SFarmingSystemCommands, STrapSystemCommands, SCampfireSystemCommand, SFeedingTroughSystemCommand = nil, nil, nil, nil
    if not opts.noSystems then
        SFarmingSystemCommands, STrapSystemCommands = {}, {}
        for _, list in ipairs({ WANT, FREE }) do
            for _, w in ipairs(list) do
                local name, command = w[1], w[2]
                if type(_G[name]) == "table" and command ~= opts.missing then
                    _G[name][command] = function(player, args) record(name, command, player, args) end
                end
            end
        end
        SCampfireSystemCommand = function(command, player, args) record("SCampfireSystemCommand", command, player, args) end
        SFeedingTroughSystemCommand = function(command, player, args) record("SFeedingTroughSystemCommand", command, player, args) end
    end
    if opts.swap then -- 兩種系統的型別對調
        SFarmingSystemCommands, SCampfireSystemCommand = SCampfireSystemCommand, SFarmingSystemCommands
    end
    registerFrom("C:/Zomboid/mods/Other/42/media/lua/server/Other.lua", function(module, command, player, args)
        env.heard[#env.heard + 1] = { module = module, command = command, args = args, x = args and args.x }
    end)
    if not opts.noBoot then for _, fn in ipairs(env.boot) do fn() end end
end

-- 送一條指令，回「原版有沒有執行」與錯誤。loose＝這次預期會有錯或執行兩次，由呼叫端自己驗；其餘（含交給原版的指令、角色、參數表不是原來那一份）
-- 記進 env.trouble，下一項檢查轉紅
local function send(name, command, player, args, loose)
    local before, errs = #env.applied, {}
    local target = _G[name]
    if string.sub(name, 1, 1) == "S" and target ~= nil then
        local ok, err
        if type(target) == "table" then ok, err = pcall(target[command], player, args) else ok, err = pcall(target, command, player, args) end
        if not ok then errs[1] = tostring(err) end
    else
        for _, fn in ipairs(env.engine) do
            local ok, err = pcall(fn, name, command, player, args)
            if not ok then errs[#errs + 1] = tostring(err) end
        end
    end
    local ran = #env.applied - before
    if not loose and (ran > 1 or #errs > 0) then
        env.trouble = name .. "." .. tostring(command) .. " ran " .. ran .. " times; " .. table.concat(errs, " | ")
    end
    local got = env.applied[#env.applied]
    if ran > 0 and not (got.command == command and got.player == player and got.args == args) then
        env.trouble = name .. "." .. tostring(command) .. " reached vanilla with a different command, player or args table"
    end
    return ran == 1, errs
end

local function printCount(needle)
    local n = 0
    for _, line in ipairs(env.prints) do
        if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
end

local function denied() return MDFX_ServerCommandGuard and MDFX_ServerCommandGuard.denied or -1 end

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if env.trouble then cond, detail, env.trouble = false, env.trouble, nil end
        if not cond then failures = failures + 1 end
        if quiet then return end
        if not cond then realPrint("  FAIL  " .. label .. (detail and ("  — " .. tostring(detail)) or ""))
        elseif not label:find("^·") then realPrint("  PASS  " .. label) end
    end
    local function section(title) if not quiet then realPrint(title) end end

    section("安裝：四支分派器、四個系統；和健康作弊防護共用一次攔截")
    install(src)
    check("印一行 installed on 8 of 8", printCount("MDFX_ServerCommandGuard installed on 8 of 8 vanilla command handlers.") == 1,
        table.concat(env.prints, " | "))
    check("健康作弊防護照常安裝", printCount("MDFX_HealthCheatPermission installed") == 1)
    check("沒有 NOT installed", printCount("NOT installed") == 0)
    check("OnGameBoot 換回引擎的 Add", Events.OnClientCommand.Add == env.engineAdd)
    check("引擎收到五支", #env.engine == 5)
    local B = newPlayer("user1", 4, 100, 100)
    local ok = send("player", "onHealthCheatCurrentPlayer", B, { id = 4, action = "bite", bodyPartIndex = 0 })
    check("一般帳號的健康作弊照樣被健康作弊防護擋下", not ok and MDFX_HealthCheatPermission.denied == 1 and denied() == 0)

    local boss = newPlayer("admin1", 8, 100, 100, 0, { UseHealthCheat = true })
    check("42.23 的管理員對別人、對自己：各恰好交給原版一次", send("player", "onHealthCheat", boss, { id = 4, action = "bite", bodyPartIndex = 0 })
        and send("player", "onHealthCheatCurrentPlayer", boss, { id = 8, action = "bite", bodyPartIndex = 0 }))

    section("逐條：該擋的擋、該過的過")
    for _, w in ipairs(WANT) do
        local name, command, kind, cap = w[1], w[2], w[3], w[4]
        local label = name .. "." .. command
        install(src)
        local all = {}
        for _, c in ipairs(CAPS) do all[c] = c ~= cap and not (kind == "car" and c == "UseMechanicsCheat") end
        local user = newPlayer("user1", 4, 100, 100)
        local other = newPlayer("user2", 40, 101, 100)
        local rich = newPlayer("rich", 12, 100, 100, 0, all) -- 其他權限全有
        local function try(who, args) return (send(name, command, who, args)) end
        if kind == "self" then
            check("· " .. label .. " 指到別人：拒絕", not try(user, { id = other.id }) and denied() == 1)
            check("· " .. label .. " 有全部權限也一樣", not try(rich, { id = other.id }))
            check("· " .. label .. " 沒有參數表：拒絕", not try(user, nil))
            local args = { id = user.id }
            check("· " .. label .. " 指到自己：照原版、同一張表", try(user, args) and env.applied[1].args == args)
        elseif kind == "cap" then
            check("· " .. label .. " 沒有權限：拒絕", not try(user, { x = 100, y = 100, z = 0, vehicle = 1, id = 4 }) and denied() == 1)
            check("· " .. label .. " 少 " .. cap .. "、其他全有：拒絕", not try(rich, { x = 100, y = 100, z = 0 }))
            local admin = newPlayer("admin", 16, 900, 900, 3, { [cap] = true })
            check("· " .. label .. " 只有 " .. cap .. "：照原版（不看距離）", try(admin, { x = 1, y = 1, z = 0 }))
            check("· " .. label .. " 沒有參數表也照原版", try(admin, nil))
            user.otherSource, admin.otherSource = true, true
            check("· " .. label .. " 只看角色", not try(user, { x = 100, y = 100, z = 0 }) and try(admin, { x = 1, y = 1, z = 0 }))
        elseif kind == "hand" then
            user.x, user.y = 100.5, 100.5
            check("· " .. label .. " 8 格、同樓層：過", try(user, { x = 92, y = 100, z = 0 }))
            user.x = 100.6
            check("· " .. label .. " 8.1 格：拒絕", not try(user, { x = 92, y = 100, z = 0 }) and denied() == 1)
            check("· " .. label .. " 斜向超過 8 格：拒絕", not try(user, { x = 93, y = 93, z = 0 }))
            check("· " .. label .. " 隔一層樓：拒絕", not try(user, { x = 100, y = 100, z = 1 }))
            user.z = 0.4
            check("· " .. label .. " 站在樓梯上：過", try(user, { x = 100, y = 100, z = 1 }))
            user.z = 0
            for _, bad in ipairs({ { x = 0 / 0, y = 100, z = 0 }, { x = 100, y = "100", z = 0 }, { x = 100, y = 100 }, {},
                { x = 100.5, y = 100, z = 0 }, { x = 100, y = 100.5, z = 0 }, { x = 100, y = 100, z = 0.5 }, { x = 100, y = 100, z = -0.5 } }) do
                check("· " .. label .. " 座標不是整數：拒絕、不丟錯", not try(user, bad))
            end
            if cap then
                user.caps[cap] = true
                check("· " .. label .. " 有 " .. cap .. "：不限距離，座標照樣要是整數", try(user, { x = 900, y = 1, z = 0 })
                    and not try(user, { x = 900, y = 1, z = 0.5 }) and not try(user, { x = 100.5, y = 100, z = 0 })
                    and not try(user, { x = math.huge, y = 100, z = 0 }) and not try(user, { x = 100, y = -math.huge, z = 0 })
                    and env.prints[#env.prints]:find("(bad square)", 1, true) ~= nil)
            else
                check("· " .. label .. " 有全部權限也限距離", not try(rich, { x = 900, y = 1, z = 0 }))
            end
        elseif kind == "area" or kind == "carArea" then
            local v = newCar(1, 0, 0, 2, 5)
            if w.towed then v.back = {} end
            local function at(x, y, z)
                v.x, v.y = x, y
                if kind == "carArea" then return { vehicle = 1 } end
                return { x = x, y = y, z = z or 0 }
            end
            check("· " .. label .. " 兩軸各 120 格：過", try(user, at(220, -20, 5)))
            check("· " .. label .. " 東西向 120.01 格：拒絕", not try(user, at(220.01, 100)) and denied() == 1)
            check("· " .. label .. " 南北向 120.01 格：拒絕", not try(user, at(100, 220.01)))
            local mate = newPlayer("mate", 7, 500, 500)
            check("· " .. label .. " 同一條連線的第 4 位在附近：過", try(user, at(500, 500)))
            check("· " .. label .. " 第 4 位送、第 1 位在附近：過", try(mate, at(100, 100)))
            mate.id, env.players[7], env.players[9] = 9, nil, mate
            check("· " .. label .. " 別條連線的人在附近：拒絕", not try(user, at(500, 500)))
            if kind == "area" then
                check("· " .. label .. " 壞座標：拒絕、不丟錯", not try(user, { x = 0 / 0, y = 100, z = 0 }) and not try(user, {}))
            else
                check("· " .. label .. " 查不到車：照原版", try(user, { vehicle = 99 }) and try(user, { vehicle = -1 }) and try(user, {}))
            end
        elseif kind == "car" then
            local v = newCar(1, 100, 120, 4, 20) -- 車身 y 110～130
            local field = command == "attachTrailer" and "vehicleB" or "vehicle"
            local args = { [field] = 1 }
            if w.towed then v.front = {} end
            check("· " .. label .. " 離車身 10 格：過", try(user, args))
            user.y = 99.9
            check("· " .. label .. " 離車身 10.1 格：拒絕", not try(user, args) and denied() == 1)
            user.vehicle = v
            check("· " .. label .. " 坐在車上：過", try(user, args))
            user.vehicle, user.y, user.z = nil, 105, 1
            check("· " .. label .. " 隔一層樓：拒絕", not try(user, args))
            v.moving, v.z = 1, 2.5 -- 剛收到物理封包：getZ() 與 getSquare() 是公尺
            check("· " .. label .. " 樓層看 movingSq", try(user, args))
            v.moving, v.z = 0, 1
            check("· " .. label .. " movingSq 在別層：拒絕", not try(user, args))
            v.moving, v.z = nil, 1.4
            check("· " .. label .. " 還沒有 movingSq：高度取整", try(user, args) and not try(newPlayer("up", 28, 100, 105, 2.2), args))
            check("· " .. label .. " 其他權限全有、離太遠：拒絕", not try(newPlayer("r", 20, 1, 1, 0, all), args))
            check("· " .. label .. " UseMechanicsCheat：不限距離", try(newPlayer("m", 24, 1, 1, 0, { UseMechanicsCheat = true }), args))
            check("· " .. label .. " 查不到車：照原版", try(user, { vehicle = -1, vehicleA = -1, vehicleB = -1 }))
        end
        if w.towed then
            local v = newCar(2, 100, 104, 2, 4)
            local n, lines = denied(), #env.prints
            check("· " .. label .. " 沒有拖掛：不執行、不記", not try(user, { vehicle = 2 }) and denied() == n and #env.prints == lines)
            v.back = {}
            user.z = 0
            check("· " .. label .. " 被別的車拖著：過", try(user, { vehicle = 2 }))
        end
        check("· " .. label .. " 伺服器自己呼叫（player 是 nil）：照原版", try(nil, { x = 9999, y = 9999, z = 0, id = 1, vehicle = 77 }))
    end
    check(#WANT .. " 條逐條檢查完", true)

    section("接拖車：兩台車都要在旁邊")
    install(src)
    local user = newPlayer("user1", 4, 100, 100)
    newCar(1, 104, 100, 2, 5)
    newCar(2, 300, 100, 2, 5)
    check("兩台都在旁邊：過", send("vehicle", "attachTrailer", user, { vehicleA = 1, vehicleB = 1 }))
    check("只有前車在旁邊：拒絕", not send("vehicle", "attachTrailer", user, { vehicleA = 1, vehicleB = 2 }))
    check("只有拖車在旁邊：拒絕", not send("vehicle", "attachTrailer", user, { vehicleA = 2, vehicleB = 1 }))

    section("動物改名：四種位置")
    install(src)
    user = newPlayer("user1", 4, 100, 100)
    local function animal(id, f)
        local a = { getVehicle = function() return f.vehicle end, getHutch = function() return f.hutch end,
            isExistInTheWorld = function() return f.world == true end, getX = function() return f.x end, getY = function() return f.y end }
        env.animals[id] = a
        return { id = id, name = "Bessie" }
    end
    local function spot(x) return { getX = function() return x end, getY = function() return 100 end } end
    check("地上、附近：過", send("animal", "rename", user, animal(1, { world = true, x = 220, y = 100 })))
    check("地上、遠處：拒絕", not send("animal", "rename", user, animal(2, { world = true, x = 221, y = 100 })) and denied() == 1)
    check("拖車在附近、動物座標是舊的：過", send("animal", "rename", user, animal(3, { vehicle = spot(100), x = 900, y = 900 })))
    check("拖車在遠處：拒絕", not send("animal", "rename", user, animal(4, { vehicle = spot(900), x = 100, y = 100 })))
    check("雞舍在附近：過", send("animal", "rename", user, animal(5, { hutch = spot(100), x = 900, y = 900 })))
    check("雞舍在遠處：拒絕", not send("animal", "rename", user, animal(6, { hutch = spot(900), x = 100, y = 100 })))
    check("在手上（不在世界裡）：照原版", send("animal", "rename", user, animal(7, { x = 900, y = 900 })))
    check("編號是字串（原版會轉數字）", not send("animal", "rename", user, { id = "2" }) and send("animal", "rename", user, { id = "1" }))
    check("查不到動物、沒有編號：照原版", send("animal", "rename", user, { id = 99 }) and send("animal", "rename", user, {}))

    section("清空垃圾桶照伺服器選項；遙控器要配對過")
    check("編號 -2（MOD 配的負數）：照原版", send("object", "triggerRemote", user, { id = -2, range = 9 }))
    env.trash = false
    check("TrashDeleteAll 關著：拒絕", not send("object", "emptyTrash", user, { x = 100, y = 100, z = 0 }))
    env.trash = true
    check("TrashDeleteAll 開著：過", send("object", "emptyTrash", user, { x = 100, y = 100, z = 0 }))
    check("編號 -1、-1.5：拒絕", not send("object", "triggerRemote", user, { id = -1, range = 9 })
        and not send("object", "triggerRemote", user, { id = -1.5, range = 9 }))
    check("編號 0、12345、沒有編號：照原版", send("object", "triggerRemote", user, { id = 0, range = 9 })
        and send("object", "triggerRemote", user, { id = 12345, range = 9 }) and send("object", "triggerRemote", user, {}))

    section("沒列的指令、原版的錯、別的 MOD 的監聽")
    install(src)
    user = newPlayer("user1", 4, 100, 100)
    for _, f in ipairs(FREE) do
        local args = { id = 8, x = 9999, y = 9999, z = 0 }
        check("· " .. f[1] .. "." .. f[2] .. " 照原版、同一張表", send(f[1], f[2], user, args) and env.applied[#env.applied].args == args)
    end
    user.caps.AddItem = true
    for _, b in ipairs({ { "object", "rotate" }, { "object", "notListed" }, { "SFarmingSystemCommands", "water" }, { "SCampfireSystemCommand", "addFuel" } }) do
        env.boom = b[2]
        local ran, errs = send(b[1], b[2], user, { x = 100, y = 100, z = 0 }, true)
        check(b[1] .. "." .. b[2] .. " 放行後原版的錯原樣外洩、只執行一次", ran and #errs == 1 and errs[1]:find("vanilla boom", 1, true) ~= nil)
    end
    env.boom = nil
    check("搜刮分派器拿到 5 個參數（第 5 個是 nil）", send("forageData", "clearData", user, {}) and env.applied[#env.applied].n == 5)
    env.heard = {}
    local args = { x = 500, y = 501, z = 0 }
    send("object", "rotate", user, args)
    check("拒絕後別的監聽照樣收到、參數沒動", #env.heard == 1 and env.heard[1].args == args and args.x == 500 and args.y == 501)
    args = { x = 500, y = 501, z = 0, timer = 1 }
    send("stove", "setOvenParamsAndToggle", user, args)
    check("拒絕爐子：後面的監聽看到不存在的樓層", #env.heard == 2 and args.x == 0 and args.y == 0 and args.z == 99 and args.timer == 1)
    check("爐子的 log 寫原本的座標", env.prints[#env.prints]:find("target: x=500 y=501 z=0", 1, true) ~= nil, env.prints[#env.prints])
    args = { x = 100, y = 100, z = 0 }
    send("stove", "setOvenParamsAndToggle", user, args)
    check("放行爐子：座標沒動", args.x == 100 and args.y == 100)

    section("檢查本身出錯：本人與權限拒絕、距離照原版，各印一次")
    install(src)
    user = newPlayer("user1", 4, 100, 100)
    user.getRole = function() return nil end
    check("讀不到角色：拒絕，不算檢查出錯", not send("event", "thunder", user, {}) and printCount("failed (") == 0)
    user.getRole = function() error("perm boom") end
    check("權限檢查出錯：拒絕、不丟錯", not send("event", "thunder", user, {}) and not send("event", "thunder", user, {}))
    check("只印一次", printCount("check for event.thunder failed") == 1 and printCount("rejecting it") == 1)
    check("整個模組共用一條規則：不同的指令名稱也只警告一次、名稱清理過", not send("forageData", "a\nb", user, {})
        and not send("forageData", "c", user, {}) and printCount("check for forageData.") == 1 and printCount("\n") == 0
        and printCount("check for forageData.a?b failed") == 1)
    getPlayerByOnlineID = function() error("lookup boom") end
    check("距離檢查出錯：照原版", send("object", "rotate", user, { x = 900, y = 900, z = 0 })
        and send("object", "rotate", user, { x = 900, y = 900, z = 0 }))
    check("也只印一次", printCount("check for object.rotate failed") == 1 and printCount("passing it to vanilla") == 1)
    getPlayerByOnlineID = function(id) return env.players[id] end
    local getOnlineID = user.getOnlineID
    user.getOnlineID = function(self) if env.fail then env.fail = false; error("id boom") end return getOnlineID(self) end
    env.fail = true
    check("本人檢查出錯：拒絕", not send("player", "onDropHeavyItem", user, { id = 4 }) and denied() == 6)
    user.getOnlineID = function() error("id boom") end
    check("連寫 log 都出錯：照樣拒絕、不丟錯", not send("player", "onDropHeavyItem", user, { id = 4 }) and denied() == 7)
    local stove = { x = 900, y = 900, z = 0 }
    check("連寫 log 都出錯：爐子的座標照樣作廢", not send("stove", "setOvenParamsAndToggle", user, stove) and stove.z == 99)
    check("寫 log 出錯只印一次", printCount("could not log a rejection") == 1)
    install(src)
    local capture = print
    print = function() error("print boom") end
    user = newPlayer("user1", 4, 100, 100)
    stove = { x = 900, y = 900, z = 0 }
    local passed = send("stove", "setOvenParamsAndToggle", user, stove)
    print = capture
    check("連警告都印不出來：照樣拒絕、作廢座標、不丟錯", not passed and stove.z == 99 and denied() == 1 and #env.heard == 1)

    section("log：欄位、額度、清理")
    install(src)
    user = newPlayer('evil\n"x"', 4, 100.7, 99.2, 1)
    user.steam = 76561198000000016.0
    send("vehicle", "damageWindow", user, { vehicle = 3 })
    newCar(3, 900, 900, 2, 5)
    send("vehicle", "damageWindow", user, { vehicle = 3, part = "WindowFrontLeft" })
    local line = env.prints[#env.prints]
    check("欄位齊全、名稱清理過", line:find('denied vehicle.damageWindow (too far): player="evil??x?" onlineID=4 steamid~76561198000000016'
        .. " at=100,99,1 target: vehicle=3. See docs/fixes.md MDFX_ServerCommandGuard", 1, true) ~= nil, line)
    send("vehicle", "setHSV", user, nil)
    check("沒有目標寫 none", env.prints[#env.prints]:find("target: none.", 1, true) ~= nil, env.prints[#env.prints])
    send("object", "rotate", user, { x = "a\nb" .. string.rep("z", 50), y = 1 })
    line = env.prints[#env.prints]
    check("參數去控制字元、截長", not line:find("\n", 1, true) and line:find("x=a?b" .. string.rep("z", 29) .. " y=1", 1, true) ~= nil, line)
    send("object", "rotate", user, { x = { 1, 2, 3 }, y = 1 })
    check("參數是表：只寫 <table>", env.prints[#env.prints]:find("target: x=<table> y=1.", 1, true) ~= nil, env.prints[#env.prints])
    check("沒有指令名稱：拒絕、不丟錯", not send("forageData", nil, user, {}))
    send("forageData", "f\n" .. string.rep("w", 90), user, {})
    line = env.prints[#env.prints]
    check("指令名稱也去控制字元、截長", not line:find("\n", 1, true) and not line:find(string.rep("w", 60), 1, true), line)
    for _ = 1, 40 do send("event", "thunder", user, {}) end
    check("每個連線 20 行加一次上限提示，照樣拒絕", printCount("MDFX_ServerCommandGuard denied") == 20
        and printCount("reached LOG_LIMIT") == 1 and denied() == 46, denied())

    section("某一支對不上只停那一支；啟用前、客戶端、形狀不符")
    local remote = { x = 900, y = 900, z = 0, vehicle = 1 }
    for i, file in ipairs(FILES) do
        for _, case in ipairs({ { "沒登記", { count = { [file] = 0 } }, 0 }, { "登記兩支", { count = { [file] = 2 } }, 2 },
            { "被 MOD 蓋掉", { dir = { [file] = "C:/Zomboid/mods/X/42/media/lua/server/" } }, 0 } }) do
            install(src, case[2])
            user = newPlayer("user1", 4, 100, 100)
            newCar(1, 900, 900, 2, 5)
            check("· " .. file .. " " .. case[1] .. "：NOT installed、其他照常",
                printCount("NOT installed for server/" .. file .. ": expected 1 OnClientCommand registration, saw " .. case[3]) == 1
                and printCount("installed on 7 of 8") == 1
                and not send(i == 1 and "vehicle" or "event", i == 1 and "damageWindow" or "thunder", user, remote))
            if case[3] == 2 then
                local probe = ({ { "event", "thunder" }, { "vehicle", "setHSV" }, { "camping", "removeTent" }, { "forageData", "x" } })[i]
                local before = #env.applied
                local _, errs = send(probe[1], probe[2], user, {}, true)
                check("· " .. file .. " 登記兩支：兩支都照原版", #env.applied == before + 2 and #errs == 0, table.concat(errs, " | "))
            end
        end
    end
    install(src, { noSystems = true })
    check("四個系統不存在：各印一次 NOT installed", printCount("(or part of it): vanilla shape changed") == 4 and printCount("installed on 4 of 8") == 1)
    install(src, { swap = true })
    local swapped, table2 = SFarmingSystemCommands, SCampfireSystemCommand
    check("系統的型別不對：不包、印 NOT installed、其他照常", printCount("NOT installed for SFarmingSystemCommands") == 1
        and printCount("NOT installed for SCampfireSystemCommand") == 1 and printCount("installed on 6 of 8") == 1
        and type(swapped) == "function" and type(table2) == "table")
    swapped("kill", newPlayer("u", 4, 1, 1), {})
    check("型別不對的那支照原版", #env.applied == 1)
    install(src, { missing = "plow" })
    check("少一條指令：印 NOT installed、其他照樣包", printCount("NOT installed for SFarmingSystemCommands (or part of it)") == 1
        and not send("SFarmingSystemCommands", "seed", newPlayer("u", 4, 1, 1), {}))
    install(src, { noBoot = true })
    check("OnGameBoot 之前照原版", send("event", "thunder", newPlayer("u", 4, 1, 1), {}))
    install(src, { server = false })
    check("客戶端／單人：什麼都不動", MDFX_ServerCommandGuard == nil and #env.boot == 0 and #env.prints == 0
        and Events.OnClientCommand.Add == env.engineAdd)
    for _, gone in ipairs({ "getVehicleById", "Vector2f", "Capability.ClimateManager" }) do
        resetEnv()
        if gone == "Capability.ClimateManager" then Capability.ClimateManager = nil else _G[gone] = nil end
        assert(_G.load(src, "=MDFX_ServerCommandGuard.lua"))()
        check("缺 " .. gone .. "：NOT installed、不換 Add", printCount("NOT installed: engine API shape changed") == 1
            and Events.OnClientCommand.Add == env.engineAdd and MDFX_ServerCommandGuard == nil)
    end
    resetEnv()
    assert(_G.load(src, "=MDFX_ServerCommandGuard.lua"))()
    local boots = #env.boot
    assert(_G.load(src, "=MDFX_ServerCommandGuard.lua"))()
    check("載入兩次：不疊", #env.boot == boots)

    print = realPrint
    return checks, failures
end

-- ── 突變 ─────────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = true },
    { name = "不看 isServer", from = "if not (type(isServer) == \"function\" and isServer()) then return end", to = "" },
    { name = "拆掉形狀檢查", from = "if not usable then", to = "if false then" },
    { name = "不檢查權限名稱還在", from = "    usable = usable and Capability[name]\n", to = "" },
    { name = "拆掉重複載入防護", from = "if MDFX_ServerCommandGuard then return end", to = "" },
    { name = "權限一律通過", from = "return MDFX_Guard.hasCapability(player, Capability[name])", to = "return true" },
    { name = "權限不看角色", guard = true, from = "return role ~= nil and role:hasCapability(capability) == true", to = "return checkPermissions(player, capability) == true" },
    { name = "讀不到角色當成出錯", guard = true, from = "role ~= nil and ", to = "" },
    { name = "權限檢查出錯改成放行", from = "return { strict = true, check = function(player)", to = "return { check = function(player)" },
    { name = "本人檢查出錯改成放行", from = "local SELF = { strict = true, ", to = "local SELF = { " },
    { name = "出錯一律拒絕", from = "why = rule.strict and \"check failed\" or nil", to = "why = \"check failed\"" },
    { name = "檢查不包 pcall", from = "local ok, why = pcall(rule.check, player, args)", to = "local ok, why = true, rule.check(player, args)" },
    { name = "手邊不看樓層", from = "HAND * HAND and math.abs(player:getZ() - z) < 1", to = "HAND * HAND" },
    { name = "手邊樓層要完全相同", from = "HAND * HAND and math.abs(player:getZ() - z) < 1", to = "HAND * HAND and player:getZ() == z" },
    { name = "手邊不量格子中心", from = "player:getX() - x - 0.5", to = "player:getX() - x" },
    { name = "手邊不驗座標", from = "if not (isWhole(x) and isWhole(y) and isWhole(z)) then return \"bad square\" end", to = "" },
    { name = "有權限就不驗座標", from = "if not (isWhole(x) and isWhole(y) and isWhole(z)) then", to = "if not (isWhole(x) and isWhole(y) and isWhole(z)) and not (allowed and can(player, allowed)) then" },
    { name = "手邊不驗 x 是整數", from = "isWhole(x) and ", to = "" },
    { name = "手邊不驗 y 是整數", from = "isWhole(y) and ", to = "" },
    { name = "手邊不驗 z 是整數", from = " and isWhole(z)", to = "" },
    { name = "手邊收小數座標", from = "type(v) == \"number\" and v == math.floor(v)", to = "type(v) == \"number\"" },
    { name = "log 展開整張表", guard = true, from = "if type(v) == \"table\" then return \"<table>\" end", to = "" },
    { name = "指令名稱不轉字串", from = "MDFX_Guard.clipTo(command, 48)", to = "command" },
    { name = "手邊放寬到 9 格", from = "local HAND = 8 ", to = "local HAND = 9 " },
    { name = "車邊放寬到 11 格", from = "local CAR = 10 ", to = "local CAR = 11 " },
    { name = "載入範圍放寬到 121 格", from = "local AREA = 120 ", to = "local AREA = 121 " },
    { name = "載入範圍縮到 119 格", from = "local AREA = 120 ", to = "local AREA = 119 " },
    { name = "載入範圍不看東西向", from = "math.abs(player:getX() - x) <= AREA and ", to = "" },
    { name = "載入範圍不看南北向", from = " and math.abs(player:getY() - y) <= AREA", to = "" },
    { name = "載入範圍不驗座標型別", from = "return type(x) == \"number\" and type(y) == \"number\"\n        and ", to = "return " },
    { name = "載入範圍只看送出者", from = "for i = first, first + 3 do", to = "for i = first, first - 1 do" },
    { name = "同一條連線少算第 4 位", from = "for i = first, first + 3 do", to = "for i = first, first + 2 do" },
    { name = "把下一條連線也算進來", from = "for i = first, first + 3 do", to = "for i = first, first + 5 do" },
    { name = "分組從送出者算起", from = "local first = id - id % 4", to = "local first = id" },
    { name = "車邊不管坐在車上", from = "if player:getVehicle() == v then return true end", to = "" },
    { name = "車邊不看樓層", from = "return math.abs(player:getZ() - z) < 1\n        and v:getClosest", to = "return v:getClosest" },
    { name = "車邊樓層不看 movingSq", from = "square and square:getZ() or math.floor(v:getZ())", to = "math.floor(v:getZ())" },
    { name = "車邊樓層看 getSquare", from = "v:getMovingSquare()", to = "v:getSquare()" },
    { name = "車邊高度不取整", from = "or math.floor(v:getZ())", to = "or v:getZ()" },
    { name = "寫 log 不包 pcall", from = "local logged, err = pcall(note, module, command, why, player, args)", to = "local logged, err = true, note(module, command, why, player, args)" },
    { name = "作廢座標不改樓層", from = "args.x, args.y, args.z = 0, 0, 99", to = "args.x, args.y = 0, 0" },
    { name = "指令表不驗型別", from = "if type(vanilla) ~= \"table\" then return false end", to = "if type(vanilla) ~= \"table\" then return true end" },
    { name = "分派函式不驗型別", from = "if type(vanilla) ~= \"function\" then return false end", to = "" },
    { name = "接拖車只看前車", from = "\"vehicle\", \"vehicleA\", \"vehicleB\" }) do\n        local v", to = "\"vehicle\", \"vehicleA\" }) do\n        local v" },
    { name = "接拖車只看拖車", from = "\"vehicle\", \"vehicleA\", \"vehicleB\" }) do\n        local v", to = "\"vehicle\", \"vehicleB\" }) do\n        local v" },
    { name = "機械作弊權限也限距離", from = " and not can(player, \"UseMechanicsCheat\")", to = "" },
    { name = "車輛編號不驗型別", from = "return type(id) == \"number\" and getVehicleById(id) or nil", to = "return getVehicleById(id)" },
    { name = "不管有沒有拖掛", from = "if v and not towing(v) then return QUIET end", to = "" },
    { name = "拖掛只看拖著別人", from = " or v:getVehicleTowedBy() ~= nil", to = "" },
    { name = "拖掛只看被拖", from = "v:getVehicleTowing() ~= nil or ", to = "" },
    { name = "沒有拖掛也記 log", from = "if why ~= QUIET then", to = "if true then" },
    { name = "動物不看拖車", from = "animal:getVehicle() or ", to = "" },
    { name = "動物不看雞舍", from = "animal:getHutch() or ", to = "" },
    { name = "手上的動物也量距離", from = "animal:isExistInTheWorld() and animal", to = "animal" },
    { name = "動物編號不轉數字", from = "local id = tonumber(args.id)", to = "local id = args.id" },
    { name = "垃圾桶不看伺服器選項", from = "if not getServerOptions():getBoolean(\"TrashDeleteAll\") then", to = "if false then" },
    { name = "垃圾桶不看距離", from = "return hand(nil)(player, args)", to = "return nil" },
    { name = "農作作弊權限也限距離", from = "water = { check = hand(\"UseFarmingCheat\") }", to = "water = { check = hand(nil) }" },
    { name = "遙控器擋到 0", from = "args.id <= -1 and", to = "args.id <= 0 and" },
    { name = "遙控器只擋剛好 -1", from = "args.id <= -1 and args.id > -2", to = "args.id == -1" },
    { name = "遙控器擋所有負數", from = " and args.id > -2", to = "" },
    { name = "伺服器自己的呼叫也檢查", from = "if rule == nil or player == nil then return true end", to = "if rule == nil then return true end" },
    { name = "沒有參數表不換成空表", from = "if type(args) ~= \"table\" then args = {} end", to = "" },
    { name = "搜刮模組只擋一條", from = "[\"*\"] = ITEMS", to = "clearData = ITEMS" },
    { name = "拒絕爐子不清座標", from = "check = hand(nil), blank = true }", to = "check = hand(nil) }" },
    { name = "每條拒絕都清座標", from = "if rule.blank then", to = "if true then" },
    { name = "不計數", from = "G.denied = G.denied + 1", to = "" },
    { name = "log 不設上限", from = "if n == nil then return end", to = "n = n or 1" },
    { name = "log 目標不清理", from = "MDFX_Guard.clip(args[key])", to = "tostring(args[key])" },
    { name = "整數收正負無限大", from = " and math.abs(v) < math.huge", to = "" },
    { name = "log 指令名稱不清理", from = "MDFX_Guard.clipTo(command, 48)", to = "tostring(command)" },
    { name = "警告照指令名稱各印一次", from = "warn(rule, string.format(", to = "warn(label(module, command), string.format(" },
    { name = "警告印不出來就丟錯", from = "pcall(MDFX_Guard.warnOnce, key, ", to = "MDFX_Guard.warnOnce(key, " },
    { name = "系統函式少傳參數表", from = "return vanilla(command, player, args)", to = "return vanilla(command, player, nil)" },
    { name = "系統少一條也算裝好", from = "complete = false", to = "" },
    { name = "不看登記幾支", guard = true, from = "hook.active = hook.seen == 1", to = "hook.active = hook.seen > 0" },
    { name = "啟用前就攔", guard = true, from = "seen = 0, active = false,", to = "seen = 0, active = true," },
    { name = "不排除 /mods/", guard = true, from = "if string.find(path, \"/mods/\", 1, true) then return nil end", to = "" },
    { name = "同一支檔只留最後一個 screen", guard = true, from = "hook.screens[#hook.screens + 1] = screen", to = "hook.screens = { screen }" },
    { name = "同一支檔只留第一個 screen", guard = true, from = "hook.screens[#hook.screens + 1] = screen", to = "hook.screens[1] = hook.screens[1] or screen" },
    { name = "OnGameBoot 不換回 Add", guard = true, from = "if event.Add == add then event.Add = engineAdd end", to = "" },
    { name = "第 5 個參數不明傳", guard = true, from = "return vanilla(module, command, player, args, nil)", to = "return vanilla(module, command, player, args)" },
}

local function replaceOnce(src, from, to)
    local s, e = src:find(from, 1, true)
    if not s then return nil, "pattern not found: " .. from end
    if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
    return src:sub(1, s - 1) .. to .. src:sub(e + 1)
end

-- 規則表的每一行各抽掉一次
local first = assert(SOURCE:find("local DISPATCHERS = {", 1, true))
local last = assert(SOURCE:find("-- ── 判定與記錄", 1, true))
local rules = 0
for s, name in SOURCE:sub(1, last):gmatch("()\n        +(%w+) = [^\n{][^\n]*,%f[\n]") do
    if s > first then
        rules = rules + 1
        MUTANTS[#MUTANTS + 1] = { name = "抽掉規則 " .. name .. "（第 " .. select(2, SOURCE:sub(1, s):gsub("\n", "")) + 1 .. " 行）",
            src = SOURCE:sub(1, s) .. (SOURCE:sub(s + 1):gsub("^[^\n]*", "", 1)) }
    end
end
for _, name in ipairs({ "water = { check", "setOvenParamsAndToggle = { check" }) do
    MUTANTS[#MUTANTS + 1] = { name = "抽掉規則 " .. name:match("%w+"), from = name, to = "unused = { check" }
end
assert(rules >= 55, "rule lines found: " .. rules)

if arg and arg[1] == "--mutants" then
    -- 先確認沒突變的套件全綠：共同的失敗會讓每個突變都被算成抓到
    local okBase, baseChecks, baseFailures = pcall(runSuite, SOURCE, true)
    print = realPrint
    if not okBase or baseFailures ~= 0 then
        realPrint("BASELINE FAILED — " .. (okBase and (baseFailures .. "/" .. baseChecks .. " 項失敗") or ("套件拋錯：" .. tostring(baseChecks))))
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local src, why = m.src, nil
        if m.whole then src = "" elseif m.guard then src = SOURCE elseif not src then src, why = replaceOnce(SOURCE, m.from, m.to) end
        if m.guard then guardSrc, why = replaceOnce(GUARD_SOURCE, m.from, m.to) end
        if not (src and guardSrc) then
            guardSrc = GUARD_SOURCE
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, src, true)
            guardSrc = GUARD_SOURCE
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

local checks, failures = runSuite(SOURCE, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
