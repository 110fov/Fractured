
local MODE = MODE

-- Sub-homicide mode: karma is never deducted here (same rule as fear).
MODE.GuiltDisabled = true

resource.AddSingleFile("sound/disguised.mp3")

-- Disguise ability for EVERYONE in the "disguised" homicide variation.
-- This is a 1:1 copy of the infiltrator traitor subrole ability
-- (modes/homicide/sv_subrole_abilities.lua): hold WALK and press R while
-- looking at a ragdoll to swap appearances with the ragdoll's player.
hook.Add("PlayerPostThink", "HMCD_Disguised_Disguise", function(ply)
	if MODE.Type ~= "disguised" then return end

	if(ply:Alive() and ply.organism and not ply.organism.otrub)then
		if(ply:KeyDown(IN_WALK))then
			if(ply:KeyPressed(IN_RELOAD))then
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

-- Mid-round respawns in disguised mode must also come back with a random
-- appearance (round start handles it in MODE.SpawnPlayers).
-- BUT fake exits must NOT re-roll: hg.FakeUp restores the appearance the
-- player had before faking (including the round-start random or a disguise
-- swap). This hook fires during that spawn too (OverrideSpawn is set, and the
-- exit runs inside ply.hg_fake_exiting), so skip it there - otherwise the
-- appearance would visibly change right after getting up.
hook.Add("PlayerSpawn", "HMCD_Disguised_RandomAppearance", function(ply)
	if MODE.Type ~= "disguised" then return end
	if OverrideSpawn or ply.hg_fake_exiting then return end
	if not hg or not hg.Appearance or not hg.Appearance.GetRandomAppearance then return end

	timer.Simple(0.1, function()
		if not IsValid(ply) or not ply:Alive() then return end

		local app = hg.Appearance.GetRandomAppearance()
		ply.CurAppearance = app
		-- (CachedAppearance stays the player's own saved appearance, so the
		-- next normal round puts it back on)
		-- Apply the model too: without it the body keeps the old model while
		-- the new random name can be any sex (men with women names).
		hg.Appearance.ForceApplyAppearance(ply, app)
	end)
end)
