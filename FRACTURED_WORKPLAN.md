# Fractured work plan (Claude working notes - safe to delete)

User request (2026-12-18): huge list. Phase 1 = NECK SLASH section (bugs + improvements + checks).
Everything else (UI, round end vote, gamemodes, emotions, prosthetics, get-up remake, etc.) = later phases.
Declined parts: hallucination "scary black guy" racial version (use generic shadow figure), "Deathmatch Africa"
stereotype names (do a neutral spear-only variant instead), naming a real person for the neck-shot death
(implement as generic high-calibre posture death). Never push to git (git not on PATH anyway).

## Root causes found (neck slash) - lua/autorun/sh_neck_slash.lua (~5260 lines)
- Walking everywhere: PanicStand() forces SetPlyVel + StartCommand overrides movement while NW ZC_NeckStagger.
- Flying: Pull() sets vel = curBase(pelvis vel)+want -> feedback; bicycle jolts VectorRand*55; Buck; topple push.
  Fix: velocity governor per tick (cap horiz ~240 floor / 200 stumble, z up ~95), clamp curBase, tone jolts.
- Suicide thoughts w/ non-suicidable weapon: WeaponCanSuicide() accepts wep.SuicideCutVec (weapon_melee base
  defines it even when CanSuicide=false). Hesitate timer ("ZC_NeckHesitate") must require wep.CanSuicide==true,
  not reload, suiciding >=0.35s.
- Vomit without voice: Tick auto-vomit fallback (st.fallen) + st.talkedAt set from PlayerCanHearPlayersVoice
  (called for all pairs constantly). PlayerStartVoice is CLIENT hook (server one never fires).
  Fix: only client PlayerBindPress "voice" + client PlayerStartVoice(LocalPlayer) -> net ZC_NeckVoicePress.
- Other pain sounds: sv_pain.lua plays "<gender>agony<N>.wav" CHAN_VOICE, not in hg_voice_cutoff PAIN list;
  also sneeze/hungry/burp/cough random events, breathing. Broaden hg_voice_cutoff for neck victims;
  client EntityEmitSound block for NW ZC_NeckActive. NeckSlashed() uses org.hgNeckSlashAt forever -> limit to 3s.
- No neck decals: ND.Paint traces may miss; add fallback direct DecalEx (util.HG_RawDecalEx, decals/z_blood1-10
  exist in "fractured content" with VertexLitGeneric $modelmaterial). Bigger sizes.
- Torso slash triggers neck: RecordHit treats HITGROUP_HEAD or within 16u of Neck1 as neck. Add hg.IsNeckHit(ent,pos)
  (Neck1->Head1 segment, along -1..len+1, radial<=6). neck = suicide or IsNeckHit.
- Screen blood barely happens: cl_zcblood_physics IsLocalFaceContact very strict; neck overlay ramp 26s.
  Fix: hg.BodyBloodHit(ent,pos,normal,artery,owner) in cl_screen_blood.lua called from body-hit branch of
  cl_zcblood_physics physics() (line ~391): model decal + local body-blood accumulation -> persistent edge stains,
  near-head splats. Victim gets ScreenBlood on slash + beat spurts. Vomit (bloodsquirt2, ply==lply) -> ScreenBlood.
- Menus blocked: client PlayerBindPress blocks +menu/+menu_context/gm_show*; Think ZC_NeckNoRadial removes radial.
  Remove both (keep voice block).

## Improvements design
- hg_stumble.lua has a port of the provided stumble_legs (ENT hg_stumble_controller, disabled by hg_stumble_enable).
  Add API hg.StartRagdollStumble(rag, {time=, push=dir, force=true}) bypassing enable/Owned; flag rag.hgStumbleForced
  so HG_StumbleOwner timer doesn't kill it. Neck DoFall uses it instead of topple; struggle (floor) anims start only
  after stumble ends (st.fallTime set then). Small cuts: longer stumble + WASD steering push. Hands HoldNeck during.
- Standing phase: player keeps control, no forced walk; weapon dropped instantly if not suicide; NW ZC_NeckBoth ->
  client NH poses both arms on the throat (where blood spews = NeckFront); squint via face (hg_pain_face_cl Face.Apply,
  add neck "choke" expr when NW ZC_NeckActive).
- Bullets by calibre (RecordHit stores hit.caliber from dmg amount/ammo name: light<=26 or ".22", heavy>=45):
  light: instant fake + stumble 2.2-3.2s, hands on neck. medium: short stumble then violent bicycle.
  heavy: instant collapse, seizure posture holding neck (1 or 2 hands), rolls, 45% posture death
  (expose hg.DriveBrainPosture = DrivePose and hg.ClearBrainPostureRag = ClearRagdollCache at end of
  lua/homigrad/posturemaker/sv_posture_force.lua), die after 1.5-3.5s.
  sv_organs.lua hitArtery: carotid gate also passes if isvector(hit) and hg.IsNeckHit(body, hit).
  hg_neckslash_bullets convar default -> 1.
- Melee: small = bicycle slow (pedalRate 1.0 amp .6) + gentle rolls; normal 1.5/.85; large 2.0/1.0 + toned jolts.
- Mist cloud on slash (client ParticleEmitter, fades), pulse-synced BloodBurst, client drip droplets from throat.
- Fingers: update every 0.15s on floor (not once). sv_wound_clutch: skip when ply.ZC_Neck.
- Split Tick body into TickBody + Govern. Keep top-level locals < 200 (use one table NX for new helpers).

## Phase 2: GENERAL BUGS (user's words, condensed). Reference original: C:\Users\Dante\Downloads\Z-City-main
1. choke (fiberwire or hands): victim spazzes and spins around -> must not happen at all
2. fix beartraps
3. poop model purely brown
4. Indian war round start: players spawn with poop in hands instead of weapons
5. kicking doesn't play animation most times; copy how hg_kick works in zcity main
6. thrown pipes phase through terrain
7. tased players flop around -> should fall like a plank
8. fall damage while faked broken: can survive any fall
9. disarm / hg_left on another player forces grabbing arm/leg; should work like zcity main (most convenient / looked-at part)
10. workshop: "steam failed to parse addon"
11. throwing spears/axes animations broken (fine in zcity main)
12. dropping items animations broken (fine in zcity main)
Status: [x]1 [x]2 [x]3 [x]4 [x]5 [x]6 [x]7 [x]8 [x]9 [x]10 [x]11 [?]12 (no code cause found - asked user)
- 2: beartrap releases dead victims (respawn re-trap bug), foot fallback for stale server bones, frozen on world ground
- 3: held/dropped poop uses zcity/poop_brown flat material (SetColor alone let the bugbait texture through)
- 4: indian_war GiveLoadout sets DontEquipInstantly on poop+medicine (sh_utility "pickupHuy" auto-selected them)
- 5: kick bind is mightyfootengaged; its TF2 gestures don't exist on m_anm. Ground kicks now PlayCustomAnims main's kick sequences + InLegKick
- 6: ent_throwable per-tick world sweep for BluntThrow (anti-tunnel bounce)
- 9: hg.ResolveGrabBone (weapon_hands_sh) used by RMB grab, hg_left, coolhands
- 10: addons/fractured content/addon.json type "content" -> "servercontent", tags ["realism"]
- 11: weapon_melee MAIN_NATIVE_THROW: main's own attack2 sequence + main gesture (no forced Attack_Quick / grenade gesture)
- 1 done: sv_choke_escape (legs face away from strangler, not victim view yaw; hg.ChokeAntiSpin torso damping),
  weapon_hands_sh + weapon_hg_fiberwire (one spine target, not two on the same point), weapon_fiberwire (ShadowControl instead of SetPos teleport)
- 7 done: weapon_taser hg.TaserPlank (AdvBallsocket lock to pelvis for taser duration) + tremor; removed per-limb angle forcing
- 8 done: sv_tier_0 landing window (other parts of one landing share delta, bypass throttle); sv_input velocityDamage speed^2 scaling >600 on hard surfaces

## Phase 3: UI (user's words condensed)
- "make the ui look a little less ai generated in all aspects, also a little nicer"; "slightly nicer with fixed
  smoother gradients and less of an ai appearance. do not change too much"; text on all UI correctly placed.
## Phase 4: ROUND END SCREEN
- classic cards: card font = same font as the stats
- button to end the round-end sequence: needs >=60% of online players voting; in ALL round end screens
- [x] skip vote: lua/homigrad/roundend/sv_roundend_skip.lua + cl_roundend_skip.lua (button above CONTINUE,
  concommands hg_roundend_skip, hg_roundend_skip_status (admin)). Pulls zb.END_TIME to now+1.6s.
