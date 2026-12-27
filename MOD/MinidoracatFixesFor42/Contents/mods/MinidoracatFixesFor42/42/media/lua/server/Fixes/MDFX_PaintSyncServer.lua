--[[
MDFX_PaintSyncServer — 多人遊戲剛漆完家具，誰都看不到顏色（伺服器端）
玩家端那一半是 client/Fixes/MDFX_PaintSync.lua；兩支合起來是 docs/fixes.md 的 MDFX_PaintSync。

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
漆家具由伺服器完成：上色，再把顏色送給附近的玩家（ISPaintAction.lua:72-73）。那一則訊息寫的時候樓層佔 4 個位元組、讀的時候只讀 1 個
（CustomColorPacket.java:53-54、65-66），後面的內容全部錯位。二級木箱漆的時候還會換成白色圖塊（ISPaintAction.lua:41-43），這個改變沒有送。

【後果】
漆的人和旁邊的人當場都看不到顏色，要走遠再回來或重新登入才有。在地面層，錯位的內容寫進那一格地板的顏色（只有資料變，畫面看不出來）；在地下室，玩家的遊戲會出錯。

【本補丁】
包裝 ISPaintAction.complete。原函式照跑，只在它執行的這段時間，把被漆物件的 transmitCustomColorToClients 換成自己的：
從伺服器那件物件讀出位置、圖塊、顏色，用伺服器指令送給附近每位玩家，原版那一則不送。玩家端收到後照著上色。
- 內容全部來自伺服器自己的物件；玩家端沒有東西送過來。
- 換掉的是那個類別共用的方法，所以只認這次被漆的物件、只認原版那種不帶參數的呼叫，其他照原方法。原函式中途出錯時錯誤照樣往外丟（不包 pcall，留住它的堆疊），
  沒換回的方法下一次漆的時候先換回。
- 自己的部分出錯時記一行、不送。不退回原版那一則：它的內容是錯的。
- 停用：伺服器放一個空檔 OFF_FILE（位置見 docs/fixes.md），重新啟動後整支不裝，完全照原版。

【退場條件】
docs/fixes.md MDFX_PaintSync：官方修好那一則訊息、每件各用自己的顏色物件，而且二級木箱換圖塊也會送。
]]

local MODULE, COMMAND = "MinidoracatFixes", "paint"
local OFF_FILE = "MDFX_PaintSync_off.txt"
local AREA = 120 -- 兩軸各幾格，不看樓層。和 MDFX_ServerCommandGuard 的「載入範圍」相同；玩家端沒載入那一格就略過
local DOC = " See docs/fixes.md MDFX_PaintSync"

-- 圖塊 → 漆之前的圖塊，看到漆的時候換了就記住（原版只有二級木箱，ISPaintAction.lua:41-43；別的 MOD 可能更多）。
-- 之後漆同款都帶著：重漆的那則可能比第一次漆的先到
local before = {}

-- 序號：指令不保證照順序到（PacketTypes.java:518），玩家端靠它認出最新的。放全域：reloadlua 之後要接著數，不然線上的玩家全當成舊的
MDFX_PaintSyncServer = MDFX_PaintSyncServer or { n = 0 }

local function tileOf(object)
    local sprite = object:getSprite()
    return sprite and sprite:getName()
end

local function send(object, was)
    local color, square, index, tile = object:getCustomColor(), object:getSquare(), object:getObjectIndex(), tileOf(object)
    if not color or index < 0 or not tile then return end -- 已經不在格子上時索引是 -1
    if was ~= tile then before[tile] = was end
    local n = MDFX_PaintSyncServer.n + 1
    MDFX_PaintSyncServer.n = n
    local x, y = square:getX(), square:getY()
    local args = { n = n, x = x, y = y, z = square:getZ(), i = index, s = tile, from = before[tile],
        r = color:getR(), g = color:getG(), b = color:getB() }
    local players, told = getOnlinePlayers(), 0
    for i = 0, players:size() - 1 do
        local player = players:get(i)
        if math.abs(player:getX() - x) <= AREA and math.abs(player:getY() - y) <= AREA then
            sendServerCommand(player, MODULE, COMMAND, args)
            told = told + 1
        end
    end
    MDFX_Guard.warnOnce("paintSync:sent", "MDFX_PaintSync: sent the new colour of " .. tile .. " to " .. told
        .. " nearby player(s) in place of vanilla's own message, which clients misread. Further paints not logged this session." .. DOC)
end

local function complain(err)
    MDFX_Guard.warnOnce("paintSync:error", "MDFX_PaintSync could not send a new colour; players see it once the area reloads: "
        .. tostring(err) .. ". Further errors not logged this session." .. DOC)
end

local hooked -- 現在被換掉的方法表、原方法、為了哪一次漆

local function unhook(...)
    if hooked then
        hooked.index.transmitCustomColorToClients = hooked.engine
        hooked = nil
    end
    return ...
end

local function hook(action)
    local object = action.thumpable
    local index = getmetatable(object).__index
    local engine, was = index.transmitCustomColorToClients, tileOf(object)
    if type(engine) ~= "function" then return complain("no transmitCustomColorToClients") end
    hooked = { index = index, engine = engine, action = action }
    index.transmitCustomColorToClients = function(other, ...)
        if other ~= object or select("#", ...) > 0 then return engine(other, ...) end
        local ok, err = pcall(send, object, was)
        if not ok then complain(err) end
    end
end

local decided = false
MDFX_Guard.onServer(function()
    if decided then return end
    decided = true
    local ok, off = pcall(function() return getModStorage():exists(OFF_FILE) end)
    if off ~= false then -- 引擎那邊出錯時 pcall 照樣回 true、結果是 nil（MethodCaller.java:35-43）
        MDFX_Guard.warnOnce("paintSync:off", ok and off and "MDFX_PaintSync is turned off by " .. OFF_FILE .. "; painting works as in vanilla." .. DOC
            or "MDFX_PaintSync NOT installed: could not check for " .. OFF_FILE .. ": " .. tostring(off) .. "." .. DOC)
        return
    end
    MDFX_Guard.wrap({
        name = "paintSync",
        class = "ISPaintAction",
        methods = { "complete" },
        build = function(originals)
            return { complete = function(self, ...)
                -- 別的 MOD 夾在中間、骨架又重包一次時會進來兩次：掛鉤留給外層，那個 MOD 做完後自己送的顏色才攔得到
                if hooked and hooked.action == self then return originals.complete(self, ...) end
                unhook()
                if self.thumpable then
                    local hookOk, err = pcall(hook, self)
                    if not hookOk then complain(err) end
                end
                return unhook(originals.complete(self, ...))
            end }
        end,
    })
end)
