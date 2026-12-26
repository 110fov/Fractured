# HANDOFF 2 (2026-12-25) - read after HANDOFF.md

Done and ticked in FRACTURED_QUEUE.md: parts 43-87, 100, 105. Never git push.

## In progress: parts 88 + 90 (hands / feet / stumps). NOT ticked yet
Built: 6 stump models, 4 hand gibs, 4 foot gibs (content 2, models/fractured/limb_stump_*, gib_hand_*, gib_foot_*; made by tools_2/limb_make.ps1 + MdlLimb.cs).
New Lua: lua/homigrad/sh_limb_cut.lua, lua/homigrad/cl_stumps.lua. Originals of all edited files: backup_hands_feet_stumps_2026-12-25.
Seen in game (bots, lying down): hand and foot come off, gibs spawn, the wound closes the limb end.
Left to do:
- the wound sits a little too far out at the wrist (small gap to the sleeve): cl_stumps.lua, "pos = ends - fwd * (r * 0.12)", and Measure needs 12 points but most joints only give 6-13 (widen the -2.6..0.4 range)
- not looked at yet: arm and leg stumps up close, the gib models up close, standing / walking / animations / dead bodies, first person, both prosthetics
- not tried yet: real hits (blade on a hand, bullets, blast, crush), losing the arm after the hand, admin menu and abuse panel buttons, the new thoughts in Homicide, Russian lines
- then tick: queue lines 557-559 and 571

## Next, in order
89, 91, 92, 93, 94, 95, 96, 97, 98 (pig picture is in tools_and_pending.zip), 101, 102, 104, 106, 107, 108, 109, 112, then the leftovers in HANDOFF.md section 3.

## Test set-up
- Test addon moved out of the game to claude_handoff/zz_claude_test: move it back to garrysmod/addons for testing, and out again at the end.
- garrysmod/data/claude_test can be deleted at the end.
- sv.db was put back to before the tests (sv.db.before_tests_2026-12-25). Tests give XP / money: copy sv.db first, restore after. sv.db.after_tests is the copy with the test XP.
- Test settings were put back. abl_liquid_v19 / abl_liquid_p20 were not checked.
- tools_2 = this session's scripts, tools_2/sp = the older ones they load (paths inside point at the temp folder).

## Not tested in finished parts (needs real players)
Beatdown: late joiner, real players, small / big maps, Russian lines by eye. Own sounds go to sound/beatdown/<slam|title|kill|teamout|drop|spawn|count|fury|charge|fight|win|place>.mp3
83 Lunatic Invasion: real players' barricading, big map, late joiner. 85, 84, 100: two real players.

## 26 Dec 2026, end: everything on the list is done

All 279 bullets of FRACTURED_QUEUE.md are ticked. GitHub folder and Fractured-main are identical (0 differing Lua files). Nothing was committed or pushed.

Last stretch (backups: `backup_tzp_2026-12-26`, `backup_leftovers_2026-12-26`):
- Puke: plain yellow, no food bits; on the screen the blood pictures in yellow (`content 2/materials/fractured/puke`).
- Face wipe: flat palm, body moves along (`hg.FaceWipeHands`, `hg.FaceWipeBody` in cl_screen_blood.lua, hook in cl_item_hands.lua). The nose wipe stays a fist, that was asked for in an earlier part.
- TZP (`weapon_tzp.lua`, `sh_tzp.lua`): new idle (rest, look at the label, weigh it), no flip; empty press with thumb and puff (`EmptyAt`); `Z.FADE` 8 (was 3), comedown `20 + peak * 6` s (was `6 + peak * 3`); no squint while high (`cl_eyes.lua`); in the loot of Homicide and its variants, Fractured, Hide and Seek, Lunatic Invasion, School Shooter, Overstimulated, Pathowogen, Coop, medical boxes.
- `hg_chat_bridge.lua` no longer calls chat.AddText on the server (net `hg_rp_line`, `cl_chat_bridge.lua`). Neighborhood War HUD waits for its blocks.

Still open, on purpose:
- `hg.QueuePainScream` does not exist; every call checks for it, so nothing breaks, but broken bones make no scream through it.
- Done: the old `modes\Gun_Game` (fully overwritten by `modes\gungame`) was moved to `backup_old_Gun_Game_mode_2026-12-26`, out of both places.
- `vomit6.mp3` (music) is unused but still in the sound content.

Test addon and `data\claude_test` removed, save and settings restored from `before_tests_evening`. To test again copy `claude_handoff\zz_claude_test` back into addons.

Brawl (backup `backup_brawl_deathhook_2026-12-26`): the backup death counter hooked "Player Death", which never runs. Now "PlayerDeath". Nearly every death is `ply:Kill()`, which names the victim as the killer; that is turned into nil so the kill goes to whoever did the damage. 9 deaths tested in a round, each counted once.


