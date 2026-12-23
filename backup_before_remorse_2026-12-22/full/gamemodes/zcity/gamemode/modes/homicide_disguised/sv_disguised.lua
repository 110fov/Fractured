
local MODE = MODE

-- Sub-homicide mode: karma is never deducted here (same rule as fear).
MODE.GuiltDisabled = true

resource.AddSingleFile("sound/disguised.mp3")

-- MODE.Type stays "disguised" on this table after its round ends: without asking
-- the current round, the random looks and the ability carried on into every
-- later mode.
local function IsDisguisedRound()
	if MODE.Type ~= "disguised" then return false end
	local round = CurrentRound and CurrentRound()
	return istable(round) and round.name == "disguised"
end

-- Disguise ability for EVERYONE in the "disguised" homicide variation.
-- This is a 1:1 copy of the infiltrator traitor subrole ability
-- (modes/homicide/sv_subrole_abilities.lua): hold WALK and press R while
-- looking at a ragdoll to swap appearances with the ragdoll's player.
hook.Add("PlayerPostThink", "HMCD_Disguised_Disguise", function(ply)
	if MODE.Type ~= "disguised" then return end

	if(ply:Alive() and ply.organism and not ply.organism.otrub)then
		if(ply:KeyDown(IN_WALK))then
			if(ply:KeyPressed(IN_RELOAD) and IsDisguisedRound())then
				local aim_ent, other_ply = hg.eyeTrace(ply,85).Entity
				other_ply = hg.RagdollOwner(aim_ent) or aim_ent

				if(IsValid(aim_ent) and aim_ent:IsRagdoll())then
					if(not aim_ent.CurAppearance or not ply.CurAppearance)then return end

					local other_appearance = aim_ent.CurAppearance
					local your_appearance = ply.CurAppearance

					local aMdl1,aMdl2 = your_appearance.AModel,other_appearance.AModel

					other_appearance.AModel = aMdl1
					your_appearance.AModel = aMdl2

					local aFace1,aFace2 = your_appearance.AFacemaps,other_appearance.AFacemaps

					other_appearance.AFacemaps = aFace1
					your_appearance.AFacemaps = aFace2

					hg.Appearance.ForceApplyAppearance(ply, other_appearance, true)
					local char = hg.GetCurrentCharacter(ply)
					if char:IsRagdoll() then
						hg.Appearance.ForceApplyAppearance(char, other_appearance, true)
					end
					ply:EmitSound("snd_jack_hmcd_disguise.wav",35,math.random(90,110),0.5)

					aim_ent.CurAppearance = your_appearance

					hg.Appearance.ForceApplyAppearance(aim_ent, your_appearance, true)

					if other_ply:IsPlayer() and other_ply:Alive() then
						hg.Appearance.ForceApplyAppearance(other_ply, your_appearance, true)
					end
				end
			end
		end
	end
end)

-- Everyone wears a random look, a new one every life. Asked by the appearance
-- system (new_appearance/sv_init.lua) whenever somebody is dressed during THIS
-- round; one spawn dresses a player more than once, so the look is kept for a
-- moment. Getting up from a fake never asks. The saved look is not touched, so
-- the next normal round puts the player's own one back on.
function MODE:PlayerAppearance(ply)
	if not ply.hgDisguisedLook or (ply.hgDisguisedLookAt or -100) + 2 < CurTime() then
		ply.hgDisguisedLook = hg.Appearance.GetRandomAppearance()
	end
	ply.hgDisguisedLookAt = CurTime()
	return ply.hgDisguisedLook, true
end
