$me='body'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"; . "$sp\body_tools.ps1"
$f="lua\weapons\weapon_fiberwire.lua"
$t=[IO.File]::ReadAllText("$g\$f").Replace("`r`n","`n")
$a=$t.IndexOf("        local shakeMag = 0.015`n"); $b=$t.IndexOf("        local shake = Vector(math.Rand(-shakeMag, shakeMag)")
$old=$t.Substring($a,$b-$a)
$new=@'
        local cut = self:GetNW2Float("hgSaw", 0)
        local shakeMag = 0.015 + 0.03 * cut
        if SERVER and self:SawThink() then return end

'@
$new=$new.Replace("`r","")+"`n"
$saw=@'
-- Slitting the neck: every press of E is one stroke of the wire, from one side to the
-- other. hgSaw (0..1) is how far through it is, hgSawN counts the strokes for the clients.
local STROKES = 12       -- presses until it is through
local STROKE_TIME = 0.24 -- the arms are not faster than that

if SERVER then
    for i = 1, 4 do resource.AddFile("sound/miaushow/manhunt/mh_hacksaw" .. i .. ".mp3") end

    local function NeckOf(rag)
        local b = rag:LookupBone("ValveBiped.Bip01_Neck1") or rag:LookupBone("ValveBiped.Bip01_Head1")
        local pos = b and rag:GetBonePosition(b)
        return pos or rag:WorldSpaceCenter()
    end

    local function Slit(self, rag, victim)
        local owner = self:GetOwner()
        local pos = NeckOf(rag)
        local dmg = DamageInfo()
        dmg:SetDamage(10)
        dmg:SetDamageType(DMG_SLASH)
        dmg:SetAttacker(owner)
        dmg:SetInflictor(self)
        dmg:SetDamagePosition(pos)
        sound.Play("weapons/blades/slash.mp3", pos, 78, math.random(95, 105), 0.9)
        if hg.BloodMist then hg.BloodMist(victim or rag, pos, owner:GetAimVector(), 14, true, 1) end
        owner:ViewPunch(Angle(-3, math.Rand(-2, 2), math.Rand(-3, 3)))
        if victim and victim:Alive() then
            -- Deliberate cut: force the carotid even though melee cannot open it
            -- through the normal organ gate.
            if victim.organism and hg.organism and hg.organism.ForceCarotid then
                hg.organism.ForceCarotid(victim.organism, 16, dmg, owner:GetAimVector(), pos)
            end
            WriteFiberwireKarma(self, rag, HITGROUP_NECK, zb and zb.MaximumHarm or 16, dmg)
        end
        StopStrangle(self)
        if victim and victim:Alive() and ZC_NeckSlash then ZC_NeckSlash(victim, "weapon_fiberwire", false, 0.55) end
    end

    local function Stroke(self, rag, victim, now)
        local owner = self:GetOwner()
        self._fw_saw_at, self._fw_saw_want = now, nil
        local n = (self:GetNW2Int("hgSawN", 0) + 1) % 1024
        self:SetNW2Int("hgSawN", n)
        -- worn out, the strokes get shorter
        local stam = owner.organism and owner.organism.stamina
        local power = 1
        if stam and stam[1] then
            power = math.Clamp(0.55 + stam[1] / 120, 0.55, 1)
            stam[1] = math.max(stam[1] - 1.5, 0)
        end
        local cut = math.min(self:GetNW2Float("hgSaw", 0) + power / STROKES, 1)
        if cut > 0.999 then cut = 1 end
        self:SetNW2Float("hgSaw", cut)

        local pos, aim = NeckOf(rag), owner:GetAimVector()
        local s = n % 2 == 0 and 1 or -1
        local side = owner:GetRight() * s
        rag:EmitSound("miaushow/manhunt/mh_hacksaw" .. math.random(4) .. ".mp3", 62, math.random(94, 108), 0.3 + 0.3 * cut)
        if cut > 0.2 then
            rag:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", 58, math.random(110, 130), 0.12 + 0.3 * cut, CHAN_BODY)
            -- blood: a few drops first, more the deeper it gets
            local ed = EffectData()
            ed:SetOrigin(pos + aim * 3 + side * 2)
            ed:SetNormal((side + aim * 0.5):GetNormalized())
            ed:SetEntity(rag)
            util.Effect("BloodImpact", ed, true, true)
            if hg.BloodMist and cut > 0.45 then hg.BloodMist(victim or rag, pos, side + aim * 0.6, 2 + math.floor(6 * cut), true, 0) end
            if cut > 0.35 then util.Decal("Blood", pos, pos + side * 40 - Vector(0, 0, 70), { rag, owner }) end
        end
        owner:ViewPunch(Angle(0.35, s * -0.9, s * 0.8))

        -- the head is dragged along with the wire
        local b = rag:LookupBone("ValveBiped.Bip01_Head1")
        local pb = b and rag:TranslateBoneToPhysBone(b) or -1
        local phys = pb >= 0 and rag:GetPhysicsObjectNum(pb)
        if IsValid(phys) then
            phys:AddVelocity(side * 55)
            phys:AddAngleVelocity(VectorRand() * 60)
        end
        local org = victim and victim:Alive() and victim.organism
        if org then
            org.painadd = (org.painadd or 0) + 3.5
            if not org.otrub then
                victim:ViewPunch(Angle(math.Rand(-2, 1), s * 2.4, math.Rand(-2, 2)))
                victim:Notify("It's cutting into my throat..", 6, "fiberwire_saw", 0, nil, Color(200, 40, 40))
            end
        end
        if cut >= 1 then self._fw_saw_done = now + STROKE_TIME * 0.7 end
    end

    -- true: it is over, nothing left to hold
    function SWEP:SawThink()
        local owner, rag, now = self:GetOwner(), self.StrangleRag, CurTime()
        if not IsValid(owner) or not IsValid(rag) or not rag:IsRagdoll() then return end
        local victim = GetFiberwireVictimPlayer(rag)
        if self._fw_saw_done then
            if now < self._fw_saw_done then return end
            self._fw_saw_done = nil
            Slit(self, rag, victim)
            return true
        end
        local use = owner:KeyDown(IN_USE)
        local pressed = use and not self._fw_use
        self._fw_use = use
        if IsValid(owner.FakeRagdoll) or (self._fw_lock_until or 0) > now then return end
        -- a press a little early is not lost, it follows on
        if pressed then self._fw_saw_want = now + 0.3 end
        local last = self._fw_saw_at or 0
        if self._fw_saw_want and now <= self._fw_saw_want and now - last >= STROKE_TIME then
            Stroke(self, rag, victim, now)
        elseif now - last > 1.6 and now > (self._fw_saw_fade or 0) and self:GetNW2Float("hgSaw", 0) > 0 then
            -- left alone, it slips out of the groove little by little
            self._fw_saw_fade = now + 0.5
            self:SetNW2Float("hgSaw", math.max(self:GetNW2Float("hgSaw", 0) - 0.02, 0))
        end
    end
