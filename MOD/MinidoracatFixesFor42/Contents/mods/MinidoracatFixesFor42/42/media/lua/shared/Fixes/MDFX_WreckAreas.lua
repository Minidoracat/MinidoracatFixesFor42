--[[
MDFX_WreckAreas — 撞毀的郵務車少了零件的位置，走不過去、拆不動（三端）

【缺陷】（行號為 42.23.0 原版腳本與反編譯快照）
四種撞毀的郵務車（burntAndSmashedVehicles/vehicle_stepvan_smashed.txt:128-221）只套 StepVanMail 模板，自己只寫了油箱的位置。
模板（vehicle_stepvan_mail_template.txt）有引擎蓋、輪胎、電池、座椅、車門、貨廂等零件，卻沒有任何位置；
位置寫在完好的那台自己身上（vehicle_stepvan_mail.txt:47-82），撞毀的拿不到。
【後果】
開維修視窗前要先走到引擎蓋旁（ISVehicleMenu.lua:962-1006）。引擎找不到那個位置就當作走不到（PathFindBehavior2.java:546-559），
動作取消、沒有任何提示。拆輪胎、座椅等零件也走不到；貨廂要人站在它的位置裡才打得開（Vehicles.lua:24-34），永遠打不開。
【本補丁】
進世界時替這四種各補上缺的八個位置，照抄完好的郵務車（VehicleScript.java:1237-1262 的 copyAreasFrom，原版範本就是這樣抄的）。
這時所有 MOD 的車輛腳本都載完、也已套用模型倍率（:482-487）。倍率相同、缺的每一個完好的那台都有，才開始抄；有一項不符，那一台整台不動。
不再呼叫 Loaded()，它會重複縮放。
只補沒有的：官方或別的 MOD 已經寫了的位置不動，別的 MOD 改過完好的郵務車時抄到的是改過的數值。
位置是每次用到才向共用的車輛腳本查（BaseVehicle.java:8404-8408），已經在地圖上的車同樣有效，不寫存檔。
【和原版的差異】
這四種車的維修視窗開得起來，零件拆得下來，貨廂打得開（裡面的東西照原版的物資表）。車門旁也有位置了，行為和其他撞毀的廂型車不完全一樣，
見 docs/fixes.md。
【退場條件】
官方替這四種車補上位置，本補丁就沒有東西可補。
]]

local NAME = "MDFX_WreckAreas"
local DONOR = "Base.StepVanMail"
local WRECKS = { "Base.StepVanMailSmashedFront", "Base.StepVanMailSmashedRear", "Base.StepVanMailSmashedLeft", "Base.StepVanMailSmashedRight" }
local AREAS = { "Engine", "TruckBed", "SeatFrontLeft", "SeatFrontRight", "TireFrontLeft", "TireFrontRight", "TireRearLeft", "TireRearRight" }

local function warn(what)
    MDFX_Guard.warnOnce(NAME .. ":" .. what, NAME .. " NOT installed on " .. what .. "; re-check docs/fixes.md")
end

-- 回傳補了幾個；有一項不符就整台不動、回 nil
local function patch(wreck, donor)
    local missing = {}
    for i = 1, #AREAS do
        if not wreck:getAreaById(AREAS[i]) then
            if not donor:getAreaById(AREAS[i]) then return nil end
            missing[#missing + 1] = AREAS[i]
        end
    end
    if #missing > 0 and wreck:getModelScale() ~= donor:getModelScale() then return nil end
    for i = 1, #missing do wreck:copyAreasFrom(donor, missing[i]) end
    return #missing
end

local function install()
    local scripts = getScriptManager()
    local donor = scripts:getVehicle(DONOR)
    if not donor then return warn(DONOR .. ": vehicle missing") end
    local vans = 0
    for i = 1, #WRECKS do
        local wreck = scripts:getVehicle(WRECKS[i])
        local added = wreck and patch(wreck, donor)
        if not added then
            warn(WRECKS[i] .. ": vehicle missing or shape changed")
        elseif added > 0 then
            vans = vans + 1
        end
    end
    if vans > 0 then
        MDFX_Guard.warnOnce(NAME, NAME .. ": added the missing part positions to " .. vans .. " wrecked mail van scripts.")
    end
end

Events.OnInitGlobalModData.Add(function()
    local ok, why = pcall(install)
    if not ok then warn("the wrecked mail vans: " .. tostring(why)) end
end)
