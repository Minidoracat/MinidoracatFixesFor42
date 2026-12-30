--[[
MDFX_Guard — server 端 vanilla 守衛的共用骨架

本檔不修任何東西，只把 server 端守衛重複的六件事收成一處：

1. **`isServer()` 閘門**——這些爆點只存在於 dedicated server 的封包重建路徑，
   client／單人不安裝（`server/` 目錄在單人也會載入，所以閘門要自己判）。
   `isServer` 在檔案載入時可能還沒註冊，所以先驗型別再呼叫。
2. **形狀檢查**——class 表存在、每個要包的 method 都還是 function；不符就印
   一次 `NOT installed: … shape changed` 並放棄安裝（不猜、不硬包）。
3. **冪等 marker**——marker 存第一個 wrapper 的引用：`Core.ResetLua` 重載時
   vanilla 重建整張表、marker 隨之消失、重跑重新包裝；後載 MOD 整支替換其中任一支
   目標函式時，`OnGameBoot` 復查逐支比對，把「他的版本」當那一支的新 original 再包一層
   （chain，兩邊行為都保留），沒被換的照用原本的 original。比本補丁更晚的替換不在保證範圍。
4. **一 session 一次的診斷**——正式服的爆點頻率是每天數十次量級，逐次寫 log
   等於自製日誌洪水（家族 Log 坑見 pitfalls.md）。
5. **權限、拒絕 log 與車輛距離的小函式**——`hasCapability`（玩家的角色有沒有某個權限）、`steamText`、`clip`、`refusalLog`（每個連線的拒絕行額度）
   與 `areaReach`／`vehicleReach`（到車輛某一區、到車心的距離與門檻）。訊息字串留在各守衛自己組：已發布的 log 是
   分析 repo 的搜尋目標，搬家不能改字。
6. **攔原版檔的 OnClientCommand 分派器**——`screenCommands`：全 MOD 只在這裡暫換一次
   `Events.OnClientCommand.Add`（兩處各換各的，換回的順序會互蓋）。

放 `shared/` 是因為 PZ 的載入順序是 shared → client → server，server 端的
守衛檔一定拿得到它。本檔在 client／單人也會載入，但只是定義函式、不做事。

單人也要修的守衛在 spec 加 `solo = true`：伺服器與單人都安裝，多人客戶端不安裝。

刻意不做成框架：需要的守衛自己寫 wrapper 本體，骨架只負責安裝時機、形狀把關
與上面幾個小函式。`MDFX_ReloadSpeedGuard`（shared 三端、沒有
`isServer()` 閘門）與 `MDFX_ButcherMeatRatio`（vanilla 函式本身在單人也會跑，
加閘門等於在單人關掉修復）形狀不同，刻意不改走本骨架。
]]

MDFX_Guard = MDFX_Guard or {}

local warned = {}

-- 一 session 一次的診斷。回傳是否真的印了（測試用得到）。
function MDFX_Guard.warnOnce(key, message)
    if warned[key] then
        return false
    end
    warned[key] = true
    print("[MinidoracatFixes] " .. message)
    return true
end

-- 玩家的角色有沒有這個權限（Capability.X）。伺服器在玩家連上與改權限時寫進角色（GameServer.java:2761、3567）；讀不到角色當沒有。
-- 權限一律用這支，不用 checkPermissions
function MDFX_Guard.hasCapability(player, capability)
    local role = player:getRole()
    return role ~= nil and role:hasCapability(capability) == true
end

