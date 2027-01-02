# Minidoracat Fixes

**By Minidoracat**

Project Zomboid Build 42 的常設修復合輯（client + server）。

只收「原版或熱門 MOD 壞掉、官方修好就退場」的防護。純修復——不改平衡、
不加物品、不加介面、不加設定選項；正常遊玩的行為不變，只在原本會炸掉的
地方乾淨接住、在原版讀到之前修好它留下的壞格子資料、拿掉原版內容沒變也照送的重複同步、不再讓多人客戶端對車底下已經踩爛的作物一直重送指令、讓原版的 MOD 設定檔不再黏行或被清空、省下原版每幀的多餘重算（充電器）與農作定期檢查裡重複的取物件、屠宰時抽到幾件肉就給幾件、雞舍沒有空位時讓雞留在手上、擠奶選「全部」時裝滿一種容器就接著裝別種、從地上直接搬重物時真的搬起來、沒有肥料時不再施肥、接著點的作物也真的治白粉病、一起穿戴時跳過不能穿的東西、用完的食材會從物品欄消失、抱著動物拿雞舍裡的雞時只放下一次、抱著發電機這類重物清血跡、上魚餌、改裝武器時也只放下一次、拆下釘好的鐵棒時照剩下的血量還耐久、替伺服器補上它漏掉的多人死亡、讓衝刺中死亡的多人角色照常倒下留下屍體、把多人遊戲裡掉到地板下的車放回地面、讓車子輾過屍體時的上推力道不再隨 FPS 變大、讓維修拖車與燒毀的車時照車的樓層找站的位置、把掉到地下室牆外的角色放回原來站的地方、替撞毀的郵務車補上零件的位置、讓 MOD 車油罐與水罐的修理做完最後幾步、把被配方用掉的袋子裡的東西放回袋子原本所在的地方、讓一天很長的多人伺服器全員睡著快轉時的體溫模擬不再失控、讓原版判錯方向的北向新款窗裝得回去、讓同一件家具搬很多次之後不會再不見、讓上過漆的家具搬起來再放下顏色還在、讓多人遊戲剛漆完的家具當場看得到顏色、讓漆過的木門和矮柵欄看得到顏色、把畫招牌時抄錯的藍色換回來、多人遊戲拆掉玻璃門上的床單後補算光線與視線、多人遊戲連續掛床單或拆床單時不再清掉後面排好的動作、伺服器開著時改物資稀有率立刻生效、讓別的 MOD 接在共用外套清單後面的物品會出現、讓皮革作坊的箱子抽得到大張皮革、把已經放到地上卻還留在穿戴清單的物品從穿戴拿掉、讓缺了幾片的多格物件用大錘敲得掉、替 42.22 貼圖包少了貼圖的 14 種地板換上相近的現存貼圖、讓多人伺服器撿蛋撿到空巢時結束動作、不再白給經驗、讓多人伺服器選魚時知道玩家正在收線、讓多人伺服器給閱讀效果前先查冷卻天數、讓語言和伺服器不同的玩家讀了食譜剪報也會做、把筆記本的鎖定狀態存進伺服器、把沒拿在手上的對講機改好的頻道存進伺服器、強化伺服器對健康作弊、大錘拆除、引擎（拿取零件與修理）、車輛動作（拆裝零件、油料、輪胎、接線、移除燒毀車、警示燈、車門車窗與鎖車門）、其他原版指令與玩家送來的紀錄的驗證，或讓存檔不會撐破引擎上限
（看得到的行為差異都登記在 docs/fixes.md 各項，例如沒人的區域裡，枯死／腐爛作物慢慢變成踩爛外觀的轉換會暫停
（`MDFX_FarmingGosPrune`），體型大、肉量基因又高的動物屠宰時不再多給肉、過了產期的死胎最多算足月大小（`MDFX_ButcherYieldCap`），雞舍沒有空位時放雞的動作會取消、雞留在手上（`MDFX_HutchFullGuard`），擠奶選「全部」時會一直裝到別種空容器也滿、跳過裝了水的（`MDFX_MilkAnimalGuard`），身上只剩堆肥時化肥游標不再亮（`MDFX_FertilizeGuard`），拆下的鐵棒照剩下的血量還耐久（`MDFX_MetalBarCondition`），用完的食材會消失（`MDFX_UsedUpIngredient`），多人遊戲「重新連線後舊角色又活過來」改成一律算死亡（`MDFX_DeathSync`），多人遊戲衝刺中死亡改成照常倒下、留下屍體（`MDFX_SprintDeathGuard`），多人遊戲的玩家讀完食譜剪報後，教同樣配方的雜誌會顯示為已讀（`MDFX_RecipeClipping`），筆記本的鎖頭要按「確認」才算數（`MDFX_NotebookLock`），多人遊戲拿在手上的對講機也能存兩個同名的頻道（`MDFX_RadioPreset`），原版畫成全黑的 14 種地板改畫顏色相近、但不是原圖的貼圖（`MDFX_MissingFloorTexture`），超過 30 FPS 時輾過屍體的上推力道每秒只推約 30 次，側傾和 30 FPS 差不多（`MDFX_CorpseBumpGuard`），沒有健康作弊權限的帳號不能再用它（`MDFX_HealthCheatPermission`），大錘拆除照原版的規則檢查，不符合的拒絕（`MDFX_SledgehammerGuard`），多人伺服器的拿取引擎零件與修理引擎照原版機械選單的條件檢查，不符合的拒絕（`MDFX_TakeEnginePartsGuard`），多人伺服器的拆裝車輛零件、加油抽油、加油機加油、輪胎打氣與放氣、接線、移除燒毀車、修警示燈、開車門、車窗與鎖車門照原版選單的條件檢查，不符合的拒絕（`MDFX_VehicleActionGuard`、`MDFX_LockDoorsGuard`），多人遊戲在沙盒的冷卻天數內重讀同一本小說、雜誌或漫畫不再降低無聊、不快樂與壓力（`MDFX_LiteratureCooldown`），多人伺服器收到原版指令時照原版介面的條件（本人、權限、距離、狀態）檢查，不符合的拒絕（`MDFX_ServerCommandGuard`），多人伺服器限制玩家送來的紀錄寫到哪個檔、寫多少（`MDFX_ClientLogGuard`），車尾在水上時不能從拖車卸下動物，動物留在車上（`MDFX_TrailerAnimalWaterGuard`），撞毀的郵務車拆得了零件、貨廂打得開（`MDFX_WreckAreas`））。每一項修復都在
[docs/fixes.md](docs/fixes.md) 登記症狀、根因、修法、驗證方式與可退場條件；遊戲更新後跑
`python scripts/check_vanilla_alignment.py` 一鍵確認各修復的 vanilla 前提是否仍成立。

與 `MinidoracatFixPrivate`（`MinidoracatFixMultipleFor42` repo，client + server 兩端的
TimedAction／多人同步修復）的分工是**發佈管道**，不是端別：那支是私有、非 workshop，
只能裝在自己的伺服器上，玩家客戶端吃不到；本 MOD 是 **workshop 公開**，
玩家會實際載入的那一半。

## 目前收錄

