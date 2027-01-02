-- MDFX_FixPartContent 離線自我檢查
-- 用法（repo 根目錄）： lua scripts/test_fix_part_content.lua [--mutants]
--
-- 照載本機遊戲的原版 shared/Vehicles/TimedActions/ISFixVehiclePartAction.lua（PZ_HOME 可改安裝目錄），修理、扣材料、寫內容量全由原版 complete 做；
-- 車輛零件照 Java 的形狀模擬：doInventoryItemStats 寫物品記著的內容量（VehiclePart.java:184-193），setContainerContentAmount 只壓在物品的額定容量內、
-- 不看車況（:383-404）。
-- 驗證：原版修液體零件會在扣完材料後拋錯；修正後做完、只修一次、內容量不變、全域變數放回原值；其他零件原樣交給原函式；
-- 別的錯放回變數後照丟；多人客戶端不裝；先載或後載的 MOD 包一層、重複載入、形狀不符。--mutants：逐一抽掉每道防線，確認至少一項檢查轉紅。

local S = dofile("scripts/_stub.lua")

local SOURCES = {
    vanilla = S.vanilla("shared/Vehicles/TimedActions/ISFixVehiclePartAction.lua"),
    fix = S.readFile(S.SERVER_FIXES .. "MDFX_FixPartContent.lua"),
}

local W
local function newPart(kind) -- liquid＝裝液體、items＝放物品、solid＝不是容器
    local item = { cond = 30, amount = 300, max = 1000, getCondition = function(self) return self.cond end }
    local vehicle = { updatePartStats = function() W.stats = W.stats + 1 end, updateBulletStats = function() end,
        transmitPartItem = function(_, p) W.sent[#W.sent + 1] = p end }
    local p = { kind = kind, cond = 30, amount = 300, item = item }
    function p:getVehicle() return vehicle end
    function p:setCondition(c) self.cond = c end
    function p:getCondition() return self.cond end
    function p:getMechanicSkillInstaller() return 5 end
    function p:doInventoryItemStats(it) if self:isContainer() then self:setContainerContentAmount(it.amount) end end
    function p:isContainer() return self.kind ~= "solid" end
    function p:getItemContainer() return self.kind == "items" and {} or nil end
    function p:getContainerContentAmount() return self.amount end
    function p:setContainerContentAmount(n)
        self.amount = math.max(math.min(n, self.item.max), 0)
        self.item.amount = self.amount
    end
    return p
end

local function runSuite(srcs, check)
    local boot
    local function resetEnv(side)
        S.reset({ server = side == "server" })
        isClient = function() return side == "client" end
        boot = {}
        Events.OnInitGlobalModData = { Add = function(fn) boot[#boot + 1] = fn end }
        W = { fixed = 0, sent = {}, stats = 0, to = 45 }
        part = nil
        require = function() end
        ISBaseTimedAction = { derive = function() return {} end }
        FixingManager = { fixItem = function(item) W.fixed = W.fixed + 1 item.cond = W.to end }
        assert(load(srcs.vanilla, "=ISFixVehiclePartAction.lua"))()
        ISFixVehiclePartAction.other = "keep"
    end
    local function loadFix() assert(load(srcs.fix, "=MDFX_FixPartContent.lua"))() end
    local function action(p) return { vehiclePart = p, item = p.item } end
    local function run(p) return pcall(ISFixVehiclePartAction.complete, action(p)) end
    local function recheck()
        S.fireBoot()
        for _, fn in ipairs(boot) do fn() end
    end

    -- 0 原版
    resetEnv("server")
    local p = newPart("liquid")
    local ok, err = run(p)
    check("0 原版修液體零件：修好、扣了材料才拋錯，沒送給玩家", not ok and tostring(err):find("part", 1, true) ~= nil and W.fixed == 1 and p.cond == 45 and #W.sent == 0, err)

    for _, side in ipairs({ "server", "single" }) do
        -- 1 修正
        resetEnv(side)
        loadFix()
        p = newPart("liquid")
        local ret
        ok, ret = run(p)
        check("1 " .. side .. "：做完、回 true、只修一次、更新一次、送出一次", ok and ret == true and W.fixed == 1 and W.stats == 1 and #W.sent == 1 and W.sent[1] == p, ret)
        check("1 " .. side .. "：內容量不變", p.amount == 300 and p.item.amount == 300)
        check("1 " .. side .. "：沒有留下全域變數、不印", part == nil and #S.prints == 0)
        W.to = 20
        p = newPart("liquid")
        ok = run(p)
        check("1 " .. side .. "：車況變低，內容量照原版不變", ok and p.cond == 20 and p.amount == 300)
        local theirs = newPart("liquid")
        theirs.amount = 7
        part = theirs
        p = newPart("liquid")
        ok = run(p)
        check("1 " .. side .. "：別的 MOD 留著同名變數：用的是正在修的零件，做完放回他的", ok and p.amount == 300 and theirs.amount == 7 and part == theirs)
        part = nil

        -- 2 其他零件
        for _, kind in ipairs({ "items", "solid" }) do
            p = newPart(kind)
            part = "theirs"
            local seen
            local real = FixingManager.fixItem
            FixingManager.fixItem = function(item) seen = part real(item) end
            ok, ret = run(p)
            FixingManager.fixItem = real
            check("2 " .. side .. "：" .. kind .. " 照原版、不換變數", ok and ret == true and p.amount == 300 and seen == "theirs" and part == "theirs")
            part = nil
        end
    end

    -- 3 別的錯與回傳值
    resetEnv("server")
    local calls = 0
    ISFixVehiclePartAction.complete = function() calls = calls + 1 error("some future vanilla problem") end
    loadFix()
    part = "theirs"
    ok, err = run(newPart("liquid"))
    check("3 別的錯照丟、只跑一次、變數放回", not ok and tostring(err):find("future vanilla problem", 1, true) ~= nil and calls == 1 and part == "theirs", err)
    part = nil
    resetEnv("server")
    ISFixVehiclePartAction.complete = function() return "other" end
    loadFix()
    ok, err = run(newPart("liquid"))
    check("3 回傳值原樣透傳", ok and err == "other")
    resetEnv("server")
    ISFixVehiclePartAction.complete = function() return "nopart" end
    loadFix()
    ok, err = pcall(ISFixVehiclePartAction.complete, {})
    check("3 沒有零件：交給原函式", ok and err == "nopart", err)

    -- 4 安裝
    resetEnv("server")
    local vanilla, outer = ISFixVehiclePartAction.complete, 0
    ISFixVehiclePartAction.complete = function(self) outer = outer + 1 return vanilla(self) end
    loadFix()
    recheck()
    p = newPart("liquid")
    ok, err = run(p)
    check("4 別的 MOD 先包了一層：原版那支照樣讀得到、修好、只跑一次", ok and err == true and outer == 1 and W.fixed == 1 and #W.sent == 1 and part == nil, err)
    resetEnv("client")
    local original = ISFixVehiclePartAction.complete
    loadFix()
    recheck()
    check("4 多人客戶端不裝", ISFixVehiclePartAction.complete == original)
    resetEnv("server")
    loadFix()
    local mine = ISFixVehiclePartAction.complete
    loadFix()
    recheck()
    check("4 重複載入不疊、其他成員不動", ISFixVehiclePartAction.complete == mine and ISFixVehiclePartAction.other == "keep")
    ISFixVehiclePartAction.complete = function(self) W.theirs = true return mine(self) end
    recheck()
    p = newPart("liquid")
    ok, err = run(p)
    check("4 後載 MOD 包一層再復查：兩邊都跑、仍只修一次", ok and W.theirs and W.fixed == 1 and p.amount == 300 and part == nil, err)
    resetEnv("single")
    ISFixVehiclePartAction = nil
    ok = pcall(loadFix)
    check("4 動作不存在：不炸、印 NOT installed", ok and S.printCount("NOT installed") == 1)
end

local MUTANTS = {
    { name = "不載入修正", file = "fix", whole = true },
    { name = "不給變數", file = "fix", from = "                part = mine\n", to = "" },
    { name = "給錯零件", file = "fix", from = "part = mine\n", to = "part = before or mine\n" },
    { name = "不放回", file = "fix", from = "                part = before\n", to = "" },
    { name = "放回 nil", file = "fix", from = "part = before\n", to = "part = nil\n" },
    { name = "吞掉別的錯", file = "fix", from = "if not ok then error(result) end", to = "" },
    { name = "出錯再跑一次", file = "fix", from = "if not ok then error(result) end", to = "if not ok then return originals.complete(self) end" },
    { name = "不包 pcall", file = "fix", from = "pcall(originals.complete, self)", to = "true, originals.complete(self)" },
    { name = "不查是不是容器", file = "fix", from = "not mine:isContainer() or ", to = "" },
    { name = "不查放不放物品", file = "fix", from = " or mine:getItemContainer()", to = "" },
    { name = "不查有沒有零件", file = "fix", from = "not mine or ", to = "" },
    { name = "單人不裝", file = "fix", from = "    solo = true,\n", to = "" },
    { name = "不回傳", file = "fix", from = "return result\n", to = "return\n" },
}

S.runMain(runSuite, SOURCES, MUTANTS)
