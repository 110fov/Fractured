-- A head that came off in one piece (entities/ent_hg_head.lua). It is one thing that rolls about,
-- with the face, the hair and whatever was worn on it (cl_heads.lua), and sometimes a few bones of
-- the neck still hang from it (sv_heads.lua). E picks it up: it is held with both hands in front of
-- the belly. The left button throws it (held longer: over the head and further), the right one puts
-- it down.

hg = hg or {}
hg.HeadWind = 0.55 -- how long it takes to draw it back as far as it goes

-- between the head bone and the middle of the skull. The bone sits on top of the neck, x is up, y is
-- to the back
local UP_, FWD = 3.2, 0.7
function hg.HeadFromBone(pos, ang)
	local up, face = ang:Forward(), ang:Right()
	return pos + up * UP_ + face * FWD, face:AngleEx(up)
end
function hg.HeadToBone(pos, ang, size)
	size = size or 1
	local face, up = ang:Forward(), ang:Up()
	return pos - up * (UP_ * size) - face * (FWD * size), up:AngleEx(face:Cross(up))
end

-- both hands are full: none of the buttons does what it does otherwise. Whatever is still held down
-- when the head is gone does nothing either until it is let go of
-- (what is taken off the command here never gets to the server, so the client says it by itself)
if SERVER then
	util.AddNetworkString("hg_head_keys")
	net.Receive("hg_head_keys", function(_, ply)
		local a, b = net.ReadBool(), net.ReadBool()
		if not IsValid(ply:GetNWEntity("hgHead")) then return end
		ply.hgHeadA, ply.hgHeadB = a, b
		if hg.HeadKeys then hg.HeadKeys(ply, a, b) end
	end)
end
local sentA, sentB = false, false

hook.Add("StartCommand", "hg_heads", function(ply, cmd)
	local has = IsValid(ply:GetNWEntity("hgHead"))
	if not has then sentA, sentB, ply.hgHeadA, ply.hgHeadB = false, false, nil, nil end
	if not has and not ply.hgHeadMute then return end
	local a, b = cmd:KeyDown(IN_ATTACK), cmd:KeyDown(IN_ATTACK2)
	if has then
		ply.hgHeadMute = true
		if CLIENT then
			if a ~= sentA or b ~= sentB then
				sentA, sentB = a, b
				net.Start("hg_head_keys")
				net.WriteBool(a)
				net.WriteBool(b)
				net.SendToServer()
			end
		elseif hg.HeadKeys then hg.HeadKeys(ply, a or ply.hgHeadA, b or ply.hgHeadB) end
	elseif not a and not b then ply.hgHeadMute = nil return end
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
	cmd:RemoveKey(IN_RELOAD)
end)

hook.Add("HG_MovementCalc_2", "hg_heads", function(mul, ply)
	if IsValid(ply:GetNWEntity("hgHead")) then mul[1] = mul[1] * 0.92 end
end)