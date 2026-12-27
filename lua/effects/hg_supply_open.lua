-- the crate breaks: its own boards fly, with splinters and dust
local BOARDS = { "models/fractured/supply_board.mdl", "models/fractured/supply_board_b.mdl" }
local left = 0
function EFFECT:Init(data)
	local at, ang, push = data:GetOrigin(), data:GetAngles(), data:GetNormal()
	local mid = at + Vector(0, 0, 11)
	-- 1: only a blow, it holds
	local few = data:GetFlags() == 1
	-- (not more than two crates' worth at once)
	if left < 40 then
		for f = 0, few and 1 or 3 do
			local face = Angle(0, ang.y + f * 90, 0)
			local out, side = face:Forward(), face:Right()
			for i = 1, few and 1 or 4 do
				local e = ents.CreateClientProp(BOARDS[(i + f) % 2 + 1])
				if IsValid(e) then
					e:SetPos(at + out * 12 + side * math.Rand(-6, 6) + Vector(0, 0, 2 + i * 4.4))
					e:SetAngles(Angle(0, face.y + 90, math.Rand(-20, 20)))
					e:Spawn()
					e:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
					local phys = e:GetPhysicsObject()
					if IsValid(phys) then
						phys:SetVelocity(out * math.Rand(60, 190) + push * math.Rand(20, 130) + Vector(0, 0, math.Rand(70, 210)))
						phys:AddAngleVelocity(VectorRand() * 420)
					end
					left = left + 1
					local key, stay = "hg_supply_board" .. e:EntIndex() .. tostring(e), CurTime() + math.Rand(7, 11)
					timer.Create(key, 0.1, 0, function()
						if not IsValid(e) then timer.Remove(key) left = math.max(left - 1, 0) return end
						local k = (CurTime() - stay) / 0.8
						if k > 1 then e:Remove() elseif k > 0 then e:SetModelScale(math.max(1 - k, 0.02), 0) end
					end)
				end
			end
		end
	end
	local em = ParticleEmitter(mid)
	if not em then return end
	for i = 1, few and 16 or 60 do
		local p = em:Add("effects/fleck_wood" .. math.random(1, 2), mid + VectorRand() * 11)
		if p then
			p:SetVelocity(VectorRand() * 190 + push * 70 + Vector(0, 0, math.Rand(40, 190)))
			p:SetDieTime(math.Rand(0.8, 2)) p:SetStartAlpha(255) p:SetEndAlpha(0)
			local s = math.Rand(0.5, 2.2)
			p:SetStartSize(s) p:SetEndSize(s * 0.6) p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-12, 12))
			p:SetGravity(Vector(0, 0, -600)) p:SetCollide(true) p:SetBounce(0.3)
			local v = math.random(2) == 1
			p:SetColor(v and 150 or 92, v and 118 or 98, v and 80 or 78)
		end
	end
	for i = 1, 18 do
		local p = em:Add(("particle/smokesprites_00%02d"):format(math.random(16)), mid + VectorRand() * 9)
		if p then
			p:SetVelocity(VectorRand() * 90 + Vector(0, 0, 20)) p:SetDieTime(math.Rand(0.5, 1.1))
			p:SetStartAlpha(95) p:SetEndAlpha(0) p:SetStartSize(8) p:SetEndSize(math.Rand(24, 40))
			p:SetRoll(math.Rand(0, 360)) p:SetAirResistance(140) p:SetColor(150, 132, 108)
		end
	end
	em:Finish()
end
function EFFECT:Think() return false end
function EFFECT:Render() end