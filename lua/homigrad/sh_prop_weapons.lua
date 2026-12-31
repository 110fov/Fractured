-- Things that lie about and can be picked up with E and fought with: chairs, bottles, buckets,
-- gas cylinders, monitors, cinder blocks and so on (ported from an addon, weapons in
-- lua/weapons/weapon_hg_*.lua on weapon_hg_prop.lua). Let go of, such a thing is the real prop
-- again: full size, with its own physics, and a gas cylinder bursts like any other
-- (explosives/sv_propane.lua).
--
-- hg.PropWeapons[model] = weapon class
-- hg.TakeProp(ply, ent)                        the prop becomes the weapon in their hands
-- hg.WeaponToProp(wep, pos, ang, ply)          the other way round, returns the prop
-- hg.PropChunks(models, pos, push, life)       the pieces of something that broke
-- hook HG_CanTakeProp(ply, ent, class)         return false: it stays where it is

hg = hg or {}

hg.PropWeapons = {
	-- chairs
	["models/props_c17/furniturechair001a.mdl"] = "weapon_hg_chair",
	["models/props_interiors/furniture_chair01a.mdl"] = "weapon_hg_chair2",
	["models/props_c17/furniturechair001a_chunk01.mdl"] = "weapon_hg_chairbroken",
	["models/gibs/furniture_gibs/furniture_chair01a_gib01.mdl"] = "weapon_hg_chairbroken2",
	["models/props_interiors/furniture_chair03a.mdl"] = "weapon_hg_chairmetal",
	["models/props_c17/chair02a.mdl"] = "weapon_hg_chairmetal2",
	["models/props_wasteland/controlroom_chair001a.mdl"] = "weapon_hg_chairmetal3",
	-- bottles
	["models/props_junk/glassbottle01a.mdl"] = "weapon_hg_bottle",
	["models/props_junk/garbage_glassbottle003a.mdl"] = "weapon_hg_bottle5",
	["models/props_junk/glassjug01.mdl"] = "weapon_hg_bottle2",
	["models/props_junk/garbage_glassbottle001a.mdl"] = "weapon_hg_bottle3",
	["models/props_junk/garbage_glassbottle002a.mdl"] = "weapon_hg_bottle4",
	["models/props_junk/glassbottle01a_chunk01a.mdl"] = "weapon_hg_bottlebroken",
	["models/props_junk/garbage_glassbottle003a_chunk01.mdl"] = "weapon_hg_bottlebroken",
	["models/props_junk/glassjug01_chunk02.mdl"] = "weapon_hg_bottlebroken2",
	["models/props_junk/garbage_glassbottle001a_chunk01.mdl"] = "weapon_hg_bottlebroken3",
	["models/props_junk/garbage_glassbottle002a_chunk02.mdl"] = "weapon_hg_bottlebroken4",
	["models/fractured/drink_beer_empty.mdl"] = "weapon_hg_beer_empty",
	["models/fractured/drink_wine_empty.mdl"] = "weapon_hg_wine_empty",
	["models/fractured/drink_whiskey_empty.mdl"] = "weapon_hg_whiskey_empty",
	["models/fractured/drink_beer_broken.mdl"] = "weapon_hg_beer_broken",
	["models/fractured/drink_wine_broken.mdl"] = "weapon_hg_wine_broken",
	["models/fractured/drink_whiskey_broken.mdl"] = "weapon_hg_whiskey_broken",
	["models/props_junk/garbage_plasticbottle003a.mdl"] = "weapon_hg_bottlewater",
	["models/props_junk/garbage_milkcarton001a.mdl"] = "weapon_hg_milkbig",
	-- screens
	["models/props/cs_office/computer_monitor.mdl"] = "weapon_hg_monitor",
	["models/props/cs_office/computer_monitor_p1.mdl"] = "weapon_hg_monitor",
	["models/props_lab/monitor01a.mdl"] = "weapon_hg_computer",
	["models/props_c17/tv_monitor01.mdl"] = "weapon_hg_tv",
	-- buckets and cans
	["models/props_junk/metalbucket01a.mdl"] = "weapon_hg_metalbucket",
	["models/props_junk/plasticbucket001a.mdl"] = "weapon_hg_oilbucket",
	["models/props_junk/metal_paintcan001a.mdl"] = "weapon_hg_paintcan",
	["models/props_junk/metal_paintcan001b.mdl"] = "weapon_hg_paintcan",
	-- gas
	["models/props_c17/canister01a.mdl"] = "weapon_hg_propanecanister",
	["models/props_c17/canister02a.mdl"] = "weapon_hg_propanecanister",
	["models/props_junk/propane_tank001a.mdl"] = "weapon_hg_propanetank",
	-- the rest
	["models/props_junk/cinderblock01a.mdl"] = "weapon_hg_cinderblock",
	["models/props_junk/wheebarrow01a.mdl"] = "weapon_hg_wheelbarrow",
	["models/props_c17/cashregister01a.mdl"] = "weapon_hg_cash",
	["models/props_interiors/pot01a.mdl"] = "weapon_hg_teapot",
	["models/props_junk/watermelon01.mdl"] = "weapon_hg_watermelon",
	["models/props_combine/breenbust.mdl"] = "weapon_hg_breenbust",
	["models/props_combine/breenglobe.mdl"] = "weapon_hg_breenglobe",
	["models/props_interiors/furniture_lamp01a.mdl"] = "weapon_hg_floorlamp",
}

