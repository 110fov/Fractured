local CLASS = player.RegClass("terrorist")

function CLASS.Off(self)
    if CLIENT then return end
end

local masks = {
    "arctic_balaclava",
    "phoenix_balaclava",
    "bandana"
}

-- data.keepAccessories (Riot): the player keeps their own accessories, the mask
-- takes the face slot. Their own mask is kept if they already wear one.
function CLASS.On(self, data)
    if CLIENT then return end
    ApplyAppearance(self,nil,nil,nil,true)
    timer.Simple(.1,function()
        if not IsValid(self) or self.PlayerClassName ~= "terrorist" then return end
        local Appearance = self.CurAppearance or hg.Appearance.GetRandomAppearance()

        local mask = masks[math.random(#masks)]
        local kept = {}
        if data and data.keepAccessories and istable(Appearance.AAttachments) then
            for _, uid in ipairs(Appearance.AAttachments) do
                local acc = hg.Accessories and hg.Accessories[uid]
                if not acc or uid == "none" then continue end
                if table.HasValue(masks, uid) then
                    mask = uid
                elseif acc.placement ~= "face" then
                    kept[#kept + 1] = uid
                end
            end
        end

        Appearance.AAttachments = { mask, "terrorist_band" }
        table.Add(Appearance.AAttachments, kept)
        self:SetNetVar("Accessories", hg.Cloth.Worn(Appearance.AAttachments, Appearance.AColors))
        
        self.CurAppearance = Appearance
    end)
end

function CLASS.Guilt(self, victim)
    if CLIENT then return end

    if victim:GetPlayerClass() == self:GetPlayerClass() then
        return 1
    end
    
    if victim == zb.hostage then
        return 1
    end
end

hook.Add("HG_PlayerFootstep", "terrorist_footsteps", function(ply, pos, foot, sound, volume, rf)
	local chr = hg.GetCurrentCharacter(ply)
	if ply:Alive() and ply.PlayerClassName == "terrorist" then
		local ent = hg.GetCurrentCharacter(ply)

		if not (ply:IsWalking() or ply:Crouching()) and ent == ply then
			local snd = "homigrad/" .. sound
			if SoundDuration(snd) <= 0 then
				snd = sound -- missing footsteps fix
			end

			EmitSound("homigrad/player/footsteps/new/bass_0"..math.random(9)..".wav", pos, ply:EntIndex(), CHAN_AUTO, volume, 75, nil, changePitch(math.random(95,105)))
			EmitSound(snd, pos, ply:EntIndex(), CHAN_AUTO, volume, 75, nil, changePitch(math.random(95,105)))
		end
	end
end)