-- SteamID 是 long，轉成 Lua 會捨入（16 的倍數），從 1e14 起 tostring 是科學記號：拆兩半拼出十進位
function MDFX_Guard.steamText(player)
    local v = player:getSteamID()
    if type(v) ~= "number" or v <= 0 then return "none" end
    local hi = math.floor(v / 1e9)
    local lo = tostring(math.floor(v - hi * 1e9))
    return (hi > 0 and tostring(hi) .. string.rep("0", 9 - #lo) or "") .. lo
end

-- log 用：截到 n 字，控制字元與引號換成 ?。表不展開（Kahlua 的 tostring 會走完整張表，KahluaUtil.java:248-269）。
-- 少傳的參數在 Kahlua 是殘值、不是 nil，所以不用預設值：32 字用 clip
function MDFX_Guard.clipTo(v, n)
    if type(v) == "table" then return "<table>" end
    return (string.gsub(string.sub(tostring(v), 1, n), "[%c\"]", "?"))
end

function MDFX_Guard.clip(v)
    return MDFX_Guard.clipTo(v, 32)
end

-- 拒絕 log 的每連線額度。回傳 count(player) → n, who：
--   n == nil：這個連線已封頂，不印；n > limit：印一次上限提示；其餘印第 n 行。
--   who＝'player="<名稱>" onlineID=<id> steamid~<SteamID>'。
-- 連線以 SteamID|onlineID 計（SteamID 是捨入值，相鄰帳號會相同），非 Steam 伺服器用 onlineID|名稱，
-- 一個人洗版蓋不掉別人的拒絕行。給了 maxTracked：記住的連線超過這個數就整表重來（長時間不重啟也不會一直長）；
-- 沒給就整個 session 累計。
function MDFX_Guard.refusalLog(limit, maxTracked)
    local logged, tracked = {}, 0
    return function(p)
        local sid, id = MDFX_Guard.steamText(p), tostring(p:getOnlineID())
        local key = sid ~= "none" and (sid .. "|" .. id) or (id .. "|" .. tostring(p:getUsername()))
        local n = logged[key]
        if n == nil then
            if maxTracked and tracked >= maxTracked then logged, tracked = {}, 0 end
            tracked = tracked + 1
            n = 0
        end
        n = n + 1
        if n > limit + 1 then return nil end
        logged[key] = n
        return n, "player=\"" .. MDFX_Guard.clip(p:getUsername()) .. "\" onlineID=" .. id .. " steamid~" .. sid
    end
end

-- 這件是不是還拿得到的肥料或堆肥（MDFX_FertilizeGuard 的玩家端與伺服器端共用）。用完的物品容器是 nil，在地上用完的
-- 還留著世界物件的參照、索引是 -1（ItemUser.RemoveItem）；原版兩種肥料有標籤，再認原版選單自己認的兩個類型名。
-- only："Fertilizer" 只認化肥、"CompostBag" 只認堆肥、nil 兩種都認
function MDFX_Guard.isFertilizer(item, only)
    if not item then return false end
    local onGround = item:getWorldItem()
    if item:getContainer() == nil and (onGround == nil or onGround:getWorldObjectIndex() == -1) then return false end
    local kind = item:getType()
    return only ~= "CompostBag" and (kind == "Fertilizer" or item:hasTag(ItemTag.FERTILIZER))
        or only ~= "Fertilizer" and (kind == "CompostBag" or item:hasTag(ItemTag.COMPOST))
end

local REACH_MARGIN = 2 -- 區域半對角線之外再容許幾格（站位與位置同步的誤差）

local function hypot(dx, dy)
    return math.sqrt(dx * dx + dy * dy)
end

-- 角色到車輛某一區中心的水平距離與門檻（區域半對角線＋REACH_MARGIN）。區域大小已含模型倍率
-- （VehicleScript.java:483-486）；原版選單的走位目標就是這個中心。這台車沒有這一區回 nil，由呼叫端決定怎麼記。
function MDFX_Guard.areaReach(vehicle, areaId, chr)
    local area = areaId and vehicle:getScript():getAreaById(areaId)
    local center = area and vehicle:getAreaCenter(areaId)
    if center == nil then return nil end
    local w, h = area:getW(), area:getH()
    return hypot(chr:getX() - center:getX(), chr:getY() - center:getY()), math.sqrt(w * w + h * h) / 2 + REACH_MARGIN
end

-- 某一點到車心的水平距離與門檻（車身半對角線＋range）。getExtents 是全寬（x）與全長（z），已含模型倍率（VehicleScript.java:438）
function MDFX_Guard.vehicleReach(vehicle, x, y, range)
    local ext = vehicle:getScript():getExtents()
    return hypot(x - vehicle:getX(), y - vehicle:getY()), hypot(ext:x(), ext:z()) / 2 + range
end

-- 攔原版 server/ 檔登記的 OnClientCommand 分派器。原版把指令表放在檔內 local，拿不到單一指令，只能包整支分派器：
-- 專用伺服器先載入全部 shared/ 再載入 server/（GameServer.java:1469-1471），所以守衛在 shared/ 載入時暫換
-- Events.OnClientCommand.Add（Events.X 是一般 Lua 表，Event.java:78-83），以 getFilenameOfClosure（LuaManager.java:7345-7347）
-- 認出原版檔（路徑不含 /mods/）傳進來的函式，換成包裝再交給引擎；其他函式原樣轉交。OnGameBoot 換回 Add。
--   file    原版檔在 media/lua/server/ 底下的相對路徑
--   screen  (module, command, player, args)：回 true 才交給原版。同一支檔登記多個時依序問，有一個不放行就停。自己包 pcall
--   ready   (seen)：OnGameBoot 時呼叫，seen＝這支檔登記了幾支分派器
-- 每支檔分開算：恰好登記一支才啟用，否則那支檔的包裝原樣轉交、其他檔照常。只在伺服器呼叫；用到的引擎函式由呼叫端先驗。
local hooks, engineAdd = {}, nil

local function hookFor(fn)
    local ok, file = pcall(getFilenameOfClosure, fn)
    if not ok or type(file) ~= "string" then return nil end
    local path = string.lower((string.gsub(file, "\\", "/")))
    if string.find(path, "/mods/", 1, true) then return nil end
    for i = 1, #hooks do
        if string.sub(path, -#hooks[i].file) == hooks[i].file then return hooks[i] end
    end
    return nil
end

local function wrapDispatcher(hook, vanilla)
    return function(module, command, player, args)
        if hook.active then
            for i = 1, #hook.screens do
                if not hook.screens[i](module, command, player, args) then return end
            end
        end
        -- 第 5 個參數明傳 nil：forageServer 的分派器宣告了 5 個（forageServer.lua:56），少傳的在 Kahlua 是殘值
        return vanilla(module, command, player, args, nil)
    end
end

function MDFX_Guard.screenCommands(file, screen, ready)
    if engineAdd == nil then
        local event = Events.OnClientCommand
        engineAdd = event.Add
        local function add(fn)
            local hook = type(fn) == "function" and hookFor(fn)
            if hook then
                hook.seen = hook.seen + 1
                fn = wrapDispatcher(hook, fn)
            end
            return engineAdd(fn)
        end
        event.Add = add
        Events.OnGameBoot.Add(function()
            if event.Add == add then event.Add = engineAdd end
            for i = 1, #hooks do
                local hook = hooks[i]
                hook.active = hook.seen == 1
                for j = 1, #hook.ready do hook.ready[j](hook.seen) end
            end
        end)
    end
    file = "/media/lua/server/" .. string.lower(file)
    local hook
    for i = 1, #hooks do
        if hooks[i].file == file then hook = hooks[i] end
    end
    if hook == nil then
        hook = { file = file, seen = 0, active = false, screens = {}, ready = {} }
        hooks[#hooks + 1] = hook
    end
    hook.screens[#hook.screens + 1] = screen
    hook.ready[#hook.ready + 1] = ready
end

-- 只在 dedicated server 執行 install：立即跑一次，並在 OnGameBoot 復查一次。
function MDFX_Guard.onServer(install)
    local function run()
        if type(isServer) == "function" and isServer() then
            install()
        end
    end
    run()
    if Events and Events.OnGameBoot then
        Events.OnGameBoot.Add(run)
    end
end

-- 在專用伺服器與單人執行 install（這些動作在單人由遊戲自己做完）；多人客戶端不做。單人進場時才載入 server/，
-- OnGameBoot 已經過了，所以在 OnInitGlobalModData 復查。只給 server/ 的檔案用：shared/ 在主選單就載入，那時還不知道會不會連進多人。
function MDFX_Guard.onHost(install)
    if type(isClient) ~= "function" or isClient() then return end
    install()
    if Events and Events.OnInitGlobalModData then
        Events.OnInitGlobalModData.Add(install)
    end
end

-- 包裝 vanilla class 的 method。
-- spec = {
--   name    = "fooGuard",              -- marker 與診斷 key 用
--   class   = "ISFoo",                 -- 全域名字（每輪重新查，才吃得到 ResetLua 後的新表）
--   methods = { "complete", "update" },-- 全部都要存在才安裝；methods[1] 是 marker 的錨
--   build   = function(originals) return { complete = fn, update = fn } end,
--   solo    = true,                    -- 選用：單人也要修（安裝時機改走 onHost）
-- }
-- 每個 spec 這次裝的 wrapper 與它們包住的原函式記在 MDFX_Guard.installed[marker]（不放進 class 表）。
-- 復查時逐一比對本守衛包過的 method：被換掉的那幾支以現任函式為原函式，沒被換的沿用原本的原函式，整組重包。
MDFX_Guard.installed = MDFX_Guard.installed or {}
function MDFX_Guard.wrap(spec)
    local marker = "MDFX_" .. spec.name
    local anchor = spec.methods[1]

    local register = spec.solo and MDFX_Guard.onHost or MDFX_Guard.onServer
    register(function()
        local cls = _G[spec.class]
        if type(cls) ~= "table" then
            cls = nil
        end
        local current = {}
        for i = 1, #spec.methods do
            local fn = cls and cls[spec.methods[i]]
            if type(fn) ~= "function" then
                cls = nil
                break
            end
            current[spec.methods[i]] = fn
        end
        if not cls then
            MDFX_Guard.warnOnce(marker .. ":shape", spec.name
                .. " NOT installed: vanilla " .. spec.class
                .. " shape changed; re-check docs/fixes.md")
            return
        end
        local mine = MDFX_Guard.installed[marker]
        local originals, stale = {}, false
        for name, fn in pairs(current) do
            local w = mine and mine.wrappers[name]
            if w == fn then
                originals[name] = mine.originals[name]
            else
                originals[name] = fn
                if w ~= nil then stale = true end
            end
        end
        if cls[marker] == cls[anchor] then
            if not stale then return end
        end
        local wrappers = spec.build(originals)
        for name, fn in pairs(wrappers) do
            cls[name] = fn
        end
        MDFX_Guard.installed[marker] = { wrappers = wrappers, originals = originals }
        cls[marker] = cls[anchor]
    end)
end
