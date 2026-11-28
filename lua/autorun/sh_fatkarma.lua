--[[ Low-karma fat roll: karma below the threshold -> chance to spawn small & fat.
	Server: rolls on every spawn (NW "ZC_Fat"), makes fat players a little slower,
	drains stamina faster (via the existing StaminaExhaustMul hook in sv_stamina),
	and trips running fat players into the fake ragdoll with an automatic getup.
	Client: enforces the small+fat look on the player and inflates the torso bones
	on their fake/death ragdolls, so the fat half of the appearance survives faking
	(the model scale is NOT applied to ragdolls - ragdoll physics can not be scaled
	and a 0.85 render on full-size phys makes the body float above the ground).
	Thoughts are intentionally stupid.
]]

--\\ Config
local function CVar(name, default, help, mn, mx)
	return GetConVar(name) or CreateConVar(name, default, {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED}, help, mn or 0, mx or 100)
end

local cvChance     = CVar("hg_fatkarma_chance", 25, "Percent chance per spawn that a player under the karma threshold spawns small & fat", 0, 100)
local cvKarma      = CVar("hg_fatkarma_karma", 20, "Karma below which the fat roll can happen", 0, 1000)
local cvSpeed      = CVar("hg_fat_speed", 0.85, "Movement speed multiplier for small & fat players", 0.1, 1)
local cvStamina    = CVar("hg_fat_stamina", 1.6, "Stamina drain multiplier for small & fat players", 1, 10)
local cvTripChance = CVar("hg_fat_trip_chance", 7, "Percent chance per roll that a running fat player trips", 0, 100)
local cvTripGap    = CVar("hg_fat_trip_interval", 1.2, "Seconds between fat trip rolls", 0.2, 10)
local cvTripCd     = CVar("hg_fat_trip_cooldown", 6, "Seconds after a trip before another trip roll can succeed", 1, 60)
local cvTripSpeed  = CVar("hg_fat_trip_speed", 130, "Minimum horizontal speed for a fat trip roll", 0, 1000)
local cvGetupMin   = CVar("hg_fat_getup_min", 1.5, "Minimum seconds spent down after a fat trip", 0.5, 10)
local cvGetupMax   = CVar("hg_fat_getup_max", 3.5, "Maximum seconds spent down after a fat trip", 0.5, 10)
local cvScale      = CVar("hg_fat_scale", 0.85, "Model scale of small & fat players", 0.3, 1)
local cvTorso      = CVar("hg_fat_torso", 1.35, "Torso bone scale of small & fat players", 1, 2)
local cvThoughtGap = CVar("hg_fat_thought_gap", 35, "Seconds between random fat thoughts", 5, 300)

local FAT_NW = "ZC_Fat"
local vecOne = Vector(1, 1, 1)

local function IsFat(ply)
	return IsValid(ply) and ply:GetNWBool(FAT_NW, false) or false
end

--\\ Thoughts (shitbrainrot on purpose)
local TRIP_THOUGHTS = {
	"my legs just left the group chat 💀",
	"gravity said 'come here' and i said 'aight'",
	"the floor was free real estate and i took it",
	"why is the floor approaching at 300mph",
	"not me falling in 4K 📸",
	"knees.exe has stopped working",
	"bro i'm built like a vending machine and it SHOWS",
	"the ground called dibs, i'm legally obligated",
	"i trip, therefore i am",
	"lil bro really ate the pavement",
}

local TIRED_THOUGHTS = {
	"i'm gonna be so real i need to sit down for 6 years",
	"why does running have a paywall now 💀",
	"cardio really said 'skill issue'",
	"i'm not fat i'm just storage efficient",
	"bro the cardiovascular system is rigged",
	"my hitbox is lying to everyone and i'm complicit",
	"asthmatic vending machine arc, episode 47",
	"i heard 'no pain no gain' so i chose pain",
}

local EMBARRASS_THOUGHTS = {
	"everyone in this city can hear my knees from here",
	"day 1 of pretending i'm not exhausted",
	"i miss my metabolism like an old friend",
	"the doorframes are getting narrower, i'm sure of it",
	"i'm not slow, the floor just has more gravity for me",
	"built different (the different is lard)",
	"my card declines at the salad bar",
	"i saw a mirror today and said 'who allowed this'",
	"stairs are just walls with ambition",
	"i sweat in self defense",
	"if anyone saw that, no you didn't",
	"these clothes came in one size: yes",
}

local function SayFat(ply, text)
	if not IsValid(ply) or not text then return end
	if ply.Notify then
		pcall(ply.Notify, ply, text, 0, nil, 1, nil, Color(255, 160, 200, 255))
	else
		ply:PrintMessage(HUD_PRINTCENTER, text)
	end
end

