--[[
MDFX_FixPartContent — 修理車上裝液體的零件時，做到一半出錯（單人與多人伺服器）

【缺陷】（行號為 42.23.0 原版 Lua 與反編譯快照）
修理車輛零件的 `ISFixVehiclePartAction:complete`（shared/Vehicles/TimedActions/ISFixVehiclePartAction.lua:45-58）先修物品、
用掉材料、寫入新的車況，接著遇到「裝得了東西、但不是放物品的」零件（油箱、油罐、水罐）時，把內容量再寫一次、不超過額定容量。
這一行（:52）把 `self.vehiclePart` 寫成沒有定義的 `part`，拋錯。
【後果】
後面的車輛性能更新、把零件送給玩家（:54-56）、回報成功（:57）都沒做：材料用掉了，伺服器修好了，
多人遊戲的玩家看到的還是舊車況，動作被當成失敗、後面排著的跟著取消。
原版的車沒有能這樣修的液體零件，遇得到的是可以修油罐、水罐的 MOD 車。
【本補丁】
包 `complete`，只在零件是這一種時，讓原函式執行期間讀得到 `part`（＝正在修的零件），做完放回原來的值。
原函式只跑一次，修多少、用多少材料都是它算的；它丟出別的錯，放回之後原樣再丟。其他零件直接交給原函式。
用全域變數是因為原版那一行讀的就是全域；只換原版函式的環境（setfenv）碰不到已經被別的 MOD 包在裡面的那一支。
【安裝機制】
`shared/Fixes/MDFX_Guard.lua` 的 `wrap`，`solo = true`：專用伺服器與單人；多人客戶端不執行 `complete`。
【退場條件】
官方把那一行改成 `self.vehiclePart`。改了之後本補丁多放的變數沒有人讀，不影響結果。
]]

MDFX_Guard.wrap({
    name = "fixPartContent",
    class = "ISFixVehiclePartAction",
    methods = { "complete" },
    solo = true,
    build = function(originals)
        return {
            complete = function(self)
                local mine = self.vehiclePart
                if not mine or not mine:isContainer() or mine:getItemContainer() then return originals.complete(self) end
                local before = part
                part = mine
                local ok, result = pcall(originals.complete, self)
                part = before
                if not ok then error(result) end
                return result
            end,
        }
    end,
})
