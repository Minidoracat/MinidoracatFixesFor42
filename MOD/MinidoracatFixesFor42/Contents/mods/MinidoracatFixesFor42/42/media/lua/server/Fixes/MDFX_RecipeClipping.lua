--[[
MDFX_RecipeClipping — 多人遊戲裡，語言和伺服器不同的玩家讀了食譜剪報，學不會上面的配方

【缺陷】（行號為 42.23.0 反編譯快照）
剪報（Base.RecipeClipping）生成時，存進去的是「伺服器語言的配方名稱」，不是配方代號
（ItemCodeOnCreate.java:352-358）。玩家讀完，這個名稱原樣進已知配方；判斷會不會做時，拿代號或「自己語言的名稱」去比
（IsoGameCharacter.java:11734-11742），語言不同就對不上。其他書刊、雜誌與圖紙存的是代號，沒有這個問題。

【後果】
例：英文伺服器上的法文玩家讀了剪報，剪報用掉心力讀完，配方還是不會做。語言相同的玩家正常。

【本補丁】只在伺服器（isServer()）
- 讀完時（`learn`，由 MDFX_LiteratureCooldown 包住的 ISReadABook.complete 成功後呼叫，不另包一層）：從剪報上的名稱找出配方代號，
  讓角色也學會代號，有新學到的就把已知配方送給本人（原版結尾那次在這之前就送了，ISReadABook.lua:373）。
- 玩家上線後補一次：讀過剪報的角色，已知配方裡有剪報留下的名稱就補上代號，再送給本人。以前白讀的不用重讀；已經有代號就不動，
  再登入不會重複加。沒讀過剪報的角色（原版 complete 會記在 getAlreadyReadBook，ISReadABook.lua:331）不看。
- 名稱對照＝伺服器目前語言的名稱（含翻譯 MOD）＋原版各語言的名稱（MDFX_RecipeClippingNames.lua，腳本產生）。
  同一個名稱對到兩個以上的配方就不補，免得教錯。
玩家端不用改，沒裝本 MOD 的玩家一樣受惠。

【和原版的差異】
伺服器不知道玩家用什麼語言，所以語言相同的玩家也會多記代號。能做的東西一樣；只有「教同樣配方的雜誌」在物品欄、提示與書刊圖鑑會
顯示為已讀（ISInventoryPane.lua:2618、Literature.java:160、ISLiteratureUI.lua:101 看的是代號），那本雜誌教的他確實都會了。

【時機】
專用伺服器沒有玩家登入的 Lua 事件，所以每 CHECK_MS 看一次線上名單，每個角色物件補一次（重生是新的物件，會再看一次）。
要等玩家端進到世界才送：玩家端收到自己的連線封包後才認得這個角色，太早送的配方同步會整包丟掉、不重送（SyncPlayerFieldsPacket.java:165-182）。
進世界的證據是伺服器收過他的位置（PlayerPacket.java:197）。坐在車上不送位置，所以第 LAST_CHECK 次還沒收到就直接補。
不看 getVehicle()：分割畫面的第二位可能在收到連線封包之前就坐上車。

【不遮蔽不認識的錯誤】
只有自己的部分包 pcall，出錯印一次、照原版。

【退場條件】
官方讓剪報存配方代號（onCreateRecipeClipping 不再經 Translator），或判斷會不會做時不看語言。
退場後仍要考慮舊剪報與舊角色身上留著的名稱。
]]

-- 管理員 reloadlua 這個檔時不能再掛一次 OnTick；裝好才有值
if MDFX_RecipeClipping then return end

local CLIPPING = "Base.RecipeClipping"
local CHECK_MS = 5000
local LAST_CHECK = 12
local DOC = " See docs/fixes.md MDFX_RecipeClipping"

local index -- 名稱 → 代號；false＝兩個以上的配方同名

