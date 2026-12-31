-- Opioid rework: analgesia-driven benefits plus a delayed, progressive
-- overdose. Benefits cap at analgesia 1.0 (about +20% stamina, speed and max
-- health) and vanish once the overdose actually starts.
hook.Add("Org Clear", "hg_opioid", function(org)
	if org.hgDrugBaseMax and IsValid(org.owner) and org.owner:IsPlayer() then
		org.owner:SetMaxHealth(org.hgDrugBaseMax)
		if org.owner:Health() > org.hgDrugBaseMax then
			org.owner:SetHealth(org.hgDrugBaseMax)
		end
	end

	org.hgDrugBaseMax = nil
	org.opioidType = nil
	org.opioidOverdose = 0
	org.opioidOdSince = nil
	org.slur = 0
	org.opioidSlow = 1
	org.drugStaminaMul = nil
	org.drugSpeedMul = nil
	org.opioidDozeNext = nil
	org.opioidVomitNext = nil
	org.hgODHold = nil
end)

local DRUGS = {
	heroin = { start = 1.8, max = 4.0, sedate = 1.0 },
	fentanyl = { start = 0.4, max = 4.0, sedate = 1.0 },
	morphine = { start = 2.0, max = 4.0, sedate = 1.1 },
	oxymorphone = { start = 1.5, max = 3.4, sedate = 1.1 }, -- (sh_frac_drugs.lua)
}

local BENEFIT_DOSE = 1.0 -- full benefit at this analgesia level
local BENEFIT_MUL = 0.20 -- +20% stamina / speed / max health
local OVERDOSE_DELAY = 20 -- seconds above the threshold before overdose begins

local function Calm(org, amount)
	amount = math.max(amount, 0)
	org.fear = math.max((org.fear or 0) - amount, 0)
	org.anxiety = math.max((org.anxiety or 0) - amount, 0)
	org.anger = math.max((org.anger or 0) - amount, 0)
	org.despair = math.max((org.despair or 0) - amount, 0)
end

