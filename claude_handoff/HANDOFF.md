# Handoff: Fractured (GMod ZCity fork), 25 Dec 2026

You are taking over work that another Claude session was doing for the same user on the same PC. This file is written to stand on its own.

## 1. What the user asked for

One huge request (25 Dec 2026, about 110 paragraphs, split into 258 items).

- **Checklist with the user's exact words:** `C:\Users\Dante\OneDrive\Documents\GitHub\FRACTURED_QUEUE.md`. One `## Part N` per paragraph, the exact words after a `> ` line. `[ ]` open, `[x]` made but not seen in game, `[T]` made and tested in game. Count now: 110 `[T]`, 2 `[x]`, 146 `[ ]`.
- **Raw text of the request:** `request.txt` (in the tools zip, see section 4).
- Some items still marked `[ ]` are already written. See section 3.

What the user said about how to do it:

- "Don't dumb down what I say and shorten it and try and simplify it in your own words. Use my exact words as reference when making things. Go step by step, making each feature in order as efficiently as possible, making token usage efficient, making the limit efficient. If you reach my 5-hour limit, that is fine. You could just continue when it resets."
- "Make sure everything in this prompt is made. Don't skip anything just because it might be small or not detailed enough."
- "I just want every little thing to be its own section on the queue, its own bullet point".
- "I want all features to be tested, actually. But I want this [injection animations] to be tested especially…"
- They left swarming up to the session; the decision was no swarm of agents, one feature at a time.

Standing constraints, in their words:

- "We work here, you have permission to edit github folder by adding things too but do not push updates. we work on "fractured" my fork of gmod zcity" (the two places are listed in section 2). So: no git push. No commits were made either.
- "can you start pushing updates to the fractured main folder too?" This means copying changed files to the Fractured-main folder, not git.
- "remember keep all content folders under 2 gb" and "fractured main should only contain luas".
- "Do NOT port … Self Harm, Depression" from Remorse, and "Please ensure you backup and name everything removed".
- Asked whether the game may be opened for tests, they answered "Yes, any time". They also gave "full permission to take control of my PC, access any folders you need…".
- UI must not look "vibe coded"; decode text and animations are wanted. Use the existing `hg.Kit`.
- No silly fist idle gestures. Names in the mod stay neutral, with no references to real people.
- They like short, plain answers that say honestly what was and wasn't tested.

**Part 83, the invasion mode.** The user wants it called "Poopjeet Invasion" and said: "make the gamemode still called poopjeet invasion but do not use the indian playerclass then, instead make them lunatics". The previous session declined that name because it is an ethnic slur, uses "Lunatic Invasion" instead, and told the user so. They have not picked another name. Attackers are LUNATICS. The mode is not built yet.

## 2. Places

- Source: `C:\Users\Dante\OneDrive\Documents\GitHub` (called `$g` in the tools)
- Live addon: `D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\Fractured-main` (`$m`), Lua only
- Content addons, next to it: `fractured content` (about 1669 MB), `fractured content 2` (about 1475 MB, new things go here), `fractured sound content` (about 1966 MB, nearly full)
- Git, used read-only: `C:\Users\Dante\AppData\Local\GitHubDesktop\app-4.0.0\resources\app\git\cmd\git.exe`
- Notes from earlier sessions: `C:\Users\Dante\.claude\projects\C--Users-Dante-OneDrive-Documents-GitHub\memory\` (start with `MEMORY.md`)
- Full transcript of the previous session, for exact details: `C:\Users\Dante\.claude\projects\C--Users-Dante-OneDrive-Documents-GitHub\64e5c329-e370-43ce-91a1-2fac3fcc12ae.jsonl`
- Backups of originals: `backup_*` folders in the GitHub root
- Files the user supplied: `C:\Users\Dante\Downloads\epic_impact_frames_3720428246\` (parts 71 and 87), `C:\Users\Dante\Downloads\scrapeloop.mp3` and `sv_scrape.lua` (part 77). Pictures from the request are in the zip under `images`: a branch held in two hands (part 85), a pig with a banana (part 98 jumpscare), a pullout drawing.

## 3. Where things stand

### The important part: 95 changed or new files are only in the GitHub folder

The user's own game has been running since 13:22 on 25 Dec. Files in Fractured-main reload live into it, so everything since part 44 was written to the GitHub folder only. The originals and the list of waiting files are in the `pending` folder. At handoff every waiting original still matched Fractured-main, and every waiting file existed in the GitHub folder. `Pub-F` copies them over and skips any file that has changed there.

All of these passed an offline compile check. **None has been seen or heard in game.**

| Part | What was made | Test commands |
|---|---|---|
| 44, 45, 105 | Bandage wrapping and minigame | `bandage_wrap_test`, `hg_bandage_minigame` |
| 46 | Tooth spitting | `toothspit_test` |
| 47 | Mace poses | `mace_pose_test`, `mace_about_test` |
| 49 | Limping | `limp_pose_test` |
| 50 | Head stump | `head_stump_test` |
| 51, 52 | Faulty wiring; ripping limbs | `rip_test [me\|aim]`, `hg_rip`, `hg_rip_strength`, `hg_rip_debug` |
| 53 | Tourniquets | `tourniquet_wrap_test [part\|clear]` |
| 54 | Helping up | `help_up_test <1-4\|off>`, `hg_help_up` |
| 55 | Vomiting, liver | `puke_test [food\|blood\|bile] [amount]`, `liver_test [damage] [gun\|heavy]` |
| 56, 57, 58 | Dead-body thoughts; stumble performance; penetration | `hg_penetration` 0-3, `hg_penetration_debug`, `hg_penetration_list` |
| 59, 66 | Altlook and leaning | |
| 60, 63 | Emoji and GIFs in chat | |
| 61 | Brawl musket stage, Gun Game kill display | `round_kill_test [1-4]` |
| 62, 86 | Overdose and gestures | `overdose_pose_test <0-1\|off> [fentanyl\|heroin\|morphine] [player]`, `overdose_floor_test [kind]`, `overdose_screen_test [0-1\|off] [seconds]`, `hg_overdose_fx`, `gesture_test <name> [L]`, `hg_gesture <name>` |
| 64 | Disarming (Assassin subrole, hold ALT+E) | |
| 65 | Eased doors (hold ALT+E, look up or down) | |
| 67 | Lip sync | `lip_test <shape\|off>` |
| 68 | Kneeling long-gun suicide pose, uses the existing "suicide" command | |

Part 43 (crafting) is in both places. Its six scenes run start to finish without Lua errors. Not checked: first person, close clipping, prosthetic and spear from the front, whether cancelling returns items.

### Now: part 69 (GoPro) and part 70 (gas pistol). Nothing written yet.

The code was read; nothing was changed and no backup folder exists for these yet.

**GoPro**
- `lua\homigrad\cl_camera.lua`: font BODYCAMFONT at 278; the HUDPaint hook `HUDPaint_DrawABox` at 288-306 draws "GoPro #n", coloured boxes, the name, and runs DrawBloom/DrawSharpen inside HUDPaint; `GoProCam` at 310-336 is bolted to the eye attachment with fov 110 and no smoothing; the CalcView branch at 568-581 adds sine sway to the head bone (layer "gopro").
- `lua\homigrad\fake\cl_fake.lua:419` also calls `GoProCam(follow, …)`. Its local `hg_allow_gopro` (line 216) actually reads `hg_allow_gopro_pos`, so GoPro while ragdolled only works if that second setting is on. Looks like a bug.
- `sh_footsteps.lua:45` multiplies footstep view punch by 5 with GoPro on. Gun sounds change too: `homigrad_base\shared.lua:502, 824, 2212` and `organism\tier_1\cl_main.lua:451`.
- `PostHGCalcView` does not run with GoPro on. `hg_allow_gopro` is 0 by default.
- Idea: a stabilised camera (damped position and angles, partly level horizon), small jitter on shots and blasts, wide-lens distortion, exposure adaptation, compression noise, modern colours, a clean recording overlay, effects in RenderScreenspaceEffects.

**Gas pistol**
- `lua\weapons\weapon_zoraki.lua`. Ammo is defined in `lua\homigrad\sh_ammostuff.lua` around 1721: "9mm PAK Blank" (default, damage 8) and "9mm PAK Flash Defense" (damage 5), both Distance 32. Only Flash Defense blinds today, through `hg.AddFlash(view.origin, dot, tr.StartPos, 30, 3000)` on the client.
- `lua\homigrad\sh_overdose.lua` already has a controllable stumble: `hg.Overdose.Stagger` and a shared "Move" hook that runs the same sums on server and client. It can be reused.
- Wanted: hands on the eyes, controllable stumbling, a better screen effect, little damage, some pain, the same when shooting yourself, and legs only hurt.

**Part 71, already looked at**
- The supplied addon alternates dark and bright high-contrast black-and-white frames (DrawColorModify plus DrawSobel, 4 stages of 0.06 s) with shake and a fov punch. Its Lua asks for 6 sounds, but only `impact1.wav` to `impact5.wav` exist. It triggers for the attacker on kills; the user wants it only for the person who was hit.
- Places to hook in: `lua\homigrad\fake\sv_head_impact_flash.lua` (head hitting the world while ragdolled, `headimpact_test`), `sv_meleefeedback.lua` (`zc_meleehit`, head hits), the `headtrauma_flash` receiver in `cl_utility.lua:1079`.

### After that, in order

71 impact frames, 72 rigor mortis and stiffening (research real sources), 75 draw animations, 76 choppy pickups, 77 scrape loop, 79 pigeon event, 80 fiber wire prompt, 81 squint and wind, 82 Golovo settings, 83 Lunatic Invasion, 84 max blood, 85 tree branch, 87 Beatdown, 88 cut hands and feet, 89 propane, 90 stumps, 91 oil can, 92 throwing, 93 throwing knife, 94 acid, 95, 96 VIP, 97 rival traitors, 98 !FPSboost pig, 100-112. Read each part's exact words in the queue file.

Small addition decided on: `hg_tape_knife_spear` should also accept a loose pocketknife or spear on the floor within about 95 units.

Older leftovers: massive bandage crash; Neighborhood War HUD error at `cl_nwar.lua:564`; undefined `hg.QueuePainScream`; `hg_chat_bridge.lua` calls `chat.AddText` on the server; some files still use `snd_jack_hmcd_bandage.wav` (sh_craft_hands, sh_craft_scenes, sh_inject, sh_prosthetics, weapon_medkit_sh, weapon_needle). Two Gun Game folders exist (`modes\gungame` and `modes\Gun_Game`).

## 4. Tools

Original folder (`$sp`): `C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad`

It is a temp folder, so it can be cleaned away. A copy of the scripts, the `pending` folder, the test addon and the pictures is in `claude_handoff\tools_and_pending.zip`. The scripts have the original path written into them, so if the folder is gone, unpack the zip to that same path. If the folder is still there, use it rather than the zip, since its `pending` list is the live one.

Load in every PowerShell call (variables don't survive between calls):

```powershell
$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'; . "$sp\edit.ps1"; . "$sp\fr.ps1"
```

- `Hub 'lua\file.lua' { Sub-F "old" "new"; Cut-F "start" "end" "new" }`: edit in the GitHub folder only, with compile check
- `HubNew 'lua\file.lua' $text`: new file, GitHub folder only
- `Pub-F`: copy everything waiting to Fractured-main
- `Go 'lua\file.lua' { … }`: edit both places at once, for when the user's game is closed
- `Tick 'T' @('start of queue line')`: tick items in the queue
- Things that caught me out: `Sub-F` needs exactly one match; `Cut-F` removes the end text too and needs a non-empty end; `$p` gets overwritten; many files are CRLF.

Test game:

- The user's own game is a set of `gmod_win64` processes started 13:22-13:25 on 25 Dec. The previous session left it alone and started its own copy only when no gmod process was running.
- Copy `$sp\zz_claude_test_saved` to `…\garrysmod\addons\zz_claude_test`, then `. "$sp\boot.ps1"`, `Start-Gm sandbox`, `Wait-Gm 280`, `Invoke-Game sv $bootsv 0.8`, `Invoke-Game cl $bootcl 0.1`. Later `Invoke-Game sv|cl 'lua' seconds`, `Full-Sheet` for screenshots, `Stop-Gm`.
- `Stop-Gm` in `game.ps1` stops every `gmod_win64` under `D:\SteamLibrary`, so it would also close the user's own game if that is running.
- The test copy uses the user's real `sv.db`. Save and restore their XP around tests that pay XP (level 33, 104,721 XP, $39,241).
- The previous session made `garrysmod\data\claude_test`, which is still there; the test addon is not installed right now. Both are test leftovers to remove when everything is done.
- The background watcher that waited for the user's game to close has been stopped, so nothing from the old session is running.

## 5. Things to check in game first

- `Angle():RotateAroundAxis(Vector(1,0,0),30)`: the limp pose assumes the opposite roll direction to the gestures, overdose and kneeling poses, so one side is wrong.
- Overdose: walking without rubber-banding, feet planting, being led by the arm, the screen effects.
- Doors: whether the saved fields `m_flMoveDoneTime` and `m_angGoal` really control the door; double, locked and blocked doors.
- Kneeling gun: muzzle under the chin, hands, other gun models.
- Disarm: victim falls over, gun is taken, nobody is held by the head.
- Lip sync shapes and cost. Live microphones only give loudness, so exact sounds can't be known there.
- Then the rest of the table in section 3, in third and first person.

## 6. For the final report to the user

- List what was removed or replaced. Main ones: old bandage minigame, old tourniquet and bandage models in use, blood vomiting from heat and morphine (now food or bile), flat 65 % damage after penetration, head-only altlook, old Gun Game text feed and banners, Brawl's revolver as last weapon, old fentanyl vignette and blur, disarm's automatic grab of the victim, old slow door opening.
- They need to commit and re-upload the content folders themselves.
- Sources used for the overdose work: https://recovered.org/blog/fentanyl-fold, https://my.clevelandclinic.org/health/diseases/24583-opioid-overdose, https://www.canada.ca/en/health-canada/services/opioids/overdose.html, https://www.cdc.gov/opioids/overdoseprevention/index.html, https://sfist.com/2024/07/17/doctors-and-users-explain-why-fentanyl-users-are-slouched-over-so-often
