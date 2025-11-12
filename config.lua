Config = {}

------------------------------------------------------------------------------------------------------
-- ZOMBIES
------------------------------------------------------------------------------------------------------

Config.MaxDensity = 0.8

Config.ZombieTypes = {

    normal = {
        models = {
            "a_f_y_juggalo_01"
        },
        damage = 10,
        armor = 0,
        speed = 2.0,
        ragdollChance = 1,
        clipsets = {"move_m@drunk@verydrunk"},
        sound = "normal.ogg",
        special = nil,
        density = 0.1,

        loot = {
            {item = 'water',   min = 1, max = 2, chance = 30},
            {item = 'bandage', min = 1, max = 1, chance = 20},
        }
    },

    fast = {
        models = {
            "a_m_m_eastsa_02"
        },
        damage = 8,
        armor = 0,
        speed = 3.0,
        ragdollChance = 1,
        clipsets = {"move_m@drunk@verydrunk"},
        sound = "fast.ogg",
        special = nil,
        density = 0.1,

        loot = {
            {item = 'water',   min = 1, max = 2, chance = 30},
            {item = 'bandage', min = 1, max = 1, chance = 20},
        }
    },

    tank = {
        models = {
            "a_m_m_og_boss_01"
        },
        damage = 20,
        armor = 200,
        speed = 1.0,
        ragdollChance = 1,
        clipsets = {"move_m@drunk@verydrunk"},
        sound = "tank.ogg",
        special = nil,
        density = 0.1,

        loot = {
            {item = 'water',   min = 1, max = 2, chance = 30},
            {item = 'bandage', min = 1, max = 1, chance = 20},
        }
    },

    psycho = {
        models = { 
            "s_m_y_prisoner_01" 
        },
        damage = 1,
        armor = 0,
        speed = 0.0,
        ragdollChance = 50,
        clipsets = {"move_m@drunk@verydrunk"},
        sound = "psycho.ogg",
        special = "psycho",
        teleport_interval = 500000,
        force_application_interval = 5000000,
        density = 0.1,

        loot = {
            {item = 'water',   min = 1, max = 2, chance = 30},
            {item = 'bandage', min = 1, max = 1, chance = 20},
        }
    },

    explosive = {
        models = {
            "a_m_m_farmer_01"
        },
        damage = 25,
        armor = 0,
        speed = 2.0,
        ragdollChance = 1,
        clipsets = {"move_m@drunk@verydrunk"},
        sound = "explosive.ogg",
        special = "explosive",
        explosion_radius = 3.0,
        explodeDamage = 40,
        density = 0.1,

        loot = {
            {item = 'water',   min = 1, max = 2, chance = 30},
            {item = 'bandage', min = 1, max = 1, chance = 20},
        }
    },

    toxic = {
        models = { 
            "a_m_m_salton_02" 
        },
        damage = 5,
        armor = 0,
        speed = 2.0,
        ragdollChance = 1,
        clipsets = {"move_m@drunk@verydrunk"},
        sound = "smoke.ogg",
        special = "smoke",
        smoke_duration = 3000,
        smoke_interval = 5000,
        density = 0.1,

        loot = {
            {item = 'water',   min = 1, max = 2, chance = 30},
            {item = 'bandage', min = 1, max = 1, chance = 20},
        }
    },

    electric = {
        models = { 
            "a_m_m_tennis_01" 
        },
        damage = 10,
        armor = 0,
        speed = 2.0,
        ragdollChance = 1,
        clipsets = {"move_m@drunk@verydrunk"},
        sound = "electric.ogg",
        special = "electric",
        electric_duration = 1000,
        electric_interval = 5000,
        electricDamage = 20,
        density = 0.1,

        loot = {
            {item = 'water',   min = 1, max = 2, chance = 30},
            {item = 'bandage', min = 1, max = 1, chance = 20},
        }
    },

    jumper = {
        models = {
            "a_m_m_beach_01"
        },
        damage = 15,
        armor = 0,
        speed = 2.5,
        ragdollChance = 1,
        clipsets = {"move_m@drunk@verydrunk"},
        sound = "super_jump.ogg",
        special = "super_jump",
        jump_interval = 5000,
        density = 0.1,

        loot = {
            {item = 'water',   min = 1, max = 2, chance = 30},
            {item = 'bandage', min = 1, max = 1, chance = 20},
        }
    }
}