| 修復 | 端 | 症狀 |
|------|----|------|
| `MDFX_ButcherMeatRatio` | server | 屠宰某些動物屍體（modData 缺 `meatRatio`，多為動物 MOD 產物）時 `ButcheringUtil.lua:70` 串接 nil 拋錯，連鎖 NetTimedAction NPE；玩家花完整段動作一塊肉都拿不到，該動物永遠屠宰不了 |
| `MDFX_ButcherYieldCap` | server（多人伺服器與單人） | 屠宰體型大、肉量基因又高的動物時，給的件數比抽到的多：`giveMeatModified` 每一級照「件數 × 品質機率」給，機率（`getPartChance`，基本機率 × 體型 × 肉量基因 × 屠宰等級）沒有上限，超過 100% 就多給。過了產期的懷孕動物死後，死胎體型是「懷孕天數 ÷ 孕期 ÷ 2」，也沒有上限。機率最多算 100%、比例最多算 1；每一級都沒超過 100% 時和原版逐件相同，不加肉量上限 |
| `MDFX_ReloadSpeedGuard` | shared | **已退場**（42.23 官方補上三處缺值檢查；補丁先呼叫原版、原版沒出錯就不介入，保留為 regression 保險）。42.20～42.22：手持非槍械物品＋穿彈藥背帶（或 RELOAD_FAST 裝備）對彈匣裝彈，`ISReloadWeaponAction.lua:95` 對非武器呼叫 `getMagazineType` 拋錯；42.22 起穿肩掛槍套、胸掛或愛麗絲揹帶、沒穿彈藥背帶時，裝填左輪、散彈槍等不吃彈匣的槍，`:100`／`:102` 對 nil 的背帶取值拋錯。兩種都讓裝彈流程沒開始就中斷，「按了沒反應」 |
| `MDFX_PetAnimalGuard` | server | 撫摸動作送到伺服器時動物已死亡／卸載，3 秒後 `ISPetAnimal.lua:88` 對 nil 拋錯；比照 vanilla 自家寫法乾淨結束動作 |
| `MDFX_WorldObjectCheckWeapon` | server | **已退場**（42.21 官方把 `checkWeapon` 搬到 shared 的 `ItemUtils.checkWeapon`；補丁偵測到就不安裝，保留為 regression 保險）。42.20.4：工具在最後一擊剛好用壞時，`ISWorldObjectContextMenu.checkWeapon` 在 dedicated server 上不存在，`ISDestroyStuffAction.lua:312`／`ISPickUpGroundCoverItem.lua:35`／`ISRemoveBush.lua:79` 拋錯；動作沒收尾、壞工具不卸裝 |
| `MDFX_MilkAnimalGuard` | server（多人伺服器與單人；多人客戶端不安裝） | 擠奶選「全部」時，裝滿一種容器就停，別種空容器一滴都沒有；排第一的已經滿了就完全擠不了；同款裡有一個裝著水，奶就倒進水裡。原版 `ISMilkAnimal:milk`（`:76-91`）找下一個容器時，第一步不看滿不滿、第二步不看裡面裝什麼。改成接著裝下一個裝得下、不會混到別的東西的容器，同款優先；右鍵指定單一容器時照舊只續裝同款。另外，桶子已不是流體容器時 `:70` 對 nil 解參考，擠奶動畫演完、桶子沒有奶：改成正常結束 |
| `MDFX_ConsolidateDrainableGuard` | server | `ISConsolidateDrainable.lua:33/35` 先扣來源再填目的物、中間不驗型別；目的物缺 `setUsedDelta` 時形成部分更新（液體憑空消失）。在扣來源之前中止，伺服器記一行兩邊的物品類型（每種組合一行，每次開機最多 8 種） |
| `MDFX_ClothingExtraGuard` | server | **已退場**（42.23 官方讓 `complete()` 先檢查 `isValid()`；衣物不在時補丁回同樣的 false，保留為 regression 保險）。42.20～42.22：`ISClothingExtraAction:complete` 缺 `isValid:6` 那道 nil guard，`:67` 對 nil 衣物解參考 |
| `MDFX_MoveablesActionGuard` | server | `ISMoveablesAction.lua:308` 在 `place` 模式對 nil 物品解參考；只有 log 噪音（引擎本來就當動作被拒） |
| `MDFX_LockDoorsGuard` | server | `ISLockDoors.lua:46` 對 `VehiclePart` 做 `..` 拋錯，且上鎖迴圈邊走邊寫；車門只鎖到一半。`42.22.2-0.28.0` 起多人伺服器另照原版選單檢查角色坐在這台車上，不符的拒絕、一扇門都不動，每次拒絕在伺服器記一行（額度同 `MDFX_TakeEnginePartsGuard`） |
| `MDFX_GiveWaterAnimalGuard` | server | 餵水動作送到伺服器時找不到那隻動物或玩家的水容器（`self.animal`／`self.item` 為 nil）：原版伺服器時長 -1、每 400 ms 模擬一次事件，`ISGiveWaterToAnimal.lua:85`／`:86` 每次都拋錯，動作停不下來（最久 30 分鐘；水容器 nil 時還會白白把動物餵到不渴）。改成結束並拒絕動作，每個動作在伺服器記一行玩家與位置供追查（每次開機最多 20 行） |
| `MDFX_AnimalCompleteGuard` | server | 牽繩、拴樹、裝拖車、手餵送到伺服器時找不到那隻動物：四個動作的 `complete` 各對 nil 拋錯一次（`ISAttachAnimalToPlayer.lua:42`、`ISAttachAnimalToTree.lua:42`、`ISAddAnimalInTrailer.lua:76`、`ISFeedAnimalFromHand.lua:46`）。改成回 false 直接拒絕，同樣每個動作記一行玩家與位置 |
| `MDFX_HutchGrabEggGuard` | server | 多人撿蛋由伺服器每 800 ms 拿一顆（`ISHutchGrabEgg.lua:51-61`），不看巢裡還有沒有蛋；撿的途中巢被清空（別人先撿走、孵化）時，伺服器對空巢 `removeEgg(0)`，每次三段錯誤（`IndexOutOfBoundsException` 加兩段 nil），還給和拿到一顆蛋相同的畜牧經驗。伺服器要拿蛋時巢是空的，就照原版同步一次雞舍並結束動作，不拿蛋、不給經驗，每次開機記一行；巢裡有蛋時照原版 |
| `MDFX_FarmingSyncDedupe` | server | 伺服器每載入一塊地圖區域，原版就對區域內每株作物固定送名稱／sprite／modData 三包（`SPlantGlobalObject.lua:51-55`、`:82-86`；這時客戶端還沒有那個 chunk，收到就丟），之後每 10 遊戲分鐘再對翻土、枯死、腐爛的作物整份重送（`:775`），值沒變也送；改成有變才送 |
| `MDFX_FarmingCheckPlantOnce` | server | 原版 `SFarmingSystem:checkPlant`（`SFarmingSystem.lua:236-251`）每 10 遊戲分鐘把全部作物（含沒載入、已踩爛的）走兩遍，每輪都呼叫兩次結果相同、跨到 Java 的 `getLuaObjectByIndex`；改成每輪取一次，檢查的順序、次數與時間點同原版。連同 `MDFX_FarmingSyncDedupe` 改成逐鍵比較，約 1.2 萬株作物的實機測試裡整個 `EveryTenMinutes` 的中位數從 122 ms 降到 76 ms |
| `MDFX_FarmingGosPrune` | server | 原版把載入過的每株作物（枯死、被踩爛、已收成的也算）永久留在 `gos_farming.bin`；檔案超過引擎固定的 10 MiB 存檔緩衝時被截成 0 byte，下次開機整個農作物系統清空。沒人的區域裡這類作物暫時移出存檔，區域載入時從地圖物件原樣重建；原版失去登記後回不來的踩爛／已收成作物也一併重新登記 |
| `MDFX_FarmingClockBackup` | server | `gos_farming.bin` 讀不到時農作物時鐘 `hoursElapsed` 歸零；每 10 遊戲分鐘另存一份，讀檔失敗時還原 |
| `MDFX_FarmingStallHeal` | server | 時鐘歸零後重新登記的作物帶著舊時鐘的 `nextGrowing`，卡住不長（原版補救只在 `stateToIsoObject`，下雨或澆水就失效）；定期檢查時把遠到不可能的 `nextGrowing` 拉回 |
| `MDFX_ModOptionsPersist` | client | 原版儲存時會把沒載入的 MOD 設定黏在一起，主選單沒建立選項就按套用還可能清空整份檔案。讀取時拆開黏行，儲存前保留未註冊的設定；整個 MOD 的設定不見時從備份補回。主檔是遊戲共用的 `Zomboid/Lua/ModOptions.ini`；Fixes 的備份存在 `Zomboid/mod_storage/minidoracatfixesfor42/`，從 42.22 升級、新位置還沒有備份時沿用 `Zomboid/Lua/` 的舊備份。重設前請先看 `docs/fixes.md` 的備份說明。 |
| `MDFX_HutchFullGuard` | server（多人伺服器與單人） | 把手上的雞放進雞舍，動作完成時已經沒有空位：引擎不放、回 false，原版 `ISPutAnimalInHutch.complete` 不看回傳值就把手上的動物移除，雞就不見了。走過去的途中被放滿、兩人搶最後一格會遇到；母雞在巢箱下蛋時也會，她的位置還留著，選單只數棲架上的隻數。放之前先照引擎的規則看有沒有空位，沒有就取消動作、雞留在手上，並在那位玩家頭上顯示原版那句「雞舍已滿」；有空位時照原版 |
| `MDFX_HutchGrabOnce` | client（單人與多人） | 雙手抱著動物、動物屍體、發電機或雙手武器時，按雞舍棲架的「拿取」：手上的放下了，雞舍裡那隻卻沒抱起來。原版 `ISHutchRoost:onButtonGrab` 對主手、副手各排一次放下，沒比是不是同一件；第一次放完手就空了，第二次做不成，把後面的抱起一起清掉（多人的伺服器另外記一段 `isTwoHandWeapon of non-table: null`；多人的雙手武器只是多等一次）。讓原版照樣排完，兩次放下是同一件就拿掉還沒開始的第二次；兩手不同件、只有一手、空手照原版。玩家可在自己電腦放空檔 `Zomboid/mod_storage/minidoracatfixesfor42/MDFX_HutchGrabOnce_off.txt` 關掉 |
| `MDFX_EquipDropOnce` | client（單人與多人） | 雙手抱著發電機、動物、動物屍體、礦石、鐵砧這類重物時，點清理汙漬（血跡）、清除塗鴉、上魚餌、拆魚餌、更換魚鉤、更換魚線、升級武器、從車子抽取汽油：重物放下了，事情沒做，要再點一次。原版 `ISInventoryPaneContextMenu.equipWeapon` 每裝備一件就替主手的重物排一次放下，這些選單一次裝備兩件，同一件排了兩次；第一次放完手就空了，第二次做不成，把後面的動作全部清掉（多人的伺服器另外記一段 `isTwoHandWeapon of non-table: null`）。讓原版照樣排完，前面已經排了放下同一件、之後沒再拿起它，才拿掉還沒開始的第二次；手上不是重物時不介入，換武器照原版。加油機一次裝幾桶也走同一處，一起修好。玩家可在自己電腦放空檔 `Zomboid/mod_storage/minidoracatfixesfor42/MDFX_EquipDropOnce_off.txt` 關掉 |
| `MDFX_HeavyFromGround` | server（多人伺服器與單人；多人客戶端不安裝） | 從物品欄「地面」那一欄雙擊、「全部拿走」或拖到手上，去拿礦石、鐵砧、大石頭這類重物：原版 `ISEquipHeavyItem:complete`（`:59-86`）只會從容器搬，多人伺服器解析到的地上物品沒有容器，`:63` 拋錯，東西留在地上、手上原本的重物已經放下；單人沒移除地上的世界物件，「地面」那一欄一更新又把東西從手上收回地上。完成時先確認還是同一件、還在地上、玩家可以拿，用原版的 `transferItem` 撿進主背包，再交給原函式拿到手上；不行就取消、什麼都不動 |
| `MDFX_FertilizeGuard` | client＋server（單人與多人；伺服器那支是 `MDFX_FertilizeGuardServer.lua`） | 化肥用完、身上只剩堆肥時，施肥游標照亮（`ISFarmingMenu.lua:1368`），點下去卻只拿化肥，拿不到就把手上那件或 nil 排進動作；連排幾株、肥料中途用完時，後一株在 `ISFertilizeAction.lua:62` 拋錯、再後面全部取消；手上不是肥料的東西會被當肥料用掉。玩家端換不到肥料就不亮、不排；伺服器端沒有肥料的那株不施、不扣，接著做下一個。有肥料時照原版 |
| `MDFX_MildewCure` | client（單人與多人） | 治白粉病只有選單點的第一株有效，用游標接著點的都沒治到、除霉噴霧照樣用掉；手把從第一株起就沒治到。原版游標那支 `onMildewCureSquareSelected`（`ISFarmingMenu.lua:729`）排動作時把病名寫成蠅害 `"Flies"`。只讓那支函式排的動作改成治白粉病；治多少、用多少、動作時間都照原版，蠅害、蛞蝓、蚜蟲的治療沒有改 |
| `MDFX_WearNoLocation` | server（多人伺服器與單人；多人客戶端不安裝） | 選了衣服和不能穿的包一起按「穿戴」時，原版整批排進來；`ISWearClothing:complete`（`:116-121`）用 `~= ""` 判斷能不能穿，沒有部位的回 nil 也算能穿，拿 nil 去穿而拋錯。沒有部位的跳過、其他照穿，伺服器記一行物品類型（每種一行，每次開機最多 8 種） |
| `MDFX_UsedUpIngredient` | server（多人伺服器與單人；多人客戶端不安裝） | 有些食材用完後還留在物品欄，重量變成負的。包 `ISAddItemInRecipe:complete`（把食材加進料理的完成端）：原函式做完後，剛加進去的那一份如果已經用完、卻還在容器裡，就移除它。還有剩的、設定成用完也留著的不動；空罐由原版給，不多給也不少給 |
| `MDFX_HutchNullSlotGuard` | client | 42.21 的 `IsoHutch.removeFromWorld` 對雞舍每一格的值呼叫 `removeFromUpdateLists()`、沒有 null 檢查，而多人客戶端自己的動物同步會在格位留下 null（母雞進巢箱下蛋、換格；`NetworkPlayerAI.parse`、`AnimalUpdatePacket.parse`）。走路、開車離開或傳送讓雞舍所在的 chunk 卸載時 NPE，玩家被踢回主選單。每幀把已登記雞舍的 null 格移除；只在多人客戶端執行，附近沒有雞舍時不做事。42.22 官方已修掉 NPE，null 格仍會留下：本修復保留，讓雞舍「已滿」判斷與畜牧區動物數不算 null 格 |
| `MDFX_GosDuplicateNewGuard` | client | 伺服器把連線加進廣播表，比打包連線清單（全域物件的整份清單）早了一段登入驗證（Steam 實測約 2 秒）；這段時間新增的作物、營火等全域物件同時出現在清單與延後的新增封包，原版 `CGlobalObjectSystem:newLuaObjectAt`（`CGlobalObjectSystem.lua:69-72`）不容許同座標已有物件，玩家進遊戲那一刻每個各跳兩條錯誤（`already an object at`＋`getModData of non-table`；資料沒壞，Java 照樣寫入）。`MDFX_FarmingGosPrune` 在區域載入時整批重建作物，讓它從零星變成一次數十條。同座標已有物件就沿用，伺服器送來的資料照原版寫入 |
| `MDFX_FarmingDestroyResync` | client＋server（只在多人作用；伺服器那支是 `MDFX_FarmingDestroyResyncServer.lua`） | 多人客戶端每次車輛更新都檢查車周的作物，`GlobalObject.destroyThisObject`（`GlobalObject.java:85-98`）只看客戶端全域物件的 `state` 是不是 `destroyed`，否則送 `destroy`（`CFarmingSystem.lua:176-183`）。農作系統沒設 objectSyncKeys，伺服器的作物狀態只寫進地圖物件、不寫客戶端全域物件，所以車停在伺服器早就踩爛的作物上時，每幀每格都再送一次；正式服取樣伺服器主執行緒 22.6% 在處理它（其中 16.7% 是別的 MOD 對每個農作指令的權限判定）。客戶端送之前用原版 `getLuaObjectOnSquare` 從地圖物件抄一次伺服器狀態，已經 destroyed 就不送，之後 Java 直接短路；伺服器在 `SFarmingSystem:OnClientCommand` 對已 destroyed（地圖物件也是）的作物直接返回（排在別的 MOD 包在指令外的檢查之前），並每株每個 1 秒視窗最多補送一次地圖物件 modData 給附近的連線。原版本來就停不下來，與 `MDFX_FarmingSyncDedupe` 無關 |
| `MDFX_ChargerIdleGuard` | shared | 原版 `IsoCarBatteryCharger.update` 對沒放電池或沒電的充電器每幀 `setActivated(false)`，而 `setActivated` 不比對狀態就 `IsoGenerator.updateGenerator`，附近發電機下一幀整份重跑 `setSurroundingElectricity`（逐件翻譯、現場編譯 regex）；伺服器與每個附近的客戶端都每幀做。沒啟動的充電器暫時移出每幀更新清單，一啟動就放回（自己開的當下、別人開的下一 tick）；充電行為與原版相同 |
| `MDFX_DeathSync` | shared | 多人遊戲被殭屍圍住拖倒（沙盒 `ZombiesDragDown`）的死亡由受害者的客戶端判定（`PlayerHitReactionState`、`IsoPlayer.updateDeathDragDown` 只在客戶端 `Kill`）；伺服器要收到那一下命中才跟著 `Kill`（`Bite.process`），命中沒送到時，伺服器上的角色一直活著：不記死亡、不建屍體，按重生時 `ConnectCoopPacket` 看到舊角色還活著就拒絕，畫面全黑只剩介面；重連後有時回到原角色，有時要建新角色、屍體與裝備全沒。客戶端在 `OnPlayerDeath` 送指令，伺服器只處理寄件者自己的角色：還活著、沒開無敵、出生滿 30 秒（擋下重生之後才到的舊指令）就照原版伺服器路徑 `Kill(nil)` 再 `die()`，記錄死亡、屍體連同裝備留在原地、重生正常；伺服器已處理過的死亡不動。補處理與擋下各在伺服器記一行玩家與位置（每次開機各最多 20 行）；單人不作用 |
| `MDFX_SprintDeathGuard` | server（多人伺服器；單人與多人客戶端不安裝） | 伺服器建屍體要等角色走到「躺在地上」的動作（`PlayerOnGroundState` 對死者 `die()`）；站著、走路、跑步等動作都有「死了就倒下」的轉換，衝刺（`media/actiongroups/player/sprint`）沒有。死後 `isSprinting`、`isMoving` 停在最後的值（`IsoPlayer.updateRemotePlayer` 對死者直接返回），角色一直停在衝刺動作，等玩家重生、舊角色被移除，身上的東西跟著消失。伺服器看到死者還在衝刺，就用原版 `setAllowSprint(false)` 取消衝刺許可，讓原版自己離開衝刺、倒下、建屍體；還沒倒完就被救活的把許可還回去。不改生命值、不自己建屍體；活著的角色不碰 |
| `MDFX_VehicleSinkGuard` | client（只在多人客戶端作用） | 多人遊戲裡車的物理在駕駛（或開車撞到它的人）的客戶端算，伺服器照收客戶端回報的高度；車被算到地板下時，原版 `BaseVehicle.update` 只用物理高度推算樓層、不放回地面（只有從存檔載入時夾高度）：坐在車上畫面全黑，下車後車陷在地下，伺服器照存，重登也一樣。客戶端每幀看本機模擬的車（`isLocalPhysicSim`）：物理原點比所在樓層地板低 0.25 以上、那一格有地板，就用原版 `setWorldTransform` 放回地面上（水平位置與方向不變）；翻覆又低於地板一層以上的先用 `setAngles` 扶正、保留車頭方向，翻覆而只低一點的照原版。判定條件與 `MinidoracatJavaPatchFor42` 的客戶端修補 W65 相同，可並存。每次放回在玩家 console 記一行（每次開機最多 20 行）；單人與伺服器不作用 |
| `MDFX_CorpseBumpGuard` | client（多人客戶端與單人） | 輪子壓到地上的屍體時，原版 `BaseVehicle.update` 每一幀重算一次往上的推力、下一個物理步套用一次，大小卻寫死給 30 FPS（`applyAllImpulsesFromProneCharacters`）：60 FPS 每秒推兩倍、100 FPS 以上推 3.3 倍，輾過成排屍體時車子大幅側傾甚至翻車。開車那一端大約每 1/30 秒放行一次原版的推力，其餘的幀用原版 `testCollisionWithCorpse` 把它歸零（`modData.corpseSize` 暫設 0 後立刻還原），每秒推的次數和 30 FPS 相同；不分車款，30 FPS 以下不做事。裝了 Stable Corpse Driving，或多人裝了 Mass Matters: Roadkill Physics 就讓開；趴著的活殭屍照原版 |
| `MDFX_VehicleWalkFloorGuard` | client（多人客戶端與單人） | 沒有引擎蓋的車（拖車、燒毀的車）按維修時，人物先走到車身四邊之一（`PathFindBehavior2.pathToVehicleAdjacent`）。原版檢查那四個位置能不能站時，用的是上一次自動走路終點的樓層，不是車的樓層：在二樓自動走過再走下樓，四個位置都算站不下，清單是空的，`locations.get(0)` 拋 `ArrayIndexOutOfBoundsException`，人物沿著上次的路線倒退走，維修介面不開。樓層不同、或四邊都站不下時，改用車的樓層算同樣四個位置，交給原版的 `pathToNearestTable`；樓層相同、至少一邊站得下時原樣呼叫原版 |
| `MDFX_BasementVoidGuard` | client（多人客戶端與單人） | 原版地圖有些房子的地下室樓梯頂正好在上樓樓梯頂格的正下方，原版靠樓梯兩側的牆擋住側面。牆被大錘敲掉後，從旁邊的房間走進樓梯頂格的那一幀：`IsoMovingObject.postupdate` 先把所在格換成下一步那一格（樓梯頂格），因為有樓梯把位移乘 0.75，人實際還留在原來那一格，`doStairs` 卻照樓梯頂格算高度（正下方也是樓梯頂時用下面那道樓梯，高度略低於 0），接著用實際位置重找所在格，得到原來那一格的正下方：地下室牆外、沒有地板的空格。角色掉到地下一層、摔傷，走不回來，伺服器照存，重登也一樣；每幀位移超過 0.01 格才會發生（30 FPS 走路就會）。客戶端在 `OnPlayerUpdate` 看本機玩家所在格：有地板、樓梯或斜面就記下位置；在地面以下、這一格與正下方各層都沒有地板時，放回記下的位置（差 2 格以內）、取消掉落並把所在格換回去，否則送到正上方最近的地板、再不行找地面層 2 格內。車上、穿牆、格子沒載入時不動。每次放回在玩家 console 記一行（連續 5 秒內算同一次，每次開機最多 20 行）；專用伺服器不作用 |
| `MDFX_MoveableNestGuard` | shared | 同一件家具搬很多次之後會不見。搬家具時，遊戲會把舊紀錄一層層包起來。原版 `ISMoveableSpriteProps:saveThumpableParameters` 存完之後，只留最近一份和最早一份；只認原版寫的紀錄（有名稱、耐久、最大耐久），耐久、鎖頭、燈與別的 MOD 的資料都和原版相同 |
| `MDFX_PaintedMoveGuard` | shared | 上過漆的家具搬起來再放下，顏色會不見。原版 `ISMoveableSpriteProps` 把顏色存成寫不進存檔的 Java 物件；牆上的層架放下時不還原；地圖上原本就有的家具不存；玩家蓋的兩格大桌只存點到的那一格。撿起時把每一格的顏色另外記成數字，放下時家具還沒有顏色才上色，趕在原版送給其他玩家之前 |
| `MDFX_PaintSync` | client＋server（只在多人作用；伺服器那支是 `MDFX_PaintSyncServer.lua`） | 多人遊戲剛漆完的家具，漆的人和旁邊的人當場都看不到顏色，要走遠再回來或重登。原版送顏色的訊息（`CustomColorPacket`）寫樓層用 4 個位元組、讀只讀 1 個，後面全部錯位：在一樓，亂碼寫進地板的顏色（畫面上看不出來）；在地下室，玩家端出錯；二級木箱漆的時候換成白色圖塊也沒有送。伺服器漆完後改用伺服器指令，把自己存的圖塊與顏色送給兩軸各 120 格內的玩家，原版那一則不送；玩家端照著上色。伺服器放停用檔 `Zomboid/mod_storage/minidoracatfixesfor42/MDFX_PaintSync_off.txt` 再重新啟動，就完全照原版 |
| `MDFX_PaintDoorFence` | client（單人與多人；只在 42.23.0 啟用） | 木門和木頭矮柵欄漆了還是木頭色，藍、黃等 9 色油漆畫的招牌顏色不對。門用 3D 模型畫，不看漆色；矮柵欄的漆色最後被光整個蓋掉；招牌的藍色分量抄成綠色。把畫面上漆過的門與矮柵欄點亮成「光 × 漆色」，別的功能要點亮時讓路；招牌只在看得出是這個錯時換回油漆表的藍色。只改玩家自己的畫面。官方補上漆色時形狀檢查看不出來、會重複上色，所以遊戲換版本後先自動停用。玩家可在自己電腦放空檔 `Zomboid/mod_storage/minidoracatfixesfor42/MDFX_PaintDoorFence_off.txt` 關掉 |
| `MDFX_DoorSheetView` | client（只在多人作用） | 多人遊戲拆掉玻璃門上拉著的床單，拆的人和旁邊的人都一樣：光照不進來，也看不到門外的殭屍和人，要等附近有人開關門或拉窗簾。客戶端收到拆床單時呼叫 `IsoDoor.removeSheet(null)`（`IsoDoor.java:2538-2539`），先記成沒有床單，再從 `null` 角色取物品欄丟出例外（`:2384`），後面重算光線與視線的幾行沒跑到。引擎不通知 Lua，所以記住掛得了床單的門、輪流看床單還在不在，由有變沒有時補做重算；60 FPS 時約半秒內。只改玩家自己的畫面。CoverAny 管的門由它自己補。玩家可在自己電腦放空檔 `Zomboid/mod_storage/minidoracatfixesfor42/MDFX_DoorSheetView_off.txt` 關掉 |
| `MDFX_AddSheetQueue` | client（只在多人作用） | 多人遊戲連續替幾扇門窗掛床單，只掛上第一片，排在後面的動作全部消失。伺服器先掛上床單、收走一張，再通知做完；客戶端每個 tick 問 `ISAddSheetAction:isValid`，看到門窗已經有床單、或背包裡沒有床單就算不成立，中斷時清空整個佇列（`ISAddSheetAction.lua:5-8`、`ISBaseTimedAction.lua:63-65`）。動作已經開始、而且床單出現在自己要掛的那一側（或最後一張剛被收走）時，繼續等伺服器說做完；其他情況照原版。玩家可在自己電腦放空檔 `Zomboid/mod_storage/minidoracatfixesfor42/MDFX_AddSheetQueue_off.txt` 關掉 |
| `MDFX_RemoveSheetQueue` | client＋server（只在多人作用；伺服器那支是 `MDFX_RemoveSheetQueueServer.lua`） | 多人遊戲連續拆幾扇門窗的床單，只拆第一片，排在後面的動作全部消失。伺服器先拿掉床單再通知做完；客戶端每個 tick 問 `ISRemoveSheetAction:isValid`，看到床單不見就算不成立，中斷時清空整個佇列（`ISRemoveSheetAction.lua:5-8`、`ISBaseTimedAction.lua:63-65`）。動作已經開始、而且要拆的那片不見時，照樣結束這個動作並通知伺服器，但接著做下一個；走開、取消、受擊、伺服器拒絕都照原版。伺服器端在窗簾已經不在時不給床單（門原版就會看）。玩家或服主可在自己那台電腦放空檔 `Zomboid/mod_storage/minidoracatfixesfor42/MDFX_RemoveSheetQueue_off.txt` 關掉 |
| `MDFX_LootSettingsSync` | server（多人伺服器；單人與多人客戶端不安裝） | 伺服器開著時改「物資稀有率」底下的類別（服裝、食物、武器等 21 類），要重開才會生效。生成物品用的倍率是 `ItemPickerJava` 自己存的一份，只有 `InitSandboxLootSettings()` 會從沙盒設定抄進去；原版套用設定後只在管理員自己的電腦上重抄，伺服器收到新設定只存、不抄（`GameServer.receiveSandboxOptions`）。伺服器發現這 21 個值和引擎正在用的不同時，重抄一次；只改別的設定不重抄。只影響之後生成和補貨的物品，已經生成的不變 |
| `MDFX_JacketDistribution` | server（多人伺服器與單人；多人客戶端也會整理自己那份清單，不影響生成） | 原版的共用外套清單 `ClothingStorageAllJackets`（服裝店倉庫、百貨公司、當鋪）多寫了一個數字（`ProceduralDistributions.lua:11373`），引擎兩格一組地讀，MOD 接在後面的物品全部錯開一格、永遠不會出現。世界載入時核對過再拿掉那個數字；原版 14 組外套的權重與順序不變，官方或別的 MOD 已經修好就不動 |
| `MDFX_LeatherDistribution` | server（多人伺服器與單人；多人客戶端也會整理自己那份清單，不影響生成） | 皮革作坊（原版地圖在羅斯伍德）的箱子和架子大半是空的，也找不到大型原始皮：`Distributions.lua` 有 4 處把清單名稱寫成 `CrateLeather_Large`，實際清單叫 `CrateLeatherLarge`，引擎抽到不存在的名稱就什麼都不放（62.5%）。世界載入時把名稱改對；清單內容、權重與中張皮革的機率不變，官方或別的 MOD 已經修好就不動。已經生成過的箱子不會補 |
| `MDFX_MetalBarCondition` | server（多人伺服器與單人；多人客戶端不安裝） | 拆下釘在門窗上的鐵棒，拿回來三根都只剩 1 點耐久，血量不到 375 時直接是壞的：引擎 `IsoBarricade.removeMetalBar` 把 `Math.max` 寫成 `Math.min`（木板、金屬片寫的是對的），第二、三根照抄第一根。包住那個引擎方法，拆之前先記血量，原版回傳的耐久不超過 1 才改成 滿耐久 ×（血量 ÷ 5,000，最多 1）、最少 1；用釘的時候的 5,000 去除，不用原版拆的時候寫的 3,000。拿回幾根、經驗、時間、木板與金屬片不變；官方或別的 MOD 已經修好就不動 |
| `MDFX_WindowFaceGuard` | shared | Build 42 新增的四個窗 tileset（`fixtures_windows_white`／`_metal`／`_church`／`_wood`）沒有換面資料（同名的一組超過 4 張，引擎不寫 `Noffset`／`Woffset`），`ISMoveableSpriteProps:canPlaceMoveableInternal` 把北向（`Facing=N`，在格子北緣，也就是建築的南牆與北牆）的窗當成西向、去找西牆窗框：用撬棍拆下後裝不回原本的窗框，多人遊戲時伺服器也拒絕。原版說放不上、而且是北向的窗時，暫時把這個實例的 `facing` 改成 `"S"` 再問原版一次，放得上就放行；窗框、已有的窗、技能、工具仍由原版判，原本放得上的情況不變，這些窗仍不能在北、西之間換面。每次開機第一次放行印一行 |
| `MDFX_StaleWornGuard` | server（多人伺服器與單人；多人客戶端不安裝） | 「放置物品」要不要先脫下，由客戶端排動作時用 `isEquipped` 判斷（`ISPlace3DItemCursor:create`）；`ISDropWorldItemAction:complete` 只把物品放到地上、移出物品欄，不碰穿戴。客戶端那一刻判斷錯（例：外觀 MOD 在畫面繪製期間把穿戴清單換成複製品），或多人伺服器在脫下後照客戶端的舊清單把它穿回（`SyncClothingPacket.process`；物品欄裡沒有的編號還會另建一件同編號的物件穿上），物品就在地上、穿戴清單卻還有它：背上照畫、背包給的快捷列欄位不消失，重登（單人重新讀檔）才好。每秒看一次玩家的穿戴（伺服器看線上玩家；單人看本機玩家，掛 `OnTickEvenPaused`，那時外觀 MOD 還沒換清單）、記下每位玩家穿過而且在主物品欄裡的編號：在地上或在別的容器裡的物品，或頂替它的另建物件（同一位玩家穿過同編號的真物品），同一個編號連兩次檢查都成立就用原版 `removeWornItem` 拿掉，伺服器把新清單送給所有客戶端。沒有先例的另建物件（繃帶與傷口模型）不動。每次介入記一行物品、玩家與位置（每次開機最多 20 行） |
| `MDFX_SledgehammerGuard` | server（多人伺服器與單人；多人客戶端不安裝） | 兩件事包在 `ISDestroyStuffAction:complete` 同一個包裝裡。一、佔好幾格的物件（2×2 的巨石、雙格長椅這類，圖塊屬於多格圖塊組）少了幾片時，大錘完成用一個參數的 `transmitRemoveItemFromSquare` 移除目標，引擎要整組每一片都找得到才移除，找不齊就回 -1、什麼都不做，`complete` 照樣回 true：物件留在原地，永遠拆不掉（世界生成只生成一半的巨石就是這樣）。原函式回 true、目標還在格子上、是多格圖塊、沒有 component、確定缺片（照引擎的走法看這一組的每一格：載入了卻沒有那一格的圖塊才算，沒載入的格子不算）時，用同一個呼叫再問引擎一次，仍找不齊才只移除被敲的那一片。二、強化伺服器端驗證：大錘拆除照原版的規則檢查。呼叫原函式之前照原版 42.22 的伺服器規則（要帶著能用的大錘、`SledgehammerOnlyInSafehouse`）檢查一次；多人伺服器另照原版右鍵選單與大錘游標的規則檢查伺服器選項 `AllowDestructionBySledgehammer`、安全屋、樓層與目標種類（有 `UseBuildCheat` 的帳號不檢查這四道）。不過就回 false；符合這些規則的拆除不受影響。每次拒絕記一行名稱、SteamID 與位置（每個連線每次開機最多 20 行） |
| `MDFX_ConsumedContainerGuard` | server（多人伺服器與單人；多人客戶端不安裝） | 配方材料那一行要標「必須是空的」，遊戲才不會選到裝著東西的容器；原版有 8 行沒標：圓形與方形集雨桶的垃圾袋（其他用垃圾袋的配方 11 行都有標）、`ScrapSack`／`ScrapSackLarge`、`CutHeadSack`、`MakeHollowBook`、`Scrap_Smaller_Gold_Object`／`Scrap_Smaller_Silver_Object`（鑰匙圈上的鑰匙跟著消失），MOD 加的配方也可能沒標。用掉容器時原版只移除容器本身、不處理裡面的東西：還裝著東西的袋子被當材料用掉，袋裡的東西一起消失、沒有提示（42.22.2 實機重現：蓋集雨桶時袋裡非材料的東西與多帶的木板、釘子；拆解麻袋時麻袋裡的東西與剪刀）。建造（建造選單）與手工製作完成時，被用掉的袋子裡還有東西，就放回袋子原本所在的容器，袋子在地上就留在同一格地上；袋子裝在另一個也被這次配方用掉的袋子裡時，改放玩家主背包；袋子在車上的背包裡面時照樣放回那個背包，並把那個背包整件重送給客戶端（原版在這種位置的增減不送客戶端，畫面上還看得到已經用掉的袋子）；動作進行中才放到腳邊的袋子同樣處理，一次用掉好幾個袋子時各自處理；袋子照樣用掉、配方照樣完成，與配方無關（MOD 配方也適用），空袋與沒被用掉的袋子不動。放回原處不檢查負重、背包可能超重（原版交付製作產物時放不下會丟在腳邊）；機台自動製作不在範圍；已經消失的補不回來。每種配方第一次介入記一行，結尾依去處寫 `in the container it was in`／`on its square`／`in the player's main inventory`（每次開機最多 20 種配方）；多人伺服器記錄檔仍可能出現原版的 `Unable to resolve container location`，不影響結果 |
| `MDFX_SleepThermoGuard` | server（多人伺服器；單人與多人客戶端不安裝） | 全員睡著時伺服器快轉，`GameTime.getMultiplier()` 乘上 `FastForwardMultiplier ÷ (30 ÷ 一天的分鐘數)`：一天越長倍率越大（伺服器 10 tps、快轉 40 倍：預設日長約 583、6 小時約 2316、12 小時約 4644、即時制約 9290）。體溫模擬每個 tick 拿這個倍率當步長（`Thermoregulator.getSimulationMultiplier`），核心體溫一步的變化量沒有上限：倍率約 4600 以上時每個 tick 上下跳 8～9°C，到 3 級失溫就被叫醒（42.22.2 實機：22°C 室內預定睡 8 小時，12 小時日長睡 0.91 小時、即時制睡 0.27 小時就醒）。伺服器掛 `OnTick`：全員睡著而且下一個 tick 的倍率超過 2304（一天約 6 小時）時，把全域的體溫模擬倍率設成原值的 1/N（N＝倍率 ÷ 576 無條件進位，最多 64：每一小步約等於原版預設日長的一步），再替每位玩家補 N−1 次 `Thermoregulator:update()`：每個 tick 模擬的總時間和原版相同，只是切成 N 步。補步時暫時把 `GameTime` 的倍率縮小、模擬倍率等比放大，凍傷與體溫變化箭頭這兩個只看 `GameTime` 倍率的計時每個 tick 仍只照原版算一次。有人醒著、或倍率不超過門檻（一天不到 6 小時的伺服器）時不寫任何東西；切步期間模擬倍率被別人改掉就停用、不還原。第一次切步記一行 `is sub-stepping body temperature while everyone sleeps …`，每次開機一次 |
| `MDFX_StaleFallGuard` | server（多人伺服器；單人與多人客戶端不安裝） | 多人時摔落傷害只在伺服器算。伺服器每個 tick 先把遠端玩家拉回最後收到的位置（`realz`），再自己判斷他在不在掉（`IsoGameCharacter.updateFalling`）：判斷只看伺服器上的狀態，遠端玩家在伺服器上不會進翻欄杆的狀態，人在沒有地板的格子（爬繩到頂、翻欄杆時還在繩子那一格）就被當成在掉，下墜速度每 tick 加約 0.078、位置又被拉回，等不到落地；收到站上平台的位置時，用累積的速度落地。正常翻欄杆約 0.7 秒收不到新位置，速度 0.55～0.72、不到最輕的等級 1.871；客戶端在翻欄杆時卡住，這段跟著拉長（42.22.2 實機：卡 4 秒 3.68 扣血、6 秒 5.27（Severe）、7 秒以上摔死）。伺服器掛 `OnTick`：這一 tick 伺服器算出了下墜速度、而用戶端回報的高度（`getLlz()`）沒有比上一 tick 低，就把下墜速度與下墜時間歸零。真的摔下去時扣血照用戶端送來的衝擊，和原版相同。原版會落地受傷時記一行 `kept the server from turning a stale position into a fall: <帳號> would have landed at <速度> (<等級>)`（每次開機一行） |
| `MDFX_HealthCheatPermission` | shared（只在伺服器作用） | 強化伺服器端驗證：健康作弊（管理員功能）只接受有 `UseHealthCheat` 的帳號；管理員對別人作弊時由對方客戶端轉回的那一筆照常放行，其餘拒絕；參數不對只拒絕、不再讓伺服器丟錯。管理員照原版。每次拒絕在伺服器記一行名稱、SteamID、目標與動作（每個連線每次開機最多 20 行；名稱由客戶端提供，認人看 SteamID；log 的 `steamid~` 是捨入值、只供搜尋，精確值看 `Logs/*_user.txt` 這位玩家 fully connected 那一行） |
| `MDFX_ServerCommandGuard` | shared（只在伺服器作用） | 強化伺服器端驗證：伺服器執行原版客戶端指令前，照原版介面的條件再檢查一次——只能對自己做的事要是本人、管理員與除錯功能要有對應的管理權限、手邊與車邊的事要在旁邊、狀態要對；原版 42.23 已經不用的舊指令只留給有 `AddItem` 的帳號。一般操作和原版相同；部分除錯選項即使看得到，也要有對應的管理權限才會生效。每次拒絕在伺服器記一行（每個連線每次開機最多 20 行） |
| `MDFX_ClientLogGuard` | server（多人伺服器；單人與多人客戶端不安裝） | 強化伺服器端驗證：玩家送來的紀錄只寫進原版的 `ClientActionLog`、`PerkLog`，或另外加上 `FromClient_` 的檔；伺服器自己的檔名拒絕。一筆一行、過長截斷，每個帳號的行數、字數與新檔案數有上限。拒絕在伺服器記一行，每個連線最多 20 行、全場 500 行 |
| `MDFX_TakeEnginePartsGuard` | server（多人伺服器；單人與多人客戶端不安裝） | 強化伺服器端驗證：「拿取引擎零件」（`ISTakeEngineParts:complete`）與「修理引擎」（`ISRepairEngine:complete`，`42.22.2-0.28.0` 起）照原版機械選單給這兩個選項的條件檢查。完成時依序查角色沒坐在車上（`0.28.0` 起）、零件是引擎、角色身上有耐久大於 0 的扳手、拿取時引擎車況大於 10／修理時引擎還沒修滿而且身上有引擎零件、機械等級達到車輛要求、角色在引擎附近（引擎區半對角線加 2 格），不符就拒絕：拿取不給零件也不給經驗，修理不改車況、不消耗引擎零件。照原版選單操作的情況和原版相同；兩人先後拿或修同一具引擎時後完成的那位、做到一半車被開走而不在引擎附近時不再拿到東西或修到引擎；管理員也照樣檢查。每次拒絕在伺服器記一行原因、零件、車、名稱與 SteamID（每個連線最多 20 行，拿取與修理分開算，伺服器記住的連線超過 500 個就重新計算；名稱由客戶端提供，認人看 SteamID；log 的 `steamid~` 是捨入值、只供搜尋，精確值看 `Logs/*_user.txt` 這位玩家 fully connected 那一行） |
| `MDFX_VehicleActionGuard` | server（多人伺服器；單人與多人客戶端不安裝） | 強化伺服器端驗證（`42.22.2-0.28.0` 起；放氣以下 6 個動作 `42.23.0-0.31.0` 起）：拆零件、裝零件、抽油、加油、打氣、開關車窗、打破車窗（`ISUninstallVehiclePart`、`ISInstallVehiclePart`、`ISTakeGasolineFromVehicle`、`ISAddGasolineToVehicle`、`ISInflateTire`、`ISOpenCloseVehicleWindow`、`ISSmashVehicleWindow` 與 `ISSmashWindow` 的車窗那一支）、放氣、加油機加油、接線、移除燒毀車、開門、修警示燈（`ISDeflateTire`、`ISRefuelFromGasPump`、`ISHotwireVehicle`、`ISRemoveBurntVehicle`、`ISOpenVehicleDoor`、`ISRepairLightbar`）照原版選單給那個選項的條件檢查：零件表的拆裝 test、槽位與物品、油箱與油桶、虹吸管、打氣筒與胎壓範圍、車窗狀態、加油機還在且在車旁、接線要坐駕駛座與技能、焊接面罩、警示燈物品與機械等級與螺絲起子、坐在這台車上或人在那一區附近（區域半對角線加 2 格）或車旁（車身半對角線加 3～7 格；開門照伺服器設定加 6 或 11 格）。不符就拒絕、不做這個動作。照原版選單操作的情況和原版相同；有機械作弊權限的帳號拆裝零件時照原版選單放行。每次拒絕在伺服器記一行動作、原因、零件、車、名稱與 SteamID（額度同 `MDFX_TakeEnginePartsGuard`） |
| `MDFX_MissingFloorTexture` | client（玩家的遊戲與單人；專用伺服器不執行） | 42.22.2 的 `media/texturepacks/*.pack` 刪掉了 `floors_exterior_natural_01_*` 大半的貼圖（只剩 `_8`–`_11`、`_16`、`_17`），圖塊定義與地圖仍在用：原版會隨機生成的 9 種地下室有缺貼圖的地板，本修復修其中 7 種（`lot_basement_house_E2_01`–`_05` 的 `_14`、`lot_basement_house_32`／`_32_east` 的 `_18`／`_19`；另 2 種各 1 格疊層片不處理），非 debug 的 `CellLoader` 畫 `missing-tile.png`，看起來全黑；原版改名表 `IsoChunk.Fix2x` 套不到 `fixed2x=true` 的 `.pzby` 與地圖 MOD，地圖 MOD 的草地 `_0` 等也全黑。`OnLoadedTileDefinitions` 時從 sprite manager 的 `getNamedMap()` 取 14 張，沒有貼圖、沒有 `invisible` 旗標（和 `CellLoader` 的條件相同）才 `LoadSingleTexture` 換成顏色相近的現存貼圖（對照表見 docs/fixes.md）：名稱、id、屬性不變，存檔不受影響；已有貼圖的不動。有替換時每個 Lua 環境印一行 |
| `MDFX_BuildingRenumber` | client（只在多人客戶端、地圖資料夾兩個以上時作用） | 裝了地圖 MOD 的多人伺服器上，走進某些房子屋頂不消失。每份地圖檔的建築各自從 0 編號，同一個 256×256 的大格由兩份地圖各出幾棟時可能同號；引擎以編號找建築，後載入那棟的房間全部掛到先載入的那棟底下，收屋頂的判斷跟著錯。伺服器與單人進世界時會重新編號（`BuildingRoomsEditor`），多人客戶端沒有這一步（`IsoWorld.init`）。多人客戶端在 `OnLoadedMapZones` 補做同一步 |
| `MDFX_RaceCarRadio` | shared（單人、多人伺服器與客戶端） | 原版 12、34、58 號賽車載入時報錯、全車修復補回收音機後前座不能操作、單人手裝後收不到廣播、多人裝機後要重載。只從已裝的收音機補足車載裝置，不替空車加裝，不改普通車。已有 `Vehicles.Init.Radio` 時不介入。 |
| `MDFX_VehicleRadioReception` | client（僅多人） | 同車的人打開收音機後，其他乘員看得到正確頻道卻可能漏收第一則廣播。看到所乘車的收音機開機就請原版刷新一次接收清單，普通車與賽車都適用。 |
| `MDFX_FishingReelSync` | client＋server（只在多人作用；伺服器那支是 `MDFX_FishingReelSyncServer.lua`） | 捕食性魚（北美狗魚、鱷雀鱔、藍鯰、平頭鯰）要在咬鉤那一刻正在收線才會進候選（`Fish.lua:98-102`）。多人遊戲由伺服器判咬鉤，用伺服器自己算的釣線張力（`Bobber.lua:132`）；伺服器不更新線長（`FishingRod.lua:114`）、浮標也不動，釣魚封包又不帶收線狀態，張力一直是 0，所以怎麼收線都釣不到。玩家端在自己的釣線繃緊或放鬆時送一則指令，伺服器選魚時改用這個狀態；線沒繃緊照樣釣不到，其他條件照原版 |
| `MDFX_LiteratureCooldown` | server（僅多人） | 沙盒的「文學作品冷卻天數」（`LiteratureCooldown`）在多人伺服器上沒有作用：同一本小說、雜誌、漫畫可以一直重讀，每次都降低無聊、不快樂與壓力。讀過沒有只在 `ISReadABook.lua:203-207`（`perform`）查，多人伺服器只跑 `complete`。伺服器結算前先查自己的閱讀紀錄，還在冷卻內就不給效果，和單人相同；技能書與沒有書名的物品照原版 |
| `MDFX_RecipeClipping`（名稱表在 `MDFX_RecipeClippingNames.lua`，由 `scripts/gen_recipe_clipping_names.py` 產生，遊戲更新後重跑 `--check`） | server（僅多人） | 語言和伺服器不同的玩家讀完食譜剪報（`Base.RecipeClipping`）還是不會做：剪報存的是伺服器語言的配方名稱（`ItemCodeOnCreate.java:352-358`），判斷時拿代號或自己語言的名稱去比。伺服器在讀完時、玩家上線後把名稱換成配方代號補進已知配方；同一個名稱對到兩種以上配方時不補 |
| `MDFX_NotebookLock` | client＋server（只在多人作用；伺服器那支是 `MDFX_NotebookLockServer.lua`） | 鎖上的筆記本放進箱子、交給別人或重新登入後就沒鎖了：鎖頭只改玩家自己那份物品（`ISUIWriteJournal.lua:196`、`:207`），同步封包沒有這個欄位。按「確認」才送給伺服器，伺服器確認物品與鎖主後存下；按「取消」會還原。空白證件不處理，內容仍由玩家端送出 |
| `MDFX_RadioPreset` | client＋server（只在多人作用；伺服器那支是 `MDFX_RadioPresetServer.lua`） | 對講機掛在腰帶或背在背上時新增、改名、刪除的頻道，重新登入後變回原樣：玩家端的封包寫「不在手上」（`DeviceData.java:1018-1019`），伺服器只處理主手與副手拿著的（`GameServer.java:3679-3694`）。拿在手上的會存，但刪掉一個頻道後最後一個會重複、同名的新頻道不見（`DeviceData.java:1162-1174`、`DevicePresets.java:58-68`）。現在改完另外把整份清單送給伺服器；伺服器確認那台在這位玩家身上、筆數與頻率在那台的範圍內，才改寫自己那份。地上與車上的不處理 |
| `MDFX_TrailerAnimalWaterGuard` | shared（單人、多人伺服器與客戶端） | 車尾出口在水上時不能從拖車卸下動物，動物留在車上。水上放不了動物，所以卸下前先看出口那一格：玩家端先擋下，伺服器完成動作前再看一次，都會在頭上顯示原因；把車移到出口不是水的地方就照常卸下，其餘照原版 |
| `MDFX_WreckAreas` | shared（單人、多人伺服器與客戶端） | 四種撞毀的郵務車打不開維修介面，貨廂也打不開：原版只替它們寫了油箱的位置，走到引擎蓋那一步就取消。進世界時從完好的郵務車抄缺的八個位置（記憶體裡的腳本，不寫存檔）；已經有的不動，倍率不同不抄 |
| `MDFX_FixPartContent` | server（多人伺服器與單人；多人客戶端不安裝） | 修理裝液體的車輛零件（例：MOD 拖車的油罐、水罐）時，修完、扣完材料後用了沒有定義的變數而出錯（`ISFixVehiclePartAction.lua:52`），後面的更新與同步都沒做。原函式執行期間補上那個變數，做完放回；修多少、用多少材料照原版 |
| `MDFX_StaleRoomGuard` | client | **已退場**（42.21 官方在移除自建建築時一併重設它覆蓋的格子；補丁只在找到失效格子時動作，保留為 regression 保險）。42.20.4：拆掉或改建玩家自建建築的牆後，原版客戶端移除舊房間卻沒重設部分格子，任何玩家站上去，看得到他的客戶端都在 `ParameterFirearmRoomSize.getRoomSize` 出錯後被踢回主選單 |
| `MDFX_Guard`（骨架，非修復） | shared | server 端守衛的共用骨架：`isServer()` 閘門、vanilla 形狀檢查、marker 冪等、`OnGameBoot` 復查、診斷節流 |
| `MDFX_CleanUIConfigLoad` | client | **已退場**（CleanUI v2.7.9 官方修復；補丁自動不介入，保留為 regression 保險）。CleanUI v2.7.8 缺 `CleanUIConfig.loadConfig` 讓背包與戰利品視窗完全不建立 |

