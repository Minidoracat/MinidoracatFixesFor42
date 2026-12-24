--[[
MDFX_NotebookLockServer — 多人遊戲裡鎖上的筆記本，離開自己手上就沒鎖了（伺服器端）
玩家端那一半是 client/Fixes/MDFX_NotebookLock.lua（缺陷與後果寫在那支的檔頭）；兩支合起來是 docs/fixes.md 的 MDFX_NotebookLock。

【本補丁】
收玩家按「確認」後送來的鎖定狀態，改伺服器自己那份物品。之後存檔、搬移、給別人看都會帶著（Literature.java:306-308、376-378）。
指令只說「哪一件、要鎖還是解鎖」，其餘由伺服器決定：
- 物品從寄件者自己身上找（含身上的袋子），找不到就不做；player 由寄件者的連線解析（GameServer.java:2184）。
- 只收可以書寫的物品；一寫就鎖死的證件（ItemTag.LOCK_ON_WRITE）不收。
- 鎖主一律填寄件者的帳號，不採用指令帶來的名稱。
- 已經被別人鎖上的，只有本人或有 EditItem 權限的管理員能改。
- 指令走的通道不保證先後（PacketTypes.java:518，reliability 2）：同一件物品晚到的舊指令（序號 n 較小）略過。
不符的記一行、不做；每個連線最多 LOG_LIMIT 行。

【已知限制】
- 筆記本的內容仍由玩家端送出、伺服器照收，改過的遊戲還是能改別人鎖上的內容。這支只補鎖定狀態。
- 連線掉包時，按「確認」後馬上把本子放下，指令可能比搬移晚到、因為不在身上而不做；原版存文字的同步也一樣
  （SyncItemFieldsPacket.java:626-628）。

【安裝】MDFX_Guard.onServer：只在多人伺服器（含自己開房）。
]]

-- 不用檔內變數：管理員 reloadlua 這個檔時不能再登記一次
if MDFX_NotebookLockServer then return end
MDFX_NotebookLockServer = true

local MODULE, COMMAND = "MinidoracatFixes", "notebookLock"
local LOG_LIMIT, MAX_TRACKED = 5, 200
local DOC = " See docs/fixes.md MDFX_NotebookLock"

local count = MDFX_Guard.refusalLog(LOG_LIMIT, MAX_TRACKED)
local latest = {} -- onlineID → { player, done＝物品 ID → 最後照做的序號 }；只記真的在身上的筆記本
local installed = false

-- 回拒絕原因；nil＝已照做
local function apply(player, args)
    if type(args) ~= "table" or type(args.id) ~= "number" or type(args.lock) ~= "boolean" or type(args.n) ~= "number" then return "bad arguments" end
    local item = player:getInventory():getItemWithIDRecursiv(args.id)
    if not item then return "not carried by this player" end
    if not instanceof(item, "Literature") or not item:canBeWrite() or item:hasTag(ItemTag.LOCK_ON_WRITE) then return "not a notebook" end
    local owner, name = item:getLockedBy(), player:getUsername()
    if owner and owner ~= name and not MDFX_Guard.hasCapability(player, Capability.EditItem) then return "locked by another player" end
    local onlineID, id = player:getOnlineID(), item:getID()
    local mine = latest[onlineID]
    if not mine or mine.player ~= player then
        mine = { player = player, done = {} }
        latest[onlineID] = mine
    end
    if args.n <= (mine.done[id] or 0) then return end
    mine.done[id] = args.n
    item:setLockedBy(args.lock and name or nil)
    MDFX_Guard.warnOnce("notebookLock:used", "MDFX_NotebookLock: stored a notebook lock change on the server (vanilla keeps it on the player's client only)."
        .. " Further changes not logged this session." .. DOC)
end

local function onClientCommand(module, command, player, args)
    if module ~= MODULE or command ~= COMMAND or not player then return end
    local ok, why = pcall(apply, player, args)
    if ok and not why then return end
    local n, who = count(player)
    if n == nil then return end
    if n > LOG_LIMIT then
        print("[MinidoracatFixes] MDFX_NotebookLock reached LOG_LIMIT for " .. who .. "; further refusals from this connection are not logged until the counters reset." .. DOC)
        return
    end
    print("[MinidoracatFixes] MDFX_NotebookLock refused a notebook lock change (" .. (ok and why or "error: " .. tostring(why)) .. "): " .. who .. "." .. DOC)
end

MDFX_Guard.onServer(function()
    if installed then return end
    -- 少了這兩個常數，hasTag(nil)／hasCapability(nil) 會安靜回 false：證件變成可以鎖、管理員解不了鎖
    if not (ItemTag and ItemTag.LOCK_ON_WRITE and Capability and Capability.EditItem) then
        MDFX_Guard.warnOnce("notebookLock:shape", "MDFX_NotebookLock NOT installed: engine API shape changed; re-check docs/fixes.md." .. DOC)
        return
    end
    installed = true
    Events.OnClientCommand.Add(onClientCommand)
end)
