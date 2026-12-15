--[[
MDFX_RaceCarRadio — 42.23.0 原版賽車載入時找不到 Vehicles.Init.Radio

【缺陷】vehicle_car_racecar_template.txt:287-293 在 Radio* 多指定了 init，
Vehicles.lua:343-345,421-435,681 只有賽車的 create 與通用 update，沒有這個 init。
【後果】三端生成或重載車輛時都會查找、記錯後跳過（BaseVehicle.java:877-878、
VehicleParts.java:265-273,443-448、LuaManager.java:1492-1529）。
【本補丁】所有 Lua 載完、車輛建立前逐車核對，只解除失效的引用。Load 會整張替換
零件的 lua 表（VehicleScript.java:909-966），所以要核對來源及六個引擎鍵，保留建立和更新。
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
if not event or type(event.Add) ~= "function" then
    say("NOT installed: event shape changed; re-check docs/fixes.md.")
    return
end

local CARS = { "Base.RaceCar12", "Base.RaceCar34", "Base.RaceCar58" }
local INIT = "Vehicles.Init.Radio"
local CREATE = "Vehicles.Create.Radio_Racecar"
local UPDATE = "Vehicles.Update.Radio"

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
    local entry = init and "init = " .. init .. "," or ""
    script:Load(name, "vehicle " .. name .. " { part Radio { lua { create = " .. CREATE
        .. ", update = " .. UPDATE .. ", " .. entry .. " } } }")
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
    local ok, applied = pcall(replace, script, reader, nil)
    if ok and applied then return 1 end
    local restored, verified = pcall(replace, script, reader, INIT)
    if not restored or not verified then return false, "restore failed" end
    return false, "read-back failed; restored"
end

local function apply()
    if type(Vehicles) ~= "table" or type(Vehicles.Init) ~= "table" then return false end
    if Vehicles.Init.Radio ~= nil then return 0 end
    if type(Vehicles.Create.Radio_Racecar) ~= "function" or type(Vehicles.Update.Radio) ~= "function" then return false end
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
    local ok, changed, failure = pcall(apply)
    if not ok or not changed or failure then
        say("NOT installed: " .. (ok and failure or "API shape changed") .. "; re-check docs/fixes.md.")
    elseif changed > 0 then
        say("removed the missing radio init reference from " .. changed .. " race car scripts.")
    end
end)

MDFX_RaceCarRadio = true
