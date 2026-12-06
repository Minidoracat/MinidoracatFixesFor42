[h1]Minidoracat Fixes for B42 42.22.2-0.28.0[/h1]
[i]2026-12-06[/i]

[b]English summary[/b]
[list]
[*] Multiplayer: improved server-side validation. Installing or uninstalling vehicle parts, adding or siphoning fuel, inflating tires, and opening, closing or smashing car windows are refused when they do not meet the vanilla menu conditions.
[*] Using the vanilla menu works as before. Get out of the vehicle to install or uninstall parts, add or siphon fuel, or inflate tires. To open or close a window, sit in that car.
[*] Repair Engine is now checked against the vanilla mechanics menu conditions too. Take Engine Parts and Repair Engine are refused while you sit in a vehicle. Admins are checked too.
[*] Locking or unlocking all doors needs you to sit in that car, as in the vanilla menu.
[*] Server-side only: it works once the server updates the mod; players do not need to do anything. Single player is unchanged.
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]強化伺服器端驗證：拆裝車輛零件、加油、抽油、輪胎打氣、開關與打破車窗照原版選單的條件檢查[/b]：多人伺服器上，不符合原版選單條件的這幾個車輛動作會被拒絕。伺服器更新 MOD 後就生效，玩家不用另外做什麼；單人遊戲不變。
[list]
[*] 照原版選單操作的情況和原版相同。拆裝、打氣、打破車窗做到一半車被開走、人已經不在那裡時不做；拆裝、加油、抽油、打氣要先下車；兩人同時把零件裝進同一個位置時，後完成的那位被拒絕、零件留在他身上；開關車窗要坐在這台車上。有機械作弊權限的帳號拆裝零件時照原版選單放行。
[*] MOD 車輛自己的拆裝條件（例：要鑰匙的零件）照樣生效；MOD 的油罐從自己的選單呼叫原版加油、抽油時照油箱檢查。
[/list]
[*] [b]強化伺服器端驗證：修理引擎也照原版機械選單的條件檢查；拿取引擎零件與修理引擎坐在車上時拒絕[/b]：兩人先後修同一具引擎時，引擎已修好之後才完成的那位被拒絕、不消耗引擎零件；動作結束時人不在引擎旁邊或坐在車上，不給零件、不修。管理員也照樣檢查。
[*] [b]強化伺服器端驗證：鎖／解鎖全部車門要坐在這台車上[/b]：和原版選單相同，坐在別台車上或沒坐在車上時，多人伺服器拒絕這個動作。
[/list]
