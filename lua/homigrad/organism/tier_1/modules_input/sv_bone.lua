--local Organism = hg.organism
if SERVER then
    util.AddNetworkString("headtrauma_flash")
end
local function isCrush(dmgInfo)
	return (not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_BLAST)) or dmgInfo:GetInflictor().RubberBullets
end

-- new-style thought messages (hg_newthoughts): the client's CreateThought checks
-- the convar itself, so sendThought is always called and the old Notify calls
-- only show when new thoughts are disabled.
local limbName = {
	rleg = "right leg",
	lleg = "left leg",
	rarm = "right arm",
	larm = "left arm",
}

local function sendThought(org, msg, key, delay, clr)
	if not (org.isPly and IsValid(org.owner) and org.owner.Thought) then return end

	-- Injury lines were stacking faster than they could be read when a body
	-- took several hits. One injury thought per several seconds is enough;
	-- unique one-off lines (legshot, death, etc.) use their own paths.
	local ply = org.owner
	if (ply.hgInjuryThoughtNext or 0) > CurTime() then return end
	ply.hgInjuryThoughtNext = CurTime() + math.random(20, 32)

	ply:Thought(msg, delay or 1, key, 0, clr)
end

local function hasNewThoughts(org)
	return org.isPly and IsValid(org.owner) and org.owner:GetInfoNum("hg_newthoughts", 1) > 0
end

local halfValue2 = util.halfValue2
local function damageBone(org, bone, dmg, dmgInfo, key, boneindex, dir, hit, ricochet, nodmgchange)
	local crush = isCrush(dmgInfo)
	
	if dmgInfo:IsDamageType(DMG_SLASH) and dmg > 1.5 then
		//crush = false
	end
	
    dmg = dmg * (dmgInfo:GetInflictor().BreakBoneMul or 1)
    local recvMul = (org.breakmul or 1)
    dmg = dmg * recvMul
	
	if crush then
		crush = halfValue2(1 - org[key], 1, 0.5)
		dmg = dmg / math.max(10 * crush * (bone or 1), 1)
		if dmgInfo:GetInflictor().RubberBullets then dmg = dmg * dmgInfo:GetInflictor().Penetration end
	end

	local val = org[key]
	org[key] = math.min(org[key] + dmg, 1)
	local scale = 1 - (org[key] - val)
	
	if !nodmgchange then dmgInfo:ScaleDamage(1 - (crush and 1 * crush * math.max((1 - org[key]) ^ 0.1, 0.5) or (1 - org[key]) * (bone))) end

	return (crush and 1 * crush * math.max((1 - org[key]) ^ 0.1, 0.5) or (1 - org[key]) * (bone)), VectorRand(-0.2,0.2) / math.Clamp(dmg,0.4,0.8)
end

local huyasd = {
	["spine1"] = "I don't feel anything below my hips.",
	["spine2"] = "I cant't feel or move anything below my torso.",
	["spine3"] = "I can't move at all. I can barely even breathe.",
	["skull"] = "My head is aching.",
}

local broke_arm = {
	"AAAAH—OH GOD, IT'S BROKEN! MY ARM! IT'S BROKEN!",
	"FUCK—MY FUCKING ARM IS BROKEN!",
	"NONONO MY ARM IS BENT ALL WRONG!",
	"IT'S.. MY ARM.. SNAPPED—I HEARD IT SNAP!",
	"MY ARM IS NOT SUPPOSED TO BEND IN HALF!",
	"FUCK FUCK FUUUCCKKK... MY ARM.. ITS BROKEN.. ITS BROKEENN!",
	"THE BONE'S STICKING OUT—OH FUCK, I CAN SEE THE BONE!",
	"MY ELBOW'S BACKWARDS—IT'S FUCKING BACKWARDS!",
	"SHIT SHIT SHIT—THE ARM'S DANGLING LIKE A DEAD FISH!",
	"I CAN FEEL THE BONE FRAGMENTS GRINDING TOGETHER!",
	"JESUS CHRIST—MY WRIST IS COMPLETELY SHATTERED!",
	"THE WHOLE FOREARM'S TWISTED—IT'S ALL WRONG!",
	"FUCK ME—I CAN'T MOVE MY FINGERS AT ALL!",
	"THE BONE SNAPPED LIKE A FUCKING TWIG!",
	"MY ARM'S HANGING BY SKIN—JUST SKIN AND MUSCLE!",
	"OH GOD THE PAIN—IT'S SHOOTING UP TO MY SHOULDER!",
	"I HEARD THREE SNAPS—THREE FUCKING SNAPS!",
	"THE RADIUS AND ULNA—BOTH BONES ARE FUCKED!",
	"MY ARM LOOKS LIKE A BROKEN BRANCH!",
	"FUCK—THE BONE'S POKING THROUGH THE SKIN!",
	"IT'S BENT AT A NINETY DEGREE ANGLE—ARMS DON'T DO THAT!",
	"THE WHOLE THING'S JUST—FLOPPING AROUND!",
	"I CAN SEE WHITE BONE THROUGH THE BLOOD!",
	"MY ARM'S MAKING A CRUNCHING SOUND WHEN I MOVE!",
	"THE BREAK'S SO BAD—IT'S IN MULTIPLE PIECES!",
	"FUCK FUCK FUCK—MY ARM'S COMPLETELY USELESS NOW!",
	"THE BONE'S SPLIT RIGHT DOWN THE MIDDLE!",
	"I CAN'T FEEL ANYTHING BELOW THE BREAK!",
}

local dislocated_arm = {
	"MY ARM—GOD, IT'S POPPED OUT OF THE SOCKET!",
	"FUCK—THE SHOULDER'S JUST—HANGING LOOSE!",
	"MY ARM..! IT'S DISLOCATED! I CAN SEE THE BULGE WHERE IT'S WRONG!",
	"THE ARM'S JUST—DEAD WEIGHT—IT'S NOT ATTACHED RIGHT!",
	"SHIT! I CAN FEEL THE BONE OUT OF PLACE!",
	"NO WAIT... ITS WRONG.. MY ARM.. ITS REALLY WRONG!",
	"HOW.. FUCK... MY ARM.. IT POPPED.. I HEARD IT POP!",
	"THE SHOULDER'S SITTING TOO LOW—IT'S ALL WRONG!",
	"FUCK—MY ARM'S HANGING LIKE A BROKEN PUPPET!",
	"I CAN'T LIFT IT—THE JOINT'S COMPLETELY OUT!",
	"THE BALL'S NOT IN THE SOCKET—I CAN FEEL IT!",
	"MY ARM'S JUST SWINGING FREELY—IT'S NOT CONNECTED!",
	"SHIT—THE SHOULDER BLADE'S STICKING OUT WEIRD!",
	"I CAN'T MOVE MY ARM AT ALL—IT'S JUST HANGING THERE!",
	"THE JOINT'S COMPLETELY FUCKED—TOTALLY DISPLACED!",
	"MY ARM FEELS LIKE IT'S GONNA FALL OFF!",
	"THE SHOULDER'S ROLLED FORWARD—IT'S ALL TWISTED!",
	"FUCK—I CAN SEE THE DISLOCATION UNDER THE SKIN!",
	"MY ARM'S NUMB—THE NERVES ARE ALL PINCHED!",
	"THE SOCKET'S EMPTY—I CAN FEEL THE HOLLOW SPACE!",
	"IT'S LIKE MY ARM'S ATTACHED BY STRING!",
	"THE WHOLE SHOULDER'S DROPPED DOWN—IT'S DEFORMED!",
	"I CAN'T ROTATE MY ARM—THE JOINT'S LOCKED UP!",
	"THE BONE'S SITTING OUTSIDE THE SOCKET!",
	"MY ARM'S COMPLETELY LIMP—NO CONTROL AT ALL!",
	"THE SHOULDER'S BULGING OUT—IT LOOKS GROTESQUE!",
	"FUCK—THE ARM'S HANGING AT A WEIRD ANGLE!",
	"I CAN FEEL THE BONE HEAD FLOATING LOOSE!",
}

local broke_leg = {
	"MY LEG—FUCK, IT'S BROKEN—I HEARD THE SNAP!",
	"FUCK! THE SHIN'S SNAPPED CLEAN THROUGH!",
	"THE KNEE'S WRONG—THE WHOLE LEG'S TWISTED WRONG!",
	"MY LEG..! IT'S JUST—HANGING BY MUSCLE AND SKIN!",
	"THE PAIN'S SHOOTING UP TO MY HIP—FUCK, IT'S BAD!",
	"I CAN'T MOVE MY FOOT—THE ANKLE'S BROKEN TOO!",
	"THE PIECES.. I FEEL THEM MOVING.. IN MY LEG!",
	"THE FEMUR'S SNAPPED—THE BIGGEST BONE IN MY BODY!",
	"MY LEG'S BENT SIDEWAYS—LEGS DON'T BEND THAT WAY!",
	"FUCK—THE BONE'S STICKING OUT OF MY THIGH!",
	"THE TIBIA AND FIBULA—BOTH BONES ARE FUCKED!",
	"MY LEG LOOKS LIKE A BROKEN STICK!",
	"I CAN SEE THE BONE THROUGH THE BLOOD AND MUSCLE!",
	"THE WHOLE LEG'S JUST—FLOPPING AROUND USELESSLY!",
	"SHIT—MY FOOT'S POINTING THE WRONG DIRECTION!",
	"THE BREAK'S SO BAD—IT'S IN THREE PIECES!",
	"MY LEG'S MAKING HORRIBLE GRINDING SOUNDS!",
	"FUCK FUCK FUCK—I'LL NEVER WALK AGAIN!",
	"THE BONE FRAGMENTS ARE CUTTING UP MY MUSCLE!",
	"MY LEG'S COMPLETELY SHATTERED—LIKE GLASS!",
	"I CAN'T FEEL MY TOES—THE NERVES ARE SEVERED!",
	"THE LEG'S TWISTED LIKE A PRETZEL!",
	"JESUS CHRIST—THE BONE'S POKING THROUGH MY SKIN!",
	"MY LEG'S HANGING BY TENDONS AND SKIN!",
	"THE BREAK'S SO CLEAN—I CAN SEE THE MARROW!",
	"FUCK—MY LEG'S BENT AT THREE DIFFERENT ANGLES!",
	"THE WHOLE THING'S JUST—DEAD WEIGHT NOW!",
	"I HEARD THE BONE CRACK LIKE A GUNSHOT!",
}

local dislocated_leg = {
	"MY LEG—FUCK, IT'S DISLOCATED AT THE KNEE!",
	"I CAN SEE THE KNEECAP IN THE WRONG PLACE!",
	"AGHH—THE HIP'S POPPED OUT—IT'S STUCK OUTWARD!",
	"IT'S BENT BACKWARD—THE KNEE SHOULDN'T BEND THIS WAY!",
	"FUCK! THE HIP'S DISLOCATED!",
	"THE ANKLE'S TWISTED—BUT THE KNEE'S THE REAL PROBLEM!",
	"NO- MY LEG. ITS NOT RIGHT..!",
	"THE KNEECAP'S SITTING ON THE SIDE OF MY LEG!",
	"FUCK—MY HIP'S COMPLETELY OUT OF THE SOCKET!",
	"THE LEG'S HANGING AT A GROTESQUE ANGLE!",
	"I CAN'T PUT ANY WEIGHT ON IT—IT'S JUST LOOSE!",
	"THE JOINT'S COMPLETELY FUCKED—TOTALLY DISPLACED!",
	"MY LEG FEELS LIKE IT'S GONNA FALL OFF!",
	"THE HIP BONE'S SITTING OUTSIDE THE SOCKET!",
	"SHIT—THE KNEE'S LOCKED IN THE WRONG POSITION!",
	"I CAN FEEL THE BONE HEAD FLOATING LOOSE!",
	"THE LEG'S TWISTED LIKE A BROKEN DOLL!",
	"FUCK—THE ANKLE'S ROLLED COMPLETELY SIDEWAYS!",
	"MY LEG'S NUMB—THE NERVES ARE ALL PINCHED!",
	"THE JOINT'S POPPED OUT—I CAN SEE THE BULGE!",
	"IT'S LIKE MY LEG'S ATTACHED BY RUBBER BANDS!",
	"THE WHOLE LEG'S JUST—SWINGING FREELY!",
	"I CAN'T CONTROL MY LEG—IT'S JUST DEAD WEIGHT!",
	"THE HIP'S ROLLED BACKWARD—IT'S ALL TWISTED!",
	"FUCK—THE LEG'S HANGING LIKE A BROKEN BRANCH!",
	"THE SOCKET'S EMPTY—I CAN FEEL THE HOLLOW SPACE!",
	"MY LEG'S COMPLETELY LIMP—NO CONTROL AT ALL!",
	"THE DISLOCATION'S SO BAD—IT LOOKS DEFORMED!",
}

