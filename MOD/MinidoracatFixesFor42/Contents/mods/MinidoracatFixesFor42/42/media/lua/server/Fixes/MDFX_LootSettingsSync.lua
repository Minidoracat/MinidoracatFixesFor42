--[[
MDFX_LootSettingsSync — 伺服器開著的時候改「衣物多寡」這類設定，要重開伺服器才會生效

【缺陷】（行號為 42.23.0 反編譯快照）
生成物品用的 21 個類別倍率是 ItemPickerJava 自己存的一份副本，只有 InitSandboxLootSettings() 會從沙盒設定抄進去
（ItemPickerJava.java:462-485；抽物品時讀 getLootModifierFromType，:1507-1552）。引擎只在載入世界
（IsoWorld.java:1930）和 IsoWorld.parseDistributions()（:3261-3264）抄。
管理員在遊戲內按「套用」時，原版在管理員自己的電腦上重抄（client/ISUI/AdminPanel/ISServerSandboxOptionsUI.lua 的
onButtonApply），伺服器收到新設定只存進沙盒（GameServer.receiveSandboxOptions，GameServer.java:1614-1632），沒有重抄，
也沒有 Lua 事件可掛。多人遊戲的物品由伺服器生成。

【後果】
設定畫面、SandboxVars 和存檔都是新的值，伺服器卻照舊的倍率放東西，重開才跟上。實測：衣物 0.6 改成 0，
伺服器仍用 0.6 生成。別的 MOD 在伺服器上用 getSandboxOptions():set() 改也一樣。

【本補丁】
多人伺服器掛 OnTickEvenPaused（IngameState.java:1338，每次更新的開頭、世界更新之前；沒人在線而暫停時照樣觸發）。
每次只讀 21 個設定值，和上次核對過的比；有變的那幾個再比「引擎正在用的倍率」，真的不同才呼叫一次
InitSandboxLootSettings()。第一次一律和引擎正在用的比，所以開機途中改的也接得住；別的 MOD 已經自己重抄過就不再抄。
等到約一秒才查一次也行得通，但那一秒內打開的箱子會用舊倍率生成、而且不會再變，所以每次更新都查。

【零行為差異】
- 單人和多人客戶端不安裝。單人改設定的路徑本來就會重抄。
- 這 21 個以外的設定（含發電機、各檔倍率、擲骰倍率、移除清單）引擎每次現讀，不會觸發重抄。
- 不重讀戰利品清單（Parse），不改任何設定值，不寫檔、不廣播。
- 和原版不同：改完設定後，伺服器接著生成和補貨的物品用新的倍率。已經生成的物品不變。

【已知限制】
- 收到設定到下一次更新（約 0.1 秒）之間生成的物品仍用舊倍率。
- 別的 MOD 讓引擎的倍率和沙盒設定不同時（改設定、重抄、再把設定改回來），本補丁平常不會主動改回去；但開機後第一次核對、
  或之後核對設定有變的類別時，只要發現倍率不符，21 類就一起照沙盒設定重抄（引擎的重抄沒有單一類別的）。
- 重抄之後仍對不上（例如別的 MOD 換掉 InitSandboxLootSettings）、或有設定值不是有效數字（別的 MOD 除以 0）就停用，
  不會一直重抄。遇到無效的值時本補丁不重抄，也不復原引擎先前已經載入的值。
- 已經載入的車，鑰匙掉落率照載入當時的設定（BaseVehicle.java:439）。

【診斷】
第一次重抄記一行：類別、舊倍率、新設定，每次開機一行。停用時記一行。

【退場條件】
官方在伺服器收到或改動沙盒設定後自己重抄，或抽物品時直接讀設定。
判定：fixes-e2e 的 loot-fixes 不裝本補丁時（expect=vanilla），按「套用」後伺服器用的倍率就是新的值。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`（本修復登記的是 Java 指紋）。
]]

if MDFX_LootSettingsSync then return end
if type(isServer) ~= "function" or not isServer() then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_LootSettingsSync " .. message .. " See docs/fixes.md MDFX_LootSettingsSync")
end

-- 引擎的類別名；沙盒選項名多半是「類別＋LootNew」，只有兩類不同
local TYPES = { "Other", "Food", "CannedFood", "Weapon", "RangedWeapon", "Ammo", "Literature", "SurvivalGears", "Medical",
    "Mechanics", "Clothing", "Container", "Key", "Media", "Memento", "Cookware", "Material", "Farming", "Tool",
    "SkillBook", "RecipeResource" }
local OPTION = { SkillBook = "SkillBookLoot", RecipeResource = "RecipeResourceLoot" }

local event = Events and Events.OnTickEvenPaused
local picker = ItemPickerJava
local ready = event and event.Add and picker and picker.InitSandboxLootSettings and picker.getLootModifierFromType
    and PZMath and PZMath.clampFloat and getSandboxOptions
local sandbox = ready and getSandboxOptions()
ready = sandbox and sandbox.getOptionByName
local rows = {} -- { type, option＝沙盒選項物件（引擎不會換掉）, seen＝上次核對過、和引擎一致的設定值 }
for i = 1, ready and #TYPES or 0 do
    local option = sandbox:getOptionByName(OPTION[TYPES[i]] or (TYPES[i] .. "LootNew"))
    if not (option and option.getValue and type(option:getValue()) == "number") then
        ready = false
        break
    end
    rows[i] = { type = TYPES[i], option = option }
end
if not ready then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local G = { synced = 0 } -- synced＝重抄過幾次
MDFX_LootSettingsSync = G

local disabled, logged = false, false

-- 第一個設定和引擎對不上的類別：回類別、引擎正在用的倍率、設定值；都一致回 nil
local function firstStale()
    for i = 1, #rows do
        local r = rows[i]
        local want = r.option:getValue()
        if want ~= r.seen then
            local used = ItemPickerJava.getLootModifierFromType(r.type)
            -- 設定是 double、引擎存 float：clampFloat(v, v, v) 只拿來轉成同一個 float，才能精確比
            if used ~= PZMath.clampFloat(want, want, want) then return r.type, used, want end
            r.seen = want
        end
    end
end

function G.check()
    local kind, used, want = firstStale()
    if not kind then return end
    for i = 1, #rows do
        local r = rows[i]
        local v = r.option:getValue()
        if v ~= v then -- NaN：抄進引擎會讓那一類完全不出現
            disabled = true
            say("disabled: the " .. r.type .. " loot setting is not a valid number (another mod may have written it).")
            return
        end
        r.seen = nil -- 重抄是 21 類一起，之後全部重新核對
    end
    ItemPickerJava.InitSandboxLootSettings()
    G.synced = G.synced + 1
    local left, leftUsed, leftWant = firstStale()
    if left then
        disabled = true
        say(string.format("disabled: %s loot still uses %.4f instead of %.4f after re-reading the settings (another mod may replace this step).",
            left, leftUsed, leftWant))
    elseif not logged then
        logged = true
        say(string.format("loot settings changed while the server was running (%s %.4f -> %.4f); loot generated from now on uses them, existing items stay as they are; logged once per session.",
            kind, used, want))
    end
end

event.Add(function()
    if disabled then return end
    local ok, err = pcall(G.check)
    if not ok then
        disabled = true
        say("disabled after an internal error (vanilla behaviour from here on): " .. tostring(err) .. ".")
    end
end)
