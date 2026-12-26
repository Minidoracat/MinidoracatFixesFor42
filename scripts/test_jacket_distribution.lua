-- MDFX_JacketDistribution 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_jacket_distribution.lua [--mutants]
-- 先跑不帶 --mutants 的確認全綠：基準有紅的時候 mutants 會全部顯示 KILLED，是假的。
-- 照載本機遊戲的原版 server/Items/ProceduralDistributions.lua（PZ_HOME 可改安裝目錄），
-- 引擎怎麼讀清單照 ItemPickerJava.java:395-417 重寫一份：兩格兩格讀，名稱是字串、權重是數字才收，不合就跳過。
local SRC_PATH = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/"
    .. "42/media/lua/server/Fixes/MDFX_JacketDistribution.lua"
local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"
local VANILLA = PZ_HOME .. "/media/lua/server/Items/ProceduralDistributions.lua"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCE = readFile(SRC_PATH)
local VANILLA_SRC = readFile(VANILLA)
local realPrint = print
local loadSource = loadstring or load

local prints, handlers

local function parse(items)
    local out = {}
    for i = 1, #items, 2 do
        if type(items[i]) == "string" and type(items[i + 1]) == "number" then
            out[#out + 1] = items[i] .. "=" .. items[i + 1]
        end
    end
    return out
end
local function joined(items) return table.concat(parse(items), ",") end
local function has(items, entry)
    for _, e in ipairs(parse(items)) do
        if e == entry then return true end
    end
    return false
end
local function jackets() return ProceduralDistributions.list.ClothingStorageAllJackets end
local function append(...)
    for i = 1, select("#", ...) do table.insert(jackets().items, (select(i, ...))) end
end
local function fire()
    for _, h in ipairs(handlers) do h() end
end
local function printed(needle)
    local n = 0
    for _, line in ipairs(prints) do
        if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
end
local function newWorld(o)
    prints, handlers = {}, {}
    MDFX_JacketDistribution = nil
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        prints[#prints + 1] = table.concat(parts, "\t")
    end
    Events = (o and o.noEvent) and {} or { OnInitWorld = { Add = function(fn) handlers[#handlers + 1] = fn end } }
    ProceduralDistributions = nil
    -- 原版檔引用的雜物表與包包表，內容和這張清單無關
    ClutterTables = setmetatable({}, { __index = function() return {} end })
    BagsAndContainers = ClutterTables
    assert(loadSource(VANILLA_SRC, "vanilla"))()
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
        assert(loadSource(src, "MDFX_JacketDistribution"))()
    end

    -- 0 原版重現：29 格、最後一格是 7；接在後面的讀不到，原版 14 組照讀
    newWorld()
    local before = joined(jackets().items)
    check("0 原版 29 格、最後是 7", #jackets().items == 29 and jackets().items[29] == 7, #jackets().items)
    check("0 原版讀得到 14 組", #parse(jackets().items) == 14)
    append("Base.Spoon", 100)
    check("0 接在後面的讀不到", not has(jackets().items, "Base.Spoon=100") and joined(jackets().items) == before)

    -- 1 事件不在：不安裝、印一行；載入當下不動清單
    load({ noEvent = true })
    check("1 沒有 OnInitWorld：印 NOT installed、不動", printed("NOT installed") == 1 and #jackets().items == 29)
    load()
    check("1 載入時不動清單、不印", #handlers == 1 and #jackets().items == 29 and #prints == 0)
    assert(loadSource(src, "MDFX_JacketDistribution"))()
    check("1 重複載入不再掛", #handlers == 1)

    -- 2 沒有 MOD：只拿掉 7，其他全部一樣，用的還是同一張表
    load()
    local list, items, rolls, junk = jackets(), jackets().items, jackets().rolls, jackets().junk
    fire()
    check("2 28 格、14 組和原版一模一樣（名稱、權重、順序）", #items == 28 and joined(items) == before, joined(items))
    check("2 同一張表，rolls、isShop、junk 沒動", jackets() == list and list.items == items and list.rolls == rolls
        and list.isShop == true and list.junk == junk)
    check("2 記一行、後面 0 組", #prints == 1 and printed("(entry 29)") == 1 and printed("list; 0 item(s)") == 1
        and printed("[MinidoracatFixes] MDFX_JacketDistribution ") == 1, prints[1])
    check("2 記到一次", MDFX_JacketDistribution.removed == 1)
    fire()
    check("2 再進一次世界：不再拿、不再印", #items == 28 and #prints == 1 and MDFX_JacketDistribution.removed == 1, #items)

    -- 3 MOD 先接（載入檔案時）：全部接得回來
    load()
    append("Base.Spoon", 100, "Mod.CoatA", 0.5, "Mod.CoatB", 3)
    fire()
    check("3 先接三組：都讀得到、原版在前面不變",
        joined(jackets().items) == before .. ",Base.Spoon=100,Mod.CoatA=0.5,Mod.CoatB=3", joined(jackets().items))
    check("3 記後面 3 組", printed("; 3 item(s)") == 1, prints[1])

    -- 4 MOD 後接（世界載入後才接、自己重讀清單）
    load()
    fire()
    append("Base.Spoon", 100)
    check("4 後接：讀得到", joined(jackets().items) == before .. ",Base.Spoon=100")

    -- 5 別的 MOD 已經拿掉 7（之後又接了東西）、官方修好：不動、不印
    for _, extra in ipairs({ false, true }) do
        load()
        table.remove(jackets().items, 29)
        if extra then append("Base.Spoon", 100) end
        local now = joined(jackets().items)
        fire()
        check("5 已經修好" .. (extra and "、又接了東西" or "") .. "：不動、不印",
            joined(jackets().items) == now and #jackets().items == (extra and 30 or 28) and #prints == 0, #jackets().items)
    end

    -- 6 MOD 在最前面插一組：位置變成 31，照樣找得到
    load()
    table.insert(jackets().items, 1, 5)
    table.insert(jackets().items, 1, "Mod.First")
    fire()
    check("6 前面插一組：拿掉第 31 格", joined(jackets().items) == "Mod.First=5," .. before and #jackets().items == 30
        and printed("(entry 31)") == 1, prints[1])

    -- 7 MOD 改過權重（More Loot Settings 會改）：照樣拿掉
    load()
    jackets().items[28] = 3
    append("Base.Spoon", 100)
    fire()
    check("7 改過權重也拿得掉", has(jackets().items, "Jacket_WhiteTINT=3") and has(jackets().items, "Base.Spoon=100"))

    -- 8 別的 MOD 用補一格的方式對齊（7 後面補一個 0）：拿掉會讓之後接的又錯開，不動
    load()
    append(0)
    fire()
    append("Base.Spoon", 100)
    check("8 補一格的修法：不動、之後接的讀得到", #jackets().items == 32 and has(jackets().items, "Base.Spoon=100"), #jackets().items)
    check("8 記一行 NOT installed", #prints == 1 and printed("NOT installed") == 1)

    -- 9 後面接的東西自己就配不成對、多出來的不是 7、前面不是那件外套、開頭就壞：都不動
    local function untouched(label, change)
        load()
        change(jackets().items)
        local now, n = joined(jackets().items), #jackets().items
        fire()
        check("9 " .. label .. "：不動、記一行 NOT installed", joined(jackets().items) == now and #jackets().items == n
            and #prints == 1 and printed("NOT installed") == 1 and MDFX_JacketDistribution.removed == 0, prints[1])
    end
    untouched("後面多一格", function() append("Base.Spoon", 100, 8) end)
    untouched("後面的權重是字串", function() append("Base.Spoon", "100") end)
    untouched("後面的名稱是表", function() append({}, 100) end)
    untouched("多出來的是 8", function(t) t[29] = 8 end)
    untouched("前面不是那件外套", function(t) t[27] = "Jacket_Other" end)
    untouched("開頭就不是名稱", function(t) table.insert(t, 1, 7) end)
    -- 遊戲的 # 是二分找的，兩種都只數到 29（KahluaUtil.len）；標準 Lua 數第一種是 31、第二種是 29
    for _, at in ipairs({ 31, 40 }) do
        untouched("後面跳過幾格才有內容（第 " .. at .. " 格）", function(t) t[at] = 5 end)
        check("9 第 29、" .. at .. " 格都還在", jackets().items[29] == 7 and jackets().items[at] == 5)
    end

    -- 9 別的 MOD 在清單裡另外記了名稱（不是數字的鍵）：照樣拿掉 7
    load()
    append("Base.Spoon", 100)
    jackets().items.source = "Mod"
    fire()
    check("9 清單裡有文字的鍵：照樣拿掉 7、那個鍵還在", joined(jackets().items) == before .. ",Base.Spoon=100"
        and jackets().items.source == "Mod" and #prints == 1 and printed("; 1 item(s)") == 1, prints[1])

    -- 10 別張清單不碰
    load()
    local copy = {}
    for name, l in pairs(ProceduralDistributions.list) do
        if name ~= "ClothingStorageAllJackets" and type(l.items) == "table" then
            copy[name] = #l.items .. ":" .. joined(l.items)
        end
    end
    fire()
    local same = true
    for name, l in pairs(ProceduralDistributions.list) do
        if copy[name] and copy[name] ~= #l.items .. ":" .. joined(l.items) then same = false end
    end
    check("10 其他清單不變", same and next(copy) ~= nil)

    -- 11 整張清單被 MOD 拿掉或換成別的形狀：不拋錯（引擎在 pcall 裡也會印錯誤堆疊、加錯誤數）、印一行
    for label, change in pairs({
        ["沒有 list"] = function() ProceduralDistributions.list = nil end,
        ["沒有這張清單"] = function() ProceduralDistributions.list.ClothingStorageAllJackets = nil end,
        ["沒有 items"] = function() jackets().items = nil end,
        ["沒有 ProceduralDistributions"] = function() ProceduralDistributions = nil end,
    }) do
        load()
        change()
        local thrown, realPcall = 0, pcall
        pcall = function(f, ...)
            local ok, err = realPcall(f, ...)
            if not ok then thrown = thrown + 1 end
            return ok, err
        end
        local ok = realPcall(fire)
        pcall = realPcall
        check("11 " .. label .. "：不拋錯、印一行 NOT installed", ok and thrown == 0 and #prints == 1 and printed("NOT installed") == 1, prints[1])
    end

    -- 12 想不到的錯：不外洩、印一行
    load()
    setmetatable(jackets(), { __index = function() error("boom") end })
    jackets().items = nil
    local ok12 = pcall(fire)
    check("12 想不到的錯：不外洩、印一行 NOT installed", ok12 and #prints == 1 and printed("NOT installed") == 1 and printed("boom") == 1, prints[1])

    return checks, failures
end

local MUTANTS = {
    { name = "拿掉防重複載入", subs = { { "if MDFX_JacketDistribution then return end", "" } } },
    { name = "不看事件在不在", subs = { { "if not (event and event.Add) then", "event = event or { Add = function() end }\nif not event then" } } },
    { name = "載入時就動", subs = { { "event.Add(function()", "align()\nevent.Add(function()" } } },
    { name = "不看是不是 7", subs = { { "items[at] ~= 7 or ", "" } } },
    { name = "不看前面是哪一件", subs = { { "items[at - 2] ~= \"Jacket_WhiteTINT\" or ", "" } } },
    { name = "不看後面配不配得起來", subs = { { " or firstBroken(items, at + 1) or", " or" } } },
    { name = "只看後面有沒有名稱", subs = { { " or firstBroken(items, at + 1) or", " or type(items[at + 2]) == \"string\" or" } } },
    { name = "不看後面有沒有跳過一格", subs = { { " or hasGap(items) then", " then" } } },
    { name = "跳格檢查不看鍵的型別", subs = { { "if type(k) == \"number\" and k > #items then", "if k > #items then" } } },
    { name = "不先看清單在不在", subs = { { "    if type(items) ~= \"table\" then\n", "    if false then\n" } } },
    { name = "不看 list 在不在", subs = { { "local jackets = lists and lists.ClothingStorageAllJackets", "local jackets = lists.ClothingStorageAllJackets" } } },
    { name = "成對判斷不看權重", subs = { { " or type(items[i + 1]) ~= \"number\" then return i end", " then return i end" } } },
    { name = "成對判斷不看名稱", subs = { { "if type(items[i]) ~= \"string\" or type(items[i + 1]) ~= \"number\" then return i end", "if type(items[i + 1]) ~= \"number\" then return i end" } } },
    { name = "固定刪第 29 格", subs = { { "    table.remove(items, at)\n", "    table.remove(items, 29)\n" } } },
    { name = "刪最後一格", subs = { { "    table.remove(items, at)\n", "    table.remove(items)\n" } } },
    { name = "連後面一格一起刪", subs = { { "    table.remove(items, at)\n", "    table.remove(items, at)\n    table.remove(items, at)\n" } } },
    { name = "不刪", subs = { { "    table.remove(items, at)\n", "" } } },
    { name = "已經對齊也照樣往下", subs = { { "    if not at then return end\n", "    at = at or #items\n" } } },
    { name = "認不得時不印", subs = { { "        say(\"NOT installed: the ClothingStorageAllJackets list has", "        local _ = (\"NOT installed: the ClothingStorageAllJackets list has" } } },
    { name = "不計次數", subs = { { "    G.removed = G.removed + 1\n", "" } } },
    { name = "拿掉 pcall", subs = { { "local ok, err = pcall(align)", "local ok, err = true, align()" } } },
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
