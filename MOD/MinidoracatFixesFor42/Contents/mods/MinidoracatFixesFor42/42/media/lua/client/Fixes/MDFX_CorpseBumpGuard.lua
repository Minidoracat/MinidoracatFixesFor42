--[[
MDFX_CorpseBumpGuard — 輾過地上的屍體時車子大幅側傾甚至翻覆，FPS 越高越嚴重

【缺陷】（行號為 42.23.0 反編譯快照）
輪子壓到屍體時，原版給那個輪子一個往上的推力。BaseVehicle.update() 每一幀清掉再重算
一次（BaseVehicle.java:3502-3511 → breakingObjects，:2966-3065 → testCollisionWithCorpse，
:5318-5418），之後的物理步套用一次（applyAllImpulsesFromProneCharacters，:3683-3712）。
推力大小寫死給 30 FPS（:3706 的 fpsScale = 30），套用次數卻跟著 FPS 走：60 FPS 每秒推
兩倍，100 FPS 以上推 3.3 倍（物理步是 0.01 秒，每次重算最多套一次，所以到 100 封頂；
WorldSimulation.java:80-110）。推力上限只夾往上的合力，沒有夾翻滾的力矩。

【後果】
60 FPS 以上輾過成排屍體，車子大幅側傾；高 FPS 時連原版車都會翻。

【本補丁】
正在開車的玩家那一端，讓推力大約每 1/30 秒套用一次，每次照原版力道，其餘的幀不推。
每一幀在所有車的 update 之後（OnTick）：累計這一幀的物理秒數，滿 1/30 秒就放行一次——什麼都
不做，原版算好的推力留給下一個物理步；還沒滿就把附近屍體的 modData.corpseSize（推力的乘數，
沒有這個欄位當 1）暫時設成 0，呼叫原版的 testCollisionWithCorpse 把這一幀的推力覆寫成 0，
馬上還原欄位。30 FPS 以下每一幀都放行，等於照原版。
超過 100 FPS 時有些幀沒有物理步，放行的推力還沒用到就會被下一幀清掉，所以放行之後要等到物理步。
Lua 看不到物理步，用兩件事判斷：前車或拖著的車座標變了（自己模擬的車跑過物理步才寫回座標，
BaseVehicle.java:3419-3420），或放行之後已經過了 0.01 秒（一定有一步）。
不用「每幀推小一點」：往上的合力每次套用各夾一次，縮小後還是夾到同一個上限，次數卻多三倍，車被
抬鬆就歪得更多（2026-12-25 實測 144 FPS 的 PickUpVan 歪 24.1 度，30 FPS 是 9.2 度）。
掃的範圍照 breakingObjects，每一具都要處理：漏一具，它的推力就留著。所以不放行的每一幀整片重掃，
不記住上次哪些格子是空的（會漏掉剛倒下的屍體）。
不分車款；掛在後面的車一起處理。沒有人開的車照原版。

【和別的 MOD】
Mass Matters: Roadkill Physics（Workshop 3776615501）和 Stable Corpse Driving（3778421142）
也調這個推力：裝了就讓開，本補丁不啟用，照它們的設定。Mass Matters 1.3.0 只調
isLocalPhysicSim() 的車，單人的車都不是（BaseVehicle.java:682-686、:294），它在單人沒有作用，
所以單人不讓給它（2026-12-24 實測單人讓開時 M923 照樣側傾 70 度）。

【已知限制】
- 趴在地上的活殭屍走同一條推力，但沒有可以調的欄位，照原版。它和屍體同時壓在同一個
  輪子下時，不放行的幀那個輪子不推。
- 卡頓的那一幀照原版只推一次，不補；之後恢復高 FPS 時可能連著放行兩三次。
- 沒有人開、被撞動的車照原版。

【退場條件】
官方讓這個推力不再隨 FPS 變大。Lua 看不到推力公式，遊戲更新後跑
`python scripts/check_vanilla_alignment.py`（本修復登記的是 Java 指紋）。
]]

if MDFX_CorpseBumpGuard then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_CorpseBumpGuard " .. message .. " See docs/fixes.md MDFX_CorpseBumpGuard")
end

if not (Events and Events.OnTick and Events.OnTick.Add and getActivatedMods and isClient and getGameTime and getCell
        and getNumActivePlayers and getSpecificPlayer and instanceof) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

