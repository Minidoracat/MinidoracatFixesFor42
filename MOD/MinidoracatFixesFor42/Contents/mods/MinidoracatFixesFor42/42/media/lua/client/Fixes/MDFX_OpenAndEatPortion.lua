--[[
MDFX_OpenAndEatPortion — 單人「打開並食用」選一半或四分之一，罐頭開了卻一口都沒吃到（只有單人）

【缺陷】（行號為 42.23.0 反編譯快照與原版 Lua）
開罐配方做完後，引擎的 RecipeCodeOnCreate.openAndEat 依選的份量排一次吃東西。多人那支用 100.0 去除（:1362）；
單人那支是整數除整數（:1373），50 和 25 除以 100 都變成 0，只有 100 是對的。

【後果】
角色照樣做一次吃的動作，吃的份量是 0：飢餓、熱量都不變，開好的罐頭原封不動。

【本補丁】
單人包 ISHandcraftAction:performRecipe（shared/Entity/TimedActions/ISHandcraftAction.lua:225-254）。原函式照跑，
做完後在動作佇列裡找「吃剛做好的那一份、份量是 0」的動作，用選的份量重新建一個放回同一格。它還沒開始，
所以動作時間、音效都跟一般食物吃一半、四分之一時一樣，也不會吃兩次。

【零行為差異】
- 多人不安裝。全部（100）、直接打開（0）、一般食物、已經很飽（引擎不排吃的動作）：什麼都不做。
- 不換原版的任何表或函式給別人看到，ISEatFoodAction.new 沒有動過。
- 原函式的錯誤原樣外洩；自己這段出錯就照原版（罐頭開了沒吃到），印一行。

【退場條件】
docs/fixes.md MDFX_OpenAndEatPortion：官方讓單人那支也用小數去除。那時份量不是 0，找不到東西可換，等於沒作用。
]]

local NAME = "MDFX_OpenAndEatPortion"

local function resize(action, portion)
    local queue = ISTimedActionQueue.queues[action.character]
    local data = queue and action.logic and action.logic:getRecipeData()
    local item = data and data:getFirstCreatedItem() -- openAndEat 吃的就是這一份
    if not item then return end
    local list, eat, at = queue.queue, nil, nil
    for i = 1, #list do
        if list[i].Type == "ISEatFoodAction" and list[i].item == item then
            if eat then return end -- 別的 MOD 也替這一份排了一次：再換會吃兩次
            eat, at = list[i], i
        end
    end
    -- 有 action＝已經開始，換掉會跟引擎正在跑的對不上
    if not eat or eat.percentage ~= 0 or eat.action then return end
    local new = ISEatFoodAction:new(eat.character, item, portion / 100)
    if not new or new.ignoreAction then return end -- 別的 MOD 不讓吃：原版排動作時也不收（ISTimedActionQueue.lua:158-160）
    list[at] = new
    MDFX_Guard.warnOnce(NAME, NAME .. ": vanilla queued eating 0% of a just opened item in single player; eating the chosen "
        .. portion .. "% instead. Further ones not logged this session. See docs/fixes.md " .. NAME)
end

local function shapeOk()
    return type(ISHandcraftAction) == "table" and type(ISHandcraftAction.performRecipe) == "function"
        and type(ISEatFoodAction) == "table" and type(ISEatFoodAction.new) == "function"
        and type(ISTimedActionQueue) == "table" and type(ISTimedActionQueue.queues) == "table"
end

Events.OnGameStart.Add(function()
    -- 連上伺服器時 Lua 會整個重載（ConnectToServerState.java:126），所以裝的時候判一次就夠
    if isClient() or isServer() then return end
    if not shapeOk() then
        MDFX_Guard.warnOnce(NAME .. ".shape", NAME .. " NOT installed: vanilla ISHandcraftAction, ISEatFoodAction or ISTimedActionQueue shape changed; re-check docs/fixes.md " .. NAME)
        return
    end
    if ISHandcraftAction[NAME] then return end
    ISHandcraftAction[NAME] = true
    local function after(action, ...)
        local portion = action.eatPercentage or 0 -- 別的 MOD 自己建的製作動作可能沒有這一欄
        if portion > 0 and portion < 100 then
            local ok, err = pcall(resize, action, portion)
            if not ok then
                MDFX_Guard.warnOnce(NAME .. ".error", NAME .. ": could not set the chosen portion; vanilla behavior kept: " .. tostring(err)
                    .. ". Further errors not logged this session. See docs/fixes.md " .. NAME)
            end
        end
        return ...
    end
    local performRecipe = ISHandcraftAction.performRecipe
    ISHandcraftAction.performRecipe = function(self, ...)
        return after(self, performRecipe(self, ...))
    end
end)
