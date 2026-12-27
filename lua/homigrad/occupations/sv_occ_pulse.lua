-- Doctor (tier 2+): what a doctor learns from checking a pulse.
-- Grab someone's head with your hands and press reload; the readout stays for as
-- long as you keep hold of the head. Drawing and sound: cl_occ_pulse.lua
util.AddNetworkString("frac_occ_pulse")

local STEP = 0.5
local checks = {} -- doctor -> { wep, ent, target }

local function Num(v) return isnumber(v) and v or 0 end

local function Stop(ply)
	checks[ply] = nil
	if IsValid(ply) then
		net.Start("frac_occ_pulse")
			net.WriteBool(false)
		net.Send(ply)
	end
end

local function Holding(ply, c)
	return IsValid(ply) and ply:Alive() and IsValid(c.wep) and ply:GetActiveWeapon() == c.wep
		and IsValid(c.ent) and c.wep.CarryEnt == c.ent and IsValid(c.target)
		and c.target.organism ~= nil and not (ply.organism and ply.organism.otrub)
end

local function SendTo(ply, c)
	local org = c.target.organism
	local tier = hg.occs.Tier(ply, "doctor")
	if tier < 2 then return Stop(ply) end
	local stopped = org.heartstop or org.alive == false
	net.Start("frac_occ_pulse")
		net.WriteBool(true)
		net.WriteEntity(c.ent)
		net.WriteUInt(stopped and 0 or math.Clamp(math.Round(Num(org.heartbeat)), 0, 1023), 10)
		net.WriteBool(tier >= 3)
		if tier >= 3 then
			net.WriteUInt(math.Clamp(math.Round(Num(org.bleed)), 0, 255), 8)
			net.WriteUInt(math.min(istable(org.wounds) and table.Count(org.wounds) or 0, 255), 8)
			net.WriteUInt(math.Clamp(math.Round(Num(org.pain)), 0, 1023), 10)
		end
	net.Send(ply)
end

local function Tick()
	for ply, c in pairs(checks) do
		if Holding(ply, c) then SendTo(ply, c) else Stop(ply) end
	end
	if next(checks) == nil then timer.Remove("frac_occ_pulse") end
end

-- called by the hands when reload is pressed while carrying a body
function hg.DoctorPulse(ply, wep, ent, target, bone)
	if bone ~= "ValveBiped.Bip01_Head1" or not hg.occs or hg.occs.Tier(ply, "doctor") < 2 then return end
	if not IsValid(target) or target.noHead or not target.organism or target.organism.CantCheckPulse then return end
	local c = { wep = wep, ent = ent, target = target }
	if not Holding(ply, c) then return end
	checks[ply] = c
	SendTo(ply, c)
	if not timer.Exists("frac_occ_pulse") then timer.Create("frac_occ_pulse", STEP, 0, Tick) end
end

hook.Add("PlayerDisconnected", "frac_occ_pulse", function(ply) checks[ply] = nil end)