-- MDFX_MissingFloorTexture 離線自我檢查
-- 用法（repo 根目錄）: lua scripts/test_missing_floor_texture.lua [--mutants]
--
-- Java 端用 Lua 照形狀模擬：
--   * IsoSpriteManager.getNamedMap():get(名稱) 只查不建（HashMap.get）；全域 getSprite 會新建（IsoSpriteManager.java:47-49），被呼叫就記下
--   * IsoSprite.LoadSingleTexture(名稱)：disposeAnimation 後 texture = Texture.getSharedTexture(名稱)，貼圖包沒有就是 null
--     （IsoSprite.java:388-392、Texture.java:535-537）；hasNoTextures() 看 texture 是否為 null（:1359）
--   * getProperties():has(IsoFlagType.invisible) 讀 tiledef 的 invisible 旗標
--   * OnLoadedTileDefinitions 觸發時傳入 sprite manager（IsoWorld.java:1991）
-- 驗證：14 張照表換、已有貼圖／invisible／tiledef 沒有／表外的不動、替代貼圖不存在照原版、log 一行、
--       同一 Lua 環境第二次進世界照換、形狀不符印 NOT installed、重複載入只登記一次。
-- --mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local FIX = "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/client/Fixes/MDFX_MissingFloorTexture.lua"

local realPrint = print

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local SOURCES = { fix = readFile(FIX) }

-- 獨立於修復檔寫一份預期的對照表（設計稿 2026-12-09 定案）
local EXPECTED = {
    floors_exterior_natural_01_0 = "blends_natural_01_16",
    floors_exterior_natural_01_1 = "blends_natural_01_32",
    floors_exterior_natural_01_2 = "blends_natural_01_48",
    floors_exterior_natural_01_12 = "blends_natural_01_96",
    floors_exterior_natural_01_13 = "blends_street_01_48",
    floors_exterior_natural_01_14 = "floors_exterior_tilesandstone_01_3",
    floors_exterior_natural_01_18 = "blends_natural_01_64",
    floors_exterior_natural_01_19 = "blends_natural_01_64",
    floors_exterior_natural_01_24 = "blends_natural_01_0",
    floors_exterior_natural_01_44 = "blends_street_01_48",
    floors_exterior_natural_01_48 = "blends_street_01_48",
    floors_exterior_natural_01_49 = "blends_street_01_48",
    floors_exterior_natural_01_50 = "blends_street_01_48",
    floors_exterior_natural_01_51 = "blends_street_01_48",
}
-- 42.22.2 貼圖包也缺、但不在修補範圍的
local OUT_OF_SCOPE = { "floors_exterior_natural_01_20", "floors_exterior_natural_01_25", "floors_overlay_wood_01_50" }

-- ── 假 Java 端 ─────────────────────────────────────────────────────
local prints, handlers, getSpriteCalls, INVISIBLE

local function newSprite(name, texture, pack, invisible)
    local spr = { name = name, texture = texture, loads = 0 }
    function spr:hasNoTextures() return self.texture == nil end
    function spr:LoadSingleTexture(tex)
        self.loads = self.loads + 1
        self.texture = pack[tex] and tex or nil
        return self.texture
    end
    function spr:getName() return self.name end
    local props = {}
    function props:has(flag) return flag == INVISIBLE and invisible == true end
    function spr:getProperties() return props end
    return spr
end

-- opts.remove / textured / invisible：以圖塊名為 key；opts.packMissing：以貼圖名為 key
local function newManager(opts)
    opts = opts or {}
    local pack = {}
    for _, tex in pairs(EXPECTED) do pack[tex] = true end
    pack["floors_exterior_natural_01_8"] = true
    for tex in pairs(opts.packMissing or {}) do pack[tex] = nil end
    local map = {}
    local function add(name)
        if (opts.remove or {})[name] then return end
        local tex = (opts.textured or {})[name] and ("mapmod:" .. name) or nil
        map[name] = newSprite(name, tex, pack, (opts.invisible or {})[name])
    end
    for name in pairs(EXPECTED) do add(name) end
    for _, name in ipairs(OUT_OF_SCOPE) do add(name) end
    map["floors_exterior_natural_01_8"] = newSprite("floors_exterior_natural_01_8", "floors_exterior_natural_01_8", pack)
    local named = { get = function(_, name) return map[name] end }
    return { map = map, getNamedMap = function() return named end }
end

local function resetEnv(opts)
    opts = opts or {}
    prints, handlers, getSpriteCalls = {}, {}, {}
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
        prints[#prints + 1] = table.concat(parts, " ")
    end
    INVISIBLE = { "IsoFlagType.invisible" }
    IsoFlagType = opts.noFlag and {} or { invisible = INVISIBLE }
    Events = setmetatable({}, { __index = function(t, name)
        if opts.noEvent and name == "OnLoadedTileDefinitions" then return nil end
        local ev = { Add = function(fn)
            handlers[name] = handlers[name] or {}
            handlers[name][#handlers[name] + 1] = fn
        end, Remove = function() end }
        rawset(t, name, ev)
        return ev
    end })
    getSprite = function(name)
        getSpriteCalls[#getSpriteCalls + 1] = name
        return newSprite(name, nil, {})
    end
    MDFX_MissingFloorTexture = nil
end

local function fire(manager)
    local errs = {}
    for _, fn in ipairs(handlers.OnLoadedTileDefinitions or {}) do
        local ok, err = pcall(fn, manager)
        if not ok then errs[#errs + 1] = tostring(err) end
    end
    return errs
end

local function printCount(needle)
    local n = 0
    for i = 1, #prints do
        if prints[i]:find(needle, 1, true) then n = n + 1 end
    end
    return n
end

local function replaced()
    return MDFX_MissingFloorTexture and MDFX_MissingFloorTexture.replaced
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
    local function loadFix()
        return pcall(function() assert(load(srcs.fix, "=MDFX_MissingFloorTexture.lua"))() end)
    end
    local function session(envOpts, mgrOpts)
        resetEnv(envOpts)
        loadFix()
        local m = newManager(mgrOpts)
        return m, fire(m)
    end
    local function diff(m, want)
        local bad = {}
        for name, tex in pairs(want) do
            local spr = m.map[name]
            if not spr or spr.texture ~= tex or spr.name ~= name then
                bad[#bad + 1] = name .. "=" .. tostring(spr and spr.texture)
            end
        end
        table.sort(bad)
        return #bad == 0, table.concat(bad, ", ")
    end

    -- 1. 42.22.2 形狀：14 張沒貼圖、替代都在
    local m, errs = session()
    local same, why = diff(m, EXPECTED)
    check("1 14 張的貼圖逐列等於對照表、名稱不變", same, why)
    local onceEach = true
    for name in pairs(EXPECTED) do onceEach = onceEach and m.map[name].loads == 1 end
    check("1 每張恰一次 LoadSingleTexture", onceEach)
    check("1 replaced == 14、處理函式不拋錯", replaced() == 14 and #errs == 0, tostring(replaced()) .. " " .. table.concat(errs, " | "))
    check("1 一行 log、帶前綴與張數", printCount("[MinidoracatFixes] MDFX_MissingFloorTexture gave 14 of 14") == 1 and #prints == 1,
        table.concat(prints, " | "))

    -- 2. 地圖 MOD 已給 _0 貼圖：不動它
    m = session(nil, { textured = { floors_exterior_natural_01_0 = true } })
    local s0 = m.map.floors_exterior_natural_01_0
    check("2 已有貼圖的 _0 零呼叫、貼圖不變", s0.loads == 0 and s0.texture == "mapmod:floors_exterior_natural_01_0", s0.texture)
    check("2 其餘 13 張照換", replaced() == 13 and m.map.floors_exterior_natural_01_14.texture == "floors_exterior_tilesandstone_01_3")

    -- 3. tiledef 沒有 _14：不新建、其餘照換
    m, errs = session(nil, { remove = { floors_exterior_natural_01_14 = true } })
    check("3 沒新建 sprite（getSprite 零呼叫）、表內沒多出項目", #getSpriteCalls == 0 and m.map.floors_exterior_natural_01_14 == nil,
        table.concat(getSpriteCalls, ","))
    check("3 其餘 13 張照換、不拋錯", replaced() == 13 and #errs == 0 and m.map.floors_exterior_natural_01_51.texture == "blends_street_01_48",
        tostring(replaced()) .. " " .. table.concat(errs, " | "))

    -- 4. _13 有 invisible 旗標：和 CellLoader 一樣不碰
    m = session(nil, { invisible = { floors_exterior_natural_01_13 = true } })
    check("4 invisible 的 _13 不動", m.map.floors_exterior_natural_01_13.loads == 0 and m.map.floors_exterior_natural_01_13.texture == nil)
    check("4 其餘 13 張照換", replaced() == 13)

    -- 5. 貼圖包沒有替代貼圖 blends_street_01_48：那 6 張照原版、其餘照換
    m, errs = session(nil, { packMissing = { blends_street_01_48 = true } })
    local stillMissing = 0
    for name, tex in pairs(EXPECTED) do
        if tex == "blends_street_01_48" and m.map[name].texture == nil then stillMissing = stillMissing + 1 end
    end
    check("5 用 blends_street_01_48 的 6 張仍無貼圖", stillMissing == 6, stillMissing)
    check("5 其餘 8 張換好、replaced == 8、不拋錯", replaced() == 8 and #errs == 0 and m.map.floors_exterior_natural_01_14.texture ~= nil,
        tostring(replaced()))
    check("5 log 一行、寫出缺的替代貼圖名", printCount("stand-in texture blends_street_01_48 is missing") == 1 and #prints == 1,
        table.concat(prints, " | "))

    -- 5b. 8 張替代貼圖都不在：14 張都照原版，replaced == 0 也要印一行（不能靜默）
    local none = {}
    for _, tex in pairs(EXPECTED) do none[tex] = true end
    m, errs = session(nil, { packMissing = none })
    local allBlank = true
    for name in pairs(EXPECTED) do allBlank = allBlank and m.map[name].texture == nil end
    check("5b 14 張仍無貼圖、replaced == 0、不拋錯", allBlank and replaced() == 0 and #errs == 0, tostring(replaced()))
    check("5b 仍印一行、寫出缺的替代貼圖", printCount("is missing") == 1 and #prints == 1, table.concat(prints, " | "))

    -- 6. 表外的缺圖不動
    m = session()
    local untouched = true
    for _, name in ipairs(OUT_OF_SCOPE) do untouched = untouched and m.map[name].loads == 0 and m.map[name].texture == nil end
    check("6 表外的 _20、_25、floors_overlay_wood_01_50 不動", untouched)

    -- 7. 全部已有貼圖（官方補回）：零動作、零 log
    local all = {}
    for name in pairs(EXPECTED) do all[name] = true end
    m = session(nil, { textured = all })
    local noLoads = true
    for name in pairs(EXPECTED) do noLoads = noLoads and m.map[name].loads == 0 end
    check("7 官方補回時零呼叫、零 log、replaced == 0", noLoads and #prints == 0 and replaced() == 0, table.concat(prints, " | "))

    -- 8. 同一 Lua 環境第二次進世界（新的 manager）：照換，log 仍只一行
    resetEnv()
    loadFix()
    fire(newManager())
    local m2 = newManager()
    fire(m2)
    same, why = diff(m2, EXPECTED)
    check("8 第二次進世界照換", same and replaced() == 14, why)
    check("8 log 仍只一行", printCount("MDFX_MissingFloorTexture") == 1, table.concat(prints, " | "))

    -- 9. 形狀
    resetEnv({ noEvent = true })
    local ok = loadFix()
    check("9 沒有 OnLoadedTileDefinitions：印 NOT installed、不拋錯", ok and printCount("NOT installed") == 1)
    resetEnv({ noFlag = true })
    ok = loadFix()
    check("9 沒有 IsoFlagType.invisible：印 NOT installed、不登記", ok and printCount("NOT installed") == 1
        and handlers.OnLoadedTileDefinitions == nil)
    resetEnv()
    loadFix()
    errs = fire({})
    check("9 manager 沒有 getNamedMap：處理函式不外拋、印一行", #errs == 0 and printCount("could not run") == 1 and replaced() == 0,
        table.concat(errs, " | ") .. " / " .. table.concat(prints, " | "))
    resetEnv()
    loadFix()
    fire(newManager())
    fire({})
    check("9 先換好、之後一次出錯：replaced 歸零", replaced() == 0, tostring(replaced()))

    -- 10. 載入
    resetEnv()
    loadFix()
    loadFix()
    check("10 重複載入只登記一個處理函式", #(handlers.OnLoadedTileDefinitions or {}) == 1)
    resetEnv()
    loadFix()
    check("10 ResetLua（清掉全域與事件）後重載會再登記", #(handlers.OnLoadedTileDefinitions or {}) == 1 and MDFX_MissingFloorTexture ~= nil)

    return checks, failures
end

-- ── 主程式 ───────────────────────────────────────────────────────
local MUTANTS = {
    { name = "不載入修正", whole = "fix" },
    { name = "不看有沒有貼圖", from = "if spr and spr:hasNoTextures() and not", to = "if spr and not" },
    { name = "不看 invisible", from = " and not spr:getProperties():has(IsoFlagType.invisible) then", to = " then" },
    { name = "用 getSprite 查（會新建）", from = "local spr = named:get(PREFIX .. STAND_INS[i][1])",
        to = "local spr = getSprite(PREFIX .. STAND_INS[i][1])" },
    { name = "不檢查 sprite 存在", from = "if spr and spr:hasNoTextures()", to = "if spr:hasNoTextures()" },
    { name = "_14 換成別張", from = "\"floors_exterior_tilesandstone_01_3\"", to = "\"floors_exterior_tilesandstone_01_4\"" },
    { name = "換完不驗", from = "            if spr:hasNoTextures() then\n                missing = STAND_INS[i][2]\n            else\n"
        .. "                replaced = replaced + 1\n            end\n", to = "            replaced = replaced + 1\n" },
    { name = "不包 pcall", from = "local ok, replaced, missing = pcall(apply, manager)",
        to = "local ok, replaced, missing = true, apply(manager)" },
    { name = "拆形狀檢查", from = "if not (event and event.Add and IsoFlagType and IsoFlagType.invisible) then", to = "if false then" },
    { name = "拆重複載入保護", from = "if MDFX_MissingFloorTexture then return end\n", to = "" },
    { name = "不寫全域", from = "MDFX_MissingFloorTexture = G", to = "" },
    { name = "log 不節流", from = "if logged or (ok", to = "if (ok" },
    { name = "logged 也擋工作", from = "local function apply(manager)\n", to = "local function apply(manager)\n    if logged then return 0, nil end\n" },
    { name = "沒替換也印", from = " or (ok and replaced == 0 and not missing)", to = "" },
    { name = "替代貼圖全缺時靜默", from = "replaced == 0 and not missing)", to = "replaced == 0)" },
    { name = "出錯時不歸零", from = "G.replaced = ok and replaced or 0", to = "if ok then G.replaced = replaced end" },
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
