print("[Fractured] sh_render.lua 2026-11-30 build loaded (IsBot guarded)")

local Angle, Vector, AngleRand, VectorRand, math, hook, util, game = Angle, Vector, AngleRand, VectorRand, math, hook, util, game
local IsValid, math_Clamp = IsValid, math.Clamp

--\\ Smooth UnRagdoll
	local GETUP_BLEND_TIME = 0.5
	local vecSmall = Vector(0.01, 0.01, 0.01)
	function hg.SmoothUnfake(ent, ply)
		-- This only ever runs for the ragdoll that is being handed off. The
		-- standing player already has a valid skeleton; writing the blended
		-- matrices onto it (and lerping every bone's world position
		-- independently) is what visibly stretched the limbs during the
		-- old 0.5s unfake. Blend the ragdoll only, parent-first, and keep
		-- every joint at its rest length.
		if not IsValid(ent) or not IsValid(ply) or ent == ply then return end
		if not IsValid(ply.OldRagdoll) or ent ~= ply.OldRagdoll then return end

		local blendUntil = ply.GetNWFloat and ply:GetNWFloat("GetupBlend", 0) or 0
		local getupStart = ply.gettingup

		-- GetupBlend is set by hg.FakeUp on the server and covers exits where
		-- the client-side ragdoll-index transition is missed.
		if blendUntil > CurTime() and (not getupStart or getupStart + GETUP_BLEND_TIME < blendUntil) then
			getupStart = blendUntil - GETUP_BLEND_TIME
			ply.gettingup = getupStart
		end

		if not getupStart or (getupStart + GETUP_BLEND_TIME - CurTime()) <= 0 then return end

		local k = math_Clamp(1 - (getupStart + GETUP_BLEND_TIME - CurTime()) / GETUP_BLEND_TIME, 0, 1)
		k = k * k * (3 - 2 * k)

		-- Snapshot both poses before writing anything. SetBoneMatrix can
		-- invalidate child matrices, which made a read-during-write loop feed
		-- modified positions back into later bones.
		local bones = {}
		for i = 0, ent:GetBoneCount() - 1 do
			local boneName = ent:GetBoneName(i)
			if not boneName then continue end
			local playerBone = ply:LookupBone(boneName)
			if not playerBone or playerBone < 0 then continue end

			local m1 = ent:GetBoneMatrix(i)
			local m2 = ply:GetBoneMatrix(playerBone)
			if not m1 or not m2 then continue end

			local depth = 0
			local walk = ent:GetBoneParent(i)
			for _ = 1, 64 do
				if not walk or walk < 0 then break end
				depth = depth + 1
				walk = ent:GetBoneParent(walk)
			end

			bones[#bones + 1] = {
				index = i,
				parent = ent:GetBoneParent(i),
				depth = depth,
				name = boneName,
				playerBone = playerBone,
				m1 = m1,
				m2 = m2,
			}
		end
		table.sort(bones, function(a, b)
			if a.depth == b.depth then return a.index < b.index end
			return a.depth < b.depth
		end)

		local blended = {}
		for _, b in ipairs(bones) do
			local q1 = Quaternion()
			q1:SetMatrix(b.m1)
			local q2 = Quaternion()
			q2:SetMatrix(b.m2)
			local q3 = q1:SLerp(q2, k)

			local pos = LerpVector(k, b.m1:GetTranslation(), b.m2:GetTranslation())
			local ang = q3:Angle()

			-- Every bone must stay exactly one rest length from its
			-- already-blended parent. The ragdoll and the player use the same
			-- model, so BoneLength(b.index) is the true rest offset.
			if b.parent and b.parent >= 0 then
				local parentPos = blended[b.parent]
				local rest = b.playerBone and ply:BoneLength(b.playerBone)
				if (not rest or rest < 1) and ent.BoneLength then
					rest = ent:BoneLength(b.index)
				end
				if parentPos and rest and rest > 1 and rest < 64 then
					local diff = pos - parentPos
					if diff:LengthSqr() > 0.0001 and diff:Length() > rest then
						pos = parentPos + diff:GetNormalized() * rest
					end
				end
			end

			local newmat = Matrix()
			newmat:SetTranslation(pos)
			newmat:SetAngles(ang)
			newmat:SetScale(b.m1:GetScale())

			if b.name == "ValveBiped.Bip01_Head1" and lply == GetViewEntity() and lply == ply
				and not (GetConVar("hg_thirdperson") and GetConVar("hg_thirdperson"):GetBool())
				and not (GetConVar("hg_gopro") and GetConVar("hg_gopro"):GetBool()) then
				newmat:SetScale(vecSmall)
			end

			ent:SetBoneMatrix(b.index, newmat)
			blended[b.index] = pos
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
			if dist > b.rest * 1.04 and dist > 0.01 then
				m:SetTranslation(parentPos + diff:GetNormalized() * b.rest)
				ent:SetBoneMatrix(b.index, m)
			end
		end
	end

	function hg.ApplyGetupPose(ent, ply)
		-- Legacy entry point. The old implementation copied the animation
		-- ghost's world-space bone rotations over the ragdoll while the
		-- physics simulation was also driving it; the two poses fought and
		-- visibly stretched the mesh. Keep the name for compatibility, but
		-- only apply the safe length guard.
		if hg.ClampGetupStretch then hg.ClampGetupStretch(ent, ply) end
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

	function DrawPlayerRagdoll(ent, ply) --// actually not only ragdoll render but player too
		if not IsValid(ent) or not IsValid(ply) then return end
		-- lply is assigned by the camera's RenderScene path; on the first spawn
		-- frame this render hook can run before that and used to throw inside
		-- the pcall, skipping the first-person head hide.
		if not IsValid(lply) then lply = LocalPlayer() end
		if not IsValid(lply) then return end

		if ply.prevragdoll_index != nil and ply.prevragdoll_index != ply.ragdoll_index and ply.ragdoll_index == 0 then
			//print(ply.ragdoll_index, ply.prevragdoll_index, Entity(ply.ragdoll_index))

			ply.gettingup = CurTime()
			ply.OldRagdoll = Entity(ply.prevragdoll_index)
			ply.FakeRagdollOld = ply.OldRagdoll
		end
		ply.prevragdoll_index = ply.ragdoll_index

		local wep = ply.GetActiveWeapon and ply:GetActiveWeapon()

		local lkp = ent.LookupBone and ent:LookupBone("ValveBiped.Bip01_Head1")
		if !ent.GetManipulateBoneScale or !lkp then return end

		if IsValid(ply.OldRagdoll) then
			ply:SetupBones()
		end

		hg.RenderWeapons(ent, ply)

		ent:SetupBones()

		-- The server already drives the ragdoll physics to the ghost pose
		-- every tick. Mirroring the ghost's world-space bone angles on the
		-- client fought the physics simulation and could twist/stretch the
		-- skinned mesh; let the authoritative physics pose render instead.

		local inGetup = ply.GetupAnim ~= nil
			or (ply.GetNWFloat and (ply:GetNWFloat("InGetup", 0) > CurTime() or ply:GetNWFloat("WWE_AnimUntil", 0) > CurTime() or ply:GetNWFloat("HG_FallAnimUntil", 0) > CurTime()))
		-- Ctrl while faked is the leg-control mode. Only the unarmed/fake-fist
		-- target (which sits at the eye) has to be left to physics; a real
		-- weapon still needs its arm IK. Skipping it for every weapon made the
		-- first-person arms disappear while Ctrl was held.
		local legControl = IsValid(ply.FakeRagdoll) and ply.KeyDown and ply:KeyDown(IN_DUCK)
		local skipArmPose = legControl
			and (not IsValid(wep) or (wep.GetFists and wep:GetFists()))
		if CLIENT and inGetup and hg.ClampGetupStretch then
			hg.ClampGetupStretch(ent, ply)
		end
		-- The wound clutch drives the arm chain with server physics. Running
		-- weapon/arm TPIK (or fake-fist IK) afterwards overwrites those bones
		-- and produces the frozen "set animation" arm pose.
		local woundClutch = CLIENT and ent.GetNWBool and ent:GetNWBool("HG_WoundClutch", false)
		if not inGetup and not woundClutch and not skipArmPose then
			hg.MainTPIKFunction(ent, ply, wep)
			-- The wrapper in cl_fakefists also calls this; RunPostTPIK
			-- deduplicates per entity so a replaced wrapper cannot silently
			-- disable fake fists or wound grabbing.
			if CLIENT and hg.RunPostTPIK then hg.RunPostTPIK(ent, ply, wep) end
		end

		local getupBlend = ply.GetNWFloat and ply:GetNWFloat("GetupBlend", 0) or 0
		-- Only blend the old handoff body. A freshly re-faked player also has
		-- an OldRagdoll reference for a moment; morphing the new body toward
		-- the standing player pose would pin/stretch it.
		if IsValid(ply.OldRagdoll) and ent == ply.OldRagdoll
			and (not inGetup or getupBlend > CurTime()) then
			hg.SmoothUnfake(ent, ply)
		end

		-- Direct wound pose. This runs after TPIK/weapon posing on purpose:
		-- the arm is placed on the wound for this render frame and nothing
		-- later in this render path is allowed to put it back on the weapon.
		-- During a getup the animation owns the arm chain; letting the wound
		-- pose write over it made the stand-up freeze/twist before the clip
		-- finished.
		if CLIENT and not inGetup and not legControl and hg.ApplyWoundPose then hg.ApplyWoundPose(ent, ply) end

		-- Stuck-pull: the minigame holds the attack gesture at its late stage
		-- after every default animation/pose pass, so no locomotion hook can
		-- replace it.
		if CLIENT and hg.ApplyStuckPullPose then hg.ApplyStuckPullPose(ent, ply, wep) end

		if ply:GetNetVar("handcuffed", false) then hg.CuffedAnim(ent, ply) end

		-- Final corpse/fake-body stretch guard. Death bodies do not go through
		-- the fake-control "Fake" hook that normally disables ragdoll stretch,
		-- and a heavy hit can leave a leg/arm pulled across the floor. Run after
		-- every arm/pose pass so nothing can re-stretch it before drawing.
		if CLIENT and ent:IsRagdoll() and (not ply:Alive() or IsValid(ply.FakeRagdoll))
			and hg.ClampGetupStretch then
			hg.ClampGetupStretch(ent, ply)
		end

		-- Procedural kick pose for models without the DynaBase kick sequences.
		-- Runs last (after the stretch guard) because it owns the right leg
		-- chain; nothing later in this render path may put the leg back down.
		-- Ragdoll combat renders the living body as a fake ragdoll, so allow
		-- that body too instead of only the player entity.
		local fakeBody = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll
			or (ply.GetNWEntity and ply:GetNWEntity("FakeRagdoll"))
		local ownsKickBody = ent == ply or (IsValid(fakeBody) and ent == fakeBody)
		if CLIENT and ownsKickBody and not inGetup and not legControl and hg.ApplyKickPose then
			pcall(hg.ApplyKickPose, ent, ply, wep)
		end

		if IsValid(wep) then
			//if wep.isTPIKBase then hg.RenderTPIKBase(ent, ply, wep) end
			//if wep.ismelee then hg.RenderMelees(ent, ply, wep) end
			if wep.DrawWorldModel2 then wep:DrawWorldModel2() end
		end

		local armors = ply:GetNetVar("Armor") or ent.PredictedArmor
		local hideArmorRender = ply:GetNetVar("HideArmorRender", false) or ent.PredictedHideArmorRender
		if armors and next(armors) and not hideArmorRender then
			RenderArmors(ply, armors, ent)
		end

		hg.RenderBandages(ent, ply)

		hg.RenderTourniquets(ent, ply)

		hg.GoreCalc(ent, ply)

		--local current = ent:GetManipulateBoneScale(lkp)
		local fountains = GetNetVar("fountains") or {}
		local ownFake = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("FakeRagdoll")
		local hideOwnFakeHead = IsValid(lply) and lply == ply and IsValid(ownFake) and ent == ownFake
		local headGone = (ent.GetNWBool and (ent:GetNWBool("HG_HeadAmputated", false) or ent:GetNWBool("HG_NoHead", false)))
			or (ply.GetNWBool and (ply:GetNWBool("HG_HeadAmputated", false) or ply:GetNWBool("HG_NoHead", false)))
			or (ent.organism and ent.organism.headamputated)
			or (ply.organism and ply.organism.headamputated)
		-- living player in their own body: never headless (stale previous-life state)
		if headGone and ent == ply and ply:IsPlayer() and ply:Alive() then headGone = false end
		-- GetViewEntity() can still be unset on the first spawn render. Treat
		-- that as first-person instead of "someone else is viewing", otherwise
		-- the local player's own head is drawn at full scale for that frame.
		local viewer = GetViewEntity()
		-- Shadow passes draw the body as the world sees it (head included).
		local viewerIsOther = hg.InShadowPass or (IsValid(viewer) and viewer ~= ply)
		local thirdPersonView = hg_thirdperson:GetBool() or hg_gopro:GetBool() or viewerIsOther
		-- a blood fountain alone (a headshot / neck wound) used to hide the head
		-- too; only a body that really lost its head may be drawn headless
		local wawanted = viewerIsOther and !(fountains[ent] and headGone) and (!(!lply:Alive() and lply:GetNWEntity("spect") == ply and viewmode == 1) and !((hg_firstperson_death:GetBool() or (hg.FirstPersonDead and hg.FirstPersonDead())) and follow == ent)) and vector_full or vector_small
		-- The local player's fake body must get its head back in third person.
		-- Previously the first-person hide scale stayed on the head bone and
		-- was re-applied every frame, leaving an invisible head on the ragdoll.
		if hideOwnFakeHead then wawanted = thirdPersonView and vector_full or vector_small end
		--print(ent, wawanted, GetViewEntity(), ply, (GetViewEntity() != ply), !fountains[ent], !(!lply:Alive() and lply:GetNWEntity("spect") == ply and viewmode == 1))
		--if !current:IsEqualTol(wawanted, 0.01) then
			--ent:ManipulateBoneScale(lkp, wawanted)
			local mat = ent:GetBoneMatrix(lkp)
			if !(Glide and Glide.Camera and !Glide.Camera.isInFirstPerson and lply == ply and lply:InVehicle() and hg.NoCameraInCar(lply:GetVehicle())) then
				if headGone then
					-- Keep an actually decapitated head collapsed.
				elseif hideOwnFakeHead then
					mat:SetScale(wawanted)
				elseif IsValid(ply) and ply:IsPlayer() and isfunction(ply.IsBot) and ply:IsBot() then
					-- Bots sometimes retained a stale collapsed head scale from a
					-- previous fake/spectate pass; living bots should have a head.
					mat:SetScale(Vector(1, 1, 1))
				elseif (!hg_thirdperson:GetBool() and !hg_gopro:GetBool() and (ent == ply or (!hg_ragdollcombat:GetBool() or hg_firstperson_ragdoll:GetBool()))) or ((hg_firstperson_death:GetBool() or (hg.FirstPersonDead and hg.FirstPersonDead())) and follow == ent) then
					mat:SetScale(wawanted)
				end
			end
			--angfuck[3] = -GetViewPunchAngles2()[2] - GetViewPunchAngles3()[2]

			--local _, ang = LocalToWorld(vector_origin, angfuck, vector_origin, mat:GetAngles())
			--mat:SetAngles(ang)

			hg.bone_apply_matrix(ent, lkp, mat)
		--end

		--hg.CoolGloves(ent, ply, wep)

		hg.ProjectilesDraw(ent, ply)

		if ply:GetNetVar("headcrab") then hg.RenderHeadcrab(ent, ply) end
	end
--//