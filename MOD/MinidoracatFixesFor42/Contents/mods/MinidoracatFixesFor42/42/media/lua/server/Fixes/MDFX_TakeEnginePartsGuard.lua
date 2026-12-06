--[[
MDFX_TakeEnginePartsGuard — 強化伺服器端驗證：拿取引擎零件、修理引擎照原版機械選單的條件檢查

【缺陷】（行號為 42.22.2 原版 Lua 與反編譯快照）
多人遊戲的「拿取引擎零件」與「修理引擎」由伺服器執行 `complete`（shared/Vehicles/TimedActions/ISTakeEngineParts.lua:31-71、
ISRepairEngine.lua:37-89）。本補丁讓伺服器完成這兩個動作時，照原版機械選單給這兩個選項的條件
（client/Vehicles/ISUI/ISVehicleMechanics.lua:324-336、:418-449、:463-493）再檢查一次。
細節屬攻擊面分析，依家族保密規則只寫在本機知識庫（fixes-dev 的 references/timed-actions.md）。

【本補丁】
包裝 `ISTakeEngineParts.complete` 與 `ISRepairEngine.complete`（只在 `isServer()`）。拿零件時物品、零件或車是 nil，
修引擎時零件或車是 nil，交給原函式（原版自己回 false）。修引擎帶著 AnyCar 的工作（`self.anycar`）時整支交給原函式：
那是 AnyCar 借這個動作做的別的工作，條件由它自己查。
其餘依序檢查，任一不符就回 false、不呼叫原函式（原版 `complete` 在這之前沒有任何作用），記一行拒絕：
1. 角色沒坐在車上：原版選單先下車再走到引擎區（ISVehicleMechanics.lua:419、:464）。坐在駕駛座時到引擎區的距離可能在
   第 6 項的門檻內，所以另查。
2. 零件是引擎：`getId() == "Engine"`（原版修引擎同一條，ISRepairEngine.lua:39）。
3. 物品是這個角色身上的扳手：最外層容器是這個角色的主背包（`getInventory()`）、有 Wrench 標籤、耐久 > 0
   （原版選單取扳手只收耐久 > 0 的，server/Vehicles/Vehicles.lua:1033）。
4. 拿零件：引擎車況 > 10。修引擎：引擎車況 < 100，而且身上（含袋子）有引擎零件。
5. 機械等級 ≥ 車輛腳本的 engineRepairLevel。
6. 角色在引擎附近：到引擎區中心的距離 ≤ 引擎區半對角線 ＋ 2 格（`MDFX_Guard.areaReach`）。引擎區大小已含模型倍率
   （VehicleScript.java:483-486），長車的引擎區也一樣算。
讀不到引擎區或檢查本身出錯時印一次（docs/fixes.md 的 Log 節）。
拒絕的 log 以連線計額度（每個連線最多 LOG_LIMIT 行，記住的連線超過 MAX_TRACKED 個就整表重算；`MDFX_Guard.refusalLog`），
拿零件與修引擎各算各的，一個人洗版蓋不掉別人的拒絕行。

【行為差異】（使用者 2026-12-06 同意）
- 兩人先後拿取同一具引擎的零件時，後完成的那位被拒絕（第一位拿完後引擎車況是 0，不符第 4 項）。
- 兩人先後修同一具引擎時，引擎已修到 100 之後才完成的那位被拒絕，不消耗引擎零件。
- 動作結束時角色已不在引擎附近（例：車被別人開走）、或坐在車上，就不給零件、不修。
照原版選單操作的其他情況與原版相同。管理員不豁免：原版選單在機械作弊模式也照查這幾項。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`：`isServer()` 閘門、形狀檢查、marker 冪等、`OnGameBoot` 復查、診斷節流、log 額度與距離。
在 shared/ 包這兩個 `complete` 的 MOD（例：Tesla 的驅動單元、AnyCar 的修引擎）先載入，本補丁包到它的版本；開服之後才包上來的 MOD
（例：VehicleManager 的權限檢查）在外層，它拒絕時本補丁不會跑。衍生類別沒覆寫 `complete` 的照樣經過本補丁。

【退場條件】
官方調整拿取引擎零件、修理引擎的規則時重新評估。遊戲更新後跑 `python scripts/check_vanilla_alignment.py`：
它在官方改了這兩個 `complete` 的開頭或原版選單的條件時轉紅。
]]

local NAME = "MDFX_TakeEnginePartsGuard"
local LOG_LIMIT = 20   -- 每個連線記幾行拒絕
local MAX_TRACKED = 500 -- 記住幾個連線的額度；超過就整表重來，長時間不重啟也不會一直長

local function warnOnce(key, message)
    MDFX_Guard.warnOnce("takeEnginePartsGuard:" .. key, NAME .. " " .. message .. " See docs/fixes.md " .. NAME)
end

-- 兩個動作各自的 log 文字與額度。take 的字串已隨 0.27.0 發布，不能改
local KINDS = {
    take = { what = "taking engine parts", prep = "from", one = "engine part take", key = "",
        count = MDFX_Guard.refusalLog(LOG_LIMIT, MAX_TRACKED) },
    repair = { what = "repairing the engine", prep = "on", one = "engine repair", key = ":repair",
        count = MDFX_Guard.refusalLog(LOG_LIMIT, MAX_TRACKED) },
}

-- nil＝沒有拒絕原因，否則回拒絕原因（距離那一道另回距離與門檻）
local function refusal(a, repair)
    local part, item, chr, v = a.part, a.item, a.character, a.vehicle
    if chr:getVehicle() ~= nil then return "seated in a vehicle" end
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
    if repair then
        if part:getCondition() >= 100 then return "engine already at full condition" end
        if chr:getInventory():getNumberOfItem("EngineParts", false, true) <= 0 then return "no engine parts" end
    elseif part:getCondition() <= 10 then
        return "engine condition too low"
    end
    if chr:getPerkLevel(Perks.Mechanics) < v:getScript():getEngineRepairLevel() then return "mechanics skill too low" end
    local dist, reach = MDFX_Guard.areaReach(v, part:getArea(), chr)
    if dist == nil then
        local name = tostring(v:getScript():getName())
        warnOnce("area:" .. name, "could not find the engine area of a " .. name .. ".")
        return nil
    end
    -- 附上距離與門檻：正式服的拒絕行才分得出是邊界誤差還是遠處（logRefusal 決定要印才格式化）
    if dist > reach then return "too far from the engine", dist, reach end
    return nil
end

local function logRefusal(a, k, why, dist, reach)
    local n, who = k.count(a.character)
    if n == nil then return end
    if n > LOG_LIMIT then
        print("[MinidoracatFixes] " .. NAME .. " reached LOG_LIMIT for " .. who .. "; further refused " .. k.one
            .. "s from this connection are not logged until the counters reset. See docs/fixes.md " .. NAME)
        return
    end
    local v, clip = a.vehicle, MDFX_Guard.clip
    local part = instanceof(a.part, "VehiclePart") and a.part:getId() or type(a.part)
    local detail = dist and string.format(": %.2f > %.2f", dist, reach) or ""
    print("[MinidoracatFixes] " .. NAME .. " refused " .. k.what .. " (" .. why .. detail .. ") " .. k.prep .. " " .. clip(part)
        .. " of " .. clip(v:getScript():getName()) .. " id=" .. tostring(v:getId())
        .. " at " .. math.floor(v:getX()) .. "," .. math.floor(v:getY()) .. "," .. math.floor(v:getZ())
        .. " by " .. who .. " (#" .. n .. "). See docs/fixes.md " .. NAME)
end

local function guarded(kind, original)
    local k, repair = KINDS[kind], kind == "repair"
    return function(self)
        if repair then
            -- 修引擎的物品是 nil 時照樣檢查（扳手那一項拒絕）
            if self.part == nil or self.vehicle == nil or self.anycar ~= nil then return original(self) end
        elseif self.item == nil or self.part == nil or self.vehicle == nil then
            return original(self)
        end
        local ok, why, dist, reach = pcall(refusal, self, repair)
        if not ok then
            warnOnce("check" .. k.key, "could not check " .. k.what .. ": " .. tostring(why) .. ".")
            return original(self)
        end
        if why == nil then return original(self) end
        if not pcall(logRefusal, self, k, why, dist, reach) then warnOnce("log" .. k.key, "could not log a refused " .. k.one .. ".") end
        return false
    end
end

MDFX_Guard.wrap({
    name = "takeEnginePartsGuard",
    class = "ISTakeEngineParts",
    methods = { "complete" },
    build = function(originals)
        return { complete = guarded("take", originals.complete) }
    end,
})

MDFX_Guard.wrap({
    name = "repairEngineGuard",
    class = "ISRepairEngine",
    methods = { "complete" },
    build = function(originals)
        return { complete = guarded("repair", originals.complete) }
    end,
})
