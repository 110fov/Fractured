-- What is bent onto a drawn player besides walking and holding things: vaulting
-- (movement/cl_vault_pose.lua), ladders (movement/cl_ladder_pose.lua), an overdose (cl_overdose_pose.lua), talking hands (sh_gestures.lua), broken limbs (cl_limp_pose.lua), being hit (autorun/sh_hurt_flinch.lua), shaking with cold (organism/sh_shiver.lua).
-- Called from DrawPlayerRagdoll (fake/sh_render.lua): hg.MoveBody before the hands
-- are put on what they hold, hg.MoveArms after it. MoveBody is called again when bare
-- hands set the bones up anew (weapon_hands_sh.lua), so nothing in it may add up.

hg = hg or {}

function hg.MoveBody(ent, ply, wep)
	if hg.GunDraw and ent == ply then hg.GunDraw.Track(ply, wep) end
	if hg.LimpBody then hg.LimpBody(ent, ply) end
	if hg.BrokenArmBody then hg.BrokenArmBody(ent, ply) end
	if hg.OverdoseBody then hg.OverdoseBody(ent, ply, wep) end
	if ply.hgKneel then hg.KneelGunBody(ent, ply) end
	if hg.LookBody then hg.LookBody(ent, ply, wep) end
	if ply.hgGesture and hg.GestureBody then hg.GestureBody(ent, ply) end
	if hg.LadderBody then hg.LadderBody(ent, ply, wep) end
	if ply.hgVaultPose and hg.VaultBody then hg.VaultBody(ent, ply) end
	if ply.hgJolts and hg.HurtBody then hg.HurtBody(ent, ply) end
	if hg.MoodBody then hg.MoodBody(ent, ply, wep) end
	if hg.CarryBody then hg.CarryBody(ent, ply, wep) end
	if hg.ShiverBody then hg.ShiverBody(ent, ply, wep) end
	if hg.BeatdownBody then hg.BeatdownBody(ent, ply, wep) end
	if hg.BarrowBody then hg.BarrowBody(ent, ply) end
	if hg.HeadBody then hg.HeadBody(ent, ply) end
	if hg.GutBody then hg.GutBody(ent, ply) end
end

-- walking and all of that in one go, with the bones written once (hg.BonePass, cl_bones.lua)
local function Whole(ent, ply, wep)
	if hg.WalkBody then hg.WalkBody(ent, ply) end
	if hg.StairsBody and ent == ply then hg.StairsBody(ply) end -- (cl_stairs_pose.lua)
	pcall(hg.MoveBody, ent, ply, wep)
end
function hg.WholeBody(ent, ply, wep) return hg.BonePass(ent, Whole, ent, ply, wep) end

function hg.MoveArms(ent, ply, wep)
	if ply.hgODPose and hg.OverdoseArms then hg.OverdoseArms(ent, ply, wep) end
	if hg.LimpArms then hg.LimpArms(ent, ply, wep) end
	if ply.hgLadder and hg.LadderArms then hg.LadderArms(ent, ply, wep) end
	if ply.hgVaultPose and hg.VaultArms then hg.VaultArms(ent, ply, wep) end
	if ply.hgJolts and hg.HurtArms then hg.HurtArms(ent, ply, wep) end
	if ply.hgMoodSt and hg.MoodArms then hg.MoodArms(ent, ply, wep) end
	if hg.ShiverArms then hg.ShiverArms(ent, ply, wep) end
	if hg.BeatdownArms then hg.BeatdownArms(ent, ply, wep) end
	if hg.MeleeDraw and hg.MeleeDraw.Arms then hg.MeleeDraw.Arms(ent, ply) end
	if hg.HeadArms then hg.HeadArms(ent, ply) end
	if hg.GutArms then hg.GutArms(ent, ply) end
	if hg.Dual then hg.Dual.Arms(ent, ply) end
	if hg.GunClub then hg.GunClub.Arms(ent, ply, wep) end -- (sh_gun_melee.lua)
	if hg.Smoke and hg.Smoke.Arms then hg.Smoke.Arms(ent, ply, wep) end
	if hg.BackKill and hg.BackKill.Arms then hg.BackKill.Arms(ent, ply) end
	if hg.TZP and hg.TZP.Force then hg.TZP.Force.Arms(ent, ply) end -- (sh_tzp_force.lua)
	if hg.Mines and hg.Mines.Arms then hg.Mines.Arms(ent, ply, wep) end
	if hg.GunDraw and ent == ply then hg.GunDraw.Note(ply, wep) end
end
