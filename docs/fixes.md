# 修復清單

本 MOD 每加一項修復，就在這裡登記一筆：症狀、根因、修法、驗證方式、可退場條件。
「可退場」= 官方哪天修好了，就從 MOD 移除該檔並在此標記為已退場。
各節項目表的「官方回報」列是我們在 TIS 官方論壇的回報：`#` 後是論壇串編號；「留言」是在既有的串（多半是別人開的）裡回帖，連結直接開到那則。沒有這一列＝我們還沒回報。

## 42.23.0 正式版對版（2026-12-14）

Steam 108600 public build 27379912（42.23.0，revision `bda9fe80f6`，jar SHA-256 `88987df1…e436f`）。和 RC4（07fd1381b1）比：原版 `media/lua` 全部相同，Java 只有版本字串（`Core.java:156-176`、`MainScreenState.java:305-315`、`GameServer.java:496-497`），所以下表 RC4 判讀照樣成立；`check_vanilla_alignment.py` 在本機客戶端 249 條全部對齊，含 `MDFX_MissingFloorTexture` 的同版貼圖包（14 張仍缺、8 張替代都在）。本版起只支援 42.23.0（`versionMin`），檢查工具與 `MDFX_ModOptionsPersist` 刪掉 42.22 的分支。

| 修復 | 原版改動與處置 | 依據（42.23.0） |
|---|---|---|
| `MDFX_ReloadSpeedGuard` | 三處缺值檢查官方已補，兩條退場條件都成立，**已退場**（使用者 2026-12-27 裁定）。守衛先呼叫原函式，原版不再拋錯時完全透傳，檔案保留為 regression 保險。 | `ISReloadWeaponAction.lua:95,100,102` |
| `MDFX_ClothingExtraGuard` | `complete()` 入口已先呼叫 `isValid()`（同款 nil 判準），退場條件成立，**已退場**（同上）。守衛在 `self.item` 為 nil 時先回 false，結果與原版相同、只多一行診斷。 | `ISClothingExtraAction.lua:5-6,83,139-144` |
| `MDFX_DeathSync`、`MDFX_SleepThermoGuard`、`MDFX_StaleFallGuard` | 伺服器玩家清單改以 `List` 宣告，仍建立 `ArrayList`；存活時數更新與 Lua 取得線上玩家的路徑都在，保留修正。 | `GameTime.java:533-537`、`GameServer.java:3477-3496`、`LuaManager.java:4584-4588` |
| `MDFX_StaleWornGuard` | 仍在地上或容器裡的物品不再一律移出更新清單，重複登記會去重。伺服器現在只傳給該位置的相關連線，不再廣播給所有人。保留原版同步路徑，正式版要測離開後再靠近。 | `IsoGameCharacter.java:3482-3522`、`InventoryItem.java:5067-5086`、`IsoCell.java:717-724`、`IsoPlayer.java:8752-8756`、`INetworkPacket.java:174-190` |
| `MDFX_VehicleActionGuard` | 抽油選單可指定容器與清單，動作多兩個卸下旗標。原有欄位、油管與走到車旁的條件仍在，保留檢查。 | `ISVehiclePartMenu.lua:270-290`、`ISTakeGasolineFromVehicle.lua:95-102,165-180` |
| `MDFX_MissingFloorTexture` | 圖塊定義和引擎路徑仍在；同版客戶端貼圖包 14 張仍缺、8 張替代貼圖都在，保留修正。 | `media/texturepacks/*.pack`（共 46175 張） |

## 42.22.2 對版（2026-11-10）

以 42.22.2 原版 Lua 與反編譯快照 `42.22.2-20261109` 逐項比對 42.21.0（各節行號仍以標示的版本為準）；`check_vanilla_alignment.py` 77 條全部對齊。

| 修復 | 42.22.2 | 依據 |
|---|---|---|
| `MDFX_ReloadSpeedGuard` | 還需要，**擴充**：42.22 新增一種原版錯誤（形狀二，見該節） | `ISReloadWeaponAction.lua:90`、`:100`／`:102` |
| `MDFX_HutchNullSlotGuard` | 崩潰路徑官方已修（`IsoHutch.removeFromWorld` 判 null）；客戶端仍寫入 null 格，本修復保留，繼續清（使用者 2026-11-10 裁定，退場條件已改） | 見該節「42.22 對版」 |
| `MDFX_HealthCheatPermission` | 還需要：42.22 官方補上了權限驗證，但參數不對時原版仍會出錯；本修復照樣安裝 | 見該節「42.22 對版」 |
| `MDFX_ButcherMeatRatio` | 還需要：42.22 的 `ISButcherAnimal:complete` 多擋了已撿走的屍體，壞屍體仍在 `ButcheringUtil.lua:70` 出錯 | `ISButcherAnimal.lua:51-57` |
| `MDFX_FarmingGosPrune` | 還需要；移出前的等待原本防的 chunk 讀寫競態，42.22 官方已補上，等待保留當保險 | 見該節「設計審查」 |
| `MDFX_DeathSync` | 還需要：殭屍拖倒致死仍只在客戶端判定，42.22 的命中改動沒碰這條 | `PlayerHitReactionState`、`Bite` 兩版相同 |
| 其餘現役 14 支、已退場 3 支 | 原版 Lua 檔沒改或改動與修復無關；依賴的 Java 類別沒改或只改行號，現役的還需要、已退場的仍不介入 | — |

實機（42.22.2，`fixes-e2e` skill 的情境，輪次名 `fx4222-*`，跑完 33 輪；各輪判定寫在該 skill 的狀態表）：安裝面兩端沒有 `NOT installed`；
修正組全部通過（裝彈兩種形狀的單人與多人、農作物同步、農作物存檔三件的單人與多人、餵水與動物動作、MOD 選項三種、雞舍、全域物件重複新增、
充電器、多人死亡同步、健康作弊）。原版對照組（把修正檔拿掉）照樣重現的有：裝彈形狀二、農作物重複同步、餵水與動物動作、MOD 選項被清空、
全域物件重複新增、充電器每幀重算、多人死亡沒同步、健康作弊參數不對時出錯；不再重現的有：雞舍卸載崩潰（42.22 官方已修）、失效房間崩潰（42.21 已修）、
健康作弊的權限缺口（42.22 官方已修）。沒有實機重現的（封包重建時物件剛好消失這類時序）照舊只驗安裝面與離線測試：撫摸、擠奶、倒液體、換裝、擺家具、鎖車門、屠宰。
裝彈形狀一與多人死亡同步的修正組第一次沒過，原因都在情境（探針把被接住的原版錯誤算成失敗；這次的伺服器範本沒有進場隱身，角色太早被殺），改情境後重跑通過。
死亡同步第一次那輪，走原版路徑的 B 屍體在死後 6.5 秒就不在了（推測是被咬死後屍變，沒有直接證據），重跑那輪 3 秒與 12 秒都在；和本修復無關（B 不經過修復），記在 skill 的情境專屬坑。

---

## MDFX_ButcherMeatRatio — 屠宰壞屍體（modData 缺 `meatRatio`）

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_ButcherMeatRatio.lua` |
| 影響版本 | Build 42.20.4（更早版本同樣有此寫法） |
| 端 | server（單人同樣載入；vanilla 函式開頭 `if isClient() then return end`，與爆點同端） |
| 狀態 | **現役** |

### 症狀

屠宰特定動物屍體：玩家花完整段屠宰動作（900 − 技能×20 ticks）、動畫演完、
一塊肉都拿不到、屍體留在原地；同一隻動物每次重試都一樣。伺服器 log：

```
__concat not defined for operands: null
  Lua(Vanilla).butcherAnimalFromGround(ButcheringUtil.lua:70)
→ NetTimedAction.perform Exception → NPE(NetTimedAction.java:140)
```

來源伺服器 log 七日觀測 0–20 次/天，長期存在；已實掃確認該伺服器啟用的
所有 MOD 均未覆蓋此檔，堆疊的 `Lua(Vanilla)` 標記亦證明執行的是原版檔案。

### 根因（兩層）

**壞屍體怎麼產生的**：`setAnimalBodyData`（`shared/Definitions/animal/`
`ButcheringUtil.lua:12-57`）在 :18 查 `AnimalPartsDefinitions.animals[fullName]`，
模組動物查不到時 def 為 nil，:19 誠實寫下 `modData["parts"] = def ~= nil`，
:27 卻無條件解參考 `def.feather` 拋錯——而 `meatRatio` 要到 :40 才寫入。
Java 端 `IsoDeadBody.setAnimalData` 是 protectedCallVoid，錯誤吞掉後屍體照樣
生成，成為「`isAnimal()` 為 true、modData 永久缺 `meatRatio`」的壞資料。
**與已退場的 MDFX_AnimalTrailerSize 同根因、不同下游爆點**（見該節）。

**爆點**：`ButcheringUtil.butcherAnimalFromGround` 在給任何產出之前先組除錯字串：

```lua
-- ButcheringUtil.lua:70
text = text .. "Meat ratio: " .. carcass:getModData()["meatRatio"] .. "\r\n";
```

缺欄位時 Kahlua 對 nil 串接直接拋。爆點位於給肉（:97-102）、給骨（:91-94）、
屍體處置（:153-167）全部之前，所以整段屠宰零產出。

**為什麼動作發起得了**：`ISButcherAnimal:isValid()`（:6）要求
`modData["parts"] ~= nil`——壞屍體的 `parts` 是 **false**（有值，非 nil），
所以過得了 isValid、進得了爆點；更舊的「欄位時代之前」屍體 `parts` 為 nil，
根本進不來。

### 修法

包裝 `ButcheringUtil.butcherAnimalFromGround`：屍體為 nil、或 modData 的
`meatRatio` **不是 number**（nil／string／boolean 都算——vanilla 的 :70 串接、
:279 比較、:287-288 乘法對非 number 一律拋錯）時，印一次
`[MinidoracatFixes]` 診斷（含 AnimalType，幫管理員定位壞屍體來源 MOD）
後直接 return；其餘一律原樣透傳。取捨：

1. **不補預設值**——`meatRatio` 會進 `addAnimalPart` 的產出量乘法
   （`ButcheringUtil.lua:287-288`），任何預設值都是在改產出平衡。
2. **不複製函式體「跳過除錯字串」**——實戰可達的壞屍體形狀只有
   「`parts=false` 的模組動物」，官方就算修好 :70，同一屍體也會在 :74 的
   `partDef` 檢查早退（`getAnimalDef` 查的是當初就查不到的同一個 key），
   所以早退與「修好後的 vanilla」行為等價；而繼續往下跑反而踩更多缺欄位
   地雷（:279 `meatRatio <= 0` 對 nil 比較、:134 `AddItems` 吃 nil 數量、
   :156 `2 - modData["animalRotStage"]`）；骨架路徑（:92 `getAnimalBones` →
   :470 逐骨呼叫 `addAnimalPart`）同樣繞不開 :279。
3. **carcass 為 nil 也擋（fail-closed）**——`ISGetAnimalBones:complete()`（:49）
   沒有 `ISButcherAnimal:complete()`（:51）那道 body guard，MP 物件解析競態下
   body 為 nil 會直達本函式，vanilla :69 對 nil 索引必炸。與 MDFX_PetAnimalGuard
   的 nil 解析是同一機制（NetTimedAction 封包重建）。
4. **判準檢查自身拋錯時 fail-open**——`getModData` 拋錯等「guard 自己也無法
   判斷」的形狀交還 vanilla，讓堆疊指向原始行號，不掩蓋。
5. **診斷每 session 只印一次**——登入客戶端可重複送畸形 NetTimedAction，
   診斷行不能成為 log 洗版放大器。

**安裝機制**：sentinel 存 wrapper 自身引用（不是 boolean）。`Core.ResetLua`
重載時 vanilla 重建整張表、sentinel 隨之消失、本檔重跑重新包裝；後載 MOD
整支替換目標函式時，`OnGameBoot` 復查會發現 sentinel 與現任不符，把「他的
版本」當新 original 再包一層（chain，兩邊行為都保留）。比本補丁更晚的替換
不在保證範圍。

### 已知同根因殘留（不在本 MOD 範圍）

同一批壞屍體在 MP 純客戶端還有其他缺欄位爆點：`animalTrailerSize`
（拖車選單，之前由 MDFX_AnimalTrailerSize 覆蓋、已於 0.4.0 退場）與
`animalSize`（`ISButcherAnimal.lua:81` 的 `isLargeAnimal`，僅在動物 MOD 有註冊
AnimalAvatarDefinition＋hook 時可達）。兩者都是 client 端、無 server log 實據，
本次刻意不收；症狀出現時參照 MDFX_AnimalTrailerSize 的記錄另案評估。

### 驗證

`lua scripts/test_butcher_meatratio.lua` — 30 項，全綠。涵蓋：正常屍體完全透傳
（參數、回傳、呼叫次數）、壞屍體擋下＋診斷恰一次、`meatRatio=0` 不誤攔而
string／boolean 攔下、carcass=nil 擋下、getModData 拋錯時 fail-open、重複載入
不疊 wrapper、後載 MOD 整支替換後 `OnGameBoot` 復查重新包裝（壞形狀恢復被擋、
正常路徑透傳到替換版）、vanilla 缺席不亂補、成員快照（只新增 sentinel）。
含對照組：同一壞屍體直打 stub vanilla 確實拋錯。

carcass=nil 時診斷不再進 `pcall` 取 `AnimalType`：正式服 42.21 實見 `ISGetAnimalBones.lua:49` 以 nil 屍體呼叫，
診斷那段 `pcall` 對 nil 解參考，錯誤雖被接住，Kahlua 仍印整段 `attempted index: getModData of non-table` ERROR 堆疊
（家族 `pitfalls.md`：包在 `pcall` 裡只會印一段堆疊）。測試 [4] 以計數版 `pcall` 斷言補丁內部沒有被接住的錯誤。

**mutation 驗證**（`抽掉防線 → 對應檢查轉紅 → 還原全綠`）：

| 突變 | 轉紅 |
|------|------|
| 早退 gate 改 `if false then` | 12 項（例外外洩、原函式被呼叫、診斷缺席…） |
| 型別判準退化回 `== nil` | 2 項（string／boolean 放行） |
| OnGameBoot 復查永遠自認在位 | 2 項（替換後 guard 未恢復） |
| 診斷的 `carcass ~= nil` 檢查拿掉 | 1 項（補丁內部出現被 pcall 接住的錯誤） |

遊戲內：對缺欄位屍體發起屠宰——修復前 server log 出現 `__concat` 例外且零產出；
修復後動作正常完成、log 出現一行 `[MinidoracatFixes] butcher aborted`、不再有例外。

### 可退場條件

官方修好 `setAnimalBodyData` 的 nil 解參考（壞屍體不再產生）**且**對 :70 加
防護或移除該除錯字串（既有壞屍體不再炸）。只修前者救不了世界上已存在的壞屍體。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`：爆點行、
`butcherAnimalFromGround` 符號、`isClient()` 前提任一變動都會報 CHANGED。

---

## MDFX_ButcherYieldCap — 屠宰給的件數比抽到的多、過了產期的死胎比成年的還大

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_ButcherYieldCap.lua` |
| 影響版本 | Build 42.23.0（議題 [#5](https://github.com/Minidoracat/MinidoracatFixesFor42/issues/5)） |
| 端 | server 與單人（沒有 `isServer()` 閘門；原版只在這兩端呼叫這兩支函式） |
| 狀態 | **現役**（42.23.0-0.38.0 起） |

### 症狀

- 體型大、肉量基因又高的動物，屠宰出來的件數比遊戲抽到的多。固定抽到 100 件、屠宰 10 級時，原版給的件數（實機，單人 42.23.0）：

  | 體型 × 肉量基因 | 1.4 以下 | 1.8 | 2.45 | 6.0 | 11.8 |
  |---|---|---|---|---|---|
  | 原版給出 | 100 | 114 | 123 | 171 | 337 |

- 母畜過了產期才死（多半是在沒載入的地圖上餓死，懷孕天數照樣補算），屠宰掉出來的死胎比成年的還大，再拿去屠宰又多一大批肉。
  孕期 8 天的母牛離開 100 天後死亡，死胎體型 6.31（實機；足月是 0.5）。

### 根因（`shared/Definitions/animal/ButcheringUtil.lua`）

1. **件數**：`addAnimalPart` 先抽好這個部位有幾件（:314-320），`giveMeatModified` 再分給上等、中等、普通三級，每一級給
   「剩下的件數 × 品質機率」（:377-378）。機率是「基本機率 × 體型 × 肉量基因 × 屠宰等級 ÷ 7」（`getPartChance` :418-424），沒有上限。
   超過 100% 的那一級給的比剩下的多，剩餘扣成負數就結束（:412）。原版的部位表自己寫明三級合計是 100%
   （`AnimalPartsDefinitions.lua:693-698` 的註解）。基本機率最高 50%，所以 10 級時體型 × 基因超過 1.4 就開始多給。
2. **剛死 12～13 小時**：死亡超過 12 小時，原版把肉量倍率除以「死亡時數 ÷ 13」（:304-309）。12～13 小時之間除數小於 1，倍率反而放大
   （最多 1.083 倍），10 級時的界線變成 1.4 × 死亡時數 ÷ 13，最低約 1.29；過了界線會不會真的多一件，
   還要看抽到幾件（四捨五入）。這條公式本身沒改。
3. **死胎**：體型＝懷孕天數 ÷ 孕期 ÷ 2（:48 寫比例、:243 除以 2），比例沒有上限；`setSizeForced` 直接寫進去，不夾在品種的上下限內。

### 修法

- 包 `ButcheringUtil.getPartChance`：超過 100 回 100，其餘原樣。每一級最多把剩下的全部拿走，三級合計剛好是抽到的件數。
- 包 `ButcheringUtil.addAnimalPart`：生死胎之前，屍體上大於 1 的懷孕比例改成 1，死胎體型最大 0.5。原版生完就把它歸零，這裡不留別的東西。
- 吊著取肉、地上屠宰、取骨都走這兩支；其他 MOD 加進部位表的肉一起生效。

**和原版的差異**（作者 2026-12-24、2026-12-25 同意）：只有品質機率超過 100% 的部位與過了足月的死胎。每一級都沒超過 100% 時逐件相同。
同樣的抽值下，體型 × 基因 1.4～3.5 之間，件數很多時最多少約 18%（2.45 附近，抽 100 件原版給 123）。每一級都四捨五入，單一部位可能差更多：
抽 16～60 件最多 21%（24 → 19），抽 6～15 件最多 25%（8 → 6），只有兩三件的小部位會差一件（3 → 2）。實機對照的母豬豬排是 25、有守衛 20。
剛死 12～13 小時、1.4 以下的動物最多少 7.7%（抽 12 件原版給 13 件）。
抽幾件照原版，所以肉量基因 10 的牛還是比一般的多很多；不加肉量上限，也不改動物的基因。

**安裝條件**：執行時看「是函式、來自原版檔」。Lua 讀不到參數個數，簽名與內容由對版檢查把關；官方多加參數時守衛照樣轉交，不會丟掉。

**只包原版自己的函式**：用 `getFilenameOfClosure` 確認來自原版 `ButcheringUtil.lua`、路徑不含 `/mods/`；別的 MOD 先換掉的不碰，印一行
`NOT installed for ButcheringUtil.<函式>: it comes from <檔案>, not vanilla`。兩支各自判斷。後載的 MOD 包我們照常；換掉我們就不接回去。
多出來的參數照傳；原版取骨那條路少傳第四個參數（:475），Kahlua 少傳的固定參數可能是堆疊上的舊值，所以明傳 nil。
本機 Workshop 副本裡碰屠宰函式的 MOD（2026-12-25 搜尋）：Better Cooking（3609351095）包的是 `giveMeatModified`，不是這兩支；
Vanilla Foods Expanded 只加部位。

### 診斷

兩種各印一次：`a meat quality chance of <N>% was held at 100%`、`a <動物> died at <N> times its full pregnancy`。

### 驗證

`lua scripts/test_butcher_yield_cap.lua`：68 項；`--mutants` 35 個全抓到。照載本機遊戲的原版 `ButcheringUtil.lua`、部位表與吊著取肉的動作，
對照組先重現上面那張表（114／123／171／337）與死胎 6.31。死亡時數那段：兔子體型 1.12 × 基因 1.24、10 級、地上、抽 24 件，
死亡 12、12.125、12.5、13 小時原版給 24、25、24、24，裝上後都是 24。

**實機**（2026-12-25，42.23.0，情境 `butcher-gene` 的 `phase=cap`，守衛 `b1cae84`；五輪都 PASS、沒有本 MOD 或屠宰的錯誤）：

| 輪次 | 守衛 | 檢查 |
|---|---|---|
| 單人 `fx616-sp-fix-b` | 有 | 74 項 |
| 單人對照 `fx616-sp-ctl-b` | 沒有 | 70 項 |
| 多人 `fx616-mp-fix-b` | 有 | 74 項 |
| 多人對照 `fx616-mp-ctl-b` | 沒有 | 70 項 |
| 多人加裝 Vanilla Foods Expanded 3.5.2 `fx616-mp-vfe-b` | 有 | 74 項 |

- 真的動作，屠宰 10 級，體型 1.18、肉量基因 10 的小牛（抽到 → 給出，牛排／牛肉）。有守衛：單人吊著 129／120 → 129／120、地上 80／76 → 80／76；
  多人吊著 150／171 → 150／171、地上 53／55 → 53／55。對照：單人吊著 155／98 → 266／168、地上 86／80 → 290／270；
  多人吊著 113／215 → 194／369、地上 77／41 → 260／138。玩家端身上的件數和伺服器相同。
- 肉量基因 0.55 的小牛，有沒有守衛都是抽到幾件給幾件；多人對照：吊著 11／10、地上 3／2。
- 抽值固定的對照表（小牛、兔、豬；0／7／10 級；體型 × 基因 0.1～11.8）：每輪 197 組（加裝 VFE 是 309 組），有守衛的三輪全部相等；
  對照兩輪各有 53 組給多了，最多 3.37 倍（兔肉抽 239 件給 806 件）。1.4 以下的 60 行（剛死 12～13 小時那幾行另列在下一條），有守衛和對照逐字相同（件數、三級、重量、飢餓值），單人與多人都是。
- 剛死 12～13 小時：小牛體型 × 基因 1.39、10 級、吊著。死亡 12、12.125、12.5、13 小時抽到 36、38、37、36 件牛排，對照給 36、39、38、36，有守衛給 36、38、37、36。
- 死胎：懷孕天數是孕期 0.9 倍的母牛，兩邊都是 0.45；10 倍的，對照 5.0，有守衛 0.5（地上與吊著都是）。
- 加裝 Vanilla Foods Expanded：小牛排（`VFX.VealCutlet`）吊著 118 → 118、地上 34 → 34；母牛的牛腩、牛腱、牛小排也相等。

### 可退場條件

官方把 `getPartChance`（或 `giveMeatModified` 每一級的件數）限在剩下的件數內，而且死胎體型有上限。只修一半就拿掉那一半。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`：函式的簽名或內容改了會報 CHANGED；各種肉的基本機率（20／50／無）由
`scripts/test_butcher_yield_cap.lua` 讀原版部位表檢查，兩支都要跑。

---

## MDFX_ReloadSpeedGuard — `setReloadSpeed` 對「手持非槍械」與「沒穿彈藥背帶」缺防護

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_ReloadSpeedGuard.lua` |
| 影響版本 | 形狀一（手持非槍械）Build 42.20.4 起；形狀二（穿 `RELOAD_FAST_MAGAZINES` 裝備、沒穿彈藥背帶）Build 42.22.0 起，42.22.2 仍在。兩種 42.23.0 都已由官方修正 |
| 端 | shared（server／client／單人同一段程式碼同一爆點，三端都保護） |
| 狀態 | **已退場**（42.23.0 官方補上三處缺值檢查；補丁先呼叫原版、原版沒出錯就不介入，保留為 regression 保險）。實機 42.23.0（2026-12-27，`fixes-e2e` 的 `reload-strap`，單人與專用伺服器各 1 輪）：裝彈速度 0.920，和官方算法相同，裝得進子彈，沒有接手的診斷行 |

### 症狀

特定裝備組合下按裝彈完全沒反應：子彈不消耗、彈匣不填充、沒有動畫。伺服器 log
（正式服實測 7 次/輪）：

```
java.lang.RuntimeException: Object tried to call nil in setReloadSpeed
  Lua(Vanilla).setReloadSpeed(ISReloadWeaponAction.lua:95)
```

42.22 起另一種：穿肩掛槍套、胸掛或 ALICE 腰帶吊帶，沒穿彈藥背帶時，裝填左輪、散彈槍、
栓動步槍等不吃彈匣的槍（或手拿近戰武器對彈匣裝子彈）一開始就出錯：
`attempted index: getClothingItemName of non-table: null`，一顆都裝不進去，之後裝彈動作每幀再出一個錯誤，直到動作被取消
（42.22.2 實機對照組，見「驗證」）。官方論壇 42.22.0 已有回報（topic 102797，ALICE 腰帶吊帶＋左輪）。
正式服 log 實據：2026-11-09 升到 42.22.2 後的第一個場次（約 85 分鐘）出現 20 次，都在 `:100`（散彈槍），13 次由裝彈
（`ISReloadWeaponAction:serverStart`）、7 次由上膛（`ISRackFirearm:serverStart`）進來；當時線上的 0.17.0 還不認得這種形狀，
照設計印一行 `NOT masking it (re-throwing): attempted index: getClothingItemName of non-table: null java.lang.RuntimeException` 後原樣重拋
（這串就是形狀二辨識比對的實際訊息）。之後三個深夜場次是 0 次。

### 根因

`ISReloadWeaponAction.setReloadSpeed`（`shared/TimedActions/`
`ISReloadWeaponAction.lua:75-114`）把 `character:getPrimaryHandItem()`（:86）
當「槍」用，:90 的 gate 只檢查「手上有東西＋穿彈藥背帶（`AMMO_STRAP`）或帶
`RELOAD_FAST_*` 標籤裝備」，沒檢查那東西是不是槍械：

```lua
-- :93  基類方法，安全（InventoryItem.java:3901，非槍回 null）
if gun:getAmmoType() == AmmoType.SHOTGUN_SHELLS then
-- :95  只有 HandWeapon 有（HandWeapon.java:2020）→ 非武器 call nil，當場拋
elseif gun:getMagazineType() then
```

觸發不需要手持槍：對彈匣裝子彈（`ISLoadBulletsInMagazine`）手上拿什麼都行。
server 端 `serverStart()`（:69-78）→ `initVars()`（:53-55）→ `setReloadSpeed`
在三個 `emulateAnimEvent` 註冊**之前**拋出——裝彈流程沒開始就中斷，action 掛著
直到 timeout。單人與 MP 客戶端走 `start()` → `initVars()`（:23）同樣會炸，
所以修在 shared。

42.22 的 :88／:90 多看 `RELOAD_FAST_MAGAZINES`：:88 看手上（`hasEquippedTag`），:90 的 gate 另加
`character:hasWornTag(ItemTag.RELOAD_FAST_MAGAZINES)`（`IsoGameCharacter.java:5099`，看身上穿的）。
原版帶這個標籤的是 `HolsterShoulder`（shoulderholster）、`Bag_ChestRig`(`_Tarp`)、`Bag_ALICE_BeltSus`(`_Camo`、`_Green`)（webbing），
都不在 `AMMO_STRAP`。穿著它們、沒穿彈藥背帶時 gate 也會進來；槍吃彈匣就在 :98 結束，
不吃彈匣時（散彈槍走 :100，左輪、栓動步槍與手持近戰武器走 :102）前面的標籤都不符，
就對 nil 的 `strap` 呼叫 `getClothingItemName()`（**形狀二**）。42.21 這兩行也在，但要手上拿著
帶 `RELOAD_FAST_*` 標籤的東西才進得來，正式服沒有紀錄；42.22 起一般裝備就會踩到。

### 修法

包裝 `ISReloadWeaponAction.setReloadSpeed`（static，7 個 caller 全部表查呼叫：
Reload／Eject／Insert／LoadBullets／UnloadFirearm／UnloadMagazine 的 initVars
以 rack=false、`ISRackFirearm` 以 rack=true）：

1. 先 `pcall` 原函式，成功即結束——**正常玩家的裝彈速度公式一個位元都沒動**，
   vanilla 更新公式時正常路徑自動跟進。
2. 原函式拋出時**正面辨識已知壞形狀**：
   - 形狀一：手持物存在且 `not instanceof(gun, "HandWeapon")`；
   - 形狀二：`getWornItem(ItemBodyLocation.AMMO_STRAP)` 是 nil，而且錯誤訊息含 Kahlua 對 nil 取值的完整訊息
     `attempted index: getClothingItemName of non-table: null`（`KahluaThread.java:1134-1137`；只比方法名稱會連別的 `getClothingItemName` 錯誤一起吞掉）。
   吻合才以 vanilla `:76-83`／`:109-112`
   的「無背帶加成」語意重算：`0.8 ＋ 裝填技能×0.10 － 恐慌×0.05`（rack 時
   `＋技能×0.04`、不扣恐慌）、駕駛中再 `×0.8`，寫入 `ReloadSpeed` 後各印一次
   診斷（兩種形狀分開）。形狀一：背帶那段（:85-108）本來就只對「手持槍械」有意義，跳過它是這個
   形狀下的正確語意，不是少算。形狀二：走到 strap 取值＝前面的標籤都不符，沒穿背帶時原版本來就是
   無加成，fallback 等於原版本來要給的值。重算再失敗整體退 1.0（下游
   `getReloadTime`（:70）`getVariableFloat("ReloadSpeed", 1.0)` 的預設值），
   不用算到一半的值。
3. 原函式因**其他原因**拋出（未來版本的新問題、或連辨識都失敗）→ 印一次
   警告後把原始錯誤**原樣重拋**——本補丁只承接它能辨識的形狀，不冒充、
   不掩蓋新的 regression。

不整函式替換：40 行複製面在遊戲更新時就是 40 行漂移風險；fallback 公式只在
「vanilla 自己已經炸掉、且確認是已知形狀」時承重，過期的最壞後果是壞形狀下
速度略偏，正常玩家永遠不受影響。公式係數已登記進 `check_vanilla_alignment.py`，
vanilla 改係數會被抓到。

server 端能連炸 7 次到 :95 也順帶證明了 fallback 用的
`getMoodles()`／`getPerkLevel()` 在 server 端安全（:79-:82 每次都先執行過）。

**已知限制：原版的錯誤堆疊照樣進 log**。Kahlua 在拋出的當下就把錯誤與 Lua 堆疊寫進 log、錯誤計數加一，`pcall` 接住也一樣
（`KahluaThread.java:893-896`；家族 `pitfalls.md`「包在 `pcall` 裡只會印一段堆疊」）。所以每次走 fallback，`console.txt`／
`server-console.txt` 仍有一段 `setReloadSpeed` 的原版堆疊（堆疊裡多一框 `MDFX_ReloadSpeedGuard.lua` 的 `wrapper`），裝彈照常完成；
本 MOD 自己的診斷才是一 session 一次。2026-11-10 42.22.2 實機 `fx4222-reload-sp` 的 `client1/console.txt` 可見。玩家畫面沒有提示（錯誤計數在原版只有
除錯用的錯誤視窗 `DebugErrorsWindow.lua` 在讀）。要讓堆疊消失得改成「先判斷、不呼叫原版」，那要把原版 :86-:104 的分支抄進來，沒做。
看 log 數原版錯誤時，帶 `wrapper(MDFX_ReloadSpeedGuard.lua` 這一框的是已被接住的。

**安裝機制**：sentinel 存 wrapper 自身引用；`Core.ResetLua` 重載時重新包裝、
後載 MOD 整支替換時 `OnGameBoot` 復查把「他的版本」當新 original 再包一層。
與另兩檔同款，詳見 MDFX_ButcherMeatRatio 節。

### 驗證

`lua scripts/test_reload_speed_guard.lua` — 38 項，全綠。涵蓋：原函式成功時
完全透傳（不重算、不多寫變數、不印診斷）、已知壞形狀 fallback 三種精確值
（rack=false：`0.8+4×0.10−2×0.05=1.1`；rack=true：`0.8+5×0.04=1.0` 恐慌不參與；
駕駛：`×0.8`）、診斷恰一次、未知原因（手持槍械卻拋／辨識自身拋錯／空手拋錯）
原樣重拋且不寫變數、fallback 也炸整體退 1.0、`setVariable` 拋錯不外洩、
重複載入不疊、後載 MOD 替換後復查重裝（正常路徑透傳到替換版＋壞形狀恢復被擋）、
vanilla 缺席不亂補、成員快照；形狀二：手持槍械、沒穿背帶、對 nil 取 `getClothingItemName` 的錯誤走 fallback（rack 與否都對），
兩種形狀的診斷各印一次、新的診斷不寫原版檔名行號；穿著背帶卻同樣拋錯、沒穿背帶但錯誤不是 `getClothingItemName`、
或方法名稱相同但不是對 nil 取值（`non-table: false`、其他訊息）都原樣重拋。

**mutation 驗證**（`抽掉防線 → 對應檢查轉紅 → 還原全綠`；2026-11-10 對現行 38 項重量）：

| 突變 | 轉紅 |
|------|------|
| 抽掉 `pcall` 保護（直接呼叫原函式） | 測試在第 [3] 節中斷（例外外洩） |
| 辨識永真（吞掉一切 exception） | 10 項（未知原因該重拋的全部失守） |
| fallback 係數 0.10→0.20 | 4 項（精確值 1.5≠1.1） |
| OnGameBoot 復查永遠自認在位 | 1 項（替換後 guard 未恢復） |
| 形狀二不看有沒有穿背帶 | 1 項（穿著背帶的同樣錯誤被吞） |
| 形狀二不看錯誤訊息 | 7 項（別的錯誤被吞） |
| 形狀二只比方法名稱 | 2 項（同方法名、不是對 nil 取值的錯誤被吞） |
| 拿掉形狀二 | 5 項（42.22 的錯誤外洩） |
| 兩種形狀共用一次診斷旗標 | 1 項（第二種形狀不印） |
| 形狀二印形狀一的訊息 | 3 項 |

遊戲內：手持手電筒＋穿彈藥背帶對彈匣裝彈——修復前 log 出現
`Object tried to call nil in setReloadSpeed` 且裝彈無反應；修復後裝彈正常完成、
log 出現一行 `[MinidoracatFixes] setReloadSpeed crashed ... fallback`。
手持槍械正常裝彈速度不變。

形狀二實機（2026-11-10，42.22.2，`fixes-e2e` skill 的 `reload-strap --define kit=holster`：穿肩掛槍套、沒穿彈藥背帶、手持空的左輪，走原版介面裝 6 顆）：

- 對照組（修正檔拿掉）單人 `fx4222-rlh-ctl-sp`、多人 `fx4222-rlh-ctl-mp`：`start()` → `initVars()` → `setReloadSpeed`（`ISReloadWeaponAction.lua:102`）
  拋 `attempted index: getClothingItemName of non-table: null`，多人伺服器的 `serverStart()`（:164）同樣拋；20 秒內一顆都沒裝進去，
  之後 `update`（:13）每幀再拋 `__sub not defined for operands`（單人 20 秒約 4,800 次，console.txt 開頭被洗掉，完整記錄在 `launcher.txt`）。
- 修正組單人 `fx4222-rlh-sp-final`、多人 `fx4222-rlh-mp-final`：`ReloadSpeed=0.800` 等於無背帶公式，6 顆裝滿、子彈扣 6 顆；診斷行
  `setReloadSpeed crashed on a missing ammo strap` 每端恰一行（多人的伺服器與客戶端各一行），沒有 `NOT masking it`。

形狀一同日在 42.22.2 重跑（`kit=strap`：彈藥背帶＋手持手電筒，對彈匣裝 5 顆）：單人 `fx4222-reload-sp2`、多人 `fx4222-reload-mp2` 都 PASS，
診斷行 `setReloadSpeed crashed on a non-firearm` 每端恰一行。

### 可退場條件

形狀一：官方在 :95 前檢查手持物是否槍械（`check_vanilla_alignment.py` 對
`instanceof(gun, "HandWeapon")` 形狀有 exithint），或改用基類安全的查法。
形狀二：官方在 :100／:102 對 `strap` 判 nil（exithint：`strap and strap:getClothingItemName()`）。
兩種都修好才移出；只修一種時，把那一種的辨識拿掉。

42.23.0 兩種都已達成：`ISReloadWeaponAction.lua:95` 先看 `gun.getMagazineType` 在不在，`:100`／`:102` 先看 `strap` 是不是 nil。
官方修好後，手持手電筒＋穿彈藥背帶對彈匣裝子彈會拿到背帶的 1.15 倍加成（`:102`、`:107`；0.8 變成 0.92），以前拋錯後補丁算的是沒有加成的 0.8。
`check_vanilla_alignment.py` 改登記「官方修正仍在」的 3 條 retired 指紋，官方拿掉時會提醒。

---

## MDFX_PetAnimalGuard — 撫摸動作 server 端解析不到動物

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_PetAnimalGuard.lua` |
| 影響版本 | Build 42.20.4 |
| 端 | server，且只在 `isServer()` 安裝（此形狀只存在於 server 端的封包重建；單人／客戶端的 `self.animal` 是 `new()` 當下的本地物件引用，不會是 nil） |
| 狀態 | **現役** |

### 症狀

MP 下撫摸動物，動物在 3 秒撫摸期間死亡／卸載／離開同步範圍：撫摸加成沒生效
（動物都沒了，本來就給不了），伺服器留下髒例外（正式服實測 1 次/輪）：

```
java.lang.RuntimeException: attempted index: petAnimal of non-table: null
  Lua(Vanilla).animEvent(ISPetAnimal.lua:88)
```

### 根因

server 以 `NetTimedAction.parse`（`NetTimedAction.java:142-171`）重建 action：
以 `new` 的參數名從封包反序列化引數（`:41-51` 用 prototype locvars 對應），
`ISPetAnimal.new(character, animal)` 的 animal 由序列化物件 id 解析，動物已
死亡／卸載時解析結果是 nil。`new()`（:95-101）只做欄位賦值所以照樣成功；
`serverStart()`（:81-84）不碰 `self.animal`，只註冊 3 秒後的模擬事件
（`emulateAnimEventOnce` → `AnimEventEmulator`，`LuaManager.java:12189`）。
3 秒到，`animEvent`（:86-93）在 :88 對 nil 解參考拋錯；之後 timeout →
`NetTimedAction.perform` → `complete()`（:69-72）同一行再炸一次
（protectedCall 包住，log 再髒一次）。

**vanilla 自己知道這形狀該怎麼防**——隔壁檔 `ISLoadBulletsInMagazine:serverStart()`
（:70-73）就有一模一樣的 guard：

```lua
if not self.magazine then self.netAction:forceComplete() return end
```

`ISPetAnimal` 少寫了這段。

### 修法

比照 vanilla 自家慣例，包裝三個 method（class 表替換；PZ fork 的
`KahluaTableImpl.rawget` 走 metatable 鏈——`KahluaTableImpl.java:98`——所以
Java 端 `serverStart`／`complete`／`animEvent` 的 rawget 派發都拿得到包裝版）：

| method | animal 為 nil 時 | 依據 |
|--------|-----------------|------|
| `serverStart` | 印一次診斷、`netAction:forceComplete()`、不註冊模擬事件 | 主閘，`ISLoadBulletsInMagazine:70-73` 同款 |
| `animEvent` | 只攔 `pettingFinished` 靜默略過；**其他 event 原樣透傳**（未來 vanilla 新增的行為照常暴露，本修復不隱藏未知問題） | 第二道保險 |
| `complete` | 回 `false` | `ISButcherAnimal:complete` 對「屍體被別人撿走」的 vanilla 先例（:51-53）；Java 端 `NetTimedAction.perform` 把 false 傳回 `ActionManager`（`ActionManager.java:64`），action 走 Reject 流程通知 client 移除——比回 true 更正確（`forceComplete()` 只更新 `endTime`，不代表成功） |

動物存在的正常撫摸三個 method 全部原樣透傳，零行為差異。
診斷每 session 只印一次（與另兩檔同款節流）。

**安裝機制**：0.6.0 起改走共用骨架 `shared/Fixes/MDFX_Guard.lua`——`isServer()`
閘門、形狀檢查（三個 method 都要在）＋一次性 `NOT installed` 診斷、marker 冪等
（錨在 `serverStart`，三個 method 同批安裝）、立即安裝＋`OnGameBoot` 復查、
診斷節流。行為與 0.5.0 相同，只多了 `isServer()` 閘門（單人不再安裝——那一端
本來就永遠不會觸發）。

### 驗證

`lua scripts/test_pet_animal_guard.lua` — 32 項，全綠。涵蓋：`isServer()` 為假
時零介入、動物存在時三個 method 全透傳、nil 時 serverStart 擋下＋`forceComplete`
恰一次＋診斷恰一次、`netAction` 也 nil 不炸、`pettingFinished` 靜默略過而其他
event 照常透傳、complete 回 false、重複載入不疊、後載 MOD 替換後復查重裝
（壞形狀恢復被擋＋正常路徑透傳到替換版）、vanilla 缺席／部分缺席不亂補、
成員快照。含對照組：stub vanilla 對 nil 動物確實拋錯。

**mutation 驗證**（`抽掉防線 → 對應檢查轉紅 → 還原全綠`）：

| 突變 | 轉紅 |
|------|------|
| serverStart 主閘拆掉 | 4 項 |
| complete 改回 true | 3 項 |
| animEvent 第二道保險拆掉 | 2 項 |
| `MDFX_Guard` 拆掉 `isServer()` 閘門 | 2 項 |
| `MDFX_Guard` 拆掉冪等 marker | 4 項 |
| `MDFX_Guard` 拆掉診斷節流 | 1 項 |

遊戲內：MP 撫摸動物並讓另一管理端立即移除該動物——修復前 3 秒後 server log
出現 `attempted index: petAnimal` 例外；修復後 log 出現一行
`[MinidoracatFixes] ISPetAnimal.serverStart: animal resolved to nil`、無例外。

### 可退場條件

官方在 `ISPetAnimal:serverStart` 補上與 `ISLoadBulletsInMagazine` 同款的
nil guard（`check_vanilla_alignment.py` 對 `if not self.animal then` 形狀有
exithint）。

---

## 0.6.0 的六條 server 端 vanilla 守衛 — 索引

六條都是同一型：dedicated server 的封包重建路徑（`NetTimedAction.parse`，
`NetTimedAction.java:142-171`）餵進 vanilla 沒防到的形狀，於是在 server 端拋錯。
共用骨架 `shared/Fixes/MDFX_Guard.lua` 負責 `isServer()` 閘門、形狀檢查＋
一次性 `NOT installed` 診斷、marker 冪等、`OnGameBoot` 復查、診斷節流。

**完整根因、取捨、行號出處與「為什麼不那樣修」都寫在各 `.lua` 檔頭**——這裡
只留索引，避免同一份推導維護兩份。爆點行與依賴符號登記在
`scripts/check_vanilla_alignment.py`（`MDFX_WorldObjectCheckWeapon` 42.21 退場後，改登記「官方修正仍在」的 4 條 retired 指紋：`ItemUtils.checkWeapon` 與三個呼叫點）。

| 修復 | 檔案（`server/Fixes/`） | 爆點 | 頻率 | 玩家可見後果 | 退場條件 | 測試 |
|------|------|------|------|------|------|------|
| MDFX_WorldObjectCheckWeapon | `MDFX_WorldObjectCheckWeapon.lua` | 全域 `ISWorldObjectContextMenu` 在 server 上是 nil；`ISDestroyStuffAction.lua:312`、`ISPickUpGroundCoverItem.lua:35`、`ISRemoveBush.lua:79` 無條件呼叫 `checkWeapon` | 20–140 次/天（最大單項） | 工具最後一擊用壞時動作沒收尾、壞工具不卸裝 | **42.21 已退場**：官方把 `checkWeapon` 搬成 `shared/Items/ItemUtils.lua` 的 `ItemUtils.checkWeapon`，三個呼叫點改呼叫它；偵測到就不安裝 | `test_world_object_check_weapon.lua`（37 項） |
| MDFX_MilkAnimalGuard | `MDFX_MilkAnimalGuard.lua` | `ISMilkAnimal.lua:70`（同形狀另有 `:92`、`stress():41`） | 爆發日 50–320 次 | 擠奶動畫演完、桶子沒有奶 | 判準改成「桶子存在**且**有流體容器」並修掉 `:41` | `test_milk_animal_guard.lua`（342 項）。同一支也修「選『全部』時挑錯下一個容器」，見下方 `## MDFX_MilkAnimalGuard` |
| MDFX_ConsolidateDrainableGuard | `MDFX_ConsolidateDrainableGuard.lua` | `ISConsolidateDrainable.lua:33` 扣來源、`:35` 目的物缺 `setUsedDelta` | 12 次/3 天 | **部分更新**：液體憑空消失、client 與 server 量不一致（本批唯一資產風險） | `:33` 之前驗兩邊型別，或 `setUsedDelta` 提到 `InventoryItem` 基類 | `test_consolidate_drainable_guard.lua`（58 項；`--mutants` 14 個） |
| MDFX_ClothingExtraGuard | `MDFX_ClothingExtraGuard.lua` | `ISClothingExtraAction.lua:67`（`complete:125` 缺 `isValid:6` 那道 nil guard） | 9 次/3 天 | 換裝失敗＋髒堆疊（衣物本來也不在了） | **42.23.0 已退場**：官方讓 `complete()` 先呼叫 `isValid()`（`:139-140`），`createItemNew` 也先判 nil（`:83`）；衣物不在時補丁回同樣的 false，保留為 regression 保險 | `test_clothing_extra_guard.lua`（26 項） |
| MDFX_MoveablesActionGuard | `MDFX_MoveablesActionGuard.lua` | `ISMoveablesAction.lua:308`（`place` 模式 `item` 為 nil） | 16 次/3 天 | 無——引擎本來就當「動作被拒」（`NetTimedAction.java:159-163`），只有 log 噪音 | `:308` 之前檢查 `item` | `test_moveables_action_guard.lua`（28 項） |
| MDFX_LockDoorsGuard | `MDFX_LockDoorsGuard.lua` | `ISLockDoors.lua:46` 對 `VehiclePart` 做 `..` | 2 次/8 天 | 車門只鎖到一半（邊走邊寫留下部分更新） | `:46` 的 `part` 包上 `tostring`（像 `:42`） | `test_lock_doors_guard.lua`（47 項；`--mutants` 22 個） |

**`MDFX_WorldObjectCheckWeapon` 42.21 退場**：42.21 的 `ItemUtils.checkWeapon`（`ItemUtils.lua:16-34`）與舊版
`ISWorldObjectContextMenu.checkWeapon` 等價（含同一個 `isServer()` 分支），`ISWorldObjectContextMenu.checkWeapon` 整支刪除，
`ISDestroyStuffAction.lua:340-341`、`ISPickUpGroundCoverItem.lua:34-35`、`ISRemoveBush.lua:78-79` 改呼叫它。補丁在
`onServer` 先看 `ItemUtils.checkWeapon`，是 function 就不建立 server 端的 `ISWorldObjectContextMenu` 全域、不印診斷，
保留為 regression 保險（mutation：拿掉這道檢查 → [7b] 3 項轉紅）。正式服 42.21 第一場（約 3 小時）仍有一次
`checkWeapon called on the server`：原版已不呼叫舊名，呼叫者是 NicksSledgehammerFix（整支覆寫
`ISDestroyStuffAction:complete`，自帶 `if ISWorldObjectContextMenu then` 檢查）。退場後 server 上表是 nil，它照自己的
設計跳過換裝、不拋錯，回到本 MOD 0.6.0 之前的狀態；該 MOD 在 42.21 單人（客戶端有表、沒有 `checkWeapon`）會拋錯，屬它自己要跟進的改名。

**`MDFX_LockDoorsGuard` `42.22.2-0.28.0` 起強化伺服器端驗證**：多人伺服器完成「鎖車門／解鎖車門」（`ISLockDoors`）時，照原版選單給這個選項的條件
（`ISVehicleMenu.lua:176-182`、`ISVehiclePartMenu.lua:360-364`）再檢查一次角色坐在這台車上；不符就拒絕：一扇門都不動、回 false。
和原版的差異（使用者 2026-12-06 同意）：沒坐在這台車上時，不能用這個動作鎖或解鎖整台車的門。拒絕時伺服器記一行
`[MinidoracatFixes] MDFX_LockDoorsGuard refused locking or unlocking the doors (not seated in this vehicle) of <車輛腳本> id=<車輛編號> at <x>,<y>,<z> by <連線> (#<第幾行>). See docs/fixes.md MDFX_LockDoorsGuard`，
連線的寫法與額度同 `MDFX_TakeEnginePartsGuard`（每個連線 20 行，超過印一次 `… further refused door locks from this connection are not logged until the counters reset.`）；
記錄時出錯印一次 `… could not log a refused door lock.`、照樣拒絕。實機驗證併在 `MDFX_VehicleActionGuard` 的 E2E `vehicle-actions-control`（見該節「驗證」）。

### 共用骨架的驗證

`MDFX_Guard` 本身沒有獨立測試檔——它的每一項責任都被上面六支（＋
`test_pet_animal_guard.lua`）覆蓋，mutation 也直接打在 `MDFX_Guard.lua` 上：

| 突變（`MDFX_Guard.lua`） | 轉紅 |
|------|------|
| 拆掉 `isServer()` 閘門 | 七支測試的 [1] 段全紅（2–3 項/支，client／單人被介入） |
| 拆掉冪等 marker 比對 | 走 `wrap` 的六支全紅（2–4 項/支，wrapper 疊第二層） |

各守衛自己的防線 mutation 見下表（`抽掉防線 → 對應檢查轉紅 → 還原全綠`）：

| 修復 | 突變 | 轉紅 |
|------|------|------|
| （`MDFX_Guard`） | 拆掉診斷節流 | 七支各 1 項（log 洪水） |
| WorldObjectCheckWeapon | 「不覆蓋既有版本」的檢查拆掉 | 2 項後中斷（蓋掉別人的實作） |
| WorldObjectCheckWeapon | 耐久 gate `<= 0` 反轉成 `>= 0` | 3 項（正常路徑不再空轉） |
| WorldObjectCheckWeapon | 診斷節流拆掉 | 1 項 |
| MilkAnimalGuard | `--mutants` 40 個：見 `## MDFX_MilkAnimalGuard` | 全部抓到 |
| ConsolidateDrainableGuard | `--mutants` 14 個：不載入、只看目的物、`update` 不結束動作、`complete` 回 true 或不記、取類型不先判物品、不寫類別、來源與目的對調、同組合不節流、沒有組合上限或上限說明、取類型不包 `pcall`、`MDFX_Guard` 閘門與 marker | 全部抓到 |
| ClothingExtraGuard | nil 判準拆掉 | 7 項 |
| ClothingExtraGuard | 回傳值改成 true（不走 Reject） | 2 項 |
| MoveablesActionGuard | 形狀判準拆掉 | 7 項 |
| MoveablesActionGuard | 判準少了 `mode == "place"` 這半 | 2 項（其他模式被誤擋） |
| LockDoorsGuard | 無門部件的預掃拆掉 | 9 項 |
| LockDoorsGuard | 中止改成照樣呼叫原函式（恢復部分更新） | 9 項 |
| LockDoorsGuard | 回傳值改成 true | 2 項 |

### 殘留風險

診斷行在原本的 `source or target is not a DrainableComboItem` 後面加上兩邊的物品類型與 Java 類別（`42.22.2-0.25.0` 起）：`(source=<全名>(<類別>) target=<全名>(<類別>))`，不是物品時只寫類別（nil 寫 `nil`）。
同一種「來源→目的」組合一 session 印一行，最多 8 種，第 8 種另附 `Reached LOG_LIMIT=8 item type pairs`；取類型出錯時改印一次 `could not log the item types`，動作照樣中止。
舊版沒寫兩邊的物品類型，正式服的 24 次看不出是哪種「來源→目的」組合。玩家實際損失量要在隔離環境實測才能宣稱，不做量化推測。

---

## MDFX_FarmingSyncDedupe — 原版農作物同步改成「有變才送」

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_FarmingSyncDedupe.lua` |
| 影響版本 | Build 42.20.4 |
| 端 | server，只在 `isServer()` 安裝（單人的 `transmitModData` 本來就不送，`IsoObject.java:4805-4815`；客戶端不載入 `SPlantGlobalObject`） |
| 類型 | **不是例外**，是原版的重複同步：內容沒變也照送 |
| 狀態 | **現役**（42.20.4-0.7.0 起） |
| 官方回報 | [#103851](https://theindiestone.com/forums/topic/103851-x/)（2026-12-06 在 Suggestions 開串，和 JavaPatch 的幾項伺服器小額效能問題合成一篇） |

### 症狀

多人伺服器上，玩家走過農地時伺服器出向流量明顯墊高。正式服唯讀抓包（60 秒出向）
裡含作物 modData 鍵名的封包 6,952 個、5.2 MB，佔出向 3.4%；其中 6,918 個是地圖內建
枯作物（`state=destroyed`、名稱「Destroyed Farming_none」）的載入時重送，幾乎全送給同一位
正在穿越農地的玩家、整分鐘約 100 包/秒。同批另外三份較短取樣佔 0.6–0.9%。

### 根因

伺服器在兩個時機把作物的名稱、sprite、整份 modData 無條件重送給範圍內所有連線
（`GameServer.java:2887-2890`、`:2899-2905` → `INetworkPacket.sendToRelative:173-182`；
範圍是連線的 chunk map＋`relevantRange` 8–12 chunk，`UdpConnection.java:211-232`、
`GameServer.java:2772-2773`）：

1. **載入時**。`SPlantGlobalObject:stateFromIsoObject`（`server/Farming/SPlantGlobalObject.lua:43-56`）
   與 `stateToIsoObject`（`:58-87`）在 `isServer()` 時固定送三包（`:51-55`、`:82-86`）。
   呼叫者是 `SGlobalObjectSystem:loadIsoObject`（`server/Map/SGlobalObjectSystem.lua:133-149`）；
   `MOFarming.lua:126-137` 把枯作物 `vegetation_farming_01_13/14` 與各作物的 sprite／unhealthy／
   dying／dead 四組 sprite 掛在 `MapObjects.OnLoadWithSprite`，所以伺服器每載入一個 cell
   （`ServerMap.java:950-956` RecalcAll2 → `IsoChunk.java:3825` `MapObjects.loadGridSquare`），
   格內每株作物三包。
   - 這三包沒有人收得到：伺服器只卸載「沒有任何連線 `isRelevantTo`」的 cell
     （`ServerMap.java:539`、`:589-615`），客戶端的 chunk 要等伺服器端 `loaded` 後才從
     記憶體現場序列化（`PlayerDownloadServer.java:158-164`、`:234`）。載入當下沒有客戶端
     持有這個 chunk，封包被 `ObjectModDataPacket.parse` 以 object is null 丟掉（`:50-56`），
     客戶端之後拿到的 chunk 本來就含載入後的狀態。
   - `stateFromIsoObject` 本身只讀 iso object、不寫，那三包只是 `:48-49` 註解說的
     「MapObjects 載入程式可能改過 iso object」保險，而那也發生在同一個 chunk 載入流程裡。
2. **定期**。`SFarmingSystem:EveryTenMinutes`（`SFarmingSystem.lua:87-128`）每次都
   `checkPlant` → 每株非 destroyed／harvested 作物 `checkPlant2`（`:264-290`）→
   最後無條件 `saveData`（`SPlantGlobalObject.lua:771-777`）→ `transmitModData`（`:775`）。
   翻土、枯死、腐爛的作物值不會變，照樣每 10 遊戲分鐘整份重送。地圖內建枯作物還沒被踩過時
   `NewDestroyed` 寫的是 `state = "destroy"`（`MOFarming.lua:43`），`isAlive()` 把它當活的，
   所以它們也在這條路上。

`ObjectModDataPacket` 每次送整份 modData（`:38-47`），客戶端載入前先 wipe
（`KahluaTableImpl.java:292-294`）；一株作物約 22–26 個鍵、0.5–0.8 KB。

### 修法

只在 `isServer()` 安裝，而且**只包原版自己的函式**：`getFilenameOfClosure`
（`LuaManager.java:7321-7323`）要指向原版 `SPlantGlobalObject.lua`、路徑不含 `/mods/`
（與 `LuaClosure.java:170` 判斷 Vanilla／MOD 的方式相同）。別的 MOD 已覆寫的 method 不碰、
印一行 `NOT installed`——這個 wrapper 會擋掉原函式的送包，包到別人的版本等於吞掉對方的同步。
三個 method 各自判斷、各自安裝。

| method | 原版 | 修正後 |
|---|---|---|
| `stateFromIsoObject`／`stateToIsoObject` | `isServer()` 時固定送 NAME、SPRITE、modData | 原函式本體照跑，但用 `setfenv` 給它一張自己的全域表，本體裡的 `isServer()` 回 false、那三包不送（`BaseLib.java:152-180`：只改這一個 closure 的 env；`KahluaThread.java:272-275` GETGLOBAL 查 `closure.env`，它呼叫的其他函式不受影響）。wrapper 比對呼叫前後，名稱變了送 NAME、sprite 物件換了送 SPRITE、modData 內容變了送 modData，順序同原版 |
| `saveData` | 無條件 `transmitModData` | 先做原版的 `toModData`（`:774`）；「寫入前後相同」**而且**「和同一株作物在這一格上次實際送出的相同」才不送，其餘交給原函式照原版送 |

幾個判準的理由：

1. **`saveData` 不能只比寫入前後**。`setSpriteName`／`setObjectName`（`:108-121`、`:93-106`）
   先把整份 modData 寫進 iso object 卻只送 SPRITE／NAME（`:118`、`:103`），播種（`:732-733`）、
   生長（`SFarmingSystem.lua:288-289`、`farming_vegetableconf.lua:124-128`）、枯死與踩爛
   （→ `deadPlant` 的 `:765`）都是這樣接著 `saveData`。到了 `saveData` 裡寫入前後幾乎總是相同，
   只比前後會把這些真正有變的同步全部吞掉（離線突變實測轉紅，見「驗證」的突變表）。所以基準是「上次實際送出」。
2. **寫入前後也要比**。客戶端送來的 `ObjectModData` 會先改掉伺服器的 iso modData 再轉給其他人
   （`ObjectModDataPacket.java:50-96`），`toModData` 蓋回原值之後只有「寫入前」看得到差異。
3. **sprite 比物件本身**。`setSpriteFromName` 不更新 `spriteName` 欄位
   （`IsoObject.java:1979-1982`、`getSpriteName` 的 `:2235-2237`），用名稱比會漏掉 sprite 變化。
4. **比內容不比 table identity**。照 `KahluaTableImpl.save`（`:210-231`、`:379-401`）實際會上線的
   型別（鍵 string／number，值 string／number／boolean）做一份平坦拷貝，逐鍵比值、比鍵數，跟走訪
   順序無關、分得出 `"1"` 與 `1`；數字照原值比，`tostring` 精度以下的差與 0／-0 都算變（往多送的方向）。
   遇到巢狀 table、拷貝或比較本身拋錯就當「看不出來」，照原版送。2026-11-26 前是排序後組成字串再比，
   正式服一萬株作物時這段佔掉每 10 遊戲分鐘 `checkPlant` 約四成，改成逐鍵比（見
   `MDFX_FarmingCheckPlantOnce` 的「效能」）。
5. **基準跟著作物，不只跟著座標**。同一格會換作物：鏟掉重種（`farmingCommands.lua:67-78` → `SFarmingSystem.lua:524-527`）、
   `MDFX_FarmingGosPrune` 移出後重建，都是新的全域物件、新的 Lua 表（`GlobalObjectSystem.java:36-45` 每次 `makeObject`、
   沒有物件池；`GlobalObject.java:17-24` 各自 `newTable`；`SGlobalObject.lua:70-71` 作物表就是那張表）。新地圖物件在客戶端是翻土，
   播種的 `setSpriteName` 先默寫 modData（`:732`），`saveData` 時寫入前後相同；內容若又剛好等於舊作物送過的
   （同遊戲小時、同種子，health 與生長偏移的亂數也抽中同值），只看座標就會把這次同步吞掉，客戶端停在翻土。
   所以基準另記是哪一株作物送的，換了就當沒有基準。比身分用 `rawequal`：Kahlua 的 `==` 遇到兩張不同的 table
   會先找 `__eq`（`KahluaThread.java:543-566`），原版作物類別沒有，但別的 MOD 加了就會改變結果或拋錯。
   不拿作物表當基準表的鍵：Kahlua 沒有弱表，被移除的作物會佔名額到清表。2026-11-27 修，之前只看座標（0.22.0 以前就有）。

不做陷阱與營火：陷阱（`STrapGlobalObject.lua:30-98`）載入時同款三包，但數量遠少於作物、
modData 帶巢狀 `zones`，抓包裡沒有它的份量；點燃的營火每遊戲分鐘 `fuelAmt` 都在變
（`SCampfireSystem.lua:135-145` → `SCampfireGlobalObject.lua:262-263`），「有變才送」省不到，
要省只能降頻，那會讓客戶端看到舊的燃料量。

**安裝機制**：`MDFX_Guard.onServer`（立即一次＋`OnGameBoot` 復查）。本 session 裝過的 method
記下來之後就不再動：後載 MOD 包了我們或換掉我們，都不接回去。`Core.ResetLua` 重載時 vanilla
重建 class、本檔重跑，重新安裝。

### 殘留風險

- **基準表**按座標存「哪一株作物＋它上次送出的 modData 平坦拷貝」（一格一筆，換了作物就覆寫），格數到 20000 就整張清掉重來
  （清掉只讓那些格下一次照原版送一次）；格數是本 session 走過 `saveData`（且當時 iso object 在記憶體裡）的作物格數；
  地圖內建枯作物還是 `destroy` 狀態時每 10 遊戲分鐘都會走、會佔一格，踩爛成 `destroyed` 之後就不再走定期那條。
- **`MDFX_FarmingGosPrune` 重建的枯死／腐爛作物，每次重建後第一次 `saveData` 照原版送一包**（新的作物表沒有基準）。
  0.23.0 以前這包不送（舊基準只看座標、內容相同）；正式服 GOS 條目裡腐爛約 14%、枯死約 4%（見 `MDFX_FarmingGosPrune`），
  實機沒量過多送了多少。踩爛／已收成的不走定期 `saveData`（`SFarmingSystem.lua:265`），不受影響。原版同一時間點每株本來就送，不會多於原版。
- **換株靠作物表的身分**：官方若改成重用同一張表（`newObject` 加物件池），就退回只看座標（重種可能漏送）；
  `check_vanilla_alignment.py` 有四條指紋（作物表就是 modData 表、各建一張、`makeObject` 每次 new、`newObject` 直接 `makeObject`）。
- **伺服器送的 modData 客戶端沒收到，之後內容沒變就不再送**：客戶端在 chunk 下載途中收到的 `ObjectModData`
  找不到物件就丟（`ObjectModDataPacket.java:53-56`）。仍會走 `checkPlant2` 到 `saveData` 的作物，原版下一個 10 遊戲分鐘
  會整份重送補上，修正後要等內容真的有變；踩爛、已收成的原版本來就不走定期 `saveData`（`SFarmingSystem.lua:264-265`），
  兩版一樣不會補（踩爛的另有 `MDFX_FarmingDestroyResync` 在客戶端又打到它時限頻補送）。
- **被踩爛的地圖枯作物仍會送 SPRITE**。`typeOfSeed = "none"` 的作物被踩時 `destroyThis` 取不到
  sprite，原版 `setSpriteName(nil)` 把 luaObject 的 `spriteName` 變成 nil；之後每次載入，引擎照
  iso 的 `spriteName` 欄位另建一個 sprite（`IsoObject.java:1301-1303`），`stateToIsoObject` 又
  `setSpriteFromName(nil)` 換成無名 placeholder（`IsoSpriteManager.java:47-48`、`:77-81`），sprite
  物件每次都真的換了。照「有變才送」規則仍送這一包小的 SPRITE，NAME 與 modData 不送。
- **客戶端自己改的本地 modData 不會再被定期覆蓋**。原版每 10 遊戲分鐘整份重送，順帶把客戶端的
  本地改動蓋回去；修正後只有伺服器端真的有變才送。原版客戶端不改作物 modData（`CGlobalObject.lua:46-50`
  只讀），只有自己改又不送的第三方 MOD 會看到差異。
- **GOS 新增物件的廣播不在範圍內**：新建作物 luaObject 時 `newLuaObjectOnClient` →
  `addGlobalObjectOnClient` 送給**所有**連線（`SGlobalObjectNetwork.java:91-103` → `sendPacket` `:39-62`），
  每株作物一生一次、內容只有座標（farming 沒設 `objectSyncKeys`）。

### 驗證

`lua scripts/test_farming_sync_dedupe.lua` — 84 項，全綠。涵蓋：`isServer()` 為假時零介入（連原函式的
全域表都不動）、安裝只換三個 method 不加成員、載入時沒變零封包而原版同狀態固定三包（對照組）、
名稱／sprite 物件／modData 各自變化只補送那一項且順序同原版、`stateFromIsoObject` 零封包、
`saveData` 無基準照送／沒變不送不呼叫原函式、`setSpriteName`／`setObjectName` 之後的
`saveData` 必須送、iso modData 被外部改寫（客戶端轉送、MOD 直寫額外鍵、少一個鍵）必須送、比對與走訪
順序無關、分得出 `"1"` 與 `1`、只改數字鍵的值與布林值 false→true 都送（送過後不再送）、
`tostring` 精度以下的差與 0／-0 算變（-0 送過後不再送）、不上線的鍵與值變動不算變、
巢狀 table、拷貝失敗、逐鍵比較失敗（存與載兩條路）都照原版送、看不出來那次之後基準作廢（巢狀 table 消失時照送）、
基準按座標分開、同一格換了作物（鏟掉重種且內容等於舊作物送過的、移出後重建）時照送一次、作物類別有 `__eq` 也只比身分不呼叫它、基準超過 20000 格整張清掉後照原版送一次、清掉後計數歸零（不會每個新格都清一次）、
原函式拋錯原樣外洩、別的 MOD 覆寫的 method 不碰（含 Windows 反斜線路徑的原版判斷）、形狀不符不裝、
本檔重跑與 `OnGameBoot` 不疊、後載 MOD 換掉後不接回去、診斷一 session 一次。

**mutation 驗證**（`抽掉防線 → 對應檢查轉紅 → 還原全綠`）：

| 突變 | 轉紅 |
|------|------|
| `saveData` 只比寫入前後（交接提案的判準；2026-11-27 對 84 項重測） | 18 項（播種、`setObjectName` 後、額外鍵、無基準首送、同格換作物全部漏掉） |
| 不看擁有者／送出時不記擁有者／送出時沿用舊擁有者（2026-11-27，84 項） | 3／20／3 項 |
| 擁有者改用 `==` 比（2026-11-27） | 2 項（作物類別有 `__eq` 時拋錯） |
| 診斷旗標不分種類（2026-11-27） | 1 項 |
| `saveData` 只比上次送出、不比寫入前 | 1 項（客戶端轉送後不蓋回） |
| 不送的路徑不做 `toModData` | 2 項 |
| 拿掉 `setfenv`（原函式照送三包） | 7 項 |
| 載入時不比名稱／不比 modData | 各 2 項 |
| sprite 改比 `getSpriteName` | 2 項 |
| 逐鍵比較：任一份 nil 當相同／不比鍵數／不分 0 與 -0／不包 `pcall`（2026-11-26） | 3／7／1／3 項 |
| 平坦拷貝：巢狀 table 不回 nil／不過濾值型別／不過濾鍵型別／不收數字鍵／不收布林值（2026-11-26） | 2／1／1／1／1 項 |
| 載入時改比 table identity（2026-11-26） | 6 項 |
| 拷貝拿掉 `pcall` | 3 項（例外外洩） |
| 來源判斷永真／不看 `/mods/`／不正規化反斜線 | 4／3／1 項 |
| 拿掉 `installed` 冪等 | 1 項（復查把自己的 wrapper 當成別人的） |
| 基準表到上限不清／新格不計數／清掉後計數不歸零（2026-11-26） | 各 1 項 |
| 看不出來時不作廢這格的基準（2026-11-26） | 1 項（巢狀 table 消失後漏送） |
| （`MDFX_Guard`）拆掉 `isServer()` 閘門／診斷節流 | 3／3 項（2026-11-27 起本檔另有 skip 診斷旗標，節流突變少抓 1 項） |

**實機**（`fixes-e2e` 的 `farming-sync`，no-Steam 專用伺服器＋MP 客戶端，同一份情境跑兩輪：
對照組把修正檔從該輪快照拿掉＝原版，修正組照常）。在 Muldraugh 蓋 30 株作物（翻土、生長中、
枯死、踩爛各 6，另 6 株仿地圖內建枯作物），離開到伺服器卸載再回來算一次 cell 載入，數伺服器端
實際呼叫的送包；10 分鐘週期在客戶端的本地 modData 放哨兵，收到 `ObjectModData` 會被整份 wipe。

| 量測 | 原版（對照組） | 修正後 |
|---|---|---|
| 第一次重載（仿地圖作物走 `stateFromIsoObject`，其餘 `stateToIsoObject`），18 次載入呼叫 | 54 包（3×18） | 0 包 |
| 第二次重載（仿地圖作物一半踩成 `destroyed`），18 次載入呼叫 | 54 包 | 3 包（只有被踩爛的 "none" 枯作物的 SPRITE，見殘留風險） |
| 10 分鐘週期 `saveData`（翻土／生長中／枯死／`destroy` 狀態） | 84 次呼叫、84 包 | 63 次呼叫、0 包 |
| 客戶端哨兵保留（沒收到重送） | 翻土 0／6、枯死 0／6 | 全部 6／6 |

兩輪都驗了澆水、施肥、生長、播種（翻土→播種）、踩爛、枯死、踩爛地圖枯作物（`destroy`→
`destroyed`，名稱變、sprite 不變）七種變化：每一種伺服器端都真的變了，客戶端的名稱、sprite、
modData 在下一次輪詢（約 0.5 秒）就與伺服器逐鍵相同。修正組伺服器 log 有 `installed` 與兩行
首次 skip 診斷；兩輪收回的 console 都沒有 Lua 例外（只有開機期固定雜訊與原版 `MOWoodenWalFrame`
的 `IsoThumpable not found`，對照組同樣出現）。

2026-11-27 情境加「同格重種」（伺服器暫時固定 `ZombRand`，照 `Commands.plow` 鏟掉重翻兩次，
讓新作物的 modData 逐鍵等於舊作物送過的；伺服器端當場驗這個前提與新作物播種送 1 包；9950X3D）：
0.23.0 在這一步 FAIL（新作物播種送 0 包；第一版情境 `fxrp-old-1127` 沒有伺服器端斷言，走到客戶端比對，讀到客戶端停在翻土 `md.state plow ~= seeded`）；這次的修正 PASS（35 個 CHECK，客戶端約 0.5 秒後一致），
兩版三段計數逐項相同；原版對照組也 PASS（31 個 CHECK，載入每次 3 包、每次 `saveData` 都送）。

### 可退場條件

官方把載入時的三包與 `saveData` 的送包改成比對後才送，或拿掉載入時那三包。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`：`:43-56`、`:58-87` 的本體（`isServer()`
只用在結尾三包、之後直接結束）、`:771-777` 整個 `saveData` 本體、`MOFarming.lua` 的載入註冊、
`SFarmingSystem.lua` 的定期觸發，任一改變都會 CHANGED，要人工重核。

---

## MDFX_FarmingCheckPlantOnce — 農作每 10 遊戲分鐘的全表檢查，每株作物向引擎多取一次物件

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_FarmingCheckPlantOnce.lua` |
| 影響版本 | Build 42.22.2 實測（原版 `server/Farming/SFarmingSystem.lua`、`server/Map/SGlobalObjectSystem.lua`） |
| 端 | dedicated server＋單人（`isClient()` 早退；`checkPlant` 只在伺服器端跑） |
| 類型 | 原版**每 10 遊戲分鐘的多餘取物件**（效能，不拋錯）：只換原版檔的 `checkPlant`，每輪取一次 |
| 狀態 | **現役**（`42.22.2-0.23.0` 起） |
| 官方回報 | [#103851](https://theindiestone.com/forums/topic/103851-x/)（2026-12-06 在 Suggestions 開串，和 JavaPatch 的幾項伺服器小額效能問題合成一篇） |

### 症狀（正式服唯讀量測）

作物上萬株（GOS 約 1.1 萬株，其中約四分之三是已踩爛的 `destroyed`）的伺服器，每 10 遊戲分鐘（約 28 秒）
主執行緒連續被 `EveryTenMinutes` 佔住：JFR 抓到的這個事件全部超過 70 ms，中位數約 170 ms、最長約 200 ms
（整個事件，不全是農作；Lua 取樣裡農作佔這個事件全部 Lua 的約八成）。
Lua 取樣裡這段的大頭是兩部分：`MDFX_FarmingSyncDedupe` 的指紋比對（約佔四成）與 `getLuaObjectByIndex` 跨到 Java 的取物件。
沒有錯誤訊息，玩家看到的是每隔一陣子卡一下。

### 根因（行號為 42.22.2 原版 Lua）

`SFarmingSystem:checkPlant`（`SFarmingSystem.lua:236-251`，`:127` 的 `EveryTenMinutes` 呼叫）把全部作物走兩次：
正向跑 `checkPlant2`、反向跑 `plowFadeCheck`。兩個迴圈的每一輪都呼叫兩次 `self:getLuaObjectByIndex(i)`
（`:240-241`、`:246-247`）：先判空、再取值，中間沒有別的程式，結果一定相同。`getLuaObjectByIndex`
（`SGlobalObjectSystem.lua:44-46`）每次都是 `self.system:getObjectByIndex(index-1):getModData()`，跨到 Java。
所以每株作物（含 `destroyed`，`checkPlant2` 開頭才 return，`:264-290`）每 10 遊戲分鐘取 4 次，2 次是多的。

另一半成本在 `MDFX_FarmingSyncDedupe`：已載入的作物最後都走 `saveData`，舊版每次把 modData 排序後組成字串比對兩次。
那一半改在 `MDFX_FarmingSyncDedupe` 本身（修法第 4 點，逐鍵比較）。

### 修法

三項都成立才換成每輪只取一次的照抄版，否則不碰、印一行 `NOT installed`：

- 現任 `checkPlant` 來自原版 `SFarmingSystem.lua`（`getFilenameOfClosure`，路徑不含 `/mods/`，反斜線先正規化）。
- 試跑：用假的 `self`（3 株、第 2 株是空值）實際跑一次現任 `checkPlant`，呼叫序列要和原版 `:236-251` 一模一樣
  （正向、反向、每輪取兩次、取到空值中止、參數個數）。同檔的別支函式、官方改過的新本體都對不上，不會被照抄版蓋掉。
  假 `self` 與假作物被讀到別的 method 或欄位就記下來、回一個吞掉一切呼叫的代理，被寫新欄位也記下來，讓改過的本體以「序列不符」收尾而不拋錯
  （`pcall` 接住的錯照樣進引擎錯誤清單、算在本 MOD 頭上）；超過 64 筆就中止，防新本體停不下來。
- `self` 實際分派到的 `getLuaObjectByIndex` 來自原版 `SGlobalObjectSystem.lua`（Java 取值，同一格兩次結果必定相同，
  少取一次才不會改變行為）。執行時這支 getter 被別的 MOD 換掉，就整輪改跑原版 `checkPlant`。

照抄版其餘同原版：

1. 迴圈次數照原版在開頭取一次 `getLuaObjectCount()`。
2. 正向走完 `checkPlant2`，再反向走 `plowFadeCheck`；兩個迴圈不合併（`checkPlant2` 可能改變物件數，反向迴圈的次數要在它之後取）。
3. 取到空值就中止那個迴圈；反向走時 `plowFadeCheck` 移除物件不影響還沒走到的。
4. 一律經 `self:` 呼叫 `getLuaObjectByIndex`／`checkPlant2`／`plowFadeCheck`，別的 MOD 包的這幾個 method 照樣生效。

安裝在載檔時做一次：marker 存我們的函式，`Core.ResetLua` 重建 `SFarmingSystem` 時 marker 消失、本檔重跑重新安裝；
後載 MOD 包我們照常、換掉我們就不接回去。

### 與原版的差異

無。每株作物被檢查的順序、次數、時間點與原版相同；原函式內的錯誤（`checkPlant2`、`plowFadeCheck`、取物件越界時對 nil 取 modData）照樣外洩。
不做（服主 2026-11-26 沒同意，會改行為或存檔）：把檢查分攤到多幀、`MDFX_FarmingGosPrune` 降頻、批次刪已踩爛的作物。
2026-11-27 晚服主在審核頁再裁定一次：原版檢查分攤、批次刪仍不做；改做「`MDFX_FarmingGosPrune` 的掃描分攤到每幀」（見該節）。

### 驗證

`lua scripts/test_farming_check_plant_once.lua` — 51 項，全綠。照載本機遊戲原版 `SFarmingSystem.lua` 的
`checkPlant` 本體與 `SGlobalObjectSystem.lua` 的 `getLuaObjectByIndex`，底下接假的 Java system（越界回 nil）當對照：
正常、第 4 格空值（兩個迴圈各自中止）、反向時移除正在檢查的那株、正向時新增一株（次數照開頭）、
正向時少一株（越界）、`checkPlant2` 拋錯、空表七種情況，逐一比 `checkPlant2`／`plowFadeCheck`
的呼叫順序與拋錯是否和原版相同、取物件不比原版多（正常時剛好一半）；也驗了安裝後才包的 `checkPlant2`、`plowFadeCheck` 照樣被呼叫、
安裝後 getter 被換成兩次結果不同的版本時整輪照原版（換在類別上或只換在 instance 上都是）、getter 不是原版不裝、
同檔別支函式與官方改過的本體試跑對不上不裝、新本體呼叫未知 method 與讀欄位時試跑不拋錯（修正檔裡沒有失敗的 `pcall`）、
新本體寫作物或 `self` 的欄位不裝、新本體多傳參數不裝、新本體停不下來時試跑在上限中止、
`ResetLua` 重建類別後重新安裝、別的 MOD 覆寫不碰（含 Windows 反斜線路徑、查來源拋錯）、形狀不符不裝、
重跑不疊、`isClient()` 不裝、`installed` 只印一次。

實機（9950X3D，2026-11-26）：`farming-sync`（`--define mode=fix`）以 0.22.0 與這次的版本各跑一輪，都 PASS（33 個 CHECK），
載入／重載／定期三段的送包數逐項相同（載入 0 包、重載只有 3 包被踩爛枯作物的 SPRITE、定期 63 次 `saveData` 0 包），
7 種作物變化客戶端都即時一致；兩端沒有 Lua 例外。
最終版（工作樹快照 `bc34584`，2026-11-27）再跑一輪 `farming-sync`（同上三段計數逐項相同、33 個 CHECK）與一輪 `farming-tenmin-perf`：
伺服器有 `installed`、沒有 `NOT installed`，`checkPlant` 來自本修正檔，`self` 分派到的 `getLuaObjectByIndex` 就是原版
`SGlobalObjectSystem` 那支，所以照抄路徑在遊戲裡確實有走到（不會每輪交回原版）；兩端沒有 Lua 例外。

**mutation 驗證**（`lua scripts/test_farming_check_plant_once.lua --mutants`，27 個全部抓到）：

| 突變 | 轉紅 |
|------|------|
| 不載入修正 | 18 項 |
| 正向／反向照原版取兩次 | 各 1 項（取物件次數） |
| 正向／反向遇空值不中止 | 各 1 項 |
| 反向改成正向 | 7 項 |
| 反向沿用正向開頭的次數 | 1 項 |
| 正向每輪重算次數 | 3 項 |
| 正向也做 `plowFadeCheck`（合併迴圈）／`plowFadeCheck` 不經 `self:` | 10／1 項 |
| 執行時不查 getter／改看類別上的 getter（不看 `self` 分派到的）／不查 getter 來源 | 2／1／1 項 |
| 不試跑／試跑不比呼叫序列／假表沒有代理／不記寫入／不記多出來的參數／沒有筆數上限 | 7／6／1／2／1／1 項 |
| 來源判斷永真／不看 `/mods/`／不正規化反斜線／查來源不包 `pcall` | 5／3／1／2 項 |
| 拆掉 marker 檢查／不寫 marker | 1／3 項 |
| 拆掉形狀檢查／拆掉 `isClient()` 閘門 | 2／1 項 |

### 效能（9950X3D 實機，2026-11-26）

情境 `farming-tenmin-perf`（家族 e2e 庫）在專用伺服器造出接近正式服規模的農作表：約 12,000 株，其中 8,500 株是沒載入的
`destroyed`，玩家身邊載入 637 株（翻土、播種、枯死）。伺服器 `OnTick` 裡手動觸發，各 30 次，用 GameProfiler 錄
`checkPlant` 本身與整個 `EveryTenMinutes`（7 個 callback）。A＝0.22.0（原版 `checkPlant`＋舊版指紋比對），
B＝本修正＋`MDFX_FarmingSyncDedupe` 逐鍵比較（工作樹快照 `796dd38`；之後只改了安裝時的試跑也記寫入與註解，每 10 遊戲分鐘跑的程式沒變），
兩組各 5 輪、交錯排程、獨佔機器。數字是 5 輪中位數的中位數（括號是 5 輪範圍）：

| 量測 | A（0.22.0） | B（這次） | 差 |
|------|------|------|------|
| `checkPlant` 中位數 | 109.9 ms（106.0–113.7） | 65.8 ms（60.2–68.2） | −40% |
| `checkPlant` 每輪最長 | 173.0 ms（162.1–183.2） | 108.1 ms（103.2–110.4） | −38% |
| 整個 `EveryTenMinutes` 中位數 | 122.2 ms（118.2–126.0） | 75.6 ms（73.4–81.2） | −38% |
| 整個 `EveryTenMinutes` 每輪最長 | 199.8 ms（186.6–208.2） | 112.4 ms（101.1–125.7） | −44% |

兩組 10 輪伺服器與客戶端都沒有 Lua 例外，B 每輪都有兩行 `installed`、沒有 `NOT installed`。每輪作物總數在 12,011–12,126 之間
（差在傳送途中載入的地圖原有作物，不到 1%），載入株數每輪都是 637。兩項修正是一起量的，沒有拆開各自的份量。
這台機器上整個 `EveryTenMinutes` 的中位數仍高於 70 ms（75.6 ms，最長約 112 ms）：要再往下，得動到服主 2026-11-26 沒同意的做法（分攤到多幀、`MDFX_FarmingGosPrune` 降頻、
批次刪已踩爛的作物）。正式服的硬體與作物組成不同，上線後的實際數字要在正式服重新取樣。
0.23.0 上線後正式服晚峰（2026-11-27）仍是中位數 81 ms、23 次裡 20 次 ≥70 ms；服主之後選了 `MDFX_FarmingGosPrune` 分攤到每幀（見該節）。

### 可退場條件

官方把 `checkPlant` 改成每輪只取一次（或改了這兩個迴圈的形狀）：試跑對不上就自動不裝、印 `NOT installed`。
遊戲更新後跑 `python scripts/check_vanilla_alignment.py`：`:236-251` 的本體（含 `EveryTenMinutes` 結尾呼叫
`self:checkPlant()`）、`SGlobalObjectSystem:getLuaObjectByIndex` 的本體改變，或 `checkPlant2`／`plowFadeCheck`
消失、改簽名，都會 CHANGED；只改了試跑看不出來的地方（例如迴圈內多了全域函式呼叫、依作物數量分支而只動區域變數）時，
要人工確認照抄的版本仍與新原版相同。

---

## 農作物存檔三件 — `MDFX_FarmingGosPrune`／`MDFX_FarmingClockBackup`／`MDFX_FarmingStallHeal`

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_FarmingGosPrune.lua`、`MDFX_FarmingClockBackup.lua`、`MDFX_FarmingStallHeal.lua` |
| 影響版本 | Build 42.20.4 |
| 端 | server：dedicated server 與單人都生效（存檔機制兩邊相同）；MP 客戶端在檔頭 `isClient()` 早退 |
| 類型 | **原版存檔上限造成的整份資料遺失**，以及它的兩個後遺症 |
| 狀態 | **現役**（42.20.4-0.8.0 起） |
| 官方回報 | [#103623](https://theindiestone.com/forums/topic/103623-x/)（2026-12-01 開串：農作存檔超過 10 MB 寫成空檔） |

三支各有一個獨立的缺陷與退場條件，但來自同一次事故，放在同一節。每支的完整推導、行號出處
與「為什麼不那樣修」寫在各自的 `.lua` 檔頭；這裡記事故、決策與驗證。

### 症狀（正式服唯讀調查）

- 某次例行存檔時伺服器記錄連續 6 次 `BufferOverflowException`（堆疊經過 `KahluaTableImpl.save`），
  `gos_farming.bin` 變成 0 byte；下一次開機 `SGlobalObjectSystem.load> Exception thrown`
  （`newLimit < 0: (-1 < 0)`），農作物系統從空狀態啟動。
- 事故前 4 小時的備份裡，檔案從 7.67 MB（15,412 個物件）長到 9.93 MB（20,100 個，
  上限的 94.7%）。新增的 4,724 個有 2,470 個集中在同一個 256×256 區域，是地圖內建農田第一次被
  載入時整片登記。20,100 個裡 destroyed 70%、rotten 14%、seeded 6%、dead 4%、plow 2%、
  harvested 2%。
- 清空後作物隨玩家移動重新登記。之後的檔案裡 241 株生長中作物有 189 株的 `nextGrowing`
  比時鐘多約 30,900 小時；其中 4 株在這一局被澆過水，原版的補救已經觸發不了。

### 根因

1. **存檔撐破固定緩衝、而且先截斷檔案**（`MDFX_FarmingGosPrune` 處理累積、`MDFX_FarmingClockBackup`
   處理後果）。`SGlobalObjectSystem.save()`（`SGlobalObjectSystem.java:273-298`）在 `:279` 先開
   `FileOutputStream`，才往 10,485,760 byte 的 `SliceY.SliceBuffer`（`SliceY.java:10`）序列化；溢出的
   例外在 `:294` 被吞掉，檔案停在 0 byte。原版把載入過的每株作物永久留在檔案裡，會移出的只有
   `plowFadeCheck`（`SFarmingSystem.lua:253-262`：30 天後、有載入時、每 10 遊戲分鐘 1/20000），
   實際上只增不減。
2. **時鐘歸零**。時鐘 `hoursElapsed` 只存在這個檔案（`SFarmingSystem.lua:27`），讀不到時
   `:11` 把它設成 0；從地圖物件重新登記的作物帶著舊時鐘的 `nextGrowing`。
3. **原版補救有缺口**（`MDFX_FarmingStallHeal`）。補救只寫在 `stateToIsoObject`
   （`SPlantGlobalObject.lua:66-76`），第一次重新登記走的 `stateFromIsoObject`（`:43-56`）沒有；
   觸發條件 `lastWaterHour > hoursElapsed` 一遇到下雨（`SFarmingSystem.lua:309`）或澆水
   （`SPlantGlobalObject.lua:513`）就失效。
4. **踩爛／已收成作物回不來**（`MDFX_FarmingGosPrune` 的重建部分）。它們用 `trampledSprite`，
   `MOFarming.lua:126-137` 沒替這組註冊 OnLoad（394 個名稱，與已註冊的四組零重疊）；失去 GOS
   登記後農作選單（`ISFarmingMenu.lua` 一律 `getLuaObjectOnSquare`）找不到，那格無法移除或翻土。

### 修法

| 修復 | 做什麼 | 關鍵判準 |
|---|---|---|
| `MDFX_FarmingGosPrune` | ① 常駐重建：對每種作物的 trampledSprite／deadSprite 註冊 OnLoad（priority 4242），格子載入時地圖物件是 destroyed／harvested／dead／rotten、`modData.spriteName` 等於畫面 sprite、這格沒有 luaObject，就 `fromModData` 原樣重建並通知客戶端；這格已有 luaObject 時，作廢它在 ② 記下的驗證與計時。② 移出：每 10 遊戲分鐘開一輪，分攤到之後的 `OnTick`、每 tick 由後往前走 300 株；所在格沒載入的這四種作物，上一輪走完時記下過「載入時地圖物件能重建出逐鍵相同的條目」，第一次掃到時仍相同才記時間，之後的輪距第一次 ≥30 秒真實時間、而且移出當下仍與記下的相同，才當場用原版 `removeLuaObject` 移出，每輪最多 100 株 | 只移出 hook 一定能重建成一模一樣的；伴生作物（`nbOfGrow >= 3` 且有 `*Bane`）與 `-nosave` 不移出；一輪中途出錯或 `-nosave` 就放棄並清空記下的 |
| `MDFX_FarmingClockBackup` | 每 10 遊戲分鐘把時鐘抄進 GlobalModData；開機時 `loadedWorldVersion()` 還是 -1（沒讀完）且備份比現在大就還原 | 備份與 GOS 同一輪存檔；新世界沒有備份 |
| `MDFX_FarmingStallHeal` | 包 `checkPlant2`：生長中作物 `lastWaterHour` 領先時鐘，或 `nextGrowing` 遠過原版在任何沙盒下排得出來的上限（`max(T) × 10 + 12`，原版 14,952 小時），就把 `nextGrowing` 拉回 `hoursElapsed + timeToGrow` | 只會提前、不會延後；`lastWaterHour` 領先才重設；排程函式被別的 MOD 換掉時遠期判斷關閉 |

**設計審查**（實作前交給 oracle 對照原版與反編譯原始碼逐條核對，C 直接通過，A、B 依意見修改後通過）：

- B 的移出判準與重建 hook 共用同一個 `rebuildable`：`fromModData` 在 `modData.spriteName` 為 nil 時
  會自己補值（`SPlantGlobalObject.lua:807-809`），只比重建結果會把 hook 拒絕重建的作物也移出，
  從此回不來。
- B 排除伴生作物：`diseaseThis`（`SFarmingSystem.lua:396-405`）替鄰格擋病蟲害時只看鄰居
  `nbOfGrow >= 3` 與 `*Bane`、不看 state，收成過的洋蔥、大蒜田在原版會一直保護旁邊的活作物。
  原版 55 種作物有 11 種帶 bane。
- B 的 priority 從 6 改成 4242：同 priority 會互相取代（`MapObjects.java:148-151`），6 是
  「比原版高一格」最常見的選擇，被別的 MOD 取代時 hook 會靜默消失。
- B 的等待理由原本是 `ServerChunkLoader` 的競態：42.21 已被存檔執行緒拿走、正在寫的 chunk 不會被之後的讀取
  等待。42.22 起讀 chunk 時改拿存檔執行緒手上那份（`ServerChunkLoader` `getPendingChunkData`，佇列與正在寫的都找），
  這個競態已由官方補上；等待保留當保險，程式不改。再加 30 秒真實時間，是因為全員睡覺快轉時 10 遊戲分鐘可能不到 1 秒。
- A 只往前調：時鐘由 C 還原後，最後一次存檔之後才卸載的 chunk 可能帶著略新的 `lastWaterHour`，
  照原版無條件寫會把本來幾小時後就要長的作物往後延幾百小時。
- B 的移出分攤到每幀（2026-11-27 加，實作前交給 oracle 審；正式服晚峰這段約佔 `EveryTenMinutes` 那一幀 27 ms）：
  - 由後往前走：全域物件清單只在尾端新增、移除時後面左移（`GlobalObjectSystem.java:41`、`:53`），這輪開始時就在的作物不會漏走；
    別人在游標前方移除會讓一株被重走，所以每株每輪只評估一次，這輪因狀態或伴生排除的也算（不這樣做，重走時剛卸載的作物會拿上一輪的條目被移出，
    其中「第一次載入中驗不過」的會變成內容不同或重建不回來）。
  - 決定與移出在同一個 tick：伺服器的格子只在 Lua 事件之外載入與卸載（`ServerMap.java:500`、`:583-584`），同一個 tick 裡 `getGridSquare` 前後一致。
  - 開輪在 `OnTick`、開輪那一幀不走：`EveryTenMinutes` 與 `OnTick` 同一幀（`IngameState.java:1558`、`:1562`）。輪中 `EveryTenMinutes` 再到，這輪走完後再開一輪，
    每輪上限仍是 100 株（服主裁定 `CAP` 不變）。全員睡覺快轉時一輪約 4 秒內會收到好幾次 `EveryTenMinutes`，改版前每次各掃一輪、各移出最多 100 株，
    現在合併成一輪，快轉期間移出變慢；正常時間一輪約 4 秒走完，比 10 遊戲分鐘短，速度不變。安全性不變（靠真實時間的等待與移出當下的比對）。
  - 一輪沒走完（出錯、`-nosave`、沒有 instance）就清空記下的：沿用更早一輪的條目，會漏掉這輪才看到的「重新載入後地圖物件被改」（改版前一輪出錯也有同樣的洞）。
  - 延後比對：等著移出的作物只在兩個時間點比對——第一次看到沒載入（記時間）時，和輪到移出時；中間未滿 30 秒或被額度擋下的輪不比。
    結果的差別只有一種：記時間之後「變了又變回」的作物，以前永不移出、現在會移出。這段期間格子沒載入、地圖物件不會變，
    記時間時 luaObject 又與快照相同，重建結果相同。
  - 作物所在格重新載入時作廢之前的驗證與計時（重建 hook 本來就在載入時被呼叫，碰到已有 luaObject 就清掉它在 `verified` 與這輪記下的）：
    一株作物的觀察點從「`EveryTenMinutes` 那一刻」散到這輪的各個 tick，載入又卸載落在兩次觀察之間的機會變多；
    清掉之後必須在這次載入中重新驗過才能再開始計時，比改版前更嚴（改版前兩次掃描之間的短暫載入也看不到）。
  - 原版 `fromModData` 只寫那 26 個鍵（`SPlantGlobalObject.lua:779-813`），比對只跑 `KEYS`；`getFilenameOfClosure` 查到不是原版檔（或查不到）才另比它多寫的鍵，每輪開頭判一次，
    同時記下開輪時判過的函式；建立快照時呼叫的不是同一個（輪中途被換掉），那株一律全鍵比對。舊式 modData 的 `objectName` 是 nil 或 false 時，原版改呼叫可被換掉的 `getObjectName`，
    這種也全鍵比對。快照記下自己用哪種比對，之後照記下的比（外來的 `fromModData` 做的快照，換回原版後仍比多寫的鍵）。
  - 實測（2026-11-28，9950X3D `farming-tenmin-perf --define gap=60`，`servertest_mdadparts` 約 1.2 萬株、637 株一直載入，
    新版 `688f2a09` 與 `e3732c9` 各 3 輪交錯、每輪 30 次手動觸發，3 輪中位數）：

    | 指標 | `e3732c9` | 分攤版 |
    |---|---|---|
    | 每次 `EveryTenMinutes` 中位數 | 72.4 ms | 60.3 ms |
    | 每次 `EveryTenMinutes` 最大 | 96.9 ms | 65.8 ms |
    | 同一幀原版 `checkPlant`（`E2EFarmCheck`）中位數 | 60.0 ms | 62.0 ms |
    | 非觸發幀 `OnTick` 中位數／p95／最大 | 0.071／0.11／0.77 ms | 0.101／0.67／1.84 ms |

    GosPrune 在觸發幀約 12 ms，分攤後觸發幀幾乎只剩原版 `checkPlant`；每 tick 多約 0.03 ms（中位數）、最多約 1 ms。
    a 組三輪都 FAIL 在情境的身分檢查「`checkPlant` is vanilla」（這個情境原本比的是 `MDFX_FarmingCheckPlantOnce` 前後，這次兩組都有它），量測本身完整。
    `688f2a09` 之後只多了 `pass.fn`／`judged`（每株驗證時多一次函式比較），沒有重量。
  - 正式服上線後（2026-11-28 晚峰，0.24.0，JFR 10 分鐘，約 23 人）：每次 `EveryTenMinutes` 中位數 81 → 60 ms、最大 100 → 71 ms，
    ≥70 ms 從 23 次裡 20 次降到 3 次；原版 `SFarmingSystem` 那段兩晚樣本幾乎相同，下降來自 GosPrune 離開 `EveryTenMinutes`。
    GosPrune 改出現在 `OnTick`，樣本比前一晚少約 27%。這晚開服較短、在線人數較少，兩晚條件不完全相同。

### 與原版的差異與殘留風險

- **移出期間，dead／rotten 每 10 遊戲分鐘 1/5000 變成 destroyed 的外觀轉換暫停**，格子再載入後照常。
  這也讓它們較晚進入 `plowFadeCheck` 的清除範圍。這是本修復唯一看得到的行為差異，使用者已同意。
- **移出之後 chunk 是唯一的來源**：chunk 存檔失敗（`ServerChunkLoader` 存檔執行緒只記 log），或在「這株最後一次在載入中被驗過」到卸載之間，
  改過的客戶端（`ObjectModDataPacket.java:21-27,46-58` 不驗來源）或只改地圖物件、不改 luaObject 的 MOD 改了那格的 modData，重建出來的就是
  那份內容。原版客戶端不送農作物 modData。分攤前這個驗證點是 `EveryTenMinutes` 那一刻，分攤後是走到這株的那個 tick（晚 ≤ 一輪）：
  空窗長度不變、位置後移，兩邊各有對方擋得住的時序（2026-11-28 oracle 以測試環境實跑新舊版三個情境確認）。
  42.21 另有「`IsoChunk` 先記 checksum 再寫檔、之後同內容的存檔被跳過」，
  42.22 起專用伺服器的卸載與存檔改走 `ServerChunkLoader.writeChunk`（先寫檔再記 checksum），不再適用。
- **整個 MOD 移除時**，被移出、所在區域之後沒再載入過的踩爛／已收成作物會變回原版的孤兒；
  dead／rotten 會由原版 `LoadPlant` 走 `stateFromIsoObject` 重新登記。移出部分可以先單獨退場，
  重建部分要等官方替 trampledSprite 註冊 OnLoad。三份 Workshop 描述都有寫。
- **效益只及於本 session 載入又卸載過的區域**，而且 `spriteName` 為 nil 的條目永遠不移出
  （例如還沒播種就被踩的翻土格：`trampledSprite["none"]` 不存在，`getSpriteName` 回 nil）。
  事故時的 20,100 個物件裡，這類 destroyed 有 236 個。排隊中的作物被短暫載入（不滿一輪就又卸載）會失去資格，
  要等下次在載入中被走到才重新開始計時；全員睡覺快轉時移出也變慢（見上方「分攤到每幀」）。
- **重建時的新增封包送給所有連線**，一個 cell 載入的封包數＝該 cell 被移出的作物數×連線數；
  移出每次最多 100 株，重建端沒有上限。
- **重建的新增封包撞上還在登入的玩家**（2026-10-03 正式服，見 `MDFX_GosDuplicateNewGuard`）：伺服器把連線加進廣播表
  （`GameServer.java:4427-4436`）比打包連線清單（`ConnectionDetails.java:38`）早一段登入驗證（Steam 實測 1.9 秒），
  這段時間重建的作物同時出現在清單與延後的新增封包，原版客戶端進遊戲時每株跳兩條錯誤（資料沒壞）。原版種植、蓋營火也有
  同一缺口，本修復讓它從零星變成整批；由客戶端的 `MDFX_GosDuplicateNewGuard` 承接。
- **原版翻土格（`vegetation_farming_01_1`）也沒註冊 OnLoad**，失去 GOS 登記後同樣回不來；
  它不在移出範圍、也不是本節三支要修的，E2E 第二場次只記數量不判定。

### 驗證

離線測試（假環境照原版形狀，mutation 一律「抽掉防線 → 轉紅 → 還原後 sha256 相同」）：

| 測試 | 項數 | mutation（全部轉紅） |
|---|---|---|
| `test_farming_gos_prune.lua` | 152 | `--mutants` 51 項自動跑（先跑一次原始碼確認全綠；編譯不過或沒跑起來的算 BROKEN）：分攤（開輪那幀不走、每 tick 上限、游標、閒置閘門、輪中再觸發不重開也不加額度、重走只評估一次、排除的也記 seen、放棄時清空與清 `due`、出錯不重試、instance 為 nil）、活作物不查格子、延後比對（記時間時比一次）、重新載入作廢驗證與這輪記下的、`full` 判斷（`/mods/`、反斜線、大小寫、檔名、pcall、查不到來源、舊式 modData 的 nil 與 false、輪中途換掉 fromModData、快照記下的比對方式）、伴生、`isNoSave`、30 秒、每輪上限、驗證時的比對、`rebuildable` 的 spriteName 與狀態、只認註冊過的 sprite、hook 的「已有 luaObject」與回滾、priority、逐種 pcall |
| `test_farming_clock_backup.lua` | 38 | 拿掉 `isClient` 閘門、`loadedWorldVersion` 判斷、「備份比時鐘大」判斷、備份型別檢查、record 的 `checked` 防線、`checked = true`、兩處 pcall、instance 型別檢查，共 10 項 |
| `test_farming_stall_heal.lua` | 72 | 拿掉 seeded 判斷、兩個觸發條件、LIMIT 的 ×10／+12／+50／rotTime、FastGrow、pcall、marker、「只往前」、「lastWaterHour 領先才重設」、原版來源檢查（整段、`/mods/`、反斜線、大小寫、檔名、pcall）等，共 32 項 |

`python scripts/check_vanilla_alignment.py` 為三支登記了爆點、依賴符號與公式係數（`SandboxOptions.java:232`
的 FarmingSpeedNew 下限 0.1 是 Java，腳本查不到，記在 `MDFX_FarmingStallHeal.lua` 檔頭）；42.22.2 起另以 `javap` 登記
兩條 Java 前提：`SliceY` 的 10,485,760 byte 緩衝、`SGlobalObjectSystem.save()` 先開 `FileOutputStream` 才序列化。
2026-11-27 分攤到每幀時再加：`GlobalObjectSystem` 的清單只在尾端新增、移除用 `ArrayList.remove`（它與子類別 `SGlobalObjectSystem` 整個類別都沒有插入、`addAll(int, …)`、`set`、`ListIterator`、`Collections` 或排序），
`IngameState.update` 先 `UpdateStuff` 再 `onTick`、`UpdateStuff` 呼叫 `GameTime.update`、`GameTime.update` 觸發 `EveryTenMinutes`、`onTick` 以 `triggerEvent("OnTick", …)` 觸發 `OnTick`；
Lua 端另登記原版 `fromModData` 本體只寫 KEYS 那 26 個鍵（多寫一鍵或多一個呼叫就轉紅：原版時只比 `KEYS` 的前提）。

**實機**（`fixes-e2e` 的 `farming-gos`，no-Steam 專用伺服器＋MP 客戶端，同一輪兩個場次；另跑一次單人）：
時鐘先設 30000 模擬老伺服器，在 Muldraugh 蓋 25 株（生長中 4、枯死 4、腐爛 4、踩爛 4、已收成 4、翻土 2，
另 3 株 `nextGrowing` 設在 30,900 小時後，其中 1 株 `lastWaterHour` 也領先時鐘）。

| 場次 | 做什麼 | 結果 |
|---|---|---|
| 1 | 一次 `EveryTenMinutes` | 3 株錯位作物拉回 432 小時後（`timeToGrow`），4 株健康作物 `nextGrowing` 不變；時鐘備份＝30000 |
| 1 | 傳送 828 格外、伺服器卸載農地後每 10 秒掃一次 | 35–45 秒後四類 16 株全部移出，其餘 9 株留著；附近地圖農田的 102 株枯／腐作物一起移出（第一批剛好 100）；客戶端鏡像只少了這些 |
| 1 | 回到農地 | 16 株重建，26 鍵與離開前逐一相同；客戶端鏡像補回；客戶端地圖物件的名稱／sprite／modData 與伺服器一致 |
| 1→2 | RCON quit 正常存檔，把 `gos_farming.bin` 截成 0 byte | 開機出現與正式服同一行 `SGlobalObjectSystem.load> … newLimit < 0: (-1 < 0)` |
| 2 | 開機＋回到農地 | 時鐘 0 → 30000（`loadedWorldVersion = -1`）；四類 16 株由 hook 重建、與上一場次逐鍵相同；7 株生長中作物（原版 `LoadPlant` 重新登記）沒有一株卡在舊時鐘；翻土格 0/2（原版缺口，見上） |

單人跑第一場次同樣全部通過（25 項）。MP 兩個場次的伺服器 log（`SERVER STARTED` 之後）與兩種模式的客戶端 log 都沒有
`already an object at`、`NOT installed` 或堆疊帶本 MOD 路徑的例外。

2026-11-28 GosPrune 分攤到每幀後重跑（9950X3D，最終版 `94835030`）：MP 兩場次 25＋5 項、單人 25 項全部通過；移出照常
（每輪最多 100 株，log 的第一批是 98 與 100 株；卸載後約 45 秒移出是中間版 `23ae56e6` 量的），同樣沒有 `NOT installed`、`sweep failed` 或例外。

### 可退場條件

- `MDFX_FarmingGosPrune` 移出：官方讓 GOS 存檔不再受 10 MiB 緩衝限制，或不再先截斷檔案。
  重建：官方替 trampledSprite 註冊 OnLoad。
- `MDFX_FarmingClockBackup`：官方讓讀檔失敗不再把時鐘歸零（或存檔不再留下 0 byte 檔）。
- `MDFX_FarmingStallHeal`：官方在 `stateFromIsoObject` 也補上時鐘補救、補救不再只看 `lastWaterHour`；
  或讀檔失敗不再讓時鐘歸零。

遊戲更新後跑 `python scripts/check_vanilla_alignment.py`，任一條 CHANGED 都要人工重核。

---

## MDFX_StaleRoomGuard — 自建建築改建後，指著已移除房間的格子讓客戶端斷線

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_StaleRoomGuard.lua` |
| 影響版本 | Build 42.20.4（42.21 已由官方修正成因） |
| 端 | client：MP 客戶端與單人都生效；專用伺服器不執行（爆點與成因都在 `!GameServer.server` 分支，本檔在 `client/`） |
| 類型 | 原版留下的**壞格子資料**，在原版讀到之前修好；不包裝任何原版函式 |
| 狀態 | **已退場**（42.21 官方修正成因；補丁沒有失效格子時不做事，保留為 regression 保險） |

### 症狀（正式服唯讀調查）

- 玩家回報「靠近某棟玩家建築就跳錯並被踢出伺服器」「在那裡拆牆或蓋牆就一直跳錯然後斷線」。
  伺服器連線紀錄是客戶端自己送出的斷線（`disconnection-notification`），伺服器沒有踢人；
  同一棟建築附近的玩家約 3 小時內各斷線十多次，常常 2–4 人在幾秒內一起斷線。
- 玩家 `console.txt`：

  ```
  ERROR: General ... IngameState.updateInternal> Exception thrown
    java.lang.NullPointerException: Cannot invoke "zombie.iso.RoomDef.getArea()" because the return value of
    "zombie.iso.areas.IsoRoom.getRoomDef()" is null at ParameterFirearmRoomSize.getRoomSize(ParameterFirearmRoomSize.java:42).
      ... IsoGameCharacter.updateEmitter ← IsoPlayer.updateInternal2 ← IsoCell.ProcessObjects
  LOG  : Lua ... removing all player data
  LOG  : General ... STATE: exit zombie.gameStates.IngameState
  ```

- 同一份 log 前面大量的 `Error with packet of type: ItemStats`（`ContainerID.findObject` 的 `containingItem`
  是 null）只是噪音：`GameClient.mainLoopDealWithNetData` 對單一封包的例外只記錄並丟掉那個封包
  （`GameClient.java:562-581`），不會斷線。

### 根因（兩層，行號為 42.20.4 反編譯快照）

1. **爆點**：`ParameterFirearmRoomSize.getRoomSize`（`:38-39`）對玩家腳下格子的房間直接
   `getRoomDef().getArea()`，沒有 null 檢查。客戶端每一幀替每一位玩家（本地與遠端都算，
   `IsoPlayer.java:2135-2136` 的 `if (!GameServer.server) updateEmitter()`）更新聲音參數時都會算它；
   例外傳到 `IngameState.updateInternal`，原版存一份當機副本後 `doDisconnect("crash")`
   （`IngameState.java:1553-1588`）。所以只要一位玩家站在這種格子上，所有看得到他的客戶端會同時斷線。
2. **成因**：牆／地板變動後，客戶端的 `WorldRegionToMetaGrid.clientProcessBuildings`（`:59`）把附近的
   自建建築整批移除再重建。移除時 `removeIsoRoom`（`:432-434`）把舊房間的 `def` 設成 null，之後的
   `updateSquares`（`:601-610`）卻只重設被標記的區塊；標記只來自「仍掛著建築的區域」
   （`removeUserDefinedBuildingsFromCell`，`:206-214`）與新建築的區域。區域資料又是兩份 `DataRoot`
   輪流交換（`IsoRegions.java:206-214`），建築只指派給當時上線的那一份，而 `processDirtyChunks`
   重算前還會先清掉變動區塊的建築（`DataRoot.java:200`）——拆牆後房間不再封閉時，原本房間的格子常常
   一格都沒被標記：`roomId` 還是舊值，`getRoom()`（`IsoGridSquare.java:9643-9645`）回傳那個 `def` 已是
   null 的舊房間。實機 E2E：3×3 房間拆掉一面牆，9 格全部變成這種狀態。

### 修法

在 `OnTick` 修好每位玩家周圍的失效格子。引擎每一幀依序是 `IsoCell.update`（玩家移動、讀聲音參數＝爆點）
→ `IsoRegions.update`（重建房間＝失效格子在這裡產生）（`IsoWorld.java:2935-2937`）→ Lua `OnTick`
（`IngameState.java:1507`、`:1534`），`OnTick` 剛好落在「產生」與「下一幀讀取」之間。

- **修什麼**：格子的房間 `getRoomDef()` 是 nil，而且地圖上這個位置已經沒有房間（`IsoMetaGrid.getRoomAt` 回 nil）
  → `setRoomID(-1)`，再 `RecalcProperties()` 讓室外旗標跟著更新（`IsoGridSquare.java:7703`）。這就是原版
  `updateSquares` 對有被標記的格子做的事。地圖上仍有房間的形狀不該出現，遇到就不動、印一行診斷：
  房間 id 大於 2^53（`RoomID.java:4-7`），經過 Lua 數字會失真，不自己拼回去。
- **什麼時候查**（不是每幀掃描）：
  1. 每位玩家每幀只比對腳下格子換了沒（MP：`getOnlinePlayers()` 清單的 `get` ＋ `getCurrentSquare`，
     每人 2 次 Java 呼叫；清單是 `GameClient` 快取、5 秒沒更新的遠端玩家會被移出，`GameClient.java:520-530`、`:1614-1623`）。
  2. 換格子時檢查新位置上下三層、周圍 3×3 共 27 格。一幀移動不到一格，腳下與下一步踩得到的格子永遠是檢查過的。
  3. 房間只會在重建時失效，而重建前一定交換 `DataRoot`；兩份各有自己的 `DataChunk` 物件（`DataRoot.java:18-66`），
     所以每幀只問一次某個已知區塊的 `IsoRegions.getDataChunk` 是不是同一個物件，換了就重新檢查所有玩家周圍。
     MP 客戶端的區域資料是全伺服器的（登入時要完整資料，之後伺服器對所有連線廣播變動，
     `IsoRegionWorker.java:305-331`），任何一處施工都會觸發交換，重新檢查的成本見下表。
  4. 還沒找到任何區域資料時，每 30 幀在玩家所在與相鄰區塊找一次；找到的當下全部重新檢查一次
     （它可能在被看到之前就重建過）。
- 自己出錯：`pcall` 包住，印一行 `disabled for this session` 後本次開機停用，不外洩、不洗版。

### 效能（實機量測）

多人客戶端（42.20.4，E2E `stale-room --define mode=bench`）在遊戲裡直接呼叫補丁的每幀函式，以
`getTimestampMs` 量 1 萬–20 萬次取平均、扣掉空迴圈。GameProfiler 的 span 只到 `Lua - OnTick` 這一層，
分不出單一 callback 的次微秒成本，所以用放大量測。量測時同一台機器還有其他 PZ 程序在跑（非獨佔），數字偏保守。

| 項目 | 成本 |
|------|------|
| Java 呼叫（getSquare／getRoom／getCurrentSquare） | 0.19／0.14／0.12 µs |
| 每幀固定成本：1／10／30 位玩家 | 1.5／6.7／28.9 µs |
| 玩家換格子時的 27 格檢查（每次） | 13.8 µs |
| 最壞情況：10 位玩家每幀都換格子 | 138 µs／幀 |

60 FPS 一幀 16,700 µs：平常 10 位玩家約 0.04%，30 位約 0.17%。一般走動每人每秒換 2–5 格，10 人約每幀 0.5 次檢查（約 7 µs）。
區域資料交換時的全面重新檢查＝玩家數 × 13.8 µs，只發生在有人施工的那一幀。

### 已知限制

- 一幀內移動超過一格（傳送、網路校正、極快的載具）時，落點若剛好是失效格子，仍會走原版的崩潰路徑。
- 只修玩家周圍的格子；沒有玩家靠近的失效格子留著不動（原版只在有人站上去時才會出錯）。

### 驗證

`lua scripts/test_stale_room_guard.lua` — 34 項，全綠。假引擎照每一幀的順序（玩家移動並讀腳下房間 →
區域資料交換與重建 → OnTick）跑：靜止玩家腳下／身旁的房間失效、走進很早以前失效的格子（東西向與南北向）、
上樓踏進上層失效格子、探針晚到、移動中取得探針、探針區塊消失、地圖上仍有房間、單人、玩家離開後可被回收、
自身錯誤只印一次並停用，以及「靜止 100 幀零逐格查詢、每人每幀 2 次呼叫、換一格只查 27 格」的成本不變式。

**mutation 驗證**（`lua scripts/test_stale_room_guard.lua --mutants`，13 個全部抓到）：

| 突變 | 轉紅 |
|------|------|
| 拿掉區域資料交換偵測 | 9 項 |
| 只查腳下這一欄（x）／這一列（y） | 3 項／6 項 |
| 只查同一層 | 2 項 |
| 不看地圖就重設 | 3 項 |
| 不跑 RecalcProperties／先 RecalcProperties 再 setRoomID | 各 1 項 |
| 拿掉 pcall | 3 項 |
| 不清掉離開玩家的格位 | 1 項 |
| 每幀都全部重查（效能退化） | 3 項 |
| 探針到手不補查／不定期找探針／移動時不順手取探針 | 1／2／1 項 |

實機 E2E（`fixes-e2e` skill 的 `stale-room`）：伺服器在玩家腳下蓋一間 3×3、有屋頂的自建房間，客戶端確認房間
成立後拆掉南牆中段。

| 場次 | 結果 |
|------|------|
| MP 對照組（修正檔從本輪拿掉） | 拆牆後下一幀 `ParameterFirearmRoomSize.getRoomSize` NPE → `removing all player data` → 回主選單，堆疊與正式服玩家的 log 相同；伺服器連線紀錄是客戶端送出的 `disconnection-notification` |
| MP 修正組 | 9 格失效格子在重建的同一幀就修好（每幀巡視的情境 hook 一次都沒看到失效格子），沒有例外，房間消失後繼續玩 5 秒 |
| 單人修正組 | 同上，9 格全部修好、沒有例外 |

情境要先在同一帶放一面孤立的牆，讓伺服器先「發現」這些區塊，再蓋房間；在從未變動過的區塊第一次施工時，
實測客戶端收到的區域資料沒有牆（伺服器端有），房間根本不成立。這是原版區域同步的另一個問題，與本修正無關。

`python scripts/check_vanilla_alignment.py` 以 `javap` 反組譯本機 jar 比對 Java 指紋：爆點（`getRoomDef` 後直接
`getArea`）、成因的官方修正（retired：`removeUserDefinedBuildingsFromCell` 呼叫 `markBuildingChunksDirty`、`updateSquares`
只看 `chunkIsDirty`）、兩個前提（`IsoRegions.update` 先交換再重建、`IsoWorld.updateWorld` 先更新玩家再重建）與依賴的 API。

### 42.21 退場

42.21 的 `WorldRegionToMetaGrid.removeUserDefinedBuildingsFromCell` 在移除每棟自建建築之前先
`markBuildingChunksDirty(buildingDef)`，把建築 `overlappedChunks`（`BuildingDef.CalculateBounds` 由所有房間 rect 外擴一格算出，
`addRoomsOf` 合併樓層時重算）的每個 chunk 標成 dirty；`updateSquares` 因此會以 `getRoomAt` 重設舊房間覆蓋的每一格。
42.20.4 的缺口正是這些格子沒被標記（見上方「根因」第 2 點）。`removeIsoRoom` 清 `def` 的動作搬進新的 `IsoRoom.clear(boolean)`，行為不變。

實機：42.21 跑 `stale-room` 對照組（修正檔從本輪拿掉），房間成立（`enclosed=true roofed=1 size=9 building=true`）、拆掉南牆後
30 秒內沒有崩潰，情境每幀巡視看到失效格子 **0 幀**（42.20.4 同一情境拆牆後下一幀就斷線）。

爆點 `ParameterFirearmRoomSize.getRoomSize` 仍沒有 null 檢查，所以補丁不刪：它只在找到失效格子時才動作，42.21 下平常只剩每幀的腳下比對。

### 可退場條件

已達成（42.21 官方修正成因）。`check_vanilla_alignment.py` 的 retired 指紋若轉 CHANGED，表示官方撤回或改寫了這段修正，
要重跑 `stale-room` 對照組確認失效格子是否復發；爆點若補上 null 檢查（exithint），補丁可整支移除。

---

## MDFX_GiveWaterAnimalGuard — 餵水動作在伺服器找不到動物或水容器時每 400 ms 拋錯、停不下來

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_GiveWaterAnimalGuard.lua` |
| 影響版本 | Build 42.21.0 |
| 端 | server，且只在 `isServer()` 安裝（單人與客戶端的動物與水容器是 `new()` 當下的本地物件，不會是 nil） |
| 類型 | 前置判準包裝原版 `animEvent`／`complete`，每個動作記一行診斷 |
| 狀態 | **現役**（42.21.0-0.11.0 起） |
| 官方回報 | [#103625](https://theindiestone.com/forums/topic/103625-x/)（2026-12-01 開串）；2026-12-03 [補充留言](https://theindiestone.com/forums/topic/103625-x/?do=findComment&comment=499503)：抱著動物重登是伺服器找不到動物的一個原生來源，另開 [#103729](https://theindiestone.com/forums/topic/103729-x/)；牽繩等四個動作（`MDFX_AnimalCompleteGuard`）沒回報 |

### 症狀

多人遊戲對一隻伺服器不認得的動物餵水（client 手上的動物物件，伺服器用它的 online ID 查不到）：伺服器每 400 ms
拋一次錯，直到玩家取消、做別的動作、離線或伺服器重啟才停；玩家的動作卡在進度條尾端，動物沒喝到水、水也沒少。
正式服 log 實據：平常 0 次，出事時單次最多約兩千次例外，一路持續到伺服器重啟。

```
attempted index: getStats of non-table: null
    Lua(Vanilla).animEvent(ISGiveWaterToAnimal.lua:85)
    zombie.core.NetTimedAction.animEvent(NetTimedAction.java:199)
    zombie.network.server.AnimEventEmulator.update(AnimEventEmulator.java:60)
```

同一段時間原版的牽繩（`ISAttachAnimalToPlayer.complete`）與裝拖車（`ISAddAnimalInTrailer.complete`）也因為同樣的
原因對 nil 動物拋錯，但各只一次（由 `MDFX_AnimalCompleteGuard` 處理）；沒裝任何畜牧介面 MOD 的時期也出現過。問題在
伺服器不認得 client 指定的動物，與發起動作的介面無關。client 為什麼會拿著伺服器不認得的動物還沒查到，本修正的
診斷紀錄就是為了追它。

同一支 `animEvent` 還有另一個形狀：動物在、但伺服器找不到 client 指定的水容器。原版每 400 ms 先扣動物 0.05 口渴
才拋錯，一滴水都沒用就把動物餵到不渴，30 分鐘到時還以成功結束。這個形狀沒有正式服實據，與動物 nil 同一種成因、
同一個迴圈，使用者同意一併處理。

### 根因（行號為 42.21.0 原版 Lua 與反編譯快照）

1. **動作照樣建立**：client 把動物寫成 online ID（`PZNetKahluaTableImpl.java:404-407`），server 以
   `AnimalInstanceManager.get(id)` 解回（`AnimalID.java:22-25`），查不到就是 nil（`PZNetKahluaTableImpl.java:598-601`）；
   水容器以「容器＋物品 ID」傳送，server 在那個容器裡 `getItemWithID` 找不到也是 nil（`:473-478`）。參數表照位置保留
   nil（`load` 直接寫入底層 map，`:516-522`），後面的參數不會錯位。`NetTimedAction.parse`（`NetTimedAction.java:142-171`）
   用它們呼叫 `new()`（`ISGiveWaterToAnimal.lua:124-133`）：只做欄位賦值，`getDuration()` 在 server 第一行就回 -1
   （`:102-105`），兩個都不碰，所以 `new()` 成功、動作被接受。
2. **每 400 ms 拋一次**：`serverStart`（`:97-100`）以 `emulateAnimEvent` 每 `timePerUse × 20`＝400 ms 模擬一次 `update`。
   `animEvent` 第一行（`:85`）對動物取值、第二行（`:86`）對水容器取值，後面「喝飽或水用完就
   `self.netAction:forceComplete()`」（`:90-92`）永遠到不了。水容器 nil 時 `:85` 已經扣掉口渴。
3. **不會自己結束**：時長 -1 經 `NetTimedAction.getDuration`（`:78`）原樣保留，`Action.setTimeData`（`Action.java:30-31`）
   把它換成 `AnimEventEmulator.getDurationMax()`＝30 分鐘。在那之前只有 client 取消（`GeneralActionPacket.java:44` →
   `ActionManager.remove`，`ActionManager.java:160-191`）、同一玩家開始新動作（`NetTimedActionPacket.java:70`）、
   玩家斷線（`GameServer.java:4440` → `ActionManager.disconnectPlayer`，`:245-256`）或伺服器重啟會結束它。
   30 分鐘到時模擬事件被移除（`AnimEventEmulator.java:46`），`perform` 呼叫 `complete`：動物 nil 時 `:77` 再拋一次，
   `pcallBoolean` 回 null（`KahluaThread.java:1329-1338`）、拆箱例外被 `NetTimedAction.perform`（`:132-139`）接住回 false，
   走 Reject；水容器 nil 時 `complete` 只碰動物、回 true，以成功結束。client 的動作在 `waitForFinished` 下一直等伺服器
   結果（`BaseAction.java:174-176`）。伺服器上若有 MOD 改寫 `getDuration`（例如把 client 算好的 maxTime 帶到 server 的
   時長同步修正），時長就不是 -1，動作會在那個時間到時走 `complete`。本修正不依賴時長：先到的是模擬事件還是
   `complete`，都會結束並拒絕動作。

server 端會被呼叫的 Lua 只有 `getDuration`（含 `adjustMaxTime`，-1 不調整）、`serverStart`、`animEvent`、`complete`；
`ISGiveWaterToAnimal` 與 `ISBaseTimedAction` 都沒有 `serverStop`。`isUsingTimeout`（`NetTimedAction.java:53`）只在 client
建立封包時呼叫，server 的動作管理也不看它。

### 修法

只在 `isServer()` 包裝兩個 method（共用骨架 `MDFX_Guard`）：

| method | 動物或水容器為 nil 時 | 依據 |
|--------|---------------------|------|
| `animEvent` | event 是 `"update"`：`netAction:forceComplete()`、記一行、return，不呼叫原函式（所以也不會先扣口渴）；**其他 event 原樣透傳** | vanilla `:90-92` 自己的結束方式；原版對其他 event 什麼都不做（`:84`） |
| `complete` | 記一行（同一動作已記過就不再記）、回 `false` | `NetTimedAction.perform` 把 false 交給 `ActionManager.update`（`ActionManager.java:87-97`）走 Reject、通知 client 取消。動物 nil：原版在這裡拋錯也被接成 false，結局相同。水容器 nil：原版會回 true，但伺服器其實沒做這個動作，拒絕才對，也與動物 nil 一致 |

`forceComplete` 把結束時間設成現在（`NetTimedAction.java:173-175`）。server 每幀先跑含模擬事件的 `UpdateStuff`
（`IngameState.java:1559`，模擬事件在 `:662`），再跑 `updateManagers`（`:1645`，`ActionManager.update` 在 `:1659`），
所以同一幀就呼叫 `complete`：一個動作只走一次 `animEvent`，client 送出後約 0.4 秒收到拒絕。
動物與水容器都在時兩個 method 原樣透傳，正常餵水零行為差異。

刻意不做的事：

- 物品在、但不是流體容器（`getFluidContainer()` 回 nil，同樣在 `:86` 拋錯）不處理：成因是物品被換掉，不是伺服器
  解析不到，沒有實據，照原版外洩。
- 不替 client 找附近另一隻動物接手：伺服器不認得玩家指定的動物，猜一隻等於發明行為。
- 不攔 `serverStart`：爆點與原版的結束路徑都在 `animEvent`，多等的 0.4 秒不影響結果。

### 診斷紀錄

為了追查 client 為什麼拿著伺服器不認得的動物，這一項不照本 repo「一 session 一次」的慣例：**每個動作記一行**
（旗標掛在動作表上，`animEvent` 之後的 `complete` 不再記），每 session 最多 20 行，超過後由 `MDFX_Guard.warnOnce`
印一次上限提示，之後照樣拒絕、不再記錄。正式服每輪 0–3 次，上限只防異常時洗版。

```
[MinidoracatFixes] MDFX_GiveWaterAnimalGuard nilAnimal n=<本 session 第幾個> player="<帳號>" x=<格> y=<格> z=<層> item=<物品全名|nil> via=<animEvent|complete>; the server has no such animal, so the watering action is rejected instead of erroring every 400 ms. See docs/fixes.md MDFX_GiveWaterAnimalGuard
[MinidoracatFixes] MDFX_GiveWaterAnimalGuard nilItem n=<本 session 第幾個> player="<帳號>" x=<格> y=<格> z=<層> animal=<種類>#<online ID> via=<animEvent|complete>; the server cannot find the water container in the player's inventory, so the watering action is rejected instead of watering for free and erroring every 400 ms. See docs/fixes.md MDFX_GiveWaterAnimalGuard
[MinidoracatFixes] MDFX_GiveWaterAnimalGuard limit=20 reached; further watering actions the server cannot resolve are still rejected but not logged this session. See docs/fixes.md MDFX_GiveWaterAnimalGuard
```

- grep：`MDFX_GiveWaterAnimalGuard nil` 抓每個動作那一行（兩種）；`MDFX_GiveWaterAnimalGuard` 連上限提示一起抓。
- 欄位以空白分隔、固定順序；`player` 一律加雙引號（帳號可以有空白），座標是玩家所在格（`math.floor`），
  角色是 nil 時寫 `player=? x=? y=? z=?`。動物與水容器都 nil 時記成 `nilAnimal ... item=nil`。
  `nilItem` 的 `animal=` 是伺服器上那頭動物的種類與 online ID（client 指定的就是它）。
- 時間用 console 每行開頭的時間戳。`via=animEvent` 是正常路徑；`via=complete` 表示動作沒走過模擬事件就到了 `complete`。
- 訊息刻意不寫原版檔名行號：監控用 `grep 'ISGiveWaterToAnimal.lua'` 數原版錯誤時，不會把這行算進去。
- **沒有 client 指定的動物 ID**：它在 `AnimalID.parse` 就只剩解析結果，Lua 拿不到；要記 ID 得在 Java 端
  （`NetTimedActionPacket` 解析參數時）處理。

### 同形狀掃描（42.21.0）

條件：server 時長 -1、`serverStart` 用 `emulateAnimEvent`（重複，不是 `Once`）、`animEvent` 沒檢查就對 `self.animal` 取值。
原版 33 個呼叫 `emulateAnimEvent` 的動作裡，`animEvent` 會對 `self.animal` 取值的只有三個，真正同形狀的只有本項：

| 動作 | server 時長 | nil 動物能不能走到 `animEvent` |
|------|------------|------------------------------|
| `ISGiveWaterToAnimal` | -1（`:102-105`） | **能**：`new()` 不碰動物 → 本修正 |
| `ISMilkAnimal` | -1（`:218-246`） | 不能：`new()` 在 `:266` 先對 `animal:getMilkAnimPreset()` 取值，`parse` 時拋一次錯（記一次堆疊）就被拒絕（`NetTimedAction.java:159-163`）；`serverStart` 也在 `:212` 先取值 |
| `ISShearAnimal` | 正數，由 `getDuration`（`:138-143`）對動物取值算出 | 不能：`new()` 在 `:160` 呼叫 `getDuration`，`parse` 時拋一次錯就被拒絕 |

`ISLureAnimal` 時長也是 -1、也重複模擬事件，但 server 端不用 `self.animal`。

只拋一次、不會重複的動物動作（時長是正數、沒有模擬事件，`new()` 不碰動物，到時間 `complete` 對 nil 取值拋一次）：
牽繩、拴樹、裝拖車、手餵，見下一節 `MDFX_AnimalCompleteGuard`。`ISPickupAnimal.complete` 先以 `isValid()`（`:6`）擋掉
nil 動物（`:42-44`），不會拋錯。擠奶與剪毛在 parse 時那一次錯沒有正式服實據，不處理。

### 驗證

`lua scripts/test_give_water_animal_guard.lua` — 81 項，全綠。假引擎照 42.21.0 反編譯快照驅動 server 端整條路徑
（`parse` → `setTimeData` → `serverStart` → 每幀 100 ms 先模擬事件、再動作管理 → `perform`／Reject），原版
`ISGiveWaterToAnimal` 的 server 端 method 照行號抄成 stub。涵蓋：`isServer()` 為假時零介入；正常餵水兩種結束（喝飽、
水用完）與原版逐事件相同（口渴、水量、XP、時間、Done、`setThirst`）；動物為 nil 時只走一次模擬事件、零例外、
在 0.4 秒以 Reject 結束並通知 client、水量與 XP 不變、診斷恰一行且欄位齊全；對照組（不載入修正）每 400 ms 拋一次、
動作一直掛著，30 分鐘上限到時 `complete` 再拋一次、`perform` 失敗走 Reject；動物在、水容器 nil 時修正一樣在 0.4 秒拒絕、
不扣口渴、記一行 `nilItem`，對照組則每次事件白扣口渴再拋錯、30 分鐘時以 Done 結束；`netAction` 為 nil 時走到上限由
`complete` 記一行；同一動作重複事件只記一行；25 個動作只記 20 行＋一次上限提示；物品不是流體容器、原函式自己拋錯照原版
外洩，非 `update` 事件照常交給原函式；重複載入不疊、後載 MOD 替換後復查重裝；vanilla 缺席／部分缺席不亂補；成員快照；
角色與物品都是 nil 時診斷不炸；別的 MOD 把 server 時長改成正數時（例如帶 client 的 maxTime），修正照樣在第一個模擬事件
結束、時長比 0.4 秒短則由 `complete` 先擋下。

**mutation 驗證**（`lua scripts/test_give_water_animal_guard.lua --mutants`，15 個全部抓到；含拿掉整支修正與共用骨架三道防線）：

| 突變 | 轉紅 |
|------|------|
| 不載入修正 | 30 項 |
| `animEvent` 不判 nil（一律交給原函式） | 22 項 |
| `animEvent` 攔下所有 event | 1 項 |
| `animEvent` 只判動物、不判水容器 | 3 項 |
| `animEvent` 不 `forceComplete` | 10 項 |
| `animEvent` 不記診斷 | 3 項 |
| `complete` 不判 nil | 12 項 |
| `complete` 只判動物、不判水容器 | 2 項 |
| `complete` 回 true | 7 項 |
| 每個動作不只記一次 | 4 項 |
| 水容器 nil 也記成 `nilAnimal` | 1 項 |
| 沒有 session 上限 | 2 項 |
| `MDFX_Guard` 拆掉 `isServer()` 閘門／冪等 marker／診斷節流 | 3／2／1 項 |

`python scripts/check_vanilla_alignment.py` 登記 5 條爆點（server 時長 -1、`update` 模擬事件、`animEvent` 第一行對動物取值、
`:85-87` 先扣口渴再對水容器取值、`complete` 取值）、3 個依賴符號與「官方補上動物或水容器 nil 檢查」的退場提示。

實機 E2E（`fixes-e2e` skill 的 `give-water`，MP 專用伺服器，42.21.0，修正組與對照組各跑兩輪）：伺服器在玩家旁生牛，客戶端直接排原版
餵水動作。動物 nil 用「舊物件」重現：伺服器 `removeAnimal` 後，客戶端拿手上原本那個 IsoAnimal 排動作，伺服器 `AnimalID.parse`
查無此 ID——與正式服同一條解析路徑。水容器 nil 用客戶端自己 `AddItem` 的水桶（伺服器沒有這個物品 ID）。

| 場次 | 結果 |
|------|------|
| 對照組，動物 nil | 排入後約 0.45 秒起，每約 0.48 秒一次 `Lua(Vanilla).animEvent> Exception thrown`（`attempted index: getStats of non-table: null`、`ISGiveWaterToAnimal.lua:85`，堆疊與正式服相同），8 秒內 16 次；客戶端動作 8 秒後仍在跑，情境取消後才停；水量、XP 不變（兩輪相同） |
| 對照組，水容器 nil | 8 秒內 17 次例外（`getFluidContainer of non-table: null`、`:86`）；伺服器端牛的口渴 0.90 → 0.50（4 秒）→ 0.10（7.5 秒），取消後停在 0.05，真水桶 1 L 沒少——白餵實機確認 |
| 修正組，動物 nil | 排入約 0.45 秒後伺服器記一行 `MDFX_GiveWaterAnimalGuard nilAnimal n=1 player="test" … item=Base.Bucket via=animEvent`（座標與客戶端排入時相同），客戶端 0.5 秒內被拒絕結束；水量、XP 不變（兩輪相同） |
| 修正組，水容器 nil | 記一行 `nilItem n=2 … animal=cow#<那頭牛的 online ID> via=animEvent`，客戶端 0.48 秒被拒絕；伺服器端口渴 0.90 → 0.90、真水桶與 XP 不變 |
| 修正組整體 | `SERVER STARTED` 之後排除 `[MinidoracatFixes]` 行，沒有任何 `Exception thrown`／`NOT installed`／`Perform failed` |
| 正常餵水（四次各兩種） | 喝飽結束（口渴 0.12、水 1 L）與水用完結束（口渴 0.9、水 0.15 L）四次逐字相同：都是 3 次事件，口渴 -0.12／-0.15、水 -0.15 L、Husbandry XP +1.5 |

數原版例外要用 `Lua(Vanilla).animEvent> Exception thrown`：每次例外 `getStats of non-table` 印兩行、`ISGiveWaterToAnimal.lua:85`
印三行。

### 可退場條件

官方在 `animEvent`（或 `serverStart`）與 `complete` 補上動物與水容器的 nil 檢查（`check_vanilla_alignment.py` 對
`if not self.animal then`／`if not self.item then` 形狀有 exithint）。官方只補一半時（例如只在 `animEvent` 結束動作），
`complete` 仍會對 nil 取值拋一次，屆時評估只留 `complete` 那一半。

---

## MDFX_AnimalCompleteGuard — 牽繩、拴樹、裝拖車、手餵在伺服器找不到動物時 complete 拋錯

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_AnimalCompleteGuard.lua` |
| 影響版本 | Build 42.21.0 |
| 端 | server，且只在 `isServer()` 安裝（同上，單人與客戶端的動物是本地物件） |
| 類型 | 前置判準包裝四個原版動作的 `complete`，每個動作記一行診斷 |
| 狀態 | **現役**（42.21.0-0.11.0 起） |
| 官方回報 | 四個動作的 complete 拋錯沒回報；其中一個原因（抱著動物重登後 online ID 對不上，再從手上裝拖車）：[#103729](https://theindiestone.com/forums/topic/103729-x/)（2026-12-03 開串） |

### 症狀

多人遊戲對一隻伺服器不認得的動物牽繩、拴樹、裝進拖車或手餵：動作跑完後伺服器拋一次錯（整段堆疊＋`Perform failed`），
動作被拒絕，什麼都沒發生。正式服 log 實據：牽繩（`ISAttachAnimalToPlayer.lua:42`）與裝拖車（`ISAddAnimalInTrailer.lua:76`）
在 `MDFX_GiveWaterAnimalGuard` 出事的同一段時間各出現過，沒裝畜牧介面 MOD 的時期也有；拴樹、手餵是同形狀，使用者同意一併處理。

### 根因（行號為 42.21.0 原版 Lua 與反編譯快照）

成因與上一節相同：client 指定的動物，server 用 online ID 查不到（`AnimalID.java:22-25`），`NetTimedAction.parse` 照樣用 nil
建立動作。這四個動作的 `new()` 都不碰動物、`getDuration()` 回正數（只看 `isTimedActionInstant`），server 端也沒有
`serverStart`／`animEvent`，所以時間到時 `complete` 第一次對動物取值才拋錯：

| 動作 | 爆點 |
|------|------|
| `ISAttachAnimalToPlayer`（牽繩） | `:42` 牽上、`:50` 解開：`self.animal:getData()` |
| `ISAttachAnimalToTree`（拴樹） | `:42` 解開、`:47` 拴上：`self.animal:getData()` |
| `ISAddAnimalInTrailer`（裝拖車） | `:76` 從地上：`self.animal:getSquare()`；`:66` 從手上：交給 `addAnimalFromHandsInTrailer` |
| `ISFeedAnimalFromHand`（手餵） | `:46`：`self.animal:getBehavior()` |

`pcallBoolean` 回 null、`NetTimedAction.perform` 的 catch 回 false，動作走 Reject（`ActionManager.java:87-97`），client 收到後
取消。從手上放入時，`addAnimalFromHandsInTrailer` 的 `IsoAnimal` 多載第一行就把參數加進拖車的動物清單
（`BaseVehicle.java:10614-10616`），下一行才對它取值。2026-12-01 原版 42.22.2 實機確認（不載本 MOD，`fxar-mp-1201b`：抱著動物重新登入後，
伺服器替那隻動物配了新 ID，客戶端用舊 ID 放進拖車）：Kahlua 選到這個多載時拖車清單留下一個 null（`BaseVehicle.java:11376` NPE，
清單 1→2），之後關服存檔在 `BaseVehicle.save`（`:3095`）NPE，那台拖車這次沒存進去；選到 `IsoAnimal.createAnimalFromCorpse` 多載
（`IsoAnimal.java:3952` NPE）時拖車不變。兩種動物都還在手上。

### 修法

只在 `isServer()` 包裝四個 class 的 `complete`：`self.animal` 是 nil → 記一行、回 `false`（同樣走 Reject），不呼叫原函式；
動物存在時原樣透傳。結局與原版相同，只是不拋錯、不會碰到上面那個多載，並留下玩家與位置供追查。
裝拖車原版在取值前先跑 `self.vehicle:updateParts()`（`:63`），nil 時本修正不跑：它只為「新加入的動物」結算經過的時間，
沒有動物加入就沒有要結算的對象，車輛之後的更新照常處理。四個 class 各自 `wrap`（各自的形狀檢查、`NOT installed`、
marker），某一個形狀變了只影響它自己。

刻意不做的事：

- 裝拖車從手上放入、而玩家物品欄裡有動物物品時，`new()` 的 `getAnimalInventoryItem(animal)`（`:101`）對 nil 取值，
  Java 在 `ItemContainer.java:903`（42.22.2）NPE；這是 Java 方法裡的例外，`MethodCaller` 記 log 後回 nil，`new()` 照樣建好動作，
  最後由本修正在 `complete` 拒絕（2026-12-01 原版實機看到同一次 parse 先印這段、complete 再出事）。這一段 log 不包。
- `ISPickupAnimal.complete` 先以 `isValid()` 擋掉 nil 動物（`:42-44`），不需要。

### 診斷紀錄

與 `MDFX_GiveWaterAnimalGuard` 同一套：每個動作一行（`complete` 每個動作只走一次），每 session 最多 20 行（四個動作共用），
超過後由 `MDFX_Guard.warnOnce` 印一次上限提示，之後照樣拒絕、不再記錄。訊息同樣不寫原版檔名行號。

```
[MinidoracatFixes] MDFX_AnimalCompleteGuard nilAnimal n=<本 session 第幾個> action=<ISAttachAnimalToPlayer|ISAttachAnimalToTree|ISAddAnimalInTrailer|ISFeedAnimalFromHand> player="<帳號>" x=<格> y=<格> z=<層> [remove=<true|false>|fromHand=<true|false>]; the server has no such animal, so the action is rejected instead of erroring in complete. See docs/fixes.md MDFX_AnimalCompleteGuard
[MinidoracatFixes] MDFX_AnimalCompleteGuard limit=20 reached; further animal actions without a server-side animal are still rejected but not logged this session. See docs/fixes.md MDFX_AnimalCompleteGuard
```

`remove` 是牽繩／拴樹的「解開」，`fromHand` 是裝拖車的「從手上放入」，手餵沒有額外欄位。玩家與座標欄位格式同上一節。

### 驗證

`lua scripts/test_animal_complete_guard.lua` — 45 項，全綠。四個 `complete` 照原版行號抄成 stub，`perform` 以 pcall 模擬
`pcallBoolean`（出錯或不是 true 都是 Reject）。涵蓋：`isServer()` 為假時零介入；動物存在時四個都原樣透傳（回傳值、牽上／解開、
拴上、進拖車、餵到）；動物為 nil 時四個都回 false、不拋錯、不呼叫原函式、各記一行且欄位齊全、拖車清單與 `updateParts` 都沒動；
對照組四個都拋錯，裝拖車從手上放入時 `IsoAnimal` 多載先把 nil 加進清單；四個共用每 session 20 行上限＋一次提示；動物存在時
原函式的錯（例如載具解析不到）照原版外洩；重複載入不疊、後載 MOD 替換後復查重裝；缺一個 class 只影響它自己；成員快照；
角色也是 nil 時診斷不炸。

**mutation 驗證**（`lua scripts/test_animal_complete_guard.lua --mutants`，10 個全部抓到）：

| 突變 | 轉紅 |
|------|------|
| 不載入修正 | 26 項 |
| `complete` 不判 nil | 22 項 |
| `complete` 回 true | 7 項 |
| 不記診斷 | 8 項 |
| `remove`／`fromHand` 欄位拿掉 | 3 項 |
| 沒有 session 上限 | 2 項 |
| 漏包手餵 | 13 項 |
| `MDFX_Guard` 拆掉 `isServer()` 閘門／冪等 marker／診斷節流 | 1／1／1 項 |

`python scripts/check_vanilla_alignment.py` 每個動作一條：`complete` 的爆點行（裝拖車另登記 `:66`）、「server 端沒有
`serverStart`／`animEvent`」的前提、`complete` 依賴符號與 nil 檢查的退場提示。

實機 E2E（同一個 `give-water` 情境）：客戶端用 `addAnimal`＋`addToWorld` 在自己這邊生一頭伺服器沒有的牛（client 的 online ID
伺服器查不到），旁邊擺一棵樹與一台牲畜拖車，依序排牽繩、拴樹、裝拖車（從地上）、手餵（伺服器給的蘋果）。

| 場次 | 結果 |
|------|------|
| 對照組 | 每個動作兩次 `Exception thrown`：先是 `Lua(Vanilla).complete> … attempted index: getData／getData／getSquare／getBehavior of non-table: null`（`ISAttachAnimalToPlayer.lua:42`、`ISAttachAnimalToTree.lua:47`、`ISAddAnimalInTrailer.lua:76`、`ISFeedAnimalFromHand.lua:46`），接著 `NetTimedAction.perform> … NullPointerException … Perform failed`；動作都被拒絕結束 |
| 修正組 | 四行 `MDFX_AnimalCompleteGuard nilAnimal n=1..4 action=<Class> player="test" …`（牽繩、拴樹帶 `remove=false`，裝拖車帶 `fromHand=false`），沒有任何例外；動作都在 0.8–3.1 秒內被拒絕結束，沒牽上、蘋果沒被吃掉 |
| 安裝面 | 修正組伺服器上四個 marker 都是現任 `complete`；客戶端不安裝 |

### 可退場條件

四個各自獨立：官方在哪個 class 的 `complete`（或 `isValid`）補上 `self.animal` 的 nil 檢查，就把那一個移出。

---

## MDFX_HutchGrabEggGuard — 撿蛋時巢箱已經空了，伺服器照樣去拿下一顆（每次三段錯誤、白給經驗）

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_HutchGrabEggGuard.lua` |
| 影響版本 | Build 42.22.2 實測（原版 `shared/TimedActions/Animals/ISHutchGrabEgg.lua`，反編譯快照 `42.22.2-20261109`）；正式服 log 從 2026-08 起就有 |
| 端 | 多人伺服器，只在 `isServer()` 安裝（單人巢空時動作就停，不會發生） |
| 類型 | 前置判準包裝原版 `animEvent`：伺服器要拿蛋時巢是空的，就結束動作；一 session 一行診斷 |
| 狀態 | **現役**（`42.22.2-0.25.0` 起） |
| 官方回報 | [#103731](https://theindiestone.com/forums/topic/103731-x/)（2026-12-03 開串） |

### 症狀

多人遊戲撿蛋時，伺服器 log 出現一段 `IndexOutOfBoundsException`，接著兩段 `AddItem`／`sendAddItemToContainer` 收到 nil 的錯誤，每次三段；同一次撿蛋可能連發。
正式服 `DebugLog-server`：1,327 次、37 個檔（2026-08～11-25）；42.22.2 起 416 次，單檔最多 276 次，相鄰間隔 0.53～0.74 秒。
每一次也給和真的拿到一顆蛋相同的畜牧經驗。

### 根因（行號為 42.22.2 原版 Lua 與反編譯快照）

- 多人撿蛋由伺服器拿蛋：`serverStart`（`:46-49`）用 `emulateAnimEvent` 每 timePerEgg×20 毫秒（預設 800 ms）送一次 `"update"`；
  `animEvent`（`:51-61`）每次直接 `removeEgg(0)` → `hutch:sync()` → 給 1 點畜牧經驗 → `AddItem(egg)` → `sendAddItemToContainer`，不看巢裡還有沒有蛋。
- 撿的途中巢被清空（別人先撿走、小雞孵化拿掉蛋）時，伺服器下一次 `"update"` 打到空巢：`NestBox.removeEgg` 直接 `eggs.remove(index)`（`IsoHutch.java:1219-1221`），
  空清單拋 `IndexOutOfBoundsException`。Java 方法的例外被記 log 後 Lua 拿到 nil、照樣往下跑（`MethodCaller.java:29-43`），`AddItem(nil)` 與 `sendAddItemToContainer` 又各拋一次。
- 正式服同一次撿蛋連發的條件沒重現。

### 修法

只在 `isServer()` 包裝 `ISHutchGrabEgg.animEvent`。只有事件是 `"update"`、巢箱在、而且 `getEggsNb()` 恰好是 0 時改道：
照原版這一刻也會送的 `hutch:sync()` 同步一次，再用 `self.netAction:forceComplete()` 結束動作
（原版擠奶等動作的寫法，`ISMilkAnimal.lua:62`），不拿蛋、不給經驗、印一行。其餘（有蛋、別的事件、巢箱是 nil、`getEggsNb()` 讀不到）一律原樣呼叫原函式；
讀蛋數本身出錯時另印一次，也照原版。

### 與原版的差異

- 巢裡有蛋時完全照原版。改道的那一次原版只會拋錯、白給經驗，沒有拿到任何東西。
- 包在同一個函式外面、照呼叫前後蛋數計數的 MOD（例：任務的撿蛋計數）看到的結果和原版相同。
- 巢箱是 nil 時原版自己拋錯，沒有實據，不承接。

### Log

```
[MinidoracatFixes] MDFX_HutchGrabEggGuard: the nest box was already empty when the server went to take the next egg; ended the action without taking one. Further occurrences suppressed this session. See docs/fixes.md MDFX_HutchGrabEggGuard
```

每次開機第一次改道時一行（`server-console.txt`）。另有 `… MDFX_HutchGrabEggGuard could not read the nest box egg count; vanilla behavior kept: …`：讀蛋數出錯，一次，照原版跑；
和 `MDFX_Guard` 的 `NOT installed`：包裝目標不在。兩種都要回頭對版。

### 驗證

離線：`lua scripts/test_hutch_grab_egg_guard.lua`（照載本機原版 `ISHutchGrabEgg.lua`，巢箱、背包與經驗用 Lua 模擬，38 項）；`--mutants` 17 個突變都要被抓到。

實機（42.22.2，9950X3D，`fixes-e2e` 的 `hutch-egg-empty` 情境；另見 `fxeg-mp-1201a`）：舊版對照 `fxhe-ctl-1201c` 重現了和正式服相同的空巢例外與白給的經驗；
修正組 `fxhe-fix-1201a`（暫時 commit `54c718d8`）`RESULT PASS`：空巢例外 0 段、經驗與蛋數不變、伺服器只印一行診斷，開服後沒有其他例外。

### 可退場條件

官方在 `animEvent` 拿蛋之前檢查巢裡還有沒有蛋。`check_vanilla_alignment.py` 的退場提示（`animEvent` 裡出現 `getEggsNb`）
出現時，重跑實機的空巢對照組。42.23.0 RC1（讀碼）孵化不再從巢移除蛋，「孵化清空巢」這條觸發消失，剩兩人搶最後一顆，守衛照樣要。

---

## MDFX_HutchFullGuard — 雞舍沒有空位時把雞放進去，手上那隻雞不見

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（42.23.0-0.38.0 起） |
| 檔案 | `server/Fixes/MDFX_HutchFullGuard.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。多人伺服器與單人；多人客戶端不執行這個動作的完成端，只負責顯示提示。伺服器更新並重新啟動後生效；玩家端還是舊版時雞一樣留在手上，只是看不到提示。 |
| 症狀 | 抱著雞放進雞舍，動作完成時剛好沒有空位：雞沒進雞舍，手上那隻也不見了。 |
| 根因 | 引擎的 `addAnimalInside` 找不到空位時什麼都不放、回 false（`IsoHutch.java:775-805`）；原版 `ISPutAnimalInHutch:complete`（`shared/TimedActions/Animals/ISPutAnimalInHutch.lua:32-41`）不看回傳值，接著就把手上的動物移除、清空兩手、回 true。同一件事從動物自己走進去的那條路（`BaseAnimalBehavior.enterHutch`，`:457-468`）有看回傳值。 |
| 什麼時候會遇到 | 1. 按下之後、放好之前，最後一格被占走：走過去的途中有別隻進去，或兩個人同時放。<br>2. 沒有人搶也會：母雞在巢箱裡下蛋時，她在棲架上的位置還保留著（`isHutchPositionOccupied`，`:807-809`），右鍵選單只比棲架上的隻數（`ISHutchMenu.lua:57`）。棲架 19 隻加巢箱裡 1 隻時選單照樣能按，引擎卻沒有空位。 |
| 執行端 | 多人遊戲只有伺服器跑 `complete`（`NetTimedAction.java:132-139`），也不跑 Lua 的 `isValid`（`:117-120`）；回 false 時送出拒絕（`ActionManager.java:73-102`），玩家端取消這個動作。單人由遊戲自己跑，不看 `complete` 的回傳值（`IsoGameCharacter.java:9205-9217`）。 |
| 修法 | 包 `complete`，在呼叫原函式之前照引擎的規則（`:763-773`、`:775-822`）看有沒有空位：先看牠偏好的那一格，再看其餘每一格；有動物、有屍體、或巢箱裡的母雞留著的格子都不算空。沒有空位就回 false、不呼叫原函式。先看、不先試放：試放失敗前，原版已經改了離舍時間，引擎也可能已改牠偏好的格子。 |
| 和原版的差異 | 只有沒有空位那一次不同：原版讓雞消失，這裡讓雞留在手上。多人遊戲時，排在這個動作後面的動作也跟著取消（和原版被伺服器拒絕的動作一樣）；單人照做。有空位時原樣呼叫原函式。 |
| 提示 | 擋下時在放的那位玩家頭上顯示原版選單用的那句 `IGUI_PutAnimalInHutch_HutchFull`（繁中「籠子已滿.」、英文「Hutch is full.」）。多人由伺服器用 `sendServerCommand` 只送給那位玩家，字由他的遊戲查，所以是他自己的語言；在伺服器直接叫 `HaloTextHelper` 的話會是伺服器的語言。同一句還在頭上時引擎不會再疊一次（`HaloTextHelper.java:151-179`）。提示出錯時照樣擋下。 |
| 限制 | 已經不見的雞救不回來。 |
| 和其他 MOD | 讀碼（2026-12-25，本機訂閱的 731 個 Workshop 項目全文搜尋）：沒有第三方 MOD 包這支函式；P4 Tidy Up Meister（2769706949）只把動作名稱列進清單。別的 MOD 改了雞舍的格數或巢箱數時，照那座雞舍自己的數字算。讀碼推測：`MDFX_HutchNullSlotGuard` 會清掉玩家端的空格資料，母雞進巢箱後選單的隻數少一，比原版更常按得下去，所以兩支要一起在。 |

### 驗證與退場

- 離線：`lua scripts/test_hutch_full_guard.lua [--mutants]`（載入原版 `ISPutAnimalInHutch.lua` 本身，62 項、38 個突變全部抓到）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，2026-12-25，原版雞舍，上限 20 隻；`fixes-e2e` 的 `hutch-full`）。每次都在動作完成後查雞舍隻數、那隻雞在伺服器的位置、玩家兩手：

  | 條件 | 沒有本修復 | 有本修復 |
  |---|---|---|
  | 多人：按下時 19／20，走過去的途中第 20 隻先進去 | 雞不見 1／1（同日稍早另一組情境 3／3） | 雞舍 20 隻、雞在手上 11／11 |
  | 多人：兩人搶最後一格 | 後放的那隻不見（同日稍早 3／3） | 一隻進雞舍、另一隻在後放的人手上 3／3 |
  | 多人：沒有人搶，棲架 19 隻＋巢箱裡 1 隻母雞 | 雞不見 1／1 | 在手上 2／2 |
  | 多人：雞舍 10 隻，照常放 | 放進去、11 隻、一小時內不會自己走出來 3／3 | 相同 9／9 |
  | 單人：走過去的途中被放滿 | 雞不見 6／6 | 在手上 8／8 |
  | 單人：棲架 19 隻＋巢箱裡 1 隻母雞 | 雞不見 2／2 | 在手上 2／2 |
  | 單人：雞舍 10 隻，照常放 | 放進去 3／3 | 相同 5／5 |

  放不進去之後：放回地上 21／21（多人 12、單人 9）、騰出一格後再放進去 5／5（多人 4、單人 1）。抱著雞時兩端都關掉再開 1／1：雞還在手上，已滿 20 隻時跳過選單直接放照擋，騰出一格後放得進去。每次那隻雞都只在一個地方，沒有多出來或少掉。修正組與原版組都沒有新的錯誤訊息。
  提示（同日另跑 4 輪：單人 1、多人 2、兩人搶 1；伺服器是英文）：被擋 21 次（單人 6、多人 12、兩人搶 3），放的那位每次剛好看到一次；放得進去 9 次都沒有提示。兩人搶時搶到的那位畫面上沒有字，沒搶到的看到自己語言的那句（繁中 1 次、英文 2 次）。第一句還在頭上時再被擋（單人 1、多人 2），兩次各提示一次、字沒有疊在一起。
- 沒測：真實網路延遲、三人以上同時放、同機分割畫面的第二位玩家（只有離線測試）、雞以外的動物、MOD 的雞舍、42.20～42.22。
- 退場：官方讓 `ISPutAnimalInHutch:complete` 在放不進去時不移除手上的動物（看 `addAnimalInside` 的回傳值，或自己先查空位）。

### Log

- `[MinidoracatFixes] MDFX_HutchFullGuard: the hen house at x,y,z had no free place left, so the animal stays in the player's hands. …`——第一次擋下時一行，每次開機一次。
- `… could not check the hen house for a free place; vanilla behavior kept: <錯誤>. …`——看空位時出錯，那次照原版做；每次開機一行。
- `… could not show that the hen house is full: <錯誤>. …`——提示沒顯示出來，雞照樣留在手上；每次開機一行。
- `… NOT installed: vanilla ISPutAnimalInHutch shape changed. …`——要回頭對版。

---

## MDFX_MilkAnimalGuard — 擠奶選「全部」，裝滿一種容器就停，還會把奶倒進水裡

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**。桶子不是流體容器那一項從 `42.20.4-0.6.0` 起就有；這一節的「接著裝下一個容器」從 `42.23.0-0.53.0` 起（issue #12）。 |
| 檔案 | `server/Fixes/MDFX_MilkAnimalGuard.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。多人伺服器與單人；多人客戶端不安裝。單人更新後生效；多人在伺服器更新並重新啟動後生效。 |
| 症狀 | 1. 身上照順序有空罐、空罐、空鍋、空桶，從圓形選單、動物面板或右鍵「全部」擠奶：兩罐滿了就停，鍋和桶一滴都沒有。<br>2. 排第一的容器已經滿了：擠奶動作馬上結束，一滴都沒擠。<br>3. 同一種容器裡有一個裝著水：奶倒進那一罐水裡。<br>4. 右鍵「全部」的第一下動物剛好受驚：出錯，動作掛著。 |
| 根因 | `ISMilkAnimal:milk`（`shared/TimedActions/Animals/ISMilkAnimal.lua:57-118`）裝滿之後找下一個容器有兩步。`:78` 用 `getFirstAvailableFluidContainer` 找「空的，或主要裝這種奶的」，沒看滿不滿（`InventoryItem.java:5490-5501`），找到的往往就是剛裝滿的那一個。`:81-91` 再找和它同一種、沒滿的第一個，沒看裡面裝什麼。同一種都滿了就停，水罐則照倒。第 4 點是 `stress()` 的 `:41` 對還沒挑好的桶子取值。 |
| 修法 | 包 `stress`（`milk()` 每一下的第一件事）。先讓原版用手上那個判斷受不受驚；沒受驚、手上那個又滿了，才挑下一個放上去，原版看到沒滿的桶子就直接擠。挑法：原版自己會挑的那個能用就用它的；不能用才找沒滿、可以倒進倒出、裝得進這種奶、空的或只有這種奶的，同一種優先，選「全部」時才換別種。都沒有就停。桶子不是流體容器時照舊直接結束，單人也一樣。 |
| 和原版的差異 | 選「全部」會一直裝到別種空容器也滿，以前只裝一種；裝了水的同款容器跳過。每一下擠多少、多久、給多少經驗都不變，手上那個還沒滿之前完全照原版。 |
| 不變的 | 找的範圍是主物品欄，背包裡的不算，不想裝的容器可以先放進背包。右鍵指定單一容器時只接著裝同一種。右鍵選單照舊列出已經滿的容器。 |
| 限制 | 擠得越久，動物的壓力越高（原版）。壓力超過 40、畜牧 7 級以下時牠會受驚跑掉，正在裝的那一個灑掉、掉到地上，已經裝滿的不受影響。一次裝很多容器時比以前容易遇到：實機量畜牧 0 級、從壓力 0 開始擠滿罐、罐、鍋、桶（共 13.5 公升），20 次有 11 次中途受驚，那時已經擠了 7.4～12.9 公升，灑掉的都是正在裝的桶。多人遊戲換容器之後，進度條還是顯示在第一個容器上（原版）。 |
| 和其他 MOD | 讀碼（本機訂閱的 Workshop 項目全文搜尋，2027-01-01）：沒有 MOD 換掉 `milk` 或 `stress`。Minidoracat Quest 在進場後才包住 `milk` 數奶量，照樣適用；FasterActions 只改每公升的時間；Livestock Panel Plus 與 Area Tasks 直接排這個動作，照樣適用。別的 MOD 比本 MOD 先改掉 `milk` 時不替它挑，印一行。 |

### 驗證與退場

- 實機（42.23.0，2027-01-01～02；荷斯坦母牛 1 頭、奶 30 公升、壓力 0、畜牧 0 級；空罐 1.0、空鍋 1.5、空桶 10 公升）。修正後單人 2 輪、多人（專用伺服器＋1 個客戶端）1 輪，原版單人、多人各 1 輪，同一格的單人與多人數字都相同：

  | 身上順序 | 怎麼按 | 原版（公升） | 修正後（公升） |
  |---|---|---|---|
  | 罐、罐、鍋、桶 | 圓形選單、動物面板、右鍵「全部」 | 1、1、0、0 | 1、1、1.5、10（沒受驚的那幾次） |
  | 鍋、罐、罐 | 圓形選單 | 1.5、0、0 | 1.5、1、1 |
  | 滿罐、空鍋 | 同上三個入口 | 1、0（一下都沒擠） | 1、1.5 |
  | 罐（0.8 奶）、罐（0.5 水）、空鍋 | 圓形選單 | 1、0.5 水加 0.5 奶、0 | 1、0.5 水、1.5 |
  | 罐、罐、鍋 | 右鍵指定第一罐 | 1、1、0 | 1、1、0 |
  | 全部都滿 | 同上三個入口 | 停下，奶不變 | 停下，奶不變 |

  沒受驚時牛少的奶等於容器多的奶，玩家背包和伺服器的數字相同，每一下的經驗在原版範圍內，兩端沒有 Lua 錯誤。受驚時灑掉、掉到地上的都是正在裝的那一個，包括剛好裝滿要換下一個的那一刻。右鍵選單是直接呼叫處理函式，沒有真的點滑鼠；沒有和其他 MOD 同裝實測。
- 離線：`lua scripts/test_milk_animal_guard.lua [--mutants]`（載入原版 `ISMilkAnimal.lua` 本身，342 項、40 個突變全部抓到）；對版：`python scripts/check_vanilla_alignment.py`。
- 退場：官方挑得對時，本修復每次都用官方挑的，不再印「picked the next container」。官方換了寫法時試挑跑不完，印一行「NOT choosing containers」並整個交回原版。

### Log

- `[MinidoracatFixes] MDFX_MilkAnimalGuard: picked the next container (<類型>) for milking; …`——第一次替原版換容器時一行，每次開機一次。
- `… no suitable container left, milking stopped; vanilla would have used one that is not suitable (<類型>). …`——剩下的都不能裝奶，停下；每次開機一行。
- `… NOT choosing containers any more this session, vanilla ISMilkAnimal.milk does something new: <錯誤>. …`——官方換了寫法，這次開機改回原版；要回頭對版。同時會有一段原本的錯誤堆疊。
- `… NOT choosing containers, another mod replaced or wrapped ISMilkAnimal.milk before this one. …`——別的 MOD 先改了擠奶，讓給它。
- `[MinidoracatFixes] ISMilkAnimal.milk: bucket has no fluid container; …`——桶子不是流體容器，動作正常結束；每次開機一行。
- `milkAnimalGuard NOT installed: vanilla ISMilkAnimal shape changed. …`——要回頭對版。

---

## MDFX_HeavyFromGround — 從地上直接搬礦石、鐵砧這類重物，做完動作還在地上

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.48.0` 起） |
| 檔案 | `server/Fixes/MDFX_HeavyFromGround.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。多人伺服器與單人；多人客戶端不安裝。單人更新後生效；多人在伺服器更新並重新啟動後生效。 |
| 症狀 | 多人：在物品欄「地面」那一欄雙擊礦石、鐵砧、大石頭，按「全部拿走」，或拖到手上，動作做完東西還在地上、兩手是空的，伺服器每次一個錯誤。手上原本搬著別的重物時，那件已經先被放下。單人：同樣還在地上、兩手是空的，只是沒有錯誤。 |
| 根因 | `ISEquipHeavyItem:complete`（`shared/TimedActions/ISEquipHeavyItem.lua:59-86`）只會從容器搬。多人伺服器解析地上的物品時不替它設容器（`ContainerID.java` 的地面分支），`:62` 的 `getContainer()` 是 nil，`:63` 拋錯，而 `:60` 已經放下手上的重物。單人的容器是「地面」那一欄自己做的，從裡面移除不會動到格子上的世界物件，所以東西一拿到手上，那一欄下次更新時又把它收回去（`ISInventoryPage.lua:1697` 的 `AddItem` 會先從玩家身上移除，連手上也清掉，`ItemContainer.java:516-540`、`:2084-2087`）；一般撿東西走的 `ISTransferAction:transferItem`（`ISTransferAction.lua:134-163`）有移除。 |
| 什麼時候會遇到 | 每一次。原版自己的入口：地面欄雙擊（`ISInventoryPane.lua:1148-1215`）、那一欄只有它一件時按「全部拿走」（`:692-709`）、拖到左上角的手（`ISEquippedItem.lua:1012-1050`）、手把的拿取（`ISInventoryPane.lua:1505-1534`）。三種滑鼠操作都在原版專服實際做過。右鍵選單對這類重物不給「拿取」（`ISInventoryPaneContextMenu.lua:4186-4207`），給的「裝備於雙手」先撿進背包再拿到手上（`:3723-3738`），原版就會成功。從背包、箱子、車廂搬同一件也沒有這個問題。 |
| 哪些算重物 | 引擎認定的那些（`InventoryItem.isForceDropHeavyItem`）：鐵礦石、銅礦石、大石頭、大隕石、鐵砧、發電機等。 |
| 修法 | 包 `new` 與 `complete`。建立動作時記下那件在地上的世界物件；完成時確認還是同一個、還在格子上、玩家可以拿，就先用原版的 `transferItem` 從地上搬進主背包，確認真的進去了，再呼叫原函式做完（放下手上的重物、拿到雙手、同步）。 |
| 什麼時候不做 | 回 false，這個動作不動任何東西（介面在它前面另排的「放下手上那件」這時早就做完了，不倒回去）：那件已經被拿走或移動過（含原本在箱子裡、做到一半掉到地上）；在別的玩家身上；隔著牆、太遠，或在不准拿東西的安全屋裡（和「地面」那一欄自己的規則相同，`ISInventoryPage.lua:1676-1688`）；玩家在車上；身上已經有同一個編號的物品。多人遊戲時排在後面的動作跟著取消，和原版被伺服器拒絕的動作一樣。 |
| 和原版的差異 | 本來該成功的現在成功。不在地上的重物照原版，唯一的差別是「已經在別的玩家身上」時拒絕。不改動作時間，不加負重檢查：原版從箱子搬重物也不看負重。 |
| 限制 | 搬屍體（`ISGrabCorpseItem`）是另一個動作，不在這一項。 |
| 和其他 MOD | 讀碼（本機訂閱的 Workshop 項目全文搜尋，2026-12-29）：沒有 MOD 換掉這支函式；Hydrocraft、SkateBoard 直接排這個動作，照樣適用。CleanUI 的地面欄走同一個原版函式。 |
| 官方回報 | [#104513](https://theindiestone.com/forums/topic/104513-x/)（2026-12-30 開串） |

### 驗證與退場

- 離線：`lua scripts/test_heavy_from_ground.lua [--mutants]`（載入原版 `ISEquipHeavyItem.lua`、`ISTransferAction.lua` 本身，125 項、29 個突變）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（2026-12-30，9950X3D，42.23.0 `bda9fe80f6`，家族庫 `e2e/MinidoracatFixesFor42/scenarios/action-queue`，逐件數伺服器與玩家端的物品）：
  - 多人專服原版與改後各兩輪，從地上搬六種（雙擊、「全部拿走」、腳下那塊、手上先抱著鐵礦石、手上先拿著鏟子、後面接著戴帽子）：原版 0/12 拿到、12 個伺服器錯誤；改後 12/12 拿在兩手，地上 0 件、0 個錯誤。對照：右鍵「裝備於雙手」與從背包搬，改前改後都 2/2 成功。
  - 兩個玩家同時搬同一塊：地上 5 次、箱子裡 3 次，每次只有一人拿到。別人的安全屋 2 次、隔著關上的窗 1 次、隔 4 格 2 次：都拿不到；隔窗與隔 4 格時手上先抱著鐵礦石，也沒放下。
  - 單人各一輪：原版 0/6、改後 6/6。加裝 CleanUI 一輪：六種加右鍵都拿到。
  - 用滑鼠實際點（雙擊、「全部拿走」、拖到手上）：原版三種都留在地上，改後三種都拿到。
- 退場：官方讓 `ISEquipHeavyItem:complete` 能處理地上的物品（移除世界物件、不依賴 `getContainer()`）。

### Log

- `[MinidoracatFixes] MDFX_HeavyFromGround: picked <類型> up from the ground before equipping it, vanilla does not. …`——第一次生效時一行，每次開機一次。
- `… could not pick <類型> up from the ground, ISTransferAction did not move it. It was not equipped. …`——別的 MOD 讓原版的搬運函式不搬；東西沒有拿到手上。
- `… did not equip <類型>, <原因>. Nothing was moved. …`——這次沒有搬。每種原因每次開機一行：`it was taken or moved first`（別人先拿走或移動過）、`it is no longer there`（伺服器找不到那件）、`another player is carrying it`、`the player may not take it from there`（隔牆、太遠、別人的安全屋或在車上）、`the player already has an item with the same id`。
- `heavyFromGround NOT installed: vanilla ISEquipHeavyItem shape changed. …`——要回頭對版。

---

## MDFX_FertilizeGuard — 沒有肥料了還能點施肥，手上的工具被當成肥料用掉

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.48.0` 起） |
| 檔案 | `client/Fixes/MDFX_FertilizeGuard.lua`（玩家端與單人）、`server/Fixes/MDFX_FertilizeGuardServer.lua`（多人伺服器與單人） |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。單人更新後生效；多人在伺服器更新並重新啟動後，玩家下次連線生效（工坊檔案版本不同的玩家連不進去，下面只裝一端的情況要手動放檔案才會遇到）。只有伺服器裝：伺服器不再出錯、不會用掉別的東西；游標照亮、玩家端照樣每幀出錯，袋子還在背包裡就連點好幾株也照樣全部取消。只有玩家端裝：四種症狀在那位玩家身上都不會發生。 |
| 症狀 | 1. 化肥用完、身上只剩堆肥時，施肥游標還是亮的，點了沒反應，那位玩家的遊戲每點一次多四、五百個錯誤（動作期間每幀一個）；手上拿著工具時，工具會被當成肥料用掉。<br>2. 先排好幾株、化肥在前一株用完：後一株伺服器出錯，再後面排好的動作全部取消。<br>3. 用堆肥連施好幾株，堆肥用完後變成的空沙袋會被當化肥施下去，然後消失。<br>4. 袋子還在背包裡就連點好幾株，肥料或堆肥在第一株用完時，後面排好的動作全部取消。 |
| 根因 | 游標看的是「身上有化肥**或堆肥**」（`client/Farming/ISUI/ISFarmingMenu.lua:1368`），點下去卻只會去拿化肥（`:1408-1410`），拿不到就把手上那件（或 nil）排進動作（`:1412`）。`ISFertilizeAction:complete`（`shared/Farming/TimedActions/ISFertilizeAction.lua:59-77`）不看物品還在不在、是不是肥料：是 nil 就在 `:62` 拋錯，不是堆肥的一律當化肥施，再用 `UseAndSync` 用掉那一件（`InventoryItem.java` 的 `Use` 對不是耗材的東西是整件移除）。袋子還沒拿到手上時，每點一株都再排一次「拿到手上」；袋子用完後，多排的那次輪到時找不到袋子（`ISEquipWeaponAction.lua:5-12`），`ISTimedActionQueue:tick`（`ISTimedActionQueue.lua:134-146`）把整列清掉。 |
| 修法 | 玩家端：身上有化肥，或手上那件就是化肥，游標才亮、才排動作；輪到時已經沒有肥料的，不做倒肥料的動作、不送給伺服器，立刻接下一個；為了施肥而排的「拿到手上」，輪到時那一袋已經用完也直接跳過。單人緊接著的那一株會在扣料之前就開始，動作會做完，但不施肥、不扣東西。「堆肥」選項同樣處理：身上沒有堆肥、手上那件也不是，就不排動作。伺服器端與單人：物品不在了、不是肥料也不是堆肥時，不施肥、不扣東西，照樣算完成，後面的繼續做。 |
| 和原版的差異 | 拿得到肥料時完全照原版：用量、效果、動作時間、施太多會枯死都不變。單人原版在肥料用完後，手上那個用完的袋子還能把後面排好的幾株免費施完（剩 1 次排 3 株，3 株都施到），現在和多人一樣跳過。只剩堆肥時請用原版的「堆肥」選項，和以前一樣；手上正拿著堆肥、身上沒有化肥時，原版的施肥游標會把手上的堆肥撒下去，現在也要改用「堆肥」選項。 |
| 什麼算肥料 | 帶原版 `FERTILIZER` 或 `COMPOST` 標籤的物品，以及原版選單自己認的兩種類型（`Fertilizer`、`CompostBag`）。 |
| 限制 | 還沒播種的田也會出現施肥選項（原版 `ISFarmingMenu.lua:238`、`:242` 的條件少了括號），點了照樣扣一份肥料、沒有效果。這一項沒有處理。 |
| 和其他 MOD | 選單那五支只包原版自己的函式；別的 MOD 換掉時讓開、印一行 `NOT installed on the farming menu`。讀碼：Area Tasks 自己挑有標籤的肥料，照樣適用。瞄準時按互動鍵的那個入口（`client/Farming/CFarming_Interact.lua`）本來就只用還有剩的肥料，不受影響。 |
| 官方回報 | [#104515](https://theindiestone.com/forums/topic/104515-x/)（2026-12-30 開串） |

### 驗證與退場

- 離線：`lua scripts/test_fertilize_guard.lua [--mutants]`（載入原版選單、游標與動作本身，216 項、47 個突變）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（同一批輪次）：
  - 只剩堆肥去點施肥（多人各兩輪、每輪兩種點法）：原版游標亮，每輪真的跑起來 4 次動作，伺服器 4 個、玩家端約 2020 個錯誤（一次約 500 個）；改後游標不亮、不排動作、0 個錯誤，堆肥照舊剩 4 次。
  - 肥料剩 1 次連排 3 株、最後戴帽子（袋子在手上、在背包、中途換手上的東西等六種）：原版 12 次裡帽子 0 次戴上；改後 12 次都是施 1 株、跳過 2 株、帽子戴上。單人原版在袋子已經拿在手上時 3 株都施到。
  - 堆肥剩 1 次連排 3 株：原版走過去的那種（2/2）變成的空沙袋被當化肥施在第 2 株、然後消失；改後空沙袋都還在。手上拿著鏟子、只剩堆肥：原版 2/2 鏟子被當化肥用掉（單人一把鏟子施了 3 株），改後鏟子都還在。
  - 對照：有肥料時連施 3 株，改前改後都是 3 株、肥料 8 次剩 5 次；堆肥 4 次剩 1 次。
  - 只有玩家端更新：以上都修好。只有伺服器更新：伺服器 0 個錯誤、鏟子與空沙袋不會被用掉；游標照亮、玩家端照樣出錯，袋子在背包裡連點照樣取消後面。
  - 加裝 CleanUI 一輪：除了「手上拿著鏟子」那一種夾具沒擺好、沒測到，其餘相同。
- 退場：官方讓施肥游標在只有堆肥時不亮，而且沒有肥料時不排、不完成 `ISFertilizeAction`。

### Log

- `[MinidoracatFixes] MDFX_FertilizeGuard: skipped a crop, there was no fertilizer left for it (item=<類型或 none>). …`——伺服器或單人第一次跳過時一行，每次開機一次。
- `fertilizeGuard NOT installed: vanilla ISFertilizeAction shape changed. …`、`MDFX_FertilizeGuard NOT installed: …`——要回頭對版。
- `MDFX_FertilizeGuard NOT installed on the farming menu: ISFarmingMenu is missing or replaced by another mod. …`——別的 MOD 換掉了施肥選單，游標照它的；伺服器端照樣有擋。

---

## MDFX_MildewCure — 連續治白粉病只有第一株有效，後面幾株的噴霧都白用

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.52.0` 起） |
| 檔案 | `client/Fixes/MDFX_MildewCure.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。玩家端與單人；單人更新後生效；多人在伺服器更新並重新啟動後，玩家下次連線生效。伺服器不用做事：治哪種病由玩家端寫進動作，伺服器照做。 |
| 症狀 | 右鍵「治療作物」→「白粉病」治了第一株後，用游標接著點的作物白粉病沒有減，除霉噴霧照樣一次少一份。用手把時從第一株起就這樣。沒有錯誤訊息。那株剛好有蠅害時，減的是蠅害。 |
| 根因 | 選單治的第一株排的是 `ISCurePlantAction:new(…, "Mildew")`（`client/Farming/ISUI/ISFarmingMenu.lua:738`），游標點下去呼叫的 `onMildewCureSquareSelected` 排的卻是 `"Flies"`（`:729`）。手把沒有選單直接治的那一株（`:736`），全部走游標。`ISCurePlantAction:complete` 只照這個字串決定呼叫 `cureMildew` 或 `cureFlies`，用掉噴霧的次數兩種都一樣。蠅害、蛞蝓、蚜蟲三支都寫對。 |
| 修法 | 用 `setfenv` 讓原版 `onMildewCureSquareSelected` 這一個函式看到的 `ISCurePlantAction` 變成轉交用的表：它排 `"Flies"` 時改成 `"Mildew"`，其他參數原樣交給真的 `ISCurePlantAction`。 |
| 和原版的差異 | 只有治到的病不同。走路、拿噴霧、動作時間、每次治多少（10＋種田等級）、用掉幾份都照原版。 |
| 和其他 MOD | 函式本身沒有換掉：`MinidoracatSafehouseFor42` 用選單的 `onMildewCure` 認選項，照樣認得。別的 MOD 自己排的 `ISCurePlantAction` 不經過這裡（讀碼：Area Tasks 自己排，病名是對的）。游標那支被別的 MOD 換掉時讓開、印一行 `NOT installed`。 |

### 驗證與退場

- 離線：`lua scripts/test_mildew_cure.lua [--mutants]`（載入原版選單與動作本身，28 項、15 個突變）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機單人與多人專用伺服器（42.23.0）：每株先放白粉病 22、蠅害 35，種田 3 級＝每噴一次少 13；依序噴第 1、2、3、3 株，第 4 株不噴，讀四株剩下的數字（多人讀伺服器端）。噴霧每次都是 10 份剩 6 份，兩端沒有程式錯誤。單人修前 2 輪、修後 3 輪，多人修後 1 輪，都是下表的數字。多人修前 1 輪只量到滑鼠「等做完再點」「連點」兩種，和下表相同；其餘沒量到（測試的準備步驟逾時）。手把是模擬的，沒有用真手把測。

  | 操作 | 修前白粉病 | 修後白粉病 | 修前蠅害 | 修後蠅害 |
  |---|---|---|---|---|
  | 滑鼠治白粉病（等做完再點、每 0.1 秒連點、噴霧先拿在手上，三種相同） | 9、22、22、22 | 9、9、0、22 | 35、22、9、35 | 35、35、35、35 |
  | 模擬手把治白粉病（等做完再點、每 0.1 秒連點，兩種相同） | 22、22、22、22 | 9、9、0、22 | 22、22、9、35 | 35、35、35、35 |
  | 治蠅害（滑鼠、模擬手把相同） | 22、22、22、22 | 22、22、22、22 | 22、22、9、35 | 22、22、9、35 |
- 實機同裝 `MinidoracatSafehouseFor42` 0.23.0（專用伺服器、兩個帳號，修前修後各 1 輪）：成員沒有種田權限時看不到治療選項，拿到權限後看得到，修前修後相同。成員與屋主各依序噴第 1、2、3 株，第 4 株不噴，起始數字同上：白粉病修前 9、22、22、22，修後 9、9、9、22；蠅害修前 35、22、22、35，修後 35、35、35、35；噴霧 10 份剩 7 份。
- 退場：官方把 `:729` 的 `"Flies"` 改成 `"Mildew"`。改了之後本修復原樣轉交，等於沒作用。

### Log

- `[MinidoracatFixes] MDFX_MildewCure NOT installed: ISFarmingMenu.onMildewCureSquareSelected is missing or replaced by another mod. …`——別的 MOD 換掉了那支，照它的；沒有這種 MOD 卻出現，就要回頭對版。

---

## MDFX_WearNoLocation — 衣服和不能穿的包一起按「穿戴」，伺服器出錯

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.48.0` 起） |
| 檔案 | `server/Fixes/MDFX_WearNoLocation.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。多人伺服器與單人；單人更新後生效；多人在伺服器更新並重新啟動後生效。 |
| 症狀 | 選了一件衣服和一個沒有穿戴部位的包（例：錢包），右鍵按「穿戴」：衣服照穿、包留在身上，伺服器每個包報一次錯。包排在衣服前面或後面都一樣。包原本拿在手上時會被放回背包。單人也一樣，錯誤在自己的遊戲裡。 |
| 根因 | 右鍵選單只要選到一件能穿的就出現「穿戴」，按下去把整批都排進來（`ISInventoryPaneContextMenu.onWearItems`，`:2842`）。`ISWearClothing:complete`（`shared/TimedActions/ISWearClothing.lua:101-131`）用 `canBeEquipped() ~= ""` 判斷能不能穿，那兩支取部位的方法現在回的是部位物件，沒有部位的回 nil，而 `nil ~= ""` 成立，於是拿 nil 去穿（`:118`、`:121`）。 |
| 修法 | 包 `complete`：照原版同一套判斷先看部位，是 nil 就什麼都不做、算完成，接著穿下一件，並在紀錄寫一次是哪種物品。 |
| 和原版的差異 | 有部位的照原版。沒有部位的本來就穿不上，差別是：不再出錯、拿在手上的不會被放下。 |
| 限制 | 不能穿的那件還是會跑完一次穿戴動作（約 1 秒），放在背包裡的袋子也還是會先被拿到主物品欄，和原版一樣。 |
| 和其他 MOD | 讀碼：沒有 MOD 換掉這支函式。MOD 的衣物沒有填部位時也會落在這裡，紀錄裡的物品類型可以拿來回報給它的作者。 |
| 官方回報 | [#104517](https://theindiestone.com/forums/topic/104517-x/)（2026-12-30 開串） |

### 驗證與退場

- 離線：`lua scripts/test_wear_no_location.lua [--mutants]`（載入原版 `ISWearClothing.lua` 本身，77 項、15 個突變）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（同一批輪次）：棒球帽加錢包（錢包排後面、排前面、拿在手上三種），多人各兩輪、單人各一輪：帽子每次都戴上；原版每次 1 個錯誤（多人 6 次、單人 3 次），改後 0 個，紀錄有 `skipped Base.Purse`。拿在手上的錢包原版會被放下，改後留在手上。對照：只戴帽子，改前改後相同。
- 退場：官方讓 `complete` 在部位是 nil 時不去穿，或選單不再把不能穿的東西排進來。

### Log

- `[MinidoracatFixes] MDFX_WearNoLocation: skipped <類型>, it has no body location so it cannot be worn. …`——每種物品每次開機一行，最多 8 種，第 8 種附 `Reached LOG_LIMIT=8 item types`。
- `wearNoLocation NOT installed: vanilla ISWearClothing shape changed. …`——要回頭對版。

---

## MDFX_UsedUpIngredient — 有些食材用完後沒有消失，重量變成負的

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.51.0` 起） |
| 檔案 | `server/Fixes/MDFX_UsedUpIngredient.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。多人由伺服器做、單人由遊戲自己做；多人客戶端不安裝。伺服器更新並重新啟動後生效。 |
| 症狀 | 有些食材用完後還留在物品欄，重量變成負的。[issue #10](https://github.com/Minidoracat/MinidoracatFixesFor42/issues/10)。 |
| 根因 | 食材用完時遊戲應該把它收掉，有些情況沒有收。 |
| 修法 | 包 `ISAddItemInRecipe:complete`（`shared/TimedActions/ISAddItemInRecipe.lua:66-89`，把食材加進料理的完成端）：原函式照做，做完後剛加進去的那一份如果已經用完、卻還在容器裡，就移除它，多人用原版移除物品的同一個封包通知玩家。 |
| 什麼時候不動 | 還有剩的；原版自己已經移除的；物品設定成用完也留著的（`DisappearOnUse = false`）；本來就不用飢餓值計量的；不是食物的材料；加料沒有成功的（原函式沒有回 true）。 |
| 和原版的差異 | 用完的那份會消失，這是原版本來要做的事。還有剩的食材，每一項數值都和原版相同。空罐這類用完換成的東西由原版給，這裡不多給也不少給。 |
| 限制 | 更新前就留在身上的不會自己消失，拿去加一次料才會移除。別的 MOD 不走原版的加料動作、自己扣食材的，管不到。 |
| 和其他 MOD | 讀碼（2027-01-01，本機訂閱的 739 個 Workshop 項目全文搜尋）：Project Cook 在玩家端包同一支函式，做完還會自己收一次；它收之前先看東西還在不在，兩邊同時裝也只移除一次。CleanUI 的加料選單走同一個動作。Vanilla Foods Expanded 的食材適用同一條規則。 |

### 驗證與退場

- 離線：`lua scripts/test_used_up_ingredient.lua [--mutants]`（照載原版 `ISAddItemInRecipe.lua`，52 項、23 個突變全部抓到）。對版：`python scripts/check_vanilla_alignment.py`。
- 實機單人（2027-01-01，42.23.0，走真的右鍵選單，9 種情況，兩組各 1 輪）：只有原版 54 項核對全過，重現得出來；裝修正 50 項全過，用完的 6 種都移除，還有剩的 3 種和原版那輪數值相同。
- 實機多人（2027-01-01，42.23.0，獨立伺服器加 1 個玩家端，同樣 9 種情況，兩組各 1 輪）：只裝本 MOD 50 項全過；同裝 Project Cook 1.4.16 與 NeatUI Framework 也是 50 項全過。用完的 6 種，伺服器與玩家端都不見；還有剩的 3 種，兩端數值相同。診斷行各印一次，都在伺服器。多人沒有跑只有原版的那一組。
- 退場：官方讓用完的食材一律移除。那時沒有東西可收，自動不介入（診斷行不再出現），就可以移出本檔。

### Log

- `[MinidoracatFixes] MDFX_UsedUpIngredient: removed a used-up ingredient that vanilla left in the inventory after cooking. …`——每次開機第一次移除時一行，屬於正常。多人印在伺服器，單人印在本機。
- `… could not check the used ingredient; vanilla behavior kept: <錯誤>. …`——檢查那段自己出錯，加料照原版完成；每次開機一行。
- `… NOT installed: vanilla ISAddItemInRecipe shape changed; …`——包裝目標不在，要回頭對版。

---

## MDFX_HutchGrabOnce — 雙手抱著動物時去拿雞舍裡的雞，只放下手上那隻

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.46.0` 起） |
| 檔案 | 玩家端 `client/Fixes/MDFX_HutchGrabOnce.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。單人與多人的玩家端；專用伺服器不執行。伺服器和玩家照常一起更新：Workshop 版本不同時玩家進不了伺服器（`ConnectToServerState.java:669-676`）。 |
| 症狀 | 雙手抱著動物，在雞舍視窗的棲架上按「拿取」：手上那隻放下了，雞舍裡那隻沒抱起來，要再按一次。抱著動物屍體、發電機也一樣；單人遊戲雙手拿武器時也會。 |
| 根因 | 原版 `ISHutchRoost:onButtonGrab`（`client/ISUI/Hutch/ISHutchUI.lua:416-438`）主手有東西就排一次放下、副手有東西再排一次，沒比是不是同一件。同一個視窗的撿蛋有比（`:132-148`）。一次放下就會清空拿著同一件的兩隻手（`shared/TimedActions/ISUnequipAction.lua:111-130`），第二次沒有東西可放。 |
| 第二次為什麼會連累後面 | 單人：第二次的 `isValid` 不成立，動作中斷，中斷會清空整個佇列（`ISBaseTimedAction.lua:63-65`、`ISTimedActionQueue.lua:115-125`）。<br>多人：東西已經在地上，伺服器從背包找不到它，在 `ISUnequipAction.lua:118` 丟出 `attempted index: isTwoHandWeapon of non-table: null` 並拒絕，玩家端收到拒絕同樣清空佇列。雙手武器放下後還在背包裡，伺服器找得到，所以多人只是多等一次。 |
| 修法 | 按的時候兩手拿著同一件才管。原版照樣排完，最後三個動作是放下它、放下它、抱起，就從佇列拿掉第二次放下。它還沒開始，也還沒送給伺服器。 |
| 不動的情況 | 兩手拿不同東西、只有一手有東西、空手。那一格剛被別人抱走，原版什麼都沒排（先記住按之前排在最後的動作，才不會改到舊的）。別的 MOD 多排了動作，順序認不出來。正在插隊的動作（它自己有計數）。 |
| 關掉這一項 | 玩家在自己電腦的 `Zomboid` 資料夾（`-cachedir` 指定時是那一個）建空檔 `mod_storage/minidoracatfixesfor42/MDFX_HutchGrabOnce_off.txt`，資料夾不存在就自己建，重開遊戲。 |
| 限制 | 只管雞舍棲架的「拿取」。 |
| 和其他 MOD | 讀碼（2026-12-29，本機訂閱的 734 個 Workshop 項目全文搜尋）：沒有第三方 MOD 改 `ISHutchRoost` 或 `onButtonGrab`。 |
| 官方回報 | [#104521](https://theindiestone.com/forums/topic/104521-x/)（2026-12-31 開串，和 MDFX_EquipDropOnce 同一篇） |

### 驗證與退場

- 離線：`lua scripts/test_hutch_grab_once.lua [--mutants]`（照載原版的佇列、放下、兩個抱起動作與 `ISHutchUI.lua`，按原版的 `onButtonGrab`；85 項、35 個突變全部抓到）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（2026-12-29，42.23.0，家族庫 E2E 情境 `hutch-grab-hands`；單人非除錯模式，多人是專用伺服器＋一個玩家）。站在雞舍門口按一次「拿取」，等動作全部停 3 秒後看有沒有做成。活雞比對伺服器上的動物編號；雞屍看兩端拿著同一件、指定那格已經沒有屍體；撿蛋看有沒有撿到那 1 顆。數字是「做成的次數／按的次數」，括號是按下當時排了幾次放下。「沒有本修復」不含停用檔那兩輪：

| 按的時候手上 | 單人 沒有本修復 | 單人 有 | 多人 沒有本修復 | 多人 有 |
|---|---|---|---|---|
| 空手 | 31/31（0） | 26/26（0） | 18/18（0） | 13/13（0） |
| 雙手抱活雞，拿活雞 | 0/7（2） | 6/6（1） | 0/4（2） | 3/3（1） |
| 雙手抱雞屍，拿活雞 | 0/7（2） | 6/6（1） | 0/4（2） | 3/3（1） |
| 雙手抱活雞，拿死雞 | 0/7（2） | 6/6（1） | 0/4（2） | 3/3（1） |
| 雙手抱發電機，拿活雞 | 0/3（2） | 3/3（1） | 0/4（2） | 3/3（1） |
| 雙手抱活雞，離門口 4 格按 | 0/3（2） | 2/2（1） | 0/2（2） | 1/1（1） |
| 雙手拿球棒，拿活雞 | 0/7（2） | 6/6（1） | 4/4（2） | 3/3（1） |
| 兩手拿不同東西 | 7/7（2） | 6/6（2） | 4/4（2） | 3/3（2） |
| 只有主手拿東西 | 7/7（1） | 6/6（1） | 4/4（1） | 3/3（1） |
| 只有副手拿東西 | 7/7（1） | 6/6（1） | 4/4（1） | 3/3（1） |
| 雙手抱活雞，改按撿蛋 | 7/7（1） | 6/6（1） | 4/4（1） | 3/3（1） |

  多人雙手抱著動物、屍體或發電機的五種情況，沒有本修復時按 18 次，伺服器出現 18 次 `isTwoHandWeapon of non-table`；有本修復時按 13 次，0 次。球棒沒有這個錯誤。沒有本修復時，兩次放下相隔 1.10 秒。
- 停用檔：單人、多人各一輪（每種 1 次），結果和「沒有本修復」相同。
- 正式服整組 MOD 與沙盒（2026-12-28 的清單，少了測試機沒有的 `PushKick`），多人一輪：雙手同一件 6 種各 1 次，全部 6/6 只放一次、抱到；伺服器 0 次上述錯誤。
- 沒測：手把、分割畫面、兩個玩家同時按同一格、拖著屍體時從遠處按。
- 退場：官方讓 `ISHutchRoost:onButtonGrab` 在兩手是同一件時只排一次放下。

### Log

都在玩家的 `console.txt`，每次開遊戲各最多一行，前面都有 `[MinidoracatFixes] MDFX_HutchGrabOnce`。

- `: queued one drop instead of two for the item held in both hands. …`：第一次拿掉重複的放下，屬於正常。
- ` is turned off by MDFX_HutchGrabOnce_off.txt. …`：玩家放了停用檔。
- ` NOT installed: could not check for …`：看不出有沒有停用檔，照原版。
- ` NOT installed: vanilla ISHutchRoost or ISTimedActionQueue shape changed. …`：要回頭對版。
- ` turned itself off after an error: …`：出錯停用，照原版，要回頭查。

---

## MDFX_EquipDropOnce — 雙手抱著重物時清血跡、上魚餌、改裝武器等，只放下重物、事情沒做

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.49.0` 起） |
| 檔案 | 玩家端 `client/Fixes/MDFX_EquipDropOnce.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。單人與多人的玩家端；專用伺服器不執行。伺服器和玩家照常一起更新：Workshop 版本不同時玩家進不了伺服器（`ConnectToServerState.java:669-676`）。 |
| 症狀 | 雙手抱著發電機，從右鍵選單做一件會用到兩樣東西的事：發電機放下了，事情沒做，要再點一次。抱著動物、動物屍體、礦石、鐵砧這類重物也一樣。 |
| 哪些選項 | 清理汙漬（血跡）、清除塗鴉、上魚餌、拆魚餌、更換魚鉤、更換魚線、升級武器、從車子抽取汽油。用幾個油桶從加油機裝油也走同一處：只裝到第一桶。 |
| 根因 | 原版 `ISInventoryPaneContextMenu.equipWeapon`（`client/ISUI/ISInventoryPaneContextMenu.lua:3723-3743`）每裝備一件，主手是重物（`isForceDropHeavyItem`）就先排一次放下。它只看手上現在是什麼，沒看前面是不是已經排了；這時第一次放下還沒做，重物還在手上。連叫兩次的地方：同檔 `:1435-1454`（上魚餌、換魚鉤、換釣線）、`:3790-3798`（升級武器），`ISWorldObjectContextMenu.lua:2338-2339`、`:2386-2387`（清血跡、清塗鴉）、`:1975`（加油機每桶一次），`ISVehiclePartMenu.lua:286-287`（抽油）。拆魚餌（`:1427-1433`）是自己先排一次放下副手，再叫一次。 |
| 第二次為什麼會連累後面 | 單人：東西已經不在手上，第二次的 `isValid` 不成立，動作中斷，整個佇列清空（`ISBaseTimedAction.lua:63-65`、`ISTimedActionQueue.lua:115-125`）。<br>多人：東西已經在地上，伺服器從背包找不到它，在 `ISUnequipAction.lua:118` 丟出 `attempted index: isTwoHandWeapon of non-table: null` 並拒絕，玩家端收到拒絕同樣清空佇列。 |
| 修法 | 只包 `equipWeapon`。原版照樣排完，這次排的剛好是「放下手上的重物、（從背包拿出來、）裝備」，而且前面已經排了放下同一件、之後沒有再拿起它，就從佇列拿掉這次的放下，並照原版清佇列的做法叫它的 `forceCancel`。它還沒開始，也還沒送給伺服器。不改選單、時間和用掉的材料。 |
| 不動的情況 | 手上不是重物（平常換武器、換工具）。前面沒有排放下同一件（抱著重物換一把武器）。往前找的時候碰到裝備、搬東西、裝油以外的動作，或它們拿的就是那件重物：可能又拿起來了，兩次放下都留著。前面那次是「丟到地上」「擺放」用的放下。別的 MOD 多排了動作，順序認不出來。正在插隊的動作（它自己有計數）。 |
| 關掉這一項 | 玩家在自己電腦的 `Zomboid` 資料夾（`-cachedir` 指定時是那一個）建空檔 `mod_storage/minidoracatfixesfor42/MDFX_EquipDropOnce_off.txt`，資料夾不存在就自己建，重開遊戲。 |
| 限制 | 先點「丟下」還沒放完、又點上面那些選項時，照原版。別的 MOD 在 `equipWeapon` 回傳之後才插入「再拿起來」的動作時看不到。 |
| 和其他 MOD | 讀碼（2026-12-29，本機訂閱的 734 個 Workshop 項目全文搜尋）：只有 CleanUI（3437629766）整支換掉 `equipWeapon`，排法和原版相同，照樣有效；沒有 MOD 包它。 |
| 官方回報 | [#104521](https://theindiestone.com/forums/topic/104521-x/)（2026-12-31 開串，和 MDFX_HutchGrabOnce 同一篇） |

### 驗證與退場

- 離線：`lua scripts/test_equip_drop_once.lua [--mutants]`（照載原版的佇列、放下、裝備、八個選單的函式，另外換成 CleanUI 的 `equipWeapon` 再跑一遍；258 項、47 個突變全部抓到）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機：2026-12-29～30，42.23.0，家族 E2E 情境 `hutch-grab-hands`（`part=menu`／`plain`）。改前＝0.46.0 去掉本支，改後＝0.46.0 加本支。「做完」是伺服器端（單人在本機）最後那個動作真的完成的次數。

  | 雙手抱著的、做的事 | 單人改前 | 單人改後 | 多人改前 | 多人改後 |
  |---|---|---|---|---|
  | 發電機：上面 8 個選項，每個按 3 次，做完幾次 | 每個 0／3 | 每個 3／3 | 每個 0／3 | 每個 3／3 |
  | 發電機：加油機連裝 3 桶，按 3 次，每次裝到幾桶 | 1、1、1 | 3、3、3 | 1、1、1 | 3、3、3 |
  | 活雞、死雞：清理汙漬與升級武器各 1 次，做完幾次 | 0／4 | 4／4 | 0／4 | 4／4 |
  | 每次按下排了幾次放下（加油機改前是 3 次） | 2 | 1 | 2 | 1 |
  | 伺服器放下時找不到物品 | － | － | 31／31 次 | 0／31 次 |

  - 平常換武器 17 種（空手、單手、雙手、從背包、從地上、抱發電機換一把武器、丟下、放下再拿起等），單人、多人各比一輪：排的動作、做完的動作、兩端手上的東西、地上與背包的東西，改前改後逐行相同。
  - 抱發電機連點兩把武器：改前停在第一把，改後換到第二把（單人、多人各 1 次）。
  - 加裝 CleanUI（單人）8 個選項各 3／3；正式服整組 MOD（2026-12-27 的清單，含 CleanUI）8 個選項各 1／1、加油機 3 桶都裝滿。放停用檔（單人）8 個選項各 0／1，和改前相同。`MDFX_HutchGrabOnce` 的實機案同時載入本支，117 項全過。
  - 2026-12-30 和 `MDFX_HeavyFromGround`（0.48.0）一起再測，上表「改後」、換武器 17 種、連點兩把，單人與多人結果都相同。同日完全不裝本 MOD 也跑一遍，和「改前」相同（8 個選項單人、多人各 0／3，加油機每次 1 桶）。
  - 從「地面」欄雙擊搬起銅礦再點選單（`part=ground`，兩支一起裝；每格是做成的次數，銅礦與發電機兩端都沒有多也沒有少）：

    | 做法 | 單人 | 多人 |
    |---|---|---|
    | 搬起銅礦，再點清理汙漬／升級武器 | 3／3、3／3 | 3／3、3／3 |
    | 抱著發電機換搬銅礦，再點清理汙漬 | 3／3 | 3／3 |
    | 抱著發電機雙擊銅礦，不等搬完就點清理汙漬（原版會先清佇列，銅礦留在地上） | 3／3 | 3／3 |
    | 抱著發電機雙擊銅礦，不等搬完就點升級武器（中間換拿了別的重物，照原版不動：升級取消，要再點一次） | 0／3 | 0／3 |
  - 沒測：分割畫面、手把、兩個玩家搶同一件東西、真人屍體（42.23 是用拖的，不拿在手上）。
- 退場：官方讓 `ISInventoryPaneContextMenu.equipWeapon` 在同一件重物已經排了放下時不再排。

### Log

都在玩家的 `console.txt`，每次開遊戲各最多一行，前面都有 `[MinidoracatFixes] MDFX_EquipDropOnce`。

- `: the heavy item in hand was already queued to be dropped, so it is not dropped twice. …`：第一次拿掉重複的放下，屬於正常。
- ` is turned off by MDFX_EquipDropOnce_off.txt. …`：玩家放了停用檔。
- ` NOT installed: could not check for …`：看不出有沒有停用檔，照原版。
- ` NOT installed: vanilla equipWeapon or ISTimedActionQueue shape changed. …`：要回頭對版。
- ` turned itself off after an error: …`：出錯停用，照原版，要回頭查。

---

## MDFX_ModOptionsPersist — 原版 MOD 設定存檔把別的 MOD 的設定黏成一行、或整檔清空

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_ModOptionsPersist.lua` |
| 影響版本 | Build 42.21.0 至 42.23.0；42.23 變更檔案入口，兩個原版缺陷仍在（本 MOD 42.23.0-0.29.1 起只支援 42.23.0 以上） |
| 端 | 純客戶端（選項檔在每位玩家自己的 `Zomboid/Lua/ModOptions.ini`；dedicated server 對 `client/` 只算 checksum） |
| 狀態 | **現役**（42.21.0-0.12.0 起；備份補回整個不見的 MOD 42.21.0-0.15.1 起；備份壞掉時另存並重建 42.23.0-0.31.1 起） |
| 官方回報 | [#103593](https://theindiestone.com/forums/topic/103593-x/)（2026-12-01 開串） |

### 症狀

MOD 的設定（ESC → 選項 → MOD）重開遊戲就回到預設，而且只發生在某些 MOD 上；或整份 MOD 設定一次全部消失。
`ModOptions.ini` 裡可以看到一行裡黏著幾十筆 `<型別>|<modid>|<optid>|<值>`（作者本機 2026-10-02 實例：一行 48 筆，
AutoDrive 全部 19 個選項、CleanUI、Economy、NoticeBoard、MirageWardrobeZoom）。不會有任何錯誤訊息。

觸發條件：主選單與存檔啟用的 MOD 不同（每個存檔各自選 MOD），在當下沒載入某些 MOD 的狀態下按了選項的套用／確定；
或主選單根本沒有任何 MOD 建選項時按了套用。多人玩家最常見後者：伺服器的 MOD 進服後才載入，主選單常常一個 MOD 都沒啟用。
2026-10-23 正式服玩家（Discord）回報「小地圖所有設定莫名變成預設、不是每次重登都會」，截圖的設定視窗八個分類開關全是預設值。

### 根因

所有 MOD 的選項存在同一個檔，一筆一行（`client/PZAPI/ModOptions.lua`）：

1. **load 收、save 不加換行**：load（`:292-333`）用 `readLine` 逐行讀，對不上已註冊選項的行原樣收進
   `PZAPI.ModOptions.OtherOptions`（`:330`）。`readLine` 已經去掉行尾，save（`:259-290`）寫已註冊選項時有補
   `"\r\n"`（`:282`），寫回 OtherOptions 卻是 `fileOutput:write(line)`（`:286-288`），全部黏成檔尾的一行。
2. **黏行只看第一筆**：下次 load 用 `luautils.split(line, "|")` 只取 `t[2]`／`t[3]`（`:304-305`）。第一筆屬於已註冊
   選項時整行走 if 分支、只套第一筆，其餘全部丟掉，而且這行不進 OtherOptions，下一次 save 就永久消失；第一筆不屬於
   已註冊選項時整行進 OtherOptions，裡面每一筆的值都套不到，而且之後的 save 會把更多行接上去。
3. **主選單沒有 MOD 選項時清空**：`MainOptions:create` 只在 `#PZAPI.ModOptions.Data ~= 0` 時建 MOD 頁並 load
   （`client/OptionScreens/MainOptions.lua:409-411` → `addModOptionsPanel` 的 `:2796`，42.22.2 是 `:2791`）；`apply` 在 `:3766`（42.22.2 是 `:3761`）無條件 save，
   寫出的只有空的 Data 與還是初始空表的 OtherOptions，`GameFile.MOD_OPTIONS:writer()`（`:260`）先截斷檔案。

離線照載原版檔重現（`scripts/test_modoptions_persist.lua` 的對照組）：黏行第一筆屬已註冊選項時那幾個值留在預設、save
後未載入 MOD 的那筆消失；第一筆屬未註冊選項時值套不到；主選單沒有 MOD 選項時 save 後檔案是空的。

### 修法

包裝 `PZAPI.ModOptions.load`／`save`，不取代原函式：

1. **load**：先呼叫原 load——原版解析、舊 combobox 行把索引寫進同 id 新選項 `.selected`（`:320`，MiniMap 的
   combobox→slider 遷移靠這個訊號）、其他 MOD 的包裝鏈都照舊。再直接讀檔找黏行：**不能只看 OtherOptions**，第一筆屬
   已註冊選項的黏行根本不進 OtherOptions。有黏行就把檔案改寫成一筆一行，經同一個原版入口讀回逐行比對
   （寫入失敗可能不報錯），相同才再呼叫一次原 load 把值套上。原版 load 不寫檔，第一次
   load 漏掉的值由第二次補回；寫入後若未通過比對，有原內容才嘗試逐行寫回（只差行尾）並再驗，不做第二次 load。
2. **save**：把 OtherOptions 暫時換成「每行補上 `\r\n`」的複本、呼叫原 save、再換回原表（`pcall` 保護，原 save 拋錯
   也先換回再原樣重拋）。不永久改 OtherOptions：EquipmentUI（3780682550）load 後會用 `string.find` 在裡面找自己的舊行移除。
3. **save 先於 load**：OtherOptions 還是原版檔案建立時那張表（原版 load 第一行就換新表，`:294`）＝這個 Lua 環境還沒
   load 過。這時先讀檔，把沒註冊的行（黏行先拆開）接在 OtherOptions 後面一起寫回：已註冊的跳過、完全相同的行去重。
   **不動已註冊選項在記憶體裡的值**——有 MOD 會程式設值後直接 save（例：MiniMap 的一次性遷移），整個 load 會把它蓋回舊值。
4. **備份補回**：`ModOptions_MDFX_backup.ini` 跟著 `ModOptions.ini` 走——每次 load 對完檔案、每次 load
   過之後的 save，設定有變才寫備份（空行和沒有分隔符的註解不抄；改寫前確認備份沒有變，寫完讀回比對）。load 時某個 MOD 在 `ModOptions.ini`
   裡一筆都沒有、備份裡有，就把備份裡它的每一筆接到檔尾（同上的寫入讀回比對），成功再 load 一次。**只補整個不見的 MOD**：
   檔案裡還有它任何一筆就以檔案為準，MOD 自己從 OtherOptions 移除的舊行（EquipmentUI）、改了型別的舊行（MiniMap 的
   combobox→slider，`.selected` 遷移訊號）不會復活。**這個 Lua 環境還沒 load 過的 save 不更新備份**（已註冊選項在記憶體裡
   可能還是預設值）；save 之後讀不到檔案、讀到空的也不更新。主選單沒有啟用本 MOD 時觸發 3 照樣發生，由下次有本 MOD 的 load
   補回——之前只能要求玩家在主選單也啟用本 MOD。
5. **備份壞掉時另存並重建**（使用者 2026-12-22 選定）：備份是空檔、或有任何一行認不得，就算壞檔。依序做：壞檔裡合法的行照第 4 點
   補回主檔缺的整個 MOD → 確認主檔載入完整 → 把壞檔內容逐行另存成同資料夾的 `ModOptions_MDFX_backup_damaged.ini` 並讀回比對 →
   從主檔重建備份。另存檔固定一個檔名、覆寫前一次；空檔沒有內容，不另存，也不蓋掉前一次另存的。另存沒有驗過就不重建。
   重建的來源只有主檔，不拿 42.22 舊位置的備份來合併。
   **照舊停手**（不補、不另存、不重建，下次再試）：讀取拋錯、兩次讀到不同內容、主檔沒確認載入完整、存檔寫到一半（行數不符，
   或最後一行和原版該寫的原文不同，`false` 斷成 `fal`、`1234` 斷成 `12` 都算）。
   主檔自己有一行認不得時，只有那一行不進備份，其他照常更新。備份的行格式合法、但該 MOD 已把那個選項改成別的型別時，
   只略過那一行，不算壞檔；舊選單（combobox）例外，照樣補回，MOD 靠它遷移成新型別。

**檔案位置**：遊戲共用的主檔是 `Zomboid/Lua/ModOptions.ini`，42.23 原版 `ModOptions.lua:260,296` 用 `GameFile.MOD_OPTIONS` 存取；
本補丁拆行、還原、驗寫、尚未 load 就 save、存後更新備份都只走這個入口，少了 `GameFile.MOD_OPTIONS` 或 `getModStorage` 就不安裝。
`mod_storage/` 內同名的 `ModOptions.ini` 不是遊戲主檔，不讀寫、不拿來合併。Fixes 備份用 `getModStorage()` 寫
`Zomboid/mod_storage/minidoracatfixesfor42/ModOptions_MDFX_backup.ini`；42.22 時代的 `Zomboid/Lua/ModOptions_MDFX_backup.ini`
在新檔不存在時由引擎回讀（`ModStorage.java:217-233`），
讀到不會搬檔；內容改變才整份寫入新位置並驗證，舊檔留作核對，不雙寫。新備份空白或有壞行時照修法第 5 點重建；讀不到或讀不準時不覆蓋、
下次再試。不要直接刪新檔逼它讀舊檔。本次執行剛從無到有建立、卻沒寫進內容的空備份，下次儲存時確認仍是空的就重試。

更新後的 Minidoracat UI 在補單一選項前，可選用已啟用的 Fixes 預先拆黏行與補回整個消失的 MOD，成功才重讀主檔。
這一步不呼叫原版 load、不變更記憶體選項，也不啟用存後備份；避免較舊的 UI 備份先蓋掉仍能從主檔救出的值。
若確定沒有 Fixes 備份，UI 仍可補單項；若備份存在卻讀不準，UI 就先不補，避免下一次讀取時誤以為該 MOD 的設定沒有消失。
備份確定壞掉時，這一步先把合法的行補回主檔，再讓 UI 用自己的備份補其餘的；另存與重建留給之後完整的 load。

**黏行切分規則**：每筆以 save 會寫的七種型別（`:264-281`：`textentry`／`tickbox`／`multipletickbox`／`slider`／
`combobox`／`colorpicker`／`keybind`）加 `|modid|optid|` 起頭，從左往右每次取最左邊的起頭——`multipletickbox` 的起頭
比它裡面的 `tickbox` 早，所以不會被切開。一行切出兩筆以上時，每筆的值都要是原版 save 寫得出來的形狀。若無法切分，首筆為
`textentry` 就當成一行自由文字，不讓它擋住其他選項的儲存；其他情形整檔不改
（印一行 `glued line N has an unrecognised record`）：tickbox `true`／`false`、slider／combobox／keybind 是數字
（含 Kahlua 的科學記號字串 `1.0E-4`）、multipletickbox 是一串「`true `／`false `」（結尾有空格）、colorpicker 四個數字
以空格分隔、textentry 不限。備份裡的複選清單若是空值，算壞行，不補進主檔，以免原版載入時讀取不存在的子選項。行首不是起頭的行原樣保留。

**正常存讀**：沒有黏行、沒有要補的 MOD 時 load 不改寫 `ModOptions.ini`（另讀主檔與備份，備份內容不同才寫備份）；
OtherOptions 是空的時 save 與原版位元組相同；有未註冊行時只差每行補上 `\r\n`（這就是修正）。OtherOptions 裡的空字串不傳給
原 save（原版寫空字串本來就沒有輸出）。玩家手動刪掉 `ModOptions.ini` 想重設時，設定會從備份回來
（使用者 2026-10-23 同意，見知識庫 `client.md`）。

**安裝時機**：本檔載入時就包好，早於第一次 load。原版 client 檔排在所有 MOD 之前執行（`LuaManager.java:1192-1193`），
`PZAPI.ModOptions` 一定已經存在；`MainOptions:create` 只從 MainScreen 的 `OnMainMenuEnter`／`OnGameStart` 處理器呼叫
（`MainScreen.lua:2178`、`:2180` → `instantiate` → `:694`），這些事件都在 `LuaManager.LoadDirBase` 之後才觸發
（`Core.java:3949` → `:3962-3963`；回主選單 `IngameState.java:1070` → `:1077`；開機 `GameWindow.java:993` 之後才進
`MainScreenState`，`:396` 觸發 `OnMainMenuEnter`）。每次 `LoadDirBase` 原版檔重建整張表，marker 隨之消失、本檔重新包裝；
同一張表上重複執行由 marker 擋下。形狀不符（`PZAPI.ModOptions`、`load`／`save`、`OtherOptions`／`Dict`、
`GameFile.MOD_OPTIONS` 的 `lines`／`writer`／`exists`、`getModStorage`）印一次 `NOT installed` 並放棄。不做 `OnGameBoot` 復查：會包裝 load／save 的已知 MOD
（EquipmentUI、ContextMenuCleanup 3780688809、AreaTasks 3793163745）都先呼叫原函式，前後順序都串得起來；整支取代而不呼叫原函式的 MOD 會讓本修正失效，
那種 MOD 本身就已經改掉原版存讀。MOD 依 `Mods=` 順序載入（`LuaManager.java:1151-1193`）：比本 MOD 先載入、在檔案載入時就
自己 load 的 MOD，那一次是原版 load、讀到還沒補回的檔案，補回發生在之後第一次經過本補丁的 load。正式服 2026-10-20 的
`Mods=` 裡本 MOD 排第 79／142 項：在檔案載入時就 load 的 VehicleManager（136）、PackThrow（140）排在後面，補回就發生在
它們那一次 load；排在前面又自己 load 的 CleanUI、Neat_Crafting、Neat_Building、CleanHotBar（5–9）都在 `OnGameBoot` 才註冊與
load，那時本 MOD 已裝好。

診斷（一 session 一次，前綴 `[MinidoracatFixes] MDFX_ModOptionsPersist`）：`split N glued records into one per line`、
`restored N records of M mod(s) missing from ModOptions.ini (backup ModOptions_MDFX_backup.ini)`、
`glued line N has an unrecognised record; file left unchanged`、`rewrite not verified`（區分 `previous lines verified` 與 `no verified rollback`）、
`damaged backup saved as Zomboid/mod_storage/minidoracatfixesfor42/ModOptions_MDFX_backup_damaged.ini; starting a new backup from ModOptions.ini`
（空檔印 `backup was empty; starting a new backup from ModOptions.ini`）、`backup could not be read reliably; not restoring or replacing it`、
`unrecognised option in ModOptions.ini left out of the backup`。
讀修主檔失敗或無法準備未註冊的行時停止儲存，不讓原版截斷檔案；重讀成功後才恢復。更新備份失敗不影響已修好主檔的再次載入。
原版 load 本身若少讀了檔尾的未註冊行，會再經原包裝鏈載入一次。第一次就不見、重載後仍不見的行若屬於已載入 MOD 的舊選項
（例如 EquipmentUI 遷移後刪掉自己的 `EQUIPMENT_UI_SCALE_INDEX`），當成那個 MOD 自己刪的、照常允許儲存（第一次讀得到、重載才不見的照樣算漏讀）；
否則它剛好是最後一筆未登記行時，每次 load 都會判成漏讀而永遠不准存。整個 MOD 都沒登記的行仍不見時不更新備份，也不允許儲存；
不把其他 MOD 已經遷移移除的行直接塞回記憶體。此時請保留檔案、確認能完整讀取後重開，不能只反覆按套用。

### 已知限制

- **壞掉的那幾行救不回**：重建只保住主檔現有的設定和壞檔裡還合法的行。備份是空檔、主檔又同時被清空時，那一次仍會回到預設
  （有接 UI 備份的 MOD 除外），之後照常備份；這時 42.22 的舊備份也不會自動拿來用。
- **正在改寫主檔的那一刻當機**：拆行或補回要整份改寫主檔，writer 一開檔就截斷。剛好在那一刻當機，備份裡沒有、只有主檔才有的設定會不見
  （原版每次存檔也有同樣的風險）。主檔寫完並讀回驗證之後，另存壞檔與重建備份都不再碰主檔。
- **原版讀不了的複選行不處理**：主檔有一行空的複選清單，或那個 MOD 已把複選改成別的型別，而且 MOD 正在載入時，原版 load 會先拋錯
  （`ModOptions.lua:305-308`），整個 load 中斷。補回時 MOD 還沒載入就看不出型別已經改了，補回的舊複選行也會這樣，和主檔沒被清空時的結果相同。
- **備份讀不準的那一場若存過設定，以那次存的為準**：那一場不補回，被清空的 MOD 停在預設值；這時存檔就會把預設值寫進主檔，
  下次進遊戲備份也跟著更新。沒有存檔的話，下次讀得到就照常補回。
- **重開之後看不出上一次存檔有沒有寫完**：存檔寫到一半又直接關掉遊戲時，下次以主檔為準。斷掉的值已不合法（`fal`）就不進備份；
  剛好還合法（`1234` 只剩 `12`）就照那個值載入，備份也跟著更新。
- **沒有備份時救不回**：備份在更新到有備份的版本後，第一次經過本補丁的 load 才建立；在那之前被原版清空、或黏行第一筆屬已註冊
  選項而被原版丟掉後又存過一次的那些筆，檔案與備份裡都沒有了。
- **只補整個不見的 MOD**：清空後先進了沒有本 MOD、但有那個 MOD 的存檔或伺服器，又在那裡存過設定，那個 MOD 就以那次存的值為準
  （通常是預設值），備份補不回。被截斷在某個 MOD 中間的檔案，那個 MOD 缺的行也不補。
- **主選單沒有啟用本 MOD 時，主選單的套用照樣清空檔案**，由下次有本 MOD 的 load 補回；多人遊戲進服後只載伺服器 `Mods=` 的 MOD，
  伺服器沒裝本 MOD 時遊戲內不生效、也不補回。家族 MOD 接上 UI 框架 rev 23 的 `UI.ModOptionsBackup` 後，各自從
  UI 的私有備份逐筆補回，不靠本 MOD。
- **全部重設**：退出遊戲，另存並移走主檔與上述兩處 Fixes 備份。有使用 UI 時也移走 `Zomboid/Lua/MinidoracatUI/`
  和 `Zomboid/mod_storage/minidoracatuifor42/MinidoracatUI/` 下的 `ModOptions_*.ini`，不移動其他資料。
- **讀取限制**：42.23 `GameFile.java:42-57` 遇到 I/O 例外會記錄後回傳已讀部分。合法的前幾行或空結果可能無法與完整檔案區分；
  兩次讀取不一致就停止，但若兩次都只讀到一樣的部分，仍無法分辨。原版 save 後若行數或最後一行不符就不更新備份；只在確定本次少寫、
  主檔逐行等於備份開頭且再次讀取沒變時才補回。看到讀寫錯誤應先退出並另存主檔和兩處備份，不要反覆套用。
- **比本 MOD 先載入、在檔案載入時就 load 並把值記進變數的 MOD**：補回的那一場仍照預設，下次進遊戲才跟上（選項值本身已補回）。
  家族的 VehicleManager（`showButton`）、PackThrow（`showDock`）是這種寫法；正式服它們排在本 MOD 之後、不受影響。這兩個 MOD 的下一版
  在自己的 load 前用 UI 框架 rev 23 補回，之後排在本 MOD 前面也照常。
- **已載入 MOD 的舊選項連續兩次漏讀**：只在原版兩次讀主檔都剛好漏掉同一筆、本補丁自己的兩次讀取卻完整時發生，
  這一筆會被當成 MOD 自己遷移刪掉，存檔後不見；這個 MOD 已不再登記這個選項。
- **在 42.23 先用過 0.29.0 再升級**：0.29.0 在 42.23 會把主檔讀寫分到 `mod_storage/minidoracatfixesfor42/ModOptions.ini`
  這份同名私檔（引擎把舊 API 改導到 MOD 私有儲存），本版不讀也不刪它。若 0.29.0 當時已在新位置寫過備份，那份是私檔的
  內容、可能比主檔舊；主檔還在時只用來補整個不見的 MOD，第一次成功 load 後就換成主檔的內容。
- textentry 的值若剛好含「型別`|x|y|`合法值」形狀的字串，會被當成黏行切開（實務上沒見過）。
- save 期間內層包裝若改動 OtherOptions，改動會隨換回原表而丟失（已知 MOD 都沒有這樣做）。

### 驗證

`lua scripts/test_modoptions_persist.lua`（`PZ_HOME` 指向對應遊戲目錄）照載原版 `client/PZAPI/ModOptions.lua` 與 `shared/luautils.lua`，
記憶體檔案系統照 42.23 的 `GameFile`（`lines`／`writer`／`exists`）與 `ModStorage`（`exists`、`reader` 都經 `existingFile`
先找現行根、再找舊根 `Zomboid/Lua/`；`writer` 只寫現行根），舊 API 照 `LuaManager.java:6010-6013`、`:6700-6704` 改導到私有儲存
（副檔名白名單、`FileOutputStream` 一開就截斷、`BufferedReader.readLine` 三種行尾）。涵蓋：黏行第一筆屬已註冊／未註冊兩種（含七種型別、科學記號、multipletickbox 結尾空格；值套上、檔案一筆一行、
下次 save 一筆一行、換場次值仍在；各有原版對照組）、save 先於 load（沒有 MOD 選項時不清空且可重入；有選項時寫記憶體裡的值、
檔案舊值不重複寫回、相同行去重）、無黏行（load 不改寫檔案；只有已註冊行時與原版位元組相同；有未註冊行時只差 `\r\n`）、EquipmentUI 的
load 包裝照抄、在本補丁內層／外層 × 舊行獨立／黏住／在檔尾六種組合都找到並移除舊行且照常儲存、combobox→slider `.selected` 訊號（獨立行與黏行）、
切不出合法筆數不改檔、寫入被靜默丟掉時寫回原內容且不做第二次 load、修補讀檔拋錯與準備 OtherOptions 拋錯都保留原檔、原 save
拋錯照樣外洩且 OtherOptions 換回、形狀不符 `NOT installed`、重複載入不疊包裝；另把原版 `:287` 改成補換行模擬官方先修一半，
驗證未註冊行之後只多一個空行、連存三次不會越存越多。備份：第一次 load 就建立且不改寫檔案、load 過的 save 讓備份跟上、原版
清空（對照組）後下次 load 補回三個值與每一筆並印一行診斷、檔案裡還有 AutoDrive 時只補整個不見的兩個 MOD 且備份跟上、改了型別的
舊行不復活、load 前的 save 不更新備份、save 後讀不到檔案或讀檔拋錯都不洗掉備份（後者 save 不外洩）、備份寫入被丟時寫回上一份。
壞備份：空檔與五種壞行都另存、重建，之後主檔清空救得回最新值；主檔同時清空時先補回合法的行；主檔有壞行、選項換了型別各自只略過
那一行；讀取拋錯、兩次讀到不同內容（含第一次剛好停在完整一行）、主檔沒載完整、存檔短寫（尾行是未註冊行或七種已註冊型別，含斷掉的值仍合法）都不動；另存失敗就不重建、
重建失敗寫回壞檔原文；五種起始狀態在每次開檔截斷與每次寫完的當下當機重開，主檔都不變少、備份都重建（已知限制的「改寫主檔那一刻」除外）；
UI 預修在壞檔、空檔、讀不準時的回傳。

**mutation 驗證**（`lua scripts/test_modoptions_persist.lua --mutants`）：檢查拆行、只補整個 MOD、讀寫失敗保全、預修復、
首次還原與 save 後更新，另測同名私檔反值、只有舊根、兩根相反、現根空白或損毀、改值後兩次重新載入。

實機 E2E（`fixes-e2e` 的 `modoptions-sp`，2026-10-02，42.21.0）：

| 場次 | 結果 |
|------|------|
| `glued`（＋AutoDrive，兩次冷啟動） | 本輪 `ModOptions.ini` 換成三行 fixture：AutoDrive 三個非預設值一半藏在未載入 MOD 那筆後面、一半黏在它前面。主選單一開就印 `split 5 glued records into one per line`；進場 VoiceEnabled=false／VoiceLanguage=3／UTurnMode=2 都套上、檔案 6 行沒有黏行，save 後 106 行一筆一行、未載入 MOD 的兩筆各一行；結束到桌面再開，三個值與兩筆都還在、沒有再印 split。12＋12 個 CHECK，零例外。2026-10-23 加備份後重跑：同樣通過，兩次 save 後檔案與備份都是 132 行（選項比 10-02 多），18＋18 個 CHECK，零例外 |
| `noopts`（只有本 MOD） | 沒有任何 MOD 建選項（`Data` 為空、原版不 load，檔案仍有兩行黏行），呼叫套用時同一個 save：3 行變 6 行一筆一行、六筆各一行。9 個 CHECK，零例外。2026-10-23 加備份後重跑：同樣 6 行，且沒有寫出備份（還沒 load 過），10 個 CHECK |
| `noopts-control`（2026-10-23，本 MOD 從本輪刪掉） | 原版對照：同一個 fixture、同一個 save，`ModOptions.ini` 從 3 行變成 0 行——玩家在主選單按套用的清空，實機重現。3 個 CHECK |
| `wiped-control`（2026-10-23，＋MiniMap，本 MOD 從本輪刪掉） | `ModOptions.ini` 截成 0 byte、備份放 MiniMap 殭屍／動物／載具開著的 6 筆＋未載入 MOD 2 筆：原版不讀備份，三個圖層都是預設的關、檔案仍 0 行；設定視窗截圖三個開關都是關。10 個 CHECK |
| `wiped`（2026-10-23，＋MiniMap） | 同一個 fixture：主選單（`f:0`）印 `restored 8 records of 2 mod(s) missing from ModOptions.ini`，進場三個圖層都是開、檔案 8 行一筆一行、備份 8 行；設定視窗截圖三個開關都是開。20 個 CHECK，零例外 |
| `wiped`（2026-10-23，多人，＋MiniMap） | 同一個 fixture。客戶端主選單只啟用測試探針——本 MOD 與 MiniMap 都要連上伺服器才載入，和玩家主選單沒啟用 MOD 的情況相同。連線後載入本 MOD、印 `restored 8 records of 2 mod(s) missing from ModOptions.ini`，進場三個圖層都是開、檔案與備份各 8 行；設定視窗截圖三個開關都是開。20 個 CHECK；客戶端例外只有測試探針缺 `AnimSets`／`actiongroups` 目錄的 `AdvancedAnimator` 17 個（每輪多人 E2E 都有） |

壞備份（2026-12-22，42.23.0；UI `b7b75b9`、MiniMap `1232de2`）。每輪同一份起始檔：主檔只剩 2 行（1 行是未載入 MOD 的設定、1 行認不得），
備份 9 行（MiniMap 6 筆、未載入 MOD 2 筆、壞行 `tickbox|BrokenE2E|z|fals`）：

| 場次 | 結果 |
|------|------|
| `badbackup-old`（單人，舊版 `531d399`） | 印 `empty, unreadable or invalid backup`，不補回：殭屍／動物／載具三個圖層都是預設的關，存檔後備份仍是那 9 行壞檔。6 個 CHECK |
| `badbackup`（單人，三次冷啟動） | 第一次補回 8 筆、壞檔另存（與起始備份 sha256 相同）、重建，三個圖層都開；關掉小地圖的載具標記（`VehicleDots`）後存檔，主檔 143 行、備份 142 行（只少認不得的那行）。把主檔清成 0 byte 再開：補回 142 筆，讀回 `VehicleDots` 仍是關、另外兩個仍是開。第三次沒有任何修復訊息，主檔、備份與第二次相同。每次 9 個 CHECK，零例外 |
| `badbackup`（多人客戶端，一次） | 連上伺服器後同樣補回 8 筆、另存、重建，三個圖層都開，主檔 143 行、備份 142 行。9 個 CHECK；4 個例外都是測試探針沒有動畫資料夾 |

### 可退場條件

官方把 `ModOptions.lua:287` 改成寫入時補換行，**且**主選單沒有 MOD 選項時不再以空內容覆寫（先 load 或不 save）。只修前者
擋不住清空；`check_vanilla_alignment.py` 對補換行的寫法有 exithint。官方補了換行而本補丁還沒退場時，未註冊行之後各多一個空行
（本補丁補一次、原版再補一次），空行不再傳給 save，所以不會越存越多。退場後 `ModOptions_MDFX_backup.ini` 留在玩家資料夾、
不再更新，原版不讀它。

---

## MDFX_HutchNullSlotGuard — 多人客戶端卸載雞舍時，格位裡的 null 讓遊戲崩潰斷線

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_HutchNullSlotGuard.lua` |
| 影響版本 | Build 42.21.0（爆點的迴圈是 42.21 新增；寫入 null 的同步路徑 42.20.4 就有） |
| 端 | client：只在 MP 客戶端（`isClient()` 為真才登記雞舍）。單人與專用伺服器不經過寫入 null 的兩條同步路徑 |
| 類型 | 原版留下的**壞資料**（`animalInside` 的 null 值），在原版讀到之前清掉；不包裝任何原版函式 |
| 狀態 | **現役**（42.21.0-0.13.0 起） |

### 症狀（玩家 log）

- 玩家回報「一進某個鎮就彈飛」「報錯被踢回主選單」，重新連線可以進去。兩位玩家、兩天的 `console.txt` 是同一個堆疊，
  只差捲動方向；一位進遊戲約 6 秒、往東移動時，另一位玩了約 55 分鐘、往北移動時。兩人都沒有裝任何 Java 修補。

  ```
  ERROR: General ... IngameState.updateInternal> Exception thrown
    java.lang.NullPointerException: Cannot invoke "zombie.characters.animals.IsoAnimal.removeFromUpdateLists()"
    because "animal" is null at IsoHutch.removeFromWorld(IsoHutch.java:1095).
      ... IsoObject.removeFromWorldToMeta ← IsoChunk.removeFromWorld ← IsoChunkMap.Right（另一位是 Up）← ProcessChunkPos
  LOG  : Lua ... removing all player data
  LOG  : General ... STATE: exit zombie.gameStates.IngameState
  ```

### 根因（行號為 42.21.0 反編譯快照）

1. **爆點**：`IsoHutch.removeFromWorld`（`:983-990`）在 `HutchManager.remove` 之後新增一個迴圈，對 `animalInside.values()`
   的每個值呼叫 `IsoAnimal.removeFromUpdateLists()`，沒有 null 檢查。42.20.4 的 `removeFromWorld` 到 `HutchManager.remove`
   就結束；`removeFromUpdateLists` 本身也是 42.21 新增的方法。
2. **成因**：多人客戶端自己的動物同步把 null 寫進 `animalInside`，從不 remove 那個 key：
   - `NetworkPlayerAI.parse(AnimalPacket)`（`:361-396`）：雞舍裡的動物，若客戶端記的 `hutchPosition` 不是 -1，先
     `put(舊格, null)`，再依封包放進新格或巢箱。進巢箱（封包 `hutchPosition` -1）時舊格留著 null，而且這個分支不重設
     `hutchPosition`；換格時舊格也留著 null。母雞進巢箱下蛋就會發生。
   - `AnimalUpdatePacket.parse`（`:192-195`）：回應客戶端的動物請求時先 `put(封包的格, null)`，再呼叫
     `addAnimalInside(animal, false)` 並丟掉回傳值；加入失敗或重骰到別格時同樣留下 null。
   其他讀者都用 `get()`，null 等於空格，所以這些 null 在 42.20.4 沒有後果。
3. **觸發**：`IsoChunkMap.Left`／`Right`／`Up`／`Down`（越過 chunk 邊界時移除最遠的一欄或一列）與 `Unload`（一次移動
   `chunkGridWidth` 個 chunk 以上，例如傳送）都走 `IsoChunk.removeFromWorld` → 每個物件 `removeFromWorldToMeta`
   （`IsoChunk.java:3248-3251`），全都在 `ProcessChunkPos` 裡、`IngameState.updateInternal` 的 catch 之內；原版在那裡存檔後
   `doDisconnect("crash")`（`IngameState.java:1582-1620`）。
4. **巢箱母雞會一再寫回 null**：`removeFromWorld` 只對 `animalInside` 的值 `removeFromUpdateLists`，巢箱裡的母雞留在客戶端的
   `AnimalInstanceManager`，`hutchPosition` 也還是舊值；雞舍重新載入後，她的下一則更新又對舊格 put null（E2E 實測）。

### 修法

- **只登記雞舍，不掃格子**：`MapObjects.OnLoadWithSprite` 登記 `HutchDefinitions` 的全部圖塊（主格、附屬格、開門、蛋門），
  Java 依圖塊名分派，只有雞舍圖塊會呼叫到 Lua（`MapObjects.java:184-218`，客戶端載入 chunk 也分派，`IsoChunk.java:3829`）；
  建造中新增的雞舍走 `OnObjectAdded`（`AddItemToMapPacket.java:94`）。登記主雞舍，以及主雞舍格上第一個 IsoHutch——
  封包用 `IsoHutch.getHutch(x, y, z)` 解析雞舍，取的是那一格的第一個（`IsoGridSquare.java:11235-11240`）。
  `isClient()` 為假時不登記；第一座雞舍登記後才掛 `OnTick`。
- **每幀每座雞舍一次 `containsValue(nil)`**；為真時才取 key 清單（`ArrayList:addAll(keySet())`），以 `getAnimal(k)` 找出 null 格。
- **怎麼刪**：Integer key 經過 Lua 一律變成 double（`KahluaNumberConverter.java:103-116`），`HashMap.remove(Object)` 拿 double
  對不到 Integer key；`values()`／`keySet()` 回傳的集合也沒有暴露給 Lua，呼叫不到 `remove`（E2E probe 實測）。所以把 key 寫進
  一隻暫用母雞的 `hutchPosition`，呼叫原版 `IsoHutch.removeAnimal`（`:538-544`）——它以 int 自動裝箱 remove，尾端的
  `sendAnimalUpdate` 只在伺服器送封包（`:685-696`），客戶端呼叫不送任何東西。暫用母雞在 (0,0,0) 建立、不進世界、整個 session 共用一隻，
  呼叫後 `hutch`／`hutchPosition` 回到 nil／-1。
- **不動的**：null 格裡有屍體時不清（`removeAnimal` 會一併拿掉屍體），印一行診斷；清不掉的 null（有屍體，或別的 MOD 以 Lua
  數字 put 進來、不是 Integer 的 key）冷卻 `QUIET` 幀再看，不每幀重跑。移除數以 `size()` 前後差計。
- **放掉**：每 `PRUNE_EVERY` 幀放掉 chunk 已卸載（格子的 chunk 是 null，`IsoChunk.java:3260`）或已移除的雞舍。
- 自己出錯：`pcall` 包住，印一行 `disabled for this session` 後本次開機停用。

### 與原版的差異

拿掉 null 格後，`animalInside.size()` 只算真的動物。原版雞舍選單判斷「已滿」（`ISHutchMenu.lua:57`）與畜牧區介面的動物數
（`ISDesignationAnimalZoneUI.lua:286`）都用 `size()`，原版會把 null 格算進去，本修復之後不會。這是本修復唯一看得到的差異，使用者 2026-10-03 同意（等於順帶修正「沒滿卻顯示已滿」）。

### 效能（實機量測）

多人客戶端（42.21.0，E2E `hutch-null --define mode=bench`）：伺服器另外蓋 9 座雞舍，客戶端登記到 11 座後（情境的 10 座，另一座推定是起點附近原本就有的雞舍：進場時就登記到 2 座，主雞舍格上只有情境的那一座），
在遊戲裡直接呼叫補丁的每幀函式，以 `getTimestampMs` 量 2 萬–10 萬次取平均、扣掉空迴圈。GameProfiler 在不帶 `-debug` 的 MP 客戶端不會啟用
（`DebugFileWatcher` 的條件是 `Core.debug || !GameClient.client`），span 也只到 `Lua - OnTick` 這一層，分不出單一 callback 的次微秒成本，
所以比照 `MDFX_StaleRoomGuard` 用放大量測。非獨佔（同一台機器有其他 PZ 程序），數字偏保守。

| 項目 | 成本 |
|------|------|
| `containsValue(null)`（4 隻雞的雞舍） | 0.135／0.150 µs（兩輪） |
| 每幀固定成本：11 座雞舍 | 2.46／3.20 µs（每座 0.22／0.29 µs） |
| 附近沒有雞舍、單人、專用伺服器 | 0（不掛 `OnTick`） |

60 FPS 一幀 16,700 µs：11 座雞舍約 0.02%。清除只在出現 null 時跑一次（取一次 key 清單、最多 20 次 `getAnimal`／`removeAnimal`），
頻率是每隻母雞每次進巢箱或換格一次。

### 已知限制

- 每幀的順序是 `GameClient.update`（處理封包＝寫進 null）→ `IngameState.updateInternal`（`ProcessChunkPos`＝卸載）→ `OnTick`
  （`GameWindow.java:284-363`）。同一幀內剛寫進 null、又剛好卸載那座雞舍時，仍走原版崩潰路徑。
- null 格裡同時有屍體時不清（見上）。

### 驗證

`lua scripts/test_hutch_null_slot_guard.lua` — 50 項，全綠。假引擎照每一幀的順序（封包寫入 null → 卸載走過 `values()` → OnTick）跑，
假 `HashMap` 照 Kahlua 規則對 Lua 傳入的 key 一律查不到、只有 `removeAnimal` 刪得掉：母雞進巢箱、換格、兩座雞舍三個 null 都在卸載前清掉
且活雞、巢箱、屍體不動（同流程不載補丁的對照組崩潰）；有屍體與刪不掉的 null 只冷卻；10 座雞舍每幀恰 10 次 `containsValue`、沒有 null 時
不取 key；單人不登記也不掛 OnTick；新蓋雞舍（`OnObjectAdded`）、蛋門圖塊、主雞舍格上第一個是附屬格；卸載後放掉且可被回收；
自身錯誤只印一次並停用；形狀不符不安裝。

**mutation 驗證**（`--mutants`，14 個全部抓到）：直接 `HashMap.remove`、不檢查屍體、拿掉 `containsValue` 快速路徑、沒有冷卻、
不看 `size()` 差就當成移除、不登記 `OnObjectAdded`、只登記 baseSprite、不放掉卸載的雞舍、拿掉 pcall、單人也登記、
不追主雞舍格上的第一個、附屬格也登記、暫用母雞每次重建、載入時就掛 OnTick。

實機 E2E（`fixes-e2e` skill 的 `hutch-null`，MP）：伺服器在 Muldraugh 主街旁蓋一座雞舍、放 4 隻母雞，客戶端看到 4 隻後，
伺服器讓 0 號格的母雞進巢箱（`null=nest`）或換到 10 號格（`null=move`），客戶端再往東離開（`path=scroll`：40／80／120 格三段傳送，
chunk 地圖逐格捲動；`path=jump`：一次 400 格）。

| 場次 | 結果 |
|------|------|
| 對照組 `nest`＋`scroll`（修正檔從本輪拿掉） | 進巢箱 205 ms 後客戶端出現 null（`size=4 live=3 nest=1`）；第二段傳送時 `IsoChunkMap.Right` → `IsoHutch.removeFromWorld` NPE → `removing all player data` → 回主選單，堆疊與玩家 log 相同；伺服器連線紀錄是客戶端送出的 `disconnection-notification` |
| 對照組 `move`＋`jump` | 換格後客戶端 `size=5`（舊格 null）；傳送當下 `IsoChunkMap.Unload` → 同一個 NPE → 回主選單 |
| probe（原版，情境自己清） | `keySet` 取到的 key 是 Lua number；`getAnimal(k)` 找得到 null 格；暫用母雞 `removeAnimal` 拿掉恰一個 key、活雞與巢箱不動、暫用母雞回到 -1；`values():remove(nil)` 丟 `attempted index: remove of non-table`。離開不崩潰；回來後新雞舍又有 null（巢箱母雞寫回） |
| 修正組 `nest`＋`scroll` | 修正在 null 出現後約 100 ms 內清掉（`removed=1`），三段傳送不崩潰，回來 4 隻都在 |
| 修正組 `move`＋`jump`（bench） | 同上；離開後放掉兩座雞舍（`tracked=0`），回來重新登記 |
| 修正組 `nest`＋`scroll`（bench，最終版） | 同上；回來後巢箱母雞又寫回一個 null，修正再清一次（`removed=2`） |

各輪 `SERVER STARTED` 之後除了開機固定雜訊（`AdvancedAnimator`）與 probe 刻意觸發的那一個 `pcall`，客戶端與伺服器都沒有例外。

`python scripts/check_vanilla_alignment.py` 以 `javap` 比對：爆點（`removeFromWorld` 的 `checkcast IsoAnimal` → `removeFromUpdateLists` 中間沒有
null 檢查，有 exithint）、兩個成因（`NetworkPlayerAI.parse` 的 `aconst_null`→`HashMap.put`、`AnimalUpdatePacket.parse` 的 put null 後
`addAnimalInside(..., false)` 的回傳被 pop）、依賴（`removeAnimal` 以 `Integer.valueOf(getHutchPosition())` remove、`sendAnimalUpdate`
只在伺服器、`getAnimalInside`／`getAnimal(Integer)`／`getDeadBody(Integer)`／`isSlave`、`MapObjects.OnLoadWithSprite(KahluaTable, …)`、
`IsoChunk` 分派 `MapObjects.loadGridSquare`、`AddItemToMapPacket` 觸發 `OnObjectAdded`、`IsoGridSquare.getHutch`）與 `HutchDefinitions.lua` 的圖塊欄位。

### 42.22 對版

- **崩潰路徑官方已修**：42.22.2 `IsoHutch.removeFromWorld`（`IsoHutch.java:1016-1025`）與 `releaseAllAnimals`（`:1036-1044`）
  先判 null 才用；官方 QA 在論壇也說雞舍崩潰在 42.22 已修（topic 102995「Chicken Hutch Crash」）。`check_vanilla_alignment.py`
  改登記成 retired 指紋（官方判 null 還在）。
- **成因還在**：客戶端仍寫入 null 格（`NetworkPlayerAI.java:392`、`AnimalUpdatePacket.java:197`）。原版雞舍選單「已滿」
  （`ISHutchMenu.lua:57`）與畜牧區動物數（`ISDesignationAnimalZoneUI.lua:286`）照樣把 null 格算進去，本修復照樣把 null 清掉。
- **保留**（使用者 2026-11-10 裁定）：照原本「兩者擇一」的退場條件已可移出，但移出後「沒滿卻顯示已滿」會回來（2026-10-03 使用者同意的差異）。
  本修復在 42.22 的作用只剩這一項；退場條件改成下方寫的那一條。

### 可退場條件

官方讓客戶端兩條同步路徑（`NetworkPlayerAI.parse(AnimalPacket)`、`AnimalUpdatePacket.parse`）改成 remove 舊格、不再 put null。
`IsoHutch.removeFromWorld` 略過 null（42.22 已達成）只解決崩潰，不算退場條件：null 格還在，「已滿」判斷與畜牧區動物數照樣多算。
官方修好後，已載入的雞舍裡還有 null，要等玩家重新載入那一帶才消失。`check_vanilla_alignment.py` 登記了兩條寫入路徑的指紋，轉 CHANGED 時回頭看。

---

## MDFX_GosDuplicateNewGuard — 登入那幾秒內伺服器新增的全域物件，進遊戲時每個各跳兩條錯誤

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_GosDuplicateNewGuard.lua` |
| 影響版本 | Build 42.21.0 實測；相關 Java 類別（`GlobalObjectSystem`、`CGlobalObjectSystem`、`CGlobalObjects`、`SGlobalObjectNetwork`、`ConnectionDetails`、`GlobalObjectsPacket`）與 42.20.4 反編譯快照逐位元組相同 |
| 端 | client＋單人（dedicated server 不執行）；登入的時間差只在多人 |
| 類型 | 原版**同步時序缺口**：連線清單與延後的新增封包重複；包裝 `CGlobalObjectSystem.newLuaObjectAt`，同座標已有物件就沿用 |
| 狀態 | **現役**（42.21.0-0.14.0 起） |

### 症狀（玩家 log＋正式服唯讀調查）

- 玩家在 Discord 問「你們這裡有一直彈 error 嗎？」，附 Error Magnifier 截圖（9 項，合併自 60 條）。`console.txt` 在
  `Waiting for player-connect response from server` → `Processing delayed packets...` 之後連續 30 組，每組一個 Java 例外加一個 Lua 錯誤：

  ```
  ERROR: General ... Lua(Vanilla).newLuaObjectAt> Exception thrown
    java.lang.IllegalStateException: already an object at <x>,<y>,0 at GlobalObjectSystem.newObject(GlobalObjectSystem.java:40).
      ... CGlobalObjectSystem.receiveNewLuaObjectAt ← CGlobalObjectNetwork.receive ← GlobalObjectsPacket.parse ← GameClient.update ← IngameState.enter
  attempted index: getModData of non-table: null
    Lua(Vanilla).new(CGlobalObject.lua:16) ← Lua(Vanilla).new(CPlantGlobalObject.lua:6)
  ```

  30 個座標各一次，是相鄰 3 個 chunk 裡的一塊農田；之後整段遊玩沒有再出現。
- 伺服器（唯讀）：這條連線的 `Connection add`（user log）到送出 `connection-details` 相隔 1.9 秒（Steam 登入驗證）。這段時間另一位
  玩家開自動駕駛從那塊農田北邊約 75 格經過，伺服器載入那一帶；存檔裡這 30 株是 29 株 destroyed（踩爛 sprite）＋1 株 dead。原版不替
  踩爛 sprite 註冊 OnLoad，區域載入時替它們重新登記並廣播新增的只有 `MDFX_FarmingGosPrune` 的重建。登入的玩家本人在約 4,000 格外進場。

### 根因（行號為 42.21.0 原版 Lua 與反編譯快照）

1. **兩條同步路徑沒對齊**：
   - 整份清單在登入被接受時才打包進 ConnectionDetails（`GameServer.receiveClientConnect` → `RequestDataPacket.sendConnectingDetails`，
     `GameServer.java:2718-2719`；`ConnectionDetails.java:38` → `SGlobalObjects.saveInitialStateForClient`，`SGlobalObjects.java:103-135`），
     客戶端載入世界時照它建物件（`CGlobalObjects.registerSystem`，`CGlobalObjects.java:28-68`；`GameLoadingState.java:313-314`）。
   - 新增／移除／更新封包由 `SGlobalObjectNetwork.sendPacket`（`SGlobalObjectNetwork.java:39-61`）廣播給 `udpEngine.connections` 的每一條，
     不看連線狀態；連線在 RakNet 接上後就加進這張表（`GameServer$DelayedConnection.connect`，`GameServer.java:4427-4436`），比清單早一段登入驗證。
2. **客戶端延後處理**：`GlobalObjectsPacket` 的 `handlingType = 3` 沒有載入中處理（`PacketTypes.java:809-811`），載入期間收到的全部放進
   `LoadingMainLoopNetData`（`GameClient.java:370-378`），送出 player-connect 後才依序處理（`GameClient.java:380-385`，log 的
   `Processing delayed packets...`）。這時清單裡的物件已經建好；「連線加進廣播表」到「打包清單」之間新增的物件，會先在清單裡、再收到一次新增。
3. **原版不容許重複新增**：`CGlobalObjectSystem:newLuaObjectAt`（`CGlobalObjectSystem.lua:69-72`）直接 `newObject`；Java 對已有物件拋
   `already an object at`（`GlobalObjectSystem.java:36-45`），Kahlua 的 `MethodCaller.call` 記下例外、不推回傳值（`MethodCaller.java:34-43`），
   Lua 拿到 nil 繼續跑，`CGlobalObject.new` 對 nil 取 `getModData`（`CGlobalObject.lua:16`）再錯一次。
4. **資料沒壞**：`CGlobalObjectSystem.receiveNewLuaObjectAt`（`CGlobalObjectSystem.java:34-50`）不看 Lua 的結果，照樣把封包內容逐鍵寫進
   `getObjectAt` 拿到的既有物件。農作物系統沒有 sync key（`SFarmingSystem:initSystem` 不呼叫 `setObjectSyncKeys`），新增封包本來就不帶資料；
   原版五個系統裡只有餵食槽有（`SFeedingTroughSystem.lua:22`）。
5. **為什麼最近才成批**：原版的新增多半是玩家種植、蓋營火，登入那幾秒碰上的機會很小；`MDFX_FarmingGosPrune` 在區域載入時整批重建
   被移出的作物，載入一塊廢棄農田就是幾十包新增。

### 修法

- 包裝 `CGlobalObjectSystem.newLuaObjectAt`：以 Java 的 `self.system:getObjectAt(x, y, z)` 查同座標，已有物件就回傳它的 modData、不再
  `newObject`，否則照原函式。Java 接著把封包內容寫進這個物件，結果與原版拋錯之後相同。
- 不用 Lua 的 `getLuaObjectAt` 查：它會先 `updateFromIsoObject` 從地圖物件抄 modData（`CGlobalObjectSystem.lua:84-92`），原版這條路徑沒有。
- 包在基底類別：原版五個系統（農作物、營火、雨水桶、陷阱、餵食槽）都沒有自己覆寫 `newLuaObjectAt`，一起受益；覆寫了的 MOD 系統
  （例如 PSR、ImmersiveSolarArrays 的電池組）照它自己的版本。
- 檔案載入時就包（原版 client 檔先於所有 MOD 執行）；marker 存 wrapper 本身，`Core.ResetLua` 重建類別表後重新安裝。查詢自己出錯時印一次、
  照原函式走；形狀不符印 `NOT installed`。
- 診斷每次開機只印第一次（帶系統名與座標）；攔到的次數記在全域 `MDFX_GosDuplicateNewGuard.kept`。訊息不含原版的 `already an object at`，
  數原版錯誤的監控不會算進去。

### 與原版的差異

只少了錯誤。物件本身、它的 Lua 類別與欄位接線、封包寫入的資料，都和原版拋錯之後逐一相同（離線測試以真原版 Lua 對照；實機兩組比對
餵食槽的 sync key）。

### 驗證

`lua scripts/test_gos_duplicate_new_guard.lua` — 32 項，全綠。照載本機原版 `ISBaseObject.lua`、`CGlobalObjectSystem.lua`、`CGlobalObject.lua`、
`CPlantGlobalObject.lua`、`CFarmingSystem.lua`；Java 端照形狀模擬（清單建物件、`newObject` 重複時記例外並回 nil、`receiveNewLuaObjectAt`
先 pcall 再寫入既有物件、`rawget` 沿 metatable 找方法）。對照組（不載補丁）重現正式服的兩條錯誤；修正組零錯誤且鏡像與對照組逐一相同；
新座標照原版建立；登入競態整段模擬（清單已含＋延後的重複新增、新增、更新、移除再新增）最終鏡像與原版相同；不從地圖物件抄 modData；
回傳既有物件；只印一次、每次都計數；單人照樣生效；覆寫了 `newLuaObjectAt` 的 MOD 系統不受影響；查詢出錯照原函式走；形狀不符不安裝；
重複載入不疊、ResetLua 後重新安裝。

**mutation 驗證**（`--mutants`，11 個全部抓到）：整個不載入、不檢查既有物件、既有物件仍呼叫原函式、既有物件回傳 nil、查詢不包 pcall、
改用 `getLuaObjectAt` 查、拆掉形狀檢查、拆掉 marker 檢查、不寫 marker、診斷不節流、不計數。

`python scripts/check_vanilla_alignment.py` 登記 9 條：爆點（`newLuaObjectAt` 本體，有 exithint）、第二條錯誤（`CGlobalObject.new`）、
農作物系統沒有自己的 `newLuaObjectAt`、Java `newObject` 重複就拋、`receiveNewLuaObjectAt` 在 pcall 之後寫入既有物件（零差異的前提）、
`GlobalObject.getModData`、成因三條（`sendPacket` 不看連線狀態，有 exithint；`DelayedConnection.connect` 一接上就加進廣播表；
`ConnectionDetails.write` 打包清單）。

實機 E2E（`fixes-e2e` skill 的 `gos-dup-new`，MP，42.21.0）：伺服器開服當下在地圖範圍的左上角（沒有人去）用原版 `newLuaObjectAt`
建 3 株踩爛作物＋1 個餵食槽（只有 GOS 登記），之後每 2 秒用原版 `newLuaObjectOnClient` 重送新增（伺服器重建、玩家種植時送的同一種封包），
餵食槽每輪 `water` 加 1。客戶端連線時清單裡已有它們，載入期間的重送延後到進遊戲才處理＝正式服的同一條路徑；進遊戲後停止重送，
再即時重送一次。

| 場次 | 結果 |
|------|------|
| 對照組（修正檔從本輪拿掉） | 20 次重複新增各兩條錯誤（共 40 條）：12 次在 `Processing delayed packets...` 的延後批次、4 次在等待 player-connect 的迴圈、4 次是即時重送；第一個的堆疊 `GameClient.update(GameClient.java:385)` ← `IngameState.enter(IngameState.java:796)` 與玩家 log 相同。4 個物件仍在、類別與系統接線正確、餵食槽 `water` 與伺服器一致（Java 在 Lua 失敗後照寫） |
| 修正組 | `Processing delayed packets...` 後緊接一行診斷，進遊戲時 `kept=12`（載入期間 3 輪 × 4 個物件全部接住）；停止後 4 個物件都在、接線正確、餵食槽 `water` 與伺服器一致；即時重送 `kept` 12 → 16。零 `already an object at` |

兩組伺服器 `SERVER STARTED` 之後零例外；客戶端除開機固定的 `AdvancedAnimator` 雜訊外，只有對照組的那 40 條。

### 可退場條件

官方讓 `newLuaObjectAt` 遇到已存在的物件不再拋錯（`check_vanilla_alignment.py` 有 exithint），或伺服器不再對還沒拿到清單的連線廣播
（`sendPacket` 的 exithint）。只修後者時，對既有物件重送新增的其他來源仍會讓原版報錯，確認沒有這類來源再移出。

---

## MDFX_FarmingDestroyResync — 車停在作物上時，多人客戶端每幀送一次農作 destroy 指令，伺服器忙不過來

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_FarmingDestroyResync.lua`（源頭）＋ `server/Fixes/MDFX_FarmingDestroyResyncServer.lua`（伺服器早退） |
| 影響版本 | Build 42.22.2（原版 Lua 與反編譯快照 `42.22.2-20261109`） |
| 端 | 多人：客戶端那支擋送出、伺服器那支（`isServer()` 閘門）擋分派；單人走伺服器端的 `SFarmingSystem.destroyPlant`，兩支都不經過 |
| 類型 | 原版**同步缺口**造成的重複指令：客戶端全域物件不跟伺服器的作物狀態；客戶端送之前先抄一次伺服器狀態，伺服器對已踩爛的作物不再分派 |
| 狀態 | **現役**（42.22.2-0.22.0 起） |
| 官方回報 | [#103591](https://theindiestone.com/forums/topic/103591-x/)（2026-12-01 開串） |

### 症狀（正式服唯讀調查，2026-11-25）

- 伺服器 Lua 取樣：有一位玩家在自己的基地（農地＋多台車與拖車）時，主執行緒 22.6% 在處理客戶端的農作 `destroy` 指令，其中 16.7% 是
  別的 MOD（安全屋）對每個農作指令做的權限判定；他不在時是 0%。同一段 10 分鐘有 9 次 `Server is too busy`，對照時段 0 次。
- 指令一直送、停不下來：車停著不動也照送。

### 根因（行號為 42.22.2 原版 Lua 與反編譯快照）

1. **觸發**：多人客戶端每次車輛更新都檢查車身周圍 2×2 格的作物（`BaseVehicle.java:3578-3588` → `IsoGridSquare.checkForIntersectingCrops`
   `:9923-9927` → `destroyFarmingPlant:11289-11292`）；殭屍走過作物也會（`IsoZombie.java:3412-3416`）。
2. **只看客戶端全域物件**：`GlobalObject.destroyThisObject`（`GlobalObject.java:85-98`）只在這一格的全域物件 modData `state` 不是
   `"destroyed"` 時，播 `RemovePlant` 音效並呼叫 `CFarmingSystem.destroyPlant`（`CFarmingSystem.lua:176-183`）送 `destroy`。
3. **客戶端全域物件不跟伺服器**：
   - 農作系統沒設 objectSyncKeys（原版只有餵食槽設，`SFeedingTroughSystem.lua:22`），登入清單（`SGlobalObjects.java:103-135`）與
     新增／更新封包（`SGlobalObjectNetwork.java:91-129`）只帶座標，客戶端物件的 `state` 一開始是 nil。
   - 伺服器改作物時送的是地圖物件的 modData（`SPlantGlobalObject.lua:771-777` 的 `transmitModData`），客戶端寫進地圖物件，不寫全域物件。
     全域物件只有 Lua 呼叫 `getLuaObjectAt` 時才從地圖物件抄一次（`CGlobalObjectSystem.lua:84-92` → `CGlobalObject.lua:46-51`
     `updateFromIsoObject`），也就是玩家看作物資訊、開農作選單、做農作動作的時候。
4. **結果**：伺服器上早就踩爛的作物，客戶端每次車輛更新都再送一次；伺服器每次都跑 `farmingCommands.lua:118-125` → `destroyThis`
   （`SPlantGlobalObject.lua:695-705`）→ `deadPlant`，值都沒變，再送一次地圖物件的 modData。
5. **和 `MDFX_FarmingSyncDedupe` 無關**：去重只決定伺服器要不要送地圖物件的 modData；原版每次都送，客戶端全域物件照樣收不到，
   原版一樣停不下來。

### 修法

- 包裝 `CFarmingSystem.destroyPlant`：送之前用原版的 `CFarmingSystem.instance:getLuaObjectOnSquare(square)` 取這一格的作物；它會先從
  地圖物件抄 modData，抄到的就是伺服器最後送到這個客戶端的狀態。`state` 是 `"destroyed"` 就不送，其餘照原函式送。
- 抄這一次也讓全域物件的 `state` 變成 `"destroyed"`，Java 之後在 `destroyThisObject` 開頭就返回，不再呼叫 Lua、不再播音效。
- 只包原版自己的 `destroyPlant`（`getFilenameOfClosure` 指向原版 `CFarmingSystem.lua`、路徑不含 `/mods/`）；別的 MOD 換掉的就不碰，
  印 `NOT installed`（送包類 wrapper 不包別人的版本）。
- 檔案載入時就包；marker 存 wrapper 本身，`Core.ResetLua` 重建類別表後重新安裝。查詢自己出錯時印一次、照原函式送；形狀不符印 `NOT installed`。
- 診斷每次開機只印第一次（帶座標）；不送的次數記在全域 `MDFX_FarmingDestroyResync.skipped`。
- **伺服器那一半**（`MDFX_FarmingDestroyResyncServer.lua`，走 `MDFX_Guard.onServer`）：包原版 `SFarmingSystem:OnClientCommand`（`SFarmingSystem.lua:83-85`）。
  指令是 `destroy`、args 是表、x/y/z 都是數字、`getLuaObjectAt` 取到的作物 `state` 是 `"destroyed"`、地圖物件（有的話）的 modData `state`
  也是 `"destroyed"` 時直接返回，不分派。兩份不一致時照原函式分派，讓原版 `saveData` 把權威狀態寫回地圖物件再送出。理由有二：
  - 還沒裝新版的客戶端照樣洪流；而且早退排在別的 MOD 包在 `SFarmingSystemCommands` 各指令外的檢查（例如安全屋權限）之前，
    那些檢查本來每包都要跑（正式服取樣那 22.6% 裡有 16.7% 是權限判定）。只有伺服器這一支時，客戶端照送、伺服器照收，省下的是收到之後的分派與檢查。
  - 返回前補送一次地圖物件的 modData（`transmitModData` 送給附近所有連線，`GameServer.java:2952-2955`），同一株每個 1 秒視窗最多一次
    （`getTimestampMs`；視窗一到整張表清掉，鍵用伺服器的作物物件，客戶端的小數座標被 Java 截成同一格也繞不過）。客戶端在 chunk 下載途中收到的
    modData 會被丟掉（`ObjectModDataPacket.java:53-56`），`MDFX_FarmingSyncDedupe` 之後又不會再送同樣的內容，地圖物件可能停在舊狀態。原版每次
    destroy 都會送這一包，補送讓客戶端照樣收斂，只是頻率從每幀降到每秒。
  - 只包原版函式（`getFilenameOfClosure` 指向原版 `SFarmingSystem.lua`、路徑不含 `/mods/`）；查詢出錯印一次、照原函式分派。
    不檢查 `SFarmingSystemCommands.destroy` 的身分：別的 MOD 開服時就會包它，早退本來就要排在它們前面。
    同一張類別表裝過就不再檢查：之後被別的 MOD 串接包住時，`OnGameBoot` 復查不誤報 `NOT installed`。
  - 不分派的次數記在 `MDFX_FarmingDestroyResync.serverSkipped`，補送次數記在 `.resent`。診斷只印第一次，之後不組字串。

### 與原版的差異

- 少送的都是打到伺服器上已經 destroyed 的作物的指令（車與殭屍兩條路徑都是；地圖物件的 `state` 只由伺服器改）。伺服器對這種指令只是把
  `deadPlant` 歸零的欄位再歸零一次（`check_vanilla_alignment.py` 有這個前提的指紋）。
- 看得出來的差別（使用者 2026-11-26 同意）：
  1. 澆水動作進行中作物被踩爛、車還壓著時，水量不再被下一包 destroy 歸零（原版選單只對播了種的作物提供澆水，`ISWaterPlantAction:isValid`
     只看水量）；管理員用農作除錯指令（`Commands.cheat`）改的數值也一樣。施肥對已踩爛的作物原版本來就不做事（`fertilize` 先判 `isAlive()`）。
     踩爛的作物 `checkPlant2` 一開頭就返回（`SFarmingSystem.lua:264-265`），作物資訊也只對活作物顯示水量。
  2. 已踩爛的作物不再每幀播 `RemovePlant` 音效（Java 在呼叫 Lua 之前就播）。活作物在伺服器狀態回來前照舊每幀播，抄到狀態那次再播一次，
     重新登入後每格再一次。
  3. 打到已踩爛作物的重複 `destroy`，伺服器端原版與別的 MOD 對它的處理都不再執行；例如沒有 FARM 權限的玩家把車停在別人安全屋裡已踩爛的
     作物上，安全屋原本每分鐘寫一行拒絕彙總（每包計數）、每個 tick 推送一次拒絕通知，之後都不會有。客戶端那支根本不送，伺服器那支在分派前返回，
     兩支各自都會造成這個差別。
- 不需同意、但要知道的：高 FPS 的玩家車壓作物時，原本每秒嘗試超過 300 次，客戶端自己的 GlobalObjects 限流會把澆水、收成等指令一起擋掉
  （`PacketsCache.java:76-111`，被取消的也算）；修後已踩爛的作物不再佔用額度（推測：讀碼；244 FPS 的早期對照輪連一包都送不出去，修後沒在 244 FPS 量過）。
- 不擋的：`"destroy"`（地圖內建的枯作物）、dead、rotten、harvested 這些伺服器還沒改成 destroyed 的作物照原版每幀送，等伺服器的狀態到了才停；
  客戶端沒有地圖物件（只剩全域物件）時照原版送（伺服器那一半照樣擋）。
- 已知限制：全域物件記住 `"destroyed"` 之後，同一株若被別的 MOD 或改過的客戶端送的 `kill` 指令改成 dead（原版沒有介面會送，原版也沒有別的路徑
  把 destroyed 改回去），Java 不再呼叫 Lua，車壓著也不換成踩爛的樣子；原版玩家滑過作物提示或開農作選單後也一樣。

### 驗證

`lua scripts/test_farming_destroy_resync.lua` — 57 項，全綠。

- 客戶端：照載本機原版 `ISBaseObject.lua`、`CGlobalObjectSystem.lua`、`CGlobalObject.lua`、`CPlantGlobalObject.lua`、`CFarmingSystem.lua`；
  Java 端照形狀模擬（全域物件只有座標、`destroyThisObject` 只看 `rawget(state)`、伺服器狀態只寫進地圖物件）。對照組（不載補丁）100 幀送 100 次、
  播 100 次音效；修正組 100 幀 0 次、音效只剩第一幀、全域物件 `state` 抄成 destroyed；活作物照送，伺服器狀態到了才停；destroy／dead／rotten／
  harvested、沒有地圖物件、沒有全域物件、square nil 照原版；查詢出錯照原版送並印一次；instance 還沒建時交給原函式；只印一次、每次都計數；
  形狀不符、沒有 `getFilenameOfClosure`、別的 MOD 的版本（含同路徑同檔名覆寫）不安裝；重複載入不疊、ResetLua 後重新安裝。
- 伺服器：照載本機原版 `SFarmingSystem:OnClientCommand` 與真的 `MDFX_Guard.lua`；Java `receiveClientCommand` 照 `rawget`＋metatable 取函式，
  `getLuaObjectAt` 照 Java 把座標截成整數。對照組 100 包全部分派、外層檢查 100 次；修正組 0 次分派、外層 0 次，同一毫秒只補送一次、滿 1 秒再補送、
  另一株同一毫秒也補送、小數座標不多補送、系統時鐘往回調後從回調那一刻算新視窗；活作物（地圖物件停在 destroyed 也算）、地圖物件還不是 destroyed、別的指令、座標不是數字、args 不是表、
  沒有作物、查詢出錯照原版分派；沒有地圖物件照樣不分派、不補送；不是 dedicated server、形狀不符、別的 MOD 的版本（含同路徑同檔名覆寫）不安裝；
  OnGameBoot 復查不疊、被別的 MOD 串接包住也不誤報、被寫回原版就重新包；ResetLua 後重新安裝。

**mutation 驗證**（`--mutants`，36 個全部抓到）：客戶端 15 個（整個不載入、不檢查 destroyed、擋了仍呼叫原函式、任何 state 都擋、讀全域物件
不先抄地圖物件、查詢不包 pcall、不判 instance nil、拆掉形狀檢查、拆掉 `getFilenameOfClosure` 型別檢查、拆掉來源檢查、拆掉 `/mods/` 子條件、
拆掉 marker 檢查、不寫 marker、診斷不節流、不計數）；伺服器 21 個（不載入、不檢查 destroyed、擋了仍分派、不看指令名、判斷不包 pcall、不驗座標型別、
不驗 args 型別、不補送、補送不節流、補送鍵不分株、補送鍵用客戶端座標、視窗到了不清表、時鐘回撥不清表、不判地圖物件 nil、不核對地圖物件 state、拆掉形狀檢查、
拆掉來源檢查、拆掉 `/mods/` 子條件、拆掉已安裝檢查、被寫回原版不重包、不計數）。

`python scripts/check_vanilla_alignment.py` 登記 11 條：爆點（`destroyPlant` 本體，有 exithint）、`getLuaObjectAt`／`getLuaObjectOnSquare` 先抄地圖物件、
`updateFromIsoObject` 抄 modData、成因兩條（`SFarmingSystem.lua` 沒有 `setObjectSyncKeys`；Java `destroyThisObject` 只看全域物件的 state）；
伺服器六條（`OnClientCommand` 直接分派、`Commands.destroy` 不看狀態（有 exithint）、`SGlobalObjectSystem:getLuaObjectAt` 回 Lua 表、
`SGlobalObject:getIsoObject` 取地圖物件、零差異前提 `destroyThis`／`deadPlant` 只歸零欄位、Java `receiveClientCommand` 每包用 `rawget` 取 `OnClientCommand`）。

**實機 E2E**（`fixes-e2e` 的 `farming-destroy`，9950X3D，2026-11-25～26，除了刻意拿掉補送的反證輪都 PASS）：伺服器在 3×3 作物正中生一台車，客戶端鎖 60 FPS，
每個窗口 10 秒數伺服器收到（recv）與分派（dispatched）的 destroy。revisit 是離開到卸載再回來，窗口開始時把客戶端全域物件的 state 清成 nil（模擬重登）。
`-1125` 的 srv／fix 兩輪跑的是 review 前的伺服器那支（補送用客戶端座標當鍵）；`-1126` 是修正後的版本。

| 輪次 | 樹 | park recv／dispatched | revisit recv／dispatched | 補送（park／revisit） | 對已踩爛作物直接呼叫 20 次 recv／dispatched |
|---|---|---|---|---|---|
| `fxfd-ctl-nd-1125c` | 原版（拿掉去重與本修復） | 2500／2500 | 2444／2444 | 0／0 | 20／20 |
| `fxfd-van-1126a` | 不載任何 MOD 的 Lua（`--src` 換成只有 `mod.info` 的空殼，伺服器只載它與 E2E 探針） | 2504／2504 | 2460／2460（quiet 2500／2500） | 0／0 | 20／20 |
| `fxfd-ctl-dd-1125c` | 去重在、沒有本修復 | 2484／2484 | 2512／2512 | 0／0 | 20／20 |
| `fxfd-ctl-dd-1126a` | 同上（另記 settle） | 2512／2512 | 2468／2468 | 0／0 | 20／20 |
| `fxfd-deny-1126a` | 同上，伺服器拒絕玩家送的 destroy | 2464／0（拒絕） | 2464／0（拒絕） | 0／0 | 跳過 |
| `fxfd-srv-1125b` | 只有伺服器那支 | 2464／0 | 2492／0 | 40／44 | 20／0 |
| `fxfd-srv-1126a` | 只有伺服器那支（修正後） | 2480／0 | 2488／0 | 40／40 | 20／0 |
| `fxfd-fix-1125b` | 兩支都在 | 0／0 | 0／0 | 0／0 | 0／0 |
| `fxfd-stale-1126a` | 兩支都在；revisit 另把客戶端地圖物件改回 seeded | 0／0 | 8／0 | 0／4 | 0／0 |
| `fxfd-stale-1126b` | 同上（第 2 輪 review 後；revisit 之後多一個 10 秒 quiet 窗口） | 0／0 | 8／0（quiet 0／0） | 0／4（quiet 0） | 0／0 |
| `fxfd-notx-1126a` | 同上，但伺服器那支拿掉實際補送（反證，預期 FAIL） | 0／0 | 2448／0（quiet 2464／0） | 0／44（quiet 40，只有計數、沒送） | 0／0 |
| `fxfd-plow-1126a` | 兩支都在；只翻土不播種，revisit 前在客戶端補建 4 個孤兒全域物件（伺服器上沒有作物） | 0／0（伺服器與客戶端都已移除） | 2456／2456（quiet 2512／2512） | 0／0 | 跳過 |
| `fxfd-edge-1126a` | 兩支都在；revisit 前把車下 4 格已踩爛的客戶端地圖物件只在本機拿掉 | 0／0 | 2452／0（quiet 2500／0） | 0／44（quiet 40） | 0／0 |

- 去重開或關洪流都一樣（每秒約 250 包）：與 `MDFX_FarmingSyncDedupe` 無關。不載任何 MOD 的 Lua（`fxfd-van-1126a`）也一樣：原版自己就停不下來。
  E2E 伺服器範本的 `Mods=` 是空的（2026-11-26 查；plow／edge／van 三輪的伺服器 log 只有 Fixes 與 E2E 探針兩個 `loading` 行，更早的輪次用同一份範本、log 已清）。
- 伺服器自己也會踩爛車下的作物：每輪 settle（車生出來到 park 之前）`serverOwn=4`，連伺服器拒絕所有玩家 destroy 的 deny 輪也一樣（`SFarmingSystem.destroyPlant`
  傳 player nil）。所以別的 MOD 拒絕玩家的 destroy 時，車下的作物照樣被伺服器踩爛，之後的洪流全是打到已踩爛作物的指令，兩支都擋得到。
  park／revisit 窗口的 `serverOwn` 都是 0，是因為那時作物早就踩爛（Java 在 `GlobalObject.java:87-89` 就返回），不能拿來判斷伺服器會不會踩。
- 兩支都在時，對活作物直接呼叫一次照送、伺服器照踩爛；revisit 的 Java 呼叫只有 4 次（每格第一次，抄到 destroyed 就停）。
- 客戶端地圖物件停在舊狀態時（stale 輪）：4 格共送 8 包、伺服器 0 次分派、補送 4 次，客戶端地圖物件回到 destroyed；緊接的 10 秒 quiet 窗口 0 包，
  客戶端全域物件也抄到 destroyed。拿掉補送的反證輪（`fxfd-notx-1126a`）revisit 2448 包、quiet 2464 包，地圖物件與全域物件都停在舊狀態，
  stale 與 quiet 的 10 項檢查全部轉紅：收斂靠的就是補送。
- 兩邊的診斷各只印一行，沒有錯誤堆疊。
- 翻過土、沒播種的田被車壓（plow 輪）：原版對 plow 直接移除，客戶端的全域物件與地圖物件也跟著不見，不會洪流。客戶端留著伺服器已刪的孤兒全域物件時
  （情境硬造）照洪流、兩支都擋不到；客戶端只剩全域物件、沒有地圖物件時（edge 輪）客戶端照送、伺服器 0 次分派，補送寫不進客戶端，停不下來。
  兩種怎麼自然產生都沒查到（見知識庫 `open-issues.md` 4b、4c）。
- 改過的客戶端用 `sendClientCommand` 送 module `"SFarmingSystem"` 的 destroy（edge 輪 21 包：20 包打已踩爛的作物、1 包打活作物）：原版 `SGlobalObjectSystem.lua:249-257` 的事件入口用到不存在的
  全域 `Commands`，每包在 `:251` 報錯、不分派，活作物也沒被踩爛；繞不過伺服器那支。
- 量的時候客戶端要鎖 60 FPS：E2E 客戶端預設 244 FPS 時每秒嘗試約 980 次，超過客戶端 GlobalObjects 每秒 300 包的限流（被取消的也算），
  結果一包都送不出去（`PacketsCache.isLimitExceeded`）。正式服玩家多半 60 FPS，一台車最多 4 格×60＝每秒 240 包，全送得出去。

### 可退場條件

官方讓客戶端全域物件跟著伺服器的作物狀態走（農作系統設 objectSyncKeys，或 `destroyThisObject` 改看地圖物件），或客戶端 `destroyPlant` 送之前
自己看狀態（`check_vanilla_alignment.py` 的 exithint），且伺服器 `Commands.destroy` 不再處理已踩爛的作物（exithint）。只修客戶端時，
還沒更新的客戶端照樣洪流，伺服器那一半要留到確認沒有舊客戶端。

---

## MDFX_ChargerIdleGuard — 沒在充電的汽車電池充電器讓附近發電機每幀重算用電清單

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_ChargerIdleGuard.lua` |
| 影響版本 | Build 42.21.0 實測（反編譯快照 `42.21.0-20260928`；`projectzomboid.jar` sha256 `e1a69eb7…`） |
| 端 | 三端：dedicated server、MP 客戶端、單人（`IsoCell.ProcessIsoObject` 沒有 server 守衛，兩邊都每幀跑） |
| 類型 | 原版**每幀多餘重算**（效能，不拋錯）：沒啟動的充電器移出引擎每幀更新清單，一啟動就放回 |
| 狀態 | **現役**（42.21.0-0.15.0 起） |
| 官方回報 | [#103605](https://theindiestone.com/forums/topic/103605-x/)（2026-12-01 開串）；舊串 [#91979](https://theindiestone.com/forums/topic/91979-x/?do=findComment&comment=499229)、[#96381](https://theindiestone.com/forums/topic/96381-x/?do=findComment&comment=499231) 留言連過去 |

### 症狀（正式服唯讀量測）

某基地（10 台充電器，約 8 台沒放電池、1 台電池沒電；10 台發電機，含 PSR 電池組）附近的玩家客戶端，JFR method-trace 60 秒內
`IsoGenerator.updateGenerator` 30,015 次、`setSurroundingElectricity` 23,345 次（3.39 秒 CPU），約佔客戶端記憶體配置的 73%（約 60 MB/s）。
沒有錯誤訊息，只有那一帶的卡頓與伺服器負載。

### 根因（行號為 42.21.0 反編譯快照與原版 Lua）

1. `IsoCarBatteryCharger.addToWorld`（`IsoCarBatteryCharger.java:111-114`）把每台充電器登記進 `IsoCell` 的每幀更新清單；
   `IsoCell.ProcessIsoObject`（`IsoCell.java:2194-2213`）每幀逐一 `update()`，伺服器與客戶端都跑。
2. `update()`（`IsoCarBatteryCharger.java:122-156`）在沒電池（`:131`）或有電池但格子沒電（`:136`）時每次都 `setActivated(false)`；
   `setActivated`（`:433-436`）不比對狀態就 `IsoGenerator.updateGenerator(square)`（javap：`putfield activated` 後直接 `invokestatic`）。
   同類的 `ClothingWasherLogic.setActivated`（`ClothingWasherLogic.java:287-291`）有 `activated != this.activated` 守衛。
3. `updateGenerator`（`IsoGenerator.java:693-705`）把半徑內每台發電機標成 `updateSurrounding`；下一幀伺服器的發電機 `update`（`:264-267`）、
   客戶端 `LightingJNI.checkLights` → `updateSurroundingNow`（`LightingJNI.java:253`、`IsoGenerator.java:683-691`）整份重跑
   `setSurroundingElectricity`（`:274-331`：每件用電物件 `Translator.getText`、現場編譯 `replaceAll("[\\D]","")`、`DecimalFormat`）。
4. 沒啟動時 `update()` 其餘的事只有 `lastUpdate = -1` 與 `stopChargingSound()`（`:129-141`），第一次之後就是定值。

### 修法

- **移出／放回**：連續 `IDLE_CHECKS`（2）次檢查（間隔 `CHECK_EVERY`＝10 tick）都看到 `isActivated()` 為 false，才
  `getCell():addToProcessIsoObjectRemove(obj)`（`IsoCell.java:2270-2276`，下一次 `ProcessIsoObject` 開頭才拿掉）。已移出的每 tick 查一次，
  `isActivated()` 就 `addToProcessIsoObject(obj)`（`:2261-2268`）放回；另包 `ISActivateCarBatteryChargerAction.complete`
  （`ISActivateCarBatteryChargerAction.lua:35-41`），原版跑完立即放回，伺服器／單人零延遲。不在世界上（square 為 nil、
  `square:getChunk()` 為 nil——chunk 卸載時物件仍留在 square 上，`IsoChunk.java:3248-3260`——或 `getObjectIndex()` 為 -1）就丟掉、不放回。
- **哪些轉換有事件、哪些只能檢查**：

  | 轉換 | 怎麼知道 | 為什麼 |
  |------|----------|--------|
  | 地圖載入帶進來的充電器 | `Events.LoadChunk`（`IsoChunk.java:3969`，同一個 `doLoadGridsquare` 先 `addToWorld`，`:3807`）→ 讀清單尾段 | 事件在物件進清單之後 |
  | 伺服器／單人放置 | 包 `ISPlaceCarBatteryChargerAction.complete`（`:41-49`，`AddSpecialObject` → `addToWorld`）→ 讀清單尾段 | 原版放置只有這條 |
  | 客戶端收到別人放的 | `Events.OnObjectAdded`（`AddItemToMapPacket.java:66`、`:94`）→ 直接看那個物件 | 事件帶物件 |
  | 玩家用動作打開 | 包 `ISActivateCarBatteryChargerAction.complete` → 立即放回 | 原版開關只有這條 |
  | MP 客戶端看到別人打開 | 已移出的每 tick 查 `isActivated()` | 只經 `syncIsoObjectReceive` 改欄位（`IsoCarBatteryCharger.java:380-393`），沒有 Lua 事件 |
  | 停電、拿掉電池時引擎自己關掉 | 清單上的每 `CHECK_EVERY` tick 查 | 在 `update()` 裡直接寫欄位，沒有事件；晚幾 tick 移出不影響行為 |
  | 拿走、chunk 卸載 | 每次檢查順便看在不在世界上 | `removeFromWorld` 沒有 Lua 事件 |

- **只讀清單新增的尾段**：`processIsoObject` 是 ArrayList，`addToProcessIsoObject` 只在尾端 `add`（Set 去重），`ProcessIsoObject` 開頭的
  `removeAll` 保持其餘元素相對順序。記住上次讀到的最後一個元素（錨點），從尾端往前讀到錨點為止；錨點已被移除就等於整份讀一次。第一個
  OnTick 讀一次（開局整份）。錨點離開世界時（週期檢查）先讀尾段再換錨點；要移出的充電器正好是錨點時先讀尾段、它仍是最後一個就改用前一個。
  讀漏的最壞後果是那台照原版跑；移出前一律重查 `isActivated()`，不會誤移出啟動中的充電器。
- 形狀不符（類別、動作的 `complete`、事件、`IsoCell` 三個方法、充電器方法不存在）印 `NOT installed` 不裝；自己的程式 `pcall`，出錯就停用並把
  移出的全部放回；同一個 Lua 環境重複載入不疊（檔頭全域判斷）。診斷一 session 一次：第一次移出時印
  `[MinidoracatFixes] MDFX_ChargerIdleGuard took an idle car battery charger at x,y,z off the per-frame update list …`，伺服器與客戶端各自印。

### 與原版的差異與已知限制

- 發電機用電清單不再被沒開的充電器每幀刷新，改在 `updateGenerator` 的其他呼叫點（燈、爐子、洗衣機、烘衣機、收音機開關，
  物件增減封包，chunk 載入）刷新，與附近沒有充電器的原版基地相同（待使用者確認，見知識庫 `open-issues.md`）。
- MP 客戶端上別人打開的充電器，在收到同步之後的那一個 OnTick 放回，下一幀才開始本機 update（原版同一幀）；伺服器端零延遲。
  客戶端本機的電量原版本來就不會漲（每幀增量被 `setCurrentUses` 的 int 截掉，`IsoCarBatteryCharger.java:150`），看到的是伺服器同步的值。
- 不經事件放進世界的充電器（其他 MOD 用 Lua 直接 `AddSpecialObject`）讀不到，照原版跑，直到它的 chunk 重新載入。
- `Core.ResetLua` 會丟掉追蹤；已移出的充電器要等 chunk 重新載入才回到清單。遊戲中不會 ResetLua。

### 效能（伺服器端 Lua 成本）

E2E `ciBench`（非獨佔）：伺服器每 tick 3.1 µs（追蹤 6 台、5 台移出；伺服器 10 tick/s，約 31 µs/s），沒有新物件時讀尾段 0.9 µs，
整份讀 0.22 µs／物件（90 個 20 µs；清單上萬個物件的伺服器約 2 ms，只在錨點遺失時發生）；客戶端每 tick 3.3 µs。整輪（含傳送 828 格再回來）
整份讀伺服器 7 次、客戶端 6 次，讀過的元素總數伺服器 554、客戶端 374。

### 驗證

`lua scripts/test_charger_idle_guard.lua` — 43 項，全綠。照載本機原版 `ISActivateCarBatteryChargerAction.lua`、`ISPlaceCarBatteryChargerAction.lua`；
Java 端照形狀模擬（`IsoCell` 清單尾端 add、Set 去重、延後移除；充電器 `update` 與不比對狀態的 `setActivated`；chunk 卸載留物件在 square 上；
`LoadChunk` 在 `addToWorld` 之後）。對照組每幀 3 次 `updateGenerator`；修正組第一次檢查後還在、第二次才移出，之後零呼叫、充電中的照常充電；
`complete` 當下放回、同步改欄位下一 tick 放回、被引擎關掉後再移出；啟動過就重算檢查次數；拿走與 chunk 卸載都丟掉、不放回；LoadChunk 只讀新增的
6 個（數 `get` 次數）、沒有新增只讀 2 次；錨點被移除時整份讀、錨點離開世界時換掉；漏抓照原版跑；OnObjectAdded 不讀清單；放置動作後立即追蹤；
自己出錯不外拋且全部放回；原版 `complete` 的錯照樣外洩；重複載入不疊；三種形狀不符都印 `NOT installed`、不動清單。

**mutation 驗證**（`--mutants`，28 個全部抓到）：不載入、一次檢查就移出、移出前不查 `isActivated`、已移出的不查 `isActivated`、已移出／清單上的
不查在不在世界、在世界不看 chunk、不看 objectIndex、`complete` 後不放回、`complete` 後不重算檢查次數、包裝不呼叫後段、包裝吞掉原版的錯、
讀清單不在錨點停、不更新錨點、開局不讀、錨點離開世界不換、移出錨點時不換錨點、不掛 LoadChunk、不掛 OnObjectAdded、不包放置動作、
拆掉重複載入判斷、拆掉載入時／`IsoCell`／充電器形狀檢查、已知的不去重、停用時不放回、自己的程式不包 pcall、診斷不節流。

`python scripts/check_vanilla_alignment.py` 登記 7 條：成因（`setActivated` 寫入後直接 `updateGenerator`、`update` 兩處呼叫 `setActivated`、
`updateGenerator` 標記 `updateSurrounding`）、依賴（`addToWorld` 登記清單、`isActivated`、`IsoCell` 清單三個方法＋尾端 add＋`removeAll`、
`doLoadGridsquare` 先 `addToWorld` 再觸發 `LoadChunk`、客戶端 `OnObjectAdded`、兩個動作的 `complete`）。

實機 E2E（`fixes-e2e` skill 的 `charger-idle`，MP，42.21.0）：發電機加油啟動，玩家用原版動作放 7 台充電器、把 10% 的電池接到第 7 台
（6 台空的＋1 台有電池沒開）。停 45 秒時對伺服器與客戶端 JVM 各錄 30 秒 JFR method-trace（`updateGenerator`、`setSurroundingElectricity`）。

| 30 秒 | 伺服器 `updateGenerator` | 伺服器 `setSurroundingElectricity` | 客戶端 `updateGenerator` | 客戶端 `setSurroundingElectricity` |
|------|------|------|------|------|
| 對照組（修正檔從本輪拿掉，`fixes-charger-control-1011a`） | 1,806（全來自 `IsoCarBatteryCharger.setActivated`） | 301（`IsoGenerator.update`） | 43,782（全來自 `setActivated`） | 7,297（`updateSurroundingNow`） |
| 修正組（`fixes-charger-fix-1011d`） | 0 | 0 | 0 | 0 |

兩組充電相同：打開後 41 秒伺服器電量 0.101 → 0.145，關掉時客戶端同步到 0.148；拿走一台空的不報錯；再打開、傳送 828 格外等兩邊卸載、回來後
伺服器 30 秒 +0.033（對照）／+0.034（修正）。修正組另驗：兩端 7 台都移出、打開當下兩端放回、關掉後兩端再移出、拿走與卸載後兩端都不再追蹤、
回來後空的 5 台重新找到並移出、打開的那台留在清單上。兩組伺服器 `SERVER STARTED` 之後零例外，客戶端只有開機的 `AdvancedAnimator`。

### 可退場條件

官方讓 `IsoCarBatteryCharger.setActivated` 比對狀態（或 `update` 不再對沒啟動的充電器呼叫 `setActivated`）：`check_vanilla_alignment.py`
的「成因：setActivated 不比對狀態」轉 CHANGED 就移出本檔。

---

## MDFX_DeathSync — 多人遊戲只有客戶端判定死亡、伺服器沒處理：沒有屍體，按重生後畫面全黑

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_DeathSync.lua` |
| 影響版本 | Build 42.21.0 實測（反編譯快照 `42.21.0-20260928`；`projectzomboid.jar` sha256 `e1a69eb7…`）；Build 42.22.2 仍在（2026-11-10 實機，見「驗證」） |
| 端 | 多人：客戶端送指令、dedicated server 處理（兩半在同一檔，執行期以 `isClient()`／`isServer()` 分流）；單人不作用 |
| 類型 | 原版**多人死亡同步缺口**：伺服器沒處理到的死亡，由死者自己的客戶端通知後，照原版伺服器路徑補上 |
| 狀態 | **現役**（42.21.0-0.16.0 起） |

### 症狀（正式服唯讀調查）

- 2026-10-28／29 屍潮夜，兩位玩家回報「死掉後畫面全黑、只剩介面、按不了重生」。一位重新連線後角色還活著；另一位重連要建新角色，回到死亡地點找不到屍體。
- 伺服器 log：PerkLog 有該玩家的 `[Died]`（客戶端在 `OnPlayerDeath` 送的），`*_user.txt` 卻沒有 `user <名> died`（伺服器 `DoDeath` 寫的）；
  按重生那一刻 `server-console.txt` 有 `CreatePlayerPacket … position:`，後面沒有 `coop player=1/4 … replacing dead player`。
- 10-14～10-29 全服 188 次死亡有 10 次只有 PerkLog，其中 4 次在屍潮中、多人圍著同一群殭屍打的時候。

### 根因（行號為 42.21.0 反編譯快照與原版 Lua）

1. **拖倒致死由受害者的客戶端判定**：同時被 3 隻以上殭屍攻擊時（沙盒 `ZombiesDragDown`），`PlayerHitReactionState` 在 `Death` 動畫事件 `Kill`，
   條件是 `!GameServer.server`（`PlayerHitReactionState.java:83`）；`IsoPlayer.updateDeathDragDown` 找不到殭屍時也只在客戶端 `Kill`
   （`IsoPlayer.java:3436-3439`）。別的玩家擁有的殭屍也算進拖倒門檻（`IsoGameCharacter.java:13562-13576`）。
2. **伺服器要收到那一下命中才跟著處理**：命中封包帶著客戶端的拖倒旗標（42.23.0 `network/fields/hit/Player.java:85` 寫、`:151` 讀），伺服器在
   `AddRandomDamageFromZombie` 也會用自己看到的攻擊殭屍數再算一次（`BodyDamage.java:1269-1296`），有拖倒才 `Kill(wielder)`（`Bite.java:89-94`）。
   命中只由「攻擊的殭屍與受害者都在本機」的客戶端送（`GameClient.java:1191-1194`），殭屍擁有權換手要間隔 2 秒
   （`NetworkZombieManager.java:61,91-97`）。命中沒送到時，伺服器上的角色一直活著。正式服 log 看不出為什麼沒送到
   （推測與多人圍同一群殭屍時的擁有權有關）；本修復不依賴它。
3. **客戶端單方面的死亡不通知伺服器**：`IsoPlayer.OnDeath` 在客戶端只觸發 Lua 的 `OnPlayerDeath`（只對本地玩家，`IsoPlayer.java:6568-6570`）；
   客戶端的 `die()` 只處理伺服器送來的死亡封包（`IsoGameCharacter.java:14630-14631`、`NetworkCharacterAI.java:196-209`）。
4. **按重生時，伺服器看到舊角色還活著就拒絕**：`ConnectCoopPacket`（`:69-70`）在 `getPlayerAt(index)` 不是 null 且沒死時回
   `Coop player 1/4 already exists`，客戶端的 `players[0]` 停在 null，世界不畫、只剩介面。重生鈕在死亡 3 秒後出現（`ISPostDeathUI.lua:73-84`）。
5. 重新連線時，伺服器那份還活著就回到原角色；那份之後被別的路徑變成死亡卻沒走 `die()` 時，重連要建新角色，而且沒有屍體、裝備全沒。

### 修法

- **客戶端**：`Events.OnPlayerDeath`（只對本地玩家）在 `isClient()` 時 `sendClientCommand(player, "MinidoracatFixes", "clientDied", {})`。
  伺服器已處理的死亡也照送（客戶端分不出來），由伺服器判斷。
- **伺服器**：`Events.OnClientCommand` 只接自己的 module／command，而且只在 `isServer()`。`player` 是寄件者連線上的角色（`GameServer.java:2280`，
  客戶端只能指到自己）。它還活著、沒開無敵（`isGodMod`）、出生滿 `MIN_SECONDS`（30）秒（見下）時：
  1. `player:Kill(nil)`：`onKilled` → `DoDeath`，寫 `user <名> died at (…) (non pvp)`、觸發 `OnCharacterDeath`（`IsoPlayer.java:8349-8370`、
     `IsoGameCharacter.java:2024-2036`）。攻擊者給 nil：`DoDeath` 依 `getAttackedBy()` 決定要不要記成 PvP 擊殺（`IsoGameCharacter.java:2026-2027`），
     不把這次死亡記到上一個攻擊者頭上。
  2. `player:die()`：伺服器丟下手上的物品、建屍體（其餘物品進屍體）、把 `PlayerDeath` 送給附近的客戶端（`IsoGameCharacter.java:14623-14646`、
     `IsoPlayer.java:8372-8381`），客戶端收到後 `dieNetwork` 建自己的屍體（`DeadCharacterPacket.java:174-180`）。伺服器自己的 `hitConsequences`
     也是直接 `die()`（`IsoGameCharacter.java:6222-6223`）。**只 `Kill` 不 `die`**：伺服器角色變成死亡、重生不再被拒，但沒有屍體，裝備全沒。
- 伺服器自己處理過的死亡（正常路徑）到這裡時 `isDead()` 已經是真，不做任何事；重複送達也一樣。
- **出生滿 30 秒才處理**：`ClientCommand` 與 `ConnectCoop` 都是 RELIABLE、不保證順序（`PacketTypes.java:510`、`ConnectCoopPacket.java:22-28`），
  正常死亡（伺服器已處理）送出的指令可能在玩家重生之後才到，連線上那時已是剛建的新角色。新角色可以同名，也可能出生在死亡點附近，名字與位置都分不出
  新舊。改看伺服器自己累加的存活時數：伺服器每幀替每位玩家加（`GameTime.java:539-545`）；新角色由伺服器建立、不帶時數，從 0 開始
  （`CreatePlayerPacket.java:288-302`）；舊角色是讀檔的值加上這一輪。
  30 秒依一遊戲天的實際分鐘數（`GameTime.getMinutesPerDay`，沙盒 `DayLength`，`SandboxOptions.java:410-419,452`）換成遊戲小時，不到就不處理、記一行。
  指令不帶資料，伺服器不採信客戶端給的任何值。
- 診斷：每次補處理一行 `[MinidoracatFixes] MDFX_DeathSync processed a death the server missed: player="<名>" x= y= z= n=`，擋下一行
  `ignored a death report for a character alive <h> game hours (< <門檻>): player="<名>" x= y= z= n=`，兩種各自每 session 最多 `LOG_LIMIT`（20）行，
  超過各印一次提示、照樣處理。不照「一 session 一次」：每一行都是一次原本會黑畫面的死亡（或一次被擋下的回報），分析 repo 用它數頻率。
- 形狀不符（`Events.OnPlayerDeath`／`OnClientCommand`、`sendClientCommand`、`isClient`／`isServer`、`getGameTime` 不存在）印 `NOT installed`、
  什麼都不登記。不包 pcall：這是前置判準型修復，`Kill`／`die` 的錯原樣交給事件分派印出。

### 與原版的差異

- 原版會黑畫面的那種死亡，結果改成和一般死亡相同：伺服器記錄死亡、留下屍體（裝備在屍體上）、重生正常。原版裡「重連後回到原角色」
  （伺服器那份還活著）的情況也一併改成死亡，和玩家畫面上看到的一致。使用者 2026-10-29 同意。
- 每次死亡多一個客戶端指令：伺服器 `*_cmd.txt` 多一行 `MinidoracatFixes.clientDied`。

### 已知限制

- 改過的客戶端可以用這個指令讓自己的角色死亡（只能是自己、而且要出生滿 30 秒），結果和被殭屍咬死相同。
- 指令要在玩家建好新角色、送出重生之前送到（重生鈕在死亡 3 秒後出現，按下後還要走建角頁）；網路慢到比這還久時，第一次重生仍會被拒、
  畫面全黑；重新連線後建新角色，屍體照樣在。
- 指令送到時伺服器那份已經是死亡狀態（`isDead()` 為真）卻還沒走 `die()` 的話，本修復不介入，屍體有沒有照原版決定。
  衝刺中死亡就是這樣卡住的，由 `MDFX_SprintDeathGuard`（下一節）處理。
- 角色出生不到 30 秒就這樣死亡時不補處理，照原版黑畫面，記一行 `ignored`。
- 舊指令比重生晚 30 秒以上才送到時，仍會讓剛重生的新角色死亡。要同一條連線上的可靠封包晚到「重生耗時＋30 秒」以上：送不到時 RakNet 會一直重送，
  整段不通約 8 秒就斷線（家族 E2E 實測），斷線後舊連線沒送完的封包不會帶到新連線（推論）。沒有用丟包實測過單一封包的延遲上限。
- 管理員用除錯指令 `setTimeSpeed`（要 `ConnectWithDebug` 權限，`SetTimeSpeedCommand.java:27-38`）把時間倍率調成 N 時，存活時數照 N 倍累加，
  30 秒的門檻跟著縮成 30/N 秒。其他活著的玩家全在睡、伺服器快轉時，新角色進場那一幀的快轉也算進存活時數：快轉倍率 40、10 FPS 時，
  一天 240 分鐘以上（`DayLength` ≥ 7）的伺服器一幀就會超過門檻（正式服一天 60 分鐘，一幀約 0.053 遊戲小時，門檻 0.2）。
- 坐在車上時被客戶端判定死亡的情況沒有實測：原版客戶端死亡時自己下車（`IsoPlayer.java:6572-6573`），伺服器的 `die()` 不處理下車。

### 驗證

`lua scripts/test_death_sync.lua` — 44 項，全綠。假 Java 端照快照形狀模擬 `Kill`（第一次才 `DoDeath`）、`die`（沒 `Kill` 過先 `Kill(getAttackedBy())`、
屍體只建一次）、`isDead`、伺服器累加的存活時數、一遊戲天的實際分鐘數、`sendClientCommand` 只送本地玩家、伺服器把指令交給寄件者連線上的角色。
涵蓋：多人客戶端死亡送一個指令、單人不送；往返後伺服器 `Kill` 恰一次而且不帶攻擊者、先 `Kill` 後 `die`、`DoDeath` 一次、一具屍體、一行帶玩家與
座標的診斷；重複送達、伺服器已處理的死亡、判死但還沒有屍體（正在倒地，或衝刺中死亡卡住）、開無敵、別的指令、寄件者 nil、不是伺服器都不做事；舊角色正常死亡、玩家重生後，新角色收到舊回報不死並記一行，
差一點滿 30 秒擋下、剛好滿就處理，一天 15 分鐘與 24 小時的沙盒照樣以 30 秒為界；擋下與補處理各 25 次，各 20 行加一次上限提示、互不佔用；
三種形狀不符印 `NOT installed`、不登記；重複載入不疊。

**mutation 驗證**（`--mutants`，25 個全部抓到）：不載入、客戶端不看 `isClient`、客戶端不帶參數表、伺服器不看 `isServer`、不比對 module、
不比對 command、不檢查寄件者 nil、已死亡也處理、無敵也處理、不檢查存活時數、存活時數邊界改成 `<=`、不依一天長度換算、換算方向寫反、
形狀檢查不看 `getGameTime`、只 `die` 不先 `Kill(nil)`、`Kill` 帶上一個攻擊者、只 `Kill` 不 `die`、診斷不設上限、不印上限提示、
補處理與擋下共用上限、補處理不計數、擋下不計數、擋下不記錄、拆掉形狀檢查、拆掉重複載入防護。

`python scripts/check_vanilla_alignment.py` 登記 8 條：成因（`PlayerHitReactionState` 只在客戶端 `Kill`、`Bite` 只在伺服器自己算出拖倒時 `Kill`）、
後果（`ConnectCoopPacket` 在舊角色還活著時拒絕）、依賴（`OnDeath` 只對本地玩家觸發 `OnPlayerDeath`、`onKilled` → `DoDeath`、
`onDied` → `sendCharacterDeath`、`getHoursSurvived`、伺服器替每位玩家累加存活時數、`getMinutesPerDay`、伺服器建新角色時不設存活時數
（`CreatePlayerPacket.processServer`）、`Kill`／`die`（伺服器端 `becomeCorpse`）／`isDead`／`isGodMod`、`receiveClientCommand` 以連線取 player）。

實機 E2E（`fixes-e2e` skill 的 `death-sync`，MP，42.21.0，沙盒一天 60 分鐘）：A 在客戶端直接 `Kill` 自己（伺服器不知道的死亡）；B 衣物防禦歸 0、
被伺服器生的 6 隻殭屍拖倒（伺服器自己處理的正常路徑）。死前由伺服器發一支拿在手上的球棒、一個背著的書包（內有鐵鎚），記下物品欄全部物品 ID；
死後 3 秒、12 秒各問一次伺服器，比對死亡點 3 格內屍體與地上的物品 ID。之後按重生、走建角三頁；A 的新角色進場後再送一次 `clientDied`，模擬重生後才到的舊回報。

| 輪次 | 伺服器 | 客戶端 |
|------|------|------|
| 對照組 A（修正檔從本輪拿掉，`ds-control-1029c`） | 12 秒時仍 `dead=false hp=1.00`，沒有 `user died`、屍體 0 | 按重生被拒（`Coop player 1/4 already exists`），`players[0]` 68 秒都是 nil，畫面全黑只剩聊天框 |
| 修正組 A（`ds-fix-1029f`，最終程式碼與情境） | `processed a death the server missed: player="test" … n=1`、`user test died at (10722,9727,0) (non pvp)`，3 秒內 `dead=true`，屍體 1 具；死前 10 件物品（含手上的球棒、書包與鐵鎚）在屍體或地上各恰一份 | 看得到屍體；`coop player=1/4 … is replacing dead player`，新角色存活 |
| 修正組 A 的舊回報（同一輪） | 換上新角色 0.30 秒後收到，`ignored a death report for a character alive 0.001 game hours (< 0.200)`；3 秒後新角色仍 `dead=false hp=1.00` | 新角色存活 |
| 修正組 B（同一輪） | 伺服器自己寫 `user test2 died`，沒有補丁行，屍體 1 具；10 件物品各恰一份 | 看得到屍體；重生正常 |

前提（NEED）都成立：伺服器與客戶端都拿著球棒、A 死前出生已 0.39 遊戲小時（門檻 0.200）。`SERVER STARTED` 之後只有 B 重生時、B 屍體被殭屍啃食的
原版 `ReceiveEatBody: zombie … not found`（6 行；對照組沒有 B 就沒有），沒有其他例外。同一份程式碼先跑過 `ds-fix-1029d`（沒發球棒、書包）與
`ds-fix-1029e`（arm 步驟還沒有 NEED），結果相同。死後 3 秒與 12 秒兩次查詢之間（伺服器時間相隔約 9.5 秒）存活時數增加 0.064 遊戲小時＝一遊戲小時
約 149 秒，和沙盒換算相符。更早的 `ds-fix-1029a`～`c` 是舊版（沒有存活時數這道、或用死亡點距離），結果不再引用。

42.22.2（2026-11-10，同一份情境加上「A 先活過最小存活時間」的等待；這次用的伺服器範本一天 90 分鐘，門檻 0.133 遊戲小時）：

- 對照組 `fx4222-death-ctl`：伺服器角色 12 秒時仍 `dead=false hp=1.00`、屍體 0；按重生被拒（`Coop player 1/4 already exists`），`players[0]` 68 秒都是 nil。
  原版在 42.22.2 沒有修這條。（這一輪的 RESULT 是 `INCONCLUSIVE`：當時情境還沒有那段等待，A 的存活時間前提不成立；這個前提只影響修正組。）
- 修正組 `fx4222-death-fix2`：A 7 項、B 6 項全過。A：`processed a death the server missed … n=1`、`user test died at (10722,9727,0) (non pvp)`、屍體 1 具、
  12 件物品各恰一份、重生正常，舊回報 `ignored … alive 0.001 game hours (< 0.133)`。B 走原版路徑、沒有補丁行，14 件物品各恰一份。
- 42.22 的伺服器 `die()` 改呼叫 `dropHeldItemsServer()`（`IsoGameCharacter.java:14872-14892`），手上的東西照樣掉在地上、物品守恆不變；
  `GameServer.java:905-916` 新增「延遲斷線佇列裡已死亡的玩家補 `die()`」，和本修復不衝突（本修復只處理伺服器上還活著的角色）。

### 可退場條件

官方讓伺服器處理客戶端判定的死亡（例如拖倒致死改由伺服器判定，或客戶端死亡時送死亡封包），或 `ConnectCoopPacket` 遇到舊角色還活著時
改成替它處理死亡。`check_vanilla_alignment.py` 的「成因」或「後果」轉 CHANGED 時，重跑 E2E `death-sync` 的對照組：客戶端單方面死亡後，
伺服器自己就有 `user died` 與屍體、重生正常，就移出本檔。

---

## MDFX_SprintDeathGuard — 多人遊戲衝刺中死亡：沒有屍體，身上的東西全部不見

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_SprintDeathGuard.lua`（`42.23.0-0.36.0` 起） |
| 影響版本 | Build 42.23.0 實測（反編譯快照 `42.23.0-20261214`）；更早的版本沒有實測 |
| 端 | 多人伺服器（`isServer()` 閘門；單人與多人客戶端不安裝。單人沒有測；讀碼：單人死後會清掉移動旗標、離得開衝刺，`IsoPlayer.java:6999-7009`） |
| 類型 | 原版**動作轉換缺口**：站、走、跑、衝刺裡，只有衝刺死了不會倒地 |
| 狀態 | **現役**（`42.23.0-0.36.0` 起） |

### 症狀

多人遊戲裡按住衝刺時死亡（實測流血致死與生命直接歸零），畫面照常顯示死亡、也能重生，但走回死亡地點沒有屍體，
穿著的衣服、背包和裡面的東西全部不見，只剩手上拿的掉在地上。站著、走路、跑步、開車時死亡都有屍體。

正式服實例：同一位玩家 2026-10-31 在 (7916,11452)、2026-11-01 在 (7816,11259)，兩次都是衝刺中死亡，都沒有屍體。

### 根因

1. 這種死法要等角色走到「躺在地上」的動作，伺服器才建屍體：`PlayerOnGroundState.execute` 對死者呼叫 `die()`（`PlayerOnGroundState.java:29-31`），
   `die()` 才 `becomeCorpse`（`IsoGameCharacter.java:14774-14792`）。
2. 站著、走路、跑步、受擊等動作都有「死了就倒下」的轉換（`media/actiongroups/player/<動作>/to_falldown.xml`，條件 `bDead`）；
   `sprint/` 沒有 `to_falldown.xml` 也沒有 `to_onground.xml`。沒有別的事（受擊、撞牆、墜落）打斷時，離開衝刺要靠
   `to_movement`／`to_run`／`to_strafe`（要 `isSprinting` 為 false）或 `to_idle`（要 `isMoving` 為 false）。
3. 這兩個旗標在死後都不會變：`IsoPlayer.updateRemotePlayer` 對死者直接返回（`IsoPlayer.java:6721-6723`），`isMoving` 停在死前那一刻；
   `isSprinting` 停在客戶端送來的值，死後送來的也還是 true（`NetworkPlayerVariables.java:23,52`，送和收都不看死活）。伺服器上的角色就一直「死著衝刺」，
   等玩家重生、舊角色被移除時，身上的東西跟著消失。

### 修法

伺服器每 tick 看一遍線上玩家。已經死亡、還在衝刺、屍體還沒建、也還沒倒下的角色，用原版的 `setAllowSprint(false)` 取消衝刺許可。
`isSprinting()` 沒有許可就一律回 false（`IsoGameCharacter.java:13436-13447`），伺服器下一次更新時依原版路徑離開衝刺、倒下、建屍體。
客戶端之後再送來衝刺旗標也沒有用，因為許可已經關掉。

- 屍體建好，或角色離線、被新角色換掉：從名單移除。
- 還沒倒完就被救活（例如管理員替他開無敵；血量剛好歸零後，健康面板的「全身補滿」在伺服器上救不活）：把許可還回去，照常能衝刺。
- 許可本來就關著的角色 `isSprinting()` 一定是 false，不會進名單，也就不會被多給一次許可。
- 已經在 `falldown`／`onground` 的不碰：這兩個動作不會回到衝刺，最後都會走到 `die()`。官方補上轉換之後，看到死者時多半已經在倒，本修復就不介入、不印東西；
  萬一搶先一步，也只是關掉死者的許可。
- 別的 MOD 又把死者的許可打開：再關一次，同一次死亡只記一行。別的 MOD 剛好也在這段時間決定不准他衝刺的話，救活時會被本修復打開（原版沒有這種情況）。
- 不碰生命值、不自己 `die()`、不自己建屍體：物品只走原版那一次建屍流程。
- 事件或玩家清單的形狀不符就印 `NOT installed`、不安裝；執行中出錯（例如角色上的方法被改名）就停用，把還沒歸還的許可還回去，也不再留著那些角色。
- 和 `MDFX_DeathSync` 各自獨立：另一個檔案、另一份計數和 log 額度，其中一個出錯或停用都不影響另一個。

沒有選「直接設 `setSprinting(false)`」：客戶端還在送衝刺旗標，伺服器變慢時會被下一個封包蓋回去。沒有選「自己呼叫 `die()`」：
那會跳過倒地動作，等於多一條建屍體的路徑。

### 與原版的差異

衝刺中死亡從「沒有屍體、東西全部消失」改成和其他死亡一樣倒下、留下屍體。使用者 2026-12-24 同意（卡 #583）。
活著的角色、其他動作中的死亡、重生後的新角色都和原版相同。

### 診斷 log（伺服器）

- `[MinidoracatFixes] MDFX_SprintDeathGuard let a character who died while sprinting fall down: player="<名>" x= y= z= n=`：讓一位衝刺中死亡的角色倒下，`n` 是這次開機的累計。
- `[MinidoracatFixes] MDFX_SprintDeathGuard gave sprinting back to a revived character: player="<名>" …`：還沒倒完就被救活，許可已歸還。
- 兩種訊息各最多 20 行，超過各印一次 `reached LOG_LIMIT`、照樣處理。每一行都是一次衝刺中死亡，拿來數頻率，所以不照「一 session 一次」；
  它只表示已取消衝刺，不表示屍體已經建好。
- `disabled after an internal error (vanilla behaviour from here on)`：執行中出錯，之後照原版。

### 已知限制

- 已經發生過的救不回來：東西在舊角色移除時就沒了。
- 建屍體比站著死慢一點，因為要先離開衝刺再倒下（讀數見「驗證」）；玩家在屍體建好之前就完成重生或斷線的話，結果照原版。重生鈕在死亡 3 秒後才出現。
- 沒有測斷線：站著死亡時，屍體建好前就斷線也有同樣的空檔（讀碼，`GameServer.java:2545-2566` 移除角色時不補 `die()`；PvP 倒數中的延遲斷線會補，`:903-910`）。
- 衝刺以外、同樣沒有倒地轉換的動作（翻籬笆、爬繩、爬窗等）不在範圍，沒有測。

### 驗證

`lua scripts/test_sprint_death_guard.lua`：假引擎照快照模擬許可、衝刺旗標、動作轉換與 `die()`；`--mutants` 逐一抽掉每道檢查。

`python scripts/check_vanilla_alignment.py` 登記 12 條：成因（`sprint/` 沒有死亡轉換、死後照樣送出與收下衝刺旗標、伺服器不更新死者的移動）、
依賴（`movement`／`run` 看到 `bDead` 會倒下、`falldown`／`onground` 不會回到衝刺、`onground` 才 `die()`、許可與 `isSprinting()` 的關係、玩家清單）。
官方可能用指紋沒看的方法修好（例如客戶端死亡時清掉衝刺旗標），所以遊戲更新後也要照「可退場條件」實測一次，不能只看指紋。

**實機**（2026-12-24，9950X3D，42.23.0 專用伺服器＋1 個客戶端，沒有真實網路延遲；地點是馬路 `10589,9900` 往南。建屍時間從伺服器判定死亡算起，
距離是伺服器判定死亡的位置到屍體）：

| 情境 | 次數 | 結果 | 建屍時間 | 距離 |
|------|------|------|----------|------|
| 修改前，衝刺（`fx583-b1`） | 1 | 沒有屍體，12 件只剩手上的球棒在地上；伺服器上的死者往前跑到角色被換掉為止 | — | 75.8 格 |
| 衝刺（`fx583-n1`、`fx583-r1` 三次、`fx583-r6`） | 5 | 5／5 各一具屍體，0 件不見、0 件重複 | 1096～1254 ms | 0.93～0.98 格 |
| 衝刺，伺服器每個 tick 多卡 300 ms（`fx583-n2`、`fx583-r2` 前兩次、`fx583-s1` 三次） | 6 | 6／6 各一具屍體，0 件不見、0 件重複 | 2729～3409 ms | 0.94～0.96 格 |
| 死後被救活，再衝刺死一次（`fx583-r3`：剛關掉許可、已在倒地各一次） | 2 | 2／2 約 0.1 秒後恢復存活、許可歸還、能再衝刺；再死都有一具屍體，0 件不見、0 件重複 | 1100 ms | 0.96、0.98 格 |
| 站著、走路、跑步（`fx583-r4`） | 各 1 | 都有一具屍體，0 件不見、0 件重複，本修復沒有介入 | 898～902 ms | 0.02～0.29 格 |
| 開車中流血死亡（`fx583-r5`） | 1 | 同上 | 101 ms | 1.56 格 |
| 車禍（剩 3 點血撞上貨車，時速 50.9→1.4、50.6→1.2，`fx583-s2`） | 2 | 2／2 同上 | 895、1000 ms | 0.33、0.23 格 |
| 跑步、走路，伺服器每個 tick 多卡 300 ms（`fx583-s4`） | 各 1 | 同上 | 2443、2427 ms | 0.02、0.18 格 |

- 伺服器變慢時，玩家自己的畫面走在伺服器前面，所以屍體會落在他看到自己倒下的位置後方：衝刺 2.53～5.45 格，沒有本修復介入的跑步 3.13 格、走路 2.02 格也一樣。正常速度下是 0～0.53 格。
- `fx583-r2` 第三次（同樣多卡 300 ms）不列入上表：角色在起跑前被殭屍咬傷感染，屍體 3 秒時在、15 件都在，之後照原版變成殭屍站起來，身上 14 件跟著走
  （伺服器印 `shared-descriptor: added`，12 秒的截圖是屍體原位站著一隻殭屍、旁邊是掉在地上的球棒；`IsoDeadBody.java:1945-1971` 把整個容器交給殭屍）。殭屍身上的物品沒有逐件清點。
- `fx583-r5` 的車禍不算數：車子偏離、沒撞到貨車。

和食譜剪報、筆記本鎖頭併成同一版後再跑（2026-12-25，`fx589-sd-a`，衝刺 2 次）：2／2 各一具屍體，0 件不見、0 件重複，建屍都是 1098 ms，距離 0.93、0.98 格。

修改後每次衝刺死亡重生的新角色，在伺服器上都能正常衝刺。同一版的 `death-sync`（黑畫面修復，2 個客戶端，`fx583-nds`）PASS，A 7 項、B 6 項。
每個 tick 的成本（伺服器上的 Kahlua，`fx583-n1`、`fx583-r1`）：1 人 0.6～0.8、32 人 8.5、100 人 25.5～27.0 微秒；伺服器每秒約 10 個 tick。

### 可退場條件

官方讓衝刺中的死者也會倒下（`sprint/` 加上 `to_falldown.xml`，或死後不再算衝刺）。遊戲更新後，或 `check_vanilla_alignment.py` 的「成因」轉 CHANGED 時，
把本檔拿掉跑一次衝刺死亡：伺服器有屍體、東西都在，就移出本檔。官方修好之後本檔還在也不會出事，只是不再介入。

---

## MDFX_HealthCheatPermission — 強化多人伺服器對健康作弊（管理員功能）的驗證

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_HealthCheatPermission.lua` |
| 影響版本 | Build 42.21.0 實測（原版 `media/lua/server/ClientCommands.lua` sha256 `c9de3d3024a46e2b…`；反編譯快照 `42.21.0-20260928`） |
| 端 | 多人伺服器（dedicated server 與合作主機的伺服器程序；本檔放 `shared/` 只為了比原版 `server/` 先載入，客戶端與單人不作用） |
| 類型 | 原版**伺服器指令的驗證缺口**：沒有 `UseHealthCheat` 的寄件者不能用健康作弊；參數不對不再讓原版丟錯 |
| 狀態 | **現役**（42.21.0-0.17.0 起） |
| 官方回報 | [#103725](https://theindiestone.com/forums/topic/103725-x/)（2026-12-03 開串） |

> 本條是安全修正：依家族保密規則（`pz-family-docs/conventions.md`「保密紅線」與內容歸宿表），原版缺口的細節、繞過方式與正式服紀錄只寫在本機知識庫，
> 這裡只記修法、驗證與退場條件。

### 症狀

- 多人伺服器上有人像無敵一樣、被咬也不感染，或玩家無故受傷；伺服器記錄裡，沒有管理員權限的帳號送過健康作弊。
- 參數不對的健康作弊請求讓伺服器丟 Lua 錯誤。

### 根因（行號為 42.21.0 原版 Lua）

- 原版處理健康作弊的伺服器指令（`ClientCommands.lua:474-627`）驗證不完整，參數也沒檢查。
- 合法的寄件者有兩種：管理員對自己作弊時送 `onHealthCheatCurrentPlayer`；管理員對別人作弊時送 `onHealthCheat`，伺服器檢查管理員權限後把同一份參數轉給目標的客戶端
  （`:477`），目標的客戶端再替自己送 `onHealthCheatCurrentPlayer`（`ISHealthPanel.lua:329-332` → `:1964-1969` → `:191-195`，`id` 是自己）。
  第二種的寄件者是沒有權限的目標本人，所以不能只看寄件者有沒有權限：直接擋掉會讓管理員對別人的健康作弊失效。

### 修法

- **掛點**：原版的 `Commands` 是檔內 local，拿不到單一指令；改包整支分派器 `ClientCommands.OnClientCommand`（`:1296-1307`）。本檔放 `shared/`，
  專用伺服器先載入全部 `shared/` 再載入 `server/`（`GameServer.java:1469-1471`），所以早於原版檔：載入時暫換 `Events.OnClientCommand.Add`
  （`Events.X` 是一般 Lua 表，`Event.java:78-83`），以 `getFilenameOfClosure`（`LuaManager.java:7345-7347`）認出原版 `server/ClientCommands.lua`
  傳進來的函式（路徑不含 `/mods/`；別的 MOD 蓋掉這個檔時不包），換成包裝再交給引擎；其他函式原樣轉交。`OnGameBoot` 換回 `Add`，原版檔恰好登記一支才啟用，
  否則印 `NOT installed`、包裝照原版轉交。沿用 `MinidoracatServerPatchFor42` 的 `MSP_SemiTruckRestoreThrottle` 攔截註冊的做法。
- **包裝只看 `player` 模組的兩個指令**，其餘（含別的模組的同名指令）原樣交給原版，參數表不換：
  - 寄件者的角色有 `UseHealthCheat` 就照原版，`onHealthCheat` 另外給目標記一張轉送票（部位、action、時間）。沒有就拒絕，不改任何人
    （`onHealthCheat` 也由本補丁拒絕並記一行，`42.23.0-0.34.0` 起；之前沒有權限的照原版處理）。
  - 例外：沒有權限的人送 `onHealthCheatCurrentPlayer` 時，放行管理員轉給他的那一筆：`args.id` 是寄件者自己、部位與 action 和票上的相同、
    轉送後 `TICKET_MS`（30 秒）內。票只用一次，寄件者有權限時也照樣用掉（之後被撤權也不能拿來重放）。
  - 參數不合法一律拒絕、不丟錯，有權限也一樣：`args` 不是表、`args.id` 不是在線玩家的 onlineID（查到的玩家 `getOnlineID()` 要等於 `args.id`）、
    `bodyPartIndex` 不是 0～部位數-1 的整數。
- **自己的檢查包在 `pcall` 裡**：檢查本身出錯時拒絕，各印一次。原版自己的錯原樣外洩。
- **診斷**：每次拒絕一行
  `[MinidoracatFixes] MDFX_HealthCheatPermission denied onHealthCheatCurrentPlayer (no UseHealthCheat): player="<名稱>" onlineID=<n> steamid~<數字> target=<args.id> action=<action> part=<部位>.`
  （`onHealthCheat` 的寫 `denied onHealthCheat`）
  （壞參數是 `bad … (<原因>)`），每個連線（Steam 伺服器是 SteamID 加 onlineID，否則是 onlineID 加名稱）每 session 最多 `LOG_LIMIT`（20）行，超過印一次提示、照樣拒絕。不照「一 session 一次」：每一行都是一次被擋下的請求，分析 repo 拿它抓外掛。
  名稱由客戶端提供，不能當身分，認人看 `steamid~` 或 `_cmd.txt`；SteamID 是捨入值、相鄰的帳號會相同，onlineID 斷線後會給下一個人，所以額度兩個一起看。
  名稱與參數輸出前去掉控制字元與引號、最多 32 字，不能偽造 log 行。
  `steamid~` 是 `getSteamID()` 的 long 轉成 Lua double 後的值（`KahluaNumberConverter.java:106、113`），SteamID64 會被捨入到 16 的倍數；
  精確值看同一秒 `Logs/*_cmd.txt` 那一行（開頭是連線的 SteamID，`GameServer.java:2290-2305`）。非 Steam 伺服器寫 `none`。
- 攔截登記與權限檢查從 `42.23.0-0.34.0` 起搬到共用的 `MDFX_Guard`（`screenCommands`、`hasCapability`），和 `MDFX_ServerCommandGuard` 共用；權限看玩家的角色（`player:getRole():hasCapability`）。
- 形狀不符（`Events.OnClientCommand`／`OnGameBoot`、`getFilenameOfClosure`、`getPlayerByOnlineID`、`getTimestampMs`、`Capability.UseHealthCheat` 不存在）
  印 `NOT installed`、不換 `Add`。

### 與原版的差異

- 沒有 `UseHealthCheat` 的帳號不論客戶端設定，都不能再用健康作弊，改自己也一樣；管理員對自己、對別人（含轉送）照原版。
  使用者 2026-11-06 同意（`MinidoracatServerAnalyze` 交接：沒有 `UseHealthCheat` 就拒絕、壞參數也拒絕）。
- 參數不對的請求原本讓伺服器丟一次 Lua 錯誤，現在印一行 `bad …`。

### 已知限制

- 轉送路徑仍信任目標客戶端回送的那一筆：管理員轉送後 30 秒內，目標可以把這一筆換成同一部位、同一 action 的作弊（本來就是管理員要做的那一筆）。
- 管理員對分割畫面的第 2～4 位玩家作弊時，原版客戶端用第 1 位玩家回送（`ISHealthPanel.lua:1967`，原版本來就套到錯的角色），本補丁拒絕並記成第 1 位玩家的 `denied`；
  回送晚於 30 秒時也記成 `denied`。分析 `denied` 行時，之前不久有管理員送過健康作弊的（`_cmd.txt` 的 `player.onHealthCheat`；分割畫面約在同一秒、
  逾時在 30 秒以上之前；`_cmd.txt` 不記參數，對象與部位對不出來），先當成這兩種。
- log 額度實際按玩家槽（onlineID）算：分割畫面每位玩家各一份；同一帳號重連分到別的槽（Steam 伺服器）、或重生後換名（非 Steam 伺服器）可能換一份 `LOG_LIMIT`，
  每次最多 20 行。拒絕不受影響。
- 攔不到原版的登記時印 `NOT installed`、照原版：別的 MOD 整份蓋掉原版 `ClientCommands.lua`、別的 MOD 在本檔載入前就 `require` 原版檔、
  晚於本檔的 `shared/` 檔換掉 `Events.OnClientCommand.Add` 又不轉交給換掉前的函式。伺服器中途重載 Lua 後沒有再觸發 `OnGameBoot` 時不啟用。
- 只處理健康作弊；其他原版指令見 `MDFX_ServerCommandGuard`。

### 驗證

`lua scripts/test_health_cheat_permission.lua` — 99 項，全綠。假 Java 端照快照形狀模擬 `Events.X.Add`、`getFilenameOfClosure`、角色與連線的權限、
`getPlayerByOnlineID` 的數字轉換、`ArrayList.get` 的丟錯，與原版分派器（`onHealthCheat` 照 42.21 轉送的形狀）。
涵蓋：只包原版檔那一支（同目錄的原版 `VehicleCommands`、別的 MOD 的登記、MOD 蓋掉的 `ClientCommands.lua` 都原樣轉交）、`OnGameBoot` 換回 `Add`；
一般帳號改別人、改自己都拒絕並記一行；管理員對自己、對別人照原版；13 種壞參數兩個指令都拒絕、不丟錯、原版不被呼叫；
轉送：目標回送的那一筆放行一次、重放拒絕，部位不同、action 不同、拿票改別人、別人拿這張票都拒絕而且不消耗票，兩次轉送兩筆都放行、第三筆拒絕，
一般帳號送 `onHealthCheat` 拒絕、不記票，手上有票也一樣，剛好 30 秒放行、超過 1 ms 或時鐘倒退拒絕，有權限的目標回送也用掉票、撤權後重放拒絕；
其他指令與別的模組的同名指令原樣交給原版（同一張參數表）、原版的錯原樣外洩；自己的檢查出錯時兩個指令都拒絕，各印一次；
同一個連線 25 次拒絕印 20 行加一次上限提示、換名不換額度、捨入後 SteamID 相同的另一個連線與非 Steam 伺服器接手同一個 onlineID 的人照樣記，SteamID 以完整十進位輸出（不是科學記號），
參數與名稱去掉換行與引號、截到 32 字（拒絕行與上限提示都是）；
`OnGameBoot` 之前照原版；原版檔登記 0 支、2 支印 `NOT installed` 並照原版；客戶端／單人什麼都不動；缺 `getFilenameOfClosure` 印 `NOT installed`、不換 `Add`；重複載入不疊。

**mutation 驗證**（`--mutants`，43 個全部抓到）：每道防線各一個（權限、票的 id／部位／action／期限／時鐘倒退／消耗／有權限也用掉、兩個指令都要權限、只有轉送記票、
參數的表／數字／onlineID 複核／整數／上下限、計數、log 上限與額度的連線身分、參數與名稱的清理與截長、SteamID 文字化、`pcall` 與失敗時的放行方向、
啟用時機、原版登記數、`/mods/` 與檔名比對、換回 `Add`、形狀檢查、重複載入防護）。

`python scripts/check_vanilla_alignment.py` 登記 4 條：補丁前提（`onHealthCheatCurrentPlayer` 開頭的形狀）、依賴（`onHealthCheat` 的轉送條件、
分派器的呼叫形狀、全檔恰好一次 `Events.OnClientCommand.Add(ClientCommands.OnClientCommand)`、`ISHealthPanel` 回送的參數形狀與收到轉送後的呼叫、
`GameServer` 先載入 `shared/` 再載入 `server/`、`Event.register` 把 `Add` 放在一般表上），退場提示（`onHealthCheatCurrentPlayer` 裡出現權限檢查）。

實機（`fixes-e2e` skill 的 `health-cheat`，42.21.0 專用伺服器）：伺服器端安裝面 `fixes-hc-srv-1106g` 印
`MDFX_HealthCheatPermission installed (vanilla OnClientCommand dispatcher wrapped)`、沒有 `NOT installed`、`SERVER STARTED` 之後零例外。
2026-11-07 多人雙客戶端（A 管理員、B 一般帳號）：修正組 `fixes-hc-fix-1107a` 兩個客戶端都 `RESULT PASS`（A 8 個 CHECK、B 7 個），
伺服器的拒絕與壞參數 log 行數符合 skill 的判定，`SERVER STARTED` 之後零例外。對照組用加入本補丁前的版本（`--rev MinidoracatFixesFor42=dc709c1`，
`fixes-hc-ctl-1107a`）：`RESULT FAIL class=check`，原版缺口重現，壞參數讓伺服器丟 Lua 錯誤。

### 42.22 對版

42.22 官方已在原版指令補上權限驗證，管理員對別人用健康面板時也改由伺服器直接處理；細節照保密規則只寫在本機知識庫
`server-commands.md`。參數仍沒有驗證：2026-11-10 實機 `fx4222-hc-ctl`（42.22.2、修正檔拿掉）一般帳號改不了別人與自己，
但管理員送出 5 個參數不對的請求後，伺服器的 Lua 錯誤計數由 0 增加到 20。本修復在 42.22.2 照樣安裝（分派器形狀沒變），被拒的請求照樣記一行、
參數不對照樣擋下；轉送票只在 42.21 有作用。退場條件還沒達成，照舊保留。`check_vanilla_alignment.py` 把權限檢查改登記成 retired 指紋（官方驗證還在）。

修正組實機（2026-11-10，42.22.2，`fx4222-hc-fix`，情境已照 42.22 的原版行為改寫）：兩個客戶端 `RESULT PASS`（管理員 8 項、一般帳號 7 項）；
5 個參數不對的請求伺服器 Lua 錯誤 0 → 0、各記一行；一般帳號的請求被拒並記錄；管理員對自己、對別人照原版生效。
已知差異：管理員剛對某位玩家用過健康面板後 30 秒內，那位玩家自己送出同部位、同動作的請求時，本修復把它當成 42.21 的轉送交給原版，
原版照樣拒絕（不改任何人），只是這一筆不記 `denied`。

### 可退場條件

官方讓 `onHealthCheat` 與 `onHealthCheatCurrentPlayer` 自己驗證權限與參數（42.22 的狀態見上一節）。
`check_vanilla_alignment.py` 的前提條目轉 CHANGED 或退場提示出現時，
重跑 E2E `health-cheat` 拿掉修正檔的那一輪：一般帳號改不了別人、管理員三項照樣過、壞參數不丟錯，就移出本檔。

## MDFX_ServerCommandGuard — 強化多人伺服器對原版客戶端指令的驗證

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_ServerCommandGuard.lua`（共用的攔截與權限檢查在 `shared/Fixes/MDFX_Guard.lua`） |
| 影響版本 | Build 42.23.0（原版 `media/lua/server/` 的指令處理器；反編譯快照 `42.23.0-20261214`） |
| 端 | 多人伺服器（dedicated server 與合作主機的伺服器程序；放 `shared/` 只為了比原版 `server/` 先載入，客戶端與單人不作用） |
| 類型 | 強化伺服器端驗證：執行原版客戶端指令前，照原版介面的條件再檢查一次 |
| 狀態 | **現役**（`42.23.0-0.34.0` 起） |

> 本條是安全修正：依家族保密規則（`pz-family-docs/conventions.md`「保密紅線」與內容歸宿表），原版缺口的細節只寫在本機知識庫，
> 這裡只記修法、驗證與退場條件。逐條規則看程式裡的 `DISPATCHERS`、`COMMAND_TABLES` 與 `COMMAND_FUNCTIONS`。

### 根因

原版多人伺服器對部分客戶端指令的驗證不完整。

### 修法

- **四類檢查**：
  - 本人：指令裡的角色必須是送指令的人。
  - 權限：管理員與除錯功能看那項功能對應的管理權限；42.23 原版已經沒有任何地方送出的舊指令要 `AddItem`。
  - 距離：手邊（格子中心 8 格內、同一層樓）、車邊（坐在那台車上，或離車身 10 格內、同一層樓）、載入範圍（兩軸各 120 格內、不看樓層）。
    載入範圍算同一條連線的任一角色（分割畫面）。手邊的座標只收整數（原版送的都是），量到的才是引擎會動到的那一格。有原版維修作弊權限的帳號不受車邊的距離限制，有農作作弊權限的帳號不受澆水的距離限制（座標照樣要是整數，否則原因寫 `bad square`）。
  - 狀態：清空垃圾桶照伺服器選項 `TrashDeleteAll`；脫鉤的車要真的有拖掛；遙控器要配對過。
- **120 格的依據**：客戶端靜止時載入到約 80 格，車速 150 km/h 時正前方約 110 格（`IsoChunkMap.java:99-112`、`:867-880`）。這是寬鬆門檻，不是引擎的硬上限。
- **掛點**：
  - 四支原版檔（`ClientCommands.lua`、`Vehicles/VehicleCommands.lua`、`Camping/camping_tent.lua`、`Foraging/forageServer.lua`）的 `OnClientCommand` 分派器，
    由 `MDFX_Guard.screenCommands` 在載入時攔下登記、換成包裝（做法同 `MDFX_HealthCheatPermission`，兩支修復共用同一次攔截）。每支檔各自恰好登記一支才啟用。
  - 農作、陷阱、營火、飼料槽走全域物件系統、不經過 `OnClientCommand`：`OnGameBoot` 時包 `SFarmingSystemCommands`、`STrapSystemCommands` 的欄位，
    與全域函式 `SCampfireSystemCommand`、`SFeedingTroughSystemCommand`。
- **沒有列的指令原樣交給原版，通過的指令也是同一張參數表**；目標不存在（車、動物查不到）照原版。
- **自己的檢查出錯**：本人與權限的拒絕，其餘照原版；每條規則各印一次。寫拒絕 log 出錯時照樣拒絕。原版自己的錯原樣外洩。
- **車的樓層**看 `getMovingSquare()`：伺服器收到車的物理封包到下一次更新之間，`getZ()` 是公尺（`VehiclePhysicsPacket.java:146-160`）。
- **爐子**：拒絕時另把參數的座標改成不存在的第 99 層。引擎把同一張參數表傳給每個監聽，排在後面、以為原版已經執行過的監聽（安全屋 MOD 會把爐子切回去）才不會動到一座沒被切換過的爐子。
- **診斷**：每次拒絕一行
  `[MinidoracatFixes] MDFX_ServerCommandGuard denied <模組>.<指令> (<原因>): player="<名稱>" onlineID=<n> steamid~<數字> at=<x>,<y>,<z> target: <參數裡的目標>.`
  每個連線每 session 最多 20 行，超過印一次提示、照樣拒絕。名稱與參數的清理、額度的算法同 `MDFX_HealthCheatPermission`。
  沒有拖掛的車收到脫鉤只是不執行、不記：原版自己就會送（接拖車做到一半取消）。
- 裝好時印 `MDFX_ServerCommandGuard installed on 8 of 8 vanilla command handlers.`；形狀不符的那一支印 `NOT installed for …`、照原版，其餘照常。

### 與原版的差異

- 不符合上面條件的請求被拒絕、什麼都不做。一般操作的結果和原版相同，管理員的選單也是；其他管理職位的部分除錯選項即使在選單上看得到，也要有對應的管理權限才會生效。
- 原版已經沒有送出端的舊指令，一般帳號不能再用。其他 MOD 借用原版農作、陷阱、營火、飼料槽、覓食或帳篷的舊指令替一般玩家做事時會被拒絕。
- 使用者 2026-12-23 同意（卡 #527）。

### 已知限制

- 距離用伺服器當下知道的角色位置：死亡後畫面跟著屍變的自己走遠、剛傳送的瞬間，或開著動物改名視窗走超過 120 格時，那一次會被拒絕。
- 攔不到原版的登記時印 `NOT installed`、那支檔照原版：別的 MOD 整份蓋掉原版檔，或在本檔載入前就 `require` 原版檔。
- 參數的數值上限不檢查，照原版。
- 分割畫面時在線上改權限，原版只更新指令點名的那位玩家的角色（`GameServer.java:3547-3570`）；同一台電腦的其他幾位要重新連線，`MDFX_HealthCheatPermission` 與本修復才看得到新權限。

### 驗證

`lua scripts/test_server_command_guard.lua` — 499 項，全綠。假 Java 端與原版分派器照 42.23.0 的形狀模擬，不載原版檔；原版本身的形狀由下面的 alignment 管。
每條規則都驗：不符合的拒絕、原版沒有被呼叫；符合的照原版、同一張參數表；門檻的兩側（8／8.1 格、10／10.1 格、120／120.01 格）、樓層、分割畫面的第 1 與第 4 個角色、
非數字、小數、無限大與 NaN 的座標、找不到的車與動物、檢查本身或寫 log 出錯時的方向、log 額度、形狀不符時照原版、和 `MDFX_HealthCheatPermission` 一起載入。每次送出都確認沒有預期外的錯誤、原版最多執行一次、收到的是原來那個指令、角色與參數表。

**mutation 驗證**（`--mutants`，先確認基準全綠，141 個全部抓到）：每條規則、每個門檻、每個放行方向、掛點與形狀檢查各一個。

`python scripts/check_vanilla_alignment.py` 登記每條指令的本體指紋（切 token 後的雜湊：官方改了哪一條就轉紅，重審那條規則）、四支分派器與系統呼叫的形狀、用到的引擎方法。送出端沒有登記，只有送出端改動時不會轉紅，遊戲更新時要人工重看。

**實機**（2026-12-23，9950X3D，遊戲 42.23.0，家族 E2E `server-guard`：一個管理員、一個一般帳號，同裝 Tesla 與安全屋 MOD；`cg527z-server-guard-1223-141111-f2095c`，兩邊 `RESULT PASS`，52＋207 項檢查）：

| 情境 | 結果 |
|------|------|
| 一般帳號在約 7900 格外逐條送 60 筆 | 60 筆各使拒絕計數加 1，伺服器上的測試物件都沒變，Lua 錯誤 0；這條連線全程恰 20 行拒絕 log 加一次上限提示 |
| 四種內建角色各走同一組 12 個管理與除錯動作（多數呼叫原版選單的函式） | 管理員 12 個都沒被拒絕；協管 11 個沒被拒絕、1 個缺對應權限被拒；gm 與一般帳號只有權限不足的被拒。有追蹤狀態的物件都符合預期 |
| 爐子 | 旁邊（8 格內）照常開；約 34 格外被拒、爐子不變。圈成安全屋後：遠處被拒、安全屋沒有還原動作；旁邊由安全屋還原 |
| 一般操作 | 站二樓對 12.5 格外街上的車窗造成傷害、24 隻殭屍踩田（81 株踩爛 12 株）、調車燈、澆水、替雞舍與拖車裡的動物改名、脫鉤再掛上、53 呎拖車從駕駛座掛上與脫開：拒絕 0 次、都生效 |

`SERVER STARTED` 之後伺服器零例外，沒有 `NOT installed`。同一版的 `health-cheat`（A 8 項、B 9 項）與 `farming-destroy`（8 項）PASS。原版對照組（`--define mode=control`）跑完同一套流程。

### 可退場條件

官方逐條補上寄件者、權限、距離或狀態檢查；補一條、拿掉一條，全部補完就移出本檔。遊戲更新後 `check_vanilla_alignment.py` 的指令指紋轉 CHANGED 時，
用 `server-guard --define mode=control` 對照原版。

## MDFX_ClientLogGuard — 強化多人伺服器對客戶端送來的紀錄的驗證

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_ClientLogGuard.lua` |
| 影響版本 | Build 42.23.0（原版 `media/lua/shared/Logs/ISLogSystem.lua`；反編譯快照 `42.23.0-20261214`） |
| 端 | 多人伺服器（dedicated server 與合作主機的伺服器程序；`isServer()` 閘門，客戶端與單人不作用） |
| 類型 | 強化伺服器端驗證：限制客戶端送來的紀錄寫到哪個檔、寫多少 |
| 狀態 | **現役**（`42.23.0-0.35.0` 起） |

> 本條是安全修正：依家族保密規則（`pz-family-docs/conventions.md`「保密紅線」與內容歸宿表），原版缺口的細節只寫在本機知識庫，
> 這裡只記修法、驗證與退場條件。

### 根因

多人遊戲的動作紀錄（`ClientActionLog`）與技能紀錄（`PerkLog`）由客戶端送來、伺服器寫檔，原版伺服器對它們的驗證不完整。

### 修法

- **掛點**：原版在 `shared/` 就登記了 `ISLogSystem.OnClientCommand`。先登記包裝、再移除原版那支，`ISLogSystem.OnClientCommand` 也換成包裝；
  通過的照樣交給原版那支寫。原版那支要是原版檔定義的（`getFilenameOfClosure`）才安裝，否則印 `NOT installed`、照原版。
- **檔名**：
  - `ClientActionLog`、`PerkLog` 照寫；大小寫寫法不同時用原版的寫法。
  - 伺服器自己的紀錄檔名拒絕，管理員也一樣。
  - 其他名稱寫到 `FromClient_<名稱>`，和伺服器端的檔分開。只收 ASCII 英數、空白、底線、點、連字號，最長 64 字、結尾不是點或空白。
    每個帳號每次開機最多 3 個新檔、全場 20 個。
- **內容**：換行與其他控制字元改成空白，一筆就是一行；超過 4096 字（含標記）截斷，結尾註明 `[truncated]`。
- **用量**：每個帳號 600 行、每分鐘回補 600 行；500000 字、每小時回補 100000 字（每行另計 32 字）。用完的那一行不寫。
  Steam 伺服器以 SteamID 計，重新連線不重算；沒有 SteamID 時以連線槽計。
- **診斷**：拒絕時一行
  `[MinidoracatFixes] MDFX_ClientLogGuard denied <原因> "<檔名>" player="<名稱>" onlineID=<n> steamid~<數字>.`
  每個連線最多 20 行、全場最多 500 行，到了各印一次提示、照樣拒絕。不印紀錄的內容。
- 自己的檢查出錯時那一行不寫（印一次）；原版自己的錯原樣外洩。裝好時印 `MDFX_ClientLogGuard installed.`。

### 上限的依據

依一台多人伺服器兩週的紀錄定（2026-12-23 量，數字在本機知識庫）。「平常的最大值」是照每一行的時間重播，不漏任何一行需要的額度：

| 項目 | 上限 | 是平常最大值的幾倍 |
|---|---|---|
| 單行 | 4096 字 | 7.6 倍 |
| 行數 | 600 行，每分鐘回補 600 行 | 6.2 倍 |
| 字數 | 500000 字，每小時回補 100000 字 | 15 倍 |
| 新檔案 | 每個帳號 3 個、全場 20 個 | 平常沒有人用到 |

- 伺服器把搬物品（`ISInventoryTransferAction`）也列入 `ClientActionLogs` 時，測試機用程式連續搬 61.7 秒寫 596 行，低於上限；一直維持這個速率的話，推算約 7 分鐘會先用完字數（以每行 100 字計，沒有實測；同方向連續搬運原版會併成一行，一般玩家遠低於此）。

### 與原版的差異

- 伺服器自己的紀錄檔名不收、自訂檔名多了前綴、換行變空白、過長截斷、超過用量不寫。原版兩個紀錄檔的一般內容和原版相同。
- 使用者 2026-12-23 同意（卡 #527 的決定，卡 #541 實作）。

### 已知限制

- 內容由客戶端產生，伺服器沒辦法核對，不能當唯一證據。
- 用量用完時 `ClientActionLog`、`PerkLog` 也不寫，等回補。用量是每個帳號各自算，不是整個檔案的上限；新檔案的名額不回補，重啟伺服器才重算。
- SteamID 在伺服器的 Lua 裡是近似值，號碼相近的帳號可能共用一份額度。沒有 SteamID 時，下一個用同一個連線槽的人接著用剩下的額度。
- 別的 MOD 蓋掉原版 `ISLogSystem.lua` 或先換掉 `ISLogSystem.OnClientCommand` 時不安裝；別的 MOD 自己登記的 `OnClientCommand` 不經過這裡。

### 驗證

`lua scripts/test_client_log_guard.lua` — 67 項，全綠；載入本機遊戲的原版 `ISLogSystem.lua`，判定看最後寫進檔案的內容。**mutation 驗證**（`--mutants`）：70 個全部抓到。

`python scripts/check_vanilla_alignment.py` 登記原版的收檔函式與登記方式、兩個紀錄的送出端、寫檔入口、檔案大小與 `Events.X.Remove`。

**實機**（2026-12-23，42.23.0，專用伺服器、不經 Steam、兩個客戶端，`fx541-fix-1223c`，PASS：管理員 10 步 6 項、一般帳號 26 步 28 項，開服後例外 0）：
兩人同時連續搬物品，61.7 秒共寫 1200 行，一行都沒拒；一般帳號送不合格的檔名與指令全部不寫、伺服器自己的檔不變；
短行連送 900 筆拒 212 筆、最長 4096 字；用完額度後管理員照寫，等回補後自己也照寫。
健康作弊防護回歸 `fx541-hc-1223a` 同日 PASS（8 項、9 項）。

### 可退場條件

官方讓伺服器自己限制客戶端能寫的檔名與用量。`check_vanilla_alignment.py` 的 `ISLogSystem.lua` 指紋轉 CHANGED 時重審。

## MDFX_VehicleSinkGuard — 多人遊戲開車時車掉到地板下（畫面全黑、車陷在地下、重登也一樣）

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_VehicleSinkGuard.lua` |
| 影響版本 | Build 42.22.2 實測（反編譯快照 `42.22.2-20261109`；`BaseVehicle.update` 的寫法 42.21 相同） |
| 端 | 多人遊戲的客戶端（`isClient()`；單人與伺服器不作用） |
| 類型 | 原版**不把掉到地板下的車放回地面**；事後放回，不處理車為什麼掉下去 |
| 狀態 | **現役**（`42.22.2-0.18.0` 起） |

### 症狀

- 多人遊戲開車時（高速行駛、碰撞，或畫面突然被拉回之後）畫面突然全黑，只剩介面與小地圖。
- 下車後車身陷在地面下、上不去；重新登入也一樣。
- 玩家回報紀錄與成因分析在 `MinidoracatServerAnalyze` 的事件報告（2026-11-10）。

### 根因（行號為 42.22.2 反編譯快照）

- 多人遊戲裡，車的物理只在駕駛（或開車撞到它的人）的客戶端算（`isLocalPhysicSim()`：授權 `Local`／`LocalCollide`）；伺服器照收客戶端回報的位置與高度
  （`VehiclePhysicsPacket.processServer` 直接寫入，沒有夾樓層）。
- 原生物理在一次碰撞、或車被拉到地面碰撞體還沒建好的地方時，可能把車推到地板下。`BaseVehicle.update()`（`BaseVehicle.java:3402-3451`）只用物理高度
  推算樓層，不把車放回地板以上；原版只有從存檔載入時（`BaseVehicle.load`，`:2738-2740`）把高度夾在樓層地板以上。
- 坐在車上時鏡頭跟著車的物理高度，原點在地板下就全黑；車一路往下掉（對照組 5 秒掉到 −145），伺服器照那個高度存檔，重新登入拿到的還是地下的車。

### 修法

- **掛點**：`OnTick`（`IngameState.updateInternal` 在 `IsoWorld.update` 之後才分派，所有車的 `update` 已跑完）。只在 `isClient()` 時做事。
- **看哪些車**：`getCell():getVehicles()`（回 `Set`，用一個重複使用的 `ArrayList:addAll` 取出）裡 `isLocalPhysicSim()` 的車。
- **判定**（和 `MinidoracatJavaPatchFor42` 的客戶端修補 W65 相同）：物理原點（`getWorldTransform():getOrigin():y()`）比所在樓層地板
  （`floor(getZ()) × 2.44949`）低 0.25 以上，而且那一格 `hasFloor()`。翻覆的車（`getUpVectorDot() < 0.8`，原版 `MINIMUM_DOT_UPRIGHT`）要低於地板一層以上才處理。
- **放回**：翻覆的先用原版 `setAngles(0, 車頭角度, 0)` 扶正（車頭角度由前向量的水平分量算出，方向不變）；再把原點的高度改成放回高度，
  用原版 `setWorldTransform` 寫回（客戶端走原生 `teleportVehicle`，速度一併歸零）。水平位置不動。本機下一則車輛物理封包就把地面上的高度送給伺服器。
- **放回前先 `setPhysicsActive(true)`**（2026-11-15 起）：有駕駛而靜止滿 1 秒的車，原版會把它的物理停掉（`CarController.checkShouldBeActive` 的 `atRestTimer`）；
  停掉的車在原生端被設成 kinematic（`PZVehicle::setStatic`，42.21 native 反編譯），`teleportVehicle` 設的姿勢留不住、之後讀回的還是地板下的值
  （推測是 Bullet 每次步進從 motion state 取 kinematic 物體的姿勢；實機現象相符，沒有讀到那段原生碼）。
  不先打開的話，這種車（例：已經陷在地下、玩家坐上去發動）要等原版自己重新打開物理後才放得回去，中間每幀各介入、各記一行（實機 2～3 次）。
  診斷行的授權描述取打開物理之前的值（`static=true active=false` 表示那台車當時物理是停掉的）。
- **放回高度**：樓層地板＋原版 `CarController` 生成車輛的算法 `−min(模型偏移＋第一個輪子偏移－輪半徑, 重心偏移－車身高÷2)`，至少 0.1。
- **自保**：每幀整段 `pcall`；出錯就停用本補丁並印一次。缺 `Transform`／`Vector3f`／`ArrayList`／`OnTick` 等印 `NOT installed`、不登記。
- **診斷**：每次放回印一行 `MDFX_VehicleSinkGuard vehicle <編號> <車型> at <x>,<y> (<授權描述>): physics height … is below the floor of level …; [flipped (up …), set upright keeping its heading, ]lifted to … (#n)`，
  每次啟動最多 20 行（之後照樣放回、不再記）。使用者要能從玩家 console 統計發生次數，所以不是一個 session 一次。

### 與 W65 的差異

- **放回高度的輪半徑用上限 0.5**：Lua 讀不到 `VehicleScript.Wheel.radius`（public 實例欄位、沒有 getter；Kahlua 只曝露方法與 public static 欄位）。
  原版 130 個有輪子的車輛腳本，輪半徑乘模型縮放最大 0.273，所以車放在比停放高度略高的地方、自己落回地面。實測 SUV：停放高度 0.320、放回 0.610，約 1.4 秒落定。
  官方替 `Wheel` 加 `getRadius` 之後改讀實際值（`check_vanilla_alignment.py` 有退場提示）。
- **不另外把速度歸零**：W65 自己清速度；Lua 沒有對應的 setter，靠原生 `teleportVehicle` 清（實測放回後下一拍速度 0.1～0.2、之後靜止）。
- **並存**：裝了修補包的客戶端，W65 在車的 `update` 裡先放回，本補丁在同一幀稍後看到的高度已經正常，不介入（實機 `fxvs-w65-1110a`，見「驗證」）。

### 與原版的差異

- 掉到地板下的本機模擬車會被放回地面（原版一路往下掉）。只在原版本來就壞掉的狀態下介入；沒掉下去的車、翻覆而只低一點的車照原版。使用者 2026-11-10 同意。

### 已知限制

- 不處理車為什麼掉下去；只在掉下去之後放回，放回時車從略高於地面的地方落下。
- 原點在地板下、那一格卻沒有地板的車（地圖邊緣、還沒載入的格子）照原版。
- 已經陷在地下、沒有人在開的車不處理：它不由任何客戶端模擬，伺服器重新從存檔載入那台車時原版會夾回地板。
- 單人遊戲的車不由客戶端授權模擬（`isLocalPhysicSim()` 恆為 false），本補丁不作用。
- 伺服器端沒有等價的防護：沒裝本 MOD 的客戶端（或改過的客戶端）回報的地下高度，伺服器照收。那是 `MinidoracatJavaPatchFor42` 伺服器修補 W64 的範圍。

### 驗證

`lua scripts/test_vehicle_sink_guard.lua` — 70 項，全綠。假 Java 端照快照形狀模擬車輛（物理原點、授權、朝上程度、前向量）、`setAngles`、`setWorldTransform`、
車輛腳本與 `Set` 形狀的車輛清單。涵蓋：淺於門檻不動、剛過門檻放回、樓上的車以該層地板為準、翻覆而不到一層不動、翻覆又超過一層扶正並保留車頭方向、
沒有地板或格子沒載入不動、非本機模擬不動、單人與伺服器不動、沒有輪子的車與模型偏移缺值的放回高度、同一幀已被放回的車不再動（W65 並存）、
log 上限與上限提示、出錯後停用並只印一次、缺 API 印 `NOT installed`、重複載入不疊、物理停掉的車（假引擎裡放車不生效）先打開物理再放回。

**mutation 驗證**（`--mutants`，37 個全部抓到）：每個判定條件、每個常數、放回高度公式的每一項、扶正角度、授權過濾、`isClient` 閘門、log 上限、`pcall` 與停用、放回前打開物理各一個以上。

`python scripts/check_vanilla_alignment.py` 登記 11 條（Java 指紋）：成因兩條（`BaseVehicle.update` 恰一個 `setWorldTransform`、沒有夾高度；
`VehiclePhysicsPacket.processServer` 沒有夾樓層）、放回高度公式的來源（`CarController` 建構子）、依賴（`VehicleScript`、`Wheel`、`Transform.getOrigin`、
`IsoGridSquare.hasFloor`、`IsoCell.getVehicles` 回 `Set`、`LuaManager$Exposer` 曝露 `Transform`／`Vector3f`、`BaseVehicle.setPhysicsActive`）、前提（`OnTick` 在 `IsoWorld.update` 之後）；
退場提示：`Wheel` 出現 `getRadius`。

實機（`fixes-e2e` skill 的 `vehicle-sink`，2026-11-10，42.22.2 專用伺服器＋一個客戶端，原版伺服器、沒有任何 Java 修補）：

- 修正組 `fxvs-fix-1110b`：`RESULT PASS steps=15 checks=19`（前一輪 `fxvs-fix-1110a` 沒有行駛步驟，14 步 17 項同樣通過，下面的數字取自它）。
  怠速、正常行駛（定速開 6 秒再煞停：7.8 公尺、最高 18.2 km/h）、原點在地板下 0.10、翻覆而在地板下 1.2 都不介入；翻覆的車掉過一層（−2.475）那一幀扶正放回；
  四輪朝天、車頭 30°、高度 −20 的車下一拍回到 0.610、朝上 1.000、車頭仍 30°，守衛恰好介入一次；之後 15 秒高度 0.320、速度 0、守衛沒有再介入，
  伺服器記的高度 0.320、朝上 1.000；正的車設到地板下 0.6 下一拍放回、不扶正。每幀成本：附近 4 台車時 4 µs（參考值）。兩端沒有 `NOT installed`、沒有停用訊息。
- 對照組 `fxvs-ctl-1110a`（把本檔拿掉）：同樣設到 −20，5 秒後高度 −145.8、仍四輪朝天、速度 50，畫面全黑只剩介面。
- 與修補包並存 `fxvs-w65-1110a`（客戶端另裝 `MinidoracatJavaPatchFor42` client 包 0.3.1 的 `core`＋`client-fixes-standard`，console 有
  `[MinidoracatPatches] installed=client-fixes-standard version=v3.8`）：`RESULT PASS steps=11 checks=15`。設到 −20、四輪朝天的車下一拍回到 0.383、扶正、車頭仍 30°，
  正的車設到地板下 0.6 也下一拍放回；整輪本補丁的計數都是 0（由 W65 處理），沒有重複介入。
- 坐上駕駛座但不發動引擎的車（`fxvs-park-1110a`）：`isLocalPhysicSim()` 30 秒都是 false，不是本機模擬，本補丁不看它（這一輪因此停在情境的前置步驟，沒有做下沉）。
- 2026-11-15 物理停掉的車（42.22.2，9950X3D；情境加了 `static-sink`，並在每個設姿勢的步驟前先讓物理保持啟用）：
  已發布的 `42.22.2-0.20.0`（`c3baf74`）`fxvs-red3-vehicle-sink-1115-010659-d3c0b5` `RESULT FAIL checks=22 failed=2`：物理停掉、在地板下 0.6 的車，守衛放車後物理還是停的，
  下一幀又介入一次（共 2 次；整套回歸 `lst-fix-vehicle-sink-1114-144706-7eba4e` 同一種狀態是 3 次）。車最後都回到地面。
  加了「放回前先打開物理」之後 `fxvs-green3-vehicle-sink-1115-010701-a0460d` `RESULT PASS steps=16 checks=22`：同一種狀態恰好介入一次、放車當下物理已打開、2 秒後高度 0.320。

### 可退場條件

官方在 `BaseVehicle.update()` 把掉到地板下的車放回地面，或伺服器收車輛高度時夾樓層。`check_vanilla_alignment.py` 的兩條成因任一轉 CHANGED 時，
重跑 E2E `vehicle-sink` 的對照組（`--define mode=control`）：車自己回到地面就移出本檔。

---

## MDFX_VehicleWalkFloorGuard — 在別的樓層自動走過路之後，拖車與燒毀的車打不開維修介面

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_VehicleWalkFloorGuard.lua` |
| 影響版本 | Build 42.23.0 實測（反編譯快照 `42.23.0-20261214`）；更早的版本沒有實測 |
| 端 | 按維修的那一端：多人客戶端與單人（專用伺服器不執行 `client/`，也不替玩家算這段路） |
| 類型 | 原版**用錯樓層**：檢查車旁能不能站時，拿上一次自動走路終點的樓層，不是車的樓層 |
| 狀態 | **現役**（42.23.0-0.39.0 起） |
| 回報 | [issue #7](https://github.com/Minidoracat/MinidoracatFixesFor42/issues/7) |
| 官方回報 | [#104391](https://theindiestone.com/forums/topic/104391-x/)（2026-12-26 開串）；舊串 [#77195](https://theindiestone.com/forums/topic/77195-x/?do=findComment&comment=501215)、[#88287](https://theindiestone.com/forums/topic/88287-x/?do=findComment&comment=501217) 留言連過去 |

### 症狀

對沒有引擎蓋的車（拖車、燒毀的車）按 V 選「車輛資訊」，介面不開，人物倒退走開或停在旁邊，右下角跳錯誤。換一邊、重複按都一樣，要在一樓自動走過一次（例如右鍵「走到」）才恢復。`console.txt`：

```text
java.lang.ArrayIndexOutOfBoundsException: Array index out of range: 0
    at gnu.trove.list.array.TFloatArrayList.get
    at zombie.pathfind.PathFindBehavior2.pathToVehicleAdjacent
```

### 根因（行號為 42.23.0 反編譯快照）

1. 沒有引擎蓋的車沒有「引擎」站位，維修時改走到車身四邊之一（`ISVehicleMenu.lua:1002-1005` → `ISPathFindAction` 的 `VehicleAdjacent` → `PathFindBehavior2.pathToVehicleAdjacent`，`PathFindBehavior2.java:493-544`）。
2. 這個方法把四邊中點外 0.3 格的位置逐一拿去問能不能站（`:510`、`:517`、`:524`、`:531`），樓層用 `this.targetZ`。這時新的目的地還沒設，`targetZ` 是**上一次**自動走路的終點。有引擎蓋的車走 `pathToVehicleArea`，用的是 `vehicle.getZ()`（`:559`），所以沒事。
3. 上一次停在二樓、車在一樓：二樓那四個位置沒有地板，全部不能站，清單是空的，`locations.get(0)`（`:537`）拋例外。
4. 引擎方法拋的例外只寫進 log，不會傳回 Lua；走路動作繼續跑，人物就沿著上一次的路線走（已經走過頭，所以常常是倒退走）。
5. 樓層對、但車子四邊都被擋住時，清單一樣是空的，跳同一個錯。
6. 讀程式碼推論、沒有實測：車子四邊的正上方剛好有地板時不會跳錯，但人物會往樓上走。

### 修法

- **掛點**：引擎方法表裡的 `pathToVehicleAdjacent`（`__classmetatables[PathFindBehavior2.class].__index`）。沒有引擎蓋的車維修和其他 MOD 直接呼叫都經過這裡；別的 MOD 先把走法換掉時不會走到這裡，和載入順序無關。
- **照原版的情況**：上一次自動走路的樓層就是車的樓層，而且四邊至少一邊站得下人，原樣呼叫原版。
- **其餘的情況**：用車的樓層算出同樣四個位置，交給原版的 `pathToNearestTable`（`:283-309`，`ISPathFindAction` 的 `Nearest` 用的就是它），走到最近、走得到的一個。
- **站不了的位置也一起給**：尋路會把站不了的終點移到障礙物邊上。先篩掉的話，剩下的位置走不到時就沒有別的可選，介面又打不開。實測四邊緊貼別的車時，人物走到擋路的車旁邊、介面照樣打開；四邊都是實心木箱時走不到，走路動作照原版的方式失敗收掉，人物停在原地。
- **站不站得下**用 `IsoGameCharacter.canStandAt` 問（`IsoGameCharacter.java:13410-13414`）。它比原版這裡的檢查嚴（離牆，或離沒有地板、有實心物的格子與樓梯邊不到 0.3 格，也算站不下；`LineClearCollideMain.java:60-211`），所以它說有位置時，原版的清單一定不是空的。
- **不用 `pcall` 接原版的例外**：引擎方法的例外不會傳回 Lua，接不到。
- **自保**：自己算位置的那段在 `pcall` 裡，出錯就照原版並印一行；缺 API 印 `NOT installed`、不安裝。先換目的地再寫 log，寫 log 出錯也不影響走路。

### 與原版的差異

原本會跳錯、或走到別的樓層的情況（樓層不同、四邊都站不下）改成走到車旁，或走不到時停在原地。使用者 2026-12-25 選定（卡 #655，方案 A）。
另外三個小差異：

- 樓層對、沒有一邊寬到站得下，但至少一邊只是站得很緊（離牆、缺地板的格子、實心物或樓梯邊不到 0.3 格）時，原版會挑站得緊的那一邊，本修復改交給 `pathToNearestTable` 用同樣四個位置去找，終點可能是另一邊。
- 樓層不同、靠近人的那一邊被別的車擋住時，人物可能停在那台車旁邊，不繞到沒被擋的那一邊；介面照樣打開。原版在樓層對的時候會繞過去。
- 本修復介入、人和目的地相距不到半格、而且中間不用繞路時，原版會讓人先面向車再側移（`PathFindBehavior2.java:955-963`、`:1287-1297`，只認 `VehicleAdjacent`），這時不會；走到之後開介面的動作仍會轉向車。

### 診斷 log（玩家端 `console.txt`）

- `sent the player to the <車型> on level <車的樓層> (the last walk ended on level <上一次的樓層>[, no free side]); logged once per session.`：第一次介入時一行。`no free side`＝四邊都站不下。
- `could not work out the spots around the vehicle; using vanilla: …`：自己算位置時出錯，照原版。
- `NOT installed: engine API shape changed`：缺引擎 API，照原版。

### 已知限制

- **沒有路走到車旁時仍然不能維修**（例如四邊都是實心木箱）：人物停在原地、介面不開，清出一條走得到的路就可以。
- 只修 `pathToVehicleAdjacent`。車子本身在別的樓層、中間沒有路可走時，照原版走路失敗。

### 驗證

**實機，單人**（2026-12-26，42.23.0，CT 190 的測試客戶端、除錯模式，程式是 `8aae42d`；同一套情境 `vehicle-walk-floor` 各跑一輪，每案按一次維修，原版＝把本修復拿掉、其餘相同）。「二樓走過」是在 z=1 用自動走路走 0.35 格或 4 格，放回一樓後按；站的位置離車身 0.9 格，擋路的案 2.2～3.2 格。走了幾格都是起點到終點的直線距離，不是路徑長度。表裡的「2 個錯誤」是 `getLuaDebuggerErrorCount()` 增加的數字：引擎每拋 1 次例外它加 2（畫面右下角的紅框只加 1）。原版那輪 10 個打不開的案共 10 次例外，裝本 MOD 的那輪 0 次。

| 情況 | 原版 | 裝本 MOD |
|---|---|---|
| 拖車，二樓走過 0.35 格 | 不開、2 個錯誤，51 次取樣 30 次倒退，走了 10.65 格 | 開、0 個錯誤，走 0.60 格 |
| 拖車，二樓走過 4 格 | 不開、2 個錯誤，走了 16.04 格 | 開、0 個錯誤，走 0.60 格 |
| 拖車，一樓走過（對照） | 開、0 個錯誤 | 開、0 個錯誤，本修復不介入 |
| 燒毀的 `Base.CarNormalBurnt`，二樓走過 | 不開、2 個錯誤 | 開、0 個錯誤 |
| 掛在車頭後面的拖車，二樓走過 | 不開、2 個錯誤 | 開、0 個錯誤 |
| 有引擎蓋的 `Base.CarNormal`，二樓走過 | 開、0 個錯誤 | 開、0 個錯誤，本修復不介入 |
| 靠近人的那一邊緊貼別的車，二樓走過 | 不開、2 個錯誤 | 開、0 個錯誤，繞到空的一邊 |
| 四邊緊貼別的車，二樓走過／一樓走過 | 不開／不開，各 2 個錯誤 | 開／開，0 個錯誤，停在擋路的車旁邊（離拖車中心 2.2 格） |
| 木箱擋三邊，二樓走過 | 不開、2 個錯誤 | 開、0 個錯誤，走到空的一邊 |
| 木箱擋四邊，二樓走過／一樓走過 | 不開／不開，各 2 個錯誤，走了 9.17／8.94 格 | 不開／不開，0 個錯誤，停在原地（0.00 格） |

**實機，多人**（2026-12-26，42.23.0，9950X3D 的測試伺服器＋1 個玩家端，程式是 `8aae42d`）：原版 `Base.Trailer` 與 ISO 貨櫃半拖車 `Base.TrailerISOcontainerS2`（Workshop 2625625421）各 3 案（二樓走過 0.35 格、二樓走過 4 格後換到車的另一側、一樓走過）。6 案介面都打開、0 個錯誤、0 次倒退，停下的位置離車旁的空位 0.01 格以內；本修復在二樓走過的 4 案各介入 1 次，一樓走過的 2 案不介入。多人沒有跑原版對照。

**照玩家操作的前後對照**（2026-12-26，42.23.0，9950X3D，單人、非除錯，各 1 輪；兩輪都只載入測試情境與本 MOD，修改前那輪的本 MOD 是沒有任何修復的空殼，修改後那輪只有這一項）：右鍵「走到」上二樓、在二樓再走 1 格、鍵盤走下樓，離原版 `Base.Trailer` 中心 2.4 格時按住 V，在圓盤點「車輛資訊」。修改前：1 次例外（右下角紅框 1）、人物走了 6.13 格回到二樓、介面沒開；修改後：0 次例外、走 1.76 格到拖車旁、介面打開。

**同裝其他 MOD**（單人，條件同上表）：

- 同裝 Tesla（拖車 `Base.MinidoracatTesla_SemiTrailer`）：沒裝本 MOD、本 MOD 先載入、Tesla 先載入各一輪，每輪 3 案都開、0 個錯誤、本修復介入 0 次；停下的位置三輪都是車的座標（±1.38, 2.94），差 0.01 以內。
- 同裝 Pack & Throw（離拖車 3.5 格用選單收拖車，二樓走過）：原版走不到、2 個錯誤、30 秒內沒收成；裝本 MOD 後收成、0 個錯誤。

**離線**：`lua scripts/test_vehicle_walk_floor_guard.lua` — 56 項，全綠。照快照的順序模擬 `pathToVehicleAdjacent` 與 `pathToNearestTable`，載本機遊戲的原版 `ISPathFindAction.lua` 跑走路動作。涵蓋轉了角度、傾斜的車、地下一層、二樓剛好有地板、四邊都貼牆、座標讀不到、寫 log 出錯、重複載入、缺 API。

**mutation 驗證**（`--mutants`，35 個全部抓到；先跑一次沒有突變的套件，不綠就停）。

**vanilla 指紋**（`check_vanilla_alignment.py`，6 條）：四個 Java 類別（四個位置怎麼算、用哪個樓層檢查、空清單照取；`canStandAt` 的旗標；曝露給 Lua；方法表的名稱）與兩條原版 Lua（沒有引擎蓋的車走 `pathToVehicleAdjacent`、走路動作直接呼叫引擎）。

### 可退場條件

官方讓 `pathToVehicleAdjacent` 用車的樓層檢查四個位置，而且沒有位置時不再拋例外，就可以退場。引擎方法表的形狀不符時本修復自己不安裝並印 `NOT installed`；指紋顯示 `PathFindBehavior2.pathToVehicleAdjacent` 變了，就重跑實機情境 `vehicle-walk-floor` 的原版對照確認。

---

## MDFX_CorpseBumpGuard — 輾過地上的屍體時車子大幅側傾甚至翻覆，FPS 越高越嚴重

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_CorpseBumpGuard.lua`（`42.23.0-0.37.0` 起） |
| 影響版本 | Build 42.23.0 實測（反編譯快照 `42.23.0-20261214`）；更早的版本沒有實測 |
| 端 | 開車的那一端：多人客戶端與單人（專用伺服器不執行 `client/`，也不算這台車的物理） |
| 類型 | 原版**推力跟著 FPS 變大**：每幀套用一次，大小寫死給 30 FPS |
| 狀態 | **現役**（`42.23.0-0.37.0` 起） |
| 回報 | [issue #4](https://github.com/Minidoracat/MinidoracatFixesFor42/issues/4) |

### 症狀

車速 30 km/h 以上輾過好幾具屍體時，車身大幅側傾，嚴重時整台翻過去。同一台車、同一片屍體，FPS 越高越嚴重；MOD 的重型卡車和原版車都會。

### 根因（行號為 42.23.0 反編譯快照）

1. 輪子壓到屍體時，原版給那個輪子一個往上的推力（`BaseVehicle.testCollisionWithProneCharacter`，`BaseVehicle.java:5325-5418`；大小＝0.065 × 車重 × max(時速, 10) ÷ 10 × 屍體的 `modData.corpseSize`，沒有這個欄位當 1；時速 3 以下不推）。
2. `BaseVehicle.update()` 每一幀先清掉推力再掃附近的屍體重算（`:3502-3511` → `breakingObjects`，`:2966-3065`）；之後的物理步套用一次、記為已套用，要等下一幀重算才會再套（`applyAllImpulsesFromProneCharacters`，`:3683-3712`）。
3. 套用時乘上寫死的 30（`:3706` 的 `fpsScale`），沒有乘這一幀的時間。所以每秒推的次數跟著 FPS 走：60 FPS 是 30 FPS 的兩倍；物理步固定 0.01 秒（`WorldSimulation.java:80-110`），100 FPS 以上封頂在 3.3 倍。
4. 每次套用只把往上的合力夾在車重 × 0.15，翻滾的力矩沒有夾，所以同一側的輪子連續壓到屍體時，車身一路往另一側翻。

### 修法

- **掛點**：`OnTick`。這時所有車的 `update` 已經跑完、推力已經算好，下一個物理步還沒套用（物理在 `IsoWorld.updateInternal` 裡先於車的 `update`，`IsoWorld.java:2928`、`:2984`）。
- **做什麼**：推力大約每 1/30 秒套用一次，每次照原版力道，其餘的幀不推。累計每一幀的物理秒數（`GameTime.getPhysicsSecondsSinceLastUpdate()`，不含快轉），滿 1/30 秒就放行一次：什麼都不做，讓原版算好的推力留給下一個物理步。30 FPS 以下每一幀都放行，等於照原版。
- **不放行的幀**：本機玩家正在開的車（加上它拖著的車），照原版的範圍把附近的屍體再掃一次。每一具暫時把 `modData.corpseSize` 設成 0，呼叫原版的 `testCollisionWithCorpse` 把這一幀的推力覆寫成 0，馬上還原欄位（原本沒有的還是沒有）。
- **放行要等到真的用掉**：超過 100 FPS 時有些幀沒有物理步，推力還沒套用就被下一幀清掉。Lua 看不到物理步，用兩件事判斷：前車或拖著的車座標變了（自己模擬的車跑過物理步才寫回座標，`BaseVehicle.java:3419-3420`），或放行之後已經過了 0.01 秒（一定有一步）。
  兩台都要看：前車停住、後車還在滑時，只看前車會一直放行，等於沒修（2026-12-25 審核抓到）。
- **為什麼不是每幀推小一點**：第一版（`0c168af`，沒有發布）把每次的力乘上「30 ÷ FPS」。往上的合力每次套用各夾一次車重 × 0.15，縮小後還是夾到同一個上限，次數卻多三倍，懸吊被抬鬆，車就歪得更多：2026-12-25 實測 PickUpVan 在 144 FPS 歪 24.1 度，30 FPS 原版是 9.2 度。
- **不放行的每一幀都整片重掃**：漏一具，它的推力就可能留著。記住「哪些格子是空的」會漏掉剛倒下的屍體，所以不做快取。
- **不分車款**。原版自己的規則照舊：車速低於 3 km/h、引擎沒開都不推；放行的幀完全照原版，包括屍體自己的 `corpseSize`。
- **讓開**：裝了 Stable Corpse Driving（Workshop 3778421142，`StableCorpseDriving`）時不啟用；多人遊戲裝了 Mass Matters: Roadkill Physics（3776615501，`DoomedRoadkillPhysics`）時也不啟用。照那個 MOD 的設定，避免兩邊重複縮小。
  單人不讓給 Mass Matters：它（1.3.0）只調 `isLocalPhysicSim()` 的車，單人的車授權停在預設的 `Server`（`BaseVehicle.java:682-686`、`:294`），在單人沒有作用。
- **自保**：每幀整段 `pcall`；出錯就把改到一半的欄位還原、停用、印一次。缺 API 印 `NOT installed`、不登記。

### 與原版的差異

超過 30 FPS 時，輾過屍體的推力每秒套用約 30 次，和 30 FPS 相同。30 FPS 以下、輾到其他東西、趴著的活殭屍都照原版。使用者 2026-12-24 選定（卡 #598，方案 B「所有車一起修」）。

### 診斷 log（玩家端 `console.txt`）

- `limits corpse bumps under <車型> to 30 per second (30 FPS strength); logged once per session.`：第一次在不放行的幀壓到屍體時一行。
- `stands aside: mod <id> already tunes corpse bumps.`：裝了上面兩個 MOD 之一，本補丁不啟用。
- `disabled after an internal error (vanilla behaviour from here on)`：執行中出錯，之後照原版。

### 已知限制

- **趴在地上的活殭屍照原版**：走同一條推力，但沒有可以調的欄位，Lua 改不到。它和屍體同時壓在同一個輪子下時，不放行的幀那個輪子不推。
- **卡頓的那一幀照原版只推一次**，不補；之後恢復高 FPS 時可能連著放行兩三次。FPS 在 30 上下成段跳動時，每秒會少推一點（離線算最多少約 17%）。
- **車子只有上下彈、水平座標沒變時**，剛超過 100 FPS 時每秒最多推到 30 FPS 的 2 倍（離線算；原版是 3.3 倍）。
- 原版算完推力之後、同一幀就腐爛或復活的屍體，會多推那一次。
- **沒有人開、被撞動的車**照原版。
- **裝了 Stable Corpse Driving 時，不是殭屍變成的屍體照原版**：它只調 `isZombie()` 的屍體，本補丁又整個讓給它。實測 M923 時速 55、約 106 FPS 輾一般人的屍體，側傾 62.1 度。
- 30 FPS 時本來就有的晃動不變。

### 驗證

**實機**（2026-12-25，42.23.0，9950X3D，單人、非除錯、關垂直同步，平路直線，程式是 `11a9bbb`；側傾＝車身和鉛直的最大夾角，翻＝側傾超過 75 度，或停下來仍超過 45 度）。

單側一排 8 具頭尾相接（A8），時速 45（實際進場 44.7～45.3），輪次 `fxcb8-*`。這種排法讓兩個同側輪子長時間同時壓著，最容易翻：

| 車 | FPS 上限（實測中位） | 趟數 | 翻 | 側傾中位／最大（度） | 原版 30 FPS 中位／最大 | 原版同 FPS 翻車 |
|---|---|---|---|---|---|---|
| PickUpVan | 144（142） | 14 | 0 | 9.2／10.2 | 9.0／9.2 | 14/14 |
| PickUpVan | 60（60） | 14 | 0 | 9.1／9.5 | 同上 | 9/13 |
| PickUpTruck | 144（141） | 14 | 0 | 3.7／3.8 | 3.5／3.7 | 12/12 |
| PickUpTruck | 60（60） | 14 | 0 | 3.7／3.8 | 同上 | 7/12 |
| CarStationWagon | 144（143） | 14 | 0 | 3.6／3.7 | 3.5／3.5 | 9/13 |
| CarStationWagon | 60（60） | 14 | 0 | 3.6／3.8 | 同上 | 11/13 |
| M923（`Base.83amgeneralM923`） | 144（143） | 14 | 0 | 11.4／12.7 | 11.2／11.6（4 趟，裝著本 MOD，這個 FPS 不介入） | 沒測 |
| M923 | 60（60） | 14 | 0 | 11.6／12.8 | 同上 | 沒測 |
| 原版 StepVan | 120（118） | 4 | 0 | 6.0／6.3 | 沒測 | 沒測 |
| W900（`Base.SemiTruckLite`） | 120（120） | 4 | 0 | 2.2／2.2 | 沒測 | 沒測 |

前三台車的原版數字取自 2026-12-24 沒裝本 MOD 的同一套情境（卡 #605）。

時速 55，單側橫躺 5 具（L5）／散布 30 具（F30），每格 4 趟，數字是最大側傾。原版那欄是 2026-12-24 每格 8 趟（30 與 55 km/h 各 4 趟）：

| 車 | FPS | 原版（5 具／30 具） | 裝本 MOD（5 具／30 具） |
|---|---|---|---|
| M923 | 120 | 71.7／67.0 | 8.1／2.1 |
| W900 | 120 | 95.8（8 趟翻 4）／157.1（8 趟翻 7） | 1.9／2.0 |
| 原版 StepVan | 120 | 34.1／80.8（8 趟翻 1） | 4.2／2.3 |
| M923 | 60 | 沒測單人（多人 42.3／47.6） | 7.2（3 趟；另 1 趟沒壓到屍體）／沒測 |
| W900 | 60 | 36.2／110.3（8 趟翻 1） | 1.9／沒測 |
| 原版 StepVan | 60 | 沒測單人（多人 11.1／11.8） | 2.3／沒測 |

- M923 時速 80、120 FPS、單側 5 具：4 趟 8.9～13.7 度。原版 30 FPS（時速 30 與 55）：M923 7.4／6.0、W900 1.9／2.1、StepVan 2.2／3.0 度。
- 多人兩人換駕駛（StepVan、時速 30、約 108～120 FPS、單側 5 具，兩邊各 1 趟）：A 開時 A 介入 57 次，換 B 開之後 B 介入 49 次、乘客 A 0 次；側傾 1.2 與 1.3 度。
- 每次 `OnTick` 平均多花的時間（StepVan、非除錯模式，含放行的那些）：停著 2.7 微秒；行駛中附近沒有屍體 12 微秒；附近 23 具屍體 30 微秒。放行的幾乎不花時間，所以不放行的那一幀比平均高，約兩倍（推算）。
- 屍體的 `modData` 跑完、存檔再讀回都沒有多出欄位，原本有 `corpseSize` 的那一具保持原值（30 具）。
- 以上每一輪都印了 `limits corpse bumps under …`，沒有 `stands aside`，沒有和本 MOD 有關的錯誤行。
- **沒有用這一版重跑的**（2026-12-24 用第一版量過，讓開的規則沒有改）：同裝 Stable Corpse Driving 時讓開、介入 0 次，單側 5 具 3 趟都是 0.5 度；同裝 Mass Matters 1.3.0 多人讓開，它自己壓到 0.4 度以內（6 趟）；單人它沒有作用（側傾 70.2 度），所以單人不讓。
- **沒有實測**：坡道、越野、轉彎、拖著車輾過屍體（只有離線測試）；多人只跑過上面的換駕駛，沒跑整組矩陣；殭屍變成的屍體只用第一版跑過。

**離線**：`lua scripts/test_corpse_bump_guard.lua` — 113 項，全綠。假引擎照快照的順序跑每一幀（物理步 → 車的 `update` → `OnTick`，時間用 float 累加）。涵蓋 45～500 FPS 每秒推 30 次而且每次都是原版力道、FPS 忽高忽低、停很久或卡頓之後不會連推、
`corpseSize` 的原值與還原、壓到好幾具（含剛倒下的）、拖著的車（含前車停住、後車還在滑）、分割畫面兩台車、兩個相容 MOD（單人、多人）、缺 API、出錯時還原並停用。

**mutation 驗證**（`--mutants`，51 個全部抓到；先跑一次沒有突變的套件，不綠就停）。

`python scripts/check_vanilla_alignment.py` 登記 5 條（Java 指紋）：成因（推力每幀重算、大小寫死、整個套用函式不看時間；物理步固定 0.01 秒）、
前提（物理先於車的 `update`）、依賴（跑過物理步才寫回車的座標、物理秒數不含快轉、屍體在格子的 `staticMovingObjects`）。

### 可退場條件

官方讓這個推力不再隨 FPS 變大（乘上每幀時間，或改成每個物理步都套用並調整大小）。`check_vanilla_alignment.py` 的成因任一條轉 CHANGED 時，
把本檔拿掉、用 E2E `corpse-roll`（ServerPatch 的情境）重跑 30 與 120 FPS：兩者側傾相近就移出本檔。官方補了時間修正而本檔還在的話，超過 30 FPS 時會少推，所以轉 CHANGED 後要先處理再發版。

---

## MDFX_WindowFaceGuard — 東西向的牆（建築的南牆、北牆）上的新款窗拆下後裝不回去

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_WindowFaceGuard.lua` |
| 影響版本 | Build 42.22.2 實測（原版 `shared/Moveables/ISMoveableSpriteProps.lua`，反編譯快照 `42.22.2-20261109`） |
| 端 | 三端、無閘門（客戶端的放置游標與完成端的 `placeMoveable` 都呼叫同一個判斷；多人的完成端是伺服器） |
| 類型 | 原版**判錯方向**；原版說放不上時照北向再問原版一次 |
| 狀態 | **現役**（`42.22.2-0.18.0` 起） |
| 官方回報 | [#103603](https://theindiestone.com/forums/topic/103603-x/)（2026-12-01 開串）；舊串 [#97909](https://theindiestone.com/forums/topic/97909-x/?do=findComment&comment=499227) 留言連過去 |

### 症狀

- Build 42 新增的四個窗 tileset（`fixtures_windows_white`、`_metal`、`_church`、`_wood`）裡北向（`Facing=N`）的窗，用撬棍拆下來之後，
  放置游標指回原本的窗框永遠是紅色，裝不回去。窗框還在、是空的，木工等級與鐵鎚都夠。單人與多人都一樣。
- 北向＝窗在格子的北緣，也就是東西向的牆：建築的南牆、北牆都是（窗那格在室外、北邊那格是房間＝南牆）。本節的「北牆窗框」都指格子北緣的窗框，不是建築的北牆。
- 舊 tileset（`fixtures_windows_01`）的窗不受影響。
- 玩家回報（Discord，2026-11-10）：白色窗框拆下後裝不回原位。

### 根因（行號為 42.22.2 原版 Lua）

- `ISMoveableSpriteProps:canPlaceMoveableInternal` 的 Window 分支在 `:1941` 決定找哪一道牆的窗框：
  `local isNorth = (self:hasFaces() and self.facing == "N" or self.facing == "S") or false`。`Facing=N` 的窗要 `hasFaces()` 也是 true 才算北向。
- `hasFaces()`（`:258-276`）要圖塊有 `Noffset`／`Woffset` 這類換面資料。這份資料由引擎讀圖塊定義時，替同一個 tileset 裡 `GroupName`＋`CustomName`
  相同的一組圖互寫；一組超過 4 張就整組不寫（`IsoWorld.java:1316-1338`）。
- 四個新 tileset 各自整個 tileset 用同一組名稱，共 396 張窗都沒有換面資料：北向的 198 張 `isNorth` 算成 false，原版改找西牆的窗框（`:1942`），找不到。
- 放下去的那一段（`placeMoveableInternal` `:2077`）與走過去的那一段（`walkToAndEquip` `:3081`）都直接照 `Facing` 判斷，只有 `:1941` 多看了 `hasFaces()`。
- 多人遊戲時伺服器完成放置動作會再判一次（`placeMoveable` `:2050`），所以客戶端與伺服器都要修。

### 修法

包裝 `ISMoveableSpriteProps.canPlaceMoveableInternal`：

1. 先原樣呼叫原函式。原版說放得上就照原版。
2. 原版說放不上、而且這張是 `type == "Window"`、`facing == "N"` 時，暫時把這個實例的 `facing` 改成 `"S"`，以 `pcall` 再呼叫原函式一次，呼叫完立刻改回 `"N"`。
   原版在 `:1941` 自己把 `"S"` 當北向，找的是同一道北牆窗框。窗框、已有的窗、技能、工具都還是原版那一段在判。
3. 第二次說放得上才回它的結果，並印一次診斷行。第二次拋錯：印一次警告，回原版第一次的結果。

不複製 Window 分支的判斷（遊戲更新時會和原版走偏）。不補圖塊的換面資料（會改 396 張圖塊的屬性，其他讀這些屬性的 MOD 會跟著變）。

### 和原版的差異

- 原本放不上的北向新款窗，指到北牆的空窗框時變成放得上（使用者 2026-11-10 同意）。
- 原本放得上的情況不變：第 1 步原版回 true 就直接回。有換面資料的北向窗原版本來就照北向判，再判一次結果相同。
- 沒有改的原版行為：這些窗仍然不能在北、西之間換面（西向的新款窗指到北牆窗框照樣放不上）；北向的新款窗指到西牆窗框時，
  游標不是紅色但點下去不排任何動作（`walkToAndEquip` 照 `Facing` 找北牆窗框，找不到）。

### Log

- `[MinidoracatFixes] MDFX_WindowFaceGuard: vanilla refused north-facing window <圖塊> on its north frame (it looked for a west frame); accepted at <x>,<y>,<z>. Further occurrences not logged this session. …`
  ——每次開機第一次放行時印一行。多人遊戲時客戶端（`console.txt`）與伺服器（`server-console.txt`）各印各的。
- `[MinidoracatFixes] MDFX_WindowFaceGuard: the north-facing re-check threw; keeping the vanilla answer: …`——第二次呼叫拋錯（原版第一次沒拋），照原版結果，一次。
- `[MinidoracatFixes] MDFX_WindowFaceGuard NOT installed: vanilla ISMoveableSpriteProps shape changed; …`——包裝目標不在，回頭對版。

### 驗證

離線：`lua scripts/test_window_face_guard.lua`（照載原版 `ISMoveableSpriteProps.lua`，55 項）；`--mutants` 17 個突變都要被抓到。

實機（42.22.2，9950X3D，`fixes-e2e` 的 `window-faces` 情境；地點是玩家回報的房子，北向窗 `fixtures_windows_white_25` 在 7317,8541（建築的南牆），西向窗 `_24` 在 7320,8539）：

- 原版對照（MOD 樹沒有本檔）多人 `fxwf-ctl-mp-1110e`、單人 `fxwf-ctl-sp-1110d`：`RESULT PASS steps=17 checks=12`。北向窗拆下後游標指回原窗框 `canCreate=false`；
  不經游標直接排放置動作，完成端 `canPlaceInternal=false`、不放、物品留在背包。西向窗拆下再放回成功。舊款西向窗指到同一個北牆窗框，游標自己換成北向並放得上。
  另外三組的北向窗（`fixtures_windows_metal_1`、`_church_1`、`_wood_1`）游標同樣被拒。四組實機都讀到 `hasFaces=false`。
- 修正組多人 `fxwf-fix-mp-1110f`、單人 `fxwf-fix-sp-1110d`（收錄的 commit `54055b5`）：`RESULT PASS steps=14 checks=10`。北向窗放回原窗框，伺服器那一格有 `fixtures_windows_white_25`；
  另外三組游標可放（沒有實際放）；西向窗與「北向窗指到西牆窗框」和對照組相同。客戶端與伺服器各一行診斷，沒有 `NOT installed`、`re-check threw`。
- 建築北牆上的同款窗（7317,8532，窗那格是房間、北邊那格在室外）：原版一樣放不回（JavaPatch 只載探針的單人輪 `tis-r97909-spn-1201a`，2026-12-01，`RESULT PASS steps=17 checks=12`）。
  修正組沒在這格跑，走的是同一個判斷（`:1941`）。

玩家另外回報的兩格（7320,8539、7322,8536）沒有重現：兩格都是西向的 `fixtures_windows_white_24`，拆下再放回都成功（7320,8539 多人、單人多輪；7322,8536 多人 `fxwf-fix-mp-1110g`）。
本補丁不碰西向窗，這兩格的結果就是原版的結果。玩家當時怎麼試的還不知道。

### 可退場條件

官方替這四個 tileset 補上換面資料，或 `:1941` 不再看 `hasFaces()`。兩種情況原版在第 1 步就回放得上，本補丁自動不介入。
`check_vanilla_alignment.py` 的爆點行轉 CHANGED 時，重跑 E2E `window-faces` 的對照組：`RESULT INCONCLUSIVE`（圖塊有換面資料了）或北向窗游標可放，就移出本檔。

---

## MDFX_MoveableNestGuard — 同一件家具搬很多次之後會不見

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（42.23.0-0.39.0 起） |
| 檔案 | `shared/Fixes/MDFX_MoveableNestGuard.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。三端、無閘門：多人由伺服器完成搬動，單人由遊戲自己做。伺服器更新並重新啟動後生效。 |
| 症狀 | 同一件家具搬很多次之後不見了。 |
| 根因 | 搬家具時，遊戲會把舊紀錄一層層包起來（42.23.0 原版 `shared/Moveables/ISMoveableSpriteProps.lua:1330-1332`、`:1346-1355`、`:2431-2440`）。 |
| 修法 | 包 `saveThumpableParameters`：先原樣呼叫原函式，再把它存出來的那份裡一層包一層的舊紀錄，收成只留最近一份和最早一份。世界上的家具不改。原版只讀最近那份；中間的內容早就在前幾次放下時攤回家具，或已經被新的取代。 |
| 怎麼認 | 原版寫的紀錄一定有名稱、耐久、最大耐久（`:1307-1309`）。有這三個、裡面又還包著另一份，才會拿掉；往裡走到第一份不是這樣的就停，連它裡面的東西一起留著。那是家具第一次被搬之前的資料，別的 MOD 自己叫 `modData` 的資料也會排在這個位置。唯一會認錯的：家具第一次被搬之前的資料，本身就同時有這三個欄位和一張叫 `modData` 的表（沒有查到這樣寫的 MOD）。 |
| 和原版的差異 | 名稱、耐久、敲打聲、顏色、燈、鎖頭、密碼、`itemCondition` 與別的 MOD 存在家具上的資料，每一次搬動後都和原版相同，只少了夾在中間的舊紀錄。牆類家具（圖塊有 `WallN`／`WallW`，走 `:2334`、`:2339-2340` 那條）放下時原版不攤回，搬動前的資料只留在最早那份裡，照樣留著。物品最上層有 `movableData` 的機台，原版放下時不抄整份（`:2427-2431`）：先前搬過幾次的，放好後家具上那份紀錄是最早那份，原版是前一次的；最上層的資料相同。非 `IsoThumpable` 的家具（一般燈、家電、桌上的東西）原版不走這支函式，完全不受影響。 |
| 限制 | 已經不見的家具救不回來。 |
| 官方回報 | [#104393](https://theindiestone.com/forums/topic/104393-42230-mp-sp-repeatedly-picking-up-and-placing-the-same-wooden-crate-makes-it-disappear/)（2026-12-26 開串） |
| 和其他 MOD | 讀碼（2026-12-25，本機訂閱的 731 個 Workshop 項目全文搜尋）：只有 Knox Pass 也包 `saveThumpableParameters`（改物品紀錄的耐久、拿掉自己的一個鍵），誰先包結果都相同。讀 `modData.modData` 的有 Builder、More Builds、ServerPatch 的 Machinery 補丁，讀的都是第一層，那一份沒有動。 |

### 驗證與退場

- 離線：`lua scripts/test_moveable_nest_guard.lua [--mutants]`（撿起與放下照載原版 `ISMoveableSpriteProps.lua`，119 項、27 個突變全部抓到）。一般家具與牆類家具各搬 20 個來回，每一次放好後原版讀得到的資料都和沒裝時逐鍵相同。對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，2026-12-26；`fixes-e2e` 的 `moveable-nest`）：專用伺服器與單人反覆搬同一個木箱、同一個櫃子，家具都在，家具上的舊紀錄一直停在兩份以內；先做成舊紀錄很多的木箱，第一次撿起就收成兩份，伺服器重新啟動、重新連線後也還在；正式服同一組 MOD 反覆搬也一樣。每次搬完，耐久、鎖頭、顏色與別的 MOD 的資料都沒變。加上下一節的顏色之後，專用伺服器的木箱那組（含伺服器重新啟動）重跑過一次，結果相同（2026-12-27）。
- 實機對照（各搬 4 個來回，有裝和沒裝的伺服器紀錄逐行比）：上鎖箱、密碼箱、裝過東西又改過名的箱子、有水的集雨桶、燈、織布機、冰櫃、牆類家具，77／77 行相同；裝正式服同一組 MOD，同樣八種再加車床，96／96 行相同。
- 退場：官方不再把舊紀錄一起存進去。那時中間沒有舊紀錄可拿，自動不介入（診斷行不再出現），就可以移出本檔。

### Log

- `[MinidoracatFixes] MDFX_MoveableNestGuard: dropped the leftover records of earlier moves from <圖塊>. …`——每次開機第一次拿掉時一行。多人印在伺服器（搬動由伺服器完成），單人印在本機。同一件家具搬過幾次就會出現，屬於正常。
- `… could not check the saved furniture data; the move itself went through as in vanilla: …`——收拾舊紀錄那段自己出錯，搬動照原版完成。每次開機最多一行。
- `… NOT installed: vanilla ISMoveableSpriteProps shape changed; …`——包裝目標不在，要回頭對版。

---

## MDFX_PaintedMoveGuard — 上過漆的家具搬起來，放下後顏色會不見

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.40.0` 起） |
| 檔案 | `shared/Fixes/MDFX_PaintedMoveGuard.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。三端、無閘門：多人由伺服器完成搬動，單人由遊戲自己做。伺服器更新並重新啟動後生效。 |
| 症狀 | 用油漆漆過的木工家具撿起來再放下，顏色不見：椅子、桌子變回木頭色，木箱變白色（上過漆的木箱用的是白色圖塊，靠顏色染色）。<br>**搬一次就掉**：裝在牆上的層架（`carpentry_02_68`～`_71`、`crafted_05_40`～`_43`）與地圖上原本就有的家具整個掉色；玩家蓋的、佔兩格、收成一個物品的大桌（`carpentry_01_28`～`_35`）最多剩一格有色：只留點到那一格的，而且一律塗在第一格；點到沒漆的那格就兩格都沒有。<br>**物品資料重讀後掉**（多人撿起後改「收藏」、「禁止在製作時使用」，同一場次也會）：玩家蓋的木箱、櫃台、直立層架、單格桌與椅子。單人是存檔後重開，多人只要那位玩家重新登入就會，伺服器不必重開。收進箱子、裝進袋子或丟在地上，走遠到那塊地卸載，回來重新載入也會，不必重開。 |
| 根因 | 行號為 42.23.0 `shared/Moveables/ISMoveableSpriteProps.lua`。<br>1. 撿起時原版把顏色存成一個 Java 物件（`:1311`）。物品資料存檔只寫字串、數字、布林與表，這個物件被略過（反編譯快照 `KahluaTableImpl.java:212-228`、`:408-418`）；放下時沒有它就不上色（`:1356-1357`）。<br>2. 牆上的層架放下時建的是 `IsoObject`（`:2347`），還原顏色的 `restoreThumpableParameters` 只在 `IsoThumpable` 那條呼叫（`:2397-2399`）。<br>3. 地圖上原本就有的家具、放過一次的牆上層架都是 `IsoObject`，撿起時不存顏色（`:1404-1405` 只存 `IsoThumpable`）。<br>4. 玩家蓋的大桌，收進背包的物品只存點到的那一格（`:1291-1293`），放下時只交給第一格（`:2037-2042`）。點第二格撿時，第一格拿到的是第二格的顏色。 |
| 修法 | 包六支函式，原函式一律原樣呼叫：<br>撿起：`pickUpMoveableInternal`（撿起一塊）告訴 `instanceItem`（原版在裡面做出物品）這一塊是哪個家具，物品一做好就把顏色記成四個數字（`MDFX_paint`）。整件收成一個物品的大桌由 `pickUpMoveable` 收齊各格，記在收成的那個物品上（`MDFX_paintParts`，沒漆的那格不記）。<br>放下：`placeMoveable` 把大桌各格的顏色留到整張放完，`placeMoveableInternal`（放下一塊）算出這一塊該有的顏色，`restoreComponentsAfterPlacing`（`:2538`，加進地圖與送給其他玩家之前）家具還沒有顏色才上色，不必另外同步。<br>記顏色要趕在原版把物品送給玩家之前（`:1432-1433`、`:1294-1295`）：玩家把物品設成收藏、禁止在製作時使用時，送回去的資料會整份蓋掉伺服器那份（`SyncItemFieldsPacket.java` 的 `processModData`），玩家端沒有的數字會跟著不見。 |
| 哪些家具 | 漆了是「上色」、又搬得走的木工家具，共 46 張圖塊：二級木箱、櫃台、層架、桌子、椅子。門、牆、窗框搬不走，不經過這一段。 |
| 什麼時候不動 | 不記也不上色：沒上過漆的（資料和原版逐鍵相同）；以前就已經掉色的（沒有記過數字，維持原色）；色值不是 0～1 的數字的；附著在牆上的圖。<br>記了但不上色：同一場次原版自己還原得了的單件家具、或家具已經有顏色的；物品上的 `color` 不是遊戲的 `ColorInfo`（別的 MOD 自己寫的）的。大桌有任何一格讀不到顏色，整件照原版。<br>只讀物品最上層的數字：一般放置會把它也抄到家具上，之後重漆、再搬時它會變成裡層的舊紀錄，不能當成現在的顏色。 |
| 和原版的差異 | 上過漆的家具，物品多一個 `MDFX_paint` 或 `MDFX_paintParts`（只有數字），一般放置會把它也抄到家具的資料裡；放下的顏色和漆的時候一樣，大桌兩格各自留著自己的顏色（放下第一格前拿掉原版存的 `color`，那是點到那一格的）。移除本 MOD 後這份資料留著、沒有作用，回到原版行為：已經放好的家具顏色還在，還沒放下的照原版。 |
| 限制 | 更新前已經掉色的、更新時已經撿起來還沒放下的，都救不回來，要重新上漆。多人遊戲剛漆完時玩家看不到顏色是另一個問題，見 `MDFX_PaintSync`。 |
| 和其他 MOD | 讀碼（2026-12-26，本機訂閱的 731 個 Workshop 項目全文搜尋）：沒有找到別的 MOD 讀寫這份 `color`。會包或自己呼叫同組函式的有 Plysken Solar Revolution（`placeMoveable`）、More Builds、Knox Pass：它們照樣呼叫原函式，先後不影響（中間夾著別的 MOD 時，自己的步驟只在最外層做一次）。沒訂閱的 MOD 沒查；它若在同一次搬動中重用同一個 props、搶在原版之前做同一張圖塊的物品，不保證認得出這次搬的是哪一件（原版沒有這種呼叫）；它若整支換掉這六支裡的一支、又在 `OnGameBoot` 之後才換，這項修正不保證有效。Lifestyle 附的整支舊版 `ISMoveableSpriteProps.lua` 是 Build 41 的資料夾，Build 42 不載入。 |

### 驗證與退場

- 離線：`lua scripts/test_painted_move_guard.lua [--mutants]`（撿起與放下照載原版 `ISMoveableSpriteProps.lua`，777 項、54 個突變全部抓到）。撿起、存檔（照引擎的規則略過 Java 物件）、放下，四個色值都相同；大桌橫的直的、兩格各自有漆沒漆、點哪一格撿都照原樣回來；玩家端的資料寫回之後顏色還在；重漆後是新顏色、清掉顏色後不會跑回舊的；自己的部分出錯時搬動照原版完成。對版：`python scripts/check_vanilla_alignment.py`。
- 實機（2026-12-27，42.23.0，隔離新存檔，每種各 1 輪；都另外載測試探針）。漆好的顏色（紅、綠、藍）：大桌 0.790,0.440,0.190 與 0.350,0.350,0.800、層架 0.840,0.780,0.300、只漆一格的二級大桌 0.630,0.100,0.100。
  - 不裝任何模組，專用伺服器 2 人與單人：撿起再原地放下，大桌只剩點到的那一格有色，層架與二級大桌（點沒漆的那格撿）完全沒有顏色；地圖上原本就有的椅子與層架搬一次、專用伺服器上的地圖大桌轉一次，也都沒有顏色。
  - 裝了本修復：在撿起再放、轉方向、設成收藏與禁止在製作時使用、丟在地上再放下、重新登入、重開、再搬一次這些測點，受檢家具兩端的顏色和漆的時候每色差都小於 0.005（存檔與傳送時每色只留 0～255 的整數；多人剛漆完玩家端看不到，離開再回來後才比）。專用伺服器 2 人 178 項檢查（丟在地上的由另一位玩家撿起來放）、只有伺服器有這支修正 178 項（測試時關閉 Lua checksum）、單人 140 項、正式伺服器那組 168 個 MOD（1 人）159 項，0 失敗。沒漆的櫃台一直沒有顏色。拆掉、打壞家具之後，其他受檢家具顏色不變。
  - 地圖上原本就有的家具：單人 62 項，0 失敗；專用伺服器 2 人 74 項，0 失敗，包含走遠再回來後再搬一次，以及另一位玩家看到的顏色。
  - 不重開，收進木箱、裝進袋子、丟在地上，移到 400 格外再回來放下（單人）：不裝任何模組時 6 件全部沒有顏色，有修正 6 件都在，同款兩張椅子一紅一藍沒有混。
  - 更新前就撿起來的家具，更新後放下：沒有顏色、不出錯；還放在地上的漆色家具照樣搬得走顏色（單人 93 項、專用伺服器 102 項，0 失敗）。
- 退場：官方把顏色存成存得進檔的形式，而且牆上層架、地圖上的家具、大桌的每一格都存、都還原。那時放下的家具已經有顏色，本補丁不再上色（撿起時仍會多記數字），確認後先移出撿起的三支（`pickUpMoveable`、`pickUpMoveableInternal`、`instanceItem`）。放下的三支要多留一段時間：舊存檔裡還沒放下的家具只有這些數字，拿掉就掉色。

### Log

- `[MinidoracatFixes] MDFX_PaintedMoveGuard: put the paint back on <圖塊>, vanilla can lose it when furniture is moved or the game is saved. …`——每次開機第一次還原顏色時一行，屬於正常。多人印在伺服器，單人印在本機。
- `… could not note the paint colour; …`、`… could not put the paint back; …`——記顏色、還原顏色那段自己出錯，搬動照原版完成。各自每次開機最多一行。
- `… NOT installed: vanilla ISMoveableSpriteProps shape changed (<函式名稱>); …`——六支包裝目標少了一支，全部不作用，要回頭對版。

---

## MDFX_PaintSync — 多人遊戲剛漆完的家具看不到顏色

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.42.0` 起） |
| 檔案 | 伺服器 `server/Fixes/MDFX_PaintSyncServer.lua`、玩家端 `client/Fixes/MDFX_PaintSync.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。只在多人作用，兩端都要有；單人不安裝。伺服器更新並重新啟動、玩家下載到新版後生效。 |
| 症狀 | 多人遊戲用油漆漆木工家具（箱子、櫃台、層架、桌子、椅子），漆的人和旁邊的人當場都看不到顏色，走遠再回來或重新登入才出現。在地面層漆，那一格地板的顏色資料變成亂碼，畫面上看不出來：地板畫的時候會用燈光色整個蓋過去（`FloorShaper.accept`、`Color.java:219-229`）。在地下室漆，玩家的遊戲記一條 `IndexOutOfBoundsException`。二級木箱連白色圖塊都沒換。官方論壇 [#91027](https://theindiestone.com/forums/topic/91027-42132-multiplayer-paint-sign-object-painting-action-executes-but-does-not-apply-until-relog/)。 |
| 根因 | 行號為 42.23.0 原版 Lua 與反編譯快照。<br>1. 漆由伺服器完成：`ISPaintAction:complete` 上色，再呼叫 `transmitCustomColorToClients`（`ISPaintAction.lua:72-73`）。<br>2. 那一則訊息寫樓層用 `putInt`（4 個位元組，`CustomColorPacket.java:53-54`），讀用 `getByte`（1 個，`:65-66`），後面的第幾件與顏色全部錯位。地面層讀到第 0 件＝地板。<br>3. 讀進來的顏色放在封包自己的 `ColorInfo`，`processClient` 直接交給物件（`:81-90`）：只修樓層的話，先漆的會跟著變成最後漆的那一色。<br>4. 二級木箱先換成白色圖塊（`ISPaintAction.lua:41-43`），這個改變沒有送。 |
| 修法 | 伺服器包 `ISPaintAction.complete`，原函式照跑一次。執行期間把被漆物件那個類別的 `transmitCustomColorToClients` 暫時換成自己的，做完換回；只認這次被漆的物件、只認原版那種不帶參數的呼叫，其他照原方法。換成的那支從伺服器的物件讀位置、第幾件、圖塊、顏色，用 `sendServerCommand` 逐一送給兩軸各 120 格內的玩家（不看樓層），原版那一則不送。漆會換圖塊的（原版只有二級木箱）多帶漆之前的圖塊，之後重漆也帶。<br>玩家端找到那一格第幾件，圖塊等於現在的或漆之前的才上色，需要時先換圖塊。 |
| 為什麼這樣掛 | 換圖塊的牆（`transmitUpdatedSpriteToClients`）原版送得對，不用管；攔 `transmitCustomColorToClients` 正好只有上色的那條。別的 MOD 自己換掉整支 `complete` 時（例：Wallpapers，Workshop 2999595757），只要最後也呼叫這個方法，一樣有效；先呼叫原本的 `complete`、自己再改色再送的也攔得到。 |
| 順序與載入 | 伺服器指令可靠但不保證照順序到（`PacketTypes.java:518`）：每則都是完整的現況、帶遞增的序號，玩家端每一件只留序號最大的。<br>那一格還在畫面範圍但沒載入：每 250 毫秒看一次，最多 60 秒，載入後再上色。畫面範圍外的不等，之後的地圖資料已經是新的。格子在、圖塊對不上：再試 5 秒，還不對就放棄。 |
| 信任界線 | 玩家端不送任何東西。位置、圖塊、顏色都是伺服器從自己的物件讀的。玩家端收到後只改自己的畫面。 |
| 送出量 | 每漆一件，附近每位玩家一則，約 160 個位元組，二級木箱約 185 個（照封包欄位算，不含傳輸層）。遊戲原本的上色動作一件約 2 秒，一個人連續漆，每位附近玩家每秒最多約 0.5 則。 |
| 關掉這一項 | 在伺服器的 `Zomboid` 資料夾（`-cachedir` 指定時是那一個）建一個檔案 `mod_storage/minidoracatfixesfor42/MDFX_PaintSync_off.txt`，內容不看，空檔即可；資料夾不存在就自己建。重新啟動伺服器後整支不裝、完全照原版，log 印 `MDFX_PaintSync is turned off by …`。刪掉檔案再重新啟動就恢復。玩家端不用改。 |
| 換版 | 不鎖版本號。`ISPaintAction.complete` 不見就不裝；引擎拿掉 `transmitCustomColorToClients` 時記一行、照原版。官方修好訊息後照樣擋下官方那一則、送自己的，兩邊內容相同，不會打架，也不會重複上色。 |
| 限制 | 正在登入的人：地圖資料已經送出、人還沒進玩家名單的那幾秒裡漆的，要走遠再回來才看得到。<br>同一格的第幾件在訊息到之前變了：對不上就放棄，走遠再回來就好；剛好換成同款圖塊的另一件時，那位玩家的畫面會暫時塗錯件，存檔不受影響。要漆完那一則在路上晚到好幾秒，這段時間裡家具又已經搬走、原位放上同款，才會遇到；兩個人同時一漆一搬，或旁邊的人那一格還在載入時，機會大一點。<br>門開著和關著是兩張圖塊，兩端當下不同時一樣要重新載入。木門和矮柵欄的顏色也會送到，但畫不畫得出來要看玩家端的 `MDFX_PaintDoorFence`：沒裝（舊版、放了停用檔）時原版畫不出來。<br>有人直接包 `transmitCustomColorToClients` 本身的，漆的這一次不會經過它。 |
| 顏色的精度 | 剛漆完的人看到的是漆的原值，走遠再回來或重登的人看到的是存檔的值；存檔每色只留 0～255 的整數（直接捨去），兩者每色差不到 0.004，原版就這樣。「兩邊一致」以差不到 0.005 為準。 |
| 出錯時 | 送的那段出錯：記一行、這次不送，漆照樣完成存好；不退回原版那一則，它的內容是錯的。原版 `complete` 自己出錯：錯誤照樣往外丟。 |

### 驗證與退場

- 離線：`lua scripts/test_paint_sync.lua [--mutants]`（漆的動作照載原版 `ISPaintAction.lua`，58 項檢查、51 個突變全抓到）。對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，2026-12-27～28，專用伺服器＋兩個玩家：A 管理員、B 一般玩家，都沒開作弊；`fixes-e2e` 的 `paint-sync`）：漆 11 件，沒走開就讀兩邊的顏色。11 件是椅子、二級木箱、桌子、櫃台、大桌兩格、層架、木門、矮柵欄、樓上和地下室的椅子；木門與矮柵欄原版就畫不出顏色，只看數值。
  - 改前（`fxps-none-b2`）：漆的人、旁邊的人都 0／11，二級木箱沒換圖塊；走到 400 格外再回來、重登、伺服器重開後 11／11。
  - 改後，B 漆、A 在旁邊（`fxps-fix-b4`，三場，各 192＋47＋47 項）：兩人當場都 11／11。同一件連漆 6 次、兩人同時漆同一件各 4 次、漆的當下旁邊的人才走回來 4 次（每次連漆 4 色）、漆完馬上搬起放下再漆：兩邊都和伺服器一樣。走遠再回來、重登、伺服器重開後照樣一致。換 A 漆、B 在旁邊再跑一次（`fxps-fix-a5`，三場，併入 0.41.0 之後的程式），結果相同。
  - 送出量：44 次漆送出 86～87 則（3 輪）；伺服器送出到玩家端收到，中位 13～14 毫秒、最大 22 毫秒（三端同一台機器，不含真實網路）。
  - 只有伺服器裝（A 沒有玩家端那支、B 是舊版，`fxps-bare3`，各 132 項）：當場 0／11、不出錯，地板的資料不再變亂碼；走遠再回來就有。
  - 停用檔（`fxps-off3`，各 131 項）：結果和改前一樣。單人（`fxps-sp5`，182 項）：11／11、沒有送出任何東西。加自由建造與小貓 UI（`fxps-bu4`，各 192 項）：兩人 11／11。
  - 正式服整套 168 個 MOD＋沙盒設定，1 人（`fxps-prod3`，179 項，併入 0.41.0 之後的程式）：11／11；漆 20 次送出 20 則，中位 13 毫秒、最大 21 毫秒；兩端都沒有 Lua 錯誤。
- 退場：三件都修好才退場。(1) 不同樓層都讀得對；(2) 連漆不同顏色的幾件，每件各自留著自己的顏色；(3) 二級木箱漆完當場就是白色圖塊加顏色。只把樓層改成 1 個位元組不夠。退場後保留檔案當保險。

### Log

- `[MinidoracatFixes] MDFX_PaintSync: sent the new colour of <圖塊> to <n> nearby player(s) in place of vanilla's own message, …`（伺服器）：每次開機第一次漆時一行，屬於正常。只代表送出，不代表玩家看到了。玩家端成功上色不印 log，要看畫面或讀顏色。
- `MDFX_PaintSync is turned off by MDFX_PaintSync_off.txt; …`（伺服器）：放了停用檔。
- `MDFX_PaintSync could not send a new colour; …`（伺服器）、`MDFX_PaintSync could not show a new colour: …`（玩家端）：這一次當場看不到，走遠再回來就好。各自每次開機最多一行。伺服器只看得到自己送的時候有沒有出錯；玩家剛好斷線，引擎不會說。
- `paintSync NOT installed: vanilla ISPaintAction shape changed; …`、`MDFX_PaintSync NOT installed: could not check for …`（伺服器）：沒有裝，照原版，要回頭對版。

---

## MDFX_PaintDoorFence — 木門、矮柵欄漆了看不出顏色，9 色油漆畫的招牌顏色不對

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.44.0` 起） |
| 檔案 | 玩家端 `client/Fixes/MDFX_PaintDoorFence.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`），**只在這個版本號啟用**。單人與多人都作用，程式只在玩家端執行。單人更新後就有；多人要等伺服器更新並重新啟動，玩家下次連線才有（兩邊的工坊檔案時間不同就連不進去，`ConnectToServerState.java:669-676` 的 `VersionMismatch`）。多人要當場看得到新漆的顏色，靠的是 `MDFX_PaintSync`。 |
| 症狀 | 1. 木門（一、二、三級）與木頭矮柵欄用油漆漆過，畫面上還是木頭色。單人和多人都一樣，重登也沒用。顏色有存，只是沒畫出來。<br>2. 用油漆畫招牌，15 色裡有 9 色不對：藍色變灰、黃色偏白。另外 6 色的綠和藍本來就相同，看不出錯。 |
| 根因 | 行號為 42.23.0 原版 Lua 與反編譯快照。<br>1. 門用 3D 模型畫：`IsoObject.renderModel`（`IsoObject.java:6144-6228`）只拿那一格的光，不讀 `customColor`。<br>2. 矮柵欄照牆的畫法（`renderWallTileOnly`，`IsoObject.java:3725-3792`）：漆色先乘上去，接著 `WallShaper.accept`（`WallShaper.java:16-21`）用四角的光整個蓋掉（`Color.blendBGR`）。<br>3. 招牌：`BuildLogic.getPaintColor`（`BuildLogic.java:133-150`）的藍色在 `:142-144` 重讀第 2 格（綠色），一路傳到 `ISBuildPanel.lua:348`、`ISPaintCursor.lua:38,254-267`、`ISPaintSignAction.lua:35`，存進去的就是錯的顏色。 |
| 修法 | **門與矮柵欄**：這兩種畫法都會看高亮色，所以把漆過的那幾件點亮，高亮色設成「光 × 漆色」，畫出來就等於漆過。門用那一格的光；矮柵欄用它那一邊的四角光（轉角 6 個），把漆色拆成「去掉多少白」與剩下的顏色。只改自己畫面上的東西，漆色資料不動、不送任何訊息、不存檔。<br>物件從地圖載入、`OnObjectAdded`、`setCustomColor` 三處收件，分四組輪流、每件約 0.07 秒更新一次；畫面外、比玩家高的樓層、漆掉或拆掉的就收掉。<br>**招牌**：包 `ISPaintCursor.new`，只在「畫招牌、藍等於綠、紅綠和油漆表第一筆相同、油漆表第三格不同」時把 `args.b` 換成油漆表的第三格。其他情形不動。 |
| 高亮是大家共用的 | 別的功能正在用（顏色不是自己上次設的）就讓路，它放掉再接回，所以滑鼠指著、拆除選單選中時照樣看得出選的是哪一件。滑鼠指著鑰匙時遊戲會改附近每扇門的高亮色（`Key.java:46-99`），所以包 `Key.setHighlightDoors`：先收掉自己的、讓它做完、再上色。 |
| 為什麼鎖版本 | 本 MOD 其他修復都不鎖版本號，靠檢查原版形狀。這一項例外：官方把漆色補進門或柵欄的畫法時，方法名稱、參數都不會變，形狀檢查看不出來，這裡會再乘一次漆色，畫面變太暗，也沒有任何錯誤可看。所以遊戲換版本後先自動停用（log 印 `NOT installed: only checked against game version 42.23.0`），重跑過對版與實機才改檔頭的 `GAME`。同一個版本號、不同 build 擋不到，靠 `check_vanilla_alignment.py` 的指紋。 |
| 關掉這一項 | 玩家在自己電腦的 `Zomboid` 資料夾（`-cachedir` 指定時是那一個）建空檔 `mod_storage/minidoracatfixesfor42/MDFX_PaintDoorFence_off.txt`，資料夾不存在就自己建，重開遊戲。關掉後門、柵欄、招牌都和原版一樣，log 印 `MDFX_PaintDoorFence is turned off by …`。只管那台電腦，服主不能替玩家關。 |
| 限制 | 比自己高的樓層不點亮（那一層可能收起來了，點了會浮在半空）：站在樓下看樓上陽台的漆門，還是木頭色。<br>別的功能點亮它的那段時間（滑鼠指著、選單選中）看不到漆色，移開就回來。<br>已經畫好的舊招牌，存的就是錯的顏色，要重畫一次。<br>隔壁房間裡視線被擋住的矮柵欄不點亮（那間可能整間塗黑，點了會發亮），看得到那一格就恢復；自己站的那間不受影響。<br>掛著門簾的門不點亮：門簾和門共用高亮色（`IsoDoor.renderCurtainModel`，`IsoDoor.java:487-540`），點了門簾會整片變成漆色。原版的木門掛不上門簾（`canAddCurtain`，`:2244-2253`，要有 `doorTrans` 的圖塊），只有別的 MOD 硬掛才遇得到；拆掉就恢復。<br>別的 MOD 先設好顏色、隔一陣子才點亮，或剛好用完全相同的顏色時，分不出是誰點的。<br>只認原版的 8 張木門（`carpentry_01_52`～`59`）、3 張矮柵欄（`carpentry_02_48`～`50`）和漆色會留著的破柵欄圖；別的 MOD 的門不管。 |
| 出錯時 | 門柵那段出錯：把自己點亮的全部收掉，那一段停用到重開遊戲，印一行；門和柵欄變回木頭色，資料不受影響，招牌照修。算招牌顏色時出錯：這一次照原版，印一行。 |

### 驗證與退場

- 離線：`lua scripts/test_paint_door_fence.lua [--mutants]`（油漆表、油漆游標、畫招牌照載原版 `ISPaintMenu.lua`、`ISPaintCursor.lua`、`ISPaintSignAction.lua`，108 項檢查、92 個突變全抓到）。對版：`python scripts/check_vanilla_alignment.py`（這一項 17 條）。
- 實機（42.23.0，2026-12-28～29，和 `MDFX_PaintSync` 一起裝；`fixes-e2e` 的 `paint-door-fence`、`-view`、`-cost`）。同一個機位擺 19 件：各級木門、矮柵欄（北、西、轉角、破掉的）、招牌、對照用的椅子，漆過和沒漆的各有。像素＝那一件範圍內的平均 R,G,B（0～255）：
  - 白天，改前（停用檔）→改後：二級木門漆藍 67,51,28 → 11,5,15；矮柵欄漆藍 74,55,33 → 13,6,19；三級木門漆紅 66,49,27 → 31,0,0；沒漆的不變。新畫的藍招牌存的顏色 0.353,0.353,0.353 → 0.353,0.353,0.800，黃招牌第三格 0.776 → 0.302。舊的藍招牌重畫一次變對，沒重畫的維持原樣。
  - 單人 3 輪（`fx743-sp-5`、`fx743-bu-3`、不拍照的 `fx743-ct-4`），各 426 項全過、0 個 Lua 錯誤：夜晚、旁邊一盞燈、開關門、樓上樓下、走遠再回來都對；滑鼠、拆除選單、鑰匙指過再放開，漆色都回來。`fx743-bu-3` 同裝自由建造與小貓 UI，結果相同。停用檔 1 輪（`fx743-off-3`，335 項）和原版一樣。
  - 專用伺服器＋兩個玩家 2 輪（`fx743-mp-5`、`fx743-mp-6`，每輪三場）：漆的人 434 項、旁邊的人 275 項，重登各 75 項；兩人當場、改漆別色後、走遠再回來、重登後顏色都對，同樣的光線下和原型定稿差 1 以內，兩端 0 個 Lua 錯誤。第三場旁邊的人放停用檔（67 項）：門和柵欄變回木頭色，招牌照存檔裡對的顏色。`mp-5` 第三場有 3 項沒過，是情境把這場的招牌預期寫錯，改好後 `mp-6` 全過。
  - 正式服整套模組（`fx743-prod-5`，伺服器 168 個 MOD＋沙盒設定，1 人，360 項）：三種東西都看得到顏色，和只裝本 MOD 時差 1 以內；兩端 0 個 Lua 錯誤。
  - 畫面邊緣與自己的房間（`fx743-view-1`，8 項）：放大到 50% 時，底部在畫面下緣外 470 像素的門有顏色、598 像素的沒點亮；自己站的房間轉角後面的矮柵欄有顏色，別間看不到的沒點亮。
  - 掛門簾：用測試指令硬掛上去時整扇不點亮，門簾 113,104,81 和改前相同；拆掉就恢復。
  - 每格多花的時間（鎖 60 FPS、`--no-debug`、30 扇門＋30 段矮柵欄，漆過對沒漆，每輪 6 對、每段 10 秒，取中位）：+0.193（0.176～0.203）與 +0.187（0.173～0.201）毫秒；停用檔對照 +0.002 與 −0.005。附近一件都沒漆：開著 0.116、0.120，停用 0.112、0.130 毫秒，分不出差別。滑鼠停在背包鑰匙上的那段時間另外多一點：漆過對沒漆 +0.37、+0.40 毫秒（每輪 2 對），移開就沒有。同一台機器當時有別的遊戲在跑，只當量級看。
  - 沒在實機看過：矮柵欄剛進畫面、光還沒算好時不點亮，只有離線測試。
- 退場：官方畫木門、畫矮柵欄時都用漆色，而且 `BuildLogic.getPaintColor` 讀第 3 格。三件分開修好時，先拿掉修好的那一段。退場後保留檔案當保險。

### Log

全部在玩家的 `console.txt`，前面都有 `[MinidoracatFixes] MDFX_PaintDoorFence`，每次開遊戲各最多一行。

- `: showing the paint on <圖塊>, vanilla leaves it out on wooden doors and low fences. …`：第一次點亮一件漆過的門或矮柵欄，屬於正常。
- `: gave a <油漆> sign its blue value back, vanilla copies green into it. …`：第一次換回招牌的藍色，屬於正常。
- `is turned off by MDFX_PaintDoorFence_off.txt`：玩家放了停用檔。
- `turned itself off after an error (…): … Painted doors and low fences look unpainted until the game restarts.`：出錯停用，要回頭查。
- `could not check the colour of a sign, it is painted as in vanilla: …`：這一次的招牌照原版。
- `NOT installed: only checked against game version 42.23.0, this is …`：遊戲換版本了，要重跑對版與實機。
- `NOT installed: engine or vanilla shape changed (<缺什麼>)`、`NOT installed: could not check for …`：沒有裝，照原版，要回頭對版。

---

## MDFX_DoorSheetView — 多人遊戲拆掉玻璃門上拉著的床單，光線和視線還是被擋住

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.45.0` 起） |
| 官方回報 | [#104477](https://theindiestone.com/forums/topic/104477-x/)（2026-12-29 開串） |
| 檔案 | 玩家端 `client/Fixes/MDFX_DoorSheetView.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。只在多人客戶端作用；單人遊戲原版正常，不介入。程式只在玩家端執行，但要等伺服器更新並重新啟動，玩家下次連線才有（兩邊的工坊檔案時間不同就連不進去，`ConnectToServerState.java:669-676` 的 `VersionMismatch`）。 |
| 症狀 | 玻璃門（以及看得穿的金屬柵門）掛了床單又拉上，之後把床單拆掉：床單不見了，光還是照不進來（沒開燈的房間一片黑），也看不到門外的殭屍和人（引擎判定看不到的格子不畫人物，`IsoPlayer.java:5744-5764`；走過的地面照畫）。拆的人和旁邊的隊友都一樣，要等附近有人開關門或拉窗簾才恢復。 |
| 根因 | 行號為 42.23.0 反編譯快照。伺服器通知「床單拆了」，客戶端執行 `IsoDoor.removeSheet(null)`（`IsoDoor.java:2538-2539`）：先記成沒有床單，下一行就從 `null` 角色拿物品欄（`:2384`），丟出 `NullPointerException`。後面重算光線與視線的幾行（`:2391-2401`）沒跑到，本來也只在有角色時才跑。窗戶的窗簾是另一種物件，拆掉時走一般的移除流程，沒有這個問題。 |
| 修法 | 引擎拆床單時不通知 Lua，所以自己記住掛得了床單、又看得穿的門（`IsoDoor.canAddCurtain`，`:2244-2253`），輪流看床單還在不在：由有變沒有，就補做 `IsoGridSquare.RecalcProperties`、`invalidateLighting`、`invalidateVispolyChunkLevel`。只重算自己電腦上的畫面，不送任何東西、不改存檔。<br>門由引擎依圖塊名稱通知（`MapObjects.OnLoadWithSprite`），新蓋的由 `OnObjectAdded` 通知，不掃地圖。每個 tick 只看三十分之一，60 FPS 時約半秒內補好。<br>四片雙開門開關時，引擎把中間兩片拆掉、在斜對角重建，不發事件（`IsoDoor.java:2718-2753`）：門不見了就看一圈鄰格。 |
| 和 CoverAny 同裝 | CoverAny 自己管的門由它補（問它的 `doorKind`），這裡不重複；它不管的柵門照樣由這裡補。CoverAny 的圖塊缺件而自己停用時，它管的門兩邊都不補，和原版一樣。 |
| 限制 | 拆床單時 `console.txt` 那一筆原版例外（`Error with packet of type: ObjectChange`）還在：它在引擎裡，Lua 擋不掉，不影響遊戲。<br>低於 30 FPS 時，拆掉又馬上掛一片新的，可能整段落在兩次查看之間而沒有補算，等有人開關門或拉窗簾才恢復。 |
| 關掉這一項 | 玩家在自己電腦的 `Zomboid` 資料夾（`-cachedir` 指定時是那一個）建空檔 `mod_storage/minidoracatfixesfor42/MDFX_DoorSheetView_off.txt`，資料夾不存在就自己建，重開遊戲。只管那台電腦，和 `MDFX_AddSheetQueue` 各自獨立。 |
| 出錯時 | 停用到重開遊戲，印一行，回到原版。 |

### 驗證與退場

- 離線：`lua scripts/test_door_sheet_view.lua`（53 項；`--mutants` 49 個突變全抓到）。對版：`check_vanilla_alignment.py` 登記引擎拆床單、掛床單條件、四片雙開門重建的原始碼指紋。
- 實機（42.23.0，2026-12-29，情境 `door-sheet`）：路易維爾一間美容店，北牆一扇玻璃門（12932,1666）、左右四片大櫥窗，全部拉上床單後只拆門上那片。兩人都在室內面向門，動手的人離門約 1.5 格、旁邊的人約 3.5 格，讀「看不看得到門外第 3 格」，每人拆兩次（第二次是走遠到地圖卸載再回來）。
  - 改前（0.44.0，1 輪）：4 次都等滿 10 秒仍看不到。旁邊的人畫面裡沒開燈的室內地板，平均亮度（0～255）沒床單 173、拉上 34、拆掉後仍是 34。
  - 改後（2 輪共 8 次）：拆掉後 106～183 ms 看得到；同一塊地板拆掉後 165（床單前 175、拉上 33；第 2 輪房裡開著燈，不比亮度）。四片柵門開門後換了位置的那一片也各補算一次。
  - 停用檔：放了檔的那位兩次都和改前一樣，沒放的那位 126、220 ms。
  - 和 CoverAny 同裝：80～168 ms，每次只補算一次，不重複；它不管的柵門由這裡補。
  - 正式服整組 168 個模組、一人：332、176 ms。單人 2 輪原本就正常，沒有介入。
  - 效能：專用伺服器一人，記住 49 扇門時每個 tick 約 1.9 微秒；進遊戲時走一遍 60,781 個圖塊名稱，約 0.1 秒，只做一次。
  - 看不到門外的殭屍和人，是讀引擎碼加上面的視線讀數得到的，沒有另外放殭屍拍照。
- 退場：官方讓客戶端收到拆床單時不再丟例外，而且會重算光線與視線。只補掉例外、沒有重算不算。退場後保留檔案當保險。

### Log

都在玩家的 `console.txt`，前面有 `[MinidoracatFixes] MDFX_DoorSheetView`，每次開遊戲各最多一行。

- `: redrew the view through a door after its sheet was taken down, …`：第一次補算，屬於正常。
- `is turned off by MDFX_DoorSheetView_off.txt`：玩家放了停用檔。
- `turned itself off after an error (…): …`：出錯停用，要回頭查。
- `NOT installed: engine shape changed (<缺什麼>)`、`NOT installed: could not check for …`：沒有裝，照原版，要回頭對版。

---

## MDFX_AddSheetQueue — 多人遊戲連續替幾扇門窗掛床單，只掛上第一片

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.45.0` 起） |
| 官方回報 | [#104479](https://theindiestone.com/forums/topic/104479-x/)（2026-12-29 開串，和 `MDFX_RemoveSheetQueue` 同一篇） |
| 檔案 | 玩家端 `client/Fixes/MDFX_AddSheetQueue.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。只在多人客戶端安裝；單人遊戲原版正常。要等伺服器更新並重新啟動，玩家下次連線才有（原因同 `MDFX_DoorSheetView`）。 |
| 症狀 | 一次替好幾扇門窗排了「加上床單」，只有第一扇掛上，後面的都不見；排在後面的其他動作也一起消失。 |
| 根因 | 行號為 42.23.0 原版 Lua 與反編譯快照。伺服器先掛上床單、從背包收走一張，再通知「做完了」。客戶端每個 tick 先問動作還成不成立（`LuaTimedActionNew.java:91-118`）：門窗已經有床單、或背包裡沒有床單，就算不成立（`ISAddSheetAction.lua:5-8`）。自己剛掛上的床單先到，動作就被當成中斷；中斷會清空整個佇列（`ISBaseTimedAction.lua:63-65`）。 |
| 修法 | 包 `ISAddSheetAction.isValid`。動作已經開始、原版說不成立時，看是不是自己這一片造成的：床單出現在自己要掛的那一側（`getAddSheetSquare`），或沒有床單而背包也沒有了（最後一張剛被收走）。是的話就繼續等伺服器說做完了。 |
| 照原版的情況 | 還沒開始的、別人先在窗的另一側掛了窗簾、別的 MOD 加的條件、走開、取消、伺服器拒絕：都和原版一樣中斷。不多送、不多扣、不改掛的速度。 |
| 限制 | 同一扇門、或窗的同一側被別人搶先掛上時，看不出是誰掛的：動作照樣做完，後面排的也繼續（原版會中斷）。伺服器看到已經有了就不再掛，也不收床單（`IsoDoor.java:2340-2341`、`IsoWindow.java:698`）。<br>客戶端分不出「最後一張被伺服器收走」和「最後一張因為別的原因不見」：後者會多等到伺服器回覆，走動就能取消。 |
| 關掉這一項 | 玩家在自己電腦的 `Zomboid` 資料夾建空檔 `mod_storage/minidoracatfixesfor42/MDFX_AddSheetQueue_off.txt`，資料夾不存在就自己建，重開遊戲。只管那台電腦，和 `MDFX_DoorSheetView` 各自獨立。 |
| 出錯時 | 自己的判斷停用到重開遊戲，印一行，照原版。 |

### 驗證與退場

- 離線：`lua scripts/test_add_sheet_queue.lua`，照載本機遊戲的原版動作檔（37 項；`--mutants` 24 個突變全抓到）。對版：`check_vanilla_alignment.py` 登記 `ISAddSheetAction` 的 `isValid`、`complete` 與兩個 `getAddSheetSquare` 的指紋。
- 實機（42.23.0，2026-12-29，情境 `door-sheet`）：同一間店，背包 5 張床單，分兩批排：「門、窗、窗」和「窗、窗、拉上門簾」。
  - 改前（0.44.0，1 輪）：第一批掛上 1／3，第二批掛上 1／2，門簾沒有拉。
  - 改後（2 輪）：第一批 3／3，4.1～4.2 秒；第二批 2／2，門簾也拉上，3.5 秒。床單剛好用掉 5 張。
  - 停用檔：放了檔的那位和改前一樣。和 CoverAny 同裝、正式服整組 168 個模組：都是 3／3 與 2／2。單人 2 輪不介入，也是 3／3 與 2／2。
  - 兩人同時替同一扇窗掛：伺服器上兩人合計只少 1 張。
- 退場：官方讓 `ISAddSheetAction:isValid` 在動作開始後，不再因為自己掛上的床單變成不成立。退場後保留檔案當保險。

### Log

都在玩家的 `console.txt`，前面有 `[MinidoracatFixes] MDFX_AddSheetQueue`，每次開遊戲各最多一行。

- `: kept the action queue after a sheet went up, …`：第一次讓佇列繼續，屬於正常。
- `is turned off by MDFX_AddSheetQueue_off.txt`：玩家放了停用檔。
- `turned itself off after an error: …`：出錯停用，要回頭查。
- `NOT installed: vanilla ISAddSheetAction shape changed`、`NOT installed: could not check for …`：沒有裝，照原版，要回頭對版。

---

## MDFX_RemoveSheetQueue — 多人遊戲連續拆幾扇門窗的床單，只拆第一片

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.45.0` 起） |
| 官方回報 | 連續拆只做第一扇：[#104479](https://theindiestone.com/forums/topic/104479-x/)（2026-12-29 開串，和 `MDFX_AddSheetQueue` 同一篇）。兩人同時拆同一扇窗、兩人都拿到一張：[#104481](https://theindiestone.com/forums/topic/104481-x/)（2026-12-29 開串） |
| 檔案 | 玩家端 `client/Fixes/MDFX_RemoveSheetQueue.lua`、伺服器端 `server/Fixes/MDFX_RemoveSheetQueueServer.lua`（走 `MDFX_Guard`） |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。只在多人作用；單人遊戲原版正常。連續拆由玩家端修，伺服器端補另一半；兩半都要等伺服器更新並重新啟動，玩家下次連線才有（原因同 `MDFX_DoorSheetView`）。 |
| 症狀 | 一次替好幾扇門窗排了「移除窗簾」，只有第一片拆掉，後面的都不見；排在後面的其他動作也一起消失。 |
| 根因 | 行號為 42.23.0 原版 Lua 與反編譯快照。伺服器先拿掉床單、把床單放進背包，再通知「做完了」（`ActionManager.java:69-112`）。客戶端每個 tick 先問動作還成不成立：床單不見了就不成立（`ISRemoveSheetAction.lua:5-8`）。自己剛拆掉的那片先到，動作就被當成中斷（`IsoGameCharacter.java:9198-9217`），中斷會清空整個佇列（`ISBaseTimedAction.lua:63-65`）。 |
| 修法 | 玩家端包 `ISRemoveSheetAction` 的 `isValid` 與 `stop`。`isValid` 的回傳值不改，只記下「已經開始、而且因為要拆的那片不見了才不成立」。引擎接著叫 `stop` 時，做和「做完」相同的收尾（`onCompleted`，接著開始下一個），不清空佇列。引擎照樣通知伺服器取消這個動作。<br>伺服器端包 `ISRemoveSheetAction.complete`：窗簾已經不在格子上，就不再呼叫 `removeSheet`，不給床單，回報做完。門上的床單原版會先看還在不在（`IsoDoor.java:2381-2382`），窗簾沒有（`IsoCurtain.java:56-61`），所以只補窗簾。 |
| 為什麼不照 `MDFX_AddSheetQueue` 的做法 | 那一項是讓動作繼續成立、等伺服器說做完。拆床單時若照做，床單被別人先拆走後，自己的動作不會馬上取消，伺服器會照樣把它做完。所以這一項維持原版「看到床單不見就取消」，只保留後面排的動作。 |
| 照原版的情況 | 走開、取消、受擊、床單還在時被伺服器拒絕、門被打掉、別的 MOD 加的條件：都和原版一樣中斷並清空佇列。排著的動作還沒開始，那片就被別人拆走，也照原版清空。後面沒有別的動作時，結果和原版相同。 |
| 限制 | 床單被別人先拆走時，看不出是誰拆的，一樣接著做下一個（原版會中斷）。伺服器的拒絕和床單不見剛好同一刻到，也會接著做。<br>窗簾那一格被家具佔住時，原版選單會先清空佇列再排（`ISWorldObjectContextMenu.lua:2127-2131`，`walkAdjWindowOrDoor` 沒給 `keepActions`），前面排的照樣不見；單人也一樣，不處理。<br>伺服器端那一半對每一次拆窗簾都有效，不只是連續拆的時候。 |
| 和 CoverAny 同裝 | CoverAny 撕自己的遮布用自己的動作，它自己處理了連續撕，這裡不碰；原版床單由這裡處理。兩種混著排也會全部做完。伺服器端遇到已經不見的遮布時，交給 CoverAny 自己的判斷。 |
| 關掉這一項 | 玩家在自己電腦的 `Zomboid` 資料夾建空檔 `mod_storage/minidoracatfixesfor42/MDFX_RemoveSheetQueue_off.txt`，資料夾不存在就自己建，重開遊戲。伺服器端那一半要在伺服器的 `Zomboid` 資料夾放同名的檔，重新啟動。兩邊各看各的，也和 `MDFX_AddSheetQueue` 各自獨立。 |
| 出錯時 | 玩家端自己的判斷停用到重開遊戲，印一行，照原版。下一個動作自己出錯時不攔，和原版做完後開始下一個一樣。 |

### 驗證與退場

- 離線：`lua scripts/test_remove_sheet_queue.lua`，照載本機遊戲的原版動作檔與佇列檔（83 項；`--mutants` 48 個突變全抓到）。包含兩人拆同一片、先後差 0～7 個 tick，門與窗簾各 8 種，合計都剛好一張。對版：`check_vanilla_alignment.py` 登記動作、佇列、引擎叫 `stop` 的順序、伺服器執行與兩種拆床單的原始碼指紋。
- 實機（42.23.0，2026-12-29，三項一起裝；`fixes-e2e` 的 `door-sheet`，`part=take`）。用原版選單的動作一次排：窗、窗、門、窗的床單，最後再排一個開關窗的動作。讀數由情境自動判定：
  - 專用伺服器＋兩個玩家，改後 2 輪（`fx803-tfix-1`、`fx803-tfix-2`，每輪動手的人 24 項、隊友 23 項，全過）：4 片都拆掉、拿回 4 張，最後的動作照做，從排好到做完 12.3、12.4 秒；門的光線與視線只重算一次，兩人都看得到門外。
  - 改前 1 輪（`fx803-tvan-1`，同樣條件）：只拆第 1 片（1/4）、拿回 1 張，後面全部不見。
  - 走開與取消：在第 1 片開始約 0.2 秒後走開，或直接取消，各輪各 1 次，排著的 2 片都沒動、沒有多拿床單，改前改後相同。
  - 兩人同時拆同一片（再各自排下一個動作），改後與加裝 CoverAny 共 3 輪、每輪窗 3 場門 3 場，18 場合計都只拿回一張，兩個人都接著做下一個。
  - 加裝 CoverAny 1 輪（`fx803-tcover-1`，28＋23 項）：結果相同；兩片遮布、兩片床單混著排，4 片都拿下來，床單 2 張、遮布 2 張。
  - 停用檔 1 輪（`fx803-toff-1`，18＋16 項；動手的人和伺服器停用、隊友照常）：動手的人和原版一樣只拆第 1 片，隊友照樣接著拆。
  - 正式服整套模組（`fx803-tprod-1`，伺服器的 MOD 清單與沙盒設定，1 人，12 項）：4/4 拆掉、拿回 4 張，11.5 秒。
  - 單人 1 輪（`fx803-tsp-1`，12 項）：和原版一樣 4/4，這支沒有動作。
  - 七輪的玩家端與伺服器 log 都沒有 `NOT installed`、`turned itself off`，也沒有本 MOD 的 Lua 錯誤。
- 退場：官方讓 `ISRemoveSheetAction` 在自己拆掉床單後不再清空佇列，而且 `IsoCurtain.removeSheet` 會先看窗簾還在不在。兩邊可以分開退場。退場後保留檔案當保險。

### Log

前面有 `[MinidoracatFixes] MDFX_RemoveSheetQueue`，每次開遊戲（伺服器是每次啟動）各最多一行。

- 玩家的 `console.txt`：
  - `: kept the action queue after a sheet came down, …`：第一次讓佇列繼續，屬於正常。
  - `turned itself off after an error: …`：出錯停用，要回頭查。
  - `NOT installed: vanilla ISRemoveSheetAction or ISTimedActionQueue shape changed`：沒有裝，照原版，要回頭對版。
- 伺服器的 `server-console.txt`：
  - `: a curtain was already down when its action finished, no sheet given. …`：第一次擋下，屬於正常。
  - `removeSheetQueue NOT installed: vanilla ISRemoveSheetAction shape changed`：沒有裝，要回頭對版。
- 兩邊都可能有：`is turned off by MDFX_RemoveSheetQueue_off.txt`（放了停用檔）、`NOT installed: could not check for …`（查不到停用檔，沒有裝）。

---

## MDFX_LootSettingsSync — 伺服器開著時改物品多寡，要重開伺服器才會生效

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.40.0` 起） |
| 官方回報 | [#104431](https://theindiestone.com/forums/topic/104431-x/)（2026-12-28 開串） |
| 檔案 | `server/Fixes/MDFX_LootSettingsSync.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。只在多人伺服器安裝（含從遊戲裡開的伺服器：引擎另開一個 `GameServer` 程序）；單人與多人客戶端不安裝。伺服器更新並重新啟動後生效。 |
| 症狀 | 管理員在遊戲內的沙盒設定改了「物資稀有率」底下的類別（服裝、食物、武器……共 21 類）並套用，畫面顯示新的值，伺服器生成的物品卻照舊的多寡，重開伺服器才跟上。 |
| 根因 | 這 21 個倍率是 `ItemPickerJava` 自己存的一份副本，只有 `InitSandboxLootSettings()` 會從沙盒設定抄進去（42.23.0 反編譯快照 `ItemPickerJava.java:462-485`；抽物品時讀 `getLootModifierFromType`，`:1507-1552`）。引擎只在載入世界（`IsoWorld.java:1930`）與 `IsoWorld.parseDistributions()`（`:3261-3264`）抄。原版設定畫面套用後只在管理員自己的電腦上重抄（`ISServerSandboxOptionsUI.lua` 的 `onButtonApply`），伺服器收到新設定只存、不抄（`GameServer.receiveSandboxOptions`，`GameServer.java:1614-1632`），也沒有 Lua 事件。 |
| 修法 | 掛 `OnTickEvenPaused`（`IngameState.java:1338`，每次更新的開頭、世界更新之前；沒人在線而暫停時照樣觸發）。每次讀 21 個設定值，和上次核對過的比；有變的才再比引擎正在用的倍率，真的不同才呼叫一次 `InitSandboxLootSettings()`。 |
| 什麼時候不重抄 | 只改這 21 個以外的設定、同樣的值再套用一次、別的 MOD 已經自己重抄過。發電機、各檔倍率（`…LootFactor`）、擲骰倍率、移除清單引擎每次現讀，本來就即時生效。 |
| 和原版的差異 | 套用之後，伺服器接著生成和補貨的物品用新的倍率；原版要到重開才會。**已經生成的物品不變**：打開過的箱子、已經載入過的房子裡的東西都照舊。不重讀戰利品清單、不改任何設定值、不寫檔、不廣播。 |
| 限制 | 收到設定到下一次更新（約 0.1 秒）之間生成的物品仍用舊倍率。別的 MOD 讓引擎的倍率和沙盒設定不同時，本補丁平常不會主動改回去；但開機後第一次核對、或之後核對設定有變的類別時，只要發現倍率不符，21 類就一起照沙盒設定重抄。已經載入的車，鑰匙掉落率照載入當時的設定（`BaseVehicle.java:439`）。 |
| 怎麼關掉 | 本 MOD 沒有逐項開關；移除 `MDFX_LootSettingsSync.lua` 就回到原版行為，不影響存檔。執行中出錯、重抄後引擎的倍率仍對不上設定、或某一類的設定不是有效數字時，自己停用到下次開機並記一行。遇到無效的值時本補丁不重抄，也不復原引擎先前已經載入的值。 |

### 驗證與退場

- 離線：`lua scripts/test_loot_settings_sync.lua [--mutants]`（要 Lua 5.3 以上；85 項、34 個突變全部抓到）。對版：`python scripts/check_vanilla_alignment.py`。
- 實機：`fixes-e2e` 的 `loot-fixes`，2026-12-26，42.23.0，專用伺服器＋1 個客戶端，有修正與原版各一輪。管理畫面的「沙盒設定」與「應用」都是真的點；每組抽 `ClothingStorageAllJackets` 1,000 箱。

  | 服裝倍率 | 有修正：伺服器用的倍率／原版外套 | 原版：伺服器用的倍率／原版外套 |
  |---|---|---|
  | 0.6（改之前） | 0.6／1,384 件 | 0.6／1,411 件 |
  | 套用 0 | 0／0 件 | 0.6／1,448 件 |
  | 套用回 0.6 | 0.6／1,384 件 | 0.6／1,386 件 |

  - 套用 0 之後第一次去 Rosewood，讀引擎自己生成的 635 個容器：有修正 2,590 件物品裡 0 件衣物，原版 2,535 件裡 80 件。
  - 只改一個無關的設定（「武器多重打擊」）套用一次、同樣的值再套用兩次：重抄次數都沒有增加。
  - 伺服器自己用程式一次改 21 類：重抄 1 次、21 類全部對上；原版有 20 類沒跟上（另一類彈藥設的值剛好等於舊值，看不出來）。
  - 沒有人在線、世界暫停時由伺服器改成 0、0.0000005、0.6：都在下一次更新生效。
  - 成本：平常每次更新的檢查約 0.004 ms（20,000 次共 82 ms），重抄一次不到 0.001 ms（2,000 次共 1 ms）。
  - 2026-12-28 另走一輪，伺服器與玩家端都沒裝任何模組，照官方回報的八個步驟：畫面結果和原版那輪相同。改成 0 之後看 16 個衣架，11 個有衣服；重開後換一間店看 13 個，全空。
- 退場：官方在伺服器收到或改動沙盒設定後自己重抄，或抽物品時直接讀設定。那時引擎的倍率一直等於設定，本補丁自動不介入（診斷行不再出現），就可以移出本檔。

### Log

- `[MinidoracatFixes] MDFX_LootSettingsSync loot settings changed while the server was running (<類別> <舊> -> <新>); …`——每次開機第一次重抄時一行，印在伺服器。類別是引擎的名稱（服裝＝`Clothing`）；一次改了好幾類只列第一個，全部都會生效。
- `… disabled: <類別> loot still uses <舊> instead of <新> after re-reading the settings …`——重抄後仍對不上，多半是別的 MOD 換掉了重抄那一步；停用到下次開機。
- `… disabled: the <類別> loot setting is not a valid number …`——別的 MOD 把那一類的設定寫成無效的值（例如 0 除以 0）；本補丁不重抄，停用到下次開機。
- `… disabled after an internal error …`——自己出錯，停用到下次開機，之後和原版相同。
- `… NOT installed: engine API shape changed; …`——要回頭對版。

---

## MDFX_JacketDistribution — 別的 MOD 加進共用外套清單的物品永遠不會出現

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.40.0` 起） |
| 檔案 | `server/Fixes/MDFX_JacketDistribution.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。單人與多人伺服器都作用（無閘門；多人客戶端也會整理自己那份清單，但物品由伺服器生成）。伺服器更新並重新啟動後生效。 |
| 症狀 | MOD 把外套加進原版的共用清單 `ClothingStorageAllJackets`（服裝店倉庫、百貨公司、當鋪），遊戲裡卻一件也不會出現，沒有錯誤訊息。 |
| 根因 | 戰利品清單是「名稱、權重」兩格一組。這張清單的最後一行多寫了一個 7（`media/lua/server/Items/ProceduralDistributions.lua:11373`：`"Jacket_WhiteTINT", 10,7`），整張變成 29 格。引擎兩格兩格讀，名稱不是字串或權重不是數字就跳過、不報錯（`ItemPickerJava.java:395-417`），所以接在後面的每一組都錯開一格、全部被丟掉。原版自己的 14 組不受影響。 |
| 修法 | 掛 `OnInitWorld`（三個 `DistributionMerge` 事件之後、引擎讀清單之前，`IsoWorld.java:1911-1925`）：從頭兩格兩格核對，找到第一個配不成對的位置，那一格是 7、前一組是 `Jacket_WhiteTINT`、拿掉後後面每一組都是「字串、數字」，才拿掉那一格。 |
| 什麼時候不動 | 清單已經對齊（官方修好，或別的 MOD 已經拿掉）。清單不是認得的樣子（例如 MOD 接的東西自己就配不成對）時整張不動，記一行。 |
| 和原版的差異 | 原版 14 組外套的名稱、權重、順序和設定的輪數不變，引擎每組各自擲骰。MOD 接在這張清單後面的物品，從永遠不出現變成照它寫的權重出現。抽中的東西箱子放不下、或那種容器不收時（例如衣架不收湯匙，`ItemContainer.java:284`），引擎整個停止再抽（`ItemPickerJava.java:1039-1042`），所以 MOD 物品多時會佔掉一些原版外套的位子（和其他正常的清單一樣）。只影響之後生成的箱子。 |
| 限制 | 在本補丁之後才執行、又不核對內容就刪固定第 29 格的 MOD 會刪錯；目前沒有看到這種 MOD。只在進世界時核對一次：有人在遊戲開著時用指令重新載入那支原版檔，7 會回來，重開就好。 |
| 和其他 MOD | 離線把真的 MOD 檔接到原版清單上（2026-12-26）：接回 Spongie's Clothing 18 組、ClothesBOX 17 組、Vanilla Outfits Expanded 8 組、Kuromi 7 組、Frockin Wiseguys 1 組，五個一起共 51 組。世界載入後才接、再自己重讀清單的 MOD（例如 School's Out - Clothes）也正確。 |
| 怎麼關掉 | 本 MOD 沒有逐項開關；移除 `MDFX_JacketDistribution.lua` 就回到原版行為，不影響存檔。 |
| 官方回報 | 不回報。原版自己的 14 組照樣抽得到，要有 MOD 在清單後面加東西才看得出錯；官方的回報版不收裝了 MOD 才碰得到的問題 |

### 驗證與退場

- 離線：`lua scripts/test_jacket_distribution.lua [--mutants]`（照載本機原版 `ProceduralDistributions.lua`；37 項、21 個突變全部抓到）。對版：`python scripts/check_vanilla_alignment.py`。
- 實機：`fixes-e2e` 的 `loot-fixes`（前一項同一個情境），2026-12-26，42.23.0，單人與專用伺服器各三輪。清單後面接兩件權重 100 的測試物品：湯匙在載入檔案時接，叉子在世界載入後才接、再自己重讀清單。每組抽 1,000 箱：

  | 條件 | 單人：湯匙／叉子 | 專用伺服器：湯匙／叉子 |
  |---|---|---|
  | 原版 | 0／0 件 | 0／0 件 |
  | 有修正 | 2,399／2,421 件 | 2,364／2,426 件 |
  | 別的 MOD 已經拿掉 7，再加本修正 | 2,394／2,338 件 | 2,340／2,377 件 |

  - 別的 MOD 已經拿掉 7 的那兩輪，本修正拿掉 0 次。
  - 原版 12 種外套合計（服裝倍率 0.6）：沒有修正 6 組平均每 1,000 箱 1,403.8 件，有修正 9 組平均 1,404.6 件，差 0.05%。
- 退場：官方拿掉那個 7，或引擎改成不靠兩格一組讀。官方拿掉後清單自己就對齊，本補丁自動不動（診斷行不再出現），就可以移出本檔。

### Log

- `[MinidoracatFixes] MDFX_JacketDistribution removed a stray number (entry <位置>) from the ClothingStorageAllJackets loot list; <n> item(s) added behind it by mods can spawn again.`——進世界時一行；同一次開機再進世界，清單已經對齊就不再印。單人、伺服器和多人玩家自己的遊戲都會印，多人的生成結果以伺服器那一行為準。沒有 MOD 加東西時 n 是 0，屬於正常。
- `… NOT installed: the ClothingStorageAllJackets list has an unknown shape at entry <位置> …`——清單被官方或別的 MOD 改成不認得的樣子，整張沒動。
- `… NOT installed: there is no ClothingStorageAllJackets item list …`——這張清單不在，或沒有 `items`。
- `… NOT installed: …`（其他）——掛點或清單不在，要回頭對版。

---

## MDFX_LeatherDistribution — 皮革作坊的箱子和架子大半是空的，找不到大張皮革

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.50.0` 起） |
| 檔案 | `server/Fixes/MDFX_LeatherDistribution.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。單人與多人伺服器都作用（無閘門；多人客戶端也會整理自己那份清單，但物品由伺服器生成）。伺服器更新並重新啟動後生效。 |
| 症狀 | 羅斯伍德的皮革作坊（原版地圖只有這一間，8305,11295），裡面的金屬架和木箱大半打開是空的，而且永遠找不到大型原始皮（`Base.Leather_Crude_Large_Tan`）。沒有錯誤訊息。玩家回報：[issue #9](https://github.com/Minidoracat/MinidoracatFixesFor42/issues/9)。 |
| 根因 | 房間的容器用名稱指定要抽哪張戰利品清單。`media/lua/server/Items/Distributions.lua` 有 4 處寫 `CrateLeather_Large`（第 4368、4375 行 `bagworkshop`，第 11143 行 `leatherworkshop`，第 15329 行 `upholsteryworkshop`），清單實際叫 `CrateLeatherLarge`（`ProceduralDistributions.lua:15617`）。引擎先照權重抽一個名稱，再去查清單，查不到就直接返回、什麼都不放，也不改抽別張（`ItemPickerJava.java:839-861`）。這 4 處都是中張 60、大張 100，所以每個容器有 100/160＝62.5% 的機會抽到不存在的清單。同樣放皮革的家具作坊寫的是對的名稱（`Distributions.lua:8675`），不受影響。 |
| 修法 | 掛 `OnInitWorld`（三個 `DistributionMerge` 事件之後、引擎讀清單之前，`IsoWorld.java:1911-1926`）：把所有房間清單裡寫 `CrateLeather_Large` 的名稱改成 `CrateLeatherLarge`。看名稱，不看是哪個房間，所以照抄原版作坊的 MOD 地圖也一起改到。不改成「補一張同名清單」：兩個名稱指到同一張表時，會逐張改權重的 MOD 會把它改兩次。 |
| 什麼時候不動 | 已經有 `CrateLeather_Large` 這張清單（官方或別的 MOD 補了），或沒有人寫這個名稱（官方改對了）：什麼都不做，也不印。某個容器裡已經另外寫了 `CrateLeatherLarge`（別的 MOD 加的）：那個容器不動，因為引擎用名稱當鍵（`ItemPickerJava.java:833-836`），兩筆同名時後面的權重會蓋掉前面的。兩張清單都不在、或戰利品表不是認得的樣子：不動，記一行。 |
| 和原版的差異 | 這 4 處原本抽到不存在清單的那 62.5%，現在抽大張皮革。中張皮革抽到的機率不變（37.5%）；清單內容、權重、輪數和每處的數量上下限都不改。其他房間不變。 |
| 限制 | 只影響之後生成和補貨的容器：走過那間作坊的存檔，箱子已經決定好內容，不會自動補。只在進世界時改一次，之後才加進來、又寫錯名稱的不會改。 |
| 和其他 MOD | 2026-12-30 查過本機訂閱的 738 個 Workshop MOD，沒有一個寫到這兩個清單名稱。 |
| 怎麼關掉 | 本 MOD 沒有逐項開關；移除 `MDFX_LeatherDistribution.lua` 就回到原版行為，不影響存檔。 |
| 官方回報 | [#104525](https://theindiestone.com/forums/topic/104525-x/)（2026-12-31 開串）；舊串 [#99205](https://theindiestone.com/forums/topic/99205-x/?do=findComment&comment=501515) 留言連過去 |

### 驗證與退場

- 離線：`lua scripts/test_leather_distribution.lua [--mutants]`（照載本機原版 `Distributions.lua`、`ProceduralDistributions.lua`、`SuburbsDistributions.lua`；36 項、23 個突變全部抓到）。對版：`python scripts/check_vanilla_alignment.py`。
- 實機：`fixes-e2e` 的 `leather-workshop`，2026-12-30～31，42.23.0，新存檔、材料類物資稀有率 0.6。站進作坊，把每個容器清空、請引擎重新生成，整間重抽 400 次。皮革作坊 14 個容器（10 個金屬架、4 個木箱，垃圾桶不算），共 5,600 箱次；家具作坊一樓 12 個金屬架當對照，共 4,800 箱次。每種條件 1 輪；多人是專用伺服器，讀伺服器端。「原版」兩欄載的是還沒有這支修復的本 MOD（0.49.0）；完全不裝本 MOD 的是 2026-12-30 調查時的單人 2 輪各 200 次：皮革作坊全空 3,636／5,600（64.9%）、大型 0 張、中型 13.6 張，家具作坊全空 254／4,800（5.3%）：

  | 各重抽 400 次 | 單人原版 | 單人有修正 | 多人原版 | 多人有修正 |
  |---|---|---|---|---|
  | 皮革作坊：全空的箱次 | 3,586（64.0%） | 273（4.9%） | 3,661（65.4%） | 294（5.25%） |
  | 皮革作坊：大型原始皮，每次 | 0 張 | 23.2 張 | 0 張 | 22.9 張 |
  | 皮革作坊：中型原始皮，每次 | 14.0 張 | 13.9 張 | 13.3 張 | 13.9 張 |
  | 家具作坊：全空的箱次 | 265（5.5%） | 258（5.4%） | 265（5.5%） | 256（5.3%） |
  | 家具作坊：大型原始皮，每次 | 8.8 張 | 8.4 張 | 9.3 張 | 9.2 張 |
  | 家具作坊：中型原始皮，每次 | 22.7 張 | 23.3 張 | 22.4 張 | 22.4 張 |

  - 第一次走進皮革作坊、引擎自己生成的那一次，14 個容器裡全空的：單人原版 11 個、有修正 0 個；多人原版 7 個、有修正 1 個。
  - 修好後剩下的約 5% 是每件物品各自擲骰、剛好都沒中，和寫對名稱的家具作坊一樣。
- 退場：官方把那 4 處的名稱改對，或補上同名清單。官方修好後本補丁自動不動（診斷行不再出現），就可以移出本檔。

### Log

- `[MinidoracatFixes] MDFX_LeatherDistribution renamed <n> loot entries from CrateLeather_Large (no such list) to CrateLeatherLarge; leather workshop crates and shelves can hold large leather again.`——每次進世界一行，原版是 4 處（回主選單會重建整個 Lua 環境，再進世界時重新改、重新印，`LuaManager.java:1071-1094`）。單人、伺服器和多人玩家自己的遊戲都會印，多人的生成結果以伺服器那一行為準。
- `… NOT installed: there is no CrateLeatherLarge loot list …`——兩張清單都不在（官方或別的 MOD 改過），沒有動。
- `… NOT installed: …`（其他）——掛點或戰利品表不在、或不是認得的樣子，要回頭對版。

---

## MDFX_MetalBarCondition — 拆下釘在門窗上的鐵棒，拿回來每根只剩 1 點耐久

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.53.0` 起） |
| 檔案 | `server/Fixes/MDFX_MetalBarCondition.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。單人與多人伺服器都作用；多人客戶端不安裝（它不跑 `complete`，拿到的是伺服器送來的物品）。伺服器更新並重新啟動後生效。 |
| 症狀 | 把三根鐵棒（`Base.MetalBar`，滿耐久 8）釘在門窗上再拆下來，不管原本多新，三根都只剩 1 點耐久；血量不到 375 時是 0 點，也就是壞的。沒有錯誤訊息。來源：做 Cover Any 的木板時量到（[issue #11](https://github.com/Minidoracat/MinidoracatFixesFor42/issues/11)），沒有玩家回報。 |
| 根因 | `IsoBarricade.removeMetalBar`（`IsoBarricade.java:173-181`）算完要還的耐久後寫 `Math.min(滿耐久 × 比例, 1.0F)`；同一個檔的木板（`:114`）、金屬片（`:222`）是 `Math.max`。比例的除數也不對：釘上去的血量是 耐久 ÷ 滿耐久 × 5,000 × 技能加成（`:159`、`:163`），拆的時候除以 3,000（`:177`）。`ISUnbarricadeAction:complete`（`ISUnbarricadeAction.lua:120-131`）再把第一根的耐久抄給第二、三根。 |
| 修法 | 包住引擎方法表（`__classmetatables`）的 `removeMetalBar`。拆之前先讀 `getHealth()`；原版回傳的耐久不超過 1 才設成 `floor(max(滿耐久 × min(血量 ÷ 5,000, 1), 1))`。第一根在 `complete` 放進背包之前就改好，第二、三根由原版照抄，三個封包送出的都是改好的數字。 |
| 為什麼是 5,000 | 只把 `min` 改成 `max`、照舊除以 3,000 的話，耐久 5 的鐵棒釘上去是 3,125 血，馬上拆就變回 8 點，等於免費修好。用釘的時候的 5,000，沒有技能加成時釘多少拆多少，和木板、金屬片一樣。 |
| 什麼時候不動 | 原版回傳超過 1 點（官方修好了，或別的 MOD 已經改好）；算出來和原版一樣（滿耐久 8、血量 375～1,249 時兩邊都是 1 點；不到 375 時原版是 0 點，會改成 1 點）；沒有鐵棒可拆。木板與金屬片走別的方法，碰不到。 |
| 和原版的差異 | 鐵棒照拆之前的血量還耐久。拿回幾根、經驗、動作時間、工具、釘上去的血量都不變。 |
| 地圖自己放的鐵棒 | 沒有帶物品，血量是 3,000（`addMetalBar(null, null)`、`MOBarricade.lua:45`），沒被打過的拆下來是 4 點（8 × 0.6＝4.8，捨去小數）。這是照同一條算的預期結果。 |
| 限制 | 一、釘的時候引擎只看第一根的耐久，另外兩根不管；拆下來三根都是同一個數字，所以耐久 8、1、1 的三根混著釘（金工 3 級、沒被打過），引擎拿到 8 點那根就還三根 8 點，拿到 1 點那根就還三根 1 點。0 點（壞掉）的配方不收。釘的那一段不在本修復範圍。二、金工等級的加成照樣算進血量：釘鐵棒的最低等級 3 級（1.14）捨去小數後剛好釘多少拆多少；4 級（1.18）耐久 5 拆回來還是 5、6 變 7、7 變 8；10 級（1.5）5 變 7、6 以上變 8。滿血比 5,000 多，「打掉一半」還幾點也跟著等級走：滿耐久的鐵棒 3 級還 4 點（剩 2,850 血），10 級還 6 點（剩 3,750 血）。原版的木板和金屬片也這樣。三、多人看伺服器那一份血量。四、已經變成 1 點的補不回來。 |
| 和其他 MOD | Cover Any 從 `42.23.0-0.5.0` 起用同一個算法包同一個方法。一起裝時三根都和只裝一個時一樣（離線 4 種組合、實機單人兩種載入順序與多人一輪，讀數在下面）。Cover Any 先載入時由它先改好，本修復的那一行 log 不會出現。 |
| 怎麼關掉 | 本 MOD 沒有逐項開關；移除 `MDFX_MetalBarCondition.lua` 就回到原版行為，不影響存檔。 |
| 官方回報 | [#104567](https://theindiestone.com/forums/topic/104567-x/)（2027-01-02 開串）；舊串 [#39523](https://theindiestone.com/forums/topic/39523-x/?do=findComment&comment=501593) 留言連過去 |

### 驗證與退場

- 離線：`lua scripts/test_metal_bar_condition.lua [--mutants]`（照載本機原版 `ISUnbarricadeAction.lua`，引擎公式照反編譯重寫）。對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，情境 `metal-bar`，每輪 15 案，三根各自讀）：
  - 單人（2027-01-01，原版 2 輪、修正版 3 輪，都 PASS；除了混著釘那案，各輪數字相同）。三根都一樣，寫成「拆之前的血量：原版 → 修正」。直接釘、沒有技能加成：耐久 8 沒打過 5,000：1 → 8；剩 2,500：1 → 4；剩 100：0（壞的）→ 1；耐久 5 沒打過 3,125：1 → 5；地圖自己放的 3,000：1 → 4。玩家自己釘：金工 3 級耐久 8（5,700）1 → 8、耐久 5（3,562）1 → 5；金工 10 級耐久 8（7,500）1 → 8、耐久 5（4,687）1 → 7；金工 3 級 8、1、1 混著釘，修正版兩輪引擎拿到 1 點那根（712 血），還 1 點；一輪拿到 8 點那根（5,700 血），還 8 點。原版兩輪都還 1 點。木板（1,000／500 血）10／5、金屬片（5,000／2,500 血）10／5、金工 10 級釘 6 點金屬片（4,500 血）9，兩輪相同。
  - 和 Cover Any `42.23.0-0.5.0` 一起裝（2027-01-01，`MinidoracatCoverAnyFor42` 的情境 `board-sp`、`board-mp`，`sets=bars`，都 PASS）：單人兩輪（本 MOD 先載入、Cover Any 先載入），多人一輪（本 MOD 先載入）。三根都一樣：金工 3 級耐久 8 沒打過 8、剩 2,500 血 4、剩 100 血 1、耐久 5 沒打過 5；地圖自己放的 4；金工 10 級耐久 8 是 8、耐久 5 是 7。木板與金屬片打到剩一半都是 5。三輪這九案的數字相同，多人那輪伺服器與玩家背包也相同。本修復的 log 在本 MOD 先載入的兩輪出現，Cover Any 先載入的那輪沒有。
  - 多人只裝本 MOD（2027-01-02，專用伺服器、1 個玩家，原版與修正版各 1 輪，都 PASS）：15 案的血量與耐久和單人相同，伺服器與玩家背包的數字也相同；混著釘那案兩輪都拿到 1 點那根（712 血），還 1 點。修正版拆完只重開玩家端再進伺服器，直接釘的五組（8、4、1、5、4 點，各三根）在伺服器與玩家背包都和重開前相同。
- 退場：官方把 `removeMetalBar` 的 `Math.min` 改成 `Math.max`，而且除以 5,000。Lua 看不到方法內容，靠 `check_vanilla_alignment.py` 的 Java 指紋發現。官方修好後本修復自動不動（滿耐久 8 時，血量至少 1,250 原版回傳就超過 1；低於 1,250 兩邊都是 1），就可以移出本檔。官方只改 `Math.max`、除數還是 3,000 時，本修復也會讓開，舊鐵棒釘拆會變新：到時再決定要不要改寫。

### Log

- `[MinidoracatFixes] MDFX_MetalBarCondition: gave back metal bars at condition <n> instead of <0 或 1> (the barricade had <血量> health); logged once per session.`——第一次真的改到時一行。
- `… could not work out the condition; using vanilla: …`——算的時候出錯，那一次照原版還。
- `… NOT installed: engine API shape changed`——引擎類別或方法不見了，要回頭對版。

---

## MDFX_StaleWornGuard — 把穿著的東西放到地上後，身上還畫著它、要重登（單人：重新讀檔）才好

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_StaleWornGuard.lua` |
| 影響版本 | Build 42.22.2 實測（原版 Lua 與反編譯快照 `42.22.2-20261109`）；玩家回報在 42.21.0 |
| 端 | 多人遊戲的伺服器與單人（載檔時 `isClient()` 就不安裝：多人客戶端不作用） |
| 類型 | 原版**放下物品時不清穿戴**；事後拿掉，不改放置的流程 |
| 狀態 | **現役**（`42.22.2-0.18.0` 起） |

### 症狀

- 多人遊戲用右鍵「放置物品」把穿著的背包（或衣物）放到地上：物品離開物品欄、地上有，但背上照畫，背包給的快捷列欄位不消失，重新登入才好。
- 玩家回報（Discord 影片，2026-11-10，42.21.0 正式服）：背包「脫不下來，需要重登解決」。原版 `Base.Bag_ALICEpack` 照同樣操作一樣會，不是物品 MOD 的問題。
- 單人：開著外觀類 MOD 時同樣會發生，重新讀檔才好；不開時原版先脫下再放，不會發生（實機見「驗證」）。
- 右鍵「扔掉」「解除裝備」不受影響。

### 根因（行號為 42.22.2 原版 Lua 與反編譯快照）

1. **要不要先脫下，由客戶端在排動作的那一刻判斷**：`ISPlace3DItemCursor:create`（`server/BuildingObjects/ISPlace3DItemCursor.lua:27`、`:38`）用
   `self.chr:isEquipped(item)` 決定要不要在 `ISDropWorldItemAction` 前面排 `ISUnequipAction`。
2. **伺服器放下時不碰穿戴**：`ISDropWorldItemAction:complete`（`shared/TimedActions/ISDropWorldItemAction.lua:81-91`）只 `AddWorldInventoryItem`、
   `getInventory():Remove`、`sendRemoveItemFromContainer`。客戶端沒排脫下，伺服器與客戶端的穿戴清單就都留著那件。
3. **主路徑：客戶端那一刻判斷錯**。外觀類 MOD（實測 Mirage Wardrobe，Workshop 3770186452）在 `OnTick` 到 `OnPostRender` 之間把角色的 WornItems
   換成複製品；放置游標是在繪製畫面時放下的（`DoTileBuilding`），那時 `isEquipped` 讀到複製品、回 false，只排放下。
4. **伺服器照收客戶端的穿戴清單**。`SyncClothingPacket.process`（`SyncClothingPacket.java:176-217`）把清單上伺服器沒穿著的編號穿回去（`:192-204`）；
   物品欄裡找不到該編號時，`InventoryItemFactory.CreateItem` 另建一件同編號的物件穿上（`:195-200`）。背包不是 `Clothing`，`:193` 的轉型恆為 null，
   所以清單上的背包每收到一次清單就重穿一次；物品欄裡沒有它時，每次都另建一件新的。兩個後果：
   - **次路徑**（不靠外觀 MOD）：脫下之後、放下之前到的舊清單把那件穿回，接著放下，結果和主路徑相同。
   - **真物品被換成另建的物件**：客戶端還當它穿著時，放下之後送來的每一份清單都把伺服器的穿戴換成另建的物件（不在任何容器、也不在地上）。
5. **重登會好**：存檔用物品欄索引記穿戴（讀檔 `IsoPlayer.java:1263-1264`），那件已不在物品欄。

### 修法

- **掛點**：伺服器 `OnTick`，每 `CHECK_MS`（1000 ms）檢查一次；其餘 tick 只比一次時間（`getTimestampMs` 是系統時鐘，被往回調超過一個間隔時不等它追上）。
- **單人**：同一支、同一套判定，看本機玩家（`getNumActivePlayers`／`getSpecificPlayer`，沒人的位置跳過），掛 `OnTickEvenPaused`、不掛 `OnTick`。
  外觀 MOD 在 `OnTick` 把穿戴清單換成複製品、`OnPostRender` 才換回，`OnTick` 裡讀到、改到的可能是複製品；`OnTickEvenPaused`（`IngameState.java:1346`）在
  `IsoWorld.update`（`:1535`）與 `OnTick`（`:1653`）之前，每幀一次更新接一次繪製（`GameWindow.java:667-691`），這時是真清單。單人沒有穿戴清單的封包，實際只會走「在地上／在別的容器」那一種。
  拿掉成功後補發 Lua 的 `OnClothingUpdated`（照 `ISUnequipAction:complete` `:132`）：`setWornItem` 自己不發，快捷列與物品欄靠它重算（`ISHotbar.lua:837-845`）；多人由客戶端收到新清單時發（`SyncClothingPacket.java:227`），伺服器不補。
  單人放到地上的物品，放下那一刻 `getContainer()` 是 nil，稍後變成地面的容器，`getWorldItem()` 一直有值（實機 `swe2e-sp-mir-1111a`：`DROP.complete` 當下 `container=nil worldItem=true`，8 秒後 `container=floor worldItem=true`；伺服器上一直是 nil）。
  所以判定先看 `getWorldItem()`，兩種形狀的診斷行都寫 `on the ground`。
- **記先例**：每位活著的玩家（伺服器 `getOnlinePlayers()`），逐件看 WornItems；穿著、而且 `getContainer()` 就是自己主物品欄的物品，把編號記在這位玩家名下。
  玩家離線就整份丟掉。
- **判定**：下面兩種算殘留，**同一個編號連兩次檢查都成立**才處理（照編號記，不照物件：另建的物件每收到一次清單就換一件）：
  - 它在別處，照這個順序看：`getWorldItem()` 不是 nil（在地上；這時 `getContainer()` 是 nil 或地面的容器），或 `getContainer()` 是別的容器（被撿走、被搬走）。
  - 不在任何容器、也不在地上（照清單另建的物件），而且這位玩家名下記過同一個編號。
- **處理**：`player:removeWornItem(item, false)`。它走原版 `setWornItem`（`IsoGameCharacter.java:3460-3518`），伺服器把新的穿戴清單送給所有客戶端
  （`IsoPlayer.syncClothing`，`IsoPlayer.java:8956-8959`），客戶端照清單拿掉（`SyncClothingPacket.java:181-190`），快捷列跟著重算。
  第二個參數必須是 false：true 時物品欄放不下就把這件再丟到地上一次（`IsoGameCharacter.java:3477-3487`）。
- **登記回每幀更新清單**：`setWornItem` 會把舊的那件排進 `IsoCell` 的移出清單（`:3464-3466`）；真物品這時已經在地上或別人的容器裡，
  拿掉後呼叫 `getCell():addToProcessItems(item)`（和 `ItemContainer.AddItem` `:540-542` 相同：取消移出，不需要更新的物品下一輪自己退出）。
  不補的話，被別人撿走的那件會停止更新（讀碼：例如設了鬧鐘的手錶，`AlarmClockClothing.java:106-140`）。另建的物件不登記。
- **拿不掉的不碰、不重試**：可以同時穿多件的部位（`BodyLocationGroup.isMultiItem`）不呼叫 `removeWornItem`：`WornItems.setItem` `:54-59` 在那裡不移除，`setWornItem` 還會把該部位的第一件（不一定是這一件）移出每幀更新清單。
  呼叫後那件還在穿戴清單的（Java 端出錯被 Kahlua 記錄後照常返回）一樣。兩種都記一行 `could not remove stale worn item …`（每次啟動只記第一件），這個編號之後不再處理，不讓伺服器每兩秒重送一次穿戴清單。
- **不動的**：沒有先例的另建物件。繃帶與傷口模型在 42.22.2 由客戶端建立（`IsoGameCharacter.java:17421-17429`，只在非伺服器端），伺服器照清單另建，
  在伺服器上從來不在物品欄裡（42.23.0 起由伺服器自己建、放進物品欄再穿上，`:17215`、`:17306-17314`，照一般穿著的物品看，同樣不動）；客戶端自己建物品穿上的 MOD 也是這個形狀。死亡的角色不看。
- **自保**：每次檢查整段 `pcall`；出錯就停用本補丁並印一次。缺事件（伺服器 `OnTick`、單人 `OnTickEvenPaused`）、玩家清單（伺服器 `getOnlinePlayers`、單人 `getNumActivePlayers`／`getSpecificPlayer`）、`getTimestampMs` 或 `getCell` 印 `NOT installed`、不登記。
- **診斷**：每次介入印一行 `MDFX_StaleWornGuard removed stale worn item <物品>#<編號> (on the ground|in another container|re-created from a client list) from player="<帳號>" at <x>,<y>,<z> (#n)`，
  每次啟動最多 20 行（之後照樣處理、不再記）。要能從伺服器 console 統計發生次數，所以不是一個 session 一次。

選輪詢、不包 `ISDropWorldItemAction:complete`：正式服那次回報走哪一條路還沒確認，輪詢只看結果（穿著的物品在別處），兩條路與之後才發現的路都接得住。

### 與原版的差異

- 已經在地上或別的容器裡、卻還穿著的物品（以及多人伺服器上頂替它的另建物件），一到兩秒內從穿戴拿掉（原版留到重新登入或讀檔）。使用者 2026-11-10 同意（Bags session 交接：「修法放家族 Fixes，做成伺服器端自動修復」），2026-11-11 同意單人也修（「單人也修」）。
- 正常的穿、脫、換穿、扔掉、放置都不經過本補丁；繃帶與傷口模型不動。

### 已知限制

- 介入要等一到兩次檢查（1–2 秒）；這段時間背上還畫著。客戶端在收到伺服器的新清單之前又送出舊清單時，伺服器會再穿回一次，下一到兩次檢查再拿掉。
- 穿上不到一次檢查（1 秒）就放下、而且伺服器的穿戴已被換成另建的物件時，沒有先例可比，不處理，照原版留到重登。
- 可以同時穿多件的部位（原版只有繃帶、傷口、殭屍傷痕三種）上的殘留拿不掉，記一行後不處理。
- 別的 MOD 若讓穿著的物品留在主物品欄以外的容器超過兩次檢查，會被本補丁脫下。原版的穿上（物品要在物品欄裡才穿）、脫下、換穿、搬移、交易都在同一步處理完（讀碼：`ISWearClothing.lua:13`、`:118-121`、
  `ISUnequipAction.lua:112`、`ISClothingExtraAction.lua:121-138`、`ISTransferAction.lua:86-92`），沒有這種狀態；目前沒有已知這樣做的 MOD。
- 單人遊戲裡，別的 MOD 若在 `OnTickEvenPaused` 之前就把穿戴清單換成複製品，本補丁看不到真清單、不會介入（Mirage Wardrobe 是在 `OnTick` 換，實機有效）。
  某一幀繪製後外觀 MOD 沒把清單換回時（讀碼：睡覺畫面全黑時不觸發 `OnPostRender`，`IngameState.java:1195-1200`；Mirage 另在 `OnPreUIDraw`、`OnRenderTick` 與下一次 `OnTick` 開頭補換回），那一次檢查看到的是複製品：複製品不在容器也不在地上、沒有先例，不動，等之後看到真清單再處理。這個情況沒有實測。
- 不處理客戶端為什麼判斷錯；外觀 MOD 與原版游標都不改。

### 驗證

`lua scripts/test_stale_worn_guard.lua` — 70 項，全綠。假 Java 端照快照形狀模擬 WornItems、物品的容器與地上物件、`removeWornItem(item, forceDropTooHeavy)`（含把該部位第一件移出每幀更新清單、多件部位不移除）、
`IsoCell.addToProcessItems`、線上玩家清單、本機玩家（含空位）、兩個事件的先後、伺服器照清單另建同編號物件。涵蓋：在自己物品欄的穿著不動；在地上、在別的容器的連兩次才拿掉、參數是 false、拿掉後仍在每幀更新清單；
只成立一次或不連續的兩次不動；另建的物件有先例才拿掉（物件每次換新也一樣、被穿回會再拿一次、不登記每幀更新）、沒有先例或只有別人的先例不動；死亡角色不看；
兩次檢查至少隔 1000 ms、系統時鐘往回調時不卡住；同一位玩家多件與多位玩家；拿不到穿戴清單或物品欄的角色跳過；多件部位不呼叫、同部位的物品都留在每幀更新清單；呼叫後還在的只試一次（物件每次換新也一樣）、真物品仍登記回每幀更新清單；兩種都只記一行、不算已處理；離線後不留先例；
log 上限與上限提示；出錯後停用並只印一次；多人客戶端不安裝；缺 API 印 `NOT installed`；重複載入不疊。
單人：掛 `OnTickEvenPaused`、不掛 `OnTick`（伺服器相反）；缺事件或本機玩家 API 不安裝；看本機玩家、空位跳過、不讀線上玩家清單；拿掉後對那位玩家發 `OnClothingUpdated`，沒拿掉的與伺服器不發。

**mutation 驗證**（`--mutants`，49 個全部抓到）：判定的每個分支與先後、先例的記錄（只記在物品欄裡的）／分玩家／離線清除、連兩次與可疑清單的換新、檢查間隔與時鐘往回、死亡與兩份清單的檢查、由後往前掃、
`removeWornItem` 的呼叫與第二個參數、多件部位不呼叫、呼叫後的確認與不重試（照編號記）、登記回每幀更新清單（真物品要、另建的不要、要在確認之前）、計數、log 上限、多人客戶端的閘門、
單人的事件／玩家清單／空位／`OnClothingUpdated`（單人要發、伺服器不發、沒拿掉不發）、形狀檢查、`pcall` 與停用各一個以上。

`python scripts/check_vanilla_alignment.py` 登記 14 條（單人兩條：`IngameState` 裡 `OnTickEvenPaused` 在 `IsoWorld.update` 與 `OnTick` 之前、`getNumActivePlayers`／`getSpecificPlayer`）：成因三條（`ISDropWorldItemAction:complete` 放下到移出物品欄之間沒有脫下、`ISPlace3DItemCursor:create` 用 `isEquipped` 決定排不排脫下、
`SyncClothingPacket.process` 對背包每次都重穿、照清單穿回並另建沿用編號的物件）、依賴（`removeWornItem`→`setWornItem`→`syncClothing` 與移出每幀更新清單、`isDead`、伺服器 `syncClothing` 的 `sendToAll`、
`WornItems.getItemByIndex`／`size`／`contains`／`getLocation`／`getBodyLocationGroup` 與 `setItem` 對多件部位不移除、`BodyLocationGroup.isMultiItem`、`InventoryItem.getContainer`／`getWorldItem`／`getID`、`IsoCell.addToProcessItems`、`getOnlinePlayers`）、前提兩條（`ItemContainer.Remove` 把 `container` 設成 null、
`IsoGridSquare.AddWorldInventoryItem` 會 `setWorldItem`）；退場提示兩條：`ISDropWorldItemAction.lua` 出現 `removeWornItem`／`setWornItem`／`getWornItems():remove`，或 `ItemContainer.Remove` 裡出現 `removeWornItem`。

實機（`fixes-e2e` skill 的 `stale-worn`，2026-11-10～11，42.22.2，9950X3D；多人是專用伺服器＋一個客戶端；只用原版物品 `Base.Bag_ALICEpack`，外觀 MOD 是 Mirage Wardrobe 的乾淨外觀）。多人：

- 原版對照 `swe2e-ctl-mir-1110b`（沒有本檔，開 Mirage）：`RESULT PASS steps=4 checks=1`。放置游標在繪製畫面時放下穿著的背包，伺服器 `DROP.complete` 之後那件仍穿著、已不在物品欄；
  8 秒後兩端都還穿著（伺服器穿著的就是地上那一件），背上照畫，快捷列 3→4→4 格。
- 修正組開 Mirage `swe2e-fix-mir-1110e`：`RESULT PASS steps=13 checks=41`。同樣的放置，伺服器 1,498 ms 後不再穿著、客戶端 1,514 ms 後不再穿著，快捷列回到 3 格，
  伺服器記 `removed stale worn item Base.Bag_ALICEpack#… (on the ground) … (#1)`。次路徑（從排動作到做完後 1 秒，客戶端每個 tick 送一次穿戴清單）：伺服器脫下後被穿回、放下後穿戴被換成另建的物件，
  1,203 ms 後拿掉，記 `(re-created from a client list) … (#2)`。不該介入的案計數都不變：先脫下再放下的正常放置、扔掉、解除裝備、同一件穿上→脫下→再穿上、腰包前後換穿各一次、
  開著 Mirage 站 30 秒並走動（伺服器的穿戴清單前後相同）。繃帶：伺服器上出現兩件照清單另建的 `Base.Bandage_LeftHand`，7 秒後還在，`removed`、`stuck` 不變；
  同一案在伺服器逐件讀 `isMultiItem`：繃帶部位 `true`，皮帶、上衣、褲子等七個一般部位 `false`。整輪 `stuck=0`，兩端沒有 `NOT installed`、`disabled after`、`could not remove`，伺服器開好之後沒有例外。
- 修正組不載 Mirage，只跑次路徑 `swe2e-spam-nomir-1110e`：`RESULT PASS steps=5 checks=8`，1,795 ms 後拿掉，記 `(re-created from a client list)`。
  不載 Mirage 的其餘各案是用更早一版守衛跑的（`swe2e-fix-nomir-1110d`，38 個 CHECK 全過：繪製路徑的放置原版自己先脫下，守衛不介入；那一輪次路徑沒有被穿回，整輪判 INCONCLUSIVE）。
- 加了單人之後的多人回歸（現行守衛）`swe2e-fix-mir-1111e`：`RESULT PASS steps=13 checks=42`。主路徑伺服器 1,496 ms、客戶端 1,513 ms 後不再穿著，次路徑 2,002／2,012 ms，
  兩行診斷仍是 `(on the ground)` 與 `(re-created from a client list)`；多人客戶端沒有安裝本檔；`stuck=0`。
- 每次檢查的成本：伺服器連續呼叫 2 萬次，每次約 6–7 µs（1 位玩家、穿 7–9 件；每秒只跑一次）。多位玩家時的成本沒有量。
- 第一版守衛（只認「在別處」的真物品、可疑清單照物件記）在 `swe2e-spam-nomir-1110a` 沒接住次路徑：放下後伺服器的穿戴每個 tick 被換成新的另建物件，5 秒後兩端仍穿著、計數 0。
  現行寫法（照編號記、另建的物件看先例）是照這一輪改的。

單人（2026-11-11，同一份情境的單人分支）：

- 原版對照（本檔還只在伺服器安裝時）開 Mirage `swe2e-sp-mir-1111a`：放置游標讀到 `isEquipped=false`、只排放下，8 秒後仍穿著、背包在地上。
  不載 Mirage `swe2e-sp-render-1111a`：原版先脫下再放，不會發生。重新讀檔 `swe2e-sp-reload-1111b`：讀檔後不再穿著，背包在地上。
- 修正組開 Mirage `swe2e-spfix-mir-1111e`：`RESULT PASS steps=13 checks=47`。同樣的放置，放下完成後 1,408 ms 真正的穿戴清單不再有它，
  `console.txt` 記 `removed stale worn item Base.Bag_ALICEpack#… (on the ground) … (#1)`；之後不做任何操作，3 秒後快捷列 2→1 格；看了 10 秒沒有被外觀 MOD 放回，乾淨外觀仍開著，背上不再畫。
  放下後立刻暫停 3 秒的案：暫停中就拿掉（暫停後 1,269 ms），快捷列一樣 2→1。不該介入的案計數都不變：正常放置、扔掉、解除裝備、穿脫循環、腰包前後換穿、
  開著 Mirage 站 30 秒並走動、繃帶（包紮 7 秒後模型還在）。整輪 `removed=2 stuck=0`，沒有 Lua 錯誤與例外。
- 修正組不載 Mirage `swe2e-spfix-nomir-1111e`：`RESULT PASS steps=12 checks=35`。本檔有安裝；繪製路徑的放置原版自己先脫下，整輪 `removed=0`。
- 沒有補發 `OnClothingUpdated` 的那一版 `swe2e-spfix-old-1111a`：守衛 1,863 ms 拿掉、真正的穿戴清單也沒有它，但 3 秒後快捷列仍是 2 格（2→2）。補發是照這一輪加的。
- 每次檢查的成本：單人 2 萬次，每次約 1.7 µs（量的時候角色沒穿東西，偏低）。

### 可退場條件

官方讓遊戲在物品離開物品欄時一併清掉穿戴（例如 `ISDropWorldItemAction:complete` 自己脫下，單人與伺服器跑的是同一支；`check_vanilla_alignment.py` 有退場提示），
而且 `SyncClothingPacket.process` 不再替物品欄裡沒有的編號另建穿戴物件（第三條成因轉 CHANGED）。
第一條成因轉 CHANGED 或退場提示出現時，重跑 E2E `stale-worn` 的多人對照組（`--define mode=control`）、不載外觀 MOD 的 `spam` 案，與單人開 Mirage 的對照（拿掉本檔跑單人分支）：放下後都不再穿著，就移出本檔。
官方只改伺服器（Java）而沒改那支 Lua 時，單人仍要本檔：不能只看多人那兩輪。

---

## MDFX_SledgehammerGuard — 缺片的多格物件用大錘拆不掉；強化伺服器端驗證（大錘拆除）

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_SledgehammerGuard.lua` |
| 影響版本 | Build 42.22.2 實測（原版 `shared/TimedActions/ISDestroyStuffAction.lua`，反編譯快照 `42.22.2-20261109`）；殘骸拆不掉在 42.20 就有（見 `MDFX_MultiTileFurniture`） |
| 端 | 多人伺服器與單人（放 `server/`，沒有 `isServer()` 閘門；多人客戶端不安裝：大錘的 `complete` 在伺服器跑） |
| 類型 | 一、原版**靜默不移除**：只在原版完成之後補移除被敲的那一片。二、強化伺服器端驗證：大錘拆除照原版的規則檢查（多人伺服器另照原版右鍵選單與大錘游標的規則） |
| 狀態 | **現役**（`42.22.2-0.18.0` 起；四道規則 `42.22.2-0.25.0` 起） |
| 官方回報 | 缺片拆不掉：[#103627](https://theindiestone.com/forums/topic/103627-x/)（2026-12-01 開串）；舊串 [#84783](https://theindiestone.com/forums/topic/84783-x/?do=findComment&comment=499237)、[#99673](https://theindiestone.com/forums/topic/99673-x/?do=findComment&comment=499239)、[#100571](https://theindiestone.com/forums/topic/100571-x/?do=findComment&comment=499241) 留言連過去。伺服器規則：[#103681](https://theindiestone.com/forums/topic/103681-x/)（2026-12-02 開串） |

### 症狀

- 佔好幾格的物件（2×2 的大石頭、雙格長椅這類）少了其中幾片時，用大錘敲剩下的任何一片：游標是綠的、動作跑完、大錘照樣耗損，物件留在原地，沒有任何訊息。單人與多人都一樣。
- 玩家回報（Discord，2026-11-10）：路上三顆巨石大錘拆不掉。伺服器存檔裡那三顆都只剩兩片（`boulders_16`～`31` 每四片一顆），是世界生成只生成了一半。

### 根因（行號為 42.22.2 原版 Lua 與反編譯快照）

- 大錘完成時（`ISDestroyStuffAction:complete`，`:111-350`；多人由伺服器執行）一般物件走 `:330` 的 `self.item:getSquare():transmitRemoveItemFromSquare(self.item)`。
- 一個參數的版本固定要求安全移除（`IsoGridSquare.java:5929-5931`）。物件是多格的（`IsoObjectUtils.isObjectMultiSquare`，圖塊有 SpriteGrid 就算）時，
  伺服器先找齊整組（`getAllMultiTileObjects` → `getSpriteGridMultiTileObjects`，`IsoObjectUtils.java:83-155`：整組每一格都要有那一格的圖塊），
  找不齊就回 -1、什麼都不移除（`IsoGridSquare.java:5938-5956`）。單人走 `RemoveTileObject(obj, true)` → `safelyRemoveTileObjectFromSquare`（`:32-41`），同樣回 -1。
- 警告只在除錯模式印（`Core.debug`）。`complete` 不看回傳值，照常擲大錘耐久、回 true。
- 兩個參數的版本傳 `false` 就只移除那一片（伺服器 `GameServer.RemoveItemFromMap`，會送客戶端；客戶端收到後也只移除那一個物件，`RemoveItemFromSquarePacket.processClient`）。

### 修法

包裝 `ISDestroyStuffAction.complete`。

**原函式之前（強化伺服器端驗證）**：照原版 42.22.2 `:116-130` 的寫法檢查兩道規則：要帶著能用的大錘而且離目標夠近（`hasSledgehammerInRange`，建造作弊免檢）；
伺服器選項 `SledgehammerOnlyInSafehouse` 開著時，沒有 `UseBuildCheat` 的角色要在允許自己用的安全屋裡。不過就回 false，不呼叫原函式。
原版在這兩道之前沒有任何作用，所以原函式是原版時結果相同。整支取代 `complete` 的 MOD 不一定有這兩道，細節屬攻擊面分析，只寫在本機知識庫。
目標是 nil 時不檢查，交給原函式（原版自己回 false）。檢查本身出錯（引擎 API 變了）時印一次、原樣重拋，不呼叫原函式：檢查照原版的寫法，原版的 `complete` 在同一處也會出錯。
拒絕時每次記一行（每個連線有上限）；目標已經不在格子上（例：別人先拆掉了）時原版同樣回 false，不是違規，不記。

**原函式之前，多人伺服器再查四道**（使用者 2026-12-01 同意）：上面兩道放行後，照原版右鍵選單與大錘游標的規則依序再檢查：

1. 伺服器選項 `AllowDestructionBySledgehammer`（原版選單 `ISWorldObjectContextMenuLogic.java:1204`）。
2. 目標所在的安全屋允不允許這位玩家互動（`SafeHouse.isSafehouseAllowInteract`，原版選單 `:564`、`:1128` 用同一個值）。
3. 目標和角色在不在同一層。
4. 原版大錘游標給不給拆這種目標（`server/BuildingObjects/ISDestroyCursor.lua:293-362` 的 `canDestroy`）：樹、地上的物品、植物、繩梯、
   樓梯頂的地板、還有門的門框牆、地下室臨虛空的牆、幾種指定圖塊與圖塊字首、地面層的地板都不給。

不過就回 false、不呼叫原函式，記一行（和上面兩道共用每個連線的額度）。有 `UseBuildCheat` 的帳號四道都不檢查；單人不檢查。
第 4 道呼叫現行 `ISDestroyCursor` 的輔助函式（改了它們的 MOD 照樣生效），`canDestroy` 本體照原版 42.22.2。
讀不到選項或安全屋權限、`ISDestroyCursor` 形狀不符、或這四道的檢查本身出錯時，各印一次（見 Log）。

**原函式之後（缺片的多格物件）**：

1. 回傳值不是 `true` 就照回，不做任何事（原版或別的 MOD 判定不能拆）。
2. 回 `true` 而目標已經不在格子上（`getObjectIndex() == -1`）＝原版移掉了，不做任何事。
3. 目標還在格子上、圖塊屬於多格圖塊組（`getSpriteGrid() ~= nil`）、物件沒有 component（`componentSize() == 0`），而且**確定缺片**：
   照引擎找整組的走法（`IsoObjectUtils.java:115-155`）看這一組佔的每一格，有一格載入了卻沒有那一格的圖塊才算。格子沒載入不算；
   圖塊組裡本來就沒有圖塊的位置也不算。
4. 用原版同一個呼叫再問引擎一次。引擎找得齊，就照原版整組移除；仍回 -1 才呼叫 `transmitRemoveItemFromSquare(item, false)` 只移除被敲的那一片，
   確認它真的不在格子上之後印一次診斷行。

第 3 步只用來決定「要不要碰」，移除還是交給引擎：`IsoObjectUtils` 沒有曝露給 Lua，問引擎找不找得齊只能用會移除的那個呼叫，所以先要有缺片的證據才問。
整組都在的不管：原函式回 true 不代表它要求過移除（別的 MOD 可能刻意留著這個物件）。
不是多格圖塊的不管：原版回 true 而物件還在，是別的原因（例：NicksSledgehammerFix 把轉角牆原地換成半面牆）。
有 component 的物件不管：整組找不齊時，原版的 `dumpContentsInSquare`（`:132`）只倒了被敲那一片自己的容器就返回（`IsoObjectUtils.java:161-180`），
component 的內容（製作中的材料、液體）沒倒，單片移除會連內容一起刪。
自己那一段出錯、或單片移除之後物件還在（Java 端拋例外時 Lua 只拿到 nil，所以移除後讀回 `getObjectIndex()`）：印一次、照回原版的結果。

安裝：放 `server/`，載入時包一次；`OnInitGlobalModData` 再檢查一次，比本檔晚載入的 `server/` 檔整支替換 `complete` 時重新包上。
不掛 `OnGameBoot`：單人進場時才載 `server/`（`GameLoadingState.java:149`），那時 `OnGameBoot` 早就觸發過了。

### 和原版的差異

- 原本敲不掉的缺片多格圖塊物件（巨石、一般家具），敲哪一片就少哪一片；同一組剩下的其他片不動，要一片一片敲。
- 完整的多格物件、單格物件、被拒絕的大錘動作都照原版：正常情況引擎只被呼叫一次，結果不變。原函式回 true 卻留著整組都在的多格物件時也不碰。
- 原函式是原版時，原函式之前的檢查和原版自己的檢查結果相同。載入整支取代 `complete` 的 MOD 時，不符合原版 42.22 伺服器規則的大錘拆除照原版拒絕（使用者 2026-11-11 同意）。
- 多人伺服器上，不符合原版選單與游標那四道規則的大錘拆除拒絕（使用者 2026-12-01 同意）。有 `UseBuildCheat` 的帳號不受這四道限制
  （原版選單在 `AllowDestructionBySledgehammer` 關掉時對所有人都不顯示拆除；這裡給有建造作弊權限的帳號例外）。
- 除錯模式下背包沒有大錘時，原版的檢查會建一把臨時大錘（`:17-19`）；本補丁先檢查一次，等於多建一把。只在除錯模式。
- 一組的其他格子有沒載入的、而載入的那幾格都不缺時不介入，照原版敲不掉（分不出是缺片還是沒載入；玩家身邊的格子都載入，沒有實測到這種情況）。
- 沒有改的原版行為：缺片的多格家具仍然撿不起來、拆解不了（原版 `ISMoveableSpriteProps:getSpriteGridInfo` 找不齊就不給撿，實機 `canPickUpMoveable=false`）；
  殭屍或玩家打壞這類殘骸時照樣不會消失（同一個安全移除，讀碼）；有 component 的多格設施缺片時照樣拆不掉；
  圖塊組有空位置的多格物件，引擎連完整的也算找不齊（讀碼，沒查原版有沒有這種圖塊組），完整的照原版不動。

### 和 `MDFX_MultiTileFurniture`（0.4.0 移出）的差別

那一項在沒有行為人的情況下判斷「這是殘骸」再刪（事後掃描、右鍵選單），在 Lua 重寫找齊整組的掃描時，review 抓到「格子沒載入被當成缺片」。
這一項只接在玩家揮完大錘、原版已判定可拆之後，移除的就是玩家敲的那一片；缺片的判斷把沒載入的格子當成「不知道」，最後找不找得齊仍由引擎回答。
它不清別的片、不加選單、不處理撿起。

### 和其他 MOD

- NicksSledgehammerFix（3780532913）在 `shared/` 整支取代 `complete`；本檔在 `server/`，載入較晚，包到的是它的版本（實機一起載入通過）。
- MinidoracatSafehouseFor42 在開服時把 `complete` 再包一層（`Permissions.lua` 的 `wrapCompleteCells`），沒有建造權限時回 false、不呼叫內層：本補丁不會跑。
  包裝先後反過來也擋得住：本補丁在外層時，規則過了才呼叫內層，安全屋在內層照樣回 false；殘片處理看的是整條鏈的回傳值（離線測試兩種先後都驗，實機驗安全屋在外層）。
- 讓原版游標不給拆的目標也能拆的 MOD，在多人伺服器上會被第 4 道擋，伺服器 log 會出現 `refused a sledgehammer hit (target is not something the sledgehammer may destroy)`；
  只改輔助函式的 MOD（例：Excavation 放行地下室的牆）不受影響。

### Log

- `[MinidoracatFixes] MDFX_SledgehammerGuard vanilla left <圖塊> at <x>,<y>,<z> standing after a sledgehammer hit (a multi-tile object with missing pieces); removed that piece. Further ones not logged this session. …`
  ——每次開機第一次介入時印一行（多人在 `server-console.txt`，單人在 `console.txt`）。
- `[MinidoracatFixes] MDFX_SledgehammerGuard refused a sledgehammer hit (<規則>) on <圖塊> at <x>,<y>,<z> by player="<名稱>" onlineID=<n> steamid~<SteamID> (#n). …`
  ——原函式之前的檢查拒絕時每次一行，每個連線每次開機最多 20 行，之後印一行 `reached LOG_LIMIT for player=… onlineID=… steamid~…; further refused sledgehammer hits from this connection are not logged this session.`。
  規則是 `no usable sledgehammer within reach`、`SledgehammerOnlyInSafehouse outside an allowed safehouse`，多人伺服器另有
  `AllowDestructionBySledgehammer is off`、`target is in a safehouse that does not allow this player`、`target is on another floor`、
  `target is not something the sledgehammer may destroy`。名稱由客戶端提供，認人看 SteamID。
  SteamID 是近似值（伺服器的 Lua 讀不到完整數字，捨入到 16 的倍數）；精確值看伺服器 `Logs/*_user.txt` 裡這位玩家 `fully connected` 那一行（開頭是 SteamID）。
- `[MinidoracatFixes] MDFX_SledgehammerGuard could not log a refused sledgehammer hit. …`——記拒絕行時出錯，一次；那一下照樣拒絕。
- `[MinidoracatFixes] MDFX_SledgehammerGuard could not check the server rules for a sledgehammer hit; NOT masking it (re-throwing): …`——檢查本身出錯，一次；原錯誤照樣拋出（原版在同一處也會出錯），這一下不拆。
- `[MinidoracatFixes] MDFX_SledgehammerGuard could not run the extra server rule checks for a sledgehammer hit; this hit was not checked by them: …`——
  多人伺服器的四道檢查本身出錯，一次。看到這一行＝那四道沒在運作，回頭對版。
- `[MinidoracatFixes] MDFX_SledgehammerGuard could not read AllowDestructionBySledgehammer; that check is skipped, the others still run. …`、
  `… could not check the safehouse permission; that check is skipped, the others still run. …`——讀到 nil（Java 端出錯），各一次；那一道沒在運作，回頭對版。
- `[MinidoracatFixes] MDFX_SledgehammerGuard target-kind check skipped: vanilla ISDestroyCursor shape changed; the other server checks still run. …`——
  找不到原版游標或它的輔助函式，一次；第 4 道沒在運作，其他照樣檢查。
- `[MinidoracatFixes] MDFX_SledgehammerGuard could not check for or remove a leftover piece; vanilla result kept: …`——自己那段出錯、或單片移除之後物件還在（`… is still on its square after the single-piece removal`），照原版結果，一次。
  沒有敲殘缺物件卻看到這一行＝檢查用到的引擎方法變了，本補丁已經不運作，回頭對版（`check_vanilla_alignment.py` 的依賴符號會先轉紅）。
- `[MinidoracatFixes] MDFX_SledgehammerGuard NOT installed: vanilla ISDestroyStuffAction shape changed; …`——包裝目標不在，回頭對版。

### 驗證

離線：`lua scripts/test_sledgehammer_guard.lua`（照載原版 `ISDestroyStuffAction.lua` 與 `ISDestroyCursor.lua`，Java 端的格子、圖塊組與兩種移除用 Lua 模擬，229 項；
第 4 道和原版 `canDestroy` 在 42 個樣本上逐一比對）；`--mutants` 82 個突變都要被抓到。

實機（42.22.2，9950X3D，`fixes-e2e` 的 `broken-multitile` 情境；伺服器在 Muldraugh 主街旁的空地照圖塊自己的 SpriteGrid 擺一顆完整的 2×2 巨石、
一顆只剩 `boulders_19`＋`boulders_16` 的巨石、一張只剩一片的雙格長椅，客戶端用原版大錘游標敲）：

- 原版對照（`6b1d79b`，沒有本檔）多人 `fxbm-ctl-mp-1111a`、單人 `fxbm-ctl-sp-1111a`：`RESULT PASS steps=9 checks=8`。完整巨石敲一下四片都消失；
  殘缺巨石的兩片與殘缺長椅，游標綠色、完成端 `complete` 回 true，伺服器與客戶端都還在。
- 修正組（收錄版本的守衛，暫時 commit `41e4f5b3`，和收錄版只差一行註解）多人 `fxbm-fix-mp-1111i`、單人 `fxbm-fix-sp-1111i`（都同時載 NicksSledgehammerFix）：`RESULT PASS steps=9 checks=10`。
  完整巨石照樣整組消失；殘缺巨石敲第一片後只剩另一片、再敲就沒了；殘缺長椅敲掉；兩端一致。診斷行恰一行，沒有 `NOT installed` 與失敗行，伺服器開服後沒有例外。
  只修殘片的 `e838cec` 版（`-1111f` 三輪）與更早的 review 版本（`-1111b`～`-1111e`）結果相同。
- 安全屋拒絕（`fxbm-fix-sh-mp-1111i`，同一個暫時 commit，另載 MinidoracatSafehouseFor42，把它的權限判斷換成對大錘一律拒絕）：`RESULT PASS steps=12 checks=12`。
  `complete` 回 false、殘缺巨石還在、本補丁沒印診斷行；還原後照常敲得掉。
- 伺服器規則（`fxbm-fix-srv-mp-1111i`，同一個暫時 commit；伺服器在大錘動作完成前把角色的大錘拿走，再敲完整巨石）：`RESULT PASS steps=11 checks=12`。
  `complete` 回 false、巨石兩端都還在、拒絕行恰一行（`no usable sledgehammer within reach`）；之後殘片與長椅照常敲掉。
- 多人伺服器多查的四道（2026-12-01，`fixes-e2e` 的 `sledge-rules` 情境，暫時 commit `54c718d8`，和收錄版只差一行註解；兩個客戶端，B 不是 A 的安全屋成員，
  敲第一個目標前伺服器關掉 `AllowDestructionBySledgehammer`、敲完再打開）：`fxsr-rules-1201b` `RESULT PASS`。B 敲四個目標各被拒絕一次，原因依序是 `AllowDestructionBySledgehammer is off`、
  `target is not something the sledgehammer may destroy`、`target is on another floor`、`target is in a safehouse that does not allow this player`，
  兩端圖塊都還在、拒絕行恰四行；椅子、樓上的地板、自己是成員的安全屋照常敲掉。有 `UseBuildCheat` 的帳號（`fxsr-cheat-1201b`）四個都敲得掉、沒有拒絕行；
  單人（`fxsr-sp-1201a`）不查這四道。三輪伺服器開服後都沒有例外，沒有 `target-kind check skipped`、`could not run the extra server rule checks`、`NOT installed`。
  同一個暫時 commit 重跑 `broken-multitile`（`fxbmr-fix-mp-1201b`、`fxbmr-fix-sh-mp-1201b`，這次沒載 NicksSledgehammerFix）：結果和上面相同。
- 沒有實機驗的：`SledgehammerOnlyInSafehouse`、規則檢查本身出錯、伺服器選項或安全屋讀不到、樓層判定的邊界值、沒載入的格子、圖塊組的空位置、單片移除失敗，只有離線測試。

### 可退場條件

缺片的多格物件：官方讓缺片的多格物件拆得掉：`transmitRemoveItemFromSquare` 對找不齊的整組不再回 -1，或大錘改用別的移除方式。到時原版在第 2 步就移掉了，本補丁自動不介入。
`check_vanilla_alignment.py` 的爆點轉 CHANGED 時，重跑 E2E `broken-multitile` 的對照組：`hit-broken-*` 的殘片被原版敲掉了，就移出這一段。
伺服器規則：兩道那一段在常見的整支取代 `complete` 的 MOD 都帶上原版 42.22 的那兩道規則時可以拿掉；四道那一段在官方調整大錘拆除的規則時重新評估
（`check_vanilla_alignment.py` 會提醒）。原函式是原版時兩道那一段和原版同結果，留著無害。原版改了規則（指紋的依賴符號轉紅）時，照新的寫法改，或拿掉。

---

## MDFX_BasementVoidGuard — 樓梯旁的牆被敲掉後，從旁邊走進樓梯口時掉到地下室的牆外（走不回來、重登也一樣）

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_BasementVoidGuard.lua` |
| 影響版本 | Build 42.22.2 實測（反編譯快照 `42.22.2-20261109`） |
| 端 | 玩家的遊戲（多人客戶端與單人；專用伺服器不執行 `client/`） |
| 類型 | 原版**讓角色掉到地下室牆外**（所在格與實際位置不同步）；事後放回，不改地圖、不擋大錘 |
| 狀態 | **現役**（`42.22.2-0.19.0` 起） |
| 官方回報 | [#98633 留言](https://theindiestone.com/forums/topic/98633-x/?do=findComment&comment=499085)（2026-12-01） |

### 症狀

- 有些房子通往地下室的樓梯頂，正好在上樓樓梯頂格的正下方。樓梯旁邊的牆被大錘敲掉之後，從隔壁房間直接走進樓梯頂格：角色往下掉到地下一層、摔傷（實測每次 3–9 點），
  站在地下室的牆外。那裡的格子存在、沒有地板，牆從外面進不去，周圍沒有格子的地方走不過去；伺服器照存這個位置，重新登入還在原地。
- 單人與多人都會發生。每幀位移超過 0.01 格才會：30 FPS 走路就會，60 FPS 偶爾，244 FPS 走路不會、衝刺會。
- 玩家回報與現場分析在 `MinidoracatServerAnalyze` 的事件報告（2026-11-11）。

### 根因（行號為 42.22.2 反編譯快照）

- **地圖**：原版地圖在這類房子畫的地下室區指定了樓梯位置（例：羅斯伍德 8175,11673 那棟 `StairDirection=S, StairX=1, StairY=3`，`media/maps/Muldraugh, KY/objects.lua`），
  不管世界種子選到哪個地下室，地下室樓梯頂都對到同一格（`Basements.java:154-229`、`:314-413`），正好在上樓樓梯頂格的正下方。原版靠樓梯兩側的牆擋住側面。
- **引擎**（`IsoMovingObject.postupdate`）：牆不在時，從旁邊的房間走進樓梯頂格的那一幀：
  1. `DoCollide()` 一開頭就把「所在格」換成下一步位置那一格（`IsoMovingObject.java:1504`），也就是樓梯頂格；沒有牆，不算碰撞，所在格就留在那一格。
  2. 所在格有樓梯時 `getGlobalMovementMod()` 回 0.75（`:801`），每幀位移超過 0.01 格就乘上它（`:998-1002`）。原本剛好跨過格線的一步變短，人實際還留在原來那一格。
  3. `doStairs()`（`:1006`）照「所在格」算高度：所在格是樓梯頂、高度小數不到 0.1、正下方也是樓梯頂時，改用下面那道樓梯（`:277-291`），高度變成略低於 0。
  4. `findCurrentGridSquare()`（`:1008`）用實際位置與新高度重找所在格：原來那一格的正下方、地下一層，也就是地下室牆外的空格（`IsoChunk.java:2386-2415` 只在有物件的格子周圍補空格）。
- 實測每幀軌跡（`fxbv-sp30-1111f` 的 `O-gap-north`，30 FPS）：`y=11675.936 z=0`（廚房）→ 下一幀 `y=11675.986 z=-0.053`、所在格 `8176,11675,-1`（沒有地板）。
  一步 0.0667 格 × 0.75 ＝ 0.050，和第 2 步相符；之後 `PlayerFallingState`，約 0.6 秒後落到 `z=-1`。
- 牆還在時不會發生（`DoCollide` 判成碰撞、所在格換回原來那一格）；從樓梯原本的入口上下樓也不會（實機 `I-storage`／`O-storage`）。

### 修法

- **掛點**：`OnPlayerUpdate`（`IsoPlayer.java:2291`），只看 `isLocalPlayer()` 的角色；坐在車上、開著穿牆（`isNoClip()`）、所在格沒載入時不動。
- **判定**：所在格 `TreatAsSolidFloor()`（地板、樓梯、斜面）就記下位置（每位玩家一筆）。所在格在地面以下（`z < 0`），而且從正下方一路到這個 chunk 的最低層都沒有 `TreatAsSolidFloor()` 的格子，就是牆外。
  地面以上的半空中、地下樓梯井上方（正下方有樓梯或地板）照原版，也不記位置。
- **放回**：記下的位置和現在水平相差 `NEAR`（2）格以內，放回那個位置；否則（一進遊戲就在牆外、被傳送進來）放到正上方最近的可站格的正中央，再不行找地面層 `RADIUS`（2）格內、由近到遠。
  可站＝`TreatAsSolidFloor()` 而且不是實心物件或家具（`isSolid()`／`isSolidTrans()`）。都找不到就不動，印一次。
- **放回的做法**：設位置與上一幀位置（座標保留小數；原版 `teleportTo` 會截成整數）、清掉落（`setFallTime(0)`、`setLastFallSpeed(0)`、`setbFalling(false)`）、
  `setCurrentSquareFromPosition()` 把所在格換成新位置那一格。最後一步不能省：`OnPlayerUpdate` 之後同一幀才跑掉落計算（`IsoGameCharacter.updateFalling`，`:9573-9616`），
  它照所在格算離地高度，所在格還是牆外那一格就繼續往下掉（第一版沒有這一步，實機 `fxbv-fix-sp30-1111k` 一條路線放回 241 次、角色動彈不得）。
- **自保**：整段 `pcall`；出錯就停用本補丁並印一次。缺 `OnPlayerUpdate`／`getCell`／`getTimestampMs` 印 `NOT installed`、不登記。
- **診斷**：每次介入印一行 `MDFX_BasementVoidGuard player <編號> was below ground at <x>,<y>,<z> (square <格>) with no floor here or below; put back to …, the last position on a floor (#n)`
  （已經在牆外的寫 `moved to …, the nearest floor above`）。連續 `EVENT_GAP_MS`（5 秒）內的放回算同一次；每次啟動最多 20 行（之後照樣放回、不再記）。

### 與原版的差異

- 掉到地下室牆外的角色被放回（原版留在牆外）；一進遊戲就已經在牆外的角色被送到正上方最近的地板。
- 一直朝那個缺口走時，角色可能停在缺口邊緣進不去：同一個位置、同一步每次都被縮短，所以每次都被放回（實機 `O-gap-north` 按住 2 秒放回 25 次；原版是掉下去）。
  放回前那一幀角色低約 0.05 格。從樓梯原本的入口上下樓不受影響。
- 使用者 2026-11-11 同意（設計稿三個決定：放回上一個站得住的位置、已困住的也送上來、診斷每次一行上限 20）。

### 已知限制

- 不補牆、不擋大錘、不改地圖、不動伺服器；只在掉到牆外之後放回。沒裝本 MOD 的客戶端照原版。
- 坐在車上、開著穿牆的玩家不處理；所在格還沒載入時不處理。
- 正上方與地面層 2 格內都沒有可站的格子時不動（印一次）。

### 驗證

`lua scripts/test_basement_void_guard.lua` — 63 項，全綠。假 Java 端照快照形狀模擬格子（地板／實心／家具／chunk 最低層）、角色的位置、上一幀位置、所在格與掉落欄位。
涵蓋：重現量到的那一幀放回上一幀位置、掉落取消、所在格換回；從地下室樓梯走到牆外放回樓梯上（含高度）；按住不放 300 幀只算一次；5 秒的界線；
一進遊戲就在牆外送到正上方、地下二層先到上一層；正上方沒有地板／實心／家具／沒載入時找鄰格、取近的、3 格外不動並只印一次；記下的位置太遠（x、y 各自的界線）；
不該動的（地面以上的半空中且不記位置、樓梯井上方、隔兩層才有地板、下面沒有格子、讀不到 chunk、所在格沒載入、車上、穿牆、別人的角色）；分割畫面各記各的；
log 上限與上限提示；每幀成本（站在地板上每幀只問一次 `TreatAsSolidFloor`）；出錯後停用並只印一次；缺 API 印 `NOT installed`；重複載入不疊。

**mutation 驗證**（`--mutants`，60 個全部抓到）：每個判定條件與界線、每個常數、放回的每一個 setter、換所在格與它的先後、落點的每個條件、事件合併、log 上限、`pcall` 與停用各一個以上。

`python scripts/check_vanilla_alignment.py` 登記 30 條（Java 指紋）：成因三條（`DoCollide` 先換所在格；`postupdate` 的「乘 `getGlobalMovementMod`→`doStairs`→`findCurrentGridSquare`」順序；
`doStairs` 改用正下方樓梯頂的分支）、係數一條（所在格有樓梯回 0.75）、前提（`updateFalling` 照所在格算；`OnPlayerUpdate` 在上層 `update` 之前；`setX`／`setY` 同時設下一步位置）與依賴的方法。

實機（`fixes-e2e` skill 的 `basement-void`，2026-11-11，42.22.2，9950X3D；羅斯伍德 8176,11676 那棟，牆用原版大錘敲掉，走路用引擎的自動行走；修正組的 MOD 是未提交的工作樹、暫時 commit `8db0bbf5`）：

- 原版重現（MOD 只有探針與空殼）：30 FPS 走路 23 條路線，單人四輪各 8 條停在牆外（`fxbv-sp30-1111f`、`-sp30run-1111f`、`-sp30both-1111g`、`-sp30shot-1111h`），多人 5 條（`fxbv-mp30-1111g`）；
  牆還在 23 條 0 次；60 FPS 1 次（`fxbv-sp60-1111j`）；244 FPS 走路 104 條 0 次、衝刺 23 條 1 次（`fxbv-spsprint-1111f`）。
- 對照組 `fxbv-ctl-sp30-1111m`（單人 30 FPS，加了判定的情境）：`RESULT PASS steps=56 checks=3`。牆還在 23 條 0 次、牆拆掉 23 條 8 次，生命 100 → 70.5；直接放進牆外空格的那一步停在 `z=-1`。
- 修正組單人 `fxbv-fix-sp30-1111l`（30 FPS）：`RESULT PASS steps=56 checks=6`。47 條路線沒有一條停在牆外、生命 100 → 100；牆還在的 23 條（含儲藏室下樓到地下室再走回來）守衛 0 次介入；
  牆拆掉後放回 178 次、算 8 次事件；直接放進牆外空格 (8180,11675,-1) 的角色被送到 (8180.5,11675.5,0)，恰好介入一次。
- 修正組多人 `fxbv-fix-mp30-1111m`（管理員帳號，30 FPS）：`RESULT PASS steps=33 checks=5`，24 條路線 0 次停在牆外、放回 130 次、生命不變。
- 修正組多人、一般帳號 `fxbv-fix-mpuser-1111n`（伺服器 `SpawnPoint` 設在屋旁、`AntiCheatSpeed=2` 照範本，30 FPS）：`RESULT PASS steps=33 checks=5`，放回 130 次，沒有被踢，`server-console.txt` 沒有 anticheat 訊息。
  讀碼：AntiCheatSpeed 每 1 秒取樣一次水平位移、上限 20 格／秒（`NetworkCharacterAI.java:367-405`），本補丁一次最多移 2 格多。
- 已經困在牆外才裝上本補丁 `fxbv-stuck-mp-1111p`（多人、一般帳號，兩個場次）：場次 1 的 MOD 樹拿掉本檔，角色放進牆外空格後停在 (8180.5,11675.5,-1)，關掉客戶端與伺服器；
  把本檔放回、重開，場次 2 `RESULT PASS steps=1 checks=2`：伺服器記的登入位置是 (8180,11675,-1)，進遊戲第 1 幀就印 `moved to 8180.50,11675.50,0.00, the nearest floor above (#1)`，角色在正上方的客廳地板上，恰好介入一次。
- 牆拆掉之後連上樓樓梯也敲掉（大錘一下拆掉整道三格；單人 30 FPS）：對照組 `fxbv-ctl-stairs-1111q` 23 條路線 0 次停在牆外、生命不變（樓梯頂格沒有樓梯，上面第 2、3 步不成立，人直接落到地下室樓梯上）；
  修正組 `fxbv-fix-stairs-1111q` `RESULT PASS steps=36 checks=4`，23 條路線守衛 0 次介入。
- 第一版（暫時 commit `1a0e933d`，放回時沒有換所在格）`fxbv-fix-sp30-1111k`：`O-gap-north` 一條路線放回 241 次、角色停在 `z=-0.003` 動彈不得、結束時仍算在牆外；加上 `setCurrentSquareFromPosition()` 後才是上面的結果。
- 前後對照圖（同一條路線 `O-gap-north` 結束時；左原版在牆外、右修正後在地下室樓梯上）：`temp/fixes-basement-void-1111/bv-fix-pair.jpg`（本機，不進 git）。

### 可退場條件

官方讓這種位置進不去（例如 `doStairs` 不在位移被縮短的那一幀照下一步那一格算高度），或自己把掉到牆外的角色放回。
`check_vanilla_alignment.py` 的三條成因或係數任一轉 CHANGED 時，重跑 E2E `basement-void` 的對照組（`--define mode=control`、30 FPS、`--src` 指向沒有本檔的 MOD 樹）：
牆拆掉的 23 條路線 `BV SUMMARY … open=0`，就移出本檔。

---

## MDFX_ConsumedContainerGuard — 配方把裝著東西的袋子當材料用掉時，袋裡的東西一起消失

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_ConsumedContainerGuard.lua` |
| 影響版本 | Build 42.22.2 實測（原版腳本、原版 Lua 與反編譯快照 `42.22.2-20261109`）；官方論壇 2024-12-28 有 42.0.2 單人、不載 MOD 的回報（集雨桶吃掉垃圾袋裡的東西） |
| 端 | 多人伺服器與單人（放 `server/`，沒有 `isServer()` 閘門；多人客戶端不安裝：兩個完成端的消耗都在伺服器跑） |
| 類型 | 原版**靜默弄丟物品**：只在原版完成之後，把被用掉的容器物品裡剩下的東西放回它原本所在的地方 |
| 狀態 | **現役**（`42.22.2-0.20.0` 起） |
| 官方回報 | [#76569 留言](https://theindiestone.com/forums/topic/76569-x/?do=findComment&comment=499093)、[補充原版多人實測](https://theindiestone.com/forums/topic/76569-x/?do=findComment&comment=499139)（2026-12-01） |

### 症狀

- 有些配方會把還裝著東西的袋子當材料用掉，袋裡的東西跟著消失，沒有任何訊息。單人與多人都一樣。
- 蓋集雨桶（垃圾袋 4）：裝著東西的垃圾袋被選成材料，袋裡不是材料的東西、多帶的木板與釘子都消失。拆解麻袋：麻袋裡的東西、放在麻袋裡的剪刀（配方的工具）都消失。
- 多人伺服器的副作用：袋子在角色身上、袋裡的東西也是這次配方的材料或工具時，`server-console.txt` 印 `Unable to resolve container location`
  （`Packet "ItemStats" send failed`），每個連線一份。伺服器 2026-11-12 一次建造印了 180 份；2026-09 到 2026-10 另有 6 輪是手工製作印的。
  這串訊息不是每次都有：同一種擺法兩輪是 1 份與 3 份，袋子在地上或材料另外帶的擺法是 0 份，東西照樣消失。

### 根因（行號為 42.22.2 原版腳本、原版 Lua 與反編譯快照）

- 配方的輸入行要有 `IsEmpty` 旗標，引擎才擋掉裝著東西的容器物品（`InputScript.doesItemPassIsOrNotEmptyAndFullTests`，`InputScript.java:1040` 一帶）。
- 原版腳本裡會用掉容器物品、又沒有 `IsEmpty` 的輸入行共 8 行：`RainCollector` 與 `RainCollectorRound` 的 `item 4 tags[base:garbagebag]`
  （`generated/entities/outdoors/entity_raincollector.txt:43`、`:98`；別的垃圾袋配方 11 行都有 `IsEmpty`）、`ScrapSack`（`recipes_tailoring.txt:815`）、`ScrapSackLarge`、
  `CutHeadSack`、`MakeHollowBook`、`Scrap_Smaller_Gold_Object`、`Scrap_Smaller_Silver_Object`（鑰匙圈）。
- 完成端用掉材料時（`CraftRecipeData.processDestroyAndUsedItems`，`CraftRecipeData.java:517-573`）對容器物品呼叫 `ItemUser.RemoveItem`（`ItemUser.java:123-180`）：
  只把那件容器物品從它所在的容器或地上移除，它裡面的東西沒有處理，留在已經不在任何地方的袋子裡。
- 例外是同一個函式稍後的 `GameServer.sendItemStats`：對每件用掉或留著的物品送同步，物品所在的袋子已被移除時 `ContainerID.set` 解析不到位置；
  `INetworkPacket.sendToAll` 對每個連線各接一次、各印一份。印幾份跟物品的處理順序有關。

### 修法

包裝兩個完成端：建造的 `ISBuildIsoEntity.create`（`server/BuildingObjects/ISBuildIsoEntity.lua:510-602`，`:554` 選定材料、`:580` 用掉）
與手工製作的 `ISHandcraftAction.performRecipe`（`shared/Entity/TimedActions/ISHandcraftAction.lua:225-254`，`:227`、`:238`）。

1. 原函式之前：記下每一件裝著東西的容器物品，以及它在哪個容器、或在地上的哪一格哪個位置（「在不在地上」的判準同 `ItemUser.RemoveItem`：世界物件還在格子上才算）。
   看兩個地方：這次配方的容器清單（`logic:getContainers()`；配方只會用到這些容器的直接物品，`CraftRecipeManager.java:274-282`），
   與角色所在格加周圍一圈的地上物品。後者是因為原版在完成時會重新收集這個範圍的地上物品當材料（`BaseCraftingLogic.updateFloorContainer`，`:792-816`，
   由 `HandcraftLogic.performCurrentRecipe` `:139-146` 與 `BuildLogic.performCurrentRecipe` `:238-245` 呼叫），動作開始後才放到地上的袋子不在原本的清單裡。
   清單裡已經不在任何地方的過期項目（動作開始後被別的途徑移除）不記：原版重建清單時不會用到它，不是這次用掉的。
2. 原函式照原樣呼叫，回傳值照原樣回傳。原函式的錯原樣外洩，那時不做第 3 步。
3. 原函式之後：記下的容器物品現在既不在任何容器、也不在地上（＝被用掉了），就把它裡面剩下的東西放回它原本所在的地方。
   原本在地上：先從袋子拿掉，再用 `AddWorldInventoryItem` 放回同一格同一個位置（伺服器會送給客戶端）；放不成（Java 端出錯、Lua 拿到 nil）而且物品還沒落地就塞回袋裡，算沒搬走；已經落地的留在地上。
   原本在容器裡：`AddItem` 放回那個容器（它會先把物品從舊容器拿掉，不會多出一份），再 `sendAddItemToContainer`；放回的地方在車上（車的容器，或車上背包的內部：看最外層容器 `getOutermostContainer`）就照原版 `ItemUser.java:116-118` 的做法重算那個車容器的內容量與車重
   （原版移除車上背包裡的物品時不重算；這裡要算，因為客戶端收到重送的封包時會重算，伺服器不算兩端就不一樣）。
   原本所在的容器自己也被這次配方用掉（袋中袋）時，改放角色的主背包。
   原本所在的容器送不到客戶端時（車上或箱子裡的背包的內部：`GameServer.sendAddItemToContainer` 與 `sendRemoveItemFromContainer` 都只送玩家身上的容器、
   有世界物件的容器、地上袋子的內部，`GameServer.java:2427-2443`、`:2487-2503`；這種位置連原版移除袋子的封包也沒送到，客戶端還看得到已經用掉的袋子）：
   照樣放回原處，再往外找到第一件「所在容器送得到」的容器物品（例：後車廂裡的那個背包），對它所在的容器先送移除、再送加入。
   客戶端收到加入封包時是照伺服器現在的內容建一件新的（`AddInventoryItemToContainerPacket.java:77-112`；容器裡還有同編號的就不加，所以要先移除），兩端就一致了。
4. 放完讀回袋子裡還剩幾件（Java 端拋例外時 Lua 收不到錯誤）；還有剩就印一次，診斷行的件數只算搬走的。

不改配方腳本、不替輸入行補 `IsEmpty`：`InputScript` 的旗標是 private、沒有可從 Lua 呼叫的寫入方法；覆寫配方腳本要整份複製，會蓋掉官方之後對那些配方的修改，也管不到 MOD 的配方。
袋子照樣被用掉、配方照樣完成；被配方用掉的材料不會回來（它們已經被原版從袋子移除，不在袋裡）。
自己的部分各自 `pcall`（記錄一段、每個袋子的放回各一段）：出錯印一次，原版的結果照舊，其他袋子照樣處理。

安裝：放 `server/`，載入時包一次；`OnInitGlobalModData` 再檢查一次，之後被別的檔整支替換時重新包上（單人進場時才載 `server/`，`OnGameBoot` 早就觸發過）。
兩個完成端各自檢查形狀，一個變了不影響另一個。

### 和原版的差異（使用者 2026-11-12 同意）

- 配方用掉裝著東西的容器物品時，裡面剩下的東西留下來，放在那件容器物品原本所在的地方（原版：全部消失）。
- 和配方是哪一個無關，MOD 加的配方也一樣。配方若是故意連內容一起銷毀，內容也會被留下來（沒看過這種原版配方）。
- 放回主背包不檢查負重，背包可能因此超重。原版把製作產物交給角色時會檢查，放不下就丟在腳邊（`Actions.addOrDropItem`，`shared/ActionManager.lua:4-23`）；這裡照裁定放回原處、不檢查。
- 袋中袋（袋子裝在另一個也被這次配方用掉的袋子裡）時，內層的東西進角色主背包；外層原本在地上的話，外層自己的東西留在那一格。
- 車上背包裡的袋子被用掉時，多人遊戲的客戶端會看到那個背包被移除又放回（內容照伺服器的現況）。原版在這個位置不送任何封包，客戶端會一直看到已經用掉的袋子，直到重新載入那一區。
- 原版右鍵選單的製作（`OnNewCraft`）對不能在地上做的配方會先把材料搬進主背包（`ISInventoryPaneContextMenu.lua:3424-3430`），那條路徑上袋子一定在主背包被用掉、東西留在主背包。
  袋子在原位（手上、背包、地上、車上）被用掉的是建造與製作視窗。
- 沒有改的：多人伺服器那串 `Unable to resolve container location` 照樣會印（使用者 2026-11-12 裁定先留著；它不影響結果）。
  機台自動製作（`CraftLogic`）由 Java 直接完成，不在範圍。空的容器物品、沒被用掉的容器物品完全照原版。

### 已知限制

- **車上背包裡的袋子：整件重送會換掉客戶端的那個背包物件**。實機（`fxbag-probe-vehicle-1112r`，探針版情境）：做動作的玩家事先選著書包那一頁，完成後不動，
  拾取頁自己重建了分頁：書包那一頁指到新的背包、看得到放回去的東西，選中的頁跳回後車廂。
  沒有實機驗的（讀程式推測）：旁邊另一位玩家正開著那個背包時，他的那一頁要等他走一步、轉身或點任一個容器鈕才更新（更新後選中的頁同樣跳回第一個容器；
  在那之前他看到的和沒有本檔時一樣，客戶端收到這兩種封包不會觸發拾取頁重建）；排了隊還沒開始、對象是那個背包裡物品的動作
  （製作視窗一次排好幾個、搬移）拿的是舊背包，可能送不出去、要重排。伺服器上的資料不受影響。驗法：兩個客戶端的 E2E。
  原版在這個位置對其他玩家本來就不同步（增減的封包都不送）。
- **袋中袋的外層在送不到客戶端的位置、而且外層自己沒有剩東西**：內層的東西進主背包，外層不重送，客戶端還看得到已經用掉的外層（和原版一樣）。
  原版拾取頁只把車上部件裡第一層的袋子列成容器（`ISInventoryPage.lua:1764-1777`），這個擺法只有會列巢狀容器的 MOD 介面碰得到。
- 機台自動製作不在範圍；已經消失的東西補不回來。

### Log

- `[MinidoracatFixes] MDFX_ConsumedContainerGuard recipe="<配方>" used up <容器物品類型> that still held <n> item(s); put them back in the container it was in. Logged once per recipe. …`
  ——每種配方第一次介入印一行（原本在地上的寫 `on its square`，袋中袋改放主背包的寫 `in the player's main inventory`），每次開機最多 20 種配方，之後印一行
  `kept the contents for more than 20 recipes; not logging further recipes this session.`。多人在 `server-console.txt`，單人在 `console.txt`。
- `[MinidoracatFixes] MDFX_ConsumedContainerGuard could not keep what a used-up container held; vanilla result kept: …`——自己那段出錯，
  或放回之後袋子裡還有剩（`<n> item(s) are still inside a used-up <類型>`），一次。沒有人用掉袋子卻看到這一行＝用到的引擎方法變了，回頭對版。
- `[MinidoracatFixes] MDFX_ConsumedContainerGuard NOT installed: vanilla ISBuildIsoEntity shape changed; …`（或 `ISHandcraftAction`、`engine API shape changed`）——包裝目標或引擎函式不在，回頭對版。

### 驗證

離線：`lua scripts/test_consumed_container_guard.lua`（容器、容器物品、地上的世界物件、格子、車的部件與 `ItemUser.RemoveItem` 用 Lua 模擬，74 項）；`--mutants` 74 個突變都要被抓到。

實機（42.22.2，9950X3D，`fixes-e2e` 的 `bag-material` 情境；伺服器發材料並照擺法放好，客戶端走原版建造游標或原版手工製作動作；
袋裡另放一把不是材料的螺絲起子）。修正組是定版前的暫時 commit `e5e85dd3`（守衛檔與定版相同），`mode=fix`：

| 擺法 | 原版對照（沒有本檔，多人） | 修正組（多人） |
|------|------|------|
| 圓形集雨桶，袋子是空的 | `fxbag-control-1112a`：螺絲起子還在，例外 0 | `fxbag-fix-control-1112s`：同原版，沒有診斷行 |
| 圓形集雨桶，袋子拿在副手、材料在袋裡 | `fxbag-hand-1112a`、`-1112b`：螺絲起子消失，例外 1 與 3 | `fxbag-fix-hand-1112s`：螺絲起子在主背包（例外 15，原版副作用） |
| 圓形集雨桶，袋子在腳邊地上、材料在袋裡 | `fxbag-floor-1112a`：螺絲起子消失，例外 0 | `fxbag-fix-floor-1112s`：螺絲起子在同一格地上，恰一把 |
| 圓形集雨桶，袋子在背包、材料另外帶 | `fxbag-inv-1112a`：螺絲起子與袋裡的木板 6、釘子 5 消失，例外 0 | `fxbag-fix-inv-1112s`：12 件都在主背包 |
| 拆解麻袋，麻袋拿在副手、剪刀也在袋裡 | `fxbag-craft-1112c`：螺絲起子與剪刀消失，例外 0 | `fxbag-fix-craft-1112s`：兩件都在主背包（例外 3，原版副作用） |
| 拆解麻袋，麻袋在背包、剪刀另外帶 | `fxbag-craftinv-1112c`：螺絲起子消失，例外 0 | `fxbag-fix-craftinv-1112s`：螺絲起子在主背包 |
| 拆解麻袋，麻袋在車子後車廂的書包裡 | `fxbag-ctl-vehicle-1112j`：伺服器上螺絲起子消失；客戶端的書包裡還看得到已經用掉的麻袋 | `fxbag-fix-vehicle-1112s`：螺絲起子回到那個書包，客戶端也看得到；麻袋兩端都不見；主背包沒有多一把；客戶端沒有 `Dupe item ID` |

修正組七輪都是 `RESULT PASS`（建造案各 6 個 CHECK、手工案 7 個、車子案 5 個）：袋子本身兩端都用掉、留下的東西伺服器與客戶端位置和數量一致、
用掉的材料沒有多出來、站位周圍地上沒有多出或少掉東西；每輪診斷行恰一行（空袋那輪沒有），沒有 `NOT installed` 與失敗行。對照組的堆疊只有原版的 Lua 幀。
例外的堆疊都在原函式裡的 `CraftRecipeData.processDestroyAndUsedItems`（守衛的放回在它回來之後才跑）；份數每輪不同，見下面「例外份數」。

單人（`--sp`，同一個暫時 commit）：`fxbag-spfix-hand-1112s`、`-floor-`、`-craft-` 三輪 `RESULT PASS`（6、6、7 個 CHECK），診斷行印在玩家的 `console.txt`。

例外份數（袋子拿在副手、材料在袋裡那個擺法，每輪 `server-console.txt` 的 `Unable to resolve container location` 行數）：沒有本檔 8 輪是 1、3、2、0、5、7、15、7
（`fxbag-hand-1112a`、`-1112b`、`fxbag-ctl-hand-1112m1`–`m3`、`-1112q1`–`q3`）；有本檔 7 輪是 14、9、7、5、0、14、15（`fxbag-fix-hand-1112d`、`-1112g`、`-1112k`、`-1112m1`–`m3`、`-1112s`）；
本檔只留包裝層、不記錄也不放回的變體 3 輪是 6、6、9（`fxbag-pass-hand-1112n1`–`n3`）；本檔照樣載入但什麼都不包的變體 3 輪是 14、6、9（`fxbag-load-hand-1112q1`–`q3`）。
四組範圍重疊，沒有本檔也跑出 15 份：份數隨輪次變，和守衛做的事無關，不能拿來估受害次數。

沒有實機驗的：方形集雨桶與其餘 5 個配方、袋子在箱子裡或車子座位上、袋中袋、動作途中才放到地上的袋子、放回失敗、建造用掉車上背包裡的袋子，只有離線測試或讀腳本。

### 可退場條件

官方讓配方用掉容器物品時處理它的內容（清空、掉出來，或漏掉的輸入行都補上 `IsEmpty`、引擎一律擋）。到時第 3 步看到的都是空袋，本補丁自動不介入（診斷行不再出現）。
`check_vanilla_alignment.py` 的兩條成因（集雨桶、拆解麻袋的輸入行）轉 CHANGED 或 `ItemUser.RemoveItem` 的退場提示出現時，
用沒有本檔的 MOD 樹重跑 E2E `bag-material` 的六案（`--define mode=control`）：袋裡的螺絲起子都還在，就移出本檔。只補了部分配方時留著：MOD 的配方仍可能漏。

---

## MDFX_SleepThermoGuard — 一天很長的多人伺服器，全員睡著快轉時體溫模擬失控，舒適溫度下也被冷醒

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_SleepThermoGuard.lua` |
| 影響版本 | Build 42.22.2 實測（反編譯快照 `42.22.2-20261109`）；42.21 以前沒查（體溫模擬當時在客戶端跑） |
| 端 | 多人伺服器（`isServer()` 閘門；單人與多人客戶端不安裝：42.22 的體溫模擬只在伺服器跑，單人睡覺走客戶端自己的加速、沒查） |
| 類型 | 原版**數值模擬失控**：只在全員睡著、伺服器快轉而且倍率超過門檻時，把體溫模擬切成小步 |
| 狀態 | **現役**（`42.22.2-0.21.0` 起） |
| 官方回報 | [#99953 留言](https://theindiestone.com/forums/topic/99953-x/?do=findComment&comment=499095)（2026-12-01）；[#97185 留言](https://theindiestone.com/forums/topic/97185-x/?do=findComment&comment=499097)指過去 |

### 症狀

- 玩家回報（Workshop 留言，2026-11-10）：伺服器設成即時制，大家一起睡覺會被冷醒。
- 一天設成 12 小時以上的多人伺服器，全員睡著之後沒多久就被 3 級失溫叫醒，待在有電的室內（氣溫 22°C）也一樣；醒來時核心體溫 27～28°C，照平常速度慢慢回升。
- 42.22.2 實機（9950X3D，`fixes-e2e` 的 `sleep-thermo` 情境，沒有本檔，伺服器 10 tps、`FastForwardMultiplier=40`、22°C 室內、預定睡 8 小時）：

| 一天長度（`DayLength`） | 快轉時 `GameTime.getMultiplier()` | 睡了 | 核心體溫 | 輪次 |
|---|---|---|---|---|
| 1.5 小時（4，原版預設） | 583 | 8.02 小時 | 37.01～37.05 | `fxst-1123-ctl-a` |
| 6 小時（9） | 2316 | 8.00 | 36.99～37.00 | `fxst-1123b-d9` |
| 8 小時（11） | 3096 | 7.98 | 37.02～37.09 | `fxst-1123b-d11` |
| 12 小時（15） | 4644 | **0.91** | 28.98～38.15，失溫 3 級 | `fxst-1123b-d15` |
| 即時（27） | 9275～9295 | **0.27**（兩輪相同） | 28.8～37.6，失溫 3 級 | `fxst-1123-rt-a`、`fxst-1123b-rt` |
| 即時，執行期把快轉倍率改成 20 | 4631 | **0.45** | 29.03～38.06，失溫 3 級 | `fxst-1123c-ff20` |

  失控時核心體溫每個 tick 上下跳 8～9°C（例：37.5 → 29.1 → 35.6 → 27.8）；正常時單一 tick 的變化是 0.00～0.05°C。22°C 時倍率 3096 以下穩定、4631 以上失控，中間沒測。
  熱天的界線更低：35°C 室外，原版一步 1160（一天 3 小時）平穩，1544（一天 4 小時）起每個 tick 上下擺動，擺幅隨倍率變大（見「驗證」的炎熱表）。
  不載任何 MOD 的 Lua（`--src` 換成只有 `mod.info` 的空殼，伺服器只載它與 E2E 探針；`fxsttis-1123-*`）重跑的結果相同：22°C 一天 1.5／6／8 小時睡滿 7.99 小時，
  12 小時睡 0.70 小時（核心 29.43～38.86），即時 0.27 小時（28.99～37.98）；35°C 室外一天 4 小時 37.29～37.42、6 小時 36.86～37.56、8 小時 35.8～37.9。

### 根因（行號為 42.22.2 反編譯快照）

- 全員睡著時伺服器快轉：`GameServer` 主迴圈每個 tick 在 `IngameState.update` 之後算 `setFastForward(SleepAllowed && 有活著的玩家 && 全部睡著)`（`GameServer.java:1067-1087`）。
  快轉時 `GameTime.getMultiplier()`（`GameTime.java:963-981`）多乘 `FastForwardMultiplier ÷ getDeltaMinutesPerDay()`，後者是 `30 ÷ 一天的分鐘數`（`:429`）：
  一天越長，快轉倍率越大。每個 tick 走的遊戲時間因此和日長無關（約 193 遊戲秒），但倍率本身隨日長放大。
- 體溫模擬每個 tick 拿這個倍率當步長：`Thermoregulator.getSimulationMultiplier(Multiplier)`（`Thermoregulator.java:606-620`）＝`GameTime.getMultiplier()` × 常數 × static 的模擬倍率
  （反編譯文字漏了乘 `getMultiplier()`，`javap` 位元碼有）。`updateHeatDeltas`（`:844-881`）用它推進核心體溫，一步的變化量沒有上限，只把結果夾在 20～42°C。
  步長太大時這個顯式積分發散：每一步都衝過平衡點。
- 42.22 的體溫模擬只在伺服器跑（`BodyDamage.Update`，`BodyDamage.java:2097-2136`：客戶端對活著的玩家直接返回；無敵的角色不跑）。
- 叫醒：`IsoPlayer.updateTemperatureCheck`（`IsoPlayer.java:7630-7648`）看到失溫或中暑等級到 3、比上次高、角色睡著，就 `forceAwake`。核心體溫低於 30°C 是失溫 3 級。

### 修法

伺服器掛 `OnTick`（`IngameState.java:1562`）：在這一個 tick 原版體溫更新之後、`GameServer` 決定下一個 tick 要不要快轉之前。

1. **估下一個 tick 的倍率**。全員睡著（同原版的條件：`SleepAllowed`、有活著的玩家、全部 `isAsleep()`）時，下一個 tick 伺服器會快轉：
   上一個 tick 就全員睡著，倍率就是這一個 tick 的 `getMultiplier()`；剛睡著，再乘上 `FastForwardMultiplier ÷ getDeltaMinutesPerDay()`（快轉的第一個 tick 也切得到）。
2. **超過 `TRIGGER`（2304）就切**：N＝倍率 ÷ `STEP_MAX`（576）無條件進位（最多 `N_MAX`＝64），把全域的體溫模擬倍率設成原值的 1/N
   （`Thermoregulator.setSimulationMultiplier`，public static，`:85`）。下一個 tick 原版那一步只走 1/N。有人醒著、或倍率不超過 `TRIGGER` 就還原成原值。
   門檻與小步上限是兩個數：`TRIGGER` 是使用者同意的介入範圍（預設設定下一天約 6 小時以上）；`STEP_MAX` 取原版預設日長的一步（約 583），
   介入後每一小步約等於絕大多數伺服器平常跑的那一步。第一版兩者都是 2304，22°C 與 5°C 都過，35°C 室外體溫每個 tick 擺動、出現 1 級中暑（見「驗證」的炎熱表）。
   `STEP_MAX` 不再往下取：皮膚溫度那一項的係數是 `0.0025 × 步長`、超過 1 夾成 1（`:934-943`），步長 400 以上都被夾住，和預設日長同一個區間；低於 400 就脫離。
3. **補步**：上一個 tick 設過 1/N 時，對每位原版會跑體溫模擬的玩家（在線、活著、不是無敵、所在格已載入）再呼叫 N−1 次 `Thermoregulator:update()`（`:661-674`）。
   每個 tick 模擬的總時間和原版相同，只是切成 N 步；估錯也成立（補的步數跟著實際寫進去的 1/N 走）。
4. **補步時暫換 `GameTime` 的倍率**：`update()` 裡另有兩個只看 `GameTime` 倍率、不乘模擬倍率的計時：體溫變化箭頭（`updateCoreRateOfChange`，`:535-544`）
   與凍傷、燒傷（`updateThermalDamage`，`:626-659`，每累積 1 遊戲秒跑一次傷害步）。照原樣補步的話，它們每個 tick 會多算 N−1 次。
   補步期間把 `GameTime` 的倍率縮成 `EPS`（2⁻²⁰）倍、模擬倍率放大 `1/EPS` 倍：體溫的步長是兩者的乘積，不變；那兩個計時幾乎不前進，每個 tick 仍只照原版算一次。
   補完無條件把 `GameTime` 的倍率設回原值（`getTrueMultiplier()` 讀出的值）。`EPS` 取 2 的次方，float 乘除不產生誤差。原版自己也這樣暫換再還原（`AnimatedModel.java:721-742`）。
5. **不和別人搶模擬倍率**：寫入後讀回存起來，下一個 tick 讀到的值不一樣（別的 MOD 或除錯工具改過），就停用到下次開機、不還原。切步前模擬倍率不是 1 的，以它為準、離開時還原成它。

不走 `MDFX_Guard`（不是包原版 method）；`isServer()` 閘門、`Events.OnTick` 與用到的引擎函式不在就印 `NOT installed`。自己的部分整段 `pcall`：Lua 層的錯誤
（用到的方法不見了、型別對不上）會還原模擬倍率並停用。`Thermoregulator:update()` 本體丟的 Java 例外由引擎接住（記一段堆疊、回 nil），不會中斷補步，
倍率照樣還原，但本檔不會停用。

### 和原版的差異（使用者 2026-11-23 同意收錄）

- 全員睡著、伺服器快轉、倍率超過 `TRIGGER` 時，核心體溫用 N 個小步算（原版：一大步）。每一小步約等於原版在預設日長的伺服器上的一步
  （N 用上一個 tick 的倍率估，倍率會浮動：實機小步 463～587，原版預設日長 570～582）。
  倍率不超過門檻或有人醒著時，本檔不寫任何東西。門檻看的是倍率，不是一天的長度：伺服器 10 tps、`FastForwardMultiplier` 用預設的 40 時是一天不到 6 小時；
  `FastForwardMultiplier` 設到上限 100 時，一天 2.5 小時就超過。
- 一天 6～8 小時的伺服器原版在 22°C 本來就穩定，本檔仍切 5～6 步，數值有不到 0.1°C 的差別（8 小時日長實機：本檔 36.99～37.00，原版 37.02～37.09）。
  35°C 室外原版在這個日長每個 tick 擺動 ±1°C（35.9～37.9），本檔切步後平穩（37.38）。
- 6 小時日長的伺服器倍率落在門檻上（名目 2304、實測 2064～2341）：只有超過 2304 的 tick 切 5 步（實機兩輪：159 個快轉 tick 裡 4 個、152 個裡 12 個），
  其餘是原版的一整步。22°C 兩種都穩定；35°C 室外不切的那些 tick 照原版擺動（見「已知限制」）。
- 真的冷（或熱）的時候照樣失溫（中暑）、照樣被叫醒；凍傷與燒傷每個快轉 tick 仍只跑一個傷害步，不會因為切成小步而變快。
- 沒有改的：睡眠、飢餓、口渴、遊戲時間的推進都不經過本檔。

### 已知限制

- **只在多人伺服器**。單人全員睡著時 `GameTime.getMultiplier()` 固定回 `200 × (30 ÷ 鎖定 FPS)`（`GameTime.java:964-965`；60 FPS 是 100），和一天的長度無關、遠低於門檻：
  讀程式推測單人沒有這個問題，沒有實機驗。
- **凍傷、燒傷的條件看的是原版那一小步**。原版每個 tick 跑一次傷害步，條件之一是「核心體溫這一步沒有回升」（`core − coreCelciusCache <= 0`，`:629`；
  快轉時 `coreCelciusCache` 每次原版步開頭都更新）。切步後原版那一步只走 1/N，這個條件看的是 tick 裡第一小步的變化，不是整個 tick 的變化。
  體溫單調變化時兩者同號；只有體溫在一個 tick 裡先降後升（或先升後降）時判斷會不同。只在 4 級失溫且氣溫低於 0（或 4 級中暑且氣溫高於 37）時有差。
- **不是全員睡著的時段不處理**：伺服器沒有快轉，倍率正常，原版沒有這個問題。
- **連線那一個 tick 伺服器正好在快轉**：新玩家可能多算不到一個 tick 的體溫（他上線就醒著，下一個 tick 快轉就停）。
- **伺服器卡住、或快轉倍率調高又掉 tps 時**倍率沒有上限，本檔一個 tick 最多切 `N_MAX` 步，超過的部分步長會比 `STEP_MAX` 大。
  倍率超過 36,864 才碰到上限（`FastForwardMultiplier`＝40 的即時制要平均 tps 低於 2.5，＝100 要低於 6.3）；到 73,728 小步都還在 1152 以內。
- **別的 MOD 也寫 `Thermoregulator.setSimulationMultiplier` 時**本檔停用（印一行），那台伺服器回到原版行為。
- **一天 4～6 小時的伺服器熱天睡覺時體溫照原版擺動**（不在介入範圍；6 小時日長約 9 成的 tick 也不切）。35°C 室外實機，原版：一天 4 小時 37.28～37.43、沒有中暑；
  5 小時 37.12～37.50、1 級中暑 4 個 tick；6 小時 36.88～37.57、1 級中暑 28 個 tick。39°C：4～6 小時都有約一半的 tick 是 1 級中暑。
  都沒有被叫醒（叫醒要 3 級中暑，核心體溫超過 40°C，`Moodle.java:466-476`）。有電的室內固定 22°C，不會發生。把 `TRIGGER` 降到約 1350 可以涵蓋，介入範圍會擴大，要使用者同意。
- 22°C 時倍率 3096～4631 之間原版穩不穩沒測。補步每次 `update()` 的耗時沒量（即時制每位玩家每個 tick 多 15～16 次；只在全員睡著時發生）。

### Log

- `[MinidoracatFixes] MDFX_SleepThermoGuard is sub-stepping body temperature while everyone sleeps (time multiplier <倍率>, <N> steps per tick; logged once per session). …`
  ——每次開機第一次切步印一行，在 `server-console.txt`。快轉倍率不超過門檻的伺服器（預設設定下一天不到 6 小時）不會出現這一行。
- `[MinidoracatFixes] MDFX_SleepThermoGuard disabled: something else changed the body-temperature simulation multiplier while this guard was sub-stepping (set <值>, found <值>); left as found. …`
  ——切步期間模擬倍率被別人改掉，停用到下次開機。
- `[MinidoracatFixes] MDFX_SleepThermoGuard disabled after an internal error (vanilla behaviour from here on): <錯誤>. …`——自己那段在 Lua 層出錯（用到的引擎方法不見了、型別對不上），還原後停用；看到＝引擎 API 變了，回頭對版。
- `[MinidoracatFixes] MDFX_SleepThermoGuard NOT installed: engine API shape changed; …`——`Events.OnTick` 或用到的引擎函式不在。

### 驗證

離線：`lua scripts/test_sleep_thermo_guard.lua`（`GameTime`、`Thermoregulator`、玩家清單、伺服器選項用 Lua 模擬，61 項；要 Lua 5.3 以上）；`--mutants` 57 個突變都要被抓到。

實機（42.22.2，9950X3D，`fixes-e2e` 的 `sleep-thermo` 情境；伺服器 10 tps、`FastForwardMultiplier=40`、預定睡 8 小時、每個伺服器 tick 記一行體溫）。
有本檔的輪次是定版前的暫時 commit `88c6bbef`；定版的 MOD 樹和它只差註解，另跑三輪確認（`fxstg-1123-f-r1` 即時 22°C、`-f-hot35-b` 即時 35°C、`-f-d4` 預設日長，都 `RESULT PASS`）。
新角色的衣服每輪隨機，保暖值不同，平衡體溫會差到 0.1°C：要比到 0.01°C 的輪次用 `--define bare=1` 脫光。

22°C 室內（`--define expect=sleep`；有本檔的另加 `guard=1`，預設日長那輪 `guard=0`，6 小時那輪不判步數）：

| 一天長度（`DayLength`） | 沒有本檔 | 有本檔 |
|---|---|---|
| 1.5 小時（4，原版預設） | 8.02 小時，37.01～37.05 | `fxstg-1123-n-d4`：7.97 小時，37.01～37.05；不切步、模擬倍率一直是 1、沒有診斷行 |
| 6 小時（9） | 8.00，36.99～37.00 | `fxstg-1123-n-d9`：7.99，37.03～37.12；152 個快轉 tick 裡 12 個切 5 步 |
| 8 小時（11） | 7.98，37.02～37.09 | `fxstg-1123-n-d11`：7.99，36.99～37.00；每個 tick 5～6 步 |
| 12 小時（15） | **0.91**，失溫 3 級 | `fxstg-1123-n-d15`：7.97，36.99～37.00；每個 tick 8～9 步 |
| 即時（27） | **0.27**，失溫 3 級 | `fxstg-1123-n-r1`：7.98，37.01～37.03，單一 tick 最大變化 0.022°C；每個 tick 15～17 步 |

有本檔的五輪都是 `RESULT PASS`。切步的三輪（8 小時、12 小時、即時）另外通過：每個快轉 tick 都補步、快轉時模擬倍率有降下來、
醒來後模擬倍率回到 1、有人醒著時模擬倍率一直是 1、醒來後 `GameTime` 的倍率和睡前相同、快轉的第一個 tick 沒有跳變、客戶端沒有安裝本檔、
伺服器 Lua 錯誤 0、診斷行恰一行（例：`time multiplier 9192, 16 steps per tick`）。

和原版預設日長比（室外、風雨釘 0、脫光；`--define out=1 --define bare=1 --define air=<°C>`；a 是預設日長、本檔不介入，b 是即時制、本檔每個 tick 16～17 步）：

| 氣溫 | a（預設日長） | b（即時） | 對齊後的差 |
|---|---|---|---|
| 14°C | `fxstg-1123-bare2-14-a`：8.01 小時，36.71 → 36.228，1 級失溫 | `-bare2-14-b`：8.00，36.72 → 36.231，1 級失溫 | 9 個對得上的點 +0.003～+0.007°C |
| 35°C | `-bare2-35-a`：7.98，37.12 → 37.280 | `-bare2-35-b`：8.00，37.11 → 37.278 | 9 個點都在 0.002°C 以內 |
| 5°C | `-bare2-5-a`：4.70 小時被冷醒，核心體溫 29.99 | `-bare2-5-b`：0.48 小時被 3 級失溫叫醒，28.59 | 5 個點 +0.18 → +0.06°C（b 睡前高 0.03°C） |

體溫模擬每個 tick 走的量跟著倍率走，即時制一個快轉 tick 相當於預設日長的 16 個；兩輪用累積倍率對齊後比（a 的點內插）。14°C 另跑 12 小時日長（`-bare2-14-d15`，8～9 步）：
18 個點最大差 0.007°C、終值 36.231。5°C 那組兩輪都在核心體溫掉到 30°C 上下時醒：真的冷照樣被冷醒；醒來的遊戲時間差 10 倍是原版的時間尺度
（體溫每遊戲小時走的量正比於日長），不是本檔造成的。這七輪都是 `RESULT PASS`，伺服器 `[ST]` 行的 `worn=` 一直是 0。

炎熱（室外、風雨釘 0、穿著隨機的新角色衣服；`--define out=1 --define air=<°C>`，釘 42 實得 39.2。「沒有本檔」是 `--rev` 0.20.1）。每格是快轉期間後三分之二的核心體溫範圍，逗號後是整段睡眠裡 1 級中暑的 tick 數（每輪約 150 個快轉 tick）；全部沒有被叫醒：

| 一天長度（一步的倍率） | 35°C 沒有本檔 | 35°C 有本檔 | 39°C 沒有本檔 | 39°C 有本檔 |
|---|---|---|---|---|
| 1.5 小時（583） | `hot35-a`：37.37，0 | 不介入 | `hot42-a`：37.46，0 | 不介入 |
| 3 小時（1160） | `hot35-v6`：37.38，0 | 不介入 | `hot42-v6`：37.47，0 | 不介入 |
| 4 小時（1544） | `hot35-v7`：37.28～37.43，0 | 不介入 | `hot42-v7`：37.27～37.57，75 | 不介入 |
| 5 小時（1940） | `hot35-v8`：37.12～37.50，4 | 不介入 | `hot42-v8`：37.18～37.61，82 | 不介入 |
| 6 小時（2340） | `hot35-v9`：36.88～37.57，28 | 約 9 成的 tick 不切 | `hot42-v9`：37.12～37.67，76 | 同左 |
| 8 小時（3083） | `hot35-v11`：35.94～37.94，75 | `n-hot35-d11`：37.38，0 | 沒測 | 沒測 |
| 12 小時（4640） | 沒測（22°C 就失控） | `n-hot35-d15`：37.37，0 | 沒測 | 沒測 |
| 即時（9270） | 沒測（22°C 就失控） | `n-hot35-b`：37.36～37.37，0 | 沒測 | `n-hot42-b`：37.45～37.46，0 |

32°C：`hot32-a`（預設日長）37.34，`n-hot32-b`（即時、本檔）37.31，都沒有中暑。輪次名都以 `fxstg-1123-` 開頭。
第一版（小步上限 2304）的即時制輪次：35°C `hot35-b` 37.39～37.53、1 級中暑 36 個 tick；39°C `hot42-b` 36.92～37.68、92 個 tick。
情境腳本自己切步的對照（本檔停用）：一步 1152 與 576 在 35°C 都平穩（`hot35-c1152` 37.37、`hot35-c576` 37.38），576 在 39°C 平穩（`hot42-c576` 37.45）。

寒冷、穿著衣服（室外 5°C；`--define out=1 --define air=5`）：`fxstg-1123-n-cold-b`（即時）睡滿 7.97 小時，36.83 → 36.21，1 級失溫，沒有被叫醒。

凍傷（室外 −10°C、4 級失溫；`--define out=1 --define air=-10 --define frost=1`。情境每個 tick 把體溫壓回 22°C 以下，讓凍傷的條件持續成立；凍傷到 0.3 就把角色叫起來）：

| 輪次 | 設定 | 凍傷 |
|---|---|---|
| `fxstg-1123-frost-a` | 預設日長，不切步（原版基準） | 體溫停止回升後 17 個 tick 從 0 到 0.3；每個 tick 的值都等於一個傷害步的公式值 `(舊值 ＋ 增量) × 1.2` |
| `fxstg-1123-n-frost-b` | 即時，本檔切 16～17 步 | 17 個 tick 到 0.3；沒有一個 tick 超過一個傷害步（`dmgBad=0`），`RESULT PASS` |
| `fxstg-1123-frost-c2` | 即時，情境腳本自己切 5 步、**不**暫換 `GameTime` 的倍率（本檔停用） | 11 個 tick 到 0.3、14 個 tick 到 0.9、最後 1.0；CHECK 轉紅（5 個 tick 超過一個傷害步）。這就是修法第 4 步要防的 |
| `fxstg-1123-frost-a2` | 預設日長，不切步 | 這輪體溫一直在回升，凍傷沒有累積（`INCONCLUSIVE`）；66 個 tick 沒有超過一個傷害步的 |

`frost-a` 是用舊判準跑的（把 ×1.2 的成長誤判成多步，原版基準也 FAIL）；上表是用改過的判準重算同一份逐 tick 記錄的結果。兩輪的曲線不是逐 tick 相同（夾具壓體溫的時機不同），比的是每個 tick 有沒有超過一個傷害步。

兩位玩家（即時；`--clients 2 --define duo=1`，A 預定睡 6 小時、B 8 小時，A 先睡）：

- `fxstg-1123-n-duo`：只有一人睡著的 225 個 tick 伺服器不快轉，本檔沒有切步；兩人都睡著後切步 114 個 tick（16～17 步），A 的核心體溫 36.93～36.94、B 36.99～37.00；A 睡滿 5.98 小時醒來，模擬倍率回到 1。
- `fxstg-1123-n-duo-god`（B 無敵）：B 的核心體溫完全沒變（37.000），A 36.99、睡滿 6.01 小時。
- 兩輪四個客戶端都是 `RESULT PASS`。

回歸：`regress.py`（mp 22 案）在第一版（暫時 commit `908196e3`）全 PASS；改成現在的小步上限後重跑 `sleep-thermo` 與 `install-mp` 兩案（`fxstgreg2-1123`）PASS，其餘 20 案不經過全員睡著的快轉。

沒有實機驗的：3 位以上玩家、快轉中有人連線、伺服器卡頓到 `N_MAX`、切步前模擬倍率不是 1、39°C 的 8 小時與 12 小時日長、氣溫高於 39°C。
別的來源改模擬倍率時停用，實機只有情境腳本改的輪次（`frost-c2`、`hot35-c576` 等）。

### 可退場條件

官方替體溫模擬的步長加上限或自己切步，或快轉倍率不再隨一天的長度放大。`check_vanilla_alignment.py` 的指紋（`Thermoregulator` 的步長公式與 `updateHeatDeltas`、
`GameTime.getMultiplier` 的快轉分支、`GameServer` 的快轉條件）轉 CHANGED 時，用沒有本檔的 MOD 樹（或 `--rev` 本檔之前的 commit）跑 E2E `sleep-thermo`
`--sandbox DayLength=27 --define expect=sleep`：睡滿 8 小時、核心體溫穩定，就移出本檔。

---

## MDFX_StaleFallGuard — 多人遊戲爬床單繩上樓、翻欄杆時遊戲卡住，站上平台就摔傷或摔死

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_StaleFallGuard.lua` |
| 影響版本 | Build 42.22.2 實測（反編譯快照 `42.22.2-20261109`）；更早的版本沒查 |
| 端 | 多人伺服器（`isServer()` 閘門；單人與多人客戶端不安裝：多人時摔落傷害只在伺服器算，單人的本機玩家翻欄杆時不會被判定在掉） |
| 類型 | 原版**多人同步缺陷**：伺服器收不到玩家的新位置時，用最後一筆位置自己算出他在往下掉 |
| 狀態 | **現役**（`42.22.2-0.26.0` 起） |
| 官方回報 | [#103815 新串](https://theindiestone.com/forums/topic/103815-42222-mp-dedicated-a-client-freeze-while-hopping-the-railing-at-the-top-of-a-sheet-rope-causes-fall-damage-or-death-on-the-platform/)（2026-12-05） |

### 症狀

- 正式服 2026-12-02：一位玩家爬床單繩上一層、翻過欄杆後在平台上摔死（`killedByFall`）；他的用戶端記錄顯示死前約 15 秒遊戲幾乎停住。
- 42.22.2 實機（9950X3D，`fixes-e2e` 的 `rope-railing` 情境，不裝本 MOD）：正常爬繩翻欄杆 MP、SP × 兩種欄杆 × 兩種負重各 20 次全部無傷，MP 伺服器每次算出的落地速度 0.55～0.72。
  在翻欄杆的第一幀讓用戶端忙等（`--define stall=<毫秒>`），伺服器算出的落地速度隨卡住的秒數上升：

| 用戶端卡住 | 伺服器算出的落地速度（等級） | 生命 | 輪次 |
|---|---|---|---|
| 0 秒 | 0.53（None） | 不變 | `fxrope-mp-dose-1205e` |
| 2 秒 | 2.14（Light） | 不變 | 同上 |
| 4 秒 | 3.68（Light） | −1.3 | 同上 |
| 6 秒 | 5.27（Severe） | −3.5 | 同上 |
| 7 秒 | 6.08（Lethal） | 摔死（`killedByFall`） | 同上 |
| 8 秒 | 6.91（Lethal） | 摔死 | `fxrope-mp-stallcli8-1205d` |

  對照：卡在爬到頂、還沒翻欄杆時（`fxrope-mp-top8-1205e`，0.48）、翻完在平台上走路時（`-walk8-1205e`，0.54～0.64）、伺服器自己卡 8 秒（`-stallsrv8-1205d`，≤0.08）、單人卡 8 秒（`fxrope-sp-stall8-1205e`）都不受傷。

### 根因

多人時摔落傷害只在伺服器算（`IsoPlayer.handleLandingImpact`，`IsoPlayer.java:2767-2773`，客戶端直接 return）。伺服器每個 tick 對遠端玩家：

1. `updateRemotePlayer` 把位置拉回最後收到的那一筆（`IsoPlayer.java:6779-6782`：`setZ(realz)`、`setLastZ(realz)`）。一般封包的 `realz` 只到整數層（`NetworkPlayerAI.java:569-571`），爬繩、爬梯的封包才有小數（`:558-559`）。
2. 接著 `updateFalling`（`IsoGameCharacter.java:9077-9081`、`9573-9615`）。`shouldBeFalling()`（`:9622-9640`）只看伺服器上這個角色的狀態，遠端玩家在伺服器上不會進 `ClimbOverFenceState`、`ClimbThroughWindowState`（狀態只在用戶端套用，`IsoPlayer.java:6803-6841`；伺服器收到狀態封包只跑 `processOnEnter`／`processOnExit`，`StatePacket.java:135-175`，爬繩的 `bClimbing` 就是這樣來的，`ClimbState.java:416-428`）；
   翻欄杆時人還在繩子那一格（沒有地板），就被判定在掉，`lastFallSpeed` 每 tick 加 `5.0010414 × timeDelta × 0.16`（實測約 0.078，每秒約 0.78）。位置每 tick 都被拉回 `realz`，等不到落地，速度一直累積。
3. 收到站上平台的位置時，平台有地板，就用累積的速度 `DoLand`（`:9595-9604`）。等級門檻：Light 1.871、Hard 3.873、Severe 5.0005、Lethal 5.917（`FallingConstants`）；Lethal 扣 1000，不看血量與負重（`:2484-2486`；有 1/(80−靈巧) 的機率改成乘 0.05，`:2456`）。

正常翻欄杆約 0.7 秒收不到新位置，累積不到 Light；用戶端卡住時這段跟著拉長。真的摔下去走另一條路：用戶端落地時把自己算的衝擊放進狀態封包，伺服器照它 `DoLand`（`PlayerFallingState.java:74-77`）。

### 修法

伺服器掛 `OnTick`（所有玩家更新之後：`IngameState.java:1535` IsoWorld.update → `:1562` onTick）。對每位線上、活著的玩家：
這一 tick 伺服器算出了下墜速度（`getLastFallSpeed() > 0`），而這一 tick 的高度沒有比上一 tick 低超過半層，就把 `lastFallSpeed` 與 `fallTime` 歸零。

- 高度用 `getLlz()`：這一 tick 下墜後的高度（`setZ` 同時 `setLastZ`，`IsoMovingObject.java:529-535`，所以 `:9613` 的 `llz = getLastZ()` 記到下墜後的值），只在判定在掉的 tick 更新。每 tick 都歸零時，`llz` 固定比 `realz` 低 2.5 × dt²（約 0.0006），前後 tick 可比；跨過整數層時差一整層。
- 門檻取半層：沒歸零的那一 tick（跨層、第一次看到）讓下一 tick 多低 5 × dt²，10 tps 是 0.0012、伺服器慢到約 2 tps 也只有 0.03。門檻太小時慢伺服器會把這一點當成在往下，之後一直不歸零（離線測試第 16 項）。
- 下一 tick 原版只會再累積一格（約 0.08）就落地，到不了 Light。
- 回報的高度往下的那一 tick（跨過整數層、爬繩往下）不歸零。真的摔落照用戶端送來的衝擊扣血，不經過這段。

### 和原版的差異（使用者 2026-12-05 同意，設計稿決定 1 選 A）

伺服器上遠端玩家的 `lastFallSpeed`、`fallTime` 在高度沒往下時不再累積：卡住再久，站上平台都不會因此摔傷；`isbFalling()` 也不會因此變成 true（原版卡 2.4 秒以上才會）。
「高度沒往下」包含任何高度不變的懸空，例如管理員穿牆水平飛行：這段也不再累積，落地時伺服器那份速度只剩一格。B（多人時一律不讓伺服器自己累積下墜速度）和 A 實際只差高度往下的那一 tick 保留一格（約 0.08）；選 A 是使用者的裁定。

### 已知限制

- 第一次看到某位玩家的那一 tick 沒有上一 tick 可比，不歸零（最多多一格）。
- 真的連摔好幾層時，伺服器自己算的那份落地速度比原版小（只有跨過整數層的 tick 保留那一格）。原版那份是 0.78 × 摔落秒數，要摔約 14 層才到 Light，扣血本來就看用戶端送來的衝擊。
- 玩家的遊戲為什麼會卡住，記錄看不出來，沒查；本修復讓卡住不再造成摔傷。

### Log

- 原版可能落地受傷時（同一位玩家連續歸零的速度加總 ≥ 1.871；原版至多累積到這麼多，中途落地或開始爬繩就更少）：
  `[MinidoracatFixes] MDFX_StaleFallGuard kept the server from building up fall speed from a stale position: <帳號>, <速度> held back (vanilla could have landed at up to <等級>); logged once per session.`，每次開機一行。
- 出錯停用：`… disabled after an internal error (vanilla behaviour from here on): <錯誤>.`
- 形狀不符：`… NOT installed: engine API shape changed; re-check docs/fixes.md.`

### 驗證

離線：`lua scripts/test_stale_fall_guard.lua` 假引擎照原版每 tick 的順序（`updateRemotePlayer` → `updateFalling` → `OnTick`），34 項全過（含慢伺服器 dt 0.08 從跨層、從第一次看到開始卡 80 tick）；`--mutants` 30 個突變全部抓到。

實機（9950X3D，42.22.2，多人，`rope-railing`）。`-1205a` 輪次的本修復是較早的版本（往下容差 0.01，其餘相同），之後的輪次是現在的檔案（容差半層）：

| 輪次 | 設定 | 結果 |
|---|---|---|
| `fxsf-mp-stall-1205b` | 本修復，翻欄杆時用戶端卡 7／8／7／8 秒 | 4 次都沒受傷，伺服器算出的落地速度 0.000；伺服器記錄一行 `test, 6.13 held back (vanilla could have landed at up to Lethal)`（原版同設定 6.08、6.91 摔死）。較早版本 `-1205a` 相同 |
| `fxsf-mp-nat-1205i` | 本修復，正常爬 10 次 | 全部無傷，伺服器 0.000（原版 0.55～0.72）。較早版本 `-1205a` 相同 |
| `fxsf-mp-drop1-v-1205a`／`-m-1205b` | 原版／本修復，從 z=1 平台走下去各 3 次 | 兩邊相同：用戶端衝擊 3.163（Light），伺服器照它扣血（原版 −1.0～−1.1、本修復 −0.9～−1.0；扣多少原版就乘亂數 0.5～1.0 與負重比例，`IsoGameCharacter.java:2462-2466`） |
| `fxsf-mp-drop2-v-1205h`／`-m-1205h` | 原版／本修復，站在 z=2 平台上、伺服器拿掉腳下那格地板，直接掉兩層到地面，各 3 次 | 兩邊相同：用戶端衝擊 4.473（Hard），伺服器照它扣血（原版 −1.1～−2.5、本修復 −1.2～−1.9）；伺服器自己算的那份從 0.48～0.88 降到 0.08，沒有記錄（低於 Light） |

其他修復的多人 E2E：較早版本跑 `regress.py mp` 23 個情境全過；現在的檔案另跑會掉落的 `basement-void`（`fxsf-mp-bv-1205i`，6 項 CHECK 全過、血量 100 → 100）。

沒有實機驗的：三層以上的真摔（照讀碼，扣血一樣走用戶端的衝擊）、爬窗（推測同一個缺陷）、多位玩家同時卡住。

### 可退場條件

官方讓伺服器不再用舊位置自己累積遠端玩家的下墜速度（例如 `shouldBeFalling` 對遠端玩家看用戶端的狀態）。`check_vanilla_alignment.py` 的指紋（`updateFalling` 的伺服器步長與落地、`updateInternal` 的順序、
`updateRemotePlayer` 拉回 `realz`、`realz` 的整數量化、`PlayerFallingState` 照用戶端衝擊落地）轉 CHANGED 時，用沒有本檔的 MOD 樹跑 E2E `rope-railing` 多人 `--define stall=8000`：
`RR SUMMARY` 的 worst 不到 Light，就移出本檔。

---

## MDFX_TakeEnginePartsGuard — 強化伺服器端驗證（拿取引擎零件、修理引擎）

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_TakeEnginePartsGuard.lua` |
| 影響版本 | Build 42.22.2 實測（原版 `shared/Vehicles/TimedActions/ISTakeEngineParts.lua`、`ISRepairEngine.lua`；反編譯快照 `42.22.2-20261109`）；更早的版本沒查 |
| 端 | 多人伺服器（`isServer()` 閘門；單人與多人客戶端不安裝：多人時這兩個動作由伺服器完成、決定給什麼，單人沒有不受信任的客戶端） |
| 類型 | 強化伺服器端驗證：「拿取引擎零件」與「修理引擎」完成時照原版機械選單給這兩個選項的條件檢查 |
| 狀態 | **現役**（拿取引擎零件 `42.22.2-0.27.0` 起；修理引擎與「坐在車上」那一項 `42.22.2-0.28.0` 起） |
| 官方回報 | [#103835](https://theindiestone.com/forums/topic/103835-x/)（2026-12-06 開串） |

> 本條是安全修正：依家族保密規則（`pz-family-docs/conventions.md`「保密紅線」與內容歸宿表），原版缺口的細節、繞過方式與實測紀錄只寫在本機知識庫，
> 這裡只記修法、驗證與退場條件。

### 根因（行號為 42.22.2 原版 Lua 與反編譯快照）

- 多人遊戲的「拿取引擎零件」與「修理引擎」由伺服器執行 `ISTakeEngineParts:complete`（`:31-71`）與 `ISRepairEngine:complete`（`:37-89`）；原版機械選單只在符合條件時給這兩個選項（`ISVehicleMechanics.lua:324-336`），點下去時先下車、走到引擎區（`:418-449`、`:463-493`）。本條讓伺服器完成這兩個動作時照這些條件再檢查一次。

### 修法

包 `ISTakeEngineParts.complete` 與 `ISRepairEngine.complete`（`MDFX_Guard.wrap`，只在多人伺服器安裝）。拿零件時物品、零件或車是 nil，修引擎時零件或車是 nil，交給原函式，照原版處理。
其餘依序檢查，第一項不符就拒絕：

| 順序 | 檢查 | 依據 | 拒絕原因（log） |
|---|---|---|---|
| 1 | 角色沒坐在車上（`0.28.0` 起） | 選單先下車再走到引擎區（`:419-421`、`:464-466`） | `seated in a vehicle` |
| 2 | 零件是 `VehiclePart`、`getId()` 是 `Engine` | 選單 `:324`；修引擎的原函式也查這一條（`ISRepairEngine.lua:39`） | `not the engine` |
| 3 | 物品是 `InventoryItem`、在角色自己身上（最外層容器就是角色的主背包 `getInventory()`，背包裡的袋子也算）、有 `ItemTag.WRENCH` 標籤、`getCondition() > 0` | 選單 `:325`、`:333`，取扳手 `:423-425`、`:469-472`；選單只收耐久大於 0 的工具（`Vehicles.lua:1032-1033`） | `no usable wrench` |
| 4 | 拿零件：引擎車況大於 10。修引擎：引擎車況小於 100，而且身上（含袋子）有引擎零件 | 選單 `:325`、`:333` | `engine condition too low`；修引擎是 `engine already at full condition`、`no engine parts` |
| 5 | 機械等級 ≥ 車輛腳本的 `getEngineRepairLevel()` | 選單 `:325`、`:333` | `mechanics skill too low` |
| 6 | 角色到引擎區中心（`BaseVehicle:getAreaCenter`）的水平距離 ≤ 引擎區半對角線（`VehicleScript:getAreaById` 的長寬，已含模型倍率，`VehicleScript.java:482-487`）＋ 2 格 | 選單排動作前先走到引擎區（`:428`、`:469-472`） | `too far from the engine` |

- 拒絕：不呼叫原函式、回 false。拿零件時不給零件、不改車況、不給經驗；修引擎時不改車況、不消耗引擎零件、不給經驗。
- 讀不到引擎區（車輛腳本沒有 `Engine` 區）或檢查本身出錯時，每次開機印一行（見 Log）；看到就代表檢查有一部分沒在運作，回頭對版。原函式自己的錯原樣外洩。

### 和原版的差異（使用者 2026-12-06 同意）

- 照原版選單操作、動作完成時條件仍成立的情況和原版相同。
- 兩人先後拿同一具引擎的零件時，後完成的那位被拒（第一位拿完後引擎車況是 0，不符第 4 項）。
- 兩人先後修同一具引擎時，引擎已修到 100 之後才完成的那位被拒，不消耗引擎零件。
- 動作結束時角色已經不在引擎附近（例如拿到一半車被開走），或坐在車上，就不給零件、不修。
- 管理員不豁免，和原版選單相同。

### 和其他 MOD

- 別的 MOD 也包這兩個 `complete` 時照載入順序串接。`MinidoracatVehicleManagerFor42` 在 `OnServerStarted` 才包，位在本守衛外層，它的權限檢查先跑；Minidoracat Tesla 在 `shared/` 先包，位在本守衛內層。
- AnyCar 的修引擎照樣能用。
- 自己寫 `complete` 的衍生動作不經過本守衛，由那個 MOD 自己檢查。

### Log

- 每次拒絕一行：
  `[MinidoracatFixes] MDFX_TakeEnginePartsGuard refused taking engine parts (<原因>) from <零件> of <車輛腳本> id=<車輛編號> at <x>,<y>,<z> by player="<名稱>" onlineID=<n> steamid~<數字> (#<第幾行>). See docs/fixes.md MDFX_TakeEnginePartsGuard`
  修引擎（`0.28.0` 起）是 `… refused repairing the engine (<原因>) on <零件> of …`，其餘相同。
  位置是車的位置；距離那一道的原因後面附上 `: <距離> > <門檻>`（格）。每個連線（Steam 伺服器是 SteamID 加 onlineID，否則是 onlineID 加名稱）最多 `LOG_LIMIT`（20）行，拿零件與修引擎各算各的；超過印一次
  `… reached LOG_LIMIT for <連線>; further refused engine part takes from this connection are not logged until the counters reset.`（修引擎是 `engine repairs`）、照樣拒絕。伺服器記住 500 個連線；第 501 個連線出現時整表重新計算，之前封頂的連線也會再從 `#1` 記起，所以 `#1` 不一定代表重新連線或伺服器重啟。
  名稱與 `steamid~` 的讀法同 `MDFX_SledgehammerGuard`：名稱由客戶端提供、去掉控制字元與引號、最多 32 字；`steamid~` 是捨入值，精確值看 `Logs/*_user.txt` 這位玩家 fully connected 那一行。
- 檢查出錯：`… could not check taking engine parts: <錯誤>.`（修引擎是 `could not check repairing the engine`；每次開機一次）
- 讀不到引擎區：`… could not find the engine area of a <車輛腳本>.`（每種車每次開機一次）
- 記錄拒絕時出錯：`… could not log a refused engine part take.`（修引擎是 `engine repair`；每次開機一次，照樣拒絕）
- 形狀不符：`NOT installed`（`MDFX_Guard` 的格式）。

### 驗證

離線：`lua scripts/test_take_engine_parts_guard.lua` 照載本機遊戲的原版 `ISTakeEngineParts.lua` 與 `ISRepairEngine.lua`，169 項全部通過；`--mutants` 78 個突變全部抓到。

實機（42.22.2，家族 E2E `take-engine-parts`，一台 `Base.CarNormal`＋一台 `Base.StepVan`；`0.28.0` 起拿取 22 案＋修理引擎 8 案）：

| 輪次 | 設定 | 結果 |
|---|---|---|
| 修正（`0.28.0`） | 多人、`--define mode=fix` | 符合條件的 10 案（拿取 8、修理 2，含走原版選單函式的案例、扳手放在身上背包裡的案例、車況 11、機械等級剛好等於要求）照原版；不符合的 20 案都拒絕：伺服器與客戶端的零件數、經驗、車況都不變，伺服器各記一行原因相符的拒絕，沒有 `NOT installed` 與 `could not` |
| 單人（`0.28.0`） | `--sp`、`--define mode=fix` | 兩支都不安裝，`complete` 照原版 |
| 並存（`0.27.0`） | 修正輪加載 `MinidoracatVehicleManagerFor42` 與 Minidoracat Tesla | 同修正輪，拿取的 21 案結果相同（VehicleManager 在本守衛外層） |

走原版選單函式（`ISVehicleMechanics.onTakeEngineParts`）的案例，`complete` 時角色到引擎區中心的距離是 0.00 格，門檻 2.92 格（兩款車的引擎區一樣大）。

### 可退場條件

官方調整這個動作的伺服器端檢查時重新評估：`check_vanilla_alignment.py` 的指紋（`ISTakeEngineParts:complete` 的開頭、選單的條件）轉 CHANGED 時，
用沒有本檔的 MOD 樹重跑 E2E `take-engine-parts` 的對照組（`--define mode=control`）比對。

---

## MDFX_VehicleActionGuard — 強化伺服器端驗證（車輛零件、油料、輪胎、車門、車窗）

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_VehicleActionGuard.lua` |
| 影響版本 | Build 42.22.2 實測（原版 `shared/Vehicles/TimedActions/` 的 7 個動作與 `shared/TimedActions/ISSmashWindow.lua`；反編譯快照 `42.22.2-20261109`）；42.23.0 另加 6 個動作（放氣、加油機加油、接線、移除燒毀車、開門、修警示燈；快照 `42.23.0-20261214`）；更早的版本沒查 |
| 端 | 多人伺服器（`isServer()` 閘門；單人與多人客戶端不安裝） |
| 類型 | 強化伺服器端驗證：車輛動作完成時照原版選單給那個選項的條件檢查 |
| 狀態 | **現役**（`42.22.2-0.28.0` 起；後 6 個動作 `42.23.0-0.31.0` 起） |
| 官方回報 | 2026-12-21 在 [#103835](https://theindiestone.com/forums/topic/103835-x/?do=findComment&comment=500917) 回帖補報（拿取引擎零件那串），含鎖車門（`MDFX_LockDoorsGuard`）；同一則也回報了另 6 個車輛動作（放氣、開車門、修警示燈、拆燒毀車、接線發動、加油機加油；42.23.0 補進本節） |

> 本條是安全修正：依家族保密規則（`pz-family-docs/conventions.md`「保密紅線」與內容歸宿表），原版缺口的細節、繞過方式與實測紀錄只寫在本機知識庫，
> 這裡只記修法、驗證與退場條件。

### 根因（前 8 個動作的行號為 42.22.2 原版 Lua，後 6 個為 42.23.0）

- 多人遊戲的拆零件、裝零件、抽油、加油、打氣、開關車窗、打破車窗、放氣、加油機加油、接線、移除燒毀車、開門、修警示燈由伺服器執行動作完成的那一步；原版選單只在符合條件時給這些選項，點下去時先下車、走到那一區或車旁（`ISVehiclePartMenu.lua`、`ISVehicleMechanics.lua`、`ISVehicleMenu.lua`，各動作的行號見修法表）。本條讓伺服器完成這些動作時照這些條件再檢查一次。

### 修法

每個動作包一次（`MDFX_Guard.wrap`，只在多人伺服器安裝），依序檢查，第一項不符就拒絕。括號裡是拒絕原因（log）：

| 動作 | 包的函式 | 依序檢查 | 原版選單依據 |
|---|---|---|---|
| `ISUninstallVehiclePart`（拆零件） | `complete` | 機械作弊帳號照原版選單放行 → 零件表有 uninstall 的 test、那支 test 回 true（`the part cannot be uninstalled`、`part requirements not met`）→ 沒坐在車上（`seated in a vehicle`）→ 在零件區附近（`too far from the part`） | `ISVehiclePartMenu.lua:201-232`、`ISVehicleMechanics.lua:233-239` |
| `ISInstallVehiclePart`（裝零件） | `complete` | 機械作弊帳號照原版選單放行 → 槽位是空的（`slot already has a part`）→ 物品在主背包（`item not in the main inventory`）→ 物品型別裝得進這個槽位（`item does not fit this slot`）→ install 的 test 回 true（`the part cannot be installed`、`part requirements not met`）→ 沒坐在車上 → 在零件區附近 | `ISVehiclePartMenu.lua:163-199`、`ISVehicleMechanics.lua:241-270` |
| `ISTakeGasolineFromVehicle`（抽油） | `serverStart`、`complete` | 零件是油箱（`not a fuel tank`）→ 身上的油桶是空的或裝汽油（`no usable fuel container`）→ 身上有虹吸管（`no siphon hose`）→ 沒坐在車上 → 在油箱口附近 | `ISVehicleMenu.lua:1064-1081`、`ISVehiclePartMenu.lua:270-284` |
| `ISAddGasolineToVehicle`（加油） | `serverStart`、`complete` | 零件是油箱 → 身上的油桶裝著汽油（`no fuel container with gasoline`）→ 沒坐在車上 → 在油箱口附近 | `ISVehicleMenu.lua:1064-1065`、`ISVehiclePartMenu.lua:256-268` |
| `ISInflateTire`（打氣） | `complete`、`serverStop` | 零件是裝著輪胎的胎壓容器（`not an inflatable tire`）→ 身上有打氣筒（`no tire pump`）→ 目標胎壓在 0～容量＋5（`pressure target out of range`）→ 沒坐在車上 → 在輪胎附近 | `ISVehicleMechanics.lua:290-296`、`ISVehiclePartMenu.lua:290-303` |
| `ISOpenCloseVehicleWindow`（開關車窗） | `complete` | 零件有車窗（`the part has no window`）→ 坐在這台車上（`not seated in this vehicle`）→ 車窗可開關、沒破、已安裝（`the window cannot be operated`） | `ISVehicleMenu.lua:160-170`、`ISVehiclePartMenu.lua:346-357` |
| `ISSmashVehicleWindow`（打破車窗） | `complete` | 零件有車窗 → 車窗打得破（`the window cannot be smashed`）→ 坐在這台車上，或沒坐在車上、在車窗附近 | 位置同下一列 |
| `ISSmashWindow`（只管車窗） | `complete` | 目標不是車窗、或車窗已經破了，交給原函式；其餘照上一列的位置規則 | `ISVehicleMenu.lua:346-353`、`ISVehiclePartMenu.lua:367-377`、`ISVehicleMechanics.lua:285-286` |
| `ISDeflateTire`（放氣） | `complete`、`serverStop` | 零件是裝著輪胎的胎壓容器（`not an inflatable tire`）→ 沒坐在車上 → 在輪胎附近 | `ISVehicleMechanics.lua:309`、`ISVehiclePartMenu.lua:311-317` |
| `ISRefuelFromGasPump`（加油機加油） | `complete`、`serverStop` | 零件是油箱 → 加油機還在（`the fuel pump is gone`）→ 加油機開始時有油（`the fuel pump had no fuel`）→ 加油機在車旁：到車心 ≤ 車身半對角線＋7 格（`the fuel pump is too far from the vehicle`）→ 沒坐在車上 → 在油箱口附近 | `ISVehicleMenu.lua:1086-1094`、`ISVehiclePartMenu.lua:25-47`、`:234-247` |
| `ISHotwireVehicle`（接線） | `complete` | 坐在這台車的駕駛座（`not the driver`）→ 電子 ≥1 且機械 ≥2，或有竊賊特質（`not skilled enough to hotwire`） | `ISVehicleMenu.lua:109-117` |
| `ISRemoveBurntVehicle`（移除燒毀車） | `complete` | 車還在世界上（`the vehicle is gone`）→ 身上有焊接面罩（`no welding mask`）→ 沒坐在車上 → 在車旁：到車心 ≤ 車身半對角線＋3 格（`too far from the vehicle`） | `ISVehicleMenu.lua:618-648`、`:883-891` |
| `ISOpenVehicleDoor`（開門） | `complete` | 零件有門（`the part has no door`）→ 零件屬於這台車（`the part is not on this vehicle`）→ 坐在這台車上，或沒坐在車上、在車旁：到車心 ≤ 車身半對角線＋6 格或 11 格，照伺服器設定決定（`42.23.0-0.47.0` 起；之前都是 6 格） | `ISVehicleMenu.lua:318-331`、`:1225-1238`、`:1462-1476`、`:1593-1603` |
| `ISRepairLightbar`（修警示燈，只管 lightbar 零件） | `complete` | 車況未滿（`lightbar already at full condition`）→ 主背包裡的警示燈物品（`no lightbar item in the main inventory`）→ 機械等級 ≥ 車種的引擎維修等級（`mechanics skill too low`）→ 身上有沒壞的螺絲起子（`no screwdriver`）→ 沒坐在車上 → 在車旁：到車心 ≤ 車身半對角線＋6 格 | `ISVehicleMechanics.lua:20-22`、`:343-344`、`:451-460`、`:1567-1569` |

- 「在附近」＝到那一區中心（`BaseVehicle:getAreaCenter`）的水平距離 ≤ 區域半對角線＋2 格，同 `MDFX_TakeEnginePartsGuard`；距離那一道的原因後面附上 `: <距離> > <門檻>`（格）。
  拆裝用零件表自帶的區域（沒有就用零件的區域），其餘用零件的區域。原版選單會先下車、走到這一區中心（`ISVehiclePartMenu.lua:165-174`、`:203-209` 等處）。
- 「在車旁」＝到車心的水平距離 ≤ 車身半對角線（`VehicleScript:getExtents`，已含模型倍率）＋N 格。這幾個動作原版選單不一定走到零件那一區：開門可能是為了在另一區拆裝
  零件（例：在車尾換消音器先開引擎蓋，`ISVehiclePartMenu.lua:180-193`），修警示燈只下車、不走位（機械視窗離車心超過 6 格自動關），移除燒毀車走到車心那格旁邊。
  開門的 N 照伺服器設定的現值決定，每次判定時讀，讀不到或出錯就用 6 格。放寬到 11 格是給兩端看到的車位置不同的情況：玩家照自己畫面走到車旁，伺服器上的車可能還在幾格外。只在開門放寬後真的坐得進車的伺服器才放寬；其他伺服器維持 6 格。只有開門會放寬，其他動作的距離不變。拒絕行印的是當次實際用的門檻。
  加油機的距離也以車心量：MOD 的油罐車可能在另一個油箱區旁找加油機。
- 接線沿用原版動作的 MOD 用法帶著自己的欄位時（`MinidoracatAnyCar` 的配鑰匙、拆短接），交給那個 MOD，由它在伺服器上自己檢查。
- 拆裝的 test 由伺服器照零件表的名稱呼叫（同 `BaseVehicle.canInstallPart`／`canUninstallPart`），工具、配方、職業、特質、鑰匙都由它判；MOD 車輛的自訂 test 照樣生效。
- 「油箱」＝內容型別以 `Gasoline` 開頭的容器零件：原版油箱是 `Gasoline`，MOD 的油罐（例：Tsar's Common Library 的 `Gasoline Storage`）也用這個開頭。
- 每個動作只判一次：在第一個到達的函式判，結論存在動作表上，之後的函式沿用。抽油、加油在開始時判，拒絕時讓動作立刻結束，完成那一步回 false。
  打氣、放氣、加油機加油拒絕時把伺服器上的胎壓或油量再同步一次給客戶端（客戶端在動作進行中自己先改了畫面上的量，`ISInflateTire.lua:11-33` 等處）。
  加油機加油拒絕時另把客戶端照進度從加油機扣掉的量加回去（扣法同原版 `ISRefuelFromGasPump.lua:41-43`；完成時算全部、中途停下算伺服器上的進度），別人同時從這台加油機取的油照算，最多回到開始加油時的存量；加油機已不在格子上就不寫。
- 動作的參數是 nil、原版自己就回 false 或不做事的情況，交給原函式。拒絕時不呼叫原函式、回 false。

### 和原版的差異（使用者 2026-12-06 同意）

- 照原版選單操作、動作完成時條件仍成立的情況和原版相同。機械作弊帳號拆裝零件時照原版選單放行，其他動作照查。
- 拆、裝、打氣、打破車窗完成時角色已不在那一區附近（例：車被別人開走）就拒絕；拆、裝、抽油、加油、打氣時坐在車上就拒絕。
- 兩人同時把零件裝進同一個槽位時，後完成的那位被拒，物品留在他身上。
- 開關車窗要坐在這台車上。原版選單只有一條路徑受影響：管理員、moderator 或 debug 模式坐在別台車上時，從機械視窗開關這台車的窗。
- 打氣中途停下時，不符合條件的不寫入胎壓。
- 拆裝的工具、配方、職業、鑰匙在完成時由伺服器再判一次。

42.23.0 新增的 6 個動作（`42.23.0-0.31.0` 起；使用者 2026-12-22 同意）：

- 放氣、加油機加油、移除燒毀車、開門、修警示燈完成時已不在附近就拒絕；放氣、加油機加油、移除燒毀車、修警示燈時坐在車上就拒絕；坐在別台車上開這台車的門被拒。
- 放氣、加油機加油中途停下時，不符合條件的不寫入。
- 修警示燈的物品、技能、螺絲起子與移除燒毀車的面罩在完成時再判一次。兩人同修一個警示燈、先完成的那位已修滿時，後完成的那位被拒，物品留在他身上；
  兩人同拆一台燒毀車時，後完成的那位被拒（車已不在）。
- 加油機加油被拒時，伺服器把這次加油從加油機扣掉的量加回去；做完那一刻才被拒時，客戶端在收到拒絕前的最後一次更新可能再扣一些。

### 和其他 MOD

- 別的 MOD 也包這些函式時照載入順序串接：在 `shared/` 先包的 MOD 位在本守衛內層；`MinidoracatVehicleManagerFor42` 在開服之後才包，位在外層，它的權限檢查先跑、拒絕時本守衛不會跑。
- MOD 車輛零件表的自訂 install／uninstall test 照樣由伺服器呼叫；帶鑰匙規則的 MOD（例：Minidoracat Tesla 的車卡）照樣生效。
- MOD 的油罐從它自己的選單呼叫原版的加油、抽油（例：Tsar's Common Library 的油罐車），照油箱檢查。
- 自己寫 `complete` 的衍生動作不經過本守衛，由那個 MOD 自己檢查；沒覆寫 `complete` 的衍生動作照樣經過（例：rSemiTruck 的油罐從加油機灌油，照加油機加油檢查）。
- `MinidoracatAnyCar` 拆完好的車沿用移除燒毀車的動作，條件（面罩、走到車旁）和原版相同，照樣檢查；它的配鑰匙、拆短接沿用接線的動作，交給它自己檢查。

### Log

- 每次拒絕一行：
  `[MinidoracatFixes] MDFX_VehicleActionGuard refused <動作> (<原因>) on <零件> of <車輛腳本> id=<車輛編號> at <x>,<y>,<z> by player="<名稱>" onlineID=<n> steamid~<數字> (#<第幾行>). See docs/fixes.md MDFX_VehicleActionGuard`
  `<動作>` 是 `uninstalling a part`、`installing a part`、`siphoning fuel`、`adding fuel`、`inflating a tire`、`operating a window`、`smashing a window`、
  `deflating a tire`、`refueling from a fuel pump`、`hotwiring a vehicle`、`removing a burnt vehicle`、`opening a door`、`repairing a lightbar`。
  位置是車的位置。接線與移除燒毀車沒有零件，省略 `on <零件> of`；接線時沒坐在車上，連車也省略（`refused hotwiring a vehicle (not the driver) by …`）。連線的寫法、每個連線 `LOG_LIMIT`（20）行與 500 個連線的整表重算同 `MDFX_TakeEnginePartsGuard`；超過印一次
  `… reached LOG_LIMIT for <連線>; further refused vehicle actions from this connection are not logged until the counters reset.`、照樣拒絕。
- 拆裝的原因是 `part requirements not met` 時，後面另寫出當下不符的是零件表的哪幾項（`42.23.0-0.47.0` 起），不符幾項就寫幾項，用逗號分開：
  | 寫的字 | 意思 |
  |---|---|
  | `missing item <物品類型或標籤>` | 身上（含袋子）沒有這樣沒壞的工具；寫 `or` 是有其中一種就行 |
  | `unknown recipe <配方>` | 還不會這個配方 |
  | `not empty` | 零件裡有東西：座位、置物空間有物品，或油箱有油 |
  | `seat occupied` | 那個座位有人坐 |
  | `missing vehicle key` | 沒有這台車的鑰匙，而且車門鎖著、車窗關著 |
  | `part still installed <零件>` | 要先拆掉這個零件（例：拆煞車要先拆輪胎） |
  | `part not installed <零件>` | 要先裝上這個零件（只有安裝會出現） |
  | `engine not stopped` | 引擎還沒停（只有電池） |
  | `needs profession <職業>`、`missing trait <特質>` | 職業或特質不符；原版車輛沒有用到，MOD 車輛可能有 |
  | `already uninstalled` | 零件已經被拆走 |
  | `cause unknown` | 查不出是哪一項：車輛 MOD 用自己寫的檢查、原版的檢查被別的 MOD 換掉，或找的時候出錯 |

  只在真的要印那一行時才找，不影響放行或拒絕。沒有「技能不足」：原版的檢查不會因為技能不足拒絕。
- 檢查出錯：`… could not check <動作>: <錯誤>.`（每個動作每次開機一次）
- 讀不到零件區：`… could not find the <區域> area of a <車輛腳本>.`（每種車的每一區每次開機一次）
- 拆裝的 test 在伺服器上出錯：`… could not run the part test <名稱> on the server (<錯誤>).`（每支 test 每次開機一次）
- 打氣、放氣、加油機加油拒絕後同步時出錯：`… could not send the server state back after refusing <動作>.`（每個動作每次開機一次）。拒絕照樣生效，那位玩家畫面上的胎壓或油量要等下一次同步才更新；加油機加油的話，加油機的存量也可能沒放回。
- 記錄拒絕時出錯：`… could not log a refused vehicle action.`（每次開機一次，照樣拒絕）
- 看到 `could not check`、`could not find the … area` 或 `could not run the part test` 就代表檢查有一部分沒在運作，回頭對版。形狀不符：`NOT installed`（`MDFX_Guard` 的格式）。

### 驗證

離線：`lua scripts/test_vehicle_action_guard.lua` 照載本機遊戲 `Vehicles.lua` 的拆裝 test 與 `VehicleUtils`，比對 14 個原版動作檔的形狀，518 項全部通過；`--mutants` 191 個突變全部抓到。

拒絕原因（42.23.0，多人專用伺服器，兩位玩家，`Base.CarNormal`，家族 E2E `door-range`、`--define set=parts`）：13 案，跑 3 輪結果相同（最後一輪是 `0.47.0` 的程式）。拆座位、輪胎、煞車、電池、油箱各種不符共 11 案、裝座位缺工具 1 案，都拒絕，零件沒動，原因照上面的對照表寫對；條件都符合的 1 案三輪都放行，接著由原版照機械技能擲成功率，兩輪拆下、一輪沒拆下。職業、特質、要先裝的零件只有離線測試。

開門的容許距離（42.23.0，多人專用伺服器，一位玩家，`Base.CarNormal`，`0.47.0`，家族 E2E `door-range`）：玩家照原版選單上駕駛座，先讓兩端的車位置差幾格。「伺服器量到」是開門完成當下，伺服器上玩家到車中心的距離；門檻是車身半對角線 2.50 格加容許距離。每案 1 次，另註明的除外。

| 伺服器設定 | 兩端車位置差 | 伺服器量到（格） | 門檻（格） | 結果 |
|---|---|---|---|---|
| 放寬 | 0、9、11 格（移伺服器上的車） | 1.01、9.94、11.95 | 13.50 | 3 案都開門，兩端都記到人在駕駛座 |
| 放寬 | 9、11 格（移玩家端的車） | 8.00、10.00 | 13.50 | 2 案都開門，兩端都記到人在駕駛座 |
| 放寬 | 15 格（移伺服器上的車）、17 格（移玩家端的車） | 15.99、16.00 | 13.50 | 2 案門都不開，各記一行太遠 |
| 放寬，載入大量其他 MOD | 0、9 格（移伺服器上的車）、11 格（移玩家端的車） | 1.02、9.94、10.08 | 13.50 | 3 案都坐進駕駛座 |
| 不放寬 | 0 格 | 1.00 | 8.50 | 開門，兩端都記到人在駕駛座 |
| 不放寬 | 9 格（移伺服器上的車），連續 2 次 | 10.83、9.94 | 8.50 | 2 次門都不開，各記一行太遠，玩家沒有斷線 |

實機（42.23.0，多人專用伺服器，`0.31.0`）：

| 輪次 | 設定 | 結果 |
|---|---|---|
| 修正（6 個動作） | 家族 E2E `vehicle-actions-control`、`--define mode=fix set=more`，`Base.CarNormal`、警車、兩台燒毀車、Muldraugh 加油站的加油機 | 不符合原版選單條件的 6 案都拒絕，伺服器各記一行原因相符的拒絕，動作沒有生效；照原版條件的 8 案（坐副駕開自己這側的門、車旁放氣、車旁開門、站在後車廂旁開引擎蓋、帶警示燈與螺絲起子修警示燈、戴面罩用焊槍移除燒毀車、駕駛座接線、在加油機旁加油）都照原版完成，沒有拒絕。另一案照原版條件開始加油、中途人離開油箱口（車被開走的情形）而停下：伺服器拒絕，油箱不變，加油機回到開始時的存量 |
| 修正（原 8 個動作） | 同上、不帶 `set` | 同 42.22.2：26 案判定與下表相同 |
| MOD 路徑 | 家族 E2E `vehicle-compat`，加載同下表 | 10 案結果同下表，守衛沒有拒絕 |
| MOD 路徑（後加的動作） | 同上，`--define set=six`，走各 MOD 自己的選單函式；油罐用 M967 與 W900 Semi-Truck 兩種油罐拖車，加油機在 Muldraugh 加油站 | 5 案都照各 MOD 的結果完成，守衛沒有拒絕，沒有 `NOT installed` 與 `could not`：Tesla 車卡放在穿著的書包裡開前蓋（鎖著→打開）；AnyCar 坐駕駛座配鑰匙（電子 0 級，拿到鑰匙、小金屬片 2→1）；AnyCar 拆完好的 `Base.CarNormal`（車移除）；M967 從加油機灌油（油箱 992→1000，加油機 13906→13900；加油機離車心 5.52 格，上限 8.76 格）；W900 油罐用它自己較快的灌油動作（油箱 1992→2000，加油機 13900→13894；3.81 格，上限 11.74 格） |

實機（42.22.2，多人專用伺服器，`0.28.0`）：

| 輪次 | 設定 | 結果 |
|---|---|---|
| 修正 | 家族 E2E `vehicle-actions-control`、`--define mode=fix`，一台 `Base.CarNormal`，含鎖車門 | 26 案：走原版選單函式的 8 案照原版；不符合條件的 17 案都拒絕，伺服器各記一行原因相符的拒絕，動作沒有生效；機械作弊帳號 1 案照原版選單放行。打氣被拒後客戶端與伺服器的胎壓一致，開關車窗被拒後客戶端的車窗回到原狀。沒有 `NOT installed` 與 `could not` |
| 並存 | 修正輪加載 Minidoracat Tesla、AnyCar、VehicleManager、KI5 的 M911、Tsar's Common Library、damnlib | 結果同修正輪（VehicleManager 在本守衛外層） |
| MOD 路徑 | 家族 E2E `vehicle-compat`，加載同上，排各 MOD 自己的動作 | 10 案：Tsar's Common Library 油罐車抽油、加油；KI5 M911 坐在駕駛座開車窗、拆裝 MOD 輪胎；Tesla 車卡放在背包裡拆頭燈；AnyCar 修理置物槽、翻新引擎、修理加熱器；VehicleManager 車主拆輪胎。都照各 MOD 的結果完成，守衛沒有拒絕，沒有 `NOT installed` 與 `could not`（加熱器那案要 AnyCar 0.6.1 以上：0.6.0 在翻新之後修加熱器會被原版走位卡住，伺服器收不到完成，和本守衛無關） |

### 可退場條件

官方調整這些車輛動作的規則時重新評估：`check_vanilla_alignment.py` 的指紋（各動作 `complete`／`serverStart`／`serverStop` 的開頭、原版選單的條件、`Vehicles.lua` 的 test 與 `VehicleUtils.getItems`）轉 CHANGED 時，
用沒有本檔的 MOD 樹重跑 E2E `vehicle-actions-control`（`--define mode=control`）比對。

---

## MDFX_RaceCarRadio — 賽車收音機載入報錯、全修或多人裝機後不能操作、單人手裝後收不到廣播

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_RaceCarRadio.lua` |
| 影響版本 | Build 42.23.0 Stable 實測（`bda9fe80f6`，反編譯快照 `42.23.0-20261214`） |
| 端 | 單人、多人伺服器與客戶端 |
| 類型 | 車輛腳本缺少初始化函式、已安裝的物品缺車載裝置、多人零件更新漏同步裝置、單人安裝漏登記 |
| 狀態 | **現役**（`42.23.0-0.30.0` 起） |
| 官方回報 | 由 JavaPatch 另行處理，本項只記錄 Fixes 修正。 |
| 症狀 | 三款原版賽車生成或重載報 `no such function "Vehicles.Init.Radio"`。全車修復後有收音機卻不能開；多人正常裝機後可能要等車輛重載，駕駛與副駕才有操作選項。單人空車直接安裝後可操作，但車輛重載前收不到廣播。 |
| 根因 | `media/scripts/generated/vehicles/vehicle_car_racecar{12,34,58}.txt:5` 繼承 `CarRacecar`。`vehicle_car_racecar_template.txt:123,287-293` 先套用一般收音機模板，後來多指定 `init`。`template_radio.txt:45-46` 只有建立與更新。`media/lua/server/Vehicles/Vehicles.lua:343-345,421-435,681` 賽車建立時刻意不裝收音機，也沒有定義該 `init`。 |
| 觸發 | `BaseVehicle.java:877-878` → `VehicleParts.java:265-273,443-448`：有 `init` 才查找；`LuaManager.java:1492-1529` 找不到就記錯、回傳空值，不執行任何函式。 |
| 全車修復 | 維修選單的 `vehicle/repair`（`ISVehicleMechanics.lua:535-536`、`VehicleCommands.lua:261-264`）和 `/addvehicle`（`AddVehicleCommand.java:112`）都走 `BaseVehicle.java:9605-9609`。補回缺件時才另查一次 `init`（`VehiclePart.java:955-969,1011-1016`）；已有收音機就不會再查。 |
| 增量同步 | `VehiclePartItem.java:19-31,48-61` 只送物品與其中的裝置（`Radio.java:219-237`），`VehiclePart.setInventoryItem` 不會建立零件裝置。正常安裝由 `ISInstallVehiclePart.lua:84-99` 複製預設台、`Vehicles.lua:347-373` 套用設定，客戶端不跑這段。 |
| 單人接收 | `VehicleParts.java:416-427` 只在加入世界時登記已有裝置的零件，空車跳過。`ISInstallVehiclePart.lua:86-99` 手裝時先建裝置、成功才放入物品，並未登記。`ZomboidRadio.java:707-744,908-918` 按登記清單分派；符合頻率的車載裝置才會收到 `VehiclePart.java:800-813` 的文字。 |
| 修法 | `OnInitGlobalModData` 逐車核對，改掛 `MDFX_RaceCarRadio.init`。空車不裝；補回物品或讀到有物品缺裝置的舊車時，用 `createSignalDevice` 建立裝置與文字元件，複製預設台，呼叫原版更新（0 分鐘）設定車用屬性，範圍內的頻道用 `setChannelRaw`，不回送調台封包。由原版隨車保存，不加自訂欄位。 |
| 重新補裝 | `ISUninstallVehiclePart.lua:55-69` 會移除物品，卻保留裝置。三端只記住本次載入的賽車零件與物品編號。同一零件再次補回別件時，改從新收音機同步設定；讀到已裝好的車不重設。 |
| 首次裝機與換機 | 單人及伺服器只輪詢空槽到首次裝機，補上錯過 `VehicleParts.addToWorld` 的登記。單人不會把裝機失敗留下的裝置或直接塞入的裸物品當作成功安裝。多人客戶端 `OnTick` 收到新物品時更新裝置；同編號重送不洗頻道。零件替換、車輛卸載或換世界解除追蹤。不新增網路指令。 |

### 相容性

只查 `Base.RaceCar12`、`Base.RaceCar34`、`Base.RaceCar58`。若有 `Vehicles.Init.Radio`，或收音機的安裝完成、更新函式並非原版來源，就不安裝。共用的物品建立函式允許車輛模組包裝，因為這裡只更新已有收音機的零件（`Vehicles.lua:688-689,1153-1194`）。逐款確認只有一份原版宣告，Radio 的 `create`、`init`、`update` 和安裝完成回呼吻合，沒有 `use`、`checkEngine`、`checkOperate`。`VehicleScript.Load` 對同名零件整張替換 `lua` 表（`VehicleScript.java:909-966,1098-1119`），保留建立與更新兩鍵，只換初始化；讀回不符就嘗試還原三鍵，不重跑 `Loaded()`。

非除錯模式只能逐鍵查詢（`VehiclePart.java:448-449`）。若有 MOD 繞過車款宣告、只在共用模板或執行期另加引擎不讀的私有鍵，該鍵可能遺失；事件之後才新增的初始化函式也不會自動重新掛回。換 MOD 組合時檢查其 Lua 和車輛腳本裡的 `Vehicles.Init.Radio`、`CarRacecar` 模板覆寫與這三款車的重宣告，遇到自訂鍵先重驗。除錯模式熱重載車輛腳本不在保證範圍。

### 驗證與退場

- `lua scripts/test_race_car_radio.lua` 與 `--mutants`：官方退場、其他 MOD 已有回呼、六鍵、來源、讀回與還原、換世界、重複載入、補裝與拆裝、同一物品重送、舊裝置保留、頻段邊界及登記。
- 42.23.0 Stable 非除錯，單人及專用伺服器加一位客戶端，各用獨立世界對照原版與修正。三款賽車各生成一次、卸載原格後依存檔車號重認一次，三端各由 6/6 次報錯變為 0/6，普通車 `Base.CarNormal` 各為 0/2。四車 146 個零件的六鍵只有三個失效的 `init` 不同。賽車仍無預裝收音機，另測安裝完成與熄火開機耗電。預先提供回呼時各端 6/6 次照常執行；另給 12 號車 `use` 時保留它，只修另外兩款。
- 全車修復實測：單人和多人伺服器各自計算，三款賽車首次補裝報錯 3/3 → 0/3，同車再修都是 0/3，普通車都是 0/2。引擎耐久分別從 37、56 回到 100，重修保留同一件收音機。多人客戶端只在生成時報錯，修復指令本身兩組各 0/6。另以 `/addvehicle` 生成三款賽車，伺服器每車兩行（生成、補裝）、客戶端每車一行，修正後皆為零。外加同名回呼在伺服器首次補裝仍執行 3/3 次。
- 修正前基準：全車修復只補回物品。前座選單需要物品和裝置資料（`ISVehicleMenu.lua:151-156`）。
- 原版與只解除失效引用的舊修正：三車駕駛與副駕共 6 個座位，全車修復後及僅卸載再載入各 0/6 可用。換裝黑色收音機後，單人 6/6 可用；多人伺服器已有裝置，客戶端仍 0/6 可用。裝機後重載兩組各 6/6 可用。
- 補建裝置後實測（42.23.0）：單人、專用伺服器配一位客戶端各一輪，12、34、58 號車的駕駛與副駕由座位選單開啟收音機，開機、換台、關機，逐步核對伺服器。全車修復後及正常換裝後當場各 6/6 通過，普通車各 2/2。兩階段各向東移動 840 格再回來，核對同車、同物品、頻道及電源後再操作各 6/6 通過。12 號車開機調台後再次全修仍保留原物品、頻道與電源。
- 另開多人世界，三車均先正常安裝黑色收音機，尚未修復座位就核對兩端裝置各註冊一次、機型、音量、頻段、預設台與當前頻道一致，補座位與電池後不重載即操作 6/6 通過。單人另以三車存入有物品、無裝置的狀態，重載後保留原物品，前座操作 6/6 通過。這些是操作與狀態測試，並未驗聽廣播。
- 拆下後改用全車修復補裝，初測多人三車的頻道均與伺服器不同；修正後單人與多人各一輪，三車裝置均符合補回的物品，兩個前座各組 6/6 操作通過。依 12、34、58 號排序，補裝後單人頻道為 101.2、94.2、94.2 MHz，多人兩端同為 101.2、89.4、98.0 MHz，預設台頻率序列也相同。
- 與 `MinidoracatTeslaFor42` 並存：初版單人全修後 0/3 輛有裝置。允許物品建立函式被包裝後，單人與多人各重跑全車修復指令及座位操作各一場，均 3/3 輛有裝置，全修、換裝與各自重載後均 6/6 個前座通過；多人伺服器與客戶端都確認載入兩個模組。
- 單人實際接收：`race-radio-seat` 的 `mode=spreg` 用原版動作在空車裝機，只補電池和前座，不全修。乘員在面板開機換台，從 `ZomboidRadio.DistributeTransmission` 送有識別字的測試廣播（與電台相同的來源 0,0、訊號強度 -1）。只計目標零件的 `OnDeviceText` 文字完全相符且裝置顯示收訊；另驗錯頻與關機不收。修正前首次、拆機重裝各 0/6 個前座收到，重載才 6/6。修正後正常單人及與 Tesla 並存各一場，每場首次、拆下重裝、卸載再返回各 6/6，開機錯頻 0/18、關機 0/36 收到。未驗聽聲音或指定排程節目。
- 直接塞入收音機物品後由玩家拆下再安裝（`mode=spreg` 加 `bare=1`）：初版太早停止等待，首次裝回及再拆裝各 0/6，重載 6/6。現在須成功登記才停止，三階段各 6/6。加嚴版 447/447 通過。按 12、34、58 號，拆前定位後等待 1465、1466、1475 ms，回裝前定位後等待 1466、1471、1475 ms，這 6 次都尚未登記；刻意改成提早建裝置的突變版恰好這 6 項失敗。
- 退場：官方移除或補上三車的初始化回呼即不掛接。若補裝或增量更新已原生同步車載裝置，分別退掉相應處理。若原版手動裝機會登記，退掉相應的首次裝機追蹤；重測同頻、錯頻與關機，不以操作選單代替接收。更新後跑 `python scripts/check_vanilla_alignment.py`，重驗原版生成、修復、換裝、同車重載和前座操作；不能只看有沒有報錯。

---

## MDFX_VehicleRadioReception — 多人同車時，沒按開關的人可能漏收第一則廣播

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_VehicleRadioReception.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`），`42.23.0-0.30.0` 起，僅多人客戶端。看所乘車已裝有物品的 `Radio` 零件，不改三款賽車的初始化。 |
| 症狀 | 兩人同車，駕駛或乘客開機換台，另一人已看見正確頻率卻漏聽第一則。保持開機不動，後續又能收到。普通車也會發生。 |
| 根因 | `DeviceData.java:955-959,1091-1119`：本機送出操作前先重掃，收到他人的電源或頻率則只更新狀態。`GameClient.java:187,422-424` 的重掃間隔為 3010 ms。`VoiceManager.java:855-945` 只納入已開機的車台；`ZomboidRadio.java:615-623,696-703` 的多人接收看這份清單，不看單人的裝置登記。 |
| 修法 | `OnPlayerUpdate` 依本機玩家欄位記住上次已開機的裝置。初次看見、重開機、換機或上車時裝置已開啟，要求原版重掃一次。下車、拆機、關機清除記錄。`VoiceManagerData.java:81-87` 每則都讀目前頻率、電源及音量，不為換台輪詢重送。 |
| 原生同步 | `DeviceData.java:111-120,939-963,981-1088`：只在私有、無所屬物件的裝置上呼叫 `transmitPresets`。先執行原版重掃，會同步原有的 `SyncRadioData`，也使語音路由資料提早更新。因無所屬物件，後面的裝置封包走 `cancelPacket`，不把預設台寫回。操作者也會多一次原版清單更新；不包裝操作動作，不新增指令。 |
| 限制 | 不延後、不重播。先於開機同步或同一幀早於玩家更新就抵達的訊息仍可能漏收；仍依賴原版找得到車及其收訊判定。未處理車外收聽、其他收音機或語音通話。首次要求更新只記一次，並不代表實收；Lua 呼叫失敗會停用本項，保留原定時掃描。 |

### 驗證與退場

- 離線：`lua scripts/test_vehicle_radio_reception.lua --mutants`；對版：`python scripts/check_vanilla_alignment.py`。原版若收到電源即重掃，或多人廣播不再依賴這份清單，停用本項再跑下列雙人情境；無所屬裝置的取消流程若變動也必須停用重驗。
- 實機：`regress.py radio-duo`，專服和兩個獨立客戶端。12、34、58 號賽車手動裝機與全車修復各一場，普通車 `Base.CarNormal` 一場同車三輪。兩人同時在車上，駕駛、副駕各操作一次。主機發錯頻和同頻的識別文字；兩端核對座位、車、零件、原始預設台、`OnDeviceText` 文字與 `isReceivingSignal`。首則與保持原頻的下一則分開判，關機後再測一次。
- 修前：賽車四場，操作人 24/24、另一人 16/24 收到首則。僅保留 `mod.info` 的普通車三場，另一人 15/18。修正後同樣七場：兩人分別首則 42/42、下一則 42/42。按下開機到首則發訊 2945–3192 ms，非操作者看見開機到首則發訊 2082–2449 ms，看見換台到首則發訊 356–630 ms。開機錯頻 0/168、關機兩頻 0/168（兩客戶端各自計算），兩端每次開機各要求刷新一次，保持開機及關機不多刷。
- 加嚴的普通車回歸另以 `early=1` 在兩端看到開機後立即發 `power-`，非操作者記到開機至主機發訊須小於 800 ms。原三案不改時序。測試面板在沒有其他預設台時會按新增，早訊案也在有空位時走這一分支；只准追加該次儲存的頻率，其餘預設台須不變。
- 早訊實測（普通車，原版與修正各一場，兩個前座輪流開機共六次）：非操作者看到開機至主機發訊，原版 10–37 ms、收到 0/6；修正 23–55 ms、收到 6/6。操作者各 6/6。兩人分別經面板新增 98.4、98.6 MHz，兩端與主機相符。測試台的名稱與頻率都不可重複：原版 `RWMChannel.lua:88-108` 本機直接追加，主機 `DeviceData.java:1159-1178` 走 `DevicePresets.java:58-68`，同名或同頻會拒收。這是測試取名限制，不改玩家的預設台規則。

---

## MDFX_FishingReelSync — 多人伺服器上收線也釣不到捕食性魚

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_FishingReelSync.lua`、`server/Fixes/MDFX_FishingReelSyncServer.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`），`42.23.0-0.32.0` 起。只在多人作用：多人客戶端回報、多人伺服器採用；單人不掛任何東西。 |
| 症狀 | 多人伺服器上，咬鉤時就算正在收線，也釣不到北美狗魚、鱷雀鱔、藍鯰、平頭鯰（`Fishing.fishes` 裡 `setPredator(true)` 的四種）。單人正常。 |
| 根因 | 捕食性魚要 `self.isReel` 才進候選（`Fish.lua:98-102`），這個值是咬鉤時的「釣線張力 >= 0.1」（`Bobber.lua:132`，全原版唯一的呼叫點），多人時在伺服器上算。張力＝浮標距離減線長（`FishingRod.lua:198-209`）：伺服器的 `updateLine` 直接返回（`:114`），線長停在浮標落水時的距離（`:88`），浮標也不移動（`Bobber.lua:193-195`），所以張力一直約為 0。玩家端送給伺服器的釣魚封包只帶「開始遛魚」（`FishingAction.java:106-124`），不帶收線。 |
| 修法 | 玩家端包 `Fishing.Bobber.update`，在原版單人判咬鉤的同一個位置（線已縮短、浮標還沒移動）讀自己的釣線張力；是否 >= 0.1 變了就送一則 `MinidoracatFixes.fishingLine`（`n` 遞增序號、`taut` 繃緊與否），繃緊時每 2 秒續報一次。伺服器包 `Fishing.Fish.new`：原版判定沒在收線、而這位玩家最近 5 秒內的最後一次回報是繃緊，才把 `isReel` 改成 true，其餘參數原樣。 |
| 伺服器的紀錄 | 以 onlineID 為鍵、比對角色物件：重新登入、重生從「放鬆、序號 0」開始。`ClientCommand` 封包可靠但不保證先後（`PacketTypes.java:518`，reliability 2），只收比上一筆新的序號。繃緊從伺服器收到起只算 5 秒（用不受系統時鐘調整影響的 `GameTime.getServerTimeMills`）：客戶端送指令超過伺服器選項 `MaxPacketsPerSecond`（預設每秒 300）會直接丟掉、不報錯（`PacketTypes.java:739-748`），放鬆那則沒送到、或收竿後沒有浮標可回報時，都靠它回到放鬆。指令的 player 由寄件者的連線解析（`GameServer.java:2184`），別人改不到你的狀態。 |
| 和原版的差異 | 無新行為：和單人一樣看釣線有沒有繃緊（不是看收線鍵），沒繃緊照樣釣不到；等級、魚餌、水域、魚量與機率都由原版在伺服器上算。 |
| 限制 | 回報要經過網路：剛開始收或剛放鬆的那一瞬間咬鉤，伺服器可能還照前一個狀態判定（差一次單程延遲）；放鬆那則沒送到時，要等伺服器最後一次收到繃緊的 5 秒後才回到放鬆。改過的客戶端可以謊報繃緊，效果只到「每次咬鉤都有資格抽捕食性魚」（作者 2026-12-22 同意）。伺服器的 `Logs/*_cmd.txt` 每則回報多一行（每收一次線 2 行，連續收線每 2 秒再加 1 行）；不想要可在 ini 的 `ClientCommandFilter` 加 `-MinidoracatFixes.fishingLine`。 |
| 和其他釣魚 MOD | 不檢查 `Fishing.Fish.new` 是不是原版檔：Vanilla Fishing Fix 1.5.20（3780987954）與 Peixes BR Expansion 2.18（3784235810）都會包它，誰先包都有效。Vanilla Fishing Fix 的沙盒選項 `EnableFishSchools` 開著時，收線會驚走魚群（180 遊戲分鐘），這項修了也很難釣到，屬它自己的設計。 |

### 驗證與退場

- 離線：`lua scripts/test_fishing_reel_sync.lua [--mutants]`；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（`fixes-e2e` 的 `fishing-reel`，9950X3D，42.23.0，2026-12-22～23）：釣魚 10 級、力量 10 級，河邊，沙盒 `FishAbundance=5`；除「自然咬鉤」外都開釣魚作弊（約 2 秒咬鉤，選魚仍由原版抽）。餌 `Base.MinnowLure`；對照、自己開房和同裝釣魚 MOD 的兩輪用 `Base.BaitFish`。「判對」＝伺服器採用的收線判定和玩家端當下張力是否 >= 0.1 相同；收到岸的那條魚，伺服器背包裡也有。

| 輪 | 條件 | 收線：捕食性魚／竿數 | 不收線：捕食性魚／竿數 | 判對／咬鉤 | 回報 收到／送出 | 撿起 |
|---|---|---|---|---|---|---|
| 對照 `fxfr-ctl-1222a` | 多人，不含本修復 | 0／20 | — | 0／20 | — | — |
| `fxfr-mp-1222g` | 多人，拋 9 格 | 9／40；自然咬鉤 1／4 | 0／30 | 74／74 | 124／124 | 鱷雀鱔 17 公分 |
| `fxfr-far-1222g` | 多人，拋 13 格、客戶端 30 FPS：咬鉤時張力移動前 0.131–0.140、移動後 0.065–0.073 | 9／30 | 0／10 | 40／40 | 60／60 | 鱷雀鱔 37 公分 |
| `fxfr-br-1222g` | 多人，同裝 Peixes BR Expansion 2.18 | 26／40（含該 MOD 的捕食性魚） | 0／15 | 55／55 | 82／82 | 大海鰱 190 公分 |
| `fxfr-vff-1222g` | 多人，同裝 Vanilla Fishing Fix 1.5.20（關魚群與拋竿小遊戲） | 6／40（27 竿是垃圾） | 0／15 | 55／55 | 96／96 | 鱷雀鱔 21 公分 |
| `fxfr-ce-1222h` | 多人，拋 13 格，浮標一落水就一直收 | 2／30 | 0／5 | 35／35 | 99／99 | — |
| `fxfr-host-1222h` | 自己開房（Host），拋 9 格 | 7／20 | 0／15 | 35／35 | 48／48 | 鱷雀鱔 102 公分 |
| `fxfr-sp-1222g` | 單人，拋 13 格、30 FPS | 7／30 | 0／10 | 40／40 | 0／0 | 北美狗魚 92 公分 |

- 同裝以外、用 `Base.MinnowLure` 的多人收線合計 104 竿 21 條（20.2%），原版權重的期望值是 2／9.6＝20.8%。
- 沒測：兩位以上玩家同時釣魚、真實網路延遲與掉包（伺服器和客戶端在同一台機器）、手把。
- 退場：官方讓伺服器選魚時拿得到同一竿的實際繃緊狀態（`Bobber.lua:132`、`FishingRod.lua:114` 或 `FishingAction` 改了），或取消捕食性魚的收線限制（`Fish.lua:98-102`、`fishing_properties.lua` 的 `setPredator`）；停用後兩支檔案保留當 regression 保險。

### Log

- `[MinidoracatFixes] MDFX_FishingReelSync: a fish bit while player="<帳號>" was reeling in, but the server saw a slack line; …`——伺服器第一次改判時一行，每次開機一次。
- `… stopped reporting after an internal error (vanilla behaviour from here on): <錯誤>.`——玩家端讀釣線或送出時出錯，這次連線不再回報，伺服器最後一次收到繃緊的 5 秒後回到原版判定。
- `… could not look up the player's line (<錯誤>); …`——伺服器端查詢出錯，那次咬鉤照原版判定；每次開機一行。
- `… NOT installed: vanilla … shape changed …`——兩端各自檢查，要回頭對版。

---

## MDFX_LiteratureCooldown — 多人伺服器重讀剛讀過的書刊，照樣降低無聊、不快樂與壓力

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_LiteratureCooldown.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`），`42.23.0-0.33.0` 起。只在多人伺服器作用（`isServer()`）；單人與多人客戶端不掛。伺服器更新並重啟後生效，玩家照平常連線（Workshop 自動下載新版）。 |
| 症狀 | 沙盒選項 `LiteratureCooldown`（介面名稱「文學作品冷卻天數」，1–365；原版預設組：末日 45、爆發 30、復興與絕滅 90）在多人遊戲沒有作用：同一本小說、雜誌、漫畫可以一直重讀，每次都有完整的情緒效果。單人正常。 |
| 根因 | 讀過沒有只在 `ISReadABook:perform` 查，結果寫在動作表的 `self.isLiteratureRead`（`ISReadABook.lua:203-207`）；`complete` 看到它成立才不給效果（`:342`）。單人同一個動作先跑 `perform` 再跑 `complete`（`IsoGameCharacter.java:9206-9210`）；多人伺服器自己另建一個動作，只跑 `complete`（`NetTimedAction.java:132-136`），那個值一直是 nil。伺服器有自己的閱讀紀錄（`complete` 的 `:357-359` 會寫，隨角色存檔），只是給效果前沒有查。 |
| 修法 | 包 `ISReadABook.complete`：`self.isLiteratureRead` 是 nil、物品有書名（`literatureTitle`）、伺服器的紀錄說這個書名還在冷卻內（`isLiteratureRead`，`IsoGameCharacter.java:15115-15124`）時，先設成 true，再原樣呼叫原函式。值已經是 true 或 false（其他 MOD 先決定了）時不動。 |
| 和原版的差異 | 多人遊戲在冷卻天數內重讀同一個書名，不再降低無聊、不快樂與壓力，和單人相同（作者 2026-12-23 同意）。第一次讀、過了冷卻再讀、圖紙與剪報的配方（`:353-355`）、技能書的經驗加成（`:337-340`）、報紙與傳單的內容和地圖標示（`:361-367`）都照原版。 |
| 怎麼算同一本 | 看原版生成物品時寫進 `literatureTitle` 的識別名（`ItemCodeOnCreate.java`）：小說是書名，所以另一本同名的也算；雜誌含刊名與年月，漫畫含期數；商品目錄與角色扮演遊戲手冊是種類加名稱；照片每張各自不同；配方雜誌是自己的物品類型（`:407-409`），不同的配方雜誌不會互相擋。報紙與傳單也有識別名（`RecipeCodeHelper.java:53-64`），但原版沒給它們情緒效果，所以看不出差別，只可能是伺服器診斷那一行的來源。圖紙、剪報、縫紉圖案、填字遊戲、技能書沒有識別名，不受影響。 |
| 限制 | 裝本修復前讀過的也算在內，日期照原版當時記的。冷卻內重讀不會把冷卻往後延（原版 `addReadLiterature` 還在冷卻內就不改日期，`:15127-15133`）。配方雜誌的配方和情緒效果在同一個函式裡給（`:4905-4921`），冷卻內重讀整個跳過：第一次讀已經學到的不受影響；若之後別的 MOD 又替那本加了新配方，要等冷卻過了再讀才學得到。MOD 物品若同時有識別名又設成讀完就消耗，冷卻內重讀不消耗。這兩點和單人相同。 |
| 和其他 MOD | 讀碼（2026-12-23，本機訂閱的 730 個 Workshop 項目全文搜尋）：包同一個 `complete` 的只有 Minidoracat Quests（看回傳值，冷卻內重讀照樣算讀完一本）與 PSR（呼叫原函式後再做自己的事），兩者都不受影響；Reading Reworked（3780124271）、M13 Reading Tweaks（2776874515）、SRJ Fix（2915412610）不動 `complete`。實機只測了和 Minidoracat Quests 同裝。 |

### 驗證與退場

- 離線：`lua scripts/test_literature_cooldown.lua [--mutants]`（載入原版 `ISReadABook.lua` 本身）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，2026-12-23）：專用伺服器修正組、不含本修復的對照組、單人各 1 輪。冷卻 90 天；每次讀之前把無聊與不快樂設成 80、壓力設成 0.8，在伺服器（單人是本機）量結算前後的差。多人兩組各跑三個場次：建角後讀 11 種物品、客戶端重新登入、伺服器重啟。

  | 讀法 | 修正組 | 對照組 | 單人 |
  |------|--------|--------|------|
  | 第一次讀小說（無聊／不快樂／壓力） | −50／−40／−0.40 | −50／−40／−0.40 | −50／−40／−0.40 |
  | 第一次讀雜誌、漫畫、配方雜誌 `Base.SmithingMag1` | −20／0／−0.15、−30／−20／−0.20、−20／0／−0.15 | 同左 | 同左 |
  | 冷卻內重讀 | 11 次都是 0 | 11 次都和第一次一樣 | 11 次都是 0 |
  | 其中重新登入後、伺服器重啟後各 1 次 | 0 | −50／−40／−0.40 | 沒測 |
  | 過 90 天再讀小說 | −50／−40／−0.40，當天再讀 0 | 兩次都是 −50／−40／−0.40 | −50／−40／−0.40，當天再讀 0 |
  | 配方雜誌教的配方數 | 第一次 0→17，重讀不變 | 同左 | 同左 |
  | 圖紙、剪報、縫紉圖案的配方 | 第一次各 +1，重讀不變 | 同左 | 同左 |

  報紙與傳單各讀 2 次，三組都沒有情緒變化；技能書讀 3 次，讀完的經驗加成三組都是 3.00。值先被設成 false 時照給、先被設成 true 時照原版不給（修正組與對照組相同）。診斷行在修正組伺服器每次開機恰好 1 行。和 Minidoracat Quests 同裝 1 輪：第一次讀完一本，任務計數 +1。
- 沒測：42.20～42.22、和其他閱讀類 MOD 同裝、真實網路延遲。
- 退場：官方讓伺服器的 `ISReadABook:complete` 自己查閱讀紀錄，或把 `perform` 查到的結果帶到伺服器；停用後檔案保留當 regression 保險。

### Log

- `[MinidoracatFixes] MDFX_LiteratureCooldown: <物品類型> was read again within the sandbox cooldown (LiteratureCooldown); no mood effect this time, as in singleplayer. …`——伺服器第一次擋下重讀的效果時一行，每次開機一次。
- `… could not check the player's reading record; vanilla behavior kept: <錯誤>. …`——查紀錄出錯，那次照原版給效果；每次開機一行。
- `… NOT installed: vanilla … shape changed …`——要回頭對版。

---

## MDFX_TrailerAnimalWaterGuard — 車尾在水上時不能從拖車卸下動物，動物留在車上

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_TrailerAnimalWaterGuard.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`），`42.23.0-0.35.0` 起。單人、多人伺服器與多人客戶端都載入。多人遊戲在伺服器更新並重新啟動後生效；玩家也更新的話，一開始動作就會擋下。 |
| 症狀 | 水上放不了動物，載動物的拖車車尾出口在水上時，沒辦法把動物正常卸下。 |
| 根因 | 卸下和抓到手上都是同一個動作 `ISRemoveAnimalFromTrailer`。它的 `isValid`（`ISRemoveAnimalFromTrailer.lua:5-7`）、`complete`（`:31-32`）和引擎的 `removeAnimalFromTrailer`（`BaseVehicle.java:10772-10806`）都沒有先看車尾出口那一格放不放得了動物。 |
| 修法 | 包這個動作的兩支函式，在動物離開拖車之前先看出口那一格；是水就不做。`isValid`（玩家端與單人，動作開始前與進行中每幀）回 false，頭上顯示一次原因；`complete`（伺服器與單人）回 false、不呼叫原函式。伺服器不跑 Lua 的 `isValid`（`NetTimedAction.java:117-120`），所以要自己再看一次；回 false 走原版的拒絕（`ActionManager.java:73-102`），玩家端取消動作，原因由原版的 `HaloTextHelper` 送給那位玩家（`HaloTextHelper.java:151-170`）。 |
| 怎麼算出口那一格 | `getSquareForArea("AnimalEntry")`（`BaseVehicle.java:11671-11676`），取整與高度的算法和引擎放動物時相同；是不是水用引擎放動物時自己用的 `isWaterSquare()`（`IsoAnimal.java:295-297`）。那一格沒載入時引擎不當成水，這裡也照原版。 |
| 和原版的差異 | 只有出口那一格是水時不同：不能卸也不能抓，動物留在車上，頭上顯示「門被擋住了. (水)」（用原版各語言都有的兩句字組成）。把車移到車尾在陸地上的地方就能照常卸。貼牆、圍欄裡能不能卸都照原版。 |
| 限制 | 只有伺服器擋下時（玩家沒更新，或兩端算出的出口剛好不同格），玩家看到的原因是伺服器的語言。出口旁邊完全沒有站得住的地方時，原版在動作開始前就停了（`ISVehicleMenu.lua:858-863` 走不到旁邊就不排動作），那時也不會顯示原因。伺服器在同一輪更新擋下兩位玩家時，原版會合併相同的提示，可能只有一位看到；動物一樣都留在車上。 |
| 和其他 MOD | 讀碼（2026-12-23，本機訂閱的 730 個 Workshop 項目全文搜尋）：沒有第三方 MOD 直接呼叫 `removeAnimalFromTrailer`。VehicleManager（3813972279）包同一個 `complete` 做權限檢查，和本修復疊在一起互不影響。KI5 的拖車、ATA Petyarbuilt、rSemiTruck、OT_B42TrailerFix 的動物拖車也用 `AnimalEntry` 這個區名，一樣適用。實機只測了原版的牲畜拖車。 |

### 驗證與退場

- 離線：`lua scripts/test_trailer_animal_water_guard.lua [--mutants]`（載入原版 `ISRemoveAnimalFromTrailer.lua` 本身）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，2026-12-23，原版牲畜拖車載 5 頭：牛、羊 2 頭、雞、死雞）：專用伺服器 `fx508-fix-mp-1223e`、伺服器掛 JavaPatch `fx508-fix-jp-1223e`、單人 `fx508-fix-sp-1223e`，各 67 項全過。
    - 車尾在水上：右鍵選單卸下、動物面板卸下、抓到手上、卸下死掉的都擋下，每次顯示一次原因，兩端車內都還是 5 頭。跳過玩家端檢查的 4 次由伺服器擋下，原因也送到玩家頭上。人離出口旁 5 格時按卸下，走過去後顯示原因。
    - 用皮卡把同一台拖車拖 9.94～10.00 格到陸地：伺服器上四種都正常離開車子，品種、年齡、名字不變。
    - 陸地對照（`fx508-{ctl,fix}-{sp,mp}land-1223c`）：空地、車尾和出口之間有牆、出口背後是牆、出口在圍欄裡，各做卸下與抓取，共 8 次；單人和多人都比過有無本修復，結果相同。
- 沒測：真實網路延遲、兩位玩家同時在場、其他 MOD 的拖車、42.20～42.22。
- 退場：官方在卸下之前自己檢查出口那一格，或水上改成放得了動物；停用後檔案保留當 regression 保險。

### Log

- `[MinidoracatFixes] MDFX_TrailerAnimalWaterGuard: the square behind <車種> at x,y,z is water; the animal stays in the trailer. …`——第一次擋下時一行，玩家端與伺服器各自每次開機一次。
- `… could not check the square behind the trailer; vanilla behavior kept: <錯誤>. …`——看出口時出錯，那次照原版做；每次開機一行。
- `… NOT installed: vanilla ISRemoveAnimalFromTrailer shape changed …`——要回頭對版。

---

## MDFX_WreckAreas — 撞毀的郵務車拆不動：選「車輛資訊」走不過去，貨廂也打不開

| 項目 | 內容 |
|------|------|
| 狀態 | 未發布 |
| 檔案 | `shared/Fixes/MDFX_WreckAreas.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。單人、多人伺服器與玩家端都要有：走路看玩家端，拆裝與貨廂看伺服器。 |
| 症狀 | 四種撞毀的郵務車（`StepVanMailSmashedFront`、`…Rear`、`…Left`、`…Right`）選「車輛資訊」，角色不動，視窗沒開，沒有任何提示。貨廂也打不開。 |
| 根因 | 這四種（`burntAndSmashedVehicles/vehicle_stepvan_smashed.txt:128-221`）只套 `StepVanMail` 模板，自己只寫了油箱的位置。模板有引擎蓋、輪胎、電池、座椅、車門、貨廂，卻沒有任何位置；位置寫在完好的那台自己身上（`vehicle_stepvan_mail.txt:47-82`）。缺 `Engine`、`TruckBed`、左右前座、四個輪胎共八個，用到它們的零件有 33 個。 |
| 觸發 | `ISVehicleMenu.onMechanic`（`ISVehicleMenu.lua:962-1006`）先走到引擎蓋的位置，再開引擎蓋、開視窗。找不到位置時引擎當作走不到（`PathFindBehavior2.java:546-559`），佇列清掉。拆下零件走的是同一種走法（`ISVehiclePartMenu.lua:201-232`）。貨廂要人站在它的位置裡（`Vehicles.lua:24-34`）。 |
| 修法 | `OnInitGlobalModData`（所有車輛腳本載完、套用倍率之後）用引擎的 `VehicleScript:copyAreasFrom` 把缺的位置從完好的 `Base.StepVanMail` 抄過來，兩台倍率相同、缺的每一個完好的那台都有，才開始抄；有一項不符，那一台整台不動。已經有的不動。不呼叫 `Loaded()`，不寫存檔；位置是每次用到才查共用的腳本（`BaseVehicle.java:8404-8408`），地圖上已經有的車也有效。 |
| 和原版的差異 | 車輛資訊視窗開得起來，零件拆得下來，貨廂打得開（內容照原版 `VehicleDistributions.lua:11882-11885` 的物資表）。車門旁也有位置了：站在車門旁按互動鍵，車會先接走這一下，殘骸沒有座位所以沒事發生；近戰打到那一側會算在車門、車窗上，車窗可以敲。 |
| 其他殘骸 | 原版 64 種撞毀的車，另外 60 種都有引擎、輪胎與貨廂的位置，只缺座位旁的（28 種缺兩個、32 種缺四個），本補丁不動。 |
| 和其他 MOD | 補的是記憶體裡的腳本，不加同名腳本檔，不會蓋掉改車 MOD 的數值。別的 MOD 已經替殘骸寫了位置就用它的；改過完好的郵務車時抄到的是改過的。 |

### 驗證與退場

- 離線：`lua scripts/test_wreck_areas.lua [--mutants]`（位置與倍率從本機原版腳本讀，32 項、24 個突變）；對版：`python scripts/check_vanilla_alignment.py`。
- 退場：官方替四種郵務車殘骸補上位置。補了之後沒有東西可抄，本修復自動不做事。

### Log

- `[MinidoracatFixes] MDFX_WreckAreas: added the missing part positions to 4 wrecked mail van scripts. …`——正常，每次開遊戲一行。
- `[MinidoracatFixes] MDFX_WreckAreas NOT installed on …`——少了車、少了位置或倍率不同（官方改版，或 MOD 換掉了這幾台），那一台照原版；完好的郵務車不見時只印它一行，四台都照原版。

---

## MDFX_FixPartContent — 修 MOD 車的油罐、水罐時做到一半出錯，材料用掉了卻像沒修

| 項目 | 內容 |
|------|------|
| 狀態 | 未發布 |
| 檔案 | `server/Fixes/MDFX_FixPartContent.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。單人與多人伺服器；多人玩家端不做事。 |
| 症狀 | 在車輛資訊視窗修理裝液體的零件（油罐、水罐），鐵片與噴燈用掉了，多人遊戲裡玩家看到的車況沒變。伺服器（單人是自己）每修一次多一筆錯誤。 |
| 根因 | `ISFixVehiclePartAction:complete`（`shared/Vehicles/TimedActions/ISFixVehiclePartAction.lua:45-58`）先修物品、扣材料、寫入車況，再把內容量寫一次（不超過物品的額定容量）。這一行（`:52`）把 `self.vehiclePart` 寫成沒有定義的 `part`，拋錯；後面的性能更新、送給玩家、回報成功（`:54-57`）都沒做。多人遊戲的動作被當成失敗，後面排著的跟著取消。 |
| 誰遇得到 | 要同時是「裝液體的零件」「可以在車上修」「有修理配方」。原版的車沒有這種零件，遇得到的是 MOD 車，例如 W900 的油罐、水罐拖車，M967 油罐拖車。特斯拉電池由 `MinidoracatTeslaFor42` 自己處理，不經過這一段。 |
| 修法 | 包 `complete`（`MDFX_Guard.wrap`，`solo`）。只在零件裝液體時，讓原函式執行期間讀得到全域的 `part`（＝正在修的零件），做完放回原來的值。原函式只跑一次；它丟出別的錯，放回之後原樣再丟。 |
| 為什麼用全域變數 | 原版那一行讀的就是全域。只換原版函式的環境（`setfenv`）比較乾淨，但別的 MOD 先包了 `complete` 時（例：VehicleManager、Quest、Tesla），換到的是他的函式，原版那支照樣出錯。 |
| 和原版的差異 | 修多少、用多少材料都由原函式算，內容量不變。只是原本停在半路的動作現在做完。依 `complete` 回傳值記錄的 MOD（例：Quest 的修理任務）會開始計到這種零件。 |

### 驗證與退場

- 離線：`lua scripts/test_fix_part_content.lua [--mutants]`（載入原版動作本身，23 項、13 個突變）；對版：`python scripts/check_vanilla_alignment.py`。
- 退場：官方把 `:52` 的 `part` 改成 `self.vehiclePart`。改了之後多放的變數沒有人讀，不影響結果。

### Log

- `[MinidoracatFixes] fixPartContent NOT installed: vanilla ISFixVehiclePartAction shape changed; …`——官方或別的 MOD 拿掉了這個動作，要回頭對版。

---

## MDFX_RecipeClipping — 多人遊戲裡語言和伺服器不同的玩家，讀食譜剪報學不會配方

| 項目 | 內容 |
|------|------|
| 檔案 | `server/Fixes/MDFX_RecipeClipping.lua`、`server/Fixes/MDFX_RecipeClippingNames.lua`（名稱表，由 `scripts/gen_recipe_clipping_names.py` 產生） |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`），`42.23.0-0.36.0` 起。只在多人伺服器作用；玩家端沒有東西，沒裝本 MOD 的玩家也一樣受惠。伺服器更新並重新啟動後生效。單人不受影響（兩邊本來就是同一種語言）。 |
| 症狀 | 多人遊戲裡，自己的遊戲語言和伺服器不同時，讀完「烹飪食譜剪輯」（`Base.RecipeClipping`）還是不會做上面的菜。語言相同的玩家正常；其他書刊、雜誌與圖紙也正常。 |
| 根因 | 剪報生成時存進去的是伺服器語言的配方「名稱」，不是配方代號（`ItemCodeOnCreate.java:352-358`）。讀完後這個名稱原樣進玩家的已知配方；會不會做，是拿代號或「自己語言的名稱」去比（`IsoGameCharacter.java:11734-11742`），語言不同就對不上。其他讀物存的是代號。 |
| 修法 | 兩個時機，都是伺服器讓角色多學一次配方代號，有新學到的才把已知配方送給本人：<br>1. 讀完時：由 `MDFX_LiteratureCooldown` 已經包住的 `ISReadABook.complete` 呼叫，不另外包一層；原版跑完而且成功才教，其他 MOD 擋下這次閱讀時不教。<br>2. 玩家進到世界後補一次（5 秒內；坐在車上登入的，下車後或約 1 分鐘）：原版記錄讀過剪報的角色，已知配方裡有剪報留下的名稱就補上代號，以前讀過的不用重讀。已經有代號就不動、也不再送。 |
| 名稱怎麼對到代號 | 伺服器目前語言的名稱（含翻譯 MOD 改過的）加上原版各語言的名稱，合在一起查。同一個名稱對到兩個以上的配方就不補，免得教錯。 |
| 和原版的差異 | 只有會用到剪報的 20 種配方、而且原本對不上時才多學一個代號。剪報上印的字、已知配方裡原有的名稱、讀書的時間與情緒效果都不動。重讀冷卻、讀到一半中斷時照原版不學。伺服器不知道玩家用什麼語言，所以語言相同的玩家也會多一個代號：能做的東西一樣，只有教同樣配方的雜誌，在物品欄、提示與書刊圖鑑會顯示為已讀（`ISInventoryPane.lua:2618`、`Literature.java:160`、`ISLiteratureUI.lua:101` 看的是代號；那本雜誌教的他確實都會了，和職業一開始就會的配方一樣，讀它的情緒效果不變）。 |
| 限制 | 同名、所以補不到的：德文與捷克文的蛋糕麵糊（`MakeCakeBatter`）與餡餅麵糰（`MakePieDough`）、加泰隆尼亞文的軟餅（`MakeBiscuits`）與脆餅曲奇（`MakeShortbreadCookieDough`）、西班牙文的蛋糕麵糊和阿根廷西班牙文的餡餅麵糰（兩者是同一句）。伺服器是這些語言時，那幾種剪報照原版（同語言的玩家仍然會做）。別的 MOD 加進剪報的配方不在名稱表裡，也照原版。伺服器換過語言時，舊語言的名稱只認得原版翻譯，翻譯 MOD 改過的認不出來。 |
| 和其他 MOD | `ISReadABook.complete` 的相容性同 `MDFX_LiteratureCooldown`。Minidoracat 翻譯包在玩家端有同一批名稱的對照（中文、英文），只影響畫面；兩者同時裝不會重複。 |

### 驗證與退場

- 離線：`lua scripts/test_recipe_clipping.lua [--mutants]`（載入原版 `ISReadABook.lua` 本身，名稱表 440 個名稱逐個查）；名稱表：`python scripts/gen_recipe_clipping_names.py --check`；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，2026-12-24，專用伺服器＋兩個玩家，一人法文、一人和伺服器同語言，各 1 輪；`fixes-e2e` 的 `recipe-clipping`）：

  | 條件 | 法文玩家 | 同語言玩家 |
  |---|---|---|
  | 英文伺服器，沒有本修復，讀 4 張（披薩、壽司、麵包麵糰、酪梨醬；同語言玩家讀前 3 張） | 4 張都不會做；製作視窗的酪梨醬寫「還沒學會」、按鈕不能按 | 3 張都會做 |
  | 裝上本修復、伺服器重開，不重讀 | 4 種都會做，伺服器補了 4 個代號、沒有重複 | 能做的不變，伺服器補了 3 個代號 |
  | 再讀 1 張新的（蛋糕麵糊；同語言玩家另讀酪梨醬） | 讀完當場會做，酪梨醬實際做出 5 份 | 一樣，做出 5 份 |
  | 只重新登入 | 都還會做；伺服器上的已知配方 10 筆，前後不變 | 同左 |
  | 德文伺服器，讀 4 張，其中蛋糕麵糊和餡餅麵糰同名 | 披薩、壽司、酪梨醬當場會做；蛋糕麵糊沒有補、照原版不會做 | 4 張都會做；同名的那張沒有多出代號 |

  單人（遊戲語言法文，1 輪）：讀完就會做，已知配方裡只有原版記的名稱，沒有多出代號。沒有實機測的：坐在車上登入、分割畫面的第二位玩家、其他語言。
- **遊戲更新後要重跑名稱表的 `--check`**：不同就不帶參數重新產生，再跑一次離線測試；同名的組合變了要改上面「限制」。
- 退場：官方讓剪報存配方代號，或判斷會不會做時不看語言。退場前要先確認舊剪報與舊角色身上留著的名稱官方也處理了。

### Log

- `[MinidoracatFixes] MDFX_RecipeClipping: taught <代號> by its recipe id because the clipping only stores the server-language name. …`——第一次在讀完時補上代號，每次開機一行。
- `… added <數量> recipe(s) a returning character had read from clippings but could not use. …`——第一次替上線的角色補上，每次開機一行。
- `… two or more recipes share the name on a clipping; left as is. …`、`… a clipping names a recipe that is not in the vanilla name list; left as is. …`——同名或不認得，照原版。
- `… could not read a clipping`／`could not check a character's known recipes`／`could not look at who is online; vanilla behavior kept: <錯誤>. …`——出錯，那次照原版；每次開機各一行。
- `… NOT installed: engine API shape changed …`——要回頭對版。

---

## MDFX_NotebookLock — 多人遊戲鎖上的筆記本，離開自己手上就沒鎖了

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_NotebookLock.lua`、`server/Fixes/MDFX_NotebookLockServer.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`），`42.23.0-0.36.0` 起。只在多人作用，伺服器和要上鎖的玩家都要更新；伺服器更新後要重新啟動。沒裝的玩家照原版：自己上的鎖不會存，別人存好的鎖照樣有效。單人原本就正常，不受影響。 |
| 症狀 | 多人遊戲在書寫視窗按鎖頭鎖上的筆記本，放進箱子、交給別人或重新登入後就沒鎖了，任何人都能改。另外，按了鎖頭再按「取消」，鎖頭照樣改變。 |
| 根因 | 鎖頭按鈕只改玩家自己那份物品（`ISUIWriteJournal.lua:196`、`:207`），關視窗時送給伺服器的物品同步沒有帶鎖定狀態（`ISWriteSomething.lua:65`，`SyncItemFieldsPacket.java`）。伺服器那份一直是沒鎖的，存檔、搬移、給別人看都用伺服器那份。按下鎖頭當場就改了物品，「取消」沒有還原。 |
| 修法 | 玩家端包 `ISUIWriteJournal` 的 `onClick`、`destroy`：視窗因為按「確認」而關閉、而且鎖定狀態和開窗時不同，才送一則指令給伺服器；因為別的原因關閉（「取消」、關視窗、走開），把自己那份還原成開窗時的樣子。伺服器收到後從那位玩家身上找出物品，確認是可以書寫的本子，再改自己那份；之後的存檔與搬移原版本來就會帶著（`Literature.java`）。指令不保證照順序到，所以帶序號，晚到的舊指令略過。<br>另外接住原版的一個錯：唯讀的本子沒有鎖頭按鈕，用手把打開時原版會去讀它而出錯（`ISUIWriteJournal.lua:125-127`）；鎖會留著之後更常遇到，所以有裝的玩家一起修（多人遊戲）。 |
| 誰能改鎖 | 鎖主由伺服器決定，一律是動手的那個帳號。已經鎖上的，只有鎖主本人和有編輯物品權限（`Capability.EditItem`）的管理員能改；不符的伺服器不做。 |
| 和原版的差異 | 多人遊戲的鎖頭要按「確認」才算數，按「取消」會還原。空白證件那類一寫就鎖死的物品（`ItemTag.LOCK_ON_WRITE`）不處理，照原版。 |
| 限制 | 只補鎖定狀態。筆記本的內容仍由玩家的遊戲送出、伺服器照收，改過的遊戲還是可能改到別人鎖上的內容，所以鎖頭防得了一般玩家，防不了外掛。本修復之前鎖過的本子，伺服器那份本來就沒鎖，要再鎖一次。原版的書寫視窗裡，管理員打開別人鎖上的本子也是唯讀，按不到鎖頭。沒裝本 MOD 的玩家用手把打開別人鎖上的本子，會遇到上面那個原版的錯（沒帶筆打開寫過字的本子也一樣）。連線掉包時，按「確認」後馬上把本子放下，鎖定指令可能晚於搬移才到，那次不算；原版存文字的同步也是同一種限制（`SyncItemFieldsPacket.java:626-628`）。 |
| 和其他 MOD | 讀碼（2026-12-24，本機訂閱的 Workshop 項目）：CleanUI（3437629766）只取代右鍵選單的檔案，仍然開原版的書寫視窗；ToeTags（2866203459）自己在玩家端設鎖主，不經過這個視窗。兩者都沒有實機測過。 |

### 驗證與退場

- 離線：`lua scripts/test_notebook_lock.lua [--mutants]`（載入原版 `ISUIWriteJournal.lua` 本身）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，2026-12-24，專用伺服器＋兩個玩家，A 是管理員、B 是一般玩家，各條件 1 輪；`fixes-e2e` 的 `notebook-lock`）：

  | 動作 | 沒有本修復 | 裝上本修復 |
  |---|---|---|
  | B 上鎖後按「取消」、關視窗、走開 | 測了「取消」：自己那份仍是鎖上 | 三種都還原成沒鎖，伺服器也沒鎖 |
  | B 上鎖後按「確認」 | 伺服器那份沒有鎖 | 伺服器記下 B 是鎖主 |
  | B 把鎖上的本子給 A | A 的選單是「書寫」，把 KEEPOUT 改成了 KEEPOUTHELLO | A 的選單只有「閱讀」，沒有鎖頭按鈕；用手把打開也不出錯 |
  | A 上鎖後給 B | B 的選單是「書寫」 | B 的選單只有「閱讀」 |
  | 重新登入、伺服器重開 | 沒測 | 兩人的鎖都還在；重開後本人都解得了鎖 |
  | B 直接送指令：解或改 A 的鎖、指定不在身上的本子、參數或編號不對、鎖空白證件 | 沒有這個指令 | 6 種都沒有改到，伺服器各算 1 次拒絕 |
  | A（管理員）直接送指令解開 B 的鎖 | 沒有這個指令 | 解得開 |

  伺服器和 A 有裝、只有 B 沒裝（1 輪）：B 自己上的鎖照原版不會存、A 照樣能改；A 鎖上的本子，B 只能讀；兩人的紀錄裡沒有新的錯誤。單人（1 輪）：「取消」與「確認」都和原版相同，沒有送出指令。沒有實機測的：開著書寫視窗時斷線、分割畫面的第二位玩家。
- 退場：官方讓物品同步帶上鎖定狀態，並由伺服器確認鎖主。

### Log

- `[MinidoracatFixes] MDFX_NotebookLock: stored a notebook lock change on the server …`——伺服器第一次存下鎖定狀態，每次開機一行。
- `… MDFX_NotebookLock refused a notebook lock change (<原因>): <玩家> …`——不符條件、沒有照做；每個連線最多 5 行。
- `… NOT installed: vanilla journal window shape changed …`（玩家端）、`… NOT installed: engine API shape changed …`（伺服器）——要回頭對版。
- `… hit an internal error; a lock change on this client may not be kept: <錯誤>. …`——玩家端出錯，那次的鎖定狀態可能沒存到；每次開啟遊戲一行。

---

## MDFX_RadioPreset — 多人遊戲對講機沒拿在手上時改的頻道，重新登入後變回原樣

| 項目 | 內容 |
|------|------|
| 官方回報 | [#104437](https://theindiestone.com/forums/topic/104437-x/)（2026-12-28 開串） |
| 檔案 | `client/Fixes/MDFX_RadioPreset.lua`、`server/Fixes/MDFX_RadioPresetServer.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。只在多人作用，伺服器和要改頻道的玩家都要更新；伺服器更新後要重新啟動。只有一邊有裝時和原版相同。單人只有一份資料，原本就正常。 |
| 症狀 | 多人遊戲裡，對講機掛在腰帶、背帶上，或收音機背在背上時，在「裝置選項」新增、編輯、刪除的頻道，重新登入後全部變回原樣。拿在手上改的會留著，但刪掉一個頻道後，最後一個會變成兩個；新增一個和現有頻道同名（或同頻率）的，重新登入後不見。議題 [#8](https://github.com/Minidoracat/MinidoracatFixesFor42/issues/8)。 |
| 根因 | 頻道清單由玩家端改自己那份，再用 `transmitPresets` 送給伺服器（`RWMChannel.lua:102`、`:160`）。收音機不在手上時，玩家端送的是「不在手上」加物品編號（`DeviceData.java:1018-1019`），伺服器的 `receiveRadioDeviceDataState` 卻只處理主手與副手（`GameServer.java:3679-3694`），其他的收下就丟掉；玩家端自己收這種封包時反而有處理（`GameClient.java:2171-2177`）。伺服器那份一直是舊的，存檔、搬移、裝到車上都用伺服器那份。<br>拿在手上的有存，但伺服器照順序逐筆改寫、不會變短（`DeviceData.java:1154-1174`），所以刪除後尾巴多一筆；多出來的一筆用 `addPreset` 加，同名或同頻率的會被丟掉（`DevicePresets.java:58-68`）。 |
| 修法 | 玩家端包 `RWMChannel` 的 `onChildSave`、`doDeletePresetButton`：原版做完後，把玩家看到的整份清單用一則指令送給伺服器（拿在手上的也送）。伺服器從那位玩家身上（含袋子裡）找出那台收音機，檢查後清掉自己那份、照收到的重建。指令不保證照順序到（`PacketTypes.java:518`，reliability 2），所以帶序號，晚到的舊清單略過。 |
| 伺服器的檢查 | 收音機在寄件者身上；不是電視、不是不能調頻的（`RWMChannel.lua:211`）；筆數不超過那台的上限（`:135`，原版 10 個）；頻率是整數、在那台的範圍內（`:138`、`:149` 的滑桿；下限照原版的換算，自製收音機的下限不是整數 MHz 時，滑桿拉到最低存下的可能比下限少 1）；名稱不超過 128 字。有一項不符，整份不收、不改；新的清單全部建好才換掉舊的。名稱過長的，玩家端先擋下、不送。 |
| 和原版的差異 | 拿在手上刪除頻道後不再多出一筆；同名或同頻率的頻道，伺服器也留著（單人原本就是這樣）。 |
| 限制 | 只處理玩家身上的收音機；放在地上和裝在車上的走原版自己的封包，刪除後同樣不會變短，不在本修復範圍。掛在身上時轉到哪個頻道、音量、開關，原版伺服器一樣不收，沒有處理。名稱超過 128 字的整份不收（原版沒有上限；128 和 MinidoracatEconomy 收收音機時的上限相同）。別的 MOD 加了頻率在 88～108 MHz 以外的電台時，自製收音機的清單可能一開始就有超出那台範圍的頻道，那台在刪掉它之前改什麼都不收（讀碼推測，`RecipeCodeOnCreate.java:578-579`）。其他 MOD 自製的收音機視窗如果不經過 `RWMChannel`，照原版。連線掉包時：拿在手上的，原版自己的封包可能比指令晚到，那一次的結果和原版相同；改完馬上把收音機放下，指令可能晚於搬移才到、因為不在身上而不算。 |
| 和其他 MOD | MinidoracatEconomy 在頻道下拉選單尾端多放一列市場頻道；它不在收音機的清單裡，這裡只讀收音機的清單，所以不會存進去。 |

### 驗證與退場

- 離線：`lua scripts/test_radio_preset.lua [--mutants]`（載入原版 `RWMChannel.lua` 本身，104 項、56 個突變全部抓到）；對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，2026-12-28，專用伺服器＋一個一般玩家，每列 1 台玩具對講機各改 1 次，原版與有修正各 1 輪；`fixes-e2e` 的 `radio-preset`）。每台開始都有 90 MHz Alpha、95 MHz Bravo、100 MHz Charlie 三個頻道；重新登入後與伺服器重開後各讀一次，兩次讀數相同，玩家和伺服器兩份也相同：

  | 對講機在哪、做了什麼 | 原版 | 有修正 |
  |---|---|---|
  | 腰帶：新增 110.2 MHz MyChannel | 不見，剩原本 3 個 | 4 個都在 |
  | 腰帶：Bravo 改成 120.4 MHz Renamed | 變回 Bravo | 還是 Renamed |
  | 腰帶：刪除 Bravo | 又出現，3 個 | 2 個 |
  | 腰帶：3 個全刪 | 又出現，3 個 | 0 個 |
  | 背包（情境直接開視窗；一般玩家要先掛上、背上或拿在手上）：新增、改名、刪除 | 三項都變回原樣 | 三項都留著 |
  | 拿在手上：新增、改名 | 留著 | 留著 |
  | 拿在手上：刪除 Bravo | Alpha、Charlie、Charlie | Alpha、Charlie |
  | 拿在手上：連加兩個沒取名的（110.2、120.4 MHz，都叫 Unnamed） | 只剩 110.2 MHz 那個 | 兩個都在 |
  | 腰帶：轉到 100 MHz（不在修復範圍） | 變回 91 MHz | 變回 91 MHz |

  玩家端沒有這一項、只有伺服器有裝（1 輪）：讀數和原版那一欄相同，兩端沒有新的錯誤。直接送 6 則假指令（不在身上的收音機、清單不是表、頻率超出範圍、11 個頻道、文字鍵的清單、序號 1 的舊清單）：前 5 則拒絕、各記一行，第 6 則略過，伺服器那份都沒有變。

  和 MinidoracatEconomy 0.41.1 同裝（1 輪）：上表各項和有修正那一欄相同；選「市場電台」按調頻照常調到 101.1 MHz，按刪除、編輯都不會動到收音機的清單，市場頻道也沒有存進收音機；改過頻道的那台賣出再買回來（換成新的物品），清單不變。單人（原版、有修正各 1 輪，改完回桌面、重開遊戲再讀檔）：12 台的讀數兩輪完全相同，改的都留著。

  2026-12-28 另走一輪，伺服器與玩家端都沒裝任何模組，照官方回報的步驟：腰帶上那台新增的頻道重新登入後不見，伺服器重開後也沒回來；拿在手上那台兩次都還在。
- 退場，兩項都要成立：官方讓伺服器收下不在手上的收音機；伺服器收下後，刪除的會變短、同名或同頻率的也留著。對版工具的 `GameServer` 那條轉紅時，重跑 E2E `radio-preset` 的原版輪確認。

### Log

- `[MinidoracatFixes] MDFX_RadioPreset: stored a radio channel list on the server …`——伺服器第一次存下頻道清單，每次開機一行。
- `… MDFX_RadioPreset refused a radio channel list (<原因>): <玩家> …`——不符條件、沒有照做；每個連線最多 5 行。
- `… NOT installed: vanilla radio channel panel shape changed …`（玩家端）、`… NOT installed: engine API shape changed …`（伺服器）——要回頭對版。
- `… hit an internal error; a channel list change on this client may not be kept: <錯誤>. …`——玩家端出錯，那次的改動可能沒存到；每次開啟遊戲一行。
- `… did not send a channel list: a channel name is longer than 128 characters …`——玩家端，有名稱過長，那次照原版；每次開啟遊戲一行。

---

## MDFX_MissingFloorTexture — 原版地下室與部分地圖的地板整片是黑的（42.22 貼圖包少了一批地板貼圖，修其中 14 張）

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_MissingFloorTexture.lua` |
| 影響版本 | Build 42.22.2 實測（`media/texturepacks/*.pack`、`media/binmap/*.pzby`，反編譯快照 `42.22.2-20261109`）；42.21 的貼圖包當時有這些貼圖（推論：42.21 地圖 MOD 的小地圖照常畫得出來） |
| 端 | client＋單人（專用伺服器不執行；伺服器不畫圖） |
| 類型 | 原版**貼圖包缺貼圖**；載入圖塊後替沒有貼圖的 14 張地板 sprite 換上相近的現存貼圖 |
| 狀態 | **現役**（42.22.2-0.29.0 起） |
| 官方回報 | 交給 JavaPatch session 開新串、在 [#103105](https://theindiestone.com/forums/topic/103105-42222-missing-tiles-after-save-conversion-from-4221/) 回帖連過去（使用者 2026-12-09 同意；發了再補網址） |

### 症狀

- 42.22 起，有些房子底下隨機生成的原版地下室，地板一大片是黑的；角色照常能走、不會掉下去。玩家回報（Builder 卡 #190 第 5 則，QQ 2026-12-06）。
- 部分地圖 MOD 的草地、泥土、碎石地面，以及原版 Muldraugh 地圖的少數格子一樣全黑。
- 開除錯模式時畫成問號磚（`missing-tile-debug.png`），所以 TIS QA 在 [#103061](https://theindiestone.com/forums/topic/103061-42222-pre-release-missing-tiles-shown-as-at-7118-9113-0/) 回「只在 debug 出現」；非 debug 其實是透明的 `missing-tile.png`。

### 根因（42.22.2）

- `media/texturepacks/*.pack`（15 個、46,077 張）的 `floors_exterior_natural_01_*` 只剩 `_8`–`_11`、`_16`、`_17`；圖塊定義（`newtiledefinitions.tiles`）仍有其餘編號，原版地圖與地下室仍在用。
- 掃全部 512 個 `.pzby`（地下室與預製房間；9 個 10×10 chunk 的舊格式讀不了，在 `basements.lua` 都已註解停用）：實際放到格子上卻沒貼圖的圖塊 10 張、影響 16 個 `.pzby`，其中 9 個是 `basements.lua` 啟用、會隨機生成的地下室：
  `lot_basement_house_E2_01`–`_05`（`_14`，各 31／42／46／35／6 格）、`lot_basement_house_32`（`_18` 31 格、`_19` 17 格）、`lot_basement_house_32_east`（`_18` 48 格）、
  `lot_basement_house_small_03_westpoint`、`lot_basement_house_small_103_v38_westpoint`（`floors_overlay_wood_01_50` 各 1 格，疊層片，不在本修復範圍）。
  另有 3 張（`location_business_office_generic_01_2/4/12`）連圖塊定義都沒有，原版直接不放物件（`NewMapBinaryFile.java:477-485`），貼圖修不了。
- 地圖載入時，非 debug 的 `CellLoader` 對沒有貼圖、沒有 `invisible` 的共用 sprite 呼叫 `LoadSingleTexture("media/ui/missing-tile.png")`（`CellLoader.java:301-311`），之後照常建物件。
- 原版的改名表 `IsoChunk.Fix2x`（`IsoChunk.java:4940-4942`）只把 `_0`／`_1`／`_2` 改成 `blends_natural_01_*`，而且只套 `fixed2x=false` 的地圖；`.pzby` 的 `fixed2x` 永遠是 true（`NewMapBinaryFile.java:701`），地下室與標 `fixed2x=true` 的地圖 MOD 都套不到。
- 地圖 MOD：小地圖 MOD 渲染記錄 95 顆地圖、約 1,199 萬格用到缺貼圖的這系列地板，大宗是 `_0`（約 1,174 萬格），其次 `_13`、`_18`、`_2`、`_14`、`_1`、`_12`、`_48`、`_19`、`_24`、`_20`。

### 修法

`OnLoadedTileDefinitions`（全部 tiledef 與 MOD tiledef 載完、地圖載入之前，`IsoWorld.java:1985-1992`）時，對下表 14 張：從事件傳入的 sprite manager 的 `getNamedMap():get(名稱)` 取 sprite（只查不建），
沒有貼圖、而且沒有 `invisible` 旗標（和 `CellLoader` 改畫 missing-tile 的條件相同）才 `LoadSingleTexture(<替代貼圖>)`，換完再看 `hasNoTextures()`。

| 圖塊（`floors_exterior_natural_01_`） | 替代貼圖 | 原色（42.21 小地圖取樣中位數） |
|---|---|---|
| `_0` | `blends_natural_01_16` | 草地 78,91,29 |
| `_1` | `blends_natural_01_32` | 草地 94,95,34 |
| `_2` | `blends_natural_01_48` | 草地 110,99,40 |
| `_12` | `blends_natural_01_96` | 泥土 91,65,47 |
| `_13`、`_44`、`_48`、`_49`、`_50`、`_51` | `blends_street_01_48` | 碎石 159,152,131 |
| `_14` | `floors_exterior_tilesandstone_01_3` | 灰 148,151,156（使用者 2026-12-09 選定） |
| `_18`、`_19` | `blends_natural_01_64` | 泥土 90,62,19／87,61,20 |
| `_24` | `blends_natural_01_0` | 沙 210,194,153 |

- 原色取自 42.21 渲染的地圖 MOD 小地圖（每張以用到它的格子取樣），再在 42.22.2 現存的實心地板貼圖找顏色最接近的；`_0`–`_2` 正好是原版改名表用的那三張。
- 和引擎建 tiledef sprite、`CellLoader` 補 missing-tile 是同一個呼叫：只換 sprite 的貼圖指標，名稱、id、屬性（可站、腳步聲、地面材質、挖土與侵蝕）都不變。
  存檔與封包只帶 sprite id 與名稱（`IsoObject.java:1445-1468`、`:4716-4717`），不會寫進替代貼圖名，移除本 MOD 就回到原版。
- 每次進世界 sprite 全部重建（`IsoWorld.java:1920`），每次都重做；回主選單與 ResetLua 會重載本檔、重新登記。
- 已經有貼圖的（地圖 MOD 自帶同名貼圖、別的 MOD 先換過、官方補回）一律不動。

否決的做法：MOD 自帶 `.pack` 補同名貼圖（要重散佈 TIS 的圖、本機也沒有 42.21 原圖，還會和地圖 MOD 自帶的同名貼圖搶順序）；把 `namedMap` 的項目換成替代 sprite（格子會掛上替代 sprite，存檔寫進替代的 sprite id，移除 MOD 也回不來）。

### 和原版的差異

- 原版畫成透明（看起來全黑）的這 14 種地板，改畫相近的現存貼圖，不是原圖：`_12`、`_14`、`_24` 有看得出的色差（使用者 2026-12-09 同意收錄與這份對照）。
- 除錯模式下這 14 張不再出現問號磚，`CellLoader> missing tile <名稱>` 的錯誤行也不再出現。

### 已知限制

- 只換這 14 張整片的地板。疊在別的地板邊緣的過渡片（`_25`–`_28`、`_32`–`_35`、`_40`–`_43`）、找不到原色的 `_20`／`_21`、`floors_overlay_wood_01_*` 等其他缺貼圖的圖塊不處理。
- 不經 `namedMap` 的私有 sprite 修不到：Lua 的 `IsoObject.new(sq, 名稱)`、`obj:setSprite(名稱)` 各自建 sprite 再按名稱載貼圖（`IsoObject.java:381-386,2029-2035`）。`sq:addFloor(名稱)` 用共用 sprite，修得到。

### Log

- `[MinidoracatFixes] MDFX_MissingFloorTexture gave <N> of 14 floor tiles without a texture a stand-in texture. …`——有替換時每個 Lua 環境一行（玩家的 `console.txt`）。全部已有貼圖時不印。
- `… gave <N> of 14 … stand-in texture <名稱> is missing, those floors stay as vanilla draws them. …`——替代貼圖也不在了，那幾張照原版。
- `… could not run (<錯誤>); vanilla drawing kept. …`——呼叫引擎出錯，照原版。
- `… NOT installed: engine API shape changed; …`——沒有 `OnLoadedTileDefinitions` 或 `IsoFlagType.invisible`，回頭對版。

### 驗證

離線：`lua scripts/test_missing_floor_texture.lua`（25 項）；`--mutants` 16 個突變都要被抓到。
對版：`check_vanilla_alignment.py` 的貼圖包條目（14 張仍缺、8 張替代貼圖都在），加 tiledef、`CellLoader`、`IsoWorld`、`IsoSpriteManager`、`IsoSprite`、`PropertyContainer`、`IsoFlagType` 的指紋。

實機（`fixes-e2e` 的 `basement-floor`，9950X3D，SP `--no-debug`，2026-12-09，提交前的工作樹；log 與截圖在 `temp/e2e-pull-fxmf1209a/`、`temp/e2e-pull-fxmf2/`）：

| 輪 | 內容 | 結果 |
|---|---|---|
| 對照 `fxmf-c0-1209a`、`fxmf2-c5-1209` | 新世界、不含本修復 | E2_01 的 `_14` 31/31 格、house_32 的 `_18/_19` 48/48 格畫 `missing-tile`；地面 14 格沒有貼圖、`_8` 有；在 E2_01 上走 4 格不掉。c0 存成固定世界 W0 |
| 修正 `fxmf-f4-1209a`、`fxmf2-f5-1209` | 新世界 | `replaced=14`、log 恰一行；三處每格畫對照表的貼圖、0 格 `missing-tile`；表外的 `_20` 照舊沒有貼圖 |
| 修正 `fxmf2-f6-1209` | 讀 W0（原版存的檔，玩家的情況） | 同上，舊存檔一讀就修好 |
| 對照 `fxmf2-c6-1209` | 移除本修復讀修正後存的 W1 | 回到原版的沒有貼圖（讀檔時是 nil）、沒有殘留；錯誤行和 `fxmf2-f6-1209` 逐行相同（15 行原版雜訊） |
| 多人 `install-mp` `fxmf-mp-1209a` | 專用伺服器＋客戶端 | 客戶端 `replaced=14`、`_14` 有貼圖；`server-console.txt` 沒有本修復的行 |

SP 各輪的錯誤行都是原版雜訊（字型、空白容器名、mannequin 區），對照組同樣有。截圖（`fxmf2` 各輪）：地面那排修前是一條黑帶、修後 16 格都有顏色；house_32 修前地板暗黑、修後棕色泥土；E2_01 修前整片黑、修後灰色石板。沒驗到的：回主選單、Lua 重載後再進世界仍會重新登記並替換（探針回主選單後不再自動進場；離線測試第 10 案涵蓋）、同一個 Lua 環境兩次觸發事件（離線第 8 案）、真的地圖 MOD 的 `_0`（地面那排用的是同一個共用 sprite）。

### 可退場條件

官方把這些貼圖放回貼圖包，或 tiledef 與原版地圖不再用到它們。逐張獨立：補回的那張本修復自動不動作；`check_vanilla_alignment.py` 的貼圖包條目轉 CHANGED 時刪掉對照表那一列，
14 張都補回就整支退場、留檔當保險。實機用 `fixes-e2e` 的 `basement-floor` 情境 `--define mode=control` 確認：E2_01、house_32 的地板有真貼圖時，對照組的 `draw no texture` 會轉 FAIL。

---


## MDFX_BuildingRenumber — 裝了地圖 MOD 的多人伺服器，走進某些房子屋頂不消失

| 項目 | 內容 |
|------|------|
| 狀態 | **現役**（`42.23.0-0.43.0` 起） |
| 檔案 | `client/Fixes/MDFX_BuildingRenumber.lua` |
| 版本與端 | 42.23.0 Stable（`bda9fe80f6`）。只在多人客戶端作用；單人與伺服器不做事（引擎自己會做這一步）。伺服器更新並重新啟動後，玩家下次連線生效。 |
| 症狀 | 伺服器裝了地圖 MOD，走進某些房子時屋頂照樣蓋著，看不到自己和屋裡的東西；旁邊的房子可能完全正常。這些房子的警報聽不到、屋裡發電機的毒氣多算到另一棟，也是同一個原因。同一棟有時正常、有時不正常：這次連線先載入同號兩棟的哪一棟，壞的就是另一棟。 |
| 根因 | 行號為 42.23.0 反編譯快照。<br>1. 每份地圖檔的建築各自從 0 編號（`IsoMetaGrid.java:2295`）。同一個 256×256 的大格由兩份地圖各出幾棟時，可能有兩棟同號；房間編號是整個大格連號，不重複（`:2271`）。<br>2. 引擎以建築編號找 `IsoBuilding`（`:398-407`）：先載入的那棟建好之後，同號的另一棟的房間全部掛到它底下。<br>3. 伺服器與單人在進世界時會把每個大格重新編號（`IsoWorld.java:2079` → `BuildingRoomsEditor.load`，`:450-464` → `applyChanges(true)`），多人客戶端走另一個分支、沒有這一步（`IsoWorld.java:2086-2088`）。<br>4. 收屋頂看的是角色所在的那一棟（`FBORenderCutaways.java:609-642`），房間掛在別棟底下時就不收。 |
| 修法 | 多人客戶端在 `OnLoadedMapZones`（`IsoWorld.java:2091`：建築清單載完、任何地面載入之前）呼叫 `BuildingRoomsEditor.Reset()` 與 `getInstance():applyChanges(true)`，就是伺服器進世界時做的那一步。沒有待套用的編輯時，它只檢查編號、再依清單順序重新編號。`Reset()` 清掉上一個單人世界沒正常離開時留下的編輯。 |
| 什麼時候不做 | 不是多人客戶端；地圖資料夾少於兩個（只有一份地圖檔，編號不會重複）。伺服器的 `Map=` 只寫 `West Point, KY` 這類會連帶載入 `Muldraugh, KY` 的原版項目時算兩個，會做一次，結果和原樣相同。 |
| 不印的 ERROR | 重新編號前引擎會先檢查，每個不符的編號印一行 `ERROR`（12 張地圖 324 行，伺服器的記錄檔本來就有同樣的行）。說的就是接著要修的事，所以只在這次呼叫期間暫時把引擎的 `General` 記錄關掉，做完還原；這段時間裡別的執行緒的 `General` 訊息、同一個檢查回報的其他房間問題也不會印。引擎出錯時訊息也走這個開關，因此另外比對引擎的錯誤計數，有增加就自己印一行。 |
| 和原版的差異 | 只有多人客戶端的建築編號：照伺服器的做法重編。兩端的建築清單與順序相同時，編號就一致。不改地圖、不寫檔、不送封包。 |
| 限制 | 兩份地圖把房子放在同一個位置、重疊在一起時是另一個問題，修不到。只在進世界時做一次，之後已經掛錯的不會再修。伺服器用房間編輯工具刪過地圖原有的建築時，兩端的房間清單本來就不同（那份紀錄只在伺服器的存檔裡），別人開關燈可能指到另一間房，這種伺服器不保證全部正常；這一點是讀碼推論，沒有實機量過。 |
| 怎麼關掉 | 本 MOD 沒有逐項開關；移除 `MDFX_BuildingRenumber.lua` 就回到原版行為，不影響存檔。 |

### 驗證與退場

- 離線：`lua scripts/test_building_renumber.lua [--mutants]`（26 項、17 個突變全部抓到）。對版：`python scripts/check_vanilla_alignment.py`。
- 實機（42.23.0，專用伺服器＋1 個客戶端，12 張地圖 MOD＋原版共 13 個地圖資料夾，同一份情境跑「沒有這支」1 輪、「有這支」2 輪）。「掛錯」＝角色周圍 ±60 格、同一層的房間裡，掛到別棟建築的間數。

  | 後進的那棟 | 先進的那棟 | 沒有這支：掛錯 | 有這支：掛錯（2 輪相同） |
  |---|---|---|---|
  | 綠葉鎮 6670,10239 | 原版 6724,10033 | 2／29 | 0／29 |
  | 原版 8420,8520 | 楓木林鎮 8291,8535 | 7／16 | 0／16 |
  | 原版 9794,7627 | 雛菊郡 9901,7460 | 8／15 | 0／15 |
  | 原版 7135,9618 | 蕁麻鎮 7006,9492 | 14／19 | 0／19 |
  | 原版 10718,9451（沒有同號，對照） | — | 0／80 | 0／80 |

  - 沒有這支時後進的 4 棟都蓋著屋頂或錯切成另一棟，有這支時 4 棟都收起屋頂；人所在那棟的建築編號和伺服器相同。
  - 走出屋子站在南邊 10 格，屋頂都在。站北邊 10 格時，引擎可能切掉擋在角色前面的房子（原版 7135,9618 會、平房 8420,8520 不會），沒有同號的 10718,9451 也會切掉，和這支無關。
  - 毒氣與警報（表中後三組，量的是客戶端的建築標記，沒有錄聲音）：沒有這支時，毒氣同時標到另一棟、警報標在另一棟，3／3；有這支時都只標在人所在的那棟，3／3。引擎只在房間自己那棟被標記時才放警報聲（`AmbientStreamManager.java:490-503`），中毒狀態看角色所在那棟的毒氣標記（`Moodle.java:554`）。
  - 玩家自己蓋的一間房（同一個大格）：有自己的編號，周圍 17 間掛錯 0 間；蓋好後再進原版倉庫與綠葉鎮那棟，0／9、0／29。
  - 重新編號這一步花 192～858 毫秒（進場 9 次；858 是同一台同時開兩個客戶端時）。從開遊戲到進場：有這支 90、116 秒，沒有這支 110 秒，差異在機器忙碌的起伏之內。
  - `checkBuildingAndRoomIDs` 的 `ERROR`：第一次進這台伺服器時客戶端 0 行、伺服器 324 行（有沒有這支都一樣）；引擎錯誤計數 0；其餘 `ERROR` 與例外兩邊逐行相同。同一台伺服器第二次進場時客戶端有 276 行，全部在 `OnLoadedMapZones` 之前，是原版讀回地下室存檔時自己檢查三遍印的（`Basements.java:114-118`），這支沒有動它。
  - 只有原版地圖（1 個地圖資料夾）的伺服器與單人各 1 輪：不作用、不印任何一行。
  - 自建房登出再登入（只重開客戶端）：自建房仍是自己的編號，周圍 0／17；原版倉庫 0／9、綠葉鎮那棟 0／29；拆掉一面牆讓那間房消失後，倉庫 0／8。
  - 兩位玩家（2 個客戶端，一人在 7135,9618、一人在 7006,9492，都用原版的開關燈動作）：一邊開燈不影響另一邊；對調後看到對方開的燈是亮的，關掉後回原處，自己那盞也是暗的。房間平均亮度開／關：0.898／0.013 以下、0.683～0.757／0.294～0.451。
- 退場：官方讓多人客戶端進世界時也重新編號，讓每份地圖檔接著前一份編號，或不再只憑編號共用 `IsoBuilding`。

### Log

- `[MinidoracatFixes] MDFX_BuildingRenumber renumbered the buildings of <N> maps in <毫秒> ms. …`——符合條件而且做完時一行，印在玩家的 `console.txt`，屬於正常。N 是伺服器 `Map=` 展開後的地圖資料夾數量。
- `… could not renumber the buildings; some roofs may stay on while you are inside. <錯誤>`——這次沒做成，走進某些房子屋頂可能不消失。
- `… NOT installed: engine API shape changed; …`——要回頭對版。

---

## MDFX_CleanUIConfigLoad — CleanUI 缺失的 `CleanUIConfig.loadConfig`

| 項目 | 內容 |
|------|------|
| 檔案 | `client/Fixes/MDFX_CleanUIConfigLoad.lua` |
| 影響版本 | Build 42.20.4 ＋ CleanUI v2.7.8（workshop 3437629766） |
| 端 | 純客戶端 |
| 狀態 | **已退場**（CleanUI v2.7.9 官方修復；補丁自動不介入，保留為 regression 保險） |

### 症狀

背包與戰利品視窗完全不建立。角色能移動、能聊天、moodle 正常，但整個物品欄介面
不存在。`console.txt` 出現兩筆
`java.lang.RuntimeException: Object tried to call nil in getConfig`：

```
Lua((MOD:CleanUI)).getConfig(CleanUIConfig.lua:410)
Lua((MOD:CleanUI)).new(ISInventoryPane.lua:344)
Lua((MOD:CleanUI)).createChildren(ISInventoryPage.lua:359)
Lua(Vanilla).instantiate(ISUIElement.lua:1007)
Lua(Vanilla).setUIName(ISUIElement.lua:1785)
Lua(Vanilla).createInventoryInterface(ISPlayerDataObject.lua:30)
Lua(Vanilla).createPlayerData(ISPlayerData.lua:172)
```

第一筆更早，來自 `Events.OnGameBoot`（`CleanUIConfig.lua:456` 註冊 `getConfig`），
在連線時的 `Core.ResetLua` 觸發。log 只有兩筆不是間歇性——第一次建構就中斷，
後面的 `getConfig` 呼叫點（`ISInventoryPage.lua:777/788/811`、
`ISInventoryPane.lua:1609/1631`、`HideEquippedItems.lua:63/88`）根本沒機會執行。

### 根因（兩層）

**① vanilla 的 API break**：42.20.4 的
`se.krka.kahlua.j2se.J2SEPlatform.setupEnvironment` 刪掉了 `LuaCompiler.register(env)`
與 serialize.lua 載入（42.20.3 該呼叫在 `J2SEPlatform.java:59`）。`LuaCompiler` class
還在 jar 內，但沒人再 `register`，等於 **Lua 環境不再有 `loadstring`／`loadstream`**。
任何用它讀設定或反序列化的 mod 都當場失效。

**② CleanUI hotfix 的 regression**：作者當日（2026-08-26）發 v2.7.8，自寫 restricted
parser 取代 `loadstring`（change note 自述「the Build 42.20.4 security change that
removed loadstring/loadstream」）。但發佈包**沒有**外層 `CleanUIConfig.loadConfig`：
六個版本目錄（42.12–42.16、42.19）＋`common/` 全 grep 零定義，只留下零 caller 的
`loadConfigFile(fileName)`（`:375`），以及沒有讀取者的 `configCache`（`:2`/`:360`）
與 `legacyConfigFileName`（`:353`）——正是那層 wrapper 該用的材料。
而 `getConfig`（`:410`）與 `updateConfig`（`:446`）都還在呼叫它。

**為什麼整個物品欄消失**：`ISInventoryPane:new()` 在 `:344`
（`CleanUIConfig.getConfig()["hideEquipped"]`）拋出，`return o`（`:345`）沒執行；
vanilla `ISUIElement:instantiate()` 對 `createChildren()` 的呼叫**沒有 pcall 保護**
（`ISUIElement.lua:1007`），例外一路外逃到 Java 的 `protectedCall`，於是
`ISPlayerDataObject:createInventoryInterface` 在 `:30`（`setUIName`）之後全部不執行——
`addToUIManager()`、戰利品面板 `panel3`、`UIManager.setPlayerInventory()` 都沒跑。
掛在同一段初始化流程上的其他 mod 也一併中斷（實測 tsarslib 的
`ISPlayerDataTuning.lua:24` 先呼叫原函式，它的 tuning UI 因此沒建）。

**同作者的對照組（判定 regression 的最硬證據）**：CleanHotBar 同日做了字面相同的
改寫（`chbconfig.lua:252-253` 註解逐字提到 42.20.4 移除 loadstring），但它的
`CHBConfig.loadConfig`（`:287-311`）存在（cache → `.txt` → legacy `.lua`＋回寫遷移）
且每個 I/O 都包 `pcall` ⇒ 零錯誤。同一改寫，差一個外層函式。

### 修法

只補回缺失的那一個函式，形狀沿用 CleanHotBar 的正解，材料全部取自 CleanUI 自己
已存在的成員（`configCache` → `loadConfigFile(configFileName)` →
`loadConfigFile(legacyConfigFileName)`）。不改 CleanUI 任何既有行為。

三個刻意的取捨：

1. **不依賴 mod 載入順序。** 本檔晚於 CleanUI 載入時直接安裝；早於 CleanUI 時改在
   `OnGameBoot` 補裝——vanilla `Core.ResetLua` 先跑完 `LuaManager.LoadDirBase()`
   才觸發 `OnGameBoot`（`Core.java:3948` / `:3962`），那時 CleanUI 一定已載入，
   而我們的 handler 因為先註冊所以先執行，仍早於 CleanUI 自己那個 `getConfig`。
   `loadModAfter=` **不能**用來保證順序：42.20.4 雖有解析
   （`ChooseGameInfo.java:227-228`），但 `getLoadAfter` 全 jar 零 caller。
2. **不建立假的 `CleanUIConfig` 空表**去搶順序。有其他 mod 以全域表存在與否偵測
   CleanUI（log 實測 ProximityInventory 會印 `CleanUI detected -> skipping …`），
   建空表會造成誤判。
3. **不主動寫檔遷移** legacy 設定。CleanUI 的 `getConfig`／`updateConfig` 會在真的
   需要時自己呼叫 `saveConfig`，本修復保持零檔案副作用。但 `configCache` 一定要填
   ——`getConfig` 會被 `ISInventoryPage:isPagelocked()`（`ISInventoryPage.lua:811`）
   這類每幀路徑呼叫，不填等於每幀讀檔。

### 驗證

`lua scripts/test_cleanui_config_load.lua` — 40 項，全綠。十一組 stub 情境涵蓋
**四種「載入順序 × CleanUI 是否已修好」的組合**、快取命中不重讀檔、legacy 退回、
檔名為 nil、`loadConfigFile` 拋出不外洩例外、零 `saveConfig` 呼叫，以及
「只新增 `loadConfig`、不改動任何既有成員」（`pairs` 快照比對）。

第十組直接 `dofile` 真實的 `CleanUIConfig.lua`，並依檔案內容自適應版本：
v2.7.8 世代先以對照組重現「未安裝本修復時 `getConfig` 拋出」再驗證修好；
v2.7.9+ 則驗證對真實官方版本自動退場，並雙向比對「官方 `loadConfig`」與
「本補丁」對同一份設定檔讀出的結果是否相同。

**mutation 驗證**（證明退場守衛承重）：抽掉
`if type(CleanUIConfig.loadConfig) == "function" then return true end` 三行後，
情境 2 與 11 共 6 個檢查轉紅（官方版本被覆寫、印出安裝訊息、多讀一次檔）；
還原後全綠、檔案逐位元一致。

### 退場記錄（2026-08-27）

CleanUI **v2.7.9**（台北 2026-08-27 01:36 發佈）已補回 `loadConfig`，change note
逐字寫「Restored the missing configuration loader **accidentally omitted** in 2.7.8」
——與本節的「打包漏檔」判定一致。

**逐行 diff（v2.7.8 `md5 e748fe75` → v2.7.9 `md5 b829ffd8`）：作者在
`CleanUIConfig.lua` 裡只加了 24 行 `loadConfig`（另補了檔尾換行），結構與本補丁
完全相同**——cache 短路 → 先讀 `.txt` → 退回 legacy `.lua` → 填 `configCache`。
兩邊都是從同作者同日的 CleanHotBar `CHBConfig.loadConfig`（`chbconfig.lua:287-311`）
反推出來的，所以收斂到同一形狀。作者的三行註解也對應本節推導時用的三個線索。

實質差異只有兩點：

1. 作者在 legacy 讀成功後呼叫 `saveConfig` 做遷移；本補丁刻意不寫檔（臨時補丁保持
   零檔案副作用，遷移交給官方版接手時自然發生）。對正式修復而言作者的選擇更完整。
2. 本補丁多了 `pcall` 與 `type` 檢查（比作者保守）。

v2.7.9 另修了 `42.15/42.16/42.19` 的 `ISInventoryPaneContextMenu.lua`（context-menu
dispatcher 的 `loadstring` 殘留），那塊本補丁從來沒碰——只有官方版本有。

**行為等價已實測**：同一份設定檔，一邊跑官方 `loadConfig`、一邊把官方的抽掉讓本補丁
接手，雙向比對兩個 table 的每個 key，結果相同（`test_cleanui_config_load.lua` 情境 10）。

處置：正式服 `pzserver.ini` 的 `Mods=` 與 `WorkshopItems=` 已移除本 MOD
（移除後與安裝前逐行相同，80/80）。MOD 檔案保留——它對 v2.7.9 是完全 no-op
（已用真實 v2.7.9 驗證自動退場），留著等於零成本的 regression 保險。

### 原始的可退場條件（已滿足）

CleanUI 官方補上自己的 `loadConfig`（或改掉 caller）。屆時本修復的
`type(CleanUIConfig.loadConfig) == "function"` 檢查會成立、自動不介入，
**不需要玩家做任何事**。

已回報作者（Steam workshop discussion），內容含 stack、缺失符號的 grep 證據、
CleanHotBar 對照組，以及兩個順帶發現：`loadConfigFile` 用
`getFileReader(fileName, true)` 的第二參數是 `createIfNull`，讀 legacy 路徑會建空檔；
以及該函式缺 `pcall` 保護（CleanHotBar 有）。這兩點 v2.7.9 都還沒動。

---

## MDFX_MultiTileFurniture — 多格家具缺角殘骸鎖死

| 項目 | 內容 |
|------|------|
| 檔案 | `shared/Fixes/MDFX_SpriteGrid.lua`、`server/Fixes/MDFX_MultiTileFurniture.lua`、`client/Fixes/MDFX_MultiTileFurnitureMenu.lua` |
| 影響版本 | 42.20.0（殘骸鎖死自 42.10 引入） |
| 端 | server（權威執行）＋ client（右鍵選項） |
| 狀態 | **已於 0.4.0 移出 MOD**（不再隨遊戲版本維護；本節保留為記錄） |

### 症狀

野餐桌／鋼琴／鍛造爐等多格家具被大槌砸、被搬運撿取、或被殭屍打壞後，地上留下
一兩格殘骸。此後大槌打不掉、拆解不了、也搬不走，且**完全沒有任何提示**，永久卡住。

### 根因（兩層）

**缺角怎麼產生的（MP）**：客戶端破壞／撿取時本地整組移除，送出的封包卻只帶單格
`(x, y, z, index)`。伺服器端 `RemoveItemFromSquarePacket.removeItemFromMap` 只對
`GARAGE_DOOR` / `DOUBLE_DOOR` 做整組展開（:169-171），其餘一律單格刪 → 存檔只少一格。
三條路徑收斂於此：MP 大槌（`GameClient.destroy`）、MP 搬運撿取
（`ISMoveableSpriteProps.lua:1177` 第二格起連封包都不送）、殭屍打壞玩家搬過的家具。

**殘骸為什麼鎖死**：`IsoObjectUtils.getSpriteGridMultiTileObjects` 是 all-or-nothing，
缺任一格就 `return false`，`safelyRemoveTileObjectFromSquare` 回 -1、什麼都不刪且完全靜默。
Lua 端搬運／拆解 gate 同構，連 movables cheat 都繞不過。

### 範圍：只清殘骸，不做斷根

曾經實作過自動斷根——掛 `OnObjectAboutToBeRemoved` 記下群組錨點，延後 60 tick
再回頭掃，仍殘缺就清掉剩餘成員。**那條路走不通，已整段移除。**

第一個問題是 `OnObjectAboutToBeRemoved` 對**所有**移除都會觸發，包含原版蓄意的
單格手術：`MOFeedingTrough.lua:21` 在地圖載入時單格移除再替換成 `IsoFeedingTrough`，
而餵食槽本身就用 sprite grid（`IsoFeedingTrough.java:79-87`）。當場展開會在 chunk
載入時把餵食槽的另一半刪掉。延後確認能繞過這一個案例——因為原版**目前恰好**同幀完成。

但那不是 API 契約。獨立審查用延遲替換 probe 把合法的 replacement 拖過 60 tick，
結果就是不可逆刪掉三個仍有效的成員（`delayed_replacement_removed=3`），
而當時 27 項測試全綠。

根本問題是**沒有行為人、也拿不到操作意圖**：事後掃描只看得到「現在缺一格」，
分不出那是永久殘骸還是延遲完成的替換。加長 timeout、記 identity snapshot、
掛 `OnObjectAdded` 取消機制，都只能縮小視窗，無法證明零資料損失。

所以新的缺角仍會產生，但玩家隨時能用右鍵清掉。要真正斷根，該在 Java 端
`removeItemFromMap` 比照車庫門直接展開——**那裡才拿得到明確的操作意圖**。

判準是 `getSpriteGridMultiTileObjects` 的逐格 sprite 身分比對，與原版鎖死用的那道
gate 同構——但**有一處必須刻意不照抄**，見下。

### ⚠ 為什麼不能照抄 Java 那個 boolean

`getSpriteGridMultiTileObjects` 在「格子沒載入」與「格子缺成員」兩種情況都回 `false`。
原版拿它當**許可 gate**：回 false 就是「無法確認 → 不准移除」，fail-closed。
本 MOD 反過來拿判準當**刪除依據**——照抄的話「還沒載入的格子」會被當成缺角，
跨 chunk 邊界或相鄰 chunk 未載入的**完好家具會被直接刪掉**。

所以 `MDFX_SpriteGrid.scan` 把兩者分開回報：

| 情況 | 回報 | 後果 |
|------|------|------|
| 格子有載入、但缺該成員 | `complete = false` | 真殘缺，可清 |
| 格子沒載入 | `unknown = true` | **絕不清**（無法確認就不動） |
| 稀疏 grid（該格無預期 sprite） | `unknown = true` | **絕不清**（原版是讓它永遠撿不起來） |

殘骸留著沒關係，等格子載回來再清一次就好；誤刪完好家具才是不可逆的。

### 容器內容物

原版 `RemoveTileObject` 完全不管容器，移除就等於把裡面的東西一起毀掉。玩家用大槌拆是他自己的決定，
但本 MOD 這個「清殘骸」選項不該順手吃掉裡面的東西。因此群組內只要還有內容，
清除指令一律放過它。玩家把東西拿出來後就能清——殘骸擋的是「移除」，
不擋「開箱拿東西」。

判定**直接用原版自己的 `isObjectNoContainerOrEmpty()`**（`IsoObject.java:6692`），
不要自己重寫——它已經涵蓋：

- 所有 `ItemContainer`（`getContainerCount()` ＝ primary ＋ `secondaryContainers`）
- **未探索**的容器（戰利品還沒生成，`size()` 是 0 但「將會」有東西）
- **部分** component 狀態 —— 涵蓋範圍見下

⚠ **不可宣稱「涵蓋所有 component 狀態」**。`isObjectNoContainerOrEmpty` 只是逐一詢問
每個 component，而 `Component.isNoContainerOrEmpty()` 的預設實作直接回 `true`
（`Component.java:125`）。42.20 只有兩個實質 override：`CraftLogic`
（`CraftLogic.java:670`）與 `Resources`（`Resources.java:449`，且只保護
`ResourceType.Item`）。巢狀 fluid/resource、沒有 override 的 stateful component、
自訂 `modData` 都不在保證範圍內。原版目前已知配置落在受保護路徑上，
但**第三方家具或未來新增的 component 不保證**。

它另外**漏掉流體**，必須自己查：`FluidContainer` 雖然是 component（`ComponentType:62`），
卻沒有 override `isNoContainerOrEmpty()`，會走 `Component` 的預設實作。
餵食槽有水時 primary `ItemContainer` 甚至是 `nil`，內容全在 `FluidContainer`
（`IsoFeedingTrough.java:59`）；原版判「有沒有流體」的寫法見 `IsoObject.java:2650`。

### 錨點必須唯一

`originOf` 用 `getSpriteGridPosX(sprite)` 回推群組錨點，但原版那個方法走
`getSpriteIndex`，只回**第一個**相符的位置（`IsoSpriteGrid.java:52`），
而 `validate()` 不檢查唯一性。grid 內若有重複 sprite，錨點就會算錯、掃描範圍偏移到隔壁，
把**完好群組**的成員刪掉。因此掃描前先數該 sprite 在 grid 內的出現次數，
不等於 1 一律回 `nil`（＝無法判定，呼叫端不得刪除）。

原版資產目前沒發現重複 grid，但第三方 MOD 或異常資產會命中。

移除走 `square:transmitRemoveItemFromSquare(obj, false)` 兩參數非 safe 版
（`IsoGridSquare.java:6319`），繞過整組檢查；原版自己就在用（`MOHutch.lua:99`、
`MOFeedingTrough.lua:21`）。在伺服器端會走 `GameServer.RemoveItemFromMap`：
廣播給相關客戶端＋伺服器自刪，同步正確。

**清舊殘骸**：世界上既有的殘骸不會再觸發 event，需要人工清。右鍵選單補一個
「清除卡住的家具殘骸」，只在該物件確實屬於殘缺群組時出現；MP 下經 `sendClientCommand`
交由伺服器權威執行。伺服器端把這條指令當**信任邊界**處理：
`module` / `command` / 座標 / 玩家狀態全部由客戶端送來，一律重驗——

- 座標型別驗證（畸形封包不得在 event 迴圈裡拋例外，整段 `pcall` 包住）
- 玩家存在且未死亡
- 距離 ≤ 12 格、Z 差 ≤ 1
- **安全屋授權，逐一檢查每個待刪成員**：原版右鍵選單本身被 `safehouseAllowInteract`
  擋著（`ISWorldObjectContextMenu.lua:211`），但那是**客戶端**的 gate——惡意客戶端
  可以直接送這條指令繞過去。伺服器端用 `SafeHouse.isSafehouseAllowInteract(sq, player)`
  （`SafeHouse.java:245`，與原版 UI 同一套 policy，含管理員 capability 與交戰中對手）
  再擋一次。

  ⚠ **不能只驗指令指定的那一格**。安全屋是矩形範圍，而實際被刪的是 `inspect` 回傳的
  整組成員——只驗一格就會出現「站在屋外，對屋內的 sibling 下手」的繞道。

- 最終能不能刪由**伺服器自己重新掃描**決定，不看客戶端說了什麼；
  `inspect` 已涵蓋「不得未載入」「不得錨點模糊」「不得完好」「不得有內容物」四道，
  所以這條指令拆不掉完好家具，也吃不掉玩家的儲物

**點擊時重新判定（TOCTOU）**：右鍵選單建立當下抓到的成員清單不能拿去刪。
選單建好到玩家點擊之間世界可能已經變了——別人補好了、chunk 卸載了、有人往容器裡塞東西。
MP 有伺服器那道重驗擋著，**單人沒有**，沿用舊清單就會直接刪錯東西。
因此點擊時一律重跑 `inspect`，用當下的結果決定。

### 已知殘留

出手者自己的客戶端可能短暫少顯示同格的其他物件：`GameServer.RemoveItemFromMap` 以
`obj.getObjectIndex()` 定址廣播，且 `sendToRelative(..., null, ...)` 不排除出手者，
而出手者本地早已整組移除、索引已位移。不過 `processClient`（:85）有
`index < sq.getObjects().size()` 邊界檢查，家具是該格最後一個物件時（最常見）
直接 no-op；只有家具之後還排著其他物件才會誤刪，且純本地暫態、chunk 重載自癒、
不碰伺服器存檔。要連這個都乾淨才需要 Java patch（在 `removeItemFromMap` 比照
車庫門直接展開）。

### 驗證

```
lua scripts/test_multitile_furniture.lua
```

25 項離線檢查，涵蓋每一條會造成**不可逆刪除**的路徑：
錨點回推、完整群組不誤判、缺一格判殘缺、同格無關物件不算成員、移除走非 safe 版、
**未載入格子回報 unknown 且不得清除**、**重複 sprite 的 grid 判為無法判定**、
**五種內容物一律放過**（primary／secondary／未探索容器、component 狀態、流體）、
距離驗證、完好家具不得被指令拆掉、畸形封包與死亡玩家被擋、
**安全屋授權**（未授權擋下、授權放行、**跨界繞道整組擋下**）、
**點擊時重新判定**（補回完整／容器被塞 → 不刪；情況未變 → 正常清）、
**MP 分支不本地刪除且 payload 正確**、選單本身也擋安全屋。

**event 白名單防迴歸**：所有待測檔載入完之後，斷言註冊的 event 只有
`OnClientCommand` 與 `OnFillWorldObjectContextMenu`（兩者都由玩家動作觸發，
都有行為人）。任何定時或世界事件的註冊都會讓測試失敗——不論它掛在 `OnTick`、
`EveryOneMinute` 或 `OnObjectAboutToBeRemoved`，也不論寫在 server 還是 client。

只黑名單 `OnTick` / `OnObjectAboutToBeRemoved` 是不夠的：獨立審查實測，
改用 `EveryOneMinute`、或改在 client 端註冊，都能繞過黑名單版本。

每一道會造成不可逆刪除的防線都做過 mutation test——把該防線改回錯誤行為後，
對應檢查立即失敗：

| 突變 | 失敗的檢查 |
|------|-----------|
| 未載入格子當成缺角 | 未載入的格子必須回報 unknown |
| 拿掉重複 sprite 檢查 | 重複 sprite 的 grid 必須回報無法判定 |
| 拿掉容器／component 檢查 | 有內容物時不得判為可清除（primary 容器） |
| 拿掉流體檢查 | 有內容物時不得判為可清除（流體非空） |
| 安全屋永不阻擋 | 非授權玩家不得清安全屋內的殘骸 |
| 安全屋只驗指令那一格 | 有 sibling 在未授權安全屋內時必須整組擋下 |
| TOCTOU：點擊時不重驗 | 點擊時應重新判定 |
| server 注入 `OnTick` | 註冊了白名單外的 event |
| server 注入 `OnObjectAboutToBeRemoved` | 註冊了白名單外的 event |
| client 注入 `OnTick` | 註冊了白名單外的 event |
| server 改用 `EveryOneMinute` | 註冊了白名單外的 event |

### 可退場條件

官方在 `removeItemFromMap` 比照 `GARAGE_DOOR` 對 sprite grid 做整組展開
（那也同時斷了根），或讓 `safelyRemoveTileObjectFromSquare` 對殘缺群組不再靜默失敗。

### 待辦

斷根若要做，走 Java patch（`MinidoracatJavaPatchFor42`）：在 `removeItemFromMap`
拿得到明確的操作意圖，不需要猜延遲，也沒有 Lua 這邊那些 guard 問題。

---

## MDFX_AnimalTrailerSize — 動物屍體 `animalTrailerSize` 欄位缺失

| 項目 | 內容 |
|------|------|
| 檔案 | `42/media/lua/client/Fixes/MDFX_AnimalTrailerSize.lua` |
| 影響版本 | 42.20.0（更早版本同樣有此寫法） |
| 端 | 純客戶端 |
| 狀態 | **已於 0.4.0 移出 MOD**（不再隨遊戲版本維護；本節保留為記錄） |

### 症狀

拖車的動物門開著時右鍵載具、或按拖車動物 UI 的「加入動物」鈕：整段車輛右鍵選單消失、
死掉的動物裝不上拖車。`console.txt`：

```
java.lang.RuntimeException: __mul not defined for operands in round
  Lua(Vanilla).round(luautils.lua:709)
  Lua(Vanilla).doAnimalSubMenu(ISVehicleMenu.lua:806)
  Lua(Vanilla).FillMenuOutsideVehicle(ISVehicleMenu.lua:709)
  Lua(Vanilla).createMenu(ISWorldObjectContextMenu.lua:213)
```

按拖車動物 UI 的鈕時則是 `onAddAnimal(ISVehicleAnimalUI.lua:189)` 那條堆疊。

### 根因

原版 `ISVehicleMenu.doAnimalSubMenu`（42.20 第 755 / 806 行）直接把
`body:getModData()["animalTrailerSize"]` 丟給 `round()`，而 `round()` 是
`math.floor(num * mult + 0.5)` —— 欄位缺失時 `nil * mult` 直接拋例外。

該欄位全遊戲唯一寫入點是 `ButcheringUtil.lua` 的 `setAnimalBodyData()` 第 45 行。
問題是那個函式：

```lua
local def = AnimalPartsDefinitions.animals[fullName];
modData["parts"] = def ~= nil;      -- 第 19 行：明知 def 可能是 nil
...
if def.feather then                 -- 第 27 行：卻無條件解參考
```

`def` 為 nil 時就在寫入 `animalTrailerSize` 之前拋錯。Java 端
`IsoDeadBody.setAnimalData()` 是 `protectedCallVoid`，錯誤被吞掉後照樣往下寫
`this.animalType`，於是屍體變成「`isAnimal()` 為 true、但 modData 缺欄位」的
**永久壞資料**；早於此欄位存在的舊屍體同理。

`AnimalPartsDefinitions` 涵蓋原版全部 30 種動物 × 品種共 63 個 key，
所以 def 為 nil 通常來自模組動物或舊存檔屍體。

### 為什麼是客戶端修復

Java 端對缺欄位是容忍的：

- `BaseVehicle.canAddAnimalInTrailer(IsoDeadBody)` 用 `rawgetFloat`，缺鍵回 `-1.0`（`KahluaTableImpl.java:128`），不會炸
- 真的裝上車之後 `recalcAnimalSize()` 走 `IsoAnimal.getAnimalTrailerSize()`
  （`adef.trailerBaseSize × animalSize`）重算，根本不看 modData
- `BaseVehicle.testCollisionWithCorpse` 對 `corpseLength` / `corpseSize` 都有做
  null 檢查 —— 官方自己知道這些欄位可能缺

也就是說伺服器不會崩、資料也不會壞，**只有客戶端那行組字串的 Lua 沒防護**。
伺服器端 Java patch 就算補上寫入，也只救得了新屍體，救不了世界上既有的壞屍體。

### 修法

呼叫原版函式前，把掃描範圍（載具格 -6 ～ +5，與原版同）內缺欄位的動物屍體補回：

```
AnimalDefinitions.animals[type].trailerBaseSize * body:getAnimalSize()
```

與 Java `IsoAnimal.getAnimalTrailerSize()` 同式，值精確（原版 30 種動物全都有
`trailerBaseSize`）。已有正確數值一律不覆蓋；已有值但不是數字則覆寫（否則 `round()` 照樣炸）。
手上拿著的屍體（原版第 755 行同樣沒防護）一併補。

未知（模組）動物補 **0**，這是**本 MOD 的取捨，不是 Java parity**：
`KahluaTableImpl.rawgetFloat`（`KahluaTableImpl.java:128`）缺鍵時實際回 `-1.0F` 而非 0，
但 −1 當「佔用空間」在 `canAddAnimalInTrailer` 裡是負佔用、也無法顯示；
0 是最接近該寬鬆語意又不會顯示成負數的值。

逐具隔離：每具屍體各自 `pcall`。若整批共用一個 `pcall`，第三具出問題時
第四具之後全部漏補、原版照樣崩——等於沒修。

補資料整段包在 `pcall` 裡 —— 修復本身絕不能變成新的選單殺手。但不靜默失敗：
接住錯誤後印一次 `[MinidoracatFixes]` 診斷行（每 session 一次，右鍵不洗版）。
本修復若因後續 build 的 API 變動而失效，症狀會原封不動退回原本的 `__mul` 崩潰，
console.txt 必須留得下指向本 MOD 的線索。

### 驗證

```
lua scripts/test_animal_trailer_size.lua
```

9 項離線檢查：正常補值、不覆蓋既有正確值、既有值非數字時覆寫、非動物屍體不碰、
未知動物補 0、包裝後原版函式照常回傳、**同格第一具拋錯不害第二具漏補**、
手上屍體也補到、**重複載入不疊 wrapper**。

> 測試的 vanilla stub 會照原版一樣呼叫 `vehicle:getSquare()`（原版
> `ISVehicleMenu.lua:775` 自己也走這條）。少了這一步，「壞 vehicle」類測試會變成
> 假陽性——看起來是本修復擋下了，其實原版根本也活不過那一行。

遊戲內：把有問題的動物屍體丟在開著動物門的拖車旁，右鍵載具 —— 修復前整段
車輛選單消失，修復後選單完整且「加入動物」可點。

### 可退場條件

官方在 `ISVehicleMenu.doAnimalSubMenu` 對 `animalTrailerSize` 加上 nil 防護，
或修掉 `ButcheringUtil.setAnimalBodyData` 第 27 行的無條件解參考。

### 待查

無法從客戶端 log 判定該伺服器上的壞屍體是「模組動物」還是「舊存檔屍體」——
要看伺服器端 log 有沒有 `setAnimalBodyData` 的 Lua 錯誤。不影響本修復是否正確，
但若是模組動物，代表壞屍體會持續產生。
