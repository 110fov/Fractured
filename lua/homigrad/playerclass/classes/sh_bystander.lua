local CLASS = player.RegClass("bystander")

function CLASS.Off(self)
    if CLIENT then return end
end

-- Combine Invasion bystanders are ordinary citizens. They keep the random
-- Z-City appearance chosen on spawn; the class only marks their role and
-- gives them a neutral player colour.
function CLASS.On(self)
    if CLIENT then return end

    ApplyAppearance(self, nil, nil, nil, true)
    local Appearance = self.CurAppearance or hg.Appearance.GetRandomAppearance()
    Appearance.AAttachments = ""
    Appearance.AColthes = ""

    self:SetNetVar("Accessories", "")
    self:SetPlayerColor(Color(200, 200, 200):ToVector())
    self.CurAppearance = Appearance
end

return CLASS
