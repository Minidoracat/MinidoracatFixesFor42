# -*- coding: utf-8 -*-
"""從本機遊戲的翻譯檔產生「食譜剪報上的配方名 → 配方代號」對照表（MDFX_RecipeClipping 用）。

用法（repo 根目錄；PZ_HOME 可改遊戲安裝目錄）：
    python scripts/gen_recipe_clipping_names.py            # 重新產生
    python scripts/gen_recipe_clipping_names.py --check    # 只比對，和現有檔案不同就以 1 結束

遊戲更新後要跑一次 --check；不同就重新產生並補測。CODES 對應 Java 的 ItemGenerationConstants.FOOD_RECIPES，
那份清單變了由 check_vanilla_alignment.py 抓。
"""
import json
import os
import sys

CODES = """MakeBaguetteDough MakeBiscuits MakeBreadDough MakeCabbageRolls MakeCakeBatter MakeChocolateChipCookieDough
MakeChocolateCookieDough MakeFriedOnionRings MakeFriedShrimp MakeGuacamole MakeJar MakeMaki MakeOatmealCookieDough
MakeOnigiri MakePieDough MakePizza MakeShortbreadCookieDough MakeSugarCookieDough MakeSushi PrepareMuffins""".split()

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, "MOD/MinidoracatFixesFor42/Contents/mods/MinidoracatFixesFor42/42/media/lua/server/Fixes/MDFX_RecipeClippingNames.lua")
PZ_HOME = os.environ.get("PZ_HOME") or "D:/SteamLibrary/steamapps/common/ProjectZomboid"

HEADER = """-- 由 scripts/gen_recipe_clipping_names.py 產生，不要手改。遊戲更新後跑同一支腳本的 --check，不同就重新產生。
-- 配方代號 → 原版各語言對它的稱呼（media/lua/shared/Translate/<語言>/Recipes.json）。用途見 MDFX_RecipeClipping.lua。
-- 名稱寫成 UTF-8 位元組的十進位跳脫、原文在行尾：直接寫的非 ASCII 字面值會被 Kahlua 截壞（LexState.java:194-199）。
MDFX_RecipeClippingNames = {
"""


def lua_string(s):
    return '"' + "".join(chr(b) if 32 <= b < 127 and b not in (34, 92) else "\\%03d" % b for b in s.encode("utf-8")) + '"'


def render():
    root = os.path.join(PZ_HOME, "media/lua/shared/Translate")
    langs = {}
    for lang in sorted(os.listdir(root)):
        path = os.path.join(root, lang, "Recipes.json")
        if os.path.isfile(path):
            with open(path, encoding="utf-8-sig") as f:
                langs[lang] = json.load(f)
    missing = [c for c in CODES if not langs.get("EN", {}).get(c)]
    if missing:
        sys.exit("英文翻譯檔缺少這些配方，原版可能改了代號：" + " ".join(missing))
    out = [HEADER]
    for code in CODES:
        names = {}
        for lang, table in langs.items():
            if table.get(code):  # 沒翻或空字串：引擎退回英文名，EN 已經在表裡
                names.setdefault(table[code], []).append(lang)
        out.append(f"    {code} = {{\n")
        out += [f"        {lua_string(n)}, -- {n}（{' '.join(ls)}）\n" for n, ls in names.items()]
        out.append("    },\n")
    out.append("}\n")
    return "".join(out)


def main():
    text = render()
    if "--check" in sys.argv[1:]:
        with open(OUT, encoding="utf-8", newline="") as f:
            if f.read() != text:
                sys.exit("名稱表和本機遊戲的翻譯檔不同：重新產生（去掉 --check）並重跑 scripts/test_recipe_clipping.lua")
        print("名稱表和本機遊戲的翻譯檔相同")
        return
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("已產生 " + os.path.relpath(OUT, REPO))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    main()
