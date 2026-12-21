[h1]🔧 Minidoracat Fixes[/h1]
[h3]By Minidoracat[/h3]

[hr][/hr]

A collection of fixes for vanilla Build 42 bugs: vanilla bugs only, each fix retired once the game fixes it officially, no balance changes.

[h2]📦 Requirements[/h2]
[list]
[*] Supported version: Build 42.23.0+
[*] Singleplayer and multiplayer; in MP the server enables it. The reload, battery-charger, window and race car radio fixes run on the server and in each player's game, the death-sync fix only in multiplayer (on the server and in each player's game), the mod-settings fix only in each player's game (settings wiped by Apply in a main menu without this mod come back from a backup the next time you load in), the hen-house, vehicle-below-ground and shared car radio reception fixes only in each player's game in multiplayer, the join-errors, outside-the-basement and black-floor fixes in each player's game; all others run server-side only
[*] [b]Add/remove mid-save:[/b] safe to add; before removing it, read the guide: some trampled/harvested crops moved out of the save can no longer be handled with the farming menu
[/list]

[h2]🐛 Currently included[/h2]
[list]
[*] Some animal corpses can never be butchered
[*] Reloading does nothing with a non-firearm in hand and an ammo strap worn
[*] Revolvers and shotguns won't reload while wearing a shoulder holster, chest rig or ALICE belt (42.22)
[*] Server error when a petted animal just died or despawned
[*] Milking produces nothing
[*] Liquid vanishes when pouring into another container
[*] Server error when changing clothes or placing furniture and the item is already gone
[*] Vehicle doors only lock halfway
[*] The server keeps re-sending unchanged crop data near farmland
[*] The farming save grows too large, gets wiped, and crops stop growing
[*] With many crops (trampled ones included), the farming check every 10 in-game minutes stalls the game or server for a moment (about 40% shorter in our tests, not gone)
[*] Watering an animal the server no longer knows makes the server error nonstop and the action never ends
[*] Leashing, tying to a tree, loading into a trailer or hand-feeding an animal the server no longer knows makes the server error
[*] In multiplayer, the server keeps collecting eggs after the nest box is empty (errors and free Husbandry XP)
[*] Mod settings reset to defaults after a restart, or all vanish at once
[*] Multiplayer: kicked back to the main menu when walking, driving or teleporting away from a hen house
[*] Multiplayer: a burst of crop-related errors right after joining a server
[*] Multiplayer: a vehicle parked on or beside crops makes players' games keep telling the server the crops were trampled, slowing the server down (Server is too busy)
[*] Idle car battery chargers near a generator make the server and players recompute power use every frame, slowing things down
[*] Multiplayer: after being dragged down by zombies, the screen stays black, respawning doesn't work and the body is gone
[*] Multiplayer: your vehicle drops below the ground while driving: black screen, the car stays stuck underground after you get out, even after relogging
[*] Windows from the four new Build 42 sets can't be put back on a north or south wall after you pick them up
[*] After you place a worn bag or clothing item on the ground, it still shows on your character and its hotbar slots stay until you relog (in single player, until you reload your save)
[*] Large objects with missing pieces (for example a boulder that only half spawned) can't be destroyed with a sledgehammer
[*] In a house where the wall beside a staircase was knocked down, stepping onto the stairs from the side drops you outside the basement walls: no way back, even after relogging
[*] A recipe that uses up a bag still holding items (for example garbage bags when building a rain collector barrel, or ripping a sack with Rip Sack) makes the items inside disappear
[*] On multiplayer servers with very long days (12 hours or longer, real-time days included), everyone sleeping at once gets woken by cold within minutes: hypothermia shows up even indoors at a normal temperature, and nobody sleeps the night through
[*] In multiplayer, if your game freezes for a few seconds while you hop over the railing at the top of a sheet rope, you take fall damage once you are on the platform; a freeze of 7 seconds or more kills you outright
[*] Pitch-black floors in some vanilla basements and parts of some maps (42.22; drawn with a similar existing texture instead)
[*] Vanilla race cars 12, 34 and 58: a radio error on load, and no front-seat radio controls after a full repair or a multiplayer radio installation; in singleplayer, a newly installed radio misses broadcasts until the car reloads
[*] In multiplayer, you may miss the first broadcast when someone else in your vehicle turns on the radio
[*] Stronger server-side validation: in multiplayer only admins can use the health cheat (an admin feature)
[*] Stronger server-side validation: in multiplayer, sledgehammer destruction follows the vanilla rules (accounts with build cheat permission are exempt)
[*] Stronger server-side validation: in multiplayer, Take Engine Parts and Repair Engine are checked against the conditions of the vanilla mechanics menu
[*] Stronger server-side validation: in multiplayer, installing and uninstalling vehicle parts, adding and siphoning fuel, refueling from a gas pump, inflating and deflating tires, hotwiring, removing burnt vehicles, repairing lightbars, opening car doors, car windows and locking the doors are checked against the conditions of the vanilla menus
[/list]
📖 [b]Cause, handling, scope and removal notes for every fix:[/b] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3817840467]Fixes Mod Guide: Fix List & Details[/url]

[h2]🔗 More Minidoracat mods[/h2]
All my mods are in the [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3809297109]Minidoracat Mods for B42 collection[/url] — pick what you need.
Author's server: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3855020552]Minidoracat B42 PVE Server mod collection[/url] (hosted in Taiwan, pure PVE).

[h2]💬 Feedback & community[/h2]
[list]
[*] [url=https://github.com/Minidoracat/MinidoracatFixesFor42/issues]GitHub Issues[/url]
[*] [url=https://discord.gg/Gur2V67]Discord[/url]
[/list]

[h2]☕ Support the author[/h2]
If this helped, a 👍 on this page and a ⭐ on GitHub help other players find it.
The mod is free and always will be, with the source public on GitHub. If you enjoy it, consider buying me a coffee - tips go straight into servers and mod development.
[url=https://ko-fi.com/minidoracat][img]https://raw.githubusercontent.com/Minidoracat/workshop-resources/refs/heads/main/badges/badge_kofi.png[/img][/url] [url=https://github.com/Minidoracat/MinidoracatFixesFor42][img]https://raw.githubusercontent.com/Minidoracat/workshop-resources/refs/heads/main/badges/badge_github.png[/img][/url]

[b]#fix #bugfix #vanilla #butchering #reload #farming #Minidoracat[/b]

Workshop ID: 3790443858
Mod ID: MinidoracatFixesFor42
