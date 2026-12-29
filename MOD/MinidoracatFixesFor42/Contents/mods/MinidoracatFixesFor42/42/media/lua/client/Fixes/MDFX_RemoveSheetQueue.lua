--[[
MDFX_RemoveSheetQueue — 多人遊戲裡連續拆幾扇門窗的床單，只拆第一片（玩家端）
伺服器端那一半是 server/Fixes/MDFX_RemoveSheetQueueServer.lua；兩支合起來是 docs/fixes.md 的 MDFX_RemoveSheetQueue。

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
拆床單由伺服器決定做完沒有。伺服器先把床單拿掉，再通知「做完了」。客戶端每個 tick 先問動作還成不成立：床單不見了就算不成立
（ISRemoveSheetAction.lua:5-8）。自己剛拆掉的那片先到，動作就被當成中斷，中斷會把後面排著的動作全部清掉（ISBaseTimedAction.lua:63-65）。

【後果】
替一排窗戶拆床單，只有第一片拆掉，後面的都不見。排在後面的其他動作也一起消失。單人遊戲正常。

【本補丁】
動作已經開始、要拆的那片不見了：照原版結束這個動作，但不清掉後面排的，接著做下一個（和做完時 ISBaseTimedAction.lua:68-72 對佇列做的事相同）。
- 不學 MDFX_AddSheetQueue 改成「繼續等伺服器說做完」：床單被別人先拆走時，原版靠這裡馬上通知伺服器取消（LuaTimedActionNew.java:143-155）。
  那則通知照送。
- 走開、取消、受擊、床單還在時被伺服器拒絕，都照原版中斷。還沒開始就被別人拆走的也照原版。
- 被別人先拆走時，看不出是誰拆的，一樣接著做下一個。
- 接著做下一個時不包 pcall：那時佇列已經換到下一個，出錯照原版做完時的方式往外丟，不蓋掉別的 MOD 的錯。
- 自己的判斷出錯：停用到重開遊戲，記一行，照原版。
- 停用：玩家在自己電腦放一個空檔 OFF_FILE（位置見 docs/fixes.md），重開遊戲。

【退場條件】
docs/fixes.md MDFX_RemoveSheetQueue：官方讓 ISRemoveSheetAction 在自己拆掉床單後不再清掉後面排的動作。
]]

if MDFX_RemoveSheetQueue then return end
MDFX_RemoveSheetQueue = true

local OFF_FILE = "MDFX_RemoveSheetQueue_off.txt"

local told = {}
local function say(key, message)
    if told[key] then return end
    told[key] = true
    print("[MinidoracatFixes] MDFX_RemoveSheetQueue" .. message .. " See docs/fixes.md MDFX_RemoveSheetQueue")
end

-- 窗簾是另一個物件，拆掉後不在格子上（-1）；門簾是門的狀態，門要還在，被打掉的不算
local function sheetGone(self)
    if not self:isStarted() then return false end
    -- 剛受擊時引擎也要停下這個動作（PlayerHitReactionState.java:29-33、PlayerHitReactionPVPState.java:24-28），那一刻照原版中斷
    local character = self.character
    if character:isCurrentState(PlayerHitReactionState.instance()) or character:isCurrentState(PlayerHitReactionPVPState.instance()) then return false end
    local item = self.item
    if instanceof(item, "IsoCurtain") then return item:getObjectIndex() == -1 end
    return item:getObjectIndex() >= 0 and item:HasCurtains() == nil
end

local installed = false
Events.OnGameStart.Add(function()
    if installed or not isClient() then return end
    installed = true
    local ok, isOff = pcall(function() return getModStorage():exists(OFF_FILE) end)
    if not ok or isOff ~= false then -- Java 出錯時 pcall 照樣回 true、結果是 nil（MethodCaller.java:35-43）
        say("off", (ok and isOff and " is turned off by " or " NOT installed: could not check for ") .. OFF_FILE .. ". Taking sheets down works as in vanilla.")
        return
    end
    local class, queues = ISRemoveSheetAction, ISTimedActionQueue
    if type(class) ~= "table" or type(class.isValid) ~= "function" or type(class.stop) ~= "function" or type(class.isStarted) ~= "function"
        or type(queues) ~= "table" or type(queues.getTimedActionQueue) ~= "function" or type(queues.onCompleted) ~= "function" then
        say("shape", " NOT installed: vanilla ISRemoveSheetAction or ISTimedActionQueue shape changed. Taking sheets down works as in vanilla.")
        return
    end
    local isValid, stop, broken = class.isValid, class.stop, false
    -- 剛剛因為床單不見而不成立的那個動作。引擎緊接著叫它的 stop（IsoGameCharacter.java:9198-9217）；走開、取消直接叫 stop，不會被認成這一種
    local gone
    class.isValid = function(self, ...)
        gone = nil
        local valid = isValid(self, ...)
        if valid or broken then return valid end
        local fine, isGone = pcall(sheetGone, self)
        if not fine then
            broken = true
            say("broken", " turned itself off after an error: " .. tostring(isGone) .. ". Taking sheets down works as in vanilla.")
        elseif isGone then
            gone = self
        end
        return valid
    end
    class.stop = function(self, ...)
        local queue = gone == self and queues.getTimedActionQueue(self.character)
        gone = nil
        if not queue or queue.queue[1] ~= self then return stop(self, ...) end
        say("kept", ": kept the action queue after a sheet came down, vanilla drops the rest of it in multiplayer. Further ones not logged this session.")
        queue:onCompleted(self)
        self.character:setIsFarming(false)
    end
end)
