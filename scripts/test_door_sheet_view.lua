-- MDFX_DoorSheetView 離線自我檢查
-- 用法（repo 根目錄，Lua 5.2 以上）： lua scripts/test_door_sheet_view.lua [--mutants]
--
-- 假環境照 42.23.0 的形狀：
--   * 圖塊表是 Java HashMap，名稱不一定連號，有些 sprite 沒有要的屬性（IsoSpriteManager.java）
--   * 地圖載入時依圖塊名稱逐物件呼叫，同名稱同 priority 後登記的蓋掉先登記的（MapObjects.java:148-151、184-218）
--   * 拆門上的床單只有 hasCurtain 變成 false，沒有任何事件（IsoDoor.java:2380-2389）
--   * 卸載：格子先離開地塊，門可能還在格子的清單上（IsoChunk.java:3286-3298）；拆掉的門 index 變 -1、getSquare 還在
--   * 雙開門開關：中間兩扇從原格拆掉、在斜對角 new 一扇放進 specialObjects，不發事件（IsoDoor.java:2718-2753）
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。
local MOD_FILE = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_DoorSheetView.lua"
local f = assert(io.open(MOD_FILE, "rb"))
local SOURCE = f:read("a"):gsub("\r\n", "\n")
f:close()

local GLASS, OPEN, WOOD = "fixtures_doors_01_41", "fixtures_doors_01_43", "fixtures_doors_01_1"
local ROUND = 30

local function newEvent()
    local ev = { fns = {} }
    function ev.Add(fn) ev.fns[#ev.fns + 1] = fn end
    return ev
end

local function newGame(src, opt)
    opt = opt or {}
    local g = { prints = {}, loaders = {}, squares = {}, calls = {}, lighting = 0, asked = 0, escaped = 0 }
    local env = setmetatable({}, { __index = _G })
    g.env, env._G = env, env
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        g.prints[#g.prints + 1] = table.concat(parts, " ")
    end
    env.Events = { OnObjectAdded = newEvent(), OnTick = newEvent(), OnLoadedTileDefinitions = newEvent() }
    env.MapObjects = { OnLoadWithSprite = function(names, fn, priority)
        for _, name in ipairs(names) do g.loaders[name .. "#" .. priority] = fn end
        g.registered = (g.registered or 0) + 1
        g.names = names
    end }
    env.isClient = function() return opt.client ~= false end
    env.getModStorage = function() return { exists = function(_, name) g.offName = name return opt.exists end } end
    env.invalidateLighting = function() g.lighting = g.lighting + 1 end
    env.transformIntoKahluaTable = function(map) return map end
    env.instanceof = function(o, kind) return o.kind == kind end
    env.__classmetatables = {}
    local function class(name, methods)
        local token = {}
        env[name] = { class = token }
        env.__classmetatables[token] = { __index = methods }
        return { __index = methods }
    end
    local Square = class("IsoGridSquare", {
        getX = function(s) return s.x end, getY = function(s) return s.y end, getZ = function(s) return s.z end,
        getChunk = function(s) return s.loaded and s or nil end,
        getSpecialObjects = function(s) g.scans = (g.scans or 0) + 1 return { size = function() return #s.special end, get = function(_, i) return s.special[i + 1] end } end,
        RecalcProperties = function(s) g.calls[#g.calls + 1] = s end,
    })
    local Door = class("IsoDoor", {
        canAddCurtain = function(d) return d.sprite ~= WOOD and not d.garage end,
        HasCurtains = function(d) g.asked = g.asked + 1 if d.explode then error("boom") end return d.sheet and d or nil end,
        getObjectIndex = function(d) return d.gone and -1 or 1 end,
        getSquare = function(d) g.looked = (g.looked or 0) + 1 return d.square end,
        invalidateVispolyChunkLevel = function(d) d.shadows = (d.shadows or 0) + 1 end,
    })
    function g.square(x, y, z)
        local key = x .. "," .. y .. "," .. (z or 0)
        g.squares[key] = g.squares[key] or setmetatable({ x = x, y = y, z = z or 0, special = {}, loaded = true }, Square)
        return g.squares[key]
    end
    env.getCell = function() return { getGridSquare = function(_, x, y, z) return g.squares[x .. "," .. y .. "," .. z] end } end
    function g.door(x, y, sheet, sprite, kind)
        local sq = g.square(x, y)
        local d = setmetatable({ kind = kind or "IsoDoor", sprite = sprite or GLASS, sheet = sheet or false, square = sq }, Door)
        sq.special[#sq.special + 1] = d
        return d
    end
    local function fire(ev, ...)
        for _, fn in ipairs(ev.fns) do
            local ok, err = pcall(fn, ...)
            if not ok then g.escaped = g.escaped + 1 g.lastError = err end
        end
    end
    -- 地塊載入
    function g.stream(d) for key, fn in pairs(g.loaders) do if key:match("^(.*)#") == d.sprite then fn(d) end end return d end
    function g.added(d) fire(env.Events.OnObjectAdded, d) return d end
    function g.tick(n) for _ = 1, n or ROUND do fire(env.Events.OnTick) end end
    function g.printed(needle)
        local n = 0
        for _, line in ipairs(g.prints) do if line:find(needle, 1, true) then n = n + 1 end end
        return n
    end
    function g.remove(d)
        d.gone = true
        for i, o in ipairs(d.square.special) do if o == d then table.remove(d.square.special, i) break end end
    end
    local function sprite(props) return { getProperties = function() return { has = function(_, p) return props[p] == true end } end } end
    g.map = { [""] = sprite({}), [WOOD] = sprite({ doorN = true }), [GLASS] = sprite({ doorN = true, doorTrans = true }),
        [OPEN] = sprite({ doorTrans = true }), ["somemod_doors_7"] = sprite({ doorTrans = true }) }
    if opt.before then opt.before(env, g) end
    g.load = function() assert(load(src, "fix", "t", env))() end
    g.load()
    function g.tiles() fire(env.Events.OnLoadedTileDefinitions, { getNamedMap = function() return g.map end }) end
    g.tiles()
    return g
end

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then print(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label, (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or "")) end
    end
    local function game(opt)
        opt = opt or {}
        if opt.exists == nil then opt.exists = false end
        return newGame(src, opt)
    end
    local function fixed(g, d) return #g.calls == 1 and g.calls[1] == d.square and g.lighting == 1 and d.shadows == 1 end

    -- 收門
    local g = game()
    local names = {}
    for _, n in ipairs(g.names or {}) do names[n] = true end
    check("登記看得穿的門：關著、開著、別的 MOD 的；木門與空名稱不收", #(g.names or {}) == 3 and names[GLASS] and names[OPEN] and names["somemod_doors_7"], #(g.names or {}))

    -- 主線
    local d = g.stream(g.door(10, 10, true))
    g.tick()
    check("床單還在：什麼都不重算", #g.calls == 0 and g.lighting == 0)
    d.sheet = false
    g.tick()
    check("載入時就有的床單被拆：重算門、視線、陰影各一次", fixed(g, d), #g.calls .. "/" .. g.lighting .. "/" .. tostring(d.shadows))
    g.tick(90)
    check("之後不重複重算", fixed(g, d))
    d.sheet = true
    g.tick()
    d.sheet = false
    g.tick()
    check("再掛再拆：再補一次，log 還是一行", #g.calls == 2 and g.lighting == 2 and #g.prints == 1, #g.calls)
    g = game()
    d = g.added(g.door(10, 10))
    g.tick()
    d.sheet = true
    g.tick()
    check("玩家新裝的門、先沒有床單：掛上時不重算", #g.calls == 0)
    d.sheet = false
    g.tick()
    check("　拆掉時補", fixed(g, d))

    -- 不收的物件
    g = game()
    local wood, thump = g.added(g.door(1, 1, true, WOOD)), g.added(g.door(2, 1, true, GLASS, "IsoThumpable"))
    g.tick()
    check("不能掛床單的門、不是門的物件不看", g.asked == 0, g.asked)
    check("　也沒有錯誤", g.escaped == 0 and #g.prints == 0, wood.sprite .. thump.kind)

    -- 重複通知
    g = game()
    d = g.door(10, 10, true)
    g.stream(d) g.stream(d) g.added(d)
    d.sheet = false
    g.added(d)
    g.tick()
    check("同一扇門通知好幾次只收一份，也不洗掉上次看到的床單", fixed(g, d), #g.calls)
    g = game()
    d = g.door(10, 10)
    for _ = 1, 40 do g.stream(d) end
    g.tick(1)
    check("沒有床單的門重複通知也只收一份", g.asked == 1 + 1, g.asked) -- 收的時候問一次、輪到時問一次

    -- 輪流
    g = game()
    local many = {}
    for i = 1, 95 do many[i] = g.stream(g.door(i * 5, 1, true)) end
    g.asked = 0
    g.tick(1)
    check("95 扇門一個 tick 只看 4 扇", g.asked == 4, g.asked)
    g.tick(ROUND)
    for i = 1, 95 do many[i].sheet = false end
    g.tick(ROUND)
    check("30 個 tick 內每扇都看到", #g.calls == 95, #g.calls)

    -- 離場
    g = game()
    local a, b, c = g.stream(g.door(1, 1, true)), g.stream(g.door(20, 1, true)), g.stream(g.door(40, 1, true))
    a.square.loaded = false
    a.sheet = false
    g.tick()
    check("卸載的門不補", #g.calls == 0, #g.calls)
    b.sheet, c.sheet = false, false
    g.tick()
    check("　清掉之後其他門照看", #g.calls == 2, #g.calls)
    a.square.loaded = true
    g.asked = 0
    g.tick()
    check("　清掉的不再看", g.asked >= 30 and g.asked <= 31 and #g.calls == 2, g.asked)
    g.stream(a)
    a.sheet = true
    g.tick()
    a.sheet = false
    g.tick()
    check("　同一個物件再載入會重新收", #g.calls == 3, #g.calls)
    g = game()
    d = g.stream(g.door(1, 1, true))
    d.square = nil
    g.tick()
    check("門沒有格子：安靜移出", g.escaped == 0 and #g.prints == 0)
    g = game()
    d = g.stream(g.door(1, 1, true))
    d.sheet = false
    g.remove(d)
    g.tick()
    check("整扇門被拆：不補", #g.calls == 0)
    g.looked = 0
    g.tick()
    check("　不再看", g.looked == 0, g.looked)

    -- 雙開門換扇
    for _, at in ipairs({ { 11, 9 }, { 9, 11 }, { 11, 11 }, { 9, 9 }, { 10, 10 } }) do
        g = game()
        for x = 8, 12 do for y = 8, 12 do g.square(x, y) end end
        d = g.stream(g.door(10, 10))
        g.tick()
        g.remove(d)
        local new = g.door(at[1], at[2], false, OPEN)
        g.tick(2 * ROUND)
        new.sheet = true
        g.tick()
        new.sheet = false
        g.tick()
        check("雙開門換到 (" .. at[1] - 10 .. "," .. at[2] - 10 .. ")：新的那扇接著看", fixed(g, new), #g.calls)
    end
    g = game()
    d = g.stream(g.door(10, 10, true))
    g.remove(d)
    g.door(11, 11, false, OPEN)
    g.tick(2 * ROUND)
    check("換扇本身不算拆床單；鄰格沒載入也不出錯", #g.calls == 0 and g.escaped == 0 and #g.prints == 0)
    g = game()
    d = g.stream(g.door(7, 7))
    g.remove(d)
    d.square.loaded, g.squares["7,7,0"] = false, nil
    local across = g.door(8, 8, true, OPEN)
    g.tick(2 * ROUND)
    across.sheet = false
    g.tick()
    check("換到隔壁地塊、舊的地塊同時卸載：新的那扇接著看", fixed(g, across), #g.calls)

    -- CoverAny
    local function cover(kind) return { look = function() end, doorKind = function() return kind end } end
    for _, c2 in ipairs({
        { "它管的門讓它補", cover("Half"), 0 },
        { "它不管的門照補", cover(nil), 1 },
        { "舊版沒有 look：照補", { doorKind = function() return "Half" end }, 1 },
        { "沒有 doorKind：照補", { look = function() end }, 1 },
    }) do
        g = game({ before = function(env) env.MinidoracatCoverAny = c2[2] end })
        d = g.stream(g.door(10, 10, true))
        d.sheet = false
        g.tick(2 * ROUND)
        check("CoverAny：" .. c2[1], #g.calls == c2[3] and g.escaped == 0 and g.printed("turned itself off") == 0, #g.calls)
    end

    -- 出錯
    g = game()
    d = g.stream(g.door(10, 10, true))
    local other = g.stream(g.door(20, 10, true))
    d.explode = true
    g.tick()
    check("看門出錯：錯誤不外漏、記一行", g.escaped == 0 and g.printed("turned itself off") == 1 and #g.prints == 1, g.escaped)
    d.explode, other.sheet = nil, false
    g.asked = 0
    g.stream(g.door(30, 10, true))
    g.tick(2 * ROUND)
    check("　整個 session 停用", #g.calls == 0 and g.asked == 0 and #g.prints == 1, g.asked)
    g = game()
    d = g.door(10, 10, true)
    d.explode = true
    g.stream(d)
    check("收門出錯：錯誤不外漏、停用", g.escaped == 0 and g.printed("turned itself off") == 1)

    -- 不裝
    local function idle() return not g.registered and #g.env.Events.OnTick.fns == 0 and #g.env.Events.OnObjectAdded.fns == 0 end
    g = game({ client = false })
    check("單人：不登記、不印", idle() and #g.prints == 0)
    g = game({ exists = true })
    check("有停用檔：不登記、記一行", idle() and g.printed("turned off by MDFX_DoorSheetView_off.txt") == 1 and #g.prints == 1)
    check("停用檔名稱", g.offName == "MDFX_DoorSheetView_off.txt", g.offName)
    g = newGame(src, {})
    check("看不出有沒有停用檔：不登記、印 NOT installed", idle() and g.printed("NOT installed") == 1 and #g.prints == 1)
    local function shape(label, before)
        local ok
        ok, g = pcall(newGame, src, { exists = false, before = before })
        check("形狀不符（" .. label .. "）：不登記、印 NOT installed、不外漏", ok and idle() and g.printed("NOT installed") == 1 and #g.prints == 1 and g.escaped == 0, ok and #g.prints or g)
    end
    shape("沒有存檔介面", function(env) env.getModStorage = nil end)
    shape("沒有圖塊事件", function(env) env.Events.OnLoadedTileDefinitions = { fns = {} } end)
    shape("invalidateLighting", function(env) env.invalidateLighting = nil end)
    shape("圖塊表", function(env) env.transformIntoKahluaTable = function() end end)
    shape("一張看得穿的門都沒有", function(_, game2) game2.map = { [WOOD] = game2.map[WOOD] } end)
    for name, methods in pairs({ IsoGridSquare = { "RecalcProperties", "getChunk", "getSpecialObjects" },
        IsoDoor = { "canAddCurtain", "HasCurtains", "getObjectIndex", "getSquare", "invalidateVispolyChunkLevel" } }) do
        for _, method in ipairs(methods) do
            shape(name .. "." .. method, function(env) env.__classmetatables[env[name].class].__index[method] = nil end)
        end
    end
    g = game()
    g.load()
    check("重複載入不重複安裝", #g.env.Events.OnLoadedTileDefinitions.fns == 1)
    g.tiles()
    check("圖塊事件再觸發：重登記名稱，不重複掛 tick", #g.env.Events.OnTick.fns == 1 and #g.env.Events.OnObjectAdded.fns == 1 and g.registered == 2)
    return checks, failures
end

local MUTANTS = {
    { "拿掉防重複載入", "if MDFX_DoorSheetView then return end", "" },
    { "單人也裝", "if stopped or not isClient() then return end", "if stopped then return end" },
    { "再觸發重複掛", "    if installed then return end\n", "" },
    { "不看停用檔", '    if isOff then return " is turned off by " .. OFF_FILE end\n    if isOff ~= false', "    if isOff == nil" },
    { "看不出停用檔也裝", '    if isOff ~= false then return " NOT installed: could not check for " .. OFF_FILE end', "" },
    { "安裝不報原因", "if not ok or why then stop(", "if not ok then stop(" },
    { "不包 pcall 的安裝", "local fine, missing = pcall(install, manager)", "local fine, missing = true, install(manager)" },
    { "缺東西也裝", "if not fine or missing then stop(", "if not fine then stop(" },
    { "不查 invalidateLighting", '    if type(invalidateLighting) ~= "function" then return "invalidateLighting" end\n', "" },
    { "不查引擎方法", 'if type(found[method]) ~= "function" then', "if false then" },
    { "沒有圖塊也裝", '    if #names == 0 then return "no doorTrans tiles" end\n', "" },
    { "所有圖塊都登記", 'if sprite:getProperties():has("doorTrans") then', "if true then" },
    { "沒掛新增物件", "    Events.OnObjectAdded.Add(onObject)\n", "" },
    { "沒登記地圖物件", "    MapObjects.OnLoadWithSprite(names, onObject, PRIORITY)\n", "" },
    { "重複通知重設狀態", "if sheet[o] ~= nil or not instanceof", "if not instanceof" },
    { "只擋有床單的重複通知", "if sheet[o] ~= nil or", "if sheet[o] or" },
    { "不是門也收", 'not instanceof(o, "IsoDoor") or ', "" },
    { "不能掛床單的也收", " or not o:canAddCurtain()", "" },
    { "收門時不看現況", "sheet[o] = o:HasCurtains() ~= nil", "sheet[o] = false" },
    { "每個 tick 看全部", "math.ceil(#doors / ROUND)", "#doors" },
    { "一輪太慢", "local ROUND = 30", "local ROUND = 60" },
    { "只看第一扇", "cursor = cursor % #doors + 1", "cursor = 1" },
    { "只補不記", "            sheet[door] = has\n", "" },
    { "沒有床單就補", "if sheet[door] and not has and", "if not has and" },
    { "掛上時也補", "if sheet[door] and not has and", "if sheet[door] ~= has and" },
    { "跟 CoverAny 重複補", " and not coverAnyHas(door)", "" },
    { "有裝 CoverAny 就不補", "M.doorKind(door) ~= nil", "true" },
    { "不看 CoverAny 有沒有 look", "M.look and ", "" },
    { "不看 CoverAny 有沒有 doorKind", "M.doorKind and ", "" },
    { "不重算門", "    sq:RecalcProperties() ", "    " },
    { "不重算視線", "    invalidateLighting() ", "    " },
    { "不重算陰影", "    door:invalidateVispolyChunkLevel() ", "    " },
    { "不看格子卸載", "local loaded = sq and sq:getChunk()", "local loaded = sq" },
    { "門沒有格子就出錯", "local loaded = sq and sq:getChunk()", "local loaded = sq:getChunk()" },
    { "不看門還在不在", "if loaded and door:getObjectIndex() >= 0 then", "if loaded then" },
    { "移出時不清紀錄", "            sheet[door] = nil\n", "" },
    { "移出時不補洞", "            doors[cursor] = doors[#doors]\n", "" },
    { "移出時不縮短", "            doors[#doors] = nil\n", "" },
    { "卸載時不看鄰格", "if sq then watchAround(sq) end", "if loaded then watchAround(sq) end" },
    { "沒有格子也看鄰格", "if sq then watchAround(sq) end", "watchAround(sq)" },
    { "不找換扇後的門", "            if sq then watchAround(sq) end\n", "" },
    { "換扇少看一邊", "for x = sq:getX() - 1, sq:getX() + 1 do", "for x = sq:getX(), sq:getX() + 1 do" },
    { "換扇少看另一邊", "for y = sq:getY() - 1, sq:getY() + 1 do", "for y = sq:getY() - 1, sq:getY() do" },
    { "鄰格沒載入就出錯", "local list = near and near:getSpecialObjects()", "local list = near:getSpecialObjects()" },
    { "鄰格少看最後一個", "list:size() - 1 or -1", "list:size() - 2 or -1" },
    { "出錯不接", "local ok, err = pcall(fn, ...)", "local ok, err = true, fn(...)" },
    { "出錯後照跑", "    if stopped then return end\n    local ok, err", "    local ok, err" },
    { "出錯不清", "stopped, doors, sheet = true, {}, {}", "doors, sheet = {}, {}" },
    { "每次都記", "    if told[key] then return end\n", "" },
}

local function mutate(src, from, to)
    local s, e = src:find(from, 1, true)
    if not s then return nil, "pattern not found: " .. from end
    if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
    return src:sub(1, s - 1) .. to .. src:sub(e + 1)
end

if arg and arg[1] == "--mutants" then
    local okBase, baseChecks, baseFailures = pcall(runSuite, SOURCE, true)
    if not okBase or baseFailures ~= 0 then
        print("BASELINE FAILED — " .. (okBase and (baseFailures .. "/" .. baseChecks .. " 項失敗") or tostring(baseChecks)))
        os.exit(1)
    end
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local src, why = mutate(SOURCE, m[2], m[3])
        if src and not load(src, "fix") then src, why = nil, "does not compile" end
        if not src then
            broken = broken + 1
            print("  BROKEN    " .. m[1] .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, src, true)
            if not ok then
                print("  KILLED    " .. m[1] .. "（套件拋錯：" .. tostring(checks) .. "）")
            elseif failures == 0 then
                survived = survived + 1
                print(string.format("  SURVIVED  %s（%d 項全綠）", m[1], checks))
            else
                print(string.format("  KILLED    %s（%d/%d 項轉紅）", m[1], failures, checks))
            end
        end
    end
    print(string.format("\n%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCE, false)
print(string.format("\n%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
