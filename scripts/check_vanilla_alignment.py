#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""check_vanilla_alignment.py — 遊戲更新後確認各修復仍對齊 vanilla。

先從 jar 的 Core.gameVersion 確認是 42.23，再逐一比對原版 Lua 和 Java：

  crash    爆點行還在且形狀未變 → 修復仍有必要；行變了 → 人工重新核對
  depends  修復依賴的欄位、呼叫或流程；改變時需重新判讀，不一定會拒裝
  formula  fallback 複製的公式係數行（只有 MDFX_ReloadSpeedGuard 有）；
           變了 → fallback 公式要跟著更新
  exithint vanilla 出現自帶防護的跡象 → 提示評估退場（人工確認，不自動判定）
  retired  已退場修復所依據的官方修正還在 → 補丁不介入；消失 → 人工核對
           官方是否撤回修正、補丁要不要復役

爆點在 Java 的修復（MDFX_StaleRoomGuard）用 `class` 條目：以 `javap -c -p`
反組譯本機 projectzomboid.jar 裡的該類別，再對反組譯文字比對同樣四類指紋。
需要 PATH 上有 JDK 25 以上的 javap（PZ 自帶的 jre64 沒有 javap）；找不到算 MISSING。

`dir` 條目（MDFX_SprintDeathGuard）把該目錄的 *.xml 依檔名排序、逐檔接上「檔名換行＋內容」當成一份文字，比對同樣的指紋。

貼圖包條目（`pack`，MDFX_MissingFloorTexture）讀 media/texturepacks/*.pack 的貼圖名稱：
  absent   修復要補的貼圖仍不在包裡 → 修復仍有必要；官方補回 → CHANGED，刪掉那一列或退場
  present  修復換上的替代貼圖還在 → OK；不在了 → CHANGED（也擋住解析出空集合時 absent 全部誤判 OK）
任一個 .pack 讀不了（格式不是 PZPK v1）算 MISSING。

用法（repo 根目錄）：
    python scripts/check_vanilla_alignment.py [PZ安裝目錄]
預設安裝目錄 D:/SteamLibrary/steamapps/common/ProjectZomboid，
也可用環境變數 PZ_HOME 覆蓋。

exit code：0 = 全部對齊；1 = 有 CHANGED / MISSING（需要人工處理）。
exithint 只提示不影響 exit code。
"""

import functools
import hashlib
import os
import re
import shutil
import subprocess
import struct
import sys
import types

DEFAULT_PZ_HOME = r"D:/SteamLibrary/steamapps/common/ProjectZomboid"

# 停在同一個方法區塊內的任意內容（javap -c 的方法之間隔一個空行、方法宣告縮兩格）
N = r"(?:(?!\n  \S)[\s\S])*?"

# 全檔恰好一次 Events.OnClientCommand.Add（MDFX_Guard.screenCommands 要求恰好一支）
ONE_DISPATCHER = (r"\A(?:(?!Events\.OnClientCommand\.Add)[\s\S])*Events\.OnClientCommand\.Add\([\w.]+\)"
                  r"(?:(?!Events\.OnClientCommand\.Add)[\s\S])*\Z")

# GosPrune 由後往前走 GOS 清單：整個類別沒有插入到中間、覆寫、交換或重排的寫法
NO_LIST_REORDER = (
    r"\A(?![\s\S]*// Method java/util/ArrayList\.add:\(ILjava/lang/Object;\)V)(?![\s\S]*// Method java/util/ArrayList\.set:)"
    r"(?![\s\S]*// Method java/util/ArrayList\.addAll:\(ILjava/util/Collection;\)Z)(?![\s\S]*ListIterator)"
    r"(?![\s\S]*// Method java/util/Collections\.)(?![\s\S]*\.sort:)"
)


# Lua 詞法：註解與字串整段吃掉（註解丟掉），其餘名稱、數字、兩三個字元的運算子各一個 token，再其餘一個字元一個
LUA_LEX = re.compile(r"""--\[(=*)\[[\s\S]*?\]\1\]|--[^\n]*|\[(=*)\[[\s\S]*?\]\2\]|"(?:\\[\s\S]|[^"\\\n])*"|'(?:\\[\s\S]|[^'\\\n])*'|[A-Za-z_]\w*|\d+(?:\.\d+)?|==|~=|<=|>=|\.\.\.?|::|\S""")


def lua_tokens(code):
    return [(m.group(), m.start()) for m in LUA_LEX.finditer(code) if not m.group().startswith("--")]


class LuaShape:
    """一段 Lua 原文的 token 序列。整檔照同樣的詞法切 token 後，要找得到一模一樣的連續序列：
    空白與註解可以不同；插入、刪掉、改動或註解掉任何程式都找不到。"""

    def __init__(self, code):
        self.toks = [t for t, _ in lua_tokens(code)]

    def search(self, content):
        toks = lua_tokens(content)
        n = len(self.toks)
        for i in range(len(toks) - n + 1):
            if toks[i][0] == self.toks[0] and [t for t, _ in toks[i:i + n]] == self.toks:
                return types.SimpleNamespace(start=lambda pos=toks[i][1]: pos)
        return None

    def __str__(self):
        return "LuaShape(" + " ".join(self.toks[:8]) + " …)"


_FN = "function f(a)\n\tif not a then return false end\n\tfor i=1,n do end\nend"
_SHAPE = LuaShape(_FN)
assert _SHAPE.search("function f(a) -- note\n  if not a then  return false end --[[ x ]]\n  for i = 1 , n do end\nend"), "LuaShape: 只改空白與註解要找得到"
assert not _SHAPE.search("function f(a)\n\t-- if not a then return false end\n\tfor i=1,n do end\nend"), "LuaShape: 註解掉一行要找不到"
assert not _SHAPE.search("function f(a)\n\t--[[\n\tif not a then return false end\n\t--]]\n\tfor i=1,n do end\nend"), "LuaShape: 註解掉一段要找不到"
assert not _SHAPE.search("function f(a)\n\tif not a then return false end\n\tif b then return false end\n\tfor i=1,n do end\nend"), "LuaShape: 插入一行要找不到"
assert not _SHAPE.search("function f(a)\n\tif nota then return false end\n\tfor i=1,n do end\nend"), "LuaShape: 兩個名稱黏在一起要找不到"
assert not _SHAPE.search("function f(a)\n\tif not a then return false end --[[x]] if b then return false end --[[y]]\n\tfor i=1,n do end\nend"), "LuaShape: 夾在兩段區塊註解之間的新程式要找不到"
assert not _SHAPE.search("--[[\n" + _FN + "\n]]\nlocal x = '--'"), "LuaShape: 整支函式被註解包住要找不到"
assert _SHAPE.search('local s = "abc\\\n--[["\n' + _FN + "\n--[[ note ]]"), "LuaShape: 反斜線接換行的字串裡的 --[[ 不算註解"


@functools.lru_cache(maxsize=4)
def code_only(content):
    """註解與字串換成等長的空白（換行留著），位置與行號不變。"""
    return LUA_LEX.sub(lambda m: re.sub(r"[^\n]", " ", m.group()) if re.match(r"--|[\"']|\[=*\[", m.group()) else m.group(), content)


class SameBody(LuaShape):
    """一支原版函式的本體指紋：header（正規式）到行首的 end，切 token 後取 SHA-1 前 12 碼。空白與註解可以不同，其餘任何改動、
    沒有這支函式或有兩支都找不到。"""

    def __init__(self, header, digest):
        self.header, self.digest, self.got = header, digest, "還沒比對"

    def search(self, content):
        code = code_only(content)
        count = len(re.findall(self.header, code))
        m = re.search(self.header + r"[\s\S]*?\nend\b", code)
        if count != 1 or not m:
            self.got = f"宣告 {count} 次"
            return None
        self.got = hashlib.sha1("\0".join(t for t, _ in lua_tokens(content[m.start():m.end()])).encode()).hexdigest()[:12]
        return m if self.got == self.digest else None

    def __str__(self):
        return f"SameBody({self.header}) 登記 {self.digest}，現在 {self.got}"


_BODY = SameBody(r"\nfunction f\(a\)", "d296b64e08f5")
assert _BODY.search("\n" + _FN.replace("\tif", "\t-- note\n\t\tif")), "SameBody: 只改空白與註解要一樣"
assert not SameBody(_BODY.header, _BODY.digest).search("\n" + _FN.replace("return false", "return true")), "SameBody: 改一個字要不一樣"
assert not _BODY.search("--[[\n" + _FN + "\n]]\n"), "SameBody: 整支被註解包住要找不到"
assert not _BODY.search("--[[\n" + _FN + "\n]]\n" + _FN.replace("return false", "return true")), "SameBody: 註解裡的舊版不能蓋過改過的現役版"
assert not _BODY.search("\n" + _FN + "\n" + _FN.split("\n")[0] + " end\n"), "SameBody: 後面又用一行重新宣告要找不到"
assert _BODY.search("\nlocal s = [[\n" + _FN + "\n]]\n" + _FN), "SameBody: 字串裡的同名函式不算"
_X, _Y = SameBody(r"\nfunction g\(\)", ""), SameBody(r"\nfunction g\(\)", "")
_X.search('\nfunction g()\n\treturn "x"\nend')
_Y.search('\nfunction g()\n\treturn "y"\nend')
assert _X.got != _Y.got, "SameBody: 只改字串內容也要不一樣"


class SameClass(LuaShape):
    """整個 Java 類別的指紋：javap 輸出去掉常數池編號後取 SHA-1 前 12 碼。"""

    def __init__(self, digest):
        self.digest, self.got = digest, "還沒比對"

    def search(self, content):
        self.got = hashlib.sha1(re.sub(r"#\d+", "#", content).encode()).hexdigest()[:12]
        return re.search("", content) if self.got == self.digest else None

    def __str__(self):
        return f"SameClass 登記 {self.digest}，現在 {self.got}"


_CLASS = SameClass(hashlib.sha1(b"ldc #\nadd").hexdigest()[:12])
assert _CLASS.search("ldc #7\nadd") and not _CLASS.search("ldc #7\nsub"), "SameClass: 只有常數池編號可以不同"
assert isinstance(_CLASS, LuaShape), "SameClass: main() 靠 LuaShape 判斷要不要呼叫 search"


# MDFX_ServerCommandGuard（強化伺服器端驗證）：每條原版指令一個本體指紋。轉紅＝官方改了那一條，重審那條規則的退場條件
def commands(pattern, digests):
    return [SameBody(pattern % re.escape(name), digest) for name, digest in digests.items()]


# 兩個高度相比（大錘退場提示用）：一個 getZ() 與另一個 getZ() 之間是比較或相減，右邊可包一層函式；括號內與運算子前後可有空白、換行
Z_COMPARE = r"getZ\(\s*\)\s*\)?\s*(?:~=|==|-|[<>]=?)\s*(?:[\w.]+\(\s*)?[\w.]+[:.]getZ\(\s*\)"
for _want, _src in [(True, "math.floor(a:getZ() ) ~= math.floor( b:getZ() )"), (True, "if a:getZ( ) ~=\n    b:getZ() then"),
                    (True, "math.abs(a:getZ() - b.c:getZ()) >= 1"), (False, "if a:getZ() > 0 then record(b:getZ()) end")]:
    assert bool(re.search(Z_COMPARE, _src)) == _want, "Z_COMPARE: " + _src

# 42.23 起伺服器玩家清單以 List 宣告；宣告和呼叫必須成對，不能讓舊簽章或半套修改過關。
PLAYERS_CALL = r"// Method zombie/network/GameServer\.getPlayers:\(\)Ljava/util/List;"
# 動作檔（media/actiongroups/player/<動作>/）：死了就倒下；已經在地上就直接躺著
DEAD_FALLS_DOWN = r"\nto_falldown\.xml\n(?:(?!</transition>)[\s\S])*<transitionTo>falldown</transitionTo>(?:(?!</transition>)[\s\S])*<isTrue>bDead</isTrue>\s*<isFalse>bOnFloor</isFalse>"
DEAD_ON_FLOOR = r"\nto_onground\.xml\n(?:(?!</transition>)[\s\S])*<transitionTo>onground</transitionTo>(?:(?!</transition>)[\s\S])*<isTrue>bDead</isTrue>\s*<isTrue>bOnFloor</isTrue>"
ONLINE_PLAYERS = (r"public static java\.util\.List<zombie\.characters\.IsoPlayer> getOnlinePlayers\(\);"
                  + N + r"// Field zombie/network/GameServer\.server:Z" + N + PLAYERS_CALL)
WORN_SET = r"public void setWornItem\(zombie\.scripting\.objects\.ItemBodyLocation, zombie\.inventory\.InventoryItem, boolean\);"
REMOVE_PROCESS = r"// Method zombie/iso/IsoCell\.addToProcessItemsRemove:\(Lzombie/inventory/InventoryItem;\)V"
CLOTHING_PACKET = (r"public void syncClothing\(\);" + N + r"// Field zombie/network/GameServer\.server:Z"
                   + N + r"// Field zombie/network/PacketTypes\$PacketType\.SyncClothing:")
RELATIVE_SEND = r"// InterfaceMethod zombie/network/packets/INetworkPacket\.sendToRelative:\(Lzombie/network/PacketTypes\$PacketType;FF\[Ljava/lang/Object;\)V"

TAKE_GAS_FIELDS = """
    local o = ISBaseTimedAction.new(self, character)
    o.part = part
    if part ~= nil then o.vehicle = part:getVehicle() end
    o.item = item
    o.otherItems = otherItems
    if item ~= nil then o.fluidCont = o.item:getFluidContainer(); end
    o.maxTime = o:getDuration();
"""
TAKE_GAS_MENU = """
    if playerObj:getVehicle() then ISVehicleMenu.onExit(playerObj) end
    local typeToItem,tagToItem = VehicleUtils.getItems(playerObj:getPlayerNum())
"""
TAKE_GAS_ITEM = """
    ISVehiclePartMenu.getGasCanNotFull(playerObj, typeToItem)
    local hose = tagToItem[ItemTag.SIPHON_GAS] and tagToItem[ItemTag.SIPHON_GAS][1]
"""
TAKE_GAS_QUEUE = """
    if item and hose then
    ISVehiclePartMenu.toPlayerInventory(playerObj, item)
    ISTimedActionQueue.add(ISPathFindAction:pathToVehicleArea(playerObj, part:getVehicle(), part:getArea()))
    ISInventoryPaneContextMenu.equipWeapon(item, false, false, playerObj:getPlayerNum())
    ISInventoryPaneContextMenu.equipWeapon(hose, true, false, playerObj:getPlayerNum())
    ISTimedActionQueue.add(ISTakeGasolineFromVehicle:new
"""

# MDFX_LootSettingsSync：InitSandboxLootSettings 依序抄的（SandboxOptions 欄位、ItemPickerJava 欄位）；清單外多抄或少抄都要轉紅
LOOT_COPIES = [(k + "LootNew", k + "LootModifier") for k in (
    "other food weapon rangedWeapon ammo cannedFood literature survivalGears medical mechanics clothing container key").split()]
LOOT_COPIES += [("keyLootNew", "keyLootModifierD100")]
LOOT_COPIES += [(k + "LootNew", k + "LootModifier") for k in "media memento cookware material farming tool".split()]
LOOT_COPIES += [("skillBookLoot", "skillBookLootModifier"), ("recipeResourceLoot", "recipeResourceLootModifier")]
# getLootModifierFromType 依序比對的類別名；全部不合就回 otherLootModifier
LOOT_TYPES = ("Memento Medical Mechanics Material Farming Tool Cookware SurvivalGears CannedFood Food Ammo Weapon RangedWeapon Key Container "
              "SkillBook RecipeResource Literature Clothing Media").split()
OP = r"\s+\d+: "  # 下一個位元碼

FIXES = [
    {
        "name": "MDFX_ButcherMeatRatio",
        "file": "media/lua/shared/Definitions/animal/ButcheringUtil.lua",
        "crash": [
            # :70 的除錯字串串接，缺欄位時 concat nil
            r'"Meat ratio: "\s*\.\.\s*carcass:getModData\(\)\["meatRatio"\]',
        ],
        "depends": [
            # wrapper 的包裝目標
            r"function\s+ButcheringUtil\.butcherAnimalFromGround\s*\(",
            # 「server／單人才會執行」的前提（本修復放 server/ 的理由）
            r"if\s+isClient\(\)\s+then\s+return;?\s+end",
        ],
        "exithint": [
            # 官方若對 meatRatio 加了 nil 處理，多半會在同一行附近出現這些形狀
            r'getModData\(\)\["meatRatio"\]\s*or\s',
            r'tostring\(carcass:getModData\(\)\["meatRatio"\]\)',
        ],
    },
    {
        "name": "MDFX_ButcherYieldCap（缺陷：品質機率沒有上限；死胎體型沒有上限）",
        "file": "media/lua/shared/Definitions/animal/ButcheringUtil.lua",
        "crash": [
            # :418-424 整支：最後一級回 100，其餘直接相乘
            LuaShape("""function ButcheringUtil.getPartChance(baseChance, size, meatRatio, player)
                local skill = player:getPerkLevel(Perks.Butchering);
                local skillMod = (skill / 70) * 10;
                if not baseChance then return 100; end
                return baseChance * size * meatRatio * skillMod;
            end"""),
            # :377-380：每一級照機率給，沒有和剩下的件數比
            LuaShape("""local chance = ButcheringUtil.getPartChance(partDef.baseChance, carcass:getAnimalSize(), meatRatio, player);
                local nbToGive = roundButcher(nb * (chance / 100));
                nb = nb - nbToGive;
                percRest = percRest - chance;
                for j=0,nbToGive-1 do"""),
            # :412：剩下的扣到 0 以下就結束，所以封在 100% 就剛好給完
            LuaShape("if nb <= 0 then return text; end"),
            # :48、:243：懷孕天數 ÷ 孕期，再 ÷ 2 當體型
            LuaShape('modData["pregnancyTime"] = died:getData():getPregnancyTime() / died:getData():getPregnantPeriod();'),
            LuaShape('baby:getData():setSizeForced(carcass:getModData()["pregnancyTime"] / 2)'),
        ],
        "depends": [
            # :238、:253-254：死胎在第一個部位時生，生完清掉
            LuaShape('if carcass:getModData()["wasPregnant"] and carcass:getModData()["pregnancyTime"] > 0.3 then'),
            LuaShape('carcass:getModData()["wasPregnant"] = false; carcass:getModData()["pregnancyTime"] = 0;'),
            # :317-324：先抽好件數才交給 giveMeatModified
            LuaShape("""if nb == -1 then nb = ZombRand(minNb, maxNb); end
                if nb < 1 then nb = 1; end
                if AnimalPartsDefinitions.meat[part.item] then
                    text = text .. ButcheringUtil.giveMeatModified(AnimalPartsDefinitions.meat[part.item], nb, player, meatRatio, carcass, fromGround, rotten, deathAge);"""),
            # :100、:227、:475：三個呼叫點都帶 part、player、carcass；取骨那一處少傳第四個
            LuaShape("function ButcheringUtil.addAnimalPart(part, player, carcass, fromGround)"),
            # :304-309：死亡 12～13 小時倍率反而放大，1.4 以下也會超過 100%
            LuaShape("if deathAge > 12 then local delta = deathAge / 13; minNb = minNb / delta; maxNb = maxNb / delta; meatRatio = meatRatio / delta;"),
            # :359-362：每一級的件數四捨五入
            LuaShape("function roundButcher(x) return x>=0 and math.floor(x+0.5) or math.ceil(x-0.5) end"),
            LuaShape("ButcheringUtil.addAnimalPart(v, player, carcass, true);"),
            LuaShape("ButcheringUtil.addAnimalPart(v, player, carcass);"),
        ],
    },
    {
        "name": "MDFX_ButcherYieldCap（依據：原版自己寫明三級合計 100%）",
        "file": "media/lua/shared/Definitions/animal/AnimalPartsDefinitions.lua",
        "depends": [r"--- \* the total % is 100, if we roll to give 20 meats"],
    },
    {
        "name": "MDFX_ButcherYieldCap（依賴：吊著取肉也走同一支）",
        "file": "media/lua/shared/TimedActions/Animals/ISRemoveMeatFromAnimal.lua",
        "depends": [LuaShape("ButcheringUtil.addAnimalPart(v, self.character, self.body, false);")],
    },
    {
        "name": "MDFX_ButcherYieldCap（缺陷：死胎的體型直接寫進去，不夾在品種上下限內）",
        "class": "zombie.characters.animals.datas.AnimalData",
        "crash": [
            # AnimalData.java:1553-1556
            r"public void setSizeForced\(float\);\s+Code:\s+0: aload_0\s+1: aload_0\s+2: getfield[^\n]*// Field size:F\s+5: putfield[^\n]*// Field originalSize:F"
            r"\s+8: aload_0\s+9: fload_1\s+10: putfield[^\n]*// Field size:F\s+13: return",
        ],
    },
    {
        # 42.23.0 已退場：官方補上三處缺值檢查；補丁先呼叫原版，公式只在官方撤回修正時才用得到
        "name": "MDFX_ReloadSpeedGuard（已退場）",
        "file": "media/lua/shared/TimedActions/ISReloadWeaponAction.lua",
        "retired": [
            LuaShape("elseif gun.getMagazineType and gun:getMagazineType() then"),
            LuaShape('or strap and strap:getClothingItemName() == "AmmoStrap_Shells") then'),
            LuaShape('or strap and strap:getClothingItemName() == "AmmoStrap_Bullets") then'),
        ],
        "depends": [
            r"function\s+ISReloadWeaponAction\.setReloadSpeed\s*\(\s*character\s*,\s*rack\s*\)",
            r"if\s+gun\s+and\s+\(reloadFast\s+or\s+character:hasWornTag\(ItemTag\.RELOAD_FAST_MAGAZINES\)\s+or\s+\(strap\s+and\s+strap:getClothingItem\(\)\)\)\s+then",
        ],
        "formula": [
            # fallback 複製的係數（:76-83 / :109-112）；變了要同步 fallback。
            # (?!\d) 錨定精確值：0.10 改成 0.12/0.15 之類也必須被抓到
            r"local\s+baseReloadSpeed\s*=\s*0\.8(?!\d)",
            r"Perks\.Reloading\)\s*\*\s*0\.04(?!\d)",
            r"Perks\.Reloading\)\s*\*\s*0\.10(?!\d)",
            r"MoodleType\.PANIC\)\s*\*\s*0\.05(?!\d)",
            r"baseReloadSpeed\s*\*\s*0\.8(?!\d)",
        ],
    },
    {
        "name": "MDFX_PetAnimalGuard",
        "file": "media/lua/shared/TimedActions/Animals/ISPetAnimal.lua",
        "crash": [
            # animEvent :88（complete :70 同一行形狀）
            r"self\.animal:petAnimal\(self\.character\);",
        ],
        "depends": [
            r"function\s+ISPetAnimal:serverStart\s*\(",
            r"function\s+ISPetAnimal:animEvent\s*\(\s*event\s*,\s*parameter\s*\)",
            r"function\s+ISPetAnimal:complete\s*\(",
        ],
        "exithint": [
            # 官方若比照 ISLoadBulletsInMagazine:70-73 補上 guard
            r"if\s+not\s+self\.animal\s+then",
        ],
    },
    # ── 0.6.0 的六條 server 端 vanilla 守衛 ──────────────────────────────
    {
        # 42.21 已退場：官方把 checkWeapon 搬到 shared 的 ItemUtils，補丁偵測到就不安裝
        "name": "MDFX_WorldObjectCheckWeapon（已退場：ItemUtils）",
        "file": "media/lua/shared/Items/ItemUtils.lua",
        "retired": [
            r"ItemUtils\.checkWeapon = function\(chr\)",
        ],
    },
    {
        "name": "MDFX_WorldObjectCheckWeapon（已退場：呼叫點 ISDestroyStuffAction）",
        "file": "media/lua/shared/TimedActions/ISDestroyStuffAction.lua",
        "retired": [
            r"if sledge and sledge:damageCheck\(0,2,false\) then\s*\n\s*ItemUtils\.checkWeapon\(self\.character\)",
        ],
    },
    {
        "name": "MDFX_WorldObjectCheckWeapon（已退場：呼叫點 ISPickUpGroundCoverItem）",
        "file": "media/lua/shared/TimedActions/ISPickUpGroundCoverItem.lua",
        "retired": [
            r"if self\.weapon and self\.weapon:damageCheck\(0,4,false\) then\s*\n\s*ItemUtils\.checkWeapon\(self\.character\)",
        ],
    },
    {
        "name": "MDFX_WorldObjectCheckWeapon（已退場：呼叫點 ISRemoveBush）",
        "file": "media/lua/shared/TimedActions/ISRemoveBush.lua",
        "retired": [
            r"if self\.weapon and self\.weapon:damageCheck\(0,4,false\) then\s*\n\s*ItemUtils\.checkWeapon\(self\.character\)",
        ],
    },
    {
        "name": "MDFX_MilkAnimalGuard",
        "file": "media/lua/shared/TimedActions/Animals/ISMilkAnimal.lua",
        "crash": [
            # :70 可用容器判準只檢查桶子存不存在，沒檢查還是不是流體容器
            r"if not self\.bucket or self\.bucket:getFluidContainer\(\):isFull\(\)",
            # :41 stress 倒奶，同形狀的第二個爆點（本補丁攔在原函式之前一併蓋掉）
            r"self\.bucket:getFluidContainer\(\):removeFluid\(\);",
            # :76-91 裝滿之後找下一個：第一步不看滿不滿，第二步不看裡面裝什麼
            LuaShape("""if self.all then
                self.bucket = self.character:getInventory():getFirstAvailableFluidContainer(self.animal:getData():getBreed():getMilkType())
            end
            if self.bucket then
                local list = self.character:getInventory():getItemsFromFullType(self.bucket:getFullType());
                for i=0,list:size()-1 do
                    local newBucket = list:get(i);
                    if not newBucket:getFluidContainer():isFull() then self.bucket = newBucket; break; end
                end
            end"""),
        ],
        "depends": [
            # 整支本體：第一件事是 stress()、換桶之後才擠、只在這裡呼叫 milkAnimal 與 sendSyncEntity（試挑與換桶都靠這個順序）
            SameBody(r"\nfunction ISMilkAnimal:milk\(\)", "eb3aceda5b29"),
            # 受驚：灑的、掉到地上的都是 self.bucket
            SameBody(r"\nfunction ISMilkAnimal:stress\(\)", "049e0cd110b5"),
            # 結束方式（伺服器 netAction:forceComplete、單人 forceStop）
            r"self\.netAction:forceComplete\(\)",
            SameBody(r"\nfunction ISMilkAnimal:forceStop\(\)", "7d025d0ebf8d"),
        ],
        "exithint": [
            # 官方若把判準改成「桶子存在且有流體容器」
            r"if not self\.bucket or not self\.bucket:getFluidContainer\(\)",
        ],
    },
    {
        "name": "MDFX_MilkAnimalGuard（缺陷：找「可用的」容器不看滿不滿）",
        "class": "zombie.inventory.InventoryItem",
        "crash": [
            # InventoryItem.java:5490-5501：沒有流體容器 false；空的 true；主要裝這種奶的 true。中間沒有 isFull
            r"public boolean isAvailableFluidContainer\(java\.lang\.String\);(?!" + N + r"FluidContainer\.isFull:)" + N + r"ifnonnull[^\n]*" + OP + "iconst_0" + OP + "ireturn" + OP + "aload_2" + OP
            + r"invokevirtual[^\n]*FluidContainer\.isEmpty:\(\)Z" + OP + r"ifeq[^\n]*" + OP + "iconst_1" + OP + "ireturn" + OP + "aload_1" + OP
            + r"invokestatic[^\n]*StringUtils\.isNullOrEmpty:" + N + r"getPrimaryFluid:" + N + r"getFluidTypeString:" + N + r"equalsIgnoreCase:\(Ljava/lang/String;\)Z" + OP
            + r"ifeq[^\n]*" + OP + "iconst_1" + OP + "ireturn" + OP + "iconst_0" + OP + r"ireturn\n",
        ],
    },
    {
        "name": "MDFX_MilkAnimalGuard（依賴：只掃主物品欄的清單）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            r"public java\.util\.ArrayList<zombie\.inventory\.InventoryItem> getAvailableFluidContainer\(java\.lang\.String\);" + N
            + r"// Method getAll:\(Ljava/util/function/Predicate;\)Ljava/util/ArrayList;",
        ],
    },
    {
        "name": "MDFX_MilkAnimalGuard（依賴：裝不裝得進去的判準）",
        "class": "zombie.entity.components.fluids.FluidContainer",
        "depends": [
            # canAddFluid（FluidContainer.java:898-910）：鎖住、沒開封、可否混合、黑白名單；不看滿不滿，也准許奶和水混
            r"public boolean canAddFluid\(zombie\.entity\.components\.fluids\.Fluid\);" + N + r"// Field inputLocked:Z" + N + r"// Field canPlayerEmpty:Z" + N
            + r"canBlendWith:" + N + r"// Field whitelist:" + N + r"FluidFilter\.allows:" + N + r"// Field blacklist:" + N + r"FluidFilter\.allows:",
            r"public boolean canPlayerEmpty\(\);" + N + r"// Method isMultiTileMoveable:\(\)Z" + N + r"// Field canPlayerEmpty:Z",
            r"public boolean isPureFluid\(zombie\.entity\.components\.fluids\.Fluid\);" + N + r"ArrayList\.size:\(\)I" + OP + "iconst_1" + OP + r"if_icmpne" + N + r"FluidInstance\.getFluid:" + N + "aload_1" + OP + "if_acmpne",
            r"public boolean isFull\(\);" + N + r"// float 1\.0E-4f",
            r"public boolean isEmpty\(\);",
        ],
    },
    {
        "name": "MDFX_MilkAnimalGuard（依賴：用名稱查流體）",
        "class": "zombie.entity.components.fluids.Fluid",
        "depends": [r"public static zombie\.entity\.components\.fluids\.Fluid Get\(java\.lang\.String\);"],
    },
    {
        "name": "MDFX_ConsolidateDrainableGuard",
        "file": "media/lua/shared/TimedActions/ISConsolidateDrainable.lua",
        "crash": [
            # :33 先扣來源、:35 才填目的物 → 目的物缺 setUsedDelta 時形成部分更新
            r"self\.drainable:setUsedDelta\(fromDelta\);",
            r"self\.intoItem:setUsedDelta\(intoDelta\);",
        ],
        "depends": [
            r"function\s+ISConsolidateDrainable:update\s*\(",
            r"function\s+ISConsolidateDrainable:complete\s*\(",
            # :61 是「vanilla 自己就要求 intoItem 是 DrainableComboItem」的依據
            # （canConsolidate 只在 DrainableComboItem.java:516），也是本補丁判準的立論
            r"self\.intoItem:canConsolidate\(\)",
        ],
        "exithint": [
            # 官方若在寫入前自己驗型別
            r'instanceof\(self\.intoItem,\s*"DrainableComboItem"\)',
        ],
    },
    {
        # 42.23.0 已退場：官方讓 complete 先呼叫 isValid
        "name": "MDFX_ClothingExtraGuard（已退場）",
        "file": "media/lua/shared/TimedActions/ISClothingExtraAction.lua",
        "retired": [
            LuaShape("function ISClothingExtraAction:createItemNew(item, newItem) if item == nil or newItem == nil then return nil end local visual = item:getVisual()"),
            LuaShape("function ISClothingExtraAction:complete() if not self:isValid() then return false end"),
            LuaShape("local newItem = self:createItem(self.item, self.extra) if newItem == nil then return false end"),
        ],
        "depends": [
            r"function\s+ISClothingExtraAction:complete\s*\(",
            # isValid 的同款判準，是本補丁抄的 vanilla 先例
            r"if not self\.item or self\.item:isBroken\(\) then return false end",
        ],
    },
    {
        "name": "MDFX_MoveablesActionGuard",
        "file": "media/lua/shared/Moveables/ISMoveablesAction.lua",
        "crash": [
            # :308 place 模式對 item 無條件解參考
            r"local worldSpriteName = item:getWorldSprite\(\);",
        ],
        "depends": [
            # 簽名要一致：wrapper 是按位置逐一轉交八個參數的
            r"function ISMoveablesAction:new\(character, square, mode, origSpriteName, object, direction, item, moveCursor \)",
        ],
        "exithint": [
            # 官方若在 place 分支的 gate 併入 item 檢查
            r'if o\.mode == "place" and item',
        ],
    },
    {
        "name": "MDFX_LockDoorsGuard",
        "file": "media/lua/shared/Vehicles/TimedActions/ISLockDoors.lua",
        "crash": [
            # :46 對 VehiclePart 做 ..（隔壁 :42 有 tostring，這行漏了）
            r"print\('part ' \.\. part \.\. ' has no door'\)",
        ],
        "depends": [
            r"function\s+ISLockDoors:complete\s*\(",
            # 預掃複製的就是這道判準（complete 迴圈裡唯一一處）
            r"if not part:getDoor\(\) then",
        ],
        "exithint": [
            # 官方若照 :42 的寫法補上 tostring
            r"'part ' \.\. tostring\(part\)",
        ],
    },
    {
        "name": "MDFX_GiveWaterAnimalGuard",
        "file": "media/lua/shared/TimedActions/Animals/ISGiveWaterToAnimal.lua",
        "crash": [
            # :102-105 server 時長 -1：new() 不碰動物與水容器，nil 也建得起動作，只剩 30 分鐘上限
            r"function ISGiveWaterToAnimal:getDuration\(\)\s*if isServer\(\) then\s*return -1",
            # :97-100 每 400 ms 模擬一次 update 事件
            r'emulateAnimEvent\(self\.netAction, period, "update", nil\)',
            # :82-85 update 分支第一行就對動物取值（update() :33 有同一行，所以連函式頭一起比）
            r'function ISGiveWaterToAnimal:animEvent\(event, parameter\)\s*if isServer\(\) then\s*'
            r'if event == "update" then\s*self\.animal:getStats\(\):remove\(CharacterStat\.THIRST',
            # :85-87 先扣口渴、再對水容器取值（:87 sendSyncEntity 只在 animEvent，update() :33-34 不會誤中）
            r"self\.animal:getStats\(\):remove\(CharacterStat\.THIRST, 0\.05 \* self\.animal:getThirstBoost\(\)\);\s*"
            r"self\.item:getFluidContainer\(\):removeFluid\(0\.05, false\);\s*self\.item:sendSyncEntity\(nil\)",
            # :76-78 complete 同樣無條件取值
            r'"id", self\.animal:getOnlineID\(\),',
        ],
        "depends": [
            r"function\s+ISGiveWaterToAnimal:animEvent\s*\(",
            r"function\s+ISGiveWaterToAnimal:complete\s*\(",
            # 補丁走的 vanilla 結束路徑（:91）
            r"self\.netAction:forceComplete\(\);",
        ],
        "exithint": [
            # 官方若補上動物或水容器的 nil 檢查
            r"if\s+not\s+self\.animal\s+then",
            r"if\s+not\s+self\.item\s+then",
        ],
    },
    # ── MDFX_AnimalCompleteGuard：四個動作在 server 只有 complete 碰動物 ──────────────
    {
        "name": "MDFX_AnimalCompleteGuard（牽繩）",
        "file": "media/lua/shared/TimedActions/Animals/ISAttachAnimalToPlayer.lua",
        "crash": [
            # complete :42（牽上）／:50（解開）對動物取值
            r"function ISAttachAnimalToPlayer:complete\(\)\s*if not self\.remove then\s*if self\.animal:getData\(\):getAttachedTree\(\) then",
            r"self\.character:getAttachedAnimals\(\):remove\(self\.animal\);\s*self\.animal:getData\(\):setAttachedPlayer\(nil\);",
            # 前提：server 端沒有 serverStart／animEvent 先碰動物
            r"\A(?![\s\S]*function ISAttachAnimalToPlayer:(?:serverStart|animEvent)\b)",
        ],
        "depends": [r"function\s+ISAttachAnimalToPlayer:complete\s*\("],
        "exithint": [r"if\s+not\s+self\.animal\s+then"],
    },
    {
        "name": "MDFX_AnimalCompleteGuard（拴樹）",
        "file": "media/lua/shared/TimedActions/Animals/ISAttachAnimalToTree.lua",
        "crash": [
            # complete :42（解開）／:47（拴上）對動物取值
            r"function ISAttachAnimalToTree:complete\(\)\s*if self\.remove then\s*self\.animal:getData\(\):setAttachedTree\(nil\);",
            r"self\.animal:getData\(\):setAttachedTree\(self\.tree\);",
            r"\A(?![\s\S]*function ISAttachAnimalToTree:(?:serverStart|animEvent)\b)",
        ],
        "depends": [r"function\s+ISAttachAnimalToTree:complete\s*\("],
        "exithint": [r"if\s+not\s+self\.animal\s+then"],
    },
    {
        "name": "MDFX_AnimalCompleteGuard（裝拖車）",
        "file": "media/lua/shared/TimedActions/Animals/ISAddAnimalInTrailer.lua",
        "crash": [
            # complete :76（從地上）對動物取值；:66（從手上）把動物交給 Java 的 addAnimalFromHandsInTrailer
            r'self\.vehicle:getAreaDist\("AnimalEntry", self\.animal:getSquare\(\):getX\(\)',
            r"self\.vehicle:addAnimalFromHandsInTrailer\(self\.animal, self\.character\)",
            r"\A(?![\s\S]*function ISAddAnimalInTrailer:(?:serverStart|animEvent)\b)",
        ],
        "depends": [r"function\s+ISAddAnimalInTrailer:complete\s*\("],
        "exithint": [r"function ISAddAnimalInTrailer:complete\(\)\s*if\s+not\s+self\.animal"],
    },
    {
        "name": "MDFX_AnimalCompleteGuard（手餵）",
        "file": "media/lua/shared/TimedActions/Animals/ISFeedAnimalFromHand.lua",
        "crash": [
            # complete :46 第一行就對動物取值
            r"function ISFeedAnimalFromHand:complete\(\)\s*self\.animal:getBehavior\(\):setBlockMovement\(false\);",
            r"\A(?![\s\S]*function ISFeedAnimalFromHand:(?:serverStart|animEvent)\b)",
        ],
        "depends": [r"function\s+ISFeedAnimalFromHand:complete\s*\("],
        "exithint": [r"if\s+not\s+self\.animal\s+then"],
    },
    # ── 農作物同步「有變才送」：crash 在這裡指「原版無條件重送的形狀」──────────
    {
        "name": "MDFX_FarmingSyncDedupe",
        "file": "media/lua/server/Farming/SPlantGlobalObject.lua",
        "crash": [
            # :43-56 / :58-87：本體裡 isServer() 只出現在結尾那三包、之後直接結束。
            # 補丁用 setfenv 讓本體的 isServer() 回 false 來擋三包——本體若多了別的
            # isServer() 用途或在三包之後加了程式，就會被一起擋掉／漏補，必須人工重核。
            r"(?s)function SPlantGlobalObject:stateFromIsoObject\(isoObject\)(?:(?!isServer\(|\nfunction ).)*?"
            r"if isServer\(\) then\s*isoObject:sendObjectChange\(IsoObjectChange\.NAME\)\s*"
            r"isoObject:sendObjectChange\(IsoObjectChange\.SPRITE\)\s*isoObject:transmitModData\(\)\s*end\s*end",
            r"(?s)function SPlantGlobalObject:stateToIsoObject\(isoObject\)(?:(?!isServer\(|\nfunction ).)*?"
            r"if isServer\(\) then\s*isoObject:sendObjectChange\(IsoObjectChange\.NAME\)\s*"
            r"isoObject:sendObjectChange\(IsoObjectChange\.SPRITE\)\s*isoObject:transmitModData\(\)\s*end\s*end",
            # :771-777 整個本體：補丁「不送」那條路只做 getIsoObject＋toModData，
            # 本體多了別的事就要跟著改
            r"function SPlantGlobalObject:saveData\(\)\s*local isoObject = self:getIsoObject\(\)\s*"
            r"if isoObject then\s*self:toModData\(isoObject:getModData\(\)\)\s*isoObject:transmitModData\(\)\s*end\s*end",
        ],
    },
    {
        "name": "MDFX_FarmingSyncDedupe（載入觸發 MOFarming）",
        "file": "media/lua/server/Map/MapObjects/MOFarming.lua",
        "crash": [
            # :126-137：枯作物與各作物 sprite 在每次 cell 載入時走 loadIsoObject
            r'MapObjects\.OnLoadWithSprite\("vegetation_farming_01_13", LoadDestroyed, PRIORITY\)',
            r"MapObjects\.OnLoadWithSprite\(farming_vegetableconf\.sprite\[typeOfSeed\], LoadPlant, PRIORITY\)",
        ],
    },
    {
        "name": "MDFX_FarmingSyncDedupe（定期觸發 SFarmingSystem）",
        "file": "media/lua/server/Farming/SFarmingSystem.lua",
        "crash": [
            # :127 EveryTenMinutes 每次都 checkPlant；:288-289 checkPlant2 最後無條件 saveData
            r"self:checkPlant\(\)\s*end",
            r"if sprite then luaObject:setSpriteName\(sprite\) end\s*luaObject:saveData\(\)",
        ],
    },
    # 基準另記「哪一株作物送的」靠作物表的身分：作物表就是全域物件的 modData 表、每個全域物件各建一張、
    # 伺服器每次 newObject 都 new（不重用）。任一條轉紅＝同格換作物可能沿用舊表，重種漏送的保護會無聲失效
    {
        "name": "MDFX_FarmingSyncDedupe（依賴：作物 Lua 表就是全域物件的 modData 表）",
        "file": "media/lua/server/Map/SGlobalObject.lua",
        "depends": [r"local o = globalObject:getModData\(\)\s*setmetatable\(o, self\)"],
    },
    {
        "name": "MDFX_FarmingSyncDedupe（Java 依賴：每個全域物件各建一張表）",
        "class": "zombie.globalObjects.GlobalObject",
        "depends": [r"J2SEPlatform\.newTable:\(\)Lse/krka/kahlua/vm/KahluaTable;\s+\d+: putfield\s+#\d+\s+// Field modData:"],
    },
    {
        "name": "MDFX_FarmingSyncDedupe（Java 依賴：伺服器每次 newObject 都 new，不重用）",
        "class": "zombie.globalObjects.SGlobalObjectSystem",
        "depends": [r"protected zombie\.globalObjects\.GlobalObject makeObject\(int, int, int\);\s+Code:\s+\d+: new\s+#\d+\s+// class zombie/globalObjects/SGlobalObject"],
    },
    {
        # GlobalObjectSystem.java:36-45：從方法開頭錨定——先查同座標、有就拋錯，否則直接 makeObject、登記並回傳這一個；
        # makeObject 之前不能有任何 areturn（例如物件池命中就提前回傳），整個方法只有結尾一個 areturn
        "name": "MDFX_FarmingSyncDedupe（Java 依賴：newObject 沒物件就直接 makeObject，不取回收物件）",
        "class": "zombie.globalObjects.GlobalObjectSystem",
        "depends": [
            r"public final zombie\.globalObjects\.GlobalObject newObject\(int, int, int\);\s+Code:\s+"
            r"0: aload_0\s+1: iload_1\s+2: iload_2\s+3: iload_3\s+4: invokevirtual\s+#\d+\s+// Method getObjectAt:\(III\)[^\n]*\s+"
            r"7: ifnull\s+\d+\s+10: new\s+#\d+\s+// class java/lang/IllegalStateException"
            r"(?:(?!areturn|\n  \S)[\s\S])*?\d+: athrow\s+"
            r"\d+: aload_0\s+\d+: iload_1\s+\d+: iload_2\s+\d+: iload_3\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method makeObject:\(III\)Lzombie/globalObjects/GlobalObject;\s+\d+: astore\s+4"
            r"(?:(?!areturn|\n  \S)[\s\S])*?\d+: aload\s+4\s+\d+: areturn\n(?!\s+\d+:)",
        ],
    },
    # ── 農作每 10 遊戲分鐘的全表檢查：每輪只取一次物件 ─────────────────────────
    {
        "name": "MDFX_FarmingCheckPlantOnce",
        "file": "media/lua/server/Farming/SFarmingSystem.lua",
        "crash": [
            # :236-251 整個本體：兩個迴圈每輪都先判空、再取一次（:240-241、:246-247）。
            # 補丁照抄這個本體、只拿掉第二次取值；本體一改就要人工確認照抄的版本仍相同
            r"function SFarmingSystem:checkPlant\(\)\s*--\s*local i = self:getLuaObjectCount\(\)\s*--\s*while i > 0 do\s*"
            r"for i=1,self:getLuaObjectCount\(\) do\s*if not self:getLuaObjectByIndex\(i\) then break end\s*"
            r"local luaObject = self:getLuaObjectByIndex\(i\)\s*if luaObject then self:checkPlant2\(luaObject\) end\s*end\s*"
            r"local i = self:getLuaObjectCount\(\)\s*while i > 0 do\s*if not self:getLuaObjectByIndex\(i\) then break end\s*"
            r"local luaObject = self:getLuaObjectByIndex\(i\)\s*if luaObject then self:plowFadeCheck\(luaObject\) end\s*"
            r"i = i - 1\s*end\s*end",
            # :127 EveryTenMinutes 每次都 checkPlant
            r"self:checkPlant\(\)\s*end",
        ],
        "depends": [
            r"function SFarmingSystem:checkPlant2\(luaObject\)",
            r"function SFarmingSystem:plowFadeCheck\(luaObject\)",
        ],
    },
    {
        "name": "MDFX_FarmingCheckPlantOnce（取物件每次跨到 Java）",
        "file": "media/lua/server/Map/SGlobalObjectSystem.lua",
        "crash": [
            # :44-46：每次呼叫都 getObjectByIndex＋getModData；改成快取的話補丁的效益就沒了
            r"function SGlobalObjectSystem:getLuaObjectByIndex\(index\)\s*"
            r"return self\.system:getObjectByIndex\(index-1\):getModData\(\)\s*end",
        ],
    },
    # ── 農作物存檔三件：時鐘備份（C）、時鐘錯位自癒（A）、GOS 瘦身（B）──────────
    {
        "name": "MDFX_FarmingClockBackup",
        "file": "media/lua/server/Farming/SFarmingSystem.lua",
        "crash": [
            # :11 讀不到 gos_farming.bin 時時鐘歸零
            r"o\.hoursElapsed = o\.hoursElapsed or 0",
        ],
        "depends": [
            # :27 時鐘只存在 GOS；:93 每遊戲小時 +1（備份排在這之後）；:586 原版 handler 在檔案載入時註冊
            r"self\.system:setModDataKeys\(\{'hoursElapsed'\}\)",
            r"self\.hoursElapsed = self\.hoursElapsed \+ 1",
            r"Events\.EveryTenMinutes\.Add\(EveryTenMinutes\)",
            r"self\.system:loadedWorldVersion\(\)",
        ],
    },
    {
        "name": "MDFX_FarmingClockBackup（系統建立時機）",
        "file": "media/lua/server/Map/SGlobalObjectSystem.lua",
        "depends": [
            # instance 在 OnSGlobalObjectSystemInit 建立；本補丁的 handler 註冊在它之後
            r"local function OnSGlobalObjectSystemInit\(luaClass\)\s*luaClass\.instance = luaClass:new\(\)",
            r"Events\.OnSGlobalObjectSystemInit\.Add\(function\(\) OnSGlobalObjectSystemInit\(luaClass\) end\)",
        ],
    },
    {
        "name": "MDFX_FarmingStallHeal",
        "file": "media/lua/server/Farming/SPlantGlobalObject.lua",
        "crash": [
            # :43-56 stateFromIsoObject 沒有時鐘補救（本體不出現 lastWaterHour）
            r"(?s)function SPlantGlobalObject:stateFromIsoObject\(isoObject\)(?:(?!lastWaterHour|\nfunction ).)*?\nend",
        ],
        "formula": [
            # :66-74 補救的觸發與重設方式，本補丁照抄
            r"if self\.lastWaterHour and self\.lastWaterHour > SFarmingSystem\.instance\.hoursElapsed then",
            r'getCore\(\):getDebug\(\) and getDebugOptions\(\):getBoolean\("Cheat\.Farming\.FastGrow"\) then\s*'
            r"self\.nextGrowing = SFarmingSystem\.instance\.hoursElapsed \+ 1\s*else\s*"
            r"self\.nextGrowing = SFarmingSystem\.instance\.hoursElapsed \+ farming_vegetableconf\.props\[self\.typeOfSeed\]\.timeToGrow",
            r"self\.lastWaterHour = SFarmingSystem\.instance\.hoursElapsed\s*self:noise\('reset lastWaterHour/nextGrowing",
        ],
    },
    {
        "name": "MDFX_FarmingStallHeal（生長判斷與下雨）",
        "file": "media/lua/server/Farming/SFarmingSystem.lua",
        "crash": [
            # :278 時鐘錯位的作物永遠過不了這行；:309 下雨把 lastWaterHour 改成新時鐘、讓原版補救失效
            r"if luaObject\.nextGrowing and self\.hoursElapsed >= luaObject\.nextGrowing then",
            r"luaObject\.lastWaterHour = self\.hoursElapsed",
        ],
        "depends": [
            r"function SFarmingSystem:checkPlant2\(luaObject\)",
        ],
    },
    {
        "name": "MDFX_FarmingStallHeal（LIMIT 的公式來源）",
        "file": "media/lua/server/Farming/farming_vegetableconf.lua",
        "formula": [
            # :79 offset ±12；:86、:108 倍率 1/FarmingSpeedNew（最小 0.1 在 SandboxOptions.java:232，本腳本查不到 Java）
            r"return ZombRand\(25\)-12",
            r"nextTime = nextTime \* calcNextTimeFactor\(\)",
            r"nextTime = nextTime / sandboxTime",
            # :284-285 rotTime；:297 timeToGrow + 三個修正項；:356、:360 badPlant
            r"local rotTime = prop\.rotTime or math\.floor\(prop\.timeToGrow/2\)",
            r"calcNextGrowing\(nextGrowing, prop\.timeToGrow \+ water \+ waterMax \+ diseaseLvl\)",
            r"calcNextGrowing\(nextGrowing, 30\)",
            r"calcNextGrowing\(nextGrowing, 50\)",
            # 三個修正項合計 < 50：calcWater 的「差 10% 以內」分支、calcDisease 的 < 30 分支
            r"elseif waterLvl >= math\.floor\(waterMin /  1\.10\) then\s*return waterMin - waterLvl;",
            r"elseif diseaseLvl < 30 then\s*return diseaseLvl;",
        ],
        "depends": [
            # 遠期判斷只在這五個排程函式都出自本檔時啟用（getFilenameOfClosure 比對來源）
            r"function calcNextGrowing\(nextGrowing, nextTime\)",
            r"function calcNextTimeFactor\(\)",
            r"function randomGrowthOffset\(\)",
            r"function badPlant\(water, waterMax, diseaseLvl, plant, nextGrowing, updateNbOfGrow\)",
            r"farming_vegetableconf\.grow = function\(planting, nextGrowing, updateNbOfGrow\)",
        ],
    },
    {
        "name": "MDFX_FarmingGosPrune（重新登記缺口）",
        "file": "media/lua/server/Map/MapObjects/MOFarming.lua",
        "crash": [
            # 原版沒替 trampledSprite 註冊 OnLoad → 失去登記的踩爛／已收成作物回不來
            r"\A(?![\s\S]*trampledSprite)",
        ],
        "depends": [
            # 本補丁 priority 6 要高於原版的 5，dead／rotten 才會先重建、再由原版 LoadPlant 同步
            r"local PRIORITY = 5",
            r"MapObjects\.OnLoadWithSprite\(farming_vegetableconf\.deadSprite\[typeOfSeed\], LoadPlant, PRIORITY\)",
        ],
    },
    {
        "name": "MDFX_FarmingGosPrune（移出期間原版不做的事）",
        "file": "media/lua/server/Farming/SFarmingSystem.lua",
        "crash": [
            # :265 destroyed／harvested 直接 return；:267-270 dead／rotten 只有 1/5000 變 destroyed；
            # :256 plowFadeCheck 沒載入就 return；:133、:147 水量／健康只處理活的
            r'if \(not luaObject\) or \(luaObject\.state == "destroyed"\) or \(luaObject\.state == "harvested"\) then return end',
            r"if \(not\s+luaObject:isAlive\(\)\) and ZombRand\(5000\) == 0 then\s*luaObject:destroyThis\(\)\s*return\s*end",
            r"(?s)function SFarmingSystem:plowFadeCheck\(luaObject\)(?:(?!\nfunction ).)*?local square = luaObject:getSquare\(\)\s*if not square then return end",
            r"function SFarmingSystem:lowerWaterLvlAndUpDisease\(\)\s*for i=1,self:getLuaObjectCount\(\) do\s*local luaObject = self:getLuaObjectByIndex\(i\)\s*if luaObject:isAlive\(\) then",
            r'if luaObject:isAlive\(\) and luaObject\.state ~= "plow" then',
            # :400-404 伴生作物擋病蟲害只看鄰格 nbOfGrow >= 3 與 *Bane、不看 state → 這類不移出
            r"if luaObject2\.nbOfGrow >= 3 then\s*local prop2 = farming_vegetableconf\.props\[luaObject2\.typeOfSeed\]\s*"
            r"if prop2\.aphidsBane then aphidsBane = true end\s*if prop2\.fliesBane then fliesBane = true end\s*"
            r"if prop2\.slugsBane then slugsBane = true end",
        ],
        "formula": [
            # 比對用的 26 個鍵（SFarmingSystem.lua:30-34），本補丁的 KEYS 照抄
            r"self\.system:setObjectModDataKeys\(\{\s*'state', 'nbOfGrow', 'typeOfSeed', 'fertilizer', 'mildewLvl',\s*"
            r"'aphidLvl', 'fliesLvl', 'slugsLvl', 'hasWeeds',  'waterLvl', 'waterNeeded', 'waterNeededMax',\s*"
            r"'lastWaterHour', 'nextGrowing', 'hasSeed', 'hasVegetable',\s*"
            r"'health', 'badCare', 'exterior', 'spriteName', 'objectName', 'cursed', 'compost', 'bonusYield', 'naturalLight',\s*"
            r"'owner'\}\)",
        ],
    },
    {
        "name": "MDFX_FarmingGosPrune（作物物件）",
        "file": "media/lua/server/Farming/SPlantGlobalObject.lua",
        "crash": [
            # :47 stateFromIsoObject 用 IsoObject 的 spriteName 欄位（setSpriteFromName 不更新它）→ 本補丁不走它
            r"self\.spriteName = isoObject:getSpriteName\(\)",
        ],
        "depends": [
            r'return self\.state ~= "destroyed" and self\.state ~= "dead" and self\.state ~= "rotten" and self\.state ~= "harvested"',
            r"function SPlantGlobalObject:initNew\(\)",
            r"function SPlantGlobalObject:fromModData\(modData\)",
            # :779-813 原版只寫 KEYS 那 26 個鍵（加兩個舊式補值）：本補丁在原版時只比 KEYS，多寫一鍵就要回頭改
            r"function SPlantGlobalObject:fromModData\(modData\)[ \t\r]*\n"
            r"(?:[ \t]*(?:--[^\n]*|self\.(?:state|nbOfGrow|typeOfSeed|fertilizer|mildewLvl|aphidLvl|fliesLvl|slugsLvl|hasWeeds|"
            r"naturalLight|waterLvl|waterNeeded|waterNeededMax|lastWaterHour|nextGrowing|hasSeed|hasVegetable|cursed|compost|"
            r"bonusYield|health|badCare|exterior|spriteName|objectName|owner) = modData\.[^\n]*)\n)+"
            r"[ \t]*if not self\.spriteName then[^\n]*\n[ \t]*self\.spriteName = farming_vegetableconf\.getSpriteName\(self\)[ \t\r]*\n"
            r"[ \t]*end[ \t\r]*\n"
            r"[ \t]*if not self\.objectName then[^\n]*\n[ \t]*self\.objectName = farming_vegetableconf\.getObjectName\(self\)[ \t\r]*\n"
            r"[ \t]*end[ \t\r]*\n"
            r"end",
        ],
    },
    {
        "name": "MDFX_FarmingGosPrune（sprite 分組）",
        "file": "media/lua/server/Farming/farming_vegetableconf.lua",
        "depends": [
            r'if plant\.state == "destroyed" or plant\.state == "harvested" then\s*spriteType = "trampledSprite"',
            r'elseif plant\.state == "dead" or plant\.state == "rotten" then\s*spriteType = "deadSprite"',
        ],
    },
    {
        "name": "MDFX_FarmingGosPrune（GOS 基底）",
        "file": "media/lua/server/Map/SGlobalObjectSystem.lua",
        "depends": [
            # :95-102 移除會通知客戶端；:143-147 重新登記的建立順序，本補丁照抄
            r"self:removeLuaObjectOnClient\(luaObject\)\s*self\.system:removeObject\(luaObject\.globalObject\)",
            r"local globalObject = self\.system:newObject\(square:getX\(\), square:getY\(\), square:getZ\(\)\)\s*"
            r"local luaObject = self:newLuaObject\(globalObject\)\s*luaObject:stateFromIsoObject\(isoObject\)",
            r"function SGlobalObjectSystem:getIsoObjectOnSquare\(square\)",
        ],
    },
    {
        "name": "MDFX_FarmingGosPrune（前提：GOS 清單只在尾端新增、移除時後面左移）",
        "class": "zombie.globalObjects.GlobalObjectSystem",
        "depends": [
            # GlobalObjectSystem.java:41、:53：一輪由後往前走，才不會漏掉這輪開始時就在的作物
            r"public final zombie\.globalObjects\.GlobalObject newObject\(int, int, int\);" + N
            + r"// Method java/util/ArrayList\.add:\(Ljava/lang/Object;\)Z",
            r"public final void removeObject\(zombie\.globalObjects\.GlobalObject\)" + N
            + r"// Method java/util/ArrayList\.remove:\(Ljava/lang/Object;\)Z",
            # 沒有插入到中間、覆寫、交換或重排的寫法
            NO_LIST_REORDER,
        ],
    },
    {
        # objects 是 protected（GlobalObjectSystem.java:14），子類別也碰得到
        "name": "MDFX_FarmingGosPrune（前提：子類別不插入或重排 GOS 清單）",
        "class": "zombie.globalObjects.SGlobalObjectSystem",
        "depends": [NO_LIST_REORDER],
    },
    {
        "name": "MDFX_FarmingGosPrune（前提：EveryTenMinutes 與同一幀的 OnTick 先後）",
        "class": "zombie.gameStates.IngameState",
        "depends": [
            # IngameState.java:1558、:1562：UpdateStuff（→ GameTime.update → EveryTenMinutes）先於 onTick；開輪那一幀不走
            r"// Method UpdateStuff:\(\)V" + N + r"// Method onTick:\(\)V",
            r"public void UpdateStuff\(\);" + N + r"// Method zombie/GameTime\.update:\(Z\)V",
            r"private void onTick\(\);" + N + r"// String OnTick\n" + N
            + r"// Method zombie/Lua/LuaEventManager\.triggerEvent:\(Ljava/lang/String;Ljava/lang/Object;\)V",
        ],
    },
    {
        "name": "MDFX_FarmingGosPrune（前提：GameTime.update 觸發 EveryTenMinutes）",
        "class": "zombie.GameTime",
        "depends": [
            r"public void update\(boolean\);" + N + r"// String EveryTenMinutes\s+\d+: invokestatic\s+#\d+\s+"
            r"// Method zombie/Lua/LuaEventManager\.triggerEvent:\(Ljava/lang/String;\)V",
        ],
    },
    {
        "name": "農作物存檔三件（Java：GOS 存檔緩衝區只有 10 MiB）",
        "class": "zombie.iso.SliceY",
        "crash": [
            # SliceY.java:10：所有 GOS 系統共用的存檔緩衝區固定 10,485,760 byte，農作物系統寫超過就丟 BufferOverflowException。
            # 轉紅＝官方加大或改寫緩衝區，回頭評估 GosPrune／ClockBackup／StallHeal 退場
            r"static \{\};\s+Code:\s+\d+: ldc\s+#\d+\s+// int 10485760\s+\d+: invokestatic\s+#\d+\s+"
            r"// Method java/nio/ByteBuffer\.allocate:\(I\)Ljava/nio/ByteBuffer;\s+\d+: putstatic\s+#\d+\s+// Field SliceBuffer:Ljava/nio/ByteBuffer;",
        ],
    },
    {
        "name": "農作物存檔三件（Java：先截斷檔案才寫緩衝區）",
        "class": "zombie.globalObjects.SGlobalObjectSystem",
        "crash": [
            # save()（42.22.2 SGlobalObjectSystem.java:273-298）：先 new FileOutputStream（gos_*.bin 截成 0 byte）才 save(ByteBuffer)，
            # 溢出的例外被吞，檔案留在 0 byte。轉紅＝官方改成先寫暫存檔或先寫緩衝區，回頭評估退場
            r"public void save\(\);(?:(?!\n  \S)[\s\S])*?// Method java/io/FileOutputStream\.\"<init>\":\(Ljava/io/File;\)V"
            r"(?:(?!\n  \S)[\s\S])*?// Method save:\(Ljava/nio/ByteBuffer;\)V",
        ],
    },
    {
        "name": "MDFX_ModOptionsPersist（存讀）",
        "file": "media/lua/client/PZAPI/ModOptions.lua",
        "crash": [
            # :286-288 OtherOptions 寫回不加換行 → 黏成一行
            r"for i, line in ipairs\(PZAPI\.ModOptions\.OtherOptions\) do\s*fileOutput:write\(line\)\s*end",
            # :304-305 黏行只看第一筆的 modid／optid；:330 對不上的行原樣收進 OtherOptions
            r'local t = luautils\.split\(line, "\|"\)\s*'
            r"if PZAPI\.ModOptions\.Dict\[t\[2\]\] ~= nil and PZAPI\.ModOptions\.Dict\[t\[2\]\]\.dict\[t\[3\]\] ~= nil then",
            r"table\.insert\(PZAPI\.ModOptions\.OtherOptions, line\)",
        ],
        "depends": [
            r"function PZAPI\.ModOptions:save\(\)",
            r"function PZAPI\.ModOptions:load\(\)",
            # load 第一行換新表＝本補丁判斷「還沒 load 過」的依據；檔名與開檔方式
            r"function PZAPI\.ModOptions:load\(\)\s*local stringtoboolean = \{[^}]*\}\s*PZAPI\.ModOptions\.OtherOptions = \{\}",
            # 讀寫都走 GameFile.MOD_OPTIONS（Lua/ModOptions.ini）；不能接受一讀一寫落在不同根
            r"(?s)GameFile\.MOD_OPTIONS:writer\(\).*?iter\(GameFile\.MOD_OPTIONS:lines\(\)\)",
            # :320 舊 combobox 行寫進同 id 選項的 .selected（MiniMap 遷移訊號，兩次 load 都要照舊）
            r"PZAPI\.ModOptions\.Dict\[t\[2\]\]\.dict\[t\[3\]\]\.selected = tonumber\(t\[4\]\)",
        ],
        "formula": [
            # 七種型別與值的寫法（:264-281）；多了型別或改了格式，黏行切分與存後核對尾行（optionLine）都要跟著改，
            # 否則每次存檔都被當成寫到一半、備份不再更新
            r'local data = option\.type \.\. "\|" \.\. options\.modOptionsID \.\. "\|" \.\. option\.id \.\. "\|"',
            r'if option\.type == "textentry" or option\.type == "tickbox" or option\.type == "slider" then',
            r'elseif option\.type == "multipletickbox" then\s*for _, v in ipairs\(option\.values\) do\s*'
            r'data = data \.\. tostring\(v\.value\) \.\. " "',
            r'elseif option\.type == "combobox" then\s*data = data \.\. tostring\(option\.selected\)',
            r'elseif option\.type == "colorpicker" then\s*data = data \.\. tostring\(option\.color\.r\) \.\. " " \.\. '
            r'tostring\(option\.color\.g\) \.\. " " \.\. tostring\(option\.color\.b\) \.\. " " \.\. tostring\(option\.color\.a\)',
            r'elseif option\.type == "keybind" then(?:(?!elseif)[\s\S])*?data = data \.\. tostring\(tonumber\(option\.key\)\)',
        ],
        "exithint": [
            # 官方若在寫回 OtherOptions 時補換行
            r'fileOutput:write\(line \.\. "\\r\\n"\)',
        ],
    },
    {
        "name": "MDFX_ModOptionsPersist（主選單清空）",
        "file": "media/lua/client/OptionScreens/MainOptions.lua",
        "crash": [
            # :409-411 沒有 MOD 選項就不 load；:3761 apply 無條件 save（42.22.2 行號）
            r"if #PZAPI\.ModOptions\.Data ~= 0 then\s*self:addModOptionsPanel\(\)\s*end",
            r"getCore\(\):saveOptions\(\)\s*PZAPI\.ModOptions:save\(\)",
        ],
        "depends": [
            # load 只在 MOD 頁建立時呼叫（:2791）
            r"function MainOptions:addModOptionsPanel\(\)\s*PZAPI\.ModOptions:load\(\)",
        ],
    },
    {
        "name": "MDFX_ModOptionsPersist（安裝時機：MainOptions 只在事件裡建立）",
        "file": "media/lua/client/OptionScreens/MainScreen.lua",
        "depends": [
            r"self\.mainOptions:create\(\);",
            r"Events\.OnMainMenuEnter\.Add\(LoadMainScreenPanel\);",
            r"Events\.OnGameStart\.Add\(LoadMainScreenPanelIngame\);",
        ],
    },
    {
        "name": "MDFX_ModOptionsPersist（主檔入口：GameFile）",
        "class": "zombie.Lua.GameFile",
        "depends": [
            # 安裝條件要求 MOD_OPTIONS 有 lines／writer／exists；少一個線上就印 NOT installed
            r"public static final zombie\.Lua\.GameFile MOD_OPTIONS;",
            r"public java\.util\.List<java\.lang\.String> lines\(\);",
            r"public zombie\.Lua\.LuaManager\$GlobalObject\$LuaFileWriter writer\(\);",
            r"public boolean exists\(\);",
        ],
    },
    {
        "name": "MDFX_ModOptionsPersist（備份入口：getModStorage）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static zombie\.Lua\.ModStorage getModStorage\(\);",
        ],
    },
    {
        "name": "MDFX_ModOptionsPersist（42.22 舊備份靠 ModStorage 回讀舊根）",
        "class": "zombie.Lua.ModStorage",
        "depends": [
            # 舊根＝Zomboid/Lua/（getLuaCacheDir）；轉紅要人工核對舊根回讀與現行根優先的順序（42.22 的備份靠這段才讀得到）
            r"static zombie\.Lua\.ModStorage forMod\(java\.lang\.String\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/Lua/LuaManager\.getLuaCacheDir:",
            r"private java\.io\.File existingFile\(java\.lang\.String\);(?:(?!\n  \S)[\s\S])*?// Method legacyFile:",
            # exists 與 reader 都走 existingFile：readBackup 先問 exists 才開 reader，兩者要看同一組根
            r"public boolean exists\(java\.lang\.String\);\s+Code:\s+\d+: aload_0\s+\d+: aload_1\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method existingFile:",
            r"public java\.io\.BufferedReader reader\(java\.lang\.String\);\s+Code:\s+\d+: aload_0\s+\d+: aload_1\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method existingFile:",
            r"public zombie\.Lua\.LuaManager\$GlobalObject\$LuaFileWriter writer\(java\.lang\.String\);",
        ],
    },
    {
        "name": "MDFX_StaleRoomGuard（爆點：ParameterFirearmRoomSize）",
        "class": "zombie.audio.parameters.ParameterFirearmRoomSize",
        "crash": [
            # getRoomSize（ParameterFirearmRoomSize.java:38-39）：getRoomDef() 的回傳值直接 getArea()，中間沒有 null 檢查
            r"// Method zombie/iso/areas/IsoRoom\.getRoomDef:\(\)Lzombie/iso/RoomDef;\s+\d+: invokevirtual #\d+\s+"
            r"// Method zombie/iso/RoomDef\.getArea:\(\)I",
        ],
        "exithint": [
            # 官方若先檢查 getRoomDef() 的回傳值，兩個呼叫之間會多出 dup／astore／ifnull 之類的指令
            r"// Method zombie/iso/areas/IsoRoom\.getRoomDef:\(\)Lzombie/iso/RoomDef;\s+\d+: (?:dup|astore|ifnull|ifnonnull)",
        ],
    },
    {
        # 42.21 官方已修成因；補丁（沒有失效格子時不做事）留著當 regression 保險
        "name": "MDFX_StaleRoomGuard（成因已由官方修正：WorldRegionToMetaGrid）",
        "class": "zombie.iso.areas.isoregion.metagrid.WorldRegionToMetaGrid",
        "retired": [
            # removeUserDefinedBuildingsFromCell：移除自建建築前先把它覆蓋的所有 chunk 標成 dirty
            r"private int removeUserDefinedBuildingsFromCell\(int, int\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method markBuildingChunksDirty:\(Lzombie/iso/BuildingDef;\)V",
            # updateSquares 重設 dirty chunk 的每一格（官方修正靠它生效）
            r"private void updateSquares\(\);(?:(?!\n  \S)[\s\S])*?// Method chunkIsDirty:\(Lzombie/iso/IsoChunk;\)Z",
        ],
    },
    {
        "name": "MDFX_StaleRoomGuard（前提：房間只在區域資料交換後重建）",
        "class": "zombie.iso.areas.isoregion.IsoRegions",
        "depends": [
            # update（IsoRegions.java:206-214）：先交換 DataRoot，再 clientProcessBuildings——本補丁靠交換偵測重建
            r"public static void update\(\);(?:(?!\n  \S)[\s\S])*?IsoRegionWorker\.getRootBuffer:(?:(?!\n  \S)[\s\S])*?"
            r"IsoRegionWorker\.setRootBuffer:(?:(?!\n  \S)[\s\S])*?DataRoot\.clientProcessBuildings:\(\)V",
            r"public static zombie\.iso\.areas\.isoregion\.data\.DataChunk getDataChunk\(int, int\);",
        ],
    },
    {
        "name": "MDFX_StaleRoomGuard（前提：玩家更新在房間重建之前）",
        "class": "zombie.iso.IsoWorld",
        "depends": [
            # updateWorld（IsoWorld.java:2935-2937）：IsoCell.update（爆點）→ IsoRegions.update（重建），OnTick 在這之後
            r"private void updateWorld\(\);\s+Code:\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field currentCell:Lzombie/iso/IsoCell;\s+"
            r"\d+: invokevirtual #\d+\s+// Method zombie/iso/IsoCell\.update:\(\)V\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method zombie/iso/areas/isoregion/IsoRegions\.update:\(\)V",
        ],
    },
    {
        "name": "MDFX_StaleRoomGuard（依賴：IsoGridSquare）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            r"public zombie\.iso\.areas\.IsoRoom getRoom\(\);",
            r"public void setRoomID\(long\);",
            r"public void RecalcProperties\(\);",
        ],
    },
    {
        "name": "MDFX_StaleRoomGuard（依賴：IsoRoom）",
        "class": "zombie.iso.areas.IsoRoom",
        "depends": [
            r"public zombie\.iso\.RoomDef getRoomDef\(\);",
        ],
    },
    {
        "name": "MDFX_StaleRoomGuard（依賴：IsoMetaGrid）",
        "class": "zombie.iso.IsoMetaGrid",
        "depends": [
            r"public zombie\.iso\.RoomDef getRoomAt\(int, int, int\);",
        ],
    },
    {
        "name": "MDFX_HutchNullSlotGuard（爆點：IsoHutch.removeFromWorld；42.22 官方已判 null）",
        "class": "zombie.iso.objects.IsoHutch",
        "retired": [
            # 42.22.2 removeFromWorld（IsoHutch.java:1016-1025）：values() 的每個值先判 null 才 removeFromUpdateLists。
            # 42.21.0（:983-990）沒有這個判斷，客戶端卸載雞舍時 NPE 斷線。轉紅＝官方撤回，崩潰保護又要靠補丁
            r"public void removeFromWorld\(\);(?:(?!\n  \S)[\s\S])*?// class zombie/characters/animals/IsoAnimal\s+"
            r"\d+: astore_2\s+\d+: aload_2\s+\d+: (?:ifnull|ifnonnull)",
        ],
        "depends": [
            # 清 null 的唯一路徑：removeAnimal 以動物的 hutchPosition（int）自動裝箱 remove（IsoHutch.java:538-544）
            r"public void removeAnimal\(zombie\.characters\.animals\.IsoAnimal\);(?:(?!\n  \S)[\s\S])*?"
            r"AnimalData\.getHutchPosition:\(\)I\s+\d+: invokestatic\s+#\d+\s+// Method java/lang/Integer\.valueOf:\(I\)Ljava/lang/Integer;\s+"
            r"\d+: invokevirtual #\d+\s+// Method java/util/HashMap\.remove:",
            # removeAnimal 尾端的 sendAnimalUpdate 只在伺服器送封包（:685-686），客戶端呼叫不會送出任何東西
            r"private void sendAnimalUpdate\(zombie\.characters\.animals\.IsoAnimal\);\s+Code:\s+\d+: getstatic\s+#\d+\s+"
            r"// Field zombie/network/GameServer\.server:Z\s+\d+: ifeq",
            r"public java\.util\.HashMap<java\.lang\.Integer, zombie\.characters\.animals\.IsoAnimal> getAnimalInside\(\);",
            r"public zombie\.characters\.animals\.IsoAnimal getAnimal\(java\.lang\.Integer\);",
            r"public zombie\.iso\.objects\.IsoDeadBody getDeadBody\(java\.lang\.Integer\);",
            r"public boolean isSlave\(\);",
        ],
    },
    {
        "name": "MDFX_HutchNullSlotGuard（成因：客戶端同步寫入 null）",
        "class": "zombie.characters.NetworkPlayerAI",
        "crash": [
            # parse(AnimalPacket)（NetworkPlayerAI.java:370-372）：對動物目前的格 put(格, null)
            r"public void parse\(zombie\.network\.packets\.character\.AnimalPacket\);(?:(?!\n  \S)[\s\S])*?"
            r"aconst_null\s+\d+: invokevirtual #\d+\s+// Method java/util/HashMap\.put:",
        ],
    },
    {
        "name": "MDFX_HutchNullSlotGuard（成因：requested 回應先放 null）",
        "class": "zombie.network.packets.character.AnimalUpdatePacket",
        "crash": [
            # parse（AnimalUpdatePacket.java:192-195）：put(格, null) 後 addAnimalInside(animal, false) 的回傳被丟掉
            r"public void parse\(zombie\.core\.network\.ByteBufferReader, zombie\.network\.IConnection\);(?:(?!\n  \S)[\s\S])*?"
            r"aconst_null\s+\d+: invokevirtual #\d+\s+// Method java/util/HashMap\.put:[^\n]*\n\s+\d+: pop\s+"
            r"\d+: aload\s+\d+\s+\d+: aload\s+\d+\s+\d+: iconst_0\s+\d+: invokevirtual #\d+\s+"
            r"// Method zombie/iso/objects/IsoHutch\.addAnimalInside:\(Lzombie/characters/animals/IsoAnimal;Z\)Z\s+\d+: pop",
        ],
    },
    {
        "name": "MDFX_HutchNullSlotGuard（依賴：雞舍登記）",
        "class": "zombie.Lua.MapObjects",
        "depends": [
            # 依圖塊名分派的載入回呼（MapObjects.java:163-182）
            r"public static void OnLoadWithSprite\(se\.krka\.kahlua\.vm\.KahluaTable, se\.krka\.kahlua\.vm\.LuaClosure, int\);",
        ],
    },
    {
        "name": "MDFX_HutchNullSlotGuard（依賴：客戶端載入 chunk 時分派 MapObjects）",
        "class": "zombie.iso.IsoChunk",
        "depends": [
            r"// Method zombie/Lua/MapObjects\.loadGridSquare:\(Lzombie/iso/IsoGridSquare;\)V",
        ],
    },
    {
        "name": "MDFX_HutchNullSlotGuard（依賴：建造中新增的雞舍觸發 OnObjectAdded）",
        "class": "zombie.network.packets.AddItemToMapPacket",
        "depends": [
            r"public void processClient\(zombie\.core\.raknet\.UdpConnection\);(?:(?!\n  \S)[\s\S])*?// String OnObjectAdded",
        ],
    },
    {
        "name": "MDFX_HutchNullSlotGuard（依賴：封包解析到的雞舍＝格上第一個 IsoHutch）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            r"public zombie\.iso\.objects\.IsoHutch getHutch\(\);",
        ],
    },
    {
        "name": "MDFX_HutchNullSlotGuard（依賴：雞舍圖塊定義）",
        "file": "media/lua/shared/Definitions/animal/HutchDefinitions.lua",
        "depends": [
            r'HutchDefinitions\.hutchs\["hutchhen"\]\.baseSprite\s*=\s*"[^"]+"',
            r'table\.insert\(HutchDefinitions\.hutchs\["hutchhen"\]\.extraSprites,\s*\{[^}]*sprite\s*=',
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（爆點：CGlobalObjectSystem:newLuaObjectAt）",
        "file": "media/lua/client/Map/CGlobalObjectSystem.lua",
        "crash": [
            # :69-72 不看同座標是否已有物件就 newObject（Java 拋 already an object at，Kahlua 回 nil 繼續跑）
            r"function CGlobalObjectSystem:newLuaObjectAt\(x, y, z\)\s*local globalObject = self\.system:newObject\(x, y, z\)"
            r"\s*return self:newLuaObject\(globalObject\)\s*end",
        ],
        "depends": [
            r'CGlobalObjectSystem = ISBaseObject:derive\("CGlobalObjectSystem"\)',
            # wrapper 以 self.system:getObjectAt 查既有物件、診斷帶 self.systemName（CGlobalObjectSystem:new 設定）
            r"o\.system = system",
            r"o\.systemName = name",
        ],
        "exithint": [
            # 官方若讓 newLuaObjectAt 先查同座標，函式本體會出現 getObjectAt
            r"function CGlobalObjectSystem:newLuaObjectAt\(x, y, z\)(?:(?!\nend)[\s\S])*?getObjectAt",
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（第二條錯誤：CGlobalObject.new 對 nil 取 getModData）",
        "file": "media/lua/client/Map/CGlobalObject.lua",
        "crash": [
            r"function CGlobalObject:new\(luaSystem, globalObject\)(?:(?!\nend)[\s\S])*?local o = globalObject:getModData\(\)",
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（依賴：農作物系統走基底的 newLuaObjectAt）",
        "file": "media/lua/client/Farming/CFarmingSystem.lua",
        "depends": [
            # 整檔沒有 newLuaObjectAt＝走 CGlobalObjectSystem 的版本，本修復包得到（正式服的重複新增都是農作物）
            r"\A(?![\s\S]*newLuaObjectAt)",
            r'CFarmingSystem = CGlobalObjectSystem:derive\("CFarmingSystem"\)',
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（Java：newObject 同座標已有物件就拋錯）",
        "class": "zombie.globalObjects.GlobalObjectSystem",
        "crash": [
            # GlobalObjectSystem.java:36-45
            r"public final zombie\.globalObjects\.GlobalObject newObject\(int, int, int\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method getObjectAt:\(III\)Lzombie/globalObjects/GlobalObject;\s+\d+: ifnull\s+\d+\s+"
            r"\d+: new\s+#\d+\s+// class java/lang/IllegalStateException",
        ],
        "depends": [
            r"public final zombie\.globalObjects\.GlobalObject getObjectAt\(int, int, int\);",
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（Java：Lua 失敗後照樣把封包內容寫進既有物件＝零行為差異的前提）",
        "class": "zombie.globalObjects.CGlobalObjectSystem",
        "depends": [
            # CGlobalObjectSystem.java:34-50：pcall newLuaObjectAt 的結果不看，接著 getObjectAt＋逐鍵 rawset
            r"public void receiveNewLuaObjectAt\(int, int, int, se\.krka\.kahlua\.vm\.KahluaTable\);"
            r"(?:(?!\n  \S)[\s\S])*?// String newLuaObjectAt(?:(?!\n  \S)[\s\S])*?LuaCaller\.pcall:[^\n]*\n\s+\d+: pop"
            r"(?:(?!\n  \S)[\s\S])*?// Method getObjectAt:\(III\)Lzombie/globalObjects/GlobalObject;"
            r"(?:(?!\n  \S)[\s\S])*?KahluaTable\.rawset:",
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（Java：依賴 GlobalObject.getModData）",
        "class": "zombie.globalObjects.GlobalObject",
        "depends": [
            r"public se\.krka\.kahlua\.vm\.KahluaTable getModData\(\);",
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（成因：新增封包廣播給每條連線，不看連線狀態）",
        "class": "zombie.globalObjects.SGlobalObjectNetwork",
        "crash": [
            # SGlobalObjectNetwork.java:39-61：取出連線後直接 startPacket，沒有任何狀態判斷
            r"private static void sendPacket\(java\.nio\.ByteBuffer\);(?:(?!\n  \S)[\s\S])*?"
            r"// class zombie/core/raknet/UdpConnection\s+\d+: astore_2\s+\d+: aload_2\s+"
            r"\d+: invokevirtual #\d+\s+// Method zombie/core/raknet/UdpConnection\.startPacket:",
        ],
        "exithint": [
            # 官方若只廣播給已拿到清單／已完整連線的連線，sendPacket 裡會出現 UdpConnection.is* 判斷
            r"private static void sendPacket\(java\.nio\.ByteBuffer\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/core/raknet/UdpConnection\.is\w+",
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（成因：連線一接上就加進廣播表）",
        "class": "zombie.network.GameServer$DelayedConnection",
        "crash": [
            # GameServer.java:4427-4436（user log 的 Connection add），早於登入驗證與清單
            r"public void connect\(\);(?:(?!\n  \S)[\s\S])*?// String Connection add(?:(?!\n  \S)[\s\S])*?"
            r"// Field zombie/core/raknet/UdpEngine\.connections:Ljava/util/List;(?:(?!\n  \S)[\s\S])*?"
            r"// InterfaceMethod java/util/List\.add:",
        ],
    },
    {
        "name": "MDFX_GosDuplicateNewGuard（成因：清單在登入被接受時才打包）",
        "class": "zombie.network.ConnectionDetails",
        "crash": [
            # ConnectionDetails.java:38、:149-151
            r"public static void write\((?:(?!\n  \S)[\s\S])*?// Method writeGlobalObjects:",
            r"private static void writeGlobalObjects\(zombie\.core\.network\.ByteBufferWriter\)(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/globalObjects/SGlobalObjects\.saveInitialStateForClient:",
        ],
    },
    # ── MDFX_FarmingDestroyResync：車停在作物上時客戶端不停送 destroy ─────────────
    {
        "name": "MDFX_FarmingDestroyResync（爆點：CFarmingSystem.destroyPlant 不看作物狀態就送）",
        "file": "media/lua/client/Farming/CFarmingSystem.lua",
        "crash": [
            # :176-183
            r"CFarmingSystem\.destroyPlant = function\(square\)\s*if not square then return end"
            r"(?:(?!\nend)[\s\S])*?CFarmingSystem\.instance:sendCommand\(getSpecificPlayer\(0\), 'destroy', args\)\s*end",
        ],
        "depends": [
            r'CFarmingSystem = CGlobalObjectSystem:derive\("CFarmingSystem"\)',
        ],
        "exithint": [
            # 官方若在送之前看作物狀態，函式本體會出現 state 或 getLuaObject
            r"CFarmingSystem\.destroyPlant = function\(square\)(?:(?!\nend)[\s\S])*?(?:\.state|getLuaObject)",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（依賴：getLuaObjectOnSquare 先從地圖物件抄 modData）",
        "file": "media/lua/client/Map/CGlobalObjectSystem.lua",
        "depends": [
            # :84-97
            r"function CGlobalObjectSystem:getLuaObjectAt\(x, y, z\)(?:(?!\nend)[\s\S])*?luaObject:updateFromIsoObject\(\)",
            r"function CGlobalObjectSystem:getLuaObjectOnSquare\(square\)(?:(?!\nend)[\s\S])*?return self:getLuaObjectAt\(",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（依賴：updateFromIsoObject 把地圖物件的 modData 抄進全域物件）",
        "file": "media/lua/client/Map/CGlobalObject.lua",
        "depends": [
            # :38-51
            r"function CGlobalObject:fromModData\(modData\)\s*for k,v in pairs\(modData\) do\s*self\[k\] = v",
            r"function CGlobalObject:updateFromIsoObject\(\)(?:(?!\nend)[\s\S])*?self:fromModData\(isoObject:getModData\(\)\)",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（成因：農作系統沒設 objectSyncKeys，客戶端全域物件只有座標）",
        "file": "media/lua/server/Farming/SFarmingSystem.lua",
        "crash": [
            # 整檔沒有 setObjectSyncKeys（只有餵食槽設，SFeedingTroughSystem.lua:22）；這條轉紅＝官方開始同步 state，評估退場
            r"\A(?![\s\S]*setObjectSyncKeys)",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（成因：Java 只看客戶端全域物件的 state）",
        "class": "zombie.globalObjects.GlobalObject",
        "crash": [
            # GlobalObject.java:85-98：rawget("state") 等於 "destroyed" 才返回，否則播音效、呼叫 CFarmingSystem.destroyPlant
            r"public void destroyThisObject\(\);" + N + r"// Method getModData:\(\)Lse/krka/kahlua/vm/KahluaTable;\s+"
            r"\d+: ldc\s+#\d+\s+// String state" + N + r"// String destroyed" + N + r"\d+: return" + N
            + r"// String RemovePlant" + N + r"// String CFarmingSystem\.destroyPlant",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（伺服器依賴：OnClientCommand 直接分派到 SFarmingSystemCommands）",
        "file": "media/lua/server/Farming/SFarmingSystem.lua",
        "depends": [
            # :83-85：伺服器早退包在這裡，排在別的 MOD 包在 SFarmingSystemCommands 各指令外的檢查之前
            r"function SFarmingSystem:OnClientCommand\(command, playerObj, args\)\s*SFarmingSystemCommands\[command\]\(playerObj, args\)\s*end",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（伺服器爆點：Commands.destroy 對已 destroyed 的作物照樣 destroyThis）",
        "file": "media/lua/server/Farming/farmingCommands.lua",
        "crash": [
            # :118-125
            r"function Commands\.destroy\(player, args\)\s*local plant = getPlantAt\(args\.x, args\.y, args\.z\)\s*if plant then\s*plant:destroyThis\(\)",
        ],
        "exithint": [
            r"function Commands\.destroy\(player, args\)(?:(?!\nend)[\s\S])*?\.state",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（伺服器依賴：getLuaObjectAt 回全域物件的 Lua 表）",
        "file": "media/lua/server/Map/SGlobalObjectSystem.lua",
        "depends": [
            # :123-126
            r"function SGlobalObjectSystem:getLuaObjectAt\(x, y, z\)\s*local globalObject = self\.system:getObjectAt\(x, y, z\)\s*"
            r"return globalObject and globalObject:getModData\(\) or nil",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（零差異前提：對已 destroyed 的作物，destroyThis／deadPlant 只把欄位再歸零一次）",
        "file": "media/lua/server/Farming/SPlantGlobalObject.lua",
        "crash": [
            # :695-705、:748-766；轉紅＝官方加了副作用，伺服器早退可能開始吞行為，回頭重審
            r"function SPlantGlobalObject:destroyThis\(\)\s*if self\.state == \"plow\" then\s*self:removeObject\(\)\s*return\s*end\s*"
            r"self\.state = \"destroyed\"\s*self:setSpriteName\(farming_vegetableconf\.getSpriteName\(self\)\)\s*"
            r"self:setObjectName\(farming_vegetableconf\.getObjectName\(self\)\)\s*self:deadPlant\(\)\s*end",
            r"function SPlantGlobalObject:deadPlant\(\)\s*if self:getSquare\(\) and self:hasVisibleFlies\(\) then self:getSquare\(\):setHasFlies\(false\) end\s*"
            r"self\.nextGrowing = 0\s*self\.waterLvl = 0\s*(?:--[^\n]*\s*)*self\.mildewLvl = 0\s*self\.aphidLvl = 0\s*self\.fliesLvl = 0\s*"
            r"self\.slugsLvl = 0\s*self\.hasWeeds = false\s*self\.naturalLight = 1\s*self\.health = 0\s*self\.hasSeeds = false\s*"
            r"self\.hasVegetable = false\s*self\.cursed = false\s*self\.compost = false\s*self\.bonusYield = false\s*self:saveData\(\)\s*end",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（伺服器依賴：getIsoObject 取地圖物件，補送用）",
        "file": "media/lua/server/Map/SGlobalObject.lua",
        "depends": [
            # :30-32
            r"function SGlobalObject:getIsoObject\(\)\s*return self\.luaSystem:getIsoObjectAt\(self\.x, self\.y, self\.z\)",
        ],
    },
    {
        "name": "MDFX_FarmingDestroyResync（伺服器依賴：Java 每包用 rawget 取 OnClientCommand，類別上的包裝經 metatable 生效）",
        "class": "zombie.globalObjects.SGlobalObjectSystem",
        "depends": [
            # SGlobalObjectSystem.java:111-117
            r"public void receiveClientCommand\(java\.lang\.String, zombie\.characters\.IsoPlayer, se\.krka\.kahlua\.vm\.KahluaTable\);"
            r"(?:(?!\n  \S)[\s\S])*?// String OnClientCommand(?:(?!\n  \S)[\s\S])*?rawget",
        ],
    },
    # ── MDFX_ChargerIdleGuard：沒在充電的充電器每幀 updateGenerator ─────────────
    {
        "name": "MDFX_ChargerIdleGuard（成因：setActivated 不比對狀態）",
        "class": "zombie.iso.objects.IsoCarBatteryCharger",
        "crash": [
            # setActivated（IsoCarBatteryCharger.java:433-436）：寫入後直接 updateGenerator，中間沒有任何分支。
            # 這條轉紅＝官方改成比對狀態，本修復可以退場
            r"public void setActivated\(boolean\);\s+Code:\s+\d+: aload_0\s+\d+: iload_1\s+\d+: putfield\s+#\d+\s+// Field activated:Z\s+"
            r"\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field square:Lzombie/iso/IsoGridSquare;\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method zombie/iso/objects/IsoGenerator\.updateGenerator:\(Lzombie/iso/IsoGridSquare;\)V\s+\d+: return",
            # update（:122-156）每次都可能呼叫 setActivated(false)（沒電池、沒電兩處）
            r"public void update\(\);(?:(?!\n  \S)[\s\S])*?// Method setActivated:\(Z\)V(?:(?!\n  \S)[\s\S])*?// Method setActivated:\(Z\)V",
        ],
        "depends": [
            # addToWorld（:111-114）登記進每幀更新清單：移出／放回的對象
            r"public void addToWorld\(\);(?:(?!\n  \S)[\s\S])*?// Method zombie/iso/IsoCell\.addToProcessIsoObject:\(Lzombie/iso/IsoObject;\)V",
            r"public boolean isActivated\(\);",
        ],
    },
    {
        "name": "MDFX_ChargerIdleGuard（成因：updateGenerator 標記重算）",
        "class": "zombie.iso.objects.IsoGenerator",
        "crash": [
            # updateGenerator（IsoGenerator.java:693-705）把半徑內的發電機標成 updateSurrounding
            r"public static void updateGenerator\(zombie\.iso\.IsoGridSquare\);(?:(?!\n  \S)[\s\S])*?// Field updateSurrounding:Z",
        ],
    },
    {
        "name": "MDFX_ChargerIdleGuard（依賴：每幀更新清單）",
        "class": "zombie.iso.IsoCell",
        "depends": [
            r"public java\.util\.ArrayList<zombie\.iso\.IsoObject> getProcessIsoObjects\(\);",
            # addToProcessIsoObject（IsoCell.java:2261-2268）只在尾端 add：只讀新增尾段的前提
            r"public void addToProcessIsoObject\(zombie\.iso\.IsoObject\);(?:(?!\n  \S)[\s\S])*?// Method java/util/ArrayList\.add:\(Ljava/lang/Object;\)Z",
            # 移除延到 ProcessIsoObject 開頭以 removeAll 處理（:2194-2199），其餘元素相對順序不變
            r"public void addToProcessIsoObjectRemove\(zombie\.iso\.IsoObject\);",
            r"private void ProcessIsoObject\(\);(?:(?!\n  \S)[\s\S])*?// Method java/util/ArrayList\.removeAll:",
        ],
    },
    {
        "name": "MDFX_ChargerIdleGuard（依賴：LoadChunk 在物件 addToWorld 之後）",
        "class": "zombie.iso.IsoChunk",
        "depends": [
            # doLoadGridsquare（IsoChunk.java:3807、:3969）
            r"public void doLoadGridsquare\(\);(?:(?!\n  \S)[\s\S])*?// Method zombie/iso/IsoObject\.addToWorld:\(\)V"
            r"(?:(?!\n  \S)[\s\S])*?// String LoadChunk",
        ],
    },
    {
        "name": "MDFX_ChargerIdleGuard（依賴：客戶端收到新物件觸發 OnObjectAdded）",
        "class": "zombie.network.packets.AddItemToMapPacket",
        "depends": [
            r"public void processClient\(zombie\.core\.raknet\.UdpConnection\);(?:(?!\n  \S)[\s\S])*?// String OnObjectAdded",
        ],
    },
    {
        "name": "MDFX_ChargerIdleGuard（包裝：啟動動作）",
        "file": "media/lua/shared/TimedActions/ISActivateCarBatteryChargerAction.lua",
        "depends": [
            r"function\s+ISActivateCarBatteryChargerAction:complete\s*\(\)",
            r"self\.charger:setActivated\(self\.activate\)",
        ],
    },
    {
        "name": "MDFX_ChargerIdleGuard（包裝：放置動作）",
        "file": "media/lua/shared/TimedActions/ISPlaceCarBatteryChargerAction.lua",
        "depends": [
            r"function\s+ISPlaceCarBatteryChargerAction:complete\s*\(\)",
            r"square:AddSpecialObject\(charger\)",
        ],
    },
    # ── MDFX_DeathSync：客戶端判定的死亡伺服器沒處理，按重生被拒 ─────────────
    {
        "name": "MDFX_DeathSync（成因：拖倒致死只在客戶端 Kill）",
        "class": "zombie.ai.states.PlayerHitReactionState",
        "crash": [
            # animEvent 的 Death 事件（PlayerHitReactionState.java:83）：!GameServer.server 才 Kill
            r"public void animEvent\([^)]*\);(?:(?!\n  \S)[\s\S])*?// String Death\s+\d+: invokevirtual #\d+\s+"
            r"// Method java/lang/String\.equalsIgnoreCase:\(Ljava/lang/String;\)Z(?:(?!\n  \S)[\s\S])*?"
            r"// Field zombie/network/GameServer\.server:Z\s+\d+: ifne\s+\d+\s+\d+: aload_1\s+\d+: aload_1\s+\d+: invokevirtual #\d+\s+"
            r"// Method zombie/characters/IsoGameCharacter\.getAttackedBy:\(\)Lzombie/characters/IsoGameCharacter;\s+\d+: invokevirtual #\d+\s+"
            r"// Method zombie/characters/IsoGameCharacter\.Kill:\(Lzombie/characters/IsoGameCharacter;\)V",
        ],
    },
    {
        "name": "MDFX_DeathSync（成因：伺服器只在收到命中、而且是拖倒時 Kill）",
        "class": "zombie.network.fields.hit.Bite",
        "crash": [
            # process（Bite.java:89-94）：GameServer.server 時 isDeathDragDown 才 Kill(wielder)
            r"public void process\(zombie\.characters\.IsoZombie, zombie\.characters\.IsoGameCharacter\);(?:(?!\n  \S)[\s\S])*?"
            r"// Field zombie/network/GameServer\.server:Z(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/characters/IsoGameCharacter\.isDeathDragDown:\(\)Z\s+\d+: ifeq\s+\d+\s+\d+: aload_2\s+\d+: aload_1\s+"
            r"\d+: invokevirtual #\d+\s+// Method zombie/characters/IsoGameCharacter\.Kill:\(Lzombie/characters/IsoGameCharacter;\)V",
        ],
    },
    {
        "name": "MDFX_DeathSync（後果：舊角色還活著時拒絕重生）",
        "class": "zombie.network.packets.connection.ConnectCoopPacket",
        "crash": [
            # ConnectCoopPacket.java:69-70：getPlayerAt(index) 還活著就 sendCoopAccessDenied
            r"// InterfaceMethod zombie/network/IConnection\.getPlayerAt:\(I\)Lzombie/characters/IsoPlayer;\s+\d+: invokevirtual #\d+\s+"
            r"// Method zombie/characters/IsoPlayer\.isDead:\(\)Z\s+\d+: ifne\s+\d+(?:(?!\n  \S)[\s\S])*?// Method sendCoopAccessDenied:",
        ],
    },
    {
        "name": "MDFX_DeathSync（依賴：OnPlayerDeath 只對本地玩家觸發、伺服器的死亡路徑、存活時數）",
        "class": "zombie.characters.IsoPlayer",
        "depends": [
            # OnDeath（IsoPlayer.java:6568-6570）
            r"public void OnDeath\(\);(?:(?!\n  \S)[\s\S])*?// Method isLocalPlayer:\(\)Z\s+\d+: ifeq\s+\d+\s+\d+: ldc(?:_w)?\s+#\d+\s+// String OnPlayerDeath",
            # Kill → onKilled → DoDeath（寫 user died、OnCharacterDeath，IsoPlayer.java:8349-8370）
            r"public void onKilled\(zombie\.characters\.IsoGameCharacter, zombie\.inventory\.types\.HandWeapon, boolean\);(?:(?!\n  \S)[\s\S])*?// Method DoDeath:",
            # 屍體建好後把 PlayerDeath 送給附近客戶端（IsoPlayer.java:8372-8381）
            r"private void onDied\(zombie\.characters\.IsoGameCharacter, zombie\.iso\.objects\.IsoDeadBody\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/network/GameServer\.sendCharacterDeath:",
            # 擋重生後才到的舊回報靠伺服器端存活時數
            r"public double getHoursSurvived\(\);",
        ],
    },
    {
        "name": "MDFX_DeathSync（依賴：伺服器替每位玩家累加存活時數；一遊戲天的實際分鐘數）",
        "class": "zombie.GameTime",
        "depends": [
            # GameTime.java:539-545：GameServer.server 時對 GameServer.getPlayers() 每一位 setHoursSurvived(get + time)
            r"public void update\(boolean\);" + N + PLAYERS_CALL + N + r"// Method zombie/characters/IsoPlayer\.setHoursSurvived:\(D\)V",
            # 把 MIN_SECONDS 換成遊戲小時（GameTime.java:946-948；值由沙盒 DayLength 設定，SandboxOptions.java:410-419、452）
            r"public float getMinutesPerDay\(\);",
        ],
    },
    {
        "name": "MDFX_DeathSync（依賴：伺服器建的新角色存活時數從 0 開始）",
        "class": "zombie.network.packets.character.CreatePlayerPacket",
        "depends": [
            # processServer（CreatePlayerPacket.java:288-302）：new IsoPlayer（欄位預設 0，IsoPlayer.java:410）到存進 ServerPlayerDB
            # 之間不設存活時數；之後 PlayerConnect 由 DB 讀回（GameServer.java:2812-2814 → IsoPlayer.load :1230）。
            # 這條轉紅＝新角色可能帶著時數出生，重生後才到的舊回報會越過 MIN_SECONDS，要重新設計門檻
            r"public void processServer\(zombie\.network\.PacketTypes\$PacketType, zombie\.core\.raknet\.UdpConnection\);(?:(?!\n  \S)[\s\S])*?"
            r"\d+: new\s+#\d+\s+// class zombie/characters/IsoPlayer\n"
            r"(?:(?!setHoursSurvived)(?!\n  \S)[\s\S])*?// Method zombie/savefile/ServerPlayerDB\.serverUpdateNetworkCharacter:",
        ],
    },
    {
        "name": "MDFX_DeathSync（依賴：Kill／die／isDead／isGodMod）",
        "class": "zombie.characters.IsoGameCharacter",
        "depends": [
            r"public final void Kill\(zombie\.characters\.IsoGameCharacter\);",
            # die（IsoGameCharacter.java:14623-14646）：伺服器端 becomeCorpse
            r"public final void die\(\);(?:(?!\n  \S)[\s\S])*?// Field zombie/network/GameServer\.server:Z(?:(?!\n  \S)[\s\S])*?"
            r"// Method becomeCorpse:\(\)Lzombie/iso/objects/IsoDeadBody;",
            r"public boolean isDead\(\);",
            r"public boolean isGodMod\(\);",
        ],
    },
    {
        "name": "MDFX_DeathSync（依賴：指令的 player 由寄件者連線解析）",
        "class": "zombie.network.GameServer",
        "depends": [
            # receiveClientCommand（GameServer.java:2280-2313）
            r"static void receiveClientCommand\([^)]*\);(?:(?!\n  \S)[\s\S])*?// Method getPlayerFromConnection:(?:(?!\n  \S)[\s\S])*?// String OnClientCommand",
        ],
    },
    # ── MDFX_SprintDeathGuard：衝刺中死亡，伺服器上的角色停在衝刺動作，不倒地、沒有屍體 ──
    {
        "name": "MDFX_SprintDeathGuard（成因：sprint 動作沒有死亡轉換）",
        "dir": "media/actiongroups/player/sprint",
        "crash": [r"\A(?![\s\S]*(?i:bDead))(?![\s\S]*<transitionTo>(?:falldown|onground)</transitionTo>)[\s\S]*sprint\.xml\n"],
        "depends": [
            # 許可關掉後 isSprinting() 為 false，下一次更新就離開衝刺
            r"\nto_movement\.xml\n(?:(?!</transition>)[\s\S])*<transitionTo>movement</transitionTo>(?:(?!</transition>)[\s\S])*<isTrue>isMoving</isTrue>(?:(?!</transition>)[\s\S])*<isFalse>isRunning</isFalse>\s*<isFalse>isSprinting</isFalse>",
            r"\nto_run\.xml\n(?:(?!</transition>)[\s\S])*<transitionTo>run</transitionTo>(?:(?!</transition>)[\s\S])*<isTrue>isRunning</isTrue>\s*<isFalse>isSprinting</isFalse>",
            r"\nto_idle\.xml\n(?:(?!</transition>)[\s\S])*<conditions>\s*<isFalse>isMoving</isFalse>\s*</conditions>",
        ],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：離開衝刺後，movement 看到 bDead 就倒下）",
        "dir": "media/actiongroups/player/movement",
        "depends": [DEAD_FALLS_DOWN, DEAD_ON_FLOOR],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：離開衝刺後，run 看到 bDead 就倒下）",
        "dir": "media/actiongroups/player/run",
        "depends": [DEAD_FALLS_DOWN, DEAD_ON_FLOOR],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：falldown 只會到 onground，不會回到衝刺）",
        "dir": "media/actiongroups/player/falldown",
        "depends": [r"\A(?![\s\S]*<transitionTo>(?!onground</))[\s\S]*<transitionTo>onground</"],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：死者在 onground 不會起身回到衝刺）",
        "dir": "media/actiongroups/player/onground",
        "depends": [r"\A(?![\s\S]*<transitionTo>(?!getup</|hitreaction</))[\s\S]*\nto_getup\.xml\n(?:(?!</transition>)[\s\S])*<isFalse>bDead</isFalse>"],
    },
    {
        "name": "MDFX_SprintDeathGuard（成因：死後照樣送出、收下衝刺旗標）",
        "class": "zombie.characters.NetworkPlayerVariables",
        "crash": [
            # NetworkPlayerVariables.java:17-35（客戶端送）、:46-62（伺服器收）：整支都不看死活
            r"public static zombie\.util\.flags\.ShortFlags getBooleanVariables\(zombie\.characters\.IsoPlayer\);(?=(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/characters/IsoPlayer\.isSprinting:\(\)Z)(?:(?!isDead|isAlive)(?!\n  \S)[\s\S])*\n  \S",
            r"public static void setBooleanVariables\(zombie\.characters\.IsoPlayer, zombie\.util\.flags\.ShortFlags\);(?=(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/characters/IsoPlayer\.setSprinting:\(Z\)V)(?:(?!isDead|isAlive)(?!\n  \S)[\s\S])*(?:\n  \S|\n\}|\Z)",
        ],
    },
    {
        "name": "MDFX_SprintDeathGuard（成因：伺服器對死掉的遠端玩家不再更新移動）",
        "class": "zombie.characters.IsoPlayer",
        "crash": [
            # updateRemotePlayer（IsoPlayer.java:6718-6723）：isPlayerMoving 停在最後的值
            r"protected boolean updateRemotePlayer\(\);" + N + r"// Field zombie/network/GameServer\.server:Z" + N
            + r"// Method isDead:\(\)Z\s+\d+: ifeq\s+\d+\s+\d+: iconst_1\s+\d+: ireturn" + N + r"// Field isPlayerMoving:Z",
        ],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：死者進到 onground 才 die()）",
        "class": "zombie.ai.states.PlayerOnGroundState",
        "depends": [
            r"public void execute\(zombie\.characters\.IsoGameCharacter\);" + N + r"// Method zombie/characters/IsoGameCharacter\.isDead:\(\)Z\s+\d+: ifeq\s+\d+\s+\d+: aload_1\s+"
            r"\d+: invokevirtual #\d+\s+// Method zombie/characters/IsoGameCharacter\.die:\(\)V",
        ],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：沒有許可時 isSprinting() 一律 false；屍體建好的旗標；目前動作名稱）",
        "class": "zombie.characters.IsoGameCharacter",
        "depends": [
            r"public boolean isSprinting\(\);\s+Code:\s+0: aload_0\s+\d+: getfield\s+#\d+\s+// Field sprinting:Z\s+\d+: ifeq\s+(\d+)\s+\d+: aload_0\s+"
            r"\d+: invokevirtual #\d+\s+// Method canSprint:\(\)Z\s+\d+: ifne\s+\1\s+\d+: iconst_0\s+\d+: ireturn",
            r"public boolean canSprint\(\);" + N + r"// Method zombie/characters/IsoPlayer\.isAllowSprint:\(\)Z\s+\d+: ifne\s+\d+\s+\d+: iconst_0\s+\d+: ireturn",
            r"public final void die\(\);" + N + r"// Method becomeCorpse:" + N + r"// Method setOnDeathDone:\(Z\)V",
            r"public boolean isOnDeathDone\(\);\s+Code:\s+0: aload_0\s+1: getfield\s+#\d+\s+// Field dead:Z",
            r"public java\.lang\.String getCurrentActionContextStateName\(\);",
        ],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：衝刺許可）",
        "class": "zombie.characters.CharacterInputComponentEntity",
        "depends": [r"public default void setAllowSprint\(boolean\);"],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：伺服器的 getOnlinePlayers 走 GameServer.getPlayers）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [ONLINE_PLAYERS],
    },
    {
        "name": "MDFX_SprintDeathGuard（依賴：玩家清單是 ArrayList，Lua 叫得到 contains）",
        "class": "zombie.network.GameServer",
        "depends": [r"public static java\.util\.List<zombie\.characters\.IsoPlayer> getPlayers\(\);\s+Code:\s+0: new\s+#\d+\s+// class java/util/ArrayList"],
    },
    # ── MDFX_HealthCheatPermission：強化健康作弊的伺服器端驗證（細節見本機知識庫 server-commands.md）──
    {
        "name": "MDFX_HealthCheatPermission（原版指令與分派器；42.22 官方已補權限檢查）",
        "file": "media/lua/server/ClientCommands.lua",
        "retired": [
            # 42.22.2 :645-649：onHealthCheatCurrentPlayer 只改寄件者自己，而且要 UseHealthCheat（42.21.0 :481-627 兩樣都不查）
            r"Commands\.player\.onHealthCheatCurrentPlayer\s*=\s*function\s*\(\s*player\s*,\s*args\s*\)\s*"
            r"if\s+getPlayerByOnlineID\(args\.id\)\s*==\s*player\s+and\s+checkPermissions\(player,\s*Capability\.UseHealthCheat\)\s+then",
            # 42.22.2 :638-643：onHealthCheat 有權限就由伺服器直接套用，不再轉給目標的客戶端（補丁的轉送票在 42.22 用不到）
            r"Commands\.player\.onHealthCheat\s*=\s*function\s*\(\s*player\s*,\s*args\s*\)\s*"
            r"local\s+otherPlayer\s*=\s*getPlayerByOnlineID\(args\.id\)\s*"
            r"if\s+otherPlayer\s+and\s+checkPermissions\(player,\s*Capability\.UseHealthCheat\)\s+then\s*applyHealthCheat\(otherPlayer,\s*args\)",
        ],
        "depends": [
            # 分派器依 module／command 呼叫，參數原樣傳下去（42.22.2 :1342-1352）
            r"ClientCommands\.OnClientCommand\s*=\s*function\s*\(\s*module\s*,\s*command\s*,\s*player\s*,\s*args\s*\)"
            r"(?:(?!\nend)[\s\S])*?Commands\[module\]\[command\]\(player,\s*args\)",
            # 全檔恰好一次 Events.OnClientCommand.Add，而且登記的是分派器（補丁要求恰好一支）
            r"\A(?:(?!Events\.OnClientCommand\.Add)[\s\S])*Events\.OnClientCommand\.Add\(ClientCommands\.OnClientCommand\)"
            r"(?:(?!Events\.OnClientCommand\.Add)[\s\S])*\Z",
        ],
    },
    {
        "name": "MDFX_HealthCheatPermission（依賴：伺服器先載入 shared/ 再載入 server/）",
        "class": "zombie.network.GameServer",
        "depends": [
            # GameServer.java:1469-1471：補丁放 shared/，載入時暫換 Add，一定早於原版 server/ClientCommands.lua
            r"// String shared\s+\d+: invokestatic\s+#\d+\s+// Method zombie/Lua/LuaManager\.LoadDirBase:\(Ljava/lang/String;\)V\s+"
            r"\d+: ldc(?:_w)?\s+#\d+\s+// String client\s+\d+: iconst_1\s+\d+: invokestatic\s+#\d+\s+"
            r"// Method zombie/Lua/LuaManager\.LoadDirBase:\(Ljava/lang/String;Z\)V\s+"
            r"\d+: ldc(?:_w)?\s+#\d+\s+// String server\s+\d+: invokestatic\s+#\d+\s+// Method zombie/Lua/LuaManager\.LoadDirBase:",
        ],
    },
    {
        "name": "MDFX_HealthCheatPermission（依賴：Events.X.Add 是一般表上的欄位，可以暫換）",
        "class": "zombie.Lua.Event",
        "depends": [
            # Event.java:78-83
            r"public void register\(se\.krka\.kahlua\.vm\.Platform, se\.krka\.kahlua\.vm\.KahluaTable\);(?:(?!\n  \S)[\s\S])*?"
            r"// String Add\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field add:Lzombie/Lua/Event\$Add;\s+"
            r"\d+: invokeinterface\s+#\d+,\s+3\s+// InterfaceMethod se/krka/kahlua/vm/KahluaTable\.rawset:",
        ],
    },
    # ── MDFX_ServerCommandGuard：強化伺服器端驗證（細節見本機知識庫 server-commands.md）─────────────
    {
        "name": "MDFX_ServerCommandGuard（ClientCommands.lua）",
        "file": "media/lua/server/ClientCommands.lua",
        "crash": commands(r"\nCommands\.%s\s*=\s*function\(player,\s*args\)", {
            "player.onDropHeavyItem": "a7cf2ed4f36a", "player.onVehicleSleep": "d5f0806e914f", "deadBody.addBody": "821213694314",
            "object.addFluidDebug": "d97576410009", "object.updateOverlaySprite": "1a9d87a37550", "object.setWaterAmount": "0b22683377af",
            "object.addWaterContainer": "3c3f647b2305", "object.removeFluidContainer": "a711e09601a1", "object.plumbObject": "a5f327b18d7c",
            "object.removeBush": "178f3e702bd3", "object.shovelGround": "348abb8918ce", "object.emptyTrash": "bdcc13996de4",
            "object.openCloseCurtain": "3ea2cecbd204", "object.rotate": "f6c41ed8cad0", "object.triggerRemote": "9c2480153edc",
            "fireplace.setFuel": "a03b20e2be31", "bbq.setFuel": "999c73480ad0", "hutch.dirt": "6fed50835c1f",
            "hutch.nestBoxDirt": "92d982ce0af8", "event.thunder": "9fc88063676a", "stove.setOvenParamsAndToggle": "9265ee38418a",
            "animal.rename": "6997a446cfa1", "erosion.disableForSquare": "7a8934e337e3",
        }),
        "depends": [ONE_DISPATCHER],
    },
    {
        "name": "MDFX_ServerCommandGuard（VehicleCommands.lua）",
        "file": "media/lua/server/Vehicles/VehicleCommands.lua",
        "crash": commands(r"\nfunction Commands\.%s\(player,\s*args\)", {
            "setHSV": "cd275bde857d", "setBloodIntensity": "7cc3f21af312", "putKeyOnDoor": "0a4029e9eb2d",
            "attachTrailer": "e89d3722e5fd", "detachTrailer": "baa0c0eddb0b", "configHeadlight": "4e064ac45d37",
            "setSkinIndex": "e69e469f6fe3", "damageWindow": "e652f378bcf8", "detachTrailerSpontaneous": "c537ffbd8ad1",
            "removeKeyFromDoor": "5c2771cacee1",
        }),
        "depends": [
            ONE_DISPATCHER,
            r"VehicleCommands\.OnClientCommand\s*=\s*function\(module,\s*command,\s*player,\s*args\)\s*"
            r"if\s+module\s*==\s*'vehicle'\s+and\s+Commands\[command\]\s+then(?:(?!\nend\b)[\s\S])*?Commands\[command\]\(player,\s*args\)",
        ],
    },
    {
        "name": "MDFX_ServerCommandGuard（camping_tent.lua）",
        "file": "media/lua/server/Camping/camping_tent.lua",
        "crash": commands(r"\nlocal function %s\(module,\s*command,\s*player,\s*args\)", {
            "OnClientCommand": "2fd36fd68745",
        }),
        "depends": [ONE_DISPATCHER],
    },
    {
        "name": "MDFX_ServerCommandGuard（forageServer.lua）",
        "file": "media/lua/server/Foraging/forageServer.lua",
        "crash": commands(r"\n%s\s*=\s*function\(_module,\s*_command,\s*_plObj,\s*_packet,\s*_clientID\)", {
            "forageServer.OnClientCommand": "743d9b1db6ca",
        }),
        "depends": [ONE_DISPATCHER],
    },
    {
        "name": "MDFX_ServerCommandGuard（農作指令）",
        "file": "media/lua/server/Farming/farmingCommands.lua",
        "crash": commands(r"\nfunction Commands\.%s\(player,\s*args\)", {
            "cheat": "3ef5651a3d6a", "water": "8ba8688b594c", "destroy": "7ee0c14e86c5",
            "kill": "0c7da96f0a87", "removePlant": "36759e88e9b8", "plow": "017db6b75d86",
            "harvest": "62d38c15a026", "seed": "200e04de0793", "fertilize": "0885eada41a0",
            "cureFlies": "9b5072adbfdf", "cureMildew": "809066cbc86e", "cureAphids": "53d9bb158ac9",
            "cureSlugs": "4c2cd979f169",
        }),
        "depends": [r"\nSFarmingSystemCommands\s*=\s*Commands\b"],
    },
    {
        "name": "MDFX_ServerCommandGuard（陷阱指令）",
        "file": "media/lua/server/Traps/trappingCommands.lua",
        "crash": commands(r"\nfunction Commands\.%s\(player,\s*args\)", {
            "remove": "c90772e1d0a8", "removeAnimal": "75fe1ca3d4eb", "addBait": "cedc9442ad77",
            "removeBait": "ce640db89e17", "destroy": "2cea7d834d55",
        }),
        "depends": [r"\nSTrapSystemCommands\s*=\s*Commands\b"],
    },
    {
        "name": "MDFX_ServerCommandGuard（營火指令）",
        "file": "media/lua/server/Camping/SCampfireSystemCommands.lua",
        "crash": commands(r"\nfunction %s\(command,\s*player,\s*args\)", {
            "SCampfireSystemCommand": "0f3b37d74785",
        }),
        "depends": [r"command == '%s'" % c for c in ("addFuel", "lightFire", "putOutCampfire", "removeCampfire", "setFuel")],
    },
    {
        "name": "MDFX_ServerCommandGuard（飼料槽指令）",
        "file": "media/lua/server/FeedingTrough/SFeedingTroughSystemCommands.lua",
        "crash": commands(r"\nfunction %s\(command,\s*player,\s*args\)", {
            "SFeedingTroughSystemCommand": "1babb5b8cbbd",
        }),
        "depends": [r"command == '%s'" % c for c in ("addFeed", "addWater")],
    },
    {
        # 每次都重新查全域表：OnGameBoot 才換欄位也吃得到；伺服器自己呼叫時 player 是 nil
        "name": "MDFX_ServerCommandGuard（依賴：農作系統的分派）",
        "file": "media/lua/server/Farming/SFarmingSystem.lua",
        "depends": [
            LuaShape("function SFarmingSystem:OnClientCommand(command, playerObj, args) SFarmingSystemCommands[command](playerObj, args) end"),
            r"SFarmingSystemCommands\.destroy\(nil,\s*args\)",
        ],
    },
    {
        "name": "MDFX_ServerCommandGuard（依賴：陷阱系統的分派）",
        "file": "media/lua/server/Traps/STrapSystem.lua",
        "depends": [LuaShape("function STrapSystem:OnClientCommand(command, playerObj, args) STrapSystemCommands[command](playerObj, args) end")],
    },
    {
        "name": "MDFX_ServerCommandGuard（依賴：營火系統的分派）",
        "file": "media/lua/server/Camping/SCampfireSystem.lua",
        "depends": [LuaShape("function SCampfireSystem:OnClientCommand(command, playerObj, args) SCampfireSystemCommand(command, playerObj, args) end")],
    },
    {
        "name": "MDFX_ServerCommandGuard（依賴：飼料槽系統的分派）",
        "file": "media/lua/server/FeedingTrough/SFeedingTroughSystem.lua",
        "depends": [LuaShape("function SFeedingTroughSystem:OnClientCommand(command, playerObj, args) "
                             "SFeedingTroughSystemCommand(command, playerObj, args) end")],
    },
    {
        "name": "MDFX_ServerCommandGuard（依賴：同一條連線的角色編號＝連線槽×4＋玩家索引）",
        "class": "zombie.network.packets.connection.ConnectCoopPacket",
        "depends": [
            # ConnectCoopPacket.java:121
            r"iload\s+\d+\s+\d+: iconst_4\s+\d+: imul\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field playerIndex:B\s+\d+: iadd\s+\d+: i2s",
        ],
    },
    {
        "name": "MDFX_ServerCommandGuard、MDFX_HealthCheatPermission（依賴：玩家連上時角色照連線設定）",
        "class": "zombie.network.GameServer",
        "depends": [
            # receivePlayerConnect（GameServer.java:2761）：權限看 IsoPlayer.getRole，兩份資料要相同，管理員才不會失去權限
            r"public static boolean receivePlayerConnect\(" + N + r"IConnection\.getRole:\(\)Lzombie/characters/Role;\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method zombie/characters/IsoPlayer\.setRole:\(Lzombie/characters/Role;\)V",
        ],
    },
    {
        "name": "MDFX_ServerCommandGuard（依賴：量車身距離與拖掛）",
        "class": "zombie.vehicles.BaseVehicle",
        "depends": [
            r"public float getClosestPointOnExtents\(float, float, org\.joml\.Vector2f\);",
            r"public zombie\.vehicles\.BaseVehicle getVehicleTowing\(\);",
            r"public zombie\.vehicles\.BaseVehicle getVehicleTowedBy\(\);",
        ],
    },
    {
        "name": "MDFX_ServerCommandGuard（依賴：車邊的樓層）",
        "class": "zombie.iso.IsoMovingObject",
        "depends": [r"public zombie\.iso\.IsoGridSquare getMovingSquare\(\);"],
    },
    {
        "name": "MDFX_ServerCommandGuard（依賴：動物的位置）",
        "class": "zombie.characters.animals.IsoAnimal",
        "depends": [r"public zombie\.iso\.objects\.IsoHutch getHutch\(\);", r"public boolean isExistInTheWorld\(\);"],
    },
    # ── MDFX_ClientLogGuard：強化伺服器端驗證（細節見本機知識庫 server-commands.md）─────────────
    {
        # 轉紅＝官方改了伺服器收紀錄的方式：重審退場條件與掛點
        "name": "MDFX_ClientLogGuard（ISLogSystem.lua）",
        "file": "media/lua/shared/Logs/ISLogSystem.lua",
        "crash": [
            LuaShape("function ISLogSystem.writeLog(_character, _packet) writeLog(_packet.loggerName, _packet.logText); end"),
            LuaShape("function ISLogSystem.OnClientCommand(_module, _command, _plObj, _packet) "
                     'if _module ~= "ISLogSystem" then return; end; '
                     'if (not ISLogSystem[_command]) then print("aborted function call in ISLogSystem " .. (_command or "missing _command.")); '
                     "else ISLogSystem[_command](_plObj, _packet); end; end"),
        ],
        "depends": [
            ONE_DISPATCHER,
            LuaShape("if isServer() then Events.OnClientCommand.Add(ISLogSystem.OnClientCommand); end;"),
            LuaShape("sendClientCommand(_character, 'ISLogSystem', 'writeLog', {loggerName = _loggerName, logText = _logText});"),
            LuaShape('ISLogSystem.sendLog(character, "ClientActionLog", logText);'),
        ],
    },
    {
        "name": "MDFX_ClientLogGuard（依賴：PerkLog 的送出端）",
        "file": "media/lua/shared/Logs/ISPerkLog.lua",
        "depends": [r"sendLog\(\s*\w+,\s*\"PerkLog\""],
    },
    {
        "name": "MDFX_ClientLogGuard（依賴：寫檔入口）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static void writeLog\(java\.lang\.String, java\.lang\.String\);" + N + r"// Method zombie/scripting/FileName\.sanitize:" + N
            + r"// Method zombie/core/logger/LoggerManager\.getLogger:" + N + r"// Method zombie/core/logger/ZLogger\.write:",
            r"public static java\.lang\.String getFilenameOfClosure\(se\.krka\.kahlua\.vm\.LuaClosure\);",
        ],
    },
    {
        # 用量上限依據這個檔案大小
        "name": "MDFX_ClientLogGuard（依賴：紀錄檔的大小）",
        "class": "zombie.core.logger.ZLogger",
        "depends": [r"checkSizeUnsafe\(\) throws" + N + r"// long 10000l" + N + r"// Method recreateLogFileUnsafe:"],
    },
    {
        "name": "MDFX_ClientLogGuard（依賴：移除原版的登記）",
        "class": "zombie.Lua.Event$Remove",
        "depends": [r"// Method java/util/ArrayList\.remove:\(Ljava/lang/Object;\)Z"],
    },
    {
        "name": "MDFX_VehicleSinkGuard（成因：update 不把掉到地板下的車放回）",
        "class": "zombie.vehicles.BaseVehicle",
        "crash": [
            # update()（42.22.2 BaseVehicle.java:3402-3451）只用物理高度推算樓層：整個方法恰一個 setWorldTransform
            # （格子沒載入時把車夾回 chunk 的那一個），沒有 PZMath.clamp。轉紅＝官方在 update 補了放回地面，本修復可以退場
            r"public void update\(\);(?:(?!\n  \S)(?!// Method setWorldTransform:)(?!PZMath\.clamp)[\s\S])*"
            r"// Method setWorldTransform:\(Lzombie/core/physics/Transform;\)V"
            r"(?:(?!\n  \S)(?!// Method setWorldTransform:)(?!PZMath\.clamp)[\s\S])*(?=\n  \S)",
        ],
        "formula": [
            # 樓層＝floor(物理高度 ÷ 2.44949 + 0.05)：守衛的 LEVEL_HEIGHT 與「車所在樓層」（getZ）都依這一段
            r"public void update\(\);(?:(?!\n  \S)[\s\S])*?// float 2\.44949f\s+\d+: fdiv\s+\d+: ldc(?:_w)?\s+#\d+\s+// float 0\.05f\s+"
            r"\d+: fadd\s+\d+: invokestatic\s+#\d+\s+// Method zombie/core/math/PZMath\.fastfloor:\(F\)I",
            # 翻覆門檻 MIN_UPRIGHT 抄自這個常數（javap -c 不印值，值在 BaseVehicle.java:238）
            r"public static final float MINIMUM_DOT_UPRIGHT;",
        ],
        "depends": [
            r"public boolean isLocalPhysicSim\(\);",
            r"public zombie\.core\.physics\.Transform getWorldTransform\(zombie\.core\.physics\.Transform\);",
            # setWorldTransform（:4083-4101）在客戶端呼叫原生 teleportVehicle（原生端會清掉線速度與角速度）
            r"public void setWorldTransform\(zombie\.core\.physics\.Transform\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/core/physics/Bullet\.teleportVehicle:",
            # setAngles（:4114-4129）：rotationXYZ 後整個 transform 經 setWorldTransform 放回，原點不變
            r"public void setAngles\(float, float, float\);(?:(?!\n  \S)[\s\S])*?rotationXYZ(?:(?!\n  \S)[\s\S])*?"
            r"// Method setWorldTransform:",
            r"public float getUpVectorDot\(\);",
            r"public org\.joml\.Vector3f getForwardVector\(org\.joml\.Vector3f\);",
            r"public short getId\(\);",
            r"public java\.lang\.String getAuthorizationDescription\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（成因：伺服器照收客戶端回報的高度）",
        "class": "zombie.network.packets.vehicle.VehiclePhysicsPacket",
        "crash": [
            # processServer：setZ 與 jniTransform 原點直接寫入，整個方法沒有 clamp。轉紅＝官方在伺服器夾樓層，回頭評估退場
            r"public void processServer\(zombie\.network\.PacketTypes\$PacketType, zombie\.core\.raknet\.UdpConnection\);"
            r"(?:(?!\n  \S)(?!clamp)[\s\S])*// Method zombie/vehicles/BaseVehicle\.setZ:\(F\)F"
            r"(?:(?!\n  \S)(?!clamp)[\s\S])*(?=\n  \S|\n\})",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（放回高度的公式來源：CarController 生成車輛）",
        "class": "zombie.core.physics.CarController",
        "formula": [
            # 建構子（CarController.java:70-80）：−min(模型偏移＋輪子偏移－輪半徑, 重心偏移－車身高÷2)。守衛照抄，輪半徑改用上限
            r"public zombie\.core\.physics\.CarController\(zombie\.vehicles\.BaseVehicle\);(?:(?!\n  \S)[\s\S])*?"
            r"VehicleScript\.getModelOffset:(?:(?!\n  \S)[\s\S])*?VehicleScript\$Wheel\.getOffset:(?:(?!\n  \S)[\s\S])*?"
            r"// Field zombie/scripting/objects/VehicleScript\$Wheel\.radius:F(?:(?!\n  \S)[\s\S])*?"
            r"VehicleScript\.getCenterOfMassOffset:(?:(?!\n  \S)[\s\S])*?VehicleScript\.getExtents:",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（依賴：VehicleScript）",
        "class": "zombie.scripting.objects.VehicleScript",
        "depends": [
            r"public org\.joml\.Vector3f getModelOffset\(\);",
            r"public org\.joml\.Vector3f getExtents\(\);",
            r"public org\.joml\.Vector3f getCenterOfMassOffset\(\);",
            r"public int getWheelCount\(\);",
            r"public zombie\.scripting\.objects\.VehicleScript\$Wheel getWheel\(int\);",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（依賴：輪子；輪半徑只有欄位、Lua 讀不到）",
        "class": "zombie.scripting.objects.VehicleScript$Wheel",
        "depends": [
            r"public org\.joml\.Vector3f getOffset\(\);",
        ],
        "formula": [
            # WHEEL_RADIUS 抄這個欄位的預設值（VehicleScript.java:2697，0.5）
            r"public float radius;",
        ],
        "exithint": [
            # 官方加了 getter：守衛可以改讀實際輪半徑，放回高度就和原版生成車輛完全相同
            r"public float getRadius\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（依賴：Transform.getOrigin）",
        "class": "zombie.core.physics.Transform",
        "depends": [
            r"public org\.joml\.Vector3f getOrigin\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（依賴：IsoGridSquare.hasFloor）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            r"public boolean hasFloor\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（依賴：IsoCell.getVehicles 回 Set，守衛以 ArrayList.addAll 取出）",
        "class": "zombie.iso.IsoCell",
        "depends": [
            r"public java\.util\.Set<zombie\.vehicles\.BaseVehicle> getVehicles\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（依賴：Transform／Vector3f／輪子曝露給 Lua）",
        "class": "zombie.Lua.LuaManager$Exposer",
        "depends": [
            r"// class zombie/core/physics/Transform\s+\d+: invokevirtual #\d+\s+// Method setExposed:",
            r"// class org/joml/Vector3f\s+\d+: invokevirtual #\d+\s+// Method setExposed:",
            r"// class zombie/scripting/objects/VehicleScript\$Wheel\s+\d+: invokevirtual #\d+\s+// Method setExposed:",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（依賴：放回前先打開物理）",
        "class": "zombie.vehicles.BaseVehicle",
        "depends": [
            r"public void setPhysicsActive\(boolean\);",
        ],
    },
    {
        "name": "MDFX_VehicleSinkGuard（前提：OnTick 在所有車的 update 之後）",
        "class": "zombie.gameStates.IngameState",
        "depends": [
            # updateInternal：IsoWorld.update（車的 update 在裡面）之後才 onTick
            r"updateInternal\(\);(?:(?!\n  \S)[\s\S])*?// Method zombie/iso/IsoWorld\.update:\(\)V(?:(?!\n  \S)[\s\S])*?"
            r"// Method onTick:\(\)V",
        ],
    },
    {
        "name": "MDFX_CorpseBumpGuard（成因：輾屍體的推力每幀重算一次，大小寫死給 30 FPS）",
        "class": "zombie.vehicles.BaseVehicle",
        "crash": [
            # update（42.23.0 BaseVehicle.java:3502-3511）：每幀先清 enable 再 breakingObjects 重算
            r"public void update\(\);" + N + r"// Field impulsesFromSquishedBodies:" + N + r"// Field zombie/vehicles/BaseVehicle\$VehicleImpulse\.enable:Z"
            + N + r"// Method breakingObjects:\(\)V",
            # applyAllImpulsesFromProneCharacters（:3683-3712）：力有上限（車重 × 0.15）、力與力矩各乘固定的 30，applied 後要等下一幀重算。
            r"public void applyAllImpulsesFromProneCharacters\(\);" + N + r"VehicleImpulse\.applied:Z" + N + r"// Method getFudgedMass:\(\)F" + N
            + r"// float 0\.15f" + N + r"// float 30\.0f" + N + r"// Method zombie/core/physics/Bullet\.applyCentralForceToVehicle:\(IFFF\)V" + N
            + r"// float 30\.0f" + N + r"// Method zombie/core/physics/Bullet\.applyTorqueToVehicle:\(IFFF\)V",
            # 同一個方法整段都不看時間。轉紅＝官方可能補了時間修正，本修復要退場（不然會少推）
            r"public void applyAllImpulsesFromProneCharacters\(\);(?:(?!\n  \S)(?!zombie/GameTime)[\s\S])*(?=\n  \S)",
            # testCollisionWithProneCharacter（:5325-5418）算推力時不看時間；推力＝0.065 × 車重 × max(時速, 10) ÷ 10 × corpseSize
            r"public int testCollisionWithProneCharacter\(zombie\.iso\.IsoMovingObject, float, float, boolean, zombie\.iso\.Vector2\);"
            r"(?:(?!\n  \S)(?!zombie/GameTime)[\s\S])*?// String corpseSize(?:(?!\n  \S)(?!zombie/GameTime)[\s\S])*?rawgetFloat:"
            r"(?:(?!\n  \S)(?!zombie/GameTime)[\s\S])*?// float 0\.065f(?:(?!\n  \S)(?!zombie/GameTime)[\s\S])*(?=\n  \S)",
        ],
        "formula": [
            # 掃描範圍抄 breakingObjects（:2966-3065）：max(車寬, 車長)/2 + 0.3 + 1.0 進位
            r"public void breakingObjects\(\);" + N + r"// Method java/lang/Math\.max:\(FF\)F\s+\d+: ldc(?:_w)?\s+#\d+\s+// float 0\.3f\s+"
            r"\d+: fadd\s+\d+: fconst_1\s+\d+: fadd" + N + r"// Method java/lang/Math\.ceil:\(D\)D" + N
            + r"// Method zombie/iso/IsoGridSquare\.getStaticMovingObjects:" + N + r"// Method testCollisionWithCorpse:\(Lzombie/iso/objects/IsoDeadBody;Z\)I",
            # 時速 3 以下不推（守衛的 MIN_SPEED）；重壓同一輪時覆寫：enable＝true、applied＝false
            r"public int testCollisionWithProneCharacter\(" + N + r"// Method getCurrentAbsoluteSpeedKmHour:\(\)F" + N + r"// float 3\.0f" + N
            + r"iconst_1\s+\d+: putfield\s+#\d+\s+// Field zombie/vehicles/BaseVehicle\$VehicleImpulse\.enable:Z" + N
            + r"iconst_0\s+\d+: putfield\s+#\d+\s+// Field zombie/vehicles/BaseVehicle\$VehicleImpulse\.applied:Z",
        ],
        "depends": [
            r"public int testCollisionWithCorpse\(zombie\.iso\.objects\.IsoDeadBody, boolean\);",
            # update（:3419-3420）：跑過物理步才把 jniTransform 寫回座標，守衛靠座標有沒有變判斷推力用掉了沒
            r"public void update\(\);" + N + r"// Field jniTransform:" + N + r"WorldSimulation\.offsetX:F" + N + r"// Method setX:\(F\)F" + N
            + r"WorldSimulation\.offsetY:F" + N + r"// Method setY:\(F\)F" + N + r"// Method breakingObjects:\(\)V",
            r"public boolean shouldCollideWithObjects\(\);",
            r"public boolean isDriver\(zombie\.characters\.IsoGameCharacter\);",
            r"public zombie\.vehicles\.BaseVehicle getVehicleTowing\(\);",
            r"public float getCurrentAbsoluteSpeedKmHour\(\);",
            r"public java\.lang\.String getScriptName\(\);",
        ],
    },
    {
        "name": "MDFX_CorpseBumpGuard（成因：物理步固定 0.01 秒，每步套用一次）",
        "class": "zombie.core.physics.WorldSimulation",
        "crash": [
            # updatePhysic（WorldSimulation.java:80-102）：推力在物理步裡套用；短於 0.01 秒的幀可能沒有物理步，所以守衛等車的座標變了、或過了 0.01 秒才算推過
            r"private void updatePhysic\(\);" + N + r"// Method zombie/GameTime\.getPhysicsSecondsSinceLastUpdate:\(\)F" + N + r"// float 0\.01f"
            + N + r"// Method updateVehiclePhysics:\(\)V" + N + r"// Method zombie/core/physics/Bullet\.stepSimulation:",
            r"private void updateVehiclePhysics\(\);" + N + r"// Method zombie/vehicles/BaseVehicle\.applyAllImpulsesFromProneCharacters:\(\)V",
        ],
    },
    {
        "name": "MDFX_CorpseBumpGuard（依賴：這一幀的物理秒數，不含快轉）",
        "class": "zombie.GameTime",
        "depends": [
            r"public float getPhysicsSecondsSinceLastUpdate\(\);" + N + r"// Method getRealworldSecondsSinceLastUpdate:\(\)F" + N
            + r"// Method getSlomoMultiplier:\(\)F",
        ],
    },
    {
        "name": "MDFX_CorpseBumpGuard（前提：物理在車的 update 之前，所以 OnTick 重算的推力趕得上下一次物理）",
        "class": "zombie.iso.IsoWorld",
        "depends": [
            # updateInternal（IsoWorld.java:2928、2984）
            r"private void updateInternal\(\);" + N + r"// Method zombie/core/physics/WorldSimulation\.update:\(\)V" + N + r"// Method updateWorld:\(\)V",
        ],
    },
    {
        "name": "MDFX_CorpseBumpGuard（依賴：屍體在格子的 staticMovingObjects）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            r"public java\.util\.ArrayList<zombie\.iso\.IsoMovingObject> getStaticMovingObjects\(\);",
            r"public zombie\.iso\.objects\.IsoDeadBody getDeadBody\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleWalkFloorGuard（成因：走到車的四邊時看上一次自動走路的樓層，清單空的照樣取第 0 個）",
        "class": "zombie.pathfind.PathFindBehavior2",
        "crash": [
            # pathToVehicleAdjacent（42.23.0 PathFindBehavior2.java:493-544）：四個位置各用 this.targetZ 的樓層問
            # canStandAt（忽略這台車、不忽略門、可貼牆），到 setData 為止沒看車的樓層。轉紅＝官方可能改用車的樓層，回頭評估退場
            r"public void pathToVehicleAdjacent\(zombie\.vehicles\.BaseVehicle\);"
            r"(?:(?:(?!\n  \S)(?!// Method setData:)(?!BaseVehicle\.getZ:)[\s\S])*?// Field targetZ:F\s+\d+: invokestatic\s+#\d+\s+"
            r"// Method zombie/core/math/PZMath\.fastfloor:\(F\)I\s+\d+: aload_1\s+\d+: iconst_0\s+\d+: iconst_1\s+\d+: invokevirtual #\d+\s+"
            r"// Method zombie/pathfind/PolygonalMap2\.canStandAt:\(FFILzombie/iso/IsoMovingObject;ZZ\)Z){4}"
            r"(?:(?!\n  \S)(?!BaseVehicle\.getZ:)[\s\S])*?// Method setData:\(FFF\)V",
            # 同一段到 setData 為止沒問清單是不是空的。轉紅＝官方可能補了空清單的處理；只補這個、樓層沒改時本修復還要留著
            r"public void pathToVehicleAdjacent\(zombie\.vehicles\.BaseVehicle\);"
            r"(?:(?!\n  \S)(?!TFloatArrayList\.(?:isEmpty|size):)[\s\S])*?// Method setData:\(FFF\)V",
        ],
        "formula": [
            # 四個位置：重心 ± (車寬或車長 ÷ 2 + 0.3)，各轉成世界座標。守衛照抄（CLEAR）
            r"public void pathToVehicleAdjacent\(zombie\.vehicles\.BaseVehicle\);" + N + r"VehicleScript\.getExtents:" + N
            + r"VehicleScript\.getCenterOfMassOffset:(?:" + N + r"fconst_2\s+\d+: fdiv\s+\d+: f(?:add|sub)\s+\d+: ldc(?:_w)?\s+#\d+\s+// float 0\.3f){4}"
            + r"(?:" + N + r"// Method zombie/vehicles/BaseVehicle\.getWorldPos:\(FFFLorg/joml/Vector3f;\)Lorg/joml/Vector3f;){4}",
        ],
        "depends": [
            # 走到最近的一個（:262-309）：goal 變 Location，樓層用給它的
            r"public void pathToNearestTable\(se\.krka\.kahlua\.vm\.KahluaTable\);" + N + r"// Method pathToNearest:\(Lgnu/trove/list/array/TFloatArrayList;\)V",
            r"public void pathToNearest\(gnu\.trove\.list\.array\.TFloatArrayList\);" + N + r"Goal\.Location:" + N + r"// Method setData:\(FFF\)V",
            r"public float getTargetZ\(\);\s+Code:\s+0: aload_0\s+1: getfield\s+#\d+\s+// Field targetZ:F\s+4: freturn",
        ],
    },
    {
        "name": "MDFX_VehicleWalkFloorGuard（前提：IsoGameCharacter.canStandAt 比原版這裡的檢查嚴）",
        "class": "zombie.characters.IsoGameCharacter",
        "depends": [
            # 旗標 17（忽略門、可站在邊上，不含 2＝可貼牆）、不忽略任何車（:13410-13414）；原版這裡是可貼牆、忽略那台車。
            # 改了的話，它說站得下時原版的清單可能還是空的
            r"public boolean canStandAt\(float, float, float\);" + N + r"bipush\s+17\s" + N + r"PZMath\.fastfloor:\(F\)I\s+\d+: aconst_null" + N
            + r"// Method zombie/pathfind/PolygonalMap2\.canStandAt:\(FFILzombie/vehicles/BaseVehicle;I\)Z",
        ],
    },
    {
        "name": "MDFX_VehicleWalkFloorGuard（依賴：PathFindBehavior2 曝露給 Lua）",
        "class": "zombie.Lua.LuaManager$Exposer",
        "depends": [r"// class zombie/pathfind/PathFindBehavior2\s+\d+: invokevirtual #\d+\s+// Method setExposed:"],
    },
    {
        "name": "MDFX_VehicleWalkFloorGuard（依賴：引擎方法表在 __classmetatables）",
        "class": "se.krka.kahlua.vm.KahluaUtil",
        "depends": [r"// String __classmetatables"],
    },
    {
        "name": "MDFX_VehicleWalkFloorGuard（成因：沒有引擎蓋的車走 pathToVehicleAdjacent）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehicleMenu.lua",
        "crash": [LuaShape("else ISTimedActionQueue.add(ISPathFindAction:pathToVehicleAdjacent(playerObj, vehicle)) end"
                           " ISTimedActionQueue.add(ISOpenMechanicsUIAction:new(playerObj, vehicle, engineHood))")],
    },
    {
        "name": "MDFX_VehicleWalkFloorGuard（成因：走路動作直接呼叫引擎）",
        "file": "media/lua/client/Vehicles/TimedActions/ISPathFindAction.lua",
        "crash": [LuaShape("if self.goal[1] == 'VehicleAdjacent' then self.character:getPathFindBehavior2():pathToVehicleAdjacent(self.goal[2]) end")],
    },
    {
        "name": "MDFX_BasementVoidGuard（成因：所在格先換成下一步那一格，位移縮短後 doStairs 仍照它算高度）",
        "class": "zombie.iso.IsoMovingObject",
        "crash": [
            # DoCollide（IsoMovingObject.java:1504）一開頭就把所在格換成下一步位置那一格
            r"private boolean DoCollide\(int\);(?:(?!\n  \S)[\s\S])*?// Method getNextX:\(\)F\s+\d+: aload_0\s+\d+: invokevirtual #\d+\s+"
            r"// Method getNextY:\(\)F\s+\d+: invokevirtual #\d+\s+// Method setCurrentSquareFromPosition:\(FF\)V",
            # postupdate（:996-1008）：位移乘 getGlobalMovementMod（每幀超過 0.01 格才乘）→ setX／setY → doStairs → findCurrentGridSquare。
            # 轉紅＝官方改了這段的順序或條件，重跑 E2E basement-void 對照組
            r"public void postupdate\(\);(?:(?!\n  \S)[\s\S])*?// Method DoCollide:\(I\)Z(?:(?!\n  \S)[\s\S])*?"
            r"// Method getGlobalMovementMod:\(\)F(?:(?!\n  \S)[\s\S])*?// float 0\.01f(?:(?!\n  \S)[\s\S])*?// Method setY:\(F\)F"
            r"(?:(?!\n  \S)(?!// Method findCurrentGridSquare:)[\s\S])*?// Method doStairs:\(\)V"
            r"(?:(?!\n  \S)[\s\S])*?// Method findCurrentGridSquare:\(\)Lzombie/iso/IsoGridSquare;",
            # doStairs（:277-281）：所在格是樓梯頂、高度小數不到 0.1、正下方也是樓梯頂 → 改照下面那道樓梯算高度
            r"public void doStairs\(\);(?:(?!\n  \S)[\s\S])*?// float 0\.1f(?:(?!\n  \S)[\s\S])*?"
            r"// Field zombie/iso/IsoGridSquare\.z:I\s+\d+: iconst_1\s+\d+: isub\s+\d+: invokevirtual #\d+\s+"
            r"// Method zombie/iso/IsoCell\.getGridSquare:\(III\)Lzombie/iso/IsoGridSquare;\s+\d+: astore_2"
            r"(?:(?!\n  \S)[\s\S])*?IsoObjectType\.stairsTW(?:(?!\n  \S)[\s\S])*?\d+: aload_2\s+\d+: astore_1",
        ],
        "formula": [
            # getGlobalMovementMod（:801）：所在格有樓梯時回 0.75。跨格那一步因此變短、人留在原來那一格
            r"public float getGlobalMovementMod\(boolean\);(?:(?!\n  \S)[\s\S])*?// Method zombie/iso/IsoGridSquare\.HasStairs:\(\)Z\s+"
            r"\d+: ifeq\s+\d+\s+\d+: ldc(?:_w)?\s+#\d+\s+// float 0\.75f\s+\d+: freturn",
        ],
        "depends": [
            # setX／setY 同時設下一步位置（:495-498）：守衛放回後同一幀的 postupdate 不會再把人移回去
            r"public float setX\(float\);(?:(?!\n  \S)[\s\S])*?// Method setNextX:\(F\)F",
            r"public float setY\(float\);(?:(?!\n  \S)[\s\S])*?// Method setNextY:\(F\)F",
            r"public float setZ\(float\);",
            r"public float setLastX\(float\);",
            r"public float setLastY\(float\);",
            r"public float setLastZ\(float\);",
            r"public zombie\.iso\.IsoGridSquare getCurrentSquare\(\);",
            r"public void setCurrentSquareFromPosition\(\);",
        ],
    },
    {
        "name": "MDFX_BasementVoidGuard（前提：掉落計算照所在格；依賴：掉落欄位的 setter）",
        "class": "zombie.characters.IsoGameCharacter",
        "depends": [
            # updateFalling（IsoGameCharacter.java:9573-9616）用 getHeightAboveFloor，後者看所在格的 TreatAsSolidFloor：
            # 守衛放回時要把所在格一起換掉，否則同一幀照牆外那一格繼續往下掉（實機 fxbv-fix-sp30-1111k）
            r"private void updateFalling\(\);(?:(?!\n  \S)[\s\S])*?// Method getHeightAboveFloor:\(\)F",
            r"public float getHeightAboveFloor\(\);(?:(?!\n  \S)[\s\S])*?// Field current:Lzombie/iso/IsoGridSquare;"
            r"(?:(?!\n  \S)[\s\S])*?// Method zombie/iso/IsoGridSquare\.TreatAsSolidFloor:\(\)Z",
            r"public void setFallTime\(float\);",
            r"public void setLastFallSpeed\(float\);",
            r"public void setbFalling\(boolean\);",
            r"public zombie\.vehicles\.BaseVehicle getVehicle\(\);",
        ],
    },
    {
        "name": "MDFX_BasementVoidGuard（前提：OnPlayerUpdate 在同一幀的掉落計算之前；依賴：IsoPlayer）",
        "class": "zombie.characters.IsoPlayer",
        "depends": [
            # updateInternal1（IsoPlayer.java:2064-2085）：updateInternal2（裡面觸發 OnPlayerUpdate，:2291）之後才呼叫上層的 update（掉落計算在裡面）
            r"private void updateInternal1\(\);(?:(?!\n  \S)[\s\S])*?// Method updateInternal2:\(\)Z(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/characters/IsoLivingCharacter\.update:\(\)V",
            r"private boolean updateInternal2\(\);(?:(?!\n  \S)[\s\S])*?// String OnPlayerUpdate",
            r"public boolean isLocalPlayer\(\);",
            r"public boolean isNoClip\(\);",
            r"public final int getPlayerNum\(\);",
        ],
    },
    {
        "name": "MDFX_BasementVoidGuard（依賴：IsoGridSquare）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            r"public boolean TreatAsSolidFloor\(\);",
            r"public boolean isSolid\(\);",
            r"public boolean isSolidTrans\(\);",
            r"public zombie\.iso\.IsoChunk getChunk\(\);",
        ],
    },
    {
        "name": "MDFX_BasementVoidGuard（依賴：IsoChunk.getMinLevel）",
        "class": "zombie.iso.IsoChunk",
        "depends": [
            r"public int getMinLevel\(\);",
        ],
    },
    {
        "name": "MDFX_BasementVoidGuard（依賴：IsoCell.getGridSquare）",
        "class": "zombie.iso.IsoCell",
        "depends": [
            r"public zombie\.iso\.IsoGridSquare getGridSquare\(int, int, int\);",
        ],
    },
    {
        "name": "MDFX_BasementVoidGuard（依賴：getTimestampMs）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static long getTimestampMs\(\);",
        ],
    },
    {
        "name": "MDFX_WindowFaceGuard",
        "file": "media/lua/shared/Moveables/ISMoveableSpriteProps.lua",
        "crash": [
            # :1941 北向與否多看了 hasFaces()：沒有換面資料的北向窗被當成西向。行變了＝官方動了這個判斷，重跑 E2E window-faces 對照組
            r'local\s+isNorth\s*=\s*\(self:hasFaces\(\)\s+and\s+self\.facing\s*==\s*"N"\s+or\s+self\.facing\s*==\s*"S"\)\s+or\s+false',
        ],
        "depends": [
            # wrapper 的包裝目標與參數順序
            r"function\s+ISMoveableSpriteProps:canPlaceMoveableInternal\s*\(\s*_character\s*,\s*_square\s*,\s*_item\s*,\s*_forceTypeObject\s*\)",
            # 「把 facing 暫時改成 S 就會找北牆窗框」的前提：:1941 把 "S" 當北向、:1942／:1944 照 isNorth 找窗框與已有的窗
            r'self:getWallForFacing\(_square,\s*isNorth\s+and\s+"S"\s+or\s+"E",\s*"WindowFrame"\)',
            r"_square:getWindow\(isNorth\s+and\s+GridSquareEdgeFacingDirection\.NORTH_SOUTH\s+or\s+GridSquareEdgeFacingDirection\.EAST_WEST\)",
            # 放下去那一段（placeMoveableInternal :2077）直接照 Facing 判北向：判斷放行後窗會放在北牆
            r'local\s+north\s*=\s*self\.facing\s+and\s+\(self\.facing\s*==\s*"N"\s+or\s+self\.facing\s*==\s*"S"\)',
            # 完成端（多人是伺服器）會再判一次（placeMoveable :2050）：本補丁放 shared/ 的理由
            r"if\s+item\s+and\s+\(self:canPlaceMoveableInternal\(_character,\s*_square,\s*item\)\s+or\s+_forceAllow\)\s+then",
        ],
    },
    # ── MDFX_MoveableNestGuard：搬家具時，遊戲會把舊紀錄一層層包起來 ─────────────
    {
        "name": "MDFX_MoveableNestGuard",
        "file": "media/lua/shared/Moveables/ISMoveableSpriteProps.lua",
        "crash": [
            # 撿起（saveThumpableParameters :1330-1332）把家具整份資料複製進物品。行變了＝官方可能已經不存舊紀錄
            LuaShape("""if _object:hasModData() then
                _table.modData = copyTable(_object:getModData())
            end"""),
            # 放下（placeMoveableInternal :2431-2434）把物品整份資料抄上家具，連剛攤回的那份一起
            LuaShape("""if obj and _item and _item:hasModData() and _item:getModData().movableData == nil then
                for key, value in pairs(_item:getModData()) do
                    obj:getModData()[key] = value"""),
        ],
        "depends": [
            # 包裝目標、參數順序，以及認原版紀錄用的三個欄位（:1306-1309）
            LuaShape("""function ISMoveableSpriteProps:saveThumpableParameters(_table, _object)
                _table.name = _object:getName() or ""
                _table.health = _object:getHealth()
                _table.maxHealth = _object:getMaxHealth()"""),
            # 拿掉的那份在上一次放下時已經攤回家具（restoreThumpableParameters :1346-1348）
            LuaShape("""if type(modData.modData) == "table" then
                for key, value in pairs(modData.modData) do
                    obj:getModData()[key] = value"""),
            # 兩個呼叫點：整組收成一件（:1291-1293）與一般撿起（:1404-1405）
            LuaShape("""if instanceof(obj, "IsoThumpable") then
                self:saveThumpableParameters(item:getModData(), obj);"""),
            LuaShape("""if instanceof(_object, "IsoThumpable") then
                self:saveThumpableParameters(item:getModData(), _object);"""),
        ],
        "exithint": [r"modData\.modData\s*=\s*nil"],
    },
    # ── MDFX_PaintedMoveGuard：上過漆的家具搬起來，放下還是原本的顏色 ─────────────
    {
        "name": "MDFX_PaintedMoveGuard",
        "file": "media/lua/shared/Moveables/ISMoveableSpriteProps.lua",
        "crash": [
            # 玩家蓋的：撿起（:1311）存成 Java 物件，放下（:1356-1357）只認那個物件。行變了＝官方可能已經改存成存得進檔的形式
            LuaShape("_table.color = _object:getCustomColor()"),
            LuaShape("""if type(modData.color) == "userdata" then
                obj:setCustomColor(modData.color)"""),
            # 其他的：撿起時只存 IsoThumpable（:1404-1405），另一條只管 movableData
            LuaShape("""if instanceof(_object, "IsoThumpable") then
                self:saveThumpableParameters(item:getModData(), _object);
                else
                if _object:hasModData() and _object:getModData().movableData then"""),
            # 牆上層架放下時建 IsoObject，不走還原（:2346-2350）
            LuaShape("""else
                obj = IsoObject.new(getCell(), _square, itemSprite);
                end
                else
                obj = IsoObject.new(getCell(), _square, itemSprite);"""),
            # 收成一件的大桌：只存點到的那一格（:1290-1295）。收成的物品在送給玩家之前由 instanceItem 做出來，修正在那時記顏色
            LuaShape("""local item = self:instanceItem(spriteGrid:getAnchorSprite():getName());
                if instanceof(obj, "IsoThumpable") then
                    self:saveThumpableParameters(item:getModData(), obj);
                end
                _character:getInventory():AddItem(item);
                sendAddItemToContainer(_character:getInventory(), item);
                end"""),
            # 放下時只有第一格拿到那個物品（:2037-2043）
            LuaShape("""for i, gridMember in ipairs(sgrid) do
                local gridItem = self:instanceItem(gridMember.sprite:getName());
                if gridMember.sprite == spriteGrid:getAnchorSprite() then
                    gridItem = item;
                end
                self:placeMoveableInternal(_character, gridMember.square, gridItem, gridMember.sprite:getName())"""),
        ],
        "depends": [
            # 六個包裝目標與參數順序（:215、:1265、:1380、:1978、:2079、:2585）
            LuaShape("function ISMoveableSpriteProps:instanceItem(_spriteNameOverride)"),
            LuaShape("function ISMoveableSpriteProps:placeMoveable(_character, _square, _origSpriteName, _forceAllow)"),
            LuaShape("function ISMoveableSpriteProps:pickUpMoveable(_character, _square, _createItem, _forceAllow)"),
            LuaShape("function ISMoveableSpriteProps:pickUpMoveableInternal(_character, _square, _object, _sprInstance, _spriteName, _createItem, _rotating)"),
            LuaShape("function ISMoveableSpriteProps:placeMoveableInternal(_character, _square, _item, _spriteName)"),
            LuaShape("function ISMoveableSpriteProps:restoreComponentsAfterPlacing(obj, components)"),
            # 每一塊的物品都由 instanceItem 做（:1383）；整件的先逐格撿（:1277-1282），再做收成的那件
            LuaShape("""local item = self:instanceItem(_spriteName);
                if item or (objIsIsoWindow and _object:isDestroyed()) then"""),
            LuaShape("""table.insert(items, self:pickUpMoveableInternal(_character, gridMember.square, gridMember.object, gridMember.sprInstance,
                gridMember.sprite:getName(), createItem, _forceAllow));
                end"""),
            # 轉向時每一格直接拿自己那格的暫時物品放下（rotateMoveable :2889-2898）
            LuaShape("self:placeMoveableInternal(_character, gridMember.square, items[i], gridMember.sprite:getName())"),
            # 上色的時機：加進地圖、送給其他玩家之前（:2538-2542）
            LuaShape("""self:restoreComponentsAfterPlacing(obj, components)
                _square:AddSpecialObject(obj, insertIndex);
                if isServer() then
                    obj:transmitCompleteItemToClients();"""),
        ],
    },
    {
        "name": "MDFX_PaintedMoveGuard（物品資料存檔時略過 Java 物件）",
        "class": "se.krka.kahlua.j2se.KahluaTableImpl",
        "crash": [
            # getValueByte（KahluaTableImpl.java:408-418）只認字串、數字、布林與表，其餘回 -1、不寫進檔
            r"private static byte getValueByte\(java\.lang\.Object\);\s+Code:\s+"
            r"\d+: aload_0\s+\d+: instanceof\s+#\d+\s+// class java/lang/String\s(?:(?!\n  \S)(?!instanceof)[\s\S])*"
            r"instanceof\s+#\d+\s+// class java/lang/Double\s(?:(?!\n  \S)(?!instanceof)[\s\S])*"
            r"instanceof\s+#\d+\s+// class java/lang/Boolean\s(?:(?!\n  \S)(?!instanceof)[\s\S])*"
            r"instanceof\s+#\d+\s+// class se/krka/kahlua/j2se/KahluaTableImpl\s(?:(?!\n  \S)(?!instanceof)[\s\S])*?iconst_m1\s+\d+: ireturn",
        ],
    },
    {
        "name": "MDFX_PaintedMoveGuard（讀寫用的四個色值）",
        "class": "zombie.iso.IsoObject",
        "depends": [
            r"public zombie\.core\.textures\.ColorInfo getCustomColor\(\);",
            r"public void setCustomColor\(float, float, float, float\);",
        ],
    },
    {
        "name": "MDFX_PaintedMoveGuard（大桌的第幾格）",
        "class": "zombie.iso.sprite.IsoSpriteGrid",
        "depends": [r"public int getSpriteIndex\(zombie\.iso\.sprite\.IsoSprite\);"],
    },
    {
        "name": "MDFX_PaintedMoveGuard（從 Lua 讀四個色值）",
        "class": "zombie.core.textures.ColorInfo",
        "depends": [r"public float getR\(\);", r"public float getG\(\);", r"public float getB\(\);", r"public float getA\(\);"],
    },
    # ── MDFX_PaintSync：多人剛漆完的顏色由伺服器指令送，擋掉原版那一則 ─────────────
    {
        "name": "MDFX_PaintSync（漆的動作）",
        "file": "media/lua/shared/BuildingObjects/TimedActions/ISPaintAction.lua",
        "crash": [
            # 木箱換成白色圖塊（:41-43）沒有送給玩家。行變了＝官方可能補了 transmitUpdatedSpriteToClients
            LuaShape("""function ISPaintAction:complete()
                if self.thumpable:getSprite() == getSprite("carpentry_01_16") then
                    self.thumpable:setSpriteFromName("carpentry_02_104")
                end
                local modData = self.thumpable:getModData();"""),
            # 上色、送顏色（:70-73）：補丁靠攔這一次 transmitCustomColorToClients 知道漆好了
            LuaShape("""if not sprite then
                local color = OtherPainting[paintingType][self.painting];
                self.thumpable:setCustomColor(ColorInfo.new(color.r, color.g, color.b, 1));
                self.thumpable:transmitCustomColorToClients();
                else"""),
        ],
    },
    {
        "name": "MDFX_PaintSync（顏色訊息的樓層寫 4 個位元組、讀 1 個）",
        "class": "zombie.network.packets.CustomColorPacket",
        "crash": [
            r"public void write\(zombie\.core\.network\.ByteBufferWriter\);" + N + r"// Field squareZ:B\s+\d+: invokevirtual #\d+\s+// Method zombie/core/network/ByteBufferWriter\.putInt:\(I\)V",
            r"public void parse\(zombie\.core\.network\.ByteBufferReader, zombie\.network\.IConnection\);" + N
            + r"ByteBufferReader\.getByte:\(\)B\s+\d+: putfield\s+#\d+\s+// Field squareZ:B",
        ],
        "depends": [
            # 只修樓層還不能退場：同一個顏色物件會交給每一件（processClient），先漆的會跟著變成最後那一色
            r"public void processClient\(zombie\.core\.raknet\.UdpConnection\);" + N
            + r"// Field colorInfo:Lzombie/core/textures/ColorInfo;\s+\d+: invokevirtual #\d+\s+// Method zombie/iso/IsoObject\.setCustomColor:\(Lzombie/core/textures/ColorInfo;\)V",
        ],
    },
    {
        "name": "MDFX_PaintSync（讀寫物件用的引擎函式）",
        "class": "zombie.iso.IsoObject",
        "depends": [
            r"public void transmitCustomColorToClients\(\);",
            r"public int getObjectIndex\(\);",
            r"public void setSpriteFromName\(java\.lang\.String\);",
            r"public void setCustomColor\(float, float, float, float\);",
        ],
    },
    {
        "name": "MDFX_PaintSync（那一格還在不在畫面範圍）",
        "class": "zombie.iso.IsoCell",
        "depends": [r"public boolean isInChunkMap\(int, int\);"],
    },
    {
        "name": "MDFX_PaintSync（停用檔）",
        "class": "zombie.Lua.ModStorage",
        "depends": [r"public boolean exists\(java\.lang\.String\);"],
    },
    # ── MDFX_HutchGrabOnce：雙手抱著同一件東西按雞舍的「拿取」，排了兩次放下 ─────────────
    {
        "name": "MDFX_HutchGrabOnce（缺陷：兩手各排一次放下，沒比是不是同一件；依賴：接著排 ISHutchGrabAnimal 或 ISHutchGrabCorpseAction）",
        "file": "media/lua/client/ISUI/Hutch/ISHutchUI.lua",
        "crash": [
            LuaShape("""function ISHutchRoost:onButtonGrab()
                local animal = self:getAnimal()
                if animal then
                    if luautils.walkAdj(self.playerObj, self.hutchUI.hutch:getEntrySq()) then
                        if self.playerObj:getPrimaryHandItem() then
                            ISTimedActionQueue.add(ISUnequipAction:new(self.playerObj, self.playerObj:getPrimaryHandItem(), 50));
                        end
                        if self.playerObj:getSecondaryHandItem() then
                            ISTimedActionQueue.add(ISUnequipAction:new(self.playerObj, self.playerObj:getSecondaryHandItem(), 50));
                        end
                        if animal:isDead() then
                            if not self:getBody() then
                                ISTimedActionQueue.add(ISHutchGrabAnimal:new(self.playerObj, self.index, self.hutchUI.hutch))
                                return;
                            end
                            ISTimedActionQueue.add(ISHutchGrabCorpseAction:new(self.playerObj, self.index, self.hutchUI.hutch))
                        else
                            ISTimedActionQueue.add(ISHutchGrabAnimal:new(self.playerObj, self.index, self.hutchUI.hutch))
                        end
                    end
                end
            end"""),
        ],
        "depends": [
            # 右鍵選單每次打開才讀 self.onButtonGrab，包得到
            LuaShape("""option = context:addOption(getText("ContextMenu_Grab"), self, self.onButtonGrab);"""),
        ],
    },
    {
        "name": "MDFX_HutchGrabOnce、MDFX_EquipDropOnce（依賴：只有空佇列加進去的第一個動作會馬上開始；插隊中的動作另外計數）",
        "file": "media/lua/client/TimedActions/ISTimedActionQueue.lua",
        "depends": [
            LuaShape("""function ISTimedActionQueue:addToQueue (action)
                local count = #self.queue;
                table.insert(self.queue, action );
                if count == 0 then
                    self.current = action;
                    action:begin();
                end
            end"""),
            LuaShape("""function ISTimedActionQueue:isCurrentActionAddingOtherActions()
                local current = self.queue[1]
                return (current ~= nil) and current._isAddingActions and (tonumber(current._numAddedActions) ~= nil)
            end"""),
        ],
    },
    {
        "name": "MDFX_HutchGrabOnce、MDFX_EquipDropOnce（依賴：同一件東西一次放下就清空兩手）",
        "file": "media/lua/shared/TimedActions/ISUnequipAction.lua",
        "depends": [
            LuaShape("""if self.item == self.character:getPrimaryHandItem() then
                if (self.item:isTwoHandWeapon() or self.item:isRequiresEquippedBothHands()) and self.item == self.character:getSecondaryHandItem() then
                    self.character:setSecondaryHandItem(nil);
                end
                self.character:setPrimaryHandItem(nil);
            end"""),
            LuaShape("""if self.item == self.character:getSecondaryHandItem() then
                if (self.item:isTwoHandWeapon() or self.item:isRequiresEquippedBothHands()) and self.item == self.character:getPrimaryHandItem() then
                    self.character:setPrimaryHandItem(nil);
                end
                self.character:setSecondaryHandItem(nil);
            end"""),
        ],
    },
    # ── MDFX_EquipDropOnce：雙手抱著重物，一次裝備兩件的選單排了兩次放下 ─────────────
    {
        "name": "MDFX_EquipDropOnce（缺陷：每裝備一件就替主手的重物排一次放下，沒看是不是已經排了；依賴：放下、搬進身上、裝備的順序）",
        "file": "media/lua/client/ISUI/ISInventoryPaneContextMenu.lua",
        "crash": [
            LuaShape("""ISInventoryPaneContextMenu.equipWeapon = function(weapon, primary, twoHands, player, alwaysTurnOn)
                    local playerObj = getSpecificPlayer(player)
                    if isForceDropHeavyItem(playerObj:getPrimaryHandItem()) then
                        ISTimedActionQueue.add(ISUnequipAction:new(playerObj, playerObj:getPrimaryHandItem(), 50));
                    end
                    if weapon:getWorldItem() then
                        local action = ISInventoryTransferUtil.newInventoryTransferAction(playerObj, weapon, weapon:getContainer(), playerObj:getInventory())
                        action.maxTime = 20
                        ISTimedActionQueue.add(action)
                        ISTimedActionQueue.add(ISEquipWeaponAction:new(playerObj, weapon, 1, primary, twoHands, alwaysTurnOn));
                        return
                    end
                    ISInventoryPaneContextMenu.transferIfNeeded(playerObj, weapon)
                    ISTimedActionQueue.add(ISEquipWeaponAction:new(playerObj, weapon, 50, primary, twoHands, alwaysTurnOn));
                end"""),
        ],
        "depends": [
            # 上魚餌、換魚鉤、換釣線：連著裝備兩件；拆魚餌：先放下副手再裝備釣竿
            LuaShape("""ISInventoryPaneContextMenu.removeLure = function(player, fishingRod)
                    if getSpecificPlayer(player):getSecondaryHandItem() ~= nil then
                        ISTimedActionQueue.add(ISUnequipAction:new(getSpecificPlayer(player), getSpecificPlayer(player):getSecondaryHandItem(), 50));
                    end
                    ISInventoryPaneContextMenu.equipWeapon(fishingRod, true, false, player);
                    ISTimedActionQueue.add(AIRemoveLureAction:new(getSpecificPlayer(player), fishingRod));
                end"""),
            LuaShape("""ISInventoryPaneContextMenu.addLure = function(player, fishingRod, lure)
                    ISInventoryPaneContextMenu.transferIfNeeded(getSpecificPlayer(player), lure)
                    ISInventoryPaneContextMenu.equipWeapon(lure, false, false, player);
                    ISInventoryPaneContextMenu.equipWeapon(fishingRod, true, false, player);
                    ISTimedActionQueue.add(AIAttachLureAction:new(getSpecificPlayer(player), fishingRod, lure));
                end"""),
            LuaShape("""ISInventoryPaneContextMenu.changeHook = function(player, fishingRod, hook)
                    ISInventoryPaneContextMenu.transferIfNeeded(getSpecificPlayer(player), hook)
                    ISInventoryPaneContextMenu.equipWeapon(hook, false, false, player);
                    ISInventoryPaneContextMenu.equipWeapon(fishingRod, true, false, player);
                    ISTimedActionQueue.add(ISChangeFishingRodEquip:new(getSpecificPlayer(player), fishingRod, hook));
                end"""),
            LuaShape("""ISInventoryPaneContextMenu.changeLine = function(player, fishingRod, line)
                    ISInventoryPaneContextMenu.transferIfNeeded(getSpecificPlayer(player), line)
                    ISInventoryPaneContextMenu.equipWeapon(line, false, false, player);
                    ISInventoryPaneContextMenu.equipWeapon(fishingRod, true, false, player);
                    ISTimedActionQueue.add(ISChangeFishingRodEquip:new(getSpecificPlayer(player), fishingRod, line));
                end"""),
            LuaShape("""ISInventoryPaneContextMenu.onUpgradeWeapon = function(weapon, part, player)
                    ISInventoryPaneContextMenu.transferIfNeeded(player, weapon)
                    ISInventoryPaneContextMenu.transferIfNeeded(player, part)
                    ISInventoryPaneContextMenu.equipWeapon(part, false, false, player:getPlayerNum());
                    local screwdriver = player:getInventory():getFirstTagEvalRecurse(ItemTag.SCREWDRIVER, predicateNotBroken)
                    if screwdriver then
                        ISInventoryPaneContextMenu.equipWeapon(screwdriver, true, false, player:getPlayerNum());
                    end
                    ISTimedActionQueue.add(ISUpgradeWeapon:new(player, weapon, part));
                end"""),
        ],
    },
    {
        "name": "MDFX_EquipDropOnce（依賴：清血跡、清塗鴉連著裝備兩件；加油機一桶裝備一次）",
        "file": "media/lua/client/ISUI/ISWorldObjectContextMenu.lua",
        "depends": [
            LuaShape("""ISInventoryPaneContextMenu.equipWeapon(item, true, false, player)
                ISInventoryPaneContextMenu.equipWeapon(bleach, false, false, player)"""),
            LuaShape("""ISInventoryPaneContextMenu.equipWeapon(item, true, false, player)
                ISInventoryPaneContextMenu.equipWeapon(cleaner, false, false, player)"""),
            LuaShape("""ISWorldObjectContextMenu.transferIfNeeded(playerObj, item)
                ISInventoryPaneContextMenu.equipWeapon(item, false, false, playerObj:getPlayerNum())
                ISTimedActionQueue.add(ISTakeFuel:new(playerObj, fuelObject, item, unequip and i == #fuelContainerList))"""),
        ],
    },
    {
        "name": "MDFX_EquipDropOnce（依賴：從車抽油連著裝備兩件）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehiclePartMenu.lua",
        "depends": [
            LuaShape("""ISVehiclePartMenu.toPlayerInventory(playerObj, item)
                ISTimedActionQueue.add(ISPathFindAction:pathToVehicleArea(playerObj, part:getVehicle(), part:getArea()))
                ISInventoryPaneContextMenu.equipWeapon(item, false, false, playerObj:getPlayerNum())
                ISInventoryPaneContextMenu.equipWeapon(hose, true, false, playerObj:getPlayerNum())
                ISTimedActionQueue.add(ISTakeGasolineFromVehicle:new(playerObj, part, item, fuelContainerList, unequipSecondary, unequipPrimary))"""),
        ],
    },
    {
        "name": "MDFX_EquipDropOnce（依賴：重物的判斷；動作拿的東西放在 item、petrolCan）",
        "file": "media/lua/shared/TimedActions/ISEquipWeaponAction.lua",
        "depends": [
            LuaShape("""function isForceDropHeavyItem(item)
                return (item ~= nil) and (item:isForceDropHeavyItem())
            end"""),
            LuaShape("""o.item = item;"""),
        ],
    },
    {
        "name": "MDFX_EquipDropOnce（依賴：裝油動作的油桶放在 petrolCan）",
        "file": "media/lua/shared/TimedActions/ISTakeFuel.lua",
        "depends": [LuaShape("""o.petrolCan = petrolCan;""")],
    },
    # ── MDFX_DoorSheetView：多人拆掉玻璃門上拉著的床單，光線和視線還是被擋住 ─────────────
    {
        "name": "MDFX_DoorSheetView（缺陷：客戶端拆床單時沒給角色，丟例外後沒重算；依賴：拆掉只看得到 HasCurtains 變 nil）",
        "class": "zombie.iso.objects.IsoDoor",
        "crash": [
            # IsoDoor.java:2538-2539
            r"public void loadChange\(" + N + r"IsoObjectChange\.REMOVE_SHEET:" + N + r"if_acmpne\s+\d+\s+\d+: aload_0\s+\d+: aconst_null\s+\d+: invokevirtual #\d+\s+// Method removeSheet:",
            # :2381-2387、2391-2401：先記成沒有床單，馬上用沒給的角色；重算只在有角色時做
            r"public void removeSheet\(zombie\.characters\.IsoGameCharacter\);" + N + r"iconst_0\s+\d+: putfield\s+#\d+\s+// Field hasCurtain:Z\s+\d+: aload_1\s+"
            r"\d+: invokevirtual #\d+\s+// Method zombie/characters/IsoGameCharacter\.getInventory:" + N + r"IsoObjectChange\.REMOVE_SHEET:" + N
            + r"\d+: aload_1\s+\d+: ifnull" + N + r"LosUtil\.cachecleared:" + N + r"GameTime\.lightSourceUpdate:F" + N + r"IsoGridSquare\.setRecalcLightTime:" + N + r"IsoGridSquare\.RecalcProperties:",
        ],
        "depends": [
            r"public boolean canAddCurtain\(\);" + N + r"IsoPropertyType\.GARAGE_DOOR:" + N + r"// String SlidingGlassDoor" + N + r"// String doorTrans",
            r"public zombie\.iso\.objects\.IsoDoor HasCurtains\(\);" + N + r"// Field hasCurtain:Z",
            # :2291：拉動門簾時多做視線陰影
            r"public void setCurtainOpen\(boolean\);" + N + r"IsoGridSquare\.RecalcProperties:" + N + r"// Method invalidateVispolyChunkLevel:",
            # :2718-2753：雙開門中間兩扇拆掉重建，直接放進清單
            r"private static void toggleDoubleDoorObject\(" + N + r"IsoGridSquare\.RemoveTileObject:" + N + r"// class zombie/iso/objects/IsoDoor" + N
            + r"IsoGridSquare\.getSpecialObjects:\(\)Ljava/util/List;\s+\d+: aload\s+\d+\s+\d+: invokeinterface #\d+,\s+2\s+// InterfaceMethod java/util/List\.add:",
        ],
    },
    {
        "name": "MDFX_DoorSheetView（依賴：圖塊表是 HashMap，轉得成 Lua 表；invalidateLighting 清舊視線）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static se\.krka\.kahlua\.vm\.KahluaTable transformIntoKahluaTable\(java\.util\.HashMap<java\.lang\.Object, java\.lang\.Object>\);",
            r"public static void invalidateLighting\(\);" + N + r"LosUtil\.cachecleared:" + N + r"IsoGridSquare\.setRecalcLightTime:" + N + r"GameTime\.lightSourceUpdate:F",
        ],
    },
    {
        "name": "MDFX_DoorSheetView（依賴：圖塊表）",
        "class": "zombie.iso.sprite.IsoSpriteManager",
        "depends": [r"public java\.util\.Map<java\.lang\.String, zombie\.iso\.sprite\.IsoSprite> getNamedMap\(\);" + N + r"// Field namedMap:Ljava/util/HashMap;"],
    },
    {
        "name": "MDFX_DoorSheetView（依賴：依圖塊名稱收地圖物件）",
        "class": "zombie.Lua.MapObjects",
        "depends": [r"public static void OnLoadWithSprite\(se\.krka\.kahlua\.vm\.KahluaTable, se\.krka\.kahlua\.vm\.LuaClosure, int\);"],
    },
    {
        "name": "MDFX_DoorSheetView（依賴：圖塊都載入後、地圖之前觸發事件並帶 manager）",
        "class": "zombie.iso.IsoWorld",
        "depends": [r"// String OnLoadedTileDefinitions\s+\d+: aload_3\s+\d+: invokestatic\s+#\d+\s+// Method zombie/Lua/LuaEventManager\.triggerEvent:" + N + r"// Method loadedTileDefinitions:\(\)V"],
    },
    # ── MDFX_AddSheetQueue：多人連續掛床單只掛上第一片 ─────────────
    {
        "name": "MDFX_AddSheetQueue（缺陷：門窗已有床單或背包沒床單就不成立）",
        "file": "media/lua/shared/TimedActions/ISAddSheetAction.lua",
        "crash": [
            LuaShape("""function ISAddSheetAction:isValid()
                if self.item:HasCurtains() then return false end
                return self.character:getInventory():contains("Sheet");
            end"""),
        ],
        "depends": [LuaShape("self.item:addSheet(self.character)")],
    },
    {
        "name": "MDFX_AddSheetQueue（缺陷：中斷會清掉整條佇列）",
        "file": "media/lua/shared/TimedActions/ISBaseTimedAction.lua",
        "crash": [LuaShape("""function ISBaseTimedAction:stop()
            ISTimedActionQueue.getTimedActionQueue(self.character):resetQueue();""")],
        "depends": [LuaShape("""function ISBaseTimedAction:isStarted()
            return self.action and self.action:isStarted()
        end""")],
    },
    {
        "name": "MDFX_AddSheetQueue（缺陷：做完了要 isValid 成立、進 update 才收得到）",
        "class": "zombie.characters.CharacterTimedActions.LuaTimedActionNew",
        "crash": [r"public void update\(\);" + N + r"ActionManager\.isDone:" + N + r"// Method forceComplete:\(\)V" + N + r"ActionManager\.isRejected:" + N + r"// Method forceStop:\(\)V"],
    },
    {
        "name": "MDFX_AddSheetQueue（缺陷：伺服器先執行再通知做完）",
        "class": "zombie.core.ActionManager",
        "crash": [r"public static void update\(\);" + N + r"// Method zombie/core/Action\.perform:\(\)Z" + N + r"TransactionState\.Done:" + N + r"PacketType\.send:"],
    },
    {
        "name": "MDFX_AddSheetQueue（依賴：窗的 HasCurtains 兩側都看，要掛的那一側由站的位置決定）",
        "class": "zombie.iso.objects.IsoWindow",
        "depends": [
            r"public zombie\.iso\.objects\.IsoCurtain HasCurtains\(\);" + N + r"// Method getOppositeSquare:" + N + r"IsoGridSquare\.getCurtain:" + N + r"// Method getSquare:" + N + r"IsoGridSquare\.getCurtain:",
            r"public zombie\.iso\.IsoGridSquare getAddSheetSquare\(zombie\.characters\.IsoGameCharacter\);",
        ],
    },
    # ── MDFX_RemoveSheetQueue：多人連續拆床單只拆第一片 ─────────────
    {
        "name": "MDFX_RemoveSheetQueue（缺陷：床單不見就不成立；依賴：stop 只清佇列、complete 交給物件自己拆）",
        "file": "media/lua/shared/TimedActions/ISRemoveSheetAction.lua",
        "crash": [
            LuaShape("""function ISRemoveSheetAction:isValid()
                if self.item:getObjectIndex() == -1 then return false end
                return instanceof(self.item, "IsoCurtain") or (self.item:HasCurtains() ~= nil)
            end"""),
        ],
        "depends": [
            LuaShape("""function ISRemoveSheetAction:stop()
                ISBaseTimedAction.stop(self);
            end"""),
            LuaShape("""function ISRemoveSheetAction:complete()
                if instanceof(self.item, 'IsoCurtain') or instanceof(self.item, 'IsoDoor') then
                    self.item:removeSheet(self.character)"""),
        ],
    },
    {
        "name": "MDFX_RemoveSheetQueue（缺陷：中斷會清掉整條佇列；依賴：做完時對佇列做的事）",
        "file": "media/lua/shared/TimedActions/ISBaseTimedAction.lua",
        "crash": [LuaShape("""function ISBaseTimedAction:stop()
            ISTimedActionQueue.getTimedActionQueue(self.character):resetQueue();
            self.character:setIsFarming(false);
        end""")],
        "depends": [
            LuaShape("""function ISBaseTimedAction:perform()
                ISTimedActionQueue.getTimedActionQueue(self.character):onCompleted(self);
                ISLogSystem.logAction(self);
                self.character:setIsFarming(false);
            end"""),
            LuaShape("""function ISBaseTimedAction:isStarted()
                return self.action and self.action:isStarted()
            end"""),
        ],
    },
    {
        "name": "MDFX_RemoveSheetQueue（依賴：onCompleted 移掉自己、開始下一個）",
        "file": "media/lua/client/TimedActions/ISTimedActionQueue.lua",
        "depends": [
            LuaShape("""self:removeFromQueue(action)
                self.current = self.queue[1]
                if self.current then
                    if not checkIsValid or self.current:isValidStart() then"""),
        ],
    },
    {
        "name": "MDFX_RemoveSheetQueue（缺陷：不成立就中斷；依賴：問完 isValid 馬上叫 stop，之後只移出舊的那一個）",
        "class": "zombie.characters.IsoGameCharacter",
        "crash": [
            r"// Method zombie/characters/CharacterTimedActions/BaseAction\.valid:\(\)Z" + N + r"BaseAction\.waitToStart:\(\)V" + N + r"BaseAction\.update:\(\)V" + N
            + r"BaseAction\.started:Z" + N + r"BaseAction\.forceStop:Z" + N + r"BaseAction\.stop:\(\)V" + N + r"// Method java/util/Stack\.removeElement:",
        ],
        "depends": [r"public boolean isCurrentState\(zombie\.ai\.State\);"],
    },
    {
        "name": "MDFX_RemoveSheetQueue（依賴：先叫 Lua 的 stop，再通知伺服器取消舊的那一個）",
        "class": "zombie.characters.CharacterTimedActions.LuaTimedActionNew",
        "depends": [r"public void stop\(\);" + N + r"// String stop\s" + N + r"LuaCaller\.pcall:" + N + r"ActionManager\.remove:" + N + r"PacketType\.GeneralAction:" + N + r"// Field transactionId:B"],
    },
    {
        "name": "MDFX_RemoveSheetQueue（缺陷：伺服器到時間直接執行，不再問成不成立；依賴：回 false 會送拒絕）",
        "class": "zombie.core.ActionManager",
        "crash": [
            r"public static void update\(\);(?!(?:(?!\n  \S)[\s\S])*isValid)" + N + r"// Field zombie/core/Action\.endTime:J" + N + r"// Method zombie/core/Action\.perform:\(\)Z" + N
            + r"TransactionState\.Done:" + N + r"TransactionState\.Reject:",
        ],
    },
    {
        "name": "MDFX_RemoveSheetQueue（缺陷：窗簾不看還在不在就給床單）",
        "class": "zombie.iso.objects.IsoCurtain",
        "crash": [
            r"public void removeSheet\(zombie\.characters\.IsoGameCharacter\);\s+Code:\s+0: aload_0\s+\d+: getfield\s+#\d+\s+// Field square:Lzombie/iso/IsoGridSquare;\s+"
            r"\d+: aload_0\s+\d+: invokevirtual #\d+\s+// Method zombie/iso/IsoGridSquare\.transmitRemoveItemFromSquare:\(Lzombie/iso/IsoObject;\)I\s+\d+: pop\s+"
            r"\d+: aload_1\s+\d+: invokevirtual #\d+\s+// Method zombie/characters/IsoGameCharacter\.getInventory:\(\)Lzombie/inventory/ItemContainer;\s+"
            r"\d+: ldc\s+#\d+\s+// String Base\.Sheet",
        ],
    },
    {
        "name": "MDFX_RemoveSheetQueue（依賴：門會先看有沒有床單）",
        "class": "zombie.iso.objects.IsoDoor",
        "depends": [r"public void removeSheet\(zombie\.characters\.IsoGameCharacter\);\s+Code:\s+0: aload_0\s+\d+: getfield\s+#\d+\s+// Field hasCurtain:Z\s+\d+: ifne\s+\d+\s+\d+: return"],
    },
    {
        "name": "MDFX_RemoveSheetQueue（依賴：受擊時強制停下手上的動作）",
        "class": "zombie.ai.states.PlayerHitReactionState",
        "depends": [r"public static zombie\.ai\.states\.PlayerHitReactionState instance\(\);", r"public void enter\(" + N + r"BaseAction\.forceStop:\(\)V"],
    },
    {
        "name": "MDFX_RemoveSheetQueue（依賴：被玩家打到時強制停下手上的動作）",
        "class": "zombie.ai.states.PlayerHitReactionPVPState",
        "depends": [r"public static zombie\.ai\.states\.PlayerHitReactionPVPState instance\(\);", r"public void enter\(" + N + r"BaseAction\.forceStop:\(\)V"],
    },
    # ── MDFX_PaintDoorFence：木門、矮柵欄看得到漆色，招牌顏色正確 ─────────────
    # 這一支只認 42.23.0（檔頭「只認 GAME 這一版」）：任何一條 CHANGED，或遊戲換版，都要重看畫面才能改 GAME
    {
        "name": "MDFX_PaintDoorFence（鎖定的版本 42.23.0；變了＝線上已自動停用，要重驗再開）",
        "class": "zombie.core.Core",
        "depends": [
            r"static \{\};" + N + r"bipush\s+42\s+\d+: bipush\s+23\s+\d+: iconst_0\s+\d+: ldc(?:_w)?\s+#\d+\s+// String[ ]*\n" + N
            + r"// Field gameVersion:Lzombie/core/GameVersion;",
            r"public java\.lang\.String getVersionNumber\(\);",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（門：用那一格的光畫 3D 模型，不看漆色，會看高亮色）",
        "class": "zombie.iso.IsoObject",
        "crash": [
            r"protected boolean renderModel\(float, float, float, zombie\.core\.textures\.ColorInfo\);"
            r"(?!(?:(?!\n  \S)[\s\S])*[cC]ustomColor)" + N + r"// Method zombie/iso/objects/IsoThumpable\.isDoor:\(\)Z" + N
            + r"// Method zombie/iso/IsoGridSquare\.getLightInfo:" + N + r"\.shouldRenderObjectHighlight:" + N
            + r"// Method getHighlightColor:\(I\)" + N + r"// Method zombie/core/skinnedmodel/model/IsoObjectModelDrawer\.renderMain:",
            # 矮柵欄：漆色在 prepareToRender 乘上去，之後交給 WallShaper；高亮色在這裡變成 tint，畫完歸零
            r"public void renderWallTileOnly\(" + N + r"// Method prepareToRender:" + N + r"\.shouldRenderObjectHighlight:" + N
            + r"// Method getHighlightColor:\(I\)" + N + r"// Method zombie/core/Color\.colorToABGR:\(FFFF\)I" + N
            + r"// Method zombie/iso/sprite/shapers/WallShaper\.setTintColor:\(I\)V" + N + r"// Method zombie/iso/sprite/IsoSprite\.render:" + N
            + r"iconst_0\s+\d+: invokevirtual #\d+\s+// Method zombie/iso/sprite/shapers/WallShaper\.setTintColor:\(I\)V",
        ],
        "depends": [
            r"public void renderWallTile\(" + N + r"// Method renderModel:\(FFFLzombie/core/textures/ColorInfo;\)Z",
            # 高亮每位玩家各一份；第三個參數 false＝一直亮著；預設色 0.9,1,0,1
            r"public boolean isHighlighted\(int\);",
            r"public void setHighlighted\(int, boolean, boolean\);" + N + r"\.registerObject:" + N + r"\.unregisterObject:" + N
            + r"iload_3\s+\d+: invokevirtual #\d+\s+// Method setHighlightRenderOnce:\(IZ\)V",
            r"public zombie\.core\.textures\.ColorInfo getHighlightColor\(int\);",
            r"public void setHighlightColor\(int, float, float, float, float\);",
            r"getOrCreateHighlightColor\(int\);" + N + r"// float 0\.9f\s+\d+: fconst_1\s+\d+: fconst_0\s+\d+: fconst_1",
            r"public void setCustomColor\(zombie\.core\.textures\.ColorInfo\);",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（矮柵欄：先用四角的光蓋掉漆色，再套高亮色）",
        "class": "zombie.iso.sprite.shapers.WallShaper",
        "crash": [
            r"public void accept\(zombie\.core\.textures\.TextureDraw\);" + N + r"// Method zombie/core/Color\.blendBGR:\(II\)I" + N
            + r"// Field colTint:I" + N + r"// Method zombie/core/Color\.tintABGR:\(II\)I",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（柵欄每一邊用哪幾個角的光）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            rf"public int DoWallLighting{side}\(" + N + N.join(
                rf"(?:iconst_|bipush\s+){i}\s+\d+: iload\s+\d+\s+\d+: invokevirtual #\d+\s+// Method getVertLight:\(II\)I" for i in corners)
            for side, corners in (("N", (0, 1, 4, 5)), ("W", (0, 3, 4, 7)), ("NW", (0, 3, 1, 4, 7, 5)))
        ] + [
            r"public int getVertLight\(int, int\);" + N + r"iload_2\s+\d+: aaload\s+\d+: iload_1\s+\d+: invokeinterface #\d+,\s+2\s+// InterfaceMethod \S+\.lightverts:\(I\)I",
            r"public zombie\.core\.textures\.ColorInfo getLightInfo\(int\);",
            r"public boolean isCouldSee\(int\);",
            r"public zombie\.iso\.areas\.IsoRoom getRoom\(\);",
            r"public zombie\.iso\.IsoChunk getChunk\(\);",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（自己站的那間房間永遠算看得到，不會變黑）",
        "class": "zombie.iso.LightingJNI",
        "depends": [
            r"public static boolean isRoomVisible\(int, int, int, long\);" + N + r"// Method zombie/characters/IsoPlayer\.getCurrentRoomDef:" + N
            + r"// Field zombie/iso/RoomDef\.metaId:J",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（角的光是 ABGR 整數，最高位固定 255）",
        "class": "zombie.iso.LightingJNI$JNILighting",
        "depends": [
            r"fload\s+8\s+\d+: f2i\s+\d+: iconst_0\s+\d+: ishl\s+\d+: fload\s+9\s+\d+: f2i\s+\d+: bipush\s+8\s+\d+: ishl\s+\d+: ior\s+"
            r"\d+: fload\s+10\s+\d+: f2i\s+\d+: bipush\s+16\s+\d+: ishl\s+\d+: ior\s+\d+: ldc\s+#\d+\s+// int -16777216\s+\d+: ior\s+\d+: iastore",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（一格在畫面上的大小：64、32、192）",
        "class": "zombie.iso.IsoUtils",
        "depends": [
            r"public static float XToScreen\(float, float, float, int\);" + N + r"float 64\.0f" + N + r"float 64\.0f\s+\d+: fmul\s+\d+: fsub",
            r"public static float YToScreen\(float, float, float, int\);" + N + r"float 32\.0f" + N + r"float 32\.0f" + N + r"float 192\.0f",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（玩家畫面的位置與大小）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static float isoToScreenX\(int, float, float, float\);" + N + r"PlayerCamera\.getOffX:" + N + r"PlayerCamera\.zoom:F\s+\d+: fdiv" + N + r"IsoCamera\.getScreenLeft:",
            r"public static float isoToScreenY\(int, float, float, float\);" + N + r"PlayerCamera\.getOffY:" + N + r"PlayerCamera\.zoom:F\s+\d+: fdiv" + N + r"IsoCamera\.getScreenTop:",
            r"public static int getPlayerScreenLeft\(int\);", r"public static int getPlayerScreenTop\(int\);",
            r"public static int getPlayerScreenWidth\(int\);", r"public static int getPlayerScreenHeight\(int\);",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（門簾用門的高亮色；原版的木門掛不上）",
        "class": "zombie.iso.objects.IsoDoor",
        "depends": [
            r"private boolean renderCurtainModel\(" + N + r"\.shouldRenderObjectHighlight:" + N + r"// Method getHighlightColor:\(I\)",
            r"public zombie\.iso\.objects\.IsoDoor HasCurtains\(\);",
            r"public boolean canAddCurtain\(\);" + N + r"// String doorTrans",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（指著鑰匙：先改附近每扇門的高亮色，再點亮對得上的）",
        "class": "zombie.inventory.types.Key",
        "depends": [
            r"public static void setHighlightDoors\(int, zombie\.inventory\.InventoryItem\);" + N + r"// Method isPadlock:\(\)Z" + N
            + r"// Method isDigitalPadlock:\(\)Z" + N + r"IsoObject\.setHighlighted:\(IZ\)V" + N
            + r"IsoObject\.setHighlightColor:\(ILzombie/core/textures/ColorInfo;\)V" + N + r"IsoDoor\.checkKeyHighlight:\(I\)V",
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（依圖塊名稱收地圖物件）",
        "class": "zombie.Lua.MapObjects",
        "depends": [r"public static void OnLoadWithSprite\(se\.krka\.kahlua\.vm\.KahluaTable, se\.krka\.kahlua\.vm\.LuaClosure, int\);"],
    },
    {
        "name": "MDFX_PaintDoorFence（招牌：藍色分量重讀第 2 格）",
        "class": "zombie.entity.components.build.BuildLogic",
        "crash": [
            r"private zombie\.core\.Color getPaintColor\(java\.lang\.String\);" + N + r"// String PaintMenuItems" + N
            + N.join(rf"iconst_{i}\s+\d+: invokeinterface #\d+,\s+2\s+// InterfaceMethod se/krka/kahlua/vm/KahluaTable\.rawget:\(I\)" for i in (1, 2, 2))
            + N + r'// Method zombie/core/Color\."<init>":\(FFF\)V',
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（招牌：建造視窗把顏色交給游標）",
        "file": "media/lua/client/Entity/ISUI/BuildRecipe/ISBuildPanel.lua",
        "depends": [LuaShape("self.buildEntity = ISPaintCursor:new(_player, _wallCoveringParams.actionType:toString(), _wallCoveringParams)")],
    },
    {
        "name": "MDFX_PaintDoorFence（招牌：游標把三個值交給動作）",
        "file": "media/lua/server/BuildingObjects/ISPaintCursor.lua",
        "depends": [
            LuaShape("function ISPaintCursor:new(character, action, args)"),
            LuaShape('if self.action == "paintSign" then'),
            LuaShape("ISPaintSignAction:new(playerObj, object, paintCan, args.sign, args.r, args.g, args.b, 100)"),
        ],
    },
    {
        "name": "MDFX_PaintDoorFence（招牌：動作照三個值畫）",
        "file": "media/lua/shared/BuildingObjects/TimedActions/ISPaintSignAction.lua",
        "depends": [LuaShape('self.wall:setOverlaySprite("constructedobjects_signs_01_" .. self.sign, self.r or 1.0, self.g or 1.0, self.b or 1.0, 1)')],
    },
    {
        "name": "MDFX_PaintDoorFence（油漆表第 3 格是藍色）",
        "file": "media/lua/shared/BuildingObjects/ISPaintMenu.lua",
        "depends": [LuaShape('ISPaintMenu.PaintMenuItems = { { paint = "PaintBlue", text = "ContextMenu_Blue", color = { 0.35,0.35,0.80 } },')],
    },
    {
        "name": "MDFX_PaintDoorFence（23 種圖塊的方向、可上漆；木門沒有 doorTrans）",
        "file": "media/tile_definitions/newtiledefinitions.tiles.txt",
        "depends": [
            rf"(?m)^\s*// {tile}\s*\n\s*tile\s*\n\s*\{{(?![^}}]*doorTrans)[^}}]*IsPaintable = [^}}]*\b{prop} = "
            for prop, tiles in (
                ("doorW", ("carpentry_01_52", "carpentry_01_56")),
                ("doorN", ("carpentry_01_53", "carpentry_01_57")),
                ("PaintingType", ("carpentry_01_54", "carpentry_01_55", "carpentry_01_58")),
                ("WallWTrans", ("carpentry_02_48", "fencing_damaged_01_163", "fencing_damaged_01_165", "fencing_damaged_03_155", "fencing_damaged_03_157")),
                ("WallNTrans", ("carpentry_02_49", "fencing_damaged_01_160", "fencing_damaged_01_162", "fencing_damaged_03_152", "fencing_damaged_03_154")),
                ("WallNWTrans", ("carpentry_02_50", "fencing_damaged_01_166", "fencing_damaged_01_167", "fencing_damaged_03_158", "fencing_damaged_03_159")),
            ) for tile in tiles
        ] + [r"(?m)^\s*// carpentry_01_59\s*\n\s*tile\s*\n\s*\{(?![^}]*doorTrans)[^}]*Material = Door"],
    },
    # ── MDFX_StaleWornGuard：放到地上（或別的容器）的物品還留在穿戴清單，伺服器定期拿掉 ─────────────
    {
        "name": "MDFX_StaleWornGuard（成因：伺服器放下物品時不碰穿戴）",
        "file": "media/lua/shared/TimedActions/ISDropWorldItemAction.lua",
        "crash": [
            # complete :81-91：放到地上再移出物品欄，中間沒有脫下。行變了＝官方動了這段，重跑 E2E stale-worn 對照組
            r"local worldItem = self\.sq:AddWorldInventoryItem\(self\.item,[^\n]*\n(?:(?!removeWornItem)[\s\S])*?"
            r"self\.character:getInventory\(\):Remove\(self\.item\);\s*"
            r"sendRemoveItemFromContainer\(self\.character:getInventory\(\),\s*self\.item\);\s*if instanceof\(worldItem",
        ],
        "exithint": [
            # 官方若讓放下的動作自己脫下
            r"removeWornItem|setWornItem|getWornItems\(\):remove",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（成因：要不要先脫下，由客戶端排動作時判斷）",
        "file": "media/lua/server/BuildingObjects/ISPlace3DItemCursor.lua",
        "crash": [
            # create :38-40（:27-29 是「全部放置」的同一段）
            r'if self\.chr:isEquipped\(item\) then\s*ISTimedActionQueue\.add\(ISUnequipAction:new\(self\.chr, item, 1, "place"\)\);',
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（成因：伺服器照客戶端的清單穿回；物品欄沒有就另建一件）",
        "class": "zombie.network.packets.SyncClothingPacket",
        "crash": [
            # process（SyncClothingPacket.java:192-204）：getItemWithID 找不到 → CreateItem → setID（沿用清單上的編號）→ WornItems.setItem。
            # 守衛把「另建的物件、同編號的真物品這位玩家穿過」當殘留；轉紅＝官方改了伺服器收清單的方式，重看守衛的判定
            # 開頭那段鎖 :193 的 Clothing 轉型：背包轉不過去，所以每收到一次清單都重穿（另建）一次
            # setID 那段：另建的物件不沿用編號的話，守衛照編號比先例就永遠對不上
            r"private void process\(\);(?:(?!\n  \S)[\s\S])*?// Method zombie/characters/WornItems/WornItems\.getItemById:\(I\)Lzombie/inventory/InventoryItem;"
            r"\s+\d+: ldc(?:_w)?\s+#\d+\s+// class zombie/inventory/types/Clothing"
            r"(?:(?!\n  \S)[\s\S])*?// Method zombie/inventory/ItemContainer\.getItemWithID:\(I\)Lzombie/inventory/InventoryItem;"
            r"(?:(?!\n  \S)[\s\S])*?// Method zombie/inventory/InventoryItemFactory\.CreateItem:\(Ljava/lang/String;\)Lzombie/inventory/InventoryItem;"
            r"(?:(?!\n  \S)[\s\S])*?// Method zombie/inventory/InventoryItem\.setID:\(I\)V"
            r"(?:(?!\n  \S)[\s\S])*?// Method zombie/characters/WornItems/WornItems\.setItem:",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（依賴：removeWornItem 走 setWornItem、結尾 syncClothing；isDead）",
        "class": "zombie.characters.IsoGameCharacter",
        "depends": [
            # removeWornItem(item, forceDropTooHeavy)（IsoGameCharacter.java:3516-3518）
            r"public void removeWornItem\(zombie\.inventory\.InventoryItem, boolean\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method setWornItem:\(Lzombie/scripting/objects/ItemBodyLocation;Lzombie/inventory/InventoryItem;Z\)V",
            # setWornItem（:3460-3505）
            WORN_SET + N + r"// Method syncClothing:\(\)V",
            # 先排除仍在地上或容器裡的物品，才移出更新清單
            WORN_SET + N + r"// Method zombie/inventory/InventoryItem\.isOnGroundOrInAContainer:\(\)Z"
            + r"\s+\d+: ifne\s+\d+" + N + r"// Method zombie/inventory/InventoryItem\.removeFromProcessItems:\(\)V",
            r"public boolean isDead\(\);",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（依賴：伺服器同步穿戴只傳給相關連線）",
        "class": "zombie.characters.IsoPlayer",
        "depends": [
            CLOTHING_PACKET + N + RELATIVE_SEND + N + r"// Field zombie/network/PacketTypes\$PacketType\.SyncVisuals:" + N + RELATIVE_SEND,
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（依賴：WornItems）",
        "class": "zombie.characters.WornItems.WornItems",
        "depends": [
            r"public zombie\.inventory\.InventoryItem getItemByIndex\(int\);",
            r"public int size\(\);",
            r"public boolean contains\(zombie\.inventory\.InventoryItem\);",
            r"public zombie\.scripting\.objects\.ItemBodyLocation getLocation\(zombie\.inventory\.InventoryItem\);",
            r"public zombie\.characters\.WornItems\.BodyLocationGroup getBodyLocationGroup\(\);",
            # setItem（WornItems.java:53-59）：可同時穿多件的部位不移除舊的。這行沒了＝多件部位也拿得掉，守衛可以不再跳過
            r"(?s)public void setItem\(zombie\.scripting\.objects\.ItemBodyLocation, zombie\.inventory\.InventoryItem\);"
            r"(?:(?!\n  [a-z]).)*?BodyLocationGroup\.isMultiItem:",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（依賴：部位能不能同時穿多件）",
        "class": "zombie.characters.WornItems.BodyLocationGroup",
        "depends": [
            r"public boolean isMultiItem\(zombie\.scripting\.objects\.ItemBodyLocation\);",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（依賴：物品所在的容器與地上物件）",
        "class": "zombie.inventory.InventoryItem",
        "depends": [
            r"public zombie\.inventory\.ItemContainer getContainer\(\);",
            r"public zombie\.iso\.objects\.IsoWorldInventoryObject getWorldItem\(\);",
            r"public int getID\(\);",
            r"public void removeFromProcessItems\(\);" + N + REMOVE_PROCESS,
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（前提：移出物品欄後 getContainer() 是 null）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            # Remove(InventoryItem)（ItemContainer.java:2084-2094）
            r"public void Remove\(zombie\.inventory\.InventoryItem\);(?:(?!\n  \S)[\s\S])*?aconst_null\s+\d+: putfield\s+#\d+\s+"
            r"// Field zombie/inventory/InventoryItem\.container:",
        ],
        "exithint": [
            # 官方若在物品離開容器時順手脫下（Remove 已經呼叫 removeFromHands，最自然的修法位置）
            r"public void Remove\(zombie\.inventory\.InventoryItem\);(?:(?!\n  \S)[\s\S])*?// Method zombie/characters/IsoGameCharacter\.removeWornItem:",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（前提：放到地上的物品有 getWorldItem()）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            # AddWorldInventoryItem(item, x, y, height, transmit, synchSpawn)（IsoGridSquare.java:6066-6126）
            r"public zombie\.inventory\.InventoryItem AddWorldInventoryItem\(zombie\.inventory\.InventoryItem, float, float, float, boolean, boolean\);"
            r"(?:(?!\n  \S)[\s\S])*?// Method zombie/inventory/InventoryItem\.setWorldItem:",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（依賴：IsoCell.addToProcessItems）",
        "class": "zombie.iso.IsoCell",
        "depends": [
            # IsoCell.java:2294-2301：取消待移除、沒有才加入
            r"public void addToProcessItems\(zombie\.inventory\.InventoryItem\);" + N
            + r"// InterfaceMethod java/util/Set\.remove:" + N + r"// Method java/util/ArrayList\.contains:"
            + N + r"// Method java/util/ArrayList\.add:",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（依賴：getOnlinePlayers 在伺服器回 GameServer.getPlayers）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            ONLINE_PLAYERS,
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（單人：OnTickEvenPaused 在 IsoWorld.update 與 OnTick 之前）",
        "class": "zombie.gameStates.IngameState",
        "depends": [
            # IngameState.java:1346、:1535、:1653。單人掛 OnTickEvenPaused 是因為外觀 MOD 在 OnTick 才把穿戴清單換成複製品；
            # 順序變了＝單人讀到的可能不是真清單，重跑 E2E stale-worn 的單人修正組
            r"// String OnTickEvenPaused(?:(?!\n  \S)[\s\S])*?// Method zombie/iso/IsoWorld\.update:\(\)V"
            r"(?:(?!\n  \S)[\s\S])*?// Method onTick:\(\)V",
        ],
    },
    {
        "name": "MDFX_StaleWornGuard（單人：本機玩家）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            # LuaManager.java:3901-3903、:4184-4186
            r"public static int getNumActivePlayers\(\);",
            r"public static zombie\.characters\.IsoPlayer getSpecificPlayer\(int\);",
        ],
    },
    # ── MDFX_SledgehammerGuard：缺片的多格物件大錘拆不掉（原版完成後只補移除被敲的那一片）＋照原版伺服器規則先檢查 ─────────────
    {
        "name": "MDFX_SledgehammerGuard",
        "file": "media/lua/shared/TimedActions/ISDestroyStuffAction.lua",
        "crash": [
            # :329-330 一般物件用一個參數的移除（安全移除）。行變了＝官方動了大錘的移除方式，重跑 E2E broken-multitile 對照組
            r"else --not a corner wall, just remove it\s*self\.item:getSquare\(\):transmitRemoveItemFromSquare\(self\.item\)",
        ],
        "depends": [
            # wrapper 的包裝目標
            r"function\s+ISDestroyStuffAction:complete\s*\(\s*\)",
            # 「回 true＝原版判定可拆、也試著移除了」的前提：complete 結尾回 true（:349）
            r"return true;\s*end\s*function\s+ISDestroyStuffAction:getDuration",
            # 被敲那一片自己的容器原版先倒了（:132）；守衛只多擋有 component 的物件
            r"self\.item:dumpContentsInSquare\(\)",
            # 原版伺服器端的兩道規則（:116-130）：守衛的 refusal 照這兩段寫。轉紅＝原版改了規則，refusal 要跟著改
            r"function\s+ISDestroyStuffAction:hasSledgehammerInRange\s*\(\s*character\s*,\s*item\s*\)",
            r"if not self\.character:isBuildCheat\(\) and not self:hasSledgehammerInRange\(self\.character, self\.item\) then\s*return false",
            r'if getServerOptions\(\):getBoolean\("SledgehammerOnlyInSafehouse"\) then\s*local role = self\.character:getRole\(\)\s*'
            r"local isPrivileged = role and role:hasCapability\(Capability\.UseBuildCheat\)\s*if not isPrivileged then\s*"
            r"local safe = SafeHouse\.isSafeHouse\(self\.item:getSquare\(\), nil, false\)\s*"
            r"if not \(safe and safe:playerAllowed\(self\.character\)\) then\s*return false",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（前之二：多人伺服器多查的四道）",
        "file": "media/lua/shared/TimedActions/ISDestroyStuffAction.lua",
        "exithint": [
            # complete 的拆除規則有變動時提醒對版：complete 裡出現選項、安全屋互動、兩個高度相比或游標的 canDestroy
            r"function ISDestroyStuffAction:complete\(\)(?:(?!\nfunction )[\s\S])*?"
            r"(?:AllowDestructionBySledgehammer|isSafehouseAllowInteract|canDestroy|" + Z_COMPARE + ")",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（目標種類：照抄原版游標的 canDestroy）",
        "file": "media/lua/server/BuildingObjects/ISDestroyCursor.lua",
        "depends": [
            # 守衛以 class 表當 self 呼叫這六個輔助函式（改了它們的 MOD 照樣生效）；任一個不在，守衛只跳過目標種類這一道
            r"function ISDestroyCursor:isBasementWallAdjacentToTheVoid\(object\)",
            r"function ISDestroyCursor:_isDoorWallN\(object\)",
            r"function ISDestroyCursor:_isDoorWallW\(object\)",
            r"function ISDestroyCursor:_isDoorN\(object\)",
            r"function ISDestroyCursor:_isDoorW\(object\)",
            r"function ISDestroyCursor:isFloorAtTopOfStairs\(object\)",
            # canDestroy 全文（:293-362）連續比對、註解與空白不算：任何增刪改都轉紅，
            # notDestroyable 與 test_sledgehammer_guard.lua 的 S15 樣本要跟著重新對照
            LuaShape("""
function ISDestroyCursor:canDestroy(object)
	if self:isBasementWallAdjacentToTheVoid(object) then
		return false
	end
	if self:_isDoorWallN(object) or self:_isDoorWallW(object) then
		local isNorth = self:_isDoorWallN(object)
		local objects = object:getSquare():getObjects()
		for i=1,objects:size() do
			local object2 = objects:get(i-1)
			if isNorth and self:_isDoorN(object2) and object ~= object2 then return false end
			if (not isNorth) and self:_isDoorW(object2) and object ~= object2 then return false end
		end
	end
	if self.dismantle then
		return object and instanceof(object, "IsoThumpable") and object:isDismantable()
	end
	if not object or not object:getSquare() or not object:getSprite() then return false end
	if instanceof(object, "IsoWorldInventoryObject") then return false end
	if instanceof(object, "IsoTree") then return false end
	local square = object:getSquare()
	local props = object:getProperties()
	if not props then return false end
	if props:has(IsoFlagType.vegitation) then return false end
	if props:has(IsoFlagType.climbSheetTopW) or props:has(IsoFlagType.climbSheetTopE) or
			props:has(IsoFlagType.climbSheetTopN) or props:has(IsoFlagType.climbSheetTopS) or
			props:has(IsoFlagType.climbSheetW) or props:has(IsoFlagType.climbSheetE) or
			props:has(IsoFlagType.climbSheetN) or props:has(IsoFlagType.climbSheetS) then
		return false
	end
	if object:getZ() > 0 and self:isFloorAtTopOfStairs(object) then return false end
	local spriteName = object:getSprite():getName()
	if spriteName then
		if spriteName == "advertising_01_14" then return false end
		if spriteName == "lighting_outdoor_01_16" then return false end
		if spriteName == "lighting_outdoor_01_17" then return false end
		if luautils.stringStarts(spriteName, 'blends_natural_02') then return false end
		if luautils.stringStarts(spriteName, 'blends_grassoverlays') then return false end
		if luautils.stringStarts(spriteName, 'd_') then return false end
		if luautils.stringStarts(spriteName, 'e_') then return false end
		if luautils.stringStarts(spriteName, 'f_') then return false end
		if luautils.stringStarts(spriteName, 'vegetation_') and not (luautils.stringStarts(spriteName, 'vegetation_indoor') or luautils.stringStarts(spriteName, "vegetation_drying")) then return false end
		if luautils.stringStarts(spriteName, 'trash_01') then return false end
		if luautils.stringStarts(spriteName, 'street_curbs') then return false end
	end
	if not square:isCouldSee(self.player) then
		if self:couldSeeOpposite(object, square) then return true end
		return false
	end
	if props:has(IsoFlagType.solidfloor) then return object:getZ() > 0 end
	return true
end
"""),
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：安全屋互動權限）",
        "class": "zombie.iso.areas.SafeHouse",
        "depends": [
            # SafeHouse.java:245-260：不在安全屋、有 CanGoInsideSafehouses、開戰中或成員都回 true；原版選單（ISWorldObjectContextMenuLogic.java:564）取同一個值
            r"public static boolean isSafehouseAllowInteract\(zombie\.iso\.IsoGridSquare, zombie\.characters\.IsoPlayer\);",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：伺服器選項 AllowDestructionBySledgehammer，預設 true）",
        "class": "zombie.network.ServerOptions",
        "depends": [
            r"// String AllowDestructionBySledgehammer\s+\d+: iconst_1\s+",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依據：原版選單在多人遊戲看 AllowDestructionBySledgehammer）",
        "class": "zombie.iso.ISWorldObjectContextMenuLogic",
        "depends": [
            r"private static void doDestroyMenu\((?:(?!\n  \S)[\s\S])*?// String AllowDestructionBySledgehammer",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：地下室臨虛空牆，原版游標的輔助函式呼叫）",
        "class": "zombie.iso.IsoCell",
        "depends": [
            r"public static boolean isBasementWallAdjacentToTheVoid_North\(zombie\.iso\.IsoObject\);",
            r"public static boolean isBasementWallAdjacentToTheVoid_West\(zombie\.iso\.IsoObject\);",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：有建造作弊權限的帳號不檢查四道規則）",
        "class": "zombie.characters.Capability",
        "depends": [
            r"public static final zombie\.characters\.Capability UseBuildCheat;",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（成因：伺服器的安全移除，多格物件找不齊整組就回 -1）",
        "class": "zombie.iso.IsoGridSquare",
        "crash": [
            # transmitRemoveItemFromSquare(obj, safelyRemove)（IsoGridSquare.java:5933-5960）：isObjectMultiSquare → getAllMultiTileObjects 回 false → 回 -1
            r"public int transmitRemoveItemFromSquare\(zombie\.iso\.IsoObject, boolean\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/IsoObjectUtils\.isObjectMultiSquare:\(Lzombie/iso/IsoObject;\)Z(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/IsoObjectUtils\.getAllMultiTileObjects:\(Lzombie/iso/IsoObject;Ljava/util/ArrayList;\)Z\s+\d+: ifeq"
            r"(?:(?!\n  \S)[\s\S])*?\d+: iconst_m1\s+\d+: ireturn",
        ],
        "depends": [
            # 一個參數的版本固定傳 true（:5929-5931）：守衛「再問一次」用的就是它
            r"public int transmitRemoveItemFromSquare\(zombie\.iso\.IsoObject\);\s+Code:\s+0: aload_0\s+1: aload_1\s+2: iconst_1\s+"
            r"3: invokevirtual #\d+\s+// Method transmitRemoveItemFromSquare:\(Lzombie/iso/IsoObject;Z\)I",
            # safelyRemove 是 false 時直接 GameServer.RemoveItemFromMap（只移除那一片、送客戶端）
            r"public int transmitRemoveItemFromSquare\(zombie\.iso\.IsoObject, boolean\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/IsoObjectUtils\.getAllMultiTileObjects:(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/network/GameServer\.RemoveItemFromMap:\(Lzombie/iso/IsoObject;\)I\s+\d+: ireturn\s*\n",
            # 單人：RemoveTileObject(obj, true) 走 IsoObjectUtils.safelyRemoveTileObjectFromSquare（:5705-5708）
            r"public int RemoveTileObject\(zombie\.iso\.IsoObject, boolean\);\s+Code:\s+0: iload_2\s+1: ifeq\s+\d+\s+4: aload_1\s+"
            r"5: invokestatic\s+#\d+\s+// Method zombie/iso/IsoObjectUtils\.safelyRemoveTileObjectFromSquare:\(Lzombie/iso/IsoObject;\)I",
            # 守衛看每一格有哪些物件
            r"public java\.util\.List<zombie\.iso\.IsoObject> getObjects\(\);",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（成因：單人的安全移除；多格的判斷看圖塊的 SpriteGrid）",
        "class": "zombie.iso.IsoObjectUtils",
        "crash": [
            # safelyRemoveTileObjectFromSquare（IsoObjectUtils.java:32-62）：getAllMultiTileObjects 回 false → 回 -1
            r"public static int safelyRemoveTileObjectFromSquare\(zombie\.iso\.IsoObject\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method getAllMultiTileObjects:\(Lzombie/iso/IsoObject;Ljava/util/ArrayList;\)Z\s+\d+: ifne"
            r"(?:(?!\n  \S)[\s\S])*?\d+: iconst_m1\s+\d+: ireturn",
        ],
        "depends": [
            # isObjectMultiSquare（:20-30）看圖塊的 SpriteGrid：守衛用 getSpriteGrid() 認多格圖塊
            r"public static boolean isObjectMultiSquare\(zombie\.iso\.IsoObject\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/sprite/IsoSprite\.getSpriteGrid:\(\)Lzombie/iso/sprite/IsoSpriteGrid;",
            # dumpContentsInSquare（:161-205）：整組找不齊就在倒 component 之前返回。守衛因此不管有 component 的物件；
            # 轉紅＝官方改了倒內容的順序，重看那個條件
            r"public static void dumpContentsInSquare\(zombie\.iso\.IsoObject\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method getAllMultiTileObjects:\(Lzombie/iso/IsoObject;Ljava/util/ArrayList;\)Z(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/entity/Component\.dumpContentsInSquare:\(\)V",
            # getSpriteGridMultiTileObjects（:115-155）找整組的走法：守衛的缺片判斷照這個順序看每一格。
            # 轉紅＝引擎改了找整組的方式，重看 hasMissingPiece 還對不對得上
            r"private static boolean getSpriteGridMultiTileObjects\(zombie\.iso\.IsoObject, java\.util\.ArrayList<zombie\.iso\.IsoObject>\);"
            r"(?:(?!\n  \S)[\s\S])*?IsoSpriteGrid\.getSpriteGridPosX:(?:(?!\n  \S)[\s\S])*?IsoSpriteGrid\.getSpriteGridPosY:"
            r"(?:(?!\n  \S)[\s\S])*?IsoSpriteGrid\.getSpriteGridPosZ:(?:(?!\n  \S)[\s\S])*?IsoSpriteGrid\.getLevels:"
            r"(?:(?!\n  \S)[\s\S])*?IsoCell\.getGridSquare:\(III\)Lzombie/iso/IsoGridSquare;"
            r"(?:(?!\n  \S)[\s\S])*?IsoSpriteGrid\.getSprite:\(III\)Lzombie/iso/sprite/IsoSprite;"
            r"(?:(?!\n  \S)[\s\S])*?// Method verifyObject:",
            # verifyObject（:157-159）比的是同一個圖塊物件
            r"private static boolean verifyObject\(zombie\.iso\.IsoObject, zombie\.iso\.sprite\.IsoSprite\);(?:(?!\n  \S)[\s\S])*?\d+: if_acmpne",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：物件還在不在格子上、圖塊的 SpriteGrid）",
        "class": "zombie.iso.IsoObject",
        "depends": [
            r"public int getObjectIndex\(\);",
            r"public zombie\.iso\.sprite\.IsoSpriteGrid getSpriteGrid\(\);",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：多格圖塊組的大小與每一格的圖塊）",
        "class": "zombie.iso.sprite.IsoSpriteGrid",
        "depends": [
            r"public zombie\.iso\.sprite\.IsoSprite getSprite\(int, int, int\);",
            r"public int getSpriteGridPosX\(zombie\.iso\.sprite\.IsoSprite\);",
            r"public int getSpriteGridPosY\(zombie\.iso\.sprite\.IsoSprite\);",
            r"public int getSpriteGridPosZ\(zombie\.iso\.sprite\.IsoSprite\);",
            r"public int getWidth\(\);",
            r"public int getHeight\(\);",
            r"public int getLevels\(\);",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：照座標取格子，沒載入回 null）",
        "class": "zombie.iso.IsoCell",
        "depends": [
            r"public zombie\.iso\.IsoGridSquare getGridSquare\(int, int, int\);",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：getCell）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static zombie\.iso\.IsoCell getCell\(\);",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（安裝：復查用的 OnInitGlobalModData）",
        "class": "zombie.world.moddata.GlobalModData",
        "depends": [
            # GlobalModData.java:54，由 IsoWorld.init 呼叫（單人與伺服器都在所有 Lua 載完之後）
            r"public void init\(\)(?:(?!\n  \S)[\s\S])*?// String OnInitGlobalModData",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（安裝：單人進場時才載 server/）",
        "class": "zombie.gameStates.GameLoadingState",
        "depends": [
            # GameLoadingState.java:149。OnGameBoot 在主選單就觸發過，所以復查不能掛它
            r"public void enter\(\);(?:(?!\n  \S)[\s\S])*?// String server\s+\d+: invokestatic\s+#\d+\s+"
            r"// Method zombie/Lua/LuaManager\.LoadDirBase:\(Ljava/lang/String;\)V",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：物件的 component 數）",
        "class": "zombie.entity.GameEntity",
        "depends": [
            r"public final int componentSize\(\);",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（前提：客戶端收到移除封包只移除那一個物件）",
        "class": "zombie.network.packets.RemoveItemFromSquarePacket",
        "depends": [
            # processClient（RemoveItemFromSquarePacket.java:75-97）：RemoveTileObject(o, 車庫門或雙扇門才整組)
            r"public void processClient\(zombie\.core\.raknet\.UdpConnection\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/IsoGridSquare\.RemoveTileObject:\(Lzombie/iso/IsoObject;Z\)I",
        ],
    },
    {
        "name": "MDFX_SledgehammerGuard（依賴：拒絕行的名稱）",
        "class": "zombie.characters.IsoPlayer",
        "depends": [
            r"public java\.lang\.String getUsername\(\);",
        ],
    },
    # ── MDFX_HutchGrabEggGuard：撿蛋時巢箱已經空了，伺服器照樣去拿下一顆 ─────────────
    {
        "name": "MDFX_HutchGrabEggGuard",
        "file": "media/lua/shared/TimedActions/Animals/ISHutchGrabEgg.lua",
        "crash": [
            # :53-56 拿蛋前不看巢裡還有沒有蛋。行變了＝官方動了拿蛋，重跑 E2E egg-empty 對照組
            r'if event == "update" then\s*local egg = self\.nestbox:removeEgg\(0\)\s*self\.hutch:sync\(\)\s*addXp\(self\.character, Perks\.Husbandry, 1\)',
        ],
        "depends": [
            # 包裝目標與參數
            r"function ISHutchGrabEgg:animEvent\(event, parameter\)",
            # 伺服器每 timePerEgg×20 毫秒送一次 "update"（:46-49）
            r'emulateAnimEvent\(self\.netAction, period, "update", nil\)',
            # 伺服器上 self.nestbox 是伺服器的巢箱（:84-85）
            r"o\.nestbox = hutch:getNestBox\(nestbox\)",
            # 伺服器上 getDuration 回 -1（:70-71）：守衛改道時用 forceComplete 結束動作（同原版擠奶）
            r"elseif isServer\(\) then\s*return -1;",
        ],
        "exithint": [
            # 官方在拿蛋前看蛋數的跡象
            r"function ISHutchGrabEgg:animEvent\((?:(?!\nfunction )[\s\S])*?getEggsNb",
        ],
    },
    {
        "name": "MDFX_HutchGrabEggGuard（成因與依賴：巢箱的蛋數與拿蛋）",
        "class": "zombie.iso.objects.IsoHutch$NestBox",
        "crash": [
            # IsoHutch.java:1219-1221：直接 eggs.remove(index)，空清單拋 IndexOutOfBounds
            r"public zombie\.inventory\.types\.Food removeEgg\(int\);\s+Code:\s+0: aload_0\s+1: getfield\s+#\d+\s+// Field eggs:Ljava/util/ArrayList;\s+"
            r"4: iload_1\s+5: invokevirtual #\d+\s+// Method java/util/ArrayList\.remove:\(I\)Ljava/lang/Object;",
        ],
        "depends": [
            r"public int getEggsNb\(\);",
        ],
    },
    {
        "name": "MDFX_HutchGrabEggGuard、MDFX_VehicleActionGuard（依賴：結束伺服器上的動作）",
        "class": "zombie.core.NetTimedAction",
        "depends": [
            # NetTimedAction.java:173-175：把 endTime 設成現在
            r"public void forceComplete\(\);\s+Code:\s+0: aload_0\s+1: invokestatic\s+#\d+\s+// Method zombie/GameTime\.getServerTimeMills:\(\)J\s+"
            r"4: putfield\s+#\d+\s+// Field endTime:J",
        ],
    },
    # ── MDFX_HutchFullGuard：雞舍沒有空位時，放雞的動作照樣把手上的動物移除 ─────────────
    {
        "name": "MDFX_HutchFullGuard（缺陷：不看放進去了沒就移除手上的動物）",
        "file": "media/lua/shared/TimedActions/Animals/ISPutAnimalInHutch.lua",
        "crash": [
            # :32-41 整支。行變了＝官方可能已經看回傳值或先查空位，重跑 E2E hutch-full 對照組
            LuaShape("""function ISPutAnimalInHutch:complete()
                local animal = self.character:getPrimaryHandItem();
                animal:getAnimal():getBehavior():setHourBeforeLeavingHutch(1);
                self.hutch:addAnimalInside(animal:getAnimal());
                sendRemoveItemFromContainer(self.character:getInventory(), animal);
                self.character:getInventory():Remove(animal);
                self.character:setPrimaryHandItem(nil);
                self.character:setSecondaryHandItem(nil);
                return true
            end"""),
        ],
        "depends": [LuaShape("o.hutch = hutch;")],
        "exithint": [r"(?:if|=)\s*(?:not\s+)?self\.hutch:addAnimalInside"],
    },
    {
        "name": "MDFX_HutchFullGuard（成因與依賴：引擎怎麼算有沒有空位）",
        "class": "zombie.iso.objects.IsoHutch",
        "crash": [
            # IsoHutch.java:771-793，從頭逐條連著比到寫進 animalInside：已經在裡面就回 false、沒有偏好格才抽一格、偏好的那格被占又抽不到別的空格就回 false，其餘一律放進去。
            # 官方在中間加任何拒絕條件（隻數、範圍）都會對不上
            r"public boolean addAnimalInside\(zombie\.characters\.animals\.IsoAnimal\);\s+Code:\s+0: aload_0\s+1: aload_1\s+2: iconst_1\s+"
            r"3: invokevirtual #\d+\s+// Method addAnimalInside:\(Lzombie/characters/animals/IsoAnimal;Z\)Z\s+6: ireturn",
            r"public boolean addAnimalInside\(zombie\.characters\.animals\.IsoAnimal, boolean\);\s+Code:\s+0: aload_0\s+"
            r"\d+: getfield\s+#\d+\s+// Field animalInside:\S+\s+\d+: aload_1\s+\d+: invokevirtual #\d+\s+// Method java/util/HashMap\.containsValue:\S+\s+\d+: ifeq\s+(\d+)\s+"
            r"\d+: getstatic\s+#\d+\s+// Field \S+\s+\d+: ldc_w\s+#\d+\s+// String animal already exists in animalInside\s+\d+: invokevirtual #\d+\s+// Method \S+\s+"
            r"\d+: iconst_0\s+\d+: ireturn\s+\1: aload_1\s+"
            r"\d+: invokevirtual #\d+\s+// Method \S+\.getData:\S+\s+\d+: invokevirtual #\d+\s+// Method \S+\.getPreferredHutchPosition:\(\)I\s+\d+: iconst_m1\s+\d+: if_icmpne\s+(\d+)\s+"
            r"\d+: aload_1\s+\d+: invokevirtual #\d+\s+// Method \S+\.getData:\S+\s+\d+: iconst_0\s+\d+: aload_0\s+\d+: invokevirtual #\d+\s+// Method getMaxAnimals:\(\)I\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method zombie/core/random/Rand\.Next:\(II\)I\s+\d+: invokevirtual #\d+\s+// Method \S+\.setPreferredHutchPosition:\(I\)V\s+"
            r"\2: aload_0\s+\d+: aload_1\s+\d+: invokevirtual #\d+\s+// Method \S+\.getData:\S+\s+\d+: invokevirtual #\d+\s+// Method \S+\.getPreferredHutchPosition:\(\)I\s+\d+: invokevirtual #\d+\s+"
            r"// Method isHutchPositionOccupied:\(I\)Z\s+\d+: ifeq\s+(\d+)\s+\d+: aload_0\s+\d+: invokevirtual #\d+\s+// Method pickRandomUnoccupiedHutchPosition:\(\)I\s+"
            r"\d+: istore_3\s+\d+: iload_3\s+\d+: iconst_m1\s+\d+: if_icmpne\s+(\d+)\s+\d+: iconst_0\s+\d+: ireturn\s+"
            r"\4: aload_1\s+\d+: invokevirtual #\d+\s+// Method \S+\.getData:\S+\s+\d+: iload_3\s+\d+: invokevirtual #\d+\s+// Method \S+\.setPreferredHutchPosition:\(I\)V\s+"
            r"\3: aload_0\s+\d+: getfield\s+#\d+\s+// Field animalInside:\S+\s+\d+: aload_1\s+\d+: invokevirtual #\d+\s+// Method \S+\.getData:\S+\s+"
            r"\d+: invokevirtual #\d+\s+// Method \S+\.getPreferredHutchPosition:\(\)I\s+\d+: invokestatic\s+#\d+\s+// Method java/lang/Integer\.valueOf:\S+\s+\d+: aload_1\s+"
            r"\d+: invokevirtual #\d+\s+// Method java/util/HashMap\.put:",
        ],
        "depends": [
            # 守衛的 hasRoom 照抄這三支（:763-773、:807-822）；規則變了要跟著改
            r"private boolean isHutchPositionOccupied\(int\);\s+Code:\s+0: aload_0\s+\d+: getfield\s+#\d+\s+// Field animalInside:\S+\s+\d+: iload_1\s+\d+: invokestatic\s+#\d+\s+// Method java/lang/Integer\.valueOf:\S+\s+"
            r"\d+: invokevirtual #\d+\s+// Method java/util/HashMap\.get:\S+\s+\d+: ifnonnull\s+(\d+)\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field deadBodiesInside:\S+\s+\d+: iload_1\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method java/lang/Integer\.valueOf:\S+\s+\d+: invokevirtual #\d+\s+// Method java/util/HashMap\.get:\S+\s+\d+: ifnonnull\s+\1\s+\d+: aload_0\s+\d+: iload_1\s+"
            r"\d+: invokevirtual #\d+\s+// Method checkNestBoxPrefPosition:\(I\)Z\s+\d+: ifeq\s+(\d+)\s+\1: iconst_1\s+\d+: goto\s+(\d+)\s+\2: iconst_0\s+\3: ireturn",
            r"private boolean checkNestBoxPrefPosition\(int\);\s+Code:\s+0: iconst_0" + N + r"// Method getMaxNestBox:\(\)I\s+\d+: iconst_1\s+\d+: iadd\s+\d+: if_icmpge"
            + N + r"// Method zombie/characters/animals/datas/AnimalData\.getPreferredHutchPosition:\(\)I\s+\d+: iload_1\s+\d+: if_icmpne",
            r"private int pickRandomUnoccupiedHutchPosition\(\);" + N + r"\d+: iconst_0\s+\d+: istore_2\s+\d+: iload_2\s+\d+: aload_0\s+\d+: invokevirtual #\d+\s+"
            r"// Method getMaxAnimals:\(\)I\s+\d+: if_icmpge" + N + r"// Method isHutchPositionOccupied:\(I\)Z\s+\d+: ifne",
            # Lua 讀得到的幾支（:1060-1070、:1120-1122）；沒有那個巢箱時回 null
            r"public java\.util\.HashMap<java\.lang\.Integer, zombie\.characters\.animals\.IsoAnimal> getAnimalInside\(\);",
            r"public zombie\.characters\.animals\.IsoAnimal getAnimal\(java\.lang\.Integer\);" + N + r"// Field animalInside:",
            r"public zombie\.iso\.objects\.IsoDeadBody getDeadBody\(java\.lang\.Integer\);" + N + r"// Field deadBodiesInside:",
            r"public zombie\.characters\.animals\.IsoAnimal getAnimalInNestBox\(java\.lang\.Integer\);" + N + r"ifnull\s+(\d+)" + N + r"\1: aconst_null",
            r"public int getMaxAnimals\(\);",
            r"public int getMaxNestBox\(\);",
        ],
    },
    {
        "name": "MDFX_HutchFullGuard（依賴：動物偏好的格子）",
        "class": "zombie.characters.animals.datas.AnimalData",
        "depends": [r"public int getPreferredHutchPosition\(\);"],
    },
    {
        "name": "MDFX_HutchFullGuard（依賴：從動物拿到牠的資料）",
        "class": "zombie.characters.animals.IsoAnimal",
        "depends": [r"public zombie\.characters\.animals\.datas\.AnimalData getData\(\);"],
    },
    {
        "name": "MDFX_HutchFullGuard（成因：右鍵選單只比隻數，不算巢箱裡母雞留著的位置）",
        "file": "media/lua/client/ISUI/Hutch/ISHutchMenu.lua",
        "crash": [LuaShape("if hutch:getAnimalInside():size() >= hutch:getMaxAnimals() then")],
    },
    {
        "name": "MDFX_HutchFullGuard（依賴：擋下時顯示的字「雞舍滿了」）",
        "file": "media/lua/shared/Translate/EN/IG_UI.json",
        "depends": [r'"IGUI_PutAnimalInHutch_HutchFull": "Hutch is full\."'],
    },
    # ── MDFX_ConsumedContainerGuard：配方把裝著東西的容器物品當材料用掉，裡面的東西跟著消失 ─────────────
    {
        "name": "MDFX_ConsumedContainerGuard（成因：集雨桶的垃圾袋那一行沒有 IsEmpty）",
        "file": "media/scripts/generated/entities/outdoors/entity_raincollector.txt",
        "crash": [
            # :43、:98。行變了＝官方動了這個配方，重跑 E2E bag-material 對照組
            r"item 4 tags\[base:garbagebag\],",
        ],
        "exithint": [
            r"item 4 tags\[base:garbagebag\][^\n,]*IsEmpty",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（成因：拆麻袋那一行沒有 IsEmpty）",
        "file": "media/scripts/generated/recipes/recipes_tailoring.txt",
        "crash": [
            # ScrapSack（:815）
            r"item 1 tags\[base:burlapbag\],",
        ],
        "exithint": [
            r"item 1 tags\[base:burlapbag\][^\n,]*IsEmpty",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（包裝目標：建造完成端）",
        "file": "media/lua/server/BuildingObjects/ISBuildIsoEntity.lua",
        "depends": [
            r"function\s+ISBuildIsoEntity:create\s*\(\s*x\s*,\s*y\s*,\s*z\s*,\s*north\s*,\s*sprite\s*\)",
            # 守衛從 self.buildPanelLogic 拿容器清單（:899-901）、從 self.craftRecipe 拿配方名、放回主背包用 self.character
            r"o\.buildPanelLogic\s*=\s*BuildLogic\.new\(character, nil, nil\);\s*o\.buildPanelLogic:setContainers\(o\.containers\)",
            r"o\.craftRecipe = objectInfo:getRecipe\(\)",
            # 用掉材料的兩步都在 create 裡（:554、:580）：守衛包住整個 create 才看得到前後
            r"consumed = self\.buildPanelLogic:performCurrentRecipe\(\)",
            r"self\.buildPanelLogic:getRecipeDataInProgress\(\):processDestroyAndUsedItems\(self\.character\)",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（包裝目標：手工製作完成端）",
        "file": "media/lua/shared/Entity/TimedActions/ISHandcraftAction.lua",
        "depends": [
            r"function\s+ISHandcraftAction:performRecipe\s*\(\s*\)",
            r"self\.logic:setContainers\(self\.containers\)",
            r"o\.craftRecipe = craftRecipe",
            # :227、:238
            r"if self\.logic:performCurrentRecipe\(\) then",
            r"self\.logic:getRecipeData\(\):processDestroyAndUsedItems\(self\.character\)",
            # 多人客戶端不跑 performRecipe（:195-197、:214-217）：守衛因此只裝在伺服器與單人
            r"if not isClient\(\) then\s*self:performRecipe\(\)",
            r"if isServer\(\) then[^\n]*\n[^\n]*\n\s*self:performRecipe\(\)",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（成因：IsEmpty 旗標才擋裝著東西的容器）",
        "class": "zombie.scripting.entity.components.crafting.InputScript",
        "depends": [
            # InputScript.java:1040 一帶
            r"public boolean doesItemPassIsOrNotEmptyAndFullTests\(zombie\.inventory\.InventoryItem\);(?:(?!\n  \S)[\s\S])*?"
            r"// Field zombie/entity/components/crafting/InputFlag\.IsEmpty:",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（成因：用掉材料走 ItemUser.UseItem）",
        "class": "zombie.entity.components.crafting.recipe.CraftRecipeData",
        "depends": [
            # CraftRecipeData.java:517-573
            r"public void processDestroyAndUsedItems\(zombie\.characters\.IsoGameCharacter\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/ItemUser\.UseItem:",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（成因：移除容器物品時不處理內容；「在不在地上」的判準）",
        "class": "zombie.inventory.ItemUser",
        "depends": [
            # ItemUser.java:123-180：地上的看 getWorldObjectIndex、整格移除；容器裡的 sendRemoveItemFromContainer。守衛的 worldItemOf／gone 照這個判準
            r"public static void RemoveItem\(zombie\.inventory\.InventoryItem\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/objects/IsoWorldInventoryObject\.getWorldObjectIndex:\(\)I(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/IsoGridSquare\.transmitRemoveItemFromSquare:(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/network/GameServer\.sendRemoveItemFromContainer:",
        ],
        "exithint": [
            # RemoveItem 開始碰容器物品的內容＝官方可能修了
            r"public static void RemoveItem\(zombie\.inventory\.InventoryItem\);(?:(?!\n  \S)[\s\S])*?zombie/inventory/types/InventoryContainer",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（前提：配方只用容器清單裡各容器的直接物品）",
        "class": "zombie.entity.components.crafting.recipe.CraftRecipeManager",
        "depends": [
            # CraftRecipeManager.java:274-282。開始往容器物品裡面找的話，守衛記錄時也要往裡找
            r"getAllItemsFromContainers\(java\.util\.ArrayList<zombie\.inventory\.ItemContainer>, java\.util\.ArrayList<zombie\.inventory\.InventoryItem>\);"
            r"\s+Code:(?:(?!\n  \S)[\s\S])*?// Method zombie/inventory/ItemContainer\.getItems:\(\)Ljava/util/ArrayList;\s+\d+: invokestatic\s+#\d+\s+"
            r"// Method zombie/util/list/PZArrayUtil\.addAll:",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：這次配方的容器清單）",
        "class": "zombie.entity.components.crafting.BaseCraftingLogic",
        "depends": [
            r"public java\.util\.ArrayList<zombie\.inventory\.ItemContainer> getContainers\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：容器的清單與搬移；AddItem 先從舊容器拿掉）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            r"public java\.util\.ArrayList<zombie\.inventory\.InventoryItem> getItems\(\);",
            r"public boolean isEmpty\(\);",
            r"public zombie\.inventory\.InventoryItem getContainingItem\(\);",
            r"public void Remove\(zombie\.inventory\.InventoryItem\);",
            # ItemContainer.java:515-539：不先拿掉的話放回會多出一份
            r"public zombie\.inventory\.InventoryItem AddItem\(zombie\.inventory\.InventoryItem\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method Remove:\(Lzombie/inventory/InventoryItem;\)V",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：容器物品的內容）",
        "class": "zombie.inventory.types.InventoryContainer",
        "depends": [
            r"public zombie\.inventory\.ItemContainer getInventory\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：物品在哪個容器、在不在地上、類型）",
        "class": "zombie.inventory.InventoryItem",
        "depends": [
            r"public zombie\.inventory\.ItemContainer getContainer\(\);",
            r"public zombie\.iso\.objects\.IsoWorldInventoryObject getWorldItem\(\);",
            r"public java\.lang\.String getFullType\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：地上物品在格子裡的位置）",
        "class": "zombie.iso.objects.IsoWorldInventoryObject",
        "depends": [
            r"public float getOffX\(\);",
            r"public float getOffY\(\);",
            r"public float getOffZ\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：世界物件還在不在格子上、在哪一格）",
        "class": "zombie.iso.IsoObject",
        "depends": [
            r"public int getWorldObjectIndex\(\);",
            r"public zombie\.iso\.IsoGridSquare getSquare\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：把物品放到地上，四個參數的版本會送給客戶端）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            # IsoGridSquare.java:6050-6052：固定 transmit=true
            r"public zombie\.inventory\.InventoryItem AddWorldInventoryItem\(zombie\.inventory\.InventoryItem, float, float, float\);\s+Code:"
            r"(?:(?!\n  \S)[\s\S])*?\d+: iconst_1\s+\d+: invokevirtual #\d+\s+"
            r"// Method AddWorldInventoryItem:\(Lzombie/inventory/InventoryItem;FFFZ\)Lzombie/inventory/InventoryItem;",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：instanceof、把放回容器的物品送給客戶端）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static boolean instof\(java\.lang\.Object, java\.lang\.String\);",
            # LuaManager.java:12356-12360：單人不送
            r"public static void sendAddItemToContainer\(zombie\.inventory\.ItemContainer, zombie\.inventory\.InventoryItem\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：診斷行的配方名）",
        "class": "zombie.scripting.entity.components.crafting.CraftRecipe",
        "depends": [
            r"public java\.lang\.String getName\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：角色的主背包）",
        "class": "zombie.characters.IsoGameCharacter",
        "depends": [
            r"public zombie\.inventory\.ItemContainer getInventory\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（前提：完成時重新收集角色所在格加周圍一圈的地上物品）",
        "class": "zombie.entity.components.crafting.BaseCraftingLogic",
        "depends": [
            # BaseCraftingLogic.java:792-816。守衛記錄時照同一個範圍看地上；範圍或做法變了要跟著改
            r"public boolean updateFloorContainer\(java\.util\.ArrayList<zombie\.inventory\.ItemContainer>\);(?:(?!\n  \S)[\s\S])*?"
            r"\d+: iconst_1\s+\d+: isub(?:(?!\n  \S)[\s\S])*?\d+: iconst_1\s+\d+: iadd(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/IsoCell\.getGridSquare:\(III\)Lzombie/iso/IsoGridSquare;(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/IsoGridSquare\.getWorldObjects:(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/iso/objects/IsoWorldInventoryObject\.getItem:",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（前提：手工製作完成時重新收集地上物品）",
        "class": "zombie.entity.components.crafting.recipe.HandcraftLogic",
        "depends": [
            # HandcraftLogic.java:139-146
            r"public boolean performCurrentRecipe\(\);(?:(?!\n  \S)[\s\S])*?// Method updateFloorContainer:\(Ljava/util/ArrayList;\)Z",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（前提：建造完成時重新收集地上物品）",
        "class": "zombie.entity.components.build.BuildLogic",
        "depends": [
            # BuildLogic.java:238-245
            r"public boolean performCurrentRecipe\(\);(?:(?!\n  \S)[\s\S])*?// Method updateFloorContainer:\(\)V",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（前提：伺服器只在三種容器送得到客戶端）",
        "class": "zombie.network.GameServer",
        "depends": [
            # GameServer.java:2427-2443：玩家身上、有世界物件的容器、地上袋子的內部。守衛的 reachable 照這三個分支：
            # 少了一個這條會轉紅，要跟著改；多了一個這條抓不到（javac 只在最後放一個 return），後果只是多一次無害的重送
            r"public static void sendAddItemToContainer\(zombie\.inventory\.ItemContainer, zombie\.inventory\.InventoryItem\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/ItemContainer\.getCharacter:\(\)Lzombie/characters/IsoGameCharacter;\s+\d+: instanceof\s+#\d+\s+"
            r"// class zombie/characters/IsoPlayer(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/ItemContainer\.getParent:\(\)Lzombie/iso/IsoObject;(?:(?!\n  \S)[\s\S])*?"
            r"// Field zombie/inventory/ItemContainer\.inventoryContainer:(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/types/InventoryContainer\.getWorldItem:(?:(?!\n  \S)[\s\S])*?\d+: return\s*\n",
            # GameServer.java:2487-2503：移除也是同樣三個分支。所以送不到的位置連原版移除袋子的封包都沒送到，守衛才要把外層那件容器物品整件重送
            r"public static void sendRemoveItemFromContainer\(zombie\.inventory\.ItemContainer, zombie\.inventory\.InventoryItem\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/ItemContainer\.getCharacter:\(\)Lzombie/characters/IsoGameCharacter;\s+\d+: instanceof\s+#\d+\s+"
            r"// class zombie/characters/IsoPlayer(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/ItemContainer\.getParent:\(\)Lzombie/iso/IsoObject;(?:(?!\n  \S)[\s\S])*?"
            r"// Field zombie/inventory/ItemContainer\.inventoryContainer:(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/types/InventoryContainer\.getWorldItem:(?:(?!\n  \S)[\s\S])*?\d+: return\s*\n",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（前提：客戶端收到加入封包時，容器裡沒有同編號的才加）",
        "class": "zombie.network.packets.AddInventoryItemToContainerPacket",
        "depends": [
            # AddInventoryItemToContainerPacket.java:86-112：所以整件重送要先送移除、再送加入
            r"public void processClient\(zombie\.core\.raknet\.UdpConnection\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/ItemContainer\.containsID:\(I\)Z(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/ItemContainer\.addItem:",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（前提：客戶端收到移除封包時，照編號從那個容器拿掉）",
        "class": "zombie.network.packets.RemoveInventoryItemFromContainerPacket",
        "depends": [
            # RemoveInventoryItemFromContainerPacket.java:83-96：整件重送的前半。兩種封包同一個 ordering channel（@PacketSetting ordering=1、
            # reliability=3，兩個檔的檔頭），所以先移除再加入的順序到客戶端不變；這一點沒有指紋，由 E2E bag-material 的 vehicle 案覆蓋
            r"public void processClient\(zombie\.core\.raknet\.UdpConnection\);(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/network/fields/ContainerID\.getContainer:(?:(?!\n  \S)[\s\S])*?"
            r"// Method zombie/inventory/ItemContainer\.removeItemWithID:",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：容器連在誰身上、是不是車上的容器）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            r"public zombie\.characters\.IsoGameCharacter getCharacter\(\);",
            r"public zombie\.iso\.IsoObject getParent\(\);",
            r"public zombie\.vehicles\.VehiclePart getVehiclePart\(\);",
            r"public float getCapacityWeight\(\);",
            # 車上背包的內部：重算的是最外層那個車容器
            r"public zombie\.inventory\.ItemContainer getOutermostContainer\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：車上的容器重算內容量）",
        "class": "zombie.vehicles.VehiclePart",
        "depends": [
            # ItemUser.java:116-118 的做法
            r"public void setContainerContentAmount\(float\);",
            r"public zombie\.inventory\.ItemContainer getItemContainer\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：角色所在格）",
        "class": "zombie.iso.IsoMovingObject",
        "depends": [
            r"public zombie\.iso\.IsoGridSquare getSquare\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：照座標取格子、格子上的地上物品）",
        "class": "zombie.iso.IsoCell",
        "depends": [
            r"public zombie\.iso\.IsoGridSquare getGridSquare\(int, int, int\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：格子的座標與地上物品清單）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [
            r"public int getX\(\);",
            r"public int getY\(\);",
            r"public int getZ\(\);",
            r"public java\.util\.ArrayList<zombie\.iso\.objects\.IsoWorldInventoryObject> getWorldObjects\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：地上物品是哪一件）",
        "class": "zombie.iso.objects.IsoWorldInventoryObject",
        "depends": [
            r"public zombie\.inventory\.InventoryItem getItem\(\);",
        ],
    },
    {
        "name": "MDFX_ConsumedContainerGuard（依賴：getCell）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static zombie\.iso\.IsoCell getCell\(\);",
            # LuaManager.java:12401-12412：伺服器才送
            r"public static void sendRemoveItemFromContainer\(zombie\.inventory\.ItemContainer, zombie\.inventory\.InventoryItem\);",
        ],
    },
    # ── MDFX_SleepThermoGuard ──（N＝停在同一個方法區塊內的任意內容）
    {
        "name": "MDFX_SleepThermoGuard（缺陷：體溫模擬的步長＝GameTime 倍率 × 常數 × 模擬倍率，沒有上限）",
        "class": "zombie.characters.BodyDamage.Thermoregulator",
        "crash": [
            # getSimulationMultiplier(Multiplier)：取倍率之後到 freturn 之間沒有 invokestatic（min／clamp）也沒有比較
            r"private float getSimulationMultiplier\(zombie\.characters\.BodyDamage\.Thermoregulator\$Multiplier\);" + N
            + r"// Method zombie/GameTime\.getMultiplier:\(\)F(?:(?!\n  \S)(?!invokestatic)(?!fcmp)[\s\S])*?"
            r"fload_2\s+\d+: getstatic\s+#\d+\s+// Field simulationMultiplier:F\s+\d+: fmul\s+\d+: freturn",
            # updateHeatDeltas 開頭：coreHeatDelta = totalHeat × 步長，直接乘
            r"private void updateHeatDeltas\(\);\s+Code:\s+\d+: aload_0\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field totalHeat:F"
            r"\s+\d+: aload_0\s+\d+: getstatic\s+#\d+\s+// Field zombie/characters/BodyDamage/Thermoregulator\$Multiplier\.BodyHeat:[^\n]*"
            r"\s+\d+: invokevirtual\s+#\d+\s+// Method getSimulationMultiplier:\(Lzombie/characters/BodyDamage/Thermoregulator\$Multiplier;\)F"
            r"\s+\d+: fmul\s+\d+: putfield\s+#\d+\s+// Field coreHeatDelta:F",
        ],
        "formula": [
            # BodyHeat 的係數：TRIGGER 與 STEP_MAX 是對這個係數實測出來的
            r"private float getSimulationMultiplier\(zombie\.characters\.BodyDamage\.Thermoregulator\$Multiplier\);" + N
            + r"\s3: (\d+)\n" + N + r"\n\s+\1: fload_2\s+\d+: ldc(?:_w)?\s+#\d+\s+// float 2\.5E-4f\s+\d+: fmul",
        ],
        "depends": [
            r"public static void setSimulationMultiplier\(float\);",
            r"public float getSimulationMultiplier\(\);",
            # update() 的九個步驟：補步＝整個再跑一次，多出不經 GameTime 倍率的步驟就要重看
            r"public void update\(\);" + N + r"// Method updateSetPoint:\(\)V\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method updateCoreRateOfChange:\(\)V"
            r"\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method updateMetabolicRate:\(\)V\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method updateClothing:\(\)V"
            r"\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method updateNodesHeatDelta:\(\)V\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method updateHeatDeltas:\(\)V"
            r"\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method updateNodes:\(\)V\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method updateBodyMultipliers:\(\)V"
            r"\s+\d+: aload_0\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field airAndWindTemp:F\s+\d+: invokevirtual\s+#\d+\s+// Method updateThermalDamage:\(F\)V\s+\d+: return",
            # 補步時靠縮小 GameTime 倍率讓這兩個計時不前進：體溫變化箭頭（滿 100 取樣）
            r"private void updateCoreRateOfChange\(\);" + N + r"// Field rateOfChangeCounter:F\s+\d+: getstatic\s+#\d+\s+// Field zombie/GameTime\.instance:Lzombie/GameTime;"
            r"\s+\d+: invokevirtual\s+#\d+\s+// Method zombie/GameTime\.getMultiplier:\(\)F\s+\d+: fadd" + N + r"// float 100\.0f\s+\d+: fcmpl",
            # 凍傷與燒傷（滿 1 遊戲秒算一次）
            r"private void updateThermalDamage\(float\);" + N + r"// Field damageCounter:F\s+\d+: getstatic\s+#\d+\s+// Field zombie/GameTime\.instance:Lzombie/GameTime;"
            r"\s+\d+: invokevirtual\s+#\d+\s+// Method zombie/GameTime\.getGameWorldSecondsSinceLastUpdate:\(\)F\s+\d+: fadd\s+\d+: putfield\s+#\d+\s+// Field damageCounter:F"
            r"\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field damageCounter:F\s+\d+: fconst_1\s+\d+: fcmpl",
        ],
        "exithint": [
            # 體溫模擬自己開始看快轉旗標
            r"// Field zombie/network/GameServer\.fastForward:Z",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（缺陷：快轉倍率隨一天的長度放大；依賴：暫換 GameTime 倍率）",
        "class": "zombie.GameTime",
        "crash": [
            # getMultiplier()：快轉時 (float)FastForwardMultiplier ÷ getDeltaMinutesPerDay()。守衛估下一 tick 的倍率用同一條式子
            r"public float getMultiplier\(\);" + N + r"// Field zombie/network/GameServer\.fastForward:Z\s+\d+: ifeq\s+\d+\s+\d+: getstatic\s+#\d+\s+// Field zombie/network/ServerOptions\.instance:[^\n]*"
            r"\s+\d+: getfield\s+#\d+\s+// Field zombie/network/ServerOptions\.fastForwardMultiplier:[^\n]*\s+\d+: invokevirtual\s+#\d+\s+// Method zombie/network/ServerOptions\$DoubleServerOption\.getValue:\(\)D"
            r"\s+\d+: d2f\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method getDeltaMinutesPerDay:\(\)F\s+\d+: fdiv",
        ],
        "formula": [
            r"public float getDeltaMinutesPerDay\(\);\s+Code:\s+\d+: ldc\s+#\d+\s+// float 30\.0f\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field minutesPerDay:F\s+\d+: fdiv",
        ],
        "depends": [
            # getMultiplier() 乘上 multiplier 欄位：補步時縮小的就是它
            r"public float getMultiplier\(\);" + N + r"fload_1\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field multiplier:F\s+\d+: fmul",
            # 讀回原值（OnTick 時 perObjectMultiplier 是 1，見下面那一筆）與寫回
            r"public float getTrueMultiplier\(\);\s+Code:\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field multiplier:F\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field perObjectMultiplier:F\s+\d+: fmul\s+\d+: freturn",
            r"public void setMultiplier\(float\);\s+Code:\s+\d+: aload_0\s+\d+: fload_1\s+\d+: putfield\s+#\d+\s+// Field multiplier:F\s+\d+: return",
            # 凍傷計時用的遊戲秒數也是從 getMultiplier() 來的
            r"public float getGameWorldSecondsSinceLastUpdate\(\);" + N + r"// Method getTimeDelta:\(\)F",
            r"public float getTimeDelta\(\);" + N + r"// Method getMultiplier:\(\)F",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（前提：玩家更新 → OnTick → 決定快轉 → 更新 fpsMultiplier）",
        "class": "zombie.network.GameServer",
        "depends": [
            r"// Method zombie/gameStates/IngameState\.update:" + N + r"// Method zombie/characters/IsoPlayer\.isAlive:\(\)Z" + N
            + r"// Method zombie/characters/IsoPlayer\.isAsleep:\(\)Z" + N + r"// Field zombie/network/ServerOptions\.sleepAllowed:" + N
            + r"// Method setFastForward:\(Z\)V" + N + r"// Field zombie/GameTime\.fpsMultiplier:F",
            # 以 List 宣告、本體仍建立 ArrayList
            r"public static java\.util\.List<zombie\.characters\.IsoPlayer> getPlayers\(\);"
            + N + r"// class java/util/ArrayList" + N + r"// Method getPlayers:\(Ljava/util/List;\)Ljava/util/List;",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（前提：OnTick 在玩家更新之後）",
        "class": "zombie.gameStates.IngameState",
        "depends": [
            r"updateInternal\(\);" + N + r"// Method zombie/iso/IsoWorld\.update:\(\)V" + N + r"// Method onTick:\(\)V",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（前提：原版每 tick 對活著、不是無敵的玩家呼叫一次 Thermoregulator.update）",
        "class": "zombie.characters.BodyDamage.BodyDamage",
        "depends": [
            r"public void Update\(\);" + N + r"// Field zombie/network/GameClient\.client:Z" + N
            + r"// Method zombie/characters/IsoGameCharacter\.isGodMod:\(\)Z" + N + r"// Method zombie/characters/BodyDamage/Thermoregulator\.update:\(\)V",
            r"public zombie\.characters\.BodyDamage\.Thermoregulator getThermoregulator\(\);",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（前提：OnTick 時 perObjectMultiplier 已設回 1）",
        "class": "zombie.MovingObjectUpdateSchedulerUpdateBucket",
        "depends": [
            r"public void update\(int\);" + N + r"fconst_1\s+\d+: putfield\s+#\d+\s+// Field zombie/GameTime\.perObjectMultiplier:F\s+\d+: return",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（前提：伺服器上每個物件每 tick 都完整更新）",
        "class": "zombie.MovingObjectUpdateScheduler",
        "depends": [
            r"getUpdateSchedulerSimulationLevelForObject\(zombie\.iso\.IsoMovingObject, float\);\s+Code:\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field isEnabled:Z"
            r"\s+\d+: ifeq\s+\d+\s+\d+: getstatic\s+#\d+\s+// Field zombie/network/GameServer\.server:Z\s+\d+: ifeq\s+\d+"
            r"\s+\d+: getstatic\s+#\d+\s+// Field zombie/UpdateSchedulerSimulationLevel\.FULL:[^\n]*\s+\d+: areturn",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（後果：失溫或中暑到 3 級叫醒睡著的玩家）",
        "class": "zombie.characters.IsoPlayer",
        "crash": [
            r"private void updateTemperatureCheck\(\);" + N + r"// Field zombie/scripting/objects/MoodleType\.HYPOTHERMIA:[^\n]*" + N
            + r"iconst_3\s+\d+: if_icmplt" + N + r"// Method isAsleep:\(\)Z" + N + r"// Method forceAwake:\(\)V",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（依賴：Thermoregulator 曝露給 Lua）",
        "class": "zombie.Lua.LuaManager$Exposer",
        "depends": [
            r"// class zombie/characters/BodyDamage/Thermoregulator\s+\d+: invokevirtual #\d+\s+// Method setExposed:",
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（依賴：伺服器的 getOnlinePlayers 走 GameServer.getPlayers）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            ONLINE_PLAYERS,
        ],
    },
    {
        "name": "MDFX_SleepThermoGuard（依賴：讀伺服器選項）",
        "class": "zombie.network.ServerOptions",
        "depends": [
            r"public java\.lang\.Boolean getBoolean\(java\.lang\.String\);",
            r"public java\.lang\.Double getDouble\(java\.lang\.String\);",
        ],
    },
    # ── MDFX_StaleFallGuard ──（N＝停在同一個方法區塊內的任意內容）
    {
        "name": "MDFX_StaleFallGuard（缺陷：伺服器自己判斷遠端玩家在不在掉，只看伺服器上的狀態；每 tick 加速度 × 0.16）",
        "class": "zombie.characters.IsoGameCharacter",
        "crash": [
            # IsoGameCharacter.java:9622-9640：翻欄杆、翻窗只看本機狀態，遠端玩家在伺服器上不會進這兩個狀態
            r"public boolean shouldBeFalling\(\);" + N + r"// Method zombie/ai/states/ClimbOverFenceState\.instance:" + N
            + r"// Method zombie/ai/states/ClimbThroughWindowState\.instance:",
            # :9573-9604：伺服器 dt × 0.16，lastFallSpeed 每 tick 累積，落地時用累積的速度 DoLand
            r"private void updateFalling\(\);" + N + r"// Method shouldBeFalling:\(\)Z" + N
            + r"// Field zombie/network/GameServer\.server:Z\s+\d+: ifeq\s+\d+\s+\d+: fload_1\s+\d+: ldc_w?\s+#\d+\s+// float 0\.16f\s+\d+: fmul"
            + N + r"// Method DoLand:\(F\)V",
        ],
        "depends": [
            # :9079-9081 updateInternal 先 setLastZ 再 updateFalling；:9613 結束時 llz＝lastZ（setZ 同時 setLastZ，所以是這一 tick 下墜後的高度，OnTick 讀 getLlz 比前後 tick）
            r"// Method getZ:\(\)F\s+\d+: invokevirtual\s+#\d+\s+// Method setLastZ:\(F\)F\s+\d+: pop\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+"
            r"// Method updateBeardAndHair:\(\)V\s+\d+: aload_0\s+\d+: invokevirtual\s+#\d+\s+// Method updateFalling:\(\)V",
            r"private void updateFalling\(\);" + N + r"// Method getLastZ:\(\)F\s+\d+: putfield\s+#\d+\s+// Field llz:F\s+\d+: return",
            r"public float getLlz\(\);\s+Code:\s+\d+: aload_0\s+\d+: getfield\s+#\d+\s+// Field llz:F\s+\d+: freturn",
            r"public float getLastFallSpeed\(\);",
            r"public void setLastFallSpeed\(float\);",
            r"public void setFallTime\(float\);",
        ],
        "exithint": [
            # 官方若讓 shouldBeFalling 對遠端玩家另外判斷，多半會在這裡看連線端或網路狀態
            r"public boolean shouldBeFalling\(\);" + N + r"(?:// Field zombie/network/GameServer\.server:Z|// Method isLocal\w*:|// Method isRemote\w*:|// Method getNetworkCharacterAI:)",
        ],
    },
    {
        "name": "MDFX_StaleFallGuard（缺陷：伺服器每 tick 把遠端玩家的位置拉回最後收到的那一筆）",
        "class": "zombie.characters.IsoPlayer",
        "crash": [
            # IsoPlayer.java:6779-6782
            r"protected boolean updateRemotePlayer\(\);" + N + r"// Field realz:F\s+\d+: invokevirtual\s+#\d+\s+// Method setZ:\(F\)F\s+\d+: pop\s+\d+: aload_0\s+\d+: aload_0"
            r"\s+\d+: getfield\s+#\d+\s+// Field realz:F\s+\d+: invokevirtual\s+#\d+\s+// Method setLastZ:\(F\)F",
        ],
        "depends": [
            # :2767-2773：多人客戶端不扣摔落傷害，只有伺服器扣
            r"protected void handleLandingImpact\(zombie\.characters\.FallDamage\);" + N
            + r"// Field zombie/network/GameClient\.client:Z\s+\d+: ifeq\s+\d+\s+\d+: return" + N
            + r"// Method zombie/characters/IsoLivingCharacter\.handleLandingImpact:",
        ],
    },
    {
        "name": "MDFX_StaleFallGuard（依賴：一般封包的高度只取整數層，往下掉才看得出來）",
        "class": "zombie.characters.NetworkPlayerAI",
        "depends": [
            # NetworkPlayerAI.java:558-559（爬繩、爬梯的封包有小數）與 :569-571（其餘取整數層）
            r"public void parse\(zombie\.network\.packets\.character\.PlayerPacket\);" + N
            + r"// Method isClimbPredictionType:\(B\)Z" + N + r"// Field zombie/network/fields/character/Prediction\.z:F\s+\d+: putfield\s+#\d+\s+// Field zombie/characters/IsoPlayer\.realz:F"
            + N + r"// Field zombie/network/fields/character/Prediction\.z:F\s+\d+: f2i\s+\d+: i2b\s+\d+: i2f\s+\d+: putfield\s+#\d+\s+// Field zombie/characters/IsoPlayer\.realz:F",
        ],
    },
    {
        "name": "MDFX_StaleFallGuard（前提：真的摔落照用戶端送來的衝擊扣血）",
        "class": "zombie.ai.states.PlayerFallingState",
        "depends": [
            # PlayerFallingState.java:74-77
            r"public void processOnExit\(zombie\.characters\.IsoGameCharacter, java\.util\.Map<java\.lang\.Object, java\.lang\.Object>\);\s+Code:\s+\d+: aload_1\s+\d+: getstatic\s+#\d+\s+// Field LANDING_IMPACT:"
            + N + r"// Method zombie/characters/IsoGameCharacter\.DoLand:\(F\)V",
        ],
    },
    {
        "name": "MDFX_StaleFallGuard（診斷：落地等級的門檻高度與公式）",
        "class": "zombie.characters.FallingConstants",
        "formula": [
            r"public static float getIsoImpactSpeedFromHeight\(float\);\s+Code:\s+\d+: fload_0\s+\d+: fconst_2\s+\d+: fmul\s+\d+: ldc\s+#\d+\s+// float 5\.0010414f\s+\d+: fdiv"
            r"\s+\d+: invokestatic\s+#\d+\s+// Method zombie/core/math/PZMath\.sqrt:\(F\)F\s+\d+: fstore_1\s+\d+: ldc\s+#\d+\s+// float 5\.0010414f\s+\d+: fload_1\s+\d+: fmul\s+\d+: freturn",
            r"// float 0\.35f\s+\d+: invokestatic\s+#\d+\s+// Method getIsoImpactSpeedFromHeight:\(F\)F\s+\d+: putstatic\s+#\d+\s+// Field isFallingThreshold:F",
            r"// float 1\.5f\s+\d+: invokestatic\s+#\d+\s+// Method getIsoImpactSpeedFromHeight:\(F\)F\s+\d+: putstatic\s+#\d+\s+// Field hardFallThreshold:F",
            r"// float 2\.5f\s+\d+: invokestatic\s+#\d+\s+// Method getIsoImpactSpeedFromHeight:\(F\)F\s+\d+: putstatic\s+#\d+\s+// Field severeFallThreshold:F",
            r"// float 3\.5f\s+\d+: invokestatic\s+#\d+\s+// Method getIsoImpactSpeedFromHeight:\(F\)F\s+\d+: putstatic\s+#\d+\s+// Field lethalFallThreshold:F",
        ],
    },
    {
        "name": "MDFX_StaleFallGuard（前提：OnTick 在玩家更新之後）",
        "class": "zombie.gameStates.IngameState",
        "depends": [
            r"updateInternal\(\);" + N + r"// Method zombie/iso/IsoWorld\.update:\(\)V" + N + r"// Method onTick:\(\)V",
        ],
    },
    {
        "name": "MDFX_StaleFallGuard（依賴：伺服器的 getOnlinePlayers 走 GameServer.getPlayers）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            ONLINE_PLAYERS,
        ],
    },
    # ── MDFX_LootSettingsSync：伺服器收到新的沙盒設定，生成物品用的倍率沒有跟著重抄 ─────────────
    {
        "name": "MDFX_LootSettingsSync（缺陷：伺服器收到設定只存、不重抄）",
        "class": "zombie.network.GameServer",
        "crash": [
            # GameServer.java:1614-1632：load → applySettings → toLua → saveServerLuaFile → 廣播
            r"static void receiveSandboxOptions\([^\n]*\);\s+Code:" + OP + r"getstatic[^\n]*" + OP + "aload_0" + OP + r"getfield[^\n]*"
            + OP + r"invokevirtual[^\n]*// Method zombie/SandboxOptions\.load:\(Ljava/nio/ByteBuffer;\)V" + OP + r"getstatic[^\n]*"
            + OP + r"invokevirtual[^\n]*// Method zombie/SandboxOptions\.applySettings:\(\)V" + OP + r"getstatic[^\n]*"
            + OP + r"invokevirtual[^\n]*// Method zombie/SandboxOptions\.toLua:\(\)V" + OP + r"getstatic[^\n]*" + OP + r"getstatic[^\n]*"
            + OP + r"invokevirtual[^\n]*// Method zombie/SandboxOptions\.saveServerLuaFile:\(Ljava/lang/String;\)Z" + OP + "pop" + OP + "iconst_0",
        ],
        "exithint": [r"ItemPickerJava\.InitSandboxLootSettings", r"IsoWorld\.parseDistributions"],
    },
    {
        "name": "MDFX_LootSettingsSync（缺陷：倍率是另外存的一份；對照表）",
        "class": "zombie.inventory.ItemPickerJava",
        "crash": [
            # ItemPickerJava.java:462-485，整支依序 22 次、之後就 return
            r"public static void InitSandboxLootSettings\(\);\s+Code:" + "".join(
                OP + r"invokestatic[^\n]*// Method zombie/SandboxOptions\.getInstance:[^\n]*" + OP + r"getfield[^\n]*// Field zombie/SandboxOptions\." + a
                + r":Lzombie/SandboxOptions\$DoubleSandboxOption;" + OP + r"invokevirtual[^\n]*DoubleSandboxOption\.getValue:\(\)D" + OP + "d2f"
                + OP + r"putstatic[^\n]*// Field " + b + ":F" for a, b in LOOT_COPIES) + OP + "return",
        ],
        "depends": [
            # :1507-1552：先放 other、Generator 現讀設定，其餘照類別名回自己那份
            r"public static float getLootModifierFromType\(java\.lang\.String\);\s+Code:" + OP + r"getstatic[^\n]*// Field otherLootModifier:F"
            + OP + "fstore_1" + OP + "aload_0" + OP + r"ldc_w[^\n]*// String Generator" + N + r"generatorSpawning" + N + "freturn"
            + "".join(OP + "aload_0" + OP + r"ldc(?:_w)?[^\n]*// String " + t + OP + r"invokestatic[^\n]*Objects\.equals:[^\n]*" + OP + r"ifeq[^\n]*"
                      + OP + r"getstatic[^\n]*// Field " + t[0].lower() + t[1:] + "LootModifier:F" + OP + r"(?:freturn|goto[^\n]*)" for t in LOOT_TYPES)
            + OP + "fload_1" + OP + "freturn",
        ],
    },
    {
        "name": "MDFX_LootSettingsSync（依賴：選項名稱、double、物件不換）",
        "class": "zombie.SandboxOptions",
        "depends": [r"public static final zombie\.SandboxOptions instance;",
                    r"public zombie\.SandboxOptions\$SandboxOption getOptionByName\(java\.lang\.String\);"] + [
            r"// String " + a[0].upper() + a[1:] + OP + "dconst_0" + OP + r"ldc2_w[^\n]*// double 4\.0d" + OP + r"ldc2_w[^\n]*" + OP
            + r"invokevirtual[^\n]*newDoubleOption:[^\n]*" + OP + r"putfield[^\n]*// Field " + a + ":" for a, b in LOOT_COPIES if b != "keyLootModifierD100"],
        "exithint": [r"ItemPickerJava\.InitSandboxLootSettings"],
    },
    {
        "name": "MDFX_LootSettingsSync（依賴：設定值是 double）",
        "class": "zombie.config.DoubleConfigOption",
        "depends": [r"public double getValue\(\);"],
    },
    {
        "name": "MDFX_LootSettingsSync（依賴：拿來轉成 float 的函式）",
        "class": "zombie.core.math.PZMath",
        "depends": [r"public static float clampFloat\(float, float, float\);"],
    },
    {
        "name": "MDFX_LootSettingsSync（依賴：OnTickEvenPaused 在暫停判斷和世界更新之前）",
        "class": "zombie.gameStates.IngameState",
        "depends": [r"updateInternal\(\);" + N + r"// String OnTickEvenPaused" + N + r"putfield[^\n]*// Field paused:Z" + OP + "aload_0" + OP
                    + r"getfield[^\n]*// Field paused:Z" + N + r"// Method zombie/iso/IsoWorld\.update:\(\)V"],
    },
    {
        "name": "MDFX_LootSettingsSync（缺陷：套用時只在管理員那一端重抄）",
        "file": "media/lua/client/ISUI/AdminPanel/ISServerSandboxOptionsUI.lua",
        "crash": [
            LuaShape("""function ISServerSandboxOptionsUI:onButtonApply()
                self:settingsFromUI(self.options)
                if isClient() then self.options:sendToServer() end
                IsoWorld.parseDistributions()"""),
        ],
    },
    # ── MDFX_JacketDistribution：共用外套清單多一個數字，MOD 接在後面的全部讀不到 ─────────────
    {
        "name": "MDFX_JacketDistribution",
        "file": "media/lua/server/Items/ProceduralDistributions.lua",
        "crash": [
            # :11356-11374 整張；最後一行多一個 7。轉紅＝官方改了清單，拿掉 7 就退場
            LuaShape("""ClothingStorageAllJackets = { isShop = true, rolls = 4, items = {
                "JacketLong_Random", 2, "JacketLong_Random", 2, "Jacket_Black", 1, "Jacket_Leather", 1, "Jacket_Leather_Punk", 0.1,
                "Jacket_Shellsuit_Black", 4, "Jacket_Shellsuit_Blue", 4, "Jacket_Shellsuit_Green", 4, "Jacket_Shellsuit_Pink", 4,
                "Jacket_Shellsuit_Teal", 4, "Jacket_Shellsuit_TINT", 10, "Jacket_Shellsuit_TINT", 10, "Jacket_Varsity", 2,
                "Jacket_WhiteTINT", 10,7 },"""),
        ],
    },
    {
        "name": "MDFX_JacketDistribution（缺陷：引擎兩格一組讀，型別不合就跳過）",
        "class": "zombie.inventory.ItemPickerJava",
        "crash": [
            # ItemPickerJava.java:395-417：配不成對就跳到迴圈尾端的 i += 2，再回到開頭的比較
            r"ItemPickerContainer ExtractContainersFromLua\([^\n]*\);" + N + r"KahluaTableImpl\.len:\(\)I" + OP + r"istore\s+6" + OP + "iconst_0"
            + OP + r"istore\s+7\s+(?P<top>\d+): iload\s+7" + OP + r"iload\s+6" + OP + "if_icmpge" + N + "iconst_1" + N + r"// class java/lang/String" + N
            + r"Type\.tryCastTo:" + N + "iconst_2" + N + r"// class java/lang/Double" + N + r"Type\.tryCastTo:" + N + r"astore\s+9" + OP + r"aload\s+8"
            + OP + r"ifnull[^\n]*" + OP + r"aload\s+9" + OP + r"ifnonnull[^\n]*" + OP + r"goto\s+(?P<next>\d+)" + N
            + r"\s(?P=next): iinc\s+7, 2" + OP + r"goto\s+(?P=top)\s",
        ],
    },
    # ── MDFX_LeatherDistribution：皮革作坊指定的清單名稱打錯，抽到就整箱空的 ─────────────
    {
        "name": "MDFX_LeatherDistribution",
        "file": "media/lua/server/Items/Distributions.lua",
        "crash": [
            # :4357-4378、:11132-11146、:15318-15332；4 處寫 CrateLeather_Large。轉紅＝官方改了，名稱改對就退場
            LuaShape("""bagworkshop = {
                counter = { procedural = true, procList = { {name="LeatherworkingTools", min=0, max=99}, } },
                metal_shelves = { procedural = true, procList = {
                    {name="CrateLeather", min=0, max=99, weightChance=60}, {name="CrateLeather_Large", min=0, max=99, weightChance=100}, } },
                other = { procedural = true, procList = {
                    {name="CrateLeather", min=0, max=99, weightChance=60}, {name="CrateLeather_Large", min=0, max=99, weightChance=100}, } }, },"""),
        ] + [
            LuaShape(room + """ = {
                counter = { procedural = true, procList = { {name="LeatherworkingTools", min=0, max=99}, } },
                other = { procedural = true, procList = {
                    {name="CrateLeather", min=0, max=99, weightChance=60}, {name="CrateLeather_Large", min=0, max=99, weightChance=100}, } }, },""")
            for room in ("leatherworkshop", "upholsteryworkshop")
        ],
    },
    {
        "name": "MDFX_LeatherDistribution（缺陷：沒有 CrateLeather_Large 這張清單，有 CrateLeatherLarge）",
        "file": "media/lua/server/Items/ProceduralDistributions.lua",
        "crash": [
            r"\A(?:(?!CrateLeather_Large)[\s\S])*\Z",
        ],
        "depends": [
            # :15617-15633
            LuaShape("""CrateLeatherLarge = { isShop = true, rolls = 4, items = {
                "Leather_Crude_Large_Tan", 50, "Leather_Crude_Large_Tan", 20, "Leather_Crude_Large_Tan", 20,
                "Leather_Crude_Large_Tan", 10, "Leather_Crude_Large_Tan", 10, }, junk = { rolls = 1, items = { } } }"""),
        ],
    },
    {
        "name": "MDFX_LeatherDistribution（缺陷：引擎抽到不存在的清單就什麼都不放）",
        "class": "zombie.inventory.ItemPickerJava",
        "crash": [
            # ItemPickerJava.java:839-861：抽出名稱 → 查清單 → 查不到直接 return，沒有再抽
            r"void rollProceduralItemInternal\([^\n]*\);" + N + r"getDistribInHashMap:" + N + r"getDistribInHashMap:[^\n]*" + OP + r"astore\s+10" + OP + r"aload\s+10"
            + OP + r"ifnonnull[^\n]*" + OP + "return" + OP + r"getstatic[^\n]*ProceduralDistributions:[^\n]*" + OP + r"aload\s+10" + OP
            + r"invokevirtual[^\n]*THashMap\.get:[^\n]*" + OP + r"checkcast[^\n]*" + OP + r"astore\s+11" + OP + r"aload\s+11" + OP
            + r"ifnonnull[^\n]*" + OP + "return" + OP,
        ],
    },
    {
        "name": "三項戰利品修復的開機順序（merge 事件 → OnInitWorld → 讀設定 → Parse → 抄倍率）",
        "class": "zombie.iso.IsoWorld",
        "depends": [
            # IsoWorld.java:1911-1930
            N.join([r"// String OnPreDistributionMerge", r"// String OnDistributionMerge", r"// String OnPostDistributionMerge", r"// String OnInitWorld",
                    r"// Method zombie/SandboxOptions\.load:\(\)V", r"// Method zombie/inventory/ItemPickerJava\.Parse:\(\)V",
                    r"// Method zombie/inventory/ItemPickerJava\.InitSandboxLootSettings:\(\)V"]),
        ],
    },
    # ── MDFX_MetalBarCondition：拆下釘好的鐵棒，拿回來只剩 1 點耐久 ─────────────
    {
        "name": "MDFX_MetalBarCondition",
        "class": "zombie.iso.objects.IsoBarricade",
        "crash": [
            # removeMetalBar（IsoBarricade.java:173-191）：血量 ÷ 3,000、最多 1 → 清成 0 → 生鐵棒 → 滿耐久 × 比例，再取 Math.min(…, 1)。
            # 轉紅＝官方可能改成 Math.max 了：除數也改成 5,000 就退場，還是 3,000 時耐久 5 的釘上再拆會變 8，見 docs/fixes.md
            r"InventoryItem removeMetalBar\([^\n]*\);" + N + r"// Field metalBarHealth:I" + OP + "i2f" + OP + r"ldc(?:_w)?\s+#\d+\s+// float 3000\.0f"
            + OP + "fdiv" + OP + "fconst_1" + OP + r"invokestatic[^\n]*Math\.min:\(FF\)F" + N + r"iconst_0" + OP + r"putfield[^\n]*metalBarHealth:I" + N
            + r"// String Base\.MetalBar" + N + r"getConditionMax:\(\)I" + OP + "i2f" + OP + r"fload_2" + OP + "fmul" + OP + "fconst_1" + OP
            + r"invokestatic[^\n]*Math\.min:\(FF\)F" + OP + "f2i" + OP + r"invokevirtual[^\n]*InventoryItem\.setCondition:\(I\)V",
        ],
        "formula": [
            # addMetalBar（:153-171）：沒帶物品是 3,000，帶了是 耐久 ÷ 滿耐久 × 5,000，再乘技能。FULL 照這個 5,000
            r"void addMetalBar\([^\n]*\);" + N + r"sipush\s+3000" + OP + r"putfield[^\n]*metalBarHealth:I" + N + r"getCondition:\(\)I" + N
            + r"getConditionMax:\(\)I" + OP + "i2f" + OP + "fdiv" + OP + r"ldc(?:_w)?\s+#\d+\s+// float 5000\.0f" + OP + "fmul" + OP + "f2i" + OP
            + r"putfield[^\n]*metalBarHealth:I" + N + r"getMetalBarricadeStrengthMod:\(\)F",
            # 對照：金屬片（:215-233）用的是 5,000 和 Math.max，本修復照它算
            r"InventoryItem removeMetal\([^\n]*\);" + N + r"// Field metalHealth:I" + OP + "i2f" + OP + r"ldc(?:_w)?\s+#\d+\s+// float 5000\.0f"
            + N + r"getConditionMax:\(\)I" + OP + "i2f" + OP + r"fload_2" + OP + "fmul" + OP + "fconst_1" + OP + r"invokestatic[^\n]*Math\.max:\(FF\)F",
        ],
        "depends": [
            # getHealth（:567）：先看金屬片，再看鐵棒
            r"public int getHealth\(\);" + N + r"// Field metalHealth:I" + N + "ireturn" + OP + "aload_0" + OP + r"getfield[^\n]*metalBarHealth:I" + OP
            + r"ifle[^\n]*" + OP + "aload_0" + OP + r"getfield[^\n]*metalBarHealth:I" + OP + "ireturn",
        ],
    },
    {
        "name": "MDFX_MetalBarCondition（依賴：第二、三根照抄第一根，封包在回傳之後才送）",
        "file": "media/lua/shared/TimedActions/ISUnbarricadeAction.lua",
        "depends": [
            # :107-132；金屬片先判斷，所以鐵棒這一支讀到的血量一定是鐵棒的
            LuaShape("""if barricade:isMetal() then
                local metal = barricade:removeMetal(nil)
                if metal then player:getInventory():AddItem(metal); sendAddItemToContainer(player:getInventory(), metal); end
            elseif barricade:isMetalBar() then
                local bar = barricade:removeMetalBar(nil)
                if bar then
                    player:getInventory():AddItem(bar); sendAddItemToContainer(player:getInventory(), bar);
                    local bar2 = instanceItem('Base.MetalBar') bar2:setCondition(bar:getCondition())
                    player:getInventory():AddItem(bar2); sendAddItemToContainer(player:getInventory(), bar2);
                    local bar3 = instanceItem('Base.MetalBar') bar3:setCondition(bar:getCondition())
                    player:getInventory():AddItem(bar3); sendAddItemToContainer(player:getInventory(), bar3);
                end"""),
        ],
    },
    {
        "name": "MDFX_MetalBarCondition（依賴：IsoBarricade 曝露給 Lua）",
        "class": "zombie.Lua.LuaManager$Exposer",
        "depends": [r"// class zombie/iso/objects/IsoBarricade\s+\d+: invokevirtual #\d+\s+// Method setExposed:"],
    },
    # ── MDFX_TakeEnginePartsGuard：強化伺服器端驗證，拿取引擎零件照原版機械選單的條件檢查 ─────────────
    {
        "name": "MDFX_TakeEnginePartsGuard",
        "file": "media/lua/shared/Vehicles/TimedActions/ISTakeEngineParts.lua",
        "crash": [
            # complete 開頭（:31-42）。轉紅＝官方動了 complete 的開頭，對照守衛的五項重新評估（可能可以退場），重跑 E2E take-engine-parts 對照組
            r"function ISTakeEngineParts:complete\(\)\s*if self\.item == nil then\s*return false\s*end\s*if self\.vehicle then\s*"
            r"if not self\.part then\s*print\('no such part Engine'\)\s*return false\s*end\s*local cond = self\.part:getCondition\(\);",
        ],
        "depends": [
            # 包裝目標；new 由零件取車（:91-102）
            r"function ISTakeEngineParts:new\(character, part, item, maxTimeInit\)",
            r"o\.vehicle = part:getVehicle\(\)",
            # 守衛的等級那一道照這個公式的兩邊（:42）
            r"local skill = self\.character:getPerkLevel\(Perks\.Mechanics\) - self\.vehicle:getScript\(\):getEngineRepairLevel\(\);",
        ],
        "exithint": [
            # complete 的拿取規則有變動時提醒對版
            r"function ISTakeEngineParts:complete\(\)(?:(?!\nfunction )[\s\S])*?"
            r"(?:getId\(\)\s*~=\s*\"Engine\"|hasTag|isInArea|getCondition\(\)\s*(?:<=|>=|<|>)\s*1[01])",
            # 動作的範圍判斷有變動時提醒對版（只認沒註解掉的那一行）
            r"(?m)^[ \t]*return self\.vehicle:isInArea\(self\.part:getArea\(\), self\.character\)",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依據：原版機械選單給這個選項的條件與取扳手）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehicleMechanics.lua",
        "depends": [
            # :324-325：轉紅＝原版改了條件，守衛的五項要跟著改
            r'if part:getId\(\) == "Engine" and not VehicleUtils\.RequiredKeyNotFound\(part, self\.chr\) then\s*'
            r"if part:getCondition\(\) > 10 and self\.chr:getPerkLevel\(Perks\.Mechanics\) >= part:getVehicle\(\):getScript\(\):getEngineRepairLevel\(\) and wrench then\s*"
            r'option = self\.context:addOption\(getText\("IGUI_TakeEngineParts"\), playerObj, ISVehicleMechanics\.onTakeEngineParts, part\);',
            # :469-472：扳手先搬進主背包、再走到零件的區域
            r"local item = tagToItem\[ItemTag\.WRENCH\]\[1\]\s*ISVehiclePartMenu\.toPlayerInventory\(playerObj, item\)\s*"
            r"ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), part:getArea\(\)\)\)",
            # :463-466：拿取前先下車（守衛的坐車那一道）
            r"function ISVehicleMechanics\.onTakeEngineParts\(playerObj, part\)\s*if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end",
            # :333-334：修引擎的選項條件；轉紅＝原版改了條件，修引擎那幾項要跟著改
            r'if part:getCondition\(\) < 100 and self\.chr:getInventory\(\):getNumberOfItem\("EngineParts", false, true\) > 0 and '
            r"self\.chr:getPerkLevel\(Perks\.Mechanics\) >= part:getVehicle\(\):getScript\(\):getEngineRepairLevel\(\) and wrench then\s*"
            r'local option = self\.context:addOption\(getText\("IGUI_RepairEngine"\), playerObj, ISVehicleMechanics\.onRepairEngine, part\);',
            # :418-428：修引擎先下車、扳手搬進主背包、再走到引擎區
            r"function ISVehicleMechanics\.onRepairEngine\(playerObj, part\)\s*if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*"
            r"local typeToItem,tagToItem = VehicleUtils\.getItems\(playerObj:getPlayerNum\(\)\)\s*local item = tagToItem\[ItemTag\.WRENCH\]\[1\]\s*"
            r"ISVehiclePartMenu\.toPlayerInventory\(playerObj, item\)[\s\S]{0,200}?"
            r"ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), part:getArea\(\)\)\)",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（修引擎）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISRepairEngine.lua",
        "crash": [
            # complete 開頭（:37-45）。轉紅＝官方動了修引擎完成那一步的開頭，對照守衛的六項重新評估（可能可以退場）
            r'function ISRepairEngine:complete\(\)\s*if self\.vehicle then\s*if not self\.part or self\.part:getId\(\) ~= "Engine" then\s*'
            r"print\('no such part Engine'\)\s*return false\s*end\s*"
            r"local skill = self\.character:getPerkLevel\(Perks\.Mechanics\) - self\.vehicle:getScript\(\):getEngineRepairLevel\(\);\s*"
            r'local numberOfParts = self\.character:getInventory\(\):getNumberOfItem\("EngineParts", false, true\);',
        ],
        "depends": [
            r"function ISRepairEngine:new\(character, part, item, maxTimeInit\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)\s*end\s*o\.item = item",
        ],
        "exithint": [
            r"function ISRepairEngine:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:hasTag|isInArea|getVehicle\(\)\s*(?:~=|==))",
            # 動作的範圍判斷有變動時提醒對版（只認沒註解掉的那一行）
            r"(?m)^[ \t]*return self\.vehicle:isInArea\(self\.part:getArea\(\), self\.character\)",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依據：原版選單取工具只收耐久 > 0 的）",
        "file": "media/lua/server/Vehicles/Vehicles.lua",
        "depends": [
            r"local item = container:getItems\(\):get\(i-1\)\s*if item:getCondition\(\) > 0 then\s*typeToItem\[item:getFullType\(\)\]",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依賴：零件）",
        "class": "zombie.vehicles.VehiclePart",
        "depends": [
            r"public java\.lang\.String getId\(\);",
            r"public java\.lang\.String getArea\(\);",
            r"public int getCondition\(\);",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依賴：引擎區的中心）",
        "class": "zombie.vehicles.BaseVehicle",
        "depends": [
            r"public zombie\.iso\.Vector2 getAreaCenter\(java\.lang\.String\);",
            r"public zombie\.scripting\.objects\.VehicleScript getScript\(\);",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依賴：車輛腳本的引擎區與修引擎等級）",
        "class": "zombie.scripting.objects.VehicleScript",
        "depends": [
            r"public zombie\.scripting\.objects\.VehicleScript\$Area getAreaById\(java\.lang\.String\);",
            r"public int getEngineRepairLevel\(\);",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依賴：區域的長寬）",
        "class": "zombie.scripting.objects.VehicleScript$Area",
        "depends": [
            r"public java\.lang\.Double getW\(\);",
            r"public java\.lang\.Double getH\(\);",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依賴：物品的最外層容器、標籤、耐久）",
        "class": "zombie.inventory.InventoryItem",
        "depends": [
            r"public zombie\.inventory\.ItemContainer getOutermostContainer\(\);",
            r"public boolean hasTag\(zombie\.scripting\.objects\.ItemTag\);",
            r"public int getCondition\(\);",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依賴：角色的主背包、坐的車、機械作弊）",
        "class": "zombie.characters.IsoGameCharacter",
        "depends": [
            r"public zombie\.inventory\.ItemContainer getInventory\(\);",
            r"public zombie\.vehicles\.BaseVehicle getVehicle\(\);",
            r"public boolean isMechanicsCheat\(\);",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依賴：數身上的引擎零件）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            r"public int getNumberOfItem\(java\.lang\.String, boolean, boolean\);",
        ],
    },
    {
        "name": "MDFX_TakeEnginePartsGuard（依賴：扳手標籤）",
        "class": "zombie.scripting.objects.ItemTag",
        "depends": [
            r"public static final zombie\.scripting\.objects\.ItemTag WRENCH;",
        ],
    },
    {
        "name": "MDFX_LockDoorsGuard（依據：原版選單只在坐在這台車上時給鎖／解鎖車門）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehiclePartMenu.lua",
        "depends": [
            # :360-365：轉紅＝原版改了給這個選項的條件，守衛的坐車那一道要跟著改
            r"function ISVehiclePartMenu\.onLockDoors\(playerObj, vehicle, lock\)\s*(?:--[^\n]*\s*)*if playerObj:getVehicle\(\) == vehicle then\s*"
            r"ISTimedActionQueue\.add\(ISLockDoors:new\(playerObj, vehicle, lock\)\)",
        ],
    },
    {
        "name": "MDFX_LockDoorsGuard（依賴：動作的車）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISLockDoors.lua",
        "depends": [
            r"function ISLockDoors:new\(character, vehicle, locked\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*o\.vehicle = vehicle",
        ],
    },
    # ── MDFX_VehicleActionGuard：強化伺服器端驗證，車輛零件、油料、輪胎、車窗的動作照原版選單的條件檢查 ─────────
    # crash 是各動作完成那一步的開頭：轉紅＝官方動了它，對照守衛那一列重新評估（可能可以退場），重跑 E2E vehicle-actions-control
    {
        "name": "MDFX_VehicleActionGuard（拆零件）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISUninstallVehiclePart.lua",
        "crash": [
            r"function ISUninstallVehiclePart:complete\(\)\s*if self\.vehicle then\s*if not self\.part then\s*print\('no such part '\.\.tostring\(self\.part\)\)\s*return false\s*end\s*"
            r'local perksTable = VehicleUtils\.getPerksTableForChr\(self\.part:getTable\("install"\)\.skills, self\.character\)',
        ],
        "depends": [
            r"function ISUninstallVehiclePart:new\(character, part, workTime\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)",
        ],
        "exithint": [
            r"function ISUninstallVehiclePart:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:canUninstallPart|isInArea|isMechanicsCheat|getVehicle\(\)\s*(?:~=|==)|UninstallTest)",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（裝零件）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISInstallVehiclePart.lua",
        "crash": [
            r"function ISInstallVehiclePart:complete\(\)\s*if self\.item == nil then\s*return false\s*end\s*if self\.vehicle then\s*if not self\.part then\s*"
            r"print\('no such part ',self\.part\)\s*return false\s*end\s*self\.item:setJobDelta\(0\)",
        ],
        "depends": [
            r"function ISInstallVehiclePart:new\(character, part, item, maxTimeInit\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)\s*end\s*o\.item = item",
            # 守衛要物品直接放在主背包：原版完成時只從主背包移除（:73-75）
            r"self\.character:removeFromHands\(self\.item\)\s*self\.character:getInventory\(\):DoRemoveItem\(self\.item\)",
        ],
        "exithint": [
            r"function ISInstallVehiclePart:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:canInstallPart|isInArea|isMechanicsCheat|getVehicle\(\)\s*(?:~=|==)|InstallTest|getInventoryItem\(\)\s*~=\s*nil)",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（抽油）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISTakeGasolineFromVehicle.lua",
        "crash": [
            r"function ISTakeGasolineFromVehicle:complete\(\)\s*if self\.item == nil then\s*return false\s*end\s*if self\.vehicle then\s*if not self\.part then\s*"
            r"print\('no such part ',self\.part\)\s*return false\s*end\s*if not predicateEmptyPetrol\(self\.item\) then",
        ],
        "depends": [
            # 42.23 在原本四個參數後加上兩個卸下旗標
            LuaShape("function ISTakeGasolineFromVehicle:new(character, part, item, otherItems, unequipSecondary, unequipPrimary) "
                     + TAKE_GAS_FIELDS + " o.unequipSecondary = unequipSecondary; o.unequipPrimary = unequipPrimary; return o end"),
            # 守衛在開始時判（:60-63）
            r'function ISTakeGasolineFromVehicle:serverStart\(\)\s*local period = 1000;[^\n]*\s*emulateAnimEvent\(self\.netAction, period, "update", nil\)\s*end',
            # 停下時的形狀（:136-141）。轉紅＝重新評估守衛包哪幾支函式
            LuaShape("function ISTakeGasolineFromVehicle:serverStop()\nself.item:syncItemFields();\nself.vehicle:transmitPartModData(self.part)\nend"),
        ],
        "exithint": [
            r"function ISTakeGasolineFromVehicle:(?:complete|serverStart)\(\)(?:(?!\nfunction )[\s\S])*?(?:isInArea|SIPHON_GAS|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（加油）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISAddGasolineToVehicle.lua",
        "crash": [
            r"function ISAddGasolineToVehicle:complete\(\)\s*if self\.item == nil then\s*return false\s*end\s*if self\.vehicle then\s*if not self\.part then\s*"
            r"print\('no such part ', self\.part\)\s*return false\s*end\s*self\.fluidCont:adjustAmount\(self\.itemTarget\)",
        ],
        "depends": [
            r"function ISAddGasolineToVehicle:new\(character, part, item, otherItems\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)\s*end\s*o\.item = item",
            r'function ISAddGasolineToVehicle:serverStart\(\)\s*local period = 1000;[^\n]*\s*emulateAnimEvent\(self\.netAction, period, "update", nil\)\s*end',
            LuaShape("function ISAddGasolineToVehicle:serverStop()\nself.item:syncItemFields();\nself.vehicle:transmitPartModData(self.part)\nend"),
        ],
        "exithint": [
            r"function ISAddGasolineToVehicle:(?:complete|serverStart)\(\)(?:(?!\nfunction )[\s\S])*?(?:isInArea|Fluid\.Petrol|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（打氣）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISInflateTire.lua",
        "crash": [
            r"function ISInflateTire:complete\(\)\s*if self\.vehicle then\s*if not self\.part then\s*print\('no such part ',self\.part\)\s*return false\s*end\s*"
            r"self\.part:setContainerContentAmount\(self\.psiTarget, true, true\)",
        ],
        "depends": [
            r"function ISInflateTire:new\(character, part, item, psiTarget\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)[\s\S]{0,80}?o\.psiTarget = psiTarget",
            # 守衛也包 serverStop：中途停下時照進度寫入胎壓（:44-48）
            r"function ISInflateTire:serverStop\(\)\s*local psi = self\.psiStart \+ \(self\.psiTarget - self\.psiStart\) \* self\.netAction:getProgress\(\)\s*"
            r"self\.part:setContainerContentAmount\(math\.floor\(psi\),true,true\)",
        ],
        "exithint": [
            r"function ISInflateTire:(?:complete|serverStop)\(\)(?:(?!\nfunction )[\s\S])*?(?:TirePump|isInArea|getContainerCapacity|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（開關車窗）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISOpenCloseVehicleWindow.lua",
        "crash": [
            r"function ISOpenCloseVehicleWindow:complete\(\)\s*if self\.vehicle then\s*if not self\.part then\s*print\('no such part '\.\.tostring\(self\.part\)\)\s*return false\s*end\s*"
            r"if not self\.part:getWindow\(\) then",
        ],
        "depends": [
            r"function ISOpenCloseVehicleWindow:new\(character, part, open\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)",
            # 拒絕時客戶端收到 Reject 就呼叫 stop，車窗開度由這裡回到目前的開關狀態，守衛不另外同步車窗
            r"function ISOpenCloseVehicleWindow:stop\(\)\s*self\.window:setOpenDelta\(self\.window:isOpen\(\) and 1\.0 or 0\.0\)",
        ],
        "exithint": [
            r"function ISOpenCloseVehicleWindow:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:isOpenable|isDestroyed|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（打破車窗，車輛動作）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISSmashVehicleWindow.lua",
        "crash": [
            r"function ISSmashVehicleWindow:complete\(\)\s*if self\.part == nil then\s*return false\s*end\s*self\.window:hit\(self\.character\);",
        ],
        "depends": [
            # 守衛查零件的車窗；原版打的是 new 時從同一個零件取的車窗（:74-80）
            r"function ISSmashVehicleWindow:new\(character, part\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)\s*o\.window = part:getWindow\(\)",
        ],
        "exithint": [
            r"function ISSmashVehicleWindow:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:isHittable|isInArea|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（打破窗戶，車窗那一支）",
        "file": "media/lua/shared/TimedActions/ISSmashWindow.lua",
        "crash": [
            r"function ISSmashWindow:complete\(\)\s*if isServer\(\) and not self\.window:isDestroyed\(\) then\s*if self\.vehiclePart ~= nil then\s*self\.window:hit\(self\.character\);",
        ],
        "depends": [
            r"function ISSmashWindow:new\(character, window, vehiclePart\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*o\.vehiclePart = vehiclePart;\s*o\.window = window;",
        ],
        "exithint": [
            r"function ISSmashWindow:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:isHittable|isInArea|DistTo|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    # 42.23.0 加的六個動作：crash 同上是完成那一步的開頭
    {
        "name": "MDFX_VehicleActionGuard（放氣）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISDeflateTire.lua",
        "crash": [
            r"function ISDeflateTire:complete\(\)\s*if self\.vehicle then\s*"
            r"if not self\.part or self\.part:getContainerContentType\(\) ~= \"Air\" then\s*print\('no such part Tire'\)\s*return false\s*end\s*"
            r"self\.part:setContainerContentAmount\(self\.psiTarget, true, true\)",
        ],
        "depends": [
            r"function ISDeflateTire:new\(character, part\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)",
            # 守衛也包 serverStop：中途停下時照進度寫入胎壓
            r"function ISDeflateTire:serverStop\(\)[\s\S]{0,200}?self\.netAction:getProgress\(\)\s*self\.part:setContainerContentAmount\(math\.floor\(psi\), true, true\)",
        ],
        "exithint": [
            r"function ISDeflateTire:(?:complete|serverStop)\(\)(?:(?!\nfunction )[\s\S])*?(?:isInArea|getInventoryItem|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（加油機加油）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISRefuelFromGasPump.lua",
        "crash": [
            r"function ISRefuelFromGasPump:complete\(\)\s*if self\.vehicle then\s*if not self\.part then\s*print\('no such part ',self\.part\)\s*return false\s*end\s*"
            r"self\.part:setContainerContentAmount\(self\.tankTarget\)",
        ],
        "depends": [
            r"function ISRefuelFromGasPump:new\(character, part, fuelStation\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"o\.part = part\s*if part ~= nil then\s*o\.vehicle = part:getVehicle\(\)\s*end\s*o\.fuelStation = fuelStation;",
            # 拒絕時加回扣量：開始與目標存量（getDuration）、客戶端照進度扣加油機的算法（update）
            r"function ISRefuelFromGasPump:getDuration\(\)(?:(?!\nfunction )[\s\S])*?self\.pumpStart = self\.fuelStation:getPipedFuelAmount\(\);"
            r"(?:(?!\nfunction )[\s\S])*?self\.pumpTarget = self\.pumpStart - ",
            r"function ISRefuelFromGasPump:update\(\)(?:(?!\nfunction )[\s\S])*?"
            r"local pumpUnits = self\.pumpStart \+ \(self\.pumpTarget - self\.pumpStart\) \* self:getJobDelta\(\)\s*"
            r"pumpUnits = math\.ceil\(pumpUnits\)\s*self\.fuelStation:setPipedFuelAmount\(pumpUnits\);",
            # serverStop 照進度寫加油機與油箱
            r"function ISRefuelFromGasPump:serverStop\(\)\s*local pumpUnits = [^\n]*\s*self\.fuelStation:setPipedFuelAmount\(math\.ceil\(pumpUnits\)\);\s*"
            r"local litres = [^\n]*\s*self\.part:setContainerContentAmount\(math\.floor\(litres\)\)",
        ],
        "exithint": [
            r"function ISRefuelFromGasPump:(?:complete|serverStop)\(\)(?:(?!\nfunction )[\s\S])*?(?:isInArea|DistTo|haveElectricity|hasGridPower|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（接線）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISHotwireVehicle.lua",
        "crash": [
            r"function ISHotwireVehicle:complete\(\)\s*self\.character:getVehicle\(\):tryHotwire\(self\.character:getPerkLevel\(Perks\.Electricity\)\);\s*return true",
        ],
        "depends": [
            # 沒有零件與車的欄位：守衛看角色坐的車
            r"function ISHotwireVehicle:new\(character\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*o\.stopOnWalk",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（移除燒毀車）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISRemoveBurntVehicle.lua",
        "crash": [
            r"function ISRemoveBurntVehicle:complete\(\)\s*if not self\.character or not predicateBlowTorch\(self\.character:getPrimaryHandItem\(\)\) then\s*"
            r"print\('no blowtorch item'\)\s*return false\s*end\s*if self\.vehicle then",
        ],
        "depends": [
            r"function ISRemoveBurntVehicle:new\(character, vehicle\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*"
            r"if vehicle ~= nil and \(string\.match\(vehicle:getScript\(\):getName\(\), \"Burnt\"\)[\s\S]{0,120}?o\.vehicle = vehicle",
            # 「車還在世界上」同原版的判法
            r"return self\.vehicle and not self\.vehicle:isRemovedFromWorld\(\);",
        ],
        "exithint": [
            r"function ISRemoveBurntVehicle:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:WeldingMask|WELDING_MASK|isRemovedFromWorld|DistTo|isInArea)",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（開門）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISOpenVehicleDoor.lua",
        "crash": [
            r"function ISOpenVehicleDoor:complete\(\)\s*if self\.vehicle then\s*if not self\.part then[\s\S]{0,120}?"
            r"if not self\.part:getDoor\(\) then\s*print\('part ' \.\. self\.part \.\. ' has no door'\)\s*return false\s*end\s*"
            r"if not self\.part:getDoor\(\):isLocked\(\) then\s*self\.part:getDoor\(\):setOpen\(true\)",
        ],
        "depends": [
            # 車與零件分開傳：守衛要查零件屬於這台車
            r"function ISOpenVehicleDoor:new\(character, vehicle, part\)\s*local o = ISBaseTimedAction\.new\(self, character\)\s*o\.vehicle = vehicle\s*o\.part = part",
        ],
        "exithint": [
            r"function ISOpenVehicleDoor:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:isInArea|DistTo|getPartById|getVehicle\(\)\s*(?:~=|==))",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（修警示燈）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISRepairLightbar.lua",
        "crash": [
            r"function ISRepairLightbar:complete\(\)\s*if self\.item == nil then\s*return false\s*end\s*if self\.vehicle then\s*"
            r"if not self\.part or self\.part:getId\(\) ~= \"lightbar\" then",
        ],
        "depends": [
            r"function ISRepairLightbar:new\(character, part, item, maxTimeInit\)[\s\S]{0,120}?o\.part = part\s*if part ~= nil then\s*"
            r"o\.vehicle = part:getVehicle\(\)\s*end\s*o\.item = item",
            # 守衛要物品直接放在主背包：原版完成時只從主背包移除
            r"local item = self\.character:getInventory\(\):Remove\(self\.item\);",
        ],
        "exithint": [
            r"function ISRepairLightbar:complete\(\)(?:(?!\nfunction )[\s\S])*?(?:LIGHTBAR|SCREWDRIVER|getCondition\(\) >= 100 then\s*return|isInArea|DistTo)",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：六個動作的原版選單，零件選單）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehiclePartMenu.lua",
        "depends": [
            # :25-47：加油機在 GasTank 區中心那格 ±2 格內；守衛以車心＋半對角線＋7 量（相容在別的油箱區找加油機的 MOD）
            r"function ISVehiclePartMenu\.getNearbyFuelPump\(vehicle\)\s*local part = vehicle:getPartById\(\"GasTank\"\)[\s\S]{0,300}?for dy=-2,2 do\s*for dx=-2,2 do",
            # :234-247：加油機加油先下車、走到油箱口
            r"function ISVehiclePartMenu\.onPumpGasoline\(playerObj, part\)\s*if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end[\s\S]{0,200}?"
            r"ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), part:getArea\(\)\)",
            # :311-317：放氣先下車、走到輪胎
            r"function ISVehiclePartMenu\.onDeflateTire\(playerObj, part\)\s*if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*(?:--[^\n]*\s*)*"
            r"ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), part:getArea\(\)\)\)\s*ISTimedActionQueue\.add\(ISDeflateTire:new\(playerObj, part\)\)",
            # :180-193：拆裝前在零件那一區開另一區的門（例：車尾換消音器先開引擎蓋），開門所以只量到車心
            r"if engineCover and not ISVehicleMechanics\.cheat then\s*ISTimedActionQueue\.add\(ISOpenVehicleDoor:new\(playerObj, part:getVehicle\(\), engineCover\)\)",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：消音器在車尾、拆裝要開引擎蓋）",
        "file": "media/scripts/generated/vehicles/template_muffler.txt",
        "depends": [
            r"part Muffler\s*\{\s*mechanicArea = Under,\s*area = TruckBed,",
            r"door = EngineDoor,",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：六個動作的原版選單，機械視窗）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehicleMechanics.lua",
        "depends": [
            # :20-22：機械視窗離車心超過 6 格自動關（修警示燈的距離）
            r"function ISVehicleMechanics:update\(\)\s*if self\.vehicle and self\.chr:DistTo\(self\.vehicle:getX\(\), self\.vehicle:getY\(\)\) > 6 then\s*self:close\(\)",
            # :309：放氣與打氣同一段（裝著輪胎的胎壓容器）
            r'option = self\.context:addOption\(getText\("IGUI_DeflateTire"\), playerObj, ISVehiclePartMenu\.onDeflateTire, part\)',
            # :343-344：修警示燈的條件
            r'if part:getId\(\) == "lightbar" then\s*if part:getCondition\(\) < 100 and self\.chr:getInventory\(\):containsTag\(ItemTag\.LIGHTBAR\) and '
            r"self\.chr:getPerkLevel\(Perks\.Mechanics\) >= part:getVehicle\(\):getScript\(\):getEngineRepairLevel\(\) and screwdriver then",
            # :451-460：修警示燈只下車、物品搬進主背包，不走位
            r"function ISVehicleMechanics\.onRepairLightbar\(playerObj, part\)\s*if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*"
            r"local item = playerObj:getInventory\(\):getFirstTag\(ItemTag\.LIGHTBAR\);\s*ISVehiclePartMenu\.toPlayerInventory\(playerObj, item\)\s*"
            r"--ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea",
            # :1567-1569：螺絲起子要沒壞
            r"return player:getInventory\(\):getFirstTagEvalRecurse\(ItemTag\.SCREWDRIVER, predicateNotBroken\)",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：六個動作的原版選單，車輛選單）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehicleMenu.lua",
        "depends": [
            # :5-7：焊接面罩的判法
            r'local function predicateWeldingMask\(item\)\s*return item:hasTag\(ItemTag\.WELDING_MASK\) or item:getType\(\) == "WeldingMask"',
            # :109-117：接線要坐駕駛座、電子 ≥1 且機械 ≥2 或竊賊特質
            r"if vehicle:isDriver\(playerObj\) and\s*not vehicle:isHotwired\(\) and[\s\S]{0,300}?"
            r"if \(\(playerObj:getPerkLevel\(Perks\.Electricity\) >= 1 and playerObj:getPerkLevel\(Perks\.Mechanics\) >= 2\) or playerObj:hasTrait\(CharacterTrait\.BURGLAR\)\) then\s*"
            r'menu:addSlice\(getText\("ContextMenu_VehicleHotwire"\)',
            # :628：移除燒毀車要身上有面罩；:883-884：走到車心那格旁邊
            r"if playerObj:getInventory\(\):containsEvalRecurse\(predicateWeldingMask\) then",
            r"function ISVehicleMenu\.onRemoveBurntVehicle\(player, vehicle\)\s*if luautils\.walkAdj\(player, vehicle:getSquare\(\)\) then",
            # :318-319：車外輪盤開的是 getUseablePart 那扇門
            r"local doorPart = vehicle:getUseablePart\(playerObj\)\s*if doorPart and doorPart:getDoor\(\) and doorPart:getInventoryItem\(\) then",
            # :1086-1094：加油機加油的選項
            r"local fuelStation = ISVehiclePartMenu\.getNearbyFuelPump\(vehicle\)\s*if fuelStation then\s*local square = fuelStation:getSquare\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：六個動作用到的引擎函式）",
        "class": "zombie.vehicles.BaseVehicle",
        "depends": [
            r"public boolean isDriver\(zombie\.characters\.IsoGameCharacter\);",
            r"public boolean isRemovedFromWorld\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：開門距離照伺服器設定決定，讀現值、回字串）",
        "class": "zombie.network.ServerOptions",
        "depends": [
            r"public java\.lang\.String getOption\(java\.lang\.String\);" + N + r"// InterfaceMethod zombie/network/ServerOptions\$ServerOption\.asConfigOption:"
            + N + r"// Method zombie/config/ConfigOption\.getValueAsString:\(\)Ljava/lang/String;",
            r"// String AntiCheatPlayer\s+\d+: iconst_4\s+\d+: iconst_2\s+",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：開門距離看的伺服器設定，各個值的意思）",
        "class": "zombie.network.anticheats.AntiCheat",
        "depends": [
            r"public boolean isEnabled\(\);" + N + r"// Method zombie/network/ServerOptions\$EnumServerOption\.getValue:\(\)I\s+\d+: iconst_4\s+\d+: if_icmpeq",
            r"// String VehicleEnter\s+(?:(?!// String )[\s\S])*?// Field zombie/network/ServerOptions\.antiCheatPlayer:",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：加油機存量與還在不在格子上）",
        "class": "zombie.iso.IsoObject",
        "depends": [
            r"public int getPipedFuelAmount\(\);",
            r"public void setPipedFuelAmount\(int\);",
            r"public int getObjectIndex\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：車身大小與維修等級）",
        "class": "zombie.scripting.objects.VehicleScript",
        "depends": [
            r"public org\.joml\.Vector3f getExtents\(\);",
            r"public int getEngineRepairLevel\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：門與車況）",
        "class": "zombie.vehicles.VehiclePart",
        "depends": [
            r"public zombie\.vehicles\.VehicleDoor getDoor\(\);",
            r"public int getCondition\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：容器照條件找物品）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            r"public boolean containsEvalRecurse\(se\.krka\.kahlua\.vm\.LuaClosure\);",
            r"public zombie\.inventory\.InventoryItem getFirstTagEvalRecurse\(zombie\.scripting\.objects\.ItemTag, se\.krka\.kahlua\.vm\.LuaClosure\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：物品標籤與損壞）",
        "class": "zombie.inventory.InventoryItem",
        "depends": [
            r"public boolean hasTag\(zombie\.scripting\.objects\.ItemTag\);",
            r"public boolean isBroken\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：面罩、警示燈、螺絲起子標籤）",
        "class": "zombie.scripting.objects.ItemTag",
        "depends": [
            r"public static final zombie\.scripting\.objects\.ItemTag WELDING_MASK;",
            r"public static final zombie\.scripting\.objects\.ItemTag LIGHTBAR;",
            r"public static final zombie\.scripting\.objects\.ItemTag SCREWDRIVER;",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：竊賊特質）",
        "class": "zombie.scripting.objects.CharacterTrait",
        "depends": [
            r"public static final zombie\.scripting\.objects\.CharacterTrait BURGLAR;",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：原版零件選單的走位、取工具與條件）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehiclePartMenu.lua",
        "depends": [
            # :105-110、:120-139：物品與工具先搬進主背包（守衛只收角色身上的物品）
            r"function ISVehiclePartMenu\.toPlayerInventory\(playerObj, item\)\s*if item and item:getContainer\(\) and item:getContainer\(\) ~= playerObj:getInventory\(\) then",
            r"function ISVehiclePartMenu\.transferRequiredItems\(playerObj, part, tbl\)[\s\S]{0,700}?ISVehiclePartMenu\.toPlayerInventory\(playerObj, invItem\)",
            # :163-175：裝零件先下車、物品搬進主背包、走到零件表的區域（沒有就零件的區域）；機械作弊帳號略過
            r"function ISVehiclePartMenu\.onInstallPart\(playerObj, part, item\)\s*if not ISVehicleMechanics\.cheat then\s*if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*"
            r'ISVehiclePartMenu\.toPlayerInventory\(playerObj, item\)\s*local tbl = part:getTable\("install"\)\s*ISVehiclePartMenu\.transferRequiredItems\(playerObj, part, tbl\)\s*'
            r"local area = tbl\.area or part:getArea\(\)\s*ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), area\)\)",
            # :201-210：拆零件同上
            r"function ISVehiclePartMenu\.onUninstallPart\(playerObj, part\)\s*if not ISVehicleMechanics\.cheat then\s*if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*"
            r'local tbl = part:getTable\("uninstall"\)\s*ISVehiclePartMenu\.transferRequiredItems\(playerObj, part, tbl\)\s*'
            r"local area = tbl\.area or part:getArea\(\)\s*ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), area\)\)",
            # :256-264：加油先下車、裝著汽油的油桶搬進主背包、走到油箱口
            r"function ISVehiclePartMenu\.onAddGasoline\(playerObj, part\)\s*if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*"
            r"local typeToItem = VehicleUtils\.getItems\(playerObj:getPlayerNum\(\)\)\s*local item = ISVehiclePartMenu\.getGasCanNotEmpty\(playerObj, typeToItem\)\s*if item then\s*"
            r"ISVehiclePartMenu\.toPlayerInventory\(playerObj, item\)\s*ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), part:getArea\(\)\)\)",
            # :270-279：抽油要油桶與虹吸管，同上
            # 42.23 也可以從指定容器和手持物選擇，不再只查清單
            LuaShape("function ISVehiclePartMenu.onTakeGasoline(playerObj, part, item, fuelContainerList) "
                     + TAKE_GAS_MENU + " local item = item or " + TAKE_GAS_ITEM
                     + " local unequipSecondary = playerObj:getSecondaryHandItem() ~= item or fuelContainerList ~= nil "
                     "local unequipPrimary = true "
                     "if playerObj:getPrimaryHandItem() and playerObj:getPrimaryHandItem():hasTag(ItemTag.SIPHON_GAS) then "
                     "hose = playerObj:getPrimaryHandItem() unequipPrimary = false end "
                     + TAKE_GAS_QUEUE + "(playerObj, part, item, fuelContainerList, unequipSecondary, unequipPrimary)) end end"),
            # :290-302：打氣要身上有打氣筒、先下車、走到輪胎；目標是容量或容量＋5
            r'function ISVehiclePartMenu\.onInflateTire\(playerObj, part\)\s*if not playerObj:getInventory\(\):contains\("TirePump", true\) then return end\s*'
            r"if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*(?:--[^\n]*\s*)*"
            r"ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), part:getArea\(\)\)\)",
            r"local psiTarget = part:getContainerCapacity\(\) \+ 5\s*if round\(part:getContainerContentAmount\(\), 2\) < part:getContainerCapacity\(\) then\s*"
            r"psiTarget = part:getContainerCapacity\(\)\s*end\s*ISTimedActionQueue\.add\(ISInflateTire:new\(playerObj, part, pump, psiTarget\)\)",
            # :346-356：開關車窗（坐在別台車上時先下車）
            r"function ISVehiclePartMenu\.onOpenCloseWindow\(playerObj, part, open\)\s*(?:--[^\n]*\s*)*if playerObj:getVehicle\(\) ~= part:getVehicle\(\) then\s*"
            r"if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*end\s*ISTimedActionQueue\.add\(ISOpenCloseVehicleWindow:new\(playerObj, part, open\)\)",
            # :367-377：打破車窗：坐在這台車上就地打，否則下車走到車窗
            r"function ISVehiclePartMenu\.onSmashWindow\(playerObj, part, open\)\s*if playerObj:getVehicle\(\) == part:getVehicle\(\) then\s*(?:--[^\n]*\s*)*else\s*"
            r"if playerObj:getVehicle\(\) then\s*ISVehicleMenu\.onExit\(playerObj\)\s*end\s*"
            r"ISTimedActionQueue\.add\(ISPathFindAction:pathToVehicleArea\(playerObj, part:getVehicle\(\), part:getArea\(\)\)\)\s*end\s*"
            r"ISTimedActionQueue\.add\(ISSmashWindow:new\(playerObj, part:getWindow\(\), part\)\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：原版機械視窗給選項的條件）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehicleMechanics.lua",
        "depends": [
            # :233-236 拆、:241-243 裝：機械作弊帳號不看 canUninstallPart／canInstallPart
            r'if part:getTable\("uninstall"\) then\s*option = self\.context:addOption\(getText\("IGUI_Uninstall"\), playerObj, ISVehiclePartMenu\.onUninstallPart, part\)\s*'
            r'self:doMenuTooltip\(part, option, "uninstall"\);\s*if not ISVehicleMechanics\.cheat and not part:getVehicle\(\):canUninstallPart\(playerObj, part\) then',
            r'if part:getTable\("install"\) then\s*option = self\.context:addOption\(getText\("IGUI_Install"\), playerObj, nil\)\s*'
            r"if not ISVehicleMechanics\.cheat and not part:getVehicle\(\):canInstallPart\(playerObj, part\) then",
            # :276-287：開關車窗要可開關、沒破、已安裝、坐在車上；打破只看沒破
            r"if part:getWindow\(\) and \(not part:getItemType\(\) or part:getInventoryItem\(\)\) then\s*local window = part:getWindow\(\)\s*"
            r"if window:isOpenable\(\) and not window:isDestroyed\(\) and playerObj:getVehicle\(\) then",
            r'if not window:isDestroyed\(\) then\s*option = self\.context:addOption\(getText\("ContextMenu_Smash_window"\), playerObj, ISVehiclePartMenu\.onSmashWindow, part\)',
            # :290-291：打氣要裝著輪胎的胎壓容器
            r'if part:isContainer\(\) and part:getContainerContentType\(\) == "Air" and part:getInventoryItem\(\) then\s*'
            r'option = self\.context:addOption\(getText\("IGUI_InflateTire"\), playerObj, ISVehiclePartMenu\.onInflateTire, part\)',
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：原版車輛輪盤選單的條件）",
        "file": "media/lua/client/Vehicles/ISUI/ISVehicleMenu.lua",
        "depends": [
            # :160-164：坐在車上的輪盤給自己座位那扇門的車窗
            r"local windowPart = VehicleUtils\.getChildWindow\(door\)\s*if windowPart and \(not windowPart:getItemType\(\) or windowPart:getInventoryItem\(\)\) then\s*"
            r"local window = windowPart:getWindow\(\)\s*if window:isOpenable\(\) and not window:isDestroyed\(\) then",
            # :346-352：車外輪盤打破最近的車窗，要打得破
            r"local part = vehicle:getClosestWindow\(playerObj\);\s*if part then\s*local window = part:getWindow\(\)\s*if window:isHittable\(\) then",
            # :1064-1074：油箱口；加油要身上有裝汽油的容器，抽油要虹吸管
            r'if not vehicle:isEngineStarted\(\) and part:isContainer\(\) and part:getContainerContentType\(\) == "Gasoline" then\s*'
            r"if playerObj:getInventory\(\):containsEvalRecurse\(predicatePetrol\)",
            # :9-11：「裝著汽油」的判法；守衛用同一個 Fluid.Petrol
            r"local function predicatePetrol\(item\)\s*return item:getFluidContainer\(\) and item:getFluidContainer\(\):contains\(Fluid\.Petrol\)",
            r"local hose = playerObj:getInventory\(\):getFirstTagRecurse\(ItemTag\.SIPHON_GAS\)",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：原版拆裝的 test 與取物品）",
        "file": "media/lua/server/Vehicles/Vehicles.lua",
        "depends": [
            # 守衛照零件表呼叫這兩支 test（:894-900、:932-938）；開頭兩行變了要回頭對版
            r"function Vehicles\.InstallTest\.Default\(vehicle, part, chr\)\s*if ISVehicleMechanics\.cheat then return true; end[\s\S]{0,300}?"
            r"local typeToItem,tagToItem = VehicleUtils\.getItems\(chr:getPlayerNum\(\)\)",
            r"function Vehicles\.UninstallTest\.Default\(vehicle, part, chr\)\s*if ISVehicleMechanics\.cheat then return true; end[\s\S]{0,300}?"
            r"local typeToItem,tagToItem = VehicleUtils\.getItems\(chr:getPlayerNum\(\)\)",
            r"function VehicleUtils\.RequiredKeyNotFound\(part, chr\)[\s\S]{0,300}?if ISVehicleMechanics\.cheat then return false end",
            # 守衛的 itemsOn 照抄 VehicleUtils.getItems 收物品的內文（:1033-1049）；轉紅＝跟著改照抄的那段與測試
            LuaShape(
                "if item:getCondition() > 0 then\n"
                "typeToItem[item:getFullType()] = typeToItem[item:getFullType()] or {}\n"
                "table.insert(typeToItem[item:getFullType()], item)\n"
                "for _, tag in ipairs(item:getTags():toArray()) do\n"
                "tagToItem[tag] = tagToItem[tag] or {}\n"
                "table.insert(tagToItem[tag], item)\n"
                "end\n"
                'if instanceof(item, "Moveable") and item:getWorldSprite() then\n'
                "local fullType = item:getScriptItem():getFullName()\n"
                "if fullType ~= item:getFullType() then\n"
                "typeToItem[fullType] = typeToItem[fullType] or {}\n"
                "table.insert(typeToItem[fullType], item)\n"
                "end\nend\nend"
            ),
            # 守衛照 VehicleUtils.callLua 的走法沿 _G 找點號名稱（:1327-1339）
            r"function VehicleUtils\.callLua\(functionName, arg1, arg2, arg3, arg4\)",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：拒絕原因照原版拆裝的 test 逐項找）",
        "file": "media/lua/server/Vehicles/Vehicles.lua",
        "depends": [
            # 守衛的 unmet 照這三支的條件逐項找；轉紅＝比對多了、少了或改了哪個條件，跟著改 unmet 與測試（只影響 log）
            SameBody(r"\nfunction Vehicles\.InstallTest\.Default\(vehicle, part, chr\)", "4954471ffc0d"),
            SameBody(r"\nfunction Vehicles\.UninstallTest\.Default\(vehicle, part, chr\)", "677a161f00c8"),
            SameBody(r"\nfunction Vehicles\.UninstallTest\.Battery\(vehicle, part, chr\)", "df021d695c41"),
            SameBody(r"\nfunction VehicleUtils\.testProfession\(chr, professions\)", "fc4db65ae5b6"),
            SameBody(r"\nfunction VehicleUtils\.testRecipes\(chr, recipes\)", "5f37a13dd147"),
            SameBody(r"\nfunction VehicleUtils\.testTraits\(chr, traits\)", "38a8716b719c"),
            SameBody(r"\nfunction VehicleUtils\.testItems\(chr, items, typeToItem, tagToItem\)", "6f78f3c68c1c"),
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依據：伺服器照零件表的名稱呼叫拆裝的 test）",
        "class": "zombie.vehicles.BaseVehicle",
        "depends": [
            r"public boolean canInstallPart\(zombie\.characters\.IsoGameCharacter, zombie\.vehicles\.VehiclePart\);",
            r"public boolean canUninstallPart\(zombie\.characters\.IsoGameCharacter, zombie\.vehicles\.VehiclePart\);",
            # 座位有人或有東西才算占用：unmet 分成兩種原因寫。轉紅＝多了別的占用條件，跟著補
            r"public boolean isSeatOccupied\(int\);\s+Code:\s+\d+: aload_0\s+\d+: iload_1\s+\d+: invokevirtual #\d+\s+// Method isSeatHoldingItems:\(I\)Z"
            r"\s+\d+: ifne\s+\d+\s+\d+: aload_0\s+\d+: iload_1\s+\d+: invokevirtual #\d+\s+// Method getCharacter:\(I\)Lzombie/characters/IsoGameCharacter;"
            r"\s+\d+: ifnull\s+\d+\s+\d+: iconst_1\s+\d+: goto\s+\d+\s+\d+: iconst_0\s+\d+: ireturn",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：打氣拒絕時同步零件資料）",
        "class": "zombie.vehicles.BaseVehicle",
        "depends": [
            r"public void transmitPartModData\(zombie\.vehicles\.VehiclePart\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：車輛腳本名稱）",
        "class": "zombie.scripting.objects.VehicleScript",
        "depends": [
            r"public java\.lang\.String getName\(\);",
            r"public java\.lang\.String getFullName\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard／MDFX_TakeEnginePartsGuard（依據：原版選單走到區域中心）",
        "class": "zombie.pathfind.PathFindBehavior2",
        "depends": [
            # 「在附近」量到 getAreaCenter，因為選單排的走位目標就是這一點；官方改了走位目標，門檻要跟著重看
            r"public void pathToVehicleArea\(zombie\.vehicles\.BaseVehicle, java\.lang\.String\);" + N
            + r"// Method zombie/vehicles/BaseVehicle\.getAreaCenter:\(Ljava/lang/String;\)Lzombie/iso/Vector2;" + N
            + r"// Method zombie/iso/Vector2\.getX:\(\)F" + N + r"// Method zombie/iso/Vector2\.getY:\(\)F" + N
            + r"// Method setData:\(FFF\)V",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：零件）",
        "class": "zombie.vehicles.VehiclePart",
        "depends": [
            r"public se\.krka\.kahlua\.vm\.KahluaTable getTable\(java\.lang\.String\);",
            r"public java\.util\.ArrayList<java\.lang\.String> getItemType\(\);",
            r"public <T extends zombie\.inventory\.InventoryItem> T getInventoryItem\(\);",
            r"public boolean isContainer\(\);",
            r"public java\.lang\.String getContainerContentType\(\);",
            r"public int getContainerCapacity\(\);",
            r"public zombie\.vehicles\.VehicleWindow getWindow\(\);",
            r"public zombie\.vehicles\.BaseVehicle getVehicle\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：車窗）",
        "class": "zombie.vehicles.VehicleWindow",
        "depends": [
            r"public boolean isOpenable\(\);",
            r"public boolean isDestroyed\(\);",
            r"public boolean isHittable\(\);",
            r"public zombie\.vehicles\.VehiclePart getPart\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：容器找物品）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            r"public java\.util\.ArrayList<zombie\.inventory\.InventoryItem> getAllEvalRecurse\(se\.krka\.kahlua\.vm\.LuaClosure\);",
            r"public zombie\.inventory\.InventoryItem getFirstTagRecurse\(zombie\.scripting\.objects\.ItemTag\);",
            r"public boolean contains\(java\.lang\.String, boolean\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：物品）",
        "class": "zombie.inventory.InventoryItem",
        "depends": [
            r"public java\.lang\.String getFullType\(\);",
            r"public java\.util\.Set<zombie\.scripting\.objects\.ItemTag> getTags\(\);",
            r"public zombie\.scripting\.objects\.Item getScriptItem\(\);",
            r"public zombie\.inventory\.ItemContainer getContainer\(\);",
            r"public zombie\.inventory\.ItemContainer getOutermostContainer\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：搬運中家具的圖塊）",
        "class": "zombie.inventory.types.Moveable",
        "depends": [
            r"public java\.lang\.String getWorldSprite\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：物品的流體容器）",
        "class": "zombie.entity.GameEntity",
        "depends": [
            r"public final zombie\.entity\.components\.fluids\.FluidContainer getFluidContainer\(\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：流體容器的內容）",
        "class": "zombie.entity.components.fluids.FluidContainer",
        "depends": [
            r"public boolean isEmpty\(\);",
            r"public boolean contains\(zombie\.entity\.components\.fluids\.Fluid\);",
        ],
    },
    {
        "name": "MDFX_VehicleActionGuard（依賴：虹吸管標籤）",
        "class": "zombie.scripting.objects.ItemTag",
        "depends": [
            r"public static final zombie\.scripting\.objects\.ItemTag SIPHON_GAS;",
        ],
    },
    {
        "name": "MDFX_VehicleRadioReception（遠端只改電源與頻率；無所屬裝置重掃後取消裝置封包）",
        "class": "zombie.radio.devices.DeviceData",
        "crash": [
            r"public void receiveDeviceDataStatePacket\((?!" + N + r"UpdateChannelsRoaming:)" + N
            + r"// Method setIsTurnedOnInternal:" + N + r"putfield .*// Field channel:I",
            r"private void setIsTurnedOnInternal\(boolean\);(?!" + N + r"UpdateChannelsRoaming:)" + N + r"// Field isTurnedOn:Z",
        ],
        "depends": [
            r"public zombie.radio.devices.DeviceData\(\);" + N + r"aconst_null\s+\d+: invokespecial .*WaveSignalDevice;\)V",
            *[
                r"public boolean " + method + r"\(\);" + N + r"getParent:.*\s+\d+: ifnull\s+(?P<off>\d+)\s"
                + N + r"instanceof .*\/" + kind + r"\s+\d+: ifeq\s+(?P=off)\s+\d+: iconst_1"
                + N + r"\s(?P=off): iconst_0\s+\d+: ireturn"
                for method, kind in (("isIsoDevice", "IsoWaveSignal"), ("isInventoryDevice", "Radio"))
            ],
            r"public boolean isVehicleDevice\(\);" + N + r"getParent:.*\s+\d+: instanceof .*/VehiclePart\s+\d+: ireturn",
            r"public void transmitPresets\(\);\s+Code:\s+\d+: aload_0\s+\d+: iconst_5\s+\d+: invokevirtual .*transmitDeviceDataState:",
            r"private void transmitDeviceDataState\(short\);\s+Code:\s+\d+: getstatic .*GameClient.client:Z"
            r"\s+\d+: ifeq\s+\d+\s+\d+: invokestatic .*VoiceManager.getInstance:.*\s+\d+: getstatic .*GameClient.connection:.*"
            r"\s+\d+: invokevirtual .*VoiceManager.UpdateChannelsRoaming:" + N + r"// Method sendDeviceDataStatePacket:",
            # 無 parent 依序跳過三類裝置，走同一個未設旗標的分支。比對跳轉目標，不綁死位移或常數池編號。
            r"private void sendDeviceDataStatePacket\(" + N + r"RadioDeviceDataState:" + N + r"\.doPacket:.*"
            r"\s+\d+: iconst_0\s+\d+: istore\s+(?P<flag>\d+)\s+\d+: aload_0\s+\d+: invokevirtual .*isIsoDevice:.*"
            r"\s+\d+: ifeq\s+(?P<inv>\d+)" + N + r"\s(?P=inv): aload_0\s+\d+: invokevirtual .*isInventoryDevice:.*"
            r"\s+\d+: ifeq\s+(?P<car>\d+)" + N + r"\s(?P=car): aload_0\s+\d+: invokevirtual .*isVehicleDevice:.*"
            r"\s+\d+: ifeq\s+(?P<check>\d+)" + N + r"\s(?P=check): iload\s+(?P=flag)\s+\d+: ifeq\s+(?P<cancel>\d+)"
            + N + r"RadioDeviceDataState:" + N + r"PacketType.send:.*\s+\d+: goto\s+(?P<end>\d+)"
            r"\s+(?P=cancel): aload_1\s+\d+: invokevirtual .*UdpConnection.cancelPacket:.*\s+(?P=end): return",
        ],
    },
    {
        "name": "MDFX_VehicleRadioReception（原版定時刷新）",
        "class": "zombie.network.GameClient",
        "formula": [r"public zombie.network.GameClient\(\);" + N + r"// long 3010l" + N + r"updateChannelsRoamingLimit:"],
        "depends": [r"updateChannelsRoamingLimit:" + N + r"VoiceManager.UpdateChannelsRoaming:"],
        "exithint": [r"public static void receiveRadioDeviceDataState\(" + N + r"UpdateChannelsRoaming:"],
    },
    {
        "name": "MDFX_VehicleRadioReception（重建清單時只納入開機車台）",
        "class": "zombie.core.raknet.VoiceManager",
        "depends": [r"public void UpdateChannelsRoaming\(" + N + r"getVehicleContainer:" + N + r"// String Radio\b"
                    + N + r"DeviceData.getIsTurnedOn:" + N + r"VoiceManagerData.radioData:" + N + r"SyncRadioData:"],
    },
    {
        "name": "MDFX_VehicleRadioReception（多人客戶端依清單分派）",
        "class": "zombie.radio.ZomboidRadio",
        "depends": [r"private void DistributeToPlayerOnClient\(" + N + r"VoiceManagerData.radioData:"
                    + N + r"RadioData.isReceivingAvailable:"],
    },
    {
        "name": "MDFX_VehicleRadioReception（換台及關機讀即時狀態）",
        "class": "zombie.core.raknet.VoiceManagerData$RadioData",
        "depends": [r"public boolean isReceivingAvailable\(int\);" + N + r"DeviceData.getIsTurnedOn:" + N + r"DeviceData.getChannel:"],
    },
    {
        "name": "MDFX_RaceCarRadio（賽車模板的 Radio 多了不存在的 init）",
        "file": "media/scripts/generated/vehicles/vehicle_car_racecar_template.txt",
        "crash": [
            r"part\s+Radio\*\s*\{\s*lua\s*\{\s*create\s*=\s*Vehicles\.Create\.Radio_Racecar,\s*"
            r"init\s*=\s*Vehicles\.Init\.Radio,\s*update\s*=\s*Vehicles\.Update\.Radio,\s*\}",
        ],
        "depends": [r"template\s*=\s*Radio,"],
    },
    *[
        {
            "name": f"MDFX_RaceCarRadio（RaceCar{number} 繼承賽車模板）",
            "file": f"media/scripts/generated/vehicles/vehicle_car_racecar{number}.txt",
            "depends": [rf"vehicle\s+RaceCar{number}\s*\{{\s*template!\s*=\s*CarRacecar,"],
        }
        for number in (12, 34, 58)
    ],
    {
        "name": "MDFX_RaceCarRadio（原版建立與更新，補上 init 就退場）",
        "file": "media/lua/server/Vehicles/Vehicles.lua",
        "depends": [
            r"function Vehicles\.Create\.Radio_Racecar\(vehicle, part\)\s*return\s*end",
            r"function Vehicles\.Update\.Radio\(vehicle, part, elapsedMinutes\)\s*local deviceData = part:getDeviceData\(\)"
            r"(?:(?!\nfunction )[\s\S])*?deviceData:setIsPortable\(false\)"
            r"(?:(?!\nfunction )[\s\S])*?deviceData:setIsBatteryPowered\(false\)"
            r"(?:(?!\nfunction )[\s\S])*?deviceData:setMediaType\(invItem:getDeviceData\(\):getMediaType\(\)\)",
            r"function Vehicles\.InstallComplete\.Radio\s*\(vehicle, part\)[^\n]*\s*local deviceData = part:createSignalDevice\(\)",
            r"function VehicleUtils\.createPartInventoryItem\(part\)(?:(?!\nfunction )[\s\S])*?return part:getInventoryItem\(\)",
        ],
        "exithint": [r"Vehicles\.Init\.Radio\b", r"function Vehicles\.InstallComplete\.Radio\b(?:(?!\nfunction )[\s\S])*?RegisterDevice\s*\("],
    },
    {
        "name": "MDFX_RaceCarRadio（安裝時先從收音機物品複製預設台）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISInstallVehiclePart.lua",
        "depends": [r"self\.part:getDeviceData\(\):cloneDevicePresets\(presets\)[\s\S]*?self\.part:setInventoryItem\(self\.item,"],
        "exithint": [r"RegisterDevice\s*\("],
    },
    {
        "name": "MDFX_RaceCarRadio（補回缺件才呼叫 init；建立裝置也建文字元件）",
        "class": "zombie.vehicles.VehiclePart",
        "crash": [
            r"public void repair\(\);" + N + r"// Method isInventoryItemUninstalled:" + N
            + r"// Method setInventoryItem:" + N + r"// String init\b" + N + r"// Method callLuaVoid:",
        ],
        "depends": [r"public .*? createSignalDevice\(\);" + N + r"// Field deviceData:" + N + r"// Field chatElement:"],
        "exithint": [
            r"public void repair\(\);" + N + r"// Method createSignalDevice:",
            r"public [^\n]+ (?:createSignalDevice|setInventoryItem)\(" + N + r"ZomboidRadio\.RegisterDevice:",
        ],
    },
    {
        "name": "MDFX_RaceCarRadio（客戶端只接收物品；官方同步裝置後重驗）",
        "class": "zombie.network.fields.vehicle.VehiclePartItem",
        "crash": [r"public void parse\(" + N + r"InventoryItem.loadItem:" + N + r"VehiclePart.setInventoryItem:"],
        "exithint": [r"VehiclePart\.(?:createSignalDevice|setDeviceData):"],
    },
    {
        "name": "MDFX_RaceCarRadio（加入世界時才登記當下已有的裝置）",
        "class": "zombie.vehicles.VehicleParts",
        "depends": [r"public void addToWorld\(\);" + N + r"VehiclePart.getDeviceData:" + N + r"ZomboidRadio.RegisterDevice:"],
    },
    {
        "name": "MDFX_RaceCarRadio（電台依登記清單把廣播送到車載裝置）",
        "class": "zombie.radio.ZomboidRadio",
        "depends": [
            r"public void RegisterDevice\(" + N + r"// Field devices:" + N + r"ArrayList.contains:",
            r"public void DistributeTransmission\(" + N + r"// Field devices:" + N + r"WaveSignalDevice.AddDeviceText:",
        ],
    },
    {
        "name": "MDFX_RaceCarRadio（依賴：LoadPart 只替換指定部件的 lua 表）",
        "class": "zombie.scripting.objects.VehicleScript",
        "depends": [
            r"private .*? LoadPart\(" + N + r"// Method getPartById:" + N
            + r"// Method LoadLuaFunctions:" + N + r"// Field zombie/scripting/objects/VehicleScript\$Part.luaFunctions:",
        ],
    },
    {
        "name": "MDFX_RaceCarRadio（依賴：初始化逐件查找 init）",
        "class": "zombie.vehicles.VehicleParts",
        "depends": [
            r"public void initParts\(\);" + N + r"// String init\b" + N
            + r"// Method zombie/vehicles/VehiclePart.getLuaFunction:" + N + r"// Method callLuaVoid:",
        ],
    },
    # ── MDFX_FishingReelSync：多人伺服器咬鉤時不知道玩家正在收線，捕食性魚永遠釣不到 ─────────────
    {
        "name": "MDFX_FishingReelSync（缺陷：伺服器用自己的釣線張力決定「正在收線」；伺服器的浮標不動）",
        "file": "media/lua/shared/Fishing/Bobber.lua",
        "crash": [
            # :119-132：只有伺服器與單人判咬鉤，在 update 一開始、浮標移動之前判；玩家端在同一個位置讀張力。
            # 全原版唯一呼叫 Fish:new 的地方
            LuaShape("""function Bobber:update()
                local playerX = self.player:getX()
                local playerY = self.player:getY()
                local bobberX = self:getX()
                local bobberY = self:getY()
                local distToPlayer = IsoUtils.DistanceTo(playerX, playerY, bobberX, bobberY)
                if not isClient() then
                    if self.attractTimer > 0 and self.fish == nil then
                        self.attractTimer = self.attractTimer - getGameTime():getMultiplier()
                        if self.attractTimer <= 0 then
                            if self:attractFish() then
                                self.fish = Fishing.Fish:new(self.player, self.lure, self.fishingRod:getTension() >= 0.1, self:getX(), self:getY())"""),
            # :193-196：update 的結尾，只有本機玩家的浮標會動
            LuaShape("""if self.player:isLocalPlayer() then
                    self:move(tensionForceX * 0.025 + fishForceX * 2.5, tensionForceY * 0.025 + fishForceY * 2.5)
                end
            end"""),
            # :285-294：伺服器收到玩家端的釣魚參數只改 catchFishStarted
            LuaShape("""if isServer() and data.UpdateBobberParameters then
                    if not bobber then
                        print("Can't find bobber")
                        return
                    end
                    bobber.catchFishStarted = data.CatchFishStarted;
                end
            end"""),
        ],
        "depends": [
            # :14-15：玩家端從浮標物件讀玩家與釣竿
            LuaShape("o.player = player o.fishingRod = fishingRod"),
        ],
    },
    {
        "name": "MDFX_FishingReelSync（缺陷：伺服器不更新釣線，線長停在浮標落水時的距離）",
        "file": "media/lua/shared/Fishing/FishingRod.lua",
        "crash": [
            # :113-115
            LuaShape("""function FishingRod:updateLine()
                if isServer() then return true end
                self:updateLineMoveCoeff()"""),
            # :198-209：張力只看這一端的浮標與線長；官方若讓伺服器拿到玩家的線況，多半會改這裡
            LuaShape("""function FishingRod:getTension()
                local rodEndX, rodEndY = self:getRodEndXY()
                local distToBobber = IsoUtils.DistanceTo(rodEndX, rodEndY, self.bobber:getX(), self.bobber:getY())
                if self.lineLen > distToBobber then
                    local diff = distToBobber - self.lineLen
                    if diff < -1 then return -1 end
                    return diff
                else
                    return distToBobber - self.lineLen
                end
            end"""),
        ],
        "depends": [
            # :83-88：落水時換一個新的浮標物件，線長＝當時距離，張力 0
            LuaShape("""self.bobber = Fishing.Bobber:new(self.player, self, self.spawnBobberX, self.spawnBobberY)
                local rodEndX, rodEndY = self:getRodEndXY()
                self.lineLen = IsoUtils.DistanceTo(rodEndX, rodEndY, self.bobber:getX(), self.bobber:getY())"""),
            # :104-105：先更新線長，再更新浮標
            LuaShape("if self:updateLine() then self.bobber:update() else"),
        ],
    },
    {
        "name": "MDFX_FishingReelSync（缺陷：捕食性魚要正在收線才進候選；依賴：Fish:new 的參數）",
        "file": "media/lua/shared/Fishing/Fish.lua",
        "crash": [
            # :96-102；轉紅＝官方可能取消了收線限制，評估退場
            LuaShape("""for _, fishConfig in ipairs(Fishing.fishes) do
                local canCatch = fishConfig.maxWeight <= skillSizeLimit
                if fishConfig.isPredator then
                    if not self.isReel then
                        canCatch = false
                    end
                end
                if canCatch then"""),
        ],
        "depends": [
            r"function Fish:new\(character, lure, isReel, x, y\)",
            LuaShape("o.isReel = isReel o.lure = lure"),
        ],
    },
    {
        "name": "MDFX_FishingReelSync（依賴：伺服器上不會倒退的時間）",
        "class": "zombie.GameTime",
        "depends": [
            # GameTime.java:159-176：伺服器分支直接回 System.nanoTime，再換成毫秒
            r"public static long getServerTime\(\);" + N + r"// Field zombie/network/GameServer\.server:Z\s+\d+: ifeq\s+\d+\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method java/lang/System\.nanoTime:\(\)J\s+\d+: lreturn",
            r"public static long getServerTimeMills\(\);\s+Code:\s+\d+: getstatic\s+#\d+\s+// Field java/util/concurrent/TimeUnit\.NANOSECONDS:"
            r"\S+\s+\d+: invokestatic\s+#\d+\s+// Method getServerTime:\(\)J\s+\d+: invokevirtual\s+#\d+\s+"
            r"// Method java/util/concurrent/TimeUnit\.toMillis:\(J\)J\s+\d+: lreturn",
        ],
    },
    {
        "name": "MDFX_FishingReelSync（缺陷：四種魚標成捕食性魚）",
        "file": "media/lua/shared/Fishing/fishing_properties.lua",
        "crash": [
            # :123-125、522、566、589、612；四種都不再是捕食性魚就退場
            LuaShape("function Fishing.FishConfig:setPredator(isPredator) self.isPredator = isPredator end"),
        ] + [LuaShape(f"{fish}:setPredator(true)") for fish in ("BlueCatfish", "FlatheadCatfish", "Muskellunge", "AligatorGar")],
    },
    {
        "name": "MDFX_FishingReelSync（缺陷：釣魚封包從玩家端只帶「開始遛魚」，不帶收線或線長）",
        "class": "zombie.core.FishingAction",
        "crash": [
            # FishingAction.java:106-124：玩家端的 update 只讀 bobber.catchFishStarted
            r"public void update\(\);" + N + r"// Field zombie/network/GameClient\.client:Z" + N + r"// String catchFishStarted" + N
            + r"// Field flagUpdateBobberParameters:B",
            r"\A(?![\s\S]*// String (?:getTension|lineLen|isReel|tension)\b)",
            # write()：逐項列出整支方法用到的欄位與呼叫，多寫任何一項都對不上
            r"public void write\(zombie\.core\.network\.ByteBufferWriter\);" + "".join(
                r"(?:(?!//)[\s\S])*// (?:Interface)?" + ref + r"[^\n]*\n" for ref in (  # 收在換行：少了 \n，對不上時會指數回溯卡死
                    r"Method zombie/core/Action\.write:", r"Field contentFlag:B", r"Method \S+\.putByte:",
                    r"Field contentFlag:B", r"Field flagStartFishing:B", r"Field fishingRodId:I", r"Method \S+\.putInt:",
                    r"Field position:", r"Method zombie/network/fields/Square\.write:",
                    r"Field contentFlag:B", r"Field flagUpdateFish:B", r"Method saveFish:",
                    r"Field contentFlag:B", r"Field flagUpdateBobberParameters:B", r"Field catchFishStarted:Z", r"Method \S+\.putInt:",
                    r"Field zombie/debug/DebugType\.Action:")),
        ],
    },
    {
        "name": "MDFX_FishingReelSync（依賴：指令的 player 由寄件者連線解析）",
        "class": "zombie.network.GameServer",
        "depends": [
            r"static void receiveClientCommand\([^)]*\);" + N + r"// Method getPlayerFromConnection:" + N + r"// String OnClientCommand",
        ],
    },
    # ── MDFX_LiteratureCooldown：多人伺服器讀完時不查閱讀紀錄，冷卻內重讀照給效果 ─────────────
    {
        "name": "MDFX_LiteratureCooldown（缺陷：讀過沒有只在 perform 查，complete 只看動作表上的值）",
        "file": "media/lua/shared/TimedActions/ISReadABook.lua",
        "crash": [
            # :203-207：查紀錄、寫進動作表。行變了＝官方動了冷卻，重跑 E2E reread-cooldown 對照組
            LuaShape("""self.isLiteratureRead = nil
                if self.item:hasModData() and self.item:getModData().literatureTitle then
                    self.isLiteratureRead = self.character:isLiteratureRead(self.item:getModData().literatureTitle)
                    self.character:addReadLiterature(self.item:getModData().literatureTitle)
                end"""),
            # :342-351：不成立就給效果並通知玩家端
            LuaShape("""if not skillBookForSkillTrained and not self.isLiteratureRead then
                    self.character:ReadLiterature(self.item);
                    local args = { itemId=self.item:getID(), playerOnlineId=self.character:getOnlineID() }
                    sendServerCommand(self.character, 'literature', 'readLiterature', args)
                elseif skillBookForSkillTrained and not self.isLiteratureRead then
                    ISReadABook.checkMultiplier(self);
                elseif self.item:getAlreadyReadPages() >= self.item:getNumberOfPages() then
                    self.item:setAlreadyReadPages(0);
                end"""),
        ],
        "depends": [
            # 包裝目標；:326-328 提早結束
            LuaShape("""function ISReadABook:complete()
                self.item:setJobDelta(0.0);
                if isServer() and self.forceStopped then
                    return true
                end"""),
            # :357-359：伺服器自己寫閱讀紀錄，在給效果之後
            LuaShape("""if self.item:hasModData() and self.item:getModData().literatureTitle then
                    self.character:addReadLiterature(self.item:getModData().literatureTitle)
                end
                if self.item:hasModData() and self.item:getModData().printMedia then
                    local mediaID"""),
        ],
        "exithint": [
            # 官方讓 complete 自己查紀錄的跡象
            r"function ISReadABook:complete\((?:(?!\nfunction )[\s\S])*?:isLiteratureRead\(",
        ],
    },
    {
        "name": "MDFX_LiteratureCooldown（缺陷：伺服器上的動作只跑 complete）",
        "class": "zombie.core.NetTimedAction",
        "crash": [
            # NetTimedAction.java:132-136；官方若在伺服器也跑 perform，這條或下面那條會變
            r"\n  boolean perform\(\);" + N + r"// String complete\s+\d+: invokeinterface[^\n]*rawget:" + N + r"// Method se/krka/kahlua/integration/LuaCaller\.protectedCallBoolean:",
            r"\A(?![\s\S]*// String perform\s)",
        ],
    },
    {
        "name": "MDFX_LiteratureCooldown（依賴：閱讀紀錄與冷卻天數）",
        "class": "zombie.characters.IsoGameCharacter",
        "depends": [
            # IsoGameCharacter.java:15115-15124：現在 < 讀的那天＋LiteratureCooldown 才算讀過
            r"public boolean isLiteratureRead\(java\.lang\.String\);" + N + r"// Method getReadLiterature:\(\)Ljava/util/HashMap;" + N
            + r"// Method zombie/GameTime\.getNightsSurvived:\(\)I" + N + r"// Field zombie/SandboxOptions\.literatureCooldown:" + N + r": iadd\s+\d+: if_icmpge",
            r"public void addReadLiterature\(java\.lang\.String\);" + N + r"// Method isLiteratureRead:\(Ljava/lang/String;\)Z",
        ],
    },
    {
        "name": "MDFX_LiteratureCooldown（依賴：配方雜誌的書名是自己的物品類型，不同雜誌不會互相擋）",
        "class": "zombie.scripting.logic.ItemCodeOnCreate",
        "depends": [
            # ItemCodeOnCreate.java:407-409
            r"public static void onCreateRecipeMagazine\(zombie\.inventory\.types\.Literature\);" + N + r"// String literatureTitle" + N
            + r"// Method zombie/inventory/types/Literature\.getFullType:\(\)Ljava/lang/String;",
        ],
    },
    # ── MDFX_RecipeClipping：食譜剪報存的是伺服器語言的配方名稱，別種語言的玩家學不會 ─────────────
    {
        "name": "MDFX_RecipeClipping（缺陷：剪報存翻譯過的名稱，不是代號）",
        "class": "zombie.scripting.logic.ItemCodeOnCreate",
        "crash": [
            # ItemCodeOnCreate.java:352-354；不再經 Translator＝官方改存代號，看要不要退場（舊剪報與舊角色仍留著名稱）
            r"public static void onCreateRecipeClipping\(zombie\.inventory\.types\.Literature\);" + N
            + r"// Field zombie/inventory/ItemGenerationConstants\.FOOD_RECIPES:" + N + r"// Method zombie/core/Translator\.getRecipeName:" + N
            + r"// Method zombie/inventory/types/Literature\.setLearnedRecipes:",
        ],
    },
    {
        "name": "MDFX_RecipeClipping（缺陷：會不會做拿代號或自己語言的名稱比；依賴：已經會的不重複加）",
        "class": "zombie.characters.IsoGameCharacter",
        "crash": [
            # IsoGameCharacter.java:11734-11742
            r"public boolean isRecipeKnown\(zombie\.scripting\.entity\.components\.crafting\.CraftRecipe, boolean\);" + N
            + r"CraftRecipe\.getName:" + N + r"CraftRecipe\.getMetaRecipe:" + N + r"CraftRecipe\.getTranslationName:",
        ],
        "depends": [
            r"public boolean learnRecipe\(java\.lang\.String, boolean\);\s+Code:\s+0: aload_0\s+1: aload_1\s+2: iconst_1\s+3: invokevirtual #\d+\s+// Method isRecipeKnown:"
            r"[^\n]+\s+6: ifne\s+(\d+)" + N + r"// InterfaceMethod java/util/List\.add:" + N + r"\n\s+\1: iconst_0\s+\d+: ireturn",
        ],
    },
    {
        "name": "MDFX_RecipeClipping（依賴：剪報會出現的 20 個配方；變了要改 gen_recipe_clipping_names.py 的 CODES 並重新產生名稱表）",
        "class": "zombie.inventory.ItemGenerationConstants",
        "depends": [
            r"(?:List\.of:|add:|pop)[^\n]*\n(?:(?!CraftRecipeKey\.)[\s\S]){0,900}?" + r"[^\n]*\n(?:(?!CraftRecipeKey\.)[\s\S]){0,120}?".join(
                r"// Field zombie/scripting/objects/CraftRecipeKey\." + key + ":" for key in (
                    "MAKE_BAGUETTE_DOUGH", "MAKE_BISCUITS", "MAKE_BREAD_DOUGH", "MAKE_CABBAGE_ROLLS", "MAKE_CAKE_BATTER",
                    "MAKE_CHOCOLATE_CHIP_COOKIE_DOUGH", "MAKE_CHOCOLATE_COOKIE_DOUGH", "MAKE_FRIED_ONION_RINGS", "MAKE_FRIED_SHRIMP",
                    "MAKE_GUACAMOLE", "MAKE_JAR", "MAKE_MAKI", "MAKE_OATMEAL_COOKIE_DOUGH", "MAKE_ONIGIRI", "MAKE_PIE_DOUGH", "MAKE_PIZZA",
                    "MAKE_SHORTBREAD_COOKIE_DOUGH", "MAKE_SUGAR_COOKIE_DOUGH", "MAKE_SUSHI", "PREPARE_MUFFINS"))
            + r"[^\n]*\n(?:(?!CraftRecipeKey\.)[\s\S]){0,300}?// Field FOOD_RECIPES:",
        ],
    },
    {
        "name": "MDFX_RecipeClipping（依賴：原版讀完會記下讀過剪報，登入補學靠它認人）",
        "file": "media/lua/shared/TimedActions/ISReadABook.lua",
        "depends": [
            # :330-331
            LuaShape("""if self.item:getLearnedRecipes() and not self.item:getLearnedRecipes():isEmpty() then
                self.character:getAlreadyReadBook():add(self.item:getFullType());"""),
        ],
    },
    {
        "name": "MDFX_RecipeClipping（依賴：伺服器收到玩家的位置才有時間，登入補學靠它等玩家端進世界）",
        "class": "zombie.network.packets.character.PlayerPacket",
        "depends": [r"public void processServer\([^)]*\);" + N + r"IsoPlayer\.setLastRemoteUpdate:\(J\)V"],
    },
    {
        "name": "MDFX_RecipeClipping（依賴：讀得到那個時間）",
        "class": "zombie.characters.IsoPlayer",
        "depends": [r"public long getLastRemoteUpdate\(\);"],
    },
    {
        "name": "MDFX_RecipeClipping（依賴：欄位 1 是已知配方，玩家端只加不刪）",
        "class": "zombie.network.packets.SyncPlayerFieldsPacket",
        "depends": [
            r"void parseParam\([^)]*\);" + N + r"\b1: (\d+)" + N + r"\n\s+\1: aload_2" + N + r"getKnownRecipes:" + N + r"List\.contains:" + N
            + r"getKnownRecipes:" + N + r"List\.add:",
        ],
    },
    # ── MDFX_NotebookLock：筆記本上鎖只改玩家自己那份，伺服器不知道 ─────────────
    {
        "name": "MDFX_NotebookLock（缺陷：鎖頭按鈕當場改自己那份、取消不還原）",
        "file": "media/lua/client/ISUI/ISUIWriteJournal.lua",
        "crash": [
            # :193-211；行變了＝官方可能改成按確定才算或自己送出，重跑 E2E notebook-lock 對照組
            LuaShape("""elseif button.internal == "LOCKBOOK" then
                self.lockButton:setImage(getTexture("media/ui/lock.png"));
                self.lockButton.internal = "UNLOCKBOOK";
                self.notebook:setLockedBy(self.character:getUsername());"""),
            LuaShape("""self.lockButton.internal = "LOCKBOOK";
                self.notebook:setLockedBy(nil);"""),
        ],
        "depends": [
            # :211-222：確定與取消都走這裡，先關視窗再回呼；:123 關閉走 destroy
            LuaShape("""self.newPage[self.currentPage] = self.entry:getText();
                self:destroy();
                if self.onclick ~= nil then
                    self.onclick(self.target, button, self.param1, self.param2);
                end"""),
            LuaShape('self.yes.internal = "OK";'),
            LuaShape("function ISUIWriteJournal:close() self:destroy() end"),
            # :213-215：一寫就鎖死的證件靠這個標記分開
            LuaShape('if button.internal == "OK" and self.notebook:hasTag(ItemTag.LOCK_ON_WRITE) then'),
            # :125-138：唯讀沒有鎖頭按鈕時補一個假的，走原版 self.locked 那一支
            LuaShape("""local isUnlocked = self.lockButton.internal == "LOCKBOOK"
                local firstShown = self.isUnlocked == nil"""),
            LuaShape("""if self.locked then
                self.joypadIndexY = 1
                else
                table.insert(buttons, self.deleteButton)
                table.insert(buttons, self.lockButton)"""),
        ],
        "exithint": [r"sendClientCommand|syncItemFields"],
    },
    {
        "name": "MDFX_NotebookLock（缺陷：關視窗時的同步沒帶鎖定狀態）",
        "class": "zombie.network.packets.SyncItemFieldsPacket",
        "crash": [r"\A(?![\s\S]*[lL]ockedBy)[\s\S]*Literature\.getCustomPages:"],
    },
    {
        "name": "MDFX_NotebookLock（依賴：動作被打斷會關視窗）",
        "file": "media/lua/shared/TimedActions/ISWriteSomething.lua",
        "depends": [r"function ISWriteSomething:stop\(\)(?:(?!\nfunction )[\s\S])*?self\.modal:destroy\(\)"],
    },
    {
        "name": "MDFX_NotebookLock（依賴：伺服器的物品會存鎖主）",
        "class": "zombie.inventory.types.Literature",
        "depends": [
            r"// Method getLockedBy:\(\)Ljava/lang/String;\s+\d+: invokestatic\s+#\d+\s+// Method zombie/GameWindow\.WriteString:",
            r"// Method zombie/GameWindow\.ReadString:[^\n]+\s+\d+: invokevirtual #\d+\s+// Method setLockedBy:",
            r"public boolean canBeWrite\(\);",
        ],
    },
    {
        "name": "MDFX_NotebookLock（依賴：一寫就鎖死的證件標記）",
        "class": "zombie.scripting.objects.ItemTag",
        "depends": [r"public static final zombie\.scripting\.objects\.ItemTag LOCK_ON_WRITE;"],
    },
    {
        "name": "MDFX_NotebookLock（依賴：管理員改物品的權限）",
        "class": "zombie.characters.Capability",
        "depends": [r"public static final zombie\.characters\.Capability EditItem;"],
    },
    {
        "name": "MDFX_NotebookLock（依賴：從玩家身上連袋子一起找物品）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [r"public zombie\.inventory\.InventoryItem getItemWithIDRecursiv\(int\);"],
    },
    # ── MDFX_RadioPreset：沒拿在手上的收音機改了頻道清單，伺服器不收 ─────────────
    {
        "name": "MDFX_RadioPreset（缺陷：伺服器只收主手與副手拿著的收音機）",
        "class": "zombie.network.GameServer",
        "crash": [
            # 物品型那一段（存下 hand 到下一種 deviceType）只讀兩次 hand，比 1 和 2，都不是就什麼都不做：取完副手接著就判空，
            # 整段沒有 getInt（玩家端送的物品編號沒人讀）。轉紅＝官方可能補上不在手上的，重跑 E2E radio-preset none
            r"public static void receiveRadioDeviceDataState\([^)]*\);" + N + r"istore\s+6\b"
            + r"(?:(?!\n  \S|iload\s+6\b|getInt:)[\s\S])*?iload\s+6\s+\d+: iconst_1\s+\d+: if_icmpne"
            + r"(?:(?!\n  \S|iload\s+6\b|getInt:)[\s\S])*?getPrimaryHandItem:"
            + r"(?:(?!\n  \S|iload\s+6\b|getInt:)[\s\S])*?iload\s+6\s+\d+: iconst_2\s+\d+: if_icmpne"
            + r"(?:(?!\n  \S|iload\s+6\b|getInt:)[\s\S])*?getSecondaryHandItem:[^\n]*\s+\d+: checkcast[^\n]*\s+\d+: astore\s+7\s+\d+: aload\s+7\s+\d+: ifnull"
            + r"(?:(?!\n  \S|iload\s+6\b|getInt:)[\s\S])*?receiveDeviceDataStatePacket:"
            + r"(?:(?!\n  \S|iload\s+6\b|getInt:)[\s\S])*?iload_3\s+\d+: iconst_2\s+\d+: if_icmpne",
        ],
    },
    {
        "name": "MDFX_RadioPreset（缺陷：伺服器照順序改寫，清單不會變短）",
        "class": "zombie.radio.devices.DeviceData",
        "crash": [
            r"public void receiveDeviceDataStatePacket\((?:(?!\n  \S|clearPresets|removePreset|ArrayList\.(?:clear|remove|removeLast|subList):)[\s\S])*?"
            r"DevicePresets\.addPreset:(?:(?!\n  \S|clearPresets|removePreset|ArrayList\.(?:clear|remove|removeLast|subList):)[\s\S])*\n  \S",
        ],
        "depends": [
            r"public zombie\.radio\.devices\.DevicePresets getDevicePresets\(\);",
            r"public int getMinChannelRange\(\);",
            r"public int getMaxChannelRange\(\);",
            r"public boolean getIsTelevision\(\);",
            r"public boolean isNoTransmit\(\);",
        ],
    },
    {
        "name": "MDFX_RadioPreset（依賴：讀寫頻道清單）",
        "class": "zombie.radio.devices.DevicePresets",
        "depends": [
            r"public java\.util\.ArrayList<zombie\.radio\.devices\.PresetEntry> getPresets\(\);",
            r"public int getMaxPresets\(\);",
            r"public void clearPresets\(\);",
            # 同名或同頻率的丟掉：所以伺服器端不用它
            r"public void addPreset\(java\.lang\.String, int\);" + N + r"PresetEntry\.getFrequency:" + N + r"Objects\.equals:" + N + r"\breturn\b",
        ],
    },
    {
        "name": "MDFX_RadioPreset（依賴：一筆頻道）",
        "class": "zombie.radio.devices.PresetEntry",
        "depends": [
            r"public zombie\.radio\.devices\.PresetEntry\(java\.lang\.String, int\);",
            r"public java\.lang\.String getName\(\);",
            r"public int getFrequency\(\);",
        ],
    },
    {
        "name": "MDFX_RadioPreset（依賴：從玩家身上連袋子一起找物品）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [r"public zombie\.inventory\.InventoryItem getItemWithIDRecursiv\(int\);"],
    },
    {
        "name": "MDFX_RadioPreset（依賴：頻道區的存檔與刪除）",
        "file": "media/lua/client/RadioCom/RadioWindowModules/RWMChannel.lua",
        "crash": [
            # :101-103、:159-161：整個原版只有這兩處送清單
            LuaShape("""if self.deviceData then
                self.deviceData:transmitPresets();
                end
                end
                self.presetMode = nil;"""),
            LuaShape("""self.comboBox.selected = self.comboBox.selected-1;
                if self.deviceData then
                self.deviceData:transmitPresets();
                end"""),
            r"\A(?:(?!transmitPresets)[\s\S])*transmitPresets(?:(?!transmitPresets)[\s\S])*transmitPresets(?:(?!transmitPresets)[\s\S])*\Z",
        ],
        "depends": [
            # :14、:52：視窗第一次建立時就記住這兩支
            LuaShape("RWMSubEditPreset:new (0, 0, self.width, 0, self, RWMChannel.onChildSave);"),
            LuaShape('getText("IGUI_RadioRemovePreset"),self, RWMChannel.doDeletePresetButton);'),
            # :135、:138：伺服器端照這兩個上限查
            LuaShape("if self.presets:size() < self.deviceData:getDevicePresets():getMaxPresets() then"),
            LuaShape("self.deviceData:getMinChannelRange()/self.frequencyDivider, self.deviceData:getMaxChannelRange()/self.frequencyDivider, 0.2, 2 );"),
            # :398：伺服器端用同一個 1000 算下限
            LuaShape("o.frequencyDivider = 1000;"),
            LuaShape("if _deviceData:getIsTelevision() or _deviceData:isNoTransmit() then return false; end"),
        ],
        "exithint": [r"sendClientCommand"],
    },
    {
        "name": "MDFX_RadioPreset（依賴：頻道區記得是哪位玩家、哪一台）",
        "file": "media/lua/client/RadioCom/RadioWindowModules/RWMPanel.lua",
        "depends": [LuaShape("self.player = _player; self.device = _deviceObject;")],
    },
    # ── MDFX_TrailerAnimalWaterGuard：卸下拖車裡的動物之前，沒先看出口那一格能不能放 ─────────────
    {
        "name": "MDFX_TrailerAnimalWaterGuard（缺陷：動作不看出口就卸下）",
        "file": "media/lua/shared/TimedActions/Animals/ISRemoveAnimalFromTrailer.lua",
        "crash": [
            # :5-7、:31-32：兩支都是包裝目標；行變了＝官方可能自己查了，重跑 E2E trailer-water 對照組
            LuaShape("function ISRemoveAnimalFromTrailer:isValid() return true end"),
            LuaShape("""function ISRemoveAnimalFromTrailer:complete()
                local animal = self.vehicle:removeAnimalFromTrailer(self.animal)"""),
        ],
        "depends": [LuaShape("o.vehicle = vehicle; o.animal = animal; o.grab = grab;")],
        "exithint": [r"isWaterSquare|getSquareForArea|canStand|checkForWater"],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard（缺陷：引擎卸下時沒看出口那一格）",
        "class": "zombie.vehicles.BaseVehicle",
        "crash": [
            # BaseVehicle.java:10772-10806：開頭到卸下之間不能多出看格子的呼叫，多了＝官方可能自己查了
            r"public zombie\.iso\.IsoObject removeAnimalFromTrailer\(zombie\.characters\.animals\.IsoAnimal\);"
            + r"(?:(?!\n  \S|isWaterSquare|checkForWater|canStand|getSquareForArea|getGridSquare)[\s\S])*?// Method java/util/ArrayList\.remove:\(Ljava/lang/Object;\)Z\s+\d+: pop\s+\d+: aload_0\s+\d+: ldc_w\s+#\d+\s+// String AnimalEntry\s+"
            r"\d+: invokevirtual #\d+\s+// Method getAreaCenter:[^\n]+\s+\d+: astore\s+5\s+\d+: new\s+#\d+\s+// class zombie/characters/animals/IsoAnimal"
            + N + r"// Field zombie/iso/Vector2\.x:F\s+\d+: invokestatic\s+#\d+\s+// Method zombie/core/math/PZMath\.fastfloor:\(F\)I"
            + N + r"// Field zombie/iso/Vector2\.y:F\s+\d+: invokestatic\s+#\d+\s+// Method zombie/core/math/PZMath\.fastfloor:\(F\)I"
            + N + r"// Method getSquare:\(\)Lzombie/iso/IsoGridSquare;\s+\d+: getfield\s+#\d+\s+// Field zombie/iso/IsoGridSquare\.z:I",
        ],
        "depends": [
            # :11671-11676：和上面同一格（同一個區域中心；高度取整；getGridSquare(double…) 自己取整）
            r"public zombie\.iso\.IsoGridSquare getSquareForArea\(java\.lang\.String\);" + N + r"// Method getAreaCenter:"
            + N + r"// Method zombie/iso/Vector2\.getX:\(\)F" + N + r"// Method zombie/iso/Vector2\.getY:\(\)F" + N
            + r"// Method getZ:\(\)F\s+\d+: invokestatic\s+#\d+\s+// Method zombie/core/math/PZMath\.fastfloor:\(F\)I" + N
            + r"// Method zombie/iso/IsoCell\.getGridSquare:\(DDD\)",
            r"public java\.lang\.String getScriptName\(\);",
        ],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard（依賴：getGridSquare(double…) 向下取整）",
        "class": "zombie.iso.IsoCell",
        "depends": [
            r"public zombie\.iso\.IsoGridSquare getGridSquare\(double, double, double\);\s+Code:\s+0: dload_1\s+1: invokestatic\s+#\d+\s+"
            r"// Method zombie/core/math/PZMath\.fastfloor:\(D\)I",
        ],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard（依賴：引擎放動物時用同一支函式看是不是水）",
        "class": "zombie.characters.animals.IsoAnimal",
        "depends": [
            r"public boolean checkForWater\(\);" + N + r"// Method getSquare:\(\)" + N + r"// Method zombie/iso/IsoGridSquare\.isWaterSquare:\(\)Z",
            # IsoAnimal.java:299-312；不再看水＝水上放得了動物了，重跑對照組看要不要退場
            r"public zombie\.characters\.animals\.IsoAnimal\(zombie\.iso\.IsoCell, int, int, int, java\.lang\.String, "
            r"zombie\.characters\.animals\.datas\.AnimalBreed\);" + N + r"// Method checkForWater:\(\)Z",
        ],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard（依賴：Lua 讀得到 isWaterSquare）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [r"public boolean isWaterSquare\(\);"],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard、MDFX_HutchFullGuard（依賴：伺服器不跑 Lua 的 isValid，complete 回 false 就 Reject）",
        "class": "zombie.core.NetTimedAction",
        "depends": [
            r"\n  boolean isValid\(\);\s+Code:\s+0: iconst_0\s+1: ireturn",
            r"\n  boolean perform\(\);" + N + r"// String complete" + N + r"protectedCallBoolean:",
        ],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard、MDFX_HutchFullGuard（依賴：完成時回 false，伺服器回 Reject 給玩家）",
        "class": "zombie.core.ActionManager",
        "depends": [
            # ActionManager.java:73-102：perform() 為 false 就跳到設 Reject 的那一段
            r"public static void update\(\);" + N + r"// Method zombie/core/Action\.perform:\(\)Z\s+\d+: ifeq\s+(\d+)" + N
            + r"\n\s+\1: aload_1\s+\d+: getstatic\s+#\d+\s+// Field zombie/core/Transaction\$TransactionState\.Reject:",
        ],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard（依賴：伺服器只收 UpdateGenome，玩家端不能用動物封包直接卸）",
        "class": "zombie.network.packets.character.AnimalCommandPacket",
        "depends": [
            r"public void processServer\([^)]*\);\s+Code:\s+0: aload_0\s+1: aload_2\s+2: invokevirtual #\d+\s+// Method isConsistent:[^\n]+\s+"
            r"5: ifeq\s+(\d+)\s+8: getstatic\s+#\d+\s+// Field zombie/network/packets/character/AnimalCommandPacket\$Type\.UpdateGenome:[^\n]+\s+"
            r"11: aload_0\s+12: getfield\s+#\d+\s+// Field type:[^\n]+\s+15: if_acmpne\s+\1\s",
        ],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard（依賴：顯示原因的字「門被擋住了」）",
        "file": "media/lua/shared/Translate/EN/IG_UI.json",
        "depends": [r'"IGUI_PlayerText_DoorBlocked": "The door is blocked\."'],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard（依賴：顯示原因的字「水」）",
        "file": "media/lua/shared/Translate/EN/Fluids.json",
        "depends": [r'"Fluid_Name_Water": "Water"'],
    },
    {
        "name": "MDFX_TrailerAnimalWaterGuard、MDFX_HutchFullGuard（依賴：頭上的字）",
        "class": "zombie.characters.HaloTextHelper",
        "depends": [r"public static void addBadText\(zombie\.characters\.IsoPlayer, java\.lang\.String\);"],
    },
    {
        "name": "MDFX_MissingFloorTexture（貼圖包）",
        "pack": True,
        "absent": [f"floors_exterior_natural_01_{i}" for i in (0, 1, 2, 12, 13, 14, 18, 19, 24, 44, 48, 49, 50, 51)],
        "present": [
            "blends_natural_01_0", "blends_natural_01_16", "blends_natural_01_32", "blends_natural_01_48",
            "blends_natural_01_64", "blends_natural_01_96", "blends_street_01_48", "floors_exterior_tilesandstone_01_3",
        ],
    },
    {
        "name": "MDFX_MissingFloorTexture（圖塊定義仍有這 14 張）",
        "file": "media/tile_definitions/newtiledefinitions.tiles.txt",
        "depends": [rf"(?m)^\s*// floors_exterior_natural_01_{i}\s*$" for i in (0, 1, 2, 12, 13, 14, 18, 19, 24, 44, 48, 49, 50, 51)],
    },
    {
        "name": "MDFX_MissingFloorTexture（CellLoader 對沒貼圖的共用 sprite 改畫 missing-tile）",
        "class": "zombie.iso.CellLoader",
        "crash": [
            r"// Method zombie/iso/sprite/IsoSprite\.hasNoTextures:\(\)Z" + N + r"// Field zombie/iso/sprite/IsoSprite\.invisible:Z" + N
            + r"// Field zombie/network/GameServer\.server:Z" + N + r"// String media/ui/missing-tile\.png\s+\d+: invokevirtual #\d+\s+"
            r"// Method zombie/iso/sprite/IsoSprite\.LoadSingleTexture:\(Ljava/lang/String;\)Lzombie/core/textures/Texture;",
        ],
    },
    {
        "name": "MDFX_MissingFloorTexture（依賴：MOD tiledef 之後、地圖之前觸發事件並帶 manager）",
        "class": "zombie.iso.IsoWorld",
        "depends": [
            r"// Method zombie/ZomboidFileSystem\.loadModTileDefs:\(\)V" + N + r"// String OnLoadedTileDefinitions\s+\d+: aload_3\s+\d+: invokestatic\s+#\d+\s+"
            r"// Method zombie/Lua/LuaEventManager\.triggerEvent:\(Ljava/lang/String;Ljava/lang/Object;\)V\s+\d+: aload_0\s+\d+: invokevirtual #\d+\s+"
            r"// Method loadedTileDefinitions:\(\)V",
        ],
    },
    {
        "name": "MDFX_MissingFloorTexture（依賴：sprite manager）",
        "class": "zombie.iso.sprite.IsoSpriteManager",
        "depends": [
            r"public java\.util\.Map<java\.lang\.String, zombie\.iso\.sprite\.IsoSprite> getNamedMap\(\);",
            # tiledef sprite 由 AddSprite 建、裡面就是 LoadSingleTexture：沒有 anim，換貼圖沒有別的副作用
            r"public zombie\.iso\.sprite\.IsoSprite AddSprite\(java\.lang\.String, int\);" + N
            + r"// Method zombie/iso/sprite/IsoSprite\.LoadSingleTexture:\(Ljava/lang/String;\)",
        ],
    },
    {
        "name": "MDFX_MissingFloorTexture（依賴：sprite）",
        "class": "zombie.iso.sprite.IsoSprite",
        "depends": [
            r"public zombie\.core\.textures\.Texture LoadSingleTexture\(java\.lang\.String\);" + N + r"// Method disposeAnimation:\(\)V" + N
            + r"// Method zombie/core/textures/Texture\.getSharedTexture:\(Ljava/lang/String;\)Lzombie/core/textures/Texture;",
            r"public boolean hasNoTextures\(\);",
            r"public zombie\.core\.properties\.PropertyContainer getProperties\(\);",
        ],
    },
    {
        "name": "MDFX_MissingFloorTexture（依賴：invisible 旗標）",
        "class": "zombie.core.properties.PropertyContainer",
        "depends": [r"public boolean has\(zombie\.iso\.SpriteDetails\.IsoFlagType\);"],
    },
    {
        "name": "MDFX_MissingFloorTexture（依賴：IsoFlagType.invisible）",
        "class": "zombie.iso.SpriteDetails.IsoFlagType",
        "depends": [r"public static final zombie\.iso\.SpriteDetails\.IsoFlagType invisible;"],
    },
    {
        "name": "MDFX_MissingFloorTexture（退場跡象：原版改名表多收了缺圖的地板）",
        "class": "zombie.iso.IsoChunk",
        # 現在只收 _0/_1/_2；多出別的編號表示官方開始自己處理，人工看要不要退場
        "exithint": [r"// String floors_exterior_natural_01_(?![012]\s)\d+"],
    },
    {
        "name": "MDFX_BuildingRenumber（爆點：每份地圖檔的建築從 0 編號）",
        "class": "zombie.iso.IsoMetaGrid$MetaGridLoaderThread",
        "crash": [
            # 迴圈變數歸零 → new BuildingDef → 編號＝makeID(大格 X, 大格 Y, 迴圈變數)：沒有加上前面幾份地圖的棟數
            r"iconst_0\s+\d+: istore\s+(\d+)\s+\d+: iload\s+\1\s+\d+: iload\s+\d+\s+\d+: if_icmpge\s+\d+\s+"
            r"\d+: new\s+#\d+\s+// class zombie/iso/BuildingDef\s" + N + r"iload_2\s+\d+: iload_3\s+\d+: iload\s+\1\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method zombie/iso/BuildingID\.makeID:\(III\)J\s+"
            r"\d+: putfield\s+#\d+\s+// Field zombie/iso/BuildingDef\.id:J"
            # 加進清單前後都沒有再改一次編號
            r"(?!" + N + r"// Field zombie/iso/BuildingDef\.id:J)",
        ],
    },
    {
        "name": "MDFX_BuildingRenumber（爆點：以建築編號共用 IsoBuilding）",
        "class": "zombie.iso.IsoMetaGrid",
        "crash": [
            r"public zombie\.iso\.areas\.IsoRoom getRoomByID\(long\);" + N + r"// Field zombie/iso/BuildingDef\.id:J\s+\d+: lstore\s+(\d+)\s"
            + N + r"// Field zombie/iso/IsoMetaCell\.isoBuildings:Ljava/util/HashMap;\s+\d+: lload\s+\1\s+\d+: invokestatic\s+#\d+\s+"
            r"// Method java/lang/Long\.valueOf:\(J\)Ljava/lang/Long;\s+\d+: invokevirtual\s+#\d+\s+"
            r"// Method java/util/HashMap\.containsKey:\(Ljava/lang/Object;\)Z\s+\d+: ifne\s+(\d+)\s" + N
            # 已有同號的就直接拿來用，沒核對是不是同一棟
            + r"\n\s+\2: aload\s+(\d+)\s+\d+: aload\s+\d+\s+\d+: getfield\s+#\d+\s+// Field zombie/iso/IsoMetaCell\.isoBuildings:Ljava/util/HashMap;\s+"
            r"\d+: lload\s+\1\s+\d+: invokestatic\s+#\d+\s+// Method java/lang/Long\.valueOf:\(J\)Ljava/lang/Long;\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method java/util/HashMap\.get:\(Ljava/lang/Object;\)Ljava/lang/Object;\s+"
            r"\d+: checkcast\s+#\d+\s+// class zombie/iso/areas/IsoBuilding\s+"
            r"\d+: putfield\s+#\d+\s+// Field zombie/iso/areas/IsoRoom\.building:Lzombie/iso/areas/IsoBuilding;\s+"
            r"\d+: aload\s+\3\s+\d+: getfield\s+#\d+\s+// Field zombie/iso/areas/IsoRoom\.building:Lzombie/iso/areas/IsoBuilding;\s+"
            r"\d+: getfield\s+#\d+\s+// Field zombie/iso/areas/IsoBuilding\.rooms:",
            # 全部地圖載完的那一步沒有統一重編
            r"public void CreateStep2\(\);(?!" + N + r"(?:BuildingID\.makeID|recalculateBuildingAndRoomIDs|BuildingRoomsEditor))",
        ],
    },
    {
        "name": "MDFX_BuildingRenumber（爆點：多人客戶端跳過重新編號；時機：OnLoadedMapZones 在建築載完之後）",
        "class": "zombie.iso.IsoWorld",
        "crash": [
            # init：GameClient.client → 跳到只有 beforeLoadMetaGrid 的分支；否則 load()（→ applyChanges(true)）；兩邊都接到 OnLoadedMapZones
            r"// Field zombie/network/GameClient\.client:Z\s+\d+: ifne\s+(\d+)\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method zombie/basements/Basements\.getInstance:\(\)[^\n]+\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method zombie/basements/Basements\.beforeLoadMetaGrid:\(\)V\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method zombie/buildingRooms/BuildingRoomsEditor\.getInstance:\(\)[^\n]+\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method zombie/buildingRooms/BuildingRoomsEditor\.load:\(\)V" + N
            + r"goto\s+(\d+)\s+\1: invokestatic\s+#\d+\s+// Method zombie/basements/Basements\.getInstance:\(\)[^\n]+\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method zombie/basements/Basements\.beforeLoadMetaGrid:\(\)V\s+"
            # 會合處到事件之間只有一行 log：官方若在共用區段補重新編號，這裡就對不上
            r"\2: getstatic\s+#\d+\s+// Field zombie/debug/DebugType\.General:[^\n]+\s+\d+: ldc_w\s+#\d+\s+// String triggerEvent OnLoadedMapZones\s+"
            r"\d+: invokevirtual\s+#\d+\s+// Method zombie/debug/DebugType\.println:\(Ljava/lang/String;\)V\s+"
            r"\d+: ldc_w\s+#\d+\s+// String OnLoadedMapZones\s+"
            r"\d+: invokestatic\s+#\d+\s+// Method zombie/Lua/LuaEventManager\.triggerEvent:\(Ljava/lang/String;\)V",
        ],
        "depends": [
            # 事件之前 metaGrid 已載完（建築清單齊全）
            r"// Method zombie/iso/IsoMetaGrid\.CreateStep2:\(\)V" + N + r"// String OnLoadedMapZones\s",
        ],
    },
    {
        "name": "MDFX_BuildingRenumber（依賴：重新編號）",
        "class": "zombie.buildingRooms.BuildingRoomsEditor",
        "depends": [
            r"public static zombie\.buildingRooms\.BuildingRoomsEditor getInstance\(\);",
            # 伺服器與單人的 load() 走的就是 applyChanges(true)
            r"public void load\(\);" + N + r"iconst_1\s+\d+: invokevirtual\s+#\d+\s+// Method applyChanges:\(Z\)V",
            # 兩份清單都空時只剩檢查與最後的重新編號；帶 true 就在這裡結束，不碰畫面、不回呼 Lua
            r"public void applyChanges\(boolean\);" + N + r"// Method recalculateBuildingAndRoomIDs:\(\)V\s+\d+: iload_1\s+\d+: ifne\s+(\d+)\s"
            + N + r"\n\s+\1: return",
            # Reset 清掉兩份待套用的清單
            r"public static void Reset\(\);" + N + r"// Field buildings:Ljava/util/ArrayList;\s+\d+: invokevirtual\s+#\d+\s+"
            r"// Method java/util/ArrayList\.clear:\(\)V" + N + r"// Field preEditBuildings:Ljava/util/ArrayList;\s+\d+: invokevirtual\s+#\d+\s+"
            r"// Method java/util/ArrayList\.clear:\(\)V",
            # 編號＝清單裡的位置
            r"\n  void recalculateBuildingAndRoomIDs\(zombie\.iso\.IsoMetaCell\);" + N + r"// Field zombie/iso/IsoMetaCell\.buildings:Ljava/util/ArrayList;\s+"
            r"\d+: iload\s+(\d+)\s+\d+: invokevirtual\s+#\d+\s+// Method java/util/ArrayList\.get:\(I\)Ljava/lang/Object;\s+"
            r"\d+: checkcast\s+#\d+\s+// class zombie/iso/BuildingDef\s+\d+: astore\s+(\d+)\s+\d+: aload\s+\2\s+"
            r"\d+: iload_2\s+\d+: iload_3\s+\d+: iload\s+\1\s+\d+: invokestatic\s+#\d+\s+// Method zombie/iso/BuildingID\.makeID:\(III\)J\s+"
            r"\d+: putfield\s+#\d+\s+// Field zombie/iso/BuildingDef\.id:J",
            # 編號不符的那行 ERROR 走 DebugType.General
            r"public void checkBuildingAndRoomIDs\(zombie\.iso\.IsoMetaCell\);" + N + r"// Field zombie/debug/DebugType\.General:Lzombie/debug/DebugType;\s+"
            r"\d+: ldc_w\s+#\d+\s+// String buildingDef\.ID=%d expected=%d\s",
        ],
    },
    {
        "name": "MDFX_BuildingRenumber（依賴：地圖清單、時鐘、錯誤計數）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static java\.util\.ArrayList<java\.lang\.String> getLotDirectories\(\);",
            r"public static long getTimestampMs\(\);",
            r"public static int getLuaDebuggerErrorCount\(\);" + N + r"// Field se/krka/kahlua/vm/KahluaThread\.errorCount:I",
            r"public static java\.util\.ArrayList<java\.lang\.String> getLuaDebuggerErrors\(\);" + N
            + r"// Field se/krka/kahlua/vm/KahluaThread\.m_errors_list:Ljava/util/ArrayList;",
        ],
    },
    {
        "name": "MDFX_BuildingRenumber（依賴：引擎方法的例外不傳回 Lua，只加錯誤計數）",
        "class": "se.krka.kahlua.integration.expose.caller.MethodCaller",
        "depends": [
            r"private static void logException\(java\.lang\.Throwable\);" + N
            + r"// Method se/krka/kahlua/vm/KahluaThread\.debugException:\(Ljava/lang/Throwable;\)V",
        ],
    },
    {
        "name": "MDFX_BuildingRenumber（依賴：debugException 會增加錯誤計數）",
        "class": "se.krka.kahlua.vm.KahluaThread",
        "depends": [
            r"public void debugException\(java\.lang\.Throwable\);" + N + r"getstatic\s+#\d+\s+// Field errorCount:I\s+\d+: iconst_1\s+\d+: iadd",
        ],
    },
    {
        "name": "MDFX_BuildingRenumber（依賴：log 等級）",
        "class": "zombie.debug.DebugType",
        "depends": [
            r"public static final zombie\.debug\.DebugType General;",
            r"public zombie\.debug\.LogSeverity getLogSeverity\(\);",
            r"public void setLogSeverity\(zombie\.debug\.LogSeverity\);",
        ],
    },
    {
        "name": "MDFX_BuildingRenumber（依賴：log 等級 Off）",
        "class": "zombie.debug.LogSeverity",
        "depends": [r"public static final zombie\.debug\.LogSeverity Off;"],
    },
    # ── 卡 #818：會失敗的三種動作（地上的重物、沒有肥料的施肥、不能穿的東西） ─────────────
    {
        "name": "MDFX_HeavyFromGround（缺陷：只會從容器搬，沒處理地上的東西）",
        "file": "media/lua/shared/TimedActions/ISEquipHeavyItem.lua",
        "crash": [SameBody(r"\nfunction ISEquipHeavyItem:complete\(\)", "85e3c27ef1e1")],
        "depends": [
            # new 的參數名稱就是引擎打包動作的鍵（NetTimedAction.set）；包裝照收 (character, item)
            SameBody(r"\nfunction ISEquipHeavyItem:new\(character, item\)", "8adb9c26651d"),
        ],
    },
    {
        "name": "MDFX_HeavyFromGround（依賴：原版從地上搬進背包的那一段）",
        "file": "media/lua/shared/TimedActions/ISTransferAction.lua",
        "depends": [
            SameBody(r"\nfunction ISTransferAction:transferItem\(character, item, srcContainer, destContainer, dropSquare\)", "ebd5e8024f35"),
        ],
    },
    {
        "name": "MDFX_HeavyFromGround（依賴：物品欄「地面」那一欄的規則，伺服器照同一套擋）",
        "file": "media/lua/client/ISUI/ISInventoryPage.lua",
        "depends": [
            LuaShape("if gs ~= currentSq and currentSq and not currentSq:canReachTo(gs) then gs = nil end"),
            LuaShape("if gs then if isClient() and not SafeHouse.isSafehouseAllowLoot(gs, playerObj) then gs = nil end end"),
        ],
    },
    {
        "name": "MDFX_HeavyFromGround（依賴：構不構得到）",
        "class": "zombie.iso.IsoGridSquare",
        "depends": [r"public boolean canReachTo\(zombie\.iso\.IsoGridSquare\);"],
    },
    {
        "name": "MDFX_HeavyFromGround（依賴：世界物件還在不在格子上，不在就是 -1）",
        "class": "zombie.iso.IsoObject",
        "depends": [r"public int getWorldObjectIndex\(\);" + N + r"// Method java/util/ArrayList\.indexOf:\(Ljava/lang/Object;\)I"],
    },
    {
        "name": "MDFX_HeavyFromGround（依賴：安全屋准不准拿東西）",
        "class": "zombie.iso.areas.SafeHouse",
        "depends": [r"public static boolean isSafehouseAllowLoot\(zombie\.iso\.IsoGridSquare, zombie\.characters\.IsoPlayer\);"],
    },
    {
        "name": "MDFX_HeavyFromGround（依賴：引擎怎麼認重物）",
        "file": "media/lua/shared/TimedActions/ISEquipWeaponAction.lua",
        "depends": [LuaShape("function isForceDropHeavyItem(item) return (item ~= nil) and (item:isForceDropHeavyItem()) end")],
    },
    {
        "name": "MDFX_HeavyFromGround（依賴：同上，Java 那一半）",
        "class": "zombie.inventory.InventoryItem",
        "depends": [r"public boolean isForceDropHeavyItem\(\);"],
    },
    {
        "name": "MDFX_HeavyFromGround（依賴：同一個編號不會加第二件；自己做一個「地面」容器）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            r"public zombie\.inventory\.ItemContainer\(java\.lang\.String, zombie\.iso\.IsoGridSquare, zombie\.iso\.IsoObject\);",
            r"public boolean containsID\(int\);",
            r"public zombie\.inventory\.InventoryItem AddItem\(zombie\.inventory\.InventoryItem\);" + N + r"// Method containsID:\(I\)Z",
        ],
    },
    {
        "name": "MDFX_FertilizeGuard（缺陷：不看手上這件是不是肥料、還在不在）",
        "file": "media/lua/shared/Farming/TimedActions/ISFertilizeAction.lua",
        "crash": [
            LuaShape("local args = { compost = self.item:hasTag(ItemTag.COMPOST), skill = self.character:getPerkLevel(Perks.Farming) }"),
            LuaShape("function ISFertilizeAction:start() self.item:setJobType("),
        ],
        "depends": [SameBody(r"\nfunction ISFertilizeAction:complete\(\)", "1013e2d49f45")],
    },
    {
        "name": "MDFX_FertilizeGuard（缺陷：有堆肥游標就亮，點下去只拿化肥）",
        "file": "media/lua/client/Farming/ISUI/ISFarmingMenu.lua",
        "crash": [
            LuaShape("""if playerInv:containsTagRecurse(ItemTag.FERTILIZER) or playerInv:containsTypeRecurse("Fertilizer")
                or playerInv:containsTypeRecurse("CompostBag") then return true end"""),
            SameBody(r"\nfunction ISFarmingMenu:onFertilizeSquareSelected\(\)", "473550028a65"),
        ],
        "depends": [
            SameBody(r"\nISFarmingMenu\.onFertilize = function\(worldobjects, handItem, plant, sq, playerObj\)", "26a5cbaa69c2"),
            SameBody(r"\nfunction ISFarmingMenu:isFertilizeValid\(\)", "8c6886aaa81f"),
            SameBody(r"\nISFarmingMenu\.onCompost = function\(worldobjects, handItem, plant, sq, playerObj\)", "0a5840f4e433"),
            SameBody(r"\nfunction ISFarmingMenu:onCompostSquareSelected\(\)", "1f81e7827db1"),
        ],
    },
    {
        "name": "MDFX_FertilizeGuard（缺陷：排著的裝備動作輪到時找不到那件就無效）",
        "file": "media/lua/shared/TimedActions/ISEquipWeaponAction.lua",
        "crash": [SameBody(r"\nfunction ISEquipWeaponAction:isValid\(\)", "b54d3ba63778")],
        "depends": [LuaShape('ISEquipWeaponAction = ISBaseTimedAction:derive("ISEquipWeaponAction");')],
    },
    {
        "name": "MDFX_FertilizeGuard（依賴：基底的 perform 只接下一個動作）",
        "file": "media/lua/shared/TimedActions/ISBaseTimedAction.lua",
        "depends": [LuaShape("function ISBaseTimedAction:perform() ISTimedActionQueue.getTimedActionQueue(self.character):onCompleted(self);")],
    },
    {
        "name": "MDFX_FertilizeGuard（依賴：搬進背包的動作，東西不在原處時照樣有效、什麼都不做）",
        "file": "media/lua/client/TimedActions/ISInventoryTransferAction.lua",
        "depends": [LuaShape("if not self.srcContainer:contains(self.item) then self.dontAdd = true; return true; end")],
    },
    {
        "name": "MDFX_FertilizeGuard（依賴：佇列放在 queue 欄，輪到的動作無效就整列清掉）",
        "file": "media/lua/client/TimedActions/ISTimedActionQueue.lua",
        "crash": [SameBody(r"\nfunction ISTimedActionQueue:tick\(\)", "11474ee2d763")],
        "depends": [SameBody(r"\nfunction ISTimedActionQueue:addToQueue \(action\)", "f3086633ed3f")],
    },
    {
        "name": "MDFX_FertilizeGuard（依賴：動作可以設成不送給伺服器）",
        "class": "zombie.characters.CharacterTimedActions.LuaTimedActionNew",
        "depends": [r"public void setCustomRemoteTimedActionSync\(boolean\);"],
    },
    # ── MDFX_WreckAreas：四種撞毀的郵務車只有油箱的位置 ─────────────
    {
        "name": "MDFX_WreckAreas（缺陷：四種撞毀的郵務車自己只寫了油箱的位置）",
        "file": "media/scripts/generated/vehicles/burntAndSmashedVehicles/vehicle_stepvan_smashed.txt",
        "crash": [
            rf"vehicle StepVanMailSmashed{side}\s*\{{\s*template!\s*=\s*StepVanMail,(?:(?!\n    \}}|\barea\s+\w+\s*\{{)[\s\S])*?"
            r"scale\s*=\s*1\.82,(?:(?!\n    \}|\barea\s+\w+\s*\{)[\s\S])*area\s+GasTank\s*\{[^}]*\}(?:(?!\n    \}|\barea\s+\w+\s*\{)[\s\S])*\n    \}"
            for side in ("Front", "Rear", "Left", "Right")
        ],
    },
    {
        "name": "MDFX_WreckAreas（缺陷：共用的模板沒有任何位置）",
        "file": "media/scripts/generated/vehicles/vehicle_stepvan_mail_template.txt",
        "crash": [r"\A(?![\s\S]*\barea\s+\w+\s*\{)[\s\S]*template vehicle StepVanMail\b"],
    },
    {
        "name": "MDFX_WreckAreas（依賴：完好的郵務車有這八個位置、倍率相同）",
        "file": "media/scripts/generated/vehicles/vehicle_stepvan_mail.txt",
        "depends": [r"vehicle StepVanMail\s*\{[\s\S]*?scale\s*=\s*1\.82,"] + [
            rf"\barea\s+{area}\s*\{{\s*xywh\s*="
            for area in ("Engine", "TruckBed", "SeatFrontLeft", "SeatFrontRight",
                         "TireFrontLeft", "TireFrontRight", "TireRearLeft", "TireRearRight")
        ],
    },
    {
        "name": "MDFX_WreckAreas（依賴：抄一個位置是複製一份；倍率在腳本載完時就套用）",
        "class": "zombie.scripting.objects.VehicleScript",
        "depends": [
            r"public void copyAreasFrom\(zombie\.scripting\.objects\.VehicleScript, java\.lang\.String\);" + N + r"// Method getAreaById:" + N
            + r"// Method zombie/scripting/objects/VehicleScript\$Area\.makeCopy:\(\)" + N + r"// Method java/util/ArrayList\.add:",
            r"public void Loaded\(\);" + N + r"// Field zombie/scripting/objects/VehicleScript\$Area\.x:F" + N + r"fmul",
            r"public float getModelScale\(\);",
            r"public zombie\.scripting\.objects\.VehicleScript\$Area getAreaById\(java\.lang\.String\);",
        ],
    },
    # ── MDFX_FixPartContent：修理裝液體的車輛零件時用了沒定義的變數 ─────────────
    {
        "name": "MDFX_FixPartContent（缺陷：修完、扣完材料後用了沒定義的 part）",
        "file": "media/lua/shared/Vehicles/TimedActions/ISFixVehiclePartAction.lua",
        "crash": [
            LuaShape("""function ISFixVehiclePartAction:complete()
                FixingManager.fixItem(self.item, self.character, self.fixing, self.fixer);
                self.vehiclePart:setCondition(self.item:getCondition())
                self.vehiclePart:doInventoryItemStats(self.item, self.vehiclePart:getMechanicSkillInstaller())
                if self.vehiclePart:isContainer() and not self.vehiclePart:getItemContainer() then
                self.vehiclePart:setContainerContentAmount(part:getContainerContentAmount())
                end
                self.vehiclePart:getVehicle():updatePartStats()
                self.vehiclePart:getVehicle():updateBulletStats()
                self.vehiclePart:getVehicle():transmitPartItem(self.vehiclePart)
                return true
            end"""),
        ],
        "exithint": [r"setContainerContentAmount\(self\.vehiclePart:getContainerContentAmount"],
    },
    {
        "name": "MDFX_MildewCure（缺陷：游標治白粉病，排的是治蠅害）",
        "file": "media/lua/client/Farming/ISUI/ISFarmingMenu.lua",
        "crash": [LuaShape("""ISTimedActionQueue.add(ISCurePlantAction:new(cursor.character, ISFarmingMenu.GardeningSprayMilk,
            cursor.uses, plant, 10 * (cursor.uses * 10), "Flies"))""")],
        "depends": [
            SameBody(r"\nISFarmingMenu\.onMildewCureSquareSelected = function\(\)", "b4e80dc29fa9"),
            SameBody(r"\nISFarmingMenu\.onMildewCure = function\(worldobjects, uses, sq, playerObj\)", "44a9a8426917"),
        ],
    },
    {
        "name": "MDFX_MildewCure（依賴：治哪種病看動作的最後一個參數）",
        "file": "media/lua/shared/Farming/TimedActions/ISCurePlantAction.lua",
        "depends": [
            LuaShape("function ISCurePlantAction:new(character, item, uses, plant, maxTimeInit, cure)"),
            SameBody(r"\nfunction ISCurePlantAction:complete\(\)", "92f8fee41954"),
        ],
    },
    {
        "name": "MDFX_WearNoLocation（缺陷：拿空的部位去穿）",
        "file": "media/lua/shared/TimedActions/ISWearClothing.lua",
        "crash": [SameBody(r"\nfunction ISWearClothing:complete\(\)", "3eee3c91ff0d")],
    },
    {
        "name": "MDFX_WearNoLocation（成因：取部位的方法回的是物件，不能穿的回 nil）",
        "class": "zombie.inventory.InventoryItem",
        "crash": [
            r"public zombie\.scripting\.objects\.ItemBodyLocation canBeEquipped\(\);",
            r"public zombie\.scripting\.objects\.ItemBodyLocation getBodyLocation\(\);",
        ],
    },
    {
        "name": "MDFX_FertilizeGuard、MDFX_WearNoLocation（依賴：物品標籤）",
        "class": "zombie.scripting.objects.ItemTag",
        "depends": [
            r"public static final zombie\.scripting\.objects\.ItemTag FERTILIZER;",
            r"public static final zombie\.scripting\.objects\.ItemTag COMPOST;",
            r"public static final zombie\.scripting\.objects\.ItemTag WEARABLE;",
        ],
    },
    # ── MDFX_UsedUpIngredient：食材用完後還留著 ─────────────
    {
        "name": "MDFX_UsedUpIngredient（缺陷：用完的食材不一定會移除）",
        "class": "zombie.scripting.objects.EvolvedRecipe",
        # 只登記整個類別的指紋，不寫是哪一段。轉紅＝官方動過這個類別，照 docs/fixes.md 的「退場」重新核對
        "crash": [SameClass("c8ca6ee58d77")],
    },
    {
        "name": "MDFX_UsedUpIngredient（依賴：加料的完成端，做完回 true）",
        "file": "media/lua/shared/TimedActions/ISAddItemInRecipe.lua",
        "depends": [SameBody(r"\nfunction ISAddItemInRecipe:complete\(\)", "85a3661819e0")],
    },
    {
        "name": "MDFX_UsedUpIngredient（依賴：原版移除用完的物品；空罐在這之前就給了；設定成留著的不移除）",
        "class": "zombie.inventory.InventoryItem",
        "depends": [
            r"public void Use\(boolean, boolean, boolean\);" + N + r"// Field replaceOnUse:" + N + r"// Method zombie/inventory/ItemContainer\.AddItem:" + N
            + r"// Method getCurrentUses:\(\)I\n[^\n]*ifgt[^\n]*\n[^\n]*aload_0\n[^\n]*// Method isKeepOnDeplete:\(\)Z" + N
            + r"// Method zombie/network/GameServer\.sendRemoveItemFromContainer:",
            r"public boolean isKeepOnDeplete\(\);",
        ],
    },
    {
        "name": "MDFX_UsedUpIngredient（依賴：飢餓值與原始飢餓值）",
        "class": "zombie.inventory.types.Food",
        "depends": [r"public float getHungChange\(\);", r"public float getBaseHunger\(\);"],
    },
    {
        "name": "MDFX_UsedUpIngredient（依賴：移除時先從手上放下、清掉容器）",
        "class": "zombie.inventory.ItemContainer",
        "depends": [
            r"public void Remove\(zombie\.inventory\.InventoryItem\);" + N + r"// Method zombie/characters/IsoGameCharacter\.removeFromHands:" + N
            + r"aconst_null\n[^\n]*// Field zombie/inventory/InventoryItem\.container:",
        ],
    },
    {
        "name": "MDFX_UsedUpIngredient（依賴：移除物品的通知只有伺服器會送）",
        "class": "zombie.Lua.LuaManager$GlobalObject",
        "depends": [
            r"public static void sendRemoveItemFromContainer\(zombie\.inventory\.ItemContainer, zombie\.inventory\.InventoryItem\);\n    Code:\n"
            r"[^\n]*// Field zombie/network/GameServer\.server:Z\n[^\n]*ifeq",
        ],
    },
]


_PACK_NAMES = None


def pack_texture_names(pz_home):
    """全部 media/texturepacks/*.pack 的貼圖名稱（只讀一次）；讀不了回 (None, 原因)。"""
    global _PACK_NAMES
    if _PACK_NAMES is not None:
        return _PACK_NAMES, None
    folder = os.path.join(pz_home, "media", "texturepacks")
    packs = sorted(p for p in os.listdir(folder) if p.endswith(".pack")) if os.path.isdir(folder) else []
    if not packs:
        return None, f"{folder} 沒有 .pack"
    names = set()
    for pack in packs:
        with open(os.path.join(folder, pack), "rb") as f:
            def rd(fmt):
                b = f.read(struct.calcsize(fmt))
                if len(b) < struct.calcsize(fmt):
                    raise ValueError("檔案提早結束")
                return struct.unpack(fmt, b)
            try:
                if f.read(4) != b"PZPK" or rd("<i")[0] != 1:
                    return None, f"{pack} 不是 PZPK v1"
                for _ in range(rd("<i")[0]):                # 頁數
                    f.read(rd("<i")[0])                       # 頁名
                    count, _mask = rd("<ii")
                    for _ in range(count):
                        names.add(f.read(rd("<i")[0]).decode("latin1"))
                        rd("<8i")                             # x, y, w, h, ox, oy, fw, fh
                    f.seek(rd("<i")[0], 1)                    # 頁圖 png
            except ValueError as e:
                return None, f"{pack}：{e}"
    _PACK_NAMES = names
    return names, None


def line_of(content, match):
    return content.count("\n", 0, match.start()) + 1


def javap_text(pz_home, cls):
    """反組譯 projectzomboid.jar 裡的類別；失敗時回 (None, 原因)。"""
    javap = shutil.which("javap")
    if not javap:
        return None, "PATH 上找不到 javap（需要 JDK 25 以上）"
    jar = os.path.join(pz_home, "projectzomboid.jar")
    if not os.path.isfile(jar):
        jar = os.path.join(pz_home, "java", "projectzomboid.jar")
    proc = subprocess.run([javap, "-c", "-p", "-cp", jar, cls],
                          capture_output=True, text=True, encoding="utf-8", errors="replace")
    if proc.returncode != 0:
        lines = (proc.stderr or proc.stdout).strip().splitlines()
        return None, lines[0] if lines else f"javap exit {proc.returncode}"
    return proc.stdout, None


def main():
    pz_home = None
    if len(sys.argv) > 1:
        pz_home = sys.argv[1]
    pz_home = pz_home or os.environ.get("PZ_HOME") or DEFAULT_PZ_HOME
    pz_home = pz_home.rstrip("/\\")

    if not os.path.isdir(pz_home):
        print(f"FAIL  找不到 PZ 安裝目錄：{pz_home}")
        print("      用法：python scripts/check_vanilla_alignment.py <PZ安裝目錄>")
        return 1

    print(f"PZ 安裝目錄：{pz_home}")
    core, why = javap_text(pz_home, "zombie.core.Core")
    version = re.search(r"bipush\s+42\s+\d+: bipush\s+23\b" + N
                        + r'// Method zombie/core/GameVersion\."<init>":' + N
                        + r"// Field gameVersion:Lzombie/core/GameVersion;", core or "")
    if not version:
        print("MISSING  指紋只對 42.23：" + (why or "Core.gameVersion 形狀或版本已變"))
        return 1
    print("Core.gameVersion 是 42.23")
    problems = 0

    for fix in FIXES:
        print(f"\n== {fix['name']} ==")
        if "pack" in fix:
            names, why = pack_texture_names(pz_home)
            if names is None:
                print(f"  MISSING  讀不了貼圖包：{why}")
                print("           請用同版客戶端的完整貼圖包核對；不能用其他版本補驗")
                problems += 1
                continue
            back = [n for n in fix["absent"] if n in names]
            for n in back:
                print(f"  CHANGED  官方補回貼圖：{n}")
                print("           刪掉修復對照表的那一列（全部補回就退場），並重看實機")
            if not back:
                print(f"  OK       {len(fix['absent'])} 張仍缺貼圖 — 修復仍有必要")
            gone = [n for n in fix["present"] if n not in names]
            for n in gone:
                print(f"  CHANGED  替代貼圖不在了：{n} — 換一張相近的現存貼圖")
            if not gone:
                print(f"  OK       {len(fix['present'])} 張替代貼圖都在（共讀到 {len(names)} 張）")
            problems += len(back) + len(gone)
            continue
        if "class" in fix:
            content, why = javap_text(pz_home, fix["class"])
            if content is None:
                print(f"  MISSING  無法反組譯 {fix['class']}：{why}")
                print("           類別消失或 javap 不可用，需人工重新核對")
                problems += 1
                continue
        elif "dir" in fix:
            folder = os.path.join(pz_home, fix["dir"])
            if not os.path.isdir(folder):
                print(f"  MISSING  vanilla 目錄不存在：{fix['dir']}")
                print("           修復依據的動作檔整個消失，需人工重新核對")
                problems += 1
                continue
            content = ""
            for name in sorted(n for n in os.listdir(folder) if n.lower().endswith(".xml")):  # 引擎也不分大小寫
                with open(os.path.join(folder, name), "r", encoding="utf-8", errors="replace") as f:
                    content += f"{name}\n{f.read()}\n"
        else:
            path = os.path.join(pz_home, fix["file"])
            if not os.path.isfile(path):
                print(f"  MISSING  vanilla 檔不存在：{fix['file']}")
                print("           修復目標整檔消失，需人工重新核對（線上會印 NOT installed）")
                problems += 1
                continue
            with open(path, "r", encoding="utf-8", errors="replace") as f:
                content = f.read()

        for pat in fix.get("crash", ()):
            m = pat.search(content) if isinstance(pat, LuaShape) else re.search(pat, content)
            if m:
                print(f"  OK       爆點仍在（:{line_of(content, m)}）— 修復仍有必要")
            else:
                print(f"  CHANGED  爆點形狀已變：/{pat}/")
                print("           官方可能已修或已重構——人工核對後決定退場或改寫")
                problems += 1

        for pat in fix.get("depends", ()):
            m = pat.search(content) if isinstance(pat, LuaShape) else re.search(pat, content)
            if m:
                print(f"  OK       依賴符號仍在（:{line_of(content, m)}）")
            elif isinstance(pat, LuaShape):
                print(f"  CHANGED  原版本體已變：{pat}")
                print("           重新核對原版流程、守衛依賴及測試樣本")
                problems += 1
            else:
                print(f"  CHANGED  依賴符號消失：/{pat}/")
                print("           重新核對呼叫端及實際行為，不能單憑指紋判定未安裝")
                problems += 1

        for pat in fix.get("formula", []):
            m = re.search(pat, content)
            if m:
                print(f"  OK       公式係數未變（:{line_of(content, m)}）")
            else:
                print(f"  CHANGED  公式係數已變：/{pat}/ — fallback 公式要跟著更新")
                problems += 1

        for pat in fix.get("exithint", []):
            m = re.search(pat, content)
            if m:
                print(f"  NOTICE   vanilla 出現自帶防護跡象（:{line_of(content, m)}）：/{pat}/")
                print("           人工核對是否可讓本修復退場（見 docs/fixes.md 該節退場條件）")

        for pat in fix.get("retired", []):
            m = pat.search(content) if isinstance(pat, LuaShape) else re.search(pat, content)
            if m:
                print(f"  OK       官方修正仍在（:{line_of(content, m)}）— 這條原版問題不必再由補丁承接")
            else:
                print(f"  CHANGED  官方修正形狀已變：/{pat}/")
                print("           人工核對官方是否撤回修正、補丁要不要復役")
                problems += 1

    print()
    if problems:
        print(f"共 {problems} 處需要人工處理。")
        return 1
    print(f"全部對齊：{len(FIXES)} 條指紋登記的 vanilla 前提都未變。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