for _, id in ipairs({ "DoomedRoadkillPhysics", "StableCorpseDriving" }) do
    if getActivatedMods():contains(id) and (isClient() or id ~= "DoomedRoadkillPhysics") then
        say("stands aside: mod " .. id .. " already tunes corpse bumps.")
        return
    end
end

local PERIOD = 1 / 30 -- 秒：原版的推力大小寫死給 30 FPS
local STEP = 0.01     -- 秒：物理步的長度，過了這麼久一定有一步
local MIN_SPEED = 3   -- km/h，testCollisionWithProneCharacter 的門檻（每台車看自己的車速）

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local G = { hits = 0 }
MDFX_CorpseBumpGuard = G

local held, heldSize -- 暫改中的 modData 與原值；中途出錯時由 onTick 還原
local disabled = false
local credit = 0       -- 累計的物理秒數，滿 PERIOD 換一次放行
local due = false      -- 放行中：原版的推力還沒套用到物理步
local waited = 0       -- 放行之後過了幾秒
local lastX, lastY = {}, {} -- 上一幀的座標：本機玩家 i 的車在 [i]，它拖的車在 [-1 - i]

-- 把這一幀的屍體推力覆寫成 0
local function mute(v)
    -- 引擎沒開的車原版不推
    if v:getCurrentAbsoluteSpeedKmHour() < MIN_SPEED or not v:shouldCollideWithObjects() then return end
    local x, y, z = floor(v:getX()), floor(v:getY()), floor(v:getZ())
    -- 範圍照 breakingObjects：車長或車寬的一半加 1.3，無條件進位
    local ext = v:getScript():getExtents()
    local r = ceil(max(ext:x(), ext:z()) / 2 + 1.3)
    local cell = getCell()
    for yy = y - r, y + r - 1 do
        for xx = x - r, x + r - 1 do
            local sq = cell:getGridSquare(xx, yy, z)
            if sq and sq:getDeadBody() then
                local list = sq:getStaticMovingObjects()
                for j = 0, list:size() - 1 do
                    local body = list:get(j)
                    if instanceof(body, "IsoDeadBody") then
                        local data = body:getModData()
                        held, heldSize = data, data.corpseSize
                        data.corpseSize = 0
                        local wheels = v:testCollisionWithCorpse(body, false) -- false：輾過的聲音原版已經放過
                        data.corpseSize = heldSize
                        held = nil
                        if wheels > 0 then
                            G.hits = G.hits + 1
                            if G.hits == 1 then
                                say(string.format("limits corpse bumps under %s to 30 per second (30 FPS strength); logged once per session.",
                                    tostring(v:getScriptName())))
                            end
                        end
                    end
                end
            end
        end
    end
end

local function drivenBy(i)
    local p = getSpecificPlayer(i)
    local v = p and p:getVehicle()
    return v and v:isDriver(p) and v or nil
end

local function moved(v, key)
    local x, y = v:getX(), v:getY()
    local changed = x ~= lastX[key] or y ~= lastY[key]
    lastX[key], lastY[key] = x, y
    return changed
end

local function tick()
    local dt = getGameTime():getPhysicsSecondsSinceLastUpdate()
    local last = getNumActivePlayers() - 1
    waited = waited + dt
    if waited >= STEP then due = false end
    for i = 0, last do
        local v = drivenBy(i)
        if v then
            if moved(v, i) then due = false end
            local towed = v:getVehicleTowing()
            if towed and moved(towed, -1 - i) then due = false end
        end
    end
    credit = min(credit + dt, 2 * PERIOD)
    if not due and credit >= PERIOD then
        due = true
        credit = credit - PERIOD
        waited = 0
    end
    if due then return end
    for i = 0, last do
        local v = drivenBy(i)
        if v then
            mute(v)
            local towed = v:getVehicleTowing()
            if towed then mute(towed) end
        end
    end
end

local function onTick()
    if disabled then return end
    local ok, err = pcall(tick)
    if not ok then
        disabled = true
        if held then held.corpseSize = heldSize end
        say("disabled after an internal error (vanilla behaviour from here on): " .. tostring(err) .. ".")
    end
end

G.tick = onTick
Events.OnTick.Add(onTick)