------------------------------------------------------------------------------------------------------
-- ZOMBIES | GENERAL SETTINGS
------------------------------------------------------------------------------------------------------

-- Lvl  ----------------------------------------------------------------------------------------------
Config.ZombieLevels = {
    [1] = { extraHealth = 0,   extraArmor = 0,   extraSpeed = 0.0,  extraDamage = 0 },
    [2] = { extraHealth = 50,  extraArmor = 20,  extraSpeed = 0.2,  extraDamage = 5 },
    [3] = { extraHealth = 100, extraArmor = 50,  extraSpeed = 0.5,  extraDamage = 10 }
}

Config.MinZombieLevel = 1
Config.MaxZombieLevel = 2

Config.ShowZombieHealthBar = true
Config.ShowZombieLevel = false

-- Infection -----------------------------------------------------------------------------------------
Config.Infection = {
    chance = 10, -- % to be infected by zombie (30%)
    duration = 60, -- How long will it be
    cureItem = "cureitem", -- Cure item name
    visualEffect = "dying",  -- Visual effect (TimeCycleModifier)
    visualTransitionStep = 0.05,
    visualTransitionDelay = 100,
    coughAnimation = {
        dict = "timetable@gardener@smoking_joint",
        anim = "idle_cough",
        duration = 3000,
        flag = 49,
        interval = 10000
    },
    DamagePerInterval = 15, -- How much health will be reduced by timelapse.
    DamageInterval = 10000 -- Timelapse
}

-- Zombie Blips ---------------------------------------------------------------------------------------
Config.ShowZombieBlips = true
Config.ZombieBlipRadius = 80.0
Config.ZombieBlip = {
    Sprite = 630, -- Icon
    Colour = 1,
    Scale = 0.9,
    Name = "Zombie"
}

-- Spawn ----------------------------------------------------------------------------------------------
Config.SpawnRadius = 50.0
Config.ZombieAttackInterval = 1000
Config.DespawnTime = 180000
Config.MaxZombiesPerPlayer = 5

-- Eating ---------------------------------------------------------------------------------------------
Config.EatingDistance = 1.0

-- Vehicles -------------------------------------------------------------------------------------------
Config.ZombiesCanPullOut = false -- Zombies can pull out players from vehicle
Config.PullOutChance = 50 -- How probably is
Config.VehicleDamageOnAttack = 25
Config.VehicleAttackDistance = 1.5  -- Distance to get vehicle damage by zombies around
Config.VehiclePullOutDistance = 3.0
Config.PushForce = 2.0 -- Push force for vehicle by zombies
Config.DistanceTarget = 5.0

-- Vision ---------------------------------------------------------------------------------------------
Config.DayVisionDistance = 80.0
Config.NightVisionDistance = 40.0
Config.SearchTime = 10000

-- Audio ----------------------------------------------------------------------------------------------
Config.HearingRadius = 250.0 -- General hearing distance by zombies
Config.NoiseMemoryTime = 15000 -- How long zombies will remember your last location
Config.FootstepsNoiseRadius = 30.0
Config.VehicleHighSpeedNoise = 100.0
Config.VehicleSpeedThreshold = 15.0 -- m/s | If you are up this, it will be detected as vehicle noise
Config.ClaxonNoiseRadius = 80.0
Config.CollisionNoiseRadius = 120.0
Config.CollisionSpeedDrop = 10.0 -- If you are up this, it will be detected as vehicle colision noise
Config.AttackRadius = 500.0 -- If one zombie is under attack by players, zombies around this radius will detect you