local function codeFor(name)
    if not index then
        local map = {}
        local function add(text, code)
            if map[text] == nil then
                map[text] = code
            elseif map[text] ~= code then
                map[text] = false
            end
        end
        for code, names in pairs(MDFX_RecipeClippingNames) do
            add(code, code)
            add(Translator.getRecipeName(code), code)
            for i = 1, #names do add(names[i], code) end
        end
        index = map
    end
    return index[name]
end

local function guarded(what, fn, arg)
    local ok, err = pcall(fn, arg)
    if not ok then
        MDFX_Guard.warnOnce("recipeClipping:" .. what, "MDFX_RecipeClipping could not " .. what .. "; vanilla behavior kept: " .. tostring(err) .. "." .. DOC)
    end
end

local function learnFromClipping(action)
    -- 原版這兩種情況不教配方（ISReadABook.lua:326、342）
    if action.forceStopped or action.isLiteratureRead or action.item:getFullType() ~= CLIPPING then return end
    local names, added = action.item:getLearnedRecipes(), false
    if not names then return end
    for i = 0, names:size() - 1 do
        local code = codeFor(names:get(i))
        if not code then
            MDFX_Guard.warnOnce("recipeClipping:unknown", "MDFX_RecipeClipping: " .. (code == false and "two or more recipes share the name on a clipping"
                or "a clipping names a recipe that is not in the vanilla name list") .. "; left as is. Further cases not logged this session." .. DOC)
        elseif action.character:learnRecipe(code) then
            added = true
            MDFX_Guard.warnOnce("recipeClipping:learned", "MDFX_RecipeClipping: taught " .. code
                .. " by its recipe id because the clipping only stores the server-language name. Further cases not logged this session." .. DOC)
        end
    end
    if added then sendSyncPlayerFields(action.character, 1) end -- PF_Recipes
end

local function backfill(player)
    if not player:getAlreadyReadBook():contains(CLIPPING) then return end
    local known, codes, added = player:getKnownRecipes(), {}, 0
    for i = 0, known:size() - 1 do
        local code = codeFor(known:get(i))
        if code then codes[#codes + 1] = code end
    end
    for i = 1, #codes do
        if player:learnRecipe(codes[i]) then added = added + 1 end
    end
    if added == 0 then return end
    sendSyncPlayerFields(player, 1) -- PF_Recipes
    MDFX_Guard.warnOnce("recipeClipping:backfill", "MDFX_RecipeClipping: added " .. added
        .. " recipe(s) a returning character had read from clippings but could not use. Further characters not logged this session." .. DOC)
end

local seen, lastAt = {}, nil -- seen：onlineID → { player, 看到幾次, 補過沒 }

local function poll()
    local now = GameTime.getServerTimeMills() -- System.nanoTime：起點不定、可能是負的，只能拿來相減
    if lastAt and now - lastAt < CHECK_MS then return end
    lastAt = now
    local players, current = getOnlinePlayers(), {}
    for i = 0, players:size() - 1 do
        local player = players:get(i)
        local id = player:getOnlineID()
        local st = seen[id]
        if not st or st.player ~= player then st = { player = player, times = 0 } end
        current[id] = st
        st.times = st.times + 1
        if not st.done and (player:getLastRemoteUpdate() > 0 or st.times >= LAST_CHECK) then
            st.done = true
            guarded("check a character's known recipes", backfill, player)
        end
    end
    seen = current
end

MDFX_Guard.onServer(function()
    if MDFX_RecipeClipping then return end
    if not (GameTime and GameTime.getServerTimeMills and Translator and Translator.getRecipeName and getOnlinePlayers and sendSyncPlayerFields) then
        MDFX_Guard.warnOnce("recipeClipping:shape", "MDFX_RecipeClipping NOT installed: engine API shape changed; re-check docs/fixes.md." .. DOC)
        return
    end
    MDFX_RecipeClipping = {
        learn = function(action) guarded("read a clipping", learnFromClipping, action) end,
    }
    Events.OnTick.Add(function() guarded("look at who is online", poll, nil) end)
end)
