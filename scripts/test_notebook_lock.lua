-- MDFX_NotebookLock 離線自我檢查（玩家端＋伺服器端一起測往返）
-- 用法（repo 根目錄）： lua scripts/test_notebook_lock.lua [--mutants]
--
-- 照載本機遊戲的原版 client/ISUI/ISUIWriteJournal.lua（PZ_HOME 可改安裝目錄），按鈕的行為全部由原版 onClick／destroy 做；
-- 物品在玩家端與伺服器各有一份（多人遊戲的樣子），鎖定狀態只有伺服器那份會存檔、給別人看。
-- 真的封包、存檔與別人的畫面由 E2E notebook-lock 驗。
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
    vanilla = readFile(PZ_HOME .. "/media/lua/client/ISUI/ISUIWriteJournal.lua"),
    client = readFile(MOD_LUA .. "client/Fixes/MDFX_NotebookLock.lua"),
    server = readFile(MOD_LUA .. "server/Fixes/MDFX_NotebookLockServer.lua"),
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

local function stubUI() -- 視窗的按鈕、輸入框：什麼都不做、記得住 setEditable
    local o = { javaObject = { setCursorLine = function() end } }
    for _, m in ipairs({ "setImage", "setTooltip", "setEnable", "setText", "setVisible" }) do o[m] = function() end end
    function o:setEditable(v) self.editable = v end
    function o:getText() return "text" end
    return o
end

local function newItem(id, o)
    o = o or {}
    local it = { id = id, lockedBy = o.lockedBy, _class = o.class or "Literature" }
    function it:getID() return self.id end
    function it:getLockedBy() return self.lockedBy end
    function it:setLockedBy(v) self.lockedBy = v end
    function it:canBeWrite() return o.write ~= false end
    function it:hasTag(tag) return tag == ItemTag.LOCK_ON_WRITE and o.lockOnWrite == true end
    return it
end

local function newPlayer(name, onlineID, items, admin)
    local p = { items = items or {} }
    function p:getUsername() return name end
    function p:getOnlineID() return onlineID end
    function p:getSteamID() return 0 end
    function p:getRole() return { hasCapability = function(_, c) return admin == true and c == "EditItem" end } end
    function p:getInventory()
        return { getItemWithIDRecursiv = function(_, id)
            assert(type(id) == "number")
            for _, it in ipairs(self.items) do if it.id == id then return it end end
        end }
    end
    return p
