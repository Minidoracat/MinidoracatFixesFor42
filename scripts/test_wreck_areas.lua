-- MDFX_WreckAreas 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_wreck_areas.lua [--mutants]
--
-- 四種撞毀的郵務車與完好的那台，位置的名稱、數值、模型倍率都從本機遊戲的原版腳本讀（PZ_HOME 可改安裝目錄）；
-- VehicleScript 的 getAreaById、copyAreasFrom（複製一份、已有同名就覆寫）照 Java 的形狀模擬。
-- 驗證：原版真的缺這八個；補完和完好的那台相同、油箱不動、不共用同一份；已有的不蓋；倍率不同、車或位置不存在時不補並印一次；
-- 換世界再補；官方補好之後不印、不動。--mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"
local VEHICLES = PZ_HOME .. "/media/scripts/generated/vehicles/"

local SOURCES = { fix = S.readFile((S.GUARD:gsub("MDFX_Guard", "MDFX_WreckAreas"))) }
local TEXT = S.readFile(VEHICLES .. "vehicle_stepvan_mail.txt") .. S.readFile(VEHICLES .. "burntAndSmashedVehicles/vehicle_stepvan_smashed.txt")
local DONOR = "StepVanMail"
local WRECKS = { "StepVanMailSmashedFront", "StepVanMailSmashedRear", "StepVanMailSmashedLeft", "StepVanMailSmashedRight" }
local EIGHT = { "Engine", "TruckBed", "SeatFrontLeft", "SeatFrontRight", "TireFrontLeft", "TireFrontRight", "TireRearLeft", "TireRearRight" }