local function PickFatThought(ply, list)
	local text = list[math.random(#list)]
	if text then SayFat(ply, text) end
end

--\\ Server: roll, stamina, trips
if SERVER then

	local function RollFat(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local karma = tonumber(ply.Karma) or tonumber(ply:GetNetVar("Karma")) or 100
		local fat = karma < cvKarma:GetFloat() and math.Rand(0, 100) < cvChance:GetFloat()

		ply.ZC_Fat = fat
		ply:SetNWBool(FAT_NW, fat)
		-- sv_stamina multiplies drain by (StaminaExhaustMul or 1); only clobber
		-- the value when fat (furry/slugcat classes manage it themselves)
		if fat then
			ply.StaminaExhaustMul = cvStamina:GetFloat()
		elseif ply.ZC_FatWas then
			ply.StaminaExhaustMul = nil
		end
		ply.ZC_FatWas = fat
		ply.ZC_FatNextThought = CurTime() + math.Rand(0.5, 1) * cvThoughtGap:GetFloat()
		ply.ZC_FatTiredThought = 0
		ply.ZC_FatTripNext = 0
		ply.ZC_FatTripBlockUntil = 0
	end

	hook.Add("PlayerSpawn", "ZC_FatRoll", function(ply)
		timer.Simple(0, function()
			if not IsValid(ply) or not ply:Alive() then return end
			RollFat(ply)
		end)
	end)

	-- admin/testing override: zc_fat 1/0
	concommand.Add("zc_fat", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsSuperAdmin() then return end
		local want = tonumber(args[1] or "")
		local fat = want ~= 0
		ply.ZC_Fat = fat
		ply:SetNWBool(FAT_NW, fat)
		ply.StaminaExhaustMul = fat and cvStamina:GetFloat() or nil
		ply.ZC_FatTripBlockUntil = 0
		ply.ZC_FatTripNext = 0
	end)

	local function ZeroHorizontal(ply)
		local vel = ply:GetVelocity()
		ply:SetVelocity(Vector(0, 0, math.min(vel.z or 0, 0)))
	end

	local function FatTrip(ply)
		if not IsValid(ply) or not ply:Alive() then return end
		if IsValid(ply.FakeRagdoll) then return end
		if ply:InVehicle() then return end
		if not hg or not hg.Fake then return end

		ZeroHorizontal(ply)
		local ok = pcall(hg.Fake, ply)
		if not ok or not IsValid(ply.FakeRagdoll) then return end

		local now = CurTime()
		ply.ZC_FatTripBlockUntil = now + math.max(1, cvTripCd:GetFloat())
		ply.ZC_FatTripToken = (ply.ZC_FatTripToken or 0) + 1
		local token = ply.ZC_FatTripToken

		local minUp = math.max(0.5, cvGetupMin:GetFloat())
		local maxUp = math.max(minUp, cvGetupMax:GetFloat())
		local delay = math.Rand(minUp, maxUp)

		PickFatThought(ply, TRIP_THOUGHTS)

		local org = ply.organism
		if org then
			org.painadd = math.min((org.painadd or 0) + 10, 200)
		end

		timer.Simple(delay, function()
			if not IsValid(ply) or not ply:Alive() then return end
			if ply.ZC_FatTripToken ~= token then return end
			if not IsValid(ply.FakeRagdoll) then return end
			if hg and hg.FakeUp then pcall(hg.FakeUp, ply) end
		end)
	end

	local nextSweep = 0
	hook.Add("Think", "ZC_FatTrips", function()
		local now = CurTime()
		if now < nextSweep then return end
		nextSweep = now + 0.15

		for _, ply in ipairs(player.GetAll()) do
			if not IsFat(ply) then continue end
			if not ply:Alive() then continue end

			-- random embarrassing thoughts while up and about
			if now >= (ply.ZC_FatNextThought or 0) then
				ply.ZC_FatNextThought = now + math.Rand(0.7, 1.3) * cvThoughtGap:GetFloat()
				if not IsValid(ply.FakeRagdoll) then
					PickFatThought(ply, EMBARRASS_THOUGHTS)
				end
			end

			-- out of breath thoughts
			local org = ply.organism
			if org and org.stamina and org.stamina[1] and org.stamina.max
				and org.stamina[1] < org.stamina.max * 0.25 and now >= (ply.ZC_FatTiredThought or 0) then
				ply.ZC_FatTiredThought = now + 18
				PickFatThought(ply, TIRED_THOUGHTS)
			end

			-- running trips
			if now < (ply.ZC_FatTripBlockUntil or 0) then continue end
			if now < (ply.ZC_FatTripNext or 0) then continue end
			ply.ZC_FatTripNext = now + math.max(0.3, cvTripGap:GetFloat())

			if IsValid(ply.FakeRagdoll) then continue end
			if ply:InVehicle() or not ply:OnGround() then continue end

			local vel = ply:GetVelocity()
			vel.z = 0
			if vel:Length() < cvTripSpeed:GetFloat() then continue end

			if math.random(100) <= cvTripChance:GetInt() then
				FatTrip(ply)
			end
		end
	end)
end

--\\ Shared: a little slower (client runs it too so prediction matches the server)
hook.Add("SetupMove", "ZC_FatSpeed", function(ply, mv, cmd)
	if not IsFat(ply) then return end
	if not ply:Alive() or IsValid(ply.FakeRagdoll) then return end
	local mul = cvSpeed:GetFloat()
	if mul >= 1 then return end
	local run = ply:GetRunSpeed()
	if run <= 0 then return end
	local limit = run * mul
	if mv:GetMaxSpeed() > limit then
		mv:SetMaxSpeed(limit)
		mv:SetMaxClientSpeed(limit)
	end
end)

--\\ Client: small & fat look, kept present on fake/death ragdolls
if CLIENT then
	-- The inflation is spread over the spine chain: every torso bone is an
	-- ancestor of the arms and the head, so bone scales compound down the
	-- hierarchy. Together the chain inflates the torso by exactly `fat`, and
	-- the counter-scale on the clavicles/neck cancels that inheritance so the
	-- arms and head stay normal-sized. Without the counter (and with several
	-- bones scaled at full strength, as this did originally) the limbs render
	-- giant - worst in first person, where the left arm is drawn straight
	-- from the player model's own bones while the right hand is re-copied
	-- from the c_arms model every frame.
	local FAT_BONES = {
		"ValveBiped.Bip01_Spine",
		"ValveBiped.Bip01_Spine1",
		"ValveBiped.Bip01_Spine2",
	}

	local FAT_COUNTER_BONES = {
		"ValveBiped.Bip01_L_Clavicle",
		"ValveBiped.Bip01_R_Clavicle",
		"ValveBiped.Bip01_Neck",
	}

	local function ApplyFatLook(ent)
		if not IsValid(ent) then return end
		ent.ZC_FatApplied = true

		local scale = cvScale:GetFloat()
		if scale < 1 and ent:GetModelScale() ~= scale then
			ent:SetModelScale(scale, 0)
		end

		-- bones the pre-fix version inflated; clean any stale scale off them
		-- so it can not compound into the limbs through the counters
		for _, boneName in ipairs({ "ValveBiped.Bip01_Pelvis", "ValveBiped.Bip01_Spine4" }) do
			local bone = ent:LookupBone(boneName)
			if bone then
				local cur = ent:GetManipulateBoneScale(bone)
				if cur.x > 0.3 and math.abs(cur.x - 1) > 0.01 then
					ent:ManipulateBoneScale(bone, vecOne)
				end
			end
		end

		local fat = cvTorso:GetFloat()

		-- only the bones this model actually has; the accumulated inflation
		-- must stay exactly `fat` for the counter below to cancel it cleanly
		local bones = {}
		for _, boneName in ipairs(FAT_BONES) do
			local bone = ent:LookupBone(boneName)
			if bone then bones[#bones + 1] = bone end
		end

		if #bones > 0 then
			local per = fat ^ (1 / #bones)
			for _, bone in ipairs(bones) do
				local cur = ent:GetManipulateBoneScale(bone)
				-- gib/amputation collapse: a nearly-collapsed bone must stay collapsed
				if cur.x > 0.3 and (math.abs(cur.x - per) > 0.01 or math.abs(cur.y - per) > 0.01) then
					ent:ManipulateBoneScale(bone, Vector(per, per, cur.z))
				end
			end

			local inv = 1 / fat
			for _, boneName in ipairs(FAT_COUNTER_BONES) do
				local bone = ent:LookupBone(boneName)
				if bone then
					local cur = ent:GetManipulateBoneScale(bone)
					if cur.x > 0.3 and (math.abs(cur.x - inv) > 0.01 or math.abs(cur.y - inv) > 0.01) then
						ent:ManipulateBoneScale(bone, Vector(inv, inv, cur.z))
					end
				end
			end
		end
	end

	local function ResetFatLook(ent)
		if not IsValid(ent) or not ent.ZC_FatApplied then return end
		ent.ZC_FatApplied = nil
		ent:SetModelScale(1, 0)
		for _, boneName in ipairs(FAT_BONES) do
			local bone = ent:LookupBone(boneName)
			if bone then ent:ManipulateBoneScale(bone, vecOne) end
		end
		for _, boneName in ipairs(FAT_COUNTER_BONES) do
			local bone = ent:LookupBone(boneName)
			if bone then ent:ManipulateBoneScale(bone, vecOne) end
		end
		for _, boneName in ipairs({ "ValveBiped.Bip01_Pelvis", "ValveBiped.Bip01_Spine4" }) do
			local bone = ent:LookupBone(boneName)
			if bone then ent:ManipulateBoneScale(bone, vecOne) end
		end
	end

	hook.Add("Think", "ZC_FatLook", function()
		for _, ply in ipairs(player.GetAll()) do
			if IsFat(ply) then
				ApplyFatLook(ply)

				-- ragdolls: torso bones only - ragdoll physics can not be scaled,
				-- a 0.85 render over full-size phys makes the body float
				local rag = ply:GetNWEntity("FakeRagdoll")
				if IsValid(rag) then ApplyFatLook(rag) end

				local dead = ply:GetNWEntity("RagdollDeath")
				if IsValid(dead) and dead ~= rag then ApplyFatLook(dead) end
			else
				ResetFatLook(ply)
			end
		end
	end)
end
