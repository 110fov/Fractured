# Removed when the Remorse organism and fake went in (2026-12-22)

- `full\` is every Lua file of Fractured from before the change. Copy a file from here to undo it.
- `removed_features\<name>\` holds the same code sorted by feature. Files directly under it were deleted.
  Files under `original_versions\` still exist in Fractured, but lost the feature, so don't copy them
  back whole unless you want the old behaviour of that entire file.

## Asked for (backed up anyway)

| Feature | Folder | What went |
|---|---|---|
| Stumbling | `stumbling` | Ragdoll stumble with leg IK, the stagger before a damage knockdown, the stumble at the end of a neck cut and during electrocution. Settings: stumbling_enabled, hg_manual_stumble, hg_stumble_debug, hg_stumble_enable, hg_knockdown_stagger, hg_knockdown_stagger_ragdoll. Command: hg_stumble_test |
| Wound holding | `wound_holding` | Automatic hands on wounds, finger poses. hg_woundclutch_status, hg_woundclutch_debug, hg_woundclutch_log. Replaced by Remorse's manual hold (E + SPACE while down) |

## Removed with the old organism

| Feature | Folder | What went |
|---|---|---|
| Broken limbs | `broken_limbs` | Three overlapping systems: loose ragdoll joints, bent limbs on standing players, floppy limb / spine / jaw joints. bl_debug, bl_axis, bl_loosen, bl_swap. Replaced by Remorse's floppy bones |
| Old seizures | `old_seizures` | Myoclonic, tonic, clonic and tonic-clonic seizures, hg_seizure. Replaced by Remorse's seizures |
| Old brain postures | `old_brain_postures` | Fencing / rigor / flexion spasms on death, and the automatic posture chooser. Replaced by Remorse's postures |
| Enhanced pain | `enhanced_pain` | Extra pain by damage type on every hit |
| Head trauma effects | `head_trauma_and_tinnitus` | "Gruesome accident" event, managed tinnitus and its sounds, directional head flash from brain damage. hg_reset_head_trauma, hg_test_direct_sound, hg_test_skull_damage, hg_test_tinnitus |
| Old damage rules | `old_damage_rules` | Health taken off by every hit, squared fall damage, certain knock-out on head falls, 10% decapitation roll on heavy melee, less bleeding from arm slashes, minimum bleeding for stabs and head hits, hit group guessing |
| Soft down and recovery | `old_damage_rules` | Going down softly from pain, the daze after agony, extra bleeding from eyes, forced posturing flag |
| Emotion and heart rules | `old_damage_rules` | Emotions gained from pulse, heart risk from caffeine |
| Empty file | `unused` | sh_balance_values.lua, one comment |

## Removed with the old fake

| Feature | Folder | What went |
|---|---|---|
| Frantic fall | `frantic_fall` | Flailing while falling, plus the flail in the high fall script. frantic_fall_test, hg_frantic_fall, hg_frantic_fall_speed. Replaced by Remorse's |
| Ledge grab while falling | `fake_control_and_falling` | Automatic grab of surfaces and ledges |
| Grip strength | `fake_control_and_falling` | 7 second hold limit and letting go at high speed. hg_fake_hand_checks |
| Old climbing stamina | `fake_control_and_falling` | Replaced by Remorse's, setting hg_fake_stamina |
| Landing damage per body part | `fake_control_and_falling` | Every part of the body took the landing again. hg_falldmg_debug |
| Smaller fake behaviour | `fake_control_and_falling` | Random push on collapse, rolling with A / D when not on fire, crouch leg pose, player smoothly following the falling body, weaker body in the stiffening test, hg_shadow_enable |

## Found in a second check (function by function)

| Feature | Folder | What went |
|---|---|---|
| Mood changes | `old_damage_rules` | sv_pulse.lua: happiness, sorrow, anger, despair, hope, rage, calm, anxiety, relief and guilt gained from food, hunger, pain and blood loss. Fear stays |
| Protected neck artery | `old_damage_rules` | sv_organs.lua: the carotid could only open after the head was opened or a bullet went through the neck. Remorse uses a chance |
| Low oxygen brain damage timer | `old_damage_rules` | sv_lungs.lua: replaced by Remorse's own oxygen and brain damage code |

## Put back afterwards (2026-12-22)

| Feature | Where it is now |
|---|---|
| Dropkick, charged ground kicks, slide on both legs | fake\sv_ragdoll_kicks.lua (new), sv_dropkick.lua, sv_ragdoll_kick_damage.lua. Remorse's own floor kick still works too |
| Charge effect on screen | autorun\client\cl_frac_kick_charge.lua |
| Kicking doors while down | fake\sv_ragdoll_kick_damage.lua |
| Jaws breaking more easily, blood mist from a cracked skull | organism\tier_1\modules_input\sv_bone.lua |
| Agony screams | organism\tier_1\modules\sv_pain.lua, now with the zcitysnd pain sounds (the old sound files were never in the content addons) |
| Old brain postures and stiffening | posturemaker\sv_tonic.lua (new) and sv_posture_force.lua, rebuilt to take turns with Remorse's postures (organism\sv_brainfuckv2.lua). The old sv_brainfuck.lua itself stays in the backup |
| Mood changes | organism\tier_1\modules\sv_mood.lua (new), rescaled for Remorse's oxygen, heart rate and pain. Sorrow and despair stay at zero |
| Wrist and ankle arteries, nosebleeds | The files were never removed, but the new damage code passed them a damage of almost zero and sometimes the wrong body part, so hits rarely set them off. Fixed in organism\tier_1\sv_input.lua (hg.RawHitDamage, ClosestHitBoxGroup) |
| Screen blood, cuts and bruises | The files were never removed, but the new damage code passed them a damage of almost zero, and wounds were stored on the hips. Fixed in organism\tier_1\sv_input.lua, autorun\server\sv_screen_blood.lua, sv_blood_vomit.lua, advancedblood\server\sv_main.lua |
| Glass shards in the body | fake\sv_glass_shards.lua (new, the server half was missing) and fake\cl_glass_shards.lua, rewritten for the new organism |
| Stumbling | Put back from the supplied hg-stumble.rar and refitted to the new fake: autorun\server\hg_stumble.lua, hg_stumble_ikchain.lua, with small changes in fake\sv_control.lua, fake\sv_input.lua, hg_euphoria.lua and hg_fake_why.lua. Not back: its wound holding, the stagger on the feet before a knockdown, and the stumbles during a neck cut and electrocution. Settings: stumbling_enabled, hg_manual_stumble, hg_stumble_debug. Command: hg_stumble_test |

The teeth features were never removed.

## From Remorse, left out

- Self harm and depression, as asked.
- Torso halving: its models are not in the zip.
- Remorse's own posture maker: Fractured already has one.
- Remorse's incapacitated and fibrillation sounds, and its ragdoll fall sounds.

## Removed later (2026-12-22, second request)

| Feature | Where it was |
|---|---|
| Remorse's wound holding | Taken out as asked. Holding a slit neck stays: that is part of the neck slash |
| The old neck slash floor animation (random pushes, simulated A/D keys, crawl, seizure and swim postures) | autorun\sh_neck_slash.lua. Replaced by fake\sv_neck_anim.lua and cl_neck_anim.lua |
| Dislocated limbs hanging loose | organism\tier_1\modules_input\sv_bone.lua, fake\sv_ragdoll_kick_damage.lua. Only broken limbs hang loose now |
| Tick marks, sound, blood puff and white flash on a floor kick hit | autorun\client\cl_frac_kick_charge.lua. The circle turns red instead |

## Removed later (2026-12-22 and 2026-12-23, third request)

Backups are in this folder: `removed_features\...`, `before_stumble_rebuild\...` and `before_body_motor\...`.

| Feature | Backup | What went, and what is there now |
|---|---|---|
| Chainsaw | `removed_features\chainsaw` | The weapon is gone everywhere. The slasher gets a fire axe |
| Old choking | `removed_features\old_choke` | The mouse gesture minigame, the hg_choke_sim commands, choking while standing and choking with Alt+E while you are both on the floor. Now: fake\sv_chokehold.lua, sh_chokehold.lua, cl_chokehold.lua |
| Old stumbling | `before_stumble_rebuild` | hg_stumble.lua rewritten. hg_stumble_ikchain.lua (the old leg solver) deleted |
| Old neck slash floor animation | `before_stumble_rebuild` | fake\sv_neck_anim.lua rewritten |
| Old electrocution and taser poses | `before_stumble_rebuild`, `before_body_motor` | One shared body driver now: sv_body_motor.lua, fake\sv_body_drive.lua |
| Joint locks for the stiff "plank" fall, old head shot reaction | `before_body_motor` | Replaced by the same body driver |
| Old getting up code | `before_stumble_rebuild` | sv_getup.lua, entities\hg_ragdoll_anim. Same animations, without the twisting |
| Breaking shoulders and hips | `before_stumble_rebuild` (sv_tier_0.lua) | Limbs only break at the elbows and knees |
| Curb stomping a head that lies flat | `before_stumble_rebuild` (sv_curbstomp.lua) | The head has to be raised. Setting hg_curbstomp_elevation is now hg_curbstomp_raise |
| Filled circle for the kick from the floor | none, a few lines | The little balls are back (autorun\client\cl_frac_kick_charge.lua) |
| Neighborhood War in the queue | nothing deleted | The mode's files are still there, it just can't be queued or voted for |
| Shoving gesture when dropping things | none, single lines | homigrad\sv_item_hands.lua and cl_item_hands.lua |
| Old nose wipe pose | none, one function | Same moment, new animation in autorun\sh_nosebleed.lua |
| Three stray triangles drawn by the snake minigame | none | sh_snakestuff.lua. They could not be seen and flooded the console with errors |

### Menus and round screens (2026-12-23)

Old versions of every file below: `removed_features\old_menus`. Nothing you could click was taken out, only how it looked. The shared look now lives in `lua\autorun\aa_frac_uikit.lua`.

| Screen | What went |
|---|---|
| All menus except Credits | Text that types itself out of gibberish, letters spread apart in capitals, thin boxes, corner ticks, coloured stripes on the left edge, light bands sweeping across, the stock gradients that showed steps |
| Main menu | Glitching logo, lines along the edges, drifting dust, stepped dark corners |
| Leaving to the GMod menu, disconnecting | The cracking screen with falling shards, the white flash |
| Round starts | The old letter-spaced title cards |
| Hide and Seek | Cut-corner plates and boxed halves on the round end, boxes around the timers and pop-ups, key cap pictures, letter-spaced winner banner |
| Skill tree | The grid of boxes |
| Appearance | Numbers on the slots, connecting lines that were always on |
| Settings | Scratch lines, ink splashes, rows that grow when you point at them, the credit lines at the bottom |
| Weapon wheel | The flat column list, its light sweep and ammo bar |
| Round end | The mode name scrolling across the background, the frame around the screen, the words "ROUND OVER", the glow on the left |
| Loadout | Typewriter text and its ticking sound, the dashed "save preset" box, the segmented points bar, outlined labels, the glow under a role |
| Death screen | Nothing removed. Cracks, light and darkness are drawn smoothly now |
| Discord | Corner ticks and the shockwave on the buttons, the outline that drew itself |

## Menus, fists and kicks, 2026-12-23

Old versions: `removed_features\old_menus_fists_kicks_2026-12-23`. The gibberish text from the table above is back.

| Where | What was taken out or replaced |
|---|---|
| Leaving a menu | The small crack |
| Going from one menu to another | The old transition |
| Player stats, Discoveries, Credits | The old layouts. Everyone in the credits is still there |
| Appearance | The old red arrows, and the Light button (it is a list on the right now) |
| Bare fists | The recorded idle, punch and shove animations (`cl_fist_pose.lua` poses the hands now; furry claws keep theirs), and the `hg_hands_camera_ik` setting |
| Charged punch | The uppercut. It is a right hook now |
| Standing kicks | The old styles, including the one that only spread the legs, and the recorded standing kick. Crouched kicks and stomps are unchanged (`cl_kick_pose.lua`) |

## 2026-12-23: menus and round screens

Old copies are in `removed_features\`.

- Underhand item toss (now overhand): `cl_item_hands_underhand_2026-12-23.lua`
- Guns hanging on the chest (now on the back)
- NPC Defense in the game queue (taken out of the rotation, its files are still there)
- Old red pain noise (reduced)
- Black tearing after the round intro: `aa_frac_uikit_tearing_intro_2026-12-23.lua`
- Small round end screen with chunk-torn cards: `cl_roundend_small_2026-12-23.lua`
- Pinboard skill tree: `cl_occupations_pinboard_2026-12-23.lua`
- Old MOTD: `cl_motd_old_2026-12-23.lua`
- ULX's own MOTD on join (it caused the "MOTD Generator error")
- Old boxes for reload, floor weapons, doors, poison, equipment, attachments, loot and pickups: folder `ui_before_paper_2026-12-23`

## 2026-12-23: chokehold, fists, kicks, inspects, appearance

- Old appearance menu: `cl_appearance_fractured.old_menu.lua.txt` (saved looks are kept)
- Fists: the twist of the fist and the random uppercut when holding left click (the uppercut is now both mouse buttons together)
- Old timing of the standing kicks (replaced by one smooth movement)
- Neck slash: the short standing stagger, and standing up again with a slit neck
- Old falling flail (new falling animations)
- Old melee inspects, one movement for every weapon (now by category in `cl_melee_inspect.lua`)
- Discoveries: items nobody can find in any mode are no longer listed
- Credits: the entry for glue
- Second fiber wire: `weapon_hg_fiberwire` (the one that could not cut necks). Kept: `weapon_fiberwire`. Old file: `removed_features\weapon_hg_fiberwire_2026-12-23.lua.txt`
- Melee inspects: the spin in the hand on almost every weapon (it went through the arm). Only the pocket knife, throwing knife and tomahawk are tossed now
- Old thrashing while burning on the floor (replaced by the new running, rolling and kicking). Old file: `removed_features\sv_burning_fake_2026-12-23.lua.txt`