-- 原版腳本裡這台車自己寫的位置（已乘倍率，同 VehicleScript.Loaded）
local function newScript(name)
    local body = assert(TEXT:match("vehicle%s+" .. name .. "%s*(%b{})"), name)
    local scale = tonumber(body:match("model%s*%b{}"):match("scale%s*=%s*([%d%.]+)"))
    local s = { scale = scale, areas = {}, copies = 0 }
    for id, block in body:gmatch("area%s+(%w+)%s*(%b{})") do
        local v = {}
        for n in block:match("xywh%s*=%s*([^,]+)"):gmatch("%S+") do v[#v + 1] = tonumber(n) * scale end
        s.areas[id] = v
    end
    function s:getAreaById(id) return self.areas[id] end
    function s:getModelScale() return self.scale end
    function s:copyAreasFrom(other, id)
        self.copies = self.copies + 1
        local from = other.areas[id]
        if from then self.areas[id] = { from[1], from[2], from[3], from[4] } end
    end
    return s
end

local function same(a, b)
    return a ~= nil and b ~= nil and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end
local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local function runSuite(srcs, check)
    local scripts, fire
    local function world()
        scripts = { ["Base." .. DONOR] = newScript(DONOR) }
        for _, n in ipairs(WRECKS) do scripts["Base." .. n] = newScript(n) end
    end
    local function session(server)
        S.reset({ server = server })
        world()
        local handlers = {}
        Events.OnInitGlobalModData = { Add = function(fn) handlers[#handlers + 1] = fn end }
        getScriptManager = function() return { getVehicle = function(_, n) return scripts[n] end } end
        assert(load(srcs.fix, "=MDFX_WreckAreas.lua"))()
        fire = function()
            local ok, why = true, nil
            for _, fn in ipairs(handlers) do
                local good, err = pcall(fn)
                if not good then ok, why = false, err end
            end
            return ok, why
        end
    end
    local function dump() return table.concat(S.prints, " | ") end
    local function full(name)
        local w, d = scripts["Base." .. name], scripts["Base." .. DONOR]
        for _, id in ipairs(EIGHT) do if not same(w.areas[id], d.areas[id]) then return false end end
        return true
    end

    -- 0 原版的樣子
    session(true)
    local donor = scripts["Base." .. DONOR]
    check("0 完好的郵務車有九個位置", count(donor.areas) == 9, count(donor.areas))
    for _, n in ipairs(WRECKS) do
        local w = scripts["Base." .. n]
        check("0 原版 " .. n .. " 只有油箱、倍率和完好的相同", count(w.areas) == 1 and w.areas.GasTank ~= nil and w.scale == donor.scale)
    end

    -- 1 補上
    for _, side in ipairs({ { "伺服器", true }, { "單人／玩家端", false } }) do
        session(side[2])
        check("1 " .. side[1] .. "：載入當下不動（MOD 的車輛腳本可能還沒載完）", scripts["Base." .. WRECKS[1]].copies == 0)
        local tank = scripts["Base." .. WRECKS[1]].areas.GasTank
        fire()
        for _, n in ipairs(WRECKS) do check("1 " .. side[1] .. "：" .. n .. " 八個位置和完好的相同", full(n) and count(scripts["Base." .. n].areas) == 9) end
        local w = scripts["Base." .. WRECKS[1]]
        check("1 " .. side[1] .. "：油箱不動、只抄八次、不共用同一份", w.areas.GasTank == tank and w.copies == 8
            and w.areas.Engine ~= scripts["Base." .. DONOR].areas.Engine)
        check("1 " .. side[1] .. "：印一行、寫幾台", #S.prints == 1 and S.printed("added the missing part positions to 4 wrecked"), dump())
        fire()
        check("1 " .. side[1] .. "：再觸發一次不再抄、不再印", w.copies == 8 and #S.prints == 1, dump())
        world()
        fire()
        check("1 " .. side[1] .. "：換世界重載腳本後再補", full(WRECKS[1]) and full(WRECKS[4]) and #S.prints == 1, dump())
    end

    -- 2 已有的不蓋
    session(true)
    local mine = { 9, 9, 9, 9 }
    scripts["Base." .. WRECKS[2]].areas.Engine = mine
    fire()
    check("2 已有的位置不動、其餘照補", scripts["Base." .. WRECKS[2]].areas.Engine == mine and scripts["Base." .. WRECKS[2]].copies == 7
        and same(scripts["Base." .. WRECKS[2]].areas.TruckBed, scripts["Base." .. DONOR].areas.TruckBed))
    session(true)
    for _, n in ipairs(WRECKS) do for _, id in ipairs(EIGHT) do scripts["Base." .. n].areas[id] = mine end end
    fire()
    check("2 官方全部補好：不抄、不印", scripts["Base." .. WRECKS[1]].copies == 0 and #S.prints == 0, dump())

    -- 3 形狀不符
    session(true)
    scripts["Base." .. WRECKS[1]].scale = 1
    fire()
    check("3 倍率不同的那台不補、其餘照補、印 NOT installed", scripts["Base." .. WRECKS[1]].copies == 0 and full(WRECKS[2]) and full(WRECKS[4])
        and S.printCount("NOT installed on Base.StepVanMailSmashedFront: vehicle missing or shape changed") == 1 and S.printed("to 3 wrecked"), dump())
    session(true)
    scripts["Base." .. WRECKS[3]] = nil
    fire()
    check("3 少一種殘骸：其餘照補、印 NOT installed", full(WRECKS[1]) and full(WRECKS[4]) and S.printCount("NOT installed") == 1 and S.printed("vehicle missing"), dump())
    session(true)
    scripts["Base." .. DONOR] = nil
    local calm = fire()
    check("3 沒有完好的郵務車：不炸、不補、只印牠一行", calm and scripts["Base." .. WRECKS[1]].copies == 0 and #S.prints == 1
        and S.printed("NOT installed on Base.StepVanMail: vehicle missing"), dump())
    for _, id in ipairs({ "Engine", "TruckBed", "TireRearRight" }) do
        session(true)
        scripts["Base." .. DONOR].areas[id] = nil
        fire()
        local touched = 0
        for _, n in ipairs(WRECKS) do touched = touched + scripts["Base." .. n].copies end
        check("3 完好的那台少了 " .. id .. "：四台都整台不動、各印一行、不說補好", touched == 0 and S.printCount("NOT installed") == 4
            and not S.printed("added the missing"), dump())
    end
    session(true)
    scripts["Base." .. WRECKS[3]].copyAreasFrom = function() error("boom") end
    scripts["Base." .. WRECKS[2]] = nil
    check("3 抄寫拋錯：不外洩、印原因", fire() and S.printed("boom"), dump())
end

local MUTANTS = {
    { name = "不載入修正", file = "fix", whole = true },
    { name = "載入當下就做", file = "fix", from = "Events.OnInitGlobalModData.Add(function()", to = ";(function(f) f() end)(function()" },
    { name = "已有的也蓋", file = "fix", from = "if not wreck:getAreaById(AREAS[i]) then", to = "if true then" },
    { name = "不查完好的有沒有", file = "fix", from = "if not donor:getAreaById(AREAS[i]) then return nil end", to = "" },
    { name = "邊查邊抄", file = "fix", from = "missing[#missing + 1] = AREAS[i]", to = "missing[#missing + 1] = AREAS[i] wreck:copyAreasFrom(donor, AREAS[i])" },
    { name = "不比倍率", file = "fix", from = "if #missing > 0 and wreck:getModelScale() ~= donor:getModelScale() then return nil end", to = "" },
    { name = "不抄", file = "fix", from = "for i = 1, #missing do wreck:copyAreasFrom(donor, missing[i]) end", to = "" },
    { name = "不查完好的那台在不在", file = "fix", from = 'if not donor then return warn(DONOR .. ": vehicle missing") end', to = "" },
    { name = "不符也當補好", file = "fix", from = "if not added then", to = "if false then" },
    { name = "不包 pcall", file = "fix", from = "local ok, why = pcall(install)", to = "local ok, why = true, install()" },
    { name = "出錯不印", file = "fix", from = 'if not ok then warn("the wrecked', to = 'if false then warn("the wrecked' },
    { name = "警告共用一個鍵", file = "fix", from = 'NAME .. ":" .. what, NAME', to = 'NAME .. ":shape", NAME' },
    { name = "少一種車", file = "fix", from = ', "Base.StepVanMailSmashedRight" }', to = " }" },
    { name = "沒補也印", file = "fix", from = "if vans > 0 then", to = "if true then" },
    { name = "沒補也算一台", file = "fix", from = "elseif added > 0 then", to = "else" },
    { name = "每次都印", file = "fix", from = 'MDFX_Guard.warnOnce(NAME, NAME .. ": added', to = 'MDFX_Guard.warnOnce({}, NAME .. ": added' },
}
for _, id in ipairs(EIGHT) do
    MUTANTS[#MUTANTS + 1] = { name = "少補 " .. id, file = "fix", from = '"' .. id .. '"', to = '"GasTank"' }
end

S.runMain(runSuite, SOURCES, MUTANTS)