-- Limb bone mapping for visual floppy effects
local limbBoneSegments = {
	-- Left arm segments (3 segments)
	larm = {
		{"ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_Spine2"}, -- upper arm to spine
		{"ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_UpperArm"}, -- forearm to upper arm
		{"ValveBiped.Bip01_L_Hand", "ValveBiped.Bip01_L_Forearm"} -- hand to forearm
	},
	-- Right arm segments (3 segments)
	rarm = {
		{"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_Spine2"}, -- upper arm to spine
		{"ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_UpperArm"}, -- forearm to upper arm
		{"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_R_Forearm"} -- hand to forearm
	},
	-- Left leg segments (3 segments)
	lleg = {
		{"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_Pelvis"}, -- thigh to pelvis
		{"ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Thigh"}, -- calf to thigh
		{"ValveBiped.Bip01_L_Foot", "ValveBiped.Bip01_L_Calf"} -- foot to calf
	},
	-- Right leg segments (3 segments)
rleg = {
	{"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_Pelvis"}, -- thigh to pelvis
	{"ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Thigh"}, -- calf to thigh
	{"ValveBiped.Bip01_R_Foot", "ValveBiped.Bip01_R_Calf"} -- foot to calf
}
}

-- Bone Buster angle limits for ragdoll constraints
local bb_constraints_limit = {
    ["ValveBiped.Bip01_Pelvis"] = {
        [0] = { [0] = "90",  [1] = "-90" },
        [1] = { [0] = "90",  [1] = "-90" },
        [2] = { [0] = "90",  [1] = "-90" },
    },
    ["ValveBiped.Bip01_R_UpperArm"] = {
        [0] = { [0] = "100", [1] = "-100" },
        [1] = { [0] = "50",  [1] = "-50" },
        [2] = { [0] = "30",  [1] = "-30" },
    },
    ["ValveBiped.Bip01_L_UpperArm"] = {
        [0] = { [0] = "100", [1] = "-100" },
        [1] = { [0] = "50",  [1] = "-50" },
        [2] = { [0] = "30",  [1] = "-30" },
    },
    ["ValveBiped.Bip01_L_Forearm"] = {
        [0] = { [0] = "90",  [1] = "-135" },
        [1] = { [0] = "45",  [1] = "-45" },
        [2] = { [0] = "90",  [1] = "-90" },
    },
    ["ValveBiped.Bip01_R_Forearm"] = {
        [0] = { [0] = "90",  [1] = "-135" },
        [1] = { [0] = "45",  [1] = "-45" },
        [2] = { [0] = "90",  [1] = "-90" },
    },
    ["ValveBiped.Bip01_L_Hand"] = {
        [0] = { [0] = "90",  [1] = "-90" },
        [1] = { [0] = "90",  [1] = "-90" },
        [2] = { [0] = "90",  [1] = "-90" },
    },
    ["ValveBiped.Bip01_R_Hand"] = {
        [0] = { [0] = "90",  [1] = "-90" },
        [1] = { [0] = "90",  [1] = "-90" },
        [2] = { [0] = "90",  [1] = "-90" },
    },
    ["ValveBiped.Bip01_R_Thigh"] = {
        [0] = { [0] = "100", [1] = "-60" },
        [1] = { [0] = "10",  [1] = "-60" },
        [2] = { [0] = "45",  [1] = "-5" },
    },
    ["ValveBiped.Bip01_R_Calf"] = {
        [0] = { [0] = "60",  [1] = "-135" },
        [1] = { [0] = "20",  [1] = "-45" },
        [2] = { [0] = "45",  [1] = "-5" },
    },
    ["ValveBiped.Bip01_L_Thigh"] = {
        [0] = { [0] = "100", [1] = "-60" },
        [1] = { [0] = "60",  [1] = "-10" },
        [2] = { [0] = "5",   [1] = "-45" },
    },
    ["ValveBiped.Bip01_L_Calf"] = {
        [0] = { [0] = "60",  [1] = "-135" },
        [1] = { [0] = "45",  [1] = "-20" },
        [2] = { [0] = "5",   [1] = "-45" },
    },
    ["ValveBiped.Bip01_L_Foot"] = {
        [0] = { [0] = "45",  [1] = "-45" },
        [1] = { [0] = "45",  [1] = "-45" },
        [2] = { [0] = "45",  [1] = "-45" },
    },
    ["ValveBiped.Bip01_R_Foot"] = {
        [0] = { [0] = "45",  [1] = "-45" },
        [1] = { [0] = "45",  [1] = "-45" },
        [2] = { [0] = "45",  [1] = "-45" },
    },
    -- Spine joints (use Bone Buster constraints instead of old ballsocket)
    ["ValveBiped.Bip01_Spine"] = {
        [0] = { [0] = "45",  [1] = "-45" },
        [1] = { [0] = "35",  [1] = "-35" },
        [2] = { [0] = "25",  [1] = "-25" },
    },
    ["ValveBiped.Bip01_Spine2"] = {
        [0] = { [0] = "40",  [1] = "-40" },
        [1] = { [0] = "30",  [1] = "-30" },
        [2] = { [0] = "20",  [1] = "-20" },
    },
}

local matrix_cache = {}

local function getBoneMatrix(rag, boneID)
    local model = rag:GetModel()
    if not matrix_cache[model] then
        local _, tab = util.GetModelMeshes(model)
        if not tab then return end

        matrix_cache[model] = {}
        for i = 0, rag:GetPhysicsObjectCount() - 1 do
            local id = rag:TranslatePhysBoneToBone(i)
            if tab[id] and tab[id].matrix then
                local mat = tab[id].matrix:GetInverse()
                matrix_cache[model][id] = mat
            end
        end
    end
    return matrix_cache[model] and matrix_cache[model][boneID]
end

-- Function to create floppy limb constraint (less floppy than neck)
local function createFloppyLimbConstraint(rag, bone1Name, bone2Name, limbType)
	if not IsValid(rag) or not rag:IsRagdoll() then 
        return false 
    end
	
	local bone1 = rag:LookupBone(bone1Name)
	local bone2 = rag:LookupBone(bone2Name)
	if not bone1 or not bone2 then 
        return false 
    end

    local matrix = getBoneMatrix(rag, bone1)
    local matrix_par = getBoneMatrix(rag, bone2)
    if not matrix or not matrix_par then
        return false
    end

	local phys1 = rag:TranslateBoneToPhysBone(bone1)
	local phys2 = rag:TranslateBoneToPhysBone(bone2)
	if not phys1 or not phys2 or phys1 < 0 or phys2 < 0 then 
        return false 
    end

	local pBone1 = rag:GetPhysicsObjectNum(phys1)
	local pBone2 = rag:GetPhysicsObjectNum(phys2)
	if not (IsValid(pBone1) and IsValid(pBone2)) then 
        return false 
    end

	-- Check for limits before removing existing constraint to prevent detachment
	local limits = bb_constraints_limit[bone1Name]
	if not limits then 
        return false 
    end

    -- Helper to remove any conflicting constraints (like stiffness hinges) between these bones
    if rag.Constraints then
        for k, v in pairs(rag.Constraints) do
            if (v.Bone1 == phys1 and v.Bone2 == phys2) or (v.Bone1 == phys2 and v.Bone2 == phys1) then
                if IsValid(v.Constraint) then v.Constraint:Remove() end
                rag.Constraints[k] = nil
            end
        end
    end

	-- Remove existing rigid constraint
	pcall(function() rag:RemoveInternalConstraint(phys1) end)

    -- Save current state
    local pos_ori = pBone1:GetPos()
	local pos_ori_par = pBone2:GetPos()
	local ang_ori = pBone1:GetAngles()
	local ang_ori_par = pBone2:GetAngles()

	local vel_ori = pBone1:GetVelocity()
	local vel_ori_par = pBone2:GetVelocity()
	local avel_ori = pBone1:GetAngleVelocity()
	local avel_ori_par = pBone2:GetAngleVelocity()

    -- Move to bind pose for accurate constraint creation
    local m_translation = rag:LocalToWorld(matrix:GetTranslation())
	local p_translation = rag:LocalToWorld(matrix_par:GetTranslation())

	pBone1:SetPos(m_translation)
	pBone1:SetAngles(rag:LocalToWorldAngles(matrix:GetAngles()))
	pBone2:SetPos(p_translation)
	pBone2:SetAngles(rag:LocalToWorldAngles(matrix_par:GetAngles()))

    -- Ensure collisions are enabled on both physics objects to avoid funky hits
    if pBone1.EnableCollisions then pBone1:EnableCollisions(true) end
    if pBone2.EnableCollisions then pBone2:EnableCollisions(true) end
    if pBone1.Wake then pBone1:Wake() end
    if pBone2.Wake then pBone2:Wake() end
    pBone1:EnableMotion(true)
    pBone2:EnableMotion(true)

    -- spawnflags 0: the broken limb must keep colliding with the body
	-- (spawnflags 1 disabled collisions and let the limb phase straight through)
	-- Bone Buster–style ragdoll constraint
	local cons = ents.Create("phys_ragdollconstraint")

    cons:SetPos(m_translation)
    cons:SetKeyValue("spawnflags", 0)
	cons:SetKeyValue("xmin", limits[0][1])
	cons:SetKeyValue("xmax", limits[0][0])
	cons:SetKeyValue("ymin", limits[1][1])
	cons:SetKeyValue("ymax", limits[1][0])
	cons:SetKeyValue("zmin", limits[2][1])
	cons:SetKeyValue("zmax", limits[2][0])
	cons:SetPhysConstraintObjects(pBone1, pBone2)
	cons:Spawn()
	cons:Activate()

	-- Always reattach the detached joint with a ballsocket (neck-style), so the
	-- limb can never detach from the body and stretch apart. The phys_ragdollconstraint
	-- above provides the floppy feel; this guarantees a joint exists even when
	-- that constraint spawned successfully (which used to leave the limb
	-- detached and stretching).
	local lpos = WorldToLocal(pBone1:GetPos(), angle_zero, pBone2:GetPos(), pBone2:GetAngles())
	local reattach = constraint.AdvBallsocket(rag, rag, phys2, phys1, lpos, nil, 0, 0, -55, -90, -50, 55, 35, 50, 0, 0, 0, 0, 0)
	if not IsValid(cons) and IsValid(reattach) then cons = reattach end
    
    -- Restore original state
    pBone1:SetPos(pos_ori)
	pBone1:SetAngles(ang_ori)
	pBone2:SetPos(pos_ori_par)
	pBone2:SetAngles(ang_ori_par)

	pBone1:SetVelocityInstantaneous(vel_ori)
	pBone1:SetVelocity(vel_ori)
	pBone2:SetVelocityInstantaneous(vel_ori_par)
	pBone2:SetVelocity(vel_ori_par)
	pBone1:SetAngleVelocityInstantaneous(avel_ori)
	pBone1:SetAngleVelocity(avel_ori)
	pBone2:SetAngleVelocityInstantaneous(avel_ori_par)
	pBone2:SetAngleVelocity(avel_ori_par)
    
	rag:SetSaveValue("m_ragdoll.allowStretch", false)

	return cons and IsValid(cons) and cons
end

-- Jaw pose: tilt down and slight left/right at random
local function applyJawPose(ent)
    if not IsValid(ent) then return end

    timer.Simple(0.1, function()
        if not IsValid(ent) then return end

        local rag = ent:GetNWEntity("RagdollDeath")
        if not IsValid(rag) then rag = ent:GetNWEntity("FakeRagdoll") end
        if not IsValid(rag) and IsValid(ent.FakeRagdoll) then rag = ent.FakeRagdoll end
        if not IsValid(rag) then rag = ent end

        if not rag:IsRagdoll() then return end

        -- prefer an explicit jaw bone if present; fallback to head
        local targetBone
        local bc = rag.GetBoneCount and rag:GetBoneCount() or 0
        for i = 0, bc - 1 do
            local n = rag:GetBoneName(i)
            if isstring(n) and string.find(string.lower(n), "jaw", 1, true) then
                targetBone = i
                break
            end
        end
        targetBone = targetBone or rag:LookupBone("ValveBiped.Bip01_Head1")
        if not targetBone then return end

        -- Check if bone manipulation is safe to perform
        local physBone = rag:TranslateBoneToPhysBone(targetBone)
        if not physBone or physBone < 0 then return end
        
        local physObj = rag:GetPhysicsObjectNum(physBone)
        if not IsValid(physObj) then return end

        local yaw = (math.random(2) == 1) and -10 or 10
        local pitch = 18
        rag:ManipulateBoneAngles(targetBone, Angle(pitch, yaw, 0))
    end)