### 已移出

| 修復 | 移出版本 | 說明 |
|------|---------|------|
| `MDFX_AnimalTrailerSize` | 0.4.0 | 拖車動物門開著時右鍵載具，整段車輛選單消失 |
| `MDFX_MultiTileFurniture` | 0.4.0 | 多格家具殘骸右鍵清除 |

兩項都不再隨遊戲版本維護。原理與當時的判斷記錄仍留在 `docs/fixes.md`。

## 結構

```
MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/
├─ mod.info
└─ media/lua/
   ├─ client/Fixes/*.lua             客戶端修復（檔頭寫清楚根因）
   ├─ server/Fixes/*.lua             伺服器端修復（MP 由伺服器啟用；單人也載入）
   ├─ shared/Fixes/*.lua             兩端都要保護時放這裡
   └─ shared/Translate/*/            介面字串（目前無，修復不含任何字串）
docs/fixes.md                        修復清單（症狀／根因／修法／驗證／退場）
scripts/test_*.lua                   離線自我檢查，lua 直接跑
scripts/check_vanilla_alignment.py   遊戲更新後確認各修復仍對齊 vanilla
scripts/link_workshop.ps1            開發實體副本同步／歸檔管理
scripts/PZ_Test.ps1                  啟動前自動同步的本機測試啟動器
scripts/poster/finish_poster.py      封面合成（主視覺 → preview.png ＋ poster.png）
```

