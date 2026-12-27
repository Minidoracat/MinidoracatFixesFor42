--[[
MDFX_PaintedMoveGuard — 上過漆的家具搬起來，放下還是原本的顏色（三端）

【缺陷】
搬家具時，原版只在一種情況下保得住顏色：玩家蓋的（IsoThumpable）、只佔一格、同一場次就放下。其餘都會掉
（vanilla shared/Moveables/ISMoveableSpriteProps.lua）：
一、存檔重讀：撿起時把顏色存成一個 Java 物件（:1311）。存檔只寫字串、數字、布林與表（KahluaTableImpl.canSave），
這個物件被略過；放下時沒有它就不上色（:1356-1357）。
二、牆上的層架：放下時建的是 IsoObject（:2347），沒走還原顏色的那支函式（:2397-2399 只在 IsoThumpable 那條）。
三、地圖上原本就有的家具，和放過一次的層架：是 IsoObject，撿起時不存顏色（:1404-1405 只存 IsoThumpable）。
四、佔兩格、收成一個物品的大桌：只存點到的那一格（:1291-1293），放下時只給第一格（:2037-2042），點第二格撿就塗到第一格。

【後果】
一是重開遊戲後放下掉色。二、三搬一次就整個掉色。四搬一次最多剩一格有色，還可能塗錯格；點到沒漆的那格就兩格都沒有。

【本補丁】
原函式一律原樣呼叫，只在前後記顏色、上顏色：
- 撿起：`pickUpMoveableInternal`（撿一塊）告訴 `instanceItem`（原版在裡面做出物品）這一塊是哪個家具，物品一做好就把顏色記成四個
  數字（`MDFX_paint`）。整件收成一個物品的大桌由 `pickUpMoveable` 收齊各格，記在收成的那個物品上（`MDFX_paintParts`，用格子的
  索引當 key，沒漆的不記）。
- 放下：`placeMoveableInternal`（放一塊）算出這一塊該有的顏色，`restoreComponentsAfterPlacing`（加進地圖與送給其他玩家之前，
  :2538-2543）家具還沒有顏色才上色。`placeMoveable` 只負責把大桌各格的顏色留到整張放完。
記要趕在原版把物品送給玩家之前：玩家把物品設成最愛、禁止用於配方時，遊戲會拿玩家端那份資料整個蓋掉伺服器那份
（SyncItemFieldsPacket.processModData），玩家端沒有的就跟著不見。
上色也不能等放好再補：單獨送顏色的封包原版讀寫長度不同，玩家收不到。
只讀物品最上層：一般放置會把這些數字也抄到家具上，之後重漆、再搬時它會變成裡層的舊紀錄，不能當成現在的顏色。

【取捨】
- 物品上的 `color` 不是遊戲的 `ColorInfo`（別的 MOD 自己寫的）、或家具已經有顏色，就不上色。
- 大桌記了各格顏色時，放下第一格前拿掉原版存的 `color`：那是點到那一格的，不一定是第一格的。任一格讀不到顏色就整件不記，照原版。
- 附著在牆上的圖（`_sprInstance`）不記：這時拿到的物件是那面牆，牆的顏色不是它的。
- `MDFX_step`（掛在這次搬動用的 props 上）只給正在跑的那一支原函式看：進去換成自己的，回來換回外層的，顏色用過一次就拿掉。
  別的 MOD 在半路用同一個 props 做物品、放下、轉向別的家具，拿不到這一件的顏色（搶在原版之前做同一張圖塊的物品除外，原版沒有
  這種呼叫）。原函式拋錯時不換回（不包 pcall，錯誤原樣外洩）：原版每次搬動都新建 props。
- 自己的部分各包各的 `pcall`：出錯時搬動照原版完成。
- 色值不是 0～1 的數字就不記、不上色：引擎的 setter 照收，到存檔壓成 byte 時才出錯，那時已經在 `pcall` 外面。
- 包裝目標缺一支就全部不裝；裝好之後才少一支，剩下的也只轉呼叫。只剩一半會記了卻放不回去。

【安裝機制】
sentinel 存 wrapper 自身引用：Core.ResetLua 重載時 vanilla 重建表、本檔重跑重新包裝；後載 MOD
整支替換時 OnGameBoot 復查把「他的版本」當新 original 再包一層，裡面那層只轉呼叫。比本補丁更晚的替換不在保證範圍。
單人也要，所以不走 MDFX_Guard（那支只在伺服器裝）。

【退場條件】
官方把顏色存成存得進檔的形式，而且牆上層架、地圖上的家具、大桌的每一格都存、都還原。那時放下的家具已經有
顏色，本補丁不再上色（診斷行不再出現，撿起時仍會多記數字）。遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
先移出撿起的三支，放下的三支多留一段時間：舊存檔裡還沒放下的家具只有這些數字。
]]

local active = false
local warnedPainted = false
local warned = {}

local function isPaint(t)
    if type(t) ~= "table" then return false end
    for _, key in ipairs({ "r", "g", "b", "a" }) do
        local v = t[key]
        if not (type(v) == "number" and v >= 0 and v <= 1) then return false end
    end
    return true
end

local function isWhole(props)
    return props.isMultiSprite and props.isForceSingleItem
end

-- 大桌的第幾格
local function cellOf(spriteName)
    local sprite = getSprite(spriteName)
    return sprite:getSpriteGrid():getSpriteIndex(sprite)
end

