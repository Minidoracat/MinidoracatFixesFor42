-- MDFX_LeatherDistribution 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_leather_distribution.lua [--mutants]
-- 先跑不帶 --mutants 的確認全綠：基準有紅的時候 mutants 會全部顯示 KILLED，是假的。
-- 照載本機遊戲的原版 server/Items/{ProceduralDistributions,Distributions,SuburbsDistributions}.lua（PZ_HOME 可改安裝目錄），
-- 事件順序照 IsoWorld.java:1911-1926：三個 DistributionMerge 之後才是 OnInitWorld。
-- 引擎怎麼抽照 ItemPickerJava.java:839-861：先照權重抽一個名稱，查不到那張清單就什麼都不放。
local SRC_PATH = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/"
    .. "42/media/lua/server/Fixes/MDFX_LeatherDistribution.lua"
local ITEMS = (os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid") .. "/media/lua/server/Items/"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCE = readFile(SRC_PATH)
local realPrint = print
local loadSource = loadstring or load
local VANILLA = {}
for i, name in ipairs({ "ProceduralDistributions", "Distributions", "SuburbsDistributions" }) do
    VANILLA[i] = assert(loadSource(readFile(ITEMS .. name .. ".lua"), name))
end

-- 原版寫錯名稱的 4 處（房間、容器）
local PLACES = { { "bagworkshop", "metal_shelves" }, { "bagworkshop", "other" }, { "leatherworkshop", "other" }, { "upholsteryworkshop", "other" } }

local prints, handlers

local function fire(event)
    for _, h in ipairs(handlers[event] or {}) do h() end
end
local function merge()
    fire("OnPreDistributionMerge")
    fire("OnDistributionMerge")
    fire("OnPostDistributionMerge")
end
local function enterWorld()
    merge()
    fire("OnInitWorld")
end
local function printed(needle)
    local n = 0
    for _, line in ipairs(prints) do
        if line:find(needle, 1, true) then n = n + 1 end
    end
    return n
end
-- 一個容器的抽籤：「名稱=權重/最少/最多」照順序接起來
local function entries(room, container)
    local out = {}
    for i, e in ipairs(SuburbsDistributions[room][container].procList) do
        out[i] = string.format("%s=%s/%s/%s", tostring(e.name), tostring(e.weightChance), tostring(e.min), tostring(e.max))
    end
    return table.concat(out, ",")
end
-- 抽到不存在的清單（容器是空的）佔總權重多少
local function emptyShare(room, container)
    local total, missing = 0, 0
    for _, e in ipairs(SuburbsDistributions[room][container].procList) do
        total = total + e.weightChance
        if not ProceduralDistributions.list[e.name] then missing = missing + e.weightChance end
    end
    return missing / total
end
-- 所有房間的文字快照；names 有給就把裡面的名稱換掉
local function snapshot(names)
    local out = {}
    for room, r in pairs(SuburbsDistributions) do
        for container, c in pairs(type(r) == "table" and r or {}) do
            local procList = type(c) == "table" and c.procList
            for i, e in ipairs(type(procList) == "table" and procList or {}) do
                local fields = {}
                for k, v in pairs(e) do fields[#fields + 1] = k .. "=" .. tostring(k == "name" and names and names[v] or v) end
                table.sort(fields)
                out[#out + 1] = room .. "." .. container .. "[" .. i .. "] " .. table.concat(fields, " ")
            end
        end
    end
    table.sort(out)
    return table.concat(out, "\n")
end
-- 一張清單的內容：輪數、物品與權重、雜物
local function content(list)
    local out = { tostring(list.rolls), tostring(list.isShop), table.concat(list.items, ",") }
    if list.junk then out[#out + 1] = tostring(list.junk.rolls) .. ":" .. table.concat(list.junk.items, ",") end
    return table.concat(out, " ")
end
local function count(name)
    local _, n = snapshot():gsub("name=" .. name .. "%f[^%w_]", "")
    return n
end
local function newWorld(o)
    prints, handlers = {}, {}
    MDFX_LeatherDistribution, Distributions, SuburbsDistributions, ProceduralDistributions = nil, nil, nil, nil
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        prints[#prints + 1] = table.concat(parts, "\t")
    end
    Events = setmetatable({}, { __index = function(_, event)
        if o and o.noEvent and event == "OnInitWorld" then return nil end
        return { Add = function(fn)
            handlers[event] = handlers[event] or {}
            table.insert(handlers[event], fn)
        end }
    end })
    -- 原版檔引用的雜物表與包包表，內容和這幾張清單無關
    ClutterTables = setmetatable({}, { __index = function() return {} end })
    BagsAndContainers = ClutterTables
    for _, chunk in ipairs(VANILLA) do chunk() end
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
        assert(loadSource(src, "MDFX_LeatherDistribution"))()
    end
    local WRONG_LIST = "CrateLeather=60/0/99,CrateLeather_Large=100/0/99"
    local RIGHT_LIST = "CrateLeather=60/0/99,CrateLeatherLarge=100/0/99"

    -- 0 原版重現：4 處寫錯，抽到不存在的清單佔 62.5%；家具作坊寫對，0%
    newWorld()
    enterWorld()
    for _, p in ipairs(PLACES) do
        check("0 原版 " .. p[1] .. "." .. p[2] .. "：62.5% 抽到不存在的清單",
            entries(p[1], p[2]) == WRONG_LIST and emptyShare(p[1], p[2]) == 0.625, entries(p[1], p[2]))
    end
    check("0 原版全部房間只有這 4 處寫錯", count("CrateLeather_Large") == 4, count("CrateLeather_Large"))
    check("0 原版家具作坊寫對", emptyShare("furnitureworkshop", "metal_shelves") == 0 and count("CrateLeatherLarge") == 1)
    local vanilla = snapshot()
    local fixed = snapshot({ CrateLeather_Large = "CrateLeatherLarge" })

    -- 1 事件不在：不安裝、印一行；載入當下不動
    load({ noEvent = true })
    merge()
    check("1 沒有 OnInitWorld：印 NOT installed、不動", printed("NOT installed") == 1 and snapshot() == vanilla)
    load()
    merge()
    check("1 載入時不動、不印", #handlers.OnInitWorld == 1 and snapshot() == vanilla and #prints == 0, prints[1])
    assert(loadSource(src, "MDFX_LeatherDistribution"))()
    check("1 重複載入不再掛", #handlers.OnInitWorld == 1)

    -- 2 改名：只有那 4 個名稱不同，權重、上下限、其他房間都一樣；清單本身是同一張、沒有多一張
    load()
    local large = ProceduralDistributions.list.CrateLeatherLarge
    local before = content(large)
    enterWorld()
    for _, p in ipairs(PLACES) do
        check("2 " .. p[1] .. "." .. p[2] .. "：名稱改對、都抽得到",
            entries(p[1], p[2]) == RIGHT_LIST and emptyShare(p[1], p[2]) == 0, entries(p[1], p[2]))
    end
    check("2 其他全部和原版一模一樣", snapshot() == fixed)
    check("2 沒有動清單、沒有多一張同名的", ProceduralDistributions.list.CrateLeatherLarge == large
        and ProceduralDistributions.list.CrateLeather_Large == nil)
    check("2 清單的輪數、物品、權重和原版一樣", content(large) == before and #large.items == 10, content(large))
    check("2 記一行、4 處", #prints == 1 and printed("renamed 4 loot entries") == 1
        and printed("[MinidoracatFixes] MDFX_LeatherDistribution ") == 1 and MDFX_LeatherDistribution.renamed == 4, prints[1])
    enterWorld()
    check("2 同一份環境再送一次事件：不再改、不再印", snapshot() == fixed and #prints == 1 and MDFX_LeatherDistribution.renamed == 4, #prints)

    -- 3 MOD 地圖的房間照抄原版：一起改；兩個房間共用同一張表只算一次
    load()
    table.insert(Distributions, { mymapworkshop = { crate = { procedural = true, procList = { { name = "CrateLeather_Large", min = 1, max = 2, weightChance = 7 } } } } })
    merge()
    SuburbsDistributions.mymapalias = SuburbsDistributions.mymapworkshop
    fire("OnInitWorld")
    check("3 MOD 房間：名稱改對、權重不變", entries("mymapworkshop", "crate") == "CrateLeatherLarge=7/1/2", entries("mymapworkshop", "crate"))
    check("3 共用同一張表只算一次", printed("renamed 5 loot entries") == 1 and MDFX_LeatherDistribution.renamed == 5, prints[#prints])

    -- 引擎用名稱當鍵（ItemPickerJava.java:833-836），同一個容器裡改成兩筆同名會互相蓋掉權重
    for i, order in ipairs({ { "CrateLeatherLarge", 5, "CrateLeather_Large", 100 }, { "CrateLeather_Large", 100, "CrateLeatherLarge", 5 } }) do
        load()
        merge()
        SuburbsDistributions.leatherworkshop.other.procList = {
            { name = order[1], min = 0, max = 1, weightChance = order[2] }, { name = order[3], min = 0, max = 99, weightChance = order[4] },
        }
        local was = entries("leatherworkshop", "other")
        fire("OnInitWorld")
        check("3 同一個容器已經寫了對的名稱（順序 " .. i .. "）：不動，其他 3 處照改",
            entries("leatherworkshop", "other") == was and MDFX_LeatherDistribution.renamed == 3, entries("leatherworkshop", "other"))
    end

    -- 4 已經有同名清單（官方或別的 MOD 補了）：不動、不印
    load()
    ProceduralDistributions.list.CrateLeather_Large = { rolls = 1, items = { "Base.Spoon", 100 } }
    enterWorld()
    check("4 已有同名清單：不動、不印", snapshot() == vanilla and #prints == 0 and MDFX_LeatherDistribution.renamed == 0, prints[1])
    load()
    ProceduralDistributions.list.CrateLeather_Large = ProceduralDistributions.list.CrateLeatherLarge
    ProceduralDistributions.list.CrateLeatherLarge = nil
    enterWorld()
    check("4 官方改成把清單改名：不動、不印", count("CrateLeather_Large") == 4 and #prints == 0, prints[1])

    -- 5 官方把 4 處改對：不動、不印
    load()
    merge()
    for _, p in ipairs(PLACES) do SuburbsDistributions[p[1]][p[2]].procList[2].name = "CrateLeatherLarge" end
    fire("OnInitWorld")
    check("5 官方改對：不動、不印", snapshot() == fixed and #prints == 0 and MDFX_LeatherDistribution.renamed == 0, prints[1])

    -- 6 認不得的形狀：不拋錯（引擎在 pcall 裡也會印錯誤堆疊、加錯誤數）
    local function quietly(label, change, notes, want)
        load()
        merge()
        change()
        local thrown, realPcall = 0, pcall
        pcall = function(f, ...)
            local ok, err = realPcall(f, ...)
            if not ok then thrown = thrown + 1 end
            return ok, err
        end
        local ok = realPcall(fire, "OnInitWorld")
        pcall = realPcall
        check("6 " .. label .. "：不拋錯、" .. (notes == 1 and "印一行 NOT installed" or "照樣改好其他的"),
            ok and thrown == 0 and #prints == 1 and printed("NOT installed") == notes and MDFX_LeatherDistribution.renamed == want, prints[1])
    end
    quietly("沒有 ProceduralDistributions", function() ProceduralDistributions = nil end, 1, 0)
    quietly("ProceduralDistributions 不是表", function() ProceduralDistributions = true end, 1, 0)
    quietly("沒有 list", function() ProceduralDistributions.list = nil end, 1, 0)
    quietly("沒有 SuburbsDistributions", function() SuburbsDistributions = nil end, 1, 0)
    quietly("CrateLeatherLarge 也不在", function() ProceduralDistributions.list.CrateLeatherLarge = nil end, 1, 0)
    check("6 CrateLeatherLarge 也不在：名稱沒動", count("CrateLeather_Large") == 4)
    quietly("房間不是表", function() SuburbsDistributions.leatherworkshop = 5 end, 0, 3)
    quietly("容器不是表", function() SuburbsDistributions.leatherworkshop.other = true end, 0, 3)
    quietly("procList 不是表", function() SuburbsDistributions.leatherworkshop.other.procList = true end, 0, 3)
    quietly("項目不是表", function() SuburbsDistributions.leatherworkshop.other.procList[1] = 5 end, 0, 4)

    -- 7 想不到的錯：不外洩、印一行
    load()
    merge()
    setmetatable(ProceduralDistributions.list, { __index = function() error("boom") end })
    local ok7 = pcall(fire, "OnInitWorld")
    check("7 想不到的錯：不外洩、印一行 NOT installed", ok7 and #prints == 1 and printed("NOT installed") == 1 and printed("boom") == 1, prints[1])

    return checks, failures
end

local MUTANTS = {
    { name = "拿掉防重複載入", subs = { { "if MDFX_LeatherDistribution then return end", "" } } },
    { name = "不看事件在不在", subs = { { "if not (event and event.Add) then", "event = event or { Add = function() end }\nif not event then" } } },
    { name = "載入時就動", subs = { { "event.Add(function()", "SuburbsDistributions = Distributions[1]\nfix()\nevent.Add(function()" } } },
    { name = "不看有沒有同名清單", subs = { { "    if lists[WRONG] ~= nil then return end\n", "" } } },
    { name = "不看對的清單在不在", subs = { { "if type(lists[RIGHT]) ~= \"table\" then", "if false then" } } },
    { name = "不看戰利品表在不在", subs = { { "if type(lists) ~= \"table\" or type(SuburbsDistributions) ~= \"table\" then", "if type(lists) ~= \"table\" then" } } },
    { name = "不看清單表在不在", subs = { { "if type(lists) ~= \"table\" or type(SuburbsDistributions) ~= \"table\" then", "if type(SuburbsDistributions) ~= \"table\" then" } } },
    { name = "不看房間是不是表", subs = { { "pairs(type(room) == \"table\" and room or {})", "pairs(room)" } } },
    { name = "不看容器是不是表", subs = { { "type(container) == \"table\" and container.procList", "container.procList" } } },
    { name = "不看 ProceduralDistributions 是不是表", subs = { { "type(ProceduralDistributions) == \"table\" and", "ProceduralDistributions and" } } },
    { name = "不看 procList 是不是表", subs = { { "if type(entries) == \"table\" then n", "if entries then n" } } },
    { name = "不看項目是不是表", subs = { { "local name = type(entry) == \"table\" and entry.name", "local name = entry.name" } } },
    { name = "對的名稱已經在也改", subs = { { "        if name == RIGHT then return 0 end\n", "" } } },
    { name = "全部改成大張", subs = { { "if name == WRONG then", "if name then" } } },
    { name = "不改名", subs = { { "do entry.name = RIGHT end", "do end" } } },
    { name = "改錯名稱", subs = { { "do entry.name = RIGHT end", "do entry.name = \"CrateLeather\" end" } } },
    { name = "順手改權重", subs = { { "do entry.name = RIGHT end", "do entry.name = RIGHT entry.weightChance = 40 end" } } },
    { name = "順手改清單的輪數", subs = { { "    if n == 0 then return end\n", "    if n == 0 then return end\n    lists[RIGHT].rolls = 1\n" } } },
    { name = "順手改清單裡的物品權重", subs = { { "    if n == 0 then return end\n", "    if n == 0 then return end\n    lists[RIGHT].items[2] = 100\n" } } },
    { name = "改成補同名清單", subs = { { "do entry.name = RIGHT end", "do ProceduralDistributions.list[WRONG] = ProceduralDistributions.list[RIGHT] end" } } },
    { name = "沒改到也印", subs = { { "    if n == 0 then return end\n", "" } } },
    { name = "不計次數", subs = { { "    G.renamed = G.renamed + n\n", "" } } },
    { name = "拿掉 pcall", subs = { { "local ok, err = pcall(fix)", "local ok, err = true, fix()" } } },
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