## 開發

```powershell
.\link_workshop.bat     # 手動同步到兩處實體副本；日常不必每次執行
.\PZ_Test.bat           # 自動同步後啟動本機測試；規則見 ../pz-family-docs/tools.md
lua scripts\test_butcher_meatratio.lua
lua scripts\test_butcher_yield_cap.lua
lua scripts\test_reload_speed_guard.lua
lua scripts\test_pet_animal_guard.lua
lua scripts\test_cleanui_config_load.lua
python scripts\check_vanilla_alignment.py
```

## 加一項新修復

1. 依生效端在 `media/lua/{client,server,shared}/Fixes/` 開一個 `MDFX_<名稱>.lua`，
   檔頭註解寫明症狀、根因（含原版檔名行號）、修法、為什麼修在這一端。
2. 包裝原版函式時一律 `pcall` 保護自己的部分——修復本身不能變成新的當機來源；
   正常路徑必須原樣透傳（零行為差異），並防重複包裝。
3. 寫一支 `scripts/test_<名稱>.lua` 離線檢查，`lua` 跑得起來；對每道防線做
   mutation 驗證（抽掉防線對應檢查要轉紅）。
4. 在 `docs/fixes.md` 登記，含可退場條件；在
   `scripts/check_vanilla_alignment.py` 登記 vanilla 指紋（爆點行＋依賴符號）。
