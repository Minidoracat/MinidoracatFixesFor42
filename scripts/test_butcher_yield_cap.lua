-- MDFX_ButcherYieldCap 離線自我檢查（issue #5）
-- 用法（repo 根目錄）： lua scripts/test_butcher_yield_cap.lua [--mutants]
--
-- 照載本機遊戲的原版 ButcheringUtil.lua、AnimalPartsDefinitions.lua、ISRemoveMeatFromAnimal.lua（PZ_HOME 可改安裝目錄）：
-- 抽件數、分三級、生死胎全部由原版做；Java 物件用 Lua 表代替，亂數改成固定序列，記下抽到幾件與給出的每一件。
-- 驗證：
--   * 對照組（不載補丁）：給 100 件，體型 × 肉量基因 1.8～11.8 時出來 100～337 件（和實機讀數相同）；孕期 12.625 倍的死胎體型 6.3
--   * 裝上後：同樣的抽值都剛好 100 件；體型 × 基因 × 等級 × 鉤上／地上的整張表，件數＝抽到的件數
--   * 沒有一級超過 100% 的組合：件數、三級的順序、經驗、每件的飢餓值和原版逐件相同；骨頭、沒有品質分級的部位也相同
--   * 其他 MOD 加的部位（Vanilla Foods Expanded 的寫法）一樣封住
--   * 死亡 12～13 小時（原版把肉量倍率放大）：對照組 1.389 的兔子抽 24 給 25，裝上後 24；其餘時數照原版
--   * 死胎：比例 ≤ 1 照原版，超過的體型 0.5；沒懷孕、比例不是數字時不動屍體、自己不多出錯；生完照原版清掉、第二個部位不再生
--   * 整條真的路徑：地上屠宰、吊著取肉、骨架取骨；和 MDFX_ButcherMeatRatio 兩種載入順序、重複載入都只包一層，兩邊都有效；單人同樣生效
--   * 只包原版檔自己的函式：別的 MOD 先換掉、形狀不符、查不到來源都只停那一支；後載 MOD 包我們照常、換掉就不接回去
--   * 除 marker 外不動既有成員；多出來的參數照傳；診斷各一行、正常動物不印
--   * 原版七種肉都是三級、基本機率 20／50／無（少了這個前提，1.4 那條線與「最後一級拿走剩下的」都不成立）
--   * 原函式的錯（同一個物件）與回傳值原樣外洩；讀屍體資料出錯時照原版
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。
-- 這裡驗不到的：Kahlua 少傳參數的舊值（標準 Lua 一定補 nil），用遊戲 jar 的 Kahlua 另外量過，見 docs/fixes.md。

local S = dofile("scripts/_stub.lua")
local realPrint = S.realPrint

local PZ_LUA = (os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid") .. "/media/lua/shared/"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = {
    util = readFile(PZ_LUA .. "Definitions/animal/ButcheringUtil.lua"),
    parts = readFile(PZ_LUA .. "Definitions/animal/AnimalPartsDefinitions.lua"),
    hook = readFile(PZ_LUA .. "TimedActions/Animals/ISRemoveMeatFromAnimal.lua"),
    ratio = readFile(S.SERVER_FIXES .. "MDFX_ButcherMeatRatio.lua"),
    fix = readFile(S.SERVER_FIXES .. "MDFX_ButcherYieldCap.lua"),
}

local W -- 這一輪：抽件數的紀錄、給出的東西、死胎體型、亂數序列、pcall 接住的錯

local function noop() end
local realPcall = pcall

-- load 的塊名 → 引擎 getFilenameOfClosure 會回的路徑；不在表上的就是別的 MOD
local PATHS = {
    util = "D:\\PZ\\media\\lua\\shared\\Definitions\\animal\\ButcheringUtil.lua",
    override = "D:/Workshop/123/mods/Foo/42/media/lua/shared/Definitions/animal/ButcheringUtil.lua", -- 同路徑覆蓋原版檔的 MOD
    foo = "D:/Workshop/123/mods/Foo/42/media/lua/shared/foo.lua",
    user = "C:/Users/me/Zomboid/Lua/foo.lua", -- 不在 /mods/ 底下，也不是原版檔
}

-- 物品：食物的五個營養值與新鮮度照存；名字含 Bone 的不是食物
local function newItem(fullType)
    local it = { _class = fullType:find("Bone", 1, true) and "InventoryItem" or "Food", type = fullType, name = fullType }
    for _, k in ipairs({ "Calories", "Lipids", "Proteins", "Carbohydrates", "BaseHunger" }) do
        it[k] = -0.2
        it["get" .. k] = function(self) return self[k] end
        it["set" .. k] = function(self, v) self[k] = v end
    end
    function it:getHungChange() return self.BaseHunger end
    function it:getHungerChange() return self.BaseHunger end
    function it:setHungChange(v) self.BaseHunger = v end
    function it:setAge() end
    function it:getOffAgeMax() return 4 end
    function it:getDisplayName() return self.name end
    function it:setName(v) self.name = v end
    function it:setCustomName() end
    return it
