--[[
MDFX_ServerCommandGuard — 強化多人伺服器對原版客戶端指令的驗證（42.23）

【缺陷】原版多人伺服器對部分客戶端指令的驗證不完整。細節屬攻擊面分析，依家族保密規則只寫在本機知識庫
（fixes-dev 的 references/server-commands.md）。

【本補丁】只在伺服器生效：把原版介面的條件，在伺服器執行前再檢查一次。規則表是下面的 DISPATCHERS、COMMAND_TABLES 與
COMMAND_FUNCTIONS，四類：
- 本人：參數的角色必須是送指令的人。
- 權限：管理員與除錯功能依功能看對應的管理權限；原版 42.23 已經沒有送出端的舊指令要 AddItem。看玩家的角色（MDFX_Guard.hasCapability）。
- 距離：手邊（格子中心 HAND 格、同樓層）、車邊（坐在那台車上，或離車身 CAR 格、同樓層）、載入範圍（兩軸各 AREA 格、不看樓層）。
  載入範圍算同一條連線的任一角色：原版有幾條不帶送出者，或固定用第 1 位玩家送（VehicleWindow.java:79-81、
  CFarmingSystem.lua:182），分割畫面時伺服器拿到的不是實際操作的那位。
- 狀態：清空垃圾桶照伺服器選項 TrashDeleteAll；脫鉤的車要真的有拖掛；遙控器要配對過。
沒有列的指令原樣交給原版；通過的指令也原樣交給原版（同一張參數表）。

【掛點】
- 四支原版檔的 OnClientCommand 分派器由 MDFX_Guard.screenCommands 攔，每支檔各自恰好登記一支才啟用。
- 農作、陷阱、營火、飼料槽走 GlobalObject 系統，不經過 OnClientCommand：OnGameBoot 時包 SFarmingSystemCommands、STrapSystemCommands
  的欄位與全域函式 SCampfireSystemCommand、SFeedingTroughSystemCommand（SFarmingSystem.lua:84、STrapSystem.lua:69、
  SCampfireSystem.lua:168、SFeedingTroughSystem.lua:52 每次都重新查）。不包 SFarmingSystem.OnClientCommand：
  MDFX_FarmingDestroyResyncServer 認那支函式的來源檔。

【不改的事】
- player 是 nil＝伺服器自己呼叫（SFarmingSystem.lua:640），照原版；客戶端送來的一定有角色。
- 目標不存在（車、動物查不到）照原版。
- 只擋原版的處理器，其他 MOD 自己登記的監聽照樣收到。爐子那條拒絕時另把參數的座標改成不存在的第 99 層：
  引擎把同一張參數表傳給每個監聽，排在原版後面、以為原版已經執行過的監聽（安全屋 MOD 的 Permissions.lua，P.onClientCommand）
  才找不到格子（IsoWorld.isValidSquare，IsoWorld.java:3153-3155），不會去還原一座沒動過的爐子。
- 自己的檢查出錯：本人與權限的拒絕，其餘照原版；各印一次。寫拒絕 log 出錯時照樣拒絕。原版的錯誤原樣外洩。

【log】每次拒絕記一行：指令、原因、名稱、onlineID、SteamID、角色位置、參數裡的目標。每個連線每 session 最多 LOG_LIMIT 行
（額度的算法見 MDFX_Guard.refusalLog）。沒有拖掛的車收到脫鉤只是不執行、不記：原版自己就會送（接拖車做到一半取消時的
ISAttachTrailerToVehicle:stop()、同一次脫鉤送兩遍）。

【已知限制】
- 攔不到原版的登記（印 NOT installed、那支檔照原版）：別的 MOD 整份蓋掉原版檔、在本檔載入前就 require 原版檔。
- 距離用伺服器當下知道的角色位置：動作送出後走遠、死亡後畫面跟著屍變的自己走遠，或剛傳送時可能被拒。

【退場條件】
官方逐條補上寄件者、權限或距離檢查；補一條、拿掉一條。遊戲更新後跑 `python scripts/check_vanilla_alignment.py`。
]]

if MDFX_ServerCommandGuard then return end
if not (type(isServer) == "function" and isServer()) then return end

local HAND = 8         -- 格子中心到角色；爐子面板離 3 格就自己關（ISOvenUI.lua:95-101），清垃圾桶的確認視窗不會，所以留寬
local CAR = 10         -- 車身矩形到角色（同原版接拖車的遠距警告，BaseVehicle.java:10099-10106）
local AREA = 120       -- 客戶端平常載入到 80 格，150 km/h 時正前方約 110 格（IsoChunkMap.java:99-112、867-880）
local LOG_LIMIT = 20   -- 每個連線每 session 的拒絕 log 行數