local PROPS = { prop_physics = true, prop_physics_multiplayer = true, prop_physics_override = true }
local REACH = 84

-- the class this thing turns into, or nil
function hg.PropWeaponOf(ent)
	if not IsValid(ent) or not PROPS[ent:GetClass()] or ent.IsWheelbarrowPhys then return end
	local class = hg.PropWeapons[string.lower(ent:GetModel() or "")]
	return class and weapons.GetStored(class) and class or nil
end

-- what the hands and the pieces look like is loaded with the map: read from the disk in the
-- middle of a fight, the game stands still for a moment
hook.Add("InitPostEntity", "hg_prop_weapons", function()
	local done = {}
	local function Load(mdl)
		if not isstring(mdl) or mdl == "" or done[mdl] then return end
		done[mdl] = true
		if file.Exists(mdl, "GAME") then util.PrecacheModel(mdl) end
	end
	for _, class in pairs(hg.PropWeapons) do
		local swep = class and weapons.GetStored(class)
		if swep then
			Load(swep.WorldModelReal)
			Load(swep.WorldModelExchange)
			for _, mdl in ipairs(swep.Chunks or {}) do Load(mdl) end
		end
	end
end)

if CLIENT then
	-- its name and the key, where the other hints are (cl_hud.lua, "EntHints")
	local made = {}
	timer.Create("hg_prop_weapons_hint", 0.15, 0, function()
		local ply = LocalPlayer()
		if not IsValid(ply) or not ply:Alive() then return end
		local see = hg.HudTrace or hg.eyeTrace
		local tr = see and see(ply)
		local ent = tr and tr.Entity
		if not IsValid(ent) or ent.HudHintMarkup or ent.hgNoPropHint then return end
		local class = hg.PropWeaponOf(ent)
		if not class then ent.hgNoPropHint = true return end
		if not made[class] then
			local key = string.upper(input.LookupBinding("+use") or "E")
			made[class] = markup.Parse("<font=ZCity_Tiny>" .. (weapons.GetStored(class).PrintName or "") .. "</font>\n<font=ZCity_SuperTiny><colour=125,125,125>" .. key .. " to pickup</colour></font>", 450)
		end
		ent.HudHintMarkup = made[class]
	end)
	return
end

---------------------------------------------------------------------------
-- picking up
---------------------------------------------------------------------------
local function Fixed(ent)
	if constraint.HasConstraints(ent) or IsValid(ent:GetParent()) then return true end
	local tape = hgCheckDuctTapeObjects and hgCheckDuctTapeObjects(ent)
	local nails = hgCheckBindObjects and hgCheckBindObjects(ent)
	return tape and tape > 0 or nails and nails > 0
