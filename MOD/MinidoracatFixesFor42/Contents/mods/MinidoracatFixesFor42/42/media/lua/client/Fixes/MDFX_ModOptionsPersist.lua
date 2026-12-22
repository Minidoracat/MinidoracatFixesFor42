--[[
MDFX_ModOptionsPersist — 原版 PZAPI.ModOptions 把別的 MOD 的設定黏成一行、或整檔清空

【缺陷】（client/PZAPI/ModOptions.lua，42.21）
所有 MOD 的選項存在同一個 Zomboid/Lua/ModOptions.ini，一筆一行：
`<型別>|<modid>|<optid>|<值>`。
1. load（:292-333）用 readLine 逐行讀，對不上已註冊選項的行原樣存進
   PZAPI.ModOptions.OtherOptions（:330）；save（:259-290）寫回這些行時沒加換行
   （:286-288 `fileOutput:write(line)`），於是全部黏成一行。
2. 下次 load 對黏住的那行只看第一筆的 modid／optid（:304-305）：第一筆屬於已註冊的
   選項就整行在 if 分支裡被丟掉（不進 OtherOptions，下次 save 就永久消失）；否則整行
   留在 OtherOptions，裡面每一筆的值都套不到。
3. 主選單沒有任何 MOD 建選項時，MainOptions:create 不呼叫 load
   （client/OptionScreens/MainOptions.lua:409-411，load 在 addModOptionsPanel 的 :2796），
   這時按套用／Accept，apply 在 :3766 無條件 save，只寫出空的 Data 與空的 OtherOptions。

【後果】
主選單與存檔啟用的 MOD 不同時（每個存檔各自選 MOD），在主選單按一次套用，當下沒載入的
MOD 的設定就黏成一行；下次進遊戲那些 MOD 的設定回到預設，再存一次就永久消失。主選單
沒有任何 MOD 選項時按套用，整個檔案清空。

【本補丁】包裝 load 與 save；無法安全讀取主檔時不讓 save 截斷它。
1. load：先呼叫原 load（保留原版解析、舊 combobox 行寫進同 id 新選項 .selected 的遷移
   訊號 :320、其他 MOD 的包裝鏈）。再直接讀檔找黏行——不能只看 OtherOptions：第一筆屬
   已註冊選項的黏行根本不進 OtherOptions。有黏行就把檔案改寫成一筆一行，用
   原版同一個通道讀回逐行比對（寫入失敗可能不報錯），相同才
   再呼叫一次原 load 把值套上。原版 load 不寫檔，第一次 load 漏掉的值由第二次補回。
   切分：每筆以七種型別關鍵字加 `|modid|optid|` 起頭（save :264-281）；多筆時逐筆驗證
   值是原版 save 寫得出來的形狀，任何一筆不合就整檔不改。
2. save：暫時把 OtherOptions 換成「每行補上 \r\n」的複本、呼叫原 save、再換回原表
   （EquipmentUI 會用 string.find 在 OtherOptions 找自己的舊行，內容不能永久改）。
3. 本 session 還沒有 load 過就 save（OtherOptions 還是原版檔案建立時那張表）：先把檔案
   裡沒註冊的行（黏行先拆開）接在 OtherOptions 後面一起寫回，已註冊的跳過、完全相同的
   行去重。已註冊選項在記憶體裡的值不動——有 MOD 會程式設定值後直接 save。
4. 備份：ModOptions_MDFX_backup.ini 寫到 Fixes 私有目錄（getModStorage）；42.22 留在 Lua/ 的舊備份
   由 ModStorage 先查新根、再查舊根接手讀取（ModStorage.java:217-233），內容變了才寫到新根。每次 load 對完
   檔案、每次 load 過之後的 save，內容不同就照抄一份（同樣寫入讀回比對，不符就寫回上一份）。
   load 時某個 MOD 在 ModOptions.ini 裡一筆都沒有、備份裡有，就把備份裡它的每一筆接到檔尾，
   改寫成功再 load 一次。只補整個不見的 MOD：檔案裡還有它任何一筆就以檔案為準，MOD 自己移除
   的舊行、改了型別的舊行（MiniMap 的 combobox→slider）不會復活。這個 Lua 環境還沒 load 過
   的 save 不更新備份（已註冊選項可能還是預設值），讀不到或空的檔案也不抄。玩家的主選單常常
   沒有啟用本 MOD，原版在那裡照樣清空（觸發 3），由下次有本補丁的 load 補回。
5. 備份壞掉（空檔，或有認不得的行）：合法的行照樣拿來補整個不見的 MOD；主檔確認載入完整後，把壞檔
   原文另存成 ModOptions_MDFX_backup_damaged.ini（固定檔名、覆寫前一次，讀回比對；空檔沒有內容，不
   另存），再從主檔重建備份。讀取拋錯、兩次讀到不同內容、存檔短寫可能只是暫時的，一律不另存也不重建。
   主檔裡認不得的行只是不進備份。

【安裝時機】本檔在載入時就包好。原版 client 檔排在所有 MOD 之前執行
（LuaManager.java:1192-1193），所以 PZAPI.ModOptions 一定已經存在；
MainOptions:create 只從 MainScreen 的 OnMainMenuEnter／OnGameStart 處理器呼叫
（MainScreen.lua:2178、:2180 → instantiate → :694），這些事件都在 LuaManager.LoadDirBase
之後才觸發（Core.java:3949 → :3962-3963、IngameState.java:1070 → :1077）。

【臨時性】官方在 :287 補上換行、主選單沒有 MOD 選項時也先 load（或不 save）之後就可退場
（check_vanilla_alignment.py 有 exithint）。沒退場前官方先補換行，未註冊行之後各多一個空行，
空行不再傳給 save，所以不會越存越多。沒有黏行、沒有要補的 MOD、OtherOptions 是空的時，
ModOptions.ini 的位元組與原版相同；備份檔是另一個檔案，退場後留在原地、不再更新。
]]

