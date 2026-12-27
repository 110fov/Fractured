$me='lead'; . 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1'; Claim-File 'lua\homigrad\cl_kick_pose.lua'
$script:s=[IO.File]::ReadAllText("$g\lua\homigrad\cl_fist_pose.lua"); $script:miss=@(); $script:nl=if($s.Contains("`r`n")){"`r`n"}else{"`n"}
Put-Text @'
-- own: the same blow laid out for your own view, where a straight arm seen along its
-- length is only a sleeve: nearer, the back of the fist to you
'@.TrimEnd() @'
-- own: the same blow laid out for your own view: just as long an arm, driven straight away
-- from you out of the corner, the back of the fist up and the wrist in line behind it.
-- lunge: how far your eyes go in behind it
'@.TrimEnd()
Put-Text @'
			load = { 4.9, 6, -6.4 }, through = { 8, 4.6, -5.2 },
			out = { 10.4, 1.2, -4.2, 0.8, -0.24, 0.55, -0.06, -0.99, 0.12, 2, 14, -16 },
			past = { 11.4, 0.9, -3.9, 0.84, -0.22, 0.5, -0.05, -0.99, 0.1, 3, 14, -16 },
'@.TrimEnd() @'
			lunge = 1.5, load = { 4.4, 5.6, -6.4 }, through = { 12, 3.9, -5 },
			out = { 18.6, 1.5, -3.5, 0.98, -0.14, 0.12, -0.12, -0.97, 0.2, 0, 15, -16 },
			past = { 20.4, 1.1, -3.4, 0.98, -0.12, 0.1, -0.1, -0.98, 0.18, 1, 15, -16 },
'@.TrimEnd()
Put-Text @'
			load = { 4.4, 7, -5.4 }, through = { 8, 6.4, -4 },
			out = { 10.8, 1, -4, 0.78, -0.32, 0.54, -0.2, -0.97, 0.08, 2, 15, -14 },
			past = { 12, 0.2, -3.9, 0.82, -0.34, 0.46, -0.18, -0.98, 0.04, 3, 15, -14 },
'@.TrimEnd() @'
			lunge = 2.6, load = { 3.6, 7.2, -5.6 }, through = { 12.4, 5.4, -4.2 },
			out = { 19.4, 0.9, -3.3, 0.96, -0.24, 0.1, -0.2, -0.96, 0.18, 0, 16, -14 },
			past = { 21.4, 0.1, -3.6, 0.96, -0.24, 0.06, -0.18, -0.97, 0.14, 1, 16, -14 },
'@.TrimEnd()
Put-Text @'
			load = { 6, 7.4, -5.2 }, through = { 13, 10.5, -1.6 },
			out = { 10.4, 1.2, -2, 0.3, -0.95, 0.08, -0.28, -0.08, 0.95, 5, 22, -3 },
			past = { 8.6, -3, -2.6, -0.12, -0.98, -0.06, -0.2, 0.05, 0.97, 7, 20, -5 },
'@.TrimEnd() @'
			lunge = 1.6, load = { 5, 8.2, -5.4 }, through = { 17.5, 11.5, -2 },
			out = { 14.6, 1.2, -2.2, 0.42, -0.9, 0.06, -0.28, -0.08, 0.95, 5, 22, -4 },
			past = { 11.4, -4.6, -3, -0.05, -0.99, -0.06, -0.2, 0.05, 0.97, 7, 20, -6 },
'@.TrimEnd()
Put-Text @'
			load = { 5.6, 6.2, -2.2 }, through = { 10.5, 5.4, 3.4 },
			out = { 10.4, 1.2, -3.8, 0.8, -0.36, 0.48, -0.04, -0.99, 0.1, 2, 19, -5 },
			past = { 9.6, -0.6, -6.6, 0.78, -0.46, 0.3, 0, -0.98, 0.2, 3, 18, -9 },