end

-- Function to apply visual floppy effect to a limb
-- DISABLED: the custom visual broken-bone constraints corrupted other limbs
-- (wrong ragdoll/bone reattachment caused necks, legs and heads to snap on
-- unrelated players). Default Z-City bone damage only.
local function applyLimbFloppyEffect(ent, limbKey, segmentOverride)
	if true then return end
	if not IsValid(ent) then return end
	
	-- Legs: no physics constraints at all. The broken-leg look is a purely
	-- visual knee bend rendered client-side from the NW break flag set here.
	if limbKey == "lleg" or limbKey == "rleg" then
		timer.Simple(0.1, function()
			if not IsValid(ent) then return end

			local rag = ent:GetNWEntity("RagdollDeath")
			if not IsValid(rag) then rag = ent:GetNWEntity("FakeRagdoll") end
			if not IsValid(rag) and IsValid(ent.FakeRagdoll) then rag = ent.FakeRagdoll end
			if not IsValid(rag) then rag = ent end

			-- Only apply to ragdolls
			if not rag:IsRagdoll() then return end

			rag:SetNWBool("HG_LegBroken_" .. limbKey, true)
		end)

		return
	end
	
	timer.Simple(0.1, function()
		if not IsValid(ent) then return end

		local rag = ent:GetNWEntity("RagdollDeath")
		if not IsValid(rag) then rag = ent:GetNWEntity("FakeRagdoll") end
		if not IsValid(rag) and IsValid(ent.FakeRagdoll) then rag = ent.FakeRagdoll end
		if not IsValid(rag) then rag = ent end

		-- Only apply to ragdolls
		if not rag:IsRagdoll() then return end

		local segments = limbBoneSegments[limbKey]
		if not segments then return end

        -- Joints should visibly break at the knee/elbow (segment 2).  Keeping
        -- the proximal joint rigid is what stops the leg from stretching apart.
        local randomSegment = tonumber(segmentOverride) or 2
        local selectedSegment = segments[randomSegment]
                -- save chosen segment on player for persistence
                if IsValid(ent) and ent:IsPlayer() then
                    ent.HG_FloppyPersistSeg = ent.HG_FloppyPersistSeg or {}
                    ent.HG_FloppyPersistSeg[limbKey] = randomSegment
                end
		if selectedSegment then
			local bone1Name, bone2Name = selectedSegment[1], selectedSegment[2]
			
			-- Check if bones exist before creating constraint
			local bone1 = rag:LookupBone(bone1Name)
			local bone2 = rag:LookupBone(bone2Name)
			if not bone1 or not bone2 then return end
			
			-- Check if physics objects are valid
			local phys1 = rag:TranslateBoneToPhysBone(bone1)
			local phys2 = rag:TranslateBoneToPhysBone(bone2)
			if not phys1 or not phys2 or phys1 < 0 or phys2 < 0 then return end
			
			local physObj1 = rag:GetPhysicsObjectNum(phys1)
			local physObj2 = rag:GetPhysicsObjectNum(phys2)
			if not IsValid(physObj1) or not IsValid(physObj2) then return end
			
			local cons = createFloppyLimbConstraint(rag, bone1Name, bone2Name, limbKey)
			
			if cons then
				-- Store which limb segment is floppy for healing restoration
				rag.floppyLimbs = rag.floppyLimbs or {}
				rag.floppyLimbs[limbKey] = {
					segment = randomSegment,
					bone1 = bone1Name,
					bone2 = bone2Name,
					constraint = cons
				}
				

			end
		end
	end)
end

-- Standing manipulation removed by request

-- Function to restore normal limb constraints (for healing)
local function restoreLimbConstraints(rag, limbKey)

	-- Legs: purely visual — just clear the break flag (no constraints involved)
	if limbKey == "lleg" or limbKey == "rleg" then
		if IsValid(rag) then
			rag:SetNWBool("HG_LegBroken_" .. limbKey, false)
		end

		return
	end

    if IsValid(rag) and rag:IsRagdoll() and rag.floppyLimbs and rag.floppyLimbs[limbKey] then
        local floppyData = rag.floppyLimbs[limbKey]
        local bone1 = rag:LookupBone(floppyData.bone1)
        local bone2 = rag:LookupBone(floppyData.bone2)
        if bone1 and bone2 then
            local phys1 = rag:TranslateBoneToPhysBone(bone1)
            local phys2 = rag:TranslateBoneToPhysBone(bone2)
            if phys1 and phys2 then
                -- remove floppy constraint
                pcall(function() rag:RemoveInternalConstraint(phys1) end)
                if IsValid(floppyData.constraint) then floppyData.constraint:Remove() end
                rag.floppyLimbs[limbKey] = nil

                -- The engine's internal constraint was detached when the floppy
                -- visual was applied, so rebuild the joint now (same idea as the
                -- broken-neck ballsocket) and stop the limb from stretching apart.
                local mChild, mParent = rag:GetBoneMatrix(bone1), rag:GetBoneMatrix(bone2)
                if mChild and mParent then
                    local lpos = WorldToLocal(mChild:GetTranslation(), angle_zero, mParent:GetTranslation(), mParent:GetAngles())
                    local reattach = constraint.AdvBallsocket(rag, rag, phys2, phys1, lpos, nil, 0, 0, -55, -90, -50, 55, 35, 50, 0, 0, 0, 0, 0)
                    if IsValid(reattach) then
                        rag.healedConstraints = rag.healedConstraints or {}
                        table.insert(rag.healedConstraints, reattach)
                    end
                end
            end
        end
    end

    -- standing manipulation removed
end

-- Make the restore function globally accessible for bandage healing
hg.RestoreLimbConstraints = restoreLimbConstraints



-- Function to create floppy spine constraint for spine1/spine2 damage
local function createFloppySpineConstraint(rag, spineLevel)
    if not IsValid(rag) or not rag:IsRagdoll() then return false end
    
    local bone1Name, bone2Name
    
    if spineLevel == 1 then
        -- Lower spine: pelvis to spine1
        bone1Name = "ValveBiped.Bip01_Spine"
        bone2Name = "ValveBiped.Bip01_Pelvis"
    elseif spineLevel == 2 then
        -- Upper spine: spine2 to spine1
        bone1Name = "ValveBiped.Bip01_Spine2"
        bone2Name = "ValveBiped.Bip01_Spine"
    else
        return false
    end

    -- Use Bone Buster–style ragdoll constraint like limbs
    local cons = createFloppyLimbConstraint(rag, bone1Name, bone2Name, "spine")
    return cons and IsValid(cons) and cons or false
end



-- Function to apply visual floppy effect to spine
-- DISABLED with the limb constraints (see applyLimbFloppyEffect).
local function applySpineFloppyEffect(ent, spineLevel)
	if true then return end
	if not IsValid(ent) then return end
	
	timer.Simple(0.1, function()
		if not IsValid(ent) then return end

		local rag = ent:GetNWEntity("RagdollDeath")
		if not IsValid(rag) then rag = ent:GetNWEntity("FakeRagdoll") end
		if not IsValid(rag) and IsValid(ent.FakeRagdoll) then rag = ent.FakeRagdoll end
		if not IsValid(rag) then rag = ent end

		-- Only apply to ragdolls
		if not rag:IsRagdoll() then return end

        -- Check if spine bones exist before creating constraint
        local bone1Name = spineLevel == 1 and "ValveBiped.Bip01_Spine" or "ValveBiped.Bip01_Spine2"
        local bone2Name = spineLevel == 1 and "ValveBiped.Bip01_Pelvis" or "ValveBiped.Bip01_Spine"
        
        local bone1 = rag:LookupBone(bone1Name)
        local bone2 = rag:LookupBone(bone2Name)
        if not bone1 or not bone2 then return end
        
        -- Check if physics objects are valid
        local phys1 = rag:TranslateBoneToPhysBone(bone1)
        local phys2 = rag:TranslateBoneToPhysBone(bone2)
        if not phys1 or not phys2 or phys1 < 0 or phys2 < 0 then return end
        
        local physObj1 = rag:GetPhysicsObjectNum(phys1)
        local physObj2 = rag:GetPhysicsObjectNum(phys2)
        if not IsValid(physObj1) or not IsValid(physObj2) then return end

        local cons = createFloppySpineConstraint(rag, spineLevel)
        
        if cons then
            -- Store spine floppy data for healing restoration
            rag.floppySpine = rag.floppySpine or {}
            rag.floppySpine["spine" .. spineLevel] = {
                level = spineLevel,
                bone1 = bone1Name,
                bone2 = bone2Name,
                constraint = cons
            }
            
            -- Sound removed - keeping only neck snap
        end
    end)
end

-- Function to restore normal spine constraints (for healing)
local function restoreSpineConstraints(rag, spineKey)
	if not IsValid(rag) or not rag:IsRagdoll() then return end
	if not rag.floppySpine or not rag.floppySpine[spineKey] then return end

	local floppyData = rag.floppySpine[spineKey]
	local bone1 = rag:LookupBone(floppyData.bone1)
	local bone2 = rag:LookupBone(floppyData.bone2)
	
	if bone1 and bone2 then
		local phys1 = rag:TranslateBoneToPhysBone(bone1)
		local phys2 = rag:TranslateBoneToPhysBone(bone2)
		
        if phys1 and phys2 then
            -- Remove the floppy constraint
            pcall(function() rag:RemoveInternalConstraint(phys1) end)
            local cons = rag.floppySpine[spineKey].constraint
            if IsValid(cons) then cons:Remove() end
            
            -- Clear the floppy spine data
            rag.floppySpine[spineKey] = nil
        end
    end
end

-- Make the spine restore function globally accessible for healing
hg.RestoreSpineConstraints = restoreSpineConstraints

-- Full cleanup helpers for death/heal resets
local function resetRagdollFloppy(rag)
    if not IsValid(rag) or not rag:IsRagdoll() then return end
    -- legs: purely visual NW flags now, just clear them
    rag:SetNWBool("HG_LegBroken_lleg", false)
    rag:SetNWBool("HG_LegBroken_rleg", false)
    -- limbs
    if rag.floppyLimbs then
        for limbKey, data in pairs(rag.floppyLimbs) do
            local bone1 = rag:LookupBone(data.bone1)
            if bone1 then
                local phys1 = rag:TranslateBoneToPhysBone(bone1)
                if phys1 then pcall(function() rag:RemoveInternalConstraint(phys1) end) end
            end
            if IsValid(data.constraint) then data.constraint:Remove() end
            rag.floppyLimbs[limbKey] = nil
        end
    end
    -- spine
    if rag.floppySpine then
        for spineKey, _ in pairs(rag.floppySpine) do
            restoreSpineConstraints(rag, spineKey)
        end
    end
end

-- Standing manipulation reset removed by request

-- Death cleanup: ensure visual dislocations are reset
hook.Add("PlayerDeath", "HG_ResetFloppyOnDeath", function(ply)
    -- Disabled reset on death so corpse keeps broken bones
end)

-- Clear persistence on spawn so player starts fresh
hook.Add("PlayerSpawn", "HG_ResetFloppyOnSpawn", function(ply)
    if not IsValid(ply) then return end
    ply.HG_FloppyPersist = nil
    ply.HG_FloppyPersistSeg = nil
    ply.HG_FloppyPersistSpine = nil
end)

-- Heal/respawn cleanup via organism clearing
hook.Add("Org Clear", "HG_ResetFloppyOnOrgClear", function(org)
    if not org or not IsValid(org.owner) then return end
    local ply = org.owner
    -- clear persistence flags to fully reset visuals
    ply.HG_FloppyPersist = nil
    ply.HG_FloppyPersistSeg = nil
    ply.HG_FloppyPersistSpine = nil
    -- allow a future neck break to kill again after a full heal/reset
    if org then org.neckBroken = false end
    -- clear any active ragdoll floppy constraints
    local rag = ply:GetNWEntity("RagdollDeath")
    if not IsValid(rag) then rag = ply:GetNWEntity("FakeRagdoll") end
    if not IsValid(rag) and IsValid(ply.FakeRagdoll) then rag = ply.FakeRagdoll end
    if IsValid(rag) then resetRagdollFloppy(rag) end
end)