end

if CLIENT then
    -- The stroke itself: hands and wire run across from one side to the other on a
    -- spring, so quick presses flow into each other. (Called for everybody whose wire
    -- is drawn; the hands are placed from this model.)
    function SWEP:HitStopPose(pos, ang)
        pos, ang = self.BaseClass.HitStopPose(self, pos, ang)
        if not self:GetStrangling() then self.hgSawPose = nil return pos, ang end
        local now = CurTime()
        local s = self.hgSawPose
        if not s then
            s = { x = 0, v = 0, w = 0, n = self:GetNW2Int("hgSawN", 0), at = 0, t = now }
            self.hgSawPose = s
        end
        local n = self:GetNW2Int("hgSawN", 0)
        if n ~= s.n then s.n, s.at = n, now end
        local dt = math.Clamp(now - s.t, 0, 0.1)
        s.t = now
        local busy = now - s.at < 0.7
        local to = busy and (n % 2 == 0 and 1 or -1) or 0
        local stiff, damp = busy and 330 or 70, busy and 27 or 14
        s.w = Lerp(1 - math.exp(-dt * 8), s.w, busy and 1 or 0)
        while dt > 0 do
            local h = math.min(dt, 0.01)
            s.v = s.v + ((to - s.x) * stiff - s.v * damp) * h
            s.x = s.x + s.v * h
            dt = dt - h
        end
        if s.w < 0.002 and math.abs(s.x) < 0.002 then return pos, ang end
        local cut = self:GetNW2Float("hgSaw", 0)
        -- across, pulled in hard, one end dipping: the arc the forearms make
        pos = pos + ang:Right() * (s.x * 3.1) - ang:Forward() * (1.1 * s.w + 0.7 * math.abs(s.x))
            + ang:Up() * (math.sin(now * 61) * 0.05 * s.w - 0.9 * s.w * cut)
        ang = Angle(ang)
        ang:RotateAroundAxis(ang:Up(), s.x * -7)
        ang:RotateAroundAxis(ang:Forward(), s.x * 9)
        return pos, ang
    end
end