end

function hg.TakeProp(ply, ent)
	if not IsValid(ply) or not ply:Alive() or ply:InVehicle() then return false end
	local class = hg.PropWeaponOf(ent)
	if not class or (ply.hgPropNext or 0) > CurTime() then return false end
	if ent:IsMarkedForDeletion() or ent.HasExploded or ent.hgBroken or ent.dontPickup or ent:GetNoDraw() then return false end
	if ent:IsPlayerHolding() or Fixed(ent) then return false end
	if ply:HasWeapon(class) or ply:GetNetVar("handcuffed", false) then return false end
	local org = ply.organism
	if org and (org.otrub or org.rarmamputated or org.canmove == false) then return false end
	-- it hisses and burns already
	if hg.Propane and hg.Propane.Leaking and hg.Propane.Leaking(ent) then return false end
	-- the map may need it (a puzzle of the campaign)
	local round = CurrentRound and CurrentRound()
	if round and round.name == "coop" and ent:GetName() ~= "" then return false end
	if hook.Run("HG_CanTakeProp", ply, ent, class) == false then return false end

	ply.hgPropNext = CurTime() + 0.5
	-- (a wheelbarrow of the map becomes one that people fit into: entities/ent_hg_wheelbarrow.lua)
	if class == "weapon_hg_wheelbarrow" and hg.PushWheelbarrow then
		local w = ents.Create("ent_hg_wheelbarrow")
		if not IsValid(w) then return false end
		w:SetPos(ent:GetPos() + vector_up * 2)
		w:SetAngles(ent:GetAngles())
		ent:Remove()
		w:Spawn()
		return hg.PushWheelbarrow(ply, w) ~= false
	end
	-- the hand goes out for it (sv_item_hands.lua)
	if hg.NoteItemUse then hg.NoteItemUse(ply, ent) end
	local wep = ply:Give(class)
	if not IsValid(wep) then return false end
	wep.hgFromProp = true
	if wep.LoadProp then wep:LoadProp(ent, ent.hgPropState or {}) end
	ent:Remove()
	ply:SelectWeapon(class)
	return true
end

hook.Add("PlayerUse", "hg_prop_weapons", function(ply, ent)
	ply.hgUsedAt, ply.hgUsedEnt = CurTime(), ent
	if hg.TakeProp(ply, ent) then return false end
end)

-- The game offers E only for some of these things (not for heavy ones), so what they look at is
-- taken all the same, unless E did something else in this moment.
hook.Add("KeyPress", "hg_prop_weapons", function(ply, key)
	if key ~= IN_USE or IsValid(ply.FakeRagdoll) or not ply:Alive() then return end
	local now = CurTime()
	timer.Simple(0.03, function()
		if not IsValid(ply) or (ply.hgPropNext or 0) > now then return end
		if (ply.hgUsedAt or -1) >= now and IsValid(ply.hgUsedEnt) and not hg.PropWeaponOf(ply.hgUsedEnt) then return end
		local held = ply:GetActiveWeapon()
		if IsValid(held) and IsValid(held.CarryEnt) then return end
		local eye, aim = ply:EyePos(), ply:GetAimVector()
		local t = { start = eye, endpos = eye + aim * REACH, filter = { ply, held, ply.FakeRagdoll }, mask = MASK_SOLID }
		local tr = util.TraceLine(t)
		if not hg.PropWeaponOf(tr.Entity) then
			if IsValid(tr.Entity) then return end
			t.mins, t.maxs = Vector(-4, -4, -4), Vector(4, 4, 4)
			tr = util.TraceHull(t)
		end
		if IsValid(tr.Entity) then hg.TakeProp(ply, tr.Entity) end
	end)
end)

