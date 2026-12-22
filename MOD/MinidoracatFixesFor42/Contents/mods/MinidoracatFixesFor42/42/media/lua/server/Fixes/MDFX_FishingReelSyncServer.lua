--[[
MDFX_FishingReelSyncServer — 多人釣魚時伺服器一律當成沒在收線，釣不到捕食性魚（伺服器端）
玩家端那一半是 client/Fixes/MDFX_FishingReelSync.lua（缺陷與後果寫在那支的檔頭）；兩支合起來是 docs/fixes.md 的 MDFX_FishingReelSync。

【本補丁】
收玩家端回報的「釣線有沒有繃緊」，包裝 Fishing.Fish.new：伺服器自己算出沒在收線、而這位玩家最近 VALID_MS 內的最後一次回報是繃緊時，
改成正在收線。其餘參數與「線要繃緊才會出現」的規則不變：線沒繃緊照樣抽不到捕食性魚，等級、餌、水域、魚量仍由伺服器算。

- 指令的 player 由寄件者的連線解析（GameServer.java:2184），只影響寄件者自己。改過的遊戲可以謊報繃緊，
  效果等於每一竿都在收線。
- 繃緊從收到起只算 VALID_MS：玩家端繃緊時會續報，太久沒收到＝放鬆那則沒送到、已經收竿或停用了回報，改回原版判定。
  時間用 GameTime.getServerTimeMills（伺服器上是 System.nanoTime，GameTime.java:159-176）；getTimestampMs 是系統時鐘，往回調會讓期限變長。
- 回報記在角色物件上：重新登入、重生是新的角色物件，從放鬆開始，序號也重新算。用 onlineID 當鍵，舊的那筆會被蓋掉。
- 不用伺服器的浮標判斷這一竿還在不在：玩家中途取消時伺服器可能留著舊浮標。伺服器的浮標比玩家端晚約 85 計時單位落水
  （FishingRod.lua:63-65、83-88），所以落水時也不清回報。
- 不檢查 Fishing.Fish.new 是不是原版檔的函式：釣魚 MOD（Vanilla Fishing Fix、Fishing Overhaul BR）會包這支。
  它們先包或後包結果都一樣，因為只把「沒在收線」改成「正在收線」，看的都是選魚時的 fish.isReel。

【安裝】MDFX_Guard.onServer：只在多人伺服器（含自己開房）；單人遊戲張力本來就是對的，不安裝。
]]

-- 不用檔內變數：管理員 reloadlua 這個檔時不能再包一層（兩層各記各的狀態）
if MDFX_FishingReelSyncServer then return end
MDFX_FishingReelSyncServer = true

local MODULE, COMMAND = "MinidoracatFixes", "fishingLine"
local VALID_MS = 5000 -- 玩家端每 2 秒續報一次（RESEND_MS），漏一則還接得上
local DOC = " See docs/fixes.md MDFX_FishingReelSync"

local lines = {} -- onlineID → { player, n＝最後一則的序號, taut, at＝收到的時間 }
local installed = false

local function onClientCommand(module, command, player, args)
    if module ~= MODULE or command ~= COMMAND or not player then return end
    if type(args) ~= "table" or type(args.n) ~= "number" or type(args.taut) ~= "boolean" then return end
    local id = player:getOnlineID()
    local line = lines[id]
    if not line or line.player ~= player then
        line = { player = player, n = 0, taut = false }
        lines[id] = line
    end
    if args.n > line.n then
        line.n, line.taut, line.at = args.n, args.taut, GameTime.getServerTimeMills()
    end
end

local function reportedTaut(character)
    local line = lines[character:getOnlineID()]
    if not (line and line.player == character and line.taut and GameTime.getServerTimeMills() - line.at < VALID_MS) then return false end
    MDFX_Guard.warnOnce("fishingReelSync:used", "MDFX_FishingReelSync: a fish bit while player=\""
        .. MDFX_Guard.clip(character:getUsername()) .. "\" was reeling in, but the server saw a slack line;"
        .. " counted it as reeling so predator fish can bite. Further bites not logged this session." .. DOC)
    return true
end

local function complain(err)
    MDFX_Guard.warnOnce("fishingReelSync:error", "MDFX_FishingReelSync could not look up the player's line ("
        .. tostring(err) .. "); handled this bite the vanilla way. Further errors not logged this session." .. DOC)
end

MDFX_Guard.onServer(function()
    if installed then return end
    local fish = Fishing and Fishing.Fish
    if type(fish) ~= "table" or type(fish.new) ~= "function" then
        MDFX_Guard.warnOnce("fishingReelSync:shape",
            "MDFX_FishingReelSync NOT installed: vanilla Fishing.Fish shape changed; re-check docs/fixes.md." .. DOC)
        return
    end
    installed = true
    local original = fish.new
    fish.new = function(self, character, lure, isReel, ...)
        if not isReel then
            local ok, taut = pcall(reportedTaut, character)
            if not ok then
                pcall(complain, taut)
            elseif taut then
                isReel = true
            end
        end
        return original(self, character, lure, isReel, ...)
    end
    Events.OnClientCommand.Add(onClientCommand)
end)
