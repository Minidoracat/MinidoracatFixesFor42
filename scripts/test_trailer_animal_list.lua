-- MDFX_TrailerAnimalList 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_trailer_animal_list.lua [--mutants]
--
-- 玩家端的車、動物、編號登記照 Java 的形狀模擬，收封包的結果照原版：卸下（AnimalCommandPacket.java:303-325）、
-- 抓取（:330-347）、從地上裝車（:296-301，名單裡有就不加）、從手上裝車（:280-292，不查、直接加）、
-- 「在車上」（NetworkPlayerAI.java:492-494，不在任何車上才加，不查名單）、「在地上」（:502-514）。
-- 伺服器每秒照自己的紀錄送一次「在車上」或「在地上」。
-- 驗證：沒有修正時多一頭；修正後等伺服器滿 4 秒沒說牠在車上才移除、空間對；抓取後放進雞舍、裝到別台車、裝回同一台都只留對的；
-- 真的又裝回車上的，不管在哪一次檢查之間抓取或卸下都拿得到、不留多的；電腦卡住、伺服器卡住；沒換過物件的完全不碰；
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
    function l:remove(o)
        for i, v in ipairs(self.n) do if v == o then table.remove(self.n, i) return true end end
        return false
    end
    return l
end

local function runSuite(srcs, check)
    local now, registry, cars, truth, ticks, client, cell, cleared, lists, silent

    local function newAnimal(id, size)
        local a = { id = id, size = size, world = false, dead = false }
        function a:getOnlineID() return self.id end
        function a:getVehicle() return self.vehicle end
        function a:setVehicle(v) self.vehicle = v cleared = cleared + 1 end
        function a:getAnimalTrailerSize() return self.size end
        function a:isDead() return self.dead end
        registry[id] = a
        return a
    end
    local function newCar()
        local v = { animals = arrayList(), total = 0 }
        function v:getAnimals() return self.animals end
        function v:setCurrentTotalAnimalSize(n) self.total = n end
        function v:add(a) -- addAnimalInTrailer：不查名單裡有沒有
            table.insert(self.animals.n, a)
            a.vehicle, a.world = self, false
            self.total = 0
            for _, o in ipairs(self.animals.n) do self.total = self.total + o.size end
        end
        cars[#cars + 1] = v
        return v
    end
    local function inTrailer(v, id) local a = registry[id] if not a.vehicle then v:add(a) end end
    local function onGround(id) registry[id].world = true end
    local function take(v, id, grab) -- 卸下或抓取的通知：名單裡有才做
        local a = registry[id]
        truth[id] = grab and "hand" or "ground"
        if not v.animals:remove(a) then return false end
        v.total = v.total - a.size
        local new = newAnimal(id, a.size)
        new.world = not grab
        return true
    end
    local function load1(v, id) -- 從地上裝車
        truth[id] = v
        for _, o in ipairs(v.animals.n) do if o == registry[id] then return end end
        v:add(registry[id])
    end
    local function loadHand(v, id) -- 從手上裝車
        truth[id] = v
        v:add(registry[id])
    end

    local function start()
        now, registry, cars, truth, ticks, client, cleared, lists, silent = 1000000, {}, {}, {}, {}, true, 0, 0, false
        cell = { getVehicles = function() return arrayList(cars) end }
        S.reset({ server = false })
        isClient = function() return client end
        Events.OnTick = { Add = function(fn) ticks[#ticks + 1] = fn end }
        getTimestampMs = function() return now end
        getCell = function() return cell end
        getAnimal = function(id) return registry[id] end
        ArrayList = { new = function() lists = lists + 1 return arrayList() end }
        assert(load(srcs.fix, "=MDFX_TrailerAnimalList.lua"))()
        local v = newCar()
        for i = 1, 3 do v:add(newAnimal(100 + i, i * 10)) truth[100 + i] = v end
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
    local beat = 0
    local function looks(n) -- 看 n 次；每 4 次（1 秒）伺服器送一輪
        local ok = true
        for _ = 1, n do
            beat = beat + 1
            if beat % 4 == 0 and not silent then
                for id, where in pairs(truth) do
                    if not registry[id].dead then
                        if type(where) == "table" then inTrailer(where, id) elseif where == "ground" then onGround(id) end
                    end
                end
            end
            ok = step(250) and ok
        end
        return ok
    end
    local function ids(v) local r = {} for _, a in ipairs(v.animals.n) do r[#r + 1] = a.id end table.sort(r) return table.concat(r, " ") end
    local function dump() return table.concat(S.prints, " | ") end

    -- 1 卸下後「在車上」晚到，之後「在地上」放回世界
    local function ghost(grab)
        local v = start()
        looks(1)
        take(v, 102, grab)
        inTrailer(v, 102)
        if not grab then onGround(102) end
        return v, registry[102]
    end
    local v, a = ghost()
    check("1 原版：多一頭、空間少一份", ids(v) == "101 102 103" and v.total == 60)
    looks(20)
    check("1 還沒等滿：名單不動", ids(v) == "101 102 103" and v.total == 60, ids(v) .. " " .. v.total)
    step(249)
    check("1 還沒滿 0.25 秒不看", ids(v) == "101 102 103")
    step(1)
    check("1 伺服器一直沒說牠在車上：移除，空間照剩下的算", ids(v) == "101 103" and v.total == 40, ids(v) .. " " .. v.total)
    check("1 牠不再算在車上、還站在地上", a.vehicle == nil and a.world == true)
    check("1 印一行", #S.prints == 1 and S.printed("removed it"), dump())
    inTrailer(v, 102)
    looks(21)
    check("1 又來一則晚到的：再等一輪後移除", ids(v) == "101 103" and v.total == 40, ids(v))
    take(v, 103)
    inTrailer(v, 103)
    looks(21)
    check("1 下一頭照樣移除，不再印", ids(v) == "101" and v.total == 10 and #S.prints == 1, dump())
    v = ghost()
    looks(3)
    registry[102].vehicle = nil
    inTrailer(v, 102)
    looks(21)
    check("1 第一秒內又來一則：一起清掉", ids(v) == "101 103" and v.total == 40, ids(v))

    -- 2 其他多出來的樣子
    v = ghost(true)
    looks(21)
    check("2 抓在手上", ids(v) == "101 103" and v.total == 40, ids(v))
    v = start()
    looks(1)
    take(v, 102)
    onGround(102)
    looks(12)
    inTrailer(v, 102)
    looks(21)
    check("2 卸下後 3 秒才到的也移除", ids(v) == "101 103", ids(v))
    v, a = ghost(true)
    a.vehicle = v
    truth[102] = "hutch"
    looks(21)
    check("2 抓起後馬上放進雞舍", ids(v) == "101 103" and v.total == 40, ids(v))
    for _, k in ipairs({ 0, 3, 9 }) do
        v, a = ghost(true)
        local other = newCar()
        looks(k)
        loadHand(other, 102)
        looks(30)
        check("2 抓起後裝到別台車（" .. k .. "）：只留那台的", ids(v) == "101 103" and v.total == 40 and ids(other) == "102"
            and other.total == 20 and a.vehicle == other, ids(v) .. "/" .. ids(other))
        v, a = ghost(true)
        looks(k)
        loadHand(v, 102)
        looks(30)
        check("2 抓起後裝回同一台（" .. k .. "）：只留一筆", ids(v) == "101 102 103" and v.total == 60 and a.vehicle == v, ids(v))
    end
    v = start()
    local second = newCar()
    second:add(newAnimal(201, 5))
    truth[201] = second
    looks(1)
    take(second, 201)
    inTrailer(second, 201)
    take(v, 101)
    inTrailer(v, 101)
    looks(21)
    check("2 兩台車各一頭：都處理", ids(v) == "102 103" and ids(second) == "" and second.total == 0, ids(v) .. "/" .. ids(second))
    v = ghost()
    take(v, 101)
    inTrailer(v, 101)
    looks(21)
    check("2 同一台兩頭一起：都處理", ids(v) == "103" and v.total == 30 and #S.prints == 1, ids(v) .. dump())
    v, a = ghost(true)
    local there = newCar()
    loadHand(there, 102)
    silent = true
    looks(6)
    check("2 已經在別台車上：不清牠的車", a.vehicle == there)
    v = start()
    looks(1)
    v:add(newAnimal(102, 20))
    looks(1)
    check("2 伺服器重送一份、舊物件還在名單裡：拿掉舊的", ids(v) == "101 102 103" and v.total == 60 and v.animals.n[3] == registry[102], ids(v))

    -- 3 真的又裝回車上：任何時候抓取、卸下都拿得到，也不留多的
    local function always(name, before, grab)
        local failed
        for k = 0, 40 do
            local car = start()
            looks(1)
            before(car)
            looks(k)
            local got = take(car, 102, grab)
            looks(30)
            if not got or ids(car) ~= "101 103" or car.total ~= 40 then failed = (failed or "") .. k .. "(" .. tostring(got) .. "," .. ids(car) .. ") " end
        end
        check("3 " .. name .. (grab and "：隨時抓得到" or "：隨時卸得下"), not failed, failed)
    end
    for _, grab in ipairs({ true, false }) do
        always("卸下 1.6 秒後裝回，舊的「在地上」才到", function(car)
            take(car, 102)
            looks(7)
            load1(car, 102)
            onGround(102)
        end, grab)
        always("多出來的還在就裝回", function(car)
            take(car, 102)
            inTrailer(car, 102)
            onGround(102)
            looks(7)
            load1(car, 102)
        end, grab)
        always("電腦卡住，卸下和裝回一次收完", function(car)
            take(car, 102)
            load1(car, 102)
            onGround(102)
            step(1800)
        end, grab)
        always("抓起、多出來、從手上裝回", function(car)
            take(car, 102, true)
            inTrailer(car, 102)
            looks(5)
            loadHand(car, 102)
        end, grab)
    end
    v = start()
    looks(1)
    take(v, 102)
    looks(7)
    load1(v, 102)
    onGround(102)
    looks(40)
    check("3 裝回後又被放回地上的：最後只在車上、一筆、不印", ids(v) == "101 102 103" and v.total == 60 and registry[102].world == false
        and registry[102].vehicle == v and #S.prints == 0, ids(v) .. " " .. v.total .. dump())
    cleared = 0
    looks(40)
    check("3 伺服器說過就不再問", cleared == 0 and ids(v) == "101 102 103")
    v = start()
    looks(1)
    take(v, 102)
    looks(7)
    load1(v, 102)
    silent = true
    looks(30)
    silent = false
    looks(5)
    check("3 伺服器卡住 7 秒：之後照原版補回", ids(v) == "101 102 103" and v.total == 60 and registry[102].vehicle == v, ids(v))

    -- 4 不該動
    v = start()
    onGround(103)
    registry[101].dead = true
    registry[999] = nil
    looks(60)
    check("4 沒換過物件的：不問、不動、不印", ids(v) == "101 102 103" and v.total == 60 and #S.prints == 0 and cleared == 0, dump())
    registry[103] = nil
    truth[103] = nil
    looks(4)
    check("4 編號查不到：不動", ids(v) == "101 102 103")
    v = ghost()
    registry[102].dead = true
    looks(40)
    check("4 已經死掉的：不動", ids(v) == "101 102 103" and cleared == 0)
    v = ghost()
    local gone = cars
    cars = {}
    looks(1)
    cars = gone
    looks(40)
    check("4 車離開過附近：重新記，不動", ids(v) == "101 102 103")

    -- 5 什麼時候不做
    v = ghost()
    client = false
    check("5 單人：不做", looks(40) and ids(v) == "101 102 103")
    v = ghost()
    local world = cell
    cell = nil
    check("5 還沒進世界：不炸、不做", looks(40) and ids(v) == "101 102 103" and #S.prints == 0, dump())
    cell = world
    looks(21)
    check("5 進世界後照常", ids(v) == "101 103")
    v = ghost()
    step(-3600000)
    looks(20)
    check("5 電腦時間往回調：照常", ids(v) == "101 103")
    check("5 清單只建一份", lists == 1, lists)
    v = ghost()
    local real = getAnimal
    getAnimal = function() error("boom") end
    check("5 出錯：不外洩、印原因", looks(1) and S.printed("turned itself off") and S.printed("boom"), dump())
    getAnimal = real
    looks(40)
    check("5 出錯後停用，照原版", ids(v) == "101 102 103" and #S.prints == 1, dump())
end

local MUTANTS = {
    { name = "不載入修正", file = "fix", whole = true },
    { name = "直接移除、不問伺服器", file = "fix", from = "if not entry.left or animal:isDead() then return false end", to = "if true then return entry.left ~= nil end" },
    { name = "第一次看到就問", file = "fix", from = "left = entry and WAIT + SETTLE", to = "left = WAIT + SETTLE" },
    { name = "永遠不問", file = "fix", from = "left = entry and WAIT + SETTLE", to = "left = nil" },
    { name = "不等封包到齊", file = "fix", from = "left = entry and WAIT + SETTLE", to = "left = entry and WAIT" },
    { name = "等太短", file = "fix", from = "local WAIT, SETTLE = 16, 4", to = "local WAIT, SETTLE = 2, 4" },
    { name = "不清車", file = "fix", from = "if entry.left == WAIT and here then animal:setVehicle(nil) end", to = "" },
    { name = "在別台車上也清", file = "fix", from = "if entry.left == WAIT and here then", to = "if entry.left == WAIT then" },
    { name = "伺服器說了也不算", file = "fix", from = "if entry.left < WAIT and here then", to = "if false then" },
    { name = "伺服器說了之後還一直問", file = "fix", from = "        entry.left = nil\n", to = "        entry.left = WAIT\n" },
    { name = "死掉的也處理", file = "fix", from = "if not entry.left or animal:isDead() then", to = "if not entry.left then" },
    { name = "不數次數", file = "fix", from = "    entry.left = entry.left - 1\n", to = "" },
    { name = "不拿掉舊物件", file = "fix", from = "current and current ~= animal or ", to = "" },
    { name = "編號查不到也拿掉", file = "fix", from = "current and current ~= animal or ", to = "current ~= animal or " },
    { name = "同一頭兩筆不拿掉", file = "fix", from = " or entry and entry.animal == animal and entry.at == scans", to = "" },
    { name = "不分這次和上次看到", file = "fix", from = " and entry.at == scans", to = "" },
    { name = "不記這次看過", file = "fix", from = "            entry.at = scans\n", to = "" },
    { name = "不認換了物件", file = "fix", from = "if not entry or entry.animal ~= animal then", to = "if not entry then" },
    { name = "移除後當成沒事", file = "fix", from = "                known[id] = {}\n", to = "                known[id] = nil\n" },
    { name = "不數第幾次", file = "fix", from = "    scans = scans + 1\n", to = "" },
    { name = "每一幀都看", file = "fix", from = "if math.abs(now - lastAt) < EVERY or not cell then return end", to = "if not cell then return end" },
    { name = "不查有沒有世界", file = "fix", from = "if math.abs(now - lastAt) < EVERY or not cell then return end", to = "if math.abs(now - lastAt) < EVERY then return end" },
    { name = "時間往回調就停住", file = "fix", from = "math.abs(now - lastAt)", to = "(now - lastAt)" },
    { name = "不移除", file = "fix", from = "    animals:remove(animal)\n", to = "" },
    { name = "不重算空間", file = "fix", from = "    vehicle:setCurrentTotalAnimalSize(size)\n", to = "" },
    { name = "空間少算一頭", file = "fix", from = "for i = 0, animals:size() - 1 do size", to = "for i = 1, animals:size() - 1 do size" },
    { name = "由前往後看", file = "fix", from = "for i = animals:size() - 1, 0, -1 do", to = "for i = 0, animals:size() - 1 do" },
    { name = "只看第一台車", file = "fix", from = "for i = 0, list:size() - 1 do", to = "for i = 0, 0 do" },
    { name = "不記得上次的車", file = "fix", from = "    seen = now\n", to = "" },
    { name = "車離開了還記著", file = "fix", from = "    seen = now\n", to = "    for k, v in pairs(now) do seen[k] = v end\n" },
    { name = "車的清單不清空", file = "fix", from = "    list:clear()\n", to = "" },
    { name = "每次都建清單", file = "fix", from = "list = list or ArrayList.new()", to = "list = ArrayList.new()" },
    { name = "單人也做", file = "fix", from = "if disabled or not isClient() then return end", to = "if disabled then return end" },
    { name = "出錯後不停用", file = "fix", from = "disabled, seen, list = true, nil, nil", to = "" },
    { name = "不包 pcall", file = "fix", from = "local ok, why = pcall(scan, cell)", to = "local ok, why = true, scan(cell)" },
    { name = "出錯不印", file = "fix", from = 'MDFX_Guard.warnOnce(NAME .. ":error"', to = 'local _ = (function() end)(NAME .. ":error"' },
    { name = "移除不印", file = "fix", from = "MDFX_Guard.warnOnce(NAME, NAME", to = "local _ = (function() end)(NAME, NAME" },
}

S.runMain(runSuite, SOURCES, MUTANTS)
