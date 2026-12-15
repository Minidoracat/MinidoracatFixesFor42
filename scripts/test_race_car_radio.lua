-- lua scripts/test_race_car_radio.lua [--mutants]（Lua 5.2+）
local path = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/shared/Fixes/MDFX_RaceCarRadio.lua"
local f = assert(io.open(path, "rb"))
local source = f:read("*a")
f:close()
local init, create, update = "Vehicles.Init.Radio", "Vehicles.Create.Radio_Racecar", "Vehicles.Update.Radio"
local cars = { "Base.RaceCar12", "Base.RaceCar34", "Base.RaceCar58" }

local function vehicle(name)
    local s = { name=name, from="pz-vanilla", bodies=2, writes=0, radio={init=init, create=create, update=update} }
    function s:getName() return self.name:match("%.(.+)") end
    function s:getFullName() return self.name end
    function s:getPartById(id) if id == "Radio" then return self.radio end end
    function s:getLoadedScriptBodyCount() return self.bodies end
    function s:getLoadedScriptBodies() return {get=function(_, i) if i == 0 then return self.from end end} end
    -- VehicleScript.LoadPart 替換整張 lua 表；ScriptParser 只接受逗號結尾的值。
    function s:Load(short, body)
        self.writes = self.writes + 1
        assert(short == self:getName() and body:match("^vehicle "..short.."%s*{%s*part Radio%s*{%s*lua%s*{"))
        for k in pairs(self.radio) do self.radio[k] = nil end
        for k,v in body:gmatch("(%w+)%s*=%s*([%w%._]+)%s*,") do self.radio[k] = v end
        if self.fault == "keptInit" then
            self.radio.init = init
        elseif self.fault and (self.writes == 1 or self.fault == "persistent") then
            self.radio.update = nil
            if self.fault == "throw" then error("partial load") end
        end
    end
    return s
end

