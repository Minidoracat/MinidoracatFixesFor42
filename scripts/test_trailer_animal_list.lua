-- MDFX_TrailerAnimalList 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_trailer_animal_list.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/TimedActions/Animals/ISRemoveAnimalFromTrailer.lua（PZ_HOME 可改安裝目錄）；伺服器與玩家端各一份車與動物，
-- 玩家端「先照卸下移出、又被晚到的『在車上』加回」照 AnimalCommandPacket.java:303-325、NetworkPlayerAI.java:492-494 的順序擺出來。
-- 驗證：沒有修正時多一頭；修正後 2 秒到了才通知、玩家端名單與空間和伺服器相同、世界裡的動物不動；裝回同一台、換一台、沒卸成、車卸載、
-- 抓取、死掉的、同一頭連續卸兩次、沒收到過這台車的玩家；安裝端別與重包。--mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint
local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCES = {
    vanilla = readFile(PZ_HOME .. "/media/lua/shared/TimedActions/Animals/ISRemoveAnimalFromTrailer.lua"),
    fix = readFile(S.SERVER_FIXES .. "MDFX_TrailerAnimalList.lua"),
    water = readFile((S.GUARD:gsub("MDFX_Guard", "MDFX_TrailerAnimalWaterGuard"))),
}

local function arrayList()
    local l = { n = {} }
    function l:size() return #self.n end
    function l:get(i) return assert(self.n[i + 1], "index out of bounds") end
    function l:remove(o)
        for i, v in ipairs(self.n) do if v == o then table.remove(self.n, i) return true end end
        return false
    end
    return l
end
local function newAnimal(id, size)
    local a = { _class = "IsoAnimal", id = id, size = size, world = false }
    function a:getOnlineID() return self.id end
    function a:getVehicle() return self.vehicle end
    function a:setVehicle(v) self.vehicle = v end
    function a:getAnimalTrailerSize() return self.size end
    function a:addToWorld() self.world = true end
    function a:removeFromWorld() self.world = false end
    function a:removeFromSquare() end
    function a:setSquare() end
    return a
