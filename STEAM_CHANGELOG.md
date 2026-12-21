[h1]Minidoracat Fixes for B42 42.23.0-0.31.0[/h1]
[i]2026-12-22[/i]

[b]English summary[/b]
[list]
[*] Multiplayer: improved server-side validation. Deflating tires, refueling from a gas pump, hotwiring, removing burnt vehicles, opening doors and repairing lightbars are refused when they do not meet the vanilla menu conditions.
[*] Using the vanilla menu works as before. Get out of the vehicle to deflate tires, refuel from a pump, remove burnt vehicles or repair lightbars.
[*] If two players repair the same lightbar or remove the same burnt vehicle, the one who finishes last is refused; a refused lightbar stays in their inventory.
[*] Modded vehicles keep working: Tesla key card hood, AnyCar key making and dismantling, and filling tanker trailers from a pump were tested on a multiplayer server.
[*] Server-side only: it works once the server updates the mod and restarts; players do not need to do anything. Single player is unchanged.
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]強化伺服器端驗證：再加 6 個車輛動作照原版選單的條件檢查[/b]：輪胎放氣、從加油機加油、接線、移除燒毀車、開車門、修警示燈，在多人伺服器上不符合原版選單條件時會被拒絕。伺服器更新 MOD 並重啟後生效，玩家不用另外做什麼；單人遊戲不變。
[list]
[*] 照原版選單操作和以前一樣。放氣、加油機加油、移除燒毀車、修警示燈要先下車；做到一半車被開走、人已經不在車旁時不做。
[*] 兩人同時修同一個警示燈，或同時拆同一台燒毀車時，後完成的那位會被拒絕；警示燈留在他身上。
[*] 其他 MOD 的車照常使用：Tesla 車卡開前蓋、AnyCar 配鑰匙與拆車、油罐拖車從加油機灌油都在多人伺服器上測過。
[/list]
[/list]
