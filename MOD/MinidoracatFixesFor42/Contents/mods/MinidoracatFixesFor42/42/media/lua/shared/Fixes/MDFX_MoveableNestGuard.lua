--[[
MDFX_MoveableNestGuard — 同一件家具搬很多次之後不會再不見（三端）

【缺陷】
搬家具時，遊戲會把舊紀錄一層層包起來（vanilla shared/Moveables/ISMoveableSpriteProps.lua:1330-1332、:1346-1355、
:2431-2440）。

【後果】
同一件家具搬很多次之後會不見。

【本補丁】
包裝 `saveThumpableParameters`：先原樣呼叫原函式，再把它剛存出來的那份裡一層包一層的舊紀錄，收成只留最近一份和
最早一份。世界上的家具不改。拿掉的是中間那些：原版只讀最近那份，中間的內容早就在前幾次放下時攤回家具，或已經被
新的取代。

辨識：原版寫的紀錄一定有名稱、耐久、最大耐久（:1307-1309），而且裡面還包著另一份，才會拿掉。往裡走到第一份不是這樣的
就停，連它裡面的東西一起留著：那是家具第一次被搬之前的資料，別的 MOD 自己叫 modData 的資料也會排在這個位置。

【取捨】
- 在原函式之後處理它的輸出，不在之前改家具：撿起時才讀家具資料的其他程式看到的和原版一樣。
- 別的 MOD 也包同一個函式時，誰先誰後結果相同：第二次處理時中間已經沒有東西可拿。
- 收拾的那段包 `pcall`：它出錯時搬動照原版完成。原函式不包，它的錯誤原樣外洩。

【安裝機制】
sentinel 存 wrapper 自身引用：Core.ResetLua 重載時 vanilla 重建表、本檔重跑重新包裝；後載 MOD
整支替換時 OnGameBoot 復查把「他的版本」當新 original 再包一層。比本補丁更晚的替換不在保證範圍。
單人也要，所以不走 MDFX_Guard（那支只在伺服器裝）。

【退場條件】
官方不再把舊紀錄一起存進去。那時中間沒有舊紀錄可拿，本補丁自動不介入（診斷行不再出現）。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

local warnedTrimmed = false
local warnedFailed = false
local warnedNotInstalled = false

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

local function install()
    local props = ISMoveableSpriteProps
    if type(props) ~= "table" or type(props.saveThumpableParameters) ~= "function" then
        if not warnedNotInstalled then
            warnedNotInstalled = true
            print("[MinidoracatFixes] MDFX_MoveableNestGuard NOT installed: vanilla ISMoveableSpriteProps shape changed; re-check docs/fixes.md")
        end
        return
    end
    if props.MDFX_moveableNestGuard == props.saveThumpableParameters then
        return
    end

    local original = props.saveThumpableParameters

    local function wrapper(self, record, object)
        local result = original(self, record, object)
        local ok, err = pcall(trim, self, record)
        if not ok and not warnedFailed then
            warnedFailed = true
            print("[MinidoracatFixes] MDFX_MoveableNestGuard could not check the saved furniture data; the move itself went through as in vanilla: "
                .. tostring(err) .. ". Further failures not logged this session.")
        end
        return result
    end

    props.saveThumpableParameters = wrapper
    props.MDFX_moveableNestGuard = wrapper
end

install()
if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(install)
end