5. 更新 `CHANGELOG.md` 與 `mod.info` 的 `modversion`。

## MOD 資訊

- **Mod ID:** `MinidoracatFixesFor42`
- **支援版本:** Build 42.23.0+
- 單人／多人皆可用（多人由伺服器啟用）

### 發布到 Workshop

雙擊 `Publish_Workshop.bat`：先確認 Steam 用戶端已以作者帳號登入（未登入會喚起 Steam 並等你登入後重試），
再選擇更新 MOD 內容（含 `STEAM_CHANGELOG.md` 更新說明）／GIF 封面／簡介／全部；提交後回查 Steam，
任一不符即以非零碼結束。設定在 `scripts/workshop_publish.json`（Workshop ID、簡介語言槽來源、GIF 路徑）。

```
uv run --no-project python -B scripts/publish_workshop.py --mode all --yes       # 自動化／AI；或 content / preview / description
uv run --no-project python -B scripts/publish_workshop.py --mode all --dry-run   # 只檢查、顯示計畫
```

退出碼：`0` 成功／`2` 參數或取消／`3` 未登入、帳號不是擁有者／`4` 前置檢查失敗／`5` 提交失敗／`6` 已提交但回查不符。
網頁動態封面放 `MOD/<資料夾>/workshop/preview.gif`（不在 `Contents/`，不會下載給玩家）；遊戲內上傳器仍用 `preview.png`，
且每次會把網頁封面覆回靜態，需要動態封面時一律改用本工具發布。

## 授權

本專案採 [MIT License](LICENSE)，Copyright (c) 2026 Minidoracat，涵蓋本 repo 內自製的
Lua／Python／PowerShell 程式、文件，以及封面圖像（`preview.png`、`poster.png`、
`workshop/preview.gif`、`scripts/poster/*.png`——以 AI 影像生成工具產出底圖後由本專案
後製，來源見 [NOTICE](NOTICE)）。

不在本授權範圍內：

- Project Zomboid © The Indie Stone。本 MOD 為非官方粉絲作品，不重新散布遊戲檔案；
  `MDFX_WorldObjectCheckWeapon.lua`、`MDFX_ReloadSpeedGuard.lua` 與 `MDFX_SledgehammerGuard.lua` 內四段標示
  `vanilla :行號` 的等價實作，以及各檔頭註解、`scripts/check_vanilla_alignment.py`、
  `scripts/test_*.lua` 中的短引用，著作權仍屬 The Indie Stone，清單見 [NOTICE](NOTICE)。
- CleanUI 等被修補的第三方 MOD 著作權屬其原作者；本專案只在執行期偵測與包裝，
  不包含也不散布其程式碼或素材。
