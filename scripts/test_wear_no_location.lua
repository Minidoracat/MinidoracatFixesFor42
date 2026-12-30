-- MDFX_WearNoLocation 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_wear_no_location.lua [--mutants]
--
-- 照載本機遊戲的原版 ISWearClothing.lua；setWornItem 拿到 nil 部位就拋錯（引擎是 Java 例外）。
-- 驗證：對照組重現缺陷；沒有部位的跳過、什麼都不動、回 true、每種物品記一次而且有上限；有部位的和原版逐項相同；安裝端別。

local S = dofile("scripts/_stub.lua")

local SOURCES = {
    vanilla = S.vanilla("shared/TimedActions/ISWearClothing.lua"),
    guard = S.readFile(S.GUARD),
    fix = S.readFile(S.SERVER_FIXES .. "MDFX_WearNoLocation.lua"),
}

local function runSuite(srcs, check)
    local W

    -- f：class、tags、category、equip（canBeEquipped）、body（getBodyLocation）
    local function newItem(kind, f)
        local it = { _class = f.class or "InventoryItem", kind = kind }
        function it:getFullType() return "Base." .. self.kind end
        function it:hasTag(t) return f.tags ~= nil and f.tags[t] == true end
        function it:canBeEquipped() return f.equip end
        function it:getBodyLocation() return f.body end
        function it:getCategory() return f.category or "Item" end
        function it:getClothingItem() return nil end
        return it
    end
    local function newPlayer(hand)
        local p = { primary = hand, worn = {} }
        function p:getPrimaryHandItem() return self.primary end
        function p:setPrimaryHandItem(i) self.primary = i end
        function p:removeFromHands(i) if self.primary == i then self.primary = nil end end
        function p:setWornItem(location, i)
            -- 引擎：Java 方法拋例外只寫進記錄檔，Lua 這邊照樣往下走（MethodCaller.java:34-49）
            if location == nil then W.nowhere = (W.nowhere or 0) + 1 return end
            self.worn[location] = i
        end
        function p:getWornItem(location) return location ~= nil and self.worn[location] or nil end
        function p:getHumanVisual() return { getHairModel = function() return { contains = function() return false end } end } end
        function p:isTimedActionInstant() return false end
        return p
    end
    local function setup(opts)
        opts = opts or {}
        local side = opts.side or "server"
        S.reset({ server = side == "server" })
        MDFX_Guard = nil
        assert(load(srcs.guard, "=MDFX_Guard.lua"))()
        W = { init = {} }
        isClient = function() return side == "client" end
        Events = { OnGameBoot = { Add = function() end }, OnInitGlobalModData = { Add = function(fn) W.init[#W.init + 1] = fn end } }
        require = function() end
        ItemBodyLocation = setmetatable({}, { __index = function(_, k) return k end })
        ItemTag = { WEARABLE = "WEARABLE", REPLACE_PRIMARY = "REPLACE_PRIMARY" }
        ISBaseTimedAction = {}
        function ISBaseTimedAction:derive(kind)
            local cls = setmetatable({ Type = kind }, { __index = self })
            cls.__index = cls
            return cls
        end
        function ISBaseTimedAction.new(self, character) return setmetatable({ character = character }, self) end
        ISWearClothing = nil
        assert(load(srcs.vanilla, "=ISWearClothing.lua"))()
        W.vanilla = ISWearClothing.complete
        if opts.before then opts.before() end
        if opts.fix ~= false then assert(load(srcs.fix, "=MDFX_WearNoLocation.lua"))() end
    end
    local function wear(p, item) return pcall(function() return ISWearClothing:new(p, item):complete() end) end
    local function state(p)
        local parts = { tostring(p.primary and p.primary.kind) }
        for location, it in pairs(p.worn) do parts[#parts + 1] = location .. "=" .. it.kind end
        table.sort(parts)
        return table.concat(parts, ",")
    end

    local BAG = { class = "InventoryContainer", category = "Container" }
    local nowhere = {
        { "Plasticbag", BAG },
        { "Purse", { class = "InventoryContainer", category = "Container", body = "Back" } }, -- 包不看 getBodyLocation
        { "WearableJunk", { tags = { WEARABLE = true } } },
        { "SprayerWithoutLocation", { class = "InventoryContainer", tags = { REPLACE_PRIMARY = true } } },
        { "ShirtWithoutLocation", { category = "Clothing" } },
        { "DigitalClock", { category = "AlarmClock" } },
        { "BagMarkedNotWearable", { class = "InventoryContainer", equip = "", category = "Clothing" } },
    }
    local fine = {
        { "Schoolbag", { class = "InventoryContainer", equip = "Back", category = "Container" } },
        { "ManPackRadio", { tags = { WEARABLE = true }, equip = "Back" } },
        { "Sprayer", { class = "InventoryContainer", tags = { REPLACE_PRIMARY = true }, equip = "Back" } },
        { "BaseballCap", { category = "Clothing", body = "Hat" } },
        { "Watch", { category = "AlarmClock", body = "LeftWrist" } },
        { "OldStyleClothing", { category = "Clothing", body = "" } },
        { "OldStyleBag", { class = "InventoryContainer", equip = "", category = "Container" } },
        { "Hammer", { category = "Weapon" } },
    }

    -- 0 對照組 ─────────────────────────────────────────────────────
    setup({ fix = false })
    for i = 1, #nowhere do
        local item = newItem(nowhere[i][1], nowhere[i][2])
        W.nowhere = nil
        wear(newPlayer(item), item)
        check("0 原版：" .. item.kind .. " 拿不存在的部位去穿（引擎記一筆錯誤）", W.nowhere == 1, tostring(W.nowhere))
    end

    for _, side in ipairs({ "server", "sp" }) do
        -- 1 沒有部位 ───────────────────────────────────────────────
        for i = 1, #nowhere do
            setup({ side = side })
            local item, other = newItem(nowhere[i][1], nowhere[i][2]), newItem("Axe", {})
            for _, hand in ipairs({ item, other }) do
                local p = newPlayer(hand)
                local before = state(p)
                local ok, r = wear(p, item)
                check("1 " .. side .. " " .. item.kind .. "（手上是 " .. hand.kind .. "）：回 true、手上與身上都不動", ok and r == true and state(p) == before and not W.nowhere, state(p))
            end
            check("1 " .. side .. " " .. item.kind .. "：記一次、寫是哪種物品", #S.prints == 1 and S.printed("skipped Base." .. item.kind .. ",")
                and S.printed("See docs/fixes.md MDFX_WearNoLocation") and not S.printed(".lua:"), S.prints[1])
        end
        -- 2 有部位：和原版逐項相同 ────────────────────────────────
        for i = 1, #fine do
            local out = {}
            for j, fix in ipairs({ false, true }) do
                setup({ side = side, fix = fix })
                local item = newItem(fine[i][1], fine[i][2])
                local p = newPlayer(newItem("Axe", {}))
                local ok, r = wear(p, item)
                local ok2, r2 = wear(p, item) -- 已經穿著時
                out[j] = table.concat({ tostring(ok), tostring(r), tostring(ok2), tostring(r2), state(p), #S.prints }, " ")
            end
            check("2 " .. side .. " " .. fine[i][1] .. "：和原版逐項相同", out[1] == out[2] and out[2]:find("^true true"), out[1] .. " / " .. out[2])
        end
        setup({ side = side })
        local ok, r = wear(newPlayer(), nil)
        check("2 " .. side .. " 伺服器找不到那件：照原版回 false", ok and r == false and #S.prints == 0)
        -- 3 一起選 ────────────────────────────────────────────────
        setup({ side = side })
        local p = newPlayer()
        local cap = newItem(fine[4][1], fine[4][2])
        local r1 = select(2, wear(p, newItem(nowhere[1][1], nowhere[1][2])))
        local r2 = select(2, wear(p, cap))
        check("3 " .. side .. " 包排在前面，後面的衣服照穿", r1 == true and r2 == true and p.worn.Hat == cap)
        -- 4 安裝 ──────────────────────────────────────────────────
        local wrapped = ISWearClothing.complete
        check("4 " .. side .. " 載入當下就包好", wrapped ~= W.vanilla)
        assert(load(srcs.fix, "=MDFX_WearNoLocation.lua"))()
        for _, fn in ipairs(W.init) do fn() end
        check("4 " .. side .. " 重複載入不疊", ISWearClothing.complete == wrapped)
    end

    setup()
    for i = 1, 20 do wear(newPlayer(), newItem("Bag" .. i, BAG)) end
    check("5 最多記 8 種，最後一行說明到上限", #S.prints == 8 and S.printCount("Reached LOG_LIMIT=8") == 1 and S.prints[8]:find("LOG_LIMIT", 1, true) ~= nil, #S.prints)

    setup({ side = "client" })
    check("4 多人客戶端不包", ISWearClothing.complete == W.vanilla and #W.init == 0 and #S.prints == 0)
    setup({ before = function() ISWearClothing.complete = nil end })
    check("4 形狀不符：不包、印 NOT installed", ISWearClothing.complete == nil and S.printCount("NOT installed") == 1)
    setup({ before = function() ISWearClothing.complete = function() error("future vanilla problem") end end })
    local ok, err = wear(newPlayer(), newItem(fine[4][1], fine[4][2]))
    check("4 原函式的錯原樣外洩", not ok and tostring(err):find("future vanilla problem", 1, true) ~= nil and #S.prints == 0)
end

local F, G = "fix", "guard"
S.runMain(runSuite, SOURCES, {
    { name = "不載入修正", file = F, whole = true },
    { name = "跳過時回 false（後面的會被取消）", file = F, from = "                return true\n", to = "                return false\n" },
    { name = "不認包", file = F, from = "instanceof(item, \"InventoryContainer\") or ", to = "" },
    { name = "不認可背的東西", file = F, from = " or item:hasTag(ItemTag.WEARABLE)", to = "" },
    { name = "包退回去看衣服的部位", file = F, from = "if location ~= \"\" then return location == nil end", to = "if location == nil and item:getBodyLocation() == nil then return true end" },
    { name = "舊式空字串也當成沒有部位", file = F, from = "if location ~= \"\" then return location == nil end", to = "return location == nil or location == \"\"" },
    { name = "不看衣服", file = F, from = "category == \"Clothing\" or ", to = "" },
    { name = "不看手錶", file = F, from = " or category == \"AlarmClock\"", to = "" },
    { name = "不看類別", file = F, from = "(category == \"Clothing\" or category == \"AlarmClock\") and ", to = "" },
    { name = "找不到物品不交給原版", file = F, from = "if self.item == nil or not noLocation", to = "if not noLocation" },
    { name = "不印", file = F, from = "                report(self.item)\n", to = "" },
    { name = "同一種每次都印", file = F, from = "    seen[kind] = true\n", to = "" },
    { name = "沒有上限", file = F, from = " or kinds >= LOG_LIMIT", to = "" },
    { name = "單人不裝", file = F, from = "    solo = true,\n", to = "" },
    { name = "多人客戶端也裝", file = G, from = "if type(isClient) ~= \"function\" or isClient() then return end", to = "" },
})
