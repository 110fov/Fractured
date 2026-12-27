
-- The engine only has room for about 256 decal textures. The old blood sets below
-- took 75 of them although every blood decal is drawn with the ZCBlood set
-- (lua/zcblood/sh_zcblood_decals.lua). Past the limit a decal shows a wrong
-- picture: arterial blood came out as bullet holes. The old names stay known,
-- on textures the ZCBlood set registers anyway, so they cost nothing.
for i = 1, 5 do
	game.AddDecal("Normal.Blood2" .. i, "zcblood/drops/drop1_" .. i)
	game.AddDecal("Arterial.Blood2" .. i, "zcblood/drops/adrop1_" .. i)
end

game.AddDecal("Normal.Blood1", "zcblood/drops/drop1_5")
game.AddDecal("Arterial.Blood1", "zcblood/drops/adrop1_5")
-- // head'n shoulders

game.AddDecal("Water.Blood", "effects/smoke_b")

if CLIENT then
    local func = function()
		for i = 1, 5 do
			for j = 1, 11 do
				local mat = Material("effects/droplets/drop"..j.."_"..i)
				
				mat:SetFloat("$decalscale", i * 0.07)
			end
		end

        /*
            "DecalModulate"
            {
            "$basetexture" "effects/droplets/drop13"

            "$decalscale" "0.02"
            "$decalscalevariation" "0.02"
            "$decal" "1" 
            "$nocull" "1"
            "$translucent" "1"


            "$vertexcolor" "1"
            "$vertexalpha" "1"
            }
        */
    end
    
    hook.Add("InitPostEntity", "decalFunc", function()
        func()
    end)

    func()
end
