--[[
MDFX_AddSheetQueue — 多人遊戲裡連續替幾扇門窗掛床單，只掛上第一片（玩家端）

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
掛床單由伺服器決定做完沒有。伺服器先把床單掛上、從背包收走一張，再通知「做完了」。客戶端每個 tick 先問動作還成不成立：
門窗已經有床單、或背包裡沒有床單，就算不成立（ISAddSheetAction.lua:5-8）。自己剛掛上的床單先到，動作就被當成中斷，
中斷會把後面排著的動作全部清掉（ISBaseTimedAction.lua:63-65）。

【後果】
替一排窗戶掛床單，只有第一扇掛上，後面的都不見，要一扇一扇等。排在後面的其他動作也一起消失。單人遊戲正常。

【本補丁】
動作已經開始、原版說不成立時，看是不是自己這一片造成的：床單出現在自己要掛的那一側，或最後一張床單剛被收走。
是的話就繼續等伺服器說做完了，接著做下一個。
- 其他原因照原版：還沒開始、別人先在窗的另一側掛了窗簾、別的 MOD 加的條件。
- 同一扇門、或窗的同一側被別人搶先掛上，看不出是誰掛的，一樣等到做完再做下一個。伺服器看到已經有了就不再掛，也不收床單（IsoDoor.java:2340-2341、IsoWindow.java:698）。
- 走開、取消、伺服器拒絕都照原版中斷。不多送、不多扣、不改掛的速度。
- 自己的判斷出錯：停用到重開遊戲，記一行，照原版。
- 停用：玩家在自己電腦放一個空檔 OFF_FILE（位置見 docs/fixes.md），重開遊戲。

【退場條件】
docs/fixes.md MDFX_AddSheetQueue：官方讓 ISAddSheetAction:isValid 在動作開始後不再因為自己掛上的床單變成不成立。
]]

if MDFX_AddSheetQueue then return end
MDFX_AddSheetQueue = true

local OFF_FILE = "MDFX_AddSheetQueue_off.txt"

local told = {}
local function say(key, message)
    if told[key] then return end
    told[key] = true
    print("[MinidoracatFixes] MDFX_AddSheetQueue" .. message .. " See docs/fixes.md MDFX_AddSheetQueue")
end

-- 門的 HasCurtains 回門自己；窗回窗簾，兩側都算，而伺服器只看要掛的那一側（IsoWindow.java:158-168、698），所以另一側的不算
local function ownSheet(self)
    if not self:isStarted() then return false end
    local item, character = self.item, self.character
    local sheet = item:HasCurtains()
    if not sheet then return not character:getInventory():contains("Sheet") end
    return sheet == item or sheet:getSquare() == item:getAddSheetSquare(character)
end

local installed = false
Events.OnGameStart.Add(function()
    if installed or not isClient() then return end
    installed = true
    local ok, isOff = pcall(function() return getModStorage():exists(OFF_FILE) end)
    if not ok or isOff ~= false then -- Java 出錯時 pcall 照樣回 true、結果是 nil（MethodCaller.java:35-43）
        say("off", (ok and isOff and " is turned off by " or " NOT installed: could not check for ") .. OFF_FILE .. ". Hanging sheets works as in vanilla.")
        return
    end
    if type(ISAddSheetAction) ~= "table" or type(ISAddSheetAction.isValid) ~= "function" or type(ISAddSheetAction.isStarted) ~= "function" then
        say("shape", " NOT installed: vanilla ISAddSheetAction shape changed. Hanging sheets works as in vanilla.")
        return
    end
    local isValid, broken = ISAddSheetAction.isValid, false
    ISAddSheetAction.isValid = function(self, ...)
        local valid = isValid(self, ...)
        if valid or broken then return valid end
        local fine, own = pcall(ownSheet, self)
        if not fine then
            broken = true
            say("broken", " turned itself off after an error: " .. tostring(own) .. ". Hanging sheets works as in vanilla.")
        elseif own then
            say("kept", ": kept the action queue after a sheet went up, vanilla drops the rest of it in multiplayer. Further ones not logged this session.")
            return true
        end
        return valid
    end
end)