hook.Add("Org Think", "hg_opioid", function(owner, org, dt)
	if not org or not org.opioidType and not org.hgPool and (org.hgOxy or 0) <= 0 then return end
	if not IsValid(owner) then return end

	dt = math.Clamp(dt or 0, 0, 0.5)
	-- (several of them at once, and with drink, ketamine or a stimulant: homigrad/sh_drug_mix.lua)
	local info, dose, stronger, hidden = DRUGS[org.opioidType], math.max(org.analgesia or 0, 0), 1, 0
	if hg.DrugMix and not org.hgODHold then
		dose, info = hg.DrugMix.OpioidDose(org, DRUGS)
		stronger, hidden = hg.DrugMix.OnOpioid(owner, org)
	end
	org.hgOpDose = dose
	if not info then return end
	local benefitScale = math.Clamp(dose / BENEFIT_DOSE, 0, 1)

	-- Overdose only starts 20 seconds after the dose crosses this drug's
	-- threshold. Dropping back under the threshold cancels the countdown.
	local overTarget = math.Clamp((dose * stronger - info.start) / (info.max - info.start), 0, 1)
	if overTarget > 0 then
		org.opioidOdSince = org.opioidOdSince or CurTime()
	else
		org.opioidOdSince = nil
	end
	local overdosing = overTarget > 0 and org.opioidOdSince
		and CurTime() - org.opioidOdSince >= OVERDOSE_DELAY

	org.opioidOverdose = math.Approach(org.opioidOverdose or 0,
		overdosing and overTarget * (1 - hidden) or 0, dt * (overdosing and ((org.hgCrash or 0) > CurTime() and 0.4 or 0.15) or 0.5))
	-- (overdose_pose_test: kept there, and as much of it in the blood as goes with it)
	if org.hgODHold then
		org.opioidOverdose = math.Approach(org.opioidOverdose, org.hgODHold, dt * 0.6)
		org.analgesia = info.start + (info.max - info.start) * org.hgODHold
	end

	local overdose = org.opioidOverdose
	-- what the body does with it: lean, stumble, fall, be sick (homigrad/sh_overdose.lua)
	if hg.Overdose and hg.Overdose.Think then hg.Overdose.Think(owner, org, dt, overdose) end
	-- The positive effects are gone from the moment overdose begins.
	local benefit = overdose > 0.01 and 0 or benefitScale

	org.drugStaminaMul = 1 + BENEFIT_MUL * benefit
	org.drugSpeedMul = 1 + BENEFIT_MUL * benefit

	if owner:IsPlayer() then
		org.hgDrugBaseMax = org.hgDrugBaseMax or owner:GetMaxHealth()
		local targetMax = math.max(1, math.Round(org.hgDrugBaseMax * (1 + BENEFIT_MUL * benefit)))
		if targetMax ~= owner:GetMaxHealth() then
			owner:SetMaxHealth(targetMax)
		end
		if owner:Health() > targetMax then owner:SetHealth(targetMax) end
	end

	if dose <= 0.02 and overdose <= 0.01 then
		org.opioidVomitNext = nil
		-- (all of it is gone: a drink after this is only a drink)
		if (org.analgesiaAdd or 0) <= 0 and not org.hgODHold then org.opioidType, org.hgPool = nil, nil end
		org.opioidSlow = 1
		org.drugStaminaMul = 1
		org.drugSpeedMul = 1
		org.hgDrugBaseMax = nil
		return
	end

	-- Stress / discomfort relief, common to all three.
	local calm = benefit * dt * 0.2
	Calm(org, calm)
	org.immobilization = math.Approach(org.immobilization or 0, 0, benefit * dt * 0.06)
	org.hurt = math.Approach(org.hurt or 0, 0, benefit * dt * 0.08)

	-- Morphine is the euphoric one.
	if org.opioidType == "morphine" then
		org.happiness = math.Approach(org.happiness or 0, 1, benefit * dt * 0.08)
	end

	-- Dizziness / reduced coordination.
	org.disorientation = math.max(org.disorientation or 0, overdose * 0.9 + benefit * 0.08)

	-- Overdose slows movement; the dose itself gives the speed boost above.
	org.opioidSlow = math.Clamp(1 - overdose * 0.45, 0.35, 1)

	-- Sedation and dozing off. Nothing snaps: consciousness approaches the
	-- overdose target slowly and only very high doses knock the player out: up to about
	-- 0.8 they are still on their feet, more or less.
	local targetConsciousness = 1 - math.Clamp(overdose * info.sedate * (0.62 + 0.35 * overdose), 0, 0.97)
	org.consciousness = math.Approach(org.consciousness or 1, targetConsciousness, dt * 0.12)
	org.slur = math.max(org.slur or 0, math.Clamp(benefit * 0.45 + overdose * 0.75, 0, 1))

	-- (on their feet they nod off standing, that is the lean; lying down or far gone they
	-- are away for a moment)
	if overdose > 0.25 and overdose < 0.9 and (overdose > 0.6 or IsValid(owner.FakeRagdoll)) then
		org.opioidDozeNext = org.opioidDozeNext or (CurTime() + math.Rand(8, 18))
		if CurTime() >= org.opioidDozeNext then
			org.opioidDozeNext = CurTime() + math.Rand(10, 24) * (1 - overdose * 0.45)
			org.unconUntil = math.max(org.unconUntil or 0, CurTime() + math.Rand(0.8, 2.2) * overdose)
		end
	end

	if org.consciousness < 0.4 or overdose > 0.9 then
		org.unconUntil = math.max(org.unconUntil or 0, CurTime() + 0.6)
	end

	-- Breathing impairment: shallow breathing drains oxygen directly, and at
	-- high overdose the lungs stop replenishing it. The existing low-oxygen
	-- brain damage/death path then takes over slowly.
	if org.o2 then
		org.o2[1] = math.max((org.o2[1] or 0) - overdose * overdose * dt * 7, 0)
		if overdose > 0.85 then
			org.lungsfunction = false
			org.o2.curregen = 0
		end
	end

end)

hook.Add("FinishMove", "hg_opioid_slow", function(ply, move)
	local org = ply.organism
	if not org then return end

	local mul = (org.opioidSlow or 1) * (org.drugSpeedMul or 1)
	if mul == 1 then return end

	move:SetMaxSpeed(move:GetMaxSpeed() * mul)
end)