- [skip] card font + UI polish: user said skip (2026-12-18)
## Phase 5+: remaining sections (full text in transcript 1949cf58...jsonl, first user msg containing "meleecity")
- GENERAL CHANGES list (skill tree look, homicide spawn with hands, fibular artery 1/14, broken jaw visuals, burn marks,
  lootable cuffed, traitor/assistant know each other, curb stomp, teeth, death screens, appearance menu, christmas theme,
  faulty wiring (lvl6, 4500, 4pts), electrocution, loadout submenus, evaluate (5min, radial, 30s cd, console cmd), blood vomit,
  remove secret words, ladder anims, nails loot, artery decals, bandage variations, alt+e UI theme, mouth by volume,
  pain faces, scrape, head-impact flash, head gib sounds, metal clash sparks, overdose, russian language, burning-fake anims,
  frantic falling, falling screams, f6 admin menu (stats/ban reason/kick/queue), broken-jaw chat, furcity clientside,
  choke while faked, dislocation minigame, randomise loadout button, "fractured sound content" folder, arm-hit disarm,
  smooth menu transitions, attachment menu restyle, ammo/reload UI, charged fake kicks)
- DONE (2026-12-18, untested): homicide spawn hands (sv_occupations WeaponEquip window 3s -> DontEquipInstantly);
  secret words removed from display (net format unchanged); HMCD_TraitorTeam (sv_homicide end) -> every traitor
  sees team in F4 panel + assistants see main on round-start screen, cmd hmcd_traitorteam_resend;
  nails (ent_ammo_nails) in MODE.LootTable + LootTableStandard melee tiers
- DONE fibular: already existed (box, bleed cap 2, faint gate, running trips 10%). Added: sh_leg_artery FibularRoll
  (bullet or sharp melee on lower 40% shin->foot, 1 in hg_fibular_chance=14), hg.organism.ForceFibular (sv_organs),
  trace box no longer opens it, spray 32 vs 100, debug box moved to ankle. Test: fibular_test l|r
- DONE broken jaw visual: NW HG_JawBroken (hg_pain_voice timer, alive only), hg_pain_face_cl JawSkew (left_/right_
  mouth flexes, side = EntIndex%2), sag 0.24 + reduced talk, squint, corpse keeps it. Test: jaw_test 1|0
- DONE burn marks: no flare gun exists in fork. homigrad/burn/sv_burnmarks.lua + cl_burnmarks.lua: any DMG_BURN hit
  -> bone-local mark (0.8s gap, 12/life), follows player to fake rag / corpse, repaints after wipe (sv_burn wrapper
  now also bumps hg_burn_dw for marked bodies) and after dormancy. cvar hg_burnmarks. Test: burnmark_test [n]
- DONE cuffed lootable: sv_inventory IsCuffed (hg.IsCuffedLootable) passes the conscious / FakeRagdoll gates in
  loot-fellows, OpenInventory, ply_take_item; self-loot blocked
- DONE teeth + curb stomp: sv_teeth rewritten (hg.organism.KnockTeeth / MouthPos, chance club 1/2 bullet 1/6 else 1/3,
  hard club 2-5 teeth, props fade after 15s still, cap 60), old spawn block removed from sv_bone. sv_curbstomp.lua:
  hg.IsCurbStomp (on head <=13u, eyes fwd.z<-0.45, head >= chest+hg_curbstomp_elevation 2) -> x hg_curbstomp_mul 10,
  5-9 teeth, ZC_NeckCloud size 18, decals. Hooked in sh_mightyfootengaged before TakeDamageInfo. Test: curbstomp_test
- DONE skull-crack mist: sv_bone 2nd input_list.skull (the live one), skull 0->1 sends ZC_NeckCloud size 14
- USER CHOSE (2026-12-18): faulty wiring + electrocution NEXT, then death screens. Spec: traitor loadout item, level 6,
  4500 Fracture$, 4 points; wires model; apply to metal melee (knives, pipes...) -> whoever picks it up is electrocuted;
  if it kills, weapon stays welded in victim's hand (not inventory) so the next person can grab it and die too.
  Electrocuted: fall + seize, severe pain, high death chance, char via burn system (hg.Burn, no fire, cap below full
  black), steam/fumes; stumble (hg.StartRagdollStumble) mixed with taser-like tremor, brutal on floor.
  Scouted: traitor item registry = lua/homigrad/xp/sh_xp.lua ~line 65 entries like
  ["weapon_hg_beartrap"] = {points = 5, price = 5000, level = 5}  -> add ["weapon_hg_faultywiring"] = {points = 4, price = 4500, level = 6}
  Still to check: cl_menu_traitor.lua item list/icons, ApplyTraitorLoadout (sh_homicide) gives by class,
  weapon_taser.lua (hg.TaserPlank, tremor) for electrocution reuse, hg.Burn.SetHeat for char.
- DONE faulty wiring + electrocution (untested): weapons/weapon_hg_faultywiring.lua (hg.IsMetalMelee, LMB rigs ground
  weapon), homigrad/sv_electrocution.lua (hg.RigFaultyWeapon, hg.Electrocute: StunPlayer+org.tasered, stumble 0.9s then
  seizure, burn heat ramp to cap below t3, death roll hg_faultywiring_death 0.7 -> heartstop+Kill, DoPlayerDeath welds
  rigged wep to corpse R hand; WeaponEquip trigger; sparks tell hg_faultywiring_sparks), cl_electrocution.lua (steam).
  Shop: sh_xp + cl_menu_traitor entries. Tests: faultywiring_test, electrocute_test [0|1]
- DONE death screen glass polish (untested): hud/cl_death_shatter.lua - tapered CrackSeg lines w/ highlight edge,
  bowed arcs, branch cracks, splinter knot + soft bloom at impact (replaced stacked squares), one glint along cracks,
  light: RGB cones/shockwave ring/sparks/blue streak removed -> warm shaft + haze; grain 24fps 1px. Sequence unchanged.
- DONE neck slash bug round 2 (untested): sv_organs carotid no longer sets brain 0.62 / consciousness 0.55 (root of
  instant uncon via sv_lungs k=0 + brain postures/stiffening/seizures), agonal gasp timer skips otrub/heartstop;
  CFG.DRAIN_PER_SEC 450->260; on "out" Tick stops slash voice + agonal; voice-press vomit blocked while out; client
  voice stops if dead >0.7s. Stumble: hg_stumble_enable was hidden default 0 -> now 1 FCVAR_ARCHIVE (both files),
  ground speed fixed (was dist*dur), forced push kept above walk speed. Third-person hold: hg.CanUseLeft/RightHand
  wrapped (hand on throat = no TPIK), weapon SetNoDraw (+GetWM) while R hand on throat.
- DONE appearance menu VISUAL POLISH ONLY (user choice, untested): cl_appearance_fractured.lua - ellipse floor light
  pool (was banded rects), Sheen() gradient on boxes/picker/buttons/dropdown, quieter outlines, side accent short at
  rest -> full on hover/open, slot numbers 01.., line start dot + breathing end ring, picker "N OPTIONS", hint adds
  scroll to zoom. Layout/features unchanged.
- DONE christmas theme v1 (untested): homigrad/cl_theme_christmas.lua. cvars hg_theme_christmas (default 0),
  hg_theme_snow_hud, hg_theme_snow_amount, registered in Settings > UI. Snow in DrawOverlay (3 depths, gusting wind,
  settles along bottom while cursor visible, melts in game), frost edges in menus, accent swap: surface.SetDrawColor
  wrapped only while on -> exact (235|236 grey) untextured = holly red 214,72,72 (77 uses across 22 files).
  Files that cached surface.SetDrawColor locally won't swap. hg.Theme.Christmas() for future per-menu touches.
- DONE loadout submenus (role editor, cl_menu_traitor OpenRoleEditor, untested): preview gets meta line (pts · price ·
  LVL · status chip via AccessStateFn), summary panel (segmented points bar w/ hovered-item preview, EQUIPPED chips),
  hint when nothing hovered; no-preset sidebar gets LEVEL/BALANCE/UNLOCKED/POINTS rows + unlock progress bar;
  bottom line now just BALANCE.
- DONE evaluate (untested): homigrad/sv_evaluate.lua + cl_evaluate.lua. Traitor radial "Evaluate" (label shows
  unlock countdown / cooldown), server checks traitor + homicide family + 300s since zb.ROUND_START + 30s cooldown
  + 0.5s spam guard. Kills: PlayerDeath credited to attacker or last hitter within 60s (EntityTakeDamage incl.
  ragdoll owner + HomigradDamage), non-traitor victims only, reset on ZB_StartRound/EndRound (+ hg_evaluate_reset
  broadcast). Client: CreateMove pulls pitch to 58 (yaw free) for 0.45s in / 4.2s hold / 0.6s out, skipped when
  ragdolled; card rises from bottom: kills, closest BYSTANDER/HERO (isGunner/isPolice) + live arrow to snapshot pos +
  metres, cooldown bar. Cmds hg_evaluate, hg_evaluate_test (admin/SP, bypasses checks).
- DONE blood vomit (untested): homigrad/sv_blood_vomit.lua. HomigradDamage (sv_input.lua:1386 hook_Run) on
  HITGROUP_STOMACH + DMG_CLUB/DMG_CRUSH (not fall): chance 0 at hg_bloodvomit_min (22) -> 60% just under
  hg_bloodvomit_sure (42), certain at/above. 6s cooldown. +internalBleed 0.4-1.2, 0.35-0.8s later
  hg.organism.Vomit (existing sound/stream/mask/back-choke, -200 blood), Blood decal under head, SendBloodScreen
  0.45-0.95, thought; severity >0.75 -> second mouthful ~2s later. hg.BloodVomit(ply, sev); cmd bloodvomit_test [0-1].
