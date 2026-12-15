--[[
MDFX_VehicleRadioReception — 42.23.0 多人同車開機後漏收第一則廣播

【缺陷】DeviceData.java:955-959 本機操作會重掃電台，:1091-1119 收到別人的操作卻只改狀態。
VoiceManager.java:915-921 只收開機的車台，GameClient.java:187,422-424 每 3010 ms 才重掃。
【後果】同車的人已看見開機及正確頻率，卻不在接收清單（ZomboidRadio.java:615-623）。
【本補丁】本機乘員看到開機的裝置時要求原版更新一次。換台不用重掃，接收時會讀即時頻率
（VoiceManagerData.java:81-87）。官方收到開機同步也更新清單時退場。
]]

if MDFX_VehicleRadioReception then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_VehicleRadioReception " .. message)
end

local event = Events and Events.OnPlayerUpdate
if not (event and type(event.Add) == "function" and isClient and DeviceData and DeviceData.new) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end
if not isClient() then return end

local G = { refreshed = 0 }
MDFX_VehicleRadioReception = G
local seen = {}
local probe

local function update(player)
    local slot = player:getPlayerNum()
    local vehicle = player:getVehicle()
    local part = vehicle and vehicle:getPartById("Radio")
    local data = part and part:getInventoryItem() and part:getDeviceData()
    if not data or not data:getIsTurnedOn() then
        seen[slot] = nil
        return
    end
    if seen[slot] == data then return end

    -- 只借原版重掃和 SyncRadioData。無所屬物件時裝置封包會取消（DeviceData.java:981-1088）；
    -- 絕不能對真收音機呼叫，否則會把本機預設台送回伺服器。
    probe = probe or DeviceData.new()
    if probe:getParent() ~= nil then error("unexpected device parent") end
    probe:transmitPresets()
    seen[slot] = data
    G.refreshed = G.refreshed + 1
    if G.refreshed == 1 then say("requested a radio list refresh on vehicle radio power-up.") end
end

local disabled = false
event.Add(function(player)
    if disabled then return end
    local ok, err = pcall(update, player)
    if not ok then
        disabled = true
        say("disabled after an internal error; using vanilla refresh: " .. tostring(err))
    end
end)
