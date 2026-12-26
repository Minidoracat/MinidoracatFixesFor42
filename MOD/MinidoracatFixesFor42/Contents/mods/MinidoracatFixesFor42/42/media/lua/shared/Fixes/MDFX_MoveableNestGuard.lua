--[[
MDFX_MoveableNestGuard — 同一件家具搬很多次之後不會再不見；上過漆的家具搬起來、存檔重開後顏色還在（三端）
兩項都要在原版存完家具資料之後接著做，同一個函式只給一個包裝，所以放在同一個檔。

【缺陷】
一、搬家具時，遊戲會把舊紀錄一層層包起來（vanilla shared/Moveables/ISMoveableSpriteProps.lua:1330-1332、:1346-1355、
:2431-2440）。
二、撿起時原版把顏色存成一個 Java 物件（:1311 `_table.color = _object:getCustomColor()`）。存檔只寫字串、數字、布林與表
（KahluaTableImpl.canSave），這個物件被略過；放下時沒有它就不上色（:1356-1357）。

【後果】
一、同一件家具搬很多次之後會不見。
二、上過漆的家具撿起來帶在身上或放在箱子裡，物品經過存檔重讀之後再放下，變回原色。

【本補丁】
包裝 `saveThumpableParameters`：先原樣呼叫原函式，再做兩件事。
一、把它剛存出來的那份裡一層包一層的舊紀錄，收成只留最近一份和最早一份。世界上的家具不改。拿掉的是中間那些：原版只讀
最近那份，中間的內容早就在前幾次放下時攤回家具，或已經被新的取代。
二、把它剛存的顏色另外記成四個數字（`MDFX_paint`），原本的 `color` 不動。
包裝 `restoreThumpableParameters`：先原樣呼叫原函式；物品上已經沒有 `color`、有我們記的數字、家具也還沒有顏色，才照數字
上色。所以同一場次原版自己還原得了的、還原時物品上有別的 MOD 寫的 `color` 或家具已經有顏色的、沒上過漆的、以前就已經
掉色的，都不碰。
只讀物品最上層：一般放置會把這份數字也抄到家具上，之後重漆、再搬時它會變成裡層的舊紀錄，不能當成現在的顏色。

辨識：原版寫的紀錄一定有名稱、耐久、最大耐久（:1307-1309），而且裡面還包著另一份，才會拿掉。往裡走到第一份不是這樣的
就停，連它裡面的東西一起留著：那是家具第一次被搬之前的資料，別的 MOD 自己叫 modData 的資料也會排在這個位置。

【取捨】
- 在原函式之後處理它的輸出，不在之前改家具：撿起時才讀家具資料的其他程式看到的和原版一樣。
- 別的 MOD 也包同一個函式時，誰先誰後結果相同：中間夾著別的 MOD、`OnGameBoot` 又在外面包了新的一層時，裡面那層只轉呼叫，
  自己的步驟只在最外層做一次。
- 自己的三段各包各的 `pcall`：出錯時搬動照原版完成，也不影響另外兩段。原函式不包，它的錯誤原樣外洩。
- 還原在原版把家具送給其他玩家（:2541-2543）之前，不必另外同步。
- 色值不是 0～1 的數字就不記、不還原：引擎的 setter 照收，到存檔壓成 byte 時才出錯，那時已經在 `pcall` 外面。
- 牆上的層架（放下時沒走還原顏色的那支函式）與兩格的大桌（只存點到的那一格、只給一格）同一場次就可能掉色，是另外兩個缺陷，
  不在這裡。

【安裝機制】
sentinel 存 wrapper 自身引用：Core.ResetLua 重載時 vanilla 重建表、本檔重跑重新包裝；後載 MOD
整支替換時 OnGameBoot 復查把「他的版本」當新 original 再包一層。比本補丁更晚的替換不在保證範圍。
單人也要，所以不走 MDFX_Guard（那支只在伺服器裝）。

【退場條件】
一、官方不再把舊紀錄一起存進去。那時中間沒有舊紀錄可拿，本補丁自動不介入（診斷行不再出現）。
二、官方把顏色存成存得進檔的形式。那時放下前 `color` 還在、或家具已經有顏色，本補丁自動不介入（診斷行不再出現）。
兩項各自退場；另一項還要用時，只拿掉退場那一項的函式。遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

local warnedTrimmed = false
local warnedPainted = false
local warned = {}

-- 原版存的紀錄（:1307-1309）
local function isRecord(t)
    return type(t) == "table" and type(t.name) == "string" and type(t.health) == "number" and type(t.maxHealth) == "number"
end

local function trim(props, record)
    local saved = record.modData
    if not isRecord(saved) then return end
    local oldest = saved.modData
    while isRecord(oldest) and type(oldest.modData) == "table" do oldest = oldest.modData end
    if oldest == saved.modData then return end
    saved.modData = oldest
    if not warnedTrimmed then
        warnedTrimmed = true
        print("[MinidoracatFixes] MDFX_MoveableNestGuard: dropped the leftover records of earlier moves from "
            .. tostring(props.spriteName) .. ". Further occurrences not logged this session. See docs/fixes.md MDFX_MoveableNestGuard")
    end
end

local function isPaint(t)
    if type(t) ~= "table" then return false end
    for _, key in ipairs({ "r", "g", "b", "a" }) do
        local v = t[key]
        if not (type(v) == "number" and v >= 0 and v <= 1) then return false end
    end
    return true
end

-- 讀原版剛存的，不重問家具：別的 MOD 在這之前換掉或拿掉 color 時，記的是它留下的結果
local function savePaint(_, record)
    record.MDFX_paint = nil
    local c = record.color
    if not instanceof(c, "ColorInfo") then return end
    local paint = { r = c:getR(), g = c:getG(), b = c:getB(), a = c:getA() }
    if isPaint(paint) then record.MDFX_paint = paint end
end

local function restorePaint(props, record, object)
    local paint = record.MDFX_paint
    if not isPaint(paint) or record.color ~= nil or object:getCustomColor() ~= nil then return end
    object:setCustomColor(paint.r, paint.g, paint.b, paint.a)
    if not warnedPainted then
        warnedPainted = true
        print("[MinidoracatFixes] MDFX_MoveableNestGuard: put the paint back on " .. tostring(props.spriteName)
            .. ", vanilla lost it when the game was saved. Further occurrences not logged this session. See docs/fixes.md MDFX_MoveableNestGuard")
    end
end

local function attempt(step, message, props, record, object)
    local ok, err = pcall(step, props, record, object)
    if not ok and not warned[message] then
        warned[message] = true
        print("[MinidoracatFixes] MDFX_MoveableNestGuard " .. message .. "; the move itself went through as in vanilla: "
            .. tostring(err) .. ". Further failures not logged this session.")
    end
end

local function afterSave(props, record, object)
    attempt(trim, "could not check the saved furniture data", props, record, object)
    attempt(savePaint, "could not note the paint colour", props, record, object)
end

local function afterRestore(props, record, object)
    attempt(restorePaint, "could not put the paint back", props, record, object)
end

local function wrap(name, marker, after)
    local props = ISMoveableSpriteProps
    if type(props) ~= "table" or type(props[name]) ~= "function" then
        if not warned[name] then
            warned[name] = true
            print("[MinidoracatFixes] MDFX_MoveableNestGuard NOT installed: vanilla ISMoveableSpriteProps shape changed (" .. name .. "); re-check docs/fixes.md")
        end
        return
    end
    if props[marker] == props[name] then
        return
    end

    local original = props[name]

    local function wrapper(self, record, object)
        if props[marker] ~= wrapper then
            return original(self, record, object)
        end
        local result = original(self, record, object)
        after(self, record, object)
        return result
    end

    props[name] = wrapper
    props[marker] = wrapper
end

local function install()
    wrap("saveThumpableParameters", "MDFX_moveableNestGuard", afterSave)
    wrap("restoreThumpableParameters", "MDFX_paintedMoveGuard", afterRestore)
end

install()
if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(install)
end