local function say(message)
    print("[MinidoracatFixes] MDFX_ServerCommandGuard " .. message .. " See docs/fixes.md MDFX_ServerCommandGuard")
end

local usable = Events and Events.OnClientCommand and Events.OnClientCommand.Add and Events.OnGameBoot and Events.OnGameBoot.Add
    and getFilenameOfClosure and getPlayerByOnlineID and getVehicleById and getAnimal and getServerOptions
    and Vector2f and Capability
for _, name in ipairs({ "AddItem", "AnimalCheats", "ClimateManager", "ConnectWithDebug", "UseDebugContextMenu", "UseFarmingCheat",
    "UseMechanicsCheat" }) do
    usable = usable and Capability[name]
end
if not usable then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local G = { denied = 0 }
MDFX_ServerCommandGuard = G

-- 每連線的拒絕行額度（MDFX_Guard.lua 依路徑排序先於本檔載入，LuaManager.java:1188）
local count = MDFX_Guard.refusalLog(LOG_LIMIT, nil)

-- ── 條件 ────────────────────────────────────────────────────────
-- 規則＝{ check, strict, blank }。check(player, args) 回 nil＝放行、QUIET＝不執行也不記、其他字串＝拒絕原因；
-- strict＝檢查出錯時拒絕；blank＝拒絕時作廢座標（見檔頭）
local QUIET = "quiet"

local function can(player, name)
    return MDFX_Guard.hasCapability(player, Capability[name])
end

local function need(name)
    return { strict = true, check = function(player)
        if can(player, name) then return nil end
        return "no " .. name
    end }
end

local SELF = { strict = true, check = function(player, args)
    if args.id == player:getOnlineID() then return nil end
    return "not the sender"
end }

-- 引擎會把座標取整再找格子，所以只收整數（原版送的都是），量到的才是同一格
local function isWhole(v)
    return type(v) == "number" and v == math.floor(v) and math.abs(v) < math.huge
end

local function inReach(player, x, y, z)
    local dx, dy = player:getX() - x - 0.5, player:getY() - y - 0.5
    return dx * dx + dy * dy <= HAND * HAND and math.abs(player:getZ() - z) < 1
end

-- allowed＝有這個權限就不限距離（座標照樣要是整數）
local function hand(allowed)
    return function(player, args)
        local x, y, z = args.x, args.y, args.z
        if not (isWhole(x) and isWhole(y) and isWhole(z)) then return "bad square" end
        if inReach(player, x, y, z) or allowed and can(player, allowed) then return nil end
        return "too far"
    end
end

local function near(player, x, y)
    return type(x) == "number" and type(y) == "number"
        and math.abs(player:getX() - x) <= AREA and math.abs(player:getY() - y) <= AREA
end

-- 同一條連線的任一角色在範圍內：onlineID＝連線槽×4＋玩家索引（GameServer.java:2596、ConnectCoopPacket.java:121）
local function inArea(player, x, y)
    if near(player, x, y) then return true end
    local id = player:getOnlineID()
    local first = id - id % 4
    for i = first, first + 3 do
        local other = getPlayerByOnlineID(i)
        if other and near(other, x, y) then return true end
    end
    return false
end

local AREA_SQUARE = { check = function(player, args)
    if inArea(player, args.x, args.y) then return nil end
    return "too far"
end }

-- 和原版同一個查法、同一個參數：不會檢查一台、改到另一台
local function vehicle(id)
    return type(id) == "number" and getVehicleById(id) or nil
end

local function towing(v)
    return v:getVehicleTowing() ~= nil or v:getVehicleTowedBy() ~= nil
end

local function besideCar(player, v)
    if player:getVehicle() == v then return true end
    -- 樓層看 movingSq（只在 postupdate 寫，BaseVehicle.java:3821-3825）：收到物理封包到下一次 update 之間 getZ() 是公尺，
    -- getSquare() 也照它找（VehiclePhysicsPacket.java:146-160、BaseVehicle.java:9806-9807）。剛載入還沒有這格時 getZ() 是存檔的樓層
    local square = v:getMovingSquare()
    local z = square and square:getZ() or math.floor(v:getZ())
    -- getClosestPointOnExtents 回傳距離平方（BaseVehicle.java:5025）
    return math.abs(player:getZ() - z) < 1
        and v:getClosestPointOnExtents(player:getX(), player:getY(), Vector2f.new()) <= CAR * CAR
end

local function carSide(player, args)
    for _, field in ipairs({ "vehicle", "vehicleA", "vehicleB" }) do
        local v = vehicle(args[field])
        if v and not besideCar(player, v) and not can(player, "UseMechanicsCheat") then return "too far" end
    end
    return nil
