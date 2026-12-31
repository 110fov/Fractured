-- Weapons get bloodier the more they are used, and stay that way: put away, dropped, thrown or
-- picked up by somebody else. Water washes it off again. (materials/models/fractured/blood_wep1-3)
hg = hg or {}

if SERVER then
	local ON = CreateConVar("hg_weapon_blood_sv", "1", FCVAR_ARCHIVE, "Weapons get bloody", 0, 1)

	function hg.WeaponBlood(wep, add)
		if not ON:GetBool() or not IsValid(wep) or not add then return end
		local now = wep:GetNWFloat("hgBlood", 0)
		-- (the first drops show at once, soaked takes long)
		wep:SetNWFloat("hgBlood", math.Clamp(now + add * (1.15 - now), 0, 1))
	end

	-- a gun only when it is held right against somebody
	hook.Add("PostEntityTakeDamage", "hg_weapon_blood", function(ent, dmg, took)
		if not dmg:IsBulletDamage() or not (ent:IsPlayer() or ent:IsRagdoll()) then return end
		local ply = dmg:GetAttacker()
		if not IsValid(ply) or not ply:IsPlayer() or ply == ent then return end
		if ply:GetShootPos():DistToSqr(dmg:GetDamagePosition()) > 85 * 85 then return end
		hg.WeaponBlood(ply:GetActiveWeapon(), 0.05)
	end)

	timer.Create("hg_weapon_blood_wash", 1, 0, function()
		for _, ply in player.Iterator() do
			if ply:WaterLevel() >= 2 then
				for _, wep in ipairs({ ply:GetActiveWeapon(), hg.Dual and hg.Dual.Left(ply) or nil }) do
					local b = IsValid(wep) and wep:GetNWFloat("hgBlood", 0) or 0
					if b > 0 then wep:SetNWFloat("hgBlood", math.max(b - 0.12, 0)) end
				end
			end
		end
	end)
	return
end

local ON = CreateClientConVar("hg_weapon_blood", "1", true, false, "Blood on weapons", 0, 1)
local MATS = { Material("models/fractured/blood_wep1"), Material("models/fractured/blood_wep2"), Material("models/fractured/blood_wep3") }
-- Many of these models have arms, sleeves and a flashlight built in that nobody is meant to see:
-- the blood is only put on the other parts, or it would paint them back into view
local HIDDEN = { "^hands", "^arms?$", "^arms?_", "sleeve", "glove", "^studio$", "maglite", "flashlight" }
local parts = {}
local function Parts(model)
	local name = model:GetModel() or ""
	local list = parts[name]
	if list then return list end
	list = {}
	for i, mat in ipairs(model:GetMaterials() or {}) do
		local file = string.gsub(string.match(string.lower(mat), "([^/\\]+)$") or "", "%.vmt$", "")
		local show = true
		for _, p in ipairs(HIDDEN) do if string.find(file, p) then show = false break end end
		if show then list[#list + 1] = i - 1 end
	end
	parts[name] = list
	return list
end
local function Paint(model, mat)
	local list = Parts(model)
	for _, i in ipairs(list) do
		if string.lower(model:GetSubMaterial(i) or "") ~= "null" then render.MaterialOverrideByIndex(i, mat) end
	end
	model:DrawModel()
	for _, i in ipairs(list) do render.MaterialOverrideByIndex(i) end
end

-- (once more over the weapon that was just drawn, in the same pose)
function hg.DrawWeaponBlood(wep, model)
	local b = wep:GetNWFloat("hgBlood", 0)
	if b < 0.02 or not ON:GetBool() or not IsValid(model) then return end
	if render.GetRenderTarget() == nil and model:GetPos():DistToSqr(EyePos()) > 700 * 700 then return end
	local n = b < 0.34 and 1 or b < 0.7 and 2 or 3
	local from = n == 1 and 0 or n == 2 and 0.34 or 0.7
	local r, g, bl = render.GetColorModulation()
	render.SetColorModulation(1, 1, 1)
	-- what was there before stays, the next one comes up over it
	if n > 1 then
		Paint(model, MATS[n - 1])
	end
	local old = render.GetBlend()
	render.SetBlend(old * math.Clamp((b - from) / 0.16, 0.35, 1))
	Paint(model, MATS[n])
	render.SetBlend(old)
	render.SetColorModulation(r, g, bl)
end