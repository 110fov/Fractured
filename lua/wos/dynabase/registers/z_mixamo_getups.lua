-- Mixamo getup set for the WOS DynaBase player models.
-- Merging these into the player model lets the getup animator use exactly the
-- same sequence clock/bone cache as the working WWE moves instead of the
-- standalone animation-only model.
local MODEL = "models/mixamomovementanims.mdl"
local SOURCE_NAME = "ZCity | Mixamo getup animations"

if SERVER then
	resource.AddFile(MODEL)
end

local function RegisterMixamoGetups()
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

RegisterMixamoGetups()

hook.Add("PreLoadAnimations", "ZCity.MixamoGetups.Mount", function(gender)
	if not WOS_DYNABASE then return end

	if gender == WOS_DYNABASE.SHARED
		or gender == WOS_DYNABASE.MALE
		or gender == WOS_DYNABASE.FEMALE
		or gender == WOS_DYNABASE.ZOMBIE then
		IncludeModel(MODEL)
	end
end)

hook.Add("InitLoadAnimations", "ZCity.MixamoGetups.Register", RegisterMixamoGetups)