end

local function carArea(player, args)
    local v = vehicle(args.vehicle)
    if v == nil or inArea(player, v:getX(), v:getY()) then return nil end
    return "too far"
end

-- 先問有沒有拖掛，再照 check
local function towed(check)
    return { check = function(player, args)
        local v = vehicle(args.vehicle)
        if v and not towing(v) then return QUIET end
        return check(player, args)
    end }
end

local CAR_SIDE, CAR_AREA = { check = carSide }, { check = carArea }

-- 動物在拖車或雞舍裡時量拖車、雞舍；在手上或位置不明照原版
local ANIMAL = { check = function(player, args)
    local id = tonumber(args.id)
    local animal = id and getAnimal(id)
    local at = animal and (animal:getVehicle() or animal:getHutch() or animal:isExistInTheWorld() and animal)
    if not at or inArea(player, at:getX(), at:getY()) then return nil end
    return "too far"
end }

local TRASH = { check = function(player, args)
    if not getServerOptions():getBoolean("TrashDeleteAll") then return "TrashDeleteAll is off" end
    return hand(nil)(player, args)
end }

-- -1 是還沒配對（原版選單不會送）；引擎把小數往零截成整數，-1.x 也是 -1。其他負數可以是 MOD 配的編號
local REMOTE = { check = function(_, args)
    if type(args.id) == "number" and args.id <= -1 and args.id > -2 then return "remote not linked" end
    return nil
end }

local ITEMS, DEBUG, ANIMALS, MECHANICS = need("AddItem"), need("UseDebugContextMenu"), need("AnimalCheats"), need("UseMechanicsCheat")

-- ── 規則表 ──────────────────────────────────────────────────────
-- 原版 OnClientCommand 分派器：server/ 底下的檔 → 模組 → 指令（"*"＝整個模組）
local DISPATCHERS = {
    ["ClientCommands.lua"] = {
        player = {
            onDropHeavyItem = SELF,
            onVehicleSleep = SELF,
        },
        deadBody = {
            addBody = SELF,
        },
        object = {
            addFluidDebug = need("ConnectWithDebug"),
            updateOverlaySprite = ITEMS,
            setWaterAmount = ITEMS,
            addWaterContainer = ITEMS,
            removeFluidContainer = ITEMS,
            plumbObject = ITEMS,
            removeBush = ITEMS,
            shovelGround = ITEMS,
            emptyTrash = TRASH,
            openCloseCurtain = AREA_SQUARE,
            rotate = AREA_SQUARE,
            triggerRemote = REMOTE,
        },
        fireplace = {
            setFuel = DEBUG,
        },
        bbq = {
            setFuel = DEBUG,
        },
        hutch = {
            dirt = ANIMALS,
            nestBoxDirt = ANIMALS,
        },
        event = {
            thunder = need("ClimateManager"),
        },
        stove = {
            setOvenParamsAndToggle = { check = hand(nil), blank = true },
        },
        animal = {
            rename = ANIMAL,
        },
        erosion = {
            disableForSquare = AREA_SQUARE,
        },
    },
    ["Vehicles/VehicleCommands.lua"] = {
        vehicle = {
            setHSV = MECHANICS,
            setBloodIntensity = MECHANICS,
            putKeyOnDoor = ITEMS,
            attachTrailer = CAR_SIDE,
            detachTrailer = towed(carSide),
            configHeadlight = CAR_SIDE,
            setSkinIndex = CAR_SIDE,
            damageWindow = CAR_AREA,
            detachTrailerSpontaneous = towed(carArea),
            removeKeyFromDoor = CAR_AREA,
        },
    },
    ["Camping/camping_tent.lua"] = {
        camping = {
            removeTent = ITEMS,
        },
    },
    ["Foraging/forageServer.lua"] = {
        forageData = {
            ["*"] = ITEMS,
        },
    },
}

-- GlobalObject 系統，全域是指令表（每條指令一個欄位）
local COMMAND_TABLES = {
    SFarmingSystemCommands = {
        cheat = need("UseFarmingCheat"),
        water = { check = hand("UseFarmingCheat") },
        destroy = AREA_SQUARE,
        kill = ITEMS,
        removePlant = ITEMS,
        plow = ITEMS,
        harvest = ITEMS,
        seed = ITEMS,
        fertilize = ITEMS,
        cureFlies = ITEMS,
        cureMildew = ITEMS,
        cureAphids = ITEMS,
        cureSlugs = ITEMS,
    },
    STrapSystemCommands = {
        remove = ITEMS,
        removeAnimal = ITEMS,
        addBait = ITEMS,
        removeBait = ITEMS,
        destroy = ITEMS,
    },
}

