--[[
MDFX_HeavyFromGround — 地上的重物可以直接搬到手上（多人伺服器＋單人）

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
`ISEquipHeavyItem:complete`（shared/TimedActions/ISEquipHeavyItem.lua:59-86）先放下手上的重物，再把東西從它所在的容器搬進主背包、拿到雙手。
它只會從容器搬，沒有處理地上的東西：
- 多人遊戲：伺服器找到地上那件物品時不替它設容器（ContainerID.java 的地面分支），`getContainer()` 是 nil，:63 拋錯。
- 單人遊戲：容器是物品欄「地面」那一欄。物品拿到手上，格子上的那個世界物件卻沒有移除；「地面」那一欄下次更新時又把它從玩家身上收回去
  （ISInventoryPage.lua:1697 的 AddItem）。
一般撿東西走的 `ISTransferAction:transferItem`（ISTransferAction.lua:134-163）有移除世界物件。

【後果】
多人遊戲從地面欄雙擊、「全部拿走」或拖到手上，去拿礦石、鐵砧、大石頭這類重物，做完動作東西還在地上、兩手是空的；手上原本的重物已經被放下。單人遊戲結果一樣，只是沒有錯誤。

【本補丁】
包裝 `new` 和 `complete`。動作建立時記下「這件在地上」的世界物件；完成時確認它還是同一個、還在格子上、玩家構得到，
就先用原版自己的 `transferItem` 從地上搬進主背包，再交給原函式做完（放下手上的重物、拿到雙手、同步）。
搬完會確認真的進了主背包才交給原函式（別的 MOD 可能讓 `transferItem` 不搬）。
以下情況回 false，這個動作什麼都不動（介面在它前面另排的「放下手上那件」早就做完，不倒回去），照原版被伺服器拒絕的動作處理：
- 那件已經被別人拿走、移到別的地方（含原本在箱子裡、做到一半掉到地上），或已經在別的玩家身上（兩個人同時搬同一件）。
- 不是引擎認定的重物、玩家在車上、隔著牆或隔太遠，或在不准拿東西的安全屋裡。判斷用的是物品欄「地面」那一欄自己的規則
  （ISInventoryPage.lua:1676-1688）。
- 背包裡已經有同一個編號的物品：引擎不會再加一件（ItemContainer.java:516-540），先搬就會不見。
單人不看回傳值，後面排著的動作照做。

【零行為差異】
不在地上的重物（背包、箱子、車廂）原樣交給原函式；只有「已經在別的玩家身上」改成拒絕，原版會把同一件變成兩個人都拿著。
不改動作時間、不加負重限制：原版從箱子搬重物也不看負重。

【不遮蔽不認識的錯誤】
只做前置判斷，不包 pcall；原函式與 `transferItem` 的錯原樣外洩。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`（`solo`：伺服器與單人）。多人客戶端不能包 `new`：引擎照 `new` 的參數名稱打包動作（NetTimedAction.java 的 set）。

【退場條件】
官方讓 `ISEquipHeavyItem:complete` 能處理地上的物品（移除世界物件、不依賴 `getContainer()`）。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

local NAME = "MDFX_HeavyFromGround"

local function say(key, message)
    MDFX_Guard.warnOnce(NAME .. ":" .. key, NAME .. ": " .. message .. " Further ones not logged this session. See docs/fixes.md " .. NAME)
end

local function refuse(self, why)
    say(why, "did not equip " .. (self.item and self.item:getFullType() or "an item") .. ", " .. why .. ". Nothing was moved.")
    return false
end

-- 還在格子上的世界物件；撿起來的物品可能留著舊的參照，那種的索引是 -1
local function worldObject(item)
    local o = item and item:getWorldItem()
    return o and o:getWorldObjectIndex() >= 0 and o or nil
end

-- 認最外層容器是不是別人的主背包（含裡面的袋子）；不能只看容器的 parent，卸下的袋子還留著原主
local function carriedByOther(container, item, character)
    local outer = item:getOutermostContainer() or container
    local owner = outer:getParent()
    return instanceof(owner, "IsoPlayer") and owner ~= character and owner:getInventory() == outer
end

MDFX_Guard.wrap({
    name = "heavyFromGround",
    class = "ISEquipHeavyItem",
    methods = { "complete", "new" },
    solo = true,
    build = function(originals)
        return {
            new = function(self, character, item, ...)
                local o = originals.new(self, character, item, ...)
                o.mdfxGround = worldObject(item)
                return o
            end,
            complete = function(self)
                local item, character, onGround = self.item, self.character, self.mdfxGround
                local container = item and item:getContainer()
                -- 在地上的多人沒有容器、單人是「地面」欄那個；同時又在別的容器裡是壞掉的狀態，搬了會變成兩件
                if worldObject(item) ~= onGround or onGround and container and container:getType() ~= "floor" then
                    return refuse(self, "it was taken or moved first")
                end
                if not onGround then
                    if not container then return refuse(self, "it is no longer there") end
                    if carriedByOther(container, item, character) then return refuse(self, "another player is carrying it") end
                    return originals.complete(self)
                end
                local here, square, inventory = character:getCurrentSquare(), onGround:getSquare(), character:getInventory()
                if not isForceDropHeavyItem(item) or character:getVehicle() or not here or not here:canReachTo(square)
                    or not SafeHouse.isSafehouseAllowLoot(square, character) then
                    return refuse(self, "the player may not take it from there")
                end
                if inventory:containsID(item:getID()) then return refuse(self, "the player already has an item with the same id") end
                ISTransferAction:transferItem(character, item, container or ItemContainer.new("floor", square, nil), inventory, nil)
                if item:getContainer() ~= inventory then
                    say("stuck", "could not pick " .. item:getFullType() .. " up from the ground, ISTransferAction did not move it. It was not equipped.")
                    return false
                end
                self.mdfxGround = nil -- 別的 MOD 包過 complete 時裡面還有一層本補丁，那一層照背包裡的物品處理
                say("moved", "picked " .. item:getFullType() .. " up from the ground before equipping it, vanilla does not.")
                return originals.complete(self)
            end,
        }
    end,
})
