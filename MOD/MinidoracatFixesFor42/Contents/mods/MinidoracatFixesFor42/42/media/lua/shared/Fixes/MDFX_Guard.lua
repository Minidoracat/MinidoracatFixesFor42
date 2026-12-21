--[[
MDFX_Guard — server 端 vanilla 守衛的共用骨架

本檔不修任何東西，只把 server 端守衛重複的五件事收成一處：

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
5. **拒絕 log 與車輛距離的小函式**——`steamText`、`clip`、`refusalLog`（每個連線的拒絕行額度）
   與 `areaReach`／`vehicleReach`（到車輛某一區、到車心的距離與門檻）。訊息字串留在各守衛自己組：已發布的 log 是
   分析 repo 的搜尋目標，搬家不能改字。

放 `shared/` 是因為 PZ 的載入順序是 shared → client → server，server 端的
守衛檔一定拿得到它。本檔在 client／單人也會載入，但只是定義函式、不做事。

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

-- SteamID 是 long，轉成 Lua 會捨入（16 的倍數），從 1e14 起 tostring 是科學記號：拆兩半拼出十進位
function MDFX_Guard.steamText(player)
    local v = player:getSteamID()
    if type(v) ~= "number" or v <= 0 then return "none" end
    local hi = math.floor(v / 1e9)
    local lo = tostring(math.floor(v - hi * 1e9))
    return (hi > 0 and tostring(hi) .. string.rep("0", 9 - #lo) or "") .. lo
end

-- log 用：控制字元與引號換成 ?，截到 n 字。少傳的參數在 Kahlua 是殘值、不是 nil，所以不用預設值：32 字用 clip
function MDFX_Guard.clipTo(v, n)
    return (string.sub((string.gsub(tostring(v), "[%c\"]", "?")), 1, n))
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

-- 包裝 vanilla class 的 method。
-- spec = {
--   name    = "fooGuard",              -- marker 與診斷 key 用
--   class   = "ISFoo",                 -- 全域名字（每輪重新查，才吃得到 ResetLua 後的新表）
--   methods = { "complete", "update" },-- 全部都要存在才安裝；methods[1] 是 marker 的錨
--   build   = function(originals) return { complete = fn, update = fn } end,
-- }
-- 每個 spec 這次裝的 wrapper 與它們包住的原函式記在 MDFX_Guard.installed[marker]（不放進 class 表）。
-- 復查時逐一比對本守衛包過的 method：被換掉的那幾支以現任函式為原函式，沒被換的沿用原本的原函式，整組重包。
MDFX_Guard.installed = MDFX_Guard.installed or {}
function MDFX_Guard.wrap(spec)
    local marker = "MDFX_" .. spec.name
    local anchor = spec.methods[1]

    MDFX_Guard.onServer(function()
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
