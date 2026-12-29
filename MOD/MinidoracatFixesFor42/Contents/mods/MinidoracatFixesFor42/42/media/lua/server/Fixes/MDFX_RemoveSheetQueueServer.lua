--[[
MDFX_RemoveSheetQueueServer — 多人遊戲裡連續拆幾扇門窗的床單，只拆第一片（伺服器端）
玩家端那一半是 client/Fixes/MDFX_RemoveSheetQueue.lua；兩支合起來是 docs/fixes.md 的 MDFX_RemoveSheetQueue。

【本補丁】（行號為 42.23.0 反編譯快照）
伺服器做完拆床單的動作前，先看那片窗簾還在不在格子上；已經不在就不給床單，動作照樣算做完。
原版拆門上的床單本來就會先看（IsoDoor.java:2381-2382），窗簾沒有（IsoCurtain.java:56-61）。其他情況原樣交給原函式。
- 對每一次拆窗簾都有效，不只是連續拆的時候；玩家自己關掉玩家端那一半也一樣。
- 不見的那片是 CoverAny 的遮布時，交給它自己的判斷（它會拒絕原版動作拆遮布）。
- 停用：伺服器放一個空檔 OFF_FILE（位置見 docs/fixes.md），重新啟動後整支不裝，完全照原版。

【退場條件】
docs/fixes.md MDFX_RemoveSheetQueue：官方讓 IsoCurtain.removeSheet 先看窗簾還在不在。
]]

local OFF_FILE = "MDFX_RemoveSheetQueue_off.txt"
local DOC = " See docs/fixes.md MDFX_RemoveSheetQueue"

local decided = false
MDFX_Guard.onServer(function()
    if decided then return end
    decided = true
    local ok, off = pcall(function() return getModStorage():exists(OFF_FILE) end)
    if off ~= false then -- 引擎那邊出錯時 pcall 照樣回 true、結果是 nil（MethodCaller.java:35-43）
        MDFX_Guard.warnOnce("removeSheetQueue:off", ok and off and "MDFX_RemoveSheetQueue is turned off by " .. OFF_FILE .. "; taking sheets down works as in vanilla." .. DOC
            or "MDFX_RemoveSheetQueue NOT installed: could not check for " .. OFF_FILE .. ": " .. tostring(off) .. "." .. DOC)
        return
    end
    MDFX_Guard.wrap({
        name = "removeSheetQueue",
        class = "ISRemoveSheetAction",
        methods = { "complete" },
        build = function(originals)
            return { complete = function(self, ...)
                local cover = MinidoracatCoverAny
                if instanceof(self.item, "IsoCurtain") and self.item:getObjectIndex() == -1 and not (cover and cover.coverOf and cover.coverOf(self.item)) then
                    MDFX_Guard.warnOnce("removeSheetQueue:gone",
                        "MDFX_RemoveSheetQueue: a curtain was already down when its action finished, no sheet given. Further ones not logged this session." .. DOC)
                    return true
                end
                return originals.complete(self, ...)
            end }
        end,
    })
end)
