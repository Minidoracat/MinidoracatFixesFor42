-- MDFX_TrailerAnimalList 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_trailer_animal_list.lua [--mutants]
--
-- 玩家端的車、動物、編號登記與手上物品照 Java 的形狀模擬，收封包的順序照原版擺：卸下（AnimalCommandPacket.java:303-325）、
-- 抓取（:330-347）、晚到的「在車上」（NetworkPlayerAI.java:492-494）、「在地上」（:502-514）、裝上車（BaseVehicle.java:10742-10770）。
-- 驗證：沒有修正時多一頭；修正後兩次檢查內移除、空間對、地上的不動；抓在手上、換成別的物件、同一頭重複、別台車；
-- 正常在車上的不動；萬一移錯會由下一則「在車上」加回；卸下通知比「在車上」晚到時不搶先；單人、還沒進世界、出錯。
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local SOURCES = { fix = S.readFile((S.SERVER_FIXES:gsub("server", "client")) .. "MDFX_TrailerAnimalList.lua") }

local function arrayList(n)
    local l = { n = n or {} }
    function l:size() return #self.n end
    function l:get(i) return assert(self.n[i + 1], "index out of bounds") end
    function l:addAll(o) for _, v in ipairs(o.n) do table.insert(self.n, v) end end
    function l:clear() self.n = {} end
    function l:remove(o)
        for i, v in ipairs(self.n) do if v == o then table.remove(self.n, i) return true end end
        return false
    end
    return l
end

