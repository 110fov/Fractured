local CLASS = player.RegClass("wagner")

function CLASS.Off(self)
    if CLIENT then return end
end

-- Special Military Operation: RF Armed Forces side.
function CLASS.On(self)
    if CLIENT then return end

    ApplyAppearance(self, nil, nil, nil, true)
    local Appearance = self.CurAppearance or hg.Appearance.GetRandomAppearance()
    Appearance.AAttachments = ""
    Appearance.AColthes = ""

    self:SetNetVar("Accessories", "")
    self:SetPlayerColor(Color(71, 89, 0):ToVector())
    self.CurAppearance = Appearance
end

return CLASS
