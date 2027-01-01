-- MDFX_WreckAreas 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_wreck_areas.lua [--mutants]
--
-- 四種撞毀的郵務車與完好的那台，位置的名稱、數值、模型倍率都從本機遊戲的原版腳本讀（PZ_HOME 可改安裝目錄）；
-- VehicleScript 的 getAreaById、copyAreasFrom（複製一份、已有同名就覆寫）照 Java 的形狀模擬。
-- 驗證：原版真的缺這八個；補完和完好的那台相同、油箱不動、不共用同一份；已有的不蓋；倍率不同、車或位置不存在時不補並印一次；
-- 換世界再補；官方補好之後不印、不動。--mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint
local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"
local VEHICLES = PZ_HOME .. "/media/scripts/generated/vehicles/"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = { fix = readFile((S.GUARD:gsub("MDFX_Guard", "MDFX_WreckAreas"))) }
local TEXT = readFile(VEHICLES .. "vehicle_stepvan_mail.txt") .. readFile(VEHICLES .. "burntAndSmashedVehicles/vehicle_stepvan_smashed.txt")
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

local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint((cond and "  PASS  " or "  FAIL  ") .. label .. (not cond and detail ~= nil and ("  — " .. tostring(detail)) or ""))
        end
    end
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
        fire = function() for _, fn in ipairs(handlers) do fn() end end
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
        and S.printCount("NOT installed on Base.StepVanMailSmashedFront: vehicle shape changed") == 1 and S.printed("to 3 wrecked"), dump())
    session(true)
    scripts["Base." .. WRECKS[3]] = nil
    fire()
    check("3 少一種殘骸：其餘照補、印 NOT installed", full(WRECKS[1]) and full(WRECKS[4]) and S.printCount("NOT installed") == 1 and S.printed("vehicle missing"), dump())
    session(true)
    scripts["Base." .. DONOR] = nil
    fire()
    check("3 沒有完好的郵務車：不炸、不補、印一次", scripts["Base." .. WRECKS[1]].copies == 0 and #S.prints == 1 and S.printed("NOT installed"), dump())
    session(true)
    scripts["Base." .. DONOR].areas.Engine = nil
    fire()
    check("3 完好的也沒有引擎位置：不呼叫抄寫（引擎會記錯誤）、印一次", scripts["Base." .. WRECKS[1]].copies == 0 and #S.prints == 1 and S.printed("shape changed"), dump())
    session(true)
    scripts["Base." .. WRECKS[1]].copyAreasFrom = function() error("boom") end
    local ok = pcall(fire)
    check("3 抄寫拋錯：不外洩、印原因", ok and S.printCount("NOT installed") == 1 and S.printed("boom"), dump())
    return checks, failures
end

local MUTANTS = {
    { "不載入修正", nil },
    { "載入當下就做", "Events.OnInitGlobalModData.Add(function()", ";(function(f) f() end)(function()" },
    { "已有的也蓋", "if not wreck:getAreaById(id) then", "if true then" },
    { "不查完好的有沒有", "if not donor:getAreaById(id) or", "if" },
    { "不比倍率", " or wreck:getModelScale() ~= donor:getModelScale()", "" },
    { "形狀不符還說補完", "return added, false end", "return added, true end" },
    { "不查車在不在", "if wreck and donor then", "if true then" },
    { "不包 pcall", "local ok, why = pcall(install)", "local ok, why = true, install()" },
    { "出錯不印", 'if not ok then warn("the wrecked', 'if false then warn("the wrecked' },
    { "少一種車", ', "Base.StepVanMailSmashedRight" }', " }" },
    { "沒補也印", "if vans > 0 then", "if true then" },
    { "台數不算", "if added > 0 then vans = vans + 1 end", "vans = 4" },
    { "每次都印", 'MDFX_Guard.warnOnce(NAME, NAME .. ": added', 'MDFX_Guard.warnOnce({}, NAME .. ": added' },
}
for _, id in ipairs(EIGHT) do
    MUTANTS[#MUTANTS + 1] = { "少補 " .. id, '"' .. id .. '"', '"GasTank"' }
end

local function mutate(m)
    if m[2] == nil then return { fix = "" } end
    local s, e = SOURCES.fix:find(m[2], 1, true)
    if not s then return nil, "pattern not found: " .. m[2] end
    local fix = SOURCES.fix:sub(1, s - 1) .. m[3] .. SOURCES.fix:sub(e + 1)
    if not load(fix) then return nil, "mutant does not compile" end
    return { fix = fix }
end

if arg and arg[1] == "--mutants" then
    local _, base = runSuite(SOURCES, true)
    print = realPrint
    if base > 0 then realPrint("baseline has " .. base .. " failed checks") os.exit(1) end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if not srcs then
            broken = broken + 1
            realPrint("  BROKEN    " .. m[1] .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if ok and failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m[1], checks))
            else
                realPrint(string.format("  KILLED    %s（%s）", m[1], ok and (failures .. "/" .. checks .. " 項轉紅") or ("拋錯 " .. tostring(checks))))
            end
        end
    end
    realPrint(string.format("%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCES, false)
print = realPrint
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
