-- MDFX_LootSettingsSync 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_loot_settings_sync.lua [--mutants]（要 Lua 5.3 以上：string.pack 轉 float）
-- 先跑不帶 --mutants 的確認全綠：基準有紅的時候 mutants 會全部顯示 KILLED，是假的。
-- 假引擎照 42.23.0 反編譯快照，和修復檔的對照表分開寫：
--   * SandboxOptions：選項是 double，物件固定不換（SandboxOptions.java:55、:83-103）
--   * ItemPickerJava.InitSandboxLootSettings：21 個選項各轉成 float 抄進副本（ItemPickerJava.java:462-485）
--   * getLootModifierFromType：認得的類別回自己那份，其他字串一律回 other（:1507-1552）；Generator 現讀設定
local SRC_PATH = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/"
    .. "42/media/lua/server/Fixes/MDFX_LootSettingsSync.lua"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCE = readFile(SRC_PATH)
local realPrint = print
local loadSource = loadstring or load

local function float(v) return (string.unpack("f", string.pack("f", v))) end

-- 引擎端的對照（類別 → 選項名），逐行抄自 ItemPickerJava.java:463-484 與 :1507-1552
local ENGINE = {
    Food = "FoodLootNew", Weapon = "WeaponLootNew", RangedWeapon = "RangedWeaponLootNew", Ammo = "AmmoLootNew",
    CannedFood = "CannedFoodLootNew", Literature = "LiteratureLootNew", SurvivalGears = "SurvivalGearsLootNew",
    Medical = "MedicalLootNew", Mechanics = "MechanicsLootNew", Clothing = "ClothingLootNew",
    Container = "ContainerLootNew", Key = "KeyLootNew", Media = "MediaLootNew", Memento = "MementoLootNew",
    Cookware = "CookwareLootNew", Material = "MaterialLootNew", Farming = "FarmingLootNew", Tool = "ToolLootNew",
    SkillBook = "SkillBookLoot", RecipeResource = "RecipeResourceLoot",
}
local OTHER = "OtherLootNew"
local UNRELATED = { "GeneratorSpawning", "RollsMultiplier", "NormalLootFactor", "Zombies" }

local W