local FILE = "ModOptions.ini"
local BACKUP = "ModOptions_MDFX_backup.ini"
local DAMAGED = "ModOptions_MDFX_backup_damaged.ini"
local MARKER = "MDFX_ModOptionsPersist"

local warned = {}
local function warnOnce(key, message)
    if warned[key] then return end
    warned[key] = true
    print("[MinidoracatFixes] MDFX_ModOptionsPersist " .. message)
end

-- 原版 ModOptions.lua:260,296 讀寫 Lua/ 的主檔；MOD 的一般檔案 API 指向私有目錄，主檔只能走 GameFile。
local main = GameFile ~= nil and GameFile.MOD_OPTIONS ~= nil and GameFile.MOD_OPTIONS
local api = type(PZAPI) == "table" and PZAPI.ModOptions
if type(api) ~= "table" or type(api.load) ~= "function" or type(api.save) ~= "function"
    or type(api.OtherOptions) ~= "table" or type(api.Dict) ~= "table"
    or not main or type(main.lines) ~= "function" or type(main.writer) ~= "function" or type(main.exists) ~= "function"
    or type(getModStorage) ~= "function" then
    warnOnce("shape", "NOT installed: vanilla PZAPI.ModOptions shape changed; re-check docs/fixes.md")
    return
end
if api[MARKER] then
    return api[MARKER]
end

-- save（ModOptions.lua:264-281）寫得出來的型別與值。原版對 nil 值寫 "nil"（tostring）。
local function isNumber(v)
    return v == "nil" or tonumber(v) ~= nil
end
local VALID = {
    textentry = function() return true end,
    tickbox = function(v) return v == "true" or v == "false" or v == "nil" end,
    slider = isNumber,
    combobox = isNumber,
    keybind = isNumber,
    multipletickbox = function(v)
        return v ~= "" and (string.gsub(v, "%a+ ", function(w)
            if w == "true " or w == "false " or w == "nil " then return "" end
        end)) == ""
    end,
    colorpicker = function(v)
        local r, g, b, a = string.match(v, "^(%S+) (%S+) (%S+) (%S+)$")
        return r ~= nil and isNumber(r) and isNumber(g) and isNumber(b) and isNumber(a)
    end,
}
local TYPES = { "textentry", "tickbox", "multipletickbox", "slider", "combobox", "colorpicker", "keybind" }

