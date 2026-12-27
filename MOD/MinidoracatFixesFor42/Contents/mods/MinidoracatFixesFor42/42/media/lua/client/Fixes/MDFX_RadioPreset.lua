--[[
MDFX_RadioPreset — 對講機沒拿在手上時改的頻道清單，重新登入後不見（玩家端）
伺服器那一半是 server/Fixes/MDFX_RadioPresetServer.lua；兩支合起來是 docs/fixes.md 的 MDFX_RadioPreset。

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
掛在快捷欄或背在背上的收音機也能開視窗改頻道，改完由 transmitPresets 送給伺服器（RWMChannel.lua:102、160）。封包說「不在手上」
（DeviceData.java:1018-1019），伺服器卻只處理主手與副手拿著的（GameServer.java:3679-3694），其他的收下就丟掉。
拿在手上的有存，但伺服器照順序改寫、不會變短（DeviceData.java:1162-1174），刪除後最後一個頻道會重複；同名的新頻道會被丟掉
（DevicePresets.java:58-68）。

【後果】
多人遊戲裡新增、改名、刪除的頻道，重新登入、把收音機放進箱子或裝到車上就變回原樣。單人只有一份資料，不受影響。

【本補丁】只在多人遊戲的玩家端（isClient()）
存檔與刪除鈕照原版做完後，把玩家看到的整份清單用指令送給伺服器，由伺服器改寫自己那份。拿在手上的也送，兩份才會一樣。
只處理物品型的收音機；地上與車上的由原版自己的封包處理。出錯、或有名稱超過 NAME_MAX 字時不送、記一行，原版的按鈕照樣動作。

【退場條件】
docs/fixes.md MDFX_RadioPreset，兩項都要成立：官方讓伺服器收下不在手上的收音機；伺服器收下後清單會變短、同名或同頻率的也留著。
]]

if MDFX_RadioPreset then return end

local MODULE, COMMAND = "MinidoracatFixes", "radioPresets"
local NAME_MAX = 128 -- 和伺服器那支相同。原版輸入框沒有上限，貼進幾萬字時伺服器連指令都解不開（GameWindow.java:1250-1255）
local DOC = " See docs/fixes.md MDFX_RadioPreset"

local G = { sent = 0 }
MDFX_RadioPreset = G

local function report(panel)
    local radio = panel.device
    if not instanceof(radio, "Radio") then return end
    local presets, list = radio:getDeviceData():getDevicePresets():getPresets(), {}
    for i = 1, presets:size() do
        local preset = presets:get(i - 1)
        list[i] = { name = preset:getName(), freq = preset:getFrequency() }
        if #list[i].name > NAME_MAX then
            MDFX_Guard.warnOnce("radioPreset:long", "MDFX_RadioPreset did not send a channel list: a channel name is longer than "
                .. NAME_MAX .. " characters. Further ones not logged this session." .. DOC)
            return
        end
    end
    G.sent = G.sent + 1 -- 序號：指令不保證照順序到，伺服器靠它略過晚到的舊清單
    sendClientCommand(panel.player, MODULE, COMMAND, { id = radio:getID(), list = list, n = G.sent })
end

local function after(vanilla)
    return function(self, ...)
        vanilla(self, ...)
        local ok, err = pcall(report, self)
        if not ok then
            MDFX_Guard.warnOnce("radioPreset:error", "MDFX_RadioPreset hit an internal error; a channel list change on this client may not be kept: "
                .. tostring(err) .. ". Further errors not logged this session." .. DOC)
        end
    end
end

-- 按鈕在第一次開視窗時就記住這兩支，所以要在那之前換好
local installed = false
Events.OnGameStart.Add(function()
    if installed or not isClient() then return end
    local cls = RWMChannel
    if not (type(cls) == "table" and type(cls.onChildSave) == "function" and type(cls.doDeletePresetButton) == "function") then
        MDFX_Guard.warnOnce("radioPreset:shape", "MDFX_RadioPreset NOT installed: vanilla radio channel panel shape changed; re-check docs/fixes.md." .. DOC)
        return
    end
    installed = true
    cls.onChildSave = after(cls.onChildSave)
    cls.doDeletePresetButton = after(cls.doDeletePresetButton)
end)
