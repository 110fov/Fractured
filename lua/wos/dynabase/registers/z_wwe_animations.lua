-- Z-WWE / Okada animation set for the WOS DynaBase player models.
-- The model itself lives in "meleecity fractured content" so clients can mount it.
local MODEL = "models/alagri/okd_anim.mdl"
local SOURCE_NAME = "ZCity | WWE Okada animation set"

if SERVER then
	resource.AddFile(MODEL)
end

local function RegisterWWEAnimations()
	if not wOS or not wOS.DynaBase or not WOS_DYNABASE then return end

	wOS.DynaBase:RegisterSource({
		Name = SOURCE_NAME,
		Type = WOS_DYNABASE.EXTENSION,
		Shared = MODEL,
		Male = MODEL,
		Female = MODEL,
		Zombie = MODEL,
	})
end

RegisterWWEAnimations()

hook.Add("PreLoadAnimations", "ZCity.WWE.MountAnimations", function(gender)
	if not WOS_DYNABASE then return end

	if gender == WOS_DYNABASE.SHARED
		or gender == WOS_DYNABASE.MALE
		or gender == WOS_DYNABASE.FEMALE
		or gender == WOS_DYNABASE.ZOMBIE then
		IncludeModel(MODEL)
	end
end)

hook.Add("InitLoadAnimations", "ZCity.WWE.RegisterAnimations", RegisterWWEAnimations)
