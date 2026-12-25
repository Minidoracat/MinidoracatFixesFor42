--[[
MDFX_ButcherYieldCap — 屠宰高體型或高肉量基因的動物時多出來的肉，與過期懷孕母畜的巨大死胎（issue #5）

【缺陷】（行號為 42.23.0 原版 Lua：shared/Definitions/animal/ButcheringUtil.lua）
一、`addAnimalPart` 先抽好這個部位有幾件（:317-321），`giveMeatModified` 再把它們分給上等、中等、普通三級：
每一級給 `件數 × 品質機率 ÷ 100`（:377-378）。品質機率是「基本機率 × 體型 × 肉量基因 × 屠宰等級」（`getPartChance` :418-424），
沒有上限；超過 100% 的那一級給的比抽到的還多，扣成負數就直接結束（:412）。屠宰 10 級時，體型 × 肉量基因超過 1.4 就開始多給；
剛死 12～13 小時的動物約從 1.29 起（:304-309 把肉量倍率除以「死亡時數 ÷ 13」，這一小時內反而放大，最多 1.083 倍）。
這張表的註解自己寫明三級合計是 100%（shared/Definitions/animal/AnimalPartsDefinitions.lua:693-698）。
二、死胎的體型＝懷孕天數 ÷ 孕期 ÷ 2（:48 寫比例，:243 除以 2），比例沒有上限。母畜在沒載入的地圖上餓死時，懷孕天數照樣補算，
比例可以到十幾，死胎比成年的還大，再拿去屠宰又多一大批肉。

【本補丁】
包裝 `ButcheringUtil.getPartChance`：算出來超過 100 的回 100，其餘原樣。每一級最多把剩下的全部拿走，三級合計剛好是抽到的件數。
包裝 `ButcheringUtil.addAnimalPart`：生死胎之前，屍體上大於 1（足月）的比例改成 1，死胎體型最大 0.5。原版生完就把它設 0，這裡不留別的東西。
所有部位都走這兩支函式，其他 MOD 加的部位一起生效；吊著取肉與在地上屠宰都經過。

【和原版的差異】（作者 2026-12-24 同意，卡 #616 事件 e8106；死亡 12～13 小時也照算，作者 2026-12-25 選定）
只有品質機率超過 100% 的部位與過了足月的死胎。抽幾件照原版（體型與基因越高還是越多），動物的基因不動。

【為什麼第四個參數用 ... 接】
原版 `getAnimalBones`（:475）只傳三個。Kahlua 少傳的固定參數可能是堆疊上的舊值，不一定是 nil；
`...` 少傳一定是 nil，明傳下去才不會把舊值當成「在地上屠宰」。兩支都用 ... 轉交：官方以後多加參數也不會被我們丟掉。

【安裝機制】
不走 `MDFX_Guard.wrap`：單人也要生效。載檔時安裝一次，只包原版 ButcheringUtil.lua 自己的函式（`getFilenameOfClosure`，
路徑不含 /mods/）；別的 MOD 先換掉的不碰、印一行 NOT installed。兩支各自檢查，一支不裝不影響另一支。
marker 存 wrapper 自身引用。後載 MOD 包我們照常；換掉我們就不接回去。
多人客戶端也會載入，但原版只在伺服器與單人呼叫這兩支。

【退場條件】
官方把 `getPartChance`（或 `giveMeatModified` 每一級的件數）限在剩下的件數內，而且死胎體型有上限。只修一半就拿掉那一半。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`。
]]

local NAME = "MDFX_ButcherYieldCap"
local VANILLA_FILE = "/media/lua/shared/definitions/animal/butcheringutil.lua"

local function warnOnce(key, message)
    MDFX_Guard.warnOnce(NAME .. ":" .. key, NAME .. message .. " See docs/fixes.md " .. NAME)
end

local function capStillbornSize(carcass)
    local md = carcass:getModData()
    local ratio = md["pregnancyTime"]
    if md["wasPregnant"] and type(ratio) == "number" and ratio > 1 then
        md["pregnancyTime"] = 1
        warnOnce("stillborn", ": a " .. tostring(md["AnimalType"]) .. " died at " .. string.format("%.1f", ratio)
            .. " times its full pregnancy; its stillborn young get the full-term size. Logged once per session.")
    end
end

local wrappers = {
    getPartChance = function(original)
        return function(...)
            local chance = original(...)
            if type(chance) == "number" and chance > 100 then
                warnOnce("chance", ": a meat quality chance of " .. math.floor(chance)
                    .. "% was held at 100%, so butchering gives exactly the pieces it rolled. Logged once per session.")
                return 100
            end
            return chance
        end
    end,
    addAnimalPart = function(original)
        return function(part, player, carcass, ...)
            pcall(capStillbornSize, carcass) -- 出錯就照原版
            if select("#", ...) == 0 then return original(part, player, carcass, nil) end
            return original(part, player, carcass, ...)
        end
    end,
}

local function sourceOf(fn)
    local ok, file = pcall(getFilenameOfClosure, fn)
    if not ok or type(file) ~= "string" then return false, "it has no known source" end
    local path = string.lower(string.gsub(file, "\\", "/"))
    if string.sub(path, -#VANILLA_FILE) ~= VANILLA_FILE or string.find(path, "/mods/", 1, true) then
        return false, "it comes from " .. file
    end
    return true
end

for method, wrap in pairs(wrappers) do
    local current = type(ButcheringUtil) == "table" and ButcheringUtil[method]
    local marker = NAME .. "_" .. method
    if type(current) ~= "function" then
        warnOnce("shape:" .. method, " NOT installed: vanilla ButcheringUtil." .. method .. " shape changed; re-check docs/fixes.md.")
    elseif ButcheringUtil[marker] ~= current then
        local vanilla, why = sourceOf(current)
        if vanilla then
            local wrapper = wrap(current)
            ButcheringUtil[method] = wrapper
            ButcheringUtil[marker] = wrapper
        else
            warnOnce("foreign:" .. method, " NOT installed for ButcheringUtil." .. method .. ": " .. why .. ", not vanilla; leaving it alone.")
        end
    end
end