local function runSuite(srcs, check)
    local now, registry, cars, players, ticks, client, cell, cleared

    local function newAnimal(id, size)
        local a = { id = id, size = size, world = false }
        function a:getOnlineID() return self.id end
        function a:getVehicle() return self.vehicle end
        function a:setVehicle(v) self.vehicle = v cleared = cleared + 1 end
        function a:getAnimalTrailerSize() return self.size end
        function a:isExistInTheWorld() return self.world end
        registry[id] = a
        return a
    end
    local function newCar()
        local v = { animals = arrayList(), total = 0 }
        function v:getAnimals() return self.animals end
        function v:setCurrentTotalAnimalSize(n) self.total = n end
        function v:add(a) -- 收到「在車上」而牠不在任何車上，或裝上車
            table.insert(self.animals.n, a)
            a.vehicle, a.world = self, false
            self.total = 0
            for _, o in ipairs(self.animals.n) do self.total = self.total + o.size end
        end
        cars[#cars + 1] = v
        return v
    end
    local function inTrailer(v, id) local a = registry[id] if not a.vehicle then v:add(a) end end
    local function unload(v, id, grab) -- 卸下或抓取的通知：名單裡有才做
        local a = registry[id]
        if not v.animals:remove(a) then return false end
        v.total = v.total - a.size
        local new = newAnimal(id, a.size)
        new.world = not grab
        return true, new
    end
    local function hold(a) return { _class = "AnimalInventoryItem", getAnimal = function() return a end } end
    local function newPlayer(item)
        local p = { item = item, getPrimaryHandItem = function(self) return self.item end }
        players[#players + 1] = p
        return p
    end

    local function start()
        now, registry, cars, players, ticks, client, cleared = 1000000, {}, {}, {}, {}, true, 0
        cell = { getVehicles = function() return arrayList(cars) end }
        S.reset({ server = false })
        isClient = function() return client end
        Events.OnTick = { Add = function(fn) ticks[#ticks + 1] = fn end }
        getTimestampMs = function() return now end
        getCell = function() return cell end
        getOnlinePlayers = function() return arrayList(players) end
        getAnimal = function(id) return registry[id] end
        ArrayList = { new = function() return arrayList() end }
        assert(load(srcs.fix, "=MDFX_TrailerAnimalList.lua"))()
        newPlayer(nil)
        local v = newCar()
        for i = 1, 3 do v:add(newAnimal(100 + i, i * 10)) end
        return v
    end
    local function step(ms)
        now = now + ms
        local ok, why = true, nil
        for _, fn in ipairs(ticks) do
            local good, err = pcall(fn)
            if not good then ok, why = false, err end
        end
        return ok, why
    end
    local function seconds(n) local ok = true for _ = 1, n do ok = step(1000) and ok end return ok end
    local function ids(v) local t = {} for _, a in ipairs(v.animals.n) do t[#t + 1] = a.id end return table.concat(t, " ") end
    local function dump() return table.concat(S.prints, " | ") end

    -- 1 卸下後「在車上」晚到，之後「在地上」放回世界
    local function ghost()
        local v = start()
        unload(v, 102)
        inTrailer(v, 102)
        registry[102].world = true
        return v, registry[102]
    end
    local v, a = ghost()
    check("1 原版：多一頭、空間少一份", ids(v) == "101 103 102" and v.total == 60)
    step(1000)
    check("1 第一次看到先不動", ids(v) == "101 103 102" and v.total == 60)
    step(999)
    check("1 還沒滿 1 秒不再看", ids(v) == "101 103 102")
    step(1)
    check("1 第二次還在才移除，空間照剩下的算", ids(v) == "101 103" and v.total == 40, ids(v) .. " " .. v.total)
    check("1 牠不再算在車上、還站在地上", a.vehicle == nil and a.world == true)
    check("1 印一行", #S.prints == 1 and S.printed("removed it"), dump())
    unload(v, 103)
    inTrailer(v, 103)
    registry[103].world = true
    seconds(2)
    check("1 下一頭照樣移除，不再印", ids(v) == "101" and v.total == 10 and #S.prints == 1, dump())

    -- 2 其他「同時在別處」的樣子
    v = start()
    unload(v, 102, true)
    players[2] = nil
    newPlayer(hold(registry[102]))
    inTrailer(v, 102)
    seconds(2)
    check("2 抓在別的玩家手上", ids(v) == "101 103" and v.total == 40, ids(v))
    v = start()
    newAnimal(102, 20)
    seconds(2)
    check("2 編號已經換成另一個物件", ids(v) == "101 103" and v.total == 40, ids(v))
    v, a = ghost()
    table.insert(v.animals.n, a)
    seconds(2)
    check("2 同一頭在名單裡兩次：一起清掉", ids(v) == "101 103" and v.total == 40, ids(v))
    v, a = ghost()
    local other = newCar()
    a.vehicle = other
    seconds(2)
    check("2 牠算在另一台車上：只從這台的名單拿掉", ids(v) == "101 103" and a.vehicle == other)
    v = start()
    local second = newCar()
    second:add(newAnimal(201, 5))
    second.animals.n[1].world = true
    v.animals.n[1].world = true
    seconds(2)
    check("2 兩台車各一頭：都處理", ids(v) == "102 103" and ids(second) == "" and second.total == 0)

    -- 3 不該動
    v = start()
    newPlayer({ _class = "HandWeapon" })
    newPlayer(hold(newAnimal(301, 5)))
    registry[103] = nil
    seconds(5)
    check("3 正常在車上、別人拿別的、編號查不到：不動、不印", ids(v) == "101 102 103" and v.total == 60 and #S.prints == 0 and cleared == 0, dump())
    v = ghost()
    step(1000)
    registry[102].world = false
    step(1000)
    registry[102].world = true
    step(1000)
    check("3 中間正常過一次：重新算", ids(v) == "101 103 102")
    step(1000)
    check("3 之後連續兩次才移除", ids(v) == "101 103")
    v = start()
    registry[102].world = true -- 裝上車之後才晚到的「在地上」
    seconds(2)
    inTrailer(v, 102)
    check("3 萬一移錯：下一則「在車上」加回，地上那份一起收掉", ids(v) == "101 103 102" and v.total == 60 and registry[102].world == false)
    seconds(3)
    check("3 加回後不再動", ids(v) == "101 103 102" and v.total == 60)
    v = start()
    seconds(3)
    local done = unload(v, 102, true)
    check("3 卸下通知還沒到：牠還在名單裡，通知照原版處理", done == true and ids(v) == "101 103")

    v = ghost()
    step(1000)
    cars = {}
    seconds(2)
    check("3 車已經不在附近：不再看牠", ids(v) == "101 103 102")

    -- 4 什麼時候不做
    v = ghost()
    client = false
    check("4 單人：不做", seconds(3) and ids(v) == "101 103 102")
    v = ghost()
    local world = cell
    cell = nil
    check("4 還沒進世界：不炸、不做", seconds(3) and ids(v) == "101 103 102" and #S.prints == 0, dump())
    cell = world
    seconds(2)
    check("4 進世界後照常", ids(v) == "101 103")
    v = ghost()
    local real = getOnlinePlayers
    getOnlinePlayers = function() error("boom") end
    check("4 出錯：不外洩、印原因", step(1000) and S.printed("turned itself off") and S.printed("boom"), dump())
    getOnlinePlayers = real
    seconds(3)
    check("4 出錯後停用，照原版", ids(v) == "101 103 102" and #S.prints == 1, dump())
end

local MUTANTS = {
    { name = "不載入修正", file = "fix", whole = true },
    { name = "第一次就移除", file = "fix", from = "if suspects[animal] then", to = "if true then" },
    { name = "永遠不移除", file = "fix", from = "if suspects[animal] then", to = "if false then" },
    { name = "不記可疑的", file = "fix", from = "else found[animal] = true end", to = "end" },
    { name = "可疑的一直記著", file = "fix", from = "suspects = found", to = "for k in pairs(found) do suspects[k] = true end" },
    { name = "每一幀都看", file = "fix", from = "if now < nextAt or not cell then return end", to = "if not cell then return end" },
    { name = "不查有沒有世界", file = "fix", from = "if now < nextAt or not cell then return end", to = "if now < nextAt then return end" },
    { name = "不看在不在地上", file = "fix", from = "if animal:isExistInTheWorld() then return true end", to = "" },
    { name = "不看手上", file = "fix", from = "held[id] or ", to = "" },
    { name = "不看編號換人", file = "fix", from = " or current ~= nil and current ~= animal", to = "" },
    { name = "編號查不到也算", file = "fix", from = "current ~= nil and ", to = "" },
    { name = "不認手上是不是動物", file = "fix", from = ' and instanceof(item, "AnimalInventoryItem")', to = "" },
    { name = "不查空手", file = "fix", from = "if item and instanceof(item", to = "if item._class and instanceof(item" },
    { name = "只看第一位玩家", file = "fix", from = "for i = 0, players:size() - 1 do", to = "for i = 0, 0 do" },
    { name = "不移除", file = "fix", from = "    animals:remove(animal)\n", to = "" },
    { name = "不清車", file = "fix", from = "if animal:getVehicle() == vehicle then animal:setVehicle(nil) end", to = "" },
    { name = "在別台車上也清", file = "fix", from = "if animal:getVehicle() == vehicle then animal:setVehicle(nil) end", to = "animal:setVehicle(nil)" },
    { name = "不重算空間", file = "fix", from = "    vehicle:setCurrentTotalAnimalSize(size)\n", to = "" },
    { name = "空間少算一頭", file = "fix", from = "for i = 0, animals:size() - 1 do size", to = "for i = 1, animals:size() - 1 do size" },
    { name = "由前往後清", file = "fix", from = "for j = animals:size() - 1, 0, -1 do", to = "for j = 0, animals:size() - 1 do" },
    { name = "只看第一台車", file = "fix", from = "for i = 0, list:size() - 1 do", to = "for i = 0, 0 do" },
    { name = "車的清單不清空", file = "fix", from = "    list:clear()\n", to = "" },
    { name = "單人也做", file = "fix", from = "if disabled or not isClient() then return end", to = "if disabled then return end" },
    { name = "出錯後不停用", file = "fix", from = "        disabled = true\n", to = "" },
    { name = "不包 pcall", file = "fix", from = "local ok, why = pcall(scan, cell)", to = "local ok, why = true, scan(cell)" },
    { name = "出錯不印", file = "fix", from = 'MDFX_Guard.warnOnce(NAME .. ":error"', to = 'local _ = (function() end)(NAME .. ":error"' },
    { name = "移除不印", file = "fix", from = "MDFX_Guard.warnOnce(NAME, NAME", to = "local _ = (function() end)(NAME, NAME" },
}

S.runMain(runSuite, SOURCES, MUTANTS)