local function newWorld(o)
    o = o or {}
    W = { prints = {}, handlers = {}, options = {}, used = {}, inits = 0, reads = 0, modReads = 0, forbidden = 0 }
    MDFX_LootSettingsSync = nil
    local function addOption(name, value)
        local opt = { value = value }
        if o.noGetValue ~= name then function opt:getValue() W.reads = W.reads + 1; return self.value end end
        W.options[name] = opt
    end
    for _, name in pairs(ENGINE) do addOption(name, 0.6) end
    addOption(OTHER, 0.6)
    for _, name in ipairs(UNRELATED) do addOption(name, 1) end
    if o.missing then W.options[o.missing] = nil end
    if o.notNumber then W.options[o.notNumber].value = "0.6" end

    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        W.prints[#W.prints + 1] = table.concat(parts, "\t")
    end
    local mode = o.mode or "server"
    isServer = function() return mode == "server" end
    isClient = function() return mode == "client" end
    Events = o.noEvent and {} or { OnTickEvenPaused = { Add = function(fn) W.handlers[#W.handlers + 1] = fn end } }
    -- 沙盒的 Lua 表故意停在舊值：getSandboxOptions():set() 不會更新它
    SandboxVars = {}
    for name in pairs(W.options) do SandboxVars[name] = 0.6 end
    PZMath = not o.noMath and { clampFloat = function(v, lo, hi)
        v, lo, hi = float(v), float(lo), float(hi)
        return v < lo and lo or (v > hi and hi or v)
    end } or nil
    local function forbidden() W.forbidden = W.forbidden + 1 end
    IsoWorld = { parseDistributions = forbidden }
    ItemPickerJava = {
        Parse = forbidden,
        InitSandboxLootSettings = function()
            W.inits = W.inits + 1
            W.used.other = float(W.options[OTHER].value)
            for kind, name in pairs(ENGINE) do W.used[kind] = float(W.options[name].value) end
        end,
        getLootModifierFromType = function(kind)
            W.modReads = W.modReads + 1
            if kind == "Generator" then return W.options.GeneratorSpawning.value end
            return W.used[kind] or W.used.other
        end,
    }
    if o.noPicker then ItemPickerJava[o.noPicker] = nil end
    local sandbox = {}
    if not o.noByName then function sandbox:getOptionByName(name) return W.options[name] end end
    getSandboxOptions = not o.noSandbox and function() return not o.nilSandbox and sandbox or nil end or nil
    if not o.missing and not o.noPicker then
        ItemPickerJava.InitSandboxLootSettings()
        W.inits = 0
    end
end

local function set(name, value) W.options[name].value = value end
local function tick(n)
    for _ = 1, n or 1 do
        for _, h in ipairs(W.handlers) do h() end
    end
end
local function printed(needle)
    local n = 0
    for _, line in ipairs(W.prints) do
        if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
end
-- 每個類別引擎用的倍率都等於設定值
local function aligned()
    for kind, name in pairs(ENGINE) do
        if W.used[kind] ~= float(W.options[name].value) then return false, kind end
    end
    return W.used.other == float(W.options[OTHER].value), "Other"
end

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label,
                (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or ""))
        end
    end
    local function load(o)
        newWorld(o)
        assert(loadSource(src, "MDFX_LootSettingsSync"))()
    end

    -- 0 假引擎重現原版：改了設定，伺服器用的倍率不跟
    newWorld()
    set("ClothingLootNew", 0)
    check("0 原版：設定 0、引擎仍用 0.6", W.used.Clothing == float(0.6) and not aligned())

    -- 1 端別
    for _, mode in ipairs({ "client", "sp" }) do
        load({ mode = mode })
        check("1 " .. mode .. "：不掛事件、不印", #W.handlers == 0 and #W.prints == 0)
    end

    -- 2 引擎形狀不符：不安裝、印一行
    for _, c in ipairs({ { "noEvent", true }, { "noMath", true }, { "noSandbox", true },
        { "noPicker", "InitSandboxLootSettings" }, { "noPicker", "getLootModifierFromType" },
        { "nilSandbox", true }, { "noByName", true }, { "noGetValue", "FoodLootNew" },
        { "missing", "ClothingLootNew" }, { "missing", "RecipeResourceLoot" }, { "notNumber", "ToolLootNew" } }) do
        local loaded, why = pcall(load, { [c[1]] = c[2] })
        check("2 " .. c[1] .. " " .. tostring(c[2]) .. "：不拋錯、不安裝、印 NOT installed" .. (loaded and "" or (" — " .. tostring(why))),
            loaded and #W.handlers == 0 and #W.prints == 1 and printed("NOT installed") == 1, W.prints[1])
    end

    -- 3 只掛一次；正常開機不重抄、不印
    load()
    check("3 掛一個事件", #W.handlers == 1)
    assert(loadSource(src, "MDFX_LootSettingsSync"))()
    check("3 重複載入不再掛", #W.handlers == 1)
    tick(5)
    check("3 設定沒變：不重抄、不印", W.inits == 0 and #W.prints == 0 and MDFX_LootSettingsSync.synced == 0, W.inits)

    -- 4 第一次核對過之後，每次更新只讀 21 個設定值，不再問引擎
    W.reads, W.modReads = 0, 0
    tick(10)
    check("4 平常每次 21 次讀取、不問引擎", W.reads == 210 and W.modReads == 0, W.reads .. "/" .. W.modReads)

    -- 5 21 個類別逐個改：各重抄一次，引擎跟上
    load()
    tick()
    local n = 0
    local names = { OTHER }
    for _, name in pairs(ENGINE) do names[#names + 1] = name end
    for _, name in ipairs(names) do
        set(name, 1.5)
        tick()
        n = n + 1
        check("5 改 " .. name .. "：重抄一次、跟上", W.inits == n and aligned(), W.inits)
        tick(3)
        check("5 " .. name .. " 之後不再重抄", W.inits == n, W.inits)
    end
    check("5 共 21 個類別、記到 21 次", n == 21 and MDFX_LootSettingsSync.synced == 21, n)
    check("5 不重讀清單", W.forbidden == 0)

    -- 6 衣物 0.6 → 0 → 0.6；log 只有第一次一行
    load()
    tick()
    set("ClothingLootNew", 0)
    tick()
    check("6 改成 0：引擎用 0", W.used.Clothing == 0 and W.inits == 1)
    check("6 記一行：類別、舊倍率、新設定", #W.prints == 1 and printed("(Clothing 0.6000 -> 0.0000)") == 1
        and printed("[MinidoracatFixes] MDFX_LootSettingsSync ") == 1, W.prints[1])
    set("ClothingLootNew", 0.6)
    tick()
    check("6 改回 0.6：引擎跟上、不再印", W.used.Clothing == float(0.6) and W.inits == 2 and #W.prints == 1, #W.prints)

    -- 7 一次改好幾項只重抄一次
    load()
    tick()
    for _, name in pairs(ENGINE) do set(name, 2) end
    tick()
    check("7 同時改 20 項：重抄一次", W.inits == 1 and aligned(), W.inits)

    -- 8 連按兩次套用（同樣的值再寫一次）、改了又在同一次更新前改回來：不重抄
    load()
    tick()
    set("FoodLootNew", 0.2)
    tick()
    set("FoodLootNew", 0.2)
    tick(2)
    check("8 同樣的值再套用一次：不重抄", W.inits == 1, W.inits)
    set("FoodLootNew", 3)
    set("FoodLootNew", 0.2)
    tick()
    check("8 改了又改回：不重抄", W.inits == 1, W.inits)

    -- 9 只改無關的設定：不重抄
    load()
    tick()
    for _, name in ipairs(UNRELATED) do set(name, 4) end
    tick(3)
    check("9 發電機、擲骰倍率、各檔倍率、殭屍數量：不重抄", W.inits == 0 and #W.prints == 0, W.inits)

    -- 10 開機途中就改了（第一次核對之前）：第一次更新就接住
    load()
    set("ToolLootNew", 0.1)
    tick()
    check("10 第一次核對前改的也接得住", W.inits == 1 and aligned(), W.inits)

    -- 11 別的 MOD 改完自己重抄過：不再抄
    load()
    tick()
    set("KeyLootNew", 0)
    ItemPickerJava.InitSandboxLootSettings()
    W.inits = 0
    tick(3)
    check("11 已經被重抄過：不再抄、不印", W.inits == 0 and #W.prints == 0, W.inits)

    -- 12 0 和極小的正數不同（抽物品時 0 是完全不出現）
    load()
    tick()
    set("AmmoLootNew", 0)
    tick()
    set("AmmoLootNew", 0.0000005)
    tick()
    check("12 0 → 0.0000005 要重抄", W.inits == 2 and W.used.Ammo == float(0.0000005), W.inits)
    set("AmmoLootNew", 0)
    tick()
    check("12 0.0000005 → 0 要重抄", W.inits == 3 and W.used.Ammo == 0, W.inits)

    -- 13 上限 4 與超過上限（官方放寬範圍）都照樣精確
    load()
    tick()
    set("MediaLootNew", 4)
    tick()
    set("MediaLootNew", 12.3)
    tick(3)
    check("13 4 與 12.3：各重抄一次、不停用", W.inits == 2 and aligned() and printed("disabled") == 0, W.inits)

    -- 14 重抄沒有效果（別的 MOD 換掉、或 Java 出錯被引擎吞掉）：停用、記一行，不再呼叫
    load()
    tick()
    local calls = 0
    ItemPickerJava.InitSandboxLootSettings = function() calls = calls + 1 end
    set("WeaponLootNew", 1)
    tick(5)
    check("14 沒有效果：只試一次、停用、記一行", calls == 1 and #W.prints == 1
        and printed("disabled: Weapon loot still uses 0.6000 instead of 1.0000") == 1, calls .. " " .. tostring(W.prints[1]))

    -- 15 只抄到一部分：停用
    load()
    tick()
    ItemPickerJava.InitSandboxLootSettings = function() calls = calls + 1; W.used.Food = float(W.options.FoodLootNew.value) end
    calls = 0
    set("FoodLootNew", 1)
    set("ToolLootNew", 1)
    tick(5)
    check("15 只抄到一部分：只試一次、停用", calls == 1 and printed("disabled: Tool") == 1, W.prints[1])

    -- 16 別的 MOD 之後換上的 Init 也要用到（不快取舊函式）
    load()
    tick()
    local old, wrapped = ItemPickerJava.InitSandboxLootSettings, 0
    ItemPickerJava.InitSandboxLootSettings = function() wrapped = wrapped + 1; old() end
    set("FoodLootNew", 1)
    tick()
    check("16 呼叫的是當下那支", wrapped == 1 and aligned())

    -- 18 重抄途中設定又被改回上次核對過的值（別的 MOD 包住 Init）：21 類全部重新核對，對不上就停用
    load()
    tick()
    local real, n18 = ItemPickerJava.InitSandboxLootSettings, 0
    ItemPickerJava.InitSandboxLootSettings = function() n18 = n18 + 1; real(); set("FoodLootNew", 0.6) end
    set("FoodLootNew", 0)
    tick(5)
    check("18 重抄後設定被改回：只試一次、停用、不報成功", n18 == 1 and #W.prints == 1
        and printed("disabled: Food loot still uses 0.0000 instead of 0.6000") == 1, n18 .. " " .. tostring(W.prints[1]))

    -- 19 有一類的設定不是有效數字（NaN）：不抄進引擎、停用、記那一類；前面的類別同時有變也一樣
    load()
    tick()
    set("FoodLootNew", 1)
    set("RecipeResourceLoot", 0 / 0)
    tick(5)
    check("19 NaN：不重抄、停用、記一行", W.inits == 0 and W.used.RecipeResource == float(0.6) and #W.prints == 1
        and printed("disabled: the RecipeResource loot setting is not a valid number") == 1, W.inits .. " " .. tostring(W.prints[1]))

    load()
    tick()
    set("RecipeResourceLoot", 0 / 0)
    tick(5)
    check("19 只有那一類變：一樣不重抄、停用、記一行", W.inits == 0 and #W.prints == 1
        and printed("disabled: the RecipeResource loot setting is not a valid number") == 1, W.inits .. " " .. tostring(W.prints[1]))

    -- 20 別的 MOD 讓引擎的倍率和設定不同：平常不改回去；別類的設定變了，一起照設定重抄
    load()
    tick()
    W.used.Food = 3
    tick(3)
    check("20 引擎的倍率和設定不同：不主動改回去", W.inits == 0 and W.used.Food == 3 and #W.prints == 0, W.inits)
    set("ToolLootNew", 1)
    tick()
    check("20 別類的設定變了：21 類一起照設定", W.inits == 1 and aligned(), W.inits)
    load()
    W.used.Food = 3
    tick()
    check("20 開機後第一次核對：照設定", W.inits == 1 and aligned(), W.inits)

    -- 21 重抄之後，別的 MOD 把設定沒變的另一類改掉：也查得到
    load()
    tick()
    local real21, n21 = ItemPickerJava.InitSandboxLootSettings, 0
    ItemPickerJava.InitSandboxLootSettings = function() n21 = n21 + 1; real21(); W.used.Food = 3 end
    set("ToolLootNew", 1)
    tick(5)
    check("21 重抄後別類對不上：只試一次、停用、不報成功", n21 == 1 and #W.prints == 1
        and printed("disabled: Food loot still uses 3.0000 instead of 0.6000") == 1, n21 .. " " .. tostring(W.prints[1]))

    -- 17 出錯：不外洩、停用、記一行
    load()
    tick()
    ItemPickerJava.InitSandboxLootSettings = function() error("boom") end
    set("FoodLootNew", 1)
    local ok = pcall(tick, 3)
    check("17 出錯：不外洩、停用、只記一行", ok and #W.prints == 1 and printed("disabled after an internal error") == 1
        and printed("boom") == 1, W.prints[1])

    return checks, failures
end

local MUTANTS = {
    { name = "拿掉防重複載入", subs = { { "if MDFX_LootSettingsSync then return end", "" } } },
    { name = "不是伺服器也安裝", subs = { { " or not isServer() then return end", " then return end" } } },
    { name = "形狀檢查不看事件", subs = { { "local ready = event and event.Add and picker", "local ready = picker" } } },
    { name = "形狀檢查不看 Init", subs = { { " and picker.InitSandboxLootSettings and", " and" } } },
    { name = "形狀檢查不看 getLootModifierFromType", subs = { { " and picker.getLootModifierFromType\n", "\n" } } },
    { name = "形狀檢查不看 PZMath", subs = { { " and PZMath and PZMath.clampFloat and", " and" } } },
    { name = "形狀檢查不看沙盒是不是 nil", subs = { { "ready = sandbox and sandbox.getOptionByName", "ready = ready and sandbox.getOptionByName" } } },
    { name = "形狀檢查不看 getOptionByName", subs = { { "ready = sandbox and sandbox.getOptionByName", "ready = sandbox" } } },
    { name = "形狀檢查不看選項在不在", subs = { { "if not (option and option.getValue and ", "if not (option.getValue and " } } },
    { name = "形狀檢查不看 getValue", subs = { { "if not (option and option.getValue and ", "if not (option and " } } },
    { name = "形狀檢查不看選項型別", subs = { { " and type(option:getValue()) == \"number\") then", ") then" } } },
    { name = "重抄後只核對觸發的那一類", subs = { { "        r.seen = nil -- 重抄是", "        if r.type == kind then r.seen = nil end -- 重抄是" } } },
    { name = "重抄後只核對有變的", subs = { { "        r.seen = nil -- 重抄是 21 類一起，之後全部重新核對\n", "" } } },
    { name = "不擋 NaN", subs = { { "if v ~= v then", "if false then" } } },
    { name = "NaN 不停用", subs = { { "            disabled = true\n            say(\"disabled: the \"", "            say(\"disabled: the \"" } } },
    { name = "漏掉一個類別", subs = { { "\"Material\", ", "" } } },
    { name = "類別名拼錯（會落到 Other）", subs = { { "used = ItemPickerJava.getLootModifierFromType(r.type)", "used = ItemPickerJava.getLootModifierFromType(r.type == \"Key\" and \"Keys\" or r.type)" } } },
    { name = "讀 SandboxVars", subs = { { "local want = r.option:getValue()", "local want = SandboxVars[OPTION[r.type] or (r.type .. \"LootNew\")]" } } },
    { name = "第一次只記住不比", subs = { { "if want ~= r.seen then", "if r.seen == nil then r.seen = want elseif want ~= r.seen then" } } },
    { name = "不記核對過的值（每次都問引擎）", subs = { { "            r.seen = want\n", "" } } },
    { name = "不轉 float", subs = { { "PZMath.clampFloat(want, want, want)", "want" } } },
    { name = "夾在 0～4", subs = { { "PZMath.clampFloat(want, want, want)", "PZMath.clampFloat(want, 0, 4)" } } },
    { name = "固定容差", subs = { { "if used ~= PZMath.clampFloat(want, want, want) then", "if math.abs(used - want) > 1e-6 then" } } },
    { name = "一致也重抄", subs = { { "    if not kind then return end\n", "" } } },
    { name = "不重抄", subs = { { "    ItemPickerJava.InitSandboxLootSettings()\n", "" } } },
    { name = "改成整份重讀", subs = { { "    ItemPickerJava.InitSandboxLootSettings()\n", "    ItemPickerJava.InitSandboxLootSettings()\n    IsoWorld.parseDistributions()\n" } } },
    { name = "呼叫快取的舊函式", subs = { { "    ItemPickerJava.InitSandboxLootSettings()\n", "    initFn()\n" }, { "local rows = {}", "local initFn = picker and picker.InitSandboxLootSettings\nlocal rows = {}" } } },
    { name = "不計次數", subs = { { "    G.synced = G.synced + 1\n", "" } } },
    { name = "重抄後不復查", subs = { { "    if left then\n", "    if false then\n" } } },
    { name = "沒效果也不停用", subs = { { "    if left then\n        disabled = true\n", "    if left then\n" } } },
    { name = "每次都印", subs = { { "    elseif not logged then", "    else" } } },
    { name = "拿掉 pcall", subs = { { "local ok, err = pcall(G.check)", "local ok, err = true, G.check()" } } },
    { name = "出錯後不停用", subs = { { "    if not ok then\n        disabled = true\n", "    if not ok then\n" } } },
    { name = "停用後照樣執行", subs = { { "    if disabled then return end\n", "" } } },
}

local function applySubs(src, subs)
    for _, sub in ipairs(subs) do
        local from, to = sub[1], sub[2]
        local s, e = src:find(from, 1, true)
        if not s then return nil, "pattern not found: " .. from end
        if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
        src = src:sub(1, s - 1) .. to .. src:sub(e + 1)
    end
    return src
end

if arg and arg[1] == "--mutants" then
    local _, base = runSuite(SOURCE, true)
    print = realPrint
    if base > 0 then
        realPrint("baseline has " .. base .. " failures; run without --mutants first")
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local src, why = applySubs(SOURCE, m.subs)
        if not src or not loadSource(src) then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. tostring(why or "syntax"))
        else
            local ok, checks, failures = pcall(runSuite, src, true)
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

local checks, failures = runSuite(SOURCE, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