-- Gruesome accident system for catastrophic multi-bone breaks
local function trackBoneBreak(org, boneKey)
    -- disabled: gruesome accidents removed
end

local function checkForGruesomeAccident(org)
    -- disabled
    return false
end

local function createGruesomeFloppyConstraint(rag, bone1Name, bone2Name, limbKey)
    -- route to Bone Buster–style ragdoll constraint
    return createFloppyLimbConstraint(rag, bone1Name, bone2Name, limbKey)
end

local function applyGruesomeFloppiness(ent, limbKey)
    -- disabled; use normal limb floppy
    return applyLimbFloppyEffect(ent, limbKey)
end

-- Function to clean up gruesome accident data
local function cleanupGruesomeAccident(org)
    -- disabled
end

local function legs(org, bone, dmg, dmgInfo, key, boneindex, dir, hit, ricochet)
	local oldDmg = org[key]
	local dmg = dmg * 4

	-- Animation-driven ragdoll contacts are not attacks. Do not let an
	-- animation collision crush-amputate a leg during the getup.
	local owner = org.owner
	local animationCrush = false
	if dmgInfo:IsDamageType(DMG_CRUSH) and IsValid(owner) then
		if IsValid(owner.GetupAnim) or owner.GetupRaising
			or (owner.GetupKnockdownUntil or 0) > CurTime() then
			animationCrush = true
		end
	end

	if dmgInfo:IsDamageType(DMG_CRUSH) and dmg > 4 and !org[key.."amputated"] and not animationCrush then
		hg.organism.AmputateLimb(org, key)

		return 0
	end

	if org[key] == 1 then return 0 end

	local result, vecrand = damageBone(org, 0.3, dmg, dmgInfo, key, boneindex, dir, hit, ricochet)
	
	local dmg = org[key]
	
	org[key] = org[key] * 0.5

	if dmg < 0.7 then return 0 end
	if dmg < 1 and !dmgInfo:IsDamageType(DMG_CLUB+DMG_CRUSH+DMG_FALL) then return 0 end

	if org.isPly and !org[key.."amputated"] then org.just_damaged_bone = CurTime() end
	
	if dmg >= 1 and (!dmgInfo:IsDamageType(DMG_CLUB+DMG_CRUSH+DMG_FALL) or math.random(3) != 1) then
		org[key] = 1

		org.painadd = org.painadd + 55
		org.owner:AddNaturalAdrenaline(1)
		org.immobilization = org.immobilization + dmg * 25
		org.fearadd = org.fearadd + 0.5

		timer.Simple(0, function() hg.LightStunPlayer(org.owner,2) end)
		org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)
		//broken
	else
		org[key.."dislocation"] = true
		//org[key] = 0.5

		org.painadd = org.painadd + 35
		org.owner:AddNaturalAdrenaline(0.5)
		org.immobilization = org.immobilization + dmg * 10
		org.fearadd = org.fearadd + 0.5

		timer.Simple(0, function() hg.LightStunPlayer(org.owner,2) end)
		org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)
		//dislocated
	end

	hg.AddHarmToAttacker(dmgInfo, (org[key] - oldDmg) * 2, "Legs bone damage harm")

	return result, vecrand
end

