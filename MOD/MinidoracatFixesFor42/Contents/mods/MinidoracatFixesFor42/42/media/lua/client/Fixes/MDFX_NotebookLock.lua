--[[
MDFX_NotebookLock — 多人遊戲裡鎖上的筆記本，離開自己手上就沒鎖了（玩家端）
伺服器那一半是 server/Fixes/MDFX_NotebookLockServer.lua；兩支合起來是 docs/fixes.md 的 MDFX_NotebookLock。

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
筆記本視窗的鎖頭按鈕只改玩家自己那份物品（ISUIWriteJournal.lua:196、207），關視窗時送給伺服器的同步封包沒帶這個欄位
（ISWriteSomething.lua:65 → SyncItemFieldsPacket.java）。伺服器的物品一直是沒鎖的，存檔、搬移、給別人看都用伺服器那份。
而且一按鎖頭就當場生效，之後按「取消」也不還原。

【後果】
多人遊戲鎖上的筆記本，放進箱子或重新登入後就沒鎖了，任何人都能改。單人正常存檔，不受影響。

【本補丁】只在多人遊戲的玩家端（isClient()）
- 視窗因為按「確認」而關閉：鎖定狀態和開窗時不同，就送一則指令給伺服器，由伺服器設定。
- 因為別的原因關閉（「取消」、關掉視窗、走開），或指令沒送成：把自己那份還原成開窗時的樣子。都會走 ISUIWriteJournal.destroy。
- 唯讀的本子沒有鎖頭按鈕，原版用手把打開會出錯（ISUIWriteJournal.lua:125-127）；鎖會留著之後，更常看到別人鎖上的本子，這裡一起接住。
- 空白證件那類一寫就鎖死的物品（ItemTag.LOCK_ON_WRITE）不處理，照原版。
- 出錯記一行，原版的按鈕照樣動作。

【退場條件】
docs/fixes.md MDFX_NotebookLock：官方把鎖定狀態同步給伺服器。
]]

if MDFX_NotebookLock then return end

local MODULE, COMMAND = "MinidoracatFixes", "notebookLock"

local G = { sent = 0 }
MDFX_NotebookLock = G

local function say(message)
    print("[MinidoracatFixes] MDFX_NotebookLock " .. message .. " See docs/fixes.md MDFX_NotebookLock")
end

local complained = false
local function guarded(fn, window)
    local ok, err = pcall(fn, window)
    if not ok and not complained then
        complained = true
        say("hit an internal error; a lock change on this client may not be kept: " .. tostring(err) .. ". Further errors not logged this session.")
    end
end

-- 第一次按鎖頭之前記下開窗時的鎖主；false＝本來沒鎖，nil＝這個視窗沒按過鎖頭
local function remember(window)
    if window.MDFX_lockedBy == nil and not window.notebook:hasTag(ItemTag.LOCK_ON_WRITE) then
        window.MDFX_lockedBy = window.notebook:getLockedBy() or false
    end
end

local function restore(window)
    if window.MDFX_lockedBy == nil then return end
    window.notebook:setLockedBy(window.MDFX_lockedBy or nil)
    window.MDFX_lockedBy = nil -- 同一個視窗會關兩次（動作結束時再關一次）
end

local function report(window)
    local before, now = window.MDFX_lockedBy, window.notebook:getLockedBy() or false
    if before == nil or before == now then return end
    G.sent = G.sent + 1 -- 序號：指令不保證照順序到，伺服器靠它略過晚到的舊指令
    sendClientCommand(window.character, MODULE, COMMAND, { id = window.notebook:getID(), lock = now ~= false, n = G.sent })
    window.MDFX_lockedBy = nil -- 送出去了，不再還原
end

local installed = false
Events.OnGameStart.Add(function()
    if installed or not isClient() then return end
    local cls = ISUIWriteJournal
    if not (type(cls) == "table" and type(cls.onClick) == "function" and type(cls.destroy) == "function"
        and type(cls.setJoypadButtons) == "function" and ItemTag and ItemTag.LOCK_ON_WRITE) then
        say("NOT installed: vanilla journal window shape changed; re-check docs/fixes.md.")
        return
    end
    installed = true
    local onClick, destroy, setJoypadButtons = cls.onClick, cls.destroy, cls.setJoypadButtons
    cls.onClick = function(self, button, ...)
        local pressed = button.internal -- 原版按下後會把鎖頭換成另一種
        if pressed == "LOCKBOOK" or pressed == "UNLOCKBOOK" then guarded(remember, self) end
        -- 其他 MOD 可能擋下「確認」、改成按「取消」或在裡面拋錯：等真的關窗才算數，每次按都重設，出來就清掉
        self.MDFX_confirming = pressed == "OK"
        local ok, err = pcall(onClick, self, button, ...)
        self.MDFX_confirming = nil
        if not ok then error(err) end
    end
    cls.destroy = function(self, ...)
        if self.MDFX_confirming then guarded(report, self) end
        guarded(restore, self)
        return destroy(self, ...)
    end
    cls.setJoypadButtons = function(self, ...)
        if not self.locked or self.lockButton then return setJoypadButtons(self, ...) end
        self.lockButton = { internal = "LOCKBOOK" } -- 走原版自己寫的唯讀分支（:136-137）
        local ok, err = pcall(setJoypadButtons, self, ...)
        self.lockButton = nil
        if not ok then error(err) end
    end
end)