## 26 Dec 2026, morning: third list (parts 122-149) is done

Every bullet of FRACTURED_QUEUE.md is ticked except two marked [!] (355 ticked, 2 noted). GitHub folder and Fractured-main are identical (1831 files). Nothing was committed or pushed. Content: 1.63 / 1.54 / 1.92 GB, so new sounds go into content 2.

The two [!]:
- 130, voice chat on TZP: done 26 Dec, see "Voice module" at the end.
- 138, Remorse models for split bodies: remorseism-main.zip arrived with 0 bytes. Own models are used.

Part 148 in short:
- sh_kick_charge.lua (server), cl_kick_charge.lua (bodies: Stage, KickChargePose, Strike SIDE/ROUND, Sweep, Spin), cl_kick_pose.lua (KickYaw locks the direction of a kick, Face turns the body to it), cl_walk_pose.lua (turning steps, quieter walking).
- Tap = normal kick, held = side kick, held to the end (4 s) = roundhouse, held with A or D and free hands = spinning hook kick, crouched = leg sweep.
- Roundhouse on the head: knocked out 7-13 s, skull +0.4-0.62 (the second one breaks it), jaw damage. Side kick into the side: ribs and much more pain than from the front.

To test again: copy claude_handoff\zz_claude_test into garrysmod\addons, scripts are in claude_handoff\tools_2 (paths inside point at temp folders), their game files in tools_2\gamedata. Save and settings from before the tests: before_tests_26dec_2 (restored). State after the tests: after_tests_26dec_2.

Not translated to Russian yet: pull-out prompt, foam lines, new Neighborhood War lines, MOTD text, rip-link lines, new melee instructions, the kick labels (SIDE KICK, SPINNING HOOK KICK, ROUNDHOUSE).

Not tested: real second player for any of it, dedicated / full server, sounds by ear, other maps.

## Voice module (26 Dec 2026, part 130 and 150)
- What: `lua/bin/gmsv_eightbit_*.dll` rebuilt from source. Source, licence (LGPL-2.1), build script, tests: `claude_handoff/voice_module`. Samples to listen to: `voice_module/listen`.
- Lua: `lua/homigrad/sv_voice_fx.lua` decides who sounds how and to whom (mask, water, radio, signal 1-4). Radio routes come from `weapon_walkie_talkie.lua` and `sh_combine.lua` (V.route), are stored in `sv_comunication.lua` (V.Route). TZP pitch: `sh_tzp.lua`.
- GMod only loads modules from `garrysmod/lua/bin`, NOT from an addon's lua/bin (tested). The host copies the file there. Players need nothing.
- The game asks PlayerCanHearPlayersVoice only every 5 seconds (measured). The module calls V.Ask at the first word and 5 times a second while somebody talks, so rules, radio beeps and sounds follow at once. `V.asking` is true then (the broken jaw does not hurt more because of it).
- GMod's update of 22 Dec 2026 broke the shipped win64 module (function not found, gas mask and furry voices were dead too).
- Replaced: all scattered eightbit.EnableEffect calls (sv_equipment, sh_utility, sh_combine, sh_metrocop, sh_furry), the old one-pole mask sound, the furry filter on Combine and Metrocop (was marked placeholder, they get the gas mask now). Originals: `claude_handoff/backup_voice_module_2026-12-26`.
- Tested in game (win64): 18 listener situations with bots, two talkers, round end, death, no module, real Homicide round, no Lua errors. win32: only loaded and compared outside the game (gmod.exe always switches to 64-bit here). Linux: only built. Not tested: a real microphone, a real second player, how it sounds by ear.
- Bots never count as listeners in the engine: `hg.VoiceFx.askBots = true`. The workshop addon "Custom ULX Commands" mutes bots until `bot.cantalk = true`.

## Content folders (26 Dec 2026)
- Keep every one under 2.0 GB counted in decimal (2,000,000,000 bytes), not only under 2 GiB. `sound/fractured` moved from the sound content to `fractured content 2`; Glide presets (`data_static`) are in content 2, the gamemode pictures in `fractured content`.
- Fractured-main holds only Lua, plus `gamemodes/zcity/zcity.txt` (the game needs it to know the gamemode) and LICENSE. Do not copy other files of the GitHub folder there. What was taken out: `claude_handoff/backup_main_only_lua_2026-12-26`. The gmsv_eightbit files are only in the GitHub folder's lua/bin and the game's own garrysmod/lua/bin.

## Workshop addons (26 Dec 2026)
- The user's server has a workshop collection that players subscribe to. Do not add workshop addons to loader.lua and do not copy workshop models into the content folders (was started, undone on request).
