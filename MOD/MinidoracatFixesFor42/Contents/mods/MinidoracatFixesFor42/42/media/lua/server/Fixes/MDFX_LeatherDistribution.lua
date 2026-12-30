--[[
MDFX_LeatherDistribution — 皮革作坊的箱子和架子大半是空的，因為大張皮革的清單名稱打錯

【缺陷】（行號為 42.23.0）
房間的容器用名稱指定要抽哪張戰利品清單。media/lua/server/Items/Distributions.lua 有 4 處寫 CrateLeather_Large
（第 4368、4375 行 bagworkshop，第 11143 行 leatherworkshop，第 15329 行 upholsteryworkshop），
但清單實際叫 CrateLeatherLarge（ProceduralDistributions.lua 第 15617 行）。只有 furnitureworkshop 寫對（第 8675 行）。
引擎先照權重抽一個名稱，再去查清單，查不到就什麼都不放、不報錯（ItemPickerJava.java:839-861）。

【後果】
這 4 處都是中張 60、大張 100，160 次裡有 100 次（62.5%）抽到不存在的清單，那個容器就是空的；大張皮革永遠不會出現。

【本補丁】
掛 OnInitWorld：在三個 DistributionMerge 事件之後、引擎讀清單（ItemPickerJava.Parse）之前（IsoWorld.java:1911-1926）。
把房間清單裡寫 CrateLeather_Large 的名稱改成 CrateLeatherLarge。看名稱，不看是哪個房間，所以 MOD 地圖照抄原版的房間也會改到。
不改成「補一張同名清單」：兩個名稱指到同一張表，會逐張改權重的 MOD 就會把它改兩次。

【零行為差異】
- 已經有 CrateLeather_Large 這張清單（官方或別的 MOD 補了），或沒有人寫這個名稱（官方改對了），就什麼都不做、不印。
- 同一個容器裡已經另外寫了 CrateLeatherLarge（別的 MOD 加的）也不動：引擎用名稱當鍵（ItemPickerJava.java:833-836），
  兩筆同名時後面的權重會蓋掉前面的。
- 清單的內容、權重、輪數和每處的數量上下限都不變。
- 和原版不同：這 4 處原本抽到不存在清單的那 62.5%，現在抽大張皮革。中張皮革抽到的機率不變（37.5%）。

【已知限制】
- 只影響之後生成和補貨的容器，已經生成過的不會補。
- 只在進世界時改一次。之後才加進來、又寫錯名稱的不會改。

【診斷】
改了就記一行：幾處。兩張清單都不在、或戰利品表不是認得的樣子時，記一行 NOT installed，不動。

【退場條件】
官方把那 4 處的名稱改對，或補上同名清單。
判定：`python scripts/check_vanilla_alignment.py` 的本修復指紋變了；進世界時不再印「renamed」那一行。
]]

if MDFX_LeatherDistribution then return end

local WRONG, RIGHT = "CrateLeather_Large", "CrateLeatherLarge"

local function say(message)
    print("[MinidoracatFixes] MDFX_LeatherDistribution " .. message .. " See docs/fixes.md MDFX_LeatherDistribution")
end

local event = Events and Events.OnInitWorld
if not (event and event.Add) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local G = { renamed = 0 } -- renamed＝改過幾處
MDFX_LeatherDistribution = G

-- 改一個容器裡寫錯的名稱，回改了幾處；對的名稱已經在裡面就不動
local function renameIn(entries)
    local wrong = {}
    for _, entry in pairs(entries) do
        local name = type(entry) == "table" and entry.name
        if name == RIGHT then return 0 end
        if name == WRONG then wrong[#wrong + 1] = entry end
    end
    for _, entry in ipairs(wrong) do entry.name = RIGHT end
    return #wrong
end

-- 改掉所有房間、所有容器裡寫錯的名稱，回改了幾處
local function renameEntries(rooms)
    local n = 0
    for _, room in pairs(rooms) do
        for _, container in pairs(type(room) == "table" and room or {}) do
            local entries = type(container) == "table" and container.procList
            if type(entries) == "table" then n = n + renameIn(entries) end
        end
    end
    return n
end

local function fix()
    local lists = type(ProceduralDistributions) == "table" and ProceduralDistributions.list
    if type(lists) ~= "table" or type(SuburbsDistributions) ~= "table" then
        say("NOT installed: the loot tables are missing (vanilla or another mod changed them); re-check docs/fixes.md.")
        return
    end
    if lists[WRONG] ~= nil then return end
    if type(lists[RIGHT]) ~= "table" then
        say("NOT installed: there is no " .. RIGHT .. " loot list (vanilla or another mod changed it); re-check docs/fixes.md.")
        return
    end
    local n = renameEntries(SuburbsDistributions)
    if n == 0 then return end
    G.renamed = G.renamed + n
    say(string.format("renamed %d loot entries from %s (no such list) to %s; leather workshop crates and shelves can hold large leather again.",
        n, WRONG, RIGHT))
end

event.Add(function()
    local ok, err = pcall(fix)
    if not ok then
        say("NOT installed: the loot table shape changed (" .. tostring(err) .. "); re-check docs/fixes.md.")
    end
end)
