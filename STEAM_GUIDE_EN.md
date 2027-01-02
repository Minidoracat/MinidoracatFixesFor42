<!-- 指南網址：https://steamcommunity.com/sharedfiles/filedetails/?id=3817840467 -->
<!-- Steam guide source (English): the full reference for this mod; the Workshop description only summarizes. Format and sync: pz-family-docs/release.md「完整說明：Steam 指南」 -->
<!-- 標題：📖 Fixes Mod Guide: Fix List & Details -->
<!-- 摘要：Guide to the Minidoracat Fixes mod: every vanilla bug fix it includes (symptom, what happens after the fix, where it runs and its log messages), known limitations, what to know before removing it, and FAQ. -->
=== 🚀 Quick start
[b]繁體中文版：[/b][url=https://steamcommunity.com/sharedfiles/filedetails/?id=3817840419]修正合集 MOD 完整說明[/url]

The mod on Steam Workshop:
https://steamcommunity.com/sharedfiles/filedetails/?id=3790443858
[list]
[*] [b]Requires[/b]: Build 42.23.0 or later.
[*] [b]Install[/b]: subscribe and enable. There are no settings, sandbox options or keys, and no other mod is required.
[*] [b]Multiplayer[/b]: the server enables it. Once the server updates the mod and restarts, players download the new version when they connect.
[*] [b]Mainly fixes vanilla bugs[/b]: no balance changes, no items, no UI. Normal play is unchanged.
[*] [b]Retired once fixed officially[/b]: every fix is rechecked after a game update, and those the game fixed itself are removed.
[*] [b]Before removing it[/b]: read "Before removing this mod".
[*] [b]Where each fix runs and what to search for in the log[/b]: see "Where fixes run & logs".
[/list]
=== 🧰 Animals: butchering, petting, milking, watering, leashing, eggs, trailers
[h3]Butchering an animal corpse with incomplete data causes an error[/h3]
[list]
[*] [b]Symptom[/b]: the full butchering action plays, you get no meat, the corpse stays and the log gets an error. Retrying the same corpse always fails. Most of them come from animal mods.
[*] [b]After the fix[/b]: no more errors. The action still plays to the end and still gives no meat.
[*] [b]Broken corpses still give no meat[/b]: giving some would change the balance. Normal animals give the same as before.
[*] [b]For admins[/b]: the first time per start, the log gets a butcher aborted line with the animal type, so you can trace the source mod.
[/list]
[h3]Butchering gives more meat than it should[/h3]
[list]
[*] [b]Symptom[/b]: a big animal with a high meat gene gives more pieces than the game rolled for it. A calf whose meat gene an admin set to 10 can give 3 times as many.
[*] [b]After the fix[/b]: you get exactly the pieces that were rolled, including parts added by other mods. Bigger animals with better meat genes still give more meat.
[*] [b]Ordinary animals are unchanged[/b]: mostly rabbits and pigs with very high meat genes give a little less, up to roughly a fifth less at max Butchering when processed on the ground (for example 20 pieces instead of 25; a small cut of two or three pieces loses one). For animals dead for 12 to 13 in-game hours, the game counts slightly more meat, so max Butchering could give a piece or two extra. That is gone too.
[*] [b]Pregnant animals past their due date[/b]: butchering one drops stillborn young, which could be bigger than an adult. Now they are at most full-term size.
[*] [b]What it doesn't touch[/b]: the animals' genes, and meat you already have.
[/list]
[h3]Server error when a petted animal just died or despawned[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, if the animal dies, despawns or leaves sync range during the 3 seconds or so of petting, the server logs an error.
[*] [b]After the fix[/b]: the action simply ends, and the player's game cancels it too.
[/list]
[h3]Milking produces nothing[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer the animation plays, the bucket stays empty and the action hangs until it times out. Rare, but it comes in bursts.
[*] [b]After the fix[/b]: the action ends normally. Milk again with another bucket. The animal isn't spooked by it.
[/list]
[h3]Milking with "All" stops after one kind of container[/h3]
[list]
[*] [b]Symptom[/b]: with empty jars, a pot and a bucket on you, milking fills the jars and stops, and the pot and bucket stay empty. If the first container is already full, you get nothing at all. If one of the jars holds water, the milk goes into the water. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: when one is full, the next one is used, same kind first, then the others, until everything is full or the animal is dry. Containers holding water or anything else are skipped.
[*] [b]Containers you don't want to use[/b]: put them in your bag. As before, containers inside bags are not used.
[*] [b]Right-clicking a single container[/b]: as before, only the same kind is used next.
[*] [b]Long milking makes the animal nervous[/b]: that is vanilla. Above 40 stress, with Husbandry 7 or lower, it bolts and the container being filled spills. Full ones are safe. This is more likely when you fill many containers in one go.
[/list]
[h3]Watering never ends when the server can't find the animal or the water container[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, watering hangs at the end of its bar and the server logs an error every 0.4 seconds until the player cancels, does something else, leaves or the server restarts (up to 30 minutes).
[*] [b]After the fix[/b]: the action ends and cancels on the first sip. The animal, water and XP are untouched.
[*] [b]For admins[/b]: one log line per action records the player's account and position. nilAnimal means the animal wasn't found, nilItem means the water container wasn't found.
[/list]
[h3]Leashing, tying, loading into a trailer or hand-feeding an animal the server no longer knows makes the server error[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer the action finishes without any effect and the server logs an error.
[*] [b]After the fix[/b]: the action is refused without an error, and the player and position are logged the same way.
[/list]
[h3]The server keeps collecting eggs after the nest box is empty[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, if the nest empties while you collect (someone else took the eggs, a chick hatched), the server logs an IndexOutOfBoundsException and still gives Animal Care XP, but no egg.
[*] [b]After the fix[/b]: once the nest is empty the action ends, with no egg and no XP. With eggs in the nest it works as in vanilla.
[/list]
[h3]Putting a chicken into a hen house with no free place makes it disappear[/h3]
[list]
[*] [b]Symptom[/b]: you put the chicken in your hands into a hen house, but there is no free place left when the action finishes. The chicken doesn't go in, and it is gone from your hands too. This happens in singleplayer and multiplayer.
[*] [b]When it happens[/b]: the hen house fills up while you walk over, two players go for the last place, or a hen is laying in a nest box. Her place is still reserved, but the menu thinks it is free.
[*] [b]After the fix[/b]: the chicken stays in your hands, and a message above your character says the hutch is full. Put it back on the ground, or try again when there is room. In multiplayer, any actions you had queued after it are cancelled, so queue them again. With a free place, everything works as in vanilla.
[*] [b]Can't be restored[/b]: chickens that disappeared before the update.
[/list]
[h3]Grabbing a chicken from a hen house while you carry an animal only drops the one in your hands[/h3]
[list]
[*] [b]Symptom[/b]: you carry an animal in both hands, right-click a chicken under Coop Roosting and pick "Grab". You put down what you carry, but you don't pick up the chicken, so you have to click again. Carrying an animal corpse or a generator does the same. In singleplayer, so does a weapon held in both hands.
[*] [b]After the fix[/b]: you put down what you carry and then pick up the chicken, with one click.
[*] [b]Unchanged[/b]: with a different item in each hand, both are still put away. Moving or cancelling partway works as in vanilla.
[*] [b]Who needs to update[/b]: singleplayer works as soon as you have the new version. In multiplayer it works the next time you join, once the server has updated and restarted.
[*] [b]Turning this fix off[/b]: in the Zomboid folder on your own computer, create an empty file [b]mod_storage/minidoracatfixesfor42/MDFX_HutchGrabOnce_off.txt[/b] (create the folders if they don't exist) and restart the game.
[/list]
[h3]Animals can't be unloaded while the back of the trailer is over water[/h3]
[list]
[*] [b]After the fix[/b]: animals can't be placed on water, so the tile behind the trailer is checked before you unload or grab one. If it is water, the animals stay in the trailer and "The door is blocked. (Water)" appears above your head.
[*] [b]To unload[/b]: drive until the back of the trailer is over land. Everywhere else works as in vanilla.
[*] [b]Who needs to update[/b]: in multiplayer it takes effect once the server has updated and restarted. If players update too, it is blocked as soon as the action starts.
[/list]
=== 🧰 Items: heavy items, combining, furniture, bags and recipes
[h3]Cleaning blood, adding a lure or upgrading a weapon while you carry a generator only puts the generator down[/h3]
[list]
[*] [b]Symptom[/b]: you carry a generator in both hands and use the right-click menu for something that needs two items. The generator is put down, but nothing else happens, so you have to click again.
[*] [b]Which options[/b]: cleaning blood, removing graffiti, adding or removing a lure, changing the hook or the line, upgrading a weapon and siphoning gas from a vehicle. Filling several gas cans at a pump has the same problem.
[*] [b]Which items[/b]: a generator, an animal, an animal corpse, ore, an anvil and other heavy items that you carry in both hands and that land on the ground when you change what you hold.
[*] [b]After the fix[/b]: you put down the heavy item and then do the job, with one click. It takes the same time and uses the same materials.
[*] [b]Unchanged[/b]: switching weapons and tools as usual, and equipping one weapon while you carry something heavy. Whether walking or cancelling stops it is also the same as in vanilla.
[*] [b]Who has to update[/b]: in singleplayer it works right after the update. In multiplayer, it works the next time you join after the server has updated and restarted.
[*] [b]Turning this fix off[/b]: in the Zomboid folder on your own computer, create an empty file [b]mod_storage/minidoracatfixesfor42/MDFX_EquipDropOnce_off.txt[/b] (create the folders if they don't exist) and restart the game.
[/list]
[h3]Uses vanish when you combine two items of the same type[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, you combine two partly used items of the same type from the right-click menu. One loses uses, but the other gains none.
[*] [b]After the fix[/b]: if either item can't be combined, the action stops before any uses are taken, so nothing is lost.
[*] [b]Pairs that combine normally[/b]: not affected at all.
[*] [b]Ordinary pouring is not included[/b]: moving water from one container to another isn't part of this fix.
[*] [b]For admins[/b]: when it stops a combine, the log shows both item types.
[/list]
[h3]Server error when the furniture you place is already gone[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, when you place furniture and the item was already dropped, used up or out of sync range, the server logs an error.
[*] [b]After the fix[/b]: the action simply ends and no longer floods the log. As in vanilla, nothing is placed.
[/list]
[h3]A worn bag or clothing item placed on the ground still shows on your character[/h3]
[list]
[*] [b]Symptom[/b]: you right-click a bag (or clothing) you are wearing and choose Place Item. It is still drawn on your back and its hotbar slots stay until you relog (in singleplayer, until you reload the save).
[*] [b]Most likely when[/b]: a mod that swaps your character's appearance (transmog-style) is on. In singleplayer it only happens with such a mod.
[*] [b]Actions that never cause it[/b]: Drop and Unequip from the right-click menu.
[*] [b]After the fix[/b]: within a second or two the bag on your back and its hotbar slots are gone.
[/list]
[h3]Heavy items like ore and anvils can't be picked up straight from the ground[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, you double-click a heavy item listed under Ground in the inventory window, press Take All, or drag it onto your hands. The action finishes, but the item is still on the ground and your hands are empty.
[*] [b]In singleplayer[/b]: it can't be picked up either.
[*] [b]Which items[/b]: heavy things you carry with both hands, such as iron ore, copper ore, large stones and anvils. Right-clicking one and choosing Equip in Both Hands always worked.
[*] [b]After the fix[/b]: it goes straight into your hands. The action takes as long as in vanilla.
[*] [b]Already carrying one[/b]: as in vanilla, it is put down at your feet before you take the new one.
[*] [b]Two players take the same item[/b]: whoever finishes first gets it. The other player's action is cancelled, and what they hold stays in their hands.
[*] [b]When it isn't taken[/b]: through a wall, from too far away, or in a safehouse where you may not loot. Nothing is moved.
[*] [b]Who needs to update[/b]: singleplayer works as soon as you have the new version. In multiplayer it works the next time you join, once the server has updated and restarted.
[/list]
[h3]Some ingredients don't disappear once they are used up, and their weight turns negative[/h3]
[list]
[*] [b]Symptom[/b]: some ingredients stay in your inventory after they are used up, with a negative weight. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: they are used up as they should be. Ingredients with some left are unchanged, and you get empty jars back as in vanilla.
[*] [b]Ones you already have[/b]: they don't go away by themselves. The next time you add one to a dish, it is removed.
[/list]
[h3]Steel rods come back almost broken when you take them off a door or window[/h3]
[list]
[*] [b]Symptom[/b]: when you Unbarricade a door or window with steel rods on it, all three rods come back with 1 condition, however new they were. Nearly destroyed ones come back broken. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: what you get back depends on how much damage the barricade took. If it was never hit, three rods of the same condition come back in that condition. It is never below 1, so no more broken rods.
[*] [b]Example[/b]: at Welding 3, three rods at full condition (8) come back at 8 if never hit, and at 4 if half the barricade's health is gone.
[*] [b]Rods the map came with[/b]: they are weaker than the ones you put up, so untouched ones give 4.
[*] [b]Same as before[/b]: the game looks at only one of the rods when you put them up, so all three come back the same. Higher Welding makes the barricade stronger, so from level 4 up worn rods may come back a few points better, like planks and metal sheets.
[*] [b]Who has to update[/b]: in singleplayer it works after the update. In multiplayer, once the server has updated and restarted.
[*] [b]Can't be restored[/b]: rods that came back with 1 condition before the update.
[/list]
[h3]Server error when clothes and a bag that can't be worn are put on together[/h3]
[list]
[*] [b]Symptom[/b]: you select clothes together with something that can't be worn, such as a purse, and choose Wear. The server logs an error for each item that can't be worn.
[*] [b]After the fix[/b]: items that can't be worn are skipped and the clothes go on. Your character still plays the wear action for them, as in vanilla.
[*] [b]For admins[/b]: the log names each type of item that was skipped, once per type and up to 8 types per start.
[/list]
[h3]A recipe that uses up a bag still holding items makes the items inside disappear[/h3]
[list]
[*] [b]Symptom[/b]: for example, when you build a rain collector barrel (it takes 4 garbage bags) or rip a sack, the items inside vanish too, without any message. Happens in singleplayer and multiplayer.
[*] [b]Vanilla recipes affected[/b]: the round and square rain collector barrels, ripping a sack or large sack, melting down a gold or silver key ring, among others. Recipes added by mods may do it too.
[*] [b]After the fix[/b]: the bag is still used up, and the items inside go back where the bag was: your inventory, a crate, a vehicle trunk or the same square on the ground. Covers every recipe you build or craft by hand, but not automatic crafting by machines.
[*] [b]Put in your main inventory instead[/b]: when the bag was inside another bag that was also used up, or when you craft from the right-click menu (vanilla moves the ingredients onto you first).
[*] [b]Watch your carry weight[/b]: it isn't checked when items are put back, so your inventory may end up over the limit.
[*] [b]Can't find your items[/b]: the first time each recipe is handled, the log says where they went. See "What the log messages mean".
[*] [b]Items that already vanished[/b]: can't be brought back.
[/list]
=== 🧰 Crops: the farming save, sync and stalls
[h3]The farming save grows too large, gets wiped, and crops stop growing[/h3]
[list]
[*] [b]Symptom[/b]: after a restart all farm data is gone. Crops that reappear may not grow for years, and trampled or harvested plots can't be cleared or plowed from the farming menu.
[*] [b]When it happens[/b]: when the farming save passes its 10 MB limit. Vanilla keeps even dead and trampled crops in it, so it only ever grows.
[*] [b]Lower risk of passing the limit[/b]: in areas with nobody around, dead, rotten, trampled and harvested crops are moved out of the save for a while. They are restored exactly when someone returns, and may move out again after everyone leaves.
[*] [b]How fast[/b]: up to 100 crops per 10 in-game minutes, slower while everyone sleeps.
[*] [b]Crops that stay[/b]: those with a companion effect (onion, garlic etc. from a certain stage).
[*] [b]Lost crops[/b]: trampled and harvested crops that vanilla lost are registered again when someone returns.
[*] [b]Clock backup[/b]: the farming clock is saved separately every 10 in-game minutes. It is restored only if the farming save can't be read and a valid, more recent backup exists.
[*] [b]Growing again[/b]: only crops stuck because of an old farming clock are handled, checked every 10 in-game minutes. Growth is only moved earlier, never later.
[/list]
[h3]You can still try to fertilize with no fertilizer left[/h3]
[list]
[*] [b]With only compost left[/b]: your fertilizer is used up and you only carry a compost bag, but the fertilize cursor is still lit. Clicking does nothing, and your game keeps throwing errors.
[*] [b]Fertilizing several crops in a row[/b]: when the fertilizer runs out on one crop, everything queued after the next one is cancelled.
[*] [b]After the fix[/b]: with no fertilizer the cursor isn't lit. If it runs out halfway, the remaining crops are skipped and your other queued actions go on.
[*] [b]A difference in singleplayer[/b]: the empty bag in your hand used to fertilize the remaining queued crops for free. They are now skipped, as in multiplayer.
[*] [b]To use compost[/b]: choose Add Compost in the menu, as before.
[*] [b]Unchanged[/b]: how much each crop takes, how much it helps, and that too much kills the crop.
[*] [b]Who needs to update[/b]: singleplayer works as soon as you have the new version. In multiplayer it works the next time you join, once the server has updated and restarted.
[/list]
[h3]Mildew Spray only works on the first crop[/h3]
[list]
[*] [b]Symptom[/b]: after you right-click > Treat Problem > Mildew and treat the first crop, the mildew on the crops you click next with the cursor doesn't go down, but the Mildew Spray is still used up. With a controller even the first crop isn't treated. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: each spray reduces the mildew on the crop you click. Badly infected crops take several sprays, the same as the first crop in vanilla.
[*] [b]Unchanged[/b]: how much each spray helps, how much spray it takes and how long it takes. Flies, slugs and aphids were always treated correctly.
[*] [b]Who needs to update[/b]: singleplayer works as soon as you have the new version. In multiplayer it works the next time you join, once the server has updated and restarted.
[/list]
[h3]The server keeps re-sending unchanged crop data near farmland[/h3]
[list]
[*] [b]Symptom[/b]: server upload clearly rises when players cross big farmland (about 3.4% in a one-minute sample).
[*] [b]After the fix[/b]: crops are sent only when they really change. Watering, fertilizing, growth, sowing, trampling and dying still show at once.
[*] [b]Other mods[/b]: fields that other mods add to the crop data are synced too.
[/list]
[h3]With many crops, the game stalls every 10 in-game minutes[/h3]
[list]
[*] [b]Symptom[/b]: a server or singleplayer save with many crops (trampled ones count) freezes briefly every 10 in-game minutes, with no error. On a live server with about 11,000 crops each stall took about 0.1–0.2 seconds.
[*] [b]After the fix[/b]: the stall is shorter, not gone. On a test server with about 12,000 crops the median dropped from about 122 ms to about 76 ms.
[*] [b]Difference from vanilla[/b]: none. The order, count and timing of the checks and the data players get are the same.
[/list]
[h3]A burst of crop-related errors right after joining a server[/h3]
[list]
[*] [b]Symptom[/b]: right as you enter a server, an error window (e.g. Error Magnifier) pops up dozens of errors at once. Play is normal afterwards and the crops are fine.
[*] [b]Error messages[/b]: after "Processing delayed packets", console.txt shows pairs of already an object at and getModData of non-table (CGlobalObject.lua, CPlantGlobalObject.lua).
[*] [b]When it happens[/b]: in the second or two of your login, someone plants, builds a campfire, or passes a large field of dead or trampled crops.
[*] [b]After the fix[/b]: no more errors, and the crops end up the same as in vanilla.
[/list]
[h3]A vehicle parked on crops slows the server down (Server is too busy)[/h3]
[list]
[*] [b]Symptom[/b]: on a multiplayer server, when someone parks a vehicle on or beside crops, the server lags and players may see "Server is too busy" for as long as the vehicle stays there.
[*] [b]After the fix[/b]: crops that are already trampled are no longer reported to the server over and over, and the trampling sound stops repeating. Crops not trampled yet work as in vanilla.
[*] [b]Who needs to update[/b]: it works the next time you join, once the server has updated and restarted.
[*] [b]Difference from vanilla[/b]: if a vehicle tramples a crop while someone is watering it and stays on it, the water level isn't wiped. The same goes for crop values an admin changed in the debug menu.
[*] [b]Other mods[/b]: repeat reports no longer reach them. For example, a safehouse mod no longer logs a denial or sends a notice for them.
[/list]
=== 🧰 Multiplayer: hen houses, deaths, sleeping, ropes and fishing
[h3]A hen house shows as full when it isn't[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, a hen house still has room but says it is full when you put a chicken in, and the animal zone window counts too many chickens.
[*] [b]After the fix[/b]: records of slots without a chicken are cleared, so both only count real chickens. Chickens, nest boxes, eggs and dead chickens are left alone.
[/list]
[h3]After being dragged down by zombies, the screen stays black, respawning doesn't work and the body is gone[/h3]
[list]
[*] [b]Symptom[/b]: most often when several zombies in a horde drag you down. The screen goes black, Respawn keeps it black, and after reconnecting there is no body, so all gear is lost.
[*] [b]After the fix[/b]: it is handled like a normal death. The body stays at the death spot with your gear, and respawning works.
[*] [b]Difference from vanilla[/b]: vanilla sometimes brings the old character back after reconnecting. Now it always counts as a death, matching what you saw on screen.
[*] [b]Not affected[/b]: deaths the server already handled, and other players' characters.
[/list]
[h3]Dying while sprinting leaves no body[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, you die while holding sprint. Respawning works, but there is no body at the death spot, and your clothes, your bag and everything in it are gone. Only what you were holding is left on the ground.
[*] [b]After the fix[/b]: your character falls down as in any other death, and the body stays there with your gear.
[*] [b]Who needs to update[/b]: it works once the server is updated and restarted.
[*] [b]Not affected[/b]: deaths while standing, walking, running or driving, and your new character after respawning.
[*] [b]Can't be recovered[/b]: gear that was already lost before the update.
[/list]
[h3]On servers with very long days, everyone sleeping at once gets woken by cold[/h3]
[list]
[*] [b]Symptom[/b]: on multiplayer servers with days of 12 hours or longer (real-time days included), everyone is soon woken by "hypothermia", even indoors at a normal temperature. Body temperature is only 27–28°C on waking.
[*] [b]How long you really sleep[/b]: with 8 hours planned, less than 1 hour on a 12-hour-day server and ten-odd minutes on a real-time server.
[*] [b]After the fix[/b]: with 8-hour, 12-hour and real-time days, players sleep the full 8 hours with body temperature at 36.9–37.1°C (tested). Sleep, hunger, thirst and other stats follow vanilla.
[*] [b]Real cold still wakes you[/b]: sleeping unclothed outdoors at 5°C still does.
[*] [b]When it acts[/b]: while everyone is asleep and the time multiplier is above 2304. Otherwise it is all vanilla.
[*] [b]In day length[/b]: with the default fast-forward settings, a day of about 6 hours is right at the threshold, so it may act only part of the time. On shorter days it normally doesn't act.
[/list]
[h3]A freeze while hopping the railing at the top of a sheet rope hurts or kills you on the platform[/h3]
[list]
[*] [b]Symptom[/b]: you climb a sheet rope up one floor, and your game freezes for a few seconds while you hop the railing at the top. You take fall damage once you stand on the platform. A freeze of 7 seconds or more kills you.
[*] [b]After the fix[/b]: however long your game freezes, standing on the platform won't hurt you because of it.
[*] [b]A real fall[/b]: deals the same damage as in vanilla.
[/list]
[h3]Muskellunge, alligator gar, blue catfish and flathead catfish never bite, even while you reel in[/h3]
[list]
[*] [b]Symptom[/b]: these four predator fish only bite while you are reeling in. In multiplayer they never do, however you reel. Singleplayer works.
[*] [b]After the fix[/b]: as in singleplayer, you can catch them if you are pulling the line tight at the moment a fish bites. A bite in the instant you start reeling may not count yet because of network delay.
[*] [b]How to fish for them[/b]: wait a little after casting, then reel in short pulls. Holding the button all the time brings the line in within about 5–6 seconds, usually before anything bites.
[*] [b]Unchanged[/b]: while the line is slack they still don't bite. Fishing level, bait, waters and odds follow vanilla, and singleplayer is not affected.
[*] [b]Who needs to update[/b]: both the server and the players need version 0.32.0 or later, and the server must restart after updating.
[*] [b]With Vanilla Fishing Fix[/b]: while its sandbox option EnableFishSchools is on, reeling in scares the fish school away, so these fish stay very hard to catch. Turn it off to fish for them.
[/list]
=== 🧰 Multiplayer: reading, notebooks and radios
[h3]Re-reading a novel, magazine or comic you just read still lowers boredom and unhappiness[/h3]
[list]
[*] [b]Symptom[/b]: the sandbox option Literature Cooldown Days does nothing in multiplayer. You can re-read the same one over and over with the full effect every time. Singleplayer works.
[*] [b]After the fix[/b]: as in singleplayer, re-reading the same one within the cooldown doesn't lower boredom, unhappiness or stress. Once the days have passed, it works again.
[*] [b]What counts as the same one[/b]: the title. Another copy of the same novel counts too, while a different issue of a magazine or comic doesn't. Anything read before the update counts as well, and re-reading during the cooldown doesn't restart it.
[*] [b]Also covered[/b]: catalogs, RPG manuals and photographs.
[*] [b]Unchanged[/b]: recipes learned on the first read, the XP bonus of skill books, and the text and map markings of newspapers and fliers follow vanilla. So do items without a title, such as puzzle magazines.
[*] [b]To change the number of days[/b]: the server owner sets Literature Cooldown Days, 1–365. Vanilla presets use 45 for Apocalypse, 30 for Outbreak, and 90 for Rising and Extinction.
[*] [b]Who needs to update[/b]: it works as soon as the server has updated and restarted.
[/list]
[h3]Reading a cooking recipe clipping doesn't teach you the dish[/h3]
[list]
[*] [b]Symptom[/b]: if your game language differs from the server's, you still can't make the dish after reading a Cooking Recipe Clipping. It works when the languages match, and in singleplayer.
[*] [b]After the fix[/b]: you can make it as soon as you finish reading. The text on the clipping doesn't change.
[*] [b]Clippings you already read[/b]: no need to read them again. The recipes are added when you next connect to the updated server.
[*] [b]Who needs to update[/b]: it works as soon as the server has updated and restarted, even for players without this mod.
[*] [b]Not covered[/b]: when two dishes share one name in the server's language, nothing is added. That is Cake Batter and Pie Dough in German and Czech, Biscuits and Shortbread Cookies in Catalan, Cake Batter in Spanish, and Pie Dough in Argentine Spanish.
[*] [b]Side effect[/b]: after reading a clipping, magazines that teach the same dish show as read, because you already know what they teach.
[/list]
[h3]A locked notebook is unlocked again after going into a container or relogging[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, a notebook or journal you locked was unlocked again as soon as it left your hands, so anyone could edit it.
[*] [b]After the fix[/b]: the server keeps the lock. It stays through containers, other players, relogging and server restarts, and other players can only read.
[*] [b]How to lock[/b]: press the padlock, then Ok. Cancel, closing the window or walking away doesn't count, and the padlock goes back to how it was.
[*] [b]Who can unlock[/b]: only the account that locked it.
[*] [b]Notebooks locked before the update[/b]: lock them once more.
[*] [b]Who needs to update[/b]: it works the next time you join, once the server has updated and restarted.
[*] [b]Not included[/b]: items that can't be edited once written, such as blank ID cards, follow vanilla.
[/list]
[h3]Presets changed on a walkie talkie you carry are back to the old ones after relogging[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, with a walkie talkie on your belt or webbing, or a radio on your back, presets you added, edited or removed under Device Options were back to the old ones after relogging. Changes made with it in your hand were kept, but after removing a preset the last one showed up twice. Singleplayer works.
[*] [b]After the fix[/b]: in your hand, on your belt or on your back, changes are saved on the server right away. They stay through relogging and server restarts.
[*] [b]Presets lost before the update[/b]: add them once more.
[*] [b]Presets with the same name[/b]: with the radio in your hand, a new preset sharing the name of an existing one used to be gone after relogging. Now it stays.
[*] [b]Who needs to update[/b]: it works the next time you join, once the server has updated and restarted.
[*] [b]Not included[/b]: radios on the ground and in vehicles follow vanilla. So do the tuned channel, volume and power of a radio you aren't holding.
[/list]
=== 🧰 Multiplayer: sheets on doors and windows
[h3]A glass door still blocks light and sight after its closed sheet is taken down[/h3]
[list]
[*] [b]Symptom[/b]: a glass door has a sheet on it, drawn closed. Someone removes the sheet, but daylight still doesn't come in, a room with its lights off stays dark, and you can't see zombies or people outside. It's the same for the players next to you, usually until someone nearby opens a door or curtain. Singleplayer is fine.
[*] [b]After the fix[/b]: light and sight are back within about half a second. Metal gates you can see through work the same way.
[*] [b]Who needs to update[/b]: it works the next time you join, once the server has updated and restarted.
[*] [b]Unchanged[/b]: the game still writes a vanilla error to your log when a sheet is removed (Error with packet of type: ObjectChange). It does no harm.
[*] [b]Turning this fix off[/b]: in the Zomboid folder on your own computer, create an empty file [b]mod_storage/minidoracatfixesfor42/MDFX_DoorSheetView_off.txt[/b] (create the folders if they don't exist) and restart the game.
[/list]
[h3]Adding sheets to several doors and windows in a row only puts up the first one[/h3]
[list]
[*] [b]Symptom[/b]: you queue "Add Sheet" on several doors or windows. The first sheet goes up, the rest are dropped, and so is anything else you queued behind them. Singleplayer is fine.
[*] [b]After the fix[/b]: every sheet goes up in order and the actions behind them still run. One sheet per door or window, at the same speed as before.
[*] [b]Unchanged[/b]: walking away, cancelling, or someone else hanging a curtain on the other side of the window first still stops it.
[*] [b]Who needs to update[/b]: it works the next time you join, once the server has updated and restarted.
[*] [b]Turning this fix off[/b]: in the Zomboid folder on your own computer, create an empty file [b]mod_storage/minidoracatfixesfor42/MDFX_AddSheetQueue_off.txt[/b] (create the folders if they don't exist) and restart the game.
[/list]
[h3]Removing sheets from several doors and windows in a row only takes down the first one[/h3]
[list]
[*] [b]Symptom[/b]: you queue "Remove Curtains" on several doors or windows. The first sheet comes down, the rest are dropped, and so is anything else you queued behind them. Singleplayer is fine.
[*] [b]After the fix[/b]: every sheet comes down in order and the actions behind them still run. You get one sheet back per door or window, at the same speed as before.
[*] [b]If another player takes the sheet you're working on[/b]: you don't get an extra sheet, and you carry on with the next one. If you both finish the same window at the same moment, there is still only one sheet.
[*] [b]Unchanged[/b]: walking away or cancelling still stops everything. So does a sheet someone else takes before your turn to remove it comes up. If furniture stands on the tile where the curtain hangs, the game's own menu cancels what you queued before it, in singleplayer too, so remove that one after the others are done.
[*] [b]Who needs to update[/b]: it works the next time you join, once the server has updated and restarted.
[*] [b]Turning this fix off[/b]: in the Zomboid folder on your own computer, create an empty file [b]mod_storage/minidoracatfixesfor42/MDFX_RemoveSheetQueue_off.txt[/b] (create the folders if they don't exist) and restart the game. To turn off the server half, create the same file in the server's Zomboid folder and restart the server.
[/list]
=== 🧰 Vehicles: sinking below the ground, driving over corpses, mechanics window, doors and radios
[h3]In multiplayer, your vehicle drops below the ground while driving[/h3]
[list]
[*] [b]Symptom[/b]: often at speed, after a crash, or right after the game snaps you back. The screen suddenly goes black with only the UI and minimap left. After you get out, the car sits below the ground, even after relogging.
[*] [b]After the fix[/b]: a vehicle more than 25 cm below the floor of its level is put back on the ground at once, in the same spot and facing the same way.
[*] [b]Flipped cars[/b]: one that is upside down and more than one level down is set upright first. One still near the ground is left alone.
[/list]
[h3]Driving over a pile of corpses tips the car far over or flips it[/h3]
[list]
[*] [b]Symptom[/b]: when you drive over several corpses at 30 km/h or faster, the car leans hard, and some cars roll right over. The same car does worse at higher FPS.
[*] [b]Cause[/b]: when a wheel touches a corpse, the game pushes the wheel up once per drawn frame, but the strength of each push is set for 30 FPS.
[*] [b]After the fix[/b]: at any FPS the push is about as strong as it is at 30 FPS. The car still rocks a little. It covers every vehicle, in singleplayer and multiplayer.
[*] [b]Unchanged[/b]: at 30 FPS or lower it is the same as vanilla. Zombies that are lying down but still alive also work as in vanilla, so driving over many of them at once can still tip the car.
[*] [b]Other mods[/b]: with Stable Corpse Driving installed, or Mass Matters: Roadkill Physics in multiplayer, this fix turns itself off and leaves the bumps to that mod.
[*] [b]Who needs to update[/b]: in multiplayer it works once the server has updated and restarted and you have downloaded the new version by joining.
[/list]
[h3]After you've been upstairs, the mechanics window won't open on trailers and burnt cars[/h3]
[list]
[*] [b]Symptom[/b]: you press V and pick "Vehicle Mechanics" on a trailer or a burnt car, your character walks away backwards, no window opens and an error pops up in the bottom right corner. Trying again or from another side doesn't help.
[*] [b]When it happens[/b]: upstairs you did something that makes your character walk on their own (right-click "Walk to", opening a drawer), then you came down using the keyboard. It clears up after one such walk on the ground floor.
[*] [b]Cause[/b]: to find a place to stand next to the vehicle, the game uses the floor of your last automatic walk instead of the vehicle's floor.
[*] [b]After the fix[/b]: it uses the vehicle's floor and the window opens as usual, in singleplayer and multiplayer.
[*] [b]All four sides blocked[/b]: with other cars parked tight around it, your character walks to the nearest spot they can reach and the window still opens. If crates or the like leave no way up to the vehicle, your character stays put until you clear a path. Neither case gives an error any more.
[*] [b]Unchanged[/b]: vehicles with a hood never had this problem and follow vanilla.
[/list]
[h3]The mechanics window and cargo bed won't open on wrecked mail vans[/h3]
[list]
[*] [b]Symptom[/b]: you pick "Vehicle Mechanics" on a wrecked mail van, your character doesn't move and no window opens, so no part can be removed. The cargo bed won't open either. On other wrecked cars the window opens, and they follow vanilla.
[*] [b]After the fix[/b]: your character walks to the front and opens the hood, the window opens, parts can be removed and the cargo bed can be searched.
[*] [b]Vans already on the map[/b]: they work too, no new save needed.
[*] [b]Who needs to update[/b]: singleplayer works as soon as you have the new version. In multiplayer it works the next time you join, once the server has updated and restarted.
[/list]
[h3]Repairing the fuel or water tank on a modded trailer throws an error[/h3]
[list]
[*] [b]Symptom[/b]: repairing a big fuel or water tank in the mechanics window ends in an error. In multiplayer your materials are used but the condition you see doesn't change.
[*] [b]Which vehicles[/b]: vanilla vehicles have no such repairable tank. It happens with modded ones, such as the W900 fuel and water tank trailers and the M967 tanker.
[*] [b]After the fix[/b]: the repair shows right away and there is no error. How much is repaired and what it costs stay the same.
[*] [b]Who needs to update[/b]: singleplayer works as soon as you have the new version. In multiplayer it takes effect once the server has updated and restarted.
[/list]
[h3]Vehicle doors only lock halfway[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, locking or unlocking some vehicles (including modded cars with linked doors) only affects the first few doors.
[*] [b]After the fix[/b]: such a vehicle is refused up front and no door is touched, so it is never left half locked. Other vehicles lock as before.
[/list]
[h3]Radios in vanilla race cars 12, 34 and 58 don't work[/h3]
[list]
[*] [b]When the car loads[/b]: a radio error is reported.
[*] [b]After a full repair adds a radio[/b]: neither front seat has radio controls.
[*] [b]After you install a radio yourself[/b]: in multiplayer you may have to leave and come back before you can use it. In singleplayer it receives no broadcasts until the car reloads.
[*] [b]After the fix[/b]: once installed, the radio can be used and receives broadcasts without reloading the vehicle, and it keeps its station settings.
[*] [b]Unchanged[/b]: race cars still spawn without radios, ordinary cars aren't affected, and saves need no conversion.
[*] [b]Other mods[/b]: it steps aside when the same function already exists or another mod declares the vehicle differently.
[/list]
[h3]Missing the first broadcast when another rider turns on the radio[/h3]
[list]
[*] [b]Symptom[/b]: in multiplayer, the driver or a passenger turns on the radio and changes station. Everyone sees the same frequency, but maybe only the person who pressed the button hears the first broadcast. The others wait about 3 seconds.
[*] [b]After the fix[/b]: once your game notices that the vehicle's radio is on, it asks for a refresh of the receiver list right away. Works in ordinary cars and race cars.
[*] [b]Unchanged[/b]: station, volume and presets. Vanilla still decides what you receive.
[*] [b]Can still be missed[/b]: broadcasts sent before your game learns that the radio is on, or before the receiver list is refreshed. Missed ones are not replayed.
[/list]
=== 🧰 Buildings & map: windows, furniture, boulders, basements and black floors
[h3]New Build 42 windows can't be put back on a north or south wall[/h3]
[list]
[*] [b]Symptom[/b]: windows from the four window sets added in Build 42, taken off with a crowbar, always show red on their own frame. Only north and south walls are affected. Older windows are fine.
[*] [b]After the fix[/b]: they go back in. The frame, the existing-window check, the Carpentry level and the tools needed are the same as in vanilla.
[/list]
[h3]Furniture you have moved many times disappears[/h3]
[list]
[*] [b]Symptom[/b]: you keep moving the same piece of furniture, and after many moves it is gone. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: it stays, no matter how often you move it. Condition, padlock, name and the charge of a lamp travel with it as in vanilla.
[*] [b]Can't be recovered[/b]: furniture that disappeared before the update.
[/list]
[h3]Painted furniture loses its colour when you pick it up and place it again[/h3]
[list]
[*][b]Lost after moving it once[/b]: wall-mounted shelves and furniture that was already on the map lose all of their colour. Two-tile tables you built keep the colour of one half at most, and it can end up on the other half. Happens in singleplayer and multiplayer.
[*][b]Lost after a restart or rejoin[/b]: you pick up a crate, counter, table or chair you built and painted, and restart the game or rejoin the server while carrying it. When you place it again, the colour is gone: chairs and tables are plain wood, crates are white. It also happens if you put it in a container or leave it on the ground, go far enough away for that area to unload, and come back. In multiplayer, setting or clearing "Favorite" or "Set to be Unusable in Recipes" on it after you pick it up can also do it.
[*][b]After the fix[/b]: it keeps the colour you painted it. A two-tile table with a different colour on each half keeps both.
[*][b]Can't be recovered[/b]: furniture that lost its colour before the update, or that was picked up but not placed yet when you updated. Paint it again.
[/list]
[h3]In multiplayer, fresh paint on furniture doesn't show[/h3]
[list]
[*][b]Symptom[/b]: neither you nor the players next to you see the colour. It appears after you go far away and come back, or rejoin.
[*][b]After the fix[/b]: the colour shows as soon as you finish painting, for everyone nearby. Works for crates, counters, shelves, tables and chairs.
[*][b]Who needs to update[/b]: it works the next time you join, once the server has updated and restarted.
[*][b]Unchanged[/b]: a player who is still joining may have to go far away and come back to see something painted during that time.
[*][b]Turning this fix off on a server[/b]: in the server's Zomboid folder, create an empty file [b]mod_storage/minidoracatfixesfor42/MDFX_PaintSync_off.txt[/b] (create the folders if they don't exist) and restart the server. Painting then works as in vanilla. Delete the file and restart to turn it back on.
[/list]
[h3]Painted wooden doors and low fences still look like bare wood, and signs get the wrong colour[/h3]
[list]
[*][b]Symptom[/b]: you spend paint on a wooden door or a low wooden fence and it looks the same as before, in SP and multiplayer. Signs painted with blue come out grey and yellow ones look pale; 9 of the 15 colours are wrong.
[*][b]After the fix[/b]: painted wooden doors and low fences show their colour, including ones you painted before the update. New signs get the real colour of the paint.
[*][b]Old signs need repainting[/b]: a sign painted before the update has the wrong colour saved. Paint it again with the same colour.
[*][b]Unchanged[/b]: from downstairs, a painted door on an upper balcony still looks like bare wood. Go up and it shows. While you point at a door or pick it in a menu, it shows the selection colour on bare wood.
[*][b]Who needs to update[/b]: singleplayer works as soon as you have the new version. In multiplayer it works the next time you join, once the server has updated and restarted.
[*][b]Off after a game update[/b]: this fix only runs on the game version it was checked against (now 42.23.0). If the devs fix it, painting twice would make the colours too dark. It comes back once it has been tested again.
[*][b]Turning this fix off[/b]: in the Zomboid folder on your own computer, create an empty file [b]mod_storage/minidoracatfixesfor42/MDFX_PaintDoorFence_off.txt[/b] (create the folders if they don't exist) and restart the game. It only changes what you see.
[/list]
[h3]Large objects with missing pieces can't be destroyed with a sledgehammer[/h3]
[list]
[*] [b]Symptom[/b]: when an object that covers several squares (a 2x2 boulder, a two-square bench and the like) lacks some pieces, the sledgehammer action finishes and wears the tool, but the object stays. The usual case is a boulder that only half spawned. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: each hit removes the piece you hit, so break the rest one by one. Complete objects are destroyed as a whole, as in vanilla.
[*] [b]Still can't be destroyed[/b]: without a sledgehammer, when the server only allows sledgehammers in safehouses and the target isn't in one you may use, or when another mod doesn't let you.
[/list]
[h3]With the wall beside a staircase knocked down, stepping onto the stairs drops you outside the basement walls[/h3]
[list]
[*] [b]Symptom[/b]: in some houses the basement stairs sit right below the stairs going up. Once the wall beside them is knocked down, walking onto the stairs from the next room drops you, hurts you a little and leaves you outside the basement walls with no way back, even after relogging.
[*] [b]Most likely when[/b]: the frame rate is low (around 30 FPS) or you sprint. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: you are put back where you stood right away, with no damage.
[*] [b]Already outside the walls when you load in, or your last spot can't be found[/b]: it looks for a floor directly above first, then for a spot you can stand on within two squares at ground level. If there is none, you are not moved.
[*] [b]Difference from vanilla[/b]: if you keep walking into that gap, your character may stop at its edge. Using the stairs from their normal entrance is unaffected.
[/list]
[h3]Some basements and parts of some maps have pitch-black floors[/h3]
[list]
[*] [b]Symptom[/b]: some vanilla basements randomly generated under houses have large black areas of floor, and characters still walk on them. Grass, dirt and gravel ground on some map mods and a few squares of the vanilla map look the same.
[*] [b]After the fix[/b]: 14 floors without a texture get a vanilla texture of a similar color. It isn't the original picture, so colors and patterns differ somewhat.
[*] [b]Unchanged[/b]: whether you can stand on them, footstep sounds and ground material are the same as in vanilla, and saves are unaffected.
[*] [b]Other mods[/b]: tiles a map mod ships its own texture for, or that another mod already replaced, are left alone.
[/list]
[h3]In multiplayer, the roof stays on when you walk into some houses[/h3]
[list]
[*] [b]Symptom[/b]: the server uses map mods, and when you walk into some houses the roof stays on, so you can't see yourself or anything inside. The house next door may be fine.
[*] [b]The same house can work one time and not the next[/b]: it depends on which of two houses the game loaded first since you connected; the other one is affected. After reconnecting it may be the other way round. Singleplayer doesn't have this problem.
[*] [b]Why[/b]: when two maps both have houses in the same area, two of them may end up with the same number, and the game treats them as one building.
[*] [b]After the fix[/b]: the roof disappears when you go in, and once you leave it behaves like any other house. Joining a server has one extra step, under a second with 12 maps.
[*] [b]Not affected[/b]: singleplayer, and servers with only the vanilla map.
[/list]
=== 🧰 Loot, mod settings & battery chargers
[h3]Loot Rarity changes only take effect after a server restart[/h3]
[list]
[*] [b]Symptom[/b]: an admin changes a category under Loot Rarity (Clothing, Food, Weapon and so on, 21 in all) in the in-game Sandbox Options and clicks Apply Changes. The new value is shown, but new loot still follows the old one until the server restarts.
[*] [b]After the fix[/b]: it takes effect right after Apply Changes. Nothing happens when you only change other settings.
[*] [b]Existing loot stays as it is[/b]: opened containers and houses someone has already been to don't change. The new value only affects places whose loot hasn't been generated yet, and later respawns.
[*] [b]Not affected[/b]: in singleplayer these settings always took effect right away.
[/list]
[h3]Jackets from some mods never spawn[/h3]
[list]
[*] [b]Symptom[/b]: a mod adds jackets to the shared vanilla jacket list (used by clothing storerooms, department stores and pawnshops), but not one of them ever appears, and no error is shown. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: they spawn at the chance the mod set. Vanilla jackets keep their set chances, but a container only holds so much, so mod jackets can take up some of the room.
[*] [b]Which mods[/b]: for example Spongie's Clothing, ClothesBOX and Vanilla Outfits Expanded. The clothes they add to other lists already spawned.
[*] [b]Existing loot stays as it is[/b]: go somewhere you haven't been yet, or wait for loot to respawn.
[/list]
[h3]Most crates and shelves in Rosewood's leather workshop are empty[/h3]
[list]
[*] [b]Symptom[/b]: most of the metal shelves and crates in the workshop are empty, and Large Leather (Crude) never shows up there. No error is shown. Happens in singleplayer and multiplayer.
[*] [b]After the fix[/b]: most of them hold leather, including Large Leather (Crude). The chance of Medium Leather (Crude) stays the same.
[*] [b]Existing loot stays as it is[/b]: if you have already been to that workshop in a save, its empty containers are not refilled. Wait for loot to respawn, or start a new save.
[*] [b]Map mods[/b]: maps that copied the vanilla workshop setup are fixed too.
[/list]
[h3]Mod settings reset to defaults after a restart, or all vanish at once[/h3]
[list]
[*] [b]Symptom[/b]: some mods' settings (ESC → Options → Mods) are back to defaults after a restart, or every mod's settings vanish at once. No error is shown.
[*] [b]When it happens[/b]: the main menu and your save enable different mods, and you press Apply or Accept in the main menu's options.
[*] [b]After the fix[/b]: settings that got glued together are split and applied again. If a mod loses all its settings, they are restored from a backup.
[*] [b]Without this mod in the main menu[/b]: Apply there still empties the settings, and they come back from the backup the next time you load into a game with this mod.
[*] [b]Settings file[/b]: Zomboid/Lua/ModOptions.ini, one set shared by every save and server.
[*] [b]Backup[/b]: Zomboid/mod_storage/minidoracatfixesfor42/ModOptions_MDFX_backup.ini. After upgrading from 42.22, the old backup in Zomboid/Lua/ is used until this one exists.
[/list]
[h3]Idle car battery chargers near a generator slow the game down[/h3]
[list]
[*] [b]Symptom[/b]: when a charger near a generator has no battery, or has one but is switched off, that area stutters and server load rises, with no error. The more chargers, generators and appliances, the worse.
[*] [b]How bad[/b]: at a base with 10 chargers and 10 generators, about 70% of a player's game memory allocation went to this.
[*] [b]After the fix[/b]: switched-off chargers no longer slow the game down. Charging, its sound and the battery level are the same as in vanilla.
[*] [b]Difference from vanilla[/b]: the generator's list of powered items now updates when you switch an appliance, add or remove an object, or load the area, just like at a base without a charger nearby.
[/list]
=== 🧰 Multiplayer: stronger server-side validation
The server checks the vanilla rules once more and refuses an action that doesn't meet them. Anything done from the vanilla menus works as before, and singleplayer is not affected.
[h3]Only accounts with the permission can use the health cheat (an admin feature)[/h3]
[list]
[*] [b]Who can use it[/b]: accounts with the health-cheat permission, on themselves and on others, as in vanilla.
[*] [b]Other accounts[/b]: always refused and nobody is changed, their own injuries included.
[*] [b]Malformed requests[/b]: refused without a server error.
[/list]
[h3]Sledgehammer destruction follows the vanilla rules[/h3]
[list]
[*] [b]Sledgehammer and distance[/b]: the character must carry a usable sledgehammer and be close enough to the target.
[*] [b]Safehouses[/b]: with "sledgehammer only in safehouses" on, the target must be in a safehouse you may use. In a safehouse you may not touch, nothing can be destroyed.
[*] [b]Refused targets[/b]: those on another floor, or that the vanilla cursor doesn't allow (trees, plants, items on the ground, ground-level floors and so on).
[*] [b]Sledgehammer destruction turned off on the server[/b]: refused. The vanilla right-click menu hides it for everyone, admins included.
[*] [b]Exempt[/b]: accounts with the build-cheat permission skip the safehouse and target checks. The sledgehammer and distance are skipped only while the character has the build cheat on.
[*] [b]Mods that replace the sledgehammer destruction code[/b]: the vanilla rules are checked there too.
[*] [b]Mods that let the cursor destroy more targets[/b]: the extra targets are refused. Mods that only adjust details (for example allowing basement walls) are unaffected.
[/list]
[h3]Take Engine Parts and Repair Engine follow the vanilla mechanics menu conditions[/h3]
[list]
[*] [b]Both need[/b]: you are out of the vehicle and next to the engine, carry a wrench that isn't broken, and have the Mechanics level this vehicle requires.
[*] [b]Take Engine Parts[/b]: the engine condition must also be above 10.
[*] [b]Repair Engine[/b]: the engine must not be fully repaired, and you must carry engine parts.
[*] [b]When refused[/b]: taking gives no parts and no XP. Repairing doesn't change the condition or use up engine parts.
[*] [b]Two players take parts from or repair the same engine[/b]: the one who finishes second is refused (for repairs, when the engine is already fully repaired).
[*] [b]The vehicle is driven away mid-action[/b]: you get no parts and nothing is repaired.
[*] [b]Admins[/b]: checked too, as in the vanilla menu.
[/list]
[h3]Vehicle actions follow the vanilla menu conditions[/h3]
[list]
[*] [b]Installing and uninstalling parts[/b]: you are out of the vehicle and next to the part, the part can be installed or uninstalled, and its tool and other requirements are met. A part to install must be in your main inventory and fit the slot.
[*] [b]Adding and siphoning fuel with a gas can[/b]: you are out of the vehicle and next to the fuel cap, with a suitable can on you. Siphoning also needs a rubber hose.
[*] [b]Inflating tires[/b]: you are out of the vehicle and next to an installed tire, with a tire pump on you.
[*] [b]Opening and closing windows, locking the doors[/b]: you must sit in that vehicle.
[*] [b]Smashing a window[/b]: you sit in that vehicle or stand next to that window.
[*] [b]Deflating tires[/b]: you are out of the vehicle and next to an installed tire.
[*] [b]Refueling from a gas pump[/b]: you are out of the vehicle and next to the fuel cap, and the pump is still there, had fuel at the start and is next to the vehicle. Modded fuel tankers are checked like a gas tank too.
[*] [b]Refueling from a gas pump, when refused[/b]: the server gives back to the pump what this refueling took from it. If it is refused only as it finishes, that player's game may take a little more. If the log shows could not send the server state back, the pump amount may not have been put back.
[*] [b]Hotwiring[/b]: you sit in that vehicle's driver seat with Electrical 1 and Mechanics 2, or have the Burglar trait. Features other mods build on the vanilla hotwire action (e.g. key making) are checked by those mods.
[*] [b]Dismantling a car wreck (burnt vehicle)[/b]: you are next to it and out of any vehicle, carry a welder mask, and the wreck is still there. When two players dismantle the same one at once, the one who finishes second is refused.
[*] [b]Opening a car door[/b]: you sit in that vehicle or stand next to it. How far still counts as next to it depends on the server's settings.
[*] [b]Repairing a lightbar[/b]: you are out of the vehicle and next to it, the lightbar isn't fully repaired, you have a lightbar in your main inventory, a working screwdriver and a high enough Mechanics level. When two players repair it at once and the first one already finished it, the second is refused.
[*] [b]The vehicle is driven away mid-action[/b]: installing or uninstalling parts, inflating, smashing a window and similar actions check your position at the end, so they don't happen if you are no longer beside it. Adding fuel from a gas can and siphoning check it at the start.
[*] [b]Two players install a part into the same slot[/b]: the one who finishes second is refused and keeps the part.
[*] [b]Mechanics-cheat permission[/b]: accounts with it install and uninstall parts as the vanilla menu allows them.
[*] [b]Other mods[/b]: modded vehicles' own install and uninstall requirements still apply. Modded fuel tankers that use the vanilla add fuel and siphon fuel actions are checked like a gas tank.
[/list]
[h3]Other vanilla commands follow the vanilla menu conditions[/h3]
[list]
[*] [b]Admin and debug tools[/b]: need the matching admin permission. Admins use them as before; for other staff roles, some debug options may show up in the menu but only work with that permission.
[*] [b]Things you can only do to yourself[/b]: the sender must be that player.
[*] [b]Things at hand[/b]: stoves and microwaves, emptying a trash can and watering need you within 8 tiles on the same floor.
[*] [b]Things beside a vehicle[/b]: hitching trailers and adjusting headlights need you in that vehicle or within 10 tiles of it. Long trailers still hitch from the driver's seat.
[*] [b]Things that can happen farther away[/b]: shooting out a car window, vehicles or zombies trampling crops and renaming an animal need you within 120 tiles east-west and 120 tiles north-south.
[*] [b]Emptying a trash can[/b]: the server must have TrashDeleteAll on, as for the vanilla button.
[*] [b]Old commands vanilla 42.23 no longer uses[/b]: only for admin permissions that can add items.
[*] [b]Other mods[/b]: a mod that uses those old vanilla commands for regular players is refused. Mods' own commands are not affected.
[/list]
[h3]Limits on the log lines players send[/h3]
[list]
[*] [b]Action and skill logs[/b]: ClientActionLog and PerkLog in the Logs folder are written as before. Their content comes from the player's game, so don't use it as the only evidence.
[*] [b]The server's own log files[/b]: don't take lines sent by players, admins included.
[*] [b]Log files a mod names itself[/b]: when sent from the player's side, the file name starts with FromClient_. Names can only use English letters, digits, spaces and _ - . up to 64 characters, and can't end with a dot or a space; others aren't written. Files written by server-side mods don't change.
[*] [b]New files[/b]: up to 3 per account and 20 for the whole server each time it starts. These don't come back until the server restarts.
[*] [b]Lines and characters[/b]: each account gets 600 lines at once, with 600 more every minute, and 500,000 characters, with 100,000 more every hour. Lines over the limit aren't written until some of it comes back.
[*] [b]Up to 4,096 characters per line[/b]: longer lines are cut and marked.
[/list]
=== ⚙️ Where fixes run & logs
[h3]How to check the log[/h3]
[list]
[*] [b]Files[/b]: server-console.txt on a dedicated server, console.txt for players' own games and singleplayer.
[*] [b]Search[/b]: every message from this mod starts with [MinidoracatFixes]. For one fix, search for the name in the table below.
[*] [b]Most fixes[/b]: log only the first time per start.
[*] [b]One line every time, up to 20 each[/b]: watering, leashing and the other animal actions, multiplayer deaths, placed bags, vehicles below the ground, outside the basement walls.
[*] [b]Multiplayer deaths[/b]: processed and ignored ones get 20 lines each.
[*] [b]Outside the basement walls[/b]: rescues in a row, less than 5 seconds apart, count as one.
[*] [b]The six server-side validation fixes[/b]: one line per refusal, up to 20 per connection. Taking engine parts, repairing the engine, door locks and the other vehicle actions are counted separately. The log lines players send also share a limit of 500 for the whole server.
[*] [b]Refused vehicle part work[/b]: the line names what was not met, such as the missing tool, items in the seat, someone sitting there or a missing key. It says cause unknown when a vehicle mod uses its own check.
[*] [b]Once a limit is reached[/b]: the fix keeps working, it just stops logging. On a server that runs for a long time, some counts start over.
[*] [b]Combining items[/b]: one line per pair of items, up to 8 pairs.
[*] [b]Bags used up by a recipe[/b]: one line per recipe, up to 20 recipes.
[/list]
[h3]Where each fix runs[/h3]
"Players" means each player's own game. "SP" is singleplayer.
[table]
[tr][th]Fix[/th][th]Runs on[/th][th]Search the log for[/th][/tr]
[tr][td]Animal corpses[/td][td]Server, SP[/td][td]MDFX_ButcherMeatRatio[/td][/tr]
[tr][td]Extra meat, stillborn young[/td][td]Server, SP[/td][td]MDFX_ButcherYieldCap[/td][/tr]
[tr][td]Petting[/td][td]Server[/td][td]MDFX_PetAnimalGuard[/td][/tr]
[tr][td]Milking[/td][td]Server, SP[/td][td]MDFX_MilkAnimalGuard[/td][/tr]
[tr][td]Watering[/td][td]Server[/td][td]MDFX_GiveWaterAnimalGuard[/td][/tr]
[tr][td]Leashing, tying, trailer, hand-feeding[/td][td]Server[/td][td]MDFX_AnimalCompleteGuard[/td][/tr]
[tr][td]Eggs[/td][td]Server[/td][td]MDFX_HutchGrabEggGuard[/td][/tr]
[tr][td]Chicken into a full hen house[/td][td]Server, SP[/td][td]MDFX_HutchFullGuard[/td][/tr]
[tr][td]Grabbing a chicken while carrying an animal[/td][td]Players, SP[/td][td]MDFX_HutchGrabOnce[/td][/tr]
[tr][td]Unloading animals from a trailer[/td][td]Server, players, SP[/td][td]MDFX_TrailerAnimalWaterGuard[/td][/tr]
[tr][td]Wrecked mail vans[/td][td]Server, players, SP[/td][td]MDFX_WreckAreas[/td][/tr]
[tr][td]Repairing tanks on modded trailers[/td][td]Server, SP[/td][td]MDFX_FixPartContent[/td][/tr]
[tr][td]Two-item jobs while carrying a heavy item[/td][td]Players, SP[/td][td]MDFX_EquipDropOnce[/td][/tr]
[tr][td]Combining items[/td][td]Server[/td][td]MDFX_ConsolidateDrainableGuard[/td][/tr]
[tr][td]Placing furniture[/td][td]Server[/td][td]MDFX_MoveablesActionGuard[/td][/tr]
[tr][td]Placed bag still worn[/td][td]Server, SP[/td][td]MDFX_StaleWornGuard[/td][/tr]
[tr][td]Heavy items from the ground[/td][td]Server, SP[/td][td]MDFX_HeavyFromGround[/td][/tr]
[tr][td]Used-up ingredients[/td][td]Server, SP[/td][td]MDFX_UsedUpIngredient[/td][/tr]
[tr][td]Wearing several items at once[/td][td]Server, SP[/td][td]MDFX_WearNoLocation[/td][/tr]
[tr][td]Bag used up by a recipe[/td][td]Server, SP[/td][td]MDFX_ConsumedContainerGuard[/td][/tr]
[tr][td]Farming save[/td][td]Server, SP[/td][td]MDFX_FarmingGosPrune, MDFX_FarmingClockBackup, MDFX_FarmingStallHeal[/td][/tr]
[tr][td]Fertilizing with nothing left[/td][td]Server, players, SP[/td][td]MDFX_FertilizeGuard[/td][/tr]
[tr][td]Curing mildew[/td][td]Players, SP[/td][td]MDFX_MildewCure[/td][/tr]
[tr][td]Re-sent crop data[/td][td]Server[/td][td]MDFX_FarmingSyncDedupe[/td][/tr]
[tr][td]Stall every 10 in-game minutes[/td][td]Server, SP[/td][td]MDFX_FarmingCheckPlantOnce[/td][/tr]
[tr][td]Crop errors on joining[/td][td]Players, SP[/td][td]MDFX_GosDuplicateNewGuard[/td][/tr]
[tr][td]Vehicle parked on crops[/td][td]Server, players[/td][td]MDFX_FarmingDestroyResync[/td][/tr]
[tr][td]Hen house shows as full[/td][td]Players[/td][td]MDFX_HutchNullSlotGuard[/td][/tr]
[tr][td]Dragged-down deaths[/td][td]Server, players[/td][td]MDFX_DeathSync[/td][/tr]
[tr][td]Dying while sprinting[/td][td]Server[/td][td]MDFX_SprintDeathGuard[/td][/tr]
[tr][td]Everyone sleeping[/td][td]Server[/td][td]MDFX_SleepThermoGuard[/td][/tr]
[tr][td]Hopping a railing[/td][td]Server[/td][td]MDFX_StaleFallGuard[/td][/tr]
[tr][td]Predator fish[/td][td]Server, players[/td][td]MDFX_FishingReelSync[/td][/tr]
[tr][td]Re-reading cooldown[/td][td]Server[/td][td]MDFX_LiteratureCooldown[/td][/tr]
[tr][td]Recipe clippings[/td][td]Server[/td][td]MDFX_RecipeClipping[/td][/tr]
[tr][td]Notebook locks[/td][td]Server, players[/td][td]MDFX_NotebookLock[/td][/tr]
[tr][td]Radio presets[/td][td]Server, players[/td][td]MDFX_RadioPreset[/td][/tr]
[tr][td]Vehicle below the ground[/td][td]Players[/td][td]MDFX_VehicleSinkGuard[/td][/tr]
[tr][td]Driving over corpses[/td][td]Players, SP[/td][td]MDFX_CorpseBumpGuard[/td][/tr]
[tr][td]Mechanics on trailers and burnt cars[/td][td]Players, SP[/td][td]MDFX_VehicleWalkFloorGuard[/td][/tr]
[tr][td]Doors locking halfway[/td][td]Server[/td][td]MDFX_LockDoorsGuard[/td][/tr]
[tr][td]Race car radio[/td][td]Server, players, SP[/td][td]MDFX_RaceCarRadio[/td][/tr]
[tr][td]Listening to a radio together[/td][td]Players[/td][td]MDFX_VehicleRadioReception[/td][/tr]
[tr][td]New windows[/td][td]Server, players, SP[/td][td]MDFX_WindowFaceGuard[/td][/tr]
[tr][td]Furniture moved many times[/td][td]Server, SP[/td][td]MDFX_MoveableNestGuard[/td][/tr]
[tr][td]Painted furniture[/td][td]Server, SP[/td][td]MDFX_PaintedMoveGuard[/td][/tr]
[tr][td]Fresh paint[/td][td]Server, client[/td][td]MDFX_PaintSync[/td][/tr]
[tr][td]Painted wooden doors, low fences and signs[/td][td]Players, SP[/td][td]MDFX_PaintDoorFence[/td][/tr]
[tr][td]Taking a sheet off a door[/td][td]Players[/td][td]MDFX_DoorSheetView[/td][/tr]
[tr][td]Hanging sheets in a row[/td][td]Players[/td][td]MDFX_AddSheetQueue[/td][/tr]
[tr][td]Removing sheets in a row[/td][td]Players, server[/td][td]MDFX_RemoveSheetQueue[/td][/tr]
[tr][td]Objects with missing pieces[/td][td]Server, SP[/td][td]MDFX_SledgehammerGuard vanilla left[/td][/tr]
[tr][td]Steel rods taken down[/td][td]Server, SP[/td][td]MDFX_MetalBarCondition[/td][/tr]
[tr][td]Outside the basement walls[/td][td]Players, SP[/td][td]MDFX_BasementVoidGuard[/td][/tr]
[tr][td]Black floors[/td][td]Players, SP[/td][td]MDFX_MissingFloorTexture[/td][/tr]
[tr][td]Roof stays on[/td][td]Players[/td][td]MDFX_BuildingRenumber[/td][/tr]
[tr][td]Loot Rarity[/td][td]Server[/td][td]MDFX_LootSettingsSync[/td][/tr]
[tr][td]Jackets from mods[/td][td]Server, players, SP[/td][td]MDFX_JacketDistribution[/td][/tr]
[tr][td]Leather workshop[/td][td]Server, players, SP[/td][td]MDFX_LeatherDistribution[/td][/tr]
[tr][td]Mod settings[/td][td]Players, SP[/td][td]MDFX_ModOptionsPersist[/td][/tr]
[tr][td]Battery chargers[/td][td]Server, players, SP[/td][td]MDFX_ChargerIdleGuard[/td][/tr]
[tr][td]Health cheat[/td][td]Server[/td][td]MDFX_HealthCheatPermission denied[/td][/tr]
[tr][td]Sledgehammer destruction[/td][td]Server[/td][td]MDFX_SledgehammerGuard refused[/td][/tr]
[tr][td]Engine[/td][td]Server[/td][td]MDFX_TakeEnginePartsGuard refused[/td][/tr]
[tr][td]Vehicle actions[/td][td]Server[/td][td]MDFX_VehicleActionGuard refused, or MDFX_LockDoorsGuard refused for door locks[/td][/tr]
[tr][td]Other vanilla commands[/td][td]Server[/td][td]MDFX_ServerCommandGuard denied[/td][/tr]
[tr][td]Log lines players send[/td][td]Server[/td][td]MDFX_ClientLogGuard denied[/td][/tr]
[/table]
=== ⚙️ What the log messages mean
[h3]Please report these[/h3]
[list]
[*] [b]NOT installed[/b]: that one fix is not active, and the others still work. Either a game update or another mod may have changed the same code.
[*] [b]NOT masking it[/b]: an error it doesn't recognize.
[*] [b]could not keep what a used-up container held[/b]: a recipe used up a bag and this time not everything inside could be kept.
[*] [b]MDFX_BuildingRenumber could not renumber the buildings[/b]: the fix failed this time, and the roof may stay on in some houses.
[*] [b]Part of the sledgehammer check is not running[/b]: could not run the extra server rule checks, could not read AllowDestructionBySledgehammer, could not check the safehouse permission, target-kind check skipped.
[*] [b]Part of the engine check is not running[/b]: could not check taking engine parts, could not check repairing the engine, could not find the engine area.
[*] [b]Part of the vehicle action check is not running[/b]: could not check, could not find the … area, could not run the part test.
[/list]
[h3]Other messages[/h3]
[list]
[*] [b]could not send the server state back[/b]: the refusal still holds. The values on that player's screen update at the next sync.
[*] [b]could not sync radio[/b]: syncing the race car radio failed.
[*] [b]A NOT installed line that says not vanilla[/b]: another mod rewrote butchering, crop sync, the regular crop check or the repeat trampling reports, so this one fix steps aside. No need to report it.
[*] [b]MDFX_ButcherYieldCap: a meat quality chance of …[/b]: the fix acted for the first time. This butchering gave only the pieces it rolled, with no extras.
[*] [b]MDFX_ButcherYieldCap: a … died at … times its full pregnancy[/b]: the fix acted for the first time. The mother died past her due date, and the stillborn young got the full-term size.
[*] [b]MDFX_MilkAnimalGuard: picked the next container[/b]: the fix kicked in for the first time. One container was full and the next one was used, which vanilla wouldn't do.
[*] [b]MDFX_MilkAnimalGuard: no suitable container left[/b]: nothing left could take milk (one holds water, for example), so milking stopped without pouring into it.
[*] [b]MDFX_MilkAnimalGuard: NOT choosing containers[/b]: until the next start, containers are picked the vanilla way. With "another mod", a different mod changed milking, no need to report it. With "does something new", the game was updated, please report it.
[*] [b]far-future nextGrowing check disabled[/b]: most likely another mod changed the growing schedule. Stuck crops are then found only by their last watering time.
[*] [b]MDFX_SleepThermoGuard disabled: something else …[/b]: another mod also adjusts the body temperature calculation, so this fix stays off until the next start.
[*] [b]MDFX_VehicleRadioReception disabled[/b]: vanilla's own refresh schedule is used for this connection.
[*] [b]MDFX_FishingReelSync: a fish bit while …[/b]: the fix acted for the first time. A fish bit while a player was reeling in, and the server counted it as reeling.
[*] [b]MDFX_FishingReelSync stopped reporting, could not look up …[/b]: the state of the line couldn't be read, so vanilla's own check is used.
[*] [b]MDFX_LiteratureCooldown: … was read again within the sandbox cooldown[/b]: the fix acted for the first time. Someone re-read the same title within the cooldown, and this time it had no effect.
[*] [b]MDFX_LiteratureCooldown could not check the player's reading record[/b]: the record couldn't be read, so the effect was given as in vanilla.
[*] [b]MDFX_RecipeClipping: taught …, added … recipe(s)[/b]: the fix acted for the first time. Someone learned a dish from a clipping, or a returning player got the ones read earlier.
[*] [b]MDFX_RecipeClipping: … left as is[/b]: the name on the clipping fits more than one dish, or another mod added the recipe. Vanilla handling was kept.
[*] [b]MDFX_NotebookLock: stored a notebook lock change[/b]: the fix acted for the first time. The server stored a notebook lock.
[*] [b]MDFX_NotebookLock refused[/b]: the change didn't meet the conditions, so nothing was changed. Up to 5 lines per connection.
[*] [b]MDFX_RadioPreset: stored a radio channel list[/b]: the fix acted for the first time. The server stored a radio's presets.
[*] [b]MDFX_RadioPreset refused[/b]: the change didn't meet the conditions, so nothing was changed. Up to 5 lines per connection.
[*] [b]MDFX_RadioPreset did not send a channel list[/b]: a preset name is longer than 128 characters, so vanilla handling was kept. Shorten the name and save it again.
[*] [b]MDFX_HutchFullGuard: the hen house at … had no free place left[/b]: the fix acted for the first time. There was no free place, so the chicken stayed in the player's hands.
[*] [b]MDFX_HutchFullGuard could not check the hen house[/b]: checking for a free place failed, so vanilla handling was used this time.
[*] [b]MDFX_HutchFullGuard could not show that the hen house is full[/b]: the message above the character didn't appear. The chicken still stays in your hands.
[*] [b]MDFX_HeavyFromGround: picked … up from the ground[/b]: the fix acted for the first time. Someone took a heavy item straight from the ground.
[*] [b]MDFX_HeavyFromGround: did not equip …[/b]: nothing was moved this time. The line gives the reason: someone else took it first, it is gone, another player carries it, or the player may not take it from there.
[*] [b]MDFX_FertilizeGuard: skipped a crop …[/b]: the fix acted for the first time. There was no fertilizer left for that crop, so it was skipped.
[*] [b]MDFX_FertilizeGuard NOT installed on the farming menu[/b]: another mod rewrote the fertilize menu, so the cursor is up to that mod. The server still checks. No need to report it.
[*] [b]MDFX_UsedUpIngredient: removed a used-up ingredient …[/b]: the fix acted for the first time. It removed an ingredient that was already used up.
[*] [b]MDFX_UsedUpIngredient: could not check the used ingredient[/b]: checking the ingredient failed, so vanilla handling was used this time.
[*] [b]MDFX_MildewCure NOT installed[/b]: another mod rewrote the mildew treatment menu, so it is up to that mod. No need to report it. If you have no such mod, please report this line.
[*] [b]MDFX_WearNoLocation: skipped …[/b]: this type of item can't be worn and was skipped. If it should be wearable, tell the author of the mod that adds it.
[*] [b]MDFX_ConsumedContainerGuard … put them back[/b]: where the items from the bag went. in the container it was in is the container that held the bag, on its square is the ground where the bag was, in the player's main inventory is your main inventory.
[*] [b]Unable to resolve container location[/b]: a vanilla message. It doesn't affect the result of the used-up-bag fix.
[/list]
=== ⚙️ Log messages: furniture, buildings, loot, vehicles and deaths
[list]
[*] [b]MDFX_MoveableNestGuard: dropped the leftover records of earlier moves from …[/b]: the fix acted for the first time. It dropped what earlier moves had left on a piece of furniture; the furniture itself is unchanged. Normal once the same piece has been moved a few times.
[*] [b]MDFX_MoveableNestGuard could not check the saved furniture data[/b]: cleaning up the old records failed, so vanilla handling was used this time. The furniture is moved as usual.
[*] [b]MDFX_PaintedMoveGuard: put the paint back on …[/b]: the fix acted for the first time. The furniture was placed in the colour it was painted.
[*] [b]MDFX_PaintedMoveGuard could not note the paint colour / could not put the paint back[/b]: handling the colour failed, so vanilla handling was used this time. The furniture is moved as usual.
[*] [b]MDFX_PaintSync: sent the new colour of …[/b]: the fix acted for the first time. The server sent the fresh colour to the players nearby.
[*] [b]MDFX_PaintSync is turned off by …[/b]: the server owner turned this fix off, so painting works as in vanilla.
[*] [b]MDFX_PaintSync could not send / could not show a new colour[/b]: the colour didn't show right away this time. The paint is saved, and it appears after you go far away and come back.
[*] [b]MDFX_PaintDoorFence: showing the paint on …[/b]: the fix acted for the first time. A painted wooden door or low fence shows its colour.
[*] [b]MDFX_PaintDoorFence: gave a … sign its blue value back[/b]: the fix acted for the first time. The sign uses the real colour of the paint.
[*] [b]MDFX_PaintDoorFence is turned off by …[/b]: you turned this fix off, so painting looks as in vanilla.
[*] [b]MDFX_PaintDoorFence NOT installed: only checked against game version …[/b]: the game was updated, and this fix stays off until it has been tested again.
[*] [b]MDFX_PaintDoorFence turned itself off after an error[/b]: doors and fences look like bare wood again. Restarting the game tries once more. Please send me the log file.
[*] [b]MDFX_HutchGrabOnce: queued one drop instead of two …[/b]: the fix acted for the first time and removed the repeated drop.
[*] [b]MDFX_HutchGrabOnce is turned off by …[/b]: you turned this fix off, so it works as in vanilla.
[*] [b]MDFX_HutchGrabOnce turned itself off after an error[/b]: this part works as in vanilla again. Restarting the game tries once more. Please send me the log file.
[*] [b]MDFX_EquipDropOnce: the heavy item in hand was already queued …[/b]: the fix acted for the first time and removed the repeated drop.
[*] [b]MDFX_EquipDropOnce is turned off by …[/b]: you turned this fix off, so it works as in vanilla.
[*] [b]MDFX_EquipDropOnce turned itself off after an error[/b]: this part works as in vanilla again. Restarting the game tries once more. Please send me the log file.
[*] [b]MDFX_DoorSheetView: redrew the view through a door …[/b]: the fix acted for the first time. It redrew what you see through a door after its sheet came off.
[*] [b]MDFX_AddSheetQueue: kept the action queue …[/b]: the fix acted for the first time. The actions behind a sheet carried on.
[*] [b]MDFX_RemoveSheetQueue: kept the action queue …[/b]: the fix acted for the first time. The actions behind a removed sheet carried on.
[*] [b]MDFX_RemoveSheetQueue: a curtain was already down …[/b]: in the server's log. Two players finished removing the same sheet at the same moment, and only one sheet was given.
[*] [b]MDFX_DoorSheetView / MDFX_AddSheetQueue / MDFX_RemoveSheetQueue is turned off by …[/b]: you turned this fix off, so it works as in vanilla.
[*] [b]MDFX_DoorSheetView / MDFX_AddSheetQueue / MDFX_RemoveSheetQueue turned itself off after an error[/b]: this part works as in vanilla again. Restarting the game tries once more. Please send me the log file.
[*] [b]MDFX_MetalBarCondition: gave back metal bars at condition …[/b]: the fix acted for the first time. Someone took steel rods down and got them back by the health that was left.
[*] [b]MDFX_MetalBarCondition could not work out the condition[/b]: the condition couldn't be worked out, so vanilla handling was used this time.
[*] [b]MDFX_BuildingRenumber renumbered the buildings of …[/b]: the fix worked, one line each time you join a multiplayer server that has two or more map folders. It gives the number of map folders and the milliseconds it took.
[*] [b]MDFX_LootSettingsSync loot settings changed while the server was running[/b]: the fix acted for the first time. The server now uses the new Loot Rarity.
[*] [b]MDFX_LootSettingsSync disabled: …[/b]: another mod may have replaced this step or written an invalid value. Until the next start it works as in vanilla, so Loot Rarity changes need a restart.
[*] [b]MDFX_JacketDistribution removed a stray number[/b]: the fix worked; one line when a world loads. The number after it is how many mod items can spawn again, 0 when no mod adds any. In multiplayer, go by the server's line.
[*] [b]MDFX_LeatherDistribution renamed 4 loot entries[/b]: the fix worked; one line when a world loads. In multiplayer, go by the server's line.
[*] [b]MDFX_TrailerAnimalWaterGuard: the square behind … is water[/b]: the fix acted for the first time. The back of the trailer was over water, so the animal stayed in it.
[*] [b]MDFX_TrailerAnimalWaterGuard could not check the square[/b]: checking the square behind the trailer failed, so vanilla handling was used this time.
[*] [b]MDFX_WreckAreas: added the missing part positions to 4 …[/b]: the fix is active, one line each time you enter a world.
[*] [b]MDFX_WreckAreas NOT installed on …[/b]: another mod replaced that van, so it follows vanilla. No need to report it. If you have no such mod, please report this line to me.
[*] [b]MDFX_VehicleWalkFloorGuard sent the player to …[/b]: the fix acted for the first time. The character looked for a spot on the vehicle's floor. "no free side" at the end means all four sides of the vehicle were blocked.
[*] [b]MDFX_VehicleWalkFloorGuard could not work out the spots[/b]: the spots around the vehicle couldn't be worked out, so vanilla handling was used this time.
[*] [b]MDFX_DeathSync processed a death the server missed[/b]: the server caught up on a death.
[*] [b]MDFX_DeathSync ignored a death report[/b]: the character spawned less than 30 seconds ago, so it was skipped. It may be a late message from before a respawn, or a real death.
[*] [b]MDFX_SprintDeathGuard let a character who died while sprinting fall down[/b]: someone died while sprinting. Their sprint was cancelled so the character falls as usual.
[*] [b]MDFX_SprintDeathGuard gave sprinting back to a revived character[/b]: they were revived before they finished falling, so they can sprint again.
[/list]
=== ⚙️ Who is the player in a refusal line?
[list]
[*] [b]Identify players by SteamID[/b]: the name comes from the client.
[*] [b]The SteamID in these lines is approximate[/b]: the server's Lua can't read the full number.
[*] [b]Exact number for the health cheat[/b]: the *_cmd.txt line from the same second in the server's Logs folder.
[*] [b]Exact number for the sledgehammer, engine, vehicle actions, other vanilla commands and log lines[/b]: the player's fully connected line in *_user.txt.
[*] [b]A health cheat denied line isn't always a cheater[/b]: an admin using it on split-screen player 2–4, or a player's game answering after more than 30 seconds, is logged as denied too. Check *_cmd.txt for an admin's player.onHealthCheat shortly before.
[*] [b]One or two too far lines for other vanilla commands aren't always a cheater[/b]: they also appear right after a teleport, when you walk away as your own zombie after dying, or when you walk away with the rename window open.
[/list]
=== ⚠️ Known limitations
[h3]Animals and crops[/h3]
[list]
[*] [b]Broken animal corpses[/b]: there are other error spots in the player's game (e.g. the trailer menu), not covered.
[*] [b]Loading an animal into a trailer from your hands[/b]: the error made while the server thinks you hold an animal isn't covered.
[*] [b]Log lines for watering and the other animal actions[/b]: there is no animal ID when the server can't find the animal. When watering can't find the water container, the line gives the animal type and online ID.
[*] [b]Hen houses[/b]: an empty slot that holds a dead chicken isn't cleared, so the hen house may still show as full.
[*] [b]While crops are moved out of the save[/b]: dead and rotten crops pause their slow change to the trampled look until someone returns.
[*] [b]What gets trimmed from the save[/b]: only areas loaded and unloaded since this start. Plots trampled before sowing never move out.
[*] [b]Crop sync[/b]: traps and campfires aren't covered.
[*] [b]Vehicle parked on crops[/b]: right after a crop is hit, before the server's state reaches your game, it is reported as in vanilla (usually for a frame or two).
[*] [b]Vehicle doors[/b]: they can error in singleplayer too, but only multiplayer servers are handled for now.
[/list]
[h3]Multiplayer[/h3]
[list]
[*] [b]Notebook locks[/b]: they stop ordinary players, not someone with a modified game. Admins can only read a notebook locked by someone else (vanilla behavior).
[*] [b]Dragged down on a very slow connection[/b]: the first respawn may still be black. Reconnect and make a new character. The body stays where you died.
[*] [b]Dragged down within 30 seconds of spawning[/b]: not handled, so you get vanilla's black screen.
[*] [b]Dying while hopping a fence or climbing a rope or window[/b]: whether that also leaves no body hasn't been tested. Only sprinting is handled for now.
[*] [b]Everyone sleeping[/b]: three or more players sleeping together were not tested in game.
[*] [b]Sleeping outdoors at 35°C or hotter[/b]: the first-level hyperthermia icon may show, but you are not woken (vanilla behavior).
[*] [b]Hopping a railing[/b]: it doesn't fix why your game froze. A freeze while climbing through a window is probably the same problem, not tested in game.
[*] [b]Roof stays on[/b]: houses that two maps put in the same spot, overlapping each other, aren't handled, so their roof may still stay on.
[*] [b]Vehicle below the ground[/b]: it doesn't stop the drop itself. Only vehicles your game is simulating are handled: the one you drive, or one you just hit. Squares without a floor (e.g. the map edge) aren't handled either.
[*] [b]A vehicle already stuck below the ground with no driver[/b]: the server has to reload it from the save before vanilla pulls it back up. Relogging may not help.
[*] [b]With the vehicle fix of Minidoracat JavaPatch installed too[/b]: a vehicle it already put back isn't moved again by this mod.
[/list]
[h3]Items, buildings and settings[/h3]
[list]
[*] [b]Placed bag still worn[/b]: if you place an item less than a second after putting it on, in rare cases it stays until you relog.
[*] [b]New windows[/b]: they still can't switch faces. Windows from a north or south wall only fit north or south walls, those from a west or east wall only west or east walls. Pointing one at the other kind of frame isn't red, but clicking does nothing (vanilla behavior).
[*] [b]Furniture with missing pieces[/b]: only the sledgehammer is fixed. It still can't be picked up or disassembled, and it doesn't disappear when it is broken.
[*] [b]Large stations with missing pieces[/b]: those that hold crafting equipment or fluids (the kind built from the build menu) aren't handled and still can't be destroyed.
[*] [b]Black floors[/b]: only the 14 solid floors are replaced. Edge pieces over other floors, two tiles whose original color couldn't be found, wooden floor overlays and a few objects that mods create in code may stay black.
[*] [b]Loot Rarity[/b]: items generated within about 0.1 seconds of clicking Apply Changes may still follow the old value.
[*] [b]Mod settings backup[/b]: it exists only after the settings were read successfully once. It restores whole missing mods, not individual settings.
[*] [b]If the backup is empty or damaged[/b]: a new one is started from your current settings, with nothing for you to do. The damaged file is kept in the same folder as ModOptions_MDFX_backup_damaged.ini (an empty one isn't). Don't just delete the backup, or old values can come back.
[*] [b]To reset everything[/b]: quit the game, then move Zomboid/Lua/ModOptions.ini and ModOptions_MDFX_backup.ini from both the new and the old location somewhere else.
[*] [b]If you also use Minidoracat UI[/b]: also move the ModOptions_*.ini files out of Zomboid/Lua/MinidoracatUI/ and Zomboid/mod_storage/minidoracatuifor42/MinidoracatUI/. Don't move the whole folders.
[/list]
=== ⚠️ Before removing this mod
[h3]Protect your plots first[/h3]
[olist]
[*] Back up your save.
[*] With this mod still enabled, go back to every plot you want to keep.
[*] Carry a tool that can plow, then right-click > Crops > Remove to clear trampled and harvested crops.
[*] Save and quit (on a server, shut it down normally), then remove this mod.
[/olist]
[h3]What happens after removal[/h3]
[list]
[*] [b]Trampled and harvested crops you didn't clear[/b]: if they are still temporarily out of the save when you remove the mod, the farming menu may not find them, so they can't be cleared and those plots can't be plowed.
[*] [b]Just visiting once isn't enough[/b]: after you leave, crops may be moved out of the save again.
[*] [b]Dead and rotten crops[/b]: not affected. Vanilla registers them again by itself.
[*] [b]Farming clock[/b]: if the farming save is wiped again after removal, the clock resets to zero.
[*] [b]Other fixes[/b]: vanilla behavior returns, and so do the original bugs.
[/list]
=== ❓ FAQ
[h3]Do I need CleanUI or another mod first?[/h3]
[list]
[*] No, this mod has no requirements.
[*] CleanUI v2.7.9 fixed the inventory and loot windows that wouldn't open by itself. This mod detects that and stays out of the way.
[/list]
[h3]How do I know the fixes are working?[/h3]
[list]
[*] Normally every start logs one line with MDFX_FarmingCheckPlantOnce installed. It means the faster crop check is active. Look in server-console.txt on a dedicated server and console.txt in singleplayer.
[*] Without that line, the mod as a whole can still be working. When another mod rewrote the same code, only this one fix steps aside.
[*] Most fixes log only when they catch a problem. To look for one of them, see "Where fixes run & logs".
[/list]
[h3]Does load order matter?[/h3]
[list]
[*] Usually not. If a later mod replaces the same vanilla code, most fixes attach again at startup and keep its changes.
[*] Crop sync, the regular crop check and the repeat trampling reports are exceptions and step aside.
[/list]
[h3]Items on corpses (e.g. a red digital watch) can't be picked up or transferred?[/h3]
[list]
[*] That isn't covered and hasn't been investigated yet.
[*] Please report it on GitHub Issues with the item name, a screenshot and the log from that moment, and say whether pure vanilla does it too.
[/list]
[h3]Where did an older fix go?[/h3]
[list]
[*] [b]Fixed officially (Build 42.21)[/b]: actions stuck when a tool breaks on its last swing, and players near a player-built house kicked to the main menu after it was changed. The check for the second one is still there; search the log for MDFX_StaleRoomGuard.
[*] [b]Fixed officially (Build 42.22)[/b]: being kicked to the main menu when leaving a hen house.
[*] [b]Fixed officially (Build 42.23)[/b]: reloading that did nothing with a flashlight in hand and a bandolier on, or with a shoulder holster and no bandolier; and a server error when the clothing you were changing was already gone. Both checks are still there; search the log for MDFX_ReloadSpeedGuard and MDFX_ClothingExtraGuard.
[*] [b]Removed, no longer maintained[/b]: animal corpses that couldn't go on a trailer, and debris of multi-tile furniture.
[/list]
=== 💬 Reporting
[list]
[*] [b][url=https://github.com/Minidoracat/MinidoracatFixesFor42/issues]GitHub Issues[/url][/b]: report new vanilla bugs or problems with this mod, with the steps and the error from the log.
[*] [b][url=https://discord.gg/Gur2V67]Discord community[/url][/b]: you can also talk about it here.
[*] [b][url=https://github.com/Minidoracat/MinidoracatFixesFor42/blob/main/docs/fixes.md]Fix list (docs/fixes.md)[/url][/b]: the cause, method and verification of every fix are public on GitHub.
[/list]