end
local function newCar(id)
    local v = { id = id, animals = arrayList(), total = 0 }
    function v:getId() return self.id end
    function v:getAnimals() return self.animals end
    function v:setCurrentTotalAnimalSize(n) self.total = n end
    function v:add(a) table.insert(self.animals.n, a) a.vehicle = self self:recalc() end
    function v:recalc() self.total = 0 for _, a in ipairs(self.animals.n) do self.total = self.total + a.size end end
    function v:getSquareForArea() return self.water and { isWaterSquare = function() return true end } or nil end
    function v:getScriptName() return "Base.Trailer_Livestock" end
    function v:getX() return 1 end
    function v:getY() return 2 end
    function v:getZ() return 0 end
    function v:removeAnimalFromTrailer(a)
        local new
        if self.animals:remove(a) then
            new = newAnimal(a.id, a.size)
            if a.dead then new._class = "IsoDeadBody" new.getItem = function() return "corpse" end
                new.getSquare = function() return { removeCorpse = function() end } end new.invalidateCorpse = function() end end
        end
        self:recalc()
        return new
    end
    return v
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

    local now, sent, cars, ticks, onCommand, clientCars
    local player = { getInventory = function() return { AddItem = function() end } end, setPrimaryHandItem = function() end,
        setSecondaryHandItem = function() end, isTimedActionInstant = function() return false end }
    local function resetEnv(side, water)
        S.reset({ server = side == "server" })
        isClient = function() return side == "client" end
        ticks, onCommand = {}, {}
        Events.OnTick = { Add = function(fn) ticks[#ticks + 1] = fn end }
        Events.OnServerCommand = { Add = function(fn) onCommand[#onCommand + 1] = fn end }
        getTimestampMs = function() return now end
        getVehicleById = function(id) return (side == "client" and clientCars or cars)[id] end
        sendServerCommand = function(...) sent[#sent + 1] = { ... } end
        sendRemoveAnimalFromTrailer = function() end
        sendRemoveAndGrabAnimalFromTrailer = function() end
        instanceItem = function() return { setAnimal = function() end } end
        forceDropHeavyItems = function() end
        getText = function(k) return k end
        HaloTextHelper = { addBadText = function() end }
        require = function() end
        ISBaseTimedAction = { stop = function() end, perform = function() end,
            new = function(cls, chr) return setmetatable({ character = chr }, cls) end }
        function ISBaseTimedAction:derive() local c = {} c.__index = c return c end
        assert(load(srcs.vanilla, "=ISRemoveAnimalFromTrailer.lua"))()
        if water then assert(load(srcs.water, "=MDFX_TrailerAnimalWaterGuard.lua"))() end
        assert(load(srcs.fix, "=MDFX_TrailerAnimalList.lua"))()
    end
    local function server(water)
        now, sent, cars = 1000000, {}, {}
        resetEnv("server", water)
        local v = newCar(7)
        cars[7] = v
        for i = 1, 3 do v:add(newAnimal(100 + i, i * 10)) end
        return v
    end
    local function unload(v, i, grab) return ISRemoveAnimalFromTrailer:new(player, v, v.animals.n[i], grab or false):complete() end
    local function wait(ms)
        now = now + ms
        for _, fn in ipairs(ticks) do fn() end
    end
    -- 玩家端：三頭，第 2 頭照卸下移出、換成新物件，又被晚到的同步包加回
    local function client()
        clientCars = {}
        local v = newCar(7)
        clientCars[7] = v
        for i = 1, 3 do v:add(newAnimal(100 + i, i * 10)) end
        v.animals:remove(v.animals.n[2])
        local back = newAnimal(102, 20)
        v:add(back)
        back.world = true -- 之後的「在地上」只放回世界
        return v, back
    end
    local function deliver()
        for _, s in ipairs(sent) do for _, fn in ipairs(onCommand) do fn(s[1], s[2], s[3]) end end
    end
    local function dump() return table.concat(S.prints, " | ") end

    -- 1 伺服器什麼時候通知
    local v = server()
    local id = v.animals.n[2].id
    check("1 原函式照做、回 true、當下不通知", unload(v, 2) == true and v.animals:size() == 2 and #sent == 0)
    wait(0)
    wait(1999)
    check("1 1,999 毫秒還沒通知", #sent == 0)
    wait(1)
    check("1 2,000 毫秒通知一次：這台車、這頭", #sent == 1 and sent[1][1] == "MDFX_TrailerAnimalList" and sent[1][2] == "gone"
        and sent[1][3].vehicle == 7 and sent[1][3].animal == id)
    wait(5000)
    check("1 之後不再通知", #sent == 1)
    v = server()
    check("1 抓取、死掉的也通知", unload(v, 1, true) == true and (function() v.animals.n[1].dead = true return unload(v, 1) end)())
    wait(2000)
    check("1 兩頭各一次", #sent == 2 and sent[1][3].animal == 101 and sent[2][3].animal == 102)
    v = server()
    unload(v, 1)
    wait(1500)
    unload(v, 1)
    wait(500)
    check("1 先後卸兩頭：到時間的先通知，另一頭還在等", #sent == 1 and sent[1][3].animal == 101)
    wait(1500)
    check("1 另一頭到時間再通知", #sent == 2 and sent[2][3].animal == 102)

    -- 2 不該通知
    v = server()
    unload(v, 2)
    v:add(newAnimal(102, 20))
    wait(3000)
    check("2 2 秒內裝回同一台：不通知", #sent == 0)
    v = server()
    unload(v, 2)
    wait(1500)
    v:add(newAnimal(102, 20))
    unload(v, 3)
    wait(600)
    check("2 裝回又卸下：從最後一次重新算 2 秒", #sent == 0)
    wait(1400)
    check("2 時間到只通知一次", #sent == 1)
    v = server()
    unload(v, 2)
    cars[7] = nil
    wait(3000)
    check("2 車已經卸載：不通知、不再記著", #sent == 0)
    cars[7] = v
    wait(3000)
    check("2 車回來也不補通知", #sent == 0)
    v = server()
    unload(v, 2)
    cars[7] = newCar(7)
    wait(3000)
    check("2 編號換成別台車：不通知", #sent == 0)
    v = server(true)
    v.water = true
    check("2 出口是水、被水邊守衛擋下：動物還在、不通知", unload(v, 2) == false and v.animals:size() == 3 and (wait(3000) or true) and #sent == 0)

    -- 3 和水邊守衛一起、開機復查
    v = server(true)
    S.fireBoot()
    S.fireBoot()
    check("3 兩支互相多包一層：只卸一頭、只通知一次", unload(v, 2) == true and v.animals:size() == 2 and (wait(2000) or true) and #sent == 1, #sent)

    -- 4 玩家端
    sent = { { "MDFX_TrailerAnimalList", "gone", { vehicle = 7, animal = 102 } } }
    local back
    v, back = client()
    check("4 沒有修正：多一頭、空間少一份", v.animals:size() == 3 and v.total == 60)
    resetEnv("client")
    deliver()
    check("4 移除多的那頭、空間照剩下的算", v.animals:size() == 2 and v.animals.n[1].id == 101 and v.animals.n[2].id == 103 and v.total == 40, v.total)
    check("4 牠不再算在車上、世界裡的不動", back.vehicle == nil and back.world == true)
    check("4 印一行", #S.prints == 1 and S.printed("removed it"), dump())
    deliver()
    check("4 重複通知不再扣", v.animals:size() == 2 and v.total == 40 and #S.prints == 1)
    v = client()
    table.remove(v.animals.n, 3)
    v:recalc()
    resetEnv("client")
    deliver()
    check("4 名單本來就對：不動、不印", v.animals:size() == 2 and v.total == 40 and #S.prints == 0)
    v, back = client()
    local other = newCar(8)
    back.vehicle = other
    resetEnv("client")
    deliver()
    check("4 牠已經在另一台車上：只從這台的名單拿掉", v.animals:size() == 2 and back.vehicle == other)
    clientCars = {}
    resetEnv("client")
    local ok = pcall(deliver)
    check("4 這位玩家沒有這台車：不炸", ok and #S.prints == 0)
    v = client()
    resetEnv("client")
    sent = { { "Other", "gone", { vehicle = 7, animal = 102 } }, { "MDFX_TrailerAnimalList", "other", { vehicle = 7, animal = 102 } } }
    deliver()
    check("4 別人的指令不理", v.animals:size() == 3)

    -- 5 安裝端別
    resetEnv("client")
    local complete = ISRemoveAnimalFromTrailer.complete
    resetEnv("client")
    check("5 玩家端不包 complete、不掛每 tick", ISRemoveAnimalFromTrailer.MDFX_trailerAnimalList == nil and #ticks == 0 and #onCommand == 1 and complete ~= nil)
    resetEnv("single")
    check("5 單人什麼都不掛", ISRemoveAnimalFromTrailer.MDFX_trailerAnimalList == nil and #ticks == 0 and #onCommand == 0)
    v = server()
    local a = ISRemoveAnimalFromTrailer:new(player, v, nil, true)
    local fine, ret = pcall(a.complete, a)
    wait(3000)
    check("5 沒有動物：交給原函式、不記", fine and ret == false and #sent == 0, ret)
    return checks, failures
end

local MUTANTS = {
    { "不載入修正", nil },
    { "當下就通知", "local DELAY = 2000", "local DELAY = 0" },
    { "多等一秒", "local DELAY = 2000", "local DELAY = 3000" },
    { "不再看名單", " and not find(w.vehicle, w.id)", "" },
    { "不看是不是同一台車", "getVehicleById(vid) == w.vehicle and ", "" },
    { "重複記", "if w.vehicle == vehicle and w.id == id then", "if false then" },
    { "不重新算時間", "            w.at = at\n", "" },
    { "沒到時間的丟掉", "waiting[#waiting + 1] = w\n", "\n" },
    { "通知完還記著", "    waiting = {}\n    for i = 1, #all do", "    waiting = all\n    for i = 1, #all do" },
    { "不記", "if vehicle and id then watch(vehicle, id) end", "" },
    { "沒有動物也取編號", "self.animal and self.animal:getOnlineID()", "self.animal:getOnlineID()" },
    { "不傳回原函式的值", "return result\n", "return true\n" },
    { "伺服器不掛每 tick", "if isServer() then Events.OnTick.Add(onTick) end", "" },
    { "單人也掛每 tick", "if isServer() then Events.OnTick.Add(onTick) end", "Events.OnTick.Add(onTick)" },
    { "不認指令來源", 'module ~= NAME or command ~= "gone"', 'command ~= "gone"' },
    { "不認指令名稱", 'module ~= NAME or command ~= "gone"', "module ~= NAME" },
    { "不查有沒有車", "vehicle and find(vehicle, args.animal)", "find(vehicle, args.animal)" },
    { "不查有沒有那頭", "if not animal then return end", "" },
    { "不移除", "        animals:remove(animal)\n", "" },
    { "不清車", "if animal:getVehicle() == vehicle then animal:setVehicle(nil) end", "" },
    { "在別台車上也清", "if animal:getVehicle() == vehicle then animal:setVehicle(nil) end", "animal:setVehicle(nil)" },
    { "不重算空間", "        vehicle:setCurrentTotalAnimalSize(size)\n", "" },
    { "空間少算一頭", "for i = 0, animals:size() - 1 do size", "for i = 1, animals:size() - 1 do size" },
    { "不印", "MDFX_Guard.warnOnce(NAME, NAME", "local _ = (function() end)(NAME, NAME" },
    { "找錯動物", "if animals:get(i):getOnlineID() == id then", "if true then" },
}

local function mutate(m)
    local out = {}
    for k, s in pairs(SOURCES) do out[k] = s end
    if m[2] == nil then out.fix = "" return out end
    local s, e = SOURCES.fix:find(m[2], 1, true)
    if not s then return nil, "pattern not found: " .. m[2] end
    if SOURCES.fix:find(m[2], e + 1, true) then return nil, "pattern not unique: " .. m[2] end
    out.fix = SOURCES.fix:sub(1, s - 1) .. m[3] .. SOURCES.fix:sub(e + 1)
    if not load(out.fix) then return nil, "mutant does not compile" end
    return out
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