local function arms(org, bone, dmg, dmgInfo, key, boneindex, dir, hit, ricochet)
	local oldDmg = org[key]
	local dmg = dmg * 4

	if org[key] == 1 then return 0 end

	local result, vecrand = damageBone(org, 0.3, dmg, dmgInfo, key, boneindex, dir, hit, ricochet)
	
	local dmg = org[key]
	
	org[key] = org[key] * 0.5

	if dmg < 0.6 then return 0 end
	if dmg < 1 and !dmgInfo:IsDamageType(DMG_CLUB+DMG_CRUSH+DMG_FALL) then return 0 end

	org.just_damaged_bone = CurTime()

	if dmg >= 1 and (!dmgInfo:IsDamageType(DMG_CLUB+DMG_CRUSH+DMG_FALL) or math.random(3) != 1) then
		org[key] = 1

		-- Apply enhanced pain system for arm bone break
		if hg.organism.enhancedPain then
			hg.organism.enhancedPain.applyPain(org, 30, dmgInfo, key, true)
		else
			-- Fallback to original pain system
			org.painadd = org.painadd + 30
		end
		org.fearadd = org.fearadd + 0.5

		if org.isPly and !org[key.."amputated"] and !hasNewThoughts(org) then org.owner:Notify(broke_arm[math.random(#broke_arm)], 1, "broke"..key, 1, nil, nil) end
		sendThought(org, "Your " .. limbName[key] .. " is broken.", "thought_broke" .. key, 1, Color(255, 210, 210))

		-- Arm damage must not stun the whole body; only the arm loses control.
		org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)
		
        -- Apply limb floppy effect (gruesome accidents disabled)
        applyLimbFloppyEffect(org.owner, key)
        -- persist limb twist across ragdolls
        if org.isPly then
            org.owner.HG_FloppyPersist = org.owner.HG_FloppyPersist or {}
            org.owner.HG_FloppyPersist[key] = true
        end
		//broken
	else
		org[key.."dislocation"] = true
		//org[key] = 0.5

		-- Apply enhanced pain system for arm dislocation
		if hg.organism.enhancedPain then
			hg.organism.enhancedPain.applyPain(org, 15, dmgInfo, key, false)
		else
			-- Fallback to original pain system
			org.painadd = org.painadd + 15
		end
		org.fearadd = org.fearadd + 0.5

		if org.isPly and !org[key.."amputated"] and !hasNewThoughts(org) then org.owner:Notify(dislocated_arm[math.random(#dislocated_arm)], 1, "dislocated"..key, 1, nil, nil) end
		sendThought(org, "Your " .. limbName[key] .. " is dislocated.", "thought_dislocated" .. key, 1, Color(255, 220, 220))

		-- Dislocation is a local arm injury, not a full-body stun.
		org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)
		
        -- Apply visual floppy effect for dislocated arm
        applyLimbFloppyEffect(org.owner, key)
        -- persist limb twist across ragdolls (knees/elbows stay visibly broken)
        if org.isPly then
            org.owner.HG_FloppyPersist = org.owner.HG_FloppyPersist or {}
            org.owner.HG_FloppyPersist[key] = true
        end
		//dislocated
	end

	hg.AddHarmToAttacker(dmgInfo, (org[key] - oldDmg) * 1.5, "Arms bone damage harm")

	if org[key] == 1 and key == "rarm" and org.isPly then
		local wep = org.owner.GetActiveWeapon and org.owner:GetActiveWeapon()
		
		/*if IsValid(wep) then
			local inv = org.owner:GetNetVar("Inventory",{})
			if not (inv["Weapons"] and inv["Weapons"]["hg_sling"] and ishgweapon(wep) and not wep:IsPistolHoldType()) then
				hg.drop(org.owner)
			else
				org.owner:SetActiveWeapon(org.owner:GetWeapon("weapon_hands_sh"))
			end
		end*/
	end

	return result, vecrand
end

local function spine(org, bone, dmg, dmgInfo, number, boneindex, dir, hit, ricochet)
	if dmgInfo:IsDamageType(DMG_BLAST) then dmg = dmg / 3 end

	local name = "spine" .. number
	local name2 = "fake_spine" .. number
	if org[name] >= hg.organism[name2] then return 0 end
	local oldDmg = org[name]

	-- Calculate damage multiplier based on spine location and damage type
	local damageMultiplier
	if name == "spine3" then
		-- Spine3 (neck) is much more vulnerable to crush damage
		damageMultiplier = isCrush(dmgInfo) and dmg * 5 or dmg * 2
	else
		-- Spine1 and spine2 keep current multipliers
		damageMultiplier = isCrush(dmgInfo) and dmg * 2 or dmg * 2
	end

	-- A dropkick is a huge blunt hit, but a single chest kick must not snap
	-- the spine. The kick marks its attacker with a per-hit cap; only that
	-- dropkick damage is capped, every other source behaves as before.
	local dropkickAttacker = dmgInfo:GetAttacker()
	local dropkickCap = IsValid(dropkickAttacker) and dropkickAttacker.DropkickSpineCap or nil
	if dropkickCap then
		damageMultiplier = math.min(damageMultiplier, dropkickCap)
	end

	local result, vecrand = damageBone(org, 0.1, damageMultiplier, dmgInfo, name, boneindex, dir, hit, ricochet, dropkickCap ~= nil)
	
	hg.AddHarmToAttacker(dmgInfo, (org[name] - oldDmg) * 5, "Spine bone damage harm")
	
	if (name == "spine3" || name == "spine2") then
		hg.AddHarmToAttacker(dmgInfo, (org[name] - oldDmg) * 8, "Broken spine harm")
	end

	if org[name] >= hg.organism[name2] and org.isPly then
		org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)
		if !hasNewThoughts(org) then org.owner:Notify(huyasd[name], true, name, 2) end
		sendThought(org, "Your spine is broken.", "thought_" .. name, 4, Color(255, 210, 210))
		-- Apply enhanced pain system for spine bone break
		if hg.organism.enhancedPain then
			hg.organism.enhancedPain.applyPain(org, 20, dmgInfo, name, true)
		else
			-- Fallback to original pain system
			org.painadd = org.painadd + 20
		end
		
        -- Neck snapping removed on request: a broken spine3 is just a broken
        -- spine now. No BreakNeck, no head ballsocket, no PlayerNeckBroken.
        if name == "spine3" and org[name] >= 0.8 then
            -- (intentionally empty; the spine damage above still applies)
        elseif name == "spine3" and org[name] >= hg.organism[name2] then
            -- Broken spines are NOT visible: do not apply spine floppy effect
        elseif (name == "spine1" or name == "spine2") and org[name] >= hg.organism[name2] then
            -- Broken spines are NOT visible: do not apply spine floppy effect
        end
	end
	
	if dmg > 0.2 then
		--org.owner:Notify("Your spinal cord is damaged.",true,"spinalcord",4)
	end

	-- Apply enhanced pain system for spine damage
	if hg.organism.enhancedPain then
		hg.organism.enhancedPain.applyPain(org, dmg, dmgInfo, name, false)
	else
		-- Fallback to original pain system
		org.painadd = org.painadd + dmg * 3
	end
    timer.Simple(0, function() hg.LightStunPlayer(org.owner) end)
    -- reduce bullet shock so KO happens less
    local isBullet = dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT)
    org.shock = org.shock + (isBullet and dmg * 9 or dmg * 15)
    return result,vecrand
end

local jaw_broken_msg = {
	"I FEEL PIECES OF MY JAW... FUCK-FUCK-FUCK",
	"MY JAW IS FUCKING FLOATING IN MY HEAD",
	"HOLY SHIT.. MY JAW... ITS PIECES",
	"MY JAW... OHH IT HURTS REALLY BAD... I FEEL PIECES OF IT MOVING",
}

local jaw_dislocated_msg = {
	"I CAN'T CLOSE MY JAW... IT FUCKING HURTS",
	"MY JAW... ITS JUST STUCK THERE-- OH ITS PAINING",
	"I CANT MOVE MY JAW AT ALL... AND ITS REALLY ACHING",
	"I CANT EVEN SPEAK, I NEED TO PUNCH IT BACK IN PLACE... BUT IT HURTS REAL BAD",
}

-- Reapply saved twisted bones when a ragdoll is created
-- DISABLED: this re-applied the corrupted visual constraints to any ragdoll
-- that spawned (including other players' bodies).
local function ApplyRagdollPersistence(rag)
    if true then return end
    if not IsValid(rag) then return end
    local ply = rag:GetNWEntity("ply")
    if not IsValid(ply) then 
        -- Try to find player by other means (distance/owner)
        for _, p in ipairs(player.GetAll()) do
            if p:GetNWEntity("RagdollDeath") == rag or p:GetNWEntity("FakeRagdoll") == rag then
                ply = p
                break
            end
        end
    end

    if not IsValid(ply) then 
        return 
    end

    -- both the "Ragdoll Create" hook (0.5s) and the prop_ragdoll
    -- OnEntityCreated hook (1.0s) call us for the same death ragdoll;
    -- apply each persisted break only once so constraints don't stack
    if rag.HG_FloppyApplied then return end
    rag.HG_FloppyApplied = true

    -- limbs
    local persist = ply.HG_FloppyPersist
    local persistSeg = ply.HG_FloppyPersistSeg or {}
    if persist then
        for limbKey, on in pairs(persist) do
            if on then
                applyLimbFloppyEffect(rag, limbKey, persistSeg[limbKey])
            end
        end
    end

    -- copy leg break/amputation state onto the corpse so the client can
    -- render the visual knee bend / missing limb without the organism
    local org = ply.organism
    if org then
        for _, limbKey in ipairs({ "lleg", "rleg" }) do
            if org[limbKey] == 1 then
                rag:SetNWBool("HG_LegBroken_" .. limbKey, true)
            end
            if org[limbKey .. "amputated"] then
                rag:SetNWBool("HG_LegAmputated_" .. limbKey, true)
            end
        end
    end
    -- spine
    local persistSpine = ply.HG_FloppyPersistSpine
    if persistSpine then
        for number, on in pairs(persistSpine) do
            if on then
                applySpineFloppyEffect(rag, number)
            end
        end
    end
    
    -- Monitor physics health of the ragdoll (Extended Duration)
    timer.Create("HG_MonitorRagdoll_" .. rag:EntIndex(), 1, 60, function()
        if not IsValid(rag) then return end
        -- Check if broken bones are sleeping or frozen
        if rag.floppyLimbs then
            for k, data in pairs(rag.floppyLimbs) do
                local bone = rag:LookupBone(data.bone1)
                if bone then
                    local physId = rag:TranslateBoneToPhysBone(bone)
                    local phys = rag:GetPhysicsObjectNum(physId)
                    if IsValid(phys) then
                        -- Only print if status changes or interesting events occur to reduce spam
                        if phys:IsAsleep() or not phys:IsMotionEnabled() then
                            if phys:IsAsleep() then
                                phys:Wake()
                            end
                            if not phys:IsMotionEnabled() then
                                phys:EnableMotion(true)
                            end
                        end
                    end
                end
            end
        end
    end)
end

hook.Add("Ragdoll Create", "HG_PersistFloppyReapply", function(ply, rag)
    if not IsValid(ply) or not IsValid(rag) then return end
    timer.Simple(0.5, function() ApplyRagdollPersistence(rag) end)
end)

hook.Add("OnEntityCreated", "HG_FloppyRagdollCheck", function(ent)
    if ent:GetClass() == "prop_ragdoll" then
        timer.Simple(1.0, function() -- Wait for net vars and initialization
            if IsValid(ent) then
                ApplyRagdollPersistence(ent)
            end
        end)
    end
end)

-- Helper function to determine if tinnitus should trigger based on damage type and chance
local function shouldTriggerTinnitus(dmgInfo, damage)
	-- Require minimum 0.1 damage (adjusted for 0-1 damage scale)
	if damage < 0.1 then 
		return false 
	end
	
	-- Determine chance based on damage type - REDUCED for balance
	local chance = 30 -- Reduced from 60% to 30% for other damage types
	local damageType = "OTHER"
	if dmgInfo:IsDamageType(DMG_CLUB) then
		chance = 50 -- Reduced from 80% to 50% for club damage
		damageType = "CLUB"
	elseif dmgInfo:IsDamageType(DMG_SLASH) then
		chance = 20 -- Reduced from 40% to 20% for slash damage
		damageType = "SLASH"
	end
	
	-- Roll for chance
	local roll = math.random(100)
	local success = roll <= chance
	
	return success
end

local input_list = hg.organism.input_list
input_list.jaw = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet)
    local oldDmg = org.jaw
    local isBullet = dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT)

	local result, vecrand = damageBone(org, 0.25, dmg, dmgInfo, "jaw", boneindex, dir, hit, ricochet)

	hg.AddHarmToAttacker(dmgInfo, (org.jaw - oldDmg) * 3, "Jaw bone damage harm")

	if org.jaw == 1 and (org.jaw - oldDmg) > 0 and org.isPly and !hasNewThoughts(org) then org.owner:Notify(jaw_broken_msg[math.random(#jaw_broken_msg)], true, "jaw", 2) end
	sendThought(org, "Your jaw is broken.", "thought_jaw", 4, Color(255, 210, 210))

	local dislocated = (org.jaw - oldDmg) > math.Rand(0.1, 0.3)

    if org.jaw == 1 then
        -- bullet: softer shock on fully broken jaw
        org.shock = org.shock + (isBullet and dmg * 20 or dmg * 40)
        org.avgpain = org.avgpain + dmg * 30

		if oldDmg != 1 then org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO) end
	end

	-- teeth: break one tooth on any jaw damage; spawn teeth model by chance
    local jawDelta = (org.jaw - oldDmg)
	if jawDelta > 0 then
		if hg.organism and hg.organism.TeethOnJawDamage then
			-- short human note: connect teeth to jaw damage
			hg.organism.TeethOnJawDamage(org, jawDelta, dmgInfo, boneindex)
		end

		-- spawn teeth model at jaw with chances
		local chance
		if dmgInfo:IsDamageType(DMG_CLUB) then
			chance = 3 -- 1-in-3 for clubs
		elseif isBullet then
			chance = 10 -- 1-in-10 for bullets/buckshot
		else
			chance = 5 -- 1-in-5 otherwise
		end
		if math.random(chance) == 1 then
			local owner = org.owner
			if IsValid(owner) then
				-- short human note: prefer ragdoll entity for head position
				local ent = owner:GetNWEntity("RagdollDeath")
				if not IsValid(ent) then ent = owner:GetNWEntity("FakeRagdoll") end
				if not IsValid(ent) and IsValid(owner.FakeRagdoll) then ent = owner.FakeRagdoll end
				if not IsValid(ent) then ent = owner end

				local physBone = boneindex
				local bone
				-- short human note: guard physBone type
				if type(physBone) == "number" then
					bone = ent:TranslatePhysBoneToBone(physBone)
				elseif type(physBone) == "string" then
					bone = ent:LookupBone(physBone)
				end
				bone = bone or ent:LookupBone("ValveBiped.Bip01_Head1") or 0
				local pos, ang = ent:GetBonePosition(bone)
				if pos and ang then
					-- short human note: spawn near head
					pos = pos + ang:Forward() * 4 + ang:Up() * -2
					-- short human note: SAFEST teeth spawn - minimal settings only
					local success, teethEnt = pcall(function()
						local ent = ents.Create("prop_physics")
						if not IsValid(ent) then return nil end
						
						ent:SetModel("models/phobias/general/teeth.mdl")
						ent.HGIsTooth = true -- short human note: mark to block interactions
						ent:SetPos(pos)
						ent:SetAngles(ang)
						ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
						
						-- short human note: spawn with pcall protection
						ent:Spawn()
						ent:Activate()
						
						return ent
					end)
					
					if success and IsValid(teethEnt) then
						-- short human note: high-pitch bone sound on tooth fall
						owner:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 75, 200, 1, CHAN_AUTO)
					end
				end
			end
		end
	end

-- short human note: prevent E pickup and use on tooth props
hook.Add("AllowPlayerPickup", "HG_NoPickup_Teeth", function(ply, ent)
    if IsValid(ent) and ent.HGIsTooth then return false end
end)

hook.Add("PlayerUse", "HG_NoUse_Teeth", function(ply, ent)
    if IsValid(ent) and ent.HGIsTooth then return false end
end)

    org.shock = org.shock + (isBullet and dmg * 2 or dmg * 3)

    if dislocated then
        -- bullet: softer shock on dislocation
        org.shock = org.shock + (isBullet and dmg * 12 or dmg * 20)
        org.avgpain = org.avgpain + dmg * 20
		
    if !org.jawdislocation then
			org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)
		end

        org.jawdislocation = true
        -- pose jaw/head down with slight random lateral offset - DISABLED VISUAL ONLY
        -- applyJawPose(org.owner)
    
        if org.isPly and !hasNewThoughts(org) then org.owner:Notify(jaw_dislocated_msg[math.random(#jaw_dislocated_msg)], true, "jaw", 2) end
        sendThought(org, "Your jaw is dislocated.", "thought_jawdislocated", 4, Color(255, 220, 220))
	end

	-- Head trauma disorientation system for jaw damage
	if (org.jaw - oldDmg) > 0.15 then -- Increased threshold from 0.05 to 0.15
		local disorientationAdd = dmg * 0.5
		org.disorientation = math.min(org.disorientation + disorientationAdd, 1.5)
		
		-- Play tinnitus sound for head trauma (only to the victim) with damage and chance requirements
		if org.isPly and disorientationAdd > 0.1 and shouldTriggerTinnitus(dmgInfo, dmg) then
			-- Get the actual player entity (handle ragdoll case)
			local targetPlayer = org.owner
			if IsValid(org.owner.FakeRagdoll) then
				-- If player is ragdolled, find the real player
				local ragdoll = org.owner.FakeRagdoll
				if IsValid(ragdoll.ply) then
					targetPlayer = ragdoll.ply
				end
			end
			
			if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
				-- Play custom tinnitus sound only to victim
				targetPlayer:PlayCustomTinnitus("tinnitus.wav")
			end
		end
	end

	-- universal head trauma flash for jaw damage (independent of tinnitus gating)
	if org.isPly then
		local targetPlayer = org.owner
		if IsValid(org.owner.FakeRagdoll) then
			local ragdoll = org.owner.FakeRagdoll
			if IsValid(ragdoll.ply) then
				targetPlayer = ragdoll.ply
			end
		end
		if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
			local skullDelta = math.max(org.jaw - oldDmg, 0)
			if dmg < 0.35 or skullDelta <= 0.15 then return result, vecrand end
			local flashTime = math.Clamp(0.25 + skullDelta * 0.8, 0.25, 1.0)
			local eyePos = targetPlayer:EyePos()
			local ang = targetPlayer:EyeAngles()
			local incomingPos = dmgInfo:GetDamagePosition()
			local incDir = (incomingPos - eyePos):GetNormalized()
			local dotRight = ang:Right():Dot(incDir)
            -- scale offset by dot to keep flashes nearer center
            local offset = ang:Right() * (dotRight * 160)
			local worldPos = eyePos + offset + ang:Forward() * 16
			local flashSize = math.Clamp(1400 + skullDelta * 1400, 1200, 2800)

			targetPlayer.HeadDisorientFlashCooldown = targetPlayer.HeadDisorientFlashCooldown or 0
			if targetPlayer.HeadDisorientFlashCooldown < CurTime() then
				net.Start("headtrauma_flash")
					net.WriteVector(worldPos)
					net.WriteFloat(flashTime)
					net.WriteInt(flashSize, 20)
				net.Send(targetPlayer)
				-- local ping
				targetPlayer:PlayCustomTinnitus("headhit.mp3")
				targetPlayer.HeadDisorientFlashCooldown = CurTime() + 0.8
			end
		end
	end

	if dmg > 0.2 then
		if org.isPly then timer.Simple(0, function() hg.LightStunPlayer(org.owner,1 + dmg) end) end
	end

	return result,vecrand
end

hook.Add("CanListenOthers", "CantSayWithBrokenJaw", function(output,input,isChat,teamonly,text)
	if IsValid(output) and output.organism.jaw == 1 and output:Alive() and !isChat then
		return false
	end
end)

-- Cleanup tinnitus timers on player disconnect or death
hook.Add("PlayerDisconnected", "CleanupTinnitusSounds", function(ply)
	if IsValid(ply) then
		local timerName = "TinnitusCheck_" .. ply:SteamID64()
		local disorientTimerName = "TinnitusDisorient_" .. ply:SteamID64()
		timer.Remove(timerName)
		timer.Remove(disorientTimerName)
		if ply.organism then
			ply.organism.tinnitusLongPlaying = false
		end
	end
end)

hook.Add("PlayerDeath", "CleanupTinnitusOnDeath", function(ply)
	if IsValid(ply) then
		local timerName = "TinnitusCheck_" .. ply:SteamID64()
		local disorientTimerName = "TinnitusDisorient_" .. ply:SteamID64()
		timer.Remove(timerName)
		timer.Remove(disorientTimerName)
		if ply.organism then
			ply.organism.tinnitusLongPlaying = false
		end
	end
end)

-- Helper function to manage tinnitus sounds and constant disorientation for skull damage
local function manageTinnitusSound(org, targetPlayer)
	if not IsValid(targetPlayer) or not targetPlayer:IsPlayer() then return end
	
	-- Check if skull health is at 40% or lower (skull >= 0.6)
	if org.skull >= 0.6 then
		-- Start long tinnitus loop if not already playing
		if not org.tinnitusLongPlaying then
			org.tinnitusLongPlaying = true
			
			-- Play the long tinnitus sound immediately only to victim
			targetPlayer:PlayCustomTinnitus("tinnituslong.wav")
			
			-- Create a timer to loop the sound and apply constant disorientation
			local timerName = "TinnitusCheck_" .. targetPlayer:SteamID64()
			timer.Create(timerName, 8.0, 0, function() -- Loop every 8 seconds (duration of tinnituslong.wav)
				if not IsValid(targetPlayer) or not targetPlayer:Alive() or org.skull < 0.6 then
					-- Stop the long tinnitus effect
					org.tinnitusLongPlaying = false
					timer.Remove(timerName)
				else
					-- Play the sound again to loop it only to victim
					targetPlayer:PlayCustomTinnitus("tinnituslong.wav")
				end
			end)
			
			-- Create a separate timer for disorientation application
			local disorientTimerName = "TinnitusDisorient_" .. targetPlayer:SteamID64()
			timer.Create(disorientTimerName, 0.1, 0, function()
				if not IsValid(targetPlayer) or not targetPlayer:Alive() or org.skull < 0.6 then
					timer.Remove(disorientTimerName)
				else
					-- Apply constant disorientation - NERFED for balance (0.6 per second, 0.06 per 0.1 second tick)
					org.disorientation = math.min(org.disorientation + 0.06, 1.5)
				end
			end)
		end
	else
		-- Stop long tinnitus if skull healed above 40%
		if org.tinnitusLongPlaying then
			org.tinnitusLongPlaying = false
			timer.Remove("TinnitusCheck_" .. targetPlayer:SteamID64())
			timer.Remove("TinnitusDisorient_" .. targetPlayer:SteamID64())
		end
	end
end

input_list.skull = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet)
	if dmgInfo:IsDamageType(DMG_BURN) or dmgInfo:IsDamageType(DMG_SLOWBURN) then return 0 end
    local oldDmg = org.skull
    local isBullet = dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT)
    local isSlash = dmgInfo:IsDamageType(DMG_SLASH)

    if isSlash then
        dmg = dmg * 0.6 -- slash: skull resists more
    end

    local boneMul = isSlash and 0.35 or 0.25
    local result, vecrand = damageBone(org, boneMul, dmg, dmgInfo, "skull", boneindex, dir, hit, ricochet)

	hg.AddHarmToAttacker(dmgInfo, (org.skull - oldDmg) * 4, "Skull bone damage harm")

    if org.skull == 1 then
        -- bullet: softer shock on fully broken skull
        org.shock = org.shock + (isBullet and dmg * 20 or dmg * 40)
        org.avgpain = org.avgpain + dmg * 30

		if oldDmg != 1 then 
			org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)
			-- Play flesh sound when skull is fully damaged (open skull exposes brain)
			org.owner:EmitSound("zcitysnd/player/footsteps/flesh"..math.random(1, 9)..".wav", 75, math.random(95, 120), 1, CHAN_AUTO)
			-- Play skull opening sound when skull is broken
			org.owner:EmitSound("gore/skullopen"..math.random(1, 3)..".wav", 75, math.random(95, 110), 1, CHAN_AUTO, 0, 0, 175)
		end
	end

    org.shock = org.shock + (isBullet and dmg * 2 or dmg * 3)

    if isSlash then
        dmgInfo:ScaleDamage(0.85) -- extra reduction vs slashes
    end

	org.brain = math.min(org.brain + (math.random(10) == 1 and dmg * 0.05 or 0), 1)
	
	if (org.skull - oldDmg) > 0.6 then
		org.brain = math.min(org.brain + 0.1, 1)
	end

	if dmg > 0.4 then
		if org.isPly then
			timer.Simple(0, function()
				hg.LightStunPlayer(org.owner,1 + dmg)
			end)
		end
	end
	
-- bullet: reduce heavy shock spike
org.shock = org.shock + (isBullet and (dmg > 1 and 35 or dmg * 6) or (dmg > 1 and 50 or dmg * 10))

	-- directional flash for victim on club head hits (and rare slash)
	if org.isPly then
		local targetPlayer = org.owner
		if IsValid(org.owner.FakeRagdoll) then
			local ragdoll = org.owner.FakeRagdoll
			if IsValid(ragdoll.ply) then
				targetPlayer = ragdoll.ply
			end
		end

		if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
            -- melee to skull: club, slash, crush (fists)
            if dmgInfo:IsDamageType(DMG_CLUB) or dmgInfo:IsDamageType(DMG_SLASH) or dmgInfo:IsDamageType(DMG_CRUSH) then
                local eyePos = targetPlayer:EyePos()
                local ang = targetPlayer:EyeAngles()
                local incomingPos = dmgInfo:GetDamagePosition()

                local incDir = (incomingPos - eyePos):GetNormalized()
                local dotRight = ang:Right():Dot(incDir)
                -- scale offset by dot to keep flashes nearer center
                local offset = ang:Right() * (dotRight * 160)
                local worldPos = eyePos + offset + ang:Forward() * 16

                    local skullDelta = math.max(org.skull - oldDmg, 0)
                    local flashTime = math.Clamp(0.3 + skullDelta * 0.9, 0.3, 1.2)
                    local flashSize = math.Clamp(1400 + skullDelta * 1600, 1400, 3000)
                    
                    -- play local head-hit tinnitus for victim only
                    targetPlayer:PlayCustomTinnitus("headhit.mp3")

                    net.Start("headtrauma_flash")
                        net.WriteVector(worldPos)
                        net.WriteFloat(flashTime)
                        net.WriteInt(flashSize, 20)
                    net.Send(targetPlayer)
			end
		end
	end

	if org.skull == 1 then
		if org.isPly then
			//org.owner:Notify(huyasd["skull"],true,"skull",4)
		end

		if dir then
			net.Start("hg_bloodimpact")
			net.WriteVector(dmgInfo:GetDamagePosition())
			net.WriteVector(dir / 10)
			net.WriteFloat(3)
			net.WriteInt(1,8)
			net.Broadcast()
			-- Play flesh sound when skull damage causes blood impact (brain exposed)

			org.owner:EmitSound("zcitysnd/player/footsteps/flesh"..math.random(1, 9)..".wav", 75, math.random(95, 120), 1, CHAN_AUTO)
		end
	end

	-- Enhanced head trauma disorientation system for skull damage
	if (org.skull - oldDmg) > 0.02 then
		-- Skull gives more disorientation than jaw - REDUCED for balance (1.5x multiplier, max 2.0)
		local disorientationAdd = math.min(dmg * 1.5, 2.0)
		org.disorientation = math.min(org.disorientation + disorientationAdd, 1.5)

		-- universal skull flash independent of tinnitus gating
		if org.isPly then
			local tp = org.owner
			if IsValid(org.owner.FakeRagdoll) then
				local ragdoll = org.owner.FakeRagdoll
				if IsValid(ragdoll.ply) then
					tp = ragdoll.ply
				end
			end
			if IsValid(tp) and tp:IsPlayer() then
				local skullDelta = math.max(org.skull - oldDmg, 0)
				local baseFlashTime = math.Clamp(0.3 + skullDelta * 0.9, 0.3, 1.2)
				local baseFlashSize = math.Clamp(1400 + skullDelta * 1600, 1400, 3000)

				-- directional melee flash (club/slash/crush) with cooldown
				if dmgInfo:IsDamageType(DMG_CLUB) or dmgInfo:IsDamageType(DMG_SLASH) or dmgInfo:IsDamageType(DMG_CRUSH) then
					local eyePos = tp:EyePos()
					local ang = tp:EyeAngles()
					local incomingPos = dmgInfo:GetDamagePosition()
					local incDir = (incomingPos - eyePos):GetNormalized()
					local dotRight = ang:Right():Dot(incDir)
					local offset = (dotRight >= 0) and ang:Right() * 160 or ang:Right() * -160
					local worldPos = eyePos + offset + ang:Forward() * 16

					tp.HeadDisorientFlashCooldown = tp.HeadDisorientFlashCooldown or 0
					if tp.HeadDisorientFlashCooldown < CurTime() then
						net.Start("headtrauma_flash")
							net.WriteVector(worldPos)
							net.WriteFloat(baseFlashTime)
							net.WriteInt(baseFlashSize, 20)
						net.Send(tp)
						-- local tinnitus ping
						tp:PlayCustomTinnitus("headhit.mp3")
						tp.HeadDisorientFlashCooldown = CurTime() + 0.2
					end
				end

				-- fallback flash on disorientation increase (even when tinnitus gating fails)
				if disorientationAdd > 0.05 then
					local eyePos2 = tp:EyePos()
					local ang2 = tp:EyeAngles()
					local worldPos2 = eyePos2 + ang2:Forward() * 16

					tp.HeadDisorientFlashCooldown = tp.HeadDisorientFlashCooldown or 0
					if tp.HeadDisorientFlashCooldown < CurTime() then
						net.Start("headtrauma_flash")
							net.WriteVector(worldPos2)
							net.WriteFloat(baseFlashTime)
							net.WriteInt(baseFlashSize, 20)
						net.Send(tp)
						-- local tinnitus ping
						tp:PlayCustomTinnitus("headhit.mp3")
						tp.HeadDisorientFlashCooldown = CurTime() + 0.2
					end
				end
			end
		end
		
		-- Play tinnitus sound for head trauma (only to the victim) with damage and chance requirements
		if org.isPly and disorientationAdd > 0.05 and shouldTriggerTinnitus(dmgInfo, dmg) then
			-- Get the actual player entity (handle ragdoll case)
			local targetPlayer = org.owner
			if IsValid(org.owner.FakeRagdoll) then
				-- If player is ragdolled, find the real player
				local ragdoll = org.owner.FakeRagdoll
				if IsValid(ragdoll.ply) then
					targetPlayer = ragdoll.ply
				end
			end
			
			if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
				-- Debug print for tinnitus trigger
				-- Play custom tinnitus sound only to victim
				targetPlayer:PlayCustomTinnitus("tinnitus.wav")
				
				-- Manage long tinnitus loop for low skull health
				manageTinnitusSound(org, targetPlayer)

				-- fallback: flash on skull disorientation increase
				if disorientationAdd > 0.05 then
					local eyePos = targetPlayer:EyePos()
					local ang = targetPlayer:EyeAngles()
					local worldPos = eyePos + ang:Forward() * 16

					local skullDelta = math.max(org.skull - oldDmg, 0)
					local flashTime = math.Clamp(0.3 + skullDelta * 0.9, 0.3, 1.2)
					local flashSize = math.Clamp(1400 + skullDelta * 1600, 1400, 3000)

					-- simple cooldown to avoid doubling with melee block
					targetPlayer.HeadDisorientFlashCooldown = targetPlayer.HeadDisorientFlashCooldown or 0
					if targetPlayer.HeadDisorientFlashCooldown < CurTime() then
						net.Start("headtrauma_flash")
							net.WriteVector(worldPos)
							net.WriteFloat(flashTime)
							net.WriteInt(flashSize, 20)
						net.Send(targetPlayer)
						-- local tinnitus ping
						targetPlayer:PlayCustomTinnitus("headhit.mp3")
						targetPlayer.HeadDisorientFlashCooldown = CurTime() + 0.2
					end
				end

				-- short directional flash on head hit (club), rarely on slash
                -- melee to skull: club, slash, crush (fists)
                if dmgInfo:IsDamageType(DMG_CLUB) or dmgInfo:IsDamageType(DMG_SLASH) or dmgInfo:IsDamageType(DMG_CRUSH) then
                    local eyePos = targetPlayer:EyePos()
                    local ang = targetPlayer:EyeAngles()
                    local incomingPos = dmgInfo:GetDamagePosition()

                    -- pick side using incoming direction vs player right
                    local incDir = (incomingPos - eyePos):GetNormalized()
                    local dotRight = ang:Right():Dot(incDir)
                    -- scale offset by dot to keep flashes nearer center
                    local offset = ang:Right() * (dotRight * 160)
                    local worldPos = eyePos + offset + ang:Forward() * 16

                    local skullDelta = math.max(org.skull - oldDmg, 0)
                    local flashTime = math.Clamp(0.3 + skullDelta * 0.9, 0.3, 1.2)
                    local flashSize = math.Clamp(1400 + skullDelta * 1600, 1400, 3000)
                    
                    -- play local head-hit tinnitus for victim only
                    targetPlayer:PlayCustomTinnitus("headhit.mp3")

                    net.Start("headtrauma_flash")
                        net.WriteVector(worldPos)
                        net.WriteFloat(flashTime)
                        net.WriteInt(flashSize, 20)
                    net.Send(targetPlayer)
				end
			end
		end
	elseif org.isPly then
		-- Check tinnitus management even without new damage (for healing)
		local targetPlayer = org.owner
		if IsValid(org.owner.FakeRagdoll) then
			local ragdoll = org.owner.FakeRagdoll
			if IsValid(ragdoll.ply) then
				targetPlayer = ragdoll.ply
			end
		end
		
		if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
			manageTinnitusSound(org, targetPlayer)
		end
	end

    -- chance to injure an eye from nearby head damage
    local eyeChance = 0
    if dmgInfo:IsDamageType(DMG_SLASH) then
        eyeChance = 45 -- bump: slashes more often catch an eye
    elseif dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT) then
        eyeChance = 35 -- bump bullets/buckshot
    elseif dmgInfo:IsDamageType(DMG_CLUB) or dmgInfo:IsDamageType(DMG_GENERIC) or dmgInfo:IsDamageType(DMG_CRUSH) then
        eyeChance = 12 -- bump blunt head damage chance
    end

    if eyeChance > 0 and math.random(100) <= eyeChance then
        local which = (math.random(2) == 1) and "eyeL" or "eyeR"
        local eyeFunc = hg.organism.input_list[which]
        if eyeFunc then eyeFunc(org, 1, dmg, dmgInfo) end
    end

	return result,vecrand
