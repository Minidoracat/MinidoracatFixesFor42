--[[
MDFX_MetalBarCondition — 拆下釘好的鐵棒，拿回來的三根都只剩 1 點耐久（多人伺服器＋單人）

【缺陷】（行號為 42.23.0 反編譯快照與原版 Lua）
IsoBarricade.removeMetalBar 算完要還幾點耐久之後寫 Math.min(…, 1.0F)（IsoBarricade.java:173-181）；
同一個檔的木板（:114）、金屬片（:222）寫的是 Math.max。結果最多 1 點，血量不到 375 時是 0 點（壞掉）。
除以的滿血量也寫錯：釘上去是 耐久 ÷ 滿耐久 × 5,000（:159），拆的時候除以 3,000（:177）。

【後果】
原版拆除（ISUnbarricadeAction.lua:120-131）把第一根的耐久抄給第二、三根，三根全部只剩 1 點或 0 點。

【本補丁】
包住引擎方法表裡的 removeMetalBar：拆之前先記血量，原版回傳的耐久不超過 1 才改成
滿耐久 × (血量 ÷ 5,000，最多 1)，無條件捨去、最少 1。第二、三根由原版照抄；多人的封包在這之後才送。
只把 min 改成 max 不夠：耐久 5 的鐵棒釘上去是 3,125 血，除以 3,000 會變回 8 點，等於免費修好。
包在方法表而不是 ISUnbarricadeAction，直接呼叫這個引擎方法的 MOD 也一起修到。

【零行為差異】
- 拿回幾根、經驗、時間、工具、釘上去的血量、木板和金屬片都不動。
- 原版回傳超過 1 點就完全不動：官方已經修好，或別的 MOD（Cover Any 用同一個算法）已經改好。兩個都裝，誰先載入結果都一樣。
- 和原版不同：鐵棒照拆之前的血量還耐久。地圖自己放的鐵棒是 3,000 血，拆下來是 4 點。

【已知限制】
- 釘的時候引擎只看第一根的耐久，另外兩根不管；拆下來三根都是同一個數字。
- 金工等級讓釘上去的血量變多：3 級（釘鐵棒的最低等級）剛好釘多少拆多少，4 級以上不滿的鐵棒會多回幾點；原版的木板和金屬片也是這樣。
- 多人看的是伺服器那一份血量。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua` 的 onHost（伺服器與單人；多人客戶端不裝）。引擎類別不是 Lua 表，不能用 MDFX_Guard.wrap。

【退場條件】
官方把 Math.min 改成 Math.max。Lua 看不到方法內容，遊戲更新後跑 `python scripts/check_vanilla_alignment.py`
（本修復登記的是 Java 指紋）；改了但還是除以 3,000 時，修復會自己讓開，要不要留再評估。
]]

local NAME = "MDFX_MetalBarCondition"
local FULL = 5000 -- 滿耐久的鐵棒釘上去的血量（沒有技能加成）

local function correct(bar, health)
    local was = bar:getCondition()
    if was > 1 then return end
    local now = math.floor(math.max(bar:getConditionMax() * math.min(health / FULL, 1), 1))
    if now == was then return end
    bar:setCondition(now)
    MDFX_Guard.warnOnce(NAME, NAME .. ": gave back metal bars at condition " .. now .. " instead of " .. was .. " (the barricade had "
        .. health .. " health); logged once per session. See docs/fixes.md " .. NAME)
end

MDFX_Guard.onHost(function()
    if MDFX_MetalBarCondition then return end
    local meta = IsoBarricade and __classmetatables and __classmetatables[IsoBarricade.class]
    local methods = meta and meta.__index
    local original = methods and methods.removeMetalBar
    local getHealth = methods and methods.getHealth
    if not (original and getHealth) then
        MDFX_Guard.warnOnce(NAME .. ":shape", NAME .. " NOT installed: engine API shape changed; re-check docs/fixes.md")
        return
    end
    MDFX_MetalBarCondition = { original = original }
    methods.removeMetalBar = function(self, ...)
        local read, health = pcall(getHealth, self) -- 拆掉之後就讀不到
        local bar = original(self, ...)
        if bar then
            local ok, err = read, health
            if read then ok, err = pcall(correct, bar, health) end
            if not ok then -- 鐵棒已經拆下來了：不對別人丟的物件呼叫 tostring（它的 __tostring 再拋錯，三根就不見了）
                MDFX_Guard.warnOnce(NAME .. ":error", NAME .. " could not work out the condition; using vanilla: " .. (type(err) == "string" and err or type(err)))
            end
        end
        return bar
    end
end)
