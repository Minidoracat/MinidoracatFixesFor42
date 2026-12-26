--[[
MDFX_JacketDistribution — 一張共用的外套清單多了一個數字，別的 MOD 接在後面的東西永遠不會出現

【缺陷】（行號為 42.23.0）
戰利品清單是「名稱、權重、名稱、權重……」兩格一組。ProceduralDistributions.list.ClothingStorageAllJackets 的最後一行
多寫了一個 7（media/lua/server/Items/ProceduralDistributions.lua 第 11373 行："Jacket_WhiteTINT", 10,7），整張清單變成 29 格。
引擎兩格兩格讀，名稱要是字串、權重要是數字才收，不合就跳過、不報錯（ItemPickerJava.java:395-417）。

【後果】
原版自己的 14 組不受影響；MOD 用 table.insert 接在後面的每一組都錯開一格（權重被當名稱、名稱被當權重），全部被丟掉。
服裝店倉庫、百貨公司和當鋪共用這張清單。實測：接一件權重 100 的測試物品，1,000 箱出現 0 件；拿掉那個 7 之後 2,389 件。

【本補丁】
掛 OnInitWorld：在三個 DistributionMerge 事件之後、引擎讀清單（ItemPickerJava.Parse）之前（IsoWorld.java:1911-1925）。
從頭兩格兩格核對，找到第一個配不成對的位置，同時符合下列全部條件才拿掉那一格：
- 那一格是 7，前面一組的名稱是 Jacket_WhiteTINT
- 拿掉之後，後面每一組都是「字串、數字」
不看固定的第 29 格，所以 MOD 在前面插東西也找得到。MOD 在載入檔案時接東西（在本補丁之前）會被接回來；
在世界載入後才接、自己重讀清單的（在本補丁之後）因為清單已經對齊，也正確。

【零行為差異】
- 清單已經對齊（官方修好、別的 MOD 已經拿掉）就什麼都不做。
- 原版 14 組的名稱、權重、順序和擲骰次數不變；引擎每組各自擲骰，機率也不變。
- 和原版不同：MOD 接在這張清單後面的物品從不出現變成照它寫的權重出現。箱子放滿就不再放，所以 MOD 物品多時，
  會和原版外套搶位子（和其他正常的清單一樣）。

【已知限制】
- 有 MOD 接的東西自己就配不成對時，整張不動（和原版一樣），並記一行。
- 在本補丁之後才執行、又不核對內容就刪固定第 29 格的 MOD 會刪錯；目前沒看到這種 MOD。

【診斷】
拿掉時記一行：位置、後面接回幾組。清單不是認得的樣子時記一行 NOT installed。

【退場條件】
官方拿掉那個多出來的 7，或引擎改成不靠兩格一組讀。
判定：`python scripts/check_vanilla_alignment.py` 的本修復指紋變了；fixes-e2e 的 loot-fixes 不裝本補丁時（expect=vanilla），接在後面的測試物品出現得了。
]]

if MDFX_JacketDistribution then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_JacketDistribution " .. message .. " See docs/fixes.md MDFX_JacketDistribution")
end

local event = Events and Events.OnInitWorld
if not (event and event.Add) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local G = { removed = 0 } -- removed＝拿掉過幾次
MDFX_JacketDistribution = G

-- 從第 i 格起第一個不是「字串、數字」的組的位置；全部成對回 nil
local function firstBroken(items, i)
    while i <= #items do
        if type(items[i]) ~= "string" or type(items[i + 1]) ~= "number" then return i end
        i = i + 2
    end
end

local function align()
    local items = ProceduralDistributions.list.ClothingStorageAllJackets.items
    local at = firstBroken(items, 1)
    if not at then return end
    if items[at] ~= 7 or items[at - 2] ~= "Jacket_WhiteTINT" or firstBroken(items, at + 1) then
        say("NOT installed: the ClothingStorageAllJackets list has an unknown shape at entry " .. at
            .. " (vanilla or another mod changed it); re-check docs/fixes.md.")
        return
    end
    table.remove(items, at)
    G.removed = G.removed + 1
    say(string.format("removed a stray number (entry %d) from the ClothingStorageAllJackets loot list; %d item(s) added behind it by mods can spawn again.",
        at, (#items - at + 1) / 2))
end

event.Add(function()
    local ok, err = pcall(align)
    if not ok then
        say("NOT installed: the ClothingStorageAllJackets list shape changed (" .. tostring(err) .. "); re-check docs/fixes.md.")
    end
end)