---------------------------------------------------------------------------
-- and back
---------------------------------------------------------------------------
function hg.WeaponToProp(wep, pos, ang, ply)
	if wep.ReplaceDrop then return wep:ReplaceDrop(ply) end
	local model = wep.PropModel and wep:PropModel() or wep.WorldModelExchange or wep.WorldModel
	if not isstring(model) or not util.IsValidProp(model) then return end
	local prop = ents.Create("prop_physics")
	if not IsValid(prop) then return end
	prop:SetModel(model)
	prop:SetPos(pos)
	prop:SetAngles(ang)
	-- (it starts inside of whoever lets go of it)
	if IsValid(ply) then prop:SetOwner(ply) end
	prop:Spawn()
	prop:Activate()
	if IsValid(ply) then
		timer.Simple(0.7, function() if IsValid(prop) and prop:GetOwner() == ply then prop:SetOwner(NULL) end end)
	end
	prop.hgPropState = wep.SaveProp and wep:SaveProp(prop) or nil
	prop.hgDroppedProp = CurTime()
	return prop
end

local function Convert(wep, ply)
	if not IsValid(wep) or IsValid(wep:GetOwner()) or IsValid(wep:GetParent()) then return end
	-- in the hand of somebody knocked out it stays what it is
	if constraint.HasConstraints(wep) or wep.KeepWeapon and wep:KeepWeapon() then return end
	local phys = wep:GetPhysicsObject()
	local vel, spin = wep:GetVelocity(), nil
	if IsValid(phys) then vel, spin = phys:GetVelocity(), phys:GetAngleVelocity() end
	local pos, ang = wep:GetPos(), wep:GetAngles()
	if wep.PropPlace then pos, ang = wep:PropPlace(pos, ang) end
	local prop = hg.WeaponToProp(wep, pos, ang, ply)
	if not IsValid(prop) then return end
	local body = prop:GetPhysicsObject()
	if IsValid(body) then
		body:Wake()
		body:SetVelocity(vel)
		if spin then body:AddAngleVelocity(spin) end
	end
	wep:Remove()
end

-- the hand has opened (sv_item_hands.lua)
hook.Add("HG_ItemReleased", "hg_prop_weapons", function(ent, ply)
	if ent:IsWeapon() and ent.IsPropWeapon then Convert(ent, ply) end
end)

-- let go of in any other way: by somebody who fell over, or died with it in their hands
hook.Add("PlayerDroppedWeapon", "hg_prop_weapons", function(ply, wep)
	if not wep.IsPropWeapon then return end
	-- the wheelbarrow itself stands there already: what was in the hands is only the grip on it
	if wep.IsWheelbarrow then
		if wep.Leave then wep:Leave() end
		wep.gone = true
		wep:SetNoDraw(true)
		SafeRemoveEntityDelayed(wep, 0)
		return
	end
	local id = "hg_prop_drop" .. wep:EntIndex()
	timer.Create(id, 0.25, 40, function()
		if not IsValid(wep) or IsValid(wep:GetOwner()) then timer.Remove(id) return end
		if wep.fracHeld or wep:GetNoDraw() then return end
		Convert(wep, ply)
	end)
end)

function hg.PropChunks(models, pos, push, life, group)
	for _, mdl in ipairs(models or {}) do
		if util.IsValidModel(mdl) then
			local e = ents.Create("prop_physics")
			if IsValid(e) then
				e:SetModel(mdl)
				e:SetPos(pos + VectorRand() * 5)
				e:SetAngles(AngleRand())
				e:Spawn()
				e:SetCollisionGroup(group or COLLISION_GROUP_WEAPON)
				local phys = e:GetPhysicsObject()
				if IsValid(phys) then
					phys:Wake()
					phys:SetVelocity((push or vector_origin) + Vector(math.Rand(-130, 130), math.Rand(-130, 130), math.Rand(50, 190)))
					phys:AddAngleVelocity(VectorRand() * 300)
				end
				SafeRemoveEntityDelayed(e, life or 20)
			end
		end
	end
end