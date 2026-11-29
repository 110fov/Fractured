local CLASS = player.RegClass("sc_infiltrator")

function CLASS.Off(self)
    if CLIENT then return end
end

-- Sneaky Splinter infiltrator. The class is also referenced by the CQC fists
-- and the homicide assassin HUD, so it must exist even though most of the
-- round-specific tuning lives in the game mode.
function CLASS.On(self)
    if CLIENT then return end

    ApplyAppearance(self, nil, nil, nil, true)
    local Appearance = self.CurAppearance or hg.Appearance.GetRandomAppearance()
    Appearance.AAttachments = ""
    Appearance.AColthes = ""

    self:SetNetVar("Accessories", "")
    self:SetPlayerColor(Color(190, 0, 0):ToVector())
    self.CurAppearance = Appearance
end

return CLASS