- DONE broken-teeth thoughts (untested): sv_teeth.lua. KnockTeeth -> LostThought (1 / 2-3 / 4+ or 12+ total lists,
  0.9-1.6s delay, 8s gap, players only, conscious). Ambient thought every 70-140s while teeth_broken > 0 (few / 6+
  lists), pushed back after a "lost" thought. Cmd teeth_test [count].
- DONE overdose (untested): user's Downloads\overdose.zip. Only cl_analgesia_prism.lua is overdose code -> added as
  lua/homigrad/cl_analgesia_prism.lua (analgesia >1.5..4: world LightmappedGeneric textures drift + 6 RT melt slots,
  faces of all bodies twist; restored every PostRender). Fixes: shader find() (accepts _DX9), rejected-texture cache,
  Settings > Gameplay "Overdose visuals" (hg_overdose_fx 0-1). The zip's sh_equiprender/sh_utility/fake/sh_render/
  new_appearance cl_init are OLDER copies of repo files - NOT copied (would revert work). sv_overdose_test.lua: cmd
  overdose_test [0-4] sets real org.analgesia (decays 1/240s; >1.5 hurts breathing).
- DONE mist fade (untested): sh_neck_slash.lua SpawnNeckMist (used by neck slash, skull crack, curb stomp via
  ZC_NeckCloud). 3 layers: burst (n, 0.6-1s, drag 140), body (0.7n, 1.8-2.8s, swells to 11-18), haze (n/3, 3.5-5s,
  faint, rises, 22-32). Per-particle think (closure, 0.03s): alpha hold then smoothstep out, ease-out-cubic size,
  darkens to rust; shared per-cloud wind. Main chunk now ~183/200 locals - put new helpers in NX table.
- DONE attachment menu restyle (untested): weapons/homigrad_base/sh_attachment.lua CreateMenu. Frame 1180x660:
  stage left (DModelPanel of wep.WorldModel, sway +-16 yaw around render-bounds center, light pool), slot boxes
  (sight/mount/barrel=MUZZLE/grip/underbarrel/magwell=MAGAZINE; shown if supported in availableAttachments, fitted,
  or pocket item for it) with lines to bbox-projected anchors (ToScreen calibrated vs look-at), mirrored when muzzle
  on left; box click = filter list (PlacementOf = server lookup), "SHOW ALL" header. List moved to right column
  (470 wide), rows/sections/drop/click/right-click unchanged. Fitted attachments are NOT drawn on the stage model.
- DONE inspect/reload ammo UI (untested): weapons/homigrad_base/shared.lua. Old draw method renamed "Legacy";
  new "Default": panel bottom-right (dark right-to-left gradient, hairline, accent), up to 8 next rounds as bullet
  icons (chambered rightmost + tick, kick on shot), +N MAGS/LOOSE, ammo name (game.GetAmmoName of the loaded type),
  rough fill text ("About half"...) while inspecting/holding R (no exact count, as before), reload bar + "RELOADING
  1.2s" from self.reload / StaminaReloadTime. Same show triggers + reload in progress.
- DONE charged fake kicks (untested): fake/sv_control.lua. One leg + grounded: hold = KickCharge (leg chambers
  over 0.35s: thigh Right +60, calf -95, foot -82), release = KickRelease fires for 0.35s (force x1..2.4, damage
  12 x1..2.5 = 30 cap, push x1..2.2; charge 0.08..1.0s), sound on release, damage once (respects kickCooldownEnd).
  Dropkick Resolve deferred until the fired kick ends. Airborne or both legs = old instant extension/slide.
  Crouch leg pose skipped while a charged kick is out. hg.FakeKickCharge = {MIN,MAX,FIRE,DMG,PUSH} tunable.
  FIXED pre-existing bug: kick cooldown path did `return` inside the hg.ragdollFake loop (Think "Fake"), skipping
  every later ragdolled player that tick + the rest of this player's update. Now if/else (cooldown skips only that
  kick; also clears a pending charge). Both legs.
- DONE ui polish pass 1 (untested): initpost/cl_derma_skin.lua (global ForceDermaSkin "ZCity") -> Fractured
  monochrome. hg.VGUI colours grey (only this skin uses them). FracGlass/FracTicks helpers: frames (no red title
  bar, hairline + corner ticks, light titles), buttons, text entries (dark field, light text via colTextEntry*,
  focus underline), tooltips, DMenu + options, tabs/property sheet, scroll grip, combo arrow, category panel,
  chatbox bits. hg_font untouched. Custom Fractured screens were already styled.
- DONE ui polish pass 2 (untested): cl_hud.lua hg.BasicHudHint plate (dark glass, hairline, accent; the red
  RoundedBox CopyRight fn is unused - left), scoreboard volume slider font -> FracSB_Sub, pointshop color_reddy ->
  grey (outlines/gradient only), zchat panel bg: red pulse -> faint wash + dark glass + hairline.
- DONE ladder anims (untested): movement/sh_ladder_anims.lua. Downloaded ALC addon NOT used (needs wOS MMA pack, not
  installed). Uses ladder_up from mounted xdre slot 042 (vuth_extendedanimations register). Cycle = (z/stride)%1 (no
  per-frame net), playback rate 0, render yaw from server m_vecLadderNormal via NW2Float hg_LadderYaw (on change only).
  Skips fake/vehicle/custom anim/forcedSequence. cvars hg_ladder_anims, hg_ladder_anim_stride (40); cmd hg_ladder_debug.
