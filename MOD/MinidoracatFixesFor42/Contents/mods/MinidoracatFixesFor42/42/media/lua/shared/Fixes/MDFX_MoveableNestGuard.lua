--[[
MDFX_MoveableNestGuard — 同一件家具搬很多次之後不會再不見（三端）

【缺陷】
搬家具時，遊戲會把舊紀錄一層層包起來（vanilla shared/Moveables/ISMoveableSpriteProps.lua:1330-1332、:1346-1355、
:2431-2440）。

【後果】
同一件家具搬很多次之後會不見。

【本補丁】
包裝 `saveThumpableParameters`：先原樣呼叫原函式，再從它剛存出來的那份拿掉上一次搬動留下的舊紀錄。
世界上的家具不改。拿掉的那份在上一次放下時已經攤回家具本身，所以這一次存出來的最上層就有同樣的資料；
原版也只讀第一層。

辨識：原版寫的紀錄一定有名稱、耐久、最大耐久（:1307-1309）。這一份和它裡面的那一份都有這三個，才是搬過的家具
帶著的舊紀錄；別的 MOD 剛好把自己的資料存在叫 modData 的鍵時不動。

【取捨】
- 在原函式之後處理它的輸出，不在之前改家具：撿起時才讀家具資料的其他程式看到的和原版一樣。
- 別的 MOD 也包同一個函式時，誰先誰後結果相同：第二次處理時已經沒有舊紀錄可拿。
- 牆類家具（圖塊有 WallN／WallW）放下時原版不攤回（:2343-2344），舊值只留在舊紀錄裡；原版不讀它們，會跟著拿掉。

【安裝機制】
sentinel 存 wrapper 自身引用：Core.ResetLua 重載時 vanilla 重建表、本檔重跑重新包裝；後載 MOD
整支替換時 OnGameBoot 復查把「他的版本」當新 original 再包一層。比本補丁更晚的替換不在保證範圍。
單人也要，所以不走 MDFX_Guard（那支只在伺服器裝）。

【退場條件】
官方不再把舊紀錄一起存進去。那時存出來的那份裡沒有舊紀錄，本補丁自動不介入（診斷行不再出現）。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

local warnedTrimmed = false
local warnedNotInstalled = false

-- 原版存的紀錄（:1307-1309）
local function isRecord(t)
    return type(t) == "table" and type(t.name) == "string" and type(t.health) == "number" and type(t.maxHealth) == "number"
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
        local saved = record.modData
        if isRecord(saved) and isRecord(saved.modData) then
            saved.modData = nil
            if not warnedTrimmed then
                warnedTrimmed = true
                print("[MinidoracatFixes] MDFX_MoveableNestGuard: dropped the leftover record of an earlier move from "
                    .. tostring(self.spriteName) .. ". Further occurrences not logged this session. See docs/fixes.md MDFX_MoveableNestGuard")
            end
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
