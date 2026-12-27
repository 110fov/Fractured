ENT.Type = "anim"
ENT.Base = "ent_hg_grenade"
ENT.PrintName = "Sulfuric Acid Jar"
ENT.Category = "ZCity Other"
ENT.Spawnable = false
ENT.AdminOnly = true

ENT.Model = "models/props_lab/jar01b.mdl"

-- Safety fuse: if the jar never hits anything hard enough it still shatters.
ENT.timeToBoom = 1.2

-- No spoon/frag grenade bits on a glass jar.
ENT.NotSpoon = true
ENT.NoFrag = true

-- Acid puddle config
ENT.AcidRadius = 160
ENT.AcidDamage = 3        -- per tick
ENT.AcidTick = 0.5        -- seconds between ticks
ENT.AcidLife = 20         -- seconds the puddle stays
ENT.BreakSpeed = 80       -- impact speed that shatters the jar