-- Public release hook for the choke minigame
'@
$hudOld=@'
            local x = ScrW() / 2
            local y = ScrH() / 2

            local xrand, yrand = math.random(-1, 1), math.random(-1, 1)
            draw.SimpleText("Hold E to cut the neck", "HomigradFontMedium", x + 2 + xrand, y + 26 + yrand, color_black, TEXT_ALIGN_CENTER)
            draw.SimpleText("Hold E to cut the neck", "HomigradFontMedium", x + xrand, y + 25 + yrand, Color(226, 74, 62), TEXT_ALIGN_CENTER)
'@
$hud=@'
            local s = ScrH() / 1080
            local x, y = ScrW() / 2, ScrH() * 0.62
            local cut = self:GetNW2Float("hgSaw", 0)
            local n = self:GetNW2Int("hgSawN", 0)
            if n ~= self.hgSawSeen then self.hgSawKick, self.hgSawSeen = self.hgSawSeen and 1 or 0, n end
            local ft = FrameTime()
            self.hgSawKick = math.Approach(self.hgSawKick or 0, 0, ft * 5)
            self.hgSawShown = Lerp(1 - math.exp(-ft * 12), self.hgSawShown or 0, cut)
            local kick, shown = self.hgSawKick, self.hgSawShown

            -- the wire itself, running red from the middle outwards
            local half = 118 * s
            local wx, wy = x + (n % 2 == 0 and 1 or -1) * kick * 16 * s, y + 30 * s
            surface.SetDrawColor(0, 0, 0, 150)
            surface.DrawRect(wx - half, wy, half * 2, math.max(3 * s, 2))
            surface.SetDrawColor(215, 212, 204, 120)
            surface.DrawRect(wx - half, wy, half * 2, math.max(1.5 * s, 1))
            local red = half * shown
            surface.SetDrawColor(206, 40, 34, 240)
            surface.DrawRect(wx - red, wy - s, red * 2, math.max((2 + 2 * shown) * s, 2))
            surface.SetDrawColor(215, 212, 204, 200)
            surface.DrawRect(wx - half - 3 * s, wy - 6 * s, 3 * s, 14 * s)
            surface.DrawRect(wx + half, wy - 6 * s, 3 * s, 14 * s)

            local text = (input.LookupBinding("+use") or "e"):upper() .. " to slit the neck"
            local jx, jy = kick * math.Rand(-2, 2) * s, kick * 3 * s
            draw.SimpleText(text, "FracChokeLine", x + jx + 1, y + jy + 1, Color(0, 0, 0, 190), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(text, "FracChokeLine", x + jx, y + jy, Color(Lerp(shown, 240, 226), Lerp(shown, 236, 74), Lerp(shown, 226, 62)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
'@
$useOld=@'
        local owner = self:GetOwner()
        if IsValid(owner) and owner:KeyDown(IN_USE) then
            if not self.SlittingArteryTime then
                self.SlittingArteryTime = CurTime()
            end
            return
        end

        if SERVER then StopStrangle(self) end
'@
function Real-Old($a,$b){ $i=$t.IndexOf($a); $j=$t.IndexOf($b,$i)+$b.Length; $t.Substring($i,$j-$i) }
$useOld=Real-Old "        local owner = self:GetOwner()`n        if IsValid(owner) and owner:KeyDown(IN_USE) then" "        if SERVER then StopStrangle(self) end"
$hudOld=Real-Old "            local x = ScrW() / 2`n            local y = ScrH() / 2" "Color(226, 74, 62), TEXT_ALIGN_CENTER)"
$hud=$hud.TrimEnd()
Swap-Text $f @(,@($old,$new)
,@('When strangling, press LMB to stop strangling."','When strangling, press E again and again to saw through the neck, LMB to stop strangling."')
,@($useOld,'        if SERVER then StopStrangle(self) end')
,@("    self.SlittingArteryTime = nil`n    self.ArterySlitDone = nil`n","    self:SetNW2Float(`"hgSaw`", 0)`n    self._fw_saw_done = nil`n")
,@("    self:SetStrangling(true)`n    self.StrangleRag = rag`n","    self:SetStrangling(true)`n    self.StrangleRag = rag`n    self:SetNW2Float(`"hgSaw`", 0)`n    self._fw_use, self._fw_saw_at, self._fw_saw_want, self._fw_saw_done = true, nil, nil, nil`n")
,@('-- Public release hook for the choke minigame',$saw)
,@($hudOld,$hud))
Publish-File $f
Select-String -Path "$g\$f" -Pattern 'SlittingArtery|ArterySlit'
Note "5 fiber wire sawing (weapon_fiberwire.lua, 12 presses of E): published, live test pending"

