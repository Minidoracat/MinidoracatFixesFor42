[h1]Minidoracat Fixes for B42 42.23.0-0.48.0[/h1]
[i]2026-12-30[/i]

[b]English summary[/b]
[list]
[*] You can now pick up heavy items like ore and anvils straight from the ground: double-click them, press Take All, or drag them onto your hands. Before, they stayed on the ground.
[*] With no fertilizer left, the fertilize cursor is no longer lit. If it runs out while several crops are queued, the rest are skipped and your other actions go on.
[*] In singleplayer, an empty fertilizer bag no longer keeps fertilizing the remaining queued crops for free.
[*] Wearing clothes together with something that can't be worn, such as a purse, no longer causes an error. The clothes go on and the purse is skipped.
[*] All three are vanilla bugs. In multiplayer, the fixes work the next time you join, once the server has updated and restarted.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]從地上直接搬礦石、鐵砧這類重物，搬不起來[/b]：這是原版的問題，單人、多人都一樣。在物品欄的「地面」那一欄雙擊它、按「全部拿走」，或把它拖到手上，動作做完東西還在地上，兩手是空的。現在會直接拿到手上。右鍵選「裝備於雙手」本來就拿得起來。
[list]
[*] 手上已經抱著一件時，和原版一樣先放到腳邊，再拿新的這件。
[*] 兩個人同時搬同一件，先做完的人拿到，另一個人什麼都不變。隔著牆、太遠，或在不准你拿東西的安全屋裡，一樣拿不到。
[/list]
[*] [b]肥料用完了還能點施肥[/b]：這是原版的問題。身上只剩堆肥時，施肥的游標還是亮的，點了沒反應，遊戲還會一直出錯。現在沒有化肥，游標就不亮。
[list]
[*] 連續施好幾株、肥料中途用完時，剩下的幾株直接跳過，後面排好的其他動作照做。以前後面會全部取消。
[*] 單人遊戲以前肥料用完後，手上那個空袋還能把後面排好的幾株免費施完，現在和多人遊戲一樣會跳過。
[*] 袋子還在背包裡就連點好幾株也一樣，以前多點的那幾下會讓後面全部取消。
[*] 要用堆肥，一樣選單裡的「堆肥箱」，手上正拿著堆肥時也是；中途用完也會跳過。每株用多少、效果多大都不變。
[/list]
[*] [b]衣服和不能穿的包一起按「穿戴」，伺服器出錯[/b]：這是原版的問題。現在不能穿的跳過，衣服照穿。
[list]
[*] 伺服器的記錄檔會寫下是哪種物品，每種一次，方便服主追查。
[*] 以上三項，單人更新後就生效。多人遊戲在伺服器更新並重新啟動後，玩家下次連線就生效。
[/list]
[/list]
