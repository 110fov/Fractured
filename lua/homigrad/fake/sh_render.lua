print("[Fractured] sh_render.lua 2026-11-30 build loaded (IsBot guarded)")

local Angle, Vector, AngleRand, VectorRand, math, hook, util, game = Angle, Vector, AngleRand, VectorRand, math, hook, util, game
local IsValid, math_Clamp = IsValid, math.Clamp

--\\ Smooth UnRagdoll
	local vecSmall = Vector(0.01, 0.01, 0.01)
	function hg.SmoothUnfake(ent, ply)
		if hg.UnfakeBlend and hg.UnfakeBlend(ent, ply) then return end
		if ply.gettingup and (ply.gettingup + 1 - CurTime()) > 0 and IsValid(ply) then
			local head = lply == GetViewEntity() and lply == ply and not hg.OtherEye and ent:LookupBone("ValveBiped.Bip01_Head1")
			for i = 0, ent:GetBoneCount() - 1 do
				local m1 = ent:GetBoneMatrix(i)
				local m2 = ply:GetBoneMatrix(i)

				if not m1 or not m2 then continue end

				-- eased at both ends: a straight fade started and stopped dead
				local k = math_Clamp(1 - (ply.gettingup + 0.8 - CurTime()) / 0.8, 0, 1)
				k = k * k * k * (k * (k * 6 - 15) + 10)

				local q1 = Quaternion()
				q1:SetMatrix(m1)

				local q2 = Quaternion()
				q2:SetMatrix(m2)

				local q3 = q1:SLerp(q2, k)

				local newmat = Matrix()
				newmat:SetTranslation(LerpVector(k, m1:GetTranslation(), m2:GetTranslation()))
				newmat:SetAngles(q3:Angle())
				newmat:SetScale(m1:GetScale())

				if head and i == head then
					newmat:SetScale(vecSmall)
					//ply.headm = newmat
				end

				ent:SetBoneMatrix(i, newmat)
				ply:SetBoneMatrix(i, newmat)
			end
		end
	end
