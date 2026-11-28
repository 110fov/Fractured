hg = hg or {}

hg.Clothing = {
    ["christmas sweater red"] = {
        name = "Red Sweater",
        material = "models/christmas_sweater/male/citizen_sheet",
        price = 500,
        bPointShop = true,
        model = "models/player/group01/male_07.mdl" -- Icon model
    },
    ["christmas sweater blue"] = {
        name = "Blue Sweater",
        material = "models/christmas_sweater/male/citizen_sheet_blue",
        price = 500,
        bPointShop = true,
        model = "models/player/group01/male_09.mdl" -- Icon model
    },
    ["christmas sweater green"] = {
        name = "Green Sweater",
        material = "models/christmas_sweater/male/citizen_sheet_green",
        price = 500,
        bPointShop = true,
        model = "models/player/group01/male_04.mdl" -- Icon model
    }
}

if SERVER then
    AddCSLuaFile()
end
