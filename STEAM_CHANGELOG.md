[h1]Minidoracat Fixes for B42 42.23.0-0.47.0[/h1]
[i]2026-12-30[/i]

[b]English summary[/b]
[list]
[*] On some multiplayer servers you can now open the car door and get in when you stand next to a car but the game kept refusing. This happened after a car had just been driven or towed.
[*] Whether the longer reach applies depends on the server's settings. Other servers work as before, and you still can't open a door from really far away.
[*] For server admins: when the server refuses to install or remove a vehicle part, the log now says what was missing, such as a tool, the car key or an empty seat.
[*] Both changes work once the server has updated and restarted.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]多人伺服器上，人已經站在車旁卻打不開車門[/b]：部分伺服器現在開得了、也坐得進去。會不會放寬照伺服器設定決定，其他伺服器和以前一樣。伺服器更新並重新啟動後生效。
[list]
[*] 會發生在車子剛被開過或拖過，你畫面上的車和伺服器記的位置差了好幾格的時候。
[*] 離車真的太遠時還是打不開。其他車輛動作的距離都沒變。
[/list]
[*] [b]多人伺服器擋下拆裝車輛零件時，紀錄看不出原因[/b]：伺服器紀錄現在會寫明哪個條件不符，例如缺哪樣工具、座位裡有東西、有人坐著、缺車鑰匙、不會哪個配方。給伺服器管理員查問題用，伺服器更新並重新啟動後生效。
[list]
[*] 擋或不擋的規則完全沒變，玩家玩起來沒有差別。
[*] 同時不符幾項就寫幾項。查不出來時寫 cause unknown，例如車輛 MOD 用自己寫的檢查。
[/list]
[/list]
