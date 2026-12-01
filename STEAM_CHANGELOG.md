[h1]Minidoracat Fixes for B42 42.22.2-0.25.0[/h1]
[i]2026-12-01[/i]

[b]English summary[/b]
[list]
[*] Collecting eggs in multiplayer: if the nest box is already empty, the action now ends. No more server errors and no free Husbandry XP. With eggs in the nest, nothing changes.
[*] Stronger server-side validation for sledgehammer destruction in multiplayer: destruction that follows the vanilla rules is unaffected; targets that break them are refused. Build-cheat accounts are exempt; single player is unchanged.
[*] Mods that let the vanilla sledgehammer cursor destroy more targets are refused on those extra targets in multiplayer; mods that only adjust details (for example allowing basement walls) are unaffected.
[*] Admins: when pouring is blocked, the server log now names the items on both sides.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]多人遊戲撿蛋時巢已經空了，伺服器還繼續撿，出錯又白給畜牧經驗[/b]：現在巢空了動作就結束，不給經驗。伺服器更新 MOD 後就生效，玩家不用另外做什麼；單人遊戲本來就沒有這個問題。
[list]
[*] 巢裡有蛋時和原版相同。
[/list]
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]強化伺服器端驗證：大錘拆除照原版的規則檢查[/b]：多人伺服器上，不符合原版規則的大錘拆除會被拒絕。伺服器更新 MOD 後就生效；有建造作弊權限的帳號不受影響，單人遊戲不變。
[list]
[*] 讓原版大錘游標多拆一些東西的 MOD，多出來的部分在多人伺服器上會被拒絕；只調整判斷細節的 MOD（例如放行地下室的牆）不受影響。
[/list]
[*] [b]伺服器記錄檔：倒液體被中止時寫出兩邊是什麼物品[/b]：給伺服器管理員追查用，玩家看不到差別。
[list]
[*] 同一種組合每次開機記一行，最多 8 種。記錄行開頭和舊版相同。
[/list]
[/list]
