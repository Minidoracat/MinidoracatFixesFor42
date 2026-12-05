--[[
MDFX_StaleFallGuard — 多人伺服器幾秒收不到玩家的新位置時（遊戲卡住），把等待的時間算成往下掉：翻欄杆站上平台時摔傷、摔死

【缺陷】（行號為 42.22.2 反編譯快照）
多人時摔落傷害只在伺服器算（IsoPlayer.handleLandingImpact，IsoPlayer.java:2767-2773，客戶端不做事）。
伺服器每個 tick 對遠端玩家：
1. updateRemotePlayer 把位置拉回最後收到的那一筆（IsoPlayer.java:6779-6782：setZ(realz)、setLastZ(realz)）。
   realz 是封包的高度：一般封包只取整數層（NetworkPlayerAI.java:569-571），爬繩、爬梯的封包才有小數（:558-559）。
2. 接著 updateFalling（IsoGameCharacter.java:9077-9081、9573-9615）：shouldBeFalling()（:9622-9640）看的是伺服器上
   這個角色的目前狀態，遠端玩家在伺服器上不會進 ClimbOverFenceState、ClimbThroughWindowState（狀態只在用戶端套用，
   IsoPlayer.java:6803-6841；伺服器收到狀態封包只跑 processOnEnter／processOnExit，StatePacket.java:135-175，
   爬繩的 bClimbing 就是這樣來的，ClimbState.java:416-428）。玩家人在沒有地板的格子（翻欄杆時還在繩子那一格）
   就判定在掉，lastFallSpeed 每 tick 加 5.001 × timeDelta × 0.16（實測約 0.078，每秒約 0.78）。
   位置每 tick 都被拉回 realz，等不到落地，速度一直累積。
3. 收到站上平台的位置時，平台有地板，就用累積的速度 DoLand（:9595-9604）。
真的摔下去另有一條路：用戶端落地時把自己算的衝擊放在狀態封包送來，伺服器照它 DoLand（PlayerFallingState.java:74-77）。

【後果】
正常翻欄杆約 0.7 秒收不到新位置，速度 0.55～0.72，不到最輕的落地等級（FallingConstants.isFallingThreshold 1.871）。
用戶端卡住時這段拉長。fixes-e2e 的 rope-railing（原版、不裝 MOD）在翻欄杆第一幀卡 2／4／6／7／8 秒：
2.14／3.68／5.27／6.08／6.91，7 秒以上判定摔死（killedByFall；致命摔落扣 1000，不看血量與負重，IsoGameCharacter.java:2484-2486；
有 1/(80−靈巧) 的機率改成乘 0.05，:2456）。
正式服 2026-12-02 一位玩家爬床單繩上一層、翻欄杆後在平台上摔死，用戶端 log 顯示死前約 15 秒幾乎停住。

【本補丁】
多人伺服器掛 OnTick（所有玩家更新之後：IngameState.java:1535 IsoWorld.update → :1562 onTick）。對每位線上、活著的玩家：
這一 tick 伺服器自己算出了下墜速度（getLastFallSpeed() > 0），而這一 tick 的高度沒有比上一 tick 低超過半層，就把
lastFallSpeed 與 fallTime 歸零。高度用 getLlz()：這一 tick 下墜後的高度（setZ 同時 setLastZ，IsoMovingObject.java:529-535，
所以 :9613 llz = getLastZ() 記到的是下墜後的值），只在判定在掉的 tick 更新。每 tick 都歸零時，llz 固定比 realz 低
2.5 × dt²（約 0.0006），前後 tick 可比；跨過整數層時差一整層。沒歸零的那一 tick 讓下一 tick 多低 5 × dt²，
伺服器很慢（約 2 tps）也只有 0.03，遠小於半層。
下一 tick 原版只會再累積一格（約 0.08）就落地，落地速度到不了 1.871。

【零行為差異】
- 真的摔落：扣血照用戶端送來的衝擊（PlayerFallingState），不經過這段。伺服器自己累積的那一份（落地速度 ≈ 0.78 × 摔落秒數），
  原版要摔約 14 層才到 1.871、不扣血；跨過整數層的那一 tick 本補丁不歸零。
- 單人與多人客戶端不安裝。
- 和原版不同：伺服器上遠端玩家的 lastFallSpeed、fallTime 在高度沒往下時不再累積（任何懸空都算，例如管理員穿牆
  水平飛行），isbFalling() 也就不會因此變成 true（原版卡 2.4 秒以上才會）。

【已知限制】
- 第一次看到某位玩家的那一 tick 沒有上一 tick 可比，不歸零（最多多一格）。
- 連摔好幾層時，只有跨過整數層的 tick 保留那一格：伺服器自己算的落地速度比原版小（原版約 14 層才到 1.871），扣血看用戶端。

【診斷】
第一次「原版可能落地受傷」（同一位玩家連續歸零的速度加總 ≥ 1.871；原版至多累積到這麼多，中途落地或開始爬繩就更少）
記一行：帳號、加總、加總對應的落地等級，每次開機一行。出錯停用時記一行。

【退場條件】
官方讓伺服器不再用舊位置自己累積遠端玩家的下墜速度（例如 shouldBeFalling 對遠端玩家看用戶端的狀態）。
判定：fixes-e2e 的 rope-railing 不裝本補丁、`--define stall=8000` 時 `RR SUMMARY` 的 worst 不到 Light。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`（本修復登記的是 Java 指紋）。
]]

if MDFX_StaleFallGuard then return end
if type(isServer) ~= "function" or not isServer() then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_StaleFallGuard " .. message .. " See docs/fixes.md MDFX_StaleFallGuard")
end

local event = Events and Events.OnTick
if not (event and event.Add and getOnlinePlayers) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local DROP = 0.5 -- 這一 tick 的高度比上一 tick 低超過半層才算真的在往下掉（一般封包跨層差一整層）

-- 原版的落地等級門檻：FallingConstants.getIsoImpactSpeedFromHeight(h) = 5.0010414 × sqrt(2h ÷ 5.0010414)
local function speedFromHeight(h)
    return 5.0010414 * math.sqrt(h * 2 / 5.0010414)
end
local SEVERITY = { { speedFromHeight(3.5), "Lethal" }, { speedFromHeight(2.5), "Severe" },
    { speedFromHeight(1.5), "Hard" }, { speedFromHeight(0.35), "Light" } }
local LIGHT = SEVERITY[#SEVERITY][1]

local G = { cleared = 0 } -- cleared＝歸零過幾次
MDFX_StaleFallGuard = G

local lastZ = {} -- [帳號] = 上一 tick 的 getLlz()
local held = {}  -- [帳號] = 這一段連續歸零的速度加總（原版至多累積到的落地速度）
local disabled, logged = false, false

local function severity(v)
    for i = 1, #SEVERITY do
        if v >= SEVERITY[i][1] then return SEVERITY[i][2] end
    end
    return "None"
end

local function tick()
    local players = getOnlinePlayers()
    for i = 0, players:size() - 1 do
        local p = players:get(i)
        if p and not p:isDead() then
            local k = p:getUsername()
            local z, prev = p:getLlz(), lastZ[k]
            lastZ[k] = z
            local v = p:getLastFallSpeed()
            if v > 0 and prev and z > prev - DROP then
                p:setLastFallSpeed(0)
                p:setFallTime(0)
                G.cleared = G.cleared + 1
                held[k] = (held[k] or 0) + v
            elseif held[k] then
                if not logged and held[k] >= LIGHT then
                    logged = true
                    say(string.format("kept the server from building up fall speed from a stale position: %s, %.2f held back (vanilla could have landed at up to %s); logged once per session.",
                        tostring(k), held[k], severity(held[k])))
                end
                held[k] = nil
            end
        end
    end
end

local function onTick()
    if disabled then return end
    local ok, err = pcall(tick)
    if not ok then
        disabled = true
        say("disabled after an internal error (vanilla behaviour from here on): " .. tostring(err) .. ".")
    end
end

event.Add(onTick)