------------------------------------------------------------------------------------------------------
-- LOOT SETTINGS
------------------------------------------------------------------------------------------------------
Config.EnableZombieLoot = true

Config.LootMode = "zombie" -- Loot mode: "global" or "zombie"

Config.LootKey = 38 -- E = 38 on GTA KeyMapping
Config.LootDistance = 4.0

Config.ZombieLootItems = {
    {item = 'ammo-9', min = 1, max = 3, chance = 50}
}

------------------------------------------------------------------------------------------------------
-- PROP LOOT
------------------------------------------------------------------------------------------------------
Config.LootKey = 38 -- E

Config.PropLoot = {
    ["prop_dumpster_01a"] = {
        cooldown = 60,
        globalMin = 1,
        globalMax = 3,
        items = {
            { item = 'water', chance = 50, min = 1, max = 2 },
            { item = 'bread', chance = 30, min = 1, max = 1 },
            { item = 'rubber', chance = 20, min = 1, max = 3 },
        }
    },

    -- Add more here
}

------------------------------------------------------------------------------------------------------
-- SAFEZONES & REDZONES
------------------------------------------------------------------------------------------------------
Config.SpawnZoneMode = "global"  -- Spawn zones mode: "global" o "zombie"

-- Blips ---------------------------------------------------------------------------------------------

Config.ShowRedZoneBlips = true

Config.RedZoneBlip = {
    Sprite = 310,
    Colour = 1,
    Scale = 1.0,
    Name = "Redzone"
}

Config.ShowSafeZoneBlips = true

Config.SafeZoneBlip = {
    Sprite = 305,
    Colour = 2,
    Scale = 1.0,
    Name = "Safezone"
}

-- ZONES --------------------------------------------------------------------------------------------

Config.RedZones = {
    -- CIRCLE ZONE
    {
        id = "circle_zone_1",
        type = "circle", -- use "circle" to identify as a circle blip with its radius.
        coords = vector3(-1975.6323, -638.2188, 5.6892),
        radius = 120.0,
        zTypes = { "normal", "fast" },

        blip = {
            sprite = 310,
            colour = 1,
            scale  = 1.2,
            name   = "Zona Roja 1"
        }
    },

    -- ZONE POLYZONE
    {
        id = "poly_zone_1",
        type = "poly", -- use "poly" to identify as a custom zone by polyzone script
        points = {
            vector2(-1745.5881, -940.0174),
            vector2(-1809.3463, -970.5012),
            vector2(-1829.7374, -906.0463),
            vector2(-1781.0654, -867.1609)
        },
        minZ = -10.0,
        maxZ = 20.0,
        debug = true, -- Make Polyzone visible
        zTypes = { "toxic", "electric" },

        blip = {
            sprite = 310,
            colour = 3,
            scale  = 1.0,
            name   = "Zona Roja Poly"
        }
    }
}

Config.SafeZones = {
    -- CIRCLE ZONE
    {
        id = "safe_circle_1",
        type = "circle", -- use "circle" to identify as a circle blip with its radius.
        coords = vector3(-1832.7397, -797.3159, 6.9027),
        radius = 110.0,

        blip = {
            sprite = 305,
            colour = 2,
            scale  = 1.0,
            name   = "Safezone"
        }
    },

    -- ZONE POLYZONE
    {
        id = "safe_poly_1",
        type = "poly", -- use "poly" to identify as a custom zone by polyzone script
        points = {
            vector2(-47.1029, 34.9536),
            vector2(-23.9447, 26.2777),
            vector2(-4.8489, 61.1527),
            vector2(-36.1399, 74.5558) 
        },
        minZ = 60.0,
        maxZ = 100.0,
        debug = true, -- Make Polyzone visible
        blip = {
            sprite = 253,
            colour = 5,
            scale  = 1.0,
            name   = "PolySafeZone"
        }
    }
}

