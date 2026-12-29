--[[
MDFX_HutchGrabOnce — 雙手抱著同一件東西按雞舍的「拿取」，只放下東西、沒抱起雞舍裡那隻（玩家端，單人與多人）

【缺陷】（行號為 42.23.0 原版 Lua）
雞舍視窗的「拿取」先把兩手的東西放下，再去抱（ISHutchUI.lua:416-438）。它各看一次主手和副手，沒比是不是同一件：雙手抱著的動物、
動物屍體、雙手武器，都被排了兩次放下。同一個視窗的撿蛋有比（:139-144）。

【後果】
第一次放下之後東西已經不在手上，第二次做不成，把後面排著的動作全部清掉（ISBaseTimedAction.lua:63-65、ISTimedActionQueue.lua:115-125）。
雞舍裡那隻沒抱起來，要再按一次。多人的伺服器另外記一段錯誤（ISUnequipAction.lua:118）；多人拿雙手武器時只是多等一次放下的時間。

【本補丁】
按的時候兩手拿著同一件才管：照樣讓原版排完，最後三個動作是放下它、放下它、抱起，就拿掉第二次放下。它還沒開始，也還沒送給伺服器。
- 兩手拿不同東西、只有一手有東西、空手：照原版。
- 看起來不是這個樣子（別的 MOD 多排了動作、拖著屍體排不進去、那一格剛被別人抱走）：不動。
- 只管雞舍的「拿取」，其他選單照原版。
- 自己的判斷出錯：停用到重開遊戲，記一行，照原版。
- 停用：玩家在自己電腦放一個空檔 OFF_FILE（位置見 docs/fixes.md），重開遊戲。

【退場條件】
docs/fixes.md MDFX_HutchGrabOnce：官方讓 ISHutchRoost:onButtonGrab 在兩手是同一件時只排一次放下。
]]

if MDFX_HutchGrabOnce then return end
MDFX_HutchGrabOnce = true

local OFF_FILE = "MDFX_HutchGrabOnce_off.txt"
local GRAB = { ISHutchGrabAnimal = true, ISHutchGrabCorpseAction = true }

local told = {}
local function say(key, message)
    if told[key] then return end
    told[key] = true
    print("[MinidoracatFixes] MDFX_HutchGrabOnce" .. message .. " See docs/fixes.md MDFX_HutchGrabOnce")
end

local function lastAction(player)
    local queue = ISTimedActionQueue.queues[player]
    return queue and queue.queue[#queue.queue]
end

-- 按之前：兩手是不是同一件；排在最後的動作也記下來。那一格剛空掉時原版什麼都不排，最後一個還是它，舊的不碰
local function look(roost)
    local player = roost.playerObj
    local item = player:getPrimaryHandItem()
    if item == nil or item ~= player:getSecondaryHandItem() then return nil end
    return { player = player, item = item, last = lastAction(player) }
end

local function dropOnce(seen)
    local last = lastAction(seen.player)
    if last == nil or last == seen.last or not GRAB[last.Type] then return end
    local queue = ISTimedActionQueue.queues[seen.player]
    if queue:isCurrentActionAddingOtherActions() then return end -- 插隊中的動作有計數，少一個會對不上
    local list = queue.queue
    local n = #list
    local first, second = list[n - 2], list[n - 1]
    if first == nil or first.Type ~= "ISUnequipAction" or second.Type ~= "ISUnequipAction" then return end
    if first.item ~= seen.item or second.item ~= seen.item or second.action ~= nil then return end -- 有 action＝已經開始
    table.remove(list, n - 1)
    say("removed", ": queued one drop instead of two for the item held in both hands. Further ones not logged this session.")
end

local installed = false
Events.OnGameStart.Add(function()
    if installed then return end
    installed = true
    local ok, isOff = pcall(function() return getModStorage():exists(OFF_FILE) end)
    if not ok or isOff ~= false then -- Java 出錯時 pcall 照樣回 true、結果是 nil（MethodCaller.java:35-43）
        say("off", (ok and isOff and " is turned off by " or " NOT installed: could not check for ") .. OFF_FILE .. ". Grabbing from a hutch works as in vanilla.")
        return
    end
    if type(ISHutchRoost) ~= "table" or type(ISHutchRoost.onButtonGrab) ~= "function" or type(ISTimedActionQueue) ~= "table"
        or type(ISTimedActionQueue.queues) ~= "table" or type(ISTimedActionQueue.isCurrentActionAddingOtherActions) ~= "function" then
        say("shape", " NOT installed: vanilla ISHutchRoost or ISTimedActionQueue shape changed. Grabbing from a hutch works as in vanilla.")
        return
    end
    local onButtonGrab, broken = ISHutchRoost.onButtonGrab, false
    local function guarded(fn, ...)
        if broken then return nil end
        local fine, result = pcall(fn, ...)
        if fine then return result end
        broken = true
        say("broken", " turned itself off after an error: " .. tostring(result) .. ". Grabbing from a hutch works as in vanilla.")
        return nil
    end
    local function after(seen, ...)
        if seen then guarded(dropOnce, seen) end
        return ...
    end
    ISHutchRoost.onButtonGrab = function(self, ...)
        return after(guarded(look, self), onButtonGrab(self, ...))
    end
end)
