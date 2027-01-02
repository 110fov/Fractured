-- Golden brass knuckles (entity hg_brassknuckles, a virtual item in Inventory.Weapons). What they
-- do to a punch is in weapon_hands_sh.lua. Here: which model, and putting it on the fingers.
-- The rings go onto the first joints of the four fingers, wherever those are: so they sit right
-- with a fist, an open hand, standing and on the floor, on every player model.

hg = hg or {}
hg.Brass = hg.Brass or {}
local BR = hg.Brass
local NEW = "models/fractured/brass_knuckles.mdl" -- x along the fingers, y across them, z into the palm
local OLD = "models/mosi/fallout4/props/weapons/melee/knuckles.mdl"

-- (whoever has not got the new content yet sees the old ones)
function BR.Model()
	if not BR.mdl then BR.mdl = file.Exists(NEW, "GAME") and NEW or OLD end
	return BR.mdl
end

function BR.Has(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	local inv = ply:GetNetVar("Inventory", {})
	return inv and inv["Weapons"] and inv["Weapons"]["hg_brassknuckles"] and true or false
end

if SERVER then return end

local WIDE = 2.7 -- from the middle of the first ring to the last
local function Joint(ent, name)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	if not m or m:GetScale().x < 0.1 then return end -- (gone with the hand)
	return m:GetTranslation(), m:GetAngles()
end

local function OnHand(ent, side, model)
	local pre = "ValveBiped.Bip01_" .. side .. "_Finger"
	local mid, way = Vector(), Vector()
	local first, last
	for i = 1, 4 do
		local a, b = Joint(ent, pre .. i), Joint(ent, pre .. i .. "1")
		if not a or not b then return end
		if i == 1 then first = a elseif i == 4 then last = a end
		mid = mid + a + (b - a) * 0.5
		way = way + (b - a):GetNormalized()
	end
	mid = mid / 4
	local across = last - first
	local wide = across:Length()
	if wide < 1 or wide > 6 then return end
	across:Normalize()
	way = way - across * way:Dot(across)
	if way:LengthSqr() < 0.01 then return end
	way:Normalize()
	local palm = way:Cross(across)
	if side == "L" then palm = -palm end
	model:SetModelScale(math.Clamp(wide / WIDE, 0.7, 1.2))
	model:SetPos(mid)
	model:SetAngles(way:AngleEx(palm))
	model:SetupBones()
	model:DrawModel()
end

-- From DrawPlayerRagdoll (fake/sh_render.lua), for every view: a mirror, somebody else's eyes, the
-- floor. ent: whose bones, the player or the ragdoll. Only with empty hands, not over a gun
function BR.Draw(ent, ply, wep)
	if not IsValid(wep) or not wep.GetFists or wep.HasClaws and wep:HasClaws() then return end
	if not BR.Has(ply) or not ply:Alive() then return end
	if not IsValid(BR.cl) then
		BR.cl = ClientsideModel(BR.Model())
		if not IsValid(BR.cl) then return end
		BR.cl:SetNoDraw(true)
	end
	OnHand(ent, "R", BR.cl)
	OnHand(ent, "L", BR.cl)
end
