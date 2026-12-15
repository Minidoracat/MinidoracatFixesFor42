--[[
MDFX_RaceCarRadio — 42.23.0 原版賽車收音機

【缺陷】vehicle_car_racecar_template.txt:287-293 要求不存在的 Vehicles.Init.Radio。
VehiclePart.java:955-969 補裝後只跑 init，VehiclePartItem.java:19-31 只同步物品。
ISInstallVehiclePart.lua:86-99 手動安裝晚於 VehicleParts.java:416-427 的裝置登記。
【後果】載入時報錯；全車修復後、多人正常裝機後前座缺少裝置（ISVehicleMenu.lua:151-156）。
單人空車裝機後可開機，但重載前收不到廣播（ZomboidRadio.java:707-737）。
【本補丁】只替三款原版賽車改掛專用 init。從已裝物品補裝置、登記與多人增量更新。
Load 會整張替換零件 lua 表（VehicleScript.java:909-966），先核對來源與六鍵，再讀回。
不呼叫 Loaded()，否則會重複縮放。官方移除引用或補上函式就退場。
]]

if MDFX_RaceCarRadio then return end

local logged = false
local function say(message)
    if logged then return end
    logged = true
    print("[MinidoracatFixes] MDFX_RaceCarRadio " .. message)
end

local event = Events and Events.OnInitGlobalModData
local tick = Events and Events.OnTick
if not event or type(event.Add) ~= "function" or not tick or type(tick.Add) ~= "function" then
    say("NOT installed: event shape changed; re-check docs/fixes.md.")
    return
end

local CARS = { "Base.RaceCar12", "Base.RaceCar34", "Base.RaceCar58" }
local INIT = "Vehicles.Init.Radio"
local CREATE = "Vehicles.Create.Radio_Racecar"
local UPDATE = "Vehicles.Update.Radio"
local FIX = "MDFX_RaceCarRadio.init"

local watching = {}
local warned = false
local function warn(err)
    if warned then return end
    warned = true
    print("[MinidoracatFixes] MDFX_RaceCarRadio could not sync radio: " .. tostring(err))
end

-- InstallComplete.Radio 會送包；只借用原版 update 的車用屬性，頻道用不回送的 setter。
local function equip(vehicle, part, item, changed)
    if not instanceof(item, "Radio") then return end
    local src = item:getDeviceData()
    if not src then return end
    local data = part:getDeviceData()
    if not data or changed then
        data = part:createSignalDevice()
        data:cloneDevicePresets(src:getDevicePresets())
        Vehicles.Update.Radio(vehicle, part, 0)
        local channel = src:getChannel()
        if channel >= data:getMinChannelRange() and channel <= data:getMaxChannelRange() then
            data:setChannelRaw(channel)
        end
    end
    -- 加入世界後才裝上的裝置錯過了 VehicleParts.addToWorld；原版註冊會去重。
    getZomboidRadio():RegisterDevice(part)
    return true
end

-- init 首次是載車；同一零件再來是修復補件。拆下物品不會清掉舊裝置，
-- 只有補進不同物品才覆寫它，不能在讀檔時拿物品的出廠頻道覆蓋車上的設定。
local function init(vehicle, part)
    local item = part:getInventoryItem()
    local id = item and item:getID()
    local entry
    for i = 1, #watching do
        if watching[i].part == part then
            entry = watching[i]
            break
        end
    end
    if item and (not part:getDeviceData() or (entry and entry.id ~= id)) then
        equip(vehicle, part, item, true)
    end
    if not entry then
        entry = { part = part }
        watching[#watching + 1] = entry
    end
    entry.id = id
    entry.poll = isClient() or not item
end

-- 單人與伺服器只等首次裝機；客戶端以物品編號辨認換機，同件重送也會是新 Java 物件。
local function sync(entry)
    local part = entry.part
    local vehicle = part:getVehicle()
    if not vehicle or vehicle:isRemovedFromWorld() or vehicle:getPartById("Radio") ~= part then return false end
    if not entry.poll then return true end
    local item = part:getInventoryItem()
    if not item then
        entry.id = nil
    elseif item:getID() ~= entry.id then
        local client = isClient()
        -- 單人只登記原版手裝已建好的裝置，不把直接塞入物品當成裝機完成。
        local ready = client or isServer() or part:getDeviceData()
        if ready and equip(vehicle, part, item, client) then
            entry.poll = client
        end
        entry.id = item:getID()
    end
    return true
end

tick.Add(function()
    for i = #watching, 1, -1 do
        local ok, keep = pcall(sync, watching[i])
        if not ok or not keep then
            watching[i] = watching[#watching]
            watching[#watching] = nil
            if not ok then warn(keep) end
        end
    end
end)

local function matches(part, init)
    return part:getLuaFunction("init") == init
        and part:getLuaFunction("create") == CREATE
        and part:getLuaFunction("update") == UPDATE
        and part:getLuaFunction("use") == nil
        and part:getLuaFunction("checkEngine") == nil
        and part:getLuaFunction("checkOperate") == nil
end

local function replace(script, reader, init)
    local name = script:getName()
    script:Load(name, "vehicle " .. name .. " { part Radio { lua { create = " .. CREATE
        .. ", update = " .. UPDATE .. ", init = " .. init .. ", } } }")
    return matches(reader, init)
end

local function patch(fullName)
    local script = getScriptManager():getVehicle(fullName)
    if not script or script:getFullName() ~= fullName or type(script.Load) ~= "function" then return false end
    local radio = script:getPartById("Radio")
    if not radio then return false end
    local reader = VehiclePart.new(nil)
    reader:setScriptPart(radio)
    if reader:getLuaFunction("init") ~= INIT then return 0 end
    -- 每份車輛宣告佔兩格（MOD ID、本文）；有覆寫或擴充就不重建這張表。
    if script:getLoadedScriptBodyCount() ~= 2 or script:getLoadedScriptBodies():get(0) ~= "pz-vanilla"
        or not matches(reader, INIT) then return false end
    local install = reader:getTable("install")
    if not install or install.complete ~= "Vehicles.InstallComplete.Radio" then return false end
    local ok, applied = pcall(replace, script, reader, FIX)
    if ok and applied then return 1 end
    local restored, verified = pcall(replace, script, reader, INIT)
    if not restored or not verified then return false, "restore failed" end
    return false, "read-back failed; restored"
end

local SOURCE = "/media/lua/server/vehicles/vehicles.lua"
local function vanilla(fn)
    if type(fn) ~= "function" or type(getFilenameOfClosure) ~= "function" then return false end
    local path = "/" .. string.lower(string.gsub(getFilenameOfClosure(fn), "\\", "/"))
    return string.sub(path, -#SOURCE) == SOURCE and not string.find(path, "/mods/", 1, true)
end

local function apply()
    if type(Vehicles) ~= "table" or type(Vehicles.Init) ~= "table" then return false end
    if Vehicles.Init.Radio ~= nil then return 0 end
    -- 物品工廠可被車輛模組包裝；這裡只更新已經有收音機的零件。
    if type(Vehicles.Create.Radio_Racecar) ~= "function" or not vanilla(Vehicles.Update.Radio)
        or type(VehicleUtils.createPartInventoryItem) ~= "function" or not vanilla(Vehicles.InstallComplete.Radio) then return false end
    local changed, failure = 0, nil
    for i = 1, #CARS do
        local ok, count, why = pcall(patch, CARS[i])
        if ok and count then
            changed = changed + count
        elseif not failure or (ok and why) then
            failure = CARS[i] .. " " .. (ok and why or "shape changed")
        end
    end
    return changed, failure
end

event.Add(function()
    watching = {}
    local ok, changed, failure = pcall(apply)
    if not ok or not changed or failure then
        say("NOT installed: " .. (ok and failure or "API shape changed") .. "; re-check docs/fixes.md.")
    elseif changed > 0 then
        say("installed radio initialization for " .. changed .. " race car scripts.")
    end
end)

MDFX_RaceCarRadio = {}
function MDFX_RaceCarRadio.init(vehicle, part)
    local ok, err = pcall(init, vehicle, part)
    if not ok then warn(err) end
end
