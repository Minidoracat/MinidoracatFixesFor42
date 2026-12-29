[h1]Minidoracat Fixes for B42 42.23.0-0.45.0[/h1]
[i]2026-12-29[/i]

[b]English summary[/b]
[list]
[*] Multiplayer: after you take a drawn sheet off a glass door, light and sight come through within about half a second. Before, the view stayed blocked until someone nearby moved a door or curtain.
[*] Multiplayer: queue sheets for several doors and windows and all of them go up. Before, only the first did.
[*] Multiplayer: queue several sheets to take down and all of them come down. Before, only the first did.
[*] Other actions queued behind them now run too. Each sheet still costs or returns exactly one, and walking away still stops the rest.
[*] These work as soon as you have the new version. A small server-side part starts with the server's next update and restart. If two players take down the same sheet, you get one sheet in total.
[*] Singleplayer never had these problems.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]多人遊戲拆掉玻璃門上拉著的床單，光線和視線還是被擋住[/b]：現在拆掉後約半秒內，光就照得進來，也看得到門外的殭屍和人，旁邊的隊友也是。玩家下載到新版就生效，伺服器不用重新啟動。
[list]
[*] 以前要等附近有人開關門或拉窗簾才會恢復。單人遊戲沒有這個問題。
[*] 每位玩家的電腦各自重算畫面，沒更新的隊友還是和以前一樣。
[/list]
[*] [b]多人遊戲連續替幾扇門窗掛床單，只掛上第一片[/b]：現在會照順序全部掛上，後面排好的其他動作也照做。
[list]
[*] 床單照樣一扇用一張，掛的速度不變。走開或取消時，和以前一樣中斷。
[/list]
[*] [b]多人遊戲連續拆幾扇門窗的床單，只拆第一片[/b]：現在會照順序全部拆掉，後面排好的其他動作也照做。
[list]
[*] 一片拿回一張，拆的速度不變。走開或取消時，和以前一樣中斷。
[*] 隊友先拆走你正在拆的那片時，你不會多拿到床單，會接著拆下一片。兩個人同時拆同一扇窗，合計只拿回一張。
[*] 玩家下載到新版就生效。伺服器端也有一小部分，下次更新並重新啟動時一起生效。
[/list]
[/list]
