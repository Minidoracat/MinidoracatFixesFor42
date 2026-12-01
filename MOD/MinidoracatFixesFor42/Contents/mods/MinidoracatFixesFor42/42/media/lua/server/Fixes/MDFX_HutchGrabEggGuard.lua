--[[
MDFX_HutchGrabEggGuard — 撿蛋時巢箱已經空了，伺服器照樣去拿下一顆

【缺陷】（行號為 42.22.2 原版 Lua 與反編譯快照）
多人遊戲撿蛋由伺服器拿蛋：`serverStart`（shared/TimedActions/Animals/ISHutchGrabEgg.lua:46-49）用
`emulateAnimEvent` 每 timePerEgg×20 毫秒送一次 "update"，`animEvent`（:51-61）每次無條件
`removeEgg(0)` → `hutch:sync()` → 給 1 點畜牧經驗 → `AddItem(egg)` → `sendAddItemToContainer`。
巢在撿的途中被清空（別人先撿走、小雞孵化拿掉蛋）時，
伺服器的下一次 "update" 打到空巢：`NestBox.removeEgg` 是 `eggs.remove(index)`（IsoHutch.java:1219-1221），
空清單拋 IndexOutOfBoundsException；Java 方法的例外被記 log 後 Lua 拿到 nil、照樣往下跑
（MethodCaller.java:29-43），`AddItem(nil)` 與 `sendAddItemToContainer` 又各拋一次。

【後果】
每次空拿 3 段例外，並給一次畜牧經驗；正式服同一次撿蛋有時連續出現許多次。單人巢空動作就停，不會發生。

【本補丁】
包裝 `ISHutchGrabEgg.animEvent`（只在 `isServer()`）。前置判準：只有 event 是 "update"、
巢箱在、而且 `getEggsNb()` 恰好是 0 時改道：照原版這一刻也會送的 `hutch:sync()` 同步一次，
再用原版擠奶等動作結束的寫法 `self.netAction:forceComplete()` 結束動作，不拿蛋、不給經驗。
其餘（有蛋、別的事件、巢箱是 nil、`getEggsNb()` 回 nil）一律原樣呼叫原函式；讀蛋數本身出錯時印一次，也照原版。

【零行為差異】
巢裡有蛋時完全照原版；改道的那一次原版只會拋錯、白給經驗，沒有拿到任何東西。
包在同一個函式外面、照呼叫前後蛋數計數的 MOD（例：任務的撿蛋計數）看得到的結果與原版相同。

【不遮蔽不認識的錯誤】
前置判準：只有讀蛋數那一步包 `pcall`，原函式不包，判準不吻合就原樣呼叫，原函式自己拋的錯原樣外洩。
巢箱是 nil 時原版自己拋錯，沒有實據，不承接。

【安裝機制】
`shared/Fixes/MDFX_Guard.lua`：`isServer()` 閘門、形狀檢查、marker 冪等、`OnGameBoot` 復查、診斷節流（一 session 一行）。

【退場條件】
官方在 `animEvent` 拿蛋之前檢查巢裡還有沒有蛋。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py` 確認 vanilla 形狀是否已變。
]]

MDFX_Guard.wrap({
    name = "hutchGrabEggGuard",
    class = "ISHutchGrabEgg",
    methods = { "animEvent" },
    build = function(originals)
        return {
            animEvent = function(self, event, parameter)
                local nest = self.nestbox
                if event ~= "update" or nest == nil then return originals.animEvent(self, event, parameter) end
                local ok, eggs = pcall(function() return nest:getEggsNb() end)
                if not ok then
                    MDFX_Guard.warnOnce("hutchGrabEggGuard:count", "MDFX_HutchGrabEggGuard could not read the nest box egg count; vanilla behavior kept: " .. tostring(eggs) .. ". See docs/fixes.md MDFX_HutchGrabEggGuard")
                    return originals.animEvent(self, event, parameter)
                end
                if eggs ~= 0 then return originals.animEvent(self, event, parameter) end
                if self.hutch then self.hutch:sync() end
                if self.netAction then self.netAction:forceComplete() end
                MDFX_Guard.warnOnce("hutchGrabEggGuard", "MDFX_HutchGrabEggGuard: the nest box was already empty when the server went to take the next egg; ended the action without taking one. Further occurrences suppressed this session. See docs/fixes.md MDFX_HutchGrabEggGuard")
            end,
        }
    end,
})
