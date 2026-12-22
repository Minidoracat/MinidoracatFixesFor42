[h1]Minidoracat Fixes for B42 42.23.0-0.31.1[/h1]
[i]2026-12-22[/i]

[b]English summary[/b]
[list]
[*] If the backup of your mod options is empty or damaged, a new one is now started automatically from your current settings. You don't need to do anything.
[*] Settings that are still readable in the damaged backup are used to bring back mods missing from your options file. The damaged file is kept as a separate copy.
[*] One damaged setting no longer stops the backup: only that setting is skipped, and the settings of your other mods are still backed up.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]MOD 設定的備份壞掉後會自己恢復[/b]：備份檔空白或損壞時，會用目前的設定重新開始備份，壞掉的那份另外存起來，不用手動處理。以前只要壞一行就整份停用、不再更新，下次設定被清空時救不回來。
[list]
[*] 壞備份裡還完好的設定照樣拿來補回。
[*] 某個 MOD 的一筆設定損壞時，只略過那一筆，其他 MOD 的設定照常備份。
[/list]
[/list]
