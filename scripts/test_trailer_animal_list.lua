-- MDFX_TrailerAnimalList 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_trailer_animal_list.lua [--mutants]
--
-- 玩家端的車、動物、編號登記與手上物品照 Java 的形狀模擬，收封包的順序照原版擺：卸下（AnimalCommandPacket.java:303-325）、
-- 抓取（:330-347）、晚到的「在車上」（NetworkPlayerAI.java:492-494）、「在地上」（:502-514）、裝上車（BaseVehicle.java:10742-10770）。
-- 驗證：沒有修正時多一頭；修正後下一次檢查移除、空間對、地上的不動；抓在手上、晚一點才到、同一頭重複、別台車；
-- 正常在車上的、剛裝上車又被晚到的「在地上」放回世界的、手上只有同編號副本的都不動，接著的抓取照常拿到；
-- 單人、還沒進世界、電腦時間往回調、出錯。
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local SOURCES = { fix = S.readFile((S.SERVER_FIXES:gsub("server", "client")) .. "MDFX_TrailerAnimalList.lua") }

local function arrayList(n)
    local l = { n = n or {} }
    function l:size() return #self.n end
    function l:get(i) return assert(self.n[i + 1], "index out of bounds") end
    function l:addAll(o) for _, v in ipairs(o.n) do table.insert(self.n, v) end end
    function l:clear() self.n = {} end
    function l:contains(o) for _, v in ipairs(self.n) do if v == o then return true end end return false end
    function l:remove(o)
        for i, v in ipairs(self.n) do if v == o then table.remove(self.n, i) return true end end
        return false
    end
    return l
end

local function runSuite(srcs, check)
    local now, registry, cars, players, ticks, client, cell, cleared, lists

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
    local function onGround(id) registry[id].world = true end -- 「在地上」：不看牠在不在車上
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
        lists = 0
        ArrayList = { new = function() lists = lists + 1 return arrayList() end }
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
    local function looks(n) local ok = true for _ = 1, n do ok = step(250) and ok end return ok end
    local function ids(v) local t = {} for _, a in ipairs(v.animals.n) do t[#t + 1] = a.id end return table.concat(t, " ") end
    local function dump() return table.concat(S.prints, " | ") end

    -- 1 卸下後「在車上」晚到，之後「在地上」放回世界
    local function ghost()
        local v = start()
        looks(1)
        unload(v, 102)
        inTrailer(v, 102)
        onGround(102)
        return v, registry[102]
    end
    local v, a = ghost()
    check("1 原版：多一頭、空間少一份", ids(v) == "101 103 102" and v.total == 60)
    step(249)
    check("1 還沒滿 0.25 秒不看", ids(v) == "101 103 102")
    step(1)
    check("1 看到就移除，空間照剩下的算", ids(v) == "101 103" and v.total == 40, ids(v) .. " " .. v.total)
    check("1 牠不再算在車上、還站在地上", a.vehicle == nil and a.world == true)
    check("1 印一行", #S.prints == 1 and S.printed("removed it"), dump())
    inTrailer(v, 102)
    onGround(102)
    looks(1)
    check("1 又來一則晚到的：再移除一次", ids(v) == "101 103" and v.total == 40, ids(v))
    unload(v, 103)
    inTrailer(v, 103)
    onGround(103)
    looks(1)
    check("1 下一頭照樣移除，不再印", ids(v) == "101" and v.total == 10 and #S.prints == 1, dump())

    -- 2 其他多出來的樣子
    v = start()
    looks(1)
    unload(v, 102, true)
    newPlayer(hold({ getOnlineID = function() return 102 end })) -- 旁觀的電腦：手上是同編號的另一份
    inTrailer(v, 102)
    looks(1)
    check("2 抓在別的玩家手上", ids(v) == "101 103" and v.total == 40, ids(v))
    v = start()
    looks(1)
    unload(v, 102)
    onGround(102)
    looks(4)
    inTrailer(v, 102)
    onGround(102)
    looks(1)
    check("2 卸下後約 1 秒才到的也移除", ids(v) == "101 103", ids(v))
    v = start()
    looks(1)
    unload(v, 102)
    inTrailer(v, 102)
    looks(12)
    check("2 還沒有別處的樣子：先不動", ids(v) == "101 103 102")
    onGround(102)
    looks(1)
    check("2 晚一點才出現在地上也移除", ids(v) == "101 103")
    v, a = ghost()
    table.insert(v.animals.n, a)
    looks(1)
    check("2 同一頭在名單裡兩次：一起清掉", ids(v) == "101 103" and v.total == 40, ids(v))
    v, a = ghost()
    local other = newCar()
    a.vehicle = other
    looks(1)
    check("2 牠算在另一台車上：只從這台的名單拿掉", ids(v) == "101 103" and a.vehicle == other)
    v = start()
    local second = newCar()
    second:add(newAnimal(201, 5))
    looks(1)
    unload(second, 201)
    inTrailer(second, 201)
    onGround(201)
    unload(v, 101)
    inTrailer(v, 101)
    onGround(101)
    looks(1)
    check("2 兩台車各一頭：都處理", ids(v) == "102 103" and ids(second) == "" and second.total == 0, ids(v) .. "/" .. ids(second))

    -- 3 不該動
    v = start()
    newPlayer({ _class = "HandWeapon" })
    newPlayer({ _class = "AnimalInventoryItem", getAnimal = function() end }) -- 指令生出來、裡面沒有動物的
    newPlayer(hold(newAnimal(301, 5)))
    looks(20)
    check("3 正常在車上：不動、不印", ids(v) == "101 102 103" and v.total == 60 and #S.prints == 0 and cleared == 0, dump())
    unload(v, 102)
    inTrailer(v, 102)
    looks(1)
    check("3 手上是武器或沒有動物的物品：不出錯", ids(v) == "101 103 102" and #S.prints == 0, dump())

    v = start() -- 從地上裝上車，舊的「在地上」才到，中間又收到一次「在車上」，接著抓取
    looks(1)
    v:add(newAnimal(104, 5))
    onGround(104)
    looks(2)
    inTrailer(v, 104)
    looks(6)
    check("3 剛裝上車又被放回地上的：不動，抓取照原版拿到", ids(v) == "101 102 103 104" and unload(v, 104, true) == true)
    v = start() -- 卸下再裝回同一台，舊的「在地上」才到
    looks(1)
    unload(v, 102)
    onGround(102)
    step(200)
    looks(6)
    step(160)
    v:add(registry[102])
    onGround(102)
    looks(6)
    check("3 卸下 1.6 秒後裝回：不動，再抓取照原版拿到", ids(v) == "101 103 102" and v.total == 60 and unload(v, 102, true) == true, ids(v))
    v, a = ghost() -- 多出來的先移除，再裝回
    looks(7)
    v:add(a)
    onGround(102)
    looks(4)
    check("3 移除過的再裝回也不動", ids(v) == "101 103 102" and a.vehicle == v, ids(v))
    v = start() -- 旁觀的電腦：別人從手上裝回車，手上那份還沒清
    looks(1)
    unload(v, 102, true)
    newPlayer(hold({ getOnlineID = function() return 102 end }))
    looks(7)
    v:add(registry[102])
    looks(4)
    check("3 手上只剩同編號副本：不動", ids(v) == "101 103 102" and cleared == 0 and #S.prints == 0, ids(v))
    v = start() -- 旁觀的電腦：手上的先到，抓取的通知後到
    looks(1)
    newPlayer(hold({ getOnlineID = function() return 102 end }))
    looks(4)
    check("3 抓取的通知還沒到：名單裡還有牠，通知照原版處理", ids(v) == "101 102 103" and unload(v, 102, true) == true)
    v = start() -- 伺服器重送一份，舊物件還在名單裡
    looks(1)
    table.insert(v.animals.n, newAnimal(102, 20))
    onGround(102)
    looks(4)
    check("3 原本那個還在名單裡：不算卸下過", #v.animals.n == 4 and cleared == 0)
    v = ghost()
    local gone = cars
    cars = {}
    looks(1)
    cars = gone
    looks(4)
    check("3 車離開過附近：重新記，不動", ids(v) == "101 103 102")

    -- 4 什麼時候不做
    v = ghost()
    client = false
    check("4 單人：不做", looks(3) and ids(v) == "101 103 102")
    v = ghost()
    local world = cell
    cell = nil
    check("4 還沒進世界：不炸、不做", looks(3) and ids(v) == "101 103 102" and #S.prints == 0, dump())
    cell = world
    looks(1)
    check("4 進世界後照常", ids(v) == "101 103")
    v = ghost()
    step(-3600000)
    check("4 電腦時間往回調：照常", ids(v) == "101 103")
    check("4 清單只建一份", lists == 1, lists)
    v = ghost()
    registry[102].world = false
    local real = getOnlinePlayers
    getOnlinePlayers = function() error("boom") end
    check("4 出錯：不外洩、印原因", looks(1) and S.printed("turned itself off") and S.printed("boom"), dump())
    getOnlinePlayers = real
    registry[102].world = true
    looks(3)
    check("4 出錯後停用，照原版", ids(v) == "101 103 102" and #S.prints == 1, dump())
end

local MUTANTS = {
    { name = "不載入修正", file = "fix", whole = true },
    { name = "不看是不是剛卸下過", file = "fix", from = "if entry.back and (", to = "if (" },
    { name = "第一次看到就算卸下過", file = "fix", from = "back = entry ~= nil and not", to = "back = entry == nil or not" },
    { name = "永遠不算卸下過", file = "fix", from = "back = entry ~= nil and not animals:contains(entry.animal)", to = "back = false" },
    { name = "不看原本那個還在不在", file = "fix", from = "entry ~= nil and not animals:contains(entry.animal)", to = "entry ~= nil" },
    { name = "不認換了物件", file = "fix", from = "if not entry or entry.animal ~= animal then", to = "if not entry then" },
    { name = "卸下過的一直記著", file = "fix", from = "if scans - entry.at <= GAP then entries[id] = entry end", to = "entries[id] = entry" },
    { name = "離開名單就忘記", file = "fix", from = "if scans - entry.at <= GAP then entries[id] = entry end", to = "if animals:contains(entry.animal) then entries[id] = entry end" },
    { name = "記太久", file = "fix", from = "local GAP = 6", to = "local GAP = 7" },
    { name = "記太短", file = "fix", from = "local GAP = 6", to = "local GAP = 4" },
    { name = "不更新看到的時間", file = "fix", from = "        entry.at = scans\n", to = "        entry.at = entry.at or scans\n" },
    { name = "不數次數", file = "fix", from = "    scans = scans + 1\n", to = "" },
    { name = "每一幀都看", file = "fix", from = "if math.abs(now - lastAt) < EVERY or not cell then return end", to = "if not cell then return end" },
    { name = "不查有沒有世界", file = "fix", from = "if math.abs(now - lastAt) < EVERY or not cell then return end", to = "if math.abs(now - lastAt) < EVERY then return end" },
    { name = "時間往回調就停住", file = "fix", from = "math.abs(now - lastAt)", to = "(now - lastAt)" },
    { name = "不看在不在地上", file = "fix", from = "(animal:isExistInTheWorld() or heldIds()[id])", to = "heldIds()[id]" },
    { name = "不看手上", file = "fix", from = "(animal:isExistInTheWorld() or heldIds()[id])", to = "animal:isExistInTheWorld()" },
    { name = "卸下過就移除", file = "fix", from = "if entry.back and (animal:isExistInTheWorld() or heldIds()[id]) then", to = "if entry.back then" },
    { name = "不認手上是不是動物", file = "fix", from = 'instanceof(item, "AnimalInventoryItem") and ', to = "" },
    { name = "不查空手", file = "fix", from = "local animal = item and instanceof(item", to = "local animal = item._class and instanceof(item" },
    { name = "不查物品裡有沒有動物", file = "fix", from = "if animal then held[", to = "if item then held[" },
    { name = "只看第一位玩家", file = "fix", from = "for i = 0, players:size() - 1 do", to = "for i = 0, 0 do" },
    { name = "不移除", file = "fix", from = "    animals:remove(animal)\n", to = "" },
    { name = "不清車", file = "fix", from = "if animal:getVehicle() == vehicle then animal:setVehicle(nil) end", to = "" },
    { name = "在別台車上也清", file = "fix", from = "if animal:getVehicle() == vehicle then animal:setVehicle(nil) end", to = "animal:setVehicle(nil)" },
    { name = "不重算空間", file = "fix", from = "    vehicle:setCurrentTotalAnimalSize(size)\n", to = "" },
    { name = "空間少算一頭", file = "fix", from = "for i = 0, animals:size() - 1 do size", to = "for i = 1, animals:size() - 1 do size" },
    { name = "由前往後清", file = "fix", from = "for i = animals:size() - 1, 0, -1 do", to = "for i = 0, animals:size() - 1 do" },
    { name = "只看第一台車", file = "fix", from = "for i = 0, list:size() - 1 do", to = "for i = 0, 0 do" },
    { name = "車的清單不清空", file = "fix", from = "    list:clear()\n", to = "" },
    { name = "每次都建清單", file = "fix", from = "list = list or ArrayList.new()", to = "list = ArrayList.new()" },
    { name = "單人也做", file = "fix", from = "if disabled or not isClient() then return end", to = "if disabled then return end" },
    { name = "出錯後不停用", file = "fix", from = "disabled, seen, list = true, nil, nil", to = "" },
    { name = "不包 pcall", file = "fix", from = "local ok, why = pcall(scan, cell)", to = "local ok, why = true, scan(cell)" },
    { name = "出錯不印", file = "fix", from = 'MDFX_Guard.warnOnce(NAME .. ":error"', to = 'local _ = (function() end)(NAME .. ":error"' },
    { name = "移除不印", file = "fix", from = "MDFX_Guard.warnOnce(NAME, NAME", to = "local _ = (function() end)(NAME, NAME" },
}

S.runMain(runSuite, SOURCES, MUTANTS)
