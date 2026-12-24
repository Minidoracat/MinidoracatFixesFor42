--[[
MDFX_LiteratureCooldown — 多人伺服器重讀剛讀過的書刊，照樣降低無聊、不快樂與壓力

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
沙盒 `LiteratureCooldown`（重讀書刊多久才又有效果）靠動作表上的 `self.isLiteratureRead` 擋：
`ISReadABook:perform`（shared/TimedActions/ISReadABook.lua:203-207）查角色的閱讀紀錄後寫入，
`ISReadABook:complete`（:342）看到它成立就不呼叫 `ReadLiterature`。單人同一個動作先跑 `perform`
再跑 `complete`（IsoGameCharacter.java:9206-9210）；多人由伺服器另建一個動作、只跑 `complete`
（NetTimedAction.java:132-136），這個值一直是 nil。伺服器自己有閱讀紀錄（`complete` :357-359 會寫），只是沒查。

【後果】
多人伺服器上，同一本小說、雜誌、漫畫可以一直重讀，每次都拿到完整效果。單人正常。

【本補丁】
包裝 `ISReadABook.complete`（只在 `isServer()`）。`self.isLiteratureRead` 是 nil、物品有 `literatureTitle`、
而且伺服器的紀錄說這個書名還在冷卻內時，先把它設成 true，再原樣呼叫原函式。後面全由原版決定。

【和原版的差異】
只有冷卻內重讀有書名的書刊：不給情緒效果，和單人相同。第一次讀、過了冷卻再讀、沒有書名的物品、
技能書的經驗加成都照原版。`isLiteratureRead` 已經有值（其他 MOD 先決定了）時不覆蓋。

【不遮蔽不認識的錯誤】
只有查紀錄那一步包 `pcall`，出錯時印一次、照原版給效果；原函式不包，它的錯與回傳值原樣外洩。

【同一個 complete 另外做的事】
原函式成功之後交給 `MDFX_RecipeClipping.learn`（食譜剪報的配方代號，見該檔）。同一個 method 只包一層，所以掛在這裡。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`：`isServer()` 閘門、形狀檢查、marker 冪等、`OnGameBoot` 復查、診斷節流（一 session 一行）。

【退場條件】
官方讓伺服器的 `complete` 自己查閱讀紀錄（或把 `perform` 查到的結果帶到伺服器）。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

MDFX_Guard.wrap({
    name = "literatureCooldown",
    class = "ISReadABook",
    methods = { "complete" },
    build = function(originals)
        return {
            complete = function(self)
                if self.isLiteratureRead == nil then
                    local ok, reread = pcall(function()
                        local title = self.item:hasModData() and self.item:getModData().literatureTitle
                        return title and self.character:isLiteratureRead(title) and self.item:getFullType()
                    end)
                    if not ok then
                        MDFX_Guard.warnOnce("literatureCooldown:check", "MDFX_LiteratureCooldown could not check the player's reading record; vanilla behavior kept: " .. tostring(reread) .. ". See docs/fixes.md MDFX_LiteratureCooldown")
                    elseif reread then
                        self.isLiteratureRead = true
                        MDFX_Guard.warnOnce("literatureCooldown", "MDFX_LiteratureCooldown: " .. tostring(reread) .. " was read again within the sandbox cooldown (LiteratureCooldown); no mood effect this time, as in singleplayer. Further occurrences suppressed this session. See docs/fixes.md MDFX_LiteratureCooldown")
                    end
                end
                local done = originals.complete(self)
                -- 引擎只認布林 true 是讀完（LuaCaller.pcallBoolean），其他值會被當成拒絕
                if done == true and MDFX_RecipeClipping then MDFX_RecipeClipping.learn(self) end
                return done
            end,
        }
    end,
})
