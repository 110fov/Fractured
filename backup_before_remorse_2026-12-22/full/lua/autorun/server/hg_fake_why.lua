-- Fractured: hg_fake_why - prints what is holding a faked player's body right
-- now: which hooks block fake control / getting up, and which animation or
-- pose systems own the ragdoll. Run it the moment the body "freezes".
-- Anyone can check themselves; admins can name another player.

if not SERVER then return end

local function Blockers(event, ...)
	local out = {}
	local t = hook.GetTable()[event]
	if not t then return out end
	for name, fn in pairs(t) do
		local ok, r = pcall(fn, ...)
		if ok and r ~= nil then out[#out + 1] = tostring(name) .. "=" .. tostring(r) end
	end
	table.sort(out)
	return out
end

local function Report(ply)
	local rag = ply.FakeRagdoll
	local lines = {}
	local function add(s) lines[#lines + 1] = s end
	local now = CurTime()

	if not IsValid(rag) then
		add("not in fake")
		return lines
	end

	local c = Blockers("CanControlFake", ply, rag)
	add("control blocked by: " .. (#c > 0 and table.concat(c, ", ") or "nothing"))
	local u = Blockers("Should Fake Up", ply)
	add("getting up blocked by: " .. (#u > 0 and table.concat(u, ", ") or "nothing"))

	local own = {}
	if IsValid(rag.AnimModule) then own[#own + 1] = "animation entity " .. rag.AnimModule:GetClass() end
	if IsValid(ply.GetupAnim) then own[#own + 1] = "getup animation" end
	if ply.GetupRaising then own[#own + 1] = "getup raise phase (+use held)" end
	if ply:GetNWFloat("InGetup", 0) > now then own[#own + 1] = string.format("InGetup %.1fs", ply:GetNWFloat("InGetup", 0) - now) end
	if (ply.WWE_HoldDownUntil or 0) > now then own[#own + 1] = string.format("WWE hold %.1fs", ply.WWE_HoldDownUntil - now) end
	local E = hg and hg.Euphoria
	if E and E.Active and E.Active[rag] then
		own[#own + 1] = "euphoria pose " .. tostring(E.Active[rag].seq or "custom") .. (E.Active[rag].fadeEnd and " (fading)" or "")
	end
	if E and E.Stiffened and E.Stiffened[rag] then own[#own + 1] = "euphoria stiffened" end
	if hg.IsRagdollStumbling and hg.IsRagdollStumbling(rag) then own[#own + 1] = "stumbling" end
	if hg.IsForcedDown and hg.IsForcedDown(ply) then own[#own + 1] = "forced down" end
	add("body owned by: " .. (#own > 0 and table.concat(own, ", ") or "nothing"))

	local frozen, asleep, n = 0, 0, rag:GetPhysicsObjectCount()
	for i = 0, n - 1 do
		local p = rag:GetPhysicsObjectNum(i)
		if IsValid(p) then
			if not p:IsMotionEnabled() then frozen = frozen + 1 end
			if p:IsAsleep() then asleep = asleep + 1 end
		end
	end
	add(string.format("physics: %d/%d bones motion-disabled, %d asleep; keys: use=%s duck=%s",
		frozen, n, asleep, tostring(ply:KeyDown(IN_USE)), tostring(ply:KeyDown(IN_DUCK))))
	local st = ply.ZC_Neck
	if st then
		local function f(v) return v and string.format("%.1fs ago", now - v) or "no" end
		add(string.format("neck cut: fallen=%s stumblePending=%s fallTime=%s floorTime=%s air=%s smallCalm=%s balanceBroken=%s postureDeath=%s ready=%s",
			tostring(st.fallen), tostring(st.stumblePending), f(st.fallTime), f(st.floorTime), tostring(st.air),
			tostring(st.smallCalm), tostring(st.balanceBroken), tostring(st.postureDeath), tostring(st.ready)))
		add("neck cut: carried=" .. tostring(rag:IsPlayerHolding()) .. " rag matches=" .. tostring(st.rag == rag)
			.. " standUntil=" .. tostring(st.standUntil and string.format("%.1f", st.standUntil - now) or "no"))
	end
	local org = ply.organism
	if org then
		add(string.format("organism: canmove=%s otrub=%s stun=%s", tostring(org.canmove), tostring(org.otrub),
			tostring((ply:GetNWFloat("StunTime", 0) > now) or false)))
	end
	return lines
end

concommand.Add("hg_fake_why", function(caller, _, args)
	local target = caller
	if args[1] and (not IsValid(caller) or caller:IsAdmin()) then
		local q = string.lower(args[1])
		for _, p in player.Iterator() do
			if string.find(string.lower(p:Nick()), q, 1, true) then target = p break end
		end
	end
	if not IsValid(target) then print("[hg_fake_why] no player") return end
	for _, l in ipairs(Report(target)) do
		local s = "[hg_fake_why] " .. target:Nick() .. ": " .. l
		print(s)
		if IsValid(caller) then caller:PrintMessage(HUD_PRINTCONSOLE, s) end
	end
	if IsValid(caller) then caller:ChatPrint("[hg_fake_why] report printed to your console") end
end)