end

local ribs = {
	"MY CHEST... SNAPPED",
	"SOMETHING SNAPPED IN MY TORSO",
	"THERE'S SOMETHING SHARP IN MY CHEST...",
	"I FEEL SOMETHING SHARP IN MY TORSO",
}

input_list.chest = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet)	
	local oldDmg = org.chest

	if dmgInfo:IsDamageType(DMG_SLASH+DMG_BULLET+DMG_BUCKSHOT) and math.random(5) == 1 then return 0, vector_origin end --random chance it passed through ribs

	local result, vecrand = damageBone(org, 0.1, dmg / 4, dmgInfo, "chest", boneindex, dir, hit, ricochet, true)
	
	hg.AddHarmToAttacker(dmgInfo, (org.chest - oldDmg) * 3, "Ribs bone damage harm")

	-- Apply enhanced pain system for chest damage
	if hg.organism.enhancedPain then
		hg.organism.enhancedPain.applyPain(org, dmg, dmgInfo, "chest", false)
	else
		-- Fallback to original pain system
		org.painadd = org.painadd + dmg * 1
	end
	org.shock = org.shock + dmg * 1

	if org.isPly and (not org.brokenribs or (org.brokenribs ~= math.Round(org.chest * 4))) then
		org.brokenribs = math.Round(org.chest * 4)
		
		if org.brokenribs > 0 then
			if !hasNewThoughts(org) then org.owner:Notify(ribs[math.random(#ribs)], 5, "ribs", 4) end
			sendThought(org, "You broke " .. org.brokenribs .. " ribs.", "thought_ribs", 3, Color(255, 210, 210))

			org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)

			return math.min(0, result)
		end
	end

	return result * 0.5, vecrand
end

input_list.pelvis = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet)
	local oldDmg = org.pelvis
	-- Apply enhanced pain system for pelvis damage
	if hg.organism.enhancedPain then
		hg.organism.enhancedPain.applyPain(org, dmg, dmgInfo, "pelvis", false)
	else
		-- Fallback to original pain system
		org.painadd = org.painadd + dmg * 1
	end
	org.shock = org.shock + dmg * 1

	local result = damageBone(org, bone, dmg * 0.5, dmgInfo, "pelvis", boneindex, dir, hit, ricochet)
	
	hg.AddHarmToAttacker(dmgInfo, (org.pelvis - oldDmg) / 2, "Pelvis bone damage harm")

	if org.isPly and org.pelvis == 1 then
		//org.owner:Notify("My pelvis is agonizingly hurting.", true, "pelvis", 4)
	end

	return result
end

input_list.rarmup = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return arms(org, bone * 1.25, dmg, dmgInfo, "rarm", boneindex, dir, hit, ricochet) end
input_list.rarmlow = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return arms(org, bone * 1.25, dmg, dmgInfo, "rarm", boneindex, dir, hit, ricochet) end
input_list.larmup = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return arms(org, bone * 1.25, dmg, dmgInfo, "larm", boneindex, dir, hit, ricochet) end
input_list.larmlow = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return arms(org, bone * 1.25, dmg, dmgInfo, "larm", boneindex, dir, hit, ricochet) end

input_list.rlegup = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return legs(org, bone * 1.25, dmg, dmgInfo, "rleg", boneindex, dir, hit, ricochet) end
input_list.rleglow = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return legs(org, bone * 1.25, dmg, dmgInfo, "rleg", boneindex, dir, hit, ricochet) end
input_list.llegup = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return legs(org, bone * 1.25, dmg, dmgInfo, "lleg", boneindex, dir, hit, ricochet) end
input_list.lleglow = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return legs(org, bone * 1.25, dmg, dmgInfo, "lleg", boneindex, dir, hit, ricochet) end
input_list.spine1 = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return spine(org, bone, dmg, dmgInfo, 1, boneindex, dir, hit, ricochet) end
input_list.spine2 = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return spine(org, bone, dmg, dmgInfo, 2, boneindex, dir, hit, ricochet) end
input_list.spine3 = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return spine(org, bone, dmg, dmgInfo, 3, boneindex, dir, hit, ricochet) end

-- Debug console commands for testing head trauma system
if SERVER then
	concommand.Add("hg_test_tinnitus", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		
		-- Test short tinnitus using PlayCustomTinnitus (victim only)
		ply:PlayCustomTinnitus("tinnitus.wav")
		
		-- Test long tinnitus
		timer.Simple(3, function()
			if IsValid(ply) then
				ply:PlayCustomTinnitus("tinnituslong.wav")
			end
		end)
		
		ply:ChatPrint("Testing custom tinnitus sounds - check if you hear tinnitus.wav and tinnituslong.wav")
	end)
	
	concommand.Add("hg_test_direct_sound", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		
		-- Test PlayCustomTinnitus (victim only) to verify sound files work
		ply:PlayCustomTinnitus("tinnitus.wav")
		
		-- Test with long tinnitus
		timer.Simple(2, function()
			if IsValid(ply) then
				ply:PlayCustomTinnitus("tinnituslong.wav")
			end
		end)
		
		ply:ChatPrint("Testing direct sound playback - check if you hear sounds")
	end)
	
	concommand.Add("hg_test_skull_damage", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if not ply.organism then 
			ply:ChatPrint("No organism found!")
			return 
		end
		
		local damage = tonumber(args[1]) or 0.5
		
		-- Simulate skull damage
		local oldSkull = ply.organism.skull
		ply.organism.skull = math.min(ply.organism.skull + damage, 1)
		
		-- Trigger skull damage function manually
		local dmgInfo = DamageInfo()
		dmgInfo:SetDamage(damage)
		input_list.skull(ply.organism, 0.25, damage, dmgInfo, 0, Vector(0,0,1), Vector(0,0,0), false)
		
		ply:ChatPrint("Simulated skull damage: " .. damage .. " - Current skull health: " .. (1 - ply.organism.skull) * 100 .. "% - Disorientation: " .. ply.organism.disorientation)
	end)
	
	concommand.Add("hg_reset_head_trauma", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if not ply.organism then 
			ply:ChatPrint("No organism found!")
			return 
		end
		
		-- Reset head trauma
		ply.organism.skull = 0
		ply.organism.jaw = 0
		ply.organism.disorientation = 0
		ply.organism.tinnitusLongPlaying = false
		
		-- Remove tinnitus timer
		timer.Remove("TinnitusCheck_" .. ply:SteamID64())
		
		ply:ChatPrint("Head trauma reset - skull and jaw healed, disorientation cleared")
	end)
	
	-- Hook for player death to stop tinnitus sounds
	hook.Add("PlayerDeath", "StopTinnitusOnDeath", function(victim, inflictor, attacker)
		if IsValid(victim) and victim:IsPlayer() then
			-- Stop custom tinnitus sounds
			victim:StopCustomTinnitus()
			
			-- Clean up tinnitus timers
			timer.Remove("TinnitusCheck_" .. victim:SteamID64())
			timer.Remove("TinnitusDisorient_" .. victim:SteamID64())
			
			-- Reset tinnitus state and cleanup gruesome accident data if organism exists
			if victim.organism then
				cleanupGruesomeAccident(victim.organism)
				victim.organism.tinnitusLongPlaying = false
			end
		end
	end)
	
	-- Hook for player spawn to stop tinnitus sounds as a second check
	hook.Add("PlayerSpawn", "StopTinnitusOnSpawn", function(ply)
		if IsValid(ply) and ply:IsPlayer() then
			-- Stop custom tinnitus sounds
			ply:StopCustomTinnitus()
			
			-- Clean up tinnitus timers
			timer.Remove("TinnitusCheck_" .. ply:SteamID64())
			timer.Remove("TinnitusDisorient_" .. ply:SteamID64())
			
			-- Reset tinnitus state and cleanup gruesome accident data if organism exists
			if ply.organism then
				cleanupGruesomeAccident(ply.organism)
				ply.organism.tinnitusLongPlaying = false
			end
		end
	end)
end

input_list.skull = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet)
    local oldDmg = org.skull
    local isBullet = dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT)
    local isSlash = dmgInfo:IsDamageType(DMG_SLASH)

    if isSlash then
        dmg = dmg * 0.6 -- slash: skull resists more
    end

    local boneMul = isSlash and 0.35 or 0.25
    local result, vecrand = damageBone(org, boneMul, dmg, dmgInfo, "skull", boneindex, dir, hit, ricochet)

	hg.AddHarmToAttacker(dmgInfo, (org.skull - oldDmg) * 4, "Skull bone damage harm")

    if org.skull == 1 then
        -- bullet: softer shock on fully broken skull
        org.shock = org.shock + (isBullet and dmg * 20 or dmg * 40)
        org.avgpain = org.avgpain + dmg * 30

		if oldDmg != 1 then 
			org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)
			-- Play flesh sound when skull is fully damaged (open skull exposes brain)
			org.owner:EmitSound("zcitysnd/player/footsteps/flesh"..math.random(1, 9)..".wav", 75, math.random(95, 120), 1, CHAN_AUTO)
			-- Play skull opening sound when skull is broken
			org.owner:EmitSound("gore/skullopen"..math.random(1, 3)..".wav", 75, math.random(95, 110), 1, CHAN_AUTO, 0, 0, 175)
		end
	end

    org.shock = org.shock + (isBullet and dmg * 2 or dmg * 3)

    if isSlash then
        dmgInfo:ScaleDamage(0.85) -- extra reduction vs slashes
    end

	org.brain = math.min(org.brain + (math.random(10) == 1 and dmg * 0.05 or 0), 1)
	
	if (org.skull - oldDmg) > 0.6 then
		org.brain = math.min(org.brain + 0.1, 1)
	end

	if dmg > 0.4 then
		if org.isPly then
			timer.Simple(0, function()
				hg.LightStunPlayer(org.owner,1 + dmg)
			end)
		end
	end
	
    -- bullet: reduce heavy shock spike
    org.shock = org.shock + (isBullet and (dmg > 1 and 35 or dmg * 6) or (dmg > 1 and 50 or dmg * 10))

	if org.skull == 1 then
		if org.isPly then
			//org.owner:Notify(huyasd["skull"],true,"skull",4)
		end

		if dir then
			net.Start("hg_bloodimpact")
			net.WriteVector(dmgInfo:GetDamagePosition())
			net.WriteVector(dir / 10)
			net.WriteFloat(3)
			net.WriteInt(1,8)
			net.Broadcast()
			-- Play flesh sound when skull damage causes blood impact (brain exposed)

			org.owner:EmitSound("zcitysnd/player/footsteps/flesh"..math.random(1, 9)..".wav", 75, math.random(95, 120), 1, CHAN_AUTO)
		end
	end

    -- Enhanced head trauma disorientation system for skull damage
    if (org.skull - oldDmg) > 0.08 then -- Increased threshold from 0.02 to 0.08
        -- Skull gives more disorientation than jaw - NERFED for balance (1.2x multiplier, max 1.5)
        local disorientationAdd = math.min(dmg * 1.2, 1.5)
        org.disorientation = math.min(org.disorientation + disorientationAdd, 1.5)

        -- directional melee flash and fallback flash during skull trauma
        if org.isPly then
            local tp = org.owner
            if IsValid(org.owner.FakeRagdoll) then
                local ragdoll = org.owner.FakeRagdoll
                if IsValid(ragdoll.ply) then
                    tp = ragdoll.ply
                end
            end
            if IsValid(tp) and tp:IsPlayer() then
                local skullDelta = math.max(org.skull - oldDmg, 0)
                local baseFlashTime = math.Clamp(0.3 + skullDelta * 0.9, 0.3, 1.2)
                local baseFlashSize = math.Clamp(1400 + skullDelta * 1600, 1400, 3000)

                -- melee to skull: club, slash, crush (fists)
                if dmgInfo:IsDamageType(DMG_CLUB) or dmgInfo:IsDamageType(DMG_SLASH) or dmgInfo:IsDamageType(DMG_CRUSH) then
                    local eyePos = tp:EyePos()
                    local ang = tp:EyeAngles()
                    local incomingPos = dmgInfo:GetDamagePosition()
                    local incDir = (incomingPos - eyePos):GetNormalized()
                    local dotRight = ang:Right():Dot(incDir)
                    -- scale offset by dot to keep flashes nearer center
                    local offset = ang:Right() * (dotRight * 160)
                    local worldPos = eyePos + offset + ang:Forward() * 16

                    tp.HeadDisorientFlashCooldown = tp.HeadDisorientFlashCooldown or 0
                    if tp.HeadDisorientFlashCooldown < CurTime() then
                        net.Start("headtrauma_flash")
                            net.WriteVector(worldPos)
                            net.WriteFloat(baseFlashTime)
                            net.WriteInt(baseFlashSize, 20)
                        net.Send(tp)
                        -- local tinnitus ping
                        tp:PlayCustomTinnitus("headhit.mp3")
                        tp.HeadDisorientFlashCooldown = CurTime() + 0.2
                    end
                end

                -- fallback flash on disorientation increase
                if disorientationAdd > 0.05 then
                    local eyePos2 = tp:EyePos()
                    local ang2 = tp:EyeAngles()
                    local worldPos2 = eyePos2 + ang2:Forward() * 16

                    tp.HeadDisorientFlashCooldown = tp.HeadDisorientFlashCooldown or 0
                    if tp.HeadDisorientFlashCooldown < CurTime() then
                        net.Start("headtrauma_flash")
                            net.WriteVector(worldPos2)
                            net.WriteFloat(baseFlashTime)
                            net.WriteInt(baseFlashSize, 20)
                        net.Send(tp)
                        -- local tinnitus ping
                        tp:PlayCustomTinnitus("headhit.mp3")
                        tp.HeadDisorientFlashCooldown = CurTime() + 0.2
                    end
                end
            end
        end
		
		-- Play tinnitus sound for head trauma (only to the victim) with damage and chance requirements
		if org.isPly and disorientationAdd > 0.05 and shouldTriggerTinnitus(dmgInfo, dmg) then
			-- Get the actual player entity (handle ragdoll case)
			local targetPlayer = org.owner
			if IsValid(org.owner.FakeRagdoll) then
				-- If player is ragdolled, find the real player
				local ragdoll = org.owner.FakeRagdoll
				if IsValid(ragdoll.ply) then
					targetPlayer = ragdoll.ply
				end
			end
			
			if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
				-- Debug print for tinnitus trigger
				-- Play custom tinnitus sound only to victim
				targetPlayer:PlayCustomTinnitus("tinnitus.wav")
				
				-- Manage long tinnitus loop for low skull health
				manageTinnitusSound(org, targetPlayer)
			end
		end
	elseif org.isPly then
		-- Check tinnitus management even without new damage (for healing)
		local targetPlayer = org.owner
		if IsValid(org.owner.FakeRagdoll) then
			local ragdoll = org.owner.FakeRagdoll
			if IsValid(ragdoll.ply) then
				targetPlayer = ragdoll.ply
			end
		end
		
		if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
			manageTinnitusSound(org, targetPlayer)
		end
	end

    -- chance to injure an eye from nearby head damage
    local eyeChance = 0
    if dmgInfo:IsDamageType(DMG_SLASH) then
        eyeChance = 30 -- bump: nearby slash causing eye injury
    elseif dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT) then
        eyeChance = 20 -- bump bullets/buckshot
    elseif dmgInfo:IsDamageType(DMG_CLUB) or dmgInfo:IsDamageType(DMG_GENERIC) or dmgInfo:IsDamageType(DMG_CRUSH) then
        eyeChance = 8 -- bump blunt
    end

    if eyeChance > 0 and math.random(100) <= eyeChance then
        local which = (math.random(2) == 1) and "eyeL" or "eyeR"
        local eyeFunc = hg.organism.input_list[which]
        if eyeFunc then eyeFunc(org, 1, dmg, dmgInfo) end
    end

	return result,vecrand
