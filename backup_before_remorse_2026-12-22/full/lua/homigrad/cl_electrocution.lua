-- Electrocution effects (sv_electrocution.lua): steam / fumes rising off the
-- body and a few sparks, for as long as the server says.

local smokeMats = {}
for i = 1, 4 do
	local m = Material("particle/smokesprites_000" .. i)
	if m and not m:IsError() then smokeMats[#smokeMats + 1] = m end
end

local BONES = { "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine",
	"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_L_Calf" }

local active = {} -- [ent] = { untilT, start, strong, next }

net.Receive("hg_electro_fx", function()
	local ent = net.ReadEntity()
	local dur = net.ReadFloat()
	local strong = net.ReadBool()
	if not IsValid(ent) or #smokeMats == 0 then return end
	local now = CurTime()
	active[ent] = { untilT = now + math.min(dur, 30), start = now, strong = strong, next = 0 }
end)

local function Puff(ent, rec, now)
	local b = ent:LookupBone(BONES[math.random(#BONES)])
	local pos = b and ent:GetBonePosition(b)
	if not pos then return end
	local em = ParticleEmitter(pos, false)
	if not em then return end
	-- thick at first, thinning out towards the end
	local life = rec.untilT - rec.start
	local fade = life > 0 and math.Clamp((rec.untilT - now) / life, 0.15, 1) or 1
	for _ = 1, rec.strong and 2 or 1 do
		local p = em:Add(smokeMats[math.random(#smokeMats)], pos + VectorRand() * 2)
		if p then
			local grey = math.random(150, 200)
			p:SetVelocity(Vector(0, 0, math.Rand(14, 30)) + VectorRand() * 5)
			p:SetDieTime(math.Rand(1.6, 2.8))
			p:SetStartAlpha(math.floor((rec.strong and 70 or 45) * fade))
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(1.5, 3))
			p:SetEndSize(math.Rand(10, 18))
			p:SetRoll(math.Rand(0, 360))
			p:SetRollDelta(math.Rand(-0.5, 0.5))
			p:SetColor(grey, grey, grey)
			p:SetGravity(Vector(0, 0, 8))
			p:SetAirResistance(60)
			p:SetLighting(true)
			p:SetCollide(false)
		end
	end
	em:Finish()
end

hook.Add("Think", "hg_electro_fx", function()
	if next(active) == nil then return end
	local now = CurTime()
	for ent, rec in pairs(active) do
		if not IsValid(ent) or now > rec.untilT then
			active[ent] = nil
		elseif now >= rec.next and not ent:IsDormant() then
			rec.next = now + (rec.strong and 0.12 or 0.2)
			if EyePos():DistToSqr(ent:GetPos()) < 2000 * 2000 then Puff(ent, rec, now) end
		end
	end
end)
