-- mcity_allseer_trigger [rise] [shake] [delay]
-- Server side of the Allseer event. lua/autorun/client/cl_allseer.lua does the
-- drawing/shake/sound; this sends the on/off messages and applies the cuts.
--
-- Server console is allowed on purpose: the strange mode rolls it with
-- RunConsoleCommand, which has no player attached.

util.AddNetworkString("mcity_allseer_event")

-- Calibration: one small bandage (weapon_bandage_sh) heals 40 wound units.
-- Half a bandage is therefore 20 wound units. AddWoundManual stores dmgBlood/2,
-- so ~44 dmgBlood lands near 20 after wounds coagulate during the event.
local cvCutRate = GetConVar("mcity_allseer_bleedrate") or CreateConVar("mcity_allseer_bleedrate", "1.8",
	FCVAR_ARCHIVE, "Allseer: bleed (dmgBlood) added per second when the event starts, grows over time")
local cvCutCap = GetConVar("mcity_allseer_bleedcap") or CreateConVar("mcity_allseer_bleedcap", "44",
	FCVAR_ARCHIVE, "Allseer: maximum total dmgBlood one event can add (44 ~= half a small bandage)")
-- sv_blood subtracts coagulation from every wound every tick, in parallel. Many
-- small cuts therefore vanish together; few big ones bleed far longer for the
-- same total.
local cvCutBatch = GetConVar("mcity_allseer_bleedbatch") or CreateConVar("mcity_allseer_bleedbatch", "12",
	FCVAR_ARCHIVE, "Allseer: dmgBlood per wound. Bigger batches = fewer cuts, longer bleeding")
local cvDebug = GetConVar("mcity_allseer_debug") or CreateConVar("mcity_allseer_debug", "0",
	FCVAR_ARCHIVE, "Allseer: print each cut to server console")

local function IsAllowed(ply)
	return not IsValid(ply) or ply:IsAdmin() or ply:IsSuperAdmin()
end

-- Limb bones only. AddWoundManual never sets the artery flag, so these are
-- ordinary cuts, not arterial bleeding.
local CUT_BONES = {
	"ValveBiped.Bip01_L_Forearm",
	"ValveBiped.Bip01_R_Forearm",
	"ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_R_UpperArm",
	"ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_R_Thigh",
}

local function FlushCut(ply)
	local amount = ply.hgAllseerCutAccum or 0
	ply.hgAllseerCutAccum = 0

	if amount < 0.5 then return end
	if not IsValid(ply) or not ply:Alive() or not ply.organism then return end
	if not (hg and hg.organism and hg.organism.AddWoundManual) then return end

	local bone = ply:LookupBone(CUT_BONES[math.random(#CUT_BONES)])
	if not bone then bone = math.random(0, math.max(ply:GetBoneCount() - 1, 0)) end

	hg.organism.AddWoundManual(ply, amount, vector_origin, angle_zero, bone, CurTime())

	if cvDebug:GetBool() then
		print(string.format("[allseer] %s: +%.2f dmgBlood (+%.2f wound units), event total %.2f dmgBlood",
			ply:Nick(), amount, amount / 2, ply.hgAllseerBleed or 0))
	end
end

local function Cut(ply, start)
	if not IsValid(ply) or not ply:Alive() or not ply.organism then return end

	local cap = math.max(cvCutCap:GetFloat(), 0)
	local total = ply.hgAllseerBleed or 0
	if total >= cap then return end

	local amount = cvCutRate:GetFloat() * (1 + math.max(CurTime() - start, 0) / 4)
	amount = math.min(amount, cap - total, 10)

	ply.hgAllseerBleed = total + amount
	ply.hgAllseerCutAccum = (ply.hgAllseerCutAccum or 0) + amount

	if ply.hgAllseerCutAccum >= math.max(cvCutBatch:GetFloat(), 2) then
		FlushCut(ply)
	end
end

local function StartCuts(rise, shake, delay)
	timer.Remove("mcity_allseer_cuts")

	for _, ply in ipairs(player.GetAll()) do
		ply.hgAllseerBleed = 0
		ply.hgAllseerCutAccum = 0
	end

	local cutStart = CurTime() + delay
	local cutEnd = cutStart + rise + shake

	timer.Create("mcity_allseer_cuts", 1, 0, function()
		if CurTime() > cutEnd then
			-- Apply whatever has not reached a full batch yet.
			for _, ply in ipairs(player.GetAll()) do
				FlushCut(ply)
			end

			timer.Remove("mcity_allseer_cuts")
			return
		end

		if CurTime() < cutStart then return end

		for _, ply in ipairs(player.GetAll()) do
			Cut(ply, cutStart)
		end
	end)
end

local function Send(on, rise, shake, delay)
	net.Start("mcity_allseer_event")

		net.WriteBool(on)
		if on then
			net.WriteFloat(rise)
			net.WriteFloat(shake)
			net.WriteFloat(delay)
		end

	net.Broadcast()
end

local function Trigger(rise, shake, delay)
	timer.Remove("mcity_allseer_off")

	rise = math.Clamp(tonumber(rise) or 5, 0.1, 30)
	shake = math.Clamp(tonumber(shake) or 6, 0, 30)
	delay = math.Clamp(tonumber(delay) or 0, 0, 30)

	Send(true, rise, shake, delay)
	StartCuts(rise, shake, delay)

	-- Off a few seconds after the client's own playtime, in case one missed the
	-- start message.
	timer.Create("mcity_allseer_off", rise + shake + delay + 3, 1, function()
		Send(false)
	end)
end

concommand.Add("mcity_allseer_trigger", function(ply, _, args)
	if not IsAllowed(ply) then return end
	Trigger(args[1], args[2], args[3])
end)

concommand.Add("mcity_allseer_stop", function(ply)
	if not IsAllowed(ply) then return end

	timer.Remove("mcity_allseer_off")
	timer.Remove("mcity_allseer_cuts")

	for _, target in ipairs(player.GetAll()) do
		FlushCut(target)
	end

	Send(false)
end)