- DONE artery decals (untested): homigrad/cl_artery_decals.lua. Client timer 0.3s reads networked arterialwounds
  (player + corpse's own copy), once per wound per body (player / fake / corpse) paints z_blood via HG_RawDecalEx
  (same safe path as neck cut): centre stamp + 2 around the limb + run distal. SEG table maps artery -> bone segment
  (brachial .55, wrist .82 forearm->hand since wrist entries sit at elbow, femoral .35, fibular .85 small). Carotid
  skipped (sh_neck_slash paints it). Respawn -> RemoveAllDecals if painted. cvar hg_artery_decals, cmd
  hg_artery_decals_debug.
- DONE bandage variations (untested): newbandage*.mdl only has torso/arm/leg bodygroups (no head/neck/foot) and models
  can't be compiled here, so homigrad/cl_bandage_wraps.lua draws procedural textured bands (distac/41/bandage,
  UnlitGeneric + render.ComputeLighting vertex colours, $nocull) from bandaged_limbs: head = forehead band (lower at
  back) or per-character full wrap (+ crown/jaw loop), neck band, ankle bands. Sized from head hitbox bounds + eyes
  attachment; skips scaled-0 bones (gib/amputation) and own head when camera inside. Hooked at top of
  hg.RenderBandages (weapon_bandage_sh.lua). cvar hg_bandage_wraps, cmd bandage_wrap_test head|neck|lfoot|rfoot|clear.
  Note: wound bones are physbones, so Neck1 wounds are rare (neck hits usually land as Head1).
  Note: sv_scrape.lua already exists (check "scrape" item vs user's sv_scrape.lua before building).
- DONE alt+e UI theme (untested, target assumed = choke minigame HUD, the only Alt+E UI; radial + hint plates were
  already Fractured): autorun/client/hg_choke_minigame.lua - CF.Plate dark glass behind mouse icon, FracChoke_*
  serif fonts (lazy), red "ALT+R TO STAB" -> light pulsing prompt on a plate. Test: hg_choke_sim / hg_choke_sim_stop.
- DONE mouth by volume (untested): HG_FaceSound (server hg_pain_voice.lua) now also carries sound file, loudness
  (volume x soundlevel: 60dB~.5, 75dB~.72, 90+dB 1; screams >=.85) and pitch. Client hg_pain_face_cl.lua MV block:
  silent sound.PlayFile copy (volume 0, synced via SetTime, pitch rate) read with GetLevel, normalised by running
  peak -> jaw shape; overall width = 0.3 + 0.85*loud. Fallback to old simulated curve if not a file / missing / level
  stays 0 (BASS level pre/post volume unverified). Max 4 streams, 1500u range. cvar hg_mouth_volume, cmd mouth_test
  [vol] [level]. Pain faces: hg_pain_face_cl already does per-kind pain faces (check original ask before redoing).
- DONE pain faces (untested; ask was "players in pain should visibly show it on their faces"): existing system in
  hg_pain_face_cl.lua already ran for everyone (GM:MouthMoveAnimation -> hg.mouthmove -> Face.Apply) but was weak
  (linear pain/100). Now sqrt curve grimace (0.3 -> ~0.4), slow throb, full "pain" expr when severe (sqrt>0.75), and
  wince on sudden pain rise (vs a 1.5/s baseline, >0.07; no net). Cmds face_pain_test 0-1|off, face_wince_test.
- DONE scrape (untested): user's sv_scrape.lua was already in repo (+ later fixes). Loop file rem_scrapeloop.mp3 never
  existed -> silent. Added sound/fractured/scrapeloop.mp3 (user's file, NEW repo sound/ folder; must also be copied to
  addons). sv_scrape: SCRAPE_LOOP path, file.Exists guard, restart when the mp3 ends (no loop points). Client
  fake/cl_ragdoll_scrape.lua: stands down when that file exists (no double loop); FIXED pre-existing bugs: sound.Play
  returns nothing (looping wav re-fired every 2s, unstoppable) -> sound.PlayFile 3d + EnableLooping; isPlaying used
  nonexistent chan:IsPlaying -> GetState. Unverified: CreateSound not caught by EntityEmitSound scrape blockers.
- DONE head-impact flash (untested): headtrauma_flash + headhit.mp3 + dazed blink already existed for melee/bone hits
  (sv_bone/sv_organs -> cl_utility receiver -> hg.dazedUntil -> cl_eyes). Missing piece was MeleeCity's ragdoll
  head-collision trigger (Fractured's sv_ragdoll_fall_sounds was trimmed). New fake/sv_head_impact_flash.lua:
  "Ragdoll Collide" on Head1 physbone, speed INTO surface (rel vel . normal) >= hg_headimpact_speed (260), strength
  scales flash time .35-.9 / size 1600-2800, shares HeadDisorientFlashCooldown. cvar hg_headimpact_flash, cmd
  headimpact_test [0-1].
- DONE head gib sounds (untested): Gib_Input head sounds (3 stock sounds at once, vol 2, pitch 75 = muddy) replaced
  by new gib/sv_headgib_sound.lua hg.HeadGibSound: crack (content gore/skullopen1-3 > bones/bone1-8 > stock break) +
  squelch, burst at +0.05s, 2-3 small splats; no-repeat picks, vol <=1. PlayGibFleshSound used nonexistent
  flesh1-10.wav (silent) -> hg.GibChunkSound. cvar hg_headgib_volume, cmd headgib_sound_test.
- DONE metal clash sparks (untested): melee_combat already sent hg_meleefx (tier + both materials) for blocks/
  parries/clashes; client sparked whenever the BLOCKER was metal (wood bat/fist on metal sparked too). Now
  cl_melee_combat.lua: sparks only when both metal -> metalClash: streaking effects/spark shower (gravity, bounce,
  sideways across blades, count by tier), yellowflare flash, short warm dlight, small MetalSpark glint. Old sparks()
  removed. Visual only. cvar hg_melee_sparks (client), cmd melee_clash_test [weak|strong|parry|clash].
- DONE russian (untested): no localization existed. New autorun/client/_hg_lang_ru.lua (underscore = loads before
  other client autorun): hg_language 0/1 (Settings > UI > Language, choice). DICT ~190 lower-case English->Russian
  phrases (pause menu, settings menu + options, scoreboard, roles/round end, common words, admin round buttons).
  Wraps draw.SimpleText/SimpleTextOutlined/DrawText, surface.DrawText/GetTextSize, Panel SetText/SetTooltip (skips
  TextEntry/RichText); whole-phrase match, keeps casing (Cyrillic upper/lower), tolerates trailing ":"/"...";
  bounded cache. cl_settings_menu NewScramble calls hg.L (decode effect types out Russian). cmd hg_lang_test <text>.
  Known: exact-match phrases only (thoughts/notify mostly stay English); a player literally named e.g. "Hero" would be
  translated; settings search still matches English titles.
- DONE burning-fake anims (untested): "ragdoll folder" = Downloads/artagdoll_wip_3581080510 (behaviors/burning.lua:
  sine torque on calves/arms + idleonfire pose via its active-ragdoll system). New fake/sv_burning_fake.lua (standalone):
  Think over players whose FakeRagdoll IsOnFire + conscious + canmove: per-limb sine angular accel (calves/thighs kick,
  upper/forearms flail, head whips, chest writhes; per-limb phase/speed), damping, periodic whole-body roll; tires
  ~6s->25s to 35%, stamina scales; arms skipped while grabbing (ConsRH/LH) or attack keys held. Burn darkening already
  in burn/sv_burn.lua. cvars hg_burnfake_anims, hg_burnfake_strength; cmd burnfake_test [secs]. Axes guessed from ref.
- DONE frantic falling (untested): existing autorun/server/hg_highfall_fake.lua fakes on fast falls and added 1.15s of
  random VectorRand impulses (jitter). New fake/sv_frantic_fall.lua: conscious faked body falling (pelvis vz < -280,
  >0.12s, nothing within 64u below): arms windmill (2-axis circle, opposite phase), forearms grab, thighs/calves bicycle
  (90deg offset), head jerks; rate/strength scale with fall speed; skips fire/neck slash/water/grab/attack keys. highfall
  file skips its jitter when hg.FranticFall cvar on. cvars hg_frantic_fall, hg_frantic_fall_speed; cmd
  frantic_fall_test [height].
- DONE falling screams (untested): rewrote autorun/server/hg_female_fall_sound.lua. Cut-off causes: 1 tick of vz >
  -250 stopped it; 3.16s mp3 restarted every 1.8s on CHAN_AUTO (voice limiter blocked/overlapped); hard StopSound on
  landing; female only. Now CSoundPatch, one line at a time (next after duration+0.12s, no back-to-back repeat), 0.4s
  grace through speed dips, fade 0.12s on landing / 0.4s calm, instant on death/otrub/neck slash; holds hgVoiceBusy
  while screaming, releases on landing. Male lines: HL2 vo/npc/male01 no02/help01/no01; female: female_falling.mp3 +
  female01 no02/help01. Level 75. cvars renamed hg_fall_scream / hg_fall_scream_volume (old hg_female_fall_* gone);
  cmd fall_scream_test [female|male]. Unused meleecity_custom_content/sound/fall/falls_01-07.wav not identified.
- DONE f6 admin menu (untested): F6 = autorun/client/cl_zc_abusepanel.lua (Skeet style) + sv_zc_abusepanel.lua.
  Server: kick takes a reason (ULib.kick if present), NEW ban "<min>|<reason>" (ULib.ban else banid+writeid+kick),
  both refuse self / other panel-access admins; new target actions bloodvomit (hg.BloodVomit), extinguish, unburn
  (hg.Burn.Clear), fake; round action rerollqueue (zb.RerollChances + SyncForceModeToAdmins). Client: target grid
  +Fake/Vomit blood/Extinguish/Clear burns/Kick.../Ban..., round grid +Player stats.../Mode queue.../Reroll queue;
  frame 850->910 max. New cl_zc_abuse_sub.lua (Skeet windows): Kick (reason), Ban (reason, 1h/1d/1w/30d/perm,
  2-click confirm), Stats (search, online+offline rows, edit karma/level/xp/fracture/kills/deaths/beststreak -> existing
  HG_XPAdminSave; rows via new hooks HG_XPAdminRows/Karma/Saved added in xp/cl_xp_admin.lua), Queue (zb.RoundList
  working copy, ^ v x, add from zb.availableModes, Save=ZB_UpdateRoundList, Revert, Reroll, Clear; auto-pulls server
  changes when not dirty). Note: an earlier "Set next" pick (zb.AbusePickedMode) still overrides queue slot 1.
- DONE broken-jaw chat (untested): sv_comunication.lua funca (HG_PlayerSay "huy") replaced 1/3 letters with "-".
  New hg.BrokenJawSpeech(txt, severity) in same file: lowercase, per-letter clenched-teeth substitutions (s->sh,
  r/l->w, stops mushy, breathy vowels), digraphs (ch/sh/th/ck/ph), pauses "..." and groans between words, chances scale
  with severity (jaw==1 -> 1, dislocation only -> 0.6). Non-ASCII left as typed. cmd jaw_chat_test [text].
- DONE furcity clientside (untested): new client userinfo cvar hg_furcity_cl (Settings > UI > Furcity) in
  autorun/client/_hg_lang_ru.lua: the text layer (hg.L, wraps draw/surface/SetText) furrifies every string via
  hg.FurrifyPhrase once and caches it (random fn -> no flicker), after any Russian translation. sv_comunication
  furrify hook also fires for ply:GetInfoNum("hg_furcity_cl")==1 -> their chat furrified for everyone. Server
  hg_furcity kept (forces everyone; settings title updated).
- DONE dislocation minigame (untested): radial menu already called hg.StartDislocationMinigame but no client file
  existed (always fell back to hg_fixdislocation). New organism/tier_1/cl_dislocation_minigame.lua: drawn socket +
  loose bone, grab head, heavy drag, straightens near socket, pulling away = Hurt (pain net, flash, shake), seats ->
  success. sv_organism.lua handlers rewritten: new net hg_dislocation_minigame_start creates ply.hgDislo session;
  pain/success only accepted for that patient+limb, 200u range, pain rate-limited 0.25s, success needs >=1s play.
  cmd dislocation_minigame_test [1 leg|2 arm|3 jaw] (visual only).
- DONE randomise loadout (untested): cl_menu_traitor.lua sidebar "Randomise: ON/OFF" (above Clear All) sets
  loadout.random (kept by client SanitizeLoadout; hand-picked items kept underneath). Random mode: owned rows blue
  (PaintLoadoutRow isRandom arg), selecting blocked (buying still works), owned guns show addon rows, points box
  says RANDOM. Server: XP.RandomLoadout(ply, roleId) in xp/sv_xp.lua (owned/level-gated only, <= maxPoints,
  exclusions, hero gun first, traitor skillset 50% none / never damned, addons 60% for rolled guns).
  sh_homicide MaybeRandomise in ApplyTraitor/HeroLoadout. cmd loadout_random_test [traitor|hero].
  FIXED after: MaybeRandomise now runs XP.SanitizeForPlayer on non-random loadouts (owned/level, points,
  exclusions, addon parents). Empty traitor loadout now gets catalog defaults (mp-80 + buck knife) instead of
  the over-budget LegacyTraitorLoadout.
- DONE sound content folder: moved addons/fractured content/sound (6847 files, 1.87 GB) to new addon
  addons/fractured sound content/sound (+ addon.json "Fractured Sound Content", servercontent). Repo's
  sound/fractured/scrapeloop.mp3 moved there too (repo sound/ folder removed). Paths unchanged (GMod merges
  sound/). loader.lua: commented placeholder for the sound addon's Workshop ID.
- NOTE: "allow choking people while faked" (list line 123) was dropped from NEXT at some point - ask user.
- DONE arm-hit disarm (untested): new homigrad/sv_arm_disarm.lua, HomigradDamage hook on arm hitgroups
  (bullet/buckshot/club/slash/crush), dmg = harm*100 (unscaled). Chance = clamp((dmg-min)/55)*0.85 x location
  (hand 1 / forearm 0.6 / upper 0.3, by distance to hand/forearm bones) x arm (right 1, left 0.5 two-handed
  else 0.1), +0.25 if that arm broken, cap 0.95. Pellets in one tick summed, rolled once. Drops via
  hg.drop(ply, wep, nil, 60) + Notify (6s cd). Skips hands/physgun/toolgun/NoDrop/otrub; works on fake ragdolls.
  cvars hg_disarm, hg_disarm_mindamage 12, hg_disarm_mul 1. cmd disarm_test [right|left] [dmg] [hand|forearm|upper].
- DONE smooth menu transitions (untested): new autorun/client/cl_frac_menu_transitions.lua overrides Panel meta
  MakePopup (fade in 0.16s, once per panel) and Remove (fade out 0.12s, input off, real remove on finish + timer
  backstop, repeat Remove during fade ignored) and DFrame.Close (fade then original Close; hidden-only windows get
  alpha/input restored). Skips DMenu/DTooltip/etc and panel.hgNoTransition (set in zchat SetActive). cvar
  hg_menu_transitions (Settings > UI). cmd menu_transition_test. F4 traitor panel already slid smoothly (no change).
- DONE choke while faked (untested): original Z-City-main had the Shift+Alt weld choke in sv_control enabled; MeleeCity
  commented it out (and lost the org.choking effect block). Chose instead to make Fractured's Alt+E choke
  (weapon_hands_sh, rag.Strangler -> oxygen/escape/minigame UI/antispin) work for a faked attacker:
  HandleAltUse trace filters own FakeRagdoll (was hitting own body), StartChoke refuses self and clears
  attacker ragdoll ConsLH/ConsRH, Think uses new SWEP:ChokeHoldFaked (ragdoll hands 5/7 shadowed to the
  victim's neck sides, victim head to hands clamped 10u from spine, breaks > 75u). sv_control: Shift/Alt hand
  grabs skipped while wep:GetIsChoking() (inlined, no new local). The old Shift+Alt weld code stays commented.
- DONE Undercover Cop mode (untested): new modes/homicide_undercover (sh/sv/cl), round type "undercover"
  (chance 0.05). Types.undercover = copy of standard + TraitorLoot (P22 + 1 mag + supressor4, shitty IED, big
  bandage, poison1), GunManLoot = Peacekeeper (revolver357 + 2 cylinders, handcuffs, bandage, big bandage),
  EveryoneLoot (pocketknife), TraitorCount (2 if >=8 players else 1). Roles "Undercover Cop"/"Peacekeeper".
  sv_homicide: generic TraitorCount override in Intermission, "undercover" in noTraitorTypes (no loadouts, all
  cops get the kit), generic EveryoneLoot call in SpawnPlayers. Mid-round respawn also gets the pocket knife.
- DONE Deathmatch London (untested): new modes/dm_london = copy of dm_melee (names/net/hooks renamed:
  dm_london_start/end, DisallowShooting_dm_london, ZoneSoundThink_dm_london, bober_dm_london). RoundStart:
  each fighter a random blade from hand-picked LONDON_BLADES (16, filtered by weapons.GetStored), no armour,
  walkie/bandage/tourniquet kept. Chance 0.04. (pickMeleeWeapon/tblarmors left unused in the copy.)
- DONE Homicide Hitman (untested): new modes/homicide_hitman (sh/sv/cl), type "hitman" chance 0.05. 1 traitor
  (TraitorCount), TraitorLoot empty + "hitman" in noTraitorTypes (spawns with nothing), standard hero/police.
  Targets = ceil(others/3) clamped 1..4, sent by name (CurAppearance.AName) to traitors only via
  HG_HitmanTargets; any death/disconnect crosses off; all dead = hitman wins (copied from framed). F4 panel
  "Targets" on the left (FracTraitorPanelOwners.hitman). cmd hitman_targets_test.
- DONE Deathmatch Africa (untested): modes/dm_africa = copy of dm_london (names/hooks renamed). RoundStart:
  SetPlayerClass("dm_africa") then hands + ONE random stick/spear (AFRICA_STICKS 9, filtered), nothing else, no
  armour, role "Warrior". New class lua/homigrad/playerclass/classes/sh_dm_africa.lua: model from Male 01/03,
  Female 03/06 with matching clothes/facemap, no accessories, real first+last name (no stereotype names -
  declined), applied via ApplyAppearance(ply, app, false, true).
- DONE See No Evil (untested): modes/homicide_seenoevil (sh/sv/cl), type "seenoevil" chance 0.05, TraitorCount 1,
  standard loadouts/hero/police. New generic Types[x].SpawnAppearance(ply) call in sv_homicide SpawnPlayers (after
  disguised block, pcall). Shared look = one GetRandomAppearance per round (reset ZB_PreRoundStart), AColor white,
  no accessories/bodygroups, ForceApplyAppearance(copy); respawns re-dressed. Silence: CanListenOthers returns
  false for living speakers (ChatLogic: text + voice) + HG_PlayerSay blanks text (commands still run, read raw
  text), notify every 5s. Dead still talk to dead. cmd seenoevil_test.
- DONE Hide and Seek (untested): modes/hideandseek (sh/sv/cl). User answers: armour masks (mask1-3), seekers melee
  only, 60 s hide (cvar hg_hns_hidetime), FPV drone = user subscribes workshop 3539252067 (given if
  weapons.GetStored("offpv_tablet")). Intermission picks round(n/4) seekers (team 0, first = lead), hiders team 1;
  RoundStart spawns hiders, seekers stay dead (waiting screen) until timer HNS_ReleaseSeekers -> spawn + kit
  (hands, melee choice buck/fireaxe/hatchet via net hns_melee + cvar hg_hns_melee, random mask; lead: sledgehammer,
  offpv_tablet, vest2+helmet1). GetLootTable = heals/hammer/ent_ammo_nails/ducttape list. End: all hiders dead or
  (after release) all seekers dead; timeout -> hiders win. Music copied to addons/fractured sound content/sound/
  fractured/hideandseek.mp3 (hiders: intro fade 5-12s; seekers: loop until released). Intro letterbox title.
  Executions: manhunt_kills.lua refactored concommand into MH.TryKill(ply, want, target) + hook MH_CanExecute;
  seekers ALT+E (PlayerPostThink) on hiders, behind-rule kept; prompt in cl. fireaxe added to MH.ByWeapon.
  cmds hns_release_now, hns_status. NOTE: cl_ files load BEFORE sh_ in mode folders (alphabetical).
- DONE Nose bleeds (untested): lua/autorun/sh_nosebleed.lua already had drips, face streak, screen blood. Added:
  thought gated by hg_newthoughts with severity text (1 bleeding / 2 busted / 3 broken); server left-hand wipe
  (every 6-12 s while bleeding, 35%, only if LeftHandFree: no fake, no artery hold, not cuffed, left arm OK,
  hands with fists down or one-handed holdtype, not pistols) -> NWFloat hg_nosewipe_at; client: ShouldTPIK
  wrapper off during wipe (1.7 s), Think hook solves left arm to nose with hg.PoseArmC (from sh_arm_artery),
  wipe shortens the streak. cmd nosebleed_test [sev] [wipe]. NOTE: sh_render calls hg.ApplyWoundPose which is
  never defined (dead hook).
- DONE Prosthetics (untested): lua/homigrad/sh_prosthetics.lua (hg.Prosthetics: bases bat/metal bat/lead pipe/
  gym stick/cue/table leg/chair leg; CanCraft = engineer T1+ or builder T2+; radial "Craft prosthetic" ->
  hg_craft_prosthetic (base + 40 tape); PickLimb/CanApply needs org.<limb>amputated + tourniquet on that limb;
  Attach sets org.<limb>prosthetic + NetVar "Prosthetics" {limb=baseClass} on player/fake/death ragdoll;
  hg.RenderProsthetics draws base model from stump bone + tape boxes, called in fake/sh_render.lua after
  tourniquets). weapon_hg_prosthetic.lua (bandage base, NetworkVar ProsBase, LMB self / RMB other).
  sv_organism: leg amputation needfake skipped when <leg>prosthetic; reset clears. Arms are visual only.
  cmd prosthetic_test <limb> <base>. HandleAtMax table per model if a piece shows flipped.
- DONE Emotion rewrite (untested): organism/tier_1/modules/sv_emotion.lua + cl_emotion.lua fully replaced
  (old mcity module: grayscale/movement/stamina penalties/music gone; org.anger/fear etc in sv_pulse untouched).
  hg.Emotions: 10 meters 0-100 (isolation sadness anger happiness joy anguish bravery bloodlust scared paranoia),
  1 s timer, active in base-hmcd modes while ROUND_STATE==1 + E.Classes {indian} anywhere. Thoughts via Notify:
  45 s round quiet, 30-55 s global gap, 90-160 s per emotion, events forced (8 s min gap), no repeats.
  Karma vulnerability 1 + (100-k)/80 (0.85..2). Sounds: sobs armartery/<sex>/sob_1-3, cries cry1/cry2.wav +
  femalecry, laughs HL2 barney / alyx (unverified paths). Net: hg_emo_fx (2x UInt7 to owner on change),
  hg_emo_halluc (client spawns blacked charple figure, fades when looked at). Corpses: rag.hgEmoCorpse/Killer/
  HurtBy (never mourn own). cmds hg_emotion help|evaluate|set|event|cry|laugh|halluc|say|clear,
  hg_emotion_evaluate [name], cvars hg_emotions_force, hg_emotions_enabled.
- DONE Fear/Strange swap: user answer "replace fractureds strange with mcity fear". mcity has NO fear mode; its
  strange (horror) mode copied over modes/strange/* (adds soe + gunfreezone type names, intro says "Homicide").
  Kept: fractured GetLootTable tier fix, Chance 0.04 (mcity 0). Fractured homicide_fear left untouched.
- DONE: get-up remake (stock fake exit restored; sv_getup.lua + hg_ragdoll_anim stand-ups using mixamomovementanims.mdl; WWE base/modules/animator re-added from z_wwe package; hg_getup_anim, hg_getup_test). Untested in game.
- NEXT: list complete. Leftovers: workshop "failed to parse addon" error; bug 12 waits on hg_hands_camera_ik 0 test.
- MODES: Undercover Cop, Deathmatch London, Homicide Hitman, Deathmatch Africa (NEUTRAL names only), See No Evil, Hide and Seek
- NOSE BLEEDS, PROSTHETIC LIMBS, EMOTION SYSTEM rewrite (mcity based), FEAR/STRANGE swap, GET UP remake
- Question: crying sounds in zcity? (sv_emotion.lua crySound - check)

## Status (2026-12-18)
- [x] client edits sh_neck_slash  - [x] server edits sh_neck_slash  - [x] hg_stumble API (hg.StartRagdollStumble/StopRagdollStumble)
- [x] voice cutoff  - [x] sv_organs gate  - [x] posture export (hg.LockBrainPosture)  - [x] wound clutch skip
- [x] screen blood + body decals (hg.BodyBloodHit)  - [x] face neck expr  - [x] structure check (scratchpad luacheck.ps1, no real Lua on PC)
- NOT playtested in GMod. Test cmds: neckslash_test small|medium|large, neckslash_test bullet light|medium|heavy [death|alive]
- hg_neckslash_bullets default now 1 (FCVAR_ARCHIVE: a saved 0 stays 0)
- Next phases: UI, round end vote, general bugs list, additions, modes, emotion rewrite, get-up remake

- DONE (untested) 2026-12-19: faulty wiring (fiber wire held model on weapon_melee base, look-at prompt, tazer.wav stopped after 3-5s, KO 1.5-3s after shock via org.unconUntil); neck slash (no brain/skull dmg from throat hits via hg.IsNeckSlashHit; sv_blood skips carotid o2 drain + double artery bleed while hgNeckSlashActive; DRAIN_PER_SEC 150; SendVoice gated when otrub/dead + stop on KO/death); stumble (thighs/hands may touch, 0.4s grace, hg_stumble_debug, hg_stumble_test).
- NEXT (user approved, after 5h reset): neck hold animation - thirdperson weapon floats + holding arm bends, no anim on floor, must override posturing/stiffening/wound hold.

## Status (2026-12-20): IED walls, Gang Wars audio, death report
- IEDs: hg.SpawnIEDBomb (lua/autorun/server/hg_ied_placement.lua). Normal + Better IED (CanWallAttach=true) place the box flush and freeze it on static walls/ceilings; Shitty IED (CanWallAttach=false) unchanged. Explosion code untouched.
- Gang Wars: gwars + gwars_melee intro = sound/fractured/music/gangwarintro.mp3, round end = gangwarend.mp3 (fade helper lua/autorun/client/cl_frac_soundfade.lua); old ghetto tracks kept. Audio files copied into addons/content/sound/fractured/music/.
- Death report (Settings > UI > Death screen = "Death report" (hg_death_style 2); detail row hg_death_report_detail 0 detailed / 1 simplified): lua/homigrad/hud/sv_death_report.lua + cl_death_report.lua. Per-round stats, real organism organ/bone diff via PreHomigradDamage/HomigradDamage, real hit dots mapped with victim bones (fade in), severity-tinted white silhouette masks (materials/frac_deathreport/sil_*.vmt+png, 512x1024, copied to addons/content/materials too). Every area plays 1s back to back: human+wounds, killed by (in-game user/username/steamid), your stats, dealt/taken damage, better luck next time + space. Space skips, then plays goodbye.mp3 (fade out). Old death shatter stands down for style 2.
- Test: console `deathreport_test` (client preview, ignores setting; cvar hg_death_report_detail 0/1).
- NOT playtested in GMod.

## Status (2026-12-21): pain shaders, HD explosions, Shootout intro
- Pain shaders (1800pain pack): new lua/homigrad/organism/tier_1/modules/cl_painfx_shaders.lua layered on cl_painfx.lua. Severity bands from org.pain: moderate (35+) ordered dither from pp/pp_ordered_dither blended over the frame; severe (55+) pulsing red/dark outline from pp/vlazed/outline; 45+ desaturation/contrast/red pressure grade; 90+ agony heartbeat pulses all layers. Uses hg_painfx / hg_painfx_scale + new cvar hg_painfx_shaders (default 1). Existing suppression code (SIB_Suppresss in cl_utility.lua) left untouched. Shader assets copied to addons/content (materials/pp/*, shaders/fxc/*, gui/postprocess icons). Preview: `hg_painfx_shader_test <0-150|off>`.
- Explosions (1800 explosion pack): lua/autorun/sh_hg_explosion_fx.lua registers of_explosion_hd/rtbr/jb PCFs; old pcf_jack explosion particles replaced across grenade/breach/slam/claymore/projectile/RPG/IED/bombvest/ammo/slugcat. Mapping: default/grenade of_hd_explosion, RPG/big env_explosion of_rtbr_explosion_rpg, shrapnel/claymore of_jb_explosion. env_explosion keeps damage/sound/decals but suppresses stock fireball/particles (spawnflags 4+512) and plays new particle on Explode. Assets already in addons/content (particles/materials).
- Shootout intro: cl_shootout.lua now plays three typed/erased green glowing lines at lower-left (same MW intro style, 20 cps, write/disappear sounds, 1s line stagger, line height 14): "North Hollywood, Los Angeles, California, U.S." / "Bank of America" / "February 28, 1997. 9:16 AM". sv_shootout.lua notification fallback uses same text.
- NOT playtested in GMod. Test: `hg_painfx_shader_test 40/70/110/off`; throw/trigger grenade, IED, RPG, breach charge and env_explosion vehicle; start shootout round.

## Status (2026-12-22): stiffening modes ported from Artagdoll/ReAgdoll
- New lua/autorun/server/hg_stiffening_modes.lua. `hg_stiffen_mode` 0 = original Fractured E.Stiffen, 1 = Artagdoll (default), 2 = ReAgdoll.
- Mode 1 copies Artagdoll headshot behavior (headshot.lua + stiff.lua): head impulse 3000/torque 1500 (cvars hg_stiffen_hs_force/hg_stiffen_hs_torque), zero damping, random reaction 1 limp (StuntWall, 1.5 str, 1.8s +-20%), 2 stiffen (NewHeadshot 4 str, 0.65s +-20%, RagdollStiffener Apply at 0.35s), 3 drop, 4 decerebrate (Decerebrate rate 0.5, 4 str, 4s death delay). hg_stiffen_reaction 0 random / 1-4 forces choice. Artagdoll RagdollStiffener: AdvBallsocket per bone i=1..count-1, local pos from entity WorldToLocal, limits -230..230, friction 0, nocollide 1, damping 0/0 + half mass while active (mass/damping restored on remove). Constraints removed at duration + 4s death delay.
- Mode 2 copies ReAgdoll RDstiff: phys_hinge parent/child constraints (forcelimit/torquelimit 1000, spawnflags 1), bonesets allbody/headshot/balancing, friction allbody Rand(.25,.5), headshot Rand(.5,1), balancing .75; hg_stiffen_boneset 0 auto (headshot) / 1 allbody / 2 headshot / 3 balancing. Timed removal; blocks fake control while active.
- Headshot reaction triggers on nonlethal hard head hits (>=12 dmg in custom modes; legacy still >=50) and on RagdollDeath when recent head hit. Custom decerebrate rigidity hooks into hg_euphoria decerebrate rigidity (mode 1 Artagdoll stiffener 13s; mode 2 ReAgdoll allbody 13s). Existing E.Stiffen still used by postures/seizures/rigor and legacy mode.
- Test: convars hg_stiffen_mode 0/1/2, hg_stiffen_reaction 0-4, hg_stiffen_boneset 0-3. No self-trigger command; reactions only fire from real damage on players, bots and NPC ragdolls (nonlethal head hit >=12 or RagdollDeath recent head hit).
- NOT playtested in GMod.

## Status (2026-12-22): legacy stiffening immediate + still relax cycle
- `hg_stiffen_mode` default is now 0 (legacy). Keep legacy E.Stiffen for head trauma + rigidity only.
- Immediate in-ragdoll lock: `E.StiffenImmediate` (hg_euphoria.lua) calls the original ApplyStiffen synchronously. Head-hit hook calls it right after ForceDown creates the ragdoll, only if the victim did not already have a FakeRagdoll (no freezing an existing sitting pose). Fatal headshots no longer have a separate stiffener; they are routed through the existing hg_euphoria_decerebrate_rigidity RagdollDeath hook (fatal headshots bypass the chance roll, lock immediately in the fresh death ragdoll, 13s + 2s soft restage).
- Still-cycle: legacy stiffening sessions are tracked; once the body has moved then becomes completely still (all bones asleep or linear/angular velocity <= ~2), constraints are removed instantly for 0.5s (E.Stiffened stays set so fake control stays blocked) and re-applied in the settled pose. One cycle per stiffening session. Expiry now handled by the Think loop (smooth Unstiffen as before).
- Removed stiffening from postures (sv_posture_force.lua: StiffenPosture, POSTURE_STIFF_BONES, death/posture lock timers, Unstiffen on posture clear) and seizures (sv_spasms.lua: tonic E.Stiffen/Unstiffen, tonicOn stiff state, StopSeizure unstiffen/suppression). Seizure tonic phase keeps its initial jerk only.
- Removed standalone damping stiffener lua/autorun/server/hg_stiffening_test.lua and its sv_control.lua unconscious ragdoll.power block.
- Fatal headshot RagdollDeath hook removed from hg_stiffening_modes.lua; nonlethal alternate-mode hook still passes to CustomStiffenHeadHit only when hg_stiffen_mode != 0.
- Remaining E.Stiffen sources: head trauma (head-hit hook / CustomStiffenHeadHit), decerebrate rigidity (or CustomStiffenRigidity), rigor mortis. Taser plank remains its own weapon feature.
- NOT playtested in GMod. Test: headshot a standing bot/player (nonlethal hard hit) -> should lock immediately in ragdoll and fall like a plank, settle -> relax 0.5s -> re-stiffen; kill by headshot -> decerebrate rigidity immediately; posture/seizure no longer lock bones; long postures stay limp after posture drive stops.
- PENDING (user approved, implement next session): allow death posturing + stiffening together without conflict. Use legacy core bone whitelist (torso/head/legs, no arms) for immediate plank lock; posture drive filtered to free arm bones; when posture settles (~0.5-1s or angles near target), stop drive and re-lock with arms included for remaining duration. Make decerebrate rigidity + hg_posture_death coordinate instead of ClearPosture/skip; do not weaken constraint force limits.

## Status (2026-12-23): merged latest Fractured build (fractureddddd)
- Overlaid 67 new and 92 upstream-changed Lua files from the latest build; kept local-only files (Shootout mode/weapons, IED placement, Gang Wars fade, dropkick.lua, death report HUD, pain shaders, HD explosion FX, stiffening modes, local armor entities/configs).
- Shared-file merges: hg_euphoria.lua keeps local immediate/cycle stiffening + fatal-headshot rigidity and adds upstream corpse_stiffening switch; cl_death_shatter.lua takes upstream glass polish/handover while keeping style 2 death report takeover; cl_gwars.lua keeps local intro/end audio and adds upstream text clipping fix; ent_hg_breachcharge keeps HD blast particle and adds upstream explosion effect call; local exports hg.InitArmor, hg.ArmorProtec, hg.DrawSimpleOverlay kept for local armor/Shootout; Shitty IED CanWallAttach=false kept.
- Removed upstream-reintroduced old tests/dropkick files again: hg_stiffening_test.lua, sv_dropkick.lua, sv_ragdoll_kick_damage.lua, cl_frac_kick_charge.lua. Kept local sv_control.lua (local dropkick replacement owns kicks) and skipped upstream stiffening re-additions in sv_posture_force.lua and sv_spasms.lua.
- Preserved zcity.txt workshopid. NOT playtested in GMod; no new tests added. Smoke-test: dropkick_selftest/ragdoll kicks, headshot stiffening/death rigidity, posture/seizure limp behavior, Shootout, Gang Wars audio, IED wall attach, death report Space + goodbye, HD explosions, advancedblood/HnS/adminlog/headpour/menu transitions.

## Status (2026-12-23): Source-style bunnyhop + speed-scaled dropkick
- New lua/autorun/sh_hg_bhop.lua: bhop = crouch + jump within hg_bhop_window (0.18s) after landing, horizontal speed >= hg_bhop_minspeed (0.5) of run speed (no exact no-speed-loss check). Successful bhop refunds half jump stamina via sv_stamina.lua hook (hg_bhop_refund 0.5). Server NwInt hgBhopSeq drives client motion blur (hg_bhop_blur) and looping sound/fractured/bhop.mp3 (asset copied to addons/content/sound/fractured/bhop.mp3) at speed-scaled volume up to hg_bhop_volume (0.3 max).
- Fast bhop headshots: attacker speed >= 1.3x run speed while in bhop chain -> achievement "sideways" ("He's doing it sideways!" / "Hit a headshot while bhopping quickly.") registered in sv_achievements_more.lua and awarded from HomigradDamage.
- Fast bhop collision: while in bhop chain and above run speed, wall/prop/player contact (velocity drop or forward hull trace) calls hg.Fake(ply) so normal ragdoll collision/fall damage handles damage naturally (no hardcoded damage). hg_bhop_collision_ragdoll toggles.
- Dropkick speed scaling: dropkick.lua now passes impact speed into ApplyKickDamage; launch/knockback scales with impact speed relative to 450 u/s (0.35..2.4x, 1x at 450), while damage already uses CalculateAirKickDamage/CalculateKickDamage speed scaling. Selftest call updated.
- Test: client `bhop_test` prints live speed/ratio/active/blur/volume/seq; cvars hg_bhop_enable/window/minspeed/refund/blur/sound/volume/collision_ragdoll/debug; `dropkick_selftest <limb> [speed]` verifies speed-scaled damage/launch. NOT playtested in GMod.
- Blocking/parry rework recorded on FRACTURED_BUGLIST (planned, not implemented).

## Status (2026-12-23): easier bhop speed gain
- sh_hg_bhop.lua: added shared/predicted SetupMove "hg_bhop_speedgain". On each successful bhop (same crouch + jump timing/speed check) adds horizontal speed along current velocity up to hg_bhop_maxspeed * run speed. cvars hg_bhop_gain (default 35 u/s per bhop) and hg_bhop_maxspeed (default 1.8x run). Client and server both run SetupMove so prediction stays in sync; bhop_test prints gain/cap. Note existing movement cvars: hg_movement_speed_gain_mul (inertia/ground gain), hg_inertiaenabled (default 0), stock sv_airaccelerate; sh_inertia overwrites cmd wish direction with inertia so raising airaccelerate alone does not reliably build bhop speed. NOT playtested in GMod.

## Status (2026-12-23): attacker dropkick pose fix attempt
- Symptom: airborne LMB/RMB dropkick ragdoll twists/snaps limbs, arms crooked, legs end up behind instead of extended.
- Changes: dropkick.lua leg ShadowControl now routes through hg.ShadowControl logical bone indices (same path as sv_control) instead of its own bone-name lookup; sets NWFloat InDropkick while a kick is active; sv_control crouch leg pose guarded off while left/right kick start/fire state active; hg_stumble cancels/refuses a stumble+Cower pose while fake player holds IN_DUCK + attack (it was fighting/overriding the kick IK/animation). NOT playtested in GMod; needs user retest.

## Status (2026-12-23): bhop cost/crouch update
- Successful bhops now cost zero stamina (hg.BhopDetect returns 0 cost multiplier; hg_bhop_refund removed). Bhop detection and shared speed-gain SetupMove no longer require crouch; any jump within hg_bhop_window after landing while horizontal speed >= hg_bhop_minspeed counts. Updated header/descriptions. NOT playtested in GMod.

## Status (2026-12-23): bhop motion blur + audio cap
- Replaced stock DrawMotionBlur (temporal ghosting) with single-frame camera motion blur: 16 averaged full-frame samples along current mouse-turn + strafe/rise velocity direction plus a small radial stretch for forward speed; no previous-frame ghost trails. Uses render.UpdateScreenEffectTexture + render.GetScreenEffectTexture, additive blend, only active during fast bhop window.
- Bhop audio volume hard-capped at 0.3 (30%): hg_bhop_volume convar max 0.3, target/clamp/SetVolume all min(..., 0.3). NOT playtested in GMod.

## Status (2026-12-23): bhop does not trigger eye wind squint
- Added client helper hg.BhopActive(ply) in sh_hg_bhop.lua (true during the 1s window after a successful bhop / while chaining). cl_eyes.lua wind-closure block now treats bhop like noclip: target wind squint is 0 (windFrac eases out). Other eye effects (pain, water, dazed, consciousness) unchanged. NOT playtested in GMod.

## Status (2026-12-23): bhop motion blur replaced with reference shader addon
- Scrapped the Lua 16-tap screen blur. Reference path C:\Users\Nagy\Downloads\blur (Motion Blur (Shader) + GShader Library + NikNaks) installed locally into garrysmod\addons: gshader (full), niknak (full), motionblur_shader (materials+shaders only, no reference Lua auto-hook). Restart GMod needed for addons to mount.
- sh_hg_bhop.lua now drives pp/pp_motion_blur_camera directly: PostDrawEffects tracks smoothed previous ViewProj via shaderlib.GetViewProjMatrix (exponent 150), PostDrawTranslucentRenderables draws full-screen quad only while bhop active above 0.7 run speed, strength 0.5*k*fpsFactor, clamp 0.1. Requires GShader's _rt_WPDepth + shaderlib; missing/DXLevel>=110 gracefully skips. bhop_test now prints shaderblur=true/false. NOT playtested in GMod.

## Status (2026-12-23): full re-port onto latest Fractured (17:47 build), local additions re-applied except stiffening/euphoria
- Replaced lua/, gamemodes/, data_static/ wholesale with C:\Users\Nagy\Downloads\fractureddddd\Fractured-main (latest at 17:47) and kept local materials/frac_deathreport PNGs. Did NOT apply any old local stiffening/euphoria edits: removed hg_stiffening_modes.lua, took upstream hg_euphoria.lua, sv_posture_force.lua, sv_body_motor.lua, sv_brainfuckv2.lua, sv_spasms removal and the reworked upstream stiffening/test files as-is.
- Re-applied local additions: sh_hg_bhop.lua (stamina hook, sideways achievement, bhop_test list entry, eye wind squint suppression), dropkick.lua (and removed upstream sv_ragdoll_kicks/sv_dropkick/sv_ragdoll_kick_damage/cl_frac_kick_charge; added InDropkick guards to reworked hg_stumble), death report (cl/sv_death_report, PNGs, cl_death_shatter style 2 handover, settings entries, cl_frac_soundfade), cl_painfx_shaders, sh_hg_explosion_fx + HD particle replacements (incl. breachcharge/sh_slugcat), hg_ied_placement + CanWallAttach/SpawnIEDBomb on normal/shrapnel IED (Shitty IED stays false), Gang Wars intro/end fade audio (cl_gwars, cl_gwars_melee), armor entities/configs + exports hg.InitArmor/ArmorProtec/DrawSimpleOverlay, Shootout mode files and local weapons (AKM/G3/XM15/tumbera).
- Local-only dropped: old stiffening modes, old hg_euphoria stiffening/cycle edits, old local sv_control, stale local drift in unrelated files (taken from latest upstream). Content assets already in addons/content and addons/{gshader,niknak,motionblur_shader} unchanged.
- 51 changed/new Lua files syntax-checked OK with Lua parser. NOT playtested in GMod; requires full GMod restart.

## Status (2026-12-23): bhop audio resumes instead of restarting
- sh_hg_bhop.lua: bhop.mp3 is non-looping now; on bhop end audio pauses and saves GetTime position; next bhop resumes from saved position (SetTime(pos)+Play). If the mp3 reached the end (or saved pos >= length), it restarts at 0; if it finishes during an active bhop it restarts immediately. New round detected from client zb.ROUND_STATE becoming 1 or zb.ROUND_START changing -> resets saved position to 0 and seeks channel to 0. Volume still capped at 0.3. Syntax OK, not playtested in GMod.

## Status (2026-12-23): F6 player stats -> achievement editor
- cl_zc_abuse_sub.lua: Stats window now has "Achievements..." button next to Save record; opens a scrollable list of every registered achievement for the selected player, showing [x]/[ ] completed state from server. Click toggles desired true/false; Save achievements sends only changed keys.
- sv_achievement.lua: new admin net messages HG_AchAdminRequest/Data/Save/Result (admin only). Reads online player memory or offline MySQL hg_achievements row; applying true sets needed_value, false removes achievement entry; saves online via SaveToSQL or offline via MySQL update/insert. No unlock toast spam. Syntax OK; NOT playtested in GMod.

## Status (2026-12-23): achievement admin net strings moved to autorun/server
- Moved HG_AchAdmin* server handlers from homigrad/achievements/sv_achievement.lua to new lua/autorun/server/hg_achievements_admin.lua so util.AddNetworkString is always pooled on server (fixes client "net.Start with unpooled message name" / loading stuck when running server had old/not-loaded achievement module). Server restart/reload still required for new autorun file; both files syntax OK.

## Status (2026-12-23): ragdoll leg-extension slide fix
- dropkick.lua: removed hgLegsSlick / physics material "ice" branch when both legs are extended. It made pelvis+legs frictionless, so ragdolls slid away and slowly gained speed. Now extends legs with normal friction and restores any old slick state. Syntax OK; not playtested.

## Status (2026-12-23): restored old stiffening + stiffen/posture coordination
- Restored lua/autorun/server/hg_stiffening_modes.lua (old Artagdoll/ReAgdoll modes) and old ball-socket stiffening code in hg_euphoria.lua: legacy E.Stiffen/E.StiffenImmediate, still/settle relax-relock cycle, head-hit >=50 immediate lock, custom mode hook, fatal-headshot rigidity + custom rigidity routing.
- Convars: hg_stiffening_test (upstream damping stiffen), hg_euphoria_stiffen (stiffen master for upstream motor; used when old off), hg_stiffen_old default 1 (restored old ball-socket/legacy stiffening on; 0 => upstream motor tension stiffener), hg_stiffen_mode 0 legacy / 1 Artagdoll / 2 ReAgdoll (+ existing reaction/boneset/force convars). corpse_stiffening/hg_posture still apply.
- Posture+stiffen coordination (previously scrapped): decerebrate rigidity no longer ClearPosture or makes hg_posture_death skip; it sets planned flag; death posture driving while core locked is filtered to free arm bones (E.Drive/DrivePose + E.FilterDriveToFreeArms). Immediate old lock during planned death posture uses core whitelist (torso/head/legs, no arms), then after 0.8s stops drive and re-locks with full arm-inclusive constraints for remaining duration; sv_posture_force 1.2s lock no longer skips rigid corpses. Constraint limits unchanged. Syntax OK; NOT playtested in GMod.

## Status (2026-12-23): bhop blur switched to betterblur radial blur
- Removed old blur addon folders (gshader, niknak, motionblur_shader) and installed Downloads\betterblur as addons/betterblur.
- sh_hg_bhop.lua now draws effects/shaders/merc_radialblur in RenderScreenspaceEffects while bhop active: center 0.5/0.5, width 0.12 * speed factor; no GShader/depth pipeline. Syntax OK, not playtested.

## Status (2026-12-23): hg_euphoria_vanilla convar
- New archived convar hg_euphoria_vanilla (default 0). When 1: hg_stiffen_old/custom modes are bypassed; E.Stiffen uses untouched upstream motor path (no core-lock/posture filtering); head-hit uses upstream >=50/delayed stiffen only; decerebrate rigidity uses upstream chance roll + ClearPosture + E.Stiffen + 2s soft restiffen; sv_posture_force restores upstream skip/early-return checks, drive bone sets and no extra Stop in LockBrainPosture; old Artagdoll reactions are cleared. Toggling on unstiffens active old constraints. Syntax OK; not playtested.
