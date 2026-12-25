--[[
MDFX_HutchFullGuard — 雞舍沒有空位時，手上的雞留在手上（多人伺服器＋單人）

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
`ISPutAnimalInHutch:complete`（shared/TimedActions/Animals/ISPutAnimalInHutch.lua:32-41）呼叫
`self.hutch:addAnimalInside(animal:getAnimal())`（:35）後不看回傳值，接著就把手上的動物物品移除、清空兩手（:36-39）。
`IsoHutch.addAnimalInside`（IsoHutch.java:775-805）找不到空位時什麼都不放、回 false。

【後果】
那隻動物不在雞舍、不在地上、也不在玩家身上，直接不見。兩種情況會碰到：
- 按下「放進雞舍」之後、放好之前，最後一格被別隻佔走（自己走進去的、別的玩家放的）。
- 右鍵選單只比雞舍裡的隻數（client/ISUI/Hutch/ISHutchMenu.lua:57），引擎還會保留巢箱裡母雞的位置
  （`isHutchPositionOccupied`，IsoHutch.java:807-809）：隻數加上巢箱裡的母雞剛好占滿時，選單照樣能按。

【本補丁】
包裝 `ISPutAnimalInHutch.complete`（多人遊戲由伺服器執行，單人由遊戲自己執行）。動作完成那一刻先照引擎的規則看有沒有空位：
沒有就回 false、不呼叫原函式，動物物品、雞舍與動物自己的資料都不動；多人遊戲走原版的 Reject，玩家端取消這個動作和後面排著的動作
（`LuaTimedActionNew.stop` → `ISBaseTimedAction:stop`，和原版被伺服器拒絕的動作一樣）。單人不看回傳值，後面排著的動作照做。
有空位、手上不是動物、不是雞舍，或同一隻已經在這座雞舍裡時，一律原樣呼叫原函式。

擋下時在那位玩家頭上顯示原版選單用的那句「雞舍滿了」（`IGUI_PutAnimalInHutch_HutchFull`，作者 2026-12-25 選的）。
多人遊戲由伺服器送指令、只給那位玩家，字由他自己的遊戲查，才會是他的語言（伺服器直接叫 `HaloTextHelper` 會是伺服器的語言）；
同一句還在頭上時，引擎不會再疊一次（HaloTextHelper.java:151-179）。

【零行為差異】
放得進去時完全照原版（包含一小時內不會自己走出來的設定）。改道的那一次，原版只會讓動物消失。

【不遮蔽不認識的錯誤】
「看有沒有空位」、讀座標寫診斷和送出提示包 `pcall`；第一項出錯時印一次、照原版做，後兩項出錯照樣擋下；原函式不包，它的錯與回傳值原樣外洩。
玩家端收到指令的那段不包：引擎逐個保護事件回呼（Event.java:53-65），出錯不影響別人，也和放雞無關。

【安裝機制】
不走 `MDFX_Guard.wrap`：那支只在專用伺服器安裝，單人也要修。marker 是 wrapper 本身，重複載入不再包；
`OnInitGlobalModData` 復查一次，後載 MOD 整支換掉 `complete` 時把他的版本當原函式再包一層。
單人進場時才載入 server/，`OnGameBoot` 已經過了，所以不掛那個事件。多人客戶端也會載入 server/，但不執行 `complete`，只接上面那個指令就結束。

【退場條件】
官方讓 `complete` 在放不進去時不移除手上的動物（看 `addAnimalInside` 的回傳值，或自己先查有沒有空位）。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

if type(isClient) ~= "function" then return end

local NAME = "MDFX_HutchFullGuard"

local function show(player)
    HaloTextHelper.addBadText(player, getText("IGUI_PutAnimalInHutch_HutchFull"))
end

if isClient() then
    Events.OnServerCommand.Add(function(module, command, args)
        local player = module == NAME and command == "full" and getSpecificPlayer(args.player)
        if player then show(player) end -- 角色剛死、還沒重生時那個座位是空的
    end)
    return
end

local function tell(player)
    if isServer() then
        sendServerCommand(player, NAME, "full", { player = player:getPlayerNum() })
    else
        show(player)
    end
end

local function warnOnce(key, message)
    MDFX_Guard.warnOnce(NAME .. ":" .. key, NAME .. message .. " See docs/fixes.md " .. NAME)
end

-- 和引擎的 addAnimalInside 同一套（IsoHutch.java:776-791、807-822）：先看牠偏好的那一格，再看其餘每一格；
-- 有動物、有屍體，或巢箱裡的母雞留著的格子都不算空
local function hasRoom(hutch, animal)
    -- 已經在裡面時引擎也回 false，但動物沒有不見：原版移除手上多出來的那份才對，留著反而變兩份
    if hutch:getAnimalInside():containsValue(animal) then return true end
    local reserved = {}
    for i = 0, hutch:getMaxNestBox() do
        local hen = hutch:getAnimalInNestBox(i)
        if hen then reserved[hen:getData():getPreferredHutchPosition()] = true end
    end
    local function isFree(pos)
        return not reserved[pos] and not hutch:getAnimal(pos) and not hutch:getDeadBody(pos)
    end
    local preferred = animal:getData():getPreferredHutchPosition()
    -- 沒有偏好格時引擎抽 Rand.Next(0, 上限)；上限是 0（MOD 的雞舍）也會抽到第 0 格
    if preferred == -1 then preferred = 0 end
    if isFree(preferred) then return true end
    for pos = 0, hutch:getMaxAnimals() - 1 do
        if isFree(pos) then return true end
    end
    return false
end

local function where(hutch)
    return hutch:getX() .. "," .. hutch:getY() .. "," .. hutch:getZ()
end

local function wrap(original)
    return function(self)
        local item, hutch = self.character:getPrimaryHandItem(), self.hutch
        if instanceof(hutch, "IsoHutch") and instanceof(item, "AnimalInventoryItem") then
            local ok, room = pcall(hasRoom, hutch, item:getAnimal())
            if not ok then
                warnOnce("check", " could not check the hen house for a free place; vanilla behavior kept: " .. tostring(room) .. ".")
            elseif not room then
                local _, at = pcall(where, hutch)
                warnOnce("full", ": the hen house at " .. tostring(at)
                    .. " had no free place left, so the animal stays in the player's hands. Further occurrences not logged this session.")
                local told, why = pcall(tell, self.character)
                if not told then warnOnce("tell", " could not show that the hen house is full: " .. tostring(why) .. ".") end
                return false
            end
        end
        return original(self)
    end
end

local function install()
    local cls = ISPutAnimalInHutch
    if type(cls) ~= "table" or type(cls.complete) ~= "function" then
        warnOnce("shape", " NOT installed: vanilla ISPutAnimalInHutch shape changed.")
        return
    end
    if cls[NAME] == cls.complete then return end
    cls.complete = wrap(cls.complete)
    cls[NAME] = cls.complete
end

install()
if Events and Events.OnInitGlobalModData then
    Events.OnInitGlobalModData.Add(install)
end
