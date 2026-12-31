-- A head that came off in one piece (entities/ent_hg_head.lua). It is one thing that rolls about,
-- with the face, the hair and whatever was worn on it (cl_heads.lua), and sometimes a few bones of
-- the neck still hang from it (sv_heads.lua). E picks it up: it is held with both hands in front of
-- the belly. The left button throws it (held longer: over the head and further), the right one puts
-- it down.

hg = hg or {}
-- With a weapon out it hangs from the left hand instead and the weapon is held in the right one alone.
-- R puts it down either way.
-- made for both hands: it cannot be swung meanwhile and hangs at the side
function hg.HeadTwoHanded(wep)
	return IsValid(wep) and (wep.TwoHanded or wep.HeavyGeo ~= nil) and not wep.ishgweapon and true or false
end
function hg.HeadStops(ply, wep) return IsValid(ply:GetNWEntity("hgHead")) and hg.HeadTwoHanded(wep) end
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
if CLIENT then
	-- straight from the mouse: other things take the buttons out of the command before it is seen
	-- down there, and then nothing at all happened
	-- (more than one key can be bound to it, Enter and the mouse for example: any of them will do)
	local keys, looked = {}, 0
	local function Held(bind)
		if RealTime() > looked then
			looked, keys = RealTime() + 5, {}
			for code = 1, BUTTON_CODE_LAST or 171 do
				local b = input.LookupKeyBinding(code)
				b = b and string.lower(b)
				if b == "+attack" or b == "+attack2" or b == "+reload" then keys[b] = keys[b] or {} table.insert(keys[b], code) end
			end
		end
		for _, code in ipairs(keys[bind] or {}) do if input.IsButtonDown(code) then return true end end
		return false
	end
	hook.Add("Think", "hg_head_keys", function()
		local ply = LocalPlayer()
		if not IsValid(ply) or not IsValid(ply:GetNWEntity("hgHead")) then sentA, sentB = false, false return end
		local free = not vgui.CursorVisible() and not gui.IsGameUIVisible() and not ply:IsTyping()
		local side = ply:GetNWBool("hgHeadSide", false)
		local a, b = free and not side and Held("+attack"), free and (Held("+reload") or not side and Held("+attack2"))
		if a == sentA and b == sentB then return end
		sentA, sentB = a, b
		net.Start("hg_head_keys")
		net.WriteBool(a)
		net.WriteBool(b)
		net.SendToServer()
	end)
end
-- (asked for everyone on every tick: the server knows without looking through what is networked)
local function Has(ply)
	if SERVER then return ply.hgHeadEnt ~= nil and IsValid(ply.hgHeadEnt) end
	return IsValid(ply:GetNWEntity("hgHead"))
end
hook.Add("StartCommand", "hg_heads", function(ply, cmd)
	local has = Has(ply)
	if not has then ply.hgHeadA, ply.hgHeadB = nil, nil end
	if not has and not ply.hgHeadMute then return end
	local a, b = cmd:KeyDown(IN_ATTACK), cmd:KeyDown(IN_ATTACK2)
	if has and ply:GetNWBool("hgHeadSide", false) then
		-- the right hand does what it always does
		if SERVER and hg.HeadKeys then hg.HeadKeys(ply, false, cmd:KeyDown(IN_RELOAD) or ply.hgHeadB) end
		cmd:RemoveKey(IN_RELOAD)
		if hg.HeadTwoHanded(ply:GetActiveWeapon()) then cmd:RemoveKey(IN_ATTACK) cmd:RemoveKey(IN_ATTACK2) end
		return
	end
	if has then
		ply.hgHeadMute = true
		if SERVER and hg.HeadKeys then hg.HeadKeys(ply, a or ply.hgHeadA, b or cmd:KeyDown(IN_RELOAD) or ply.hgHeadB) end
	elseif not a and not b then ply.hgHeadMute = nil return end
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
	cmd:RemoveKey(IN_RELOAD)
end)

hook.Add("HG_MovementCalc_2", "hg_heads", function(mul, ply)
	if Has(ply) then mul[1] = mul[1] * 0.92 end
end)