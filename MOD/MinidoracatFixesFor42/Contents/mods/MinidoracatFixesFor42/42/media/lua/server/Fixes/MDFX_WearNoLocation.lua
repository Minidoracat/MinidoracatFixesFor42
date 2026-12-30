--[[
MDFX_WearNoLocation — 一起按「穿戴」時，不能穿的東西直接跳過（多人伺服器＋單人）

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
`ISWearClothing:complete`（shared/TimedActions/ISWearClothing.lua:101-131）用 `canBeEquipped() ~= ""` 判斷能不能穿。
那兩支取部位的方法現在回的是部位物件，不能穿的東西回 nil，而 `nil ~= ""` 成立，於是拿 nil 去穿（:118、:121），引擎拋錯。
右鍵選單把整批一起送：選了一件衣服加一個手提包，手提包也會排進來。

【後果】
伺服器每件報一次錯，而且報錯之前已經先把那件東西從手上放下（:117），背負式噴霧器這類還會先換掉手上的東西（:110-115）。

【本補丁】
包裝 `complete`：照原版同一套判斷先看部位，是 nil 就什麼都不做、回 true，接著穿下一件，並在紀錄寫一次是哪種物品。其餘原樣交給原函式。

【零行為差異】
有部位的照原版。不能穿的東西原版本來就沒穿上；差別只有拿在手上的不會被放下。玩家端照舊跑完那一件的動作。

【不遮蔽不認識的錯誤】
只做前置判斷，不包 pcall；原函式的錯原樣外洩。

【診斷 log】
為了查出是哪些物品，每種物品印一行；每 session 最多 LOG_LIMIT 種。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`（`solo`：伺服器與單人）。

【退場條件】
官方讓 `complete` 在部位是 nil 時不去穿（或選單不再把不能穿的東西排進來）。
]]

local NAME = "MDFX_WearNoLocation"
local LOG_LIMIT = 8 -- 每 session 最多記幾種物品
local seen, kinds = {}, 0

local function report(item)
    local kind = item:getFullType()
    if seen[kind] or kinds >= LOG_LIMIT then return end
    seen[kind] = true
    kinds = kinds + 1
    print("[MinidoracatFixes] " .. NAME .. ": skipped " .. kind .. ", it has no body location so it cannot be worn. "
        .. (kinds == LOG_LIMIT and ("Reached LOG_LIMIT=" .. LOG_LIMIT .. " item types; further types are not logged this session. ")
            or "Further ones of this type not logged this session. ")
        .. "See docs/fixes.md " .. NAME)
end

-- 和原版 :116-121 同一套：先看包與可背的東西，否則看衣服與手錶
local function noLocation(item)
    if instanceof(item, "InventoryContainer") or item:hasTag(ItemTag.WEARABLE) then
        local location = item:canBeEquipped()
        if location ~= "" then return location == nil end
    end
    local category = item:getCategory()
    return (category == "Clothing" or category == "AlarmClock") and item:getBodyLocation() == nil
end

MDFX_Guard.wrap({
    name = "wearNoLocation",
    class = "ISWearClothing",
    methods = { "complete" },
    solo = true,
    build = function(originals)
        return {
            complete = function(self)
                if self.item == nil or not noLocation(self.item) then return originals.complete(self) end
                report(self.item)
                return true
            end,
        }
    end,
})
