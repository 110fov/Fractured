$me='seeker'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"; . "$sp\seeker_ed.ps1"
Open-T 'gamemodes\zcity\gamemode\modes\hideandseek\sv_hideandseek.lua'
Rep '	local idx = net.ReadUInt(2)
	local lead' '	local idx = net.ReadUInt(4)
	local lead'
Rep '		ply.hnsLead = (i == 1)
' '		ply.hnsLead = (i == 1)
		ply:SetNWBool("hns_lead", i == 1)
'
Rep '		ply.hnsSeeker, ply.hnsLead, ply.hnsAnnounced, ply.hnsStyle = false, false, nil, nil
' '		ply.hnsSeeker, ply.hnsLead, ply.hnsAnnounced, ply.hnsStyle = false, false, nil, nil
		ply:SetNWBool("hns_lead", false)
'
Rep '		ply.hnsSeeker, ply.hnsLead, ply.chosenSpectEntity = false, false, nil
' '		ply.hnsSeeker, ply.hnsLead, ply.chosenSpectEntity = false, false, nil
		ply:SetNWBool("hns_lead", false)
'
Rep @'
MODE.HNSWrapped = MODE
'@.TrimEnd() @'
-- the lead seeker takes less and deals more. Only on the hook that turns damage
-- into injuries, so a hit is never counted twice
local MELEE_DMG = bit.bor(DMG_CLUB, DMG_SLASH, DMG_CRUSH)
local function LeadDamage(ent, dmg)
	if not MODE.HNSActive() or not dmg then return end
	local victim, attacker = OwnerOf(ent), OwnerOf(dmg:GetAttacker())
	if not IsValid(victim) or not victim:IsPlayer() then return end
	if victim.hnsLead then dmg:ScaleDamage(MODE.HNS_LEAD.taken) end
	if IsValid(attacker) and attacker ~= victim and attacker.hnsLead and dmg:IsDamageType(MELEE_DMG) then dmg:ScaleDamage(MODE.HNS_LEAD.dealt) end
end

MODE.HNSWrapped = MODE
'@.TrimEnd()
Rep '			return fn(ent, dmg, ...)
' '			if name == "homigrad-damage" then LeadDamage(ent, dmg) end
			return fn(ent, dmg, ...)
'
Rep @'
	st[1] = st.max or st[1]
	st.sub, st.subadd = 0, 0
'@ @'
	st[1] = st.max or st[1]
	st.sub, st.subadd = 0, 0
	-- the lead seeker shrugs off part of every new pain
	if ply.hnsLead then
		local org = ply.organism
		local now, was = org.painadd or 0, ply.hnsPainWas or 0
		if now > was then
			now = was + (now - was) * MODE.HNS_LEAD.pain
			org.painadd = now
		end
		ply.hnsPainWas = now
	end
'@
Save-T
