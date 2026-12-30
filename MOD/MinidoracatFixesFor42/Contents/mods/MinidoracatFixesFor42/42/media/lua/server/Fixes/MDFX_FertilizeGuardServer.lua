--[[
MDFX_FertilizeGuardServer — 沒有肥料的那株直接跳過（多人伺服器＋單人）
玩家端那一半是 client/Fixes/MDFX_FertilizeGuard.lua；兩支合起來是 docs/fixes.md 的 MDFX_FertilizeGuard。

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
`ISFertilizeAction:complete`（shared/Farming/TimedActions/ISFertilizeAction.lua:59-77）不看手上這件是不是肥料、還在不在：
- 先排好幾株、肥料在前一株用完：伺服器找不到那件，`self.item` 是 nil，:62 拋錯，引擎拒絕這個動作，後面排的全部取消。
- 堆肥用完會變成空沙袋，排著的動作跟著換成那個空袋（ReplaceInventoryItemInContainerPacket.java）；手上拿著鏟子去點施肥也會排進來。
  不是堆肥的一律當化肥施（:62），然後把那件東西用掉（:67 → InventoryItem.java 的 Use）。

【本補丁】
包裝 `complete`：物品不在、不在任何地方了，或不是肥料也不是堆肥，就不施、不扣，回 true 接著做下一株。其餘原樣交給原函式。

【零行為差異】
有肥料或堆肥時完全照原版。

【不遮蔽不認識的錯誤】
只做前置判斷，不包 pcall；原函式的錯原樣外洩。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`（`solo`：伺服器與單人）。

【退場條件】
官方讓 `complete` 在沒有肥料時不拋錯、不施肥、不用掉別的物品。
]]

local NAME = "MDFX_FertilizeGuard"

MDFX_Guard.wrap({
    name = "fertilizeGuard",
    class = "ISFertilizeAction",
    methods = { "complete" },
    solo = true,
    build = function(originals)
        return {
            complete = function(self)
                if MDFX_Guard.isFertilizer(self.item, nil) then return originals.complete(self) end
                MDFX_Guard.warnOnce(NAME .. ":skipped", NAME .. ": skipped a crop, there was no fertilizer left for it (item="
                    .. (self.item and self.item:getFullType() or "none") .. "). Further ones not logged this session. See docs/fixes.md " .. NAME)
                return true
            end,
        }
    end,
})
