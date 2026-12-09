--[[
MDFX_MissingFloorTexture — 42.22.2 原版地下室與部分地圖的地板整片是黑的

【缺陷】（行號為 42.22.2 原版與反編譯快照）
42.22.2 的 media/texturepacks/*.pack 刪掉了 floors_exterior_natural_01_* 大半的貼圖（只剩 _8–_11、_16、_17），
但 media/tile_definitions/newtiledefinitions.tiles 仍定義這些圖塊，原版地下室（media/binmap/*.pzby）與地圖也仍在用。
地圖放到沒貼圖的圖塊時，非 debug 的 CellLoader 對這個共用 sprite 呼叫 LoadSingleTexture("media/ui/missing-tile.png")
（CellLoader.java:301-311；debug 改用問號磚 missing-tile-debug.png）。.pzby 的 fixed2x 永遠是 true
（NewMapBinaryFile.java:701），所以原版的改名表 IsoChunk.Fix2x（IsoChunk.java:4940-4942，_0/_1/_2）套不到地下室，
也套不到標 fixed2x=true 的地圖 MOD。

【後果】
原版會隨機生成的 9 種地下室有缺貼圖的地板，看起來整片黑；本補丁修其中 7 種（lot_basement_house_E2_01–_05 的 _14、
lot_basement_house_32／_32_east 的 _18/_19），另 2 種各 1 格疊層片不處理。角色照常能走。原版世界有幾格（_18），
地圖 MOD 大量用到的草地 _0、碎石 _13 等同樣全黑。

【本補丁】
OnLoadedTileDefinitions（全部 tiledef 與 MOD tiledef 載完、地圖載入之前，IsoWorld.java:1985-1992）對下表 14 張地板：
從事件傳進來的 sprite manager 的 getNamedMap() 取 sprite（不新建），只有在 CellLoader 會改畫 missing-tile 的同一個條件下
（沒有貼圖、沒有 invisible 旗標）才呼叫 LoadSingleTexture(<替代貼圖>)，換完再看一次 hasNoTextures()。
這和引擎建這些 sprite、以及 CellLoader 補 missing-tile 是同一個呼叫：只換 sprite 的貼圖指標，名稱、id、屬性
（可站、腳步聲、地面材質）不變；存檔與封包只帶 sprite id 與名稱（IsoObject.java:1445-1468、:4716-4717），
不會寫進替代貼圖名，移除本 MOD 就回到原版。每次進世界 sprite 全部重建（IsoWorld.java:1920），每次都重做一次。
替代貼圖照 42.21 渲染的地圖 MOD 小地圖取樣出的原色挑最接近的現存貼圖（2026-12-09；_14 由使用者選定）。
每個 Lua 環境只印一行；攔到的張數記在 MDFX_MissingFloorTexture.replaced。

【與原版的差異】
原版畫成透明（看起來全黑）的這 14 種地板改畫相近的現存貼圖，不是原圖：_12、_14、_24 有看得出的色差。
debug 模式這 14 張不再出現問號磚。已經有貼圖的（地圖 MOD 自帶同名貼圖、別的 MOD 先換過、官方補回）一律不動。

【已知限制】
只修這 14 張：疊在別的地板上的邊緣片（_25–_28、_32–_35、_40–_43）、找不到原色的 _20/_21、floors_overlay_wood_01_*
不處理。不經 namedMap 的私有 sprite（Lua 的 IsoObject.new(sq, 名稱)、obj:setSprite(名稱)）修不到。
專用伺服器不執行（client/），伺服器本來就不畫圖。

【退場條件】
官方把這些貼圖放回貼圖包，或 tiledef 與原版地圖不再用到它們。逐張獨立：補回的那張自動不動作；
check_vanilla_alignment.py 的貼圖包條目轉 CHANGED 時刪掉那一列，14 張都補回就整支退場、留檔當保險。
]]

if MDFX_MissingFloorTexture then return end

local function say(message)
    print("[MinidoracatFixes] MDFX_MissingFloorTexture " .. message .. " See docs/fixes.md MDFX_MissingFloorTexture")
end

local event = Events and Events.OnLoadedTileDefinitions
if not (event and event.Add and IsoFlagType and IsoFlagType.invisible) then
    say("NOT installed: engine API shape changed; re-check docs/fixes.md.")
    return
end

local PREFIX = "floors_exterior_natural_01_"
-- { 缺貼圖的圖塊後綴, 替代貼圖 }；42.21 原色取樣見 docs/fixes.md
local STAND_INS = {
    { "0", "blends_natural_01_16" },
    { "1", "blends_natural_01_32" },
    { "2", "blends_natural_01_48" },
    { "12", "blends_natural_01_96" },
    { "13", "blends_street_01_48" },
    { "14", "floors_exterior_tilesandstone_01_3" },
    { "18", "blends_natural_01_64" },
    { "19", "blends_natural_01_64" },
    { "24", "blends_natural_01_0" },
    { "44", "blends_street_01_48" },
    { "48", "blends_street_01_48" },
    { "49", "blends_street_01_48" },
    { "50", "blends_street_01_48" },
    { "51", "blends_street_01_48" },
}

local G = { replaced = 0 }
local logged = false

local function apply(manager)
    local named = manager:getNamedMap()
    local replaced, missing = 0, nil
    for i = 1, #STAND_INS do
        local spr = named:get(PREFIX .. STAND_INS[i][1])
        -- 和 CellLoader 改畫 missing-tile 的條件相同；IsoSprite.invisible 是欄位，Lua 讀不到，讀同名旗標
        if spr and spr:hasNoTextures() and not spr:getProperties():has(IsoFlagType.invisible) then
            spr:LoadSingleTexture(STAND_INS[i][2])
            if spr:hasNoTextures() then
                missing = STAND_INS[i][2]
            else
                replaced = replaced + 1
            end
        end
    end
    return replaced, missing
end

event.Add(function(manager)
    local ok, replaced, missing = pcall(apply, manager)
    G.replaced = ok and replaced or 0
    if logged or (ok and replaced == 0 and not missing) then return end
    logged = true
    if not ok then
        say("could not run (" .. tostring(replaced) .. "); vanilla drawing kept.")
    elseif missing then
        say("gave " .. replaced .. " of " .. #STAND_INS .. " floor tiles a stand-in texture; stand-in texture "
            .. missing .. " is missing, those floors stay as vanilla draws them.")
    else
        say("gave " .. replaced .. " of " .. #STAND_INS .. " floor tiles without a texture a stand-in texture.")
    end
end)

MDFX_MissingFloorTexture = G