'@.TrimEnd() @'
			lunge = 2.8, load = { 4.4, 7, -2.6 }, through = { 13.5, 5.6, 3.6 },
			out = { 18.6, 1.1, -3.4, 0.94, -0.26, -0.12, -0.04, -0.98, 0.16, 1, 19, -4 },
			past = { 17.4, -0.8, -7.6, 0.84, -0.36, -0.34, 0, -0.97, 0.22, 2, 18, -8 },
'@.TrimEnd()
Put-Text @'
		load = { 5.8, 8, -5 }, through = { 14.5, 12, -0.6 },
		out = { 10.8, 1.2, -1.6, 0.24, -0.97, 0.06, -0.22, -0.05, 0.97, 7, 23, -2 },
		past = { 8.2, -4.4, -2.6, -0.42, -0.9, -0.06, -0.2, 0.1, 0.97, 8, 20, -5 },
'@.TrimEnd() @'
		lunge = 2.6, load = { 5, 8.8, -5.2 }, through = { 18.5, 13.5, -1.4 },
		out = { 15, 1.2, -2, 0.34, -0.93, 0.05, -0.22, -0.05, 0.97, 7, 23, -3 },
		past = { 11, -5.6, -3.2, -0.34, -0.93, -0.06, -0.2, 0.1, 0.97, 8, 20, -6 },
'@.TrimEnd()
Put-Text "		load = { 6.4, 5, -10.2 }, through = { 12, 3.6, -11 },
		out = { 10.4, 1.2, -3.4," "		lunge = 1.8, load = { 6.4, 5, -10.2 }, through = { 14, 3.6, -11 },
		out = { 12.6, 1.2, -3.4,"
Put-Text "	st.openL, st.openR = 0, 0
" "	st.openL, st.openR = 0, 0
	st.firmL, st.firmR, st.lunge = 0, 0, st.windKind ~= 2 and -0.8 * wind or 0
"
Put-Text "elseif not s.own and met and room > set.out[1] then" "elseif met and room > set.out[1] then"
$script:s=$script:s.Replace("		st.twist = (right and 1 or -1) * (k","		st[right and `"firmR`" or `"firmL`"] = math.max(k, 0)$($script:nl)		st.lunge = (set.lunge or 0) * (k > 0 and k or k * 0.35)$($script:nl)		st.twist = (right and 1 or -1) * (k")
Put-Text "	local turn = Spring(st, `"sway`"," "	Spring(st, `"cam`", st.lunge, dt, 420, 32)
	local turn = Spring(st, `"sway`","
Put-Text "PutHand(wep, ply, side, pose, open, hard, eye, ang)" "PutHand(wep, ply, side, pose, open, hard, firm, eye, ang)"
Put-Text "open * 50 + (own and 22 or 0)) end" "open * 50 + (own and 22 * (1 - firm) or 0) - 9 * firm) end"
Put-Text "st.squeezeR, eye, ang)" "st.squeezeR, st.firmR, eye, ang)"
Put-Text "st.squeezeL, eye, ang)" "st.squeezeL, st.firmL, eye, ang)"
Put-Text "local input = {}
function F.Apply" "-- your eyes go in behind the blow a little, and come back with it (hg.KickView)
function F.View(ply, view)
	local wep = ply:GetActiveWeapon()
	local st = IsValid(wep) and wep.fistState
	if not st or not st.cam or CurTime() - (st.seen or 0) > 0.1 or IsValid(ply:GetNWEntity(`"FakeRagdoll`")) then return end
	local by = math.Clamp(st.cam, -1.5, 3.5)
	if math.abs(by) < 0.02 then return end
	local f = view.angles:Forward()
	f.z = f.z * 0.4
	view.origin = view.origin + f * by - UP * math.max(by, 0) * 0.22
end

local input = {}
function F.Apply"
"miss: $miss"; $e=[LJ]::Load($s,'fist'); "compile: $e"
if(!$miss.Count -and !$e){ [IO.File]::WriteAllText("$g\lua\homigrad\cl_fist_pose.lua",$s) }

Publish-File 'lua\homigrad\cl_fist_pose.lua'