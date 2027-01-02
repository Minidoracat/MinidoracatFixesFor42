--[[
MDFX_MilkAnimalGuard — 擠奶：裝滿一個容器後接著裝別種；桶子不是流體容器時直接結束

原版 `shared/TimedActions/Animals/ISMilkAnimal.lua`（42.23.0）。兩件事包在同一份守衛裡。

【缺陷一：裝滿之後挑不到下一個（2027-01-01，issue #12、卡 #983）】
`milk()` 裝滿手上那個之後自己找下一個（`:70-92`），兩步都漏了條件：

    :78      選「全部」時用 getFirstAvailableFluidContainer 找「空的，或主要裝這種奶的」，不看滿不滿
             （InventoryItem.java:5490-5501），找到的往往就是剛裝滿的那一個
    :81-91   再找同款的第一個沒滿的，不看裡面裝什麼

【後果】
- 同款裝完就停，別種空容器一滴都沒有：身上照順序有罐、罐、鍋、桶時只裝兩罐；排第一的已經滿了就一滴都不擠。
- 同款裡有一個裝著水，奶就倒進水裡。
- 右鍵「全部」一開始沒有桶子，第一下剛好受驚時 `stress()` 的 `:41` 對 nil 取值而拋錯。

【缺陷二：桶子不是流體容器】
`:70`（換桶後的 `:92`、倒奶的 `:41` 同形狀）只檢查桶子存不存在。`getFluidContainer()` 回 nil（伺服器以
`NetTimedAction.parse`（`NetTimedAction.java:142-171`）用物件 id 解析到的不是流體容器）時對 nil 取值，拋
`attempted index: isFull of non-table: null`（正式服 log 實據，爆發日 50–320 次、平常 0 次）。每個模擬事件都拋一次：
動畫演完、桶子沒有奶，動作掛著等逾時。

【本補丁】
1. 包 `milk`：桶子存在但沒有流體容器時，照原版「沒有可用容器」的方式結束（清進度條，伺服器 `forceComplete`、單人
   `forceStop`），不進原函式。攔在原函式之前，連 `:41` 一起擋掉；代價是剛好受驚時動物不加壓力、也不逃（原版在 `:28`、`:38` 先做這兩件才拋錯）。
   不把 `self.bucket` 清成 nil 去走原版的換桶：下一下受驚時 `:41` 會對 nil 取值。
2. 包 `stress`：原版 `milk()` 第一件事就是它（`:60`），只在這裡換桶。先讓原函式用手上那個判斷受不受驚（灑的、掉到地上的
   都是它，和原版相同，也只判一次）；沒受驚而且它已經滿了，才挑下一個放進 `self.bucket`。原版接著看到沒滿的桶子就直接擠，
   不再跑它自己的換桶。挑不到就回 true，讓原版照它自己的方式結束；交回去換桶會倒進裝水的那個。
   牛沒奶、背不動時也不挑，直接結束。
   右鍵「全部」一開始沒有桶子，所以先挑好再判受驚。

怎麼挑：先看原版自己會挑哪一個（拿假的動作、玩家與動物跑一次原函式，什麼都不擠），它挑的能用就用它的；
不能用才自己挑：沒滿、可以倒進倒出、裝得進這種奶、空的或只有這種奶；先找同款，選「全部」時才找別種。
範圍和原版一樣是主物品欄，背包裡的不算；指定單一容器時只續裝同款。

【不動的】
- 手上那個還沒滿就不插手，擠多少、給多少經驗、多久都照原版。右鍵選單照舊列出滿的容器。
- 正在裝的那個中途不在身上了：照原版裝完它。
- `milk` 不是原版檔的（`getFilenameOfClosure`；別的 MOD 換掉它，可能會從背包找容器）不替它挑，只留第 1 點並印一行。
  比本 MOD 晚包住它的（任務類 MOD 數奶量）不受影響。
- 不 pcall 原函式，它自己的錯原樣外洩。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua` 的 `wrap`＋`solo = true`：伺服器與單人安裝，多人客戶端不安裝（擠奶由伺服器做，
`:127`、`:200`）。復查後可能被包兩層：`mdfxMilk` 由最靠近原版的那一層 `milk` 設、第一個 `stress` 取走，換桶只做一次。

【退場條件】
官方自己挑得對時，第 2 點每次都用它挑的，不再印「picked the next container」；官方改用別的寫法時試挑跑不完，印一行
「NOT choosing containers」並整個交回原版。兩種都不用靠版號判斷。
第 1 點：`:70`／`:92` 改成「桶子存在**且**有流體容器」並修掉 `:41`。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

local VANILLA_FILE = "/media/lua/shared/timedactions/animals/ismilkanimal.lua"

local function isVanilla(fn)
    if type(getFilenameOfClosure) ~= "function" then return false end
    local ok, file = pcall(getFilenameOfClosure, fn)
    if not ok or type(file) ~= "string" then return false end
    local path = string.lower((string.gsub(file, "\\", "/")))
    return string.sub(path, -#VANILLA_FILE) == VANILLA_FILE and string.find(path, "/mods/", 1, true) == nil
end

-- 裝得進這種奶，而且不會混到別的。canAddFluid 不看滿不滿，也准許奶倒進水裡
local function fits(item, milk)
    local fc = item:getFluidContainer()
    return fc ~= nil and not fc:isFull() and fc:canPlayerEmpty() and fc:canAddFluid(milk)
        and (fc:isEmpty() or fc:isPureFluid(milk))
end

local function nothing() end
local function never() return false end

-- 原版自己會往哪一個擠：拿假的動作跑一次原函式，擠的那一刻記下桶子，不真的擠。回 (true, 桶子或 nil)；跑不完回 (false, 錯誤)。
-- 假的只給它 42.23.0 用到的查詢，碰不到真的牛、玩家與伺服器動作；碰得到的真物品只有裝滿那個的進度條，原版在 :73 歸零，正好也要
local function vanillaPick(self, vanillaMilk)
    local inv, data = self.character:getInventory(), self.animal:getData()
    local picked
    local probe = { all = self.all, bucket = self.bucket, stress = never, forceStop = nothing, netAction = { forceComplete = nothing } }
    local bag = {
        getFirstAvailableFluidContainer = function(_, milkType) return inv:getFirstAvailableFluidContainer(milkType) end,
        -- 同款裡有一件不是流體容器時原版會在 :86 拋錯（和缺陷二同一種壞物品）：先拿掉，才不會誤認成原版換了寫法
        getItemsFromFullType = function(_, kind)
            local all, good = inv:getItemsFromFullType(kind), {}
            for i = 0, all:size() - 1 do
                if all:get(i):getFluidContainer() then good[#good + 1] = all:get(i) end
            end
            return { size = function() return #good end, get = function(_, i) return good[i + 1] end }
        end,
    }
    local info = {
        getBreed = function() return data:getBreed() end,
        getMilkQuantity = function() return data:getMilkQuantity() end,
    }
    probe.character = { hasFullInventory = never, getInventory = function() return bag end }
    probe.animal = {
        getData = function() return info end,
        milkAnimal = function(_, _, bucket)
            picked = bucket
            probe.bucket = { sendSyncEntity = nothing }
        end,
    }
    local ok, err = pcall(vanillaMilk, probe)
    if not ok then return false, err end
    return true, picked
end

-- 試挑跑不完＝原版換了寫法：這個 session 不再替它挑。Kahlua 的 pcall 照樣留一筆錯誤紀錄，所以不重試
local retired = false
local chooses = false -- 已經有一層包在原版的 milk 外面

-- 回 (true, 下一個或 nil)；回 false＝這一下交回原版
local function nextBucket(self, vanillaMilk)
    local data = self.animal:getData()
    local milkType = data:getBreed():getMilkType()
    local milk = Fluid.Get(milkType)
    -- 沒奶、背不動、遊戲沒有這種流體：擠不出東西，不挑（挑了，受驚時會把它灑掉）
    if not milk or data:getMilkQuantity() < 0.1 or self.character:hasFullInventory() then return true, nil end

    local ok, theirs = vanillaPick(self, vanillaMilk)
    if not ok then
        retired = true
        MDFX_Guard.warnOnce("milkAnimalGuard:probe", "MDFX_MilkAnimalGuard: NOT choosing containers any more this session, vanilla ISMilkAnimal.milk does something new: "
            .. tostring(theirs) .. ". See docs/fixes.md MDFX_MilkAnimalGuard")
        return false
    end
    if theirs and fits(theirs, milk) then return true, theirs end

    local kind = self.bucket and self.bucket:getFullType()
    local list = self.character:getInventory():getAvailableFluidContainer(milkType)
    local found
    for i = 0, list:size() - 1 do
        local item = list:get(i)
        if fits(item, milk) then
            if item:getFullType() == kind then
                found = item
                break
            end
            if self.all and not found then found = item end
        end
    end
    if found then
        MDFX_Guard.warnOnce("milkAnimalGuard:next", "MDFX_MilkAnimalGuard: picked the next container (" .. found:getFullType()
            .. ") for milking; vanilla would have stopped or used one that is not suitable. Further occurrences suppressed this session. See docs/fixes.md MDFX_MilkAnimalGuard")
    elseif theirs then
        MDFX_Guard.warnOnce("milkAnimalGuard:stop", "MDFX_MilkAnimalGuard: no suitable container left, milking stopped; vanilla would have used one that is not suitable ("
            .. theirs:getFullType() .. "). Further occurrences suppressed this session. See docs/fixes.md MDFX_MilkAnimalGuard")
    end
    return true, found
end

MDFX_Guard.wrap({
    name = "milkAnimalGuard",
    class = "ISMilkAnimal",
    methods = { "milk", "stress" },
    solo = true,
    build = function(originals)
        local vanillaMilk = isVanilla(originals.milk) and originals.milk or nil
        if vanillaMilk then
            chooses = true
        elseif not chooses then
            MDFX_Guard.warnOnce("milkAnimalGuard:other", "MDFX_MilkAnimalGuard: NOT choosing containers, another mod replaced or wrapped ISMilkAnimal.milk before this one. See docs/fixes.md MDFX_MilkAnimalGuard")
        end
        return {
            milk = function(self)
                -- 已知壞形狀：桶子存在，但它不是流體容器（vanilla :70 對它 index nil）
                if not self.bucket or self.bucket:getFluidContainer() then
                    self.mdfxMilk = vanillaMilk
                    return originals.milk(self)
                end
                self.bucket:setJobDelta(0.0)
                if not isServer() then
                    self:forceStop()
                elseif self.netAction then
                    self.netAction:forceComplete()
                end
                MDFX_Guard.warnOnce("milkAnimalGuard", "ISMilkAnimal.milk: bucket has no fluid container; ending the action the vanilla way instead of crashing at ISMilkAnimal.lua:70. Further occurrences suppressed this session. See docs/fixes.md MDFX_MilkAnimalGuard")
            end,
            stress = function(self)
                local milk, old = self.mdfxMilk, self.bucket
                self.mdfxMilk = nil
                if not milk or retired then return originals.stress(self) end
                if old then
                    if originals.stress(self) then return true end
                    if not old:getFluidContainer():isFull() then return false end
                end
                local ok, new = nextBucket(self, milk)
                if ok then
                    if not new then return true end -- 讓原版的 milk() 照它自己的方式結束
                    self.bucket = new
                end
                if old then return false end
                return originals.stress(self)
            end,
        }
    end,
})
