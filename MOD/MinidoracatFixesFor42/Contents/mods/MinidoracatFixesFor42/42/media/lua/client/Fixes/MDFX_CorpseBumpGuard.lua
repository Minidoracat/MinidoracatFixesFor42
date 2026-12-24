--[[
MDFX_CorpseBumpGuard — 輾過地上的屍體時車子大幅側傾甚至翻覆，FPS 越高越嚴重

【缺陷】（行號為 42.23.0 反編譯快照）
輪子壓到屍體時，原版給那個輪子一個往上的推力。BaseVehicle.update() 每一幀清掉再重算
一次（BaseVehicle.java:3502-3511 → breakingObjects，:2966-3065 → testCollisionWithCorpse，
:5318-5418），下一幀的物理步套用一次（applyAllImpulsesFromProneCharacters，:3683-3712）。
推力大小寫死給 30 FPS（:3701 的 fpsScale = 30），套用次數卻跟著 FPS 走：60 FPS 每秒推
兩倍，100 FPS 以上推 3.3 倍（物理步是 0.01 秒，每步最多套一次，所以到 100 封頂；
WorldSimulation.java:75-110）。推力上限只夾往上的力，沒有夾翻滾的力矩。

【後果】
60 FPS 以上輾過成排屍體，車子大幅側傾；高 FPS 時連原版車都會翻。

【本補丁】
正在開車的玩家那一端，每一幀在所有車的 update 之後（OnTick）把附近屍體的推力重算一次：
modData.corpseSize（推力的乘數，沒有這個欄位當 1）暫時乘上「30 ÷ FPS」，呼叫原版的
testCollisionWithCorpse 覆寫這一幀的推力，馬上還原欄位。倍率用這一幀的物理時間算
（30 × 秒數，介於 MIN_SCALE 和 1），所以每秒的總量等於 30 FPS；30 FPS 以下不做事。
掃的格子和順序照 breakingObjects：同一個輪子壓到好幾具時，原版以最後一具為準。
不分車款；掛在後面的車一起處理。沒有人開的車、車速不到 3 km/h 的車原版不推，也不處理。

【和別的 MOD】
Mass Matters: Roadkill Physics（Workshop 3776615501）和 Stable Corpse Driving（3778421142）
也調這個推力：裝了任何一個，本補丁就不啟用，照它們的設定。

【已知限制】
- 趴在地上的活殭屍走同一條推力，但沒有可以調的欄位，照原版。它和屍體同時壓在同一個
  輪子下時，那個輪子以屍體的推力為準。
- 推力上限（每次車重 × 0.15）是每次套用各夾一次：推力變小後比較少被夾到，所以高 FPS
  時往上抬的總量仍比 30 FPS 多一點；翻滾的力矩沒有上限，每秒總量和 30 FPS 相同。

【退場條件】
官方讓這個推力不再隨 FPS 變大。Lua 看不到推力公式，遊戲更新後跑
`python scripts/check_vanilla_alignment.py`（本修復登記的是 Java 指紋）。
]]

if MDFX_CorpseBumpGuard then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_CorpseBumpGuard " .. message .. " See docs/fixes.md MDFX_CorpseBumpGuard")
end

if not (Events and Events.OnTick and Events.OnTick.Add and getActivatedMods and getGameTime and getCell
        and getNumActivePlayers and getSpecificPlayer and instanceof) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

for _, id in ipairs({ "DoomedRoadkillPhysics", "StableCorpseDriving" }) do
    if getActivatedMods():contains(id) then
        say("stands aside: mod " .. id .. " already tunes corpse bumps.")
        return
    end
end

local MIN_SCALE = 0.3   -- 30 ÷ 100：物理每秒最多套用 100 次
local MIN_SPEED = 3     -- km/h，testCollisionWithProneCharacter 的門檻
local RESCAN_TICKS = 10 -- 車沒換格時，隔幾幀重找一次有屍體的格子

local floor, ceil, max = math.floor, math.ceil, math.max

local G = { hits = 0 }
MDFX_CorpseBumpGuard = G

local near = {}        -- 每台車一份：上次找到、有東西躺著的格子
local held, heldSize   -- 暫改中的 modData 與原值；中途出錯時由 onTick 還原
local disabled = false

-- 掃描範圍照 breakingObjects：車長或車寬的一半加 1.3，無條件進位
local function scan(c, v, x, y, z)
    local ext = v:getScript():getExtents()
    local r = ceil(max(ext:x(), ext:z()) / 2 + 1.3)
    local cell, n = getCell(), 0
    for yy = y - r, y + r - 1 do
        for xx = x - r, x + r - 1 do
            local sq = cell:getGridSquare(xx, yy, z)
            if sq and sq:getStaticMovingObjects():size() > 0 then
                n = n + 1
                c[n] = sq
            end
        end
    end
    c.v, c.x, c.y, c.z, c.n, c.age = v, x, y, z, n, 0
end

local function soften(slot, v, scale)
    if not v:shouldCollideWithObjects() then return end -- 引擎沒開的車原版不推
    local c = near[slot]
    if not c then
        c = { age = 0 }
        near[slot] = c
    end
    local x, y, z = floor(v:getX()), floor(v:getY()), floor(v:getZ())
    c.age = c.age + 1
    if c.v ~= v or c.x ~= x or c.y ~= y or c.z ~= z or c.age >= RESCAN_TICKS then
        scan(c, v, x, y, z)
    end
    for i = 1, c.n do
        local list = c[i]:getStaticMovingObjects()
        for j = 0, list:size() - 1 do
            local body = list:get(j)
            if instanceof(body, "IsoDeadBody") then
                local data = body:getModData()
                local size = data.corpseSize
                if size == nil or type(size) == "number" then
                    held, heldSize = data, size
                    data.corpseSize = (size or 1) * scale
                    local wheels = v:testCollisionWithCorpse(body, false) -- false：輾過的聲音原版已經放過
                    data.corpseSize = size
                    held = nil
                    if wheels > 0 then
                        G.hits = G.hits + 1
                        if G.hits == 1 then
                            say(string.format("scaled a corpse bump under %s to %d%% (30 FPS strength); logged once per session.",
                                tostring(v:getScriptName()), floor(scale * 100 + 0.5)))
                        end
                    end
                end
            end
        end
    end
end

local function tick()
    local scale = 30 * getGameTime():getPhysicsSecondsSinceLastUpdate()
    if scale >= 1 then return end
    scale = max(scale, MIN_SCALE)
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        local v = p and p:getVehicle()
        local towed
        if v and v:isDriver(p) and v:getCurrentAbsoluteSpeedKmHour() >= MIN_SPEED then
            soften(i * 2, v, scale)
            towed = v:getVehicleTowing()
        else
            near[i * 2] = nil
        end
        if towed then soften(i * 2 + 1, towed, scale) else near[i * 2 + 1] = nil end
    end
end
G.tick = tick

local function onTick()
    if disabled then return end
    local ok, err = pcall(tick)
    if not ok then
        disabled = true
        near = nil
        if held then held.corpseSize = heldSize end
        say("disabled after an internal error (vanilla behaviour from here on): " .. tostring(err) .. ".")
    end
end

Events.OnTick.Add(onTick)
