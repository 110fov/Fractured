--[[ Melee holster, works like the weapon sling but for melee weapons
	Item: hg_meleeholster (virtual inventory item, pick it up like the sling, drop it from the equipment menu)

	Without a holster: big melee weapons (two handed, or heavy like bats / crowbars / axes / machetes) can't be
	                   stowed, switching away from one drops it (same idea as rifles without a sling).
	                   Small stuff (knives, bottles...) still fits in your pockets.
	With a holster:    every melee you carry is stowed on your body: big ones across the back, one-handed ones that
	                   fit in no pocket (hatchet, lead pipe...) on the hip, and you can see them. Knives, hammers and
	                   anything else for a pocket is never seen: it would give a traitor away. Getting stunned /
	                   knocked out puts your melee back in the holster instead of throwing it on the floor.
	hg_meleeholsters 0 disables the "drop without holster" rule (the holster itself still works).

	Per weapon tuning (optional): SWEP.HolsterLarge = true/false, SWEP.HolsterAngOffset = Angle(), SWEP.HolsterPosOffset = Vector()
]]

hg = hg or {}

local hg_meleeholsters = ConVarExists("hg_meleeholsters") and GetConVar("hg_meleeholsters") or CreateConVar("hg_meleeholsters", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Large melee weapons get dropped when switching away unless you have a melee holster", 0, 1)

function hg.HasMeleeHolster(ent)
	if not IsValid(ent) then return false end
	local inv = ent:GetNetVar("Inventory")
	local items = inv and inv["Weapons"]
	-- the Melee Belt (hg_melee_belt) is the same thing under another name
	return items and (items["hg_meleeholster"] or items["hg_melee_belt"]) and true or false
end

function hg.IsLargeMelee(wep)
	if not IsValid(wep) or not wep.ismelee2 then return false end
	if wep.HolsterLarge ~= nil then return wep.HolsterLarge end
	return wep.TwoHanded or (wep.weight or 0) >= 1.4
end

-- Where a stowed melee weapon is seen: "back", "hip", or nil (in a pocket, not seen at all)
local SEEN = { weapon_chair_leg = "hip", weapon_hg_metalpot = "hip", weapon_hg_crowbar_gordon = "back" }
function hg.MeleeStowSpot(wep)
	if not IsValid(wep) or not wep.ismelee2 then return end
	if wep.NoBelt then return end -- a chair, a monitor: nobody has that on a belt
	local class = wep:GetClass()
	if SEEN[class] then return SEEN[class] end
	-- (size: melee_combat/sh_melee_combat.lua. 1 and 2 are knives, hammers, bottles)
	local MC = hg.MeleeCombat
	local size = MC and MC.GetSize and MC.GetSize(wep) or wep.TwoHanded and 4 or 2
	if wep.HolsterLarge or wep.TwoHanded or size >= 4 then return "back" end
	if size < 3 or not wep.NoHolster then return end
	return (wep.setlh or hg.IsLargeMelee(wep)) and "back" or "hip"
end

if SERVER then
	-- switching away from a big melee without a holster drops it
	hook.Add("PlayerSwitchInFake", "meleeHolsterDrop", function(ply, oldWeapon, newWeapon)
		if not hg_meleeholsters:GetBool() then return end
		if oldWeapon == newWeapon then return end
		if not IsValid(oldWeapon) or not hg.IsLargeMelee(oldWeapon) or oldWeapon.NoDrop then return end
		if hg.HasMeleeHolster(ply) and not oldWeapon.NoBelt then return end
		if (ply.MH_HoldUntil or 0) > CurTime() then return end -- in an execution it stays in the hand

		timer.Simple(0, function()
			if IsValid(oldWeapon) and IsValid(ply) and oldWeapon:GetOwner() == ply then
				hg.drop(ply, oldWeapon, newWeapon)
			end
		end)

		if not IsValid(ply.FakeRagdoll) then return true end
	end)

	-- stunned / can't hold it anymore: put it away instead of dropping it
	function hg.MeleeHolsterSave(ply, wep)
		if not IsValid(ply) or not ply:IsPlayer() or not IsValid(wep) then return false end
		if not hg.HasMeleeHolster(ply) or wep.NoBelt then return false end
		if ply.organism and ply.organism.rarmamputated then return false end

		local hands = ply:GetWeapon("weapon_hands_sh")
		if not IsValid(hands) then return false end

		if wep.RemoveFake then wep:RemoveFake() end
		ply:SelectWeapon("weapon_hands_sh")
		ply:SetActiveWeapon(hands)
		ply:EmitSound("snd_jack_hmcd_knifedraw.wav", 50, math.random(80, 90), 0.6)
		return true
	end

	hook.Add("PlayerDropWeapon", "meleeHolsterKeep", function(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) or not wep.ismelee2 then return end
		local org = ply.organism
		-- only when passing out, dying drops it as usual
		if not org or not org.otrub or org.alive == false or not ply:Alive() then return end
		if hg.MeleeHolsterSave(ply, wep) then return true end
	end)

	concommand.Add("hg_dropmeleeholster", function(ply)
		if not IsValid(ply) or not ply:Alive() then return end
		if ply.organism and not ply.organism.canmove then return end
		local inv = ply:GetNetVar("Inventory")
		local items = inv and inv["Weapons"]
		local item = items and (items["hg_melee_belt"] and "hg_melee_belt" or items["hg_meleeholster"] and "hg_meleeholster")
		if not item then return end

		local ent = ents.Create(item)
		ent:SetPos(ply:EyePos())
		ent:SetAngles(ply:EyeAngles())
		ent:Spawn()
		ent:EmitSound("npc/footsteps/softshoe_generic6.wav", 75, math.random(90, 110), 1, CHAN_ITEM)

		hg.TossItem(ply, ent, true)

		items[item] = nil
		ply:SetNetVar("Inventory", inv)

		-- big melee you can't carry anymore fall out
		if hg_meleeholsters:GetBool() and not hg.HasMeleeHolster(ply) then
			local active = ply:GetActiveWeapon()
			for _, wep in ipairs(ply:GetWeapons()) do
				if wep ~= active and hg.IsLargeMelee(wep) and not wep.NoDrop then
					ply:DropWeapon(wep)
				end
			end
		end
	end)

	return
end

--\\ client: draw the stowed melee weapons on the body
local function BonePos(ent, name)
	local b = ent:LookupBone(name)
	if not b then return end
	local m = ent:GetBoneMatrix(b)
	return m and m:GetTranslation()
end

-- build a body frame from bone positions so it works the same standing and ragdolled
local function BodyFrame(ent)
	local pelvis = BonePos(ent, "ValveBiped.Bip01_Pelvis")
	local spine2 = BonePos(ent, "ValveBiped.Bip01_Spine2")
	local spine4 = BonePos(ent, "ValveBiped.Bip01_Spine4") or spine2
	local lthigh = BonePos(ent, "ValveBiped.Bip01_L_Thigh")
	local rthigh = BonePos(ent, "ValveBiped.Bip01_R_Thigh")
	if not pelvis or not spine2 or not lthigh or not rthigh then return end

	local up = (spine4 - pelvis)
	if up:LengthSqr() < 0.01 then return end
	up:Normalize()

	local right = rthigh - lthigh
	right = right - up * right:Dot(up)
	if right:LengthSqr() < 0.01 then return end
	right:Normalize()

	-- R = F x U  ->  F = U x R. (Never ask for an attachment here: it puts the bones back
	-- to the plain animation before the body has been drawn.)
	local fwd = up:Cross(right)

	return {pelvis = pelvis, spine = spine2, up = up, right = right, fwd = fwd}
end

-- angle whose longest model axis points along `along`, with `out` pointing away from the body
local function OrientModel(mdl, along, out)
	local mins, maxs = mdl:GetModelBounds()
	local size = maxs - mins
	local ang

	if size.z >= size.x and size.z >= size.y then
		ang = out:AngleEx(along)                 -- up = along
	elseif size.x >= size.y then
		ang = along:AngleEx(out)                 -- forward = along
	else
		ang = out:AngleEx(along:Cross(out))      -- right = along
	end

	return ang, (mins + maxs) * 0.5
end

local cache = {}

local function GetModel(wep)
	local path = wep.WorldModelExchange or wep.WorldModel
	if not path or path == "" then return end

	local mdl = cache[wep]
	if IsValid(mdl) and mdl:GetModel() == path then return mdl end
	if IsValid(mdl) then mdl:Remove() end

	mdl = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(mdl) then return end
	mdl:SetNoDraw(true)
	mdl:SetModelScale(wep.WorldModelExchange and (wep.modelscale or 1) or (wep.modelscale2 or 1))
	cache[wep] = mdl

	wep:CallOnRemove("zc_meleeholster_mdl", function(gone)
		cache[gone] = nil
		if IsValid(mdl) then mdl:Remove() end
	end)

	return mdl
end

local waiting = {} -- where they go, until the body has been drawn
local function DrawStowed(wep, frame, slot, slid, draw)
	local mdl = GetModel(wep)
	if not IsValid(mdl) then return end

	local along, out, attach
	if slot == "back1" or slot == "back2" then
		local side = slot == "back1" and 1 or -1
		along = (frame.up * 0.82 + frame.right * 0.57 * side):GetNormalized()
		out = -frame.fwd
		attach = frame.spine - frame.fwd * 4.4 - frame.up * 2
	else
		local side = slot == "hip1" and -1 or 1
		along = (-frame.up + frame.fwd * 0.3):GetNormalized()
		out = frame.right * side
		attach = frame.pelvis + frame.right * 6.3 * side - frame.up * 2 + frame.fwd * 1.5
	end

	-- (over the shoulder it is held by the end that sticks up there: cl_melee_draw.lua)
	local grip = wep.hgGripAt
	if grip and (slot == "back1" or slot == "back2") then
		local ang, center = OrientModel(mdl, along, out)
		if (LocalToWorld(grip - center * mdl:GetModelScale(), angle_zero, vector_origin, ang)):Dot(along) < 0 then along = -along end
	end
	local ang, center = OrientModel(mdl, along, out)
	-- it lies against the body with its own thickness, not at a fixed distance
	local mins, maxs = mdl:GetModelBounds()
	local half = (maxs - mins) * 0.5 * mdl:GetModelScale()
	local thick = math.abs(ang:Forward():Dot(out)) * half.x + math.abs(ang:Right():Dot(out)) * half.y + math.abs(ang:Up():Dot(out)) * half.z
	attach = attach + out * math.min(thick, 3)
	center = center * mdl:GetModelScale()
	if wep.HolsterAngOffset then
		ang = select(2, LocalToWorld(vector_origin, wep.HolsterAngOffset, vector_origin, ang))
	end

	local pos = LocalToWorld(-center + (wep.HolsterPosOffset or vector_origin), angle_zero, attach, ang)

	if slid and slid < 1 and draw and draw.mpos then
		pos, ang = LerpVector(slid, draw.mpos, pos), LerpAngle(slid, draw.mang, ang)
	end

	local q = {}
	waiting[#waiting + 1] = q
	q.mdl, q.pos, q.ang = mdl, pos, ang
end

-- (Drawing anything between posing the body and drawing it throws the pose away, and with
-- it the hidden head of your own body: you saw slivers of your face from inside.)
hook.Add("PostDrawAppearance", "zc_meleeholster", function()
	for i = 1, #waiting do
		local q = waiting[i]
		waiting[i] = nil
		if IsValid(q.mdl) then
			q.mdl:SetRenderOrigin(q.pos)
			q.mdl:SetRenderAngles(q.ang)
			q.mdl:SetupBones()
			q.mdl:DrawModel()
		end
	end
end)

-- together with the body, on the bones as they were just posed: a plain animation is not
-- where the back is while somebody bends, steps or falls
hook.Remove("PostDrawOpaqueRenderables", "zc_meleeholster")
hook.Add("CoolPostDrawAppearance", "zc_meleeholster", function(ent, who)
	if not IsValid(who) or not who:IsPlayer() then return end
	for _, ply in ipairs({ who }) do
		if not ply:Alive() or ply:IsDormant() then continue end
		if not hg.HasMeleeHolster(ply) then continue end
		if ply.NotSeen then continue end

		local active = ply:GetActiveWeapon()
		local back, hip = 0, 0
		local frame

		for _, wep in ipairs(ply:GetWeapons()) do
			local MD = hg.MeleeDraw
			local still, slid, draw
			if MD then still, slid, draw = MD.Stowed(ply, wep) end
			if still == false or wep == active and not still or hg.Dual and hg.Dual.Left(ply) == wep then continue end
			local spot = hg.MeleeStowSpot(wep)
			-- (or still in the hand that picked it up: cl_item_hands.lua)
			if not spot or (ply.fracGrabHideAt or 0) > CurTime() and ply.fracGrabHide == wep:EntIndex() then continue end

			frame = frame or BodyFrame(ent)
			if not frame then break end

			if spot == "back" then
				back = back + 1
				if back <= 2 then DrawStowed(wep, frame, "back" .. back, slid, draw) end
			else
				hip = hip + 1
				if hip <= 2 then DrawStowed(wep, frame, "hip" .. hip) end
			end
		end
	end
end)
