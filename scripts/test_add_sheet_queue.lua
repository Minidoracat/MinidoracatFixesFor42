-- MDFX_AddSheetQueue 離線自我檢查
-- 用法（repo 根目錄，Lua 5.2 以上）： lua scripts/test_add_sheet_queue.lua [--mutants]
--
-- 照載本機遊戲的原版 ISBaseObject、ISBaseTimedAction、ISTimedActionQueue、ISAddSheetAction（PZ_HOME 可改安裝目錄）；Java 端照 42.23.0 的形狀模擬：
--   * 每個 tick 先問 isValid，不成立就 stop，成立才 waitToStart／update（IsoGameCharacter.java:9190-9224）；isValid 拋錯算不成立（LuaTimedActionNew.java:114-118）
--   * 伺服器到時間先掛上床單、收走一張，再通知做完；三則訊息走不同的順序通道，可能差幾個 tick 到（ObjectChangePacket.java:25、NetTimedActionPacket.java:18-23）
--   * 門的 HasCurtains 回門自己（IsoDoor.java:2255）；窗回窗簾，先看對面那一側（IsoWindow.java:158-168）
--   * Java 方法出錯時 Lua 只看到 nil（MethodCaller.java:35-43）
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。
local MOD_FILE = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_AddSheetQueue.lua"
local VANILLA = (os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid") .. "/media/lua/"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("a"):gsub("\r\n", "\n")
    f:close()
    return s
end
local SOURCE = readFile(MOD_FILE)
local ENGINE = {
    readFile(VANILLA .. "shared/ISBaseObject.lua"),
    readFile(VANILLA .. "shared/TimedActions/ISBaseTimedAction.lua"),
    readFile(VANILLA .. "client/TimedActions/ISTimedActionQueue.lua"),
    readFile(VANILLA .. "shared/TimedActions/ISAddSheetAction.lua"),
}

local function noop() end
local function newEvent()
    local ev = { fns = {} }
    function ev.Add(fn) ev.fns[#ev.fns + 1] = fn end
    return ev
end

-- opt：client（預設 true）、exists（停用檔）、sheets（背包裡幾張）、lag＝{ 床單, 收走, 做完 } 伺服器做完後各慢幾個 tick 到
local function newGame(src, opt)
    opt = opt or {}
    local g = { prints = {}, tick = 0, mail = {}, started = 0, performed = {}, stopped = 0, served = 0, sheets = opt.sheets or 9 }
    local env = setmetatable({}, { __index = _G })
    g.env, env._G = env, env
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        g.prints[#g.prints + 1] = table.concat(parts, " ")
    end
    env.require, env.noise = noop, noop
    env.Events = { OnGameStart = newEvent(), OnTick = newEvent() }
    env.isClient = function() return opt.client ~= false end
    env.getModStorage = function() return { exists = function(_, name) g.asked = name return opt.exists end } end
    env.instanceof = function(o, kind) return type(o) == "table" and o.kind == kind end
    env.ISLogSystem = { logAction = noop }
    env.table = setmetatable({ wipe = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = table })
    for _, state in ipairs({ "ClimbThroughWindowState", "ClimbOverFenceState", "ClimbOverWallState", "ClimbState", "ClimbDownState",
        "CloseWindowState", "OpenWindowState", "ForceOpenState" }) do
        env[state] = { instance = function() return state end }
    end

    local inside, outside = { side = "inside" }, { side = "outside" }
    g.inside, g.outside = inside, outside
    local player = { square = inside, setIsFarming = noop, setTimedActionToRetrigger = noop, isTimedActionInstant = function() return false end }
    player.getInventory = function() return { contains = function(_, name) return name == "Sheet" and g.sheets > 0 end } end
    g.player = player

    function g.door()
        local d = { door = true }
        d.HasCurtains = function() return d.sheet and d or nil end
        d.hang = function() d.sheet = true end
        d.getAddSheetSquare = function(_, chr) return chr.square end
        d.getSquare = function() return outside end -- 不會被拿來比
        return d
    end
    function g.window()
        local w = { curtains = {} }
        w.HasCurtains = function() return w.curtains[outside] or w.curtains[inside] end
        w.getAddSheetSquare = function(_, chr) return chr.square end
        w.hang = function(sq) w.curtains[sq] = { getSquare = function() return sq end } end
        return w
    end

    -- LuaTimedActionNew：只留這項會走到的部分
    env.LuaTimedActionNew = { new = function(tbl)
        local a = { table = tbl }
        a.isStarted = function() return a.started end
        a.hasStalled = function() return false end
        a.forceStop = function() a.stopNow = true end
        return a
    end }
    local running
    player.StartAction = function(_, a) running = a end
    local function post(lag, fn) g.mail[#g.mail + 1] = { at = g.tick + lag, fn = fn } end
    local lag = opt.lag or { 0, 0, 1 }
    -- 伺服器：到時間執行 complete → addSheet，再通知做完
    local function serve(a)
        local item = a.table.item
        g.served = g.served + 1
        if opt.reject then post(1, function() a.rejected = true end) return end
        if item then
            post(lag[1], function() item.hang(player.square) end)
            post(lag[2], function() g.sheets = g.sheets - 1 end)
        end
        post(lag[3], function() a.done = true end)
    end
    function g.step(n)
        for _ = 1, n or 1 do
            g.tick = g.tick + 1
            local mail = g.mail
            g.mail = {}
            for _, m in ipairs(mail) do
                if m.at <= g.tick then m.fn() else g.mail[#g.mail + 1] = m end
            end
            local a = running
            if a then
                local t = a.table
                local ok, valid = pcall(t.isValid, t)
                if not ok then g.threw = tostring(valid) end
                valid = ok and valid == true
                if valid and not a.started then
                    a.started, a.ends = true, g.tick + 5
                    g.started = g.started + 1
                elseif valid then
                    if g.tick == a.ends then serve(a) end
                    if a.done then a.finished = true elseif a.rejected then a.stopNow = true end
                end
                if a.finished then
                    running = nil
                    g.performed[#g.performed + 1] = t.item or t
                    t:perform()
                elseif a.stopNow or not valid then
                    running = nil
                    if a.started then g.stopped = g.stopped + 1 a.started = false t:stop() end
                end
            end
        end
    end

    for i, code in ipairs(ENGINE) do assert(load(code, "@vanilla" .. i, "t", env))() end
    env.ISBaseTimedAction.adjustMaxTime = function(_, time) return time end -- 心情與傷勢
    g.vanilla = env.ISAddSheetAction.isValid
    if opt.before then opt.before(env, g) end
    g.load = function() assert(load(src, "fix", "t", env))() end
    g.load()
    function g.begin() for _, fn in ipairs(env.Events.OnGameStart.fns) do fn() end end
    g.begin()
    function g.queue(...)
        for _, item in ipairs({ ... }) do env.ISTimedActionQueue.add(env.ISAddSheetAction:new(player, item)) end
    end
    -- 排在後面的別種動作
    function g.other()
        local act = env.ISBaseTimedAction:derive("Other")
        act.isValid = function() return true end
        act.complete = noop
        local o = act:new(player)
        env.ISTimedActionQueue.add(o)
        return o
    end
    function g.waiting() return #env.ISTimedActionQueue.getTimedActionQueue(player).queue end
    function g.printed(needle)
        local n = 0
        for _, line in ipairs(g.prints) do if line:find(needle, 1, true) then n = n + 1 end end
        return n
    end
    return g
end

local VANILLA_ONLY = "local x = 1"

local function runSuite(src, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then print(string.format("  %s  %s%s", cond and "PASS" or "FAIL", label, (not cond and detail ~= nil) and ("  — " .. tostring(detail)) or "")) end
    end

    -- 對照：沒有修正時真的只掛第一片
    local g = newGame(VANILLA_ONLY)
    g.queue(g.door(), g.window(), g.window())
    g.step(60)
    check("對照：原版連掛三扇只開始一次，佇列被清空", g.started == 1 and g.stopped == 1 and g.waiting() == 0 and #g.performed == 0, g.started .. "/" .. g.stopped)

    -- 三則訊息的各種先後
    for _, lag in ipairs({ { 0, 0, 0 }, { 0, 0, 1 }, { 0, 3, 5 }, { 3, 0, 5 }, { 6, 7, 0 }, { 0, 0, 9 } }) do
        g = newGame(src, { lag = lag, exists = false })
        local a, b, c = g.door(), g.window(), g.window()
        g.queue(a, b, c)
        g.step(80)
        check("連掛門、窗、窗：三扇都掛上（床單、收走、做完各慢 " .. table.concat(lag, "、") .. " 個 tick）",
            #g.performed == 3 and a:HasCurtains() and b:HasCurtains() and c:HasCurtains() and g.stopped == 0, #g.performed .. "/" .. g.stopped)
        check("　沒有多送、剛好扣三張", g.served == 3 and g.sheets == 6, g.served .. "/" .. g.sheets)
    end
    check("一個 session 只記一行", g.printed("kept the action queue") == 1 and #g.prints == 1, #g.prints)

    -- 最後一張
    g = newGame(src, { sheets = 1, lag = { 3, 0, 5 }, exists = false })
    g.queue(g.window())
    local after = g.other()
    g.step(8)
    check("最後一張先被收走、床單還沒到：繼續等", g.sheets == 0 and g.waiting() == 2 and g.stopped == 0)
    g.step(40)
    check("最後一張掛完，後面排的別種動作照做", #g.performed == 2 and g.performed[2] == after and g.stopped == 0, #g.performed)
    g = newGame(src, { sheets = 2, exists = false })
    local last = g.window()
    g.queue(g.window(), g.window(), last)
    g.step(80)
    check("床單不夠：前兩扇掛上，第三扇不開始", #g.performed == 2 and not last:HasCurtains() and g.started == 2, #g.performed .. "/" .. g.started)

    -- 照原版
    g = newGame(src, { exists = false })
    local w = g.window()
    g.queue(w, g.window())
    g.step(3)
    w.hang(g.outside)
    g.step(1)
    check("別人先在窗的另一側掛了：照原版中斷，不多掛一片", g.stopped == 1 and g.waiting() == 0 and g.served == 0, g.stopped)
    g = newGame(src, { exists = false })
    w = g.window()
    w.hang(g.inside)
    g.queue(w)
    g.step(20)
    check("還沒開始就已經有床單：照原版不做", g.started == 0 and g.served == 0, g.started)
    g = newGame(src, { sheets = 0, exists = false })
    g.queue(g.window())
    g.step(20)
    check("沒有床單：照原版不做", g.started == 0 and g.served == 0, g.started)
    g = newGame(src, { exists = false, reject = true })
    g.queue(g.window(), g.window())
    g.step(40)
    check("伺服器拒絕：照原版中斷", g.stopped == 1 and g.waiting() == 0 and #g.performed == 0)
    g = newGame(src, { exists = false, lag = { 0, 0, 30 } })
    g.queue(g.window(), g.window())
    g.step(12)
    g.env.ISTimedActionQueue.getTimedActionQueue(g.player).queue[1]:forceStop()
    g.step(3)
    check("等伺服器時走開：照原版中斷", g.stopped == 1 and g.waiting() == 0)
    g = newGame(src, { exists = false, before = function(env)
        local isValid = env.ISAddSheetAction.isValid
        env.ISAddSheetAction.isValid = function(self, ...) if self.item.banned then return false end return isValid(self, ...) end
    end })
    w = g.window()
    g.queue(w, g.window())
    g.step(3)
    w.banned = true
    g.step(1)
    check("別的 MOD 加的條件不成立：照它的中斷", g.stopped == 1 and g.waiting() == 0)

    -- 原樣傳遞
    local seen
    g = newGame(src, { exists = false, before = function(env)
        env.ISAddSheetAction.isValid = function(...) seen = { n = select("#", ...), ... } return seen[3] end
    end })
    local act = { isStarted = function() return false end }
    check("成立時照原函式回的值", g.env.ISAddSheetAction.isValid(act, "x", "yes") == "yes")
    check("參數原樣傳進去", seen.n == 3 and seen[1] == act and seen[2] == "x")
    check("原函式回 nil 就回 nil", g.env.ISAddSheetAction.isValid(act) == nil)

    -- 出錯
    g = newGame(src, { exists = false })
    w = g.window()
    w.getAddSheetSquare = function() error("boom") end
    g.queue(w, g.window())
    g.step(15)
    check("自己的判斷出錯：錯誤不外漏、記一行、照原版中斷", g.threw == nil and g.printed("turned itself off") == 1 and g.stopped == 1, g.threw)
    g.queue(g.window(), g.window())
    g.step(40)
    check("出錯後整個 session 停用", #g.performed == 0 and #g.prints == 1, #g.performed)

    -- 不裝
    g = newGame(src, { client = false, exists = false })
    check("單人：不包裝、不印", g.env.ISAddSheetAction.isValid == g.vanilla and #g.prints == 0)
    g = newGame(src, { exists = true })
    check("有停用檔：不包裝、記一行", g.env.ISAddSheetAction.isValid == g.vanilla and g.printed("turned off by MDFX_AddSheetQueue_off.txt") == 1 and #g.prints == 1)
    check("停用檔名稱", g.asked == "MDFX_AddSheetQueue_off.txt", g.asked)
    g = newGame(src, {})
    check("看不出有沒有停用檔：不包裝、印 NOT installed", g.env.ISAddSheetAction.isValid == g.vanilla and g.printed("NOT installed") == 1)
    g = newGame(src, { before = function(env) env.getModStorage = function() error("no storage") end end })
    check("查停用檔拋錯：不包裝、印 NOT installed", g.env.ISAddSheetAction.isValid == g.vanilla and g.printed("NOT installed") == 1)
    for _, c in ipairs({
        { "ISAddSheetAction 不在", function(env) env.ISAddSheetAction = nil end },
        { "isValid 不在", function(env) env.ISAddSheetAction.isValid = false end },
        { "isStarted 不在", function(env) env.ISBaseTimedAction.isStarted = nil end },
    }) do
        local ok
        ok, g = pcall(newGame, src, { exists = false, before = c[2] })
        check("形狀不符（" .. c[1] .. "）：不包裝、印 NOT installed", ok and g.printed("shape changed") == 1 and #g.prints == 1, ok or g)
    end
    g = newGame(src, { exists = false })
    local wrapped = g.env.ISAddSheetAction.isValid
    g.begin()
    g.load()
    g.begin()
    check("重複載入、再觸發都不重複包裝", wrapped ~= g.vanilla and g.env.ISAddSheetAction.isValid == wrapped)
    return checks, failures
end

local MUTANTS = {
    { "拿掉防重複載入", "if MDFX_AddSheetQueue then return end", "" },
    { "單人也裝", "if installed or not isClient() then return end", "if installed then return end" },
    { "再觸發重複包裝", "if installed or not isClient() then return end", "if not isClient() then return end" },
    { "不看停用檔", "if not ok or isOff ~= false then", "if not ok then" },
    { "看不出停用檔也裝", "isOff ~= false", "isOff" },
    { "查停用檔拋錯也裝", "if not ok or isOff ~= false then", "if ok and isOff ~= false then" },
    { "拿掉查停用檔的 pcall", "pcall(function() return getModStorage():exists(OFF_FILE) end)", "true, getModStorage():exists(OFF_FILE)" },
    { "形狀檢查不看類別", 'type(ISAddSheetAction) ~= "table" or ', "" },
    { "形狀檢查不看 isValid", 'type(ISAddSheetAction.isValid) ~= "function" or ', "" },
    { "形狀檢查不看 isStarted", ' or type(ISAddSheetAction.isStarted) ~= "function"', "" },
    { "不看開始了沒", "    if not self:isStarted() then return false end\n", "" },
    { "最後一張被收走就中斷", 'return not character:getInventory():contains("Sheet")', "return false" },
    { "沒床單也一律放行", 'return not character:getInventory():contains("Sheet")', "return true" },
    { "門不放行", "sheet == item or ", "" },
    { "窗不放行", " or sheet:getSquare() == item:getAddSheetSquare(character)", "" },
    { "另一側的窗簾也放行", "sheet:getSquare() == item:getAddSheetSquare(character)", "true" },
    { "成立時改回 true", "if valid or broken then return valid end", "if valid or broken then return valid and true end" },
    { "出錯後照樣判斷", "if valid or broken then return valid end", "if valid then return valid end" },
    { "拿掉判斷的 pcall", "local fine, own = pcall(ownSheet, self)", "local fine, own = true, ownSheet(self)" },
    { "出錯不停用", "            broken = true\n", "" },
    { "不傳後面的參數", "local valid = isValid(self, ...)", "local valid = isValid(self)" },
    { "不放行", "            return true\n", "" },
    { "不成立時一律回 false", "        return valid\n    end\n", "        return false\n    end\n" },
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
