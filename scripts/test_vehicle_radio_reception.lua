-- lua scripts/test_vehicle_radio_reception.lua [--mutants]（Lua 5.2+）
local path = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_VehicleRadioReception.lua"
local file = assert(io.open(path, "rb"))
local source = file:read("*a")
file:close()

local function run(src)
    local checks = 0
    local function check(ok, label)
        assert(ok, label)
        checks = checks + 1
    end
    local function session(setup)
        local s = { logs={}, calls=0, created=0, writes=0, hooks=0 }
        local function add(fn) s.update=fn; s.hooks=s.hooks+1 end
        local function new()
            s.created=s.created+1
            return {
                getParent=function() return s.parent end,
                transmitPresets=function()
                    s.calls=s.calls+1
                    if s.fail then error("refresh failed") end
                end,
            }
        end
        local env = setmetatable({
            Events={OnPlayerUpdate={Add=add}}, DeviceData={new=new}, isClient=function() return true end,
            print=function(msg) s.logs[#s.logs+1]=msg end,
        }, {__index=_G})
        if setup then setup(env) end
        local chunk = assert(load(src, path, "t", env))
        chunk()
        if s.update then chunk() end
        s.guard=env.MDFX_VehicleRadioReception
        return s
    end

    local s = session(function(e) e.isClient=function() return false end end)
    check(s.hooks==0 and not s.guard and #s.logs==0, "singleplayer")
    for _,remove in ipairs({function(e) e.Events=nil end, function(e) e.Events.OnPlayerUpdate.Add=nil end,
        function(e) e.Events.OnPlayerUpdate=nil end, function(e) e.Events.OnPlayerUpdate.Add="bad" end,
        function(e) e.isClient=nil end, function(e) e.DeviceData=nil end, function(e) e.DeviceData.new=nil end}) do
        s=session(remove)
        check(s.hooks==0 and #s.logs==1 and s.logs[1]:find("NOT installed"), "API change")
    end

    local function radio()
        return { getIsTurnedOn=function(d) return d.on end,
            transmitPresets=function() s.writes=s.writes+1 end }
    end
    local part = { getInventoryItem=function(p) return p.item end, getDeviceData=function(p) return p.data end }
    local car = { getPartById=function(v,id) if id=="Radio" then return v.radio end end }
    local function rider(slot)
        return {getVehicle=function(p) return p.car end, getPlayerNum=function() return slot end}
    end
    local p, other = rider(0), rider(1)
    s=session()
    check(s.hooks==1, "duplicate load")
    local function observe(expected, label)
        s.update(p)
        check(s.calls==expected and s.guard.refreshed==expected and s.writes==0, label)
    end
    observe(0,"on foot")
    p.car=car; observe(0,"no radio slot")
    car.radio=part; part.item={}; observe(0,"no device yet")
    part.data=radio(); observe(0,"off")
    part.data.on=true; part.item=nil; observe(0,"stale device after removal")
    check(s.created==0,"no idle probe")
    part.item={}; observe(1,"installed and powered")
    part.data.channel=94400; observe(1,"tuned")
    s.update(other); observe(1,"different local player")
    part.data.on=false; observe(1,"switched off")
    part.data.on=true; observe(2,"switched back on")
    part.data=radio(); part.data.on=true; observe(3,"device replaced")
    p.car=nil; observe(3,"exited")
    p.car=car; observe(4,"entered with power on")
    part.item=nil; observe(4,"removed while on")
    part.item={}; observe(5,"reinstalled same powered device")
    other.car=car; s.update(other); s.update(other)
    observe(6,"second local rider has independent state")
    check(s.created==1 and #s.logs==1,"reuse and log once")

    s=session(function(e) e.DeviceData.new=function() return nil end end)
    s.update(p)
    check(s.calls==0 and s.guard.refreshed==0 and s.logs[1]:find("disabled"),"missing probe")
    s=session(); s.parent=part; s.update(p)
    check(s.calls==0 and s.guard.refreshed==0 and s.logs[1]:find("disabled"),"never transmit a bound probe")
    s=session(); s.fail=true; s.update(p)
    p.car=nil; s.update(p); p.car=car; s.update(p)
    check(s.calls==1 and s.guard.refreshed==0 and #s.logs==1 and s.logs[1]:find("refresh failed"),"stop after failure")
    return checks
end

print(run(source).." checks passed")
if arg[1] ~= "--mutants" then return end
local mutations = {
    {"if MDFX_VehicleRadioReception then", "if false then"},
    {"event and type(event.Add) == \"function\"", "true"}, {"and isClient and", "and"},
    {"and DeviceData and DeviceData.new", ""}, {"if not isClient() then", "if false then"},
    {"player:getPlayerNum()", "0"}, {"getPartById(\"Radio\")", "getPartById(\"Battery\")"},
    {"part:getInventoryItem() and ", ""}, {"or not data:getIsTurnedOn()", ""},
    {"seen[slot] = nil", "seen[slot] = seen[slot]"}, {"if seen[slot] == data then", "if false then"},
    {"if seen[slot] == data then", "if seen[slot] then"}, {"probe or DeviceData.new()", "DeviceData.new()"},
    {"if probe:getParent() ~= nil then", "if false then"}, {"probe:transmitPresets()", "data:transmitPresets()"},
    {"if G.refreshed == 1 then", "if true then"}, {"pcall(update, player)", "true, update(player)"},
    {"if disabled then", "if false then"},
    {'type(event.Add) == "function"', 'event.Add'}, {"disabled = true", ""}, {"seen[slot] = data", ""},
    {"local slot = player:getPlayerNum()", "local slot = player:getPlayerNum(); if slot~=0 then return end"},
}
for _,m in ipairs(mutations) do
    local a,b = source:find(m[1],1,true)
    assert(a and not source:find(m[1],b+1,true), "mutation anchor: "..m[1])
    local src = source:sub(1,a-1)..m[2]..source:sub(b+1)
    assert(load(src))
    assert(not pcall(run,src), "SURVIVED "..m[1])
end
print(#mutations.." mutants, 0 survived, 0 broken")
