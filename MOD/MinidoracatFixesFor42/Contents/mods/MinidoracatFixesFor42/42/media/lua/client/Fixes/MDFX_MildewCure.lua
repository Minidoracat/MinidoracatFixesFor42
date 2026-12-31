--[[
MDFX_MildewCure — 用游標接著點的作物，真的治白粉病（玩家端＋單人）

【缺陷】（行號為 42.23.0 原版 client/Farming/ISUI/ISFarmingMenu.lua）
右鍵「治療作物」→「白粉病」之後可以用游標接著點下一株。選單治的第一株排的是治白粉病（:738），
游標點的那支排的卻是治蠅害（:729 的 "Flies"）。蠅害、蛞蝓、蚜蟲三支都沒寫錯。

【後果】
滑鼠從第二株起、手把從第一株起（手把沒有選單直接治的那一株），白粉病不會減，噴霧照樣一次少一份；
那株剛好有蠅害時，減的是蠅害。單人、多人都一樣：治哪種病由玩家端寫進動作、送給伺服器照做。

【本補丁】
只換原版 onMildewCureSquareSelected 這一個函式看到的 ISCurePlantAction（setfenv 只改這一個 closure 的
全域查找：BaseLib.java:152-180、KahluaThread.java:266）：它排「治蠅害」時改成「治白粉病」，其他參數原樣轉交。

【零行為差異】
走路、拿噴霧、動作時間、每次治多少、噴霧用掉多少都不變。函式本身沒有換掉，選單的 onMildewCure 也沒動
（MinidoracatSafehouseFor42 用它認選項）。別的 MOD 直接排的 ISCurePlantAction 不經過這裡。

【不遮蔽不認識的錯誤】
不包 pcall，原函式的錯誤照樣外洩。

【安裝機制】
檔案載入時裝一次（原版 client 檔先於所有 MOD 執行），marker 存那個函式，重複載入不再裝。只改原版自己的函式
（getFilenameOfClosure 指向原版 ISFarmingMenu.lua、路徑不含 /mods/）：被別的 MOD 換掉就不碰，印一行 NOT installed。

【退場條件】
官方把 :729 的 "Flies" 改成 "Mildew"。改了之後這支收到的就是 "Mildew"，原樣轉交，等於沒作用。
]]

local NAME = "MDFX_MildewCure"
local VANILLA_FILE = "/media/lua/client/farming/isui/isfarmingmenu.lua"

local menu = ISFarmingMenu
local onSquare = type(menu) == "table" and menu.onMildewCureSquareSelected
if onSquare and menu[NAME] == onSquare then return end

-- 先看型別：getFilenameOfClosure 收到 false 時，引擎在拋錯前就先印出錯誤，pcall 擋不掉（MethodArguments.java:85-100）
local ok, file
if type(onSquare) == "function" and type(getFilenameOfClosure) == "function" then ok, file = pcall(getFilenameOfClosure, onSquare) end
local path = ok and type(file) == "string" and string.lower((string.gsub(file, "\\", "/"))) or ""
if string.sub(path, -#VANILLA_FILE) ~= VANILLA_FILE or string.find(path, "/mods/", 1, true) then
    MDFX_Guard.warnOnce(NAME, NAME .. " NOT installed: ISFarmingMenu.onMildewCureSquareSelected is missing or replaced by another mod. See docs/fixes.md " .. NAME)
    return
end

local env = getfenv(onSquare)
setfenv(onSquare, setmetatable({ ISCurePlantAction = {
    new = function(_, character, item, uses, plant, maxTime, cure)
        return ISCurePlantAction:new(character, item, uses, plant, maxTime, cure == "Flies" and "Mildew" or cure)
    end,
} }, { __index = env, __newindex = env }))
menu[NAME] = onSquare
