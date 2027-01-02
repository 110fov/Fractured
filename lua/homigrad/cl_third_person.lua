-- Third person is for playing alone. cl_camera.lua creates the setting as one of the player's own:
-- on a server anybody could switch it on in the console and look round corners. Ask here, never the setting.
-- In a file of its own, because other Z-City addons bring their own cl_camera.lua: when theirs is loaded
-- instead of ours this function was gone, and every frame gave errors
local alone = game.SinglePlayer()
local setting

function hg.ThirdPerson()
	if not alone then return false end
	setting = setting or GetConVar("hg_thirdperson")
	return setting ~= nil and setting:GetBool()
end