local function run(src)
    local checks = 0
    local function check(ok, label)
        assert(ok, label)
        checks = checks + 1
    end
    local function session(setup)
        local handlers, logs, scripts = {}, {}, {}
        for _,name in ipairs(cars) do scripts[name] = vehicle(name) end
        local first = scripts[cars[1]]
        local normal = vehicle("Base.CarNormal")
        normal.radio = {create="Vehicles.Create.Radio", update=update}
        scripts[normal.name] = normal
        local other = vehicle("Custom.RaceCar12")
        scripts[other.name] = other
        local function new()
            return {setScriptPart=function(self,p) self.p=p end, getLuaFunction=function(self,k) return self.p[k] end}
        end
        local env = setmetatable({
            Events={OnInitGlobalModData={Add=function(fn) handlers[#handlers+1]=fn end}},
            Vehicles={Init={}, Create={Radio_Racecar=new}, Update={Radio=new}}, VehiclePart={new=new},
            getScriptManager=function() return {getVehicle=function(_,n) return scripts[n] end} end,
            print=function(line) logs[#logs+1]=line end,
        }, {__index=_G})
        local chunk = assert(load(src, path, "t", env))
        chunk()
        if setup then setup(first, env, scripts) end
        chunk()
        check(#handlers == 1, "重複載入只能註冊一次")
        local function fire() handlers[1]() end
        fire()
        check(normal.writes == 0 and other.writes == 0, "普通車和其他模組同名車不動")
        return first, logs, scripts, fire
    end
    local s, logs, scripts, fire = session()
    fire()
    for _,name in ipairs(cars) do
        local car = scripts[name]
        check(car.writes == 1 and not car.radio.init and car.radio.create == create and car.radio.update == update, name)
    end
    scripts[cars[2]] = vehicle(cars[2])
    fire()
    check(not scripts[cars[2]].radio.init and #logs == 1 and logs[1]:find("removed.*3"), "換世界重新探測，一行診斷")
    for _,value in ipairs({print, false}) do
        s, logs, scripts = session(function(_,env) env.Vehicles.Init.Radio = value end)
        for _,name in ipairs(cars) do check(scripts[name].writes == 0 and #logs == 0, "已有回呼或其他值") end
    end
    for _,key in ipairs({"create", "update", "use", "checkEngine", "checkOperate", "init"}) do
        s, logs, scripts = session(function(car) car.radio[key] = "Mod.custom" end)
        check(s.writes == 0 and s.radio[key] == "Mod.custom" and not scripts[cars[3]].radio.init, "保留 "..key)
        if key ~= "init" then check(#logs == 1 and logs[1]:find("NOT installed"), "不相容診斷 "..key) end
    end
    s, logs = session(function(_,_,all) for _,name in ipairs(cars) do all[name].radio.init=nil end end)
    check(s.writes == 0 and #logs == 0, "官方移除錯誤引用後自動退場")
    for label,change in pairs({
        ["非原版"]=function(c) c.from="custom" end,
        ["額外宣告"]=function(c) c.bodies=4; c.radio.extra="Mod.extra" end,
        ["名稱不符"]=function(c) c.name="Other.RaceCar12" end,
        ["沒有車"]=function(_,_,all) all[cars[1]]=nil end,
        ["沒有零件"]=function(c) c.radio=nil end,
        ["缺 Load"]=function(c) c.Load=nil end,
        ["非原版載入器"]=function(c)
            c.Load=setmetatable({}, {__call=function() c.writes=c.writes+1 end})
        end,
        ["讀取失敗"]=function(c) c.getPartById=function() error("lookup failed") end end,
    }) do
        s, logs, scripts = session(change)
        check(s.writes == 0 and #logs == 1 and logs[1]:find("NOT installed") and scripts[cars[2]].writes == 1, label)
    end
    for _,change in ipairs({
        function(v) v.Create.Radio_Racecar=nil end, function(v) v.Update.Radio=nil end,
        function(v) v.Init="not a table" end, function(v) v.Create=nil end,
    }) do
        s, logs = session(function(_,env) change(env.Vehicles) end)
        check(s.writes == 0 and #logs == 1 and logs[1]:find("NOT installed"), "API 改變")
    end
    for _,fault in ipairs({"throw", "readback", "keptInit", "persistent"}) do
        s, logs = session(function(c) c.fault=fault end)
        check(s.writes == 2 and s.radio.init == init and #logs == 1, "有嘗試還原 "..fault)
        if fault == "persistent" then
            check(logs[1]:find("restore failed"), "還原失敗不能報成功")
        else
            check(s.radio.update == update and s.radio.create == create and logs[1]:find("restored"), "還原三鍵 "..fault)
        end
    end
    local warning
    local env = setmetatable({print=function(msg) warning=msg end}, {__index=_G})
    assert(load(src, path, "t", env))()
    check(warning and warning:find("NOT installed"), "沒有事件")
    return checks
end

print(run(source).." checks passed")
if arg[1] ~= "--mutants" then return end
local mutations = {
    {"if MDFX_RaceCarRadio then", "if false then"}, {"if logged then", "if false then"},
    {"if not event or type(event.Add) ~= \"function\" then", "if false then"},
    {"Vehicles.Init.Radio ~= nil", "false"}, {"type(Vehicles.Init) ~= \"table\"", "false"},
    {"type(Vehicles.Create.Radio_Racecar) ~= \"function\"", "false"}, {"type(Vehicles.Update.Radio) ~= \"function\"", "false"},
    {"script:getFullName() ~= fullName", "false"}, {"script:getLoadedScriptBodyCount() ~= 2", "false"},
    {'script:getLoadedScriptBodies():get(0) ~= "pz-vanilla"', 'false'},
    {'type(script.Load) ~= "function"', 'false'},
    {'reader:getLuaFunction("init") ~= INIT', 'false'}, {"not matches(reader, INIT)", "false"},
    {'part:getLuaFunction("create") == CREATE', 'true'}, {'part:getLuaFunction("update") == UPDATE', 'true'},
    {'part:getLuaFunction("use") == nil', 'true'}, {'part:getLuaFunction("checkEngine") == nil', 'true'},
    {'part:getLuaFunction("checkOperate") == nil', 'true'}, {'part:getLuaFunction("init") == init', 'true'},
    {'pcall(patch, CARS[i])', 'true, patch(CARS[i])'}, {'pcall(apply)', 'true, apply()'},
    {'if ok and applied then', 'if ok then'}, {'pcall(replace, script, reader, nil)', 'true, replace(script, reader, nil)'},
    {'pcall(replace, script, reader, INIT)', 'true, true'}, {'not restored or not verified', 'not restored'},
}
for _,m in ipairs(mutations) do
    local a,b = source:find(m[1],1,true)
    assert(a and not source:find(m[1],b+1,true), "mutation anchor: "..m[1])
    local src = source:sub(1,a-1)..m[2]..source:sub(b+1)
    assert(load(src))
    assert(not pcall(run,src), "SURVIVED "..m[1])
end
print(#mutations.." mutants, 0 survived, 0 broken")
