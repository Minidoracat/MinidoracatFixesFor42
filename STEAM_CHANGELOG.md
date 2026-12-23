[h1]Minidoracat Fixes for B42 42.23.0-0.35.0[/h1]
[i]2026-12-24[/i]

[b]English summary[/b]
[list]
[*] Animals can no longer be unloaded or grabbed from a trailer while its back is over water. They stay in the trailer, and "The door is blocked. (Water)" appears above your head.
[*] To unload them, move the trailer until its back is over land. Everywhere else works as before. In multiplayer, the server must update and restart first.
[*] Stronger server-side validation: multiplayer servers now limit which log files players' log lines go to, and how much each account can write. Normal play is well under the limits.
[*] Mods that name their own log file from the player's side: the file name now starts with FromClient_, and the server's own log file names are refused.
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]強化伺服器端驗證：限制玩家送來的紀錄寫到哪個檔、寫多少[/b]：多人伺服器的動作紀錄（ClientActionLog）和技能紀錄（PerkLog）照常寫，伺服器自己的紀錄檔不再收玩家送來的內容。伺服器更新 MOD 並重啟後生效，玩家不用另外做什麼；單人遊戲不變。
[list]
[*] 每個帳號能寫的行數、字數和新檔案數有上限。依一台多人伺服器兩週的紀錄，最忙的玩家用不到六分之一。
[*] 從玩家端自訂紀錄檔名的 MOD：檔名前面會多 FromClient_，只能用英文、數字、空白和 _、-、.，最長 64 字，結尾不能是點或空白。用伺服器自己的檔名（例如 admin）會被拒絕。
[*] 新檔案每次開機每個帳號最多 3 個、全場 20 個，用完要等重啟；行數和字數會隨時間補回來。
[/list]
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]車尾在水上時不能卸下拖車裡的動物[/b]：水上放不了動物，所以車尾在水上時不能卸下，也不能抓到手上，動物留在車上，頭上會顯示「門被擋住了. (水)」。把車移到車尾在陸地上的地方就能照常卸。多人遊戲在伺服器更新並重新啟動後生效；玩家也更新的話，一開始動作就會擋下。單人遊戲同樣生效。
[list]
[*] 陸地上的位置（貼牆、圍欄裡）都和以前一樣。
[/list]
[/list]
