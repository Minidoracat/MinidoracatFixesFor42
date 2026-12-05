--[[
MDFX_TakeEnginePartsGuard — 強化伺服器端驗證：拿取引擎零件照原版機械選單的條件檢查

【缺陷】（行號為 42.22.2 原版 Lua 與反編譯快照）
多人遊戲的「拿取引擎零件」由伺服器執行 `complete`（shared/Vehicles/TimedActions/ISTakeEngineParts.lua:31-71）。
本補丁讓伺服器完成這個動作時，照原版機械選單給這個選項的條件（client/Vehicles/ISUI/ISVehicleMechanics.lua:324-326、:463-493）再檢查一次。
細節屬攻擊面分析，依家族保密規則只寫在本機知識庫（fixes-dev 的 references/timed-actions.md）。

【本補丁】
包裝 `ISTakeEngineParts.complete`（只在 `isServer()`）。物品、零件或車是 nil 時交給原函式（原版自己回 false）。
其餘依序檢查五項，任一不符就回 false、不呼叫原函式（原版 `complete` 在這之前沒有任何作用），記一行拒絕：
1. 零件是引擎：`getId() == "Engine"`（原版修引擎同一條，ISRepairEngine.lua:39）。
2. 物品是這個角色身上的扳手：最外層容器是這個角色的主背包（`getInventory()`）、有 Wrench 標籤、耐久 > 0
   （原版選單取扳手只收耐久 > 0 的，server/Vehicles/Vehicles.lua:1033）。
3. 引擎車況 > 10。
4. 機械等級 ≥ 車輛腳本的 engineRepairLevel。
5. 角色在引擎附近：到引擎區中心的距離 ≤ 引擎區半對角線 ＋ REACH_MARGIN 格。引擎區大小已含模型倍率
   （VehicleScript.java:483-486），長車的引擎區也一樣算。
讀不到引擎區或檢查本身出錯時印一次（docs/fixes.md 的 Log 節）。
拒絕的 log 以連線計額度（每個連線最多 LOG_LIMIT 行，記住的連線超過 MAX_TRACKED 個就整表重算；同 MDFX_HealthCheatPermission），
一個人洗版蓋不掉別人的拒絕行。

【行為差異】（使用者 2026-12-06 同意）
- 兩人先後拿取同一具引擎的零件時，後完成的那位被拒絕（第一位拿完後引擎車況是 0，不符第 3 項）。
- 動作結束時角色已不在引擎附近（例：車被別人開走）就不給零件。
照原版選單操作的其他情況與原版相同。管理員不豁免：原版選單在機械作弊模式也照查這幾項。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`：`isServer()` 閘門、形狀檢查、marker 冪等、`OnGameBoot` 復查、診斷節流。
在 shared/ 包這個 `complete` 的 MOD（例：Tesla 的驅動單元）先載入，本補丁包到它的版本；開服之後才包上來的 MOD
（例：VehicleManager 的權限檢查）在外層，它拒絕時本補丁不會跑。衍生類別沒覆寫 `complete` 的照樣經過本補丁。

【退場條件】
官方調整拿取引擎零件的規則時重新評估。遊戲更新後跑 `python scripts/check_vanilla_alignment.py`：
它在官方改了 `complete` 的開頭或原版選單的條件時轉紅。
]]

local NAME = "MDFX_TakeEnginePartsGuard"
local LOG_LIMIT = 20   -- 每個連線記幾行拒絕
local MAX_TRACKED = 500 -- 記住幾個連線的額度；超過就整表重來，長時間不重啟也不會一直長
local REACH_MARGIN = 2 -- 引擎區半對角線之外再容許幾格（站位與位置同步的誤差）

local function warnOnce(key, message)
    MDFX_Guard.warnOnce("takeEnginePartsGuard:" .. key, NAME .. " " .. message .. " See docs/fixes.md " .. NAME)
end

-- nil＝沒有拒絕原因，否則回拒絕原因（距離那一道另回距離與門檻）
local function refusal(a)
    local part, item, chr, v = a.part, a.item, a.character, a.vehicle
    if not instanceof(part, "VehiclePart") or part:getId() ~= "Engine" then return "not the engine" end
    local wrench = ItemTag and ItemTag.WRENCH
    if wrench == nil then
        -- 只略過標籤那一項，其餘照查。不用 error()：Kahlua 連 pcall 接住的錯也每次印堆疊（同 MDFX_SledgehammerGuard）
        warnOnce("tag", "could not check taking engine parts: ItemTag.WRENCH is missing.")
    end
    local outer = instanceof(item, "InventoryItem") and item:getOutermostContainer() or nil
    -- 比主背包本身，不比容器的 parent：離身的袋子可能還留著舊的 parent
    if outer ~= chr:getInventory() or (wrench ~= nil and not item:hasTag(wrench)) or item:getCondition() <= 0 then
        return "no usable wrench"
    end
    if part:getCondition() <= 10 then return "engine condition too low" end
    if chr:getPerkLevel(Perks.Mechanics) < v:getScript():getEngineRepairLevel() then return "mechanics skill too low" end
    local area = v:getScript():getAreaById(part:getArea())
    local center = area and v:getAreaCenter(part:getArea())
    if center == nil then
        local name = tostring(v:getScript():getName())
        warnOnce("area:" .. name, "could not find the engine area of a " .. name .. ".")
        return nil
    end
    local w, h = area:getW(), area:getH()
    local reach = math.sqrt(w * w + h * h) / 2 + REACH_MARGIN
    local dx, dy = chr:getX() - center:getX(), chr:getY() - center:getY()
    local dist = math.sqrt(dx * dx + dy * dy)
    -- 附上距離與門檻：正式服的拒絕行才分得出是邊界誤差還是遠處（logRefusal 決定要印才格式化）
    if dist > reach then return "too far from the engine", dist, reach end
    return nil
end

-- SteamID 是 long，轉成 Lua 會捨入（16 的倍數），從 1e14 起 tostring 是科學記號：拆兩半拼出十進位（同 MDFX_HealthCheatPermission）
local function steamText(player)
    local v = player:getSteamID()
    if type(v) ~= "number" or v <= 0 then return "none" end
    local hi = math.floor(v / 1e9)
    local lo = tostring(math.floor(v - hi * 1e9))
    return (hi > 0 and tostring(hi) .. string.rep("0", 9 - #lo) or "") .. lo
end

local function clip(v)
    return (string.sub((string.gsub(tostring(v), "[%c\"]", "?")), 1, 32))
end

local logged, tracked = {}, 0 -- 連線（SteamID|onlineID，非 Steam 伺服器 onlineID|名稱）→ 已記的拒絕行數；tracked＝記了幾個連線
local function logRefusal(a, why, dist, reach)
    local p, v = a.character, a.vehicle
    local sid, id = steamText(p), tostring(p:getOnlineID())
    local key = sid ~= "none" and (sid .. "|" .. id) or (id .. "|" .. tostring(p:getUsername()))
    local n = logged[key]
    if n == nil then
        if tracked >= MAX_TRACKED then logged, tracked = {}, 0 end
        tracked = tracked + 1
        n = 0
    end
    n = n + 1
    if n > LOG_LIMIT + 1 then return end
    logged[key] = n
    local who = "player=\"" .. clip(p:getUsername()) .. "\" onlineID=" .. id .. " steamid~" .. sid
    if n > LOG_LIMIT then
        print("[MinidoracatFixes] " .. NAME .. " reached LOG_LIMIT for " .. who
            .. "; further refused engine part takes from this connection are not logged until the counters reset. See docs/fixes.md " .. NAME)
        return
    end
    local part = instanceof(a.part, "VehiclePart") and a.part:getId() or type(a.part)
    local detail = dist and string.format(": %.2f > %.2f", dist, reach) or ""
    print("[MinidoracatFixes] " .. NAME .. " refused taking engine parts (" .. why .. detail .. ") from " .. clip(part)
        .. " of " .. clip(v:getScript():getName()) .. " id=" .. tostring(v:getId())
        .. " at " .. math.floor(v:getX()) .. "," .. math.floor(v:getY()) .. "," .. math.floor(v:getZ())
        .. " by " .. who .. " (#" .. n .. "). See docs/fixes.md " .. NAME)
end

MDFX_Guard.wrap({
    name = "takeEnginePartsGuard",
    class = "ISTakeEngineParts",
    methods = { "complete" },
    build = function(originals)
        return {
            complete = function(self)
                if self.item == nil or self.part == nil or self.vehicle == nil then return originals.complete(self) end
                local ok, why, dist, reach = pcall(refusal, self)
                if not ok then
                    warnOnce("check", "could not check taking engine parts: " .. tostring(why) .. ".")
                    return originals.complete(self)
                end
                if why == nil then return originals.complete(self) end
                if not pcall(logRefusal, self, why, dist, reach) then warnOnce("log", "could not log a refused engine part take.") end
                return false
            end,
        }
    end,
})