-- 從 init 起最左邊的一筆起頭；multipletickbox 起頭比裡面的 tickbox 早，取最左就不會誤切
local function findHeader(line, init)
    local bs, be, bt, bm, bo
    for i = 1, #TYPES do
        local s, e, mod, opt = string.find(line, TYPES[i] .. "|([^|]+)|([^|]+)|", init)
        if s and (bs == nil or s < bs) then
            bs, be, bt, bm, bo = s, e, TYPES[i], mod, opt
        end
    end
    return bs, be, bt, bm, bo
end

-- 一行切成記錄 { text, mod, opt }：不是記錄行回 nil；多筆而有一筆不合法回 false
local function splitRecords(line)
    local s, e, kind, mod, opt = findHeader(line, 1)
    if s ~= 1 then return nil end
    local records = {}
    while s do
        local ns, ne, nkind, nmod, nopt = findHeader(line, e + 1)
        local stop = (ns or #line + 1) - 1
        records[#records + 1] = { text = string.sub(line, s, stop), kind = kind, value = string.sub(line, e + 1, stop), mod = mod, opt = opt }
        s, e, kind, mod, opt = ns, ne, nkind, nmod, nopt
    end
    if #records > 1 then
        for i = 1, #records do
            if not VALID[records[i].kind](records[i].value) then
                -- 自由文字裡的類似表頭不是可拆出的記錄，保留原行。
                if records[1].kind == "textentry" then
                    return { { text = line, mod = records[1].mod, opt = records[1].opt } }
                end
                return false
            end
        end
    end
    return records
end

-- Java 讀取中斷時 MethodCaller 只記錄例外，零回傳；正常 EOF 才回一個 nil。
local function checkedLine(...)
    if select("#", ...) == 0 then return false end
    return ...
end

-- false＝確認缺檔，nil＝讀取失敗；不能先建空檔，否則會遮住舊根的備份。
local function readLines(reader)
    if not reader then return nil end
    local lines = {}
    local ok, result = pcall(function()
        while true do
            local line = checkedLine(reader:readLine())
            if line == false then return nil end
            if line == nil then return lines end
            lines[#lines + 1] = line
        end
    end)
    reader:close()
    if ok then return result end
end

local function readMain()
    local exists = main:exists()
    if not exists then return exists end
    local list = main:lines()
    if not list then return nil end
    -- GameFile.lines 會吞 IOException 並回傳已讀前綴。兩次不同就不能拿它覆蓋主檔或備份。
    local check = main:lines()
    local size = list:size()
    if not check or not size or check:size() ~= size then return nil end
    local lines = {}
    for i = 0, size - 1 do
        local line = list:get(i)
        if not line or check:get(i) ~= line then return nil end
        lines[i + 1] = line
    end
    return lines
end

local function readStored(name)
    local storage = getModStorage()
    local exists = storage:exists(name)
    if not exists then return exists end
    return readLines(storage:reader(name))
end

local function readBackup()
    return readStored(BACKUP)
end

local function readDamaged()
    return readStored(DAMAGED)
end

local function mainWriter()
    return main:writer()
end

local function backupWriter()
    return getModStorage():writer(BACKUP)
end

local function damagedWriter()
    return getModStorage():writer(DAMAGED)
end

local function sameLines(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i] ~= b[i] then return false end
    end
    return true
end

-- writer 一開就截斷。未開成回 nil，不二次開檔；已開但未驗過才回 false 嘗試回復。
local function writeVerified(open, read, lines)
    local writer = open()
    if not writer then return nil end
    local ok = pcall(function()
        for i = 1, #lines do writer:write(lines[i] .. "\r\n") end
    end)
    local closed = pcall(function() writer:close() end)
    if not ok or not closed then return false end
    local got, back = pcall(read)
    return got and back ~= nil and back ~= false and sameLines(back, lines)
end

local function rewrite(open, read, lines, previous, name)
    local result = writeVerified(open, read, lines)
    if result then return true end
    local restored = result == false and previous and writeVerified(open, read, previous)
    warnOnce(name, name .. " rewrite not verified; " .. (restored and "previous lines verified" or "no verified rollback"))
    return false
end

-- 一行剛好一筆、值合法才回 MOD ID。usable＝另外排除現在套不上的行；那種行格式合法，不算檔案壞掉。
local function lineMod(line, usable)
    local s, e, kind, mod, opt = findHeader(line, 1)
    if usable and kind ~= "combobox" and api.Dict[mod] then
        -- 原版照舊行的型別寫欄位：複選寫 values[i].value 會拋錯，其他會把布林塞進滑桿。
        -- combobox 例外：只寫 .selected，MOD 靠它把舊選單遷移成滑桿。
        local current = api.Dict[mod].dict[opt]
        if current and current.type ~= kind then return nil end
    end
    if s == 1 and not findHeader(line, e + 1) and VALID[kind](string.sub(line, e + 1)) then return mod end
end

-- false＝沒有備份，nil＝讀不準。第二個值＝確定壞掉（空檔或有壞行），第一個值是它的原文。
local function checkedBackup()
    local lines = readBackup()
    if not lines then return lines, false end
    -- 提早 EOF 看起來像空檔、斷在行中間，或一份比較短的好檔。
    local again = readBackup()
    if not again or not sameLines(again, lines) then return nil, false end
    local damaged = #lines == 0
    for i = 1, #lines do
        if not lineMod(lines[i], false) then damaged = true end
    end
    return lines, damaged
end

-- nil＝尚未成功 load 或備份不可用。預修復與 pristine save 都不拿預設值刷新備份。
-- backupDamaged＝backupLines 是壞檔的原文，重建前要先另存。
local backupLines, backupDamaged
-- expected、tail＝這次 save 該有的行數與最後一行；load 之後兩個都傳 nil。
local function refreshBackup(lines, expected, tail)
    if not lines then return end
    local keep, count, last = {}, 0, nil
    for i = 1, #lines do
        local line = lines[i]
        if line ~= "" then
            count = count + 1
            last = line
            if lineMod(line, true) then
                keep[#keep + 1] = line
            elseif string.find(line, "|", 1, true) then
                warnOnce("invalid", "unrecognised option in " .. FILE .. " left out of the backup")
            end
        end
    end
    -- 行數相符也可能斷在最後一行中間，剩下的值還可能合法（1234 只寫到 12），所以直接比對原文。
    if expected and (count ~= expected or (tail and last ~= string.gsub(tail, "[\r\n]+$", ""))) then
        warnOnce("short", "incomplete save; backup not updated")
        -- 只有這次 save 已知短寫、重讀仍是上一份的嚴格前綴，才能確定補尾不會蓋掉新值。
        if not backupLines or backupDamaged or #keep ~= #lines or #keep == 0 or #keep >= expected
            or #keep >= #backupLines then return end
        for i = 1, #keep do
            if keep[i] ~= backupLines[i] then return end
        end
        local again = readMain()
        if again and sameLines(again, lines) then
            rewrite(mainWriter, readMain, backupLines, lines, FILE)
        end
        return
    end
    if #keep == 0 or (backupLines and sameLines(keep, backupLines)) then return end
    local current = readBackup()
    if current ~= backupLines and not (current and backupLines and sameLines(current, backupLines)) then
        warnOnce("changed", "backup changed or unreadable; not replacing it")
        backupLines = nil
        return
    end
    -- 空檔沒有內容可留，不拿它蓋掉上一次另存的壞檔。
    if backupDamaged and #backupLines > 0 then
        if not rewrite(damagedWriter, readDamaged, backupLines, false, DAMAGED) then
            backupLines = nil
            return
        end
        warnOnce("damaged", "damaged backup saved as Zomboid/mod_storage/minidoracatfixesfor42/" .. DAMAGED
            .. "; starting a new backup from " .. FILE)
    elseif backupDamaged then
        warnOnce("empty", "backup was empty; starting a new backup from " .. FILE)
    end
    if rewrite(backupWriter, readBackup, keep, backupLines, BACKUP) then
        backupLines, backupDamaged = keep, false
    else
        -- 只准在這次工作階段重試自己剛建的空檔；不刪檔，避免舊根重新生效。
        local failed = backupLines == false and readBackup()
        backupLines = failed and #failed == 0 and failed or nil
    end
end

-- 黏行拆成一筆一行；整個 MOD 從檔案不見、備份裡有的，把備份裡它的每一筆接到檔尾。
-- 回傳主檔內容、是否要再 load、備份內容、備份是否壞掉；沒有安全的主檔時不讓呼叫端接著寫。
local function repairFile()
    local original = readMain()
    if original == nil then return nil end
    local lines = original or {}
    local out, glued, present = {}, 0, {}
    for i = 1, #lines do
        local records = splitRecords(lines[i])
        if records == false then
            warnOnce("unsplittable", "glued line " .. i .. " has an unrecognised record; file left unchanged")
            return false
        end
        if records and #records > 1 then
            glued = glued + #records
            for j = 1, #records do out[#out + 1] = records[j].text end
        else
            out[#out + 1] = lines[i]
        end
        if records then
            for j = 1, #records do present[records[j].mod] = true end
        end
    end
    local ok, previous, damaged = pcall(checkedBackup)
    if not ok or previous == nil then
        warnOnce("broken", "backup could not be read reliably; not restoring or replacing it")
        previous, damaged = nil, false
    end
    local backup, restored, mods, counted = previous or {}, 0, 0, {}
    for i = 1, #backup do
        local mod = lineMod(backup[i], true)
        if mod and not present[mod] then
            out[#out + 1] = backup[i]
            restored = restored + 1
            if not counted[mod] then
                counted[mod] = true
                mods = mods + 1
            end
        end
    end
    if glued == 0 and restored == 0 then return lines, false, previous, damaged end
    if not rewrite(mainWriter, readMain, out, original, FILE) then return nil end
    if glued > 0 then warnOnce("repaired", "split " .. glued .. " glued records into one per line") end
    if restored > 0 then
        warnOnce("restored", "restored " .. restored .. " records of " .. mods .. " mod(s) missing from "
            .. FILE .. " (backup " .. BACKUP .. ")")
    end
    return out, true, previous, damaged
end

-- save 要寫的 OtherOptions 複本：每行補行尾、空行不寫（原版寫空字串本來就沒有輸出）；
-- 還沒 load 過就接上檔案裡沒註冊的行
local function linesToWrite(other, pristine)
    local out, seen = {}, {}
    for _, line in ipairs(other) do
        if line ~= "" then
            if type(line) == "string" and string.sub(line, -1) ~= "\n" then
                line = line .. "\r\n"
            end
            out[#out + 1] = line
            seen[line] = true
        end
    end
    if other ~= pristine then return out end
    local lines = readMain()
    if lines == nil then return nil end
    if lines == false then return out end
    local dict = PZAPI.ModOptions.Dict
    for i = 1, #lines do
        local records = splitRecords(lines[i])
        if records == false then return nil end
        if not records then records = { { text = lines[i] } } end
        for j = 1, #records do
            local r = records[j]
            local registered = r.mod and dict[r.mod] ~= nil and dict[r.mod].dict[r.opt] ~= nil
            local text = r.text .. "\r\n"
            if r.text ~= "" and not registered and not seen[text] then
                out[#out + 1] = text
                seen[text] = true
            end
        end
    end
    return out
end

local originalLoad = api.load
local originalSave = api.save
local pristine = api.OtherOptions

local unsafe = false
local function prepare()
    local ok, lines, repaired, previous, damaged = pcall(repairFile)
    if not ok or not lines then
        warnOnce("loadError", "repair failed (" .. tostring(lines) .. "); file not safe to overwrite")
        return false
    end
    return true, lines, repaired, previous, damaged
end

-- 原版 save 替一個已登記選項寫的那一行，寫法照抄；其他 MOD 自訂的型別原版不寫值。
local function optionLine(modID, opt)
    local value = ""
    if opt.type == "textentry" or opt.type == "tickbox" or opt.type == "slider" then
        value = tostring(opt.value)
    elseif opt.type == "multipletickbox" then
        for _, item in ipairs(opt.values) do value = value .. tostring(item.value) .. " " end
    elseif opt.type == "combobox" then
        value = tostring(opt.selected)
    elseif opt.type == "colorpicker" then
        local c = opt.color
        value = tostring(c.r) .. " " .. tostring(c.g) .. " " .. tostring(c.b) .. " " .. tostring(c.a)
    elseif opt.type == "keybind" then
        value = tostring(tonumber(opt.key))
    end
    return opt.type .. "|" .. modID .. "|" .. opt.id .. "|" .. value
end

local function updateBackup(lines, other)
    local ok, err = pcall(function()
        local expected, tail, lastID, lastOpt
        if other then
            -- 原版 writer 可能只寫了合法的前幾行就靜默失敗。
            expected = #other
            for _, options in ipairs(api.Data) do
                for _, opt in ipairs(options.data) do
                    if opt.getValue ~= nil then
                        expected = expected + 1
                        lastID, lastOpt = options.modOptionsID, opt
                    end
                end
            end
            tail = other[#other] or (lastOpt and optionLine(lastID, lastOpt))
            lines = readMain()
        end
        refreshBackup(lines, expected, tail)
    end)
    if not ok then
        backupLines = nil
        warnOnce("backupError", "backup not updated (" .. tostring(err) .. ")")
    end
end

-- 原版這一次也可能只讀到前綴。只查未登記行的尾端：中間舊行可能已被其他 MOD 遷移移除。
-- gone：第一次檢查就不見的「已載入 MOD 的舊選項」行號。重載後仍不見的這些行視為該 MOD 的遷移刪掉
-- （EquipmentUI 會刪自己的舊鍵），否則它剛好是最後一筆時，每次 load 都判漏讀、永遠不准存。
-- 第一次讀得到、重載才不見的行照樣算漏讀；整個 MOD 都沒登記的行照舊嚴格。
local function loadedTail(lines, gone)
    local other, nextOther, missing, orphans = api.OtherOptions, 1, false, {}
    for i = 1, #lines do
        local line = lines[i]
        if line == other[nextOther] then
            nextOther = nextOther + 1
            missing = false
        elseif line ~= "" then
            local mod, opt = string.match(line, "^[^|]+|([^|]+)|([^|]+)|")
            local owner = api.Dict[mod]
            if owner and not owner.dict[opt] then orphans[i] = true end
            if not owner or (not owner.dict[opt] and not (gone and gone[i])) then missing = true end
        end
    end
    return not missing, orphans
end

api.load = function(self, ...)
    backupLines = nil
    unsafe = true
    originalLoad(self, ...)
    local ready, lines, repaired, previous, damaged = prepare()
    if not ready then return end
    if repaired then originalLoad(self, ...) end
    local ok, complete, gone = pcall(loadedTail, lines, false)
    if ok and not complete then
        originalLoad(self, ...)
        ok, complete = pcall(loadedTail, lines, gone)
    end
    if not ok or not complete then
        warnOnce("incomplete", "could not confirm all other options loaded; save disabled until a successful load")
        return
    end
    unsafe = false
    backupLines, backupDamaged = previous, damaged
    if backupLines ~= nil then updateBackup(lines, nil) end
end

api.save = function(self, ...)
    local target = PZAPI.ModOptions
    local other = target.OtherOptions
    local ok, lines = pcall(linesToWrite, other, pristine)
    if unsafe or not ok or not lines then
        warnOnce("saveError", "could not prepare other lines; save skipped to preserve " .. FILE)
        return
    end
    target.OtherOptions = lines
    local saved, err = pcall(originalSave, self, ...)
    target.OtherOptions = other
    if not saved then error(err) end
    if backupLines ~= nil then updateBackup(nil, lines) end
end

-- UI protect 補單筆前先救主檔，否則舊備份會蓋掉黏行中較新的值。只回傳是否能重讀，不外洩備份。
api[MARKER] = function()
    local ready, _, _, previous = prepare()
    -- 備份若只是暫時讀不到，UI 先補一筆會讓下一次 load 永久錯過同 MOD 的其餘設定。
    -- 確定壞掉的備份不擋：能救的行上面已經補進主檔，其餘由 UI 自己的備份補。
    return ready and previous ~= nil
end
return api[MARKER]