------------------------------------------------------------------------------------------------------
-- ZUPPORT TEAM
------------------------------------------------------------------------------------------------------

-- Zombies Relationship ------------------------------------------------------------------------------

Config.ZombieRelationshipGroup = "zombies" -- Name to identify the zombies group and config relationships

-- Allies Relationship -------------------------------------------------------------------------------
Config.Allies = {
    vehicleModel = "baller6",
    pedModels = {
        "cs_fbisuit_01",
        "s_m_m_fibsec_01",
        "s_f_y_cop_01"
    },
    weapons = {
        "WEAPON_PISTOL",
        "WEAPON_SPECIALCARBINE_MK2",
        "WEAPON_PUMPSHOTGUN"
    },
    SupportCooldown = 60000,
    maxAlliesInVehicle = 4,
    spawnRadius = 10.0,
    attackRange = 50.0,
    followDistance = 35.0,
    AllowAlliesRevive = true,
    relationshipGroup = "ALLIES"
}

------------------------------------------------------------------------------------------------------
-- ZOMBIE BOSSES
------------------------------------------------------------------------------------------------------
Config.BossBlips = true
Config.ShowBossZoneBlips = true
Config.BossRespawnCooldown = 60000
Config.BossCorpseLifetime = 120

Config.BossInfectionEnabled = false

Config.BossLoot = {
    distance  = 3.0,
    globalCooldown = 180,

    marker    = {
        type  = 27,
        scale = vec3(0.4,0.4,0.4),
        colour= {r = 200, g = 0, b = 0, a = 180}
    }
}

Config.BossZones = {
    -- CIRCLE ZONE
    {
        id = "boss_zone_1",
        type = "circle",
        coords = vector3(614.9282, -936.2230, 10.6631),
        radius = 80.0,
        model = "u_m_y_juggernaut_01",
        clipset = "MOVE_M@DRUNK@MODERATEDRUNK_HEAD_UP",
        health = 100000,
        armor = 1000,
        damage = 10,
        speed = 1.2,
        specialSound = "tank.ogg",
        special = "flameAura",
        abilityInterval = {min = 1000, max = 15000},
        maxBosses = 1,

        loot = {
            {item = 'goldbar',  min = 1, max = 3, chance = 70},
            {item = 'ammo-50',  min = 5, max = 8, chance = 50}
        },

        blip = {
            name = "Boss Zone",
            sprite = 310,
            colour = 1,
            scale = 1.0,
            bossSprite = 303,
            bossColour = 1,
            bossScale = 1.2,
            bossName = "Boss"
        }
    },

    -- ZONE POLY
    {
        id = "boss_zone_poly_1",
        type = "poly",
        points = {
            vector2(40.5319, 2.8175),
            vector2(-17.0917, 22.7232),
            vector2(-69.4557, -115.7497),
            vector2(68.5234, -169.9114)
        },
        minZ = 50.0,
        maxZ = 100.0,
        debug = true, -- Make Polyzone visible
        model = "u_m_y_mani",
        clipset = "MOVE_M@DRUNK@MODERATEDRUNK_HEAD_UP",
        health = 100,
        armor = 1000,
        damage = 10,
        speed = 1.2,
        specialSound = "tank.ogg",
        special = "flameAura",
        abilityInterval = {min = 1000, max = 15000},
        maxBosses = 1,

        loot = {
            {item = 'bread',  min = 1, max = 3, chance = 70},
            {item = 'ammo-50',  min = 5, max = 8, chance = 50}
        },

        blip = {
            name = "Boss Zone Poly",
            sprite = 310,
            colour = 5,
            scale = 1.0,
            bossSprite = 303,
            bossColour = 5,
            bossScale = 1.2,
            bossName = "Boss"
        }
    }
}