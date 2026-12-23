-- MDFX_TrailerAnimalWaterGuard 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_trailer_animal_water_guard.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/TimedActions/Animals/ISRemoveAnimalFromTrailer.lua（PZ_HOME 可改安裝目錄），
-- 卸下、抓取、送封包全部由原版 complete 做；車輛與格子照 Java 的形狀模擬。
-- 驗證：
--   * 對照組（不載補丁）：出口是水，原版照樣把動物從車上拿掉
--   * 出口是水：卸下、抓取、死掉的動物都不離開車子、不送封包、complete 回 false；isValid 回 false
--   * 出口不是水、格子沒載入、車是 nil：和原版一樣
--   * 原因每個動作只顯示一次（isValid 或 complete 先擋到的那次）；診斷一次開機一行
--   * 動作進行中出口變成水：下一次 isValid 就擋下；移回陸地後新的動作照常卸下
--   * 看出口拋錯：印一次、照原版；原函式的錯與回傳值原樣外洩
--   * 重複載入不疊 wrapper；後載 MOD 換掉其中一支後 OnGameBoot 復查；形狀不符印 NOT installed；除 marker 外不動既有成員
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint

local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"
local MARKER = "MDFX_trailerAnimalWaterGuard"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = {
    vanilla = readFile(PZ_HOME .. "/media/lua/shared/TimedActions/Animals/ISRemoveAnimalFromTrailer.lua"),
    fix = readFile((S.GUARD:gsub("MDFX_Guard", "MDFX_TrailerAnimalWaterGuard"))),
}

local W -- 這一輪送了什麼、顯示了什麼

local function newSquare(water)
    return { water = water, isWaterSquare = function(self) return self.water end, removeCorpse = function() end }
end

-- 拖車：exits＝各區的格子（nil＝沒載入）；removeAnimalFromTrailer 照 BaseVehicle.java:10772-10806（拿掉、死的轉成屍體）
local function newTrailer(exit)
    local v = { exit = exit, animals = {}, asked = {} }
    function v:getSquareForArea(id)
        self.asked[#self.asked + 1] = id
        return self.exit
    end
    function v:removeAnimalFromTrailer(animal)
        for i = 1, #self.animals do
            if self.animals[i] == animal then
                table.remove(self.animals, i)
                if animal.dead then
                    return { _class = "IsoDeadBody", getItem = function() return "corpse" end,
                        getSquare = function() return v.exit end, invalidateCorpse = function() end }
                end
                return { _class = "IsoAnimal", addToWorld = function() W.placed = W.placed + 1 end,
                    removeFromWorld = function() end, removeFromSquare = function() end, setSquare = function() end }
            end
        end
        return nil
    end
    function v:getScriptName() return "Base.Trailer_Livestock" end
    function v:getX() return 10087.4 end
    function v:getY() return 8262.6 end
    function v:getZ() return 0 end
    return v
end

local function newPlayer()
    local p = { _class = "IsoPlayer", bag = {} }
    function p:getInventory() return { AddItem = function(_, it) p.bag[#p.bag + 1] = it end } end
    function p:setPrimaryHandItem(it) self.primary = it end
    function p:setSecondaryHandItem(it) self.secondary = it end
    function p:isTimedActionInstant() return false end
    return p
end

local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if cond then
            if not quiet then realPrint("  PASS  " .. label) end
        else
            failures = failures + 1
            if not quiet then realPrint("  FAIL  " .. label .. (detail ~= nil and ("  — " .. tostring(detail)) or "")) end
        end
    end
    local function section(title)
        if not quiet then realPrint(title) end
    end

    local vanilla
    local function resetEnv(asServer)
        S.reset({ server = asServer })
        W = { placed = 0, sent = 0, halo = {} }
        require = function() end
        getText = function(key) return "<" .. key .. ">" end
        HaloTextHelper = { addBadText = function(p, text) W.halo[#W.halo + 1] = { p = p, text = text } end }
        instanceItem = function() return { setAnimal = function() end } end
        forceDropHeavyItems = function() end
        sendRemoveAnimalFromTrailer = function() W.sent = W.sent + 1 end
        sendRemoveAndGrabAnimalFromTrailer = function() W.sent = W.sent + 1 end
        ISBaseTimedAction = { stop = function() end, perform = function() end,
            new = function(cls, chr) return setmetatable({ character = chr }, cls) end }
        function ISBaseTimedAction:derive(type)
            local cls = { Type = type }
            cls.__index = cls
            return cls
        end
        ISRemoveAnimalFromTrailer = nil
        assert(load(srcs.vanilla, "=ISRemoveAnimalFromTrailer.lua"))()
        vanilla = { isValid = ISRemoveAnimalFromTrailer.isValid, complete = ISRemoveAnimalFromTrailer.complete }
        ISRemoveAnimalFromTrailer.someOtherMember = "keep"
    end
    local function loadFix()
        assert(load(srcs.fix, "=MDFX_TrailerAnimalWaterGuard.lua"))()
    end
    -- 車上放一頭動物，回動作、車、玩家
    local function action(exit, o)
        o = o or {}
        local v, p = newTrailer(exit), newPlayer()
        local animal = { dead = o.dead }
        v.animals[1] = animal
        return ISRemoveAnimalFromTrailer:new(p, v, animal, o.grab or false), v, p
    end
    local function diag() return S.printCount("the animal stays in the trailer") end
    local function dump() return table.concat(S.prints, " | ") end

    local CASES = { { "卸下", {} }, { "抓取", { grab = true } }, { "卸下死掉的", { dead = true } }, { "抓取死掉的", { grab = true, dead = true } } }

    -- 0 ───────────────────────────────────────────────────────────
    section("[0] 對照組：原版")
    resetEnv(true)
    for _, c in ipairs(CASES) do
        local a, v = action(newSquare(true), c[2])
        check("0 出口是水、" .. c[1] .. "：原版照樣拿掉", a:isValid() == true and a:complete() == true and #v.animals == 0)
    end

    -- 1 ───────────────────────────────────────────────────────────
    for _, side in ipairs({ { "伺服器", true }, { "玩家端／單人", false } }) do
        section("[1] 出口是水（" .. side[1] .. "）")
        for _, c in ipairs(CASES) do
            resetEnv(side[2])
            loadFix()
            local a, v, p = action(newSquare(true), c[2])
            local ok, ret = pcall(a.complete, a)
            check("1 " .. c[1] .. "：complete 回 false、動物還在車上、沒放到地上、沒進背包、沒送封包",
                ok and ret == false and #v.animals == 1 and W.placed == 0 and W.sent == 0 and #p.bag == 0 and p.primary == nil, ret)
            check("1 " .. c[1] .. "：complete 顯示一次原因、給動作的人看",
                #W.halo == 1 and W.halo[1].p == p and W.halo[1].text == "<IGUI_PlayerText_DoorBlocked> (<Fluid_Name_Water>)")
            check("1 " .. c[1] .. "：isValid 回 false、不再顯示", a:isValid() == false and #W.halo == 1)
            check("1 " .. c[1] .. "：看的是 AnimalEntry", #v.asked == 2 and v.asked[1] == "AnimalEntry" and v.asked[2] == "AnimalEntry")
        end
    end

    -- 2 ───────────────────────────────────────────────────────────
    section("[2] 出口不是水：和原版一樣")
    for _, side in ipairs({ true, false }) do
        for _, c in ipairs(CASES) do
            for _, exit in ipairs({ "land", "none" }) do
                if exit == "land" or not c[2].dead then -- 死掉的抓取要取格子，沒載入時原版自己就會拋錯
                    resetEnv(side)
                    loadFix()
                    local a, v, p = action(exit == "land" and newSquare(false) or nil, c[2])
                    local valid, ok, ret = a:isValid(), pcall(a.complete, a)
                    local label = (side and "2 伺服器 " or "2 單人 ") .. c[1] .. (exit == "land" and "" or "（格子沒載入）")
                    check(label .. "：卸下、送一次封包", valid == true and ok and ret == true and #v.animals == 0 and W.sent == 1, ret)
                    check(label .. "：放的地方照原版", W.placed == ((c[2].grab or c[2].dead) and 0 or 1) and #p.bag == (c[2].grab and 1 or 0))
                    check(label .. "：不顯示字、不印診斷", #W.halo == 0 and #S.prints == 0, dump())
                end
            end
        end
    end

    -- 3 ───────────────────────────────────────────────────────────
    section("[3] 顯示原因與診斷")
    resetEnv(false)
    loadFix()
    local a, v, p = action(newSquare(true))
    for _ = 1, 5 do a:isValid() end
    check("3 同一個動作問 5 次：字只顯示一次、給動作的人看",
        #W.halo == 1 and W.halo[1].p == p and W.halo[1].text == "<IGUI_PlayerText_DoorBlocked> (<Fluid_Name_Water>)",
        W.halo[1] and W.halo[1].text)
    local b = action(newSquare(true))
    b:isValid()
    check("3 下一個動作再顯示一次", #W.halo == 2)
    b:complete()
    check("3 診斷一行，帶車款、位置、條目名", diag() == 1 and #S.prints == 1
        and S.printed("[MinidoracatFixes] MDFX_TrailerAnimalWaterGuard: the square behind Base.Trailer_Livestock at 10087,8262,0 is water")
        and S.printed("See docs/fixes.md MDFX_TrailerAnimalWaterGuard"), dump())
    check("3 診斷不寫原版 <檔名>.lua:<行號>", not S.printed(".lua:"))
    resetEnv(true)
    loadFix()
    action(newSquare(true)):complete()
    action(newSquare(true)):complete()
    check("3 伺服器：兩次拒絕一行", diag() == 1 and #S.prints == 1, dump())

    -- 4 ───────────────────────────────────────────────────────────
    section("[4] 出口中途改變")
    resetEnv(false)
    loadFix()
    a, v = action(newSquare(false))
    check("4 開始時是陸地：可以做", a:isValid() == true)
    v.exit = newSquare(true)
    check("4 進行中變成水：擋下、顯示原因、動物還在", a:isValid() == false and #W.halo == 1 and #v.animals == 1)
    v.exit = newSquare(false)
    local again = ISRemoveAnimalFromTrailer:new(newPlayer(), v, v.animals[1], false)
    check("4 移到陸地後新的動作照常卸下", again:isValid() == true and again:complete() == true and #v.animals == 0 and W.placed == 1)

    -- 5 ───────────────────────────────────────────────────────────
    section("[5] 看出口出錯、車是 nil、原函式的錯與回傳值")
    resetEnv(true)
    loadFix()
    a, v = action(newSquare(true))
    v.getSquareForArea = function() error("boom exit") end
    check("5 看出口拋錯：照原版", a:isValid() == true and a:complete() == true and #v.animals == 0)
    check("5 看出口拋錯：印一次、帶原因", S.printCount("could not check the square behind the trailer") == 1 and S.printed("boom exit") and #S.prints == 1, dump())
    resetEnv(true)
    loadFix()
    a = action(newSquare(true))
    a.vehicle = nil
    local ok, err = pcall(a.complete, a)
    check("5 車是 nil：原版的錯原樣外洩、不印訊息", not ok and tostring(err):find("ISRemoveAnimalFromTrailer.lua", 1, true) ~= nil and #S.prints == 0, dump())
    check("5 車是 nil：isValid 照原版", a:isValid() == true)
    resetEnv(true)
    ISRemoveAnimalFromTrailer.complete = function() error("some future vanilla problem") end
    ISRemoveAnimalFromTrailer.isValid = function() error("some future vanilla check") end
    loadFix()
    a = action(newSquare(false))
    ok, err = pcall(a.complete, a)
    local ok2, err2 = pcall(a.isValid, a)
    check("5 原函式的錯原樣外洩", not ok and tostring(err):find("future vanilla problem", 1, true) ~= nil
        and not ok2 and tostring(err2):find("future vanilla check", 1, true) ~= nil and #S.prints == 0)
    resetEnv(true)
    ISRemoveAnimalFromTrailer.complete = function() return "other" end
    ISRemoveAnimalFromTrailer.isValid = function() return "valid" end
    loadFix()
    a = action(newSquare(false))
    check("5 回傳值原樣透傳", a:complete() == "other" and a:isValid() == "valid")
    resetEnv(false)
    ISRemoveAnimalFromTrailer.isValid = function() return false end
    loadFix()
    a, v = action(newSquare(true))
    check("5 原版（或別的 MOD）已經說不行：不再看出口、不顯示字", a:isValid() == false and #v.asked == 0 and #W.halo == 0)

    -- 6 ───────────────────────────────────────────────────────────
    section("[6] 重複載入與後載替換")
    resetEnv(true)
    loadFix()
    local w1, w2 = ISRemoveAnimalFromTrailer.isValid, ISRemoveAnimalFromTrailer.complete
    loadFix()
    S.fireBoot()
    check("6 不疊第二層", ISRemoveAnimalFromTrailer.isValid == w1 and ISRemoveAnimalFromTrailer.complete == w2)
    local other = 0
    ISRemoveAnimalFromTrailer.complete = function() other = other + 1 return true end
    S.fireBoot()
    check("6 後載 MOD 換掉 complete：復查後水上照樣擋、陸地走他的版本，isValid 不重包",
        action(newSquare(true)):complete() == false and other == 0 and action(newSquare(false)):complete() == true and other == 1
            and ISRemoveAnimalFromTrailer.isValid == w1)
    ISRemoveAnimalFromTrailer.isValid = function() return true end
    S.fireBoot()
    check("6 後載 MOD 換掉 isValid：復查後水上照樣擋", action(newSquare(true)):isValid() == false and action(newSquare(false)):isValid() == true)

    -- 7 ───────────────────────────────────────────────────────────
    section("[7] vanilla 缺席與成員快照")
    resetEnv(true)
    ISRemoveAnimalFromTrailer = nil
    ok = pcall(loadFix)
    S.fireBoot()
    check("7 表不存在：不炸、印一次 NOT installed、不建假表", ok and S.printCount("NOT installed") == 1 and ISRemoveAnimalFromTrailer == nil, dump())
    for _, name in ipairs({ "isValid", "complete" }) do
        resetEnv(true)
        ISRemoveAnimalFromTrailer[name] = nil
        ok = pcall(loadFix)
        local left = name == "isValid" and "complete" or "isValid"
        check("7 " .. name .. " 缺席：不炸、兩支都不包", ok and ISRemoveAnimalFromTrailer[name] == nil
            and ISRemoveAnimalFromTrailer[left] == vanilla[left] and S.printed("NOT installed"))
    end
    resetEnv(true)
    local before = S.snapshotKeys(ISRemoveAnimalFromTrailer)
    loadFix()
    local extra = S.extraKeys(ISRemoveAnimalFromTrailer, before, MARKER)
    check("7 只新增 marker、既有成員保留", #extra == 0 and ISRemoveAnimalFromTrailer.someOtherMember == "keep", table.concat(extra, ","))

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { "不載入修正", nil },
    { "不看是不是水", "return sq ~= nil and sq:isWaterSquare()", "return false" },
    { "沒載入也當水", "return sq ~= nil and sq:isWaterSquare()", "return sq == nil or sq:isWaterSquare()" },
    { "看錯區域", 'local sq = vehicle:getSquareForArea("AnimalEntry")', 'local sq = vehicle:getSquareForArea("TruckBed")' },
    { "車是 nil 不先交給原版", "    if vehicle == nil then return false end\n", "" },
    { "看出口不包 pcall", "pcall(readExit, vehicle)", "true, readExit(vehicle)" },
    { "看出口出錯當成水", "        return false\n    end\n    return water", "        return true\n    end\n    return water" },
    { "看出口出錯不印", 'MDFX_Guard.warnOnce(NAME .. ":check", ', '(function() end)(NAME .. ":check", ' },
    { "不印診斷", "MDFX_Guard.warnOnce(NAME, NAME", "local _ = (function() end)(NAME, NAME" },
    { "isValid 不擋", "if not result or not exitIsWater(self.vehicle) then return result end", "if true then return result end" },
    { "isValid 不管原函式說不行", "if not result or not exitIsWater(self.vehicle) then return result end", "if not exitIsWater(self.vehicle) then return result end" },
    { "isValid 不傳回原函式的值", "if not result or not exitIsWater(self.vehicle) then return result end", "if not result or not exitIsWater(self.vehicle) then return result and true end" },
    { "字每次都顯示", "    action.mdfxWaterShown = true\n", "" },
    { "不顯示字", "HaloTextHelper.addBadText(action.character,", "local _ = (function() end)(action.character," },
    { "擋下卻回 true（第一次）", '.. ")")\n    return false\n', '.. ")")\n    return true\n' },
    { "擋下卻回 true（再問一次）", "if action.mdfxWaterShown then return false end", "if action.mdfxWaterShown then return true end" },
    { "complete 不擋", "if not exitIsWater(self.vehicle) then return original(self) end", "if true then return original(self) end" },
    { "complete 擋下但不說原因", "return original(self) end\n        return refuse(self)", "return original(self) end\n        return false" },
    { "吞掉原函式的錯", "then return original(self) end", "then local _, r = pcall(original, self) return r end" },
    { "形狀檢查漏 isValid", 'type(cls.isValid) ~= "function" or ', "" },
    { "形狀檢查漏 complete", ' or type(cls.complete) ~= "function"', "" },
    { "isValid 每次都重包", "if cls.isValid ~= mine.isValid then", "if true then" },
    { "complete 每次都重包", "if cls.complete ~= mine.complete then", "if true then" },
    { "不記 marker", "    cls.MDFX_trailerAnimalWaterGuard = mine\n", "" },
    { "沒有 OnGameBoot 復查", "Events.OnGameBoot.Add(install)", "" },
}

local function mutate(m)
    if m[2] == nil then return { vanilla = SOURCES.vanilla, fix = "" } end
    local s, e = SOURCES.fix:find(m[2], 1, true)
    if not s then return nil, "pattern not found: " .. m[2] end
    if SOURCES.fix:find(m[2], e + 1, true) then return nil, "pattern not unique: " .. m[2] end
    local fix = SOURCES.fix:sub(1, s - 1) .. m[3] .. SOURCES.fix:sub(e + 1)
    if not load(fix) then return nil, "mutant does not compile" end
    return { vanilla = SOURCES.vanilla, fix = fix }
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
                realPrint(string.format("  KILLED    %s（%s）", m[1],
                    ok and (failures .. "/" .. checks .. " 項轉紅") or ("拋錯 " .. tostring(checks))))
            end
        end
    end
    realPrint("")
    realPrint(string.format("%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCES, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
