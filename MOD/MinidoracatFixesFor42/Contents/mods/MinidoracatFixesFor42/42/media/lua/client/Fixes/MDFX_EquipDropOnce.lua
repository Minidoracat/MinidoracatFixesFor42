--[[
MDFX_EquipDropOnce — 雙手抱著發電機這類重物，點一次清血跡、上魚餌、改裝武器等，只放下重物、事情沒做（玩家端，單人與多人）

【缺陷】（行號為 42.23.0 原版 Lua）
裝備一件東西時，手上若是重物（發電機、屍體、動物），原版會先排一次放下（ISInventoryPaneContextMenu.lua:3723-3728）。它只看手上現在是什麼，
沒看前面是不是已經排了。要用兩樣東西的選單連叫兩次，同一件重物就被排了兩次放下：清血跡、清塗鴉（ISWorldObjectContextMenu.lua:2338-2339、
2386-2387）、上魚餌、換魚鉤、換釣線、改裝武器（ISInventoryPaneContextMenu.lua:1437-1452、3793-3796）、從車抽油（ISVehiclePartMenu.lua:286-287）；
拆魚餌是自己先排了一次（:1427-1430）。

【後果】
第一次放下之後東西已經不在手上，第二次做不成，把後面排著的動作全部清掉（ISTimedActionQueue.lua:115-125）。事情沒做，要再點一次。
多人的伺服器另外記一段錯誤（ISUnequipAction.lua:118）。

【本補丁】
照樣讓原版排完。這次排的是「放下手上那件重物、（從背包拿出來、）裝備」，而且前面已經排了放下同一件、之後沒有再拿起它，才拿掉這次的放下。
它還沒開始，也還沒送給伺服器。
- 往前找的時候只跨過 HARMLESS 那幾種動作：它們確定不會把那件重物拿回手上。碰到別的動作，照原版。
- 看起來不是這個樣子（佇列被清過或插了隊、別的 MOD 多排了動作、裝備的就是手上那件）：不動。
- 手上不是重物：完全不介入。
- 自己的判斷出錯：停用到重開遊戲，記一行，照原版。
- 停用：玩家在自己電腦放一個空檔 OFF_FILE（位置見 docs/fixes.md），重開遊戲。

【退場條件】
docs/fixes.md MDFX_EquipDropOnce：官方讓 equipWeapon 在同一件重物已經排了放下時不再排。
]]

if MDFX_EquipDropOnce then return end
MDFX_EquipDropOnce = true

local OFF_FILE = "MDFX_EquipDropOnce_off.txt"
-- 動作 → 它拿的東西放在哪個欄位
local HARMLESS = { ISEquipWeaponAction = "item", ISInventoryTransferAction = "item", ISTakeFuel = "petrolCan" }

local told = {}
local function say(key, message)
    if told[key] then return end
    told[key] = true
    print("[MinidoracatFixes] MDFX_EquipDropOnce" .. message .. " See docs/fixes.md MDFX_EquipDropOnce")
end

-- 排之前：手上是不是重物、佇列排到哪裡
local function look(weapon, playerNum)
    local player = getSpecificPlayer(playerNum)
    local held = player and player:getPrimaryHandItem()
    if held == nil or held == weapon or not isForceDropHeavyItem(held) then return nil end
    local queue = ISTimedActionQueue.queues[player]
    local n = queue and #queue.queue or 0
    if n == 0 then return nil end
    return { queue = queue, held = held, weapon = weapon, n = n, last = queue.queue[n] }
end

-- 帶 reason 的（丟在地上、擺放）由後面的動作落地，不算
local function isDrop(action, held)
    return action ~= nil and action.Type == "ISUnequipAction" and action.item == held and action.reason == nil
end

local function dropOnce(seen)
    if seen.queue:isCurrentActionAddingOtherActions() then return end -- 插隊中的動作有計數，少一個會對不上
    local list, n, held = seen.queue.queue, seen.n, seen.held
    if list[n] ~= seen.last then return end
    local drop, equip = list[n + 1], list[#list]
    if not isDrop(drop, held) or drop.action ~= nil then return end -- 有 action＝已經開始
    if equip.Type ~= "ISEquipWeaponAction" or equip.item ~= seen.weapon then return end
    if #list == n + 3 then
        if list[n + 2].Type ~= "ISInventoryTransferAction" or list[n + 2].item ~= seen.weapon then return end
    elseif #list ~= n + 2 then
        return
    end
    for i = n, 1, -1 do
        local action = list[i]
        if isDrop(action, held) then
            table.remove(list, n + 1)
            drop:forceCancel() -- 原版拿掉還沒開始的動作都會叫它，別的 MOD 會掛在這裡收尾
            say("removed", ": the heavy item in hand was already queued to be dropped, so it is not dropped twice. Further ones not logged this session.")
            return
        end
        local item = action[HARMLESS[action.Type]]
        if item == nil or item == held or action.onCompleteFunc then return end
    end
end

local installed = false
Events.OnGameStart.Add(function()
    if installed then return end
    installed = true
    local ok, isOff = pcall(function() return getModStorage():exists(OFF_FILE) end)
    if not ok or isOff ~= false then -- Java 出錯時 pcall 照樣回 true、結果是 nil（MethodCaller.java:35-43）
        say("off", (ok and isOff and " is turned off by " or " NOT installed: could not check for ") .. OFF_FILE .. ". Equipping works as in vanilla.")
        return
    end
    if type(ISInventoryPaneContextMenu) ~= "table" or type(ISInventoryPaneContextMenu.equipWeapon) ~= "function" or type(isForceDropHeavyItem) ~= "function"
        or type(ISTimedActionQueue) ~= "table" or type(ISTimedActionQueue.queues) ~= "table"
        or type(ISTimedActionQueue.isCurrentActionAddingOtherActions) ~= "function" then
        say("shape", " NOT installed: vanilla equipWeapon or ISTimedActionQueue shape changed. Equipping works as in vanilla.")
        return
    end
    local equipWeapon, broken = ISInventoryPaneContextMenu.equipWeapon, false
    local function guarded(fn, ...)
        if broken then return nil end
        local fine, result = pcall(fn, ...)
        if fine then return result end
        broken = true
        say("broken", " turned itself off after an error: " .. tostring(result) .. ". Equipping works as in vanilla.")
        return nil
    end
    local function after(seen, ...)
        if seen then guarded(dropOnce, seen) end
        return ...
    end
    ISInventoryPaneContextMenu.equipWeapon = function(weapon, primary, twoHands, player, ...)
        return after(guarded(look, weapon, player), equipWeapon(weapon, primary, twoHands, player, ...))
    end
end)
