--[[
MDFX_BuildingRenumber — 裝了地圖 MOD 的多人伺服器上，走進某些房子屋頂不消失，看不到自己

【缺陷】（行號為 42.23.0 反編譯快照）
每份地圖檔的建築各自從 0 編號（IsoMetaGrid.java:2295），所以同一個 256×256 大格由兩份地圖各出幾棟房子時，可能有兩棟同號。
引擎以這個編號找 IsoBuilding（IsoMetaGrid.java:398-407）：先載入的那棟建好之後，同號的另一棟的房間全部掛到它底下。
伺服器與單人在進世界時會把每個大格重新編號（IsoWorld.java:2079 → BuildingRoomsEditor.java:464、:250），
多人客戶端走另一個分支、沒有這一步（IsoWorld.java:2086-2088）。

【後果】
收屋頂看的是角色所在的那一棟（FBORenderCutaways.java:609-642）。房間掛在別棟底下時，走進去屋頂照樣蓋著。
同號的兩棟哪一棟壞，看這次連線先載入誰；重新連線會重來。

【本補丁】
多人客戶端在 OnLoadedMapZones（IsoWorld.java:2091，全部建築載完、任何地面載入之前）補做伺服器進世界時做的那一步：
BuildingRoomsEditor 的 applyChanges(true)。沒有待套用的編輯時，它只檢查編號、再依清單順序重新編號。
Map= 只展開成一個地圖資料夾時不會同號，不做事；兩個以上但都是原版的，做完編號和原樣相同。

【與原版的差異】
只有建築編號：照伺服器的做法重編。房間的編號本來就不重複，不變。

【已知限制】
只在進世界時做一次；兩份地圖把同一棟房子放在同一個位置（房子重疊）是另一個問題，修不到。
伺服器用房間編輯工具刪過地圖原有的建築時，兩端清單本來就不同，編號不保證對得上。

【退場條件】
官方讓多人客戶端也重新編號、讓每份地圖檔接著前一份編號，或不再只憑編號共用 IsoBuilding。
]]

if MDFX_BuildingRenumber then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_BuildingRenumber " .. message .. " See docs/fixes.md MDFX_BuildingRenumber")
end

local event = Events and Events.OnLoadedMapZones
local general = DebugType and DebugType.General
if not (event and event.Add and BuildingRoomsEditor and BuildingRoomsEditor.Reset and BuildingRoomsEditor.getInstance
        and getLotDirectories and getTimestampMs and getLuaDebuggerErrorCount and getLuaDebuggerErrors
        and general and general.getLogSeverity and general.setLogSeverity and LogSeverity and LogSeverity.Off) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local function renumber()
    -- 上一個單人世界沒正常離開時會留下編輯清單，不清掉就會套用到這個世界
    BuildingRoomsEditor.Reset()
    BuildingRoomsEditor.getInstance():applyChanges(true)
end

event.Add(function()
    if not isClient() then return end
    local maps = getLotDirectories():size()
    if maps < 2 then return end
    -- applyChanges 改編號之前先檢查三遍，每個不符的編號印一行 ERROR（十幾份地圖約 300 行）；說的正是接著要修的事，先關掉。
    -- 引擎方法的例外不會傳回 Lua、訊息也走同一個開關，所以看錯誤計數（Lua 自己的錯誤也會讓它增加）
    local severity, errors, started = general:getLogSeverity(), getLuaDebuggerErrorCount(), getTimestampMs()
    general:setLogSeverity(LogSeverity.Off)
    local ok, err = pcall(renumber)
    general:setLogSeverity(severity)
    if getLuaDebuggerErrorCount() == errors then
        say("renumbered the buildings of " .. maps .. " maps in " .. (getTimestampMs() - started) .. " ms.")
        return
    end
    if ok then
        local list = getLuaDebuggerErrors()
        err = list:get(list:size() - 1)
    end
    say("could not renumber the buildings; some roofs may stay on while you are inside. " .. tostring(err):match("[^\r\n]*"))
end)

MDFX_BuildingRenumber = true
