--[[
MDFX_SprintDeathGuard — 多人遊戲衝刺中死亡：伺服器上的角色一直停在衝刺動作，不倒地、沒有屍體，身上的東西全部不見

【缺陷】（行號為 42.23.0 反編譯快照；動作檔在 media/actiongroups/player/）
伺服器要等死掉的遠端玩家進到倒地狀態才建屍體（PlayerOnGroundState.java:29-31 呼叫 die()）。進倒地靠動作檔的轉換：
站、走、跑都有 to_falldown.xml、to_onground.xml（bDead 就倒下），衝刺（sprint/）兩個都沒有。
要先離開衝刺才倒得下去，但離不開：
- 死掉的客戶端不清衝刺旗標，死後還會再送 isSprinting=true（NetworkPlayerAI.java:44,303、
  NetworkPlayerVariables.java:23,52）。
- 伺服器對死者提早返回、不再更新移動（IsoPlayer.java:6721-6723），isMoving 停在 true，sprint/to_idle.xml 也不成立；
  sprint/to_movement.xml、to_run.xml 都要 isSprinting 為 false。

【後果】
伺服器判定他死了（isDead() 為真），重生也正常，但從頭到尾沒有 die()：沒有屍體、沒有 `user … died`，背包和衣服全沒。
死者自己的畫面看起來正常倒地。42.23.0 實機：衝刺中死亡 7 次，7 次都沒有屍體，每次不見 10～12 件。

【本補丁】
多人伺服器掛 OnTick，看線上玩家：已經死了、還沒建屍體、isSprinting() 還是真、也還沒倒下的，就 setAllowSprint(false)。
之後 isSprinting() 一律回 false（IsoGameCharacter.java:13436-13447），客戶端再送 true 也沒用；下一次更新原版自己走
sprint → movement（或 run）→ falldown → onground → die()，屍體、記錄、同步都是原版那一套。
- 不改成清旗標：伺服器變慢時，清掉後又會先收到 true（實測會衝回去）。
- 不只看「目前動作是 sprint」：旗標還是真的話，從別的動作也會再進衝刺。
- 還沒倒完就恢復存活（例如管理員替他開無敵）的，把許可還給他。isSprinting() 為真代表許可原本是開的，所以原本就被
  別的 MOD 關掉的人不會進到名單，也不會因此多拿到。
- 重生是新的角色物件，許可是預設的 true，不受影響。

【零行為差異】
活著的玩家只多一次 isDead()；站、走、跑、開車死亡時 isSprinting() 是 false 或已經倒下，不介入。單人與多人客戶端不安裝。
官方修好（衝刺中死亡會直接倒下）之後，這裡看到死者時已經在 falldown／onground，自然不再介入、也不印。

【診斷】
每次介入、每次歸還各記一行，各自每次開機最多 LOG_LIMIT 行；出錯停用時記一行，並把還沒歸還的許可還回去。

【退場條件】
官方替衝刺動作補上死亡的轉換，或死掉後不再送衝刺旗標。遊戲更新後跑 `python scripts/check_vanilla_alignment.py`：
「sprint 動作沒有死亡轉換」轉 CHANGED 就用沒有本檔的 MOD 樹實測衝刺中死亡，有屍體就移出本檔。
]]

if MDFX_SprintDeathGuard then return end
if type(isServer) ~= "function" or not isServer() then return end

local LOG_LIMIT = 20
local DOWN = { falldown = true, onground = true } -- 這兩個動作不會再回到衝刺，最後都會走到 die()

local function say(message)
    print("[MinidoracatFixes] MDFX_SprintDeathGuard " .. message .. " See docs/fixes.md MDFX_SprintDeathGuard")
end

local event = Events and Events.OnTick
if not (event and event.Add and getOnlinePlayers) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local G = { stopped = 0, restored = 0 }
MDFX_SprintDeathGuard = G

local revoked = {} -- 被本補丁關掉衝刺許可、還沒建屍體的死者
local disabled = false

local function note(n, what, player)
    if n <= LOG_LIMIT then
        say(string.format('%s: player="%s" x=%d y=%d z=%d n=%d.', what, tostring(player:getUsername()),
            math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()), n))
    elseif n == LOG_LIMIT + 1 then
        say("reached LOG_LIMIT for \"" .. what .. "\"; still handled, not logged this session.")
    end
end

local function held(player)
    for _, p in ipairs(revoked) do
        if p == player then return true end
    end
end

local function tick()
    local players = getOnlinePlayers()
    for i = 0, players:size() - 1 do
        local p = players:get(i)
        if p:isDead() and p:isSprinting() and not p:isOnDeathDone()
            and not DOWN[p:getCurrentActionContextStateName()] then
            p:setAllowSprint(false)
            if not held(p) then -- 別的 MOD 又打開許可時會再關一次，但只算一次死亡
                revoked[#revoked + 1] = p
                G.stopped = G.stopped + 1
                note(G.stopped, "let a character who died while sprinting fall down", p)
            end
        end
    end
    for i = #revoked, 1, -1 do
        local p = revoked[i]
        if not p:isDead() then
            p:setAllowSprint(true)
            table.remove(revoked, i)
            G.restored = G.restored + 1
            note(G.restored, "gave sprinting back to a revived character", p)
        elseif p:isOnDeathDone() or not players:contains(p) then
            table.remove(revoked, i) -- 屍體建好了，或已經離線
        end
    end
end

local function onTick()
    if disabled then return end
    local ok, err = pcall(tick)
    if not ok then
        disabled = true
        for _, p in ipairs(revoked) do pcall(p.setAllowSprint, p, true) end
        revoked = {} -- 不留著舊角色
        say("disabled after an internal error (vanilla behaviour from here on): " .. tostring(err) .. ".")
    end
end

event.Add(onTick)