local function note(props, item, spriteName)
    local step = props.MDFX_step
    if not step then return end
    local object, whole = step.object, step.whole
    if object and step.name == spriteName then
        step.object = nil
        local parts = whole and whole.collected
        if whole then whole.collected = nil end -- 讀到一半出錯就留著 nil：整件照原版
        local c = object:getCustomColor()
        if c then
            local paint = { r = c:getR(), g = c:getG(), b = c:getB(), a = c:getA() }
            if not isPaint(paint) then return end
            item:getModData().MDFX_paint = paint
            if parts then
                parts[cellOf(spriteName)] = paint
                whole.painted = true
            end
        end
        if whole then whole.collected = parts end
    elseif step.painted and step.collected then
        item:getModData().MDFX_paintParts = step.collected
        step.collected = nil
    end
end

local function paintFor(props, item, spriteName)
    local record, placing = item:hasModData() and item:getModData() or {}, props.MDFX_step
    if record.color ~= nil and not instanceof(record.color, "ColorInfo") then return end
    if placing and placing.placing then
        local cell = cellOf(spriteName)
        if type(record.MDFX_paintParts) == "table" then -- 只有放第一格時拿到的是收成的那個物品
            placing.parts = record.MDFX_paintParts
            record.color = nil
        end
        if placing.parts then return placing.parts[cell] end
    end
    return record.MDFX_paint
end

local function putBack(props, object, paint)
    if not isPaint(paint) or object:getCustomColor() ~= nil then return end
    object:setCustomColor(paint.r, paint.g, paint.b, paint.a)
    if not warnedPainted then
        warnedPainted = true
        print("[MinidoracatFixes] MDFX_PaintedMoveGuard: put the paint back on " .. tostring(props.spriteName)
            .. ", vanilla can lose it when furniture is moved or the game is saved. Further occurrences not logged this session."
            .. " See docs/fixes.md MDFX_PaintedMoveGuard")
    end
end

local function attempt(message, step, a, b, c)
    local ok, result = pcall(step, a, b, c)
    if ok then return result end
    if not warned[message] then
        warned[message] = true
        print("[MinidoracatFixes] MDFX_PaintedMoveGuard " .. message .. "; the move itself went through as in vanilla: "
            .. tostring(result) .. ". Further failures not logged this session.")
    end
end

local NOTE, PUT = "could not note the paint colour", "could not put the paint back"

-- 三支都把原函式的回傳原樣交出去
local function done(props, outer, ...)
    props.MDFX_step = outer
    return ...
end
local function noted(props, spriteName, ...)
    local item = ...
    if item then attempt(NOTE, note, props, item, spriteName) end
    return ...
end
local function painted(props, object, ...)
    local step = props.MDFX_step
    if step and step.paint then
        attempt(PUT, putBack, props, object, step.paint)
        step.paint = nil
    end
    return ...
end

-- 原版呼叫這兩支時省略第四個參數（_forceAllow：略過能不能搬的檢查）。經過 `...` 轉手後 Kahlua 不保證補 nil，要自己補
local function filled(original, self, ...)
    local character, square, third, forceAllow = ...
    return original(self, character, square, third, forceAllow, select(5, ...))
end

local AROUND = {
    pickUpMoveable = function(original, self, ...)
        local outer = self.MDFX_step
        local _, _, createItem = ...
        self.MDFX_step = createItem and isWhole(self) and { collected = {} } or nil
        return done(self, outer, filled(original, self, ...))
    end,
    pickUpMoveableInternal = function(original, self, character, square, object, sprInstance, spriteName, ...)
        local outer = self.MDFX_step
        self.MDFX_step = { object = sprInstance == nil and object or nil, name = spriteName, whole = outer }
        return done(self, outer, original(self, character, square, object, sprInstance, spriteName, ...))
    end,
    instanceItem = function(original, self, ...)
        return noted(self, (...), original(self, ...))
    end,
    placeMoveable = function(original, self, ...)
        local outer = self.MDFX_step
        self.MDFX_step = { placing = isWhole(self) }
        return done(self, outer, filled(original, self, ...))
    end,
    placeMoveableInternal = function(original, self, character, square, item, spriteName, ...)
        local outer = self.MDFX_step
        self.MDFX_step = { paint = attempt(PUT, paintFor, self, item, spriteName) }
        return done(self, outer, original(self, character, square, item, spriteName, ...))
    end,
    restoreComponentsAfterPlacing = function(original, self, object, ...)
        return painted(self, object, original(self, object, ...))
    end,
}

local function wrap(props, name, around)
    local marker = "MDFX_paintedMove_" .. name
    if props[marker] == props[name] then return end
    local original = props[name]
    local function wrapper(self, ...)
        if not active or props[marker] ~= wrapper then return original(self, ...) end
        return around(original, self, ...)
    end
    props[name] = wrapper
    props[marker] = wrapper
end

local function install()
    local props = ISMoveableSpriteProps
    active = false
    for name in pairs(AROUND) do
        if type(props) ~= "table" or type(props[name]) ~= "function" then
            if not warned.install then
                warned.install = true
                print("[MinidoracatFixes] MDFX_PaintedMoveGuard NOT installed: vanilla ISMoveableSpriteProps shape changed (" .. name .. "); re-check docs/fixes.md")
            end
            return
        end
    end
    for name, around in pairs(AROUND) do wrap(props, name, around) end
    active = true
end

install()
if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(install)
end
