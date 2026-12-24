-- 由 scripts/gen_recipe_clipping_names.py 產生，不要手改。遊戲更新後跑同一支腳本的 --check，不同就重新產生。
-- 配方代號 → 原版各語言對它的稱呼（media/lua/shared/Translate/<語言>/Recipes.json）。用途見 MDFX_RecipeClipping.lua。
-- 名稱寫成 UTF-8 位元組的十進位跳脫、原文在行尾：直接寫的非 ASCII 字面值會被 Kahlua 截壞（LexState.java:194-199）。
MDFX_RecipeClippingNames = {
    MakeBaguetteDough = {
        "Preparar baguette", -- Preparar baguette（AR ES ES_MX）
        "Preparar barra de pa", -- Preparar barra de pa（CA）
        "\230\186\150\229\130\153\230\179\149\230\163\141\233\186\181\229\140\133\229\156\152", -- 準備法棍麵包團（CH）
        "\229\135\134\229\164\135\230\179\149\230\163\141\233\157\162\229\140\133\229\155\162", -- 准备法棍面包团（CN）
        "P\197\153ipravit bagetu", -- Připravit bagetu（CS）
        "Baguette zubereiten", -- Baguette zubereiten（DE）
        "Prepare Baguette", -- Prepare Baguette（EN）
        "Pr\195\169parer une baguette", -- Préparer une baguette（FR）
        "Siapkan Baguette", -- Siapkan Baguette（ID）
        "Prepara Baguette", -- Prepara Baguette（IT）
        "\227\131\144\227\130\178\227\131\131\227\131\136\227\130\146\228\184\139\230\186\150\229\130\153\227\129\153\227\130\139", -- バゲットを下準備する（JP）
        "\235\176\148\234\178\140\237\138\184 \236\164\128\235\185\132\237\149\152\234\184\176", -- 바게트 준비하기（KO）
        "Tilbered baguette", -- Tilbered baguette（NO）
        "Przygotuj bagietk\196\153", -- Przygotuj bagietkę（PL）
        "Preparar Baguete", -- Preparar Baguete（PTBR）
        "Prepar\196\131 Bagheta", -- Prepară Bagheta（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \208\177\208\176\208\179\208\181\209\130", -- Приготовить багет（RU）
        "Strewberrie Strewberrie", -- Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\154\224\184\178\224\185\129\224\184\129\224\185\135\224\184\149", -- เตรียมบาแก็ต（TH）
        "Baget Ekmek Haz\196\177rla", -- Baget Ekmek Hazırla（TR）
    },
    MakeBiscuits = {
        "Preparar bizcochos", -- Preparar bizcochos（AR）
        "Preparar galletes", -- Preparar galletes（CA）
        "\232\163\189\228\189\156\232\187\159\233\164\133", -- 製作軟餅（CH）
        "\229\136\182\228\189\156\232\189\175\233\165\188", -- 制作软饼（CN）
        "P\197\153ipravit su\197\161enky", -- Připravit sušenky（CS）
        "Biscuits zubereiten", -- Biscuits zubereiten（DE）
        "Prepare Biscuits", -- Prepare Biscuits（EN）
        "Preparar galletas", -- Preparar galletas（ES ES_MX）
        "Preparar Quequitos", -- Preparar Quequitos（ES_CL）
        "Valmista korppuja", -- Valmista korppuja（FI）
        "Pr\195\169parer des biscuits", -- Préparer des biscuits（FR）
        "Siapkan Biskuit", -- Siapkan Biskuit（ID）
        "Prepara biscotti", -- Prepara biscotti（IT）
        "\227\131\147\227\130\185\227\130\177\227\131\131\227\131\136\227\130\146\228\189\156\227\130\139", -- ビスケットを作る（JP）
        "\235\185\132\236\138\164\237\130\183 \236\164\128\235\185\132\237\149\152\234\184\176", -- 비스킷 준비하기（KO）
        "Maak Koekjes", -- Maak Koekjes（NL）
        "Tilbered kjeks", -- Tilbered kjeks（NO）
        "Przygotuj bu\197\130eczki", -- Przygotuj bułeczki（PL）
        "Preparar P\195\163ezinhos", -- Preparar Pãezinhos（PTBR）
        "Prepar\196\131 Biscui\200\155i", -- Prepară Biscuiți（RO）
        "\208\159\208\190\208\180\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \208\177\208\184\209\129\208\186\208\178\208\184\209\130\209\139", -- Подготовить бисквиты（RU）
        "Strewberrie Strewberrie", -- Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\154\224\184\180\224\184\170\224\184\129\224\184\180\224\184\149", -- เตรียมบิสกิต（TH）
        "Bisk\195\188vi Haz\196\177rla", -- Bisküvi Hazırla（TR）
    },
    MakeBreadDough = {
        "Preparar masa de pan", -- Preparar masa de pan（AR ES ES_MX）
        "Preparar massa de pa", -- Preparar massa de pa（CA）
        "\232\163\189\228\189\156\233\186\181\229\140\133\233\186\181\231\179\176", -- 製作麵包麵糰（CH）
        "\229\136\182\228\189\156\233\157\162\229\140\133\233\157\162\229\155\162", -- 制作面包面团（CN）
        "P\197\153ipravit t\196\155sto na chl\195\169b", -- Připravit těsto na chléb（CS）
        "Brotteig zubereiten", -- Brotteig zubereiten（DE）
        "Prepare Bread Dough", -- Prepare Bread Dough（EN）
        "Preparar Masa para Pan", -- Preparar Masa para Pan（ES_CL）
        "Valmista leip\195\164taikina", -- Valmista leipätaikina（FI）
        "Pr\195\169parer une p\195\162te \195\160 pain", -- Préparer une pâte à pain（FR）
        "Siapkan Adonan Roti", -- Siapkan Adonan Roti（ID）
        "Prepara impasto per il pane", -- Prepara impasto per il pane（IT）
        "\227\131\145\227\131\179\227\129\174\231\148\159\229\156\176\227\130\146\228\189\156\227\130\139", -- パンの生地を作る（JP）
        "\235\185\181 \235\176\152\236\163\189 \236\164\128\235\185\132\237\149\152\234\184\176", -- 빵 반죽 준비하기（KO）
        "Maak Brooddeeg", -- Maak Brooddeeg（NL）
        "Tilbered br\195\184ddeig", -- Tilbered brøddeig（NO）
        "Przygotuj ciasto na chleb", -- Przygotuj ciasto na chleb（PL）
        "Preparar Massa de P\195\163o", -- Preparar Massa de Pão（PTBR）
        "Prepar\196\131 Aluat de P\195\162ine", -- Prepară Aluat de Pâine（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\130\208\181\209\129\209\130\208\190 \208\180\208\187\209\143 \209\133\208\187\208\181\208\177\208\176", -- Приготовить тесто для хлеба（RU）
        "Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\185\129\224\184\155\224\185\137\224\184\135\224\185\130\224\184\148\224\184\130\224\184\153\224\184\161\224\184\155\224\184\177\224\184\135", -- เตรียมแป้งโดขนมปัง（TH）
        "Ekmek Hamuru Haz\196\177rla", -- Ekmek Hamuru Hazırla（TR）
    },
    MakeCabbageRolls = {
        "Preparar 4 repollos rellenos", -- Preparar 4 repollos rellenos（AR）
        "Fer 4 farcellets de col", -- Fer 4 farcellets de col（CA）
        "\232\163\189\228\189\1564\229\128\139\230\141\178\229\191\131\232\143\156\229\141\183", -- 製作4個捲心菜卷（CH）
        "\229\136\182\228\189\1564\228\184\170\229\141\183\229\191\131\232\143\156\229\141\183", -- 制作4个卷心菜卷（CN）
        "P\197\153ipravit 4 zeln\195\169 z\195\161vitky", -- Připravit 4 zelné závitky（CS）
        "4 Kohlrouladen zubereiten", -- 4 Kohlrouladen zubereiten（DE）
        "Make 4 Cabbage Rolls", -- Make 4 Cabbage Rolls（EN）
        "Preparar 4 rollos de repollo", -- Preparar 4 rollos de repollo（ES ES_MX）
        "Pr\195\169parer 4 choux farcis", -- Préparer 4 choux farcis（FR）
        "Buat 4 Kubis Gulung", -- Buat 4 Kubis Gulung（ID）
        "Crea 4 involtini di cavolo", -- Crea 4 involtini di cavolo（IT）
        "\227\131\173\227\131\188\227\131\171\227\130\173\227\131\163\227\131\153\227\131\132\227\130\1464\227\129\164\228\189\156\227\130\139", -- ロールキャベツを4つ作る（JP）
        "\236\150\145\235\176\176\236\182\148 \235\161\164 4\234\176\156 \235\167\140\235\147\164\234\184\176", -- 양배추 롤 4개 만들기（KO）
        "Lag 4 k\195\165lrulletter", -- Lag 4 kålrulletter（NO）
        "Zr\195\179b 4 go\197\130\196\133bki", -- Zrób 4 gołąbki（PL）
        "Preparar 4 Charutos de Repolho", -- Preparar 4 Charutos de Repolho（PTBR）
        "Prepar\196\131 4 Sarmale", -- Prepară 4 Sarmale（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \208\179\208\190\208\187\209\131\208\177\209\134\209\139", -- Приготовить голубцы（RU）
        "Strewberrie 4 Strewberrie Strewberrie", -- Strewberrie 4 Strewberrie Strewberrie（STREW）
        "\224\184\151\224\184\179\224\184\129\224\184\176\224\184\171\224\184\165\224\185\136\224\184\179\224\184\155\224\184\165\224\184\181\224\184\171\224\185\136\224\184\173\224\185\128\224\184\153\224\184\183\224\185\137\224\184\173 4 \224\184\138\224\184\180\224\185\137\224\184\153", -- ทำกะหล่ำปลีห่อเนื้อ 4 ชิ้น（TH）
        "4 Lahana Sarmas\196\177 Yap", -- 4 Lahana Sarması Yap（TR）
    },
    MakeCakeBatter = {
        "Preparar masa para torta", -- Preparar masa para torta（AR）
        "Preparar base de coca", -- Preparar base de coca（CA）
        "\232\163\189\228\189\156\232\155\139\231\179\149\233\186\181\231\179\138", -- 製作蛋糕麵糊（CH）
        "\229\136\182\228\189\156\232\155\139\231\179\149\233\157\162\231\179\138", -- 制作蛋糕面糊（CN）
        "P\197\153ipravit t\196\155sto na kol\195\161\196\141", -- Připravit těsto na koláč（CS）
        "Kuchenteig zubereiten", -- Kuchenteig zubereiten（DE）
        "Make Cake Batter", -- Make Cake Batter（EN）
        "Preparar masa para tarta", -- Preparar masa para tarta（ES）
        "Hacer Masa de Torta", -- Hacer Masa de Torta（ES_CL）
        "Preparar masa de pastel", -- Preparar masa de pastel（ES_MX）
        "Valmista kakkutaikina", -- Valmista kakkutaikina（FI）
        "Pr\195\169parer une p\195\162te \195\160 g\195\162teau", -- Préparer une pâte à gâteau（FR）
        "Buat Adonan Kue", -- Buat Adonan Kue（ID）
        "Prepara impasto per la torta", -- Prepara impasto per la torta（IT）
        "\227\130\177\227\131\188\227\130\173\227\129\174\231\148\159\229\156\176\227\130\146\228\189\156\227\130\139", -- ケーキの生地を作る（JP）
        "\236\188\128\236\157\180\237\129\172 \235\176\152\236\163\189 \235\167\140\235\147\164\234\184\176", -- 케이크 반죽 만들기（KO）
        "Make Cakedeeg", -- Make Cakedeeg（NL）
        "Lag kakedeig", -- Lag kakedeig（NO）
        "Zr\195\179b mas\196\153 na ciasto", -- Zrób masę na ciasto（PL）
        "Preparar Massa de Bolo", -- Preparar Massa de Bolo（PTBR）
        "Prepar\196\131 Aluat de Tort", -- Prepară Aluat de Tort（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\130\208\181\209\129\209\130\208\190 \208\180\208\187\209\143 \209\130\208\190\209\128\209\130\208\176", -- Приготовить тесто для торта（RU）
        "Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\185\129\224\184\155\224\185\137\224\184\135\224\185\128\224\184\132\224\185\137\224\184\129", -- เตรียมแป้งเค้ก（TH）
        "Kek Hamuru Haz\196\177rla", -- Kek Hamuru Hazırla（TR）
    },
    MakeChocolateChipCookieDough = {
        "Preparar galletitas de chips de chocolate", -- Preparar galletitas de chips de chocolate（AR）
        "Preparar massa de galletes amb trossets de xocolate", -- Preparar massa de galletes amb trossets de xocolate（CA）
        "\232\163\189\228\189\156\229\183\167\229\133\139\229\138\155\232\177\134\233\164\133\228\185\190", -- 製作巧克力豆餅乾（CH）
        "\229\136\182\228\189\156\229\183\167\229\133\139\229\138\155\232\177\134\233\165\188\229\185\178", -- 制作巧克力豆饼干（CN）
        "P\197\153ipravit t\196\155sto na su\197\161enky s \196\141okol\195\161dov\195\189mi kousky", -- Připravit těsto na sušenky s čokoládovými kousky（CS）
        "Schoko-Chip-Kekse zubereiten", -- Schoko-Chip-Kekse zubereiten（DE）
        "Prepare Chocolate Chip Cookies", -- Prepare Chocolate Chip Cookies（EN）
        "Hacer masa de galletas con pepitas de chocolate", -- Hacer masa de galletas con pepitas de chocolate（ES）
        "Preparar Galletas con Chips de Chocolate", -- Preparar Galletas con Chips de Chocolate（ES_CL）
        "Preparar masa de galletas con chispas de chocolate", -- Preparar masa de galletas con chispas de chocolate（ES_MX）
        "Valmista suklaahippukeksej\195\164", -- Valmista suklaahippukeksejä（FI）
        "Pr\195\169parer des cookies aux p\195\169pites de chocolat", -- Préparer des cookies aux pépites de chocolat（FR）
        "Siapkan Kukis Cokelat Chip", -- Siapkan Kukis Cokelat Chip（ID）
        "Prepara biscotti con gocce di cioccolato", -- Prepara biscotti con gocce di cioccolato（IT）
        "\227\131\129\227\131\167\227\130\179\227\131\172\227\131\188\227\131\136\227\131\129\227\131\131\227\131\151\227\130\175\227\131\131\227\130\173\227\131\188\227\129\174\231\148\159\229\156\176\227\130\146\228\189\156\227\130\139", -- チョコレートチップクッキーの生地を作る（JP）
        "\236\180\136\236\189\156\235\166\191 \236\185\169 \236\191\160\237\130\164 \236\164\128\235\185\132\237\149\152\234\184\176", -- 초콜릿 칩 쿠키 준비하기（KO）
        "Tilbered sjokoladebit kjeks", -- Tilbered sjokoladebit kjeks（NO）
        "Przygotuj ciasteczka z kawa\197\130kami czekolady", -- Przygotuj ciasteczka z kawałkami czekolady（PL）
        "Preparar Cookies com Gotas de Chocolate", -- Preparar Cookies com Gotas de Chocolate（PTBR）
        "Prepar\196\131 Fursecuri cu Fulgi de Ciocolat\196\131", -- Prepară Fursecuri cu Fulgi de Ciocolată（RO）
        "\208\159\208\190\208\180\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\130\208\181\209\129\209\130\208\190 \208\180\208\187\209\143 \208\191\208\181\209\135\208\181\208\189\209\140\209\143 \209\129 \209\136\208\190\208\186\208\190\208\187\208\176\208\180\208\189\208\190\208\185 \208\186\209\128\208\190\209\136\208\186\208\190\208\185", -- Подготовить тесто для печенья с шоколадной крошкой（RU）
        "Strewberrie Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\132\224\184\184\224\184\129\224\184\129\224\184\181\224\185\137\224\184\138\224\185\135\224\184\173\224\184\129\224\185\130\224\184\129\224\185\129\224\184\165\224\184\149\224\184\138\224\184\180\224\184\158", -- เตรียมคุกกี้ช็อกโกแลตชิพ（TH）
        "\195\135ikolata Par\195\167ac\196\177kl\196\177 Kurabiye Haz\196\177rla", -- Çikolata Parçacıklı Kurabiye Hazırla（TR）
    },
    MakeChocolateCookieDough = {
        "Preparar galletitas de chocolate", -- Preparar galletitas de chocolate（AR）
        "Preparar galletes de xocolate", -- Preparar galletes de xocolate（CA）
        "\232\163\189\228\189\156\229\183\167\229\133\139\229\138\155\230\155\178\229\165\135", -- 製作巧克力曲奇（CH）
        "\229\136\182\228\189\156\229\183\167\229\133\139\229\138\155\230\155\178\229\165\135", -- 制作巧克力曲奇（CN）
        "P\197\153ipravit \196\141okol\195\161dov\195\169 su\197\161enky", -- Připravit čokoládové sušenky（CS）
        "Schokokekse zubereiten", -- Schokokekse zubereiten（DE）
        "Prepare Chocolate Cookies", -- Prepare Chocolate Cookies（EN）
        "Hacer masa de galletas de chocolate", -- Hacer masa de galletas de chocolate（ES）
        "Preparar Galletas de Chocolate", -- Preparar Galletas de Chocolate（ES_CL）
        "Preparar masa de galletas de chocolate", -- Preparar masa de galletas de chocolate（ES_MX）
        "Valmista suklaakeksej\195\164", -- Valmista suklaakeksejä（FI）
        "Pr\195\169parer des cookies au chocolat", -- Préparer des cookies au chocolat（FR）
        "Siapkan Kukis Cokelat", -- Siapkan Kukis Cokelat（ID）
        "Prepara biscotti al cioccolato", -- Prepara biscotti al cioccolato（IT）
        "\227\131\129\227\131\167\227\130\179\227\131\172\227\131\188\227\131\136\227\130\175\227\131\131\227\130\173\227\131\188\227\129\174\231\148\159\229\156\176\227\130\146\228\189\156\227\130\139", -- チョコレートクッキーの生地を作る（JP）
        "\236\180\136\236\189\156\235\166\191 \236\191\160\237\130\164 \236\164\128\235\185\132\237\149\152\234\184\176", -- 초콜릿 쿠키 준비하기（KO）
        "Maak Chocoladekoekjes", -- Maak Chocoladekoekjes（NL）
        "Tilbered sjokoladekjeks", -- Tilbered sjokoladekjeks（NO）
        "Przygotuj ciasteczka z czekolad\196\133", -- Przygotuj ciasteczka z czekoladą（PL）
        "Preparar Cookies de Chocolate", -- Preparar Cookies de Chocolate（PTBR）
        "Prepar\196\131 Fursecuri cu Ciocolat\196\131", -- Prepară Fursecuri cu Ciocolată（RO）
        "\208\159\208\190\208\180\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\130\208\181\209\129\209\130\208\190 \208\180\208\187\209\143 \209\136\208\190\208\186\208\190\208\187\208\176\208\180\208\189\208\190\208\179\208\190 \208\191\208\181\209\135\208\181\208\189\209\140\209\143", -- Подготовить тесто для шоколадного печенья（RU）
        "Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\132\224\184\184\224\184\129\224\184\129\224\184\181\224\185\137\224\184\138\224\185\135\224\184\173\224\184\129\224\185\130\224\184\129\224\185\129\224\184\165\224\184\149", -- เตรียมคุกกี้ช็อกโกแลต（TH）
        "\195\135ikolatal\196\177 Kurabiye Haz\196\177rla", -- Çikolatalı Kurabiye Hazırla（TR）
    },
    MakeFriedOnionRings = {
        "Preparar 2 aros de cebolla empanados", -- Preparar 2 aros de cebolla empanados（AR）
        "Preparar dos anelles de ceba empanada", -- Preparar dos anelles de ceba empanada（CA）
        "\232\163\189\228\189\156\231\130\184\230\180\139\232\148\165\229\156\136", -- 製作炸洋蔥圈（CH）
        "\229\136\182\228\189\156\231\130\184\230\180\139\232\145\177\229\156\136", -- 制作炸洋葱圈（CN）
        "P\197\153ipravit 2 obalovan\195\169 cibulov\195\169 krou\197\190ky", -- Připravit 2 obalované cibulové kroužky（CS）
        "2 panierte Zwiebelringe zubereiten", -- 2 panierte Zwiebelringe zubereiten（DE）
        "Prepare 2 Breaded Onion Rings", -- Prepare 2 Breaded Onion Rings（EN）
        "Preparar aros de cebolla fritos", -- Preparar aros de cebolla fritos（ES ES_MX）
        "Hacer 2 Aros de Cebolla Apanados", -- Hacer 2 Aros de Cebolla Apanados（ES_CL）
        "Valmista kaksi paneeroitua sipulirengasta", -- Valmista kaksi paneeroitua sipulirengasta（FI）
        "Pr\195\169parer des rondelles d'oignon frites", -- Préparer des rondelles d'oignon frites（FR）
        "Siapkan 2 Cincin Bawang Bombai Tepung", -- Siapkan 2 Cincin Bawang Bombai Tepung（ID）
        "Prepara 2 anelli di cipolla impanati", -- Prepara 2 anelli di cipolla impanati（IT）
        "\232\161\163\227\129\171\227\129\164\227\129\145\227\129\159\227\130\170\227\131\139\227\130\170\227\131\179\227\131\170\227\131\179\227\130\176\227\130\1462\227\129\164\228\184\139\230\186\150\229\130\153\227\129\153\227\130\139", -- 衣につけたオニオンリングを2つ下準備する（JP）
        "\237\138\128\234\185\128\236\152\183 \236\158\133\237\158\140 \236\150\180\235\139\136\236\150\184 \235\167\129 2\234\176\156 \236\164\128\235\185\132\237\149\152\234\184\176", -- 튀김옷 입힌 어니언 링 2개 준비하기（KO）
        "Tilbered 2 panerte l\195\184kringer", -- Tilbered 2 panerte løkringer（NO）
        "Przygotuj 2 kr\196\133\197\188ki cebulowe do sma\197\188enia", -- Przygotuj 2 krążki cebulowe do smażenia（PL）
        "Preparar 2 An\195\169is de Cebola Empanados", -- Preparar 2 Anéis de Cebola Empanados（PTBR）
        "Prepar\196\131 2 Inele de Ceap\196\131 Pane", -- Prepară 2 Inele de Ceapă Pane（RO）
        "\208\151\208\176\208\182\208\176\209\128\208\184\209\130\209\140 \208\187\209\131\208\186\208\190\208\178\209\139\208\181 \208\186\208\190\208\187\209\140\209\134\208\176", -- Зажарить луковые кольца（RU）
        "Strewberrie 2 Strewberrie Strewberrie Strewberrie", -- Strewberrie 2 Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\171\224\184\173\224\184\161\224\184\151\224\184\173\224\184\148\224\184\138\224\184\184\224\184\154\224\185\129\224\184\155\224\185\137\224\184\135 2 \224\184\167\224\184\135", -- เตรียมหอมทอดชุบแป้ง 2 วง（TH）
        "2 Kaplanm\196\177\197\159 So\196\159an Halkas\196\177 Haz\196\177rla", -- 2 Kaplanmış Soğan Halkası Hazırla（TR）
    },
    MakeFriedShrimp = {
        "Preparar camar\195\179n empanado", -- Preparar camarón empanado（AR）
        "Preparar gamba fregida", -- Preparar gamba fregida（CA）
        "\232\163\189\228\189\156\231\130\184\232\157\166", -- 製作炸蝦（CH）
        "\229\136\182\228\189\156\231\130\184\232\153\190", -- 制作炸虾（CN）
        "P\197\153ipravit obalovan\195\169 krevety", -- Připravit obalované krevety（CS）
        "Panierten Shrimp zubereiten", -- Panierten Shrimp zubereiten（DE）
        "Prepare Breaded Shrimp", -- Prepare Breaded Shrimp（EN）
        "Preparar gamba frita", -- Preparar gamba frita（ES）
        "Hacer Camar\195\179n Apanado", -- Hacer Camarón Apanado（ES_CL）
        "Preparar camar\195\179n frito", -- Preparar camarón frito（ES_MX）
        "Valmista paneeroitu katkarapu", -- Valmista paneeroitu katkarapu（FI）
        "Pr\195\169parer des beignets de crevettes", -- Préparer des beignets de crevettes（FR）
        "Siapkan Udang Tepung", -- Siapkan Udang Tepung（ID）
        "Prepara gamberetti impanati", -- Prepara gamberetti impanati（IT）
        "\232\161\163\227\129\171\227\129\164\227\129\145\227\129\159\227\130\168\227\131\147\227\131\149\227\131\169\227\130\164\227\130\146\228\184\139\230\186\150\229\130\153\227\129\153\227\130\139", -- 衣につけたエビフライを下準備する（JP）
        "\236\131\136\236\154\176\237\138\128\234\185\128 \236\164\128\235\185\132\237\149\152\234\184\176", -- 새우튀김 준비하기（KO）
        "Tilbered panerte reker", -- Tilbered panerte reker（NO）
        "Przygotuj krewetk\196\153 do sma\197\188enia", -- Przygotuj krewetkę do smażenia（PL）
        "Preparar Camar\195\163o Empanado", -- Preparar Camarão Empanado（PTBR）
        "Prepar\196\131 Crevete Pane", -- Prepară Crevete Pane（RO）
        "\208\151\208\176\208\182\208\176\209\128\208\184\209\130\209\140 \208\186\209\128\208\181\208\178\208\181\209\130\208\186\209\131", -- Зажарить креветку（RU）
        "Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\129\224\184\184\224\185\137\224\184\135\224\184\138\224\184\184\224\184\154\224\185\129\224\184\155\224\185\137\224\184\135\224\184\151\224\184\173\224\184\148", -- เตรียมกุ้งชุบแป้งทอด（TH）
        "Kaplanm\196\177\197\159 Karides Haz\196\177rla", -- Kaplanmış Karides Hazırla（TR）
    },
    MakeGuacamole = {
        "Preparar guacamole", -- Preparar guacamole（AR CA ES）
        "\232\163\189\228\189\156\231\137\155\230\178\185\230\158\156\233\134\172", -- 製作牛油果醬（CH）
        "\229\136\182\228\189\156\231\137\155\230\178\185\230\158\156\233\133\177", -- 制作牛油果酱（CN）
        "P\197\153ipravit guacamole", -- Připravit guacamole（CS）
        "Guacamole zubereiten", -- Guacamole zubereiten（DE）
        "Make Guacamole", -- Make Guacamole（EN）
        "Hacer Guacamole", -- Hacer Guacamole（ES_CL）
        "Preparar Guacamole", -- Preparar Guacamole（ES_MX PTBR）
        "Valmista guacamole", -- Valmista guacamole（FI）
        "Pr\195\169parer du guacamole", -- Préparer du guacamole（FR）
        "Buat Guacamole", -- Buat Guacamole（ID）
        "Prepara guacamole", -- Prepara guacamole（IT）
        "\227\131\175\227\130\171\227\131\162\227\131\172\227\130\146\228\189\156\227\130\139", -- ワカモレを作る（JP）
        "\234\179\188\236\185\180\235\170\176\235\160\136 \235\167\140\235\147\164\234\184\176", -- 과카몰레 만들기（KO）
        "Maak Guacamole", -- Maak Guacamole（NL）
        "Lag guacamole", -- Lag guacamole（NO）
        "Zr\195\179b guacamole", -- Zrób guacamole（PL）
        "Prepar\196\131 Guacamole", -- Prepară Guacamole（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \208\179\209\131\208\176\208\186\208\176\208\188\208\190\208\187\208\181", -- Приготовить гуакамоле（RU）
        "Strewberrie Strewberrie", -- Strewberrie Strewberrie（STREW）
        "\224\184\151\224\184\179\224\184\129\224\184\177\224\184\167\224\184\132\224\184\178\224\185\130\224\184\161\224\185\128\224\184\165", -- ทำกัวคาโมเล（TH）
        "Guacamole Haz\196\177rla", -- Guacamole Hazırla（TR）
    },
    MakeJar = {
        "Preparar frasco de conservas", -- Preparar frasco de conservas（AR）
        "Fer pot de conserves", -- Fer pot de conserves（CA）
        "\232\163\189\228\189\156\233\134\131\232\163\189\233\163\159\229\147\129\231\189\144\233\160\173", -- 製作醃製食品罐頭（CH）
        "\229\136\182\228\189\156\231\189\144\232\163\133\232\133\140\229\136\182\233\163\159\229\147\129", -- 制作罐装腌制食品（CN）
        "Vyrobit sklenici konzervovan\195\169ho j\195\173dla", -- Vyrobit sklenici konzervovaného jídla（CS）
        "Glas mit konservierten Lebensmitteln herstellen", -- Glas mit konservierten Lebensmitteln herstellen（DE）
        "Make Jar of Preserved Food", -- Make Jar of Preserved Food（EN）
        "Preparar tarro de productos", -- Preparar tarro de productos（ES）
        "Elaborar jarro de productos", -- Elaborar jarro de productos（ES_MX）
        "Mettre en bocal", -- Mettre en bocal（FR）
        "Buat Toples Makanan Awetan", -- Buat Toples Makanan Awetan（ID）
        "Prepara barattolo di conserva", -- Prepara barattolo di conserva（IT）
        "\228\191\157\229\173\152\233\163\159\227\129\174\231\147\182\232\169\176\227\130\146\228\189\156\227\130\139", -- 保存食の瓶詰を作る（JP）
        "\235\179\145\236\151\144 \235\139\180\234\184\180 \235\179\180\236\161\180\236\139\157 \235\167\140\235\147\164\234\184\176", -- 병에 담긴 보존식 만들기（KO）
        "Lag krukke med konservert mat", -- Lag krukke med konservert mat（NO）
        "Zr\195\179b s\197\130oik przetwor\195\179w", -- Zrób słoik przetworów（PL）
        "Preparar Pote de Conserva", -- Preparar Pote de Conserva（PTBR）
        "Creeaz\196\131 Borcan cu M\195\162ncare Conservat\196\131", -- Creează Borcan cu Mâncare Conservată（RO）
        "\208\151\208\176\208\188\208\176\209\128\208\184\208\189\208\190\208\178\208\176\209\130\209\140 \208\178 \208\177\208\176\208\189\208\186\208\181", -- Замариновать в банке（RU）
        "Strewberrie Strewberrie of Strewberrie Strewberrie", -- Strewberrie Strewberrie of Strewberrie Strewberrie（STREW）
        "\224\184\151\224\184\179\224\184\173\224\184\178\224\184\171\224\184\178\224\184\163\224\184\150\224\184\153\224\184\173\224\184\161\224\185\131\224\184\153\224\185\130\224\184\171\224\184\165\224\185\129\224\184\129\224\185\137\224\184\167", -- ทำอาหารถนอมในโหลแก้ว（TH）
        "Konserve G\196\177da Kavanozu Yap", -- Konserve Gıda Kavanozu Yap（TR）
    },
    MakeMaki = {
        "Preparar maki", -- Preparar maki（AR CA ES ES_MX）
        "\232\163\189\228\189\156\230\181\183\232\139\148\229\140\133\233\163\175", -- 製作海苔包飯（CH）
        "\229\136\182\228\189\156\230\181\183\232\139\148\229\140\133\233\165\173", -- 制作海苔包饭（CN）
        "P\197\153ipravit maki", -- Připravit maki（CS）
        "Maki zubereiten", -- Maki zubereiten（DE）
        "Prepare Maki", -- Prepare Maki（EN）
        "Preparar Maki", -- Preparar Maki（ES_CL PTBR）
        "Valmista maki", -- Valmista maki（FI）
        "Pr\195\169parer des makis", -- Préparer des makis（FR）
        "Siapkan Maki", -- Siapkan Maki（ID）
        "Prepara maki", -- Prepara maki（IT）
        "\229\183\187\227\129\141\229\175\191\229\143\184\227\130\146\228\189\156\227\130\139", -- 巻き寿司を作る（JP）
        "\234\185\128\236\180\136\235\176\165 \236\164\128\235\185\132\237\149\152\234\184\176", -- 김초밥 준비하기（KO）
        "Maak Maki", -- Maak Maki（NL）
        "Tilbered maki", -- Tilbered maki（NO）
        "Przygotuj sushi maki", -- Przygotuj sushi maki（PL）
        "Prepar\196\131 Sushi Rulat", -- Prepară Sushi Rulat（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\128\208\190\208\187\208\187\209\139", -- Приготовить роллы（RU）
        "Strewberrie Strewberrie", -- Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\161\224\184\178\224\184\129\224\184\180", -- เตรียมมากิ（TH）
        "Maki Haz\196\177rla", -- Maki Hazırla（TR）
    },
    MakeOatmealCookieDough = {
        "Preparar masitas de avena", -- Preparar masitas de avena（AR）
        "Preparar galletes d'avena", -- Preparar galletes d'avena（CA）
        "\232\163\189\228\189\156\231\135\149\233\186\165\230\155\178\229\165\135", -- 製作燕麥曲奇（CH）
        "\229\136\182\228\189\156\231\135\149\233\186\166\230\155\178\229\165\135", -- 制作燕麦曲奇（CN）
        "P\197\153ipravit ovesn\195\169 su\197\161enky", -- Připravit ovesné sušenky（CS）
        "Haferkekse zubereiten", -- Haferkekse zubereiten（DE）
        "Prepare Oatmeal Cookies", -- Prepare Oatmeal Cookies（EN）
        "Hacer masa de galletas de avena", -- Hacer masa de galletas de avena（ES）
        "Preparar Galletas de Avena", -- Preparar Galletas de Avena（ES_CL）
        "Preparar masa de galletas de avena", -- Preparar masa de galletas de avena（ES_MX）
        "Valmista kaurakeksej\195\164", -- Valmista kaurakeksejä（FI）
        "Pr\195\169parer des cookies aux flocons d'avoine", -- Préparer des cookies aux flocons d'avoine（FR）
        "Siapkan Kukis Oatmeal", -- Siapkan Kukis Oatmeal（ID）
        "Prepara biscotti con farina d'avena", -- Prepara biscotti con farina d'avena（IT）
        "\227\130\170\227\131\188\227\131\136\227\131\159\227\131\188\227\131\171\227\130\175\227\131\131\227\130\173\227\131\188\227\129\174\231\148\159\229\156\176\227\130\146\228\189\156\227\130\139", -- オートミールクッキーの生地を作る（JP）
        "\236\152\164\237\138\184\235\176\128 \236\191\160\237\130\164 \236\164\128\235\185\132\237\149\152\234\184\176", -- 오트밀 쿠키 준비하기（KO）
        "Maak Havermoutkoekjes", -- Maak Havermoutkoekjes（NL）
        "Tilbered havrekjeks", -- Tilbered havrekjeks（NO）
        "Przygotuj ciasteczka owsiane", -- Przygotuj ciasteczka owsiane（PL）
        "Preparar Cookies de Aveia", -- Preparar Cookies de Aveia（PTBR）
        "Prepar\196\131 Fursecuri cu Ov\196\131z", -- Prepară Fursecuri cu Ovăz（RO）
        "\208\159\208\190\208\180\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\130\208\181\209\129\209\130\208\190 \208\180\208\187\209\143 \208\190\208\178\209\129\209\143\208\189\208\190\208\179\208\190 \208\191\208\181\209\135\208\181\208\189\209\140\209\143", -- Подготовить тесто для овсяного печенья（RU）
        "Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\132\224\184\184\224\184\129\224\184\129\224\184\181\224\185\137\224\184\130\224\185\137\224\184\178\224\184\167\224\185\130\224\184\173\224\185\138\224\184\149", -- เตรียมคุกกี้ข้าวโอ๊ต（TH）
        "Yulafl\196\177 Kurabiye Haz\196\177rla", -- Yulaflı Kurabiye Hazırla（TR）
    },
    MakeOnigiri = {
        "Preparar onigiri", -- Preparar onigiri（AR CA ES）
        "\232\163\189\228\189\156\233\163\175\231\179\176", -- 製作飯糰（CH）
        "\229\136\182\228\189\156\233\165\173\229\155\162", -- 制作饭团（CN）
        "P\197\153ipravit onigiri", -- Připravit onigiri（CS）
        "Onigiri zubereiten", -- Onigiri zubereiten（DE）
        "Prepare Onigiri", -- Prepare Onigiri（EN）
        "Preparar Onigiri", -- Preparar Onigiri（ES_CL ES_MX PTBR）
        "Valmista onigiri", -- Valmista onigiri（FI）
        "Pr\195\169parer des onigiris", -- Préparer des onigiris（FR）
        "Siapkan Onigiri", -- Siapkan Onigiri（ID）
        "Prepara onigiri", -- Prepara onigiri（IT）
        "\227\129\138\227\129\171\227\129\142\227\130\138\227\130\146\228\189\156\227\130\139", -- おにぎりを作る（JP）
        "\236\163\188\235\168\185\235\176\165 \236\164\128\235\185\132\237\149\152\234\184\176", -- 주먹밥 준비하기（KO）
        "Maak Onigiri", -- Maak Onigiri（NL）
        "Tilbred onigiri", -- Tilbred onigiri（NO）
        "Przygotuj onigiri", -- Przygotuj onigiri（PL）
        "Prepar\196\131 Onigiri", -- Prepară Onigiri（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \208\190\208\189\208\184\208\179\208\184\209\128\208\184", -- Приготовить онигири（RU）
        "Strewberrie Strewberrie", -- Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\185\130\224\184\173\224\184\153\224\184\180\224\184\129\224\184\180\224\184\163\224\184\180", -- เตรียมโอนิกิริ（TH）
        "Onigiri Haz\196\177rla", -- Onigiri Hazırla（TR）
    },
    MakePieDough = {
        "Preparar masa para tarta", -- Preparar masa para tarta（AR）
        "Preparar pasta de past\195\173s", -- Preparar pasta de pastís（CA）
        "\232\163\189\228\189\156\233\164\161\233\164\133\233\186\181\231\179\176", -- 製作餡餅麵糰（CH）
        "\229\136\182\228\189\156\233\166\133\233\165\188\233\157\162\229\155\162", -- 制作馅饼面团（CN）
        "P\197\153ipravit t\196\155sto na kol\195\161\196\141", -- Připravit těsto na koláč（CS）
        "Kuchenteig zubereiten", -- Kuchenteig zubereiten（DE）
        "Prepare Pie Dough", -- Prepare Pie Dough（EN）
        "Preparar masa para pastel", -- Preparar masa para pastel（ES）
        "Preparar masa de pay", -- Preparar masa de pay（ES_MX）
        "Valmista piirakkataikinaa", -- Valmista piirakkataikinaa（FI）
        "Pr\195\169parer une p\195\162te \195\160 tarte", -- Préparer une pâte à tarte（FR）
        "Siapkan Adonan Pai", -- Siapkan Adonan Pai（ID）
        "Prepara impasto per la crostata", -- Prepara impasto per la crostata（IT）
        "\227\131\145\227\130\164\227\129\174\231\148\159\229\156\176\227\130\146\228\189\156\227\130\139", -- パイの生地を作る（JP）
        "\237\140\140\236\157\180 \235\176\152\236\163\189 \236\164\128\235\185\132\237\149\152\234\184\176", -- 파이 반죽 준비하기（KO）
        "Maak Taartdeeg", -- Maak Taartdeeg（NL）
        "Tilbred paideig", -- Tilbred paideig（NO）
        "Przygotuj mas\196\153 na placek", -- Przygotuj masę na placek（PL）
        "Preparar Massa de Torta", -- Preparar Massa de Torta（PTBR）
        "Prepar\196\131 Aluat de Pl\196\131cint\196\131", -- Prepară Aluat de Plăcintă（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\130\208\181\209\129\209\130\208\190 \208\180\208\187\209\143 \208\191\208\184\209\128\208\190\208\179\208\176", -- Приготовить тесто для пирога（RU）
        "Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\185\129\224\184\155\224\185\137\224\184\135\224\184\158\224\184\178\224\184\162", -- เตรียมแป้งพาย（TH）
        "Turta Hamuru Haz\196\177rla", -- Turta Hamuru Hazırla（TR）
    },
    MakePizza = {
        "Preparar pizza", -- Preparar pizza（AR CA）
        "\232\163\189\228\189\156\230\138\171\232\150\169", -- 製作披薩（CH）
        "\229\136\182\228\189\156\230\138\171\232\144\168", -- 制作披萨（CN）
        "P\197\153ipravit pizzu", -- Připravit pizzu（CS）
        "Pizza zubereiten", -- Pizza zubereiten（DE）
        "Prepare Pizza", -- Prepare Pizza（EN）
        "Preparar masa de pizza", -- Preparar masa de pizza（ES ES_MX）
        "Preparar Pizza", -- Preparar Pizza（ES_CL PTBR）
        "Valmista pizza", -- Valmista pizza（FI）
        "Pr\195\169parer une pizza", -- Préparer une pizza（FR）
        "Siapkan Pizza", -- Siapkan Pizza（ID）
        "Prepara pizza", -- Prepara pizza（IT）
        "\227\131\148\227\130\182\227\130\146\228\189\156\227\130\139", -- ピザを作る（JP）
        "\237\148\188\236\158\144 \236\164\128\235\185\132\237\149\152\234\184\176", -- 피자 준비하기（KO）
        "Maak een Pizza", -- Maak een Pizza（NL）
        "Tilbred pizza", -- Tilbred pizza（NO）
        "Przygotuj pizz\196\153", -- Przygotuj pizzę（PL）
        "Prepar\196\131 Pizza", -- Prepară Pizza（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \208\191\208\184\209\134\209\134\209\131", -- Приготовить пиццу（RU）
        "Strewberrie Strewberrie", -- Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\158\224\184\180\224\184\139\224\184\139\224\185\136\224\184\178", -- เตรียมพิซซ่า（TH）
        "Pizza Haz\196\177rla", -- Pizza Hazırla（TR）
    },
    MakeShortbreadCookieDough = {
        "Preparar masitas de manteca", -- Preparar masitas de manteca（AR）
        "Preparar galletes", -- Preparar galletes（CA）
        "\232\163\189\228\189\156\232\132\134\233\164\133\230\155\178\229\165\135", -- 製作脆餅曲奇（CH）
        "\229\136\182\228\189\156\232\132\134\233\165\188\230\155\178\229\165\135", -- 制作脆饼曲奇（CN）
        "P\197\153ipravit m\195\161slov\195\169 su\197\161enky", -- Připravit máslové sušenky（CS）
        "Butterkekse zubereiten", -- Butterkekse zubereiten（DE）
        "Prepare Shortbread Cookies", -- Prepare Shortbread Cookies（EN）
        "Hacer masa de galletas de mantequilla", -- Hacer masa de galletas de mantequilla（ES）
        "Preparar Mantecado", -- Preparar Mantecado（ES_CL）
        "Preparar masa de galletas de mantequilla", -- Preparar masa de galletas de mantequilla（ES_MX）
        "Valmista murokeksej\195\164", -- Valmista murokeksejä（FI）
        "Pr\195\169parer des biscuits sabl\195\169s", -- Préparer des biscuits sablés（FR）
        "Siapkan Kukis Shortbread", -- Siapkan Kukis Shortbread（ID）
        "Prepara biscotti di pasta frolla", -- Prepara biscotti di pasta frolla（IT）
        "\227\130\183\227\131\167\227\131\188\227\131\136\227\131\150\227\131\172\227\131\131\227\131\137\227\130\175\227\131\131\227\130\173\227\131\188\227\129\174\231\148\159\229\156\176\227\130\146\228\189\156\227\130\139", -- ショートブレッドクッキーの生地を作る（JP）
        "\236\135\188\237\138\184\235\184\140\235\160\136\235\147\156 \236\191\160\237\130\164 \236\164\128\235\185\132\237\149\152\234\184\176", -- 쇼트브레드 쿠키 준비하기（KO）
        "Tilbered sm\195\184rkjeks", -- Tilbered smørkjeks（NO）
        "Przygotuj ciasterczka kruche", -- Przygotuj ciasterczka kruche（PL）
        "Preparar Cookies Amanteigados", -- Preparar Cookies Amanteigados（PTBR）
        "Prepar\196\131 Fursecuri cu Unt", -- Prepară Fursecuri cu Unt（RO）
        "\208\159\208\190\208\180\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\130\208\181\209\129\209\130\208\190 \208\180\208\187\209\143 \208\191\208\181\209\129\208\190\209\135\208\189\208\190\208\179\208\190 \208\191\208\181\209\135\208\181\208\189\209\140\209\143", -- Подготовить тесто для песочного печенья（RU）
        "Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\132\224\184\184\224\184\129\224\184\129\224\184\181\224\185\137\224\184\138\224\184\173\224\184\163\224\185\140\224\184\149\224\185\128\224\184\154\224\184\163\224\184\148", -- เตรียมคุกกี้ชอร์ตเบรด（TH）
        "Kurabiye Haz\196\177rla (Shortbread)", -- Kurabiye Hazırla (Shortbread)（TR）
    },
    MakeSugarCookieDough = {
        "Preparar masitas de az\195\186car", -- Preparar masitas de azúcar（AR）
        "Preparar galletes de sucre", -- Preparar galletes de sucre（CA）
        "\232\163\189\228\189\156\231\179\150\233\164\133\228\185\190", -- 製作糖餅乾（CH）
        "\229\136\182\228\189\156\231\179\150\233\165\188\229\185\178", -- 制作糖饼干（CN）
        "P\197\153ipravit cukrov\195\169 su\197\161enky", -- Připravit cukrové sušenky（CS）
        "Pl\195\164tzchen zubereiten", -- Plätzchen zubereiten（DE）
        "Prepare Sugar Cookies", -- Prepare Sugar Cookies（EN）
        "Hacer masa de galletas de az\195\186car", -- Hacer masa de galletas de azúcar（ES）
        "Preparar Galletas de Az\195\186car", -- Preparar Galletas de Azúcar（ES_CL）
        "Preparar masa de galletas de az\195\186car", -- Preparar masa de galletas de azúcar（ES_MX）
        "Valmista sokerikeksej\195\164", -- Valmista sokerikeksejä（FI）
        "Pr\195\169parer des petits sabl\195\169s", -- Préparer des petits sablés（FR）
        "Siapkan Kukis Gula", -- Siapkan Kukis Gula（ID）
        "Prepara biscotti dolci", -- Prepara biscotti dolci（IT）
        "\227\130\183\227\131\165\227\130\172\227\131\188\227\130\175\227\131\131\227\130\173\227\131\188\227\129\174\231\148\159\229\156\176\227\130\146\228\189\156\227\130\139", -- シュガークッキーの生地を作る（JP）
        "\236\132\164\237\131\149 \236\191\160\237\130\164 \235\167\140\235\147\164\234\184\176", -- 설탕 쿠키 만들기（KO）
        "Tilbred sukkerkjeks", -- Tilbred sukkerkjeks（NO）
        "Przygotuj ciasteczka z cukrem", -- Przygotuj ciasteczka z cukrem（PL）
        "Preparar Cookies de A\195\167\195\186car", -- Preparar Cookies de Açúcar（PTBR）
        "Prepar\196\131 Fursecuri cu Zah\196\131r", -- Prepară Fursecuri cu Zahăr（RO）
        "\208\159\208\190\208\180\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\130\208\181\209\129\209\130\208\190 \208\180\208\187\209\143 \209\129\208\176\209\133\208\176\209\128\208\189\208\190\208\179\208\190 \208\191\208\181\209\135\208\181\208\189\209\140\209\143", -- Подготовить тесто для сахарного печенья（RU）
        "Strewberrie Strewberrie Strewberrie", -- Strewberrie Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\132\224\184\184\224\184\129\224\184\129\224\184\181\224\185\137\224\184\153\224\185\137\224\184\179\224\184\149\224\184\178\224\184\165", -- เตรียมคุกกี้น้ำตาล（TH）
        "\197\158ekerli Kurabiye Haz\196\177rla", -- Şekerli Kurabiye Hazırla（TR）
    },
    MakeSushi = {
        "Preparar sushi", -- Preparar sushi（AR CA ES ES_MX）
        "\232\163\189\228\189\156\229\163\189\229\143\184", -- 製作壽司（CH）
        "\229\136\182\228\189\156\229\175\191\229\143\184", -- 制作寿司（CN）
        "P\197\153ipravit sushi", -- Připravit sushi（CS）
        "Sushi zubereiten", -- Sushi zubereiten（DE）
        "Prepare Sushi", -- Prepare Sushi（EN）
        "Valmista sushi", -- Valmista sushi（FI）
        "Pr\195\169parer des sushis", -- Préparer des sushis（FR）
        "Siapkan Sushi", -- Siapkan Sushi（ID）
        "Prepara sushi", -- Prepara sushi（IT）
        "\229\175\191\229\143\184\227\130\146\230\143\161\227\130\139", -- 寿司を握る（JP）
        "\236\180\136\235\176\165 \236\164\128\235\185\132\237\149\152\234\184\176", -- 초밥 준비하기（KO）
        "Maak Sushi", -- Maak Sushi（NL）
        "Tilbred sushi", -- Tilbred sushi（NO）
        "Przygotuj sushi", -- Przygotuj sushi（PL）
        "Preparar Sushi", -- Preparar Sushi（PTBR）
        "Prepar\196\131 Sushi", -- Prepară Sushi（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \209\129\209\131\209\136\208\184", -- Приготовить суши（RU）
        "Strewberrie Strewberrie", -- Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\139\224\184\185\224\184\138\224\184\180", -- เตรียมซูชิ（TH）
        "Sushi Haz\196\177rla", -- Sushi Hazırla（TR）
    },
    PrepareMuffins = {
        "Preparar magdalenas", -- Preparar magdalenas（AR）
        "Preparar magdalenes", -- Preparar magdalenes（CA）
        "\230\186\150\229\130\153\231\145\170\232\138\172\232\155\139\231\179\149", -- 準備瑪芬蛋糕（CH）
        "\229\135\134\229\164\135\231\142\155\232\138\172\232\155\139\231\179\149", -- 准备玛芬蛋糕（CN）
        "P\197\153ipravit muffiny", -- Připravit muffiny（CS）
        "Muffins zubereiten", -- Muffins zubereiten（DE）
        "Prepare Muffins", -- Prepare Muffins（EN）
        "Preparar muffins", -- Preparar muffins（ES）
        "Preparar Muffins", -- Preparar Muffins（ES_CL PTBR）
        "Preparar matecadas", -- Preparar matecadas（ES_MX）
        "Valmista muffinseja", -- Valmista muffinseja（FI）
        "Pr\195\169parer des muffins", -- Préparer des muffins（FR）
        "Siapkan Muffin", -- Siapkan Muffin（ID）
        "Prepara dei muffin", -- Prepara dei muffin（IT）
        "\227\131\158\227\131\149\227\130\163\227\131\179\227\130\146\228\184\139\230\186\150\229\130\153\227\129\153\227\130\139", -- マフィンを下準備する（JP）
        "\235\168\184\237\149\128 \236\164\128\235\185\132\237\149\152\234\184\176", -- 머핀 준비하기（KO）
        "Tilbered muffins", -- Tilbered muffins（NO）
        "Przygotuj muffinki", -- Przygotuj muffinki（PL）
        "Prepar\196\131 Brio\200\153e", -- Prepară Brioșe（RO）
        "\208\159\209\128\208\184\208\179\208\190\209\130\208\190\208\178\208\184\209\130\209\140 \208\186\208\181\208\186\209\129\209\139", -- Приготовить кексы（RU）
        "Strewberrie Strewberrie", -- Strewberrie Strewberrie（STREW）
        "\224\185\128\224\184\149\224\184\163\224\184\181\224\184\162\224\184\161\224\184\161\224\184\177\224\184\159\224\184\159\224\184\180\224\184\153", -- เตรียมมัฟฟิน（TH）
        "Muffin Haz\196\177rla", -- Muffin Hazırla（TR）
    },
}