end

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
    local function reset(mode)
        W = { prints = {}, sent = {}, clicks = 0 }
        Events = { OnGameStart = newEvent(), OnGameBoot = newEvent(), OnClientCommand = newEvent() }
        isClient = function() return mode == "client" end
        isServer = function() return mode == "server" end
        instanceof = function(o, class) return type(o) == "table" and o._class == class end
        ItemTag = { LOCK_ON_WRITE = "lockonwrite" }
        Capability = { EditItem = "EditItem" }
        sendClientCommand = function(player, module, command, args)
            W.sent[#W.sent + 1] = { player = player, module = module, command = command, args = args }
        end
        print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
            W.prints[#W.prints + 1] = table.concat(parts, " ")
        end
        getTextManager = function() return { getFontHeight = function() return 10 end } end
        UIFont, getText, getTexture = {}, function(k) return k end, function() end
        ZombRand = function() return 42 end
        UIManager = { setShowPausedMessage = function() end, getSpeedControls = function() end }
        JoypadState = { players = {} }
        ISCollapsableWindowJoypad = {}
        function ISCollapsableWindowJoypad:derive(type)
            local cls = { Type = type, setVisible = function() end, removeFromUIManager = function() end, joypadIndex = 1 }
            function cls:clearJoypadFocus() end
            function cls:restoreJoypadFocus() end
            function cls:insertNewListOfButtons(row) self.joypadButtonsY[#self.joypadButtonsY + 1] = row end
            function cls:insertNewLineOfButtons(button) self:insertNewListOfButtons({ button }) end
            cls.__index = cls
            return cls
        end
        MDFX_Guard, MDFX_NotebookLock, MDFX_NotebookLockServer = nil, nil, nil
        run("vanilla")
    end
    local function printed(needle)
        local n = 0
        for _, line in ipairs(W.prints) do if line:find(needle, 1, true) then n = n + 1 end end
        return n
    end

    -- ── 玩家端：開窗、按鈕、關窗都走原版 ──
    local function client(mode, noFix)
        reset(mode or "client")
        if not noFix then run("client") end
        fire(Events.OnGameStart)
    end
    local alice = newPlayer("alice", 3)
    local function open(item, by)
        local w = setmetatable({ notebook = item, character = by or alice, playerNum = 0, newPage = {}, currentPage = 1, numberOfPages = 1 }, ISUIWriteJournal)
        w.title, w.entry, w.lockButton, w.pinButton = stubUI(), stubUI(), stubUI(), stubUI()
        w.lockButton.internal = item:getLockedBy() and "UNLOCKBOOK" or "LOCKBOOK"
        w.onclick = function() W.clicks = W.clicks + 1 w:destroy() end -- 原版：清掉動作佇列，動作的 stop 再關一次視窗
        return w
    end
    local function press(w, internal)
        w:onClick(internal and { internal = internal } or w.lockButton)
    end

    client("client", true)
    local it = newItem(1)
    local w = open(it)
    press(w)
    press(w, "CANCEL")
    check("0 原版：按鎖頭當場生效、取消不還原、伺服器不知道", it.lockedBy == "alice" and #W.sent == 0)

    client("single")
    it = newItem(1)
    w = open(it)
    press(w)
    press(w, "CANCEL")
    check("1 單人：不安裝，照原版", it.lockedBy == "alice" and #W.sent == 0 and #W.prints == 0)

    client()
    it = newItem(11)
    w = open(it)
    press(w)
    check("2 按鎖頭：畫面照原版變成鎖上、還不送", it.lockedBy == "alice" and w.entry.editable == false and #W.sent == 0)
    press(w, "OK")
    local s = W.sent[1] or { args = {} }
    check("2 按確定：送一則上鎖、帶物品編號、不帶名稱", #W.sent == 1 and s.player == alice and s.module == "MinidoracatFixes" and s.command == "notebookLock"
        and s.args.id == 11 and s.args.lock == true and s.args.n == 1 and s.args.name == nil, #W.sent)
    check("2 按確定：自己那份維持鎖上、原版的收尾只跑一次", it.lockedBy == "alice" and W.clicks == 1)
    w = open(it)
    press(w)
    press(w, "OK")
    check("2 自己解鎖：送一則解鎖、序號往上加", #W.sent == 2 and W.sent[2].args.lock == false and W.sent[2].args.n == 2 and it.lockedBy == nil)

    client()
    it = newItem(12)
    w = open(it)
    press(w)
    press(w, "CANCEL")
    check("3 按取消：還原成沒鎖、不送", it.lockedBy == nil and #W.sent == 0 and W.clicks == 1)
    it = newItem(12, { lockedBy = "alice" })
    w = open(it)
    press(w)
    w:close()
    check("3 解鎖後關掉視窗：還原成鎖上、不送", it.lockedBy == "alice" and #W.sent == 0)
    it = newItem(12)
    w = open(it)
    press(w)
    press(w)
    press(w)
    w:destroy()
    check("3 連按三次後動作被打斷：還原成開窗時的樣子", it.lockedBy == nil and #W.sent == 0)
    w = open(it)
    press(w)
    press(w)
    press(w, "OK")
    check("3 鎖上又解開再確定：和開窗時一樣就不送", #W.sent == 0 and it.lockedBy == nil)
    it = newItem(12, { lockedBy = "alice" })
    w = open(it)
    press(w, "OK")
    check("3 沒按鎖頭：確定不送、鎖照舊", #W.sent == 0 and it.lockedBy == "alice")
    it.lockedBy = "changed elsewhere"
    w = open(it)
    press(w, "CANCEL")
    check("3 沒按鎖頭：取消不動物品", it.lockedBy == "changed elsewhere")
    it = newItem(12)
    w = open(it)
    press(w)
    w:close()
    it.lockedBy = "changed elsewhere"
    w:destroy()
    check("3 視窗關第二次：不再還原一次", it.lockedBy == "changed elsewhere")

    for _, how in ipairs({ "擋下", "拋錯", "改按取消" }) do
        client("client", true)
        local vanilla = ISUIWriteJournal.onClick
        ISUIWriteJournal.onClick = function(self, button) -- 比本修復早包的其他 MOD：內容不合就不讓「確認」過
            if button.internal == "OK" then
                if how == "拋錯" then error("boom inner") end
                if how == "改按取消" then self:onClick({ internal = "CANCEL" }) end
                return
            end
            return vanilla(self, button)
        end
        run("client")
        fire(Events.OnGameStart)
        it = newItem(15)
        w = open(it)
        press(w)
        local ok = pcall(press, w, "OK")
        check("3 其他 MOD " .. how .. "「確認」：不送、不遮蔽錯誤", #W.sent == 0 and ok == (how ~= "拋錯"))
        check("3 其他 MOD " .. how .. "「確認」：取消了才還原", (it.lockedBy == nil) == (how == "改按取消"))
        press(w, "CANCEL")
        check("3 其他 MOD " .. how .. "「確認」後按取消：照樣還原", it.lockedBy == nil and #W.sent == 0)
        for _, leave in ipairs({ "close", "destroy" }) do -- 關視窗、走開
            w = open(it)
            press(w)
            pcall(press, w, "OK")
            w[leave](w)
            check("3 其他 MOD " .. how .. "「確認」後直接 " .. leave .. "：照樣還原、不送", it.lockedBy == nil and #W.sent == 0)
        end
    end

    client("client", true)
    local function readOnly(noButton) -- 別人鎖上的本子：原版不建鎖頭按鈕
        w = open(newItem(16, { lockedBy = "bob" }))
        w.locked, w.previousPage, w.nextPage = true, stubUI(), stubUI()
        if noButton then w.lockButton = nil end
        return pcall(w.setJoypadButtons, w, { player = 0 })
    end
    check("4 原版：手把打開唯讀的本子會出錯", readOnly(true) == false)
    client()
    check("4 手把打開唯讀的本子：不出錯、可以翻頁、不留假按鈕", readOnly(true) and #w.joypadButtonsY == 3 and w.joypadButtonsY[3][2] == w.nextPage and w.lockButton == nil)
    JoypadState.players[1] = {}
    ISUIWriteJournal.clearJoypadFocus = function() error("boom joypad") end
    check("4 手把畫面更新途中拋錯：錯誤照樣傳出去、假按鈕也拿掉", readOnly(true) == false and w.lockButton == nil)
    client()
    w = open(newItem(16))
    w.deleteButton = stubUI()
    local button = w.lockButton
    check("4 手把打開可以寫的本子：照原版", pcall(w.setJoypadButtons, w, { player = 0 }) and w.lockButton == button and w.joypadButtonsY[3][2] == button)

    client()
    it = newItem(13, { lockOnWrite = true })
    w = open(it)
    press(w)
    press(w, "CANCEL")
    check("4 空白證件：照原版，取消不還原、不送", it.lockedBy == "42" and #W.sent == 0)
    w = open(it)
    press(w)
    press(w, "OK")
    check("4 空白證件：確定不送", #W.sent == 0)

    client()
    it = newItem(14)
    it.getID = function() error("boom id") end
    for _ = 1, 2 do
        it.lockedBy = nil
        w = open(it)
        press(w)
        press(w, "OK")
    end
    check("5 指令沒送成：原版照跑、畫面還原成和伺服器一樣、印一次", W.clicks == 2 and it.lockedBy == nil and printed("boom id") == 1, table.concat(W.prints, " | "))
    for _, name in ipairs({ "onClick", "destroy", "setJoypadButtons", "LOCK_ON_WRITE" }) do
        reset("client")
        local from = name == "LOCK_ON_WRITE" and ItemTag or ISUIWriteJournal
        from[name] = nil
        local destroy = ISUIWriteJournal.destroy
        run("client")
        fire(Events.OnGameStart)
        check("5 少了 " .. name .. "：印 NOT installed、什麼都不包", printed("NOT installed") == 1 and from[name] == nil and ISUIWriteJournal.destroy == destroy)
    end
    client()
    local wrapped = ISUIWriteJournal.onClick
    fire(Events.OnGameStart)
    run("client")
    fire(Events.OnGameStart)
    check("5 重複觸發、重載檔案都不疊第二層", ISUIWriteJournal.onClick == wrapped)

    -- ── 伺服器端 ──
    local function server()
        reset("server")
        run("guard")
        run("server")
        fire(Events.OnGameBoot)
    end
    local function send(p, args, command, module) fire(Events.OnClientCommand, module or "MinidoracatFixes", command or "notebookLock", p, args) end
    local function refused(why) return printed("refused a notebook lock change (" .. why) end

    reset("single")
    run("guard")
    run("server")
    check("6 不是伺服器：不登記", #Events.OnClientCommand.fns == 0)

    server()
    check("6 伺服器：只登記一次", #Events.OnClientCommand.fns == 1, #Events.OnClientCommand.fns)
    run("server")
    check("6 重載檔案：不重複登記", #Events.OnClientCommand.fns == 1)
    for _, name in ipairs({ "LOCK_ON_WRITE", "EditItem" }) do
        reset("server")
        if name == "EditItem" then Capability.EditItem = nil else ItemTag.LOCK_ON_WRITE = nil end
        run("guard")
        run("server")
        fire(Events.OnGameBoot)
        check("6 引擎少了 " .. name .. "：印一行 NOT installed、不登記", printed("NOT installed") == 1 and #Events.OnClientCommand.fns == 0)
    end
    server()
    local item, other = newItem(21), newItem(22, { lockedBy = "bob" })
    local a, b, admin = newPlayer("alice", 3, { item, other }), newPlayer("bob", 4, { item }), newPlayer("boss", 5, { other, item }, true)
    send(a, { id = 21, lock = true, n = 1, name = "bob", lockedBy = "bob" })
    check("7 上鎖：鎖主填寄件者，不看指令帶來的名稱", item.lockedBy == "alice" and printed("stored a notebook lock change") == 1)
    send(b, { id = 21, lock = false, n = 5 })
    check("7 別人解鎖：拒絕、記一行", item.lockedBy == "alice" and refused("locked by another player") == 1 and printed('player="bob"') == 1)
    send(b, { id = 21, lock = true, n = 6 })
    check("7 別人改鎖成自己的：拒絕", item.lockedBy == "alice" and refused("locked by another player") == 2)
    send(a, { id = 21, lock = false, n = 2 })
    check("7 本人解鎖", item.lockedBy == nil)
    send(a, { id = 22, lock = false, n = 3 })
    check("7 物品在自己身上、鎖是別人的：拒絕", other.lockedBy == "bob")
    send(admin, { id = 22, lock = false, n = 1 })
    check("7 有權限的管理員可以解鎖", other.lockedBy == nil)
    check("7 照做的只記第一次、訊息帶條目名", printed("stored a notebook lock change") == 1 and printed("See docs/fixes.md MDFX_NotebookLock") == #W.prints)

    server()
    item, other = newItem(21), newItem(22)
    a = newPlayer("alice", 3, { item, other })
    send(a, { id = 21, lock = true, n = 2 })
    send(a, { id = 21, lock = false, n = 1 })
    check("7 解鎖比後來的上鎖晚到：略過、不當成拒絕", item.lockedBy == "alice" and printed("refused") == 0)
    send(a, { id = 22, lock = true, n = 1 })
    check("7 序號一件一件分開算：另一本照做", other.lockedBy == "alice")
    a = newPlayer("alice", 3, { item, other })
    send(a, { id = 21, lock = false, n = 1 })
    check("7 重新登入後序號從頭算", item.lockedBy == nil)

    server()
    local far, book, card = newItem(31), newItem(32, { write = false }), newItem(33, { lockOnWrite = true })
    local bag = newItem(34, { class = "InventoryItem" })
    a = newPlayer("alice", 3, { book, card, bag })
    send(a, { id = 31, lock = true, n = 1 })
    check("8 不在自己身上：不做", far.lockedBy == nil and refused("not carried by this player") == 1)
    send(a, { id = 32, lock = true, n = 2 })
    send(a, { id = 33, lock = true, n = 3 })
    send(a, { id = 34, lock = true, n = 4 })
    check("8 不能書寫的、空白證件、不是紙本：不做", book.lockedBy == nil and card.lockedBy == nil and bag.lockedBy == nil and refused("not a notebook") == 3)
    server()
    for _, bad in ipairs({ { lock = true, n = 1 }, { id = "31", lock = true, n = 1 }, { id = 31, n = 1 }, { id = 31, lock = 1, n = 1 }, { id = 31, lock = true } }) do
        send(newPlayer("x" .. tostring(bad), 9), bad)
    end
    send(newPlayer("y", 8), nil)
    check("8 壞參數：不丟錯、記原因", refused("bad arguments") == 6, table.concat(W.prints, " | "))
    server()
    a = newPlayer("alice", 3, { item })
    item.lockedBy = nil
    send(a, { id = 21, lock = true, n = 1 }, "other")
    send(a, { id = 21, lock = true, n = 1 }, nil, "OtherMod")
    send(nil, { id = 21, lock = true, n = 1 })
    check("8 別的指令、別的模組、沒有玩家：不理會", item.lockedBy == nil and #W.prints == 0)
    for _ = 1, 20 do send(a, { id = 99, lock = true, n = 1 }) end
    send(b, { id = 99, lock = true, n = 1 })
    check("8 一個人洗版：5 行加 1 行上限；別人照記", refused("not carried") == 6 and printed("reached LOG_LIMIT") == 1 and #W.prints == 7, #W.prints)
    server()
    a = newPlayer("alice", 3)
    a.getInventory = function() error("boom inv") end
    local ok = pcall(send, a, { id = 1, lock = true, n = 1 })
    check("8 內部出錯：不外洩、記原因", ok and refused("error: ") == 1 and printed("boom inv") == 1)

    return checks, failures
end

local MUTANTS = {
    { name = "單人也裝", file = "client", from = "if installed or not isClient() then return end", to = "if installed then return end" },
    { name = "重複安裝", file = "client", from = "if installed or not isClient() then return end", to = "if not isClient() then return end" },
    { name = "重載檔案重包", file = "client", from = "if MDFX_NotebookLock then return end", to = "" },
    { name = "不驗 onClick", file = "client", from = 'type(cls.onClick) == "function" and ', to = "" },
    { name = "不驗 destroy", file = "client", from = 'type(cls.destroy) == "function"\n        and ', to = "" },
    { name = "不驗 setJoypadButtons", file = "client", from = 'type(cls.setJoypadButtons) == "function" and ', to = "" },
    { name = "不驗 LOCK_ON_WRITE", file = "client", from = "ItemTag and ItemTag.LOCK_ON_WRITE) then", to = "true) then" },
    { name = "手把唯讀不補", file = "client", from = "if not self.locked or self.lockButton then", to = "if true then" },
    { name = "手把連可以寫的也換掉", file = "client", from = "if not self.locked or self.lockButton then", to = "if false then" },
    { name = "手把假按鈕留著", file = "client", from = "        self.lockButton = nil\n", to = "" },
    { name = "序號不加", file = "client", from = "G.sent = G.sent + 1", to = "G.sent = 1" },
    { name = "還原後不清掉", file = "client", from = "    window.MDFX_lockedBy = nil -- 同", to = "    -- 同" },
    { name = "不記開窗時的鎖", file = "client", from = 'then guarded(remember, self) end', to = "then end" },
    { name = "每次按鎖頭都重記", file = "client", from = "window.MDFX_lockedBy == nil and not window.notebook", to = "not window.notebook" },
    { name = "空白證件也處理", file = "client", from = " and not window.notebook:hasTag(ItemTag.LOCK_ON_WRITE)", to = "" },
    { name = "沒鎖和沒按過分不清", file = "client", from = "window.MDFX_lockedBy = window.notebook:getLockedBy() or false", to = "window.MDFX_lockedBy = window.notebook:getLockedBy()" },
    { name = "取消不還原", file = "client", from = "        guarded(restore, self)\n", to = "" },
    { name = "確定不送", file = "client", from = "if self.MDFX_confirming then guarded(report, self) end", to = "" },
    { name = "送出後又還原", file = "client", from = "    window.MDFX_lockedBy = nil -- 送", to = "    -- 送" },
    { name = "按下確定就算數", file = "client", from = 'self.MDFX_confirming = pressed == "OK"', to = 'if pressed == "OK" then guarded(report, self) end' },
    { name = "確定途中改按取消也算確定", file = "client", from = 'self.MDFX_confirming = pressed == "OK"', to = 'if pressed == "OK" then self.MDFX_confirming = true end' },
    { name = "確定沒關窗也記著", file = "client", from = "        self.MDFX_confirming = nil\n", to = "" },
    { name = "確定拋錯也記著", file = "client", from = "pcall(onClick, self, button, ...)", to = "true, onClick(self, button, ...)" },
    { name = "吞掉原函式的錯", file = "client", from = "        self.MDFX_confirming = nil\n        if not ok then error(err) end\n", to = "        self.MDFX_confirming = nil\n" },
    { name = "吞掉手把那支的錯", file = "client", from = "        self.lockButton = nil\n        if not ok then error(err) end\n", to = "        self.lockButton = nil\n" },
    { name = "手把那支拋錯時假按鈕留著", file = "client", from = "pcall(setJoypadButtons, self, ...)", to = "true, setJoypadButtons(self, ...)" },
    { name = "沒按過鎖頭也還原", file = "client", from = "if window.MDFX_lockedBy == nil then return end", to = "" },
    { name = "還原寫成 false", file = "client", from = "setLockedBy(window.MDFX_lockedBy or nil)", to = "setLockedBy(window.MDFX_lockedBy)" },
    { name = "取消也送", file = "client", from = "if self.MDFX_confirming then guarded(report, self) end", to = "guarded(report, self)" },
    { name = "每個按鈕都算確定", file = "client", from = 'self.MDFX_confirming = pressed == "OK"', to = "self.MDFX_confirming = true" },
    { name = "沒變也送", file = "client", from = "if before == nil or before == now then return end", to = "if before == nil then return end" },
    { name = "沒按過鎖頭也送", file = "client", from = "if before == nil or before == now then return end", to = "if before == now then return end" },
    { name = "上鎖解鎖送反", file = "client", from = "lock = now ~= false", to = "lock = now == false" },
    { name = "玩家端出錯外洩", file = "client", from = "local ok, err = pcall(fn, window)", to = "local ok, err = true, fn(window)" },
    { name = "玩家端錯誤不節流", file = "client", from = "if not ok and not complained then", to = "if not ok then" },
    { name = "伺服器閘門", file = "guard", from = 'if type(isServer) == "function" and isServer() then', to = "if true then" },
    { name = "伺服器重複登記", file = "server", from = "    if installed then return end\n", to = "" },
    { name = "伺服器重載重複登記", file = "server", from = "if MDFX_NotebookLockServer then return end", to = "" },
    { name = "不看模組與指令", file = "server", from = "module ~= MODULE or command ~= COMMAND or ", to = "" },
    { name = "不看指令名", file = "server", from = " or command ~= COMMAND", to = "" },
    { name = "不看模組名", file = "server", from = "module ~= MODULE or ", to = "" },
    { name = "沒有玩家也做", file = "server", from = " or not player then", to = " then" },
    { name = "不驗參數表", file = "server", from = 'type(args) ~= "table" or ', to = "" },
    { name = "不驗編號", file = "server", from = 'type(args.id) ~= "number" or ', to = "" },
    { name = "不驗鎖定值", file = "server", from = ' or type(args.lock) ~= "boolean"', to = "" },
    { name = "不驗序號", file = "server", from = ' or type(args.n) ~= "number"', to = "" },
    { name = "不看序號", file = "server", from = "if args.n <= (mine.done[id] or 0) then return end", to = "" },
    { name = "不記序號", file = "server", from = "    mine.done[id] = args.n\n", to = "" },
    { name = "序號不分物品", file = "server", from = "local onlineID, id = player:getOnlineID(), item:getID()", to = "local onlineID, id = player:getOnlineID(), 0" },
    { name = "重新登入序號不重算", file = "server", from = "if not mine or mine.player ~= player then", to = "if not mine then" },
    { name = "伺服器不驗形狀", file = "server", from = "if not (ItemTag and ItemTag.LOCK_ON_WRITE and Capability and Capability.EditItem) then", to = "if false then" },
    { name = "不看在不在身上", file = "server", from = 'if not item then return "not carried by this player" end', to = "" },
    { name = "不看物品類別", file = "server", from = 'not instanceof(item, "Literature") or ', to = "" },
    { name = "不看能不能寫", file = "server", from = "not item:canBeWrite() or ", to = "" },
    { name = "證件也收", file = "server", from = " or item:hasTag(ItemTag.LOCK_ON_WRITE)", to = "" },
    { name = "不看鎖主", file = "server", from = "if owner and owner ~= name and not", to = "if false and not" },
    { name = "本人也要權限", file = "server", from = "owner and owner ~= name and not", to = "owner and not" },
    { name = "管理員也擋", file = "server", from = " and not MDFX_Guard.hasCapability(player, Capability.EditItem)", to = "" },
    { name = "鎖主用指令給的名稱", file = "server", from = "args.lock and name or nil", to = "args.lock and (args.lockedBy or name) or nil" },
    { name = "只鎖不解", file = "server", from = "args.lock and name or nil", to = "name" },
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
