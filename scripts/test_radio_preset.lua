-- MDFX_RadioPreset 離線自我檢查（玩家端＋伺服器端一起測往返）
-- 用法（repo 根目錄）： lua scripts/test_radio_preset.lua [--mutants]
--
-- 照載本機遊戲的原版 client/RadioCom/RadioWindowModules/RWMChannel.lua（PZ_HOME 可改安裝目錄），新增、改名、刪除都由原版那幾支做；
-- 收音機在玩家端與伺服器各有一份（多人遊戲的樣子）。原版封包照 42.23.0 反編譯寫：只收拿在手上的、照順序改寫不變短、丟掉同名同頻率。
-- 真的封包、存檔、重登由 E2E radio-preset 驗。
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local MOD_LUA = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/"
local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
local SOURCES = {
    vanilla = readFile(PZ_HOME .. "/media/lua/client/RadioCom/RadioWindowModules/RWMChannel.lua"),
    client = readFile(MOD_LUA .. "client/Fixes/MDFX_RadioPreset.lua"),
    server = readFile(MOD_LUA .. "server/Fixes/MDFX_RadioPresetServer.lua"),
    guard = readFile(MOD_LUA .. "shared/Fixes/MDFX_Guard.lua"),
}
local realPrint = print
local W

local function newEvent()
    local ev = { fns = {} }
    function ev.Add(fn) ev.fns[#ev.fns + 1] = fn end
    return ev
end
local function fire(ev, ...) for _, fn in ipairs(ev.fns) do fn(...) end end

local function newEntry(name, freq)
    local e = { name = name, freq = math.floor(freq) } -- 引擎那欄是 int
    function e:getName() return self.name end
    function e:setName(v) self.name = v end
    function e:getFrequency() return self.freq end
    function e:setFrequency(v) self.freq = math.floor(v) end
    return e
end
local function arrayList() -- 只做用到的 ArrayList 方法
    local l = { items = {} }
    function l:size() return #self.items end
    function l:get(i) return (assert(self.items[i + 1], "IndexOutOfBounds")) end
    function l:add(v) self.items[#self.items + 1] = v end
    function l:remove(v) for i, x in ipairs(self.items) do if x == v then table.remove(self.items, i) return end end end
    return l
end
local function newRadio(id, list, o)
    o = o or {}
    local presets, data = arrayList(), {}
    for _, e in ipairs(list) do presets:add(newEntry(e[1], e[2])) end
    local device = {}
    function device:getPresets() return presets end
    function device:getMaxPresets() return o.max or 10 end
    function device:clearPresets() presets.items = {} end
    function data:getDevicePresets() return device end
    function data:getMinChannelRange() return o.min or 75000 end
    function data:getMaxChannelRange() return 150000 end
    function data:getIsTelevision() return o.tv == true end
    function data:isNoTransmit() return o.silent == true end
    function data:getChannel() return 91000 end
    function data:transmitPresets() W.vanilla(id, presets) end
    local radio = { id = id, _class = o.class or "Radio" }
    function radio:getID() return self.id end
    function radio:getDeviceData() return data end
    return radio
end
local function show(radio)
    local out = {}
    for _, e in ipairs(radio:getDeviceData():getDevicePresets():getPresets().items) do out[#out + 1] = e.name .. "@" .. e.freq end
    return table.concat(out, "|")
end

local function newPlayer(name, onlineID, items)
    local p = { items = items or {} }
    function p:getUsername() return name end
    function p:getOnlineID() return onlineID end
    function p:getSteamID() return 0 end
    function p:getInventory()
        return { getItemWithIDRecursiv = function(_, id)
            assert(type(id) == "number")
            for _, it in ipairs(self.items) do if it.id == id then return it end end
        end }
    end
    return p
end

local START = { { "Alpha", 90000 }, { "Bravo", 95000 }, { "Charlie", 100000 } }
local BASE = "Alpha@90000|Bravo@95000|Charlie@100000"

local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if not cond then failures = failures + 1 end
        if not quiet then
            realPrint((cond and "  PASS  " or "  FAIL  ") .. label .. ((not cond and detail ~= nil) and ("  — " .. tostring(detail)) or ""))
        end
    end
    local function run(name) assert(load(srcs[name], "=" .. name))() end
    local side
    local function reset()
        W = { prints = {}, sent = {}, vanilla = function() end }
        side = "client"
        Events = { OnGameStart = newEvent(), OnGameBoot = newEvent(), OnClientCommand = newEvent() }
        isClient = function() return side == "client" end
        isServer = function() return side == "server" end
        instanceof = function(o, class) return type(o) == "table" and o._class == class end
        PresetEntry = { new = newEntry }
        sendClientCommand = function(player, module, command, args)
            W.sent[#W.sent + 1] = { player = player, module = module, command = command, args = args }
        end
        print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
            W.prints[#W.prints + 1] = table.concat(parts, " ")
        end
        require = function() end
        UIFont = {}
        getTextManager = function() return { getFontHeight = function() return 10 end, MeasureStringX = function() return 1 end } end
        RWMPanel = {}
        function RWMPanel:derive(type) local cls = { Type = type } cls.__index = cls return cls end
        MDFX_Guard, MDFX_RadioPreset, MDFX_RadioPresetServer = nil, nil, nil
        run("vanilla")
    end
    local function printed(needle)
        local n = 0
        for _, line in ipairs(W.prints) do if line:find(needle, 1, true) then n = n + 1 end end
        return n
    end
    local function server() -- 換成伺服器那一端載入
        side = "server"
        run("guard")
        run("server")
        fire(Events.OnGameBoot)
    end
    local function client()
        side = "client"
        if not MDFX_Guard then run("guard") end
        run("client")
        fire(Events.OnGameStart)
    end
    local function deliver(m)
        side = "server"
        fire(Events.OnClientCommand, m.module, m.command, m.who or m.player, m.args)
        side = "client"
    end

    -- 原版視窗的頻道區：新增、改名、刪除都由原版那幾支做。別的頻道區函式（版面、按鈕）換成空的
    local function open(radio, player)
        local combo = { options = {}, selected = 0 }
        function combo:addOption(s) self.options[#self.options + 1] = s end
        function combo:getWidth() return 100 end
        local panel = setmetatable({ comboBox = combo, player = player, device = radio, deviceData = radio:getDeviceData(), frequencyDivider = 1000 }, RWMChannel)
        panel.setPanelMode = function() end
        panel:readPresets()
        return panel
    end
    local function add(panel, name, mhz) panel.presetMode = "add" panel:onChildSave(mhz, name) end
    local function pick(panel, i) panel.comboBox.selected = i panel:comboChange() end
    local function edit(panel, i, name, mhz) pick(panel, i) panel.presetMode = "edit" panel:onChildSave(mhz, name) end
    local function delete(panel, i) pick(panel, i) panel:doDeletePresetButton() end

    -- 一位玩家、一台收音機、伺服器另有一份；hand＝伺服器知道他拿在手上（原版封包才收）
    local function world(o)
        o = o or {}
        reset()
        local mine, theirs = newRadio(7, START), newRadio(7, START, o)
        W.vanilla = function(_, presets) -- GameServer.java:3679-3694 ＋ DeviceData.java:1159-1175 ＋ DevicePresets.java:58-68
            if not o.hand then return end
            local list = theirs:getDeviceData():getDevicePresets():getPresets()
            for i, e in ipairs(presets.items) do
                local old = list.items[i]
                if old then old.name, old.freq = e.name, e.freq
                else
                    local dup = false
                    for _, x in ipairs(list.items) do dup = dup or x.name == e.name or x.freq == e.freq end
                    if not dup then list:add(newEntry(e.name, e.freq)) end
                end
            end
        end
        if not o.noServer then server() end
        if o.order == "before" then o.market() end
        if not o.noClient then client() end
        if o.order == "after" then o.market() end
        local player = newPlayer("alice", 3)
        local onServer = newPlayer("alice", 3, { theirs })
        return open(mine, player), mine, theirs, function() -- 把送出的指令照順序交給伺服器
            for _, m in ipairs(W.sent) do m.who = onServer deliver(m) end
            W.sent = {}
        end, onServer
    end

    local OPS = {
        { "新增", function(p) add(p, "Mine", 110.2) end, BASE .. "|Mine@110200", BASE .. "|Mine@110200" },
        { "改名", function(p) edit(p, 2, "Renamed", 120.4) end, "Alpha@90000|Renamed@120400|Charlie@100000", "Alpha@90000|Renamed@120400|Charlie@100000" },
        { "刪除", function(p) delete(p, 2) end, "Alpha@90000|Charlie@100000", "Alpha@90000|Charlie@100000|Charlie@100000" },
        { "連加兩個沒取名的", function(p) add(p, "", 110.2) add(p, "", 120.4) end, BASE .. "|Unnamed@110200|Unnamed@120400", BASE .. "|Unnamed@110200" },
        { "刪到一個都不剩", function(p) delete(p, 1) delete(p, 1) delete(p, 1) end, "", BASE:gsub("Alpha@90000|Bravo@95000|", "Charlie@100000|Charlie@100000|") },
    }
    for _, op in ipairs(OPS) do
        local name, act, want, inHand = op[1], op[2], op[3], op[4]
        local panel, mine, theirs, flush = world({ noClient = true, noServer = true })
        act(panel)
        check("0 原版，沒拿在手上" .. name .. "：玩家看得到，伺服器那份沒變", show(mine) == want and show(theirs) == BASE, show(theirs))
        panel, mine, theirs, flush = world({ hand = true, noClient = true, noServer = true })
        act(panel)
        check("0 原版，拿在手上" .. name .. "：伺服器那份", show(theirs) == inHand, show(theirs))
        for _, only in ipairs({ "noClient", "noServer" }) do -- 只有一端裝：和原版一樣
            for _, hand in ipairs({ false, true }) do
                panel, mine, theirs, flush = world({ hand = hand, [only] = true })
                act(panel)
                flush()
                check("0 " .. only .. "，" .. (hand and "拿在手上" or "沒拿在手上") .. name .. "：和原版一樣、沒有 log",
                    show(mine) == want and show(theirs) == (hand and inHand or BASE) and #W.prints == 0, show(theirs))
            end
        end
        for _, hand in ipairs({ false, true }) do
            panel, mine, theirs, flush = world({ hand = hand })
            act(panel)
            flush()
            check("1 " .. (hand and "拿在手上" or "沒拿在手上") .. name .. "：伺服器那份和玩家看到的一樣", show(mine) == want and show(theirs) == want, show(theirs))
            check("1 " .. (hand and "拿在手上" or "沒拿在手上") .. name .. "：沒有拒絕、只記第一次", printed("refused") == 0 and printed("stored a radio channel list") == 1)
        end
    end

    -- ── 玩家端 ──
    local panel, mine, theirs, flush, alice = world()
    add(panel, "Mine", 110.2)
    local m = W.sent[1] or { args = { list = {} } }
    check("2 送一則：模組、指令、那台的編號、整份清單、序號", #W.sent == 1 and m.module == "MinidoracatFixes" and m.command == "radioPresets" and m.player == panel.player
        and m.args.id == 7 and m.args.n == 1 and #m.args.list == 4 and m.args.list[4].name == "Mine" and m.args.list[4].freq == 110200, #W.sent)
    check("2 原版的收尾照跑：清單重讀、選到剛加的", #panel.comboBox.options == 4 and panel.comboBox.selected == 4, panel.comboBox.selected)
    delete(panel, 1)
    check("2 序號往上加", #W.sent == 2 and W.sent[2].args.n == 2)

    -- MinidoracatEconomy 每次重建選單都在尾端補一列市場頻道，選它時刪除鈕不動作（ECRadioPresets.lua）；收音機的清單裡沒有這一列
    local function market()
        local read, del = RWMChannel.readPresets, RWMChannel.doDeletePresetButton
        function RWMChannel:readPresets(...)
            read(self, ...)
            self.comboBox:addOption("Market")
            self.marketRow = #self.comboBox.options
        end
        function RWMChannel:doDeletePresetButton()
            if self.comboBox.selected == self.marketRow then return end
            return del(self)
        end
    end
    local function sent(i) -- 第 i 則送出的清單
        local parts = {}
        for _, e in ipairs(W.sent[i] and W.sent[i].args.list or { { name = "nothing sent", freq = 0 } }) do parts[#parts + 1] = e.name .. "@" .. e.freq end
        return table.concat(parts, "|")
    end
    for _, order in ipairs({ "before", "after" }) do
        panel, mine, theirs, flush = world({ market = market, order = order })
        pick(panel, 4)
        panel:doDeletePresetButton()
        check("2 市場列（" .. order .. "）：選它按刪除，兩份清單都不動", show(mine) == BASE and (#W.sent == 0 or sent(1) == BASE), sent(1))
        W.sent = {}
        delete(panel, 2)
        check("2 市場列（" .. order .. "）：刪別的頻道，送的不含市場列", #panel.comboBox.options == 3 and #W.sent == 1 and sent(1) == "Alpha@90000|Charlie@100000", sent(1))
        add(panel, "Mine", 110.2)
        check("2 市場列（" .. order .. "）：新增，送的不含市場列", #panel.comboBox.options == 4 and #W.sent == 2 and sent(2) == "Alpha@90000|Charlie@100000|Mine@110200", sent(2))
        flush()
        check("2 市場列（" .. order .. "）：伺服器那份一樣", show(theirs) == show(mine), show(theirs))
    end

    for _, size in ipairs({ 128, 129 }) do
        panel, mine, theirs, flush = world()
        add(panel, string.rep("x", size), 110.2)
        add(panel, "Mine", 120.4)
        check("2 名稱 " .. size .. " 字：" .. (size == 128 and "照送" or "不送、記一次，玩家自己那份照原版"),
            #W.sent == (size == 128 and 2 or 0) and printed("longer than 128") == (size == 128 and 0 or 1) and show(mine):find("Mine@120400", 1, true) ~= nil, #W.sent)
    end

    for _, class in ipairs({ "IsoRadio", "VehiclePart" }) do
        world()
        panel = open(newRadio(8, START, { class = class }), newPlayer("alice", 3))
        add(panel, "Mine", 110.2)
        delete(panel, 1)
        check("2 " .. class .. "：由原版自己的封包處理，不送", #W.sent == 0)
    end

    reset()
    side = "single"
    local vanilla = RWMChannel.onChildSave
    run("client")
    fire(Events.OnGameStart)
    check("3 單人：不安裝", RWMChannel.onChildSave == vanilla and #W.prints == 0)
    for _, name in ipairs({ "onChildSave", "doDeletePresetButton" }) do
        reset()
        RWMChannel[name] = nil
        local other = name == "onChildSave" and "doDeletePresetButton" or "onChildSave"
        vanilla = RWMChannel[other]
        client()
        check("3 少了 " .. name .. "：印 NOT installed、什麼都不包", printed("NOT installed") == 1 and RWMChannel[name] == nil and RWMChannel[other] == vanilla)
    end
    reset()
    client()
    local wrapped = RWMChannel.onChildSave
    fire(Events.OnGameStart)
    run("client")
    fire(Events.OnGameStart)
    check("3 重複觸發、重載檔案都不疊第二層", RWMChannel.onChildSave == wrapped)

    panel, mine = world()
    mine.getID = function() error("boom id") end
    local ok = pcall(function() add(panel, "Mine", 110.2) delete(panel, 1) end)
    check("3 指令沒送成：原版照跑、印一次", ok and show(mine) == "Bravo@95000|Charlie@100000|Mine@110200" and printed("boom id") == 1, table.concat(W.prints, " | "))
    panel = world()
    panel.deviceData.transmitPresets = function() error("boom vanilla") end
    ok = pcall(add, panel, "Mine", 110.2)
    check("3 原版那支拋錯：照樣傳出去、不送", ok == false and #W.sent == 0)

    -- ── 伺服器端 ──
    local function refused(why) return printed("refused a radio channel list (" .. why) end
    local function send(p, args, command, module)
        deliver({ module = module or "MinidoracatFixes", command = command or "radioPresets", player = p, args = args })
    end
    local function list(...) local out = {} for _, e in ipairs({ ... }) do out[#out + 1] = { name = e[1], freq = e[2] } end return out end

    reset()
    side = "single"
    run("guard")
    run("server")
    check("4 不是伺服器：不登記", #Events.OnClientCommand.fns == 0)
    reset()
    server()
    check("4 伺服器：只登記一次", #Events.OnClientCommand.fns == 1, #Events.OnClientCommand.fns)
    run("server")
    check("4 重載檔案：不重複登記", #Events.OnClientCommand.fns == 1)
    reset()
    PresetEntry = nil
    server()
    check("4 引擎少了 PresetEntry：印一行 NOT installed、不登記", printed("NOT installed") == 1 and #Events.OnClientCommand.fns == 0)

    _, _, theirs, _, alice = world()
    local bob = newPlayer("bob", 4)
    send(bob, { id = 7, list = list({ "Evil", 100000 }), n = 1 })
    check("5 收音機不在寄件者身上：不改、記一行", show(theirs) == BASE and refused("not carried by this player") == 1 and printed('player="bob"') == 1)
    send(alice, { id = 7, list = list({ "New", 100000 }), n = 2 })
    send(alice, { id = 7, list = list({ "Old", 90000 }), n = 1 })
    check("5 晚到的舊清單：略過、不當成拒絕", show(theirs) == "New@100000" and printed("refused") == 1)
    local second = newRadio(9, START)
    alice.items[2] = second
    send(alice, { id = 9, list = list({ "Two", 100000 }), n = 1 })
    check("5 序號一台一台分開算", show(second) == "Two@100000")
    local bobs = newRadio(20, START)
    bob.items[1] = bobs
    send(bob, { id = 20, list = list({ "Bob", 100000 }), n = 1 })
    send(alice, { id = 7, list = list({ "Old", 90000 }), n = 1 })
    check("5 別人改過之後，自己晚到的舊清單照樣略過", show(bobs) == "Bob@100000" and show(theirs) == "New@100000", show(theirs))
    send(newPlayer("alice", 3, { theirs }), { id = 7, list = list({ "Again", 100000 }), n = 1 })
    check("5 重新登入後序號從頭算", show(theirs) == "Again@100000")

    for _, bad in ipairs({
        { "超過那台的上限", list({ "a", 90000 }, { "b", 90200 }, { "c", 90400 }, { "d", 90600 }), "too many channels", { max = 3 } },
        { "低於範圍", list({ "Alpha", 90000 }, { "Low", 74998 }), "frequency out of range" },
        { "高於範圍", list({ "Alpha", 90000 }, { "High", 150001 }), "frequency out of range" },
        { "不是數字的頻率", list({ "Alpha", 90000 }, { "Text", "90000" }), "frequency out of range" },
        { "NaN 頻率", list({ "Alpha", 90000 }, { "NaN", 0 / 0 }), "frequency out of range" },
        { "帶小數的頻率", list({ "Alpha", 90000 }, { "Half", 90000.5 }), "frequency out of range" },
        { "下限換算後沒有少的，少 1 也不收", list({ "Low", 74999 }), "frequency out of range" },
        { "文字鍵", { ["1"] = { name = "Alpha", freq = 90000 } }, "bad channel name" },
        { "從 2 開始的鍵", { [2] = { name = "Alpha", freq = 90000 } }, "bad channel name" },
        { "中間有洞", { [1] = { name = "Alpha", freq = 90000 }, [3] = { name = "Bravo", freq = 95000 } }, "bad channel name" },
        { "多一個雜鍵", { { name = "Alpha", freq = 90000 }, x = 1 }, "bad channel name" },
        { "名稱不是文字", list({ "Alpha", 90000 }, { 5, 90000 }), "bad channel name" },
        { "名稱過長", list({ "Alpha", 90000 }, { string.rep("x", 129), 90000 }), "bad channel name" },
        { "項目不是表", { { name = "Alpha", freq = 90000 }, 5 }, "bad channel name" },
        { "電視", list({ "Alpha", 90000 }), "not a radio with a channel list", { tv = true } },
        { "不能調頻的", list({ "Alpha", 90000 }), "not a radio with a channel list", { silent = true } },
        { "不是收音機", list({ "Alpha", 90000 }), "not a radio with a channel list", { class = "Literature" } },
    }) do
        _, _, theirs, _, alice = world(bad[4])
        send(alice, { id = 7, list = bad[2], n = 1 })
        check("6 " .. bad[1] .. "：整份不改、記原因", show(theirs) == BASE and refused(bad[3]) == 1, show(theirs) .. " " .. table.concat(W.prints, " | "))
    end
    _, _, theirs, _, alice = world({ max = 3 })
    send(alice, { id = 7, list = list({ string.rep("x", 128), 75000 }, { "b", 150000 }, { "c", 90400 }), n = 1 })
    check("6 剛好在上限：收", show(theirs) == string.rep("x", 128) .. "@75000|b@150000|c@90400")
    _, _, theirs, _, alice = world({ min = 1001 })
    send(alice, { id = 7, list = list({ "Low", 1000 }), n = 1 })
    check("6 下限 1001 的，滑桿拉到最低會變成 1000：收", show(theirs) == "Low@1000", show(theirs))

    _, _, theirs, _, alice = world()
    PresetEntry = { new = function(name, freq) if name == "boom" then error("boom entry") end return newEntry(name, freq) end }
    send(alice, { id = 7, list = list({ "Alpha", 90000 }, { "boom", 95000 }), n = 1 })
    local kept = show(theirs) == BASE and refused("error: ") == 1
    send(alice, { id = 7, list = list({ "Again", 90000 }), n = 1 })
    check("6 建到一半出錯：舊的沒動，同一個序號重送照收", kept and show(theirs) == "Again@90000", show(theirs))

    world()
    for i, bad in ipairs({ { list = {}, n = 1 }, { id = "7", list = {}, n = 1 }, { id = 7, n = 1 }, { id = 7, list = "x", n = 1 }, { id = 7, list = {} },
        { id = 7.5, list = {}, n = 1 }, { id = 0 / 0, list = {}, n = 1 }, { id = 7, list = {}, n = 0 / 0 }, { id = 7, list = {}, n = math.huge } }) do
        send(newPlayer("x" .. i, 10 + i), bad)
    end
    send(newPlayer("y", 8), nil)
    check("7 壞參數：不丟錯、記原因", refused("bad arguments") == 10, table.concat(W.prints, " | "))
    _, _, theirs, _, alice = world()
    send(alice, { id = 7, list = {}, n = 1 }, "other")
    send(alice, { id = 7, list = {}, n = 1 }, nil, "OtherMod")
    send(nil, { id = 7, list = {}, n = 1 })
    check("7 別的指令、別的模組、沒有玩家：不理會", show(theirs) == BASE and #W.prints == 0)
    for _ = 1, 20 do send(alice, { id = 99, list = {}, n = 1 }) end
    send(bob, { id = 99, list = {}, n = 1 })
    check("7 一個人洗版：5 行加 1 行上限；別人照記", refused("not carried") == 6 and printed("reached LOG_LIMIT") == 1 and #W.prints == 7, #W.prints)
    alice = newPlayer("alice", 3)
    world()
    alice.getInventory = function() error("boom inv") end
    ok = pcall(send, alice, { id = 1, list = {}, n = 1 })
    check("7 內部出錯：不外洩、記原因", ok and refused("error: ") == 1 and printed("boom inv") == 1)

    return checks, failures
end

local MUTANTS = {
    { name = "單人也裝", file = "client", from = "if installed or not isClient() then return end", to = "if installed then return end" },
    { name = "重複安裝", file = "client", from = "if installed or not isClient() then return end", to = "if not isClient() then return end" },
    { name = "重載檔案重包", file = "client", from = "if MDFX_RadioPreset then return end", to = "" },
    { name = "不驗 onChildSave", file = "client", from = 'type(cls.onChildSave) == "function" and ', to = "" },
    { name = "不驗 doDeletePresetButton", file = "client", from = ' and type(cls.doDeletePresetButton) == "function"', to = "" },
    { name = "存檔不送", file = "client", from = "    cls.onChildSave = after(cls.onChildSave)\n", to = "" },
    { name = "刪除不送", file = "client", from = "    cls.doDeletePresetButton = after(cls.doDeletePresetButton)\n", to = "" },
    { name = "在原版之前送", file = "client", from = "        vanilla(self, ...)\n        local ok, err = pcall(report, self)", to = "        local ok, err = pcall(report, self)\n        vanilla(self, ...)" },
    { name = "選單多一列就不送", file = "client", from = "    G.sent = G.sent + 1", to = "    if #panel.comboBox.options ~= presets:size() then return end\n    G.sent = G.sent + 1" },
    { name = "照選單的列數送", file = "client", from = "for i = 1, presets:size() do", to = "for i = 1, #panel.comboBox.options do" },
    { name = "過長的名稱照送", file = "client", from = "if #list[i].name > NAME_MAX then", to = "if false then" },
    { name = "玩家端名稱上限少一", file = "client", from = "#list[i].name > NAME_MAX", to = "#list[i].name >= NAME_MAX" },
    { name = "地上與車上的也送", file = "client", from = 'if not instanceof(radio, "Radio") then return end', to = "" },
    { name = "序號不加", file = "client", from = "G.sent = G.sent + 1", to = "G.sent = 1" },
    { name = "玩家端出錯外洩", file = "client", from = "local ok, err = pcall(report, self)", to = "local ok, err = true, report(self)" },
    { name = "伺服器閘門", file = "guard", from = 'if type(isServer) == "function" and isServer() then', to = "if true then" },
    { name = "伺服器重複登記", file = "server", from = "    if installed then return end\n", to = "" },
    { name = "伺服器重載重複登記", file = "server", from = "if MDFX_RadioPresetServer then return end", to = "" },
    { name = "伺服器不驗形狀", file = "server", from = "if not (PresetEntry and PresetEntry.new) then", to = "if false then" },
    { name = "不看指令名", file = "server", from = " or command ~= COMMAND", to = "" },
    { name = "不看模組名", file = "server", from = "module ~= MODULE or ", to = "" },
    { name = "沒有玩家也做", file = "server", from = " or not player then", to = " then" },
    { name = "不驗參數表", file = "server", from = 'type(args) ~= "table" or ', to = "" },
    { name = "不驗編號", file = "server", from = "not whole(args.id) or ", to = "" },
    { name = "不驗清單", file = "server", from = 'type(args.list) ~= "table" or ', to = "" },
    { name = "不驗序號", file = "server", from = " or not whole(args.n)", to = "" },
    { name = "整數不看類別", file = "server", from = 'type(v) == "number" and ', to = "" },
    { name = "小數也算整數", file = "server", from = " and v % 1 == 0", to = "" },
    { name = "不看在不在身上", file = "server", from = 'if not radio then return "not carried by this player" end', to = "" },
    { name = "不看物品類別", file = "server", from = 'instanceof(radio, "Radio") and ', to = "" },
    { name = "電視也收", file = "server", from = " or data:getIsTelevision()", to = "" },
    { name = "不能調頻的也收", file = "server", from = " or data:isNoTransmit()", to = "" },
    { name = "不看筆數", file = "server", from = 'if total > presets:getMaxPresets() then return "too many channels" end', to = "" },
    { name = "筆數上限少一", file = "server", from = "total > presets:getMaxPresets()", to = "total >= presets:getMaxPresets()" },
    { name = "用 # 算筆數", file = "server", from = "for _ in pairs(list) do total = total + 1 end", to = "total = #list" },
    { name = "不看項目類別", file = "server", from = 'type(e) ~= "table" or ', to = "" },
    { name = "不看名稱類別", file = "server", from = 'type(e.name) ~= "string" or ', to = "" },
    { name = "不看名稱長度", file = "server", from = " or #e.name > NAME_MAX", to = "" },
    { name = "名稱上限少一", file = "server", from = "#e.name > NAME_MAX", to = "#e.name >= NAME_MAX" },
    { name = "不看頻率類別", file = "server", from = "not whole(e.freq) or ", to = "" },
    { name = "不看頻率下限", file = "server", from = "e.freq < low or ", to = "" },
    { name = "不看頻率上限", file = "server", from = " or e.freq > high", to = "" },
    { name = "下限不含", file = "server", from = "e.freq < low", to = "e.freq <= low" },
    { name = "下限不容許捨去", file = "server", from = "math.floor(data:getMinChannelRange() / 1000 * 1000)", to = "data:getMinChannelRange()" },
    { name = "下限一律放寬 1", file = "server", from = "math.floor(data:getMinChannelRange() / 1000 * 1000)", to = "data:getMinChannelRange() - 1" },
    { name = "上限不含", file = "server", from = "e.freq > high", to = "e.freq >= high" },
    { name = "不看序號", file = "server", from = "if args.n <= (mine.done[id] or 0) then return end", to = "" },
    { name = "不記序號", file = "server", from = "    mine.done[id] = args.n\n", to = "" },
    { name = "序號不分玩家", file = "server", from = "local onlineID, id = player:getOnlineID(), radio:getID()", to = "local onlineID, id = 0, radio:getID()" },
    { name = "序號不分收音機", file = "server", from = "local onlineID, id = player:getOnlineID(), radio:getID()", to = "local onlineID, id = player:getOnlineID(), 0" },
    { name = "重新登入序號不重算", file = "server", from = "if not mine or mine.player ~= player then", to = "if not mine then" },
    { name = "不先清掉舊的", file = "server", from = "    presets:clearPresets()\n", to = "" },
    { name = "伺服器出錯外洩", file = "server", from = "local ok, why = pcall(apply, player, args)", to = "local ok, why = true, apply(player, args)" },
    { name = "拒絕不記", file = "server", from = "if ok and not why then return end", to = "if true then return end" },
    { name = "拒絕行不封頂", file = "server", from = "if n > LOG_LIMIT then", to = "if false then" },
    { name = "照做的每次都記", file = "guard", from = "if warned[key] then", to = "if false then" },
}

local function mutate(m)
    local srcs = {}
    for k, v in pairs(SOURCES) do srcs[k] = v end
    local src = srcs[m.file]
    local s, e = src:find(m.from, 1, true)
    if not s then return nil, "pattern not found: " .. m.from end
    if src:find(m.from, e + 1, true) then return nil, "pattern not unique: " .. m.from end
    srcs[m.file] = src:sub(1, s - 1) .. m.to .. src:sub(e + 1)
    if not load(srcs[m.file]) then return nil, "mutant does not compile" end
    return srcs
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
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if ok and failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m.name, checks))
            else
                realPrint(string.format("  KILLED    %s（%s）", m.name, ok and (failures .. "/" .. checks .. " 項轉紅") or ("拋錯 " .. tostring(checks))))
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