--//
--\\ Getup render guards
-- The server drives the fake ragdoll's physics objects from the ghost
-- animation. The client renders that authoritative physics pose (no more
-- world-space bone-angle mirroring, which fought the simulation) and only
-- clamps impossible bone separations before drawing.
if CLIENT then
	-- Final client-side stretch guard. The server already drives the ragdoll
	-- with fixed-length targets, but a dropped network update or a solver
	-- correction on the client must never render a rubber limb. This only
	-- moves a bone back toward its parent; angles and the rest of the pose
	-- are untouched.
	function hg.ClampGetupStretch(ent, ply)
		if not IsValid(ent) or not IsValid(ply) then return end

		-- The bone list only depends on the two models. Rebuilding and sorting
		-- it every rendered frame was a constant allocation cost during the
		-- whole getup; cache it until either model changes.
		local cacheKey = tostring(ent:GetModel()) .. "|" .. tostring(ply:GetModel())
		local bones = ent.hgGetupBoneList
		if ent.hgGetupBoneKey ~= cacheKey or not bones then
			bones = {}
			for i = 0, ent:GetBoneCount() - 1 do
				local name = ent:GetBoneName(i)
				if not name or name:find("Finger", 1, true) or name:find("Toe", 1, true) then continue end

				local parent = ent:GetBoneParent(i)
				if not parent or parent < 0 then continue end

				local plyBone = ply:LookupBone(name)
				local rest = plyBone and ply:BoneLength(plyBone)
				if not rest or rest < 1 or rest > 64 then continue end

				local depth = 0
				local walk = parent
				for _ = 1, 64 do
					if not walk or walk < 0 then break end
					depth = depth + 1
					walk = ent:GetBoneParent(walk)
				end

				bones[#bones + 1] = { index = i, parent = parent, rest = rest, depth = depth }
			end

			table.sort(bones, function(a, b)
				if a.depth == b.depth then return a.index < b.index end
				return a.depth < b.depth
			end)

			ent.hgGetupBoneList = bones
			ent.hgGetupBoneKey = cacheKey
		end

		for _, b in ipairs(bones) do
			local m = ent:GetBoneMatrix(b.index)
			local pm = ent:GetBoneMatrix(b.parent)
			if not m or not pm then continue end

			local parentPos = pm:GetTranslation()
			local diff = m:GetTranslation() - parentPos
			local dist = diff:Length()
			local rest = b.rest
			if dist > rest * 1.04 and dist > 0.01 then
				m:SetTranslation(parentPos + diff:GetNormalized() * rest)
				ent:SetBoneMatrix(b.index, m)
			end
		end
	end

end

--\\ DrawPlayerRagdoll
	local hg_ragdollcombat = ConVarExists("hg_ragdollcombat") and GetConVar("hg_ragdollcombat") or CreateConVar("hg_ragdollcombat", 0, {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED}, "Toggle ragdoll combat-like ragdoll mode (walking, running in ragdoll, etc.)", 0, 1)
	
	function hg.RagdollCombatInUse(ply)
		return hg_ragdollcombat:GetBool() and IsValid(ply.FakeRagdoll)
	end
	
	local hg_firstperson_ragdoll = ConVarExists("hg_firstperson_ragdoll") and GetConVar("hg_firstperson_ragdoll") or CreateConVar("hg_firstperson_ragdoll", "0", FCVAR_ARCHIVE, "Toggle first-person ragdoll camera view", 0, 1) --!! unused??
	local hg_firstperson_death = ConVarExists("hg_firstperson_death") and GetConVar("hg_firstperson_death") or CreateClientConVar("hg_firstperson_death", "0", true, false, "Toggle first-person death camera view", 0, 1)
	local hg_thirdperson = ConVarExists("hg_thirdperson") and GetConVar("hg_thirdperson") or CreateConVar("hg_thirdperson", 0, {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED}, "Toggle third-person camera view", 0, 1)
	local hg_gopro = ConVarExists("hg_gopro") and GetConVar("hg_gopro") or CreateClientConVar("hg_gopro", "0", true, false, "Toggle GoPro-like camera view", 0, 1)
	local hg_deathfadeout = CreateClientConVar("hg_deathfadeout", "1", true, true, "Toggle screen fade and sound mute on death", 0, 1)

	local vector_full = Vector(1, 1, 1)
	local vector_small = Vector(0.01, 0.01, 0.01)
	local angfuck = Angle()

	-- what is worn on a body must never keep the body itself from being drawn: an error in there
	-- is said once, and the rest goes on
	local told = {}
	local function Safe(fn, ent, ply)
		local ok, err = pcall(fn, ent, ply)
		if ok or told[err] then return end
		told[err] = true
		ErrorNoHalt("[Fractured] " .. tostring(err) .. "\n")
	end

	-- The head bone index only changes with the model.
	local function HeadBone(ent)
		local model = ent:GetModel()
		local bone = ent.hgHeadBone
		if not bone or ent.hgHeadBoneModel ~= model then
			bone = ent.LookupBone and ent:LookupBone("ValveBiped.Bip01_Head1")
			ent.hgHeadBone = bone
			if bone then ent.hgHeadBoneModel = model end
		end
		return bone
	end

	function DrawPlayerRagdoll(ent, ply) --// actually not only ragdoll render but player too
		if not IsValid(ent) or not IsValid(ply) then return end
		-- lply is assigned by the camera's RenderScene path; on the first spawn
		-- frame this render hook can run before that and used to throw inside
		-- the pcall, skipping the first-person head hide.
		if not IsValid(lply) then lply = LocalPlayer() end
		if not IsValid(lply) then return end
	local P = ply:GetTable()

		if P.prevragdoll_index != nil and P.prevragdoll_index != P.ragdoll_index and P.ragdoll_index == 0 then
			//print(P.ragdoll_index, P.prevragdoll_index, Entity(P.ragdoll_index))

			P.gettingup = CurTime()
			P.OldRagdoll = Entity(P.prevragdoll_index)
			P.FakeRagdollOld = P.OldRagdoll
		end
		P.prevragdoll_index = P.ragdoll_index

		local wep = ply.GetActiveWeapon and ply:GetActiveWeapon()
		-- the hands may still be putting the last one away (homigrad/cl_melee_draw.lua)
		if CLIENT and hg.MeleeDraw and ply:IsPlayer() then wep = hg.MeleeDraw.Weapon(ent, ply, wep) end

		local lkp = HeadBone(ent)
		if !ent.GetManipulateBoneScale or !lkp then return end

		if IsValid(P.OldRagdoll) then
			ply:SetupBones()
		end

		-- what it carries belongs in its shadow (homigrad/cl_shadow_twin.lua)
		local shade = CLIENT and hg.ShadowTwin or nil
		local shown = shade and shade.Held() or 0
		if shown > 0 then shade.Watch() end
		hg.RenderWeapons(ent, ply)
		if shown > 0 then shade.Rest() end

		ent:SetupBones()

		-- posed already for another pass of this same frame (cl_perf.lua)
		local perf = CLIENT and hg.Perf and not IsValid(P.OldRagdoll) and hg.Perf or nil
		local reused = perf and perf.Reuse(ent, ply)
		if not reused then

		-- The server already drives the ragdoll physics to the ghost pose
		-- every tick. Mirroring the ghost's world-space bone angles on the
		-- client fought the physics simulation and could twist/stretch the
		-- skinned mesh; let the authoritative physics pose render instead.

		local inGetup = P.GetupAnim ~= nil
			or (ply.GetNWFloat and (ply:GetNWFloat("InGetup", 0) > CurTime() or ply:GetNWFloat("WWE_AnimUntil", 0) > CurTime() or ply:GetNWFloat("HG_FallAnimUntil", 0) > CurTime()))
		-- Ctrl while faked is the leg-control mode. Only arms with nothing at all
		-- in them are left to physics; fists stay up and weapons stay held.
		local legControl = IsValid(P.FakeRagdoll) and ply.KeyDown and ply:KeyDown(IN_DUCK)
		local skipArmPose = legControl and not IsValid(wep)
		if CLIENT and inGetup and hg.ClampGetupStretch then
			hg.ClampGetupStretch(ent, ply)
		end
		-- holding E while standing up: the arms are on the gun (hg_ragdoll_anim)
		local gunUp = inGetup and ply.GetNWBool and ply:GetNWBool("GetupAim", false)
		-- knocked about by a hit (autorun/sh_hurt_flinch.lua)
		if CLIENT and P.hgJolts and hg.HurtJolt then hg.HurtJolt(ent, ply) end
		-- (bare hands set the bones up anew and call both of these again themselves,
		-- weapon_hands_sh.lua: once is enough)
		local again = CLIENT and ent == ply and IsValid(wep) and wep.GetFists and wep.HasClaws and not wep:HasClaws() and not IsValid(P.FakeRagdoll)
			and P.shouldTransmit and not P.NotSeen and not skipArmPose and ply.InVehicle and hg.ShouldTPIK and hg.ShouldTPIK(ply)
		if CLIENT and hg.WholeBody and not inGetup and not again then hg.WholeBody(ent, ply, wep) end
		if (not inGetup or gunUp) and not skipArmPose then
			hg.MainTPIKFunction(ent, ply, wep)
			-- The wrapper in cl_fakefists also calls this; RunPostTPIK
			-- deduplicates per entity so a replaced wrapper cannot silently
			-- disable fake fists or wound grabbing.
			if CLIENT and hg.RunPostTPIK then hg.RunPostTPIK(ent, ply, wep) end
		end

		if IsValid(P.OldRagdoll) then
			hg.SmoothUnfake(ent, ply)
		end


		if ply:GetNetVar("handcuffed", false) then hg.CuffedAnim(ent, ply) end

		-- Final corpse/fake-body stretch guard. Death bodies do not go through
		-- the fake-control "Fake" hook that normally disables ragdoll stretch,
		-- and a heavy hit can leave a leg/arm pulled across the floor. Run after
		-- every arm/pose pass so nothing can re-stretch it before drawing.
		if CLIENT and ent:IsRagdoll() and (not ply:Alive() or IsValid(P.FakeRagdoll))
			and hg.ClampGetupStretch then
			hg.ClampGetupStretch(ent, ply)
		end

		-- Procedural kick pose for models without the DynaBase kick sequences.
		-- Runs last (after the stretch guard) because it owns the right leg
		-- chain; nothing later in this render path may put the leg back down.
		-- Ragdoll combat renders the living body as a fake ragdoll, so allow
		-- that body too instead of only the player entity.
		local fakeBody = IsValid(P.FakeRagdoll) and P.FakeRagdoll
			or (ply.GetNWEntity and ply:GetNWEntity("FakeRagdoll"))
		local ownsKickBody = ent == ply or (IsValid(fakeBody) and ent == fakeBody)
		if CLIENT and ownsKickBody and not inGetup and not legControl and hg.ApplyKickPose then
			pcall(hg.BonePass, ent, hg.ApplyKickPose, ent, ply, wep)
		end
		if CLIENT and hg.DrunkPose and not inGetup and ply:GetNWFloat("hgDrunkTill", 0) > CurTime() then pcall(hg.BonePass, ent, hg.DrunkPose, ent, ply, wep) end
		if CLIENT and hg.NeckPullPose and not inGetup and (P.hgNeckK or ply:GetNWBool("hgNeckPull", false)) then pcall(hg.BonePass, ent, hg.NeckPullPose, ent, ply) end
		if CLIENT and hg.ChainPose and IsValid(wep) and wep.hgChain and not inGetup then pcall(hg.BonePass, ent, hg.ChainPose, ent, ply, wep) end
		if CLIENT and hg.FallPose and not inGetup then pcall(hg.FallPose, ent, ply, wep) end
		if CLIENT and hg.MoveArms and not inGetup then pcall(hg.BonePass, ent, hg.MoveArms, ent, ply, wep) end
		-- held by the head while cyanide is poured in (sh_poison_feed.lua)
		if CLIENT and hg.Fed and hg.Fed.Pose and not inGetup and (P.hgFedSt or ply:GetNWFloat("hgFedAt", 0) > 0) then pcall(hg.BonePass, ent, hg.Fed.Pose, ent, ply) end
		-- both hands on what is being pulled out of them (cl_pullout_pose.lua)
		if CLIENT and hg.Pullout and hg.Pullout.VictimHands then pcall(hg.Pullout.VictimHands, ent, ply) end
		-- what somebody on an overdose makes of other people's faces (cl_overdose_pose.lua)
		if CLIENT and hg.OverdoseWarp and hg.Overdose.Sight > 0.02 then pcall(hg.OverdoseWarp, ent, ply) end

		if perf then perf.Store(ent, ply) end
		end

		-- a dead body that crawls, for one pair of eyes only (cl_frac_mind.lua)
		if CLIENT and ent.hgCrawl then pcall(ent.hgCrawl, ent) end

		if CLIENT and hg.WriteWorn then hg.WriteWorn(ent) end

		if CLIENT and P.hgSmoke then hg.Smoke.Draw(ply) end
		if CLIENT and hg.Brass and hg.Brass.Draw then hg.Brass.Draw(ent, ply, wep) end
		if CLIENT and hg.Boombox and ply:GetNWInt("fracRadio", 0) > 0 then hg.Boombox.Worn(ent, ply, wep) end
		if CLIENT and P.hgBKst then hg.BackKill.Draw(ply) end

		if IsValid(wep) then
			//if wep.isTPIKBase then hg.RenderTPIKBase(ent, ply, wep) end
			//if wep.ismelee then hg.RenderMelees(ent, ply, wep) end
			if shown > 0 then shade.Watch() end
			if wep.DrawWorldModel2 then
				if wep.ismelee2 then wep:DrawWorldModel2(false, ent)
				else wep:DrawWorldModel2() end
			end
			if CLIENT and hg.Dual then hg.Dual.DrawLeft(ply, ent) end
			if shown > 0 then shade.Rest() end
		end

		local armors = ply:GetNetVar("Armor") or ent.PredictedArmor
		local hideArmorRender = ply:GetNetVar("HideArmorRender", false) or ent.PredictedHideArmorRender
		if armors and next(armors) and not hideArmorRender then
			RenderArmors(ply, armors, ent)
		end

		Safe(hg.RenderBandages, ent, ply)

		Safe(hg.RenderTourniquets, ent, ply)

		if hg.RenderProsthetics then hg.RenderProsthetics(ent, ply) end

		hg.GoreCalc(ent, ply)

		--local current = ent:GetManipulateBoneScale(lkp)
		local fountains = GetNetVar("fountains")
		local ownFake = IsValid(P.FakeRagdoll) and P.FakeRagdoll or ply:GetNWEntity("FakeRagdoll")
		local hideOwnFakeHead = IsValid(lply) and lply == ply and IsValid(ownFake) and ent == ownFake
		local headGone = hg.HeadGone(ent, ply)
		-- GetViewEntity() can still be unset on the first spawn render. Treat
		-- that as first-person instead of "someone else is viewing", otherwise
		-- the local player's own head is drawn at full scale for that frame.
		local viewer = GetViewEntity()
		-- Shadow passes draw the body as the world sees it (head included).
		local viewerIsOther = hg.InShadowPass or (IsValid(viewer) and viewer ~= ply)
		local thirdPersonView = hg.ThirdPerson() or hg.LensOn and hg.LensOn() or viewerIsOther
			or (hideOwnFakeHead and hg.OwnFakeCamOutside and hg.OwnFakeCamOutside())
		-- a blood fountain alone (a headshot / neck wound) used to hide the head
		-- too; only a body that really lost its head may be drawn headless
		-- you are dead and look out of their eyes (not: at them, with a camera of the mode)
		local inEyes = !lply:Alive() and viewmode == 1 and lply:GetNWEntity("spect") == ply and (hg.spectOutside or 0) < FrameNumber() - 2
		local wawanted = viewerIsOther and !(fountains and fountains[ent] and headGone) and (!inEyes and !((hg_firstperson_death:GetBool() or (hg.FirstPersonDead and hg.FirstPersonDead())) and follow == ent)) and vector_full or vector_small
		-- The local player's fake body must get its head back in third person.
		-- Previously the first-person hide scale stayed on the head bone and
		-- was re-applied every frame, leaving an invisible head on the ragdoll.
		if hideOwnFakeHead then wawanted = thirdPersonView and vector_full or vector_small end
		-- You are up again, and the body you lay in is still here for a moment (longer with a high ping): it counted
		-- as somebody else then, with a head on, and running off you looked into your own face
		if IsValid(lply) and lply:Alive() and ent ~= lply and ent:IsRagdoll() and ent ~= ownFake and (ent == lply.hgUpBody or ent == lply.OldRagdoll)
			and not hg.InShadowPass and not hg.ThirdPerson() and not (hg.LensOn and hg.LensOn()) and (not IsValid(viewer) or viewer == lply) then
			wawanted = vector_small
		end
		-- seen in a mirror or by a camera, everybody has a head
		if hg.OtherEye then wawanted = vector_full end
		--print(ent, wawanted, GetViewEntity(), ply, (GetViewEntity() != ply), !fountains[ent], !(!lply:Alive() and lply:GetNWEntity("spect") == ply and viewmode == 1))
		--if !current:IsEqualTol(wawanted, 0.01) then
			--ent:ManipulateBoneScale(lkp, wawanted)
			local mat = ent:GetBoneMatrix(lkp)
			if mat and !(Glide and Glide.Camera and !Glide.Camera.isInFirstPerson and lply == ply and lply:InVehicle() and hg.NoCameraInCar(lply:GetVehicle())) then
				if headGone then
					-- Keep an actually decapitated head collapsed.
				elseif hideOwnFakeHead then
					mat:SetScale(wawanted)
				elseif IsValid(ply) and ply:IsPlayer() and isfunction(ply.IsBot) and ply:IsBot() then
					-- Bots sometimes retained a stale collapsed head scale from a
					-- previous fake/spectate pass; living bots should have a head.
					-- (but not while you look out of it)
					mat:SetScale(inEyes and wawanted or vector_full)
				elseif (!hg.ThirdPerson() and !(hg.LensOn and hg.LensOn()) and (ent == ply or (!hg_ragdollcombat:GetBool() or hg_firstperson_ragdoll:GetBool()))) or ((hg_firstperson_death:GetBool() or (hg.FirstPersonDead and hg.FirstPersonDead())) and follow == ent) then
					mat:SetScale(wawanted)
				end
			end
			--angfuck[3] = -GetViewPunchAngles2()[2] - GetViewPunchAngles3()[2]

			--local _, ang = LocalToWorld(vector_origin, angfuck, vector_origin, mat:GetAngles())
			--mat:SetAngles(ang)

			if mat then hg.bone_apply_matrix(ent, lkp, mat) end
			-- the head as it is really drawn, bent over and all (hg.DrawnHead, sh_foam.lua)
			if CLIENT and mat then ent.hgHeadDrawn, ent.hgHeadDrawnAt = mat, FrameNumber() end
			if CLIENT and mat and hg.WornHead then hg.WornHead(ent, lkp, mat) end
		--end

		-- pigeons are at it (gib/cl_pigeons.lua)
		if hg.EatenBody and ent:GetNWInt("hgTorn", 0) > 0 then hg.EatenBody(ent) end

		--hg.CoolGloves(ent, ply, wep)

		hg.ProjectilesDraw(ent, ply)

		if ply:GetNetVar("headcrab") then hg.RenderHeadcrab(ent, ply) end
	end
--//
