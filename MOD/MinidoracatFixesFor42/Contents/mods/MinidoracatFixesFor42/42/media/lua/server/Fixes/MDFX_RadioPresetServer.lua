--[[
MDFX_RadioPresetServer — 對講機沒拿在手上時改的頻道清單，重新登入後不見（伺服器端）
玩家端那一半是 client/Fixes/MDFX_RadioPreset.lua（缺陷與後果寫在那支的檔頭）；兩支合起來是 docs/fixes.md 的 MDFX_RadioPreset。

【本補丁】
收玩家改完後送來的整份清單，改寫伺服器自己那台。之後存檔、搬移、裝到車上都用這一份。
- 收音機從寄件者自己身上找（含身上的袋子），找不到就不做；player 由寄件者的連線解析（GameServer.java:2184）。
- 只收原版頻道區會出現的收音機（不是電視、不是不能調頻的，RWMChannel.lua:211）。
- 筆數不超過那台的上限（RWMChannel.lua:135），頻率在那台的範圍內（:138、149 的滑桿）；名稱原版沒有上限，這裡收到 NAME_MAX 字。
  有一項不符就整份不收、不改；新的清單全部建好才換掉舊的。
- 指令走的通道不保證先後（PacketTypes.java:518，reliability 2）：同一台晚到的舊清單（序號 n 較小）略過。
不符的記一行、不做；每個連線最多 LOG_LIMIT 行。

【已知限制】
- 拿在手上的收音機，原版自己的封包也會到；連線掉包時它可能比這裡晚到，那一次的結果和原版相同（刪除後可能重複一個）。
- 改完馬上把收音機放下或交給別人，指令可能比搬移晚到、因為不在身上而不做。

【安裝】MDFX_Guard.onServer：只在多人伺服器（含自己開房）。
]]

-- 不用檔內變數：管理員 reloadlua 這個檔時不能再登記一次
if MDFX_RadioPresetServer then return end
MDFX_RadioPresetServer = true

local MODULE, COMMAND = "MinidoracatFixes", "radioPresets"
local NAME_MAX = 128 -- 和 MinidoracatEconomy 收收音機時的名稱上限相同
local LOG_LIMIT, MAX_TRACKED = 5, 200
local DOC = " See docs/fixes.md MDFX_RadioPreset"

local count = MDFX_Guard.refusalLog(LOG_LIMIT, MAX_TRACKED)
local latest = {} -- onlineID → { player, done＝物品 ID → 最後照做的序號 }；只記真的在身上的收音機
local installed = false

-- 整數；NaN、無限大和超出 Java int 的，餘數都不是 0（KahluaThread.java primitiveMath）
local function whole(v) return type(v) == "number" and v % 1 == 0 end

-- 回拒絕原因；nil＝已照做
local function apply(player, args)
    if type(args) ~= "table" or type(args.list) ~= "table" or not whole(args.id) or not whole(args.n) then return "bad arguments" end
    local radio = player:getInventory():getItemWithIDRecursiv(args.id)
    if not radio then return "not carried by this player" end
    local data = instanceof(radio, "Radio") and radio:getDeviceData()
    if not data or data:getIsTelevision() or data:isNoTransmit() then return "not a radio with a channel list" end
    local presets, list, total, fresh = data:getDevicePresets(), args.list, 0, {}
    for _ in pairs(list) do total = total + 1 end -- 不用 #：鍵不是從 1 連續的表，Kahlua 會算成 0 或只算前段
    if total > presets:getMaxPresets() then return "too many channels" end
    -- 滑桿以 MHz 為單位，換回整數時無條件捨去，所以拉到最低可能比下限少 1（做出來的收音機下限是隨機的，
    -- RecipeCodeOnCreate.java:578；例如 1001 變成 1000）
    local low, high = math.floor(data:getMinChannelRange() / 1000 * 1000), data:getMaxChannelRange()
    for i = 1, total do
        local e = list[i]
        if type(e) ~= "table" or type(e.name) ~= "string" or #e.name > NAME_MAX then return "bad channel name" end
        if not whole(e.freq) or e.freq < low or e.freq > high then return "frequency out of range" end
        fresh[i] = PresetEntry.new(e.name, e.freq)
    end
    local onlineID, id = player:getOnlineID(), radio:getID()
    local mine = latest[onlineID]
    if not mine or mine.player ~= player then
        mine = { player = player, done = {} }
        latest[onlineID] = mine
    end
    if args.n <= (mine.done[id] or 0) then return end
    presets:clearPresets()
    -- 不用 addPreset：它會丟掉同名或同頻率的，玩家端的清單沒有這個限制
    for i = 1, total do presets:getPresets():add(fresh[i]) end
    mine.done[id] = args.n
    MDFX_Guard.warnOnce("radioPreset:used", "MDFX_RadioPreset: stored a radio channel list on the server (vanilla drops it unless the radio is in a hand)."
        .. " Further changes not logged this session." .. DOC)
end

local function onClientCommand(module, command, player, args)
    if module ~= MODULE or command ~= COMMAND or not player then return end
    local ok, why = pcall(apply, player, args)
    if ok and not why then return end
    local n, who = count(player)
    if n == nil then return end
    if n > LOG_LIMIT then
        print("[MinidoracatFixes] MDFX_RadioPreset reached LOG_LIMIT for " .. who .. "; further refusals from this connection are not logged until the counters reset." .. DOC)
        return
    end
    print("[MinidoracatFixes] MDFX_RadioPreset refused a radio channel list (" .. (ok and why or "error: " .. tostring(why)) .. "): " .. who .. "." .. DOC)
end

MDFX_Guard.onServer(function()
    if installed then return end
    if not (PresetEntry and PresetEntry.new) then
        MDFX_Guard.warnOnce("radioPreset:shape", "MDFX_RadioPreset NOT installed: engine API shape changed; re-check docs/fixes.md." .. DOC)
        return
    end
    installed = true
    Events.OnClientCommand.Add(onClientCommand)
end)
