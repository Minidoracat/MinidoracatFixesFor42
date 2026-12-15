-- lua scripts/test_race_car_radio.lua [--mutants]（Lua 5.2+）
local path = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/shared/Fixes/MDFX_RaceCarRadio.lua"
local f = assert(io.open(path, "rb"))
local source = f:read("*a")
f:close()
local init, create, update = "Vehicles.Init.Radio", "Vehicles.Create.Radio_Racecar", "Vehicles.Update.Radio"
local cars = { "Base.RaceCar12", "Base.RaceCar34", "Base.RaceCar58" }
local fix = "MDFX_RaceCarRadio.init"

local function vehicle(name)
    local s = { name=name, from="pz-vanilla", bodies=2, writes=0, radio={init=init, create=create, update=update} }
    s.radio.install = {complete="Vehicles.InstallComplete.Radio"}
    function s:getName() return self.name:match("%.(.+)") end
    function s:getFullName() return self.name end
    function s:getPartById(id) if id == "Radio" then return self.radio end end
    function s:getLoadedScriptBodyCount() return self.bodies end
    function s:getLoadedScriptBodies() return {get=function(_, i) if i == 0 then return self.from end end} end
    -- VehicleScript.LoadPart 替換整張 lua 表；ScriptParser 只接受逗號結尾的值。
    function s:Load(short, body)
        self.writes = self.writes + 1
        assert(short == self:getName() and body:match("^vehicle "..short.."%s*{%s*part Radio%s*{%s*lua%s*{"))
        for k in pairs(self.radio) do if k ~= "install" then self.radio[k] = nil end end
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
            return {setScriptPart=function(self,p) self.p=p end, getLuaFunction=function(self,k) return self.p[k] end,
                getTable=function(self,k) return self.p[k] end}
        end
        local env = setmetatable({
            Events={OnInitGlobalModData={Add=function(fn) handlers[#handlers+1]=fn end},
                OnTick={Add=function(fn) handlers.tick=fn end}},
            Vehicles={Init={}, Create={Radio_Racecar=new}, InstallComplete={Radio=new}, Update={Radio=new}},
            VehicleUtils={createPartInventoryItem=new}, VehiclePart={new=new},
            getFilenameOfClosure=function(fn)
                if fn==error then return "media/lua/server/Vehicles/OtherVehicles.lua" end
                return (fn==print and "Zomboid\\mods\\Other\\" or "").."media/lua/server/Vehicles/Vehicles.lua"
            end,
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
        return first, logs, scripts, fire, env, handlers.tick
    end
    local s, logs, scripts, fire = session()
    fire()
    for _,name in ipairs(cars) do
        local car = scripts[name]
        check(car.writes == 1 and car.radio.init == fix and car.radio.create == create and car.radio.update == update, name)
    end
    scripts[cars[2]] = vehicle(cars[2])
    fire()
    check(scripts[cars[2]].radio.init == fix and #logs == 1 and logs[1]:find("installed.*3"), "換世界重新探測，一行診斷")
    for _,value in ipairs({print, false}) do
        s, logs, scripts = session(function(_,env) env.Vehicles.Init.Radio = value end)
        for _,name in ipairs(cars) do check(scripts[name].writes == 0 and #logs == 0, "已有回呼或其他值") end
    end
    for _,key in ipairs({"create", "update", "use", "checkEngine", "checkOperate", "init"}) do
        s, logs, scripts = session(function(car) car.radio[key] = "Mod.custom" end)
        check(s.writes == 0 and s.radio[key] == "Mod.custom" and scripts[cars[3]].radio.init == fix, "保留 "..key)
        if key ~= "init" then check(#logs == 1 and logs[1]:find("NOT installed"), "不相容診斷 "..key) end
    end
    s, logs = session(function(_,_,all) for _,name in ipairs(cars) do all[name].radio.init=nil end end)
    check(s.writes == 0 and #logs == 0, "官方移除錯誤引用後自動退場")
    for label,change in pairs({
        ["非原版"]=function(c) c.from="custom" end,
        ["無安裝表"]=function(c) c.radio.install=nil end,
        ["自訂安裝"]=function(c) c.radio.install.complete="Mod.install" end,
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
        function(v) v.Update.Radio=print end, function(v) v.InstallComplete.Radio=error end,
        function(_,e) e.VehicleUtils.createPartInventoryItem=nil end,
        function(_,e) e.getFilenameOfClosure=setmetatable({}, {__call=function() return "media/lua/server/Vehicles/Vehicles.lua" end}) end,
    }) do
        s, logs = session(function(_,env) change(env.Vehicles,env) end)
        check(s.writes == 0 and #logs == 1 and logs[1]:find("NOT installed"), "API 改變")
    end
    s,logs=session(function(_,e)
        local original=e.VehicleUtils.createPartInventoryItem
        local function wrapped(part) return original(part) end
        local filename=e.getFilenameOfClosure
        e.VehicleUtils.createPartInventoryItem=wrapped
        e.getFilenameOfClosure=function(fn)
            if fn==wrapped then return "Zomboid/mods/cars/BodyGrade.lua" end
            return filename(fn)
        end
    end)
    check(s.radio.init==fix and logs[1]:find("installed.*3"),"允許車輛模組包裝物品工廠")
    for _,fault in ipairs({"throw", "readback", "keptInit", "persistent"}) do
        s, logs = session(function(c) c.fault=fault end)
        check(s.writes == 2 and s.radio.init == init and #logs == 1, "有嘗試還原 "..fault)
        if fault == "persistent" then
            check(logs[1]:find("restore failed"), "還原失敗不能報成功")
        else
            check(s.radio.update == update and s.radio.create == create and logs[1]:find("restored"), "還原三鍵 "..fault)
        end
    end
    local function item(id, channel)
        local data = {getChannel=function() return channel end, getDevicePresets=function() return id + 100 end}
        return {radio=true, getID=function() return id end, getDeviceData=function() return data end}
    end
    local function live(side)
        local _, messages, _, reset, e, tick = session()
        local v = {isRemovedFromWorld=function(self) return self.removed end}
        local p = {creates=0, registers=0, getVehicle=function(self) return self.v end, v=v}
        v.getPartById=function(self,k) if k=="Radio" and not self.swapped then return p end end
        function p:getInventoryItem() return self.item end
        function p:getDeviceData() return self.data end
        function p:createSignalDevice()
            self.creates = self.creates+1
            self.data = self.data or {
                cloneDevicePresets=function(d,x) d.preset=x end,
                getMinChannelRange=function(d) return d.lo end,
                getMaxChannelRange=function(d) return d.hi end,
                setChannelRaw=function(d,ch) d.ch=ch end
            }
            return self.data
        end
        e.isClient=function() return side=="mp" end
        e.isServer=function() return side=="server" end
        e.instanceof=function(it,k) return it.radio and k=="Radio" end
        e.Vehicles.Update.Radio=function(car,part,elapsed)
            assert(car==v and part==p and elapsed==0 and p.data.preset)
            p.data.lo,p.data.hi=88000,108000
        end
        e.getZomboidRadio=function() return {RegisterDevice=function(_,part)
            assert(part==p and p.data.lo)
            p.registers=p.registers+1
        end} end
        return p, function() e.MDFX_RaceCarRadio.init(v,p) end, tick, messages, reset
    end
    for _,side in ipairs({"sp","server","mp"}) do
        local p, initRadio, tick, messages = live(side)
        initRadio()
        tick()
        check(not p.data and p.registers==0,side.." 裸車不加裝")
        p.item=item(1,94200)
        if side~="mp" then initRadio() end
        tick()
        check(p.data.ch==94200 and p.data.preset==101 and p.registers>0,side.." 由原物品建立並註冊")
        p.data.ch=98000
        p.data.on=true
        p.item=item(1,94200)
        tick()
        check(p.creates==1 and p.data.ch==98000 and p.data.on,side.." 同件重送保留狀態")
        if side=="mp" then
            p.item=item(2,108000)
            tick()
            check(p.data.preset==102 and p.data.ch==108000,"合併的拆裝封包")
            p.item=nil; tick(); p.item=item(2,88000); tick()
            check(p.data.ch==88000,"拆下再裝同一台")
        else
            initRadio()
            check(p.creates==1 and p.data.ch==98000,side.." 同一零件重入不洗設定")
            p.item=nil
            tick()
            p.item=item(6,89400)
            initRadio()
            tick()
            check(p.creates==2 and p.data.ch==89400 and p.data.preset==106 and p.registers==2,side.." 拆機後全車修復不沿用舊裝置設定")
        end
        check(#messages==1,side.." 無額外錯誤")
        p,initRadio,tick=live(side)
        p.item=item(5,94200)
        p:createSignalDevice()
        p.data.ch,p.data.lo,p.data.on,p.creates=89000,88000,true,0
        initRadio();tick()
        check(p.creates==0 and p.registers==0 and p.data.ch==89000 and p.data.on,side.." 重載不重置")
        p.item=item(9,90000);tick()
        if side=="mp" then
            check(p.data.ch==90000 and p.data.preset==109,"已裝車換機仍同步")
        else
            check(p.registers==0 and p.data.ch==89000,side.." 已裝車不輪詢")
        end
    end
    for _,ch in ipairs({87999,108001}) do
        local p,initRadio=live("sp")
        p.item=item(3,ch)
        initRadio()
        check(p.data and not p.data.ch and p.registers==1,"越界不寫 "..ch)
    end
    local p,initRadio,tick,_,reset
    for _,side in ipairs({"server","sp"}) do
        p,initRadio,tick,_,reset=live(side)
        initRadio()
        p:createSignalDevice()
        p.data.ch,p.data.lo,p.data.on,p.creates=91500,88000,true,0
        tick()
        check(p.registers==0,side.." 安裝失敗留下裝置不登記")
        p.item=item(3,90000)
        tick();tick()
        check(p.registers==1 and p.creates==0 and p.data.ch==91500 and p.data.on,side.." 正常安裝只補註冊")
        p.item=item(4,90000);tick()
        check(p.registers==1,side.." 正常安裝完成不再輪詢物品")
        initRadio()
        check(p.data.ch==90000 and p.data.preset==104,side.." 有殘留裝置的車再次補裝")
    end
    for _,side in ipairs({"mp","server","sp"}) do
        p,initRadio,tick=live(side)
        initRadio()
        p.item=item(3,91000);tick()
        check((p.data~=nil)==(side~="sp"),side.." 只有多人收到裸物品更新時補裝置")
        if side=="sp" then
            local radio=p.item
            p.item=nil
            p:createSignalDevice()
            p.data.lo,p.data.ch=88000,93200
            tick()
            p.item=radio
            tick();tick()
            check(p.registers==1 and p.data.ch==93200,"裸物品拆下後正常裝回仍會登記")
        end
    end
    p,initRadio,tick=live("sp")
    initRadio()
    p:createSignalDevice()
    p.data.lo,p.data.ch=88000,98000
    p.item=item(3,90000)
    p.item.getDeviceData=function() return nil end
    tick()
    check(p.registers==0,"無資料的收音機不登記")
    p.item=item(4,92000)
    tick()
    check(p.registers==1 and p.data.ch==98000,"換上有效收音機才停止等候")
    for _,change in ipairs({"unloaded","world","detached","swapped","wrong","missing"}) do
        local msg
        p,initRadio,tick,msg,reset=live("mp")
        initRadio()
        p.item=item(1,94200)
        if change=="unloaded" then p.v.removed=true
        elseif change=="world" then reset()
        elseif change=="detached" then p.v=nil
        elseif change=="swapped" then p.v.swapped=true
        elseif change=="wrong" then p.item.radio=false
        else p.item.getDeviceData=function() return nil end end
        tick()
        check(not p.data and #msg==1,"略過 "..change)
    end
    local msg
    p,initRadio,tick,msg=live("mp")
    initRadio()
    p.getInventoryItem=function() error("fault") end
    tick()
    check(#msg==2 and msg[2]:find("fault"),"裝置失敗可診斷")
    initRadio(); initRadio()
    check(#msg==2,"重複失敗不洗 log")
    p.getInventoryItem=function() return item(3,91200) end
    tick()
    check(not p.data,"故障退場")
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
    {"if not event or type(event.Add) ~= \"function\" or not tick or type(tick.Add) ~= \"function\" then", "if false then"},
    {"Vehicles.Init.Radio ~= nil", "false"}, {"type(Vehicles.Init) ~= \"table\"", "false"},
    {"type(Vehicles.Create.Radio_Racecar) ~= \"function\"", "false"}, {"not vanilla(Vehicles.Update.Radio)", "false"},
    {'type(VehicleUtils.createPartInventoryItem) ~= "function"', "false"}, {"not vanilla(Vehicles.InstallComplete.Radio)", "false"},
    {'type(VehicleUtils.createPartInventoryItem) ~= "function"', "not vanilla(VehicleUtils.createPartInventoryItem)"},
    {'type(getFilenameOfClosure) ~= "function"', 'false'},
    {'string.sub(path, -#SOURCE) == SOURCE', 'true'}, {'not string.find(path, "/mods/", 1, true)', 'true'},
    {'not install or install.complete ~= "Vehicles.InstallComplete.Radio"', 'false'},
    {'not instanceof(item, "Radio")','false'}, {'if not src then','if false then'},
    {'not data or changed','not data'}, {'not data or changed','true'},
    {'channel >= data:getMinChannelRange()', 'true'}, {'channel <= data:getMaxChannelRange()', 'true'},
    {'if watching[i].part == part then','if false then'}, {'entry and entry.id ~= id','entry'},
    {'not part:getDeviceData() or (entry and entry.id ~= id)','not part:getDeviceData()'},
    {'not part:getDeviceData() or (entry and entry.id ~= id)','true'},
    {'isClient() or not item','isClient() or (not item and isServer())'},
    {'isClient() or not item','isClient()'}, {'isClient() or not item','not item'}, {'isClient() or not item','true'},
    {'client or isServer() or part:getDeviceData()', 'true'},
    {'client or isServer() or part:getDeviceData()', 'client or part:getDeviceData()'},
    {'if ready and equip(', 'if not ready or equip('},
    {'and equip(vehicle, part, item, client) then', 'and (equip(vehicle, part, item, client) or true) then'},
    {'not vehicle or vehicle:isRemovedFromWorld()', 'not vehicle'},
    {'not vehicle or vehicle:isRemovedFromWorld()', 'vehicle:isRemovedFromWorld()'},
    {' or vehicle:getPartById("Radio") ~= part',''}, {'if not entry.poll then','if false then'},
    {'elseif item:getID() ~= entry.id then','else'}, {'entry.id = nil',''}, {'entry.poll = client\n','entry.poll = true\n'},
    {'watching = {}\n    local ok, changed','local ok, changed'}, {'pcall(sync, watching[i])','true, sync(watching[i])'},
    {'pcall(init, vehicle, part)','true, init(vehicle, part)'}, {'if warned then','if false then'},
    {'if not ok or not keep then','if not keep then'}, {'if not ok then warn(keep) end',''},
    {"script:getFullName() ~= fullName", "false"}, {"script:getLoadedScriptBodyCount() ~= 2", "false"},
    {'script:getLoadedScriptBodies():get(0) ~= "pz-vanilla"', 'false'},
    {'type(script.Load) ~= "function"', 'false'},
    {'reader:getLuaFunction("init") ~= INIT', 'false'}, {"not matches(reader, INIT)", "false"},
    {'part:getLuaFunction("create") == CREATE', 'true'}, {'part:getLuaFunction("update") == UPDATE', 'true'},
    {'part:getLuaFunction("use") == nil', 'true'}, {'part:getLuaFunction("checkEngine") == nil', 'true'},
    {'part:getLuaFunction("checkOperate") == nil', 'true'}, {'part:getLuaFunction("init") == init', 'true'},
    {'pcall(patch, CARS[i])', 'true, patch(CARS[i])'}, {'pcall(apply)', 'true, apply()'},
    {'if ok and applied then', 'if ok then'}, {'pcall(replace, script, reader, FIX)', 'true, replace(script, reader, FIX)'},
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