end

local player = { skill = 10 }
local inventory = { setDrawDirty = noop }
function inventory:AddItem(it)
    if type(it) == "string" then it = newItem(it) end
    W.given[#W.given + 1] = it
    return it
end
function player:getPerkLevel() return self.skill end
function player:getInventory() return inventory end
function player:getPlayerNum() return 0 end
function player:isTimedActionInstant() return false end
player.addBlood = noop

local square = { addCorpse = noop, getX = function() return 1 end, getY = function() return 1 end, getZ = function() return 0 end }
function square:removeCorpse() W.removed = W.removed + 1 end

local function newCarcass(size, gene, more)
    local md = { AnimalType = "cowcalf", AnimalBreed = "holstein", meatRatio = gene, parts = true, BloodQty = 0, headless = true }
    for k, v in pairs(more or {}) do md[k] = v end
    local c = { _class = md.hooked and "IsoAnimal" or "IsoDeadBody", md = md, sent = 0, invalidateCorpse = noop, changeRotStage = noop }
    function c:getModData() return md end
    function c:getAnimalSize() return size end
    function c:getAnimalType() return md.AnimalType end
    function c:getBreed() return md.AnimalBreed end
    function c:getCarcassName() return "cowcalfholstein" end
    function c:getTypeAndBreed() return "cowcalfholstein" end
    function c:isAnimalSkeleton() return md.skeleton ~= nil end
    function c:getSquare() return square end
    function c:transmitModData() self.sent = self.sent + 1 end
    return c
end

-- ── 測試套件（--mutants 以突變後的原始碼重跑同一套）──────────────────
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
    local function run(name) assert(load(srcs[name], "=" .. name))() end
    local function from(name, code) assert(load(code, "=" .. name))() end -- 來源算在 name 頭上的函式

    local function resetEnv(server)
        S.reset({ server = server ~= false })
        W = { given = {}, rolls = {}, babies = {}, xp = 0, removed = 0, seed = 1, caught = 0 }
        isClient = function() return false end
        pcall = function(...)
            local r = table.pack(realPcall(...))
            if not r[1] then W.caught = W.caught + 1 end
            return table.unpack(r, 1, r.n)
        end
        getFilenameOfClosure = function(fn)
            local name = debug.getinfo(fn, "S").source:sub(2)
            return PATHS[name] or PATHS.foo
        end
        require = noop
        Perks = { Butchering = 1 }
        DebugType = {}
        log = noop
        getText = function(...) return table.concat({ ... }, " ") end
        round = function(x) return x end
        ZombRand = function(lo, hi)
            if not hi then return 0 end
            if W.fixed then lo = W.fixed return lo end
            W.seed = (W.seed * 1103515245 + 12345) % 2147483648
            local v = math.floor(lo + (hi - lo) * (W.seed / 2147483648))
            W.rolls[#W.rolls + 1] = v
            return v
        end
        ZombRandFloat = function(lo, hi) return (lo + hi) / 2 end
        instanceItem = newItem
        addXp = function(_, _, n) W.xp = W.xp + n end
        for _, k in ipairs({ "sendAddItemToContainer", "sendAddItemsToContainer", "sendCorpse", "syncVisuals", "syncClothingFields", "sendHumanVisual", "addBloodSplat" }) do
            _G[k] = noop
        end
        getCell = function() return {} end
        IsoAnimal = { new = function(_, _, _, _, kind)
            return { remove = noop, getData = function()
                return { setSizeForced = function(_, v) W.babies[#W.babies + 1] = { kind = kind, size = v } end }
            end }
        end }
        IsoDeadBody = { new = function() return { invalidateCorpse = noop, setInvalidateNextRender = noop } end }
        AnimalDefinitions = { animals = { cowcalf = { babyType = "cowcalf" } } }
        function AnimalDefinitions.getDef()
            return { getBreedByName = function() return { getFeatherItem = noop } end }
        end
        AnimalAvatarDefinition = { cowcalf = { hook = true } }
        ISBaseTimedAction = {}
        function ISBaseTimedAction:derive() return setmetatable({}, { __index = self }) end
        AnimalPartsDefinitions = nil
        run("parts")
        run("util")
        run("hook")
        ButcheringUtil.updateCorpseDatas = noop
        ButcheringUtil.isHookUsingSameCharacter = function() return true end
        ButcheringUtil.setUsingPlayerForHook = noop
    end
    local function world(withFix, server)
        resetEnv(server)
        if withFix then run("fix") end
    end

    -- 切一個部位，回傳給了幾件、抽到幾件、每件的名字與飢餓值、經驗
    local function cut(part, size, gene, skill, fromGround, more)
        W.given, W.rolls, W.xp, W.seed = {}, {}, 0, math.floor(size * 1000 + gene * 77 + skill)
        player.skill = skill
        ButcheringUtil.addAnimalPart(part, player, newCarcass(size, gene, more), fromGround)
        local names = {}
        for i, it in ipairs(W.given) do names[i] = it.name .. "/" .. string.format("%.6f", it.BaseHunger) end
        local rolled = part.nb and part.nb > 0 and part.nb or W.rolls[1]
        return #W.given, math.max(rolled, 1), table.concat(names, ",") .. "|" .. string.format("%.4f", W.xp)
    end
    local function hundred(product) -- 固定給 100 件，體型 0.6
        W.given = {}
        player.skill = 10
        ButcheringUtil.giveMeatModified(AnimalPartsDefinitions.meat["Base.Steak"], 100, player, product / 0.6, newCarcass(0.6, product / 0.6), false, false, 0)
        return #W.given
    end
    local STEAK = { item = "Base.Steak", minNb = 2, maxNb = 5 }
    local PRODUCTS = { 0.3, 0.6, 1, 1.4, 1.8, 2.45, 3, 3.5, 4.5, 6, 11.8 }
    local SIZES, GENES, SKILLS = { 0.3, 0.6, 1, 1.18, 2.5, 6.3 }, { 0.1, 0.55, 1, 1.4, 1.9, 10 }, { 0, 3, 7, 9, 10 }
    local function grid(part)
        local r = {}
        for _, size in ipairs(SIZES) do for _, gene in ipairs(GENES) do for _, skill in ipairs(SKILLS) do for _, ground in ipairs({ true, false }) do
            if size * gene <= 12 then -- 再大只是多跑幾千件，不會多驗到什麼
                local n, rolled, seq = cut(part, size, gene, skill, ground)
                r[#r + 1] = { n = n, rolled = rolled, seq = seq, over = 50 * size * gene * skill / 7 > 100.000001 }
            end
        end end end end
        return r
    end
    local AGES = { 0, 12, 12.125, 12.5, 12.9, 13, 24 }
    local function deathGrid() -- 兔子體型 1.12；死亡時數只在 12～13 之間把倍率放大
        local r = {}
        for _, gene in ipairs({ 1, 1.24, 1.5 }) do for _, skill in ipairs({ 7, 9, 10 }) do for _, age in ipairs(AGES) do for _, ground in ipairs({ true, false }) do
            local n, rolled, seq = cut({ item = "Base.Rabbitmeat", nb = 24 }, 1.12, gene, skill, ground, { deathAge = age })
            local ratio = age > 12 and gene / (age / 13) or gene
            r[#r + 1] = { n = n, rolled = rolled, seq = seq, over = 50 * 1.12 * ratio * skill / 7 > 100.000001 }
        end end end end
        return r
    end
    local function stillborn(ratio, more)
        W.babies = {}
        local md = { wasPregnant = true, pregnancyTime = ratio, babiesNbr = 1 }
        for k, v in pairs(more or {}) do md[k] = v end
        local c = newCarcass(1, 0.55, md)
        player.skill = 10
        ButcheringUtil.addAnimalPart({ item = "Base.AnimalBone", nb = 1 }, player, c, true)
        ButcheringUtil.addAnimalPart({ item = "Base.AnimalBone", nb = 1 }, player, c, true)
        return W.babies[1] and W.babies[1].size, #W.babies, c
    end

    -- 0 ───────────────────────────────────────────────────────────
    section("[0] 對照組：原版")
    world(false)
    local kinds, odd = 0, {}
    for item, def in pairs(AnimalPartsDefinitions.meat) do
        local v = def.variants
        kinds = kinds + 1
        if #v ~= 3 or v[1].baseChance ~= 20 or v[2].baseChance ~= 50 or v[3].baseChance ~= nil then odd[#odd + 1] = item end
    end
    check("0 原版至少七種肉，都分三級、基本機率 20／50／無", kinds >= 7 and #odd == 0, kinds .. " " .. table.concat(odd, ","))
    local out = {}
    for i, x in ipairs(PRODUCTS) do out[i] = hundred(x) end
    check("0 給 100 件，體型 × 基因 0.3～11.8 出來的件數和實機相同", table.concat(out, " ") == "100 100 100 100 114 123 116 100 129 171 337", table.concat(out, " "))
    check("0 孕期 12.625 倍的死胎體型 6.3125", stillborn(12.625) == 6.3125, stillborn(12.625))
    local vanillaGrid = grid(STEAK)
    local vanillaFat, vanillaBone = grid({ item = "Base.AnimalFat", minNb = 1, maxNb = 3 }), grid({ item = "Base.LargeBone", minNb = 4, maxNb = 8 })
    local more, over = 0, 0
    for _, r in ipairs(vanillaGrid) do
        if r.n > r.rolled then more = more + 1 end
        if r.over then over = over + 1 end
    end
    check("0 整張表裡原版真的有多給的組合", more > 60 and over > more, more .. "/" .. over)
    local vanillaDeath = deathGrid()
    local RABBIT = { item = "Base.Rabbitmeat", nb = 24 }
    local function rabbits() -- 體型 1.12 × 基因 1.24＝1.389，10 級、地上、抽 24 件
        local r = {}
        for i, age in ipairs(AGES) do r[i] = (cut(RABBIT, 1.12, 1.24, 10, true, { deathAge = age })) end
        return table.concat(r, " ")
    end
    check("0 乘積 1.389 的兔子抽 24 件：只有死亡 12.125 小時給 25", rabbits() == "24 24 25 24 24 24 24", rabbits())

    -- 1 ───────────────────────────────────────────────────────────
    section("[1] 件數＝抽到的件數")
    world(true)
    out = {}
    for i, x in ipairs(PRODUCTS) do out[i] = hundred(x) end
    check("1 給 100 件都剛好出來 100 件", table.concat(out, " ") == ("100 "):rep(11):sub(1, -2), table.concat(out, " "))
    local wrong, changed, touched, extra = 0, 0, 0, 0
    for i, r in ipairs(grid(STEAK)) do
        local v = vanillaGrid[i]
        if r.n ~= r.rolled then wrong = wrong + 1 end
        if r.rolled ~= v.rolled then changed = changed + 1 end
        if not v.over and r.seq ~= v.seq then touched = touched + 1 end
        if r.n > v.n then extra = extra + 1 end
    end
    check("1 整張表 " .. #vanillaGrid .. " 組：件數都等於抽到的件數", wrong == 0, wrong)
    check("1 抽到幾件照原版", changed == 0, changed)
    check("1 沒有一級超過 100% 的組合：每一件、順序、飢餓值、經驗都和原版相同", touched == 0, touched)
    check("1 沒有任何一組比原版多", extra == 0, extra)
    wrong, touched = 0, 0
    for i, r in ipairs(deathGrid()) do
        if r.n ~= r.rolled then wrong = wrong + 1 end
        if not vanillaDeath[i].over and r.seq ~= vanillaDeath[i].seq then touched = touched + 1 end
    end
    check("1 死亡 0～24 小時 " .. #vanillaDeath .. " 組：件數都等於抽到的件數，沒超過 100% 的逐件相同", wrong == 0 and touched == 0, wrong .. "/" .. touched)
    check("1 乘積 1.389 的兔子抽 24 件：每個死亡時數都給 24", rabbits() == "24 24 24 24 24 24 24", rabbits())
    touched = 0
    for i, r in ipairs(grid({ item = "Base.AnimalFat", minNb = 1, maxNb = 3 })) do if r.seq ~= vanillaFat[i].seq then touched = touched + 1 end end
    for i, r in ipairs(grid({ item = "Base.LargeBone", minNb = 4, maxNb = 8 })) do if r.seq ~= vanillaBone[i].seq then touched = touched + 1 end end
    check("1 沒有品質分級的部位（油脂、骨頭）整張表都和原版相同", touched == 0, touched)
    AnimalPartsDefinitions.meat["VFX.VealCutlet"] = { variants = {} } -- 照 vfx_butchering.lua 的 addMeatVariants
    table.insert(AnimalPartsDefinitions.meat["VFX.VealCutlet"].variants, { item = "VFX.VealCutlet", baseChance = 20, hungerBoost = 3, baseName = "Veal", extraName = "Prime" })
    table.insert(AnimalPartsDefinitions.meat["VFX.VealCutlet"].variants, { item = "VFX.VealCutlet", baseChance = 50, hungerBoost = 2, baseName = "Veal", extraName = "Medium" })
    table.insert(AnimalPartsDefinitions.meat["VFX.VealCutlet"].variants, { item = "VFX.VealCutlet", hungerBoost = 1, baseName = "Veal", extraName = "Poor" })
    local n, rolled = cut({ item = "VFX.VealCutlet", minNb = 3, maxNb = 6 }, 1.18, 10, 10, false)
    check("1 其他 MOD 加的部位一樣剛好", n == rolled and n > 80, n .. "/" .. rolled)

    -- 2 ───────────────────────────────────────────────────────────
    section("[2] getPartChance")
    world(true)
    player.skill = 7 -- 7 級的倍率剛好是 1
    check("2 剛好 100 不變、不印", ButcheringUtil.getPartChance(100, 1, 1, player) == 100 and #S.prints == 0)
    local step = 2 ^ -46 -- 100 附近相鄰兩個 double 的間距
    check("2 100 的前一個數照原樣、後一個數就回 100", ButcheringUtil.getPartChance(100 - step, 1, 1, player) == 100 - step
        and ButcheringUtil.getPartChance(100 + step, 1, 1, player) == 100)
    player.skill = 10
    check("2 剛超過就回 100", ButcheringUtil.getPartChance(70.1, 1, 1, player) == 100)
    check("2 超過回 100", ButcheringUtil.getPartChance(71, 1, 1, player) == 100 and ButcheringUtil.getPartChance(20, 11.8, 1, player) == 100)
    check("2 100 以下原樣", math.abs(ButcheringUtil.getPartChance(20, 1.18, 0.55, player) - 20 * 1.18 * 0.55 * 10 / 7) < 1e-9)
    check("2 最後一級（沒有基本機率）回 100", ButcheringUtil.getPartChance(nil, 1, 1, player) == 100)
    check("2 無限大回 100", ButcheringUtil.getPartChance(20, math.huge, 1, player) == 100)
    resetEnv()
    SENTINEL = {}
    from("util", "function ButcheringUtil.getPartChance() error(SENTINEL) end")
    run("fix")
    local ok, err = pcall(ButcheringUtil.getPartChance, 20, nil, 1, player)
    check("2 原函式的錯原樣外洩", not ok and err == SENTINEL, err)
    resetEnv()
    from("util", 'function ButcheringUtil.getPartChance(...) seen = { n = select("#", ...), ... } return "n/a" end')
    run("fix")
    check("2 回傳不是數字時原樣透傳", ButcheringUtil.getPartChance(20, 1, 1, player) == "n/a")
    ButcheringUtil.getPartChance(nil, 2, 3, player, "new")
    check("2 官方以後多加的參數照傳", seen.n == 5 and seen[1] == nil and seen[2] == 2 and seen[4] == player and seen[5] == "new", seen.n)

    -- 3 ───────────────────────────────────────────────────────────
    section("[3] 死胎")
    world(true)
    check("3 比例 0.2：照原版不生死胎", select(2, stillborn(0.2)) == 0)
    check("3 比例 0.31、0.9、1：體型照原版", stillborn(0.31) == 0.155 and stillborn(0.9) == 0.45 and stillborn(1) == 0.5)
    check("3 以上不印診斷", #S.prints == 0, table.concat(S.prints, " | "))
    check("3 比例 1.01、1.05、12.625、無限大：體型 0.5", stillborn(1.01) == 0.5 and stillborn(1.05) == 0.5 and stillborn(12.625) == 0.5 and stillborn(math.huge) == 0.5, stillborn(12.625))
    local _, count, c = stillborn(12.625, { babiesNbr = 2 })
    check("3 兩胎各一隻、第二個部位不再生；照原版清掉懷孕資料並同步", count == 2 and W.babies[2].size == 0.5 and W.babies[1].kind == "cowcalf"
        and c.md.wasPregnant == false and c.md.pregnancyTime == 0 and c.sent == 1, count)
    _, count, c = stillborn(12.625, { wasPregnant = false })
    check("3 沒懷孕：不生、比例不動", count == 0 and c.md.pregnancyTime == 12.625)
    c = newCarcass(1, 0.55, { wasPregnant = true, pregnancyTime = "bad" })
    W.caught = 0
    ok = realPcall(ButcheringUtil.addAnimalPart, { item = "Base.AnimalBone", nb = 1 }, player, c, true)
    check("3 比例不是數字：不動它、自己不多出錯，原版的錯照樣外洩", not ok and c.md.pregnancyTime == "bad" and W.caught == 0, W.caught)
    c = newCarcass(1, 0.55, { wasPregnant = true, pregnancyTime = 3, babiesNbr = 0 })
    local reads, real = 0, c.getModData
    c.getModData = function(self) reads = reads + 1 if reads == 1 then error("boom") end return real(self) end
    ok = pcall(ButcheringUtil.addAnimalPart, { item = "Base.AnimalBone", nb = 1 }, player, c, true)
    check("3 讀屍體資料出錯：照原版做完", ok and reads > 1)
    resetEnv()
    from("util", "function ButcheringUtil.addAnimalPart() error(SENTINEL) end")
    run("fix")
    ok, err = pcall(ButcheringUtil.addAnimalPart, "part", player, newCarcass(1, 1, { wasPregnant = true, pregnancyTime = "bad" }), true)
    check("3 原函式的錯原樣外洩", not ok and err == SENTINEL, err)
    resetEnv()
    from("util", 'function ButcheringUtil.addAnimalPart(...) seen = { n = select("#", ...), ... } return "text" end')
    run("fix")
    c = newCarcass(1, 1)
    local text = ButcheringUtil.addAnimalPart("part", player, c, true)
    check("3 參數與回傳值原樣透傳", text == "text" and seen[1] == "part" and seen[2] == player and seen[3] == c and seen[4] == true)
    ButcheringUtil.addAnimalPart("part", player, c, false)
    check("3 第四個參數 false 照傳", seen[4] == false)
    ButcheringUtil.addAnimalPart("part", player, c)
    check("3 少傳第四個參數：明傳 nil", seen[4] == nil and seen.n == 4, seen.n)
    ButcheringUtil.addAnimalPart("part", player, c, false, "new")
    check("3 官方以後多加的參數照傳", seen.n == 5 and seen[4] == false and seen[5] == "new", seen.n)

    -- 4 ───────────────────────────────────────────────────────────
    section("[4] 整條真的路徑，和 MDFX_ButcherMeatRatio 疊加")
    local function ground(size, gene, md, keep)
        W.given, W.babies, W.seed = {}, {}, 5
        player.skill = 10
        local carcass = newCarcass(size, gene, md)
        local ret = ButcheringUtil.butcherAnimalFromGround(carcass, player, keep)
        return #W.given, ret, carcass
    end
    local function hooked(size, gene, md)
        W.given, W.babies, W.seed = {}, {}, 5
        player.skill = 10
        local carcass = newCarcass(size, gene, md)
        carcass._class = "IsoAnimal" -- 鉤上的是動物，不是屍體
        local done = ISRemoveMeatFromAnimal.complete({ hook = { getSquare = function() return square end }, character = player, body = carcass, perkLevel = 10 })
        return #W.given, done, carcass
    end
    local OVERDUE = { wasPregnant = true, pregnancyTime = 12.625, babiesNbr = 1 }
    world(false)
    local vGround, vText = ground(1, 0.55)
    local vHook, vBones = hooked(1, 0.55), ground(1, 0.55, { skeleton = "true" })
    local vGroundHigh, vHookHigh = ground(1.18, 10), hooked(1.18, 10)
    ground(1, 0.55, OVERDUE)
    local vBaby = W.babies[1].size
    hooked(1, 0.55, OVERDUE)
    check("4 對照組：兩條路的死胎都是 6.3125", vBaby == 6.3125 and W.babies[1].size == 6.3125)
    for _, order in ipairs({ { "ratio", "fix" }, { "fix", "ratio" } }) do
        local tag = "4 " .. order[1] .. " → " .. order[2] .. "："
        resetEnv()
        for _, name in ipairs(order) do run(name) end
        S.fireBoot()
        local outer, part, chance = ButcheringUtil.butcherAnimalFromGround, ButcheringUtil.addAnimalPart, ButcheringUtil.getPartChance
        check(tag .. "兩支各包各的函式", ButcheringUtil.MDFX_meatRatioGuard == outer and ButcheringUtil.MDFX_ButcherYieldCap_addAnimalPart == part
            and ButcheringUtil.MDFX_ButcherYieldCap_getPartChance == chance)
        for _, name in ipairs(order) do run(name) end
        S.fireBoot()
        check(tag .. "重複載入與復查都不多包一層、不印", ButcheringUtil.butcherAnimalFromGround == outer and ButcheringUtil.addAnimalPart == part and ButcheringUtil.getPartChance == chance
            and #S.prints == 0, table.concat(S.prints, " | "))
        local g, gText = ground(1, 0.55)
        check(tag .. "正常動物三條路都和原版相同", g == vGround and gText == vText and hooked(1, 0.55) == vHook and ground(1, 0.55, { skeleton = "true" }) == vBones, g .. "/" .. vGround)
        local gHigh, hHigh = ground(1.18, 10), hooked(1.18, 10)
        check(tag .. "基因 10：地上與鉤上都比原版少", gHigh < vGroundHigh and hHigh < vHookHigh, gHigh .. "/" .. vGroundHigh .. " " .. hHigh .. "/" .. vHookHigh)
        ground(1, 0.55, OVERDUE)
        local baby = #W.babies == 1 and W.babies[1].size
        hooked(1, 0.55, OVERDUE)
        check(tag .. "兩條路的死胎都是 0.5", baby == 0.5 and #W.babies == 1 and W.babies[1].size == 0.5, baby)
        ground(1, 0.55, { skeleton = "true", wasPregnant = true, pregnancyTime = 12.625, babiesNbr = 1 })
        check(tag .. "骨架路的死胎也是 0.5", W.babies[1].size == 0.5)
        W.given = {}
        ok = pcall(ButcheringUtil.butcherAnimalFromGround, newCarcass(1, nil, { parts = false }), player)
        check(tag .. "缺 meatRatio 的壞屍體照樣擋下、不出錯", ok and #W.given == 0 and S.printed("butcher aborted"))
    end

    -- 5 ───────────────────────────────────────────────────────────
    section("[5] 安裝")
    resetEnv()
    local before, now = {}, {}
    for k, v in pairs(ButcheringUtil) do before[k] = v end
    run("fix")
    for k, v in pairs(ButcheringUtil) do now[k] = v end
    for _, k in ipairs({ "getPartChance", "addAnimalPart" }) do
        before[k], now[k], now["MDFX_ButcherYieldCap_" .. k] = nil, nil, nil
    end
    local diff = {}
    for k, v in pairs(before) do if now[k] ~= v then diff[#diff + 1] = k end end
    for k in pairs(now) do if before[k] == nil then diff[#diff + 1] = k end end
    check("5 只換那兩支、只新增兩個 marker，其他成員原樣", #diff == 0, table.concat(diff, ","))
    world(true, false)
    check("5 單人（isServer 是 false）同樣生效", hundred(11.8) == 100 and stillborn(12.625) == 0.5)
    local inner = ButcheringUtil.getPartChance
    ButcheringUtil.getPartChance = function(...) return inner(...) end
    run("fix")
    check("5 後載 MOD 包住我們：照常封頂、不再多包", hundred(11.8) == 100 and ButcheringUtil.MDFX_ButcherYieldCap_getPartChance == inner)
    for _, name in ipairs({ "getPartChance", "addAnimalPart" }) do
        local other = name == "getPartChance" and "addAnimalPart" or "getPartChance"
        for _, source in ipairs({ "foo", "override", "user" }) do
            resetEnv()
            from(source, "function ButcheringUtil." .. name .. "() return 500 end")
            local foreign = ButcheringUtil[name]
            run("fix")
            check("5 " .. name .. " 是別的 MOD 的（" .. source .. "）：不碰、印一行，另一支照裝", ButcheringUtil[name] == foreign
                and ButcheringUtil["MDFX_ButcherYieldCap_" .. name] == nil and #S.prints == 1
                and S.printCount("MDFX_ButcherYieldCap NOT installed for ButcheringUtil." .. name .. ": it comes from " .. PATHS[source] .. ", not vanilla") == 1
                and ButcheringUtil["MDFX_ButcherYieldCap_" .. other] == ButcheringUtil[other], table.concat(S.prints, " | "))
        end
        resetEnv()
        ButcheringUtil[name] = "not a function"
        ok = pcall(run, "fix")
        check("5 " .. name .. " 不是函式：不包、印一行 NOT installed，另一支照裝", ok and ButcheringUtil[name] == "not a function"
            and S.printCount("NOT installed: vanilla ButcheringUtil." .. name) == 1 and #S.prints == 1
            and ButcheringUtil["MDFX_ButcherYieldCap_" .. other] == ButcheringUtil[other], table.concat(S.prints, " | "))
    end
    resetEnv()
    getFilenameOfClosure = function() return nil end
    before = ButcheringUtil.getPartChance
    run("fix")
    check("5 查不到來源：兩支都不包", ButcheringUtil.getPartChance == before and S.printCount("it has no known source") == 2 and #S.prints == 2)
    resetEnv()
    ButcheringUtil = nil
    ok = pcall(run, "fix")
    check("5 表不存在：不炸、不建假表", ok and ButcheringUtil == nil and S.printCount("NOT installed") == 2)

    -- 6 ───────────────────────────────────────────────────────────
    section("[6] 診斷")
    world(true)
    for _, x in ipairs({ 0.3, 1, 1.4 }) do hundred(x) end
    stillborn(0.9)
    check("6 正常動物不印", #S.prints == 0, table.concat(S.prints, " | "))
    for _ = 1, 3 do hundred(11.8) stillborn(12.625) end
    check("6 兩種各印一行、帶前綴與條目名", S.printCount("a meat quality chance of 337% was held at 100%") == 1 and S.printCount("a cowcalf died at 12.6 times its full pregnancy") == 1
        and #S.prints == 2 and S.printCount("[MinidoracatFixes] MDFX_ButcherYieldCap") == 2 and S.printCount("See docs/fixes.md MDFX_ButcherYieldCap") == 2, table.concat(S.prints, " | "))
    check("6 診斷不寫原版 <檔名>.lua:<行號>", not S.printed(".lua:"))

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = true },
    { name = "機率不封頂", from = 'type(chance) == "number" and chance > 100', to = "false" },
    { name = "封頂值改 110", from = "return 100\n", to = "return 110\n" },
    { name = "低於 100 也改 100", from = "chance > 100", to = "chance > 60" },
    { name = "超過 101 才封", from = "chance > 100", to = "chance > 101" },
    { name = "超過 100.1 才封", from = "chance > 100", to = "chance > 100.1" },
    { name = "參數缺值時自己拋錯", from = "local chance = original(...)", to = 'if select(2, ...) == nil then error("wrapper") end local chance = original(...)' },
    { name = "比例不是數字時自己拋錯", from = "pcall(capStillbornSize, carcass)", to = 'pcall(capStillbornSize, carcass) if carcass:getModData().pregnancyTime == "bad" then error("wrapper") end' },
    { name = "原版某種肉的第二級變 80%", src = "parts", from = '{item = "Base.Venison", baseChance = 50', to = '{item = "Base.Venison", baseChance = 80' },
    { name = "原版某種肉的最後一級有機率", src = "parts", from = '{item = "Base.Venison", hungerBoost = 1', to = '{item = "Base.Venison", baseChance = 80, hungerBoost = 1' },
    { name = "只封 10 級", from = "chance > 100", to = "chance > 100 and select(4, ...):getPerkLevel() == 10" },
    { name = "死亡 12～13 小時照原版", from = "chance > 100", to = "chance > 108.4" },
    { name = "不看回傳是不是數字", from = 'type(chance) == "number" and ', to = "" },
    { name = "只傳四個參數", from = "local chance = original(...)", to = "local a, b, c, d = ... local chance = original(a, b, c, d)" },
    { name = "死胎不封頂", from = "ratio > 1 then", to = "false then" },
    { name = "死胎比例封在 2", from = 'md["pregnancyTime"] = 1\n', to = 'md["pregnancyTime"] = 2\n' },
    { name = "足月以下也改成足月", from = "ratio > 1 then", to = "ratio > 0.3 then" },
    { name = "超過 1.04 才封", from = "ratio > 1 then", to = "ratio > 1.04 then" },
    { name = "比例不先看型別", from = 'type(ratio) == "number" and ', to = "" },
    { name = "鉤上的死胎不封", from = "pcall(capStillbornSize, carcass)", to = 'if instanceof(carcass, "IsoDeadBody") then pcall(capStillbornSize, carcass) end' },
    { name = "沒懷孕也改", from = 'md["wasPregnant"] and ', to = "" },
    { name = "死胎封頂不包 pcall", from = "pcall(capStillbornSize, carcass)", to = "capStillbornSize(carcass)" },
    { name = "少傳時不明傳 nil", from = 'if select("#", ...) == 0 then return original(part, player, carcass, nil) end', to = "" },
    { name = "把 fromGround 丟掉", from = "return original(part, player, carcass, ...)", to = "return original(part, player, carcass, nil)" },
    { name = "丟掉多出來的參數", from = "return original(part, player, carcass, ...)", to = "return original(part, player, carcass, (...))" },
    { name = "不傳回原函式的值", from = "return original(part, player, carcass, ...)", to = "original(part, player, carcass, ...)" },
    { name = "不看形狀", from = 'if type(current) ~= "function" then', to = "if not current then" },
    { name = "不看 marker", from = "elseif ButcheringUtil[marker] ~= current then", to = "else" },
    { name = "不看來源", from = "if vanilla then", to = "if true then" },
    { name = "來源不看 /mods/", from = ' or string.find(path, "/mods/", 1, true) then', to = " then" },
    { name = "來源不看檔名", from = "string.sub(path, -#VANILLA_FILE) ~= VANILLA_FILE or ", to = "" },
    { name = "查不到來源當原版", from = 'return false, "it has no known source"', to = "return true" },
    { name = "只在多人伺服器裝", from = "for method, wrap in pairs(wrappers) do", to = "for method, wrap in pairs(isServer() and wrappers or {}) do" },
    { name = "動到別的成員", from = "for method, wrap in pairs(wrappers) do", to = "ButcheringUtil.getAnimalBones = nil for method, wrap in pairs(wrappers) do" },
    { name = "診斷沒有條目名", from = ' .. " See docs/fixes.md " .. NAME)\nend', to = ")\nend" },
}

local function mutate(m)
    local srcs = {}
    for k, v in pairs(SOURCES) do srcs[k] = v end
    if m.whole then
        srcs.fix = ""
        return srcs
    end
    local key = m.src or "fix"
    local s, e = srcs[key]:find(m.from, 1, true)
    if not s then return nil, "pattern not found: " .. m.from end
    if srcs[key]:find(m.from, e + 1, true) then return nil, "pattern not unique: " .. m.from end
    srcs[key] = srcs[key]:sub(1, s - 1) .. m.to .. srcs[key]:sub(e + 1)
    return srcs
end

if arg and arg[1] == "--mutants" then
    local _, base = runSuite(SOURCES, true)
    print = realPrint
    if base > 0 then realPrint("baseline has " .. base .. " failed checks") os.exit(1) end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if srcs and not load(srcs.fix) then srcs, why = nil, "mutant does not compile" end
        if not srcs then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if ok and failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m.name, checks))
            else
                realPrint(string.format("  KILLED    %s（%s）", m.name,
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
