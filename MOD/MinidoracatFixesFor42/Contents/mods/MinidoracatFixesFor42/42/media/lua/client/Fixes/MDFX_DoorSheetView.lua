--[[
MDFX_DoorSheetView — 多人遊戲裡拆掉玻璃門上拉著的床單，光線和視線還是被擋住（玩家端）

【缺陷】（行號為 42.23.0 反編譯快照）
伺服器通知「床單拆了」時，客戶端執行 IsoDoor.removeSheet(null)（IsoDoor.java:2538-2539）。它先記成沒有床單，下一行就用
沒有給的角色去拿物品欄（:2384），丟出例外；後面重算光線與視線的四行（:2391-2401）沒跑到，本來也只在有角色時才跑。

【後果】
拆的人和旁邊的隊友都一樣：床單不見了，光還是照不進來，也看不到門外的殭屍和人（IsoPlayer.java:5744-5764），直到附近有人開關門或拉窗簾。單人遊戲正常。
窗戶的窗簾是另一種物件，拆掉時走一般的移除流程，沒有這個問題。

【本補丁】只重算自己電腦上的畫面，不送任何東西
- 引擎拆床單時不通知 Lua，所以自己記住看得穿、掛得了床單的門（IsoDoor.canAddCurtain，:2244-2253），輪流看床單還在不在：
  由有變沒有，就補做原版漏掉的重算（和單人拆床單同一組，另加原版拉動門簾時也做的視線陰影重算，:2291）。
- 門由引擎依圖塊名稱通知（MapObjects.java:184-218），不掃地圖；每個 tick 只看三十分之一，60 FPS 時約半秒內補好。
- 雙開門開關時，引擎會把中間兩扇拆掉、在斜對角重建，不發任何事件（IsoDoor.java:2718-2753）：門不見了就看一圈鄰格。新的格子可能在隔壁地塊，所以不管舊的那塊地還在不在。
- CoverAny 自己管的門由它補，這裡不重複。
- 例外那一行 console 記錄擋不掉：它在引擎裡，Lua 碰不到。
- 出錯：停用到重開遊戲，記一行，回到原版。
- 停用：玩家在自己電腦放一個空檔 OFF_FILE（位置見 docs/fixes.md），重開遊戲。

【退場條件】
docs/fixes.md MDFX_DoorSheetView：官方讓客戶端拆門上床單時不再丟例外，而且會重算光線與視線。
]]

if MDFX_DoorSheetView then return end
MDFX_DoorSheetView = true

local OFF_FILE = "MDFX_DoorSheetView_off.txt"
local PRIORITY = 7803 -- MapObjects 同圖塊同 priority 會互相覆蓋（MapObjects.java:148-151），取一個少見的值
local ROUND = 30 -- 幾個 tick 看完一輪

local doors, sheet, cursor = {}, {}, 0 -- sheet[門]＝上次看到有沒有床單；nil＝沒在看
local installed, stopped = false, false

local told = {}
local function say(key, message)
    if told[key] then return end
    told[key] = true
    print("[MinidoracatFixes] MDFX_DoorSheetView" .. message .. " See docs/fixes.md MDFX_DoorSheetView")
end

local function stop(message)
    stopped, doors, sheet = true, {}, {}
    say("stop", message .. ". Doors work as in vanilla.")
end

local function guarded(stage, fn, ...)
    if stopped then return end
    local ok, err = pcall(fn, ...)
    if not ok then stop(" turned itself off after an error (" .. stage .. "): " .. tostring(err)) end
end

local function watch(o)
    if sheet[o] ~= nil or not instanceof(o, "IsoDoor") or not o:canAddCurtain() then return end
    sheet[o] = o:HasCurtains() ~= nil
    doors[#doors + 1] = o
end

local function onObject(o)
    guarded("new door", watch, o)
end

local function watchAround(sq)
    for x = sq:getX() - 1, sq:getX() + 1 do
        for y = sq:getY() - 1, sq:getY() + 1 do
            local near = getCell():getGridSquare(x, y, sq:getZ())
            local list = near and near:getSpecialObjects()
            for i = 0, list and list:size() - 1 or -1 do watch(list:get(i)) end
        end
    end
end

-- CoverAny 每個 tick 看它管的門，床單沒了自己補（它的 Look.lua）
local function coverAnyHas(door)
    local M = MinidoracatCoverAny
    return M and M.look and M.doorKind and M.doorKind(door) ~= nil
end

local function reopen(door, sq)
    sq:RecalcProperties() -- 門擋不擋光線與視線
    invalidateLighting() -- 玩家站著不動時沿用的舊視線
    door:invalidateVispolyChunkLevel() -- 畫面上的視線陰影
    say("reopened", ": redrew the view through a door after its sheet was taken down, vanilla leaves it black in multiplayer. Further ones not logged this session.")
end

local function look()
    for _ = 1, math.ceil(#doors / ROUND) do
        cursor = cursor % #doors + 1
        local door = doors[cursor]
        local sq = door:getSquare()
        local loaded = sq and sq:getChunk() -- 卸載時格子先離開地塊，門可能還在格子的清單上
        if loaded and door:getObjectIndex() >= 0 then
            local has = door:HasCurtains() ~= nil
            if sheet[door] and not has and not coverAnyHas(door) then reopen(door, sq) end
            sheet[door] = has
        else
            sheet[door] = nil
            doors[cursor] = doors[#doors]
            doors[#doors] = nil
            if sq then watchAround(sq) end
        end
    end
end

local METHODS = { IsoGridSquare = { "RecalcProperties", "getChunk", "getSpecialObjects" },
    IsoDoor = { "canAddCurtain", "HasCurtains", "getObjectIndex", "getSquare", "invalidateVispolyChunkLevel" } }

-- 回字串＝缺了什麼
local function install(manager)
    if type(invalidateLighting) ~= "function" then return "invalidateLighting" end
    for class, wanted in pairs(METHODS) do
        local found = __classmetatables[_G[class].class].__index
        for _, method in ipairs(wanted) do
            if type(found[method]) ~= "function" then return class .. "." .. method end
        end
    end
    local names = {} -- 含別的 MOD 的門；同一扇門開與關的圖塊都有 doorTrans
    for name, sprite in pairs(transformIntoKahluaTable(manager:getNamedMap())) do
        if sprite:getProperties():has("doorTrans") then names[#names + 1] = name end
    end
    if #names == 0 then return "no doorTrans tiles" end
    MapObjects.OnLoadWithSprite(names, onObject, PRIORITY)
    if installed then return end
    installed = true
    Events.OnObjectAdded.Add(onObject)
    Events.OnTick.Add(function() if #doors > 0 then guarded("look", look) end end)
end

local ok, why = pcall(function()
    local isOff = getModStorage():exists(OFF_FILE)
    if isOff then return " is turned off by " .. OFF_FILE end
    if isOff ~= false then return " NOT installed: could not check for " .. OFF_FILE end -- Java 出錯時 pcall 照樣回 true、結果是 nil（MethodCaller.java:35-43）
    -- 圖塊都載入了、地圖還沒開始載入（IsoWorld.java:1985-2005、2207-2248）
    Events.OnLoadedTileDefinitions.Add(function(manager)
        if stopped or not isClient() then return end
        local fine, missing = pcall(install, manager)
        if not fine or missing then stop(" NOT installed: engine shape changed (" .. tostring(missing) .. ")") end
    end)
end)
if not ok or why then stop(ok and why or " NOT installed: " .. tostring(why)) end
