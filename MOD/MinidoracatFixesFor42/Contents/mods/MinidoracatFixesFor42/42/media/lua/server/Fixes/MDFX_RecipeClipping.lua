--[[
MDFX_RecipeClipping — 多人遊戲裡，語言和伺服器不同的玩家讀了食譜剪報，學不會上面的配方

【缺陷】（行號為 42.23.0 反編譯快照）
剪報（Base.RecipeClipping）生成時，存進去的是「伺服器語言的配方名稱」，不是配方代號
（ItemCodeOnCreate.java:352-358）。玩家讀完，這個名稱原樣進已知配方；判斷會不會做時，拿代號或「自己語言的名稱」去比
（IsoGameCharacter.java:11734-11742），語言不同就對不上。其他書刊、雜誌與圖紙存的是代號，沒有這個問題。

【後果】
例：英文伺服器上的法文玩家讀了剪報，剪報用掉心力讀完，配方還是不會做。語言相同的玩家正常。

【本補丁】只在伺服器（isServer()）
- 讀完時（`learn`，由 MDFX_LiteratureCooldown 包住的 ISReadABook.complete 呼叫，不另包一層）：從剪報上的名稱找出配方代號，
  先讓角色學會代號，再照原版跑完。原版結尾本來就會把已知配方送給玩家（ISReadABook.lua:373），不用自己送。
- 玩家上線後補一次：已知配方裡有剪報留下的名稱就補上代號，再送給本人。以前白讀的不用重讀；已經有代號就不動，再登入不會重複加。
- 名稱對照＝伺服器目前語言的名稱（含翻譯 MOD）＋原版各語言的名稱（MDFX_RecipeClippingNames.lua，腳本產生）。
  同一個名稱對到兩個以上的配方就不補，免得教錯。
玩家端不用改，沒裝本 MOD 的玩家一樣受惠。

【時機】
專用伺服器沒有玩家登入的 Lua 事件，所以每 CHECK_MS 看一次線上名單，新的角色物件第二次看到才補：
玩家端要先收到自己的連線封包才認得這個角色，那個封包和配方同步之間不保證先後
（ConnectedPacket.java reliability 3、SyncPlayerFieldsPacket.java reliability 2）。重生是新的角色物件，會再看一次。

【不遮蔽不認識的錯誤】
只有自己的部分包 pcall，出錯印一次、照原版。

【退場條件】
官方讓剪報存配方代號（onCreateRecipeClipping 不再經 Translator），或判斷會不會做時不看語言。
退場後仍要考慮舊剪報與舊角色身上留著的名稱。
]]

local CLIPPING = "Base.RecipeClipping"
local CHECK_MS = 5000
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
    local names = action.item:getLearnedRecipes()
    if not names then return end
    for i = 0, names:size() - 1 do
        local code = codeFor(names:get(i))
        if not code then
            MDFX_Guard.warnOnce("recipeClipping:unknown", "MDFX_RecipeClipping: " .. (code == false and "two or more recipes share the name on a clipping"
                or "a clipping names a recipe that is not in the vanilla name list") .. "; left as is. Further cases not logged this session." .. DOC)
        elseif action.character:learnRecipe(code) then
            MDFX_Guard.warnOnce("recipeClipping:learned", "MDFX_RecipeClipping: taught " .. code
                .. " by its recipe id because the clipping only stores the server-language name. Further cases not logged this session." .. DOC)
        end
    end
end

local function backfill(player)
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

MDFX_RecipeClipping = {
    learn = function(action) guarded("read a clipping", learnFromClipping, action) end,
}

local seen, nextAt, installed = {}, 0, false -- seen：onlineID → { player, 看到幾次 }

local function tick()
    local now = GameTime.getServerTimeMills()
    if now < nextAt then return end
    nextAt = now + CHECK_MS
    local players, current = getOnlinePlayers(), {}
    for i = 0, players:size() - 1 do
        local player = players:get(i)
        local id = player:getOnlineID()
        local st = seen[id]
        if not st or st.player ~= player then st = { player = player, times = 0 } end
        current[id] = st
        st.times = st.times + 1
        if st.times == 2 then guarded("check a character's known recipes", backfill, player) end
    end
    seen = current
end

MDFX_Guard.onServer(function()
    if installed then return end
    installed = true
    Events.OnTick.Add(tick)
end)
