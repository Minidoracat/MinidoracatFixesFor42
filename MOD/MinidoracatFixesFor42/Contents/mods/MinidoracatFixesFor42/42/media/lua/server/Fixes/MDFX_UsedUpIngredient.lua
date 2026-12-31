--[[
MDFX_UsedUpIngredient — 食材用完後會從物品欄消失（多人伺服器＋單人）

【缺陷】（行號為 42.23.0 原版 Lua）
把食材加進料理，用完的那一份本來該消失。原版有些食材用完後還留在物品欄，重量變成負的。
加料的完成端是 `ISAddItemInRecipe:complete`（shared/TimedActions/ISAddItemInRecipe.lua:66-89），多人遊戲由伺服器執行、單人由遊戲自己執行。

【後果】
物品欄裡多一份已經用完、沒有營養的食材，重量是負的。

【本補丁】
包裝 `complete`：原函式做完後，剛加進去的那一份如果已經用完、卻還在容器裡，就移除它；多人遊戲用原版移除物品的同一個封包通知玩家。
空罐這類「用完換成的東西」原版在加料時已經給過，這裡只移除、不再給。

【零行為差異】
只看這次加料用的那一份，下面這些都不碰：
- 還有剩的；原版自己已經移除的。
- 物品設定成用完也留著的；本來就不用飢餓值計量的。
- 加料沒有成功的（原函式沒有回 true）。
更新前就留在身上的不會自己消失，拿去加一次料才會移除。

【不遮蔽不認識的錯誤】
原函式的錯原樣外洩；自己那段出錯只印一行，加料照原版完成。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`（`solo`：伺服器與單人）。別的 MOD 先移除時，物品已經沒有容器，這裡不會再做一次。

【退場條件】
官方讓用完的食材一律消失。那時沒有東西可收，自動不介入（診斷行不再出現）。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

local NAME = "MDFX_UsedUpIngredient"

local function say(key, message)
    MDFX_Guard.warnOnce(NAME .. ":" .. key, NAME .. ": " .. message .. " Further ones not logged this session. See docs/fixes.md " .. NAME)
end

-- 還有剩的食物飢餓值是負的，原始飢餓值也是負的
local function takeAway(item)
    local container = instanceof(item, "Food") and item:getContainer()
    if not container or item:isKeepOnDeplete() then return end
    if item:getBaseHunger() < 0 and item:getHungChange() >= 0 then
        container:Remove(item)
        sendRemoveItemFromContainer(container, item) -- 單人是空操作（LuaManager.java:12312-12316）
        say("took", "removed a used-up ingredient that vanilla left in the inventory after cooking.")
    end
end

MDFX_Guard.wrap({
    name = "usedUpIngredient",
    class = "ISAddItemInRecipe",
    methods = { "complete" },
    solo = true,
    build = function(originals)
        return {
            complete = function(self)
                local used = self.usedItem -- 別的 MOD 可能在完成時換掉這個欄位
                local done = originals.complete(self)
                if done == true then
                    local ok, err = pcall(takeAway, used)
                    if not ok then say("error", "could not check the used ingredient; vanilla behavior kept: " .. tostring(err) .. ".") end
                end
                return done
            end,
        }
    end,
})