-- GlobalObject 系統，全域是一支函式（第 1 個參數是指令）
local COMMAND_FUNCTIONS = {
    SCampfireSystemCommand = {
        setFuel = DEBUG,
        addFuel = ITEMS,
        lightFire = ITEMS,
        putOutCampfire = ITEMS,
        removeCampfire = ITEMS,
    },
    SFeedingTroughSystemCommand = {
        addFeed = ITEMS,
        addWater = ITEMS,
    },
}

-- ── 判定與記錄 ──────────────────────────────────────────────────
-- 指令名稱是客戶端給的，會進 log：去控制字元、截長，不是字串也不丟錯
local function label(module, command)
    return module .. "." .. MDFX_Guard.clipTo(command, 48)
end

local function note(module, command, why, player, args)
    local n, who = count(player)
    if n == nil then return end
    if n > LOG_LIMIT then
        say("reached LOG_LIMIT for " .. who .. "; further rejections are not logged this session.")
        return
    end
    local target = {}
    for _, key in ipairs({ "id", "vehicle", "vehicleA", "vehicleB", "x", "y", "z" }) do
        if args[key] ~= nil then target[#target + 1] = key .. "=" .. MDFX_Guard.clip(args[key]) end
    end
    say(string.format("denied %s (%s): %s at=%s,%s,%s target: %s.", label(module, command), why, who,
        tostring(math.floor(player:getX())), tostring(math.floor(player:getY())), tostring(math.floor(player:getZ())),
        #target > 0 and table.concat(target, " ") or "none"))
end

-- 同一條規則只警告一次（指令名稱是客戶端給的，不能當鍵）；印不出來不影響判定
local function warn(key, message)
    pcall(MDFX_Guard.warnOnce, key, "MDFX_ServerCommandGuard " .. message .. " See docs/fixes.md MDFX_ServerCommandGuard")
end

-- 回 true＝交給原版
local function allow(module, command, rule, player, args)
    if rule == nil or player == nil then return true end
    if type(args) ~= "table" then args = {} end -- 引擎把空表傳成 nil
    local ok, why = pcall(rule.check, player, args)
    if not ok then
        warn(rule, string.format("check for %s failed (%s); %s.", label(module, command), tostring(why),
            rule.strict and "rejecting it" or "passing it to vanilla"))
        why = rule.strict and "check failed" or nil
    end
    if why == nil then return true end
    if why ~= QUIET then
        G.denied = G.denied + 1
        local logged, err = pcall(note, module, command, why, player, args)
        if rule.blank then args.x, args.y, args.z = 0, 0, 99 end
        if not logged then warn(G, "could not log a rejection (" .. tostring(err) .. "); still rejecting.") end
    end
    return false
end

-- ── 安裝 ────────────────────────────────────────────────────────
local installed = 0

for file, modules in pairs(DISPATCHERS) do
    MDFX_Guard.screenCommands(file, function(module, command, player, args)
        local rules = modules[module]
        return rules == nil or allow(module, command, rules[command] or rules["*"], player, args)
    end, function(seen)
        if seen == 1 then
            installed = installed + 1
        else
            say("NOT installed for server/" .. file .. ": expected 1 OnClientCommand registration, saw " .. seen
                .. "; re-check docs/fixes.md.")
        end
    end)
end

local function wrapFunction(name, rules)
    local vanilla = _G[name]
    if type(vanilla) ~= "function" then return false end
    _G[name] = function(command, player, args)
        if allow(name, command, rules[command], player, args) then
            return vanilla(command, player, args)
        end
    end
    return true
end

local function wrapTable(name, rules)
    local vanilla = _G[name]
    if type(vanilla) ~= "table" then return false end
    local complete = true
    for command, rule in pairs(rules) do
        local handler = vanilla[command]
        if type(handler) == "function" then
            vanilla[command] = function(player, args)
                if allow(name, command, rule, player, args) then return handler(player, args) end
            end
        else
            complete = false
        end
    end
    return complete
end

local function wrapSystems(systems, wrap)
    for name, rules in pairs(systems) do
        if wrap(name, rules) then
            installed = installed + 1
        else
            say("NOT installed for " .. name .. " (or part of it): vanilla shape changed; re-check docs/fixes.md.")
        end
    end
end

Events.OnGameBoot.Add(function()
    wrapSystems(COMMAND_TABLES, wrapTable)
    wrapSystems(COMMAND_FUNCTIONS, wrapFunction)
    say("installed on " .. installed .. " of 8 vanilla command handlers.")
end)