end

local ribs = {
	"MY CHEST... SNAPPED",
	"SOMETHING SNAPPED IN MY TORSO",
	"THERE'S SOMETHING SHARP IN MY CHEST...",
	"I FEEL SOMETHING SHARP IN MY TORSO",
}

input_list.chest = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet)	
	local oldDmg = org.chest

	if dmgInfo:IsDamageType(DMG_SLASH+DMG_BULLET+DMG_BUCKSHOT) and math.random(5) == 1 then return 0, vector_origin end --random chance it passed through ribs

	local result, vecrand = damageBone(org, 0.1, dmg / 4, dmgInfo, "chest", boneindex, dir, hit, ricochet, true)
	
	hg.AddHarmToAttacker(dmgInfo, (org.chest - oldDmg) * 3, "Ribs bone damage harm")

	-- Apply enhanced pain system for chest damage
	if hg.organism.enhancedPain then
		hg.organism.enhancedPain.applyPain(org, dmg, dmgInfo, "chest", false)
	else
		-- Fallback to original pain system
		org.painadd = org.painadd + dmg * 1
	end
	org.shock = org.shock + dmg * 1

	if org.isPly and (not org.brokenribs or (org.brokenribs ~= math.Round(org.chest * 4))) then
		org.brokenribs = math.Round(org.chest * 4)
		
		if org.brokenribs > 0 then
			if !hasNewThoughts(org) then org.owner:Notify(ribs[math.random(#ribs)], 5, "ribs", 4) end
			sendThought(org, "You broke " .. org.brokenribs .. " ribs.", "thought_ribs", 3, Color(255, 210, 210))

			org.owner:EmitSound("bones/bone"..math.random(8)..".mp3", 75, 100, 1, CHAN_AUTO)

			return math.min(0, result)
		end
	end

	return result * 0.5, vecrand
end

input_list.pelvis = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet)
	local oldDmg = org.pelvis
	-- Apply enhanced pain system for pelvis damage
	if hg.organism.enhancedPain then
		hg.organism.enhancedPain.applyPain(org, dmg, dmgInfo, "pelvis", false)
	else
		-- Fallback to original pain system
		org.painadd = org.painadd + dmg * 1
	end
	org.shock = org.shock + dmg * 1

	local result = damageBone(org, bone, dmg * 0.5, dmgInfo, "pelvis", boneindex, dir, hit, ricochet)
	
	hg.AddHarmToAttacker(dmgInfo, (org.pelvis - oldDmg) / 2, "Pelvis bone damage harm")

	if org.isPly and org.pelvis == 1 then
		//org.owner:Notify("My pelvis is agonizingly hurting.", true, "pelvis", 4)
	end

	return result
end

input_list.rarmup = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return arms(org, bone * 1.25, dmg, dmgInfo, "rarm", boneindex, dir, hit, ricochet) end
input_list.rarmlow = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return arms(org, bone * 1.25, dmg, dmgInfo, "rarm", boneindex, dir, hit, ricochet) end
input_list.larmup = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return arms(org, bone * 1.25, dmg, dmgInfo, "larm", boneindex, dir, hit, ricochet) end
input_list.larmlow = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return arms(org, bone * 1.25, dmg, dmgInfo, "larm", boneindex, dir, hit, ricochet) end

input_list.rlegup = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return legs(org, bone * 1.25, dmg, dmgInfo, "rleg", boneindex, dir, hit, ricochet) end
input_list.rleglow = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return legs(org, bone * 1.25, dmg, dmgInfo, "rleg", boneindex, dir, hit, ricochet) end
input_list.llegup = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return legs(org, bone * 1.25, dmg, dmgInfo, "lleg", boneindex, dir, hit, ricochet) end
input_list.lleglow = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return legs(org, bone * 1.25, dmg, dmgInfo, "lleg", boneindex, dir, hit, ricochet) end
input_list.spine1 = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return spine(org, bone, dmg, dmgInfo, 1, boneindex, dir, hit, ricochet) end
input_list.spine2 = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return spine(org, bone, dmg, dmgInfo, 2, boneindex, dir, hit, ricochet) end
input_list.spine3 = function(org, bone, dmg, dmgInfo, boneindex, dir, hit, ricochet) return spine(org, bone, dmg, dmgInfo, 3, boneindex, dir, hit, ricochet) end

-- Debug console commands for testing head trauma system
if SERVER then
	concommand.Add("hg_test_tinnitus", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		
		-- Test short tinnitus using PlayCustomTinnitus (victim only)
		ply:PlayCustomTinnitus("tinnitus.wav")
		
		-- Test long tinnitus
		timer.Simple(3, function()
			if IsValid(ply) then
				ply:PlayCustomTinnitus("tinnituslong.wav")
			end
		end)
		
		ply:ChatPrint("Testing custom tinnitus sounds - check if you hear tinnitus.wav and tinnituslong.wav")
	end)
	
	concommand.Add("hg_test_direct_sound", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		
		-- Test PlayCustomTinnitus (victim only) to verify sound files work
		ply:PlayCustomTinnitus("tinnitus.wav")
		
		-- Test with long tinnitus
		timer.Simple(2, function()
			if IsValid(ply) then
				ply:PlayCustomTinnitus("tinnituslong.wav")
			end
		end)
		
		ply:ChatPrint("Testing direct sound playback - check if you hear sounds")
	end)
	
	concommand.Add("hg_test_skull_damage", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if not ply.organism then 
			ply:ChatPrint("No organism found!")
			return 
		end
		
		local damage = tonumber(args[1]) or 0.5
		
		-- Simulate skull damage
		local oldSkull = ply.organism.skull
		ply.organism.skull = math.min(ply.organism.skull + damage, 1)
		
		-- Trigger skull damage function manually
		local dmgInfo = DamageInfo()
		dmgInfo:SetDamage(damage)
		input_list.skull(ply.organism, 0.25, damage, dmgInfo, 0, Vector(0,0,1), Vector(0,0,0), false)
		
		ply:ChatPrint("Simulated skull damage: " .. damage .. " - Current skull health: " .. (1 - ply.organism.skull) * 100 .. "% - Disorientation: " .. ply.organism.disorientation)
	end)
	
	concommand.Add("hg_reset_head_trauma", function(ply, cmd, args)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if not ply.organism then 
			ply:ChatPrint("No organism found!")
			return 
		end
		
		-- Reset head trauma
		ply.organism.skull = 0
		ply.organism.jaw = 0
		ply.organism.disorientation = 0
		ply.organism.tinnitusLongPlaying = false
		
		-- Remove tinnitus timer
		timer.Remove("TinnitusCheck_" .. ply:SteamID64())
		
		ply:ChatPrint("Head trauma reset - skull and jaw healed, disorientation cleared")
	end)
	
	-- Hook for player death to stop tinnitus sounds
	hook.Add("PlayerDeath", "StopTinnitusOnDeath", function(victim, inflictor, attacker)
		if IsValid(victim) and victim:IsPlayer() then
			-- Stop custom tinnitus sounds
			victim:StopCustomTinnitus()
			
			-- Clean up tinnitus timers
			timer.Remove("TinnitusCheck_" .. victim:SteamID64())
			timer.Remove("TinnitusDisorient_" .. victim:SteamID64())
			
			-- Reset tinnitus state if organism exists
			if victim.organism then
				victim.organism.tinnitusLongPlaying = false
			end
		end
	end)
	
	-- Hook for player spawn to stop tinnitus sounds as a second check
	hook.Add("PlayerSpawn", "StopTinnitusOnSpawn", function(ply)
		if IsValid(ply) and ply:IsPlayer() then
			-- Stop custom tinnitus sounds
			ply:StopCustomTinnitus()
			
			-- Clean up tinnitus timers
			timer.Remove("TinnitusCheck_" .. ply:SteamID64())
			timer.Remove("TinnitusDisorient_" .. ply:SteamID64())
			
			-- Reset tinnitus state if organism exists
			if ply.organism then
				ply.organism.tinnitusLongPlaying = false
			end
		end
	end)
end

-- Z-City compatibility aliases (Z-City uses *down, MeleeCity uses *low)
input_list.rarmdown = input_list.rarmlow
input_list.larmdown = input_list.larmlow
input_list.rlegdown = input_list.rleglow
input_list.llegdown = input_list.lleglow

