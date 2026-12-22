-- MDFX_ModOptionsPersist 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_modoptions_persist.lua [--mutants]
--
-- 照載本機遊戲的原版 client/PZAPI/ModOptions.lua 與 shared/luautils.lua（PZ_HOME 可改安裝目錄），
-- 檔案系統用記憶體 stub：主檔走 GameFile.MOD_OPTIONS、備份走 getModStorage（新根缺檔時讀舊根 legacy/）；
-- writer 只收 ini 等副檔名、寫入在 close 時落盤；reader 照 BufferedReader.readLine（\r\n、\n、\r 都算行尾，
-- 回傳不含行尾）。其他 MOD 用的 getFileReader／getFileWriter 照 42.23 指向它的私檔。
-- 驗證：
--   * 黏行第一筆屬已註冊／未註冊兩種：值套上、檔案改成一筆一行、下次 save 一筆一行（對照組：原版丟值）
--   * save 先於 load：主選單沒有 MOD 選項時不清空；有選項時不改已註冊選項在記憶體裡的值、不重複、可重入
--   * 無黏行：load 不寫檔；只有已註冊行時 load＋save 與原版位元組相同；有未註冊行時只差每行補上 \r\n
--   * EquipmentUI 式 load 包裝（在本補丁內層／外層）照樣用 string.find 找到並移除自己的舊行
--   * 舊 combobox 行 → 同 id 新 slider 的 .selected 遷移訊號照舊（獨立行與黏行）
--   * 切不出合法筆數不改檔；寫入讀回不符時寫回原內容、不再 load
--   * 讀修失敗不截斷主檔；原 save 拋錯照樣外洩且 OtherOptions 還原；形狀不符印 NOT installed；重複載入不疊
--   * 官方先補上 :287 換行（模擬）時，未註冊行之後只多一個空行、不會越存越多
--   * 備份：第一次 load 就建立；原版清空後下次 load 補回整個不見的 MOD（檔案裡還有的 MOD 以檔案為準、改了型別的
--     舊行不復活）；load 過的 save 讓備份跟上；load 前的 save、讀不到檔案、讀檔拋錯都不洗掉備份；寫入被丟就寫回上一份
--   * 備份壞掉（空檔、有壞行）：合法的行先補回主檔，壞檔另存並讀回比對，再從主檔重建；讀不準、存檔短寫照舊停手；
--     每次開檔截斷與每次寫完都當成當機重開一次，主檔不變少、下次清空救得回來
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local PZ_HOME = os.getenv("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"
local VANILLA = PZ_HOME .. "/media/lua/"
local FIX = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_ModOptionsPersist.lua"

local realPrint = print

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = { fix = readFile(FIX) }
local VANILLA_MODOPTIONS = readFile(VANILLA .. "client/PZAPI/ModOptions.lua")
assert(VANILLA_MODOPTIONS:find("GameFile.MOD_OPTIONS", 1, true), "vanilla ModOptions.lua does not use GameFile.MOD_OPTIONS (need 42.23+)")
local MAIN, PRIVATE = "ModOptions.ini", "private/ModOptions.ini"
local VANILLA_LUAUTILS = readFile(VANILLA .. "shared/luautils.lua")
-- 官方若在 :287 補上換行（可退場條件之一）的模擬版
local VANILLA_FIXED, nFixed = VANILLA_MODOPTIONS:gsub("fileOutput:write%(line%)", 'fileOutput:write(line .. "\\r\\n")')
assert(nFixed == 1, "vanilla :287 write(line) not found exactly once")

-- ── 假環境 ────────────────────────────────────────────────────────
local disk, io_stats, prints, fault
local dropNextWrite = false
local dropWrite = {} -- 檔名 → 下一次寫入這個檔時靜默丟掉
local ALLOWED = { ini = true, cfg = true, txt = true, log = true, json = true }

local fileExists
local function resetEnv()
    disk, prints, fault = {}, {}, {}
    GameFile, getModStorage, iter = nil, nil, nil
    fileExists = function(name)
        if fault.exists == name then return nil end
        return disk[name] ~= nil
    end
    io_stats = { reads = 0, writes = 0, byName = {} }
    dropNextWrite = false
    dropWrite = {}
    getText = function(s) return s end
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
        prints[#prints + 1] = table.concat(parts, " ")
    end
    local function writer(name, create, append)
        if not ALLOWED[name:match("%.(%w+)$") or ""] then return nil end
        if fault.open == name then
            fault.open = nil
            return nil
        end
        if fault.throwOpen == name then error("writer unavailable") end
        io_stats.writes = io_stats.writes + 1
        io_stats.byName[name] = (io_stats.byName[name] or 0) + 1
        local drop = dropNextWrite or dropWrite[name] == true
        local prefix = fault.prefix == name
        if prefix then fault.prefix = nil end
        dropNextWrite = false
        dropWrite[name] = nil
        local cut = fault.cut == name -- 寫到最後少幾個字（磁碟滿）
        if cut then fault.cut = nil end
        local function snapshot(at)
            if not io_stats.snapshots then return end
            local copy = {}
            for k, v in pairs(disk) do copy[k] = v end
            io_stats.snapshots[#io_stats.snapshots + 1] = { at = name .. " " .. at, disk = copy }
        end
        local buf = append and (disk[name] or "") or ""
        disk[name] = buf -- FileOutputStream(append=false) 一開就截斷
        snapshot("open")
        return {
            write = function(_, s)
                if fault.write == name then fault.write = nil; error("interrupted") end
                if not drop and fault.drop ~= name and (not prefix or buf == "") then buf = buf .. s end
            end,
            close = function()
                disk[name] = cut and buf:sub(1, -5) or buf
                snapshot("close")
            end,
        }
    end
    local function reader(name, create)
        io_stats.reads = io_stats.reads + 1
        if fault.read == name and (not fault.nth or fault.nth == io_stats.reads) then
            if fault.throw then error("disk gone") end
            return nil
        end
        local data = disk[name]
        if data == nil then
            if not create then return nil end
            data = ""
            disk[name] = data
        end
        if fault.shortRead == name then -- 這一次提早回 EOF，下一次就正常
            fault.shortRead = nil
            data = data:sub(1, fault.shortBytes)
        end
        local pos = 1
        return {
            readLine = function()
                if pos > 1 and fault.interrupt == name then return end
                if pos > #data then return nil end
                local s = data:find("[\r\n]", pos)
                local line
                if not s then
                    line = data:sub(pos); pos = #data + 1
                else
                    line = data:sub(pos, s - 1)
                    pos = (data:sub(s, s + 1) == "\r\n") and s + 2 or s + 1
                end
                return line
            end,
            close = function() end,
        }
    end
    do
        local storage = {}
        local function source(name)
            if disk[name] ~= nil then return name end
            return "legacy/" .. name
        end
        function storage:reader(name) return reader(source(name), false) end
        function storage:exists(name) return fileExists(source(name)) end
        function storage:writer(name) return writer(name, true, false) end
        getModStorage = function() return storage end
        GameFile = { MOD_OPTIONS = {
            exists = function() return fileExists(MAIN) end,
            writer = function() return writer(MAIN, true, false) end,
            lines = function()
                local r = reader(MAIN, false)
                if not r and disk[MAIN] ~= nil then return nil end
                local list = {}
                if r then
                    for line in r.readLine do
                        if fault.partial == #list then fault.partial = nil; break end
                        list[#list + 1] = line
                    end
                end
                return { size = function() return #list end, get = function(_, i) return list[i + 1] end }
            end,
        } }
        iter = function(list)
            return function(_, i)
                if i == 1 and fault.shortLoad == "second" then
                    fault.shortLoad = "once" -- 這次讀完整，下一次原版 load 才短讀
                elseif i == 1 and fault.shortLoad then
                    if fault.shortLoad == "once" then fault.shortLoad = nil end
                    return
                end
                if i < list:size() then return i + 1, list:get(i) end
            end, list, 0
        end
        -- 舊 API 的同名檔優先讀私檔；EquipmentUI 無私檔時仍可讀到舊根。
        getFileReader = function(name, create)
            io_stats.legacy = true
            if name == MAIN and disk[PRIVATE] ~= nil then return reader(PRIVATE, create) end
            return reader(name, create)
        end
        getFileWriter = function(name, create, append)
            io_stats.legacy = true
            return writer(name == MAIN and PRIVATE or name, create, append)
        end
    end
    luautils = {}
    assert(load(VANILLA_LUAUTILS, "=luautils.lua"))()
end

local function freshVanilla(src)
    PZAPI = nil
    assert(load(src or VANILLA_MODOPTIONS, "=ModOptions.lua"))()
end

local function printCount(needle)
    local n = 0
    for i = 1, #prints do
        if prints[i]:find(needle, 1, true) then n = n + 1 end
    end
    return n
end

local function lines(s)
    local out = {}
    for l in (s or ""):gmatch("([^\r\n]*)\r\n") do out[#out + 1] = l end
    return out
end

local function hasLine(s, line)
    return (s or ""):find("\r\n" .. line .. "\r\n", 1, true) ~= nil or (s or ""):sub(1, #line + 2) == line .. "\r\n"
end

-- ── 註冊用的 MOD 選項 ──────────────────────────────────────────────
local function regAD()
    local o = PZAPI.ModOptions:create("MinidoracatAutoDrive", "AD")
    o:addTickBox("VoiceEnabled", "x", true)
    local c = o:addComboBox("VoiceLanguage", "x")
    c:addItem("a", true); c:addItem("b"); c:addItem("c")
    o:addSlider("VoiceVolume", "x", 0, 100, 1, 70)
    return o
end

local function regOther()
    local o = PZAPI.ModOptions:create("OtherMod", "Other")
    o:addTickBox("o1", "x", false)
    local m = o:addMultipleTickBox("m", "x")
    m:addTickBox("a", false); m:addTickBox("b", false)
    o:addColorPicker("col", "x", 1, 1, 1, 1)
    o:addTextEntry("t", "x", "default")
    o:addKeyBind("k", "x", 10)
    o:addSlider("s", "x", 0, 1, 0.0001, 0.5)
    return o
end

local function regMiniMap()
    local o = PZAPI.ModOptions:create("MinidoracatMiniMap", "MM")
    o:addSlider("ZombieDotSize", "x", 1, 8, 1, 3)
    return o
end

-- EquipmentUI 3780682550 的 load 包裝與 migrateLegacyScale（EquipmentUI/ModOptions.lua:125-173）照抄
local function installEquipmentUI()
    local MOD_ID, SCALE_KEY, LEGACY = "EquipmentUI_B42", "EQUIPMENT_UI_SCALE", "EQUIPMENT_UI_SCALE_INDEX"
    local o = PZAPI.ModOptions:create(MOD_ID, "EUI")
    local dd = o:addComboBox(SCALE_KEY, "x")
    for i = 1, 15 do dd:addItem(tostring(i), i == 3) end
    local function readSavedValue(optionId)
        local reader = getFileReader("ModOptions.ini", true)
        if not reader then return nil end
        local value = nil
        while true do
            local line = reader:readLine()
            if line == nil then break end
            local parts = luautils.split(line, "|")
            if parts[2] == MOD_ID and parts[3] == optionId then value = tonumber(parts[4]) end
        end
        reader:close()
        return value
    end
    local state = { migrated = 0 }
    local function migrateLegacyScale()
        if readSavedValue(SCALE_KEY) then return end
        local legacyIndex = readSavedValue(LEGACY)
        if not legacyIndex then return end
        dd:setValue(math.floor((legacyIndex * 0.5 - 0.5) / 0.25 + 0.5) + 1)
        state.migrated = state.migrated + 1
        for i = #PZAPI.ModOptions.OtherOptions, 1, -1 do
            if string.find(PZAPI.ModOptions.OtherOptions[i], "|" .. MOD_ID .. "|" .. LEGACY .. "|", 1, true) then
                table.remove(PZAPI.ModOptions.OtherOptions, i)
            end
        end
    end
    local og_load = PZAPI.ModOptions.load
    function PZAPI.ModOptions:load()
        og_load(self)
        pcall(migrateLegacyScale)
    end
    state.dd = dd
    return state
end

-- ── 測試套件（--mutants 以突變後的原始碼重跑同一套）──────────────────
local function runSuite(srcs, quiet)
    local checks, failures = 0, 0
    local function check(label, cond, detail)
        checks = checks + 1
        if cond then
            if not quiet then realPrint("  PASS  " .. label) end
        else
            failures = failures + 1
            if not quiet then realPrint("  FAIL  " .. label .. (detail and ("  — " .. tostring(detail)) or "")) end
        end
    end
    local function section(title)
        if not quiet then realPrint(title) end
    end
    local function loadFix()
        return assert(load(srcs.fix, "=MDFX_ModOptionsPersist.lua"))()
    end
    -- 新 Lua 環境（ResetLua）：原版檔重建 PZAPI，before 在本補丁之前載入，after 在之後
    local function session(withFix, before, after, vanillaSrc)
        freshVanilla(vanillaSrc)
        local r = {}
        if before then r.before = before() end
        if withFix then loadFix() end
        if after then r.after = after() end
        return r
    end

    local GLUED_REG_FIRST = "tickbox|MinidoracatAutoDrive|VoiceEnabled|false"
        .. "multipletickbox|OtherMod|m|true false "
        .. "combobox|MinidoracatAutoDrive|VoiceLanguage|3"
        .. "colorpicker|OtherMod|col|0.8 0.7 0.3 1"
        .. "slider|OtherMod|s|1.0E-4"
        .. "textentry|OtherMod|t|hello world"
        .. "keybind|OtherMod|k|57"
        .. "slider|MinidoracatAutoDrive|VoiceVolume|30"
        .. "tickbox|GoneMod|g|true"
    local GLUED_OTHER_FIRST = "tickbox|GoneMod|g|true"
        .. "tickbox|MinidoracatAutoDrive|VoiceEnabled|false"
        .. "combobox|MinidoracatAutoDrive|VoiceLanguage|3"
        .. "slider|MinidoracatAutoDrive|VoiceVolume|30"
    local AD_LINES = { "tickbox|MinidoracatAutoDrive|VoiceEnabled|false",
        "combobox|MinidoracatAutoDrive|VoiceLanguage|3", "slider|MinidoracatAutoDrive|VoiceVolume|30" }

    local function adValues(o)
        return o:getOption("VoiceEnabled"):getValue(), o:getOption("VoiceLanguage"):getValue(),
            o:getOption("VoiceVolume"):getValue()
    end

    -- 1 黏行，第一筆屬已註冊選項
    section("[1] 黏行第一筆屬已註冊選項（AutoDrive 註冊、OtherMod 沒註冊）")
    resetEnv()
    disk["ModOptions.ini"] = "tickbox|Keep|k|true\r\n" .. GLUED_REG_FIRST
    session(false)
    local ctl = regAD()
    PZAPI.ModOptions:load()
    local e0, l0 = adValues(ctl)
    check("1 對照組：原版整行丟掉，AutoDrive 值留在預設", e0 == true and l0 == 1)
    PZAPI.ModOptions:save()
    check("1 對照組：原版 save 後 GoneMod 那筆永久消失", not disk["ModOptions.ini"]:find("GoneMod", 1, true))

    resetEnv()
    disk["ModOptions.ini"] = "tickbox|Keep|k|true\r\n" .. GLUED_REG_FIRST
    session(true)
    local ad = regAD()
    PZAPI.ModOptions:load()
    local e1, l1, v1 = adValues(ad)
    check("1 修正：AutoDrive 三個值都套上", e1 == false and l1 == 3 and v1 == 30, tostring(e1) .. "/" .. tostring(l1) .. "/" .. tostring(v1))
    local f1 = disk["ModOptions.ini"]
    check("1 修正：檔案改成一筆一行（10 行、每行一筆）", #lines(f1) == 10 and lines(f1)[2] == AD_LINES[1]
        and lines(f1)[3] == "multipletickbox|OtherMod|m|true false " and lines(f1)[5] == "colorpicker|OtherMod|col|0.8 0.7 0.3 1"
        and lines(f1)[6] == "slider|OtherMod|s|1.0E-4" and lines(f1)[10] == "tickbox|GoneMod|g|true", f1)
    check("1 修正：OtherOptions 是逐筆原文（不帶行尾）", #PZAPI.ModOptions.OtherOptions == 7
        and PZAPI.ModOptions.OtherOptions[1] == "tickbox|Keep|k|true"
        and PZAPI.ModOptions.OtherOptions[2] == "multipletickbox|OtherMod|m|true false ")
    check("1 修正：印一行 split 診斷", printCount("MDFX_ModOptionsPersist split 9 glued records") == 1, prints[1])
    PZAPI.ModOptions:save()
    local s1 = disk["ModOptions.ini"]
    check("1 修正：save 後每筆一行、GoneMod 還在", #lines(s1) == 10 and s1:sub(-2) == "\r\n" and hasLine(s1, "tickbox|GoneMod|g|true")
        and hasLine(s1, "keybind|OtherMod|k|57"), s1)
    check("1 修正：save 後 OtherOptions 還是同一張表、內容沒帶行尾", PZAPI.ModOptions.OtherOptions[1] == "tickbox|Keep|k|true")
    session(true)
    local other = regOther()
    PZAPI.ModOptions:load()
    check("1 修正：之後只有 OtherMod 的場次，五種型別的值都套上",
        other:getOption("m").values[1].value == true and other:getOption("m").values[2].value == false
        and other:getOption("col").color.g == 0.7 and other:getOption("s").value == 0.0001
        and other:getOption("t").value == "hello world" and other:getOption("k").key == 57)
    PZAPI.ModOptions:save()
    session(true)
    local ad1b = regAD()
    PZAPI.ModOptions:load()
    local e1b, l1b = adValues(ad1b)
    check("1 修正：再回到 AutoDrive 場次值仍在", e1b == false and l1b == 3)

    -- 2 黏行，第一筆屬未註冊選項
    section("[2] 黏行第一筆屬未註冊選項")
    resetEnv()
    disk["ModOptions.ini"] = GLUED_OTHER_FIRST
    session(false)
    local ctl2 = regAD()
    PZAPI.ModOptions:load()
    local e2c = adValues(ctl2)
    check("2 對照組：原版整行進 OtherOptions，值套不到", e2c == true and #PZAPI.ModOptions.OtherOptions == 1)

    resetEnv()
    disk["ModOptions.ini"] = GLUED_OTHER_FIRST
    session(true)
    local ad2 = regAD()
    PZAPI.ModOptions:load()
    local e2, l2, v2 = adValues(ad2)
    check("2 修正：值套上", e2 == false and l2 == 3 and v2 == 30)
    check("2 修正：OtherOptions 只剩 GoneMod 一筆", #PZAPI.ModOptions.OtherOptions == 1 and PZAPI.ModOptions.OtherOptions[1] == "tickbox|GoneMod|g|true")
    ad2:getOption("VoiceVolume"):setValue(55)
    PZAPI.ModOptions:save()
    check("2 修正：save 一筆一行", disk["ModOptions.ini"] == "tickbox|MinidoracatAutoDrive|VoiceEnabled|false\r\n"
        .. "combobox|MinidoracatAutoDrive|VoiceLanguage|3\r\nslider|MinidoracatAutoDrive|VoiceVolume|55\r\n"
        .. "tickbox|GoneMod|g|true\r\n", disk["ModOptions.ini"])

    -- 3 save 先於 load
    section("[3] save 先於 load")
    local BASE = AD_LINES[1] .. "\r\n" .. AD_LINES[2] .. "\r\n" .. AD_LINES[3] .. "\r\ntickbox|Keep|k|true\r\n"
        .. "tickbox|GoneMod|g|truetickbox|Gone2|h|false"
    resetEnv()
    disk["ModOptions.ini"] = BASE
    session(false)
    PZAPI.ModOptions:save()
    check("3 對照組：主選單沒有 MOD 選項時按套用，原版清空檔案", disk["ModOptions.ini"] == "")

    resetEnv()
    disk["ModOptions.ini"] = BASE
    session(true)
    PZAPI.ModOptions:save()
    local s3 = disk["ModOptions.ini"]
    check("3 修正：沒有 MOD 選項時按套用，每一筆都留下且一筆一行",
        s3 == table.concat(AD_LINES, "\r\n") .. "\r\ntickbox|Keep|k|true\r\ntickbox|GoneMod|g|true\r\ntickbox|Gone2|h|false\r\n", s3)
    PZAPI.ModOptions:save()
    check("3 修正：再按一次套用位元組不變（不重複）", disk["ModOptions.ini"] == s3)
    check("3 修正：OtherOptions 仍是原表、仍是空的", #PZAPI.ModOptions.OtherOptions == 0)

    resetEnv()
    disk["ModOptions.ini"] = BASE .. "\r\ntickbox|Keep|k|true\r\n"
    session(true)
    local ad3 = regAD()
    ad3:getOption("VoiceEnabled"):setValue(true) -- 主 MOD 遷移式：程式設值後直接 save，沒有 load
    PZAPI.ModOptions:save()
    local s3b = disk["ModOptions.ini"]
    check("3 修正：已註冊選項寫記憶體裡的值、檔案舊值不重複寫回",
        s3b == "tickbox|MinidoracatAutoDrive|VoiceEnabled|true\r\ncombobox|MinidoracatAutoDrive|VoiceLanguage|1\r\n"
        .. "slider|MinidoracatAutoDrive|VoiceVolume|70\r\ntickbox|Keep|k|true\r\ntickbox|GoneMod|g|true\r\ntickbox|Gone2|h|false\r\n", s3b)
    check("3 修正：記憶體裡的值沒被改", ad3:getOption("VoiceEnabled"):getValue() == true and ad3:getOption("VoiceLanguage"):getValue() == 1)
    session(true)
    local ad3c = regAD()
    PZAPI.ModOptions:load()
    check("3 修正：下一場 load 讀到程式設的值", ad3c:getOption("VoiceEnabled"):getValue() == true)

    -- 4 無黏行
    section("[4] 無黏行：與原版位元組相同")
    local CLEAN = table.concat(AD_LINES, "\r\n") .. "\r\n"
    resetEnv()
    disk["ModOptions.ini"] = CLEAN
    session(false); regAD(); PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
    local vanillaOut = disk["ModOptions.ini"]
    resetEnv()
    disk["ModOptions.ini"] = CLEAN
    session(true); regAD()
    PZAPI.ModOptions:load()
    check("4 load 不改寫 ModOptions.ini", (io_stats.byName["ModOptions.ini"] or 0) == 0, tostring(io_stats.byName["ModOptions.ini"]))
    PZAPI.ModOptions:save()
    check("4 只有已註冊行：load＋save 與原版位元組相同", disk["ModOptions.ini"] == vanillaOut)
    check("4 沒有診斷", #prints == 0, prints[1])

    local MIXED = CLEAN .. "tickbox|GoneMod|g|true\r\ntickbox|Gone2|h|false"
    resetEnv()
    disk["ModOptions.ini"] = MIXED
    session(false); regAD(); PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
    local vanillaMixed = disk["ModOptions.ini"]
    resetEnv()
    disk["ModOptions.ini"] = MIXED
    session(true); regAD(); PZAPI.ModOptions:load()
    check("4 單筆行（含結尾沒換行）不算黏行，load 不改寫 ModOptions.ini",
        (io_stats.byName["ModOptions.ini"] or 0) == 0 and disk["ModOptions.ini"] == MIXED)
    PZAPI.ModOptions:save()
    check("4 有未註冊行：只差每行補上 \\r\\n", vanillaMixed == CLEAN .. "tickbox|GoneMod|g|truetickbox|Gone2|h|false"
        and disk["ModOptions.ini"] == CLEAN .. "tickbox|GoneMod|g|true\r\ntickbox|Gone2|h|false\r\n", disk["ModOptions.ini"])

    -- 5 EquipmentUI 式包裝
    local LEGACY_LINE = "combobox|EquipmentUI_B42|EQUIPMENT_UI_SCALE_INDEX|4"
    for _, order in ipairs({ "inner", "outer" }) do
        section("[5] EquipmentUI 的 load 包裝在本補丁" .. (order == "inner" and "內層（先載入）" or "外層（後載入）"))
        -- "tail"：舊行是最後一筆未登記行，內層包裝刪掉後不能被當成原版漏讀而鎖住存檔
        for _, glued in ipairs({ false, true, "tail" }) do
            local tag = "5 " .. order .. (glued == "tail" and " 舊行在檔尾" or glued and " 黏行" or " 獨立行")
            resetEnv()
            disk["ModOptions.ini"] = glued == "tail" and ("tickbox|GoneMod|g|true\r\n" .. LEGACY_LINE .. "\r\n")
                or glued and (AD_LINES[1] .. LEGACY_LINE .. "tickbox|GoneMod|g|true")
                or (LEGACY_LINE .. "\r\ntickbox|GoneMod|g|true\r\n")
            local r = session(true, order == "inner" and installEquipmentUI or nil, order == "outer" and installEquipmentUI or nil)
            local eui = r.before or r.after
            regAD()
            PZAPI.ModOptions:load()
            local found = false
            for _, l in ipairs(PZAPI.ModOptions.OtherOptions) do
                if l:find("EQUIPMENT_UI_SCALE_INDEX", 1, true) then found = true end
            end
            check(tag .. "：舊行轉換並從 OtherOptions 移除", eui.migrated >= 1 and eui.dd:getValue() == 7 and not found,
                eui.migrated .. "/" .. tostring(eui.dd:getValue()))
            PZAPI.ModOptions:save()
            local s5 = disk["ModOptions.ini"]
            check(tag .. "：save 後舊行消失、新值寫入、其他行一筆一行",
                not s5:find("EQUIPMENT_UI_SCALE_INDEX", 1, true) and hasLine(s5, "combobox|EquipmentUI_B42|EQUIPMENT_UI_SCALE|7")
                and hasLine(s5, "tickbox|GoneMod|g|true"), s5)
        end
    end
    -- 第一次讀到的已載入 MOD 舊選項（A.late），重載那次才短讀不見，不能當成遷移刪除
    resetEnv()
    local mixed5 = "tickbox|A|a|true\r\ntickbox|A|late|true\r\n" .. LEGACY_LINE .. "\r\n"
    local bk5 = "ModOptions_MDFX_backup.ini"
    disk[MAIN], disk[bk5] = mixed5, mixed5
    session(true, installEquipmentUI, nil)
    PZAPI.ModOptions:create("A", "A"):addTickBox("a", "a", false)
    fault.shortLoad = "second"
    PZAPI.ModOptions:load()
    PZAPI.ModOptions:save()
    check("5 重載那次才短讀，不放行第一次讀到的舊選項", disk[MAIN] == mixed5 and disk[bk5] == mixed5
        and printCount("could not confirm all other options loaded") == 1, disk[MAIN])

    -- 6 combobox → slider 的 .selected 訊號
    section("[6] 舊 combobox 行 → 新 slider 的 .selected 遷移訊號")
    for _, glued in ipairs({ false, true }) do
        resetEnv()
        disk["ModOptions.ini"] = glued and ("tickbox|GoneMod|g|truecombobox|MinidoracatMiniMap|ZombieDotSize|3")
            or "combobox|MinidoracatMiniMap|ZombieDotSize|3\r\n"
        session(true)
        local mm = regMiniMap()
        PZAPI.ModOptions:load()
        check("6 " .. (glued and "黏行" or "獨立行") .. "：.selected == 3、slider 值不動",
            mm:getOption("ZombieDotSize").selected == 3 and mm:getOption("ZombieDotSize").value == 3)
    end

    -- 7 切不出合法筆數
    section("[7] 切不出合法筆數就不改檔")
    local BAD = "tickbox|GoneMod|g|truetickbox|MinidoracatAutoDrive|VoiceEnabled|maybe"
    resetEnv()
    disk["ModOptions.ini"] = BAD
    session(true); local ad7 = regAD()
    PZAPI.ModOptions:load()
    check("7 檔案不動、值照原版", io_stats.writes == 0 and disk["ModOptions.ini"] == BAD and ad7:getOption("VoiceEnabled"):getValue() == true)
    check("7 印一行診斷", printCount("glued line 1 has an unrecognised record; file left unchanged") == 1, prints[1])
    PZAPI.ModOptions:load()
    check("7 診斷一 session 一次", printCount("unrecognised record") == 1)
    local MULTI_BAD = "multipletickbox|GoneMod|m|true falsetickbox|Gone2|h|true"
    resetEnv()
    disk["ModOptions.ini"] = MULTI_BAD
    session(true); regAD(); PZAPI.ModOptions:load()
    check("7 multipletickbox 值少了結尾空格也算不合法", io_stats.writes == 0 and disk["ModOptions.ini"] == MULTI_BAD)

    -- 8 寫入讀回不符
    section("[8] 寫入讀回不符（主檔 writer 靜默丟寫）")
    resetEnv()
    disk["ModOptions.ini"] = GLUED_OTHER_FIRST
    session(true); local ad8 = regAD()
    dropNextWrite = true
    PZAPI.ModOptions:load()
    check("8 寫回原內容（逐行相同）", #lines(disk["ModOptions.ini"]) == 1 and lines(disk["ModOptions.ini"])[1] == GLUED_OTHER_FIRST, disk["ModOptions.ini"])
    check("8 沒有第二次 load：值照原版", ad8:getOption("VoiceEnabled"):getValue() == true)
    check("8 印 not verified 診斷", printCount("ModOptions.ini rewrite not verified; previous lines verified") == 1, prints[1])

    -- 9 例外與退回
    section("[9] 出錯保留原檔、不吞原 save 的錯誤")
    resetEnv()
    disk["ModOptions.ini"] = GLUED_OTHER_FIRST
    session(true); local ad9 = regAD()
    fault = { read = MAIN, nth = 2, throw = true }
    local ok9 = pcall(PZAPI.ModOptions.load, PZAPI.ModOptions)
    check("9 修補讀檔拋錯：load 不外洩、值照原版", ok9 and ad9:getOption("VoiceEnabled"):getValue() == true)
    check("9 修補讀檔拋錯：印 repair failed", printCount("repair failed") == 1, prints[1])

    resetEnv()
    disk["ModOptions.ini"] = "tickbox|Broken|x|true\r\n" .. BASE
    session(true)
    PZAPI.ModOptions.Dict.Broken = {} -- 沒有 .dict：準備 OtherOptions 時拋錯
    PZAPI.ModOptions:save()
    check("9 準備 OtherOptions 拋錯：不截斷主檔並印診斷", io_stats.writes == 0 and disk[MAIN] == "tickbox|Broken|x|true\r\n" .. BASE and printCount("save skipped") == 1)

    resetEnv()
    disk["ModOptions.ini"] = CLEAN
    session(true); regAD(); PZAPI.ModOptions:load()
    table.insert(PZAPI.ModOptions.OtherOptions, "tickbox|GoneMod|g|true")
    local before = PZAPI.ModOptions.OtherOptions
    PZAPI.ModOptions.Data[1].data[1].type = "textentry"
    PZAPI.ModOptions.Data[1].data[1].value = setmetatable({}, { __tostring = function() error("boom") end })
    local ok9b, err9b = pcall(PZAPI.ModOptions.save, PZAPI.ModOptions)
    check("9 原 save 拋錯照樣外洩", not ok9b and tostring(err9b):find("boom", 1, true) ~= nil, tostring(err9b))
    check("9 原 save 拋錯後 OtherOptions 換回原表", PZAPI.ModOptions.OtherOptions == before and before[1] == "tickbox|GoneMod|g|true")

    -- 10 安裝
    section("[10] 安裝：形狀檢查、冪等")
    resetEnv()
    freshVanilla()
    PZAPI.ModOptions.save = nil
    local okShape = pcall(loadFix)
    check("10 save 不見：不安裝、印一次 NOT installed", okShape and PZAPI.ModOptions.MDFX_ModOptionsPersist == nil
        and printCount("MDFX_ModOptionsPersist NOT installed: vanilla PZAPI.ModOptions shape changed") == 1, prints[1])
    resetEnv()
    disk["ModOptions.ini"] = CLEAN
    freshVanilla()
    loadFix()
    local wrapped = PZAPI.ModOptions.load
    loadFix()
    regAD()
    PZAPI.ModOptions:load()
    check("10 重複載入不疊包裝", PZAPI.ModOptions.load == wrapped)

    -- 11 官方先補上換行
    section("[11] 官方先補上 :287 的換行、本補丁還沒退場")
    resetEnv()
    disk["ModOptions.ini"] = CLEAN .. "tickbox|GoneMod|g|true"
    local snapshots = {}
    for cycle = 1, 3 do
        session(true, nil, nil, VANILLA_FIXED); regAD()
        PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
        snapshots[cycle] = disk["ModOptions.ini"]
    end
    check("11 未註冊行之後只多一個空行", snapshots[1] == CLEAN .. "tickbox|GoneMod|g|true\r\n\r\n", snapshots[1])
    check("11 再存兩次不會越存越多", snapshots[3] == snapshots[1], snapshots[3])

    -- 12 備份
    local BK = "ModOptions_MDFX_backup.ini"
    local FULL = table.concat(AD_LINES, "\r\n") .. "\r\ntickbox|GoneMod|g|true\r\ntickbox|Gone2|h|false\r\n"
    section("[12] 備份：原版清空後，下次 load 補回")
    resetEnv()
    disk["ModOptions.ini"] = FULL
    session(true); local ad12 = regAD(); PZAPI.ModOptions:load()
    check("12 第一次 load 就建立備份，內容與檔案相同、不改寫檔案",
        disk[BK] == FULL and (io_stats.byName["ModOptions.ini"] or 0) == 0, disk[BK])
    ad12:getOption("VoiceVolume"):setValue(40)
    PZAPI.ModOptions:save()
    check("12 load 過的 save 讓備份跟上", disk[BK] == disk["ModOptions.ini"]
        and hasLine(disk[BK], "slider|MinidoracatAutoDrive|VoiceVolume|40"), disk[BK])
    session(false) -- 主選單：沒有本補丁、沒有 MOD 選項，原版不 load
    PZAPI.ModOptions:save() -- 選項畫面按套用（MainOptions.lua:3766）
    local saved12 = disk[BK]
    check("12 對照組：原版把 ModOptions.ini 清空、備份還在",
        disk["ModOptions.ini"] == "" and hasLine(saved12, "slider|MinidoracatAutoDrive|VoiceVolume|40"))
    session(true); local ad12b = regAD(); PZAPI.ModOptions:load()
    local e12, l12, v12 = adValues(ad12b)
    check("12 下次 load：AutoDrive 三個值補回", e12 == false and l12 == 3 and v12 == 40,
        tostring(e12) .. "/" .. tostring(l12) .. "/" .. tostring(v12))
    check("12 檔案補回每一筆（含沒載入的 MOD）", disk["ModOptions.ini"] == saved12, disk["ModOptions.ini"])
    check("12 印一行補回診斷", printCount("restored 5 records of 3 mod(s) missing from ModOptions.ini") == 1, prints[1])

    section("[12] 備份：只補整個不見的 MOD")
    resetEnv()
    disk["ModOptions.ini"] = "tickbox|MinidoracatAutoDrive|VoiceEnabled|true\r\n"
    disk[BK] = FULL
    session(true); local ad12c = regAD(); PZAPI.ModOptions:load()
    local e12c, l12c, v12c = adValues(ad12c)
    check("12 檔案裡還有 AutoDrive：以檔案為準，備份裡它的其他筆不補", e12c == true and l12c == 1 and v12c == 70,
        tostring(e12c) .. "/" .. tostring(l12c) .. "/" .. tostring(v12c))
    check("12 整個不見的兩個 MOD 接在檔尾", disk["ModOptions.ini"] == "tickbox|MinidoracatAutoDrive|VoiceEnabled|true\r\n"
        .. "tickbox|GoneMod|g|true\r\ntickbox|Gone2|h|false\r\n", disk["ModOptions.ini"])
    check("12 補回後備份與檔案相同", disk[BK] == disk["ModOptions.ini"], disk[BK])
    resetEnv()
    disk["ModOptions.ini"] = "slider|MinidoracatMiniMap|ZombieDotSize|5\r\n"
    disk[BK] = "combobox|MinidoracatMiniMap|ZombieDotSize|2\r\n"
    session(true); local mm12 = regMiniMap(); PZAPI.ModOptions:load()
    check("12 改了型別的舊行不復活（沒有 .selected 遷移訊號）",
        mm12:getOption("ZombieDotSize").selected == nil and mm12:getOption("ZombieDotSize").value == 5)

    section("[12] 備份：不被洗掉")
    resetEnv()
    disk["ModOptions.ini"] = ""
    disk[BK] = FULL
    session(true); regAD() -- 還沒 load 就 save（例：MOD 在 OnGameBoot 程式設值後直接存）
    PZAPI.ModOptions:save()
    check("12 load 前的 save 不更新備份", disk[BK] == FULL, disk[BK])
    resetEnv()
    disk["ModOptions.ini"] = FULL
    session(true); local ad12f = regAD(); PZAPI.ModOptions:load()
    fault.read = MAIN
    ad12f:getOption("VoiceVolume"):setValue(10)
    local ok12f = pcall(PZAPI.ModOptions.save, PZAPI.ModOptions)
    check("12 存檔後讀不到檔案：備份不被洗掉", ok12f and disk[BK] == FULL, disk[BK])
    fault.throw = true
    local ok12g = pcall(PZAPI.ModOptions.save, PZAPI.ModOptions)
    check("12 存檔後讀檔拋錯：save 不外洩、備份不動、印診斷",
        ok12g and disk[BK] == FULL and printCount("backup not updated") == 1, prints[#prints])
    resetEnv()
    disk["ModOptions.ini"] = FULL
    disk[BK] = FULL
    session(true); local ad12h = regAD(); PZAPI.ModOptions:load()
    ad12h:getOption("VoiceVolume"):setValue(20)
    dropWrite[BK] = true
    PZAPI.ModOptions:save()
    check("12 備份寫入被丟：寫回上一份、印診斷", disk[BK] == FULL
        and printCount(BK .. " rewrite not verified; previous lines verified") == 1, disk[BK])

    section("[13] 無法辨認、讀取或驗證時保全現場")
    resetEnv()
    disk[MAIN], disk[BK], fault.read = CLEAN, FULL, BK
    session(true); regAD(); PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
    check("13 備份存在卻讀不到，不當成缺檔", disk[BK] == FULL and not io_stats.byName[BK])
    resetEnv()
    disk[MAIN], disk[BK], fault.interrupt = "", FULL, BK
    session(true); regAD(); PZAPI.ModOptions:load()
    check("13 Java 讀到半份備份回零個值不是 EOF", disk[MAIN] == "" and disk[BK] == FULL and io_stats.writes == 0)
    resetEnv()
    disk[MAIN], disk[BK], fault.exists = CLEAN, FULL, BK
    session(true); regAD(); PZAPI.ModOptions:load()
    check("13 無法確認備份是否存在不得覆蓋", disk[BK] == FULL and not io_stats.byName[BK])
    resetEnv()
    disk[MAIN], fault.exists = BASE, MAIN
    session(true); PZAPI.ModOptions:save()
    check("13 無法確認主檔是否存在不能清空", disk[MAIN] == BASE and io_stats.writes == 0)
    for _, value in ipairs({ "", "true " }) do
        resetEnv()
        disk[BK] = "multipletickbox|OtherMod|m|" .. value .. "\r\n"
        session(true)
        if value == "" then regOther() else PZAPI.ModOptions:create("OtherMod", "Other"):addTickBox("m", "m", false) end
        PZAPI.ModOptions:load()
        check("13 複選空值或型別不合不讓原版載入", (disk[MAIN] or "") == "" and io_stats.writes == 0 and #prints == 0, prints[1])
    end
    resetEnv()
    disk[MAIN], fault.read = BASE, MAIN
    session(true); PZAPI.ModOptions:save()
    check("13 未 load 讀不到不能清空", disk[MAIN] == BASE and io_stats.writes == 0)
    resetEnv()
    disk[MAIN] = BAD
    session(true); PZAPI.ModOptions:save()
    check("13 未 load 黏行非法不重寫", disk[MAIN] == BAD and io_stats.writes == 0)
    resetEnv()
    session(true); regAD(); PZAPI.ModOptions:save()
    check("13 確認缺檔仍可首次存入記憶體值", hasLine(disk[MAIN], "tickbox|MinidoracatAutoDrive|VoiceEnabled|true") and not disk[BK])
    resetEnv()
    disk[MAIN] = FULL
    session(true); regAD(); PZAPI.ModOptions:load()
    disk[MAIN] = BAD
    PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
    check("13 再 load 失敗不能帶著上一輪狀態存檔", disk[BK] == FULL and disk[MAIN] == BAD)
    resetEnv()
    disk[MAIN], fault.open = GLUED_REG_FIRST, MAIN
    session(true); PZAPI.ModOptions:load()
    check("13 開不到 writer 不要再開一次回復", disk[MAIN] == GLUED_REG_FIRST and io_stats.writes == 0)
    resetEnv()
    disk[MAIN], fault.write = GLUED_REG_FIRST, MAIN
    session(true); PZAPI.ModOptions:load()
    check("13 截斷後寫入拋錯，寫回原內容且驗證", disk[MAIN] == GLUED_REG_FIRST .. "\r\n" and printCount("previous lines verified") == 1)
    resetEnv()
    disk[MAIN], fault.drop = GLUED_REG_FIRST, MAIN
    session(true); PZAPI.ModOptions:load()
    check("13 回復也失敗不謊稱成功", printCount("no verified rollback") == 1 and not disk[BK])
    resetEnv()
    disk[MAIN], fault.throwOpen = GLUED_OTHER_FIRST, BK
    session(true); local ad13 = regAD(); PZAPI.ModOptions:load()
    check("13 備份拋錯不影響主檔第二次 load", ad13:getOption("VoiceVolume"):getValue() == 30 and printCount("backup not updated") == 1)
    resetEnv()
    disk[MAIN] = FULL
    session(true); regAD(); PZAPI.ModOptions:load()
    fault.prefix = MAIN
    PZAPI.ModOptions:save()
    check("13 原版只寫前一筆不蓋完整備份", disk[BK] == FULL and printCount("incomplete save") == 1)
    session(true); local adRestart = regAD(); PZAPI.ModOptions:load()
    check("13 已知截斷為備份前綴，重開仍完整", disk[BK] == FULL and disk[MAIN] == FULL and adRestart:getOption("VoiceVolume"):getValue() == 30)
    resetEnv()
    disk[MAIN] = FULL
    session(true); local adChanged = regAD(); PZAPI.ModOptions:load()
    adChanged:getOption("VoiceEnabled"):setValue(true)
    fault.prefix = MAIN
    PZAPI.ModOptions:save()
    check("13 短寫內容不同不以舊值蓋掉新值", disk[BK] == FULL and disk[MAIN] == "tickbox|MinidoracatAutoDrive|VoiceEnabled|true\r\n")
    resetEnv()
    disk[MAIN] = FULL
    session(true); regAD(); PZAPI.ModOptions:load()
    dropNextWrite = true
    PZAPI.ModOptions:save()
    check("13 原版靜默清空不洗掉備份", disk[BK] == FULL)
    resetEnv()
    disk[MAIN] = FULL
    dropWrite[BK] = true
    session(true); regAD(); PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
    check("13 自己首次建立空殘檔，下次存檔可重試", disk[BK] == FULL and io_stats.byName[BK] == 2)
    resetEnv()
    disk[MAIN] = FULL
    session(true); local adExternal = regAD(); PZAPI.ModOptions:load()
    disk[BK] = "interrupted"
    adExternal:getOption("VoiceVolume"):setValue(11)
    PZAPI.ModOptions:save()
    check("13 備份在 load 後被改動不覆蓋", disk[BK] == "interrupted" and printCount("backup changed") == 1)
    resetEnv()
    disk[MAIN] = FULL .. "; comment\r\n"
    session(true); local adComment = regAD(); PZAPI.ModOptions:load()
    adComment:getOption("VoiceVolume"):setValue(12)
    PZAPI.ModOptions:save()
    check("13 非記錄行保留於主檔，不妨礙更新備份", hasLine(disk[MAIN], "; comment") and hasLine(disk[BK], "slider|MinidoracatAutoDrive|VoiceVolume|12")
        and not hasLine(disk[BK], "; comment"))
    resetEnv()
    local free = "textentry|OtherMod|t|wordtickbox|A|b|yes\r\n"
    disk[MAIN] = free
    session(true); PZAPI.ModOptions:save()
    check("13 自由文字中的假表頭不鎖住其他設定", disk[MAIN] == free and io_stats.byName[MAIN] == 1)
    local adText = regAD(); PZAPI.ModOptions:load()
    adText:getOption("VoiceVolume"):setValue(13)
    PZAPI.ModOptions:save()
    check("13 假表頭原文保留、存檔生效、只有歧義行不進備份並有診斷", disk[MAIN]:find(free, 1, true) and hasLine(disk[MAIN], "slider|MinidoracatAutoDrive|VoiceVolume|13")
        and printCount("unrecognised option") == 1 and hasLine(disk[BK], "slider|MinidoracatAutoDrive|VoiceVolume|13") and not disk[BK]:find("OtherMod", 1, true))

    section("[14] UI 補單筆前先救主檔，不啟用備份刷新")
    resetEnv()
    disk[MAIN], disk[BK] = GLUED_OTHER_FIRST, FULL
    freshVanilla()
    local ad14 = regAD()
    local other14 = PZAPI.ModOptions.OtherOptions
    local prepare = loadFix()
    check("14 未修前不主動寫檔、重複安裝回同一入口", io_stats.writes == 0 and prepare == loadFix())
    local ready14 = "tickbox|GoneMod|g|true\r\n" .. CLEAN .. "tickbox|Gone2|h|false\r\n"
    check("14 預修先拆黏行、補整個缺失 MOD、乾淨檔可再呼叫", prepare() and disk[MAIN] == ready14 and prepare(), disk[MAIN])
    check("14 不 load、不換表、不刷新", ad14:getOption("VoiceEnabled"):getValue() and other14 == PZAPI.ModOptions.OtherOptions and not io_stats.byName[BK])
    PZAPI.ModOptions:save()
    check("14 預修不是 load，改值 save 不覆蓋原備份", disk[BK] == FULL and not io_stats.byName[BK])
    disk[MAIN] = BAD
    check("14 不可安全判斷回 false", prepare() == false and disk[MAIN] == BAD)
    disk[MAIN], fault.drop = GLUED_REG_FIRST, MAIN
    check("14 讀回不符不准 UI 寫入", prepare() == false)
    resetEnv()
    disk[BK] = FULL
    session(true); regAD(); PZAPI.ModOptions:load()
    check("14 缺主檔時補回完整備份", disk[MAIN] == FULL)
    resetEnv()
    disk[MAIN], disk[BK] = "", FULL
    freshVanilla()
    check("14 空主檔先補回整份，UI 才能看見其餘選項", loadFix()() and disk[MAIN] == FULL)
    resetEnv()
    freshVanilla()
    local protect = loadFix()
    local whole = "tickbox|A|a|true\r\ntickbox|A|late|true\r\n"
    local stale = "tickbox|A|a|false\r\n"
    disk[MAIN] = AD_LINES[1] .. AD_LINES[2]
    local registered = regAD()
    PZAPI.ModOptions:load()
    check("14 黏行全是已登記項也要重載，不靠未登記行觸發", registered:getOption("VoiceLanguage"):getValue() == 3)
    resetEnv()
    freshVanilla()
    protect = loadFix()
    disk[MAIN] = ""
    check("14 確定沒有整檔備份可讓 UI 補一筆", protect() == true)
    disk[BK], fault.interrupt = whole, BK
    if protect() then disk[MAIN] = stale end
    fault.interrupt = nil
    local a14 = PZAPI.ModOptions:create("A", "A"):addTickBox("a", "a", false)
    PZAPI.ModOptions:load()
    check("14 預修讀到半份，不准 UI 搶先補反值；再讀保留尚未登記的 late", a14:getValue() and disk[MAIN] == whole and disk[BK] == whole)
    for _, tail in ipairs({ "tickbox|Gone|g|true\r\n", "tickbox|A|late|true\r\n" }) do
        for _, short in ipairs({ "once", "always" }) do
            resetEnv()
            local both = "tickbox|A|a|true\r\n" .. tail
            disk[MAIN], disk[BK], fault.shortLoad = both, both, short
            session(true)
            local opt = PZAPI.ModOptions:create("A", "A"):addTickBox("a", "a", false)
            PZAPI.ModOptions:load()
            opt:setValue(false)
            PZAPI.ModOptions:save()
            if short == "once" then
                check("14 原版漏讀尾端重載後保留未登記行 " .. tail:sub(9, 12), disk[MAIN] == stale .. tail and disk[BK] == stale .. tail)
            elseif tail:find("|A|", 1, true) then
                -- 重載後仍不見的已載入 MOD 舊選項當成那個 MOD 遷移刪掉（[5] EquipmentUI 舊鍵在檔尾），不鎖存檔
                check("14 已載入 MOD 的舊選項兩次都不見照常儲存", disk[MAIN] == stale and disk[BK] == stale)
            else
                check("14 原版再次漏讀不洗主檔與備份 " .. tail:sub(9, 12), disk[MAIN] == both and disk[BK] == both and io_stats.writes == 0)
                fault.shortLoad = nil
                PZAPI.ModOptions:load()
                opt:setValue(false)
                PZAPI.ModOptions:save()
                check("14 完整 load 後可再儲存", disk[MAIN] == stale .. tail and disk[BK] == stale .. tail)
            end
        end
    end

    do
        section("[15] 原版主檔、私有同名檔、兩代備份")
        resetEnv()
        local poison = "tickbox|Poison|g|false\r\ntickbox|GoneMod|g|false\r\n"
        disk[PRIVATE], disk[MAIN] = poison, BASE
        session(true); PZAPI.ModOptions:save(); PZAPI.ModOptions:save()
        check("15 pristine 只保住真檔的未登記行", disk[MAIN] == s3 and disk[PRIVATE] == poison and not disk[BK])
        resetEnv()
        disk[PRIVATE], disk[MAIN] = poison, GLUED_OTHER_FIRST
        session(true); local ad15 = regAD(); PZAPI.ModOptions:load()
        check("15 修補、讀回、重載均走原版檔", disk[PRIVATE] == poison and ad15:getOption("VoiceVolume"):getValue() == 30
            and disk[BK] == disk[MAIN] and not disk[MAIN]:find("Poison"))
        check("15 新版備份不借用舊 API", not io_stats.legacy)
        for _, count in ipairs({ 0, 1 }) do
            resetEnv()
            disk[MAIN], fault.partial = FULL, count
            session(true); PZAPI.ModOptions:save()
            check("15 GameFile 一次只回前 " .. count .. " 行不覆蓋主檔", disk[MAIN] == FULL and io_stats.writes == 0)
        end
        resetEnv()
        local old = "legacy/" .. BK
        disk[old], disk[PRIVATE] = FULL, poison
        session(true); local a = regAD(); PZAPI.ModOptions:load()
        check("15 只有舊備份時從舊根補且不先建私檔", disk[MAIN] == FULL and disk[BK] == nil)
        a:getOption("VoiceVolume"):setValue(15)
        PZAPI.ModOptions:save()
        local latest = disk[MAIN]
        check("15 修改後完整首寫私有備份，保留舊根", disk[old] == FULL and disk[BK] == latest and disk[PRIVATE] == poison and hasLine(latest, "tickbox|Gone2|h|false"))
        for i = 1, 2 do
            disk[MAIN] = ""
            session(true); local b = regAD(); PZAPI.ModOptions:load()
            check("15 兩根相反優先現根並經重啟 " .. i, disk[MAIN] == latest and b:getOption("VoiceVolume"):getValue() == 15 and disk[old] == FULL)
        end
        resetEnv()
        disk[MAIN], disk[old] = latest, FULL
        dropWrite[BK] = true
        session(true); regAD(); PZAPI.ModOptions:load()
        check("15 第一次轉存失敗仍保住完整舊備份", disk[old] == FULL and disk[BK] == FULL and disk[MAIN] == latest)
        resetEnv()
        GameFile.MOD_OPTIONS = nil
        session(true)
        check("15 隔離環境缺共用檔 API 不裝", not PZAPI.ModOptions.MDFX_ModOptionsPersist and printCount("NOT installed") == 1)
        resetEnv()
        GameFile = nil
        session(true)
        check("15 沒有 GameFile（42.22）不裝", not PZAPI.ModOptions.MDFX_ModOptionsPersist and printCount("NOT installed") == 1)
        resetEnv()
        GameFile.MOD_OPTIONS.lines = nil
        session(true)
        check("15 主檔少了 lines 不裝", not PZAPI.ModOptions.MDFX_ModOptionsPersist and printCount("NOT installed") == 1)
        resetEnv()
        getModStorage = nil
        session(true)
        check("15 缺私有儲存 API 不裝", not PZAPI.ModOptions.MDFX_ModOptionsPersist and printCount("NOT installed") == 1)
    end

    do
        section("[16] 備份壞掉：另存壞檔、從主檔重建")
        local DMG = "ModOptions_MDFX_backup_damaged.ini"
        local GONE = "tickbox|GoneMod|g|true\r\ntickbox|Gone2|h|false\r\n"
        -- 主檔被清空後重開，AutoDrive 的音量要回到 volume
        local function wipedThenLoad(volume)
            disk[MAIN] = ""
            session(true); local o = regAD(); PZAPI.ModOptions:load()
            return o:getOption("VoiceVolume"):getValue() == volume
        end
        for _, c in ipairs({
            { "空檔", "", CLEAN }, { "認不得的字", "garbage", CLEAN },
            { "一行值不合法", FULL .. "tickbox|Z|x|fals", FULL }, { "一行黏住", FULL .. GLUED_OTHER_FIRST, FULL },
            { "一行有假表頭", FULL .. "textentry|Z|x|wordtickbox|MinidoracatAutoDrive|VoiceEnabled|true", FULL },
            { "一行空的複選", "multipletickbox|Z|x|\r\n" .. FULL, FULL },
        }) do
            local name, damaged, expected = c[1], c[2], c[3]
            local copy = damaged ~= "" and (damaged:gsub("\r\n$", "") .. "\r\n") or nil
            resetEnv()
            disk[MAIN], disk[BK], disk["legacy/" .. BK] = CLEAN, damaged, "tickbox|OldRoot|x|true\r\n" .. FULL
            session(true); local o = regAD(); PZAPI.ModOptions:load()
            check("16 " .. name .. "：合法的行補回、壞檔另存、重建備份，不讀舊位置",
                disk[MAIN] == expected and disk[BK] == expected and disk[DMG] == copy, disk[BK])
            check("16 " .. name .. "：log 一行", printCount(copy and "damaged backup saved as Zomboid/mod_storage/minidoracatfixesfor42/" .. DMG
                or "backup was empty; starting a new backup") == 1 and printCount("not verified") == 0, prints[1])
            o:getOption("VoiceVolume"):setValue(44)
            PZAPI.ModOptions:save()
            check("16 " .. name .. "：之後照常更新，主檔被清空救得回來", wipedThenLoad(44) and disk[BK] == disk[MAIN] and disk[DMG] == copy)
        end

        resetEnv()
        local bad = FULL .. "multipletickbox|GoneMod|y|\r\n"
        disk[MAIN], disk[BK] = "", bad
        session(true); local both = regAD(); PZAPI.ModOptions:load()
        check("16 主檔同時清空：合法的行先補回主檔再重建", both:getOption("VoiceVolume"):getValue() == 30
            and disk[MAIN] == FULL and disk[BK] == FULL and disk[DMG] == bad, disk[MAIN])
        resetEnv()
        disk[BK] = bad
        session(true); regAD(); PZAPI.ModOptions:load()
        check("16 主檔不見：同樣補回再重建", disk[MAIN] == FULL and disk[BK] == FULL and disk[DMG] == bad)
        resetEnv()
        disk["legacy/" .. BK] = bad
        session(true); regAD(); PZAPI.ModOptions:load()
        check("16 還沒有新備份、舊位置那份有壞行：另存與重建都寫新位置，舊檔不動",
            disk[MAIN] == FULL and disk[BK] == FULL and disk[DMG] == bad and disk["legacy/" .. BK] == bad)

        resetEnv()
        disk[MAIN] = bad
        session(true); local f11 = regAD(); PZAPI.ModOptions:load()
        check("16 主檔自己有壞行：只有那一行不進備份", disk[BK] == FULL and disk[MAIN] == bad and not disk[DMG]
            and printCount("unrecognised option in ModOptions.ini left out of the backup") == 1, disk[BK])
        f11:getOption("VoiceVolume"):setValue(41)
        PZAPI.ModOptions:save()
        check("16 主檔壞行在檔尾照樣存檔、備份跟上", hasLine(disk[MAIN], "multipletickbox|GoneMod|y|")
            and hasLine(disk[BK], "slider|MinidoracatAutoDrive|VoiceVolume|41") and printCount("incomplete save") == 0, disk[BK])
        check("16 主檔有壞行，之後被清空救得回來", wipedThenLoad(41))

        resetEnv()
        disk[MAIN], disk[BK] = "", "multipletickbox|OtherMod|t|true \r\n" .. FULL .. "keybind|OtherMod|k|57\r\n"
        session(true); regAD(); local retyped = regOther(); PZAPI.ModOptions:load()
        check("16 選項換了型別：略過那一行、補回其他行，不算壞檔", retyped:getOption("t").value == "default" and retyped:getOption("k").key == 57
            and disk[MAIN] == FULL .. "keybind|OtherMod|k|57\r\n" and disk[BK] == disk[MAIN] and not disk[DMG]
            and printCount("damaged") == 0, disk[MAIN])

        resetEnv()
        disk[MAIN], disk[BK] = "", "tickbox|OtherMod|s|true\r\nkeybind|OtherMod|k|57\r\n"
        session(true)
        local slider = PZAPI.ModOptions:create("OtherMod", "Other"):addSlider("s", "s", 0, 100, 1, 25)
        PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
        check("16 勾選換成滑桿：舊值不塞進滑桿", slider:getValue() == 25 and disk[MAIN] == "slider|OtherMod|s|25\r\nkeybind|OtherMod|k|57\r\n"
            and disk[BK] == disk[MAIN] and not disk[DMG], disk[MAIN])

        resetEnv()
        disk[MAIN], disk[BK] = "", "combobox|MinidoracatMiniMap|ZombieDotSize|3\r\n"
        session(true)
        local migrated = PZAPI.ModOptions:create("MinidoracatMiniMap", "MiniMap"):addSlider("ZombieDotSize", "z", 0.5, 5, 0.1, 1.5)
        PZAPI.ModOptions:load()
        check("16 選單換成滑桿的舊行照樣補回，留給 MOD 遷移", migrated.selected == 3 and migrated:getValue() == 1.5
            and hasLine(disk[MAIN], "combobox|MinidoracatMiniMap|ZombieDotSize|3"))

        -- 主檔比備份新、還有備份沒有的 MOD：補回時主檔原有的照留
        local OWN = "tickbox|OwnMod|o|true\r\nslider|MinidoracatAutoDrive|VoiceVolume|66\r\n"
        resetEnv()
        disk[MAIN], disk[BK] = OWN, bad
        session(true); local own = regAD(); PZAPI.ModOptions:load()
        check("16 主檔原有的設定照留，只補整個不見的 MOD", own:getOption("VoiceVolume"):getValue() == 66 and disk[MAIN] == OWN .. GONE
            and disk[BK] == OWN .. GONE and disk[DMG] == bad, disk[MAIN])

        resetEnv()
        disk[MAIN], disk[BK] = FULL, ""
        session(true); regAD(); PZAPI.ModOptions:load()
        disk[BK] = "garbage"
        PZAPI.ModOptions:load()
        check("16 同一場先空後壞，另存位置照樣印出來", disk[DMG] == "garbage\r\n" and printCount("damaged backup saved") == 1)

        resetEnv()
        disk[MAIN], disk[BK], disk[DMG] = "", "garbage", "earlier\r\n"
        session(true); local late = regAD(); PZAPI.ModOptions:load()
        check("16 沒有可重建的內容就都不寫", io_stats.writes == 0 and disk[BK] == "garbage" and disk[DMG] == "earlier\r\n")
        late:getOption("VoiceVolume"):setValue(42)
        PZAPI.ModOptions:save()
        check("16 第一次存檔才另存並重建，另存檔覆寫前一次", disk[DMG] == "garbage\r\n" and disk[BK] == disk[MAIN] and wipedThenLoad(42))
        disk[BK] = ""
        session(true); regAD(); PZAPI.ModOptions:load()
        check("16 空檔不蓋掉上一次另存的壞檔", disk[DMG] == "garbage\r\n" and disk[BK] == disk[MAIN])

        section("[16] 讀不準、存檔寫到一半：照舊停手")
        -- 第一次讀提早結束：看起來像空檔、斷在一行中間、剛好停在完整的一行
        for _, bytes in ipairs({ 0, 20, #FULL - 5, select(2, FULL:find("\r\n", 1, true)), #FULL - #"tickbox|Gone2|h|false\r\n" }) do
            resetEnv()
            disk[MAIN], disk[BK], fault.shortRead, fault.shortBytes = "", FULL, BK, bytes
            session(true); regAD(); PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
            check("16 備份兩次讀到不同內容（先讀到 " .. bytes .. " 位元組）不補、不另存、不重建", disk[BK] == FULL and not disk[DMG]
                and not io_stats.byName[BK] and not disk[MAIN]:find("GoneMod", 1, true) and printCount("backup could not be read reliably") == 1)
            check("16 下次讀得完整就照常補回", wipedThenLoad(30) and disk[MAIN] == FULL)
        end
        for _, kind in ipairs({ "拋錯", "讀到一半", "開不到" }) do
            resetEnv()
            disk[MAIN], disk[BK], fault = CLEAN, bad, kind == "讀到一半" and { interrupt = BK } or { read = BK, throw = kind == "拋錯" }
            session(true); regAD(); PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
            check("16 壞備份讀取" .. kind .. "：不另存也不重建", disk[BK] == bad and disk[MAIN] == CLEAN and not disk[DMG]
                and not io_stats.byName[BK] and printCount("backup could not be read reliably") == 1)
        end
        resetEnv()
        disk[MAIN] = FULL
        session(true); regAD(); PZAPI.ModOptions:load()
        fault.cut = MAIN -- 行數相符，最後一行剩 tickbox|Gone2|h|fal
        PZAPI.ModOptions:save()
        check("16 存檔斷在最後一行中間（行數相符）也算短寫，不更新備份", disk[MAIN] == FULL:sub(1, -5) and disk[BK] == FULL
            and printCount("incomplete save") == 1, disk[MAIN]:sub(-12))
        resetEnv()
        local number = CLEAN .. "slider|GoneMod|n|1234\r\n"
        disk[MAIN] = number
        session(true); regAD(); PZAPI.ModOptions:load()
        fault.cut = MAIN
        PZAPI.ModOptions:save()
        check("16 斷掉的值剛好還合法（1234 變 12）也不更新備份", hasLine(disk[MAIN] .. "\r\n", "slider|GoneMod|n|12") and disk[BK] == number
            and printCount("incomplete save") == 1, disk[MAIN]:sub(-24))
        -- 沒有未登記行時，最後一行是已登記的選項：七種型別完整寫完都不誤判，少了尾巴都停手
        local kinds = {
            textentry = function(o) o:addTextEntry("z", "z", "hello") end,
            tickbox = function(o) o:addTickBox("z", "z", false) end,
            multipletickbox = function(o)
                local m = o:addMultipleTickBox("z", "z")
                m:addTickBox("a", true); m:addTickBox("b", false)
            end,
            combobox = function(o)
                local c = o:addComboBox("z", "z")
                c:addItem("a", false); c:addItem("b", true)
            end,
            colorpicker = function(o) o:addColorPicker("z", "z", 0.25, 0.5, 0.75, 1) end,
            keybind = function(o) o:addKeyBind("z", "z", 1234) end,
            slider = function(o) o:addSlider("z", "z", 0, 9999, 1, 1234) end,
        }
        for kind, add in pairs(kinds) do
            resetEnv()
            session(true)
            local o = PZAPI.ModOptions:create("OtherMod", "Other")
            local first = o:addTickBox("a", "a", false)
            add(o)
            PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
            local good = disk[BK]
            check("16 尾行是 " .. kind .. "：完整寫完就更新備份", good == disk[MAIN] and select(2, good:gsub("\r\n", "")) == 2
                and good:find("\r\n" .. kind .. "|OtherMod|z|", 1, true) and printCount("incomplete save") == 0, good)
            first:setValue(true)
            fault.cut = MAIN
            PZAPI.ModOptions:save()
            check("16 尾行是 " .. kind .. "：斷在中間就不更新備份", disk[MAIN]:find("tickbox|OtherMod|a|true", 1, true)
                and disk[BK] == good and printCount("incomplete save") == 1, disk[BK])
        end
        resetEnv()
        session(true)
        local custom = PZAPI.ModOptions:create("OtherMod", "Other")
        custom:addTickBox("a", "a", true)
        table.insert(custom.data, { type = "foo", id = "z", value = 7, getValue = function() end })
        PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
        check("16 尾行是其他 MOD 自訂的型別：原版不寫值，不誤判", disk[MAIN]:find("foo|OtherMod|z|\r\n", 1, true)
            and disk[BK] == "tickbox|OtherMod|a|true\r\n" and printCount("incomplete save") == 0, disk[BK])
        resetEnv()
        disk[MAIN], disk[BK] = "", "garbage"
        session(true)
        local pair = PZAPI.ModOptions:create("OtherMod", "Other")
        pair:addTickBox("x", "x", true); pair:addTickBox("y", "y", false)
        PZAPI.ModOptions:load()
        fault.cut = MAIN
        PZAPI.ModOptions:save()
        check("16 壞備份遇到存檔寫到一半：不另存、不重建", disk[BK] == "garbage" and not disk[DMG] and printCount("incomplete save") == 1, disk[BK])
        fault.cut = nil
        PZAPI.ModOptions:save()
        check("16 下一次存檔寫完整就重建", disk[BK] == disk[MAIN] and disk[DMG] == "garbage\r\n", disk[BK])

        resetEnv()
        session(true); local text = regAD()
        text:addTextEntry("msg", "msg", ""):setValue("wordtickbox|Fake|b|true")
        PZAPI.ModOptions:load()
        text:getOption("VoiceVolume"):setValue(43)
        PZAPI.ModOptions:save()
        check("16 最後一筆是認不得的文字，完整寫完就不算短寫", hasLine(disk[MAIN], "textentry|MinidoracatAutoDrive|msg|wordtickbox|Fake|b|true")
            and hasLine(disk[BK], "slider|MinidoracatAutoDrive|VoiceVolume|43") and not disk[BK]:find("Fake", 1, true)
            and printCount("incomplete save") == 0, disk[BK])

        resetEnv()
        disk[MAIN], disk[BK], fault.shortLoad = FULL, bad, "always"
        session(true); regAD(); PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
        check("16 沒確認主檔載入完整就不另存也不重建", io_stats.writes == 0 and disk[BK] == bad and not disk[DMG]
            and printCount("could not confirm all other options loaded") == 1)

        -- 主檔只有一行壞行：載入時沒有可重建的內容，壞備份留到第一次存檔，而那次存檔短寫
        resetEnv()
        session(true); regAD(); PZAPI.ModOptions:save()
        local first = disk[MAIN]:match("^[^\r\n]+\r\n")
        resetEnv()
        disk[MAIN], disk[BK] = "multipletickbox|MinidoracatAutoDrive|gone|\r\n", first .. "garbage\r\n"
        session(true); regAD(); PZAPI.ModOptions:load()
        fault.prefix = MAIN
        PZAPI.ModOptions:save()
        check("16 存檔短寫時不拿壞備份補主檔", disk[MAIN] == first and disk[BK] == first .. "garbage\r\n" and not disk[DMG]
            and printCount("incomplete save") == 1, disk[MAIN])

        section("[16] 另存或重建寫不進去")
        for _, f in ipairs({ { drop = DMG }, { open = DMG }, { throwOpen = DMG }, { write = DMG } }) do
            resetEnv()
            disk[MAIN], disk[BK], fault = "", bad, f
            session(true); local o = regAD(); PZAPI.ModOptions:load(); PZAPI.ModOptions:save()
            check("16 壞檔沒有另存成功就不重建，主檔照樣補回", disk[BK] == bad and not io_stats.byName[BK]
                and o:getOption("VoiceVolume"):getValue() == 30 and disk[MAIN] == FULL and printCount("damaged backup saved") == 0)
            fault = {}
            session(true); regAD(); PZAPI.ModOptions:load()
            check("16 下次重試成功", disk[BK] == FULL and disk[DMG] == bad)
        end
        resetEnv()
        disk[MAIN], disk[BK], fault.cut = FULL, bad, DMG
        session(true); regAD(); PZAPI.ModOptions:load()
        check("16 另存少了幾個字（行數相同）也不重建", disk[DMG] == bad:sub(1, -5) and disk[BK] == bad and not io_stats.byName[BK])
        resetEnv()
        disk[MAIN], disk[BK], dropWrite[BK] = "", bad, true
        session(true); regAD(); PZAPI.ModOptions:load()
        check("16 重建寫入被丟：寫回壞檔原文，下次再重建", disk[BK] == bad and disk[DMG] == bad and disk[MAIN] == FULL
            and printCount(BK .. " rewrite not verified; previous lines verified") == 1)
        check("16 重建失敗後下次照常", wipedThenLoad(30) and disk[BK] == FULL)

        section("[16] 每次寫檔中途或寫完後當機")
        for _, start in ipairs({
            { "主檔清空＋壞備份", "", bad, FULL, 30, { MAIN, DMG, BK } }, { "主檔缺 MOD＋壞備份", CLEAN, bad, FULL, 30, { MAIN, DMG, BK } },
            { "主檔有備份沒有的設定＋壞備份", OWN, bad, OWN .. GONE, 66, { MAIN, DMG, BK } },
            { "主檔正常＋壞備份", FULL, bad, FULL, 30, { DMG, BK } }, { "主檔正常＋空備份", FULL, "", FULL, 30, { BK } },
        }) do
            resetEnv()
            disk[MAIN], disk[BK] = start[2], start[3]
            io_stats.snapshots = {}
            session(true); regAD(); PZAPI.ModOptions:load()
            local snaps, order, expected = io_stats.snapshots, {}, {}
            for i, snap in ipairs(snaps) do order[i] = snap.at end
            for _, name in ipairs(start[6]) do
                expected[#expected + 1] = name .. " open"
                expected[#expected + 1] = name .. " close"
            end
            check("16 " .. start[1] .. "：先主檔、再另存、最後重建", table.concat(order, ",") == table.concat(expected, ",") and disk[BK] == start[4],
                table.concat(order, ","))
            -- 已知限制：正在改寫主檔的那一刻當機，只有主檔才有的設定救不回（原版每次存檔也是這樣）
            if start[2] == OWN then table.remove(snaps, 1) end
            for _, snap in ipairs(snaps) do
                resetEnv()
                for k, v in pairs(snap.disk) do disk[k] = v end
                session(true); regAD(); PZAPI.ModOptions:load()
                check("16 " .. start[1] .. "，斷在 " .. snap.at .. "：重開後主檔不變少、備份重建",
                    disk[MAIN] == start[4] and disk[BK] == start[4], disk[MAIN])
                check("16 " .. start[1] .. "，斷在 " .. snap.at .. "：之後被清空救得回來", wipedThenLoad(start[5]) and disk[MAIN] == start[4])
            end
        end

        section("[16] UI 預修遇到壞備份")
        resetEnv()
        disk[MAIN], disk[BK] = "", bad
        freshVanilla()
        check("16 先補合法的行再讓 UI 補單筆，不動備份", loadFix()() == true and disk[MAIN] == FULL and disk[BK] == bad and not disk[DMG])
        resetEnv()
        disk[MAIN], disk[BK] = "", ""
        freshVanilla()
        check("16 空備份沒有東西可等，放行 UI", loadFix()() == true and io_stats.writes == 0)
        resetEnv()
        disk[MAIN], disk[BK], fault.shortRead, fault.shortBytes = "", FULL, BK, 0
        freshVanilla()
        check("16 備份讀不準時不放行 UI", loadFix()() == false and io_stats.writes == 0)
        resetEnv()
        disk[MAIN], disk[BK], fault.shortRead, fault.shortBytes = "", FULL, BK, select(2, FULL:find("\r\n", 1, true))
        freshVanilla()
        check("16 備份第一次只讀到完整的前一行，也不放行 UI", loadFix()() == false and io_stats.writes == 0)
    end
    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = "fix" },
    { name = "修好檔案後不再 load", from = "    if repaired then originalLoad(self, ...) end\n", to = "" },
    { name = "load 修補不包 pcall", from = "pcall(repairFile)", to = "true, repairFile()" },
    { name = "沒有黏行、沒有要補的 MOD 也改寫", from = "if glued == 0 and restored == 0 then", to = "if false then" },
    { name = "起頭不取最左（照型別順序先找到先贏）", from = "if s and (bs == nil or s < bs) then", to = "if s and bs == nil then" },
    { name = "多筆不驗值", from = "if not VALID[records[i].kind](records[i].value) then", to = "if false then" },
    { name = "把文字中的假表頭誤判成黏行", from = "if records[1].kind == \"textentry\" then", to = "if false then" },
    { name = "寫完不讀回比對", from = "local got, back = pcall(read)", to = "do return true end" },
    { name = "讀回不符不寫回原內容", from = "and writeVerified(open, read, previous)", to = "and false" },
    { name = "save 不補行尾", from = "            line = line .. \"\\r\\n\"\n", to = "" },
    { name = "save 不換回原表", from = "    target.OtherOptions = other\n", to = "" },
    { name = "原 save 的錯誤不重拋", from = "    if not saved then error(err) end\n", to = "" },
    { name = "準備 OtherOptions 不包 pcall", from = "local ok, lines = pcall(linesToWrite, other, pristine)",
        to = "local ok, lines = true, linesToWrite(other, pristine)" },
    { name = "load 過也補檔案裡的行", from = "    if other ~= pristine then return out end\n", to = "" },
    { name = "save 先於 load 不保留檔案內容", from = "    if other ~= pristine then return out end\n", to = "    do return out end\n" },
    { name = "save 先於 load 不拆黏行", from = "if not records then records = { { text = lines[i] } } end", to = "records = { { text = lines[i] } }" },
    { name = "已註冊的行也寫回", from = "and not registered and", to = "and" },
    { name = "不去重", from = "and not seen[text] then", to = "then" },
    { name = "空行也傳給 save", from = "for _, line in ipairs(other) do\n        if line ~= \"\" then", to = "for _, line in ipairs(other) do\n        if true then" },
    { name = "拆掉形狀檢查", from = "type(api.save) ~= \"function\"", to = "false" },
    { name = "拆掉冪等 marker", from = "if api[MARKER] then", to = "if false then" },
    { name = "診斷不節流", from = "    if warned[key] then return end\n", to = "" },
    { name = "不從備份補回", from = "        if mod and not present[mod] then\n", to = "        if false then\n" },
    { name = "MOD 還在檔案裡也從備份補", from = "        if mod and not present[mod] then\n", to = "        if mod then\n" },
    { name = "補回不印診斷", from = "    if restored > 0 then\n", to = "    if false then\n" },
    { name = "load 之後不建立備份", from = "if backupLines ~= nil then updateBackup(lines, nil) end", to = "" },
    { name = "沒有備份時不建立備份", from = "if backupLines ~= nil then updateBackup(lines, nil) end", to = "if backupLines then updateBackup(lines, nil) end" },
    { name = "save 後不更新備份", from = "if backupLines ~= nil then updateBackup(nil, lines) end", to = "" },
    { name = "未 load 也更新備份", from = "if backupLines ~= nil then updateBackup(nil, lines) end", to = "updateBackup(nil, lines)" },
    { name = "更新備份不包 pcall", from = "local ok, err = pcall(function()", to = "local ok, err = true, (function()",
        extra = {from = "refreshBackup(lines, expected, tail)\n    end)", to = "refreshBackup(lines, expected, tail)\n    end)()"} },
    { name = "開不到 writer 也再開回復", from = "if not writer then return nil end", to = "if not writer then return false end" },
    { name = "回復失敗也印成功", from = "restored and \"previous lines verified\"", to = "true and \"previous lines verified\"" },
    { name = "讀修失敗後仍 save", from = "if unsafe or not ok or not lines then", to = "if not ok or not lines then" },
    { name = "pristine 讀不到仍 save", from = "if lines == nil then return nil end", to = "if lines == nil then return out end" },
    { name = "pristine 黏行非法也 save", from = "if records == false then return nil end", to = "" },
    { name = "有壞行不算壞檔", from = "if not lineMod(lines[i], false) then damaged = true end", to = "" },
    { name = "換型別的行算壞檔", from = "if not lineMod(lines[i], false) then damaged = true end", to = "if not lineMod(lines[i], true) then damaged = true end" },
    { name = "空檔不算壞檔", from = "local damaged = #lines == 0", to = "local damaged = false" },
    { name = "壞檔不再讀一次確認", from = "local again = readBackup()", to = "local again = lines" },
    { name = "壞備份照舊整份停用", from = "    return lines, damaged\nend", to = "    if damaged then return nil, false end\n    return lines, damaged\nend" },
    { name = "壞檔不另存就重建", from = "if backupDamaged and #backupLines > 0 then", to = "if false then" },
    { name = "另存失敗照樣重建", from = "if not rewrite(damagedWriter, readDamaged, backupLines, false, DAMAGED) then",
        to = "if not rewrite(damagedWriter, readDamaged, backupLines, false, DAMAGED) and false then" },
    { name = "空檔也另存", from = "if backupDamaged and #backupLines > 0 then", to = "if backupDamaged then" },
    { name = "重建後仍當成壞檔", from = "backupLines, backupDamaged = keep, false", to = "backupLines = keep" },
    { name = "主檔有壞行就整份不更新", from = " left out of the backup\")\n", to = " left out of the backup\")\n                    return\n" },
    { name = "主檔壞行也進備份", from = "elseif string.find(line, \"|\", 1, true) then", to = "elseif string.find(line, \"|\", 1, true) then\n                keep[#keep + 1] = line" },
    { name = "斷在最後一行中間不算短寫", from = "(tail and last ~= string.gsub(tail, \"[\\r\\n]+$\", \"\"))", to = "false" },
    { name = "只在尾行認不得時才比對", from = "(tail and last ~= ", to = "(tail and not lineMod(last, true) and last ~= " },
    { name = "尾行是已登記選項就不比對", from = "tail = other[#other] or (lastOpt and optionLine(lastID, lastOpt))", to = "tail = other[#other]" },
    { name = "自訂型別也接上值", from = "    local value = \"\"\n", to = "    local value = tostring(opt.value)\n" },
    { name = "複選尾行沒照原版留空格", from = "tostring(item.value) .. \" \" end", to = "tostring(item.value) end" },
    { name = "選單尾行拿錯欄位", from = "value = tostring(opt.selected)", to = "value = tostring(opt.value)" },
    { name = "顏色尾行少了透明度", from = " .. \" \" .. tostring(c.a)", to = "" },
    { name = "按鍵尾行拿錯欄位", from = "value = tostring(tonumber(opt.key))", to = "value = tostring(opt.value)" },
    { name = "只有舊複選看型別", from = "if usable and kind ~= \"combobox\"", to = "if usable and kind == \"multipletickbox\"" },
    { name = "舊選單的遷移訊號也略過", from = "if usable and kind ~= \"combobox\"", to = "if usable" },
    { name = "只有壞檔才再讀一次", from = "if not again or not sameLines(again, lines) then return nil, false end\n    local damaged",
        to = "if not again or not sameLines(again, lines) then\n        for i = 1, #lines do if not lineMod(lines[i], false) then return nil, false end end\n        if #lines == 0 then return nil, false end\n    end\n    local damaged" },
    { name = "補回時丟掉主檔原有內容", from = "        local mod = lineMod(backup[i], true)\n        if mod and not present[mod] then\n",
        to = "        local mod = lineMod(backup[i], true)\n        if mod and not present[mod] then\n            if restored == 0 then out = {} end\n" },
    { name = "另存只比行數", from = "if not rewrite(damagedWriter, readDamaged, backupLines, false, DAMAGED) then",
        to = "if not rewrite(damagedWriter, function() local got = readDamaged() return got and #got == #backupLines and backupLines end, backupLines, false, DAMAGED) then" },
    { name = "空檔與壞檔共用同一個提示", from = "warnOnce(\"empty\", ", to = "warnOnce(\"damaged\", " },
    { name = "沒確認載入完整就重建", from = "    unsafe = false\n    backupLines, backupDamaged = previous, damaged\n    if backupLines ~= nil then updateBackup(lines, nil) end\n",
        to = "    unsafe = false\n",
        extra = { from = "    local ok, complete, gone = pcall(loadedTail, lines, false)\n",
            to = "    backupLines, backupDamaged = previous, damaged\n    if backupLines ~= nil then updateBackup(lines, nil) end\n    local ok, complete, gone = pcall(loadedTail, lines, false)\n" } },
    { name = "短寫時拿壞備份補主檔", from = "if not backupLines or backupDamaged or", to = "if not backupLines or" },
    { name = "壞備份不讓 UI 補", from = "return ready and previous ~= nil", to = "return ready and previous ~= nil and not select(5, prepare())" },
    { name = "備份黏行直接補入", from = "and not findHeader(line, e + 1)", to = "" },
    { name = "備份不驗值", from = "and VALID[kind](string.sub(line, e + 1))", to = "" },
    { name = "複選空值也補", from = "return v ~= \"\" and (string.gsub", to = "return (string.gsub" },
    { name = "舊複選寫入已改型別的選項", from = "if current and current.type ~= kind then return nil end", to = "" },
    { name = "Java 反射例外當成 EOF", from = "if select(\"#\", ...) == 0 then return false end", to = "" },
    { name = "已知前綴短寫不回復", from = "rewrite(mainWriter, readMain, backupLines, lines, FILE)", to = "" },
    { name = "前綴不符也抹掉新值", from = "if keep[i] ~= backupLines[i] then return end", to = "" },
    { name = "原版截斷也覆寫完整備份", from = "if expected and (count ~= expected or", to = "if false and (count ~= expected or" },
    { name = "外部變更也洗掉", from = "local current = readBackup()", to = "local current = backupLines" },
    { name = "首次建立空檔後永久停用", from = "local failed = backupLines == false and readBackup()", to = "local failed = nil" },
    { name = "把註解也備份", from = "if lineMod(line, true) then", to = "if true then" },
    { name = "預修復失敗也說可寫", from = "return ready and previous ~= nil", to = "return true" },
    { name = "預修復漏檢備份中斷", from = "return ready and previous ~= nil", to = "return ready" },
    { name = "預修復時刷新備份", from = "local ready, _, _, previous = prepare()", to = "local ready, _, _, previous = prepare(); api:load()" },
    { name = "原版短讀不重載", from = "if ok and not complete then", to = "if false then" },
    { name = "原版再次漏讀仍准寫", from = "if not ok or not complete then", to = "if false then" },
    { name = "只核對整個未登記的 MOD", from = "if not owner or (not owner.dict[opt] and not (gone and gone[i])) then", to = "if not owner then" },
    { name = "重載後放行第一次讀到的舊選項", from = "and not (gone and gone[i])) then", to = "and not gone) then" },
    { name = "主檔讀到私檔", from = "local list = main:lines()", to = "do return readLines(getFileReader(FILE, false)) end local list = main:lines()" },
    { name = "GameFile 短讀不複核", from = "local check = main:lines()", to = "local check = list" },
    { name = "備份沿用舊 writer", from = "return getModStorage():writer(BACKUP)", to = "return getFileWriter(BACKUP, true, false)" },
    { name = "備份沿用舊 reader", from = "return readLines(storage:reader(name))", to = "return readLines(getFileReader(name, false))" },
    { name = "主檔寫入私檔", from = "return main:writer()", to = "return getFileWriter(FILE, true, false)" },
    { name = "少了主檔 API 仍安裝",
      from = "or not main or type(main.lines) ~= \"function\" or type(main.writer) ~= \"function\" or type(main.exists) ~= \"function\"",
      to = "or main and (type(main.lines) ~= \"function\" or type(main.writer) ~= \"function\" or type(main.exists) ~= \"function\")" },
    { name = "主檔少了 lines 仍安裝", from = "or not main or type(main.lines) ~= \"function\" or", to = "or not main or" },
    { name = "重載後舊選項照樣鎖存檔", from = "pcall(loadedTail, lines, gone)", to = "pcall(loadedTail, lines, false)" },
    { name = "少了私有 API 仍安裝", from = "    or type(getModStorage) ~= \"function\" then", to = "    then" },
    { name = "備份不讀舊根", from = "local exists = storage:exists(name)", to = "local exists = false" },
    { name = "私檔查詢失敗當不存在", from = "local exists = storage:exists(name)", to = "local exists = storage:exists(name) or false" },
    { name = "主檔查詢失敗當不存在", from = "local exists = main:exists()", to = "local exists = main:exists() or false" },
}

local function replaceOnce(src, from, to)
    local s, e = src:find(from, 1, true)
    if not s then return nil, "pattern not found: " .. from end
    if src:find(from, e + 1, true) then return nil, "pattern not unique: " .. from end
    return src:sub(1, s - 1) .. to .. src:sub(e + 1)
end

local function mutate(m)
    if m.whole then return { fix = "" } end
    local src, why = replaceOnce(SOURCES.fix, m.from, m.to)
    if not src then return nil, why end
    if m.extra then
        src, why = replaceOnce(src, m.extra.from, m.extra.to)
        if not src then return nil, why end
    end
    return { fix = src }
end

if arg and arg[1] == "--mutants" then
    local survived, broken = 0, 0
    for _, m in ipairs(MUTANTS) do
        local srcs, why = mutate(m)
        if not srcs then
            broken = broken + 1
            realPrint("  BROKEN    " .. m.name .. " — " .. why)
        else
            local ok, checks, failures = pcall(runSuite, srcs, true)
            print = realPrint
            if ok and failures == 0 then
                survived = survived + 1
                realPrint(string.format("  SURVIVED  %s（%d 項全綠）", m.name, checks))
            else
                realPrint(string.format("  KILLED    %s（%s）", m.name,
                    ok and (failures .. "/" .. checks .. " 項轉紅") or ("拋錯 " .. tostring(checks))))
            end
        end
    end
    realPrint("")
    realPrint(string.format("%d mutants, %d survived, %d broken", #MUTANTS, survived, broken))
    os.exit((survived == 0 and broken == 0) and 0 or 1)
end

local checks, failures = runSuite(SOURCES, false)
print = realPrint
realPrint("")
realPrint(string.format("%d checks, %d failed", checks, failures))
os.exit(failures == 0 and 0 or 1)
