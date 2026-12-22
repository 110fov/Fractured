-- Fractured: juicier, less harsh head gib sound.
--
-- The old head gib stacked three stock sounds at the same instant, all at
-- volume 2 and two of them pitched down to 75 - one loud, muddy thud. This
-- layers it instead: a skull crack, a wet squelch, a short burst a moment
-- later, then a few small splats as bits land. Every layer is randomised
-- (never the same file twice in a row) and kept at or under volume 1.
--
-- Uses the content pack's gore/skullopen*.wav and bones/bone*.mp3 when the
-- server has them, stock HL2 flesh sounds otherwise.
--
-- Also gives Gib_Input's flying head chunks a real impact sound:
-- PlayGibFleshSound asked for "flesh1-10.wav" at the sound root, which does
-- not exist anywhere, so gib impacts were silent.
--
-- cvar: hg_headgib_volume 0-2 (default 1)
-- test: headgib_sound_test  (admin / singleplayer; plays where you look)

local hg_headgib_volume = CreateConVar("hg_headgib_volume", "1", FCVAR_ARCHIVE, "Head gib sound volume multiplier", 0, 2)

local function Existing(list)
	local out = {}
	for _, s in ipairs(list) do
		if file.Exists("sound/" .. s, "GAME") then out[#out + 1] = s end
	end
	return out
end

local function Range(fmt, a, b)
	local t = {}
	for i = a, b do t[#t + 1] = string.format(fmt, i) end
	return t
end

local SETS
local function Sets()
	if SETS then return SETS end
	local crack = Existing(Range("gore/skullopen%d.wav", 1, 3))
	if #crack == 0 then crack = Existing(Range("bones/bone%d.mp3", 1, 8)) end
	if #crack == 0 then crack = Range("physics/body/body_medium_break%d.wav", 2, 4) end
	SETS = {
		crack = crack,
		wet = Range("physics/flesh/flesh_squishy_impact_hard%d.wav", 1, 4),
		burst = { "physics/flesh/flesh_bloody_break.wav", "physics/flesh/flesh_bloody_impact_hard1.wav" },
		splat = Range("physics/flesh/flesh_impact_bullet%d.wav", 1, 5),
	}
	return SETS
end

local last = {}
local function Pick(kind)
	local set = Sets()[kind]
	local n = #set
	if n == 1 then return set[1] end
	local i = math.random(n)
	if i == last[kind] then i = i % n + 1 end
	last[kind] = i
	return set[i]
end

local function Play(kind, pos, level, pmin, pmax, vol)
	sound.Play(Pick(kind), pos, level, math.random(pmin, pmax), math.min(vol * hg_headgib_volume:GetFloat(), 1))
end

local function HeadPos(ent)
	local b = ent:LookupBone("ValveBiped.Bip01_Head1")
	local p = b and ent:GetBonePosition(b)
	return p or ent:WorldSpaceCenter()
end

function hg.HeadGibSoundAt(pos)
	if hg_headgib_volume:GetFloat() <= 0 then return end
	Play("crack", pos, 82, 94, 106, 0.9)
	Play("wet", pos, 80, 88, 100, 0.85)
	timer.Simple(0.05 + math.Rand(0, 0.03), function()
		Play("burst", pos, 78, 92, 104, 0.7)
	end)
	-- small splats as bits come down
	for i = 1, math.random(2, 3) do
		timer.Simple(0.22 + i * math.Rand(0.09, 0.16), function()
			local p = pos + VectorRand() * 24
			p.z = pos.z - math.Rand(10, 40)
			Play("splat", p, 65, 115, 135, 0.3)
		end)
	end
end

function hg.HeadGibSound(rag)
	if not IsValid(rag) then return end
	hg.HeadGibSoundAt(HeadPos(rag))
end

-- a melee hit on a skull that is already cracked open (used by sv_input.lua)
function hg.WetHeadHitSound(pos)
	if hg_headgib_volume:GetFloat() <= 0 then return end
	Play("wet", pos, 78, 92, 108, 0.95)
	Play("crack", pos, 72, 100, 114, 0.45)
	if math.random(3) == 1 then Play("burst", pos, 74, 98, 110, 0.5) end
end

-- impact sound for flying head chunks (used by gib/init_sv.lua)
function hg.GibChunkSound(pos)
	Play("wet", pos, 68, 105, 125, 0.45 * math.min(hg_headgib_volume:GetFloat(), 1))
end

concommand.Add("headgib_sound_test", function(ply)
	if not IsValid(ply) then return end
	if not game.SinglePlayer() and not ply:IsAdmin() then return end
	hg.HeadGibSoundAt(ply:GetEyeTrace().HitPos + Vector(0, 0, 40))
end)
