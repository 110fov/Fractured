# Fractured bug/feature list from the user, 2026-12-19
Status markers: [ ] todo, [x] done (untested in game), [~] partly.
Attachment: C:\Users\Dante\Downloads\glues fedhoria zcity.zip (Fedhoria stumble_legs for zcity) -> use for stumble.

## Carry-over (approved)
- [x] Neck hold animation: thirdperson weapon floats, holding arm bends, no anim on floor, must override posturing/stiffening/wound hold.

## Console errors
- [x] sv_head_impact_flash.lua:55 attempt to call method 'GetID' (nil) (from sv_tier_0.lua:274 Ragdoll Collide)
- [x] [GetupAnim] hg_ragdoll_anim/init.lua:184 'SetNextThink' nil (should be NextThink) -> get up anims not playing

## Bugs
- [x] URGENT: shotgun to own head amputated right leg + right arm instead. Weird tie between head and right leg. Large effort.
- [x] Bandage UI: overlaps and weird lights
- [x] Scrape happens too easily
- [x] Get up anims not working / not playing
- [x] No scrape sounds
- [x] Blood sprayed onto me: when it falls off there's too much. Only small amounts of OTHER players' blood should fall off (looks like I'm bleeding)
- [x] Allow player movement with the F6 menu open
- [x] F6 menu button listing all Fractured console/test commands
- [x] Backspace in console does nothing (can't delete typos)
- [x] Kick animations still don't work: make kick 1:1 like Z-City main
- [x] Zoom eyeballs happen on dead players: eyes should only pop out for players using hg_zoom
- [x] On-screen blood: don't disappear when more comes, let it add up
- [x] Fake kick: 2 separate sounds for left/right leg; either of the 2 should play for both legs
- [x] Head impact not working (hard floor head hits in fake do nothing)
- [x] Russian translation only half works
- [x] Prosthetic weapon usable/holdable in fake mode
- [x] Prosthetic arms: model shrinks
- [x] Prosthetics: remove the gray boxes; with fists raised the prosthetic arm is mispositioned
- [x] Viewing myself in fake: head and face accessories disappear
- [x] Faulty wiring equip sound is the knife equip sound
- [x] Faulty wiring: cannot rig items (not working)
- [x] Faulty wiring model = weapon_hg_fiberwire unfolded model (the one shown when equipped, before use)
- [x] (ported glue verbatim 2026-12-19) Stumble just launches forward / rolls / flips: make Fedhoria "stumble leg" fully compatible (use glue's zip). Try disabling all player input while stumbling.
- [x] Shooting my own previous corpse -> game thought I was being shot
- [x] "crisesp" round softlocked me: remove from queue

## Other
- [x] Remove head nugget gore chunks on hard head hits
- [x] Improve charging fake kick visuals
- [x] Christmas theme: revamp whole UI colours/aspects when on (currently only a white vignette)
- [x] Remove the "snow while playing" setting
- [x] Bandage minigame smoother / more pleasant
- [x] Traitor menu skillset "icons": show the player model instead of blank
- [x] Loadout menus too empty: full revamp to Fractured theme
- [x] Effect + sound after purchasing any item
- [x] Menu audio loops: smoother transition into the loop
- [x] Kar98k model in hero loadout is wrong
- [x] More default loadout presets; default presets may use locked weapons/items
- [x] Looking at a pickup-able item on the floor: small info box; uninspected guns show "Undiscovered" / "Inspect to learn more"
- [x] Loadout preset in use: selected items red and the selected preset red
- [x] Bullet UI vertical (currently horizontal), remake it
- [x] Homicide modes: shells and mags on the floor don't despawn until a new round
- [x] F6 sub menus: draggable, open to the sides (no overlap), "x" close button top right on all F6 menus

## Loadout preview models (png icon or wrong model -> use real model)
mosin nagant m38; Remington 870 (wrong); walkie talkie; radio; Kevlar IIIA vest; ACH helmet III; ballistic mask;
M40 gas mask; SSh-68 helmet; welding mask; ICA19 silverballer (wrong); explosive belt (none); beartrap; IED; medkit;
cyanide; RGD-5; EpiPen; potassium cyanide powder; buck120 (real model, not combat knife); curare vial; razor;
SOG knife; shitty IED (none); smoke grenade; tetrodotoxin syringe; throwing knife; VX vial; door jam; shuriken;
traitor suit; impact grenade
- [x] (2026-12-20) Audited every item against the installed content (.gma headers + base-game VPKs): all resolve to a
      model that exists. Wrong objects replaced for the preview only: explosive belt -> dynamite, VX / curare vial ->
      health vial, cyanide capsule -> lab jar. Remington -> ArcCW 870, Buck 120 -> buck.mdl, both IEDs -> phone IED.
- [~] ICA19 Silverballer previews as the ArcCW M1911 (closest model installed; no silverballer model exists in the content).

## Hide and Seek additions (2026-12-19)
- [x] Last minute of hideandseek.mp3 fades in when 1 minute is left before the hiders win
- [x] Own round end depending on which team won
- [x] (2026-12-20) Both re-added on top of the Fractured-main cl_hideandseek.lua (kept its texts) after it replaced the git copy
- [x] (2026-12-20) Round intro: everyone was respawned at the shared spawns and walked around during the intro; seekers now
      wait from the intro on, hiders are placed on their own spawn and frozen until the round starts

## Planned: blocking / parry rework (2026-12-23, later)
- [ ] Blocking an incoming attack within the 300 ms early window = parry: attacker is stunned for ~1.3 s; a normal (timed) block reduces incoming attack damage by 80%.
- [ ] Applies to dropkicks too: parrying a dropkick makes it completely ineffective and keeps the attacker ragdolled for an extra 2 seconds, plus some pain and a lot of stamina loss. A normal block on a dropkick prevents the victim from being launched and reduces dropkick damage by 80%.
