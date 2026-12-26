Go 'lua\advancedblood\client\cl_film.lua' {
Sub-F '	if n > 1 then table.sort(order, MoreUrgent) end
	local t0 = SysTime()
	local budget = C.cl.budget:GetFloat() * K.stepShare / 1000
	for i = 1, n do
		local src = order[i]
		prof.steps = prof.steps + Advance(src.film, now, K.maxSteps)
		if SysTime() - t0 > budget then break end
	end
	prof.step = prof.step + (SysTime() - t0) * 1000' '	-- (fractured: with K.share all films together may take that share of the time that passes, however
	-- many bodies bleed and however much of them is wet. What they took too much of is waited for:
	-- the blood on them then runs a little slower, the game does not.)
	local share = K.share
	if share then
		purse = min(purse + min(RealFrameTime(), 0.1) * share, 0.004)
		if purse <= 0 then return end
	end
	if n > 1 then table.sort(order, MoreUrgent) end
	local t0 = SysTime()
	local budget = share and purse or C.cl.budget:GetFloat() * K.stepShare / 1000
	for i = 1, n do
		local film = order[i].film
		prof.steps = prof.steps + Advance(film, now, share and film.na > 700 and 1 or K.maxSteps)
		if SysTime() - t0 > budget then break end
	end
	if share then purse = purse - (SysTime() - t0) end
	prof.step = prof.step + (SysTime() - t0) * 1000'
Sub-F 'local order = {}
local function MoreUrgent' 'local order, purse = {}, 0
local function MoreUrgent'
}
Go 'lua\advancedblood\client\cl_filmdraw.lua' {
Sub-F '	local rare = scale < 0.75 and FrameNumber() % (scale < 0.4 and 3 or 2) ~= 0
	D.FullLook()' '	local rare = scale < 0.75 and FrameNumber() % (scale < 0.4 and 3 or 2) ~= 0
	-- (fractured: with K.paintShare the painting takes that share of the time that passes, all
	-- bodies together; one that has only just come into view is painted all the same)
	local share = K.paintShare
	if share then
		D.purse = math.min((D.purse or 0) + math.min(RealFrameTime(), 0.1) * share, 0.004)
		if D.purse <= 0 then rare = true end
	end
	local broke = share and D.purse <= 0
	D.FullLook()'
Sub-F '					and (fill or ((not rare or s.fullLook) and since' '					and (fill or (not broke and (not rare or s.fullLook) and since'
Sub-F '	if left < K.paintTexels then
		D.stats.paints = D.stats.paints + 1' '	if share then D.purse = D.purse - (SysTime() - t0) end
	if left < K.paintTexels then
		D.stats.paints = D.stats.paints + 1'
Sub-F '	if not layeredNow then return end
	-- (phase 19, rippleNear' '	if not layeredNow or broke then return end
	-- (phase 19, rippleNear'
Sub-F '			st.ripMs = st.ripMs + (SysTime() - t0) * 1000
			break' '			st.ripMs = st.ripMs + (SysTime() - t0) * 1000
			if share then D.purse = D.purse - (SysTime() - t0) end
			break'
}
Go 'lua\homigrad\cl_max_blood.lua' {
Sub-F '	Film = { liquidTint = 0.8,' '	-- (cell: how fine the film is. share, paintShare: how much of the time that passes the running of
	-- it and the painting of it may take, all bodies together: cl_film.lua, cl_filmdraw.lua)
	Film = { cell = 0.38, share = 0.075, paintShare = 0.075, liquidTint = 0.8,'
}