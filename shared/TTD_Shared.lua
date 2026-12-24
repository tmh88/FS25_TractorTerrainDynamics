-- TTD Shared Library v3.8
-- Author: WDmods (Ivan Weder)

--- INTEGRATION GUIDE FOR OTHER MODS (read-only)
-- HOW TO FIND TTD SHARED:
--   TTD is loaded in its own mod environment (FS25 isolates every mod).
--   g_TTD_Shared lives INSIDE that environment, NOT in _G.
--
--   _G["g_TTD_Shared"] is nil — do NOT use it.
--
--   Correct way (works in all cases):
--
--       local modName = "FS25_TractorTerrainDynamics"
--       local env = _G[modName]              -- mod environment of TTD
--       local TTD = env and env.g_TTD_Shared
--       if TTD == nil then
--           TTD = env and env.TTD_Shared     -- fallback: TTD_Shared is never nil'd
--       end
--       if TTD == nil then return end        -- TTD not loaded
--
--   If you support the beta build as well, scan g_modManager.mods for
--   names starting with "FS25_TTD" and try each one:
--
--       local candidates = { "FS25_TractorTerrainDynamics" }
--       if g_modManager and g_modManager.mods then
--           for _, mod in pairs(g_modManager.mods) do
--               if type(mod) == "table" and type(mod.modName) == "string"
--                   and string.sub(mod.modName, 1, 8) == "FS25_TTD" then
--                   candidates[#candidates + 1] = mod.modName
--               end
--           end
--       end
--       for _, name in ipairs(candidates) do
--           local env = _G[name]
--           if type(env) == "table" then
--               local TTD = env.g_TTD_Shared or env.TTD_Shared
--               if type(TTD) == "table" and type(TTD.getSharedData) == "function" then
--                   -- found
--               end
--           end
--       end
--
--   Why not _G["g_TTD_Shared"]?
--       FS25 gives every mod its own _ENV. Globals set inside TTD's
--       scripts (including g_TTD_Shared) are stored in TTD's _ENV,
--       reachable from outside only as _G[modName][key].
--       A bare _G["g_TTD_Shared"] returns nil.
--
-- HOW TO READ TTD DATA (recommended):

--       local modName = "FS25_TractorTerrainDynamics"
--       local env = _G[modName]
--       local TTD = env and (env.g_TTD_Shared or env.TTD_Shared)
--       if type(TTD) ~= "table" or type(TTD.getSharedData) ~= "function" then return end

--       local data = TTD.getSharedData(vehicle)
--       if data == nil then return end   -- vehicle is not TTD-managed

--       -- data.moisture      -- 0.0 .. 1.0   (LOCAL: per-vehicle, ground + terrain + state)
--       -- data.currentState  -- "field" / "natural" / "road" / "object" /
--       --                    -- "transitioning" / "unknown"
--       -- data.groundType    -- 0..16 (see TTD.GROUND_CONFIG)
--       -- data.onField       -- true / false
--       -- data.slip          -- 0.0 .. 1.0
--       -- data.sink          -- 0..100 (%)

--   LOCAL vs GLOBAL moisture:
--       getSharedData(vehicle).moisture  = LOCAL  (what physics uses)
--       TTD.Modules.MoistureInternal.getGlobalMoisture()
--                                        = GLOBAL (weather/time/season only)
--
--       Use LOCAL for anything tied to a vehicle (tire tracks, puddles,
--       wheel-based effects). Use GLOBAL only when no vehicle is nearby.

-- WHY getSharedData INSTEAD OF spec:
--   vehicle.spec_tractorTerrainDynamics.groundData.* and
--   vehicle.spec_tractorTerrainDynamics.currentTTDState are PUBLIC
--   facades. They MAY be overwritten by conflicting mods and TTD
--   does NOT read them for physics. getSharedData returns internal
--   locals which are never overwritten externally.

-- WHAT NOT TO DO:
--   Do NOT write into vehicle.spec_tractorTerrainDynamics.*
--     (groundData.moisture, currentTTDState, groundTypeValue, onField,
--      naturalFriction, naturalResistance, naturalRollingResistance).
--     TTD ignores them for physics. Writing fools other mods only.

--   Do NOT modify TTD.CONFIG / TTD.GROUND_CONFIG / TTD.NATURAL_FRICTION /
--   TTD.CALCULATION_CONSTANTS or any nested table.
--     These are read-only (deep-protected). Writing throws an error.
--     For per-vehicle tuning, use TTD_Profile (supported path).

--   Do NOT replace TTD.getSharedData or any TTD function.
--     The global table is read-only. Replacing throws an error.

-- OTHER READ-ONLY HELPERS:
--   TTD.getGroundConfig(groundType)  -> { name, grip, resistanceMultiplier, ... }
--   TTD.getVehicleRole(vehicle)      -> "puller" / "trailer" / "implement" / "unknown"
--   TTD.getChassisType(vehicle)      -> "standard" / "wide" / "tracks_80" / ...
--   TTD.isValidTTDVehicle(vehicle)   -> true / false

-- If you need something not listed here — request it, do not hack.
-- *********************************************************************************************************

TTD_Shared = {
    VERSION = "3.8",
    MOD_NAME = "TractorTerrainDynamics",
    CONFIG = {
        DIFFICULTY = "medium",
		SURFACE_MODE = "full",
        DEFORMATION_MODE = "on",

        DIFFICULTY_PRESETS = {
            easy = {
                label = "Easy",
                MOISTURE_MAX = 0.85,
                MIN_RADIUS_FACTOR = 0.85,
                TRAILER_MIN_RADIUS_FACTOR = 0.85,
                TRAILER_LOW_MIN_RADIUS_FACTOR = 0.82,
                FRICTION_MULTIPLIER = 1.1,
                RESISTANCE_MULTIPLIER = 0.7,
                ENGINE_LOAD_MULTIPLIER = 0.5,
                SLIP_MULTIPLIER = 0.7,
                PULLER_CHANGE_DOWN = 0.04,
                PULLER_CHANGE_UP = 0.20,
                DIG_SINK_RATE = 0.02,
                DIG_SINK_MAX = 0.35,
                DIG_SPEED_DEFAULT = 7.0,
                NATURAL_GRASS_DRY = 1.0,
                NATURAL_GRASS_WET = 0.9,
                NATURAL_DIRT_DRY = 1.0,
                NATURAL_DIRT_WET = 0.9,
                NATURAL_SAND_DRY = 1.0,
                NATURAL_SAND_WET = 0.85,
                NATURAL_GRAVEL_DRY = 1.0,
                NATURAL_GRAVEL_WET = 0.9,
            },
            medium = {
                label = "Medium",
                MOISTURE_MAX = 1.0,
                MIN_RADIUS_FACTOR = 0.75,
                TRAILER_MIN_RADIUS_FACTOR = 0.80,
                TRAILER_LOW_MIN_RADIUS_FACTOR = 0.75,
                FRICTION_MULTIPLIER = 0.9,
                RESISTANCE_MULTIPLIER = 1.2,
                ENGINE_LOAD_MULTIPLIER = 0.7,
                SLIP_MULTIPLIER = 1.0,
                PULLER_CHANGE_DOWN = 0.05,
                PULLER_CHANGE_UP = 0.15,
                DIG_SINK_RATE = 0.03,
                DIG_SINK_MAX = 0.45,
                DIG_SPEED_DEFAULT = 8.5,
                NATURAL_GRASS_DRY = 1.0,
                NATURAL_GRASS_WET = 0.75,
                NATURAL_DIRT_DRY = 1.0,
                NATURAL_DIRT_WET = 0.75,
                NATURAL_SAND_DRY = 1.0,
                NATURAL_SAND_WET = 0.7,
                NATURAL_GRAVEL_DRY = 1.0,
                NATURAL_GRAVEL_WET = 0.85,
            },
            hard = {
                label = "Hard",
                MOISTURE_MAX = 1.0,
                MIN_RADIUS_FACTOR = 0.65,
                TRAILER_MIN_RADIUS_FACTOR = 0.70,
                TRAILER_LOW_MIN_RADIUS_FACTOR = 0.65,
                FRICTION_MULTIPLIER = 0.75,
                RESISTANCE_MULTIPLIER = 1.7,
                ENGINE_LOAD_MULTIPLIER = 1.0,
                SLIP_MULTIPLIER = 1.3,
                PULLER_CHANGE_DOWN = 0.06,
                PULLER_CHANGE_UP = 0.12,
                DIG_SINK_RATE = 0.04,
                DIG_SINK_MAX = 0.55,
                DIG_SPEED_DEFAULT = 9.5,
                NATURAL_GRASS_DRY = 1.0,
                NATURAL_GRASS_WET = 0.6,
                NATURAL_DIRT_DRY = 1.0,
                NATURAL_DIRT_WET = 0.6,
                NATURAL_SAND_DRY = 1.0,
                NATURAL_SAND_WET = 0.55,
                NATURAL_GRAVEL_DRY = 1.0,
                NATURAL_GRAVEL_WET = 0.7,
            },
        },
        BASE_MOISTURE = 0.20,
        WHEEL_SINKING = {
            MIN_RADIUS_FACTOR = 0.75,
            TRAILER_MIN_RADIUS_FACTOR = 0.7,
            TRAILER_LOW_MIN_RADIUS_FACTOR = 0.65,
            MAX_RADIUS_FACTOR = 1.0,
            MIN_CHANGE = 0.0005,
			AXLE_BIAS = 0.10,
			DISP_FRONT_MULT = 0.5,
			DISP_MIN_SPEED = 0.5,
            PULLER = { CHANGE_DOWN = 0.025, CHANGE_UP = 0.25, RECOVERY_TIME_MS = 3000, GROUP_RECOVERY_ACCELERATION = 1.0, INDIVIDUAL_RECOVERY_SLOWDOWN = 0.3 },
            TRAILER = { CHANGE_DOWN = 0.025, CHANGE_UP = 0.25, RECOVERY_TIME_MS = 3000, GROUP_RECOVERY_ACCELERATION = 1.0, INDIVIDUAL_RECOVERY_SLOWDOWN = 0.5 },
            UYT_SLOWDOWN = 0.5,
            UYT_SLOWDOWN_TIME = 5000,
            SLIP_GEAR_THRESHOLD = 0.05,
            DIG_SPEED_DEFAULT = 5.0,
            DIG_SINK_RATE = 0.01,
            DIG_SINK_MAX = 0.40,
            CARGO_MASS_REF = 20000,
			TRACKS = { MIN_RADIUS_FACTOR = 0.90, TERRAIN_INFLUENCE = 0.3, MOISTURE_INFLUENCE = 0.4, DISP_SCALE_MULT = 0.5, DIG_MULT = 0.3, CHANGE_DOWN_MULT = 0.3, RECOVERY_SLOWDOWN = 1.0, },
            SINK_TERRAIN_HILL_MULT = 0.40,
            SINK_TERRAIN_ASYMMETRY_POW = 1.2,
			SINK_TERRAIN_DEPRESSION_MULT = 0.70,
			SINK_TERRAIN_HILL_MULT_IMPLEMENT = 0.20,
            SINK_TERRAIN_DEPRESSION_MULT_IMPLEMENT = 0.15,
		},
        FRICTION_PHYSICS = {
            PHYSICS_APPLICATION = {
                ROLLING_INTERP_SPEED = 1.0,
                FRICTION_INTERP_SPEED = 1.0,
                ROLLING_SLIP_FACTOR = 0.85,
                FRICTION_SLIP_FACTOR = 0.7,
                STIFFNESS_SLIP_FACTOR = 0.3,
                DAMPING_SLIP_FACTOR = 0.5,
                WET_FRICTION_REDUCTION = 0.85,
                MIN_FRICTION = 0.3,
                MAX_FRICTION = 1.5,
                PLOWED_DAMPING_MULTIPLIER = 2.0,
                IMPLEMENT_ROLLING_PER_TRAILER = 0.2,
                IMPLEMENT_FRICTION_FACTOR = 0.9,
				ENGINE_LOAD_BASE = 3,
                ENGINE_LOAD_SLIP_FACTOR = 80,
                ENGINE_LOAD_IMPLEMENT_FACTOR = 1.3,
                ENGINE_FUEL_SLIP_FACTOR = 0.3,
                ENGINE_FUEL_IMPLEMENT_FACTOR = 1.2,
                ENGINE_MAX_FUEL = 1.5,
            }
        },
        STATE_MANAGER = {
            FIELD_THRESHOLD_ON = 0.5,
            FIELD_THRESHOLD_OFF = 0.4,
            ROAD_THRESHOLD = 0.8,
            STATE_CHANGE_DELAY_MS = 2000,
            UPDATE_INTERVAL_MS = 500,
            ROAD_TYPES = {0, 1},
            FIELD_TYPES = {2,3,4,5,6,7,8,9,10,11,12,13,14,15,16},
            MOISTURE_UPDATE_INTERVAL_MS = 5000,
            MOISTURE_CACHE_TIME_MS = 5000,
            MOISTURE_MIN_UPDATE_INTERVAL_MS = 2000,
        },
        UYT = { MAX_DISTANCE_FOR_WEAR = 240000 },
    },
    CALCULATION_CONSTANTS = {
        MOISTURE = {
            MIN = 0.1, MAX = 1.0, BASE = 0.20,
            RAIN_CHANGE_RATE = 0.7, DRY_CHANGE_RATE = 0.25,
            ZONES = {
                DEW    = { min = 0.00, max = 0.25, slipMultiplier = 1.0, resistMultiplier = 1.0,  sinkMultiplier = 1.00, name = "Dew" },
                LIGHT  = { min = 0.25, max = 0.50, slipMultiplier = 1.1, resistMultiplier = 1.15, sinkMultiplier = 0.97, name = "Light moisture" },
                MEDIUM = { min = 0.50, max = 0.75, slipMultiplier = 1.4, resistMultiplier = 1.5,  sinkMultiplier = 0.92, name = "Medium moisture" },
                HEAVY  = { min = 0.75, max = 1.00, slipMultiplier = 2.0, resistMultiplier = 2.0,  sinkMultiplier = 0.85, name = "Heavy moisture" },
            },
            RAIN_THRESHOLD = 0.1,
            MORNING_DEW_AMOUNT = 0.03,
            NIGHT_HUMIDITY_AMOUNT = 0.05,
            TIME_MULTIPLIERS = { DAY_PEAK = 1.3, MORNING = 0.8, EVENING = 1.0, NIGHT = 0.7 },
        },
        GRIP = { MOISTURE_FACTOR = 0.2, MIN = 10, MAX = 100 },
        SLIP = {
            BASE_SLIP_MIN = 0.05, BASE_SLIP_MAX = 0.70, MOISTURE_FACTOR = 0.15,
            MR_CORRECTION_DRY = 0.5, MR_CORRECTION_WET = 1.67, MR_MOISTURE_THRESHOLD = 0.3,
            MIN_SLIP_BY_MOISTURE = { [0.8] = 0.15, [0.7] = 0.10 },
        },
        TRAILER_SPECIFIC = {
            SINK_MODIFIERS = {
                LOOSE_BASE          = 5.0,
                STUBBLE_GRASS       = 3.0,
                OTHER               = 2.5,
                EXTRA_MULTIPLIER    = 1.2,
                MOISTURE_THRESHOLD  = 0.7,
                SINK_THRESHOLD      = 0.2,
                MIN                 = 1.0,
                MAX                 = 4.0,
                TRACK_LOOSE_MULT    = 0.3,
            },
            FRICTION = {
                IMPLEMENT_SINK_THRESHOLD     = 2.0,
                IMPLEMENT_MULTIPLIER         = 0.3,
                TRAILER_MOISTURE_THRESHOLD   = 0.6,
                TRAILER_MOISTURE_FACTOR      = 0.3,
                TRAILER_SINK_THRESHOLD       = 0.3,
                TRAILER_SINK_FACTOR          = 0.2,
                PULLER_SLIP_THRESHOLD        = 0.2,
                PULLER_MIN                   = 0.6,
                PULLER_RANGE                 = 0.4,
                MIN                          = 0.4,
                MAX                          = 1.3,
            },
            TRANSFER = {
                BASE_FACTOR              = 0.25,
                MASS_THRESHOLD_1         = 10000,
                MASS_MULTIPLIER_1        = 1.6,
                MASS_THRESHOLD_2         = 20000,
                MASS_MULTIPLIER_2        = 1.4,
                FIELD_PENALTY_MULTIPLIER = 2.2,
                MAX_ADDITIONAL_SLIP      = 0.4,
            },
            BALANCING = {
                TOTAL_RESISTANCE_MIN     = 0.3,
                TOTAL_RESISTANCE_MAX     = 3.5,
                MASS_LOG_BASE            = 0.5,
                MASS_MAX                 = 3.0,
                MASS_LOOSE_BONUS         = 1.15,
                ROLLING_MULT_IMPLEMENT   = 1.25,
                ROLLING_MULT_TRAILER     = 2.0,
                ROLLING_MULT_OTHER       = 1.0,
                TYPE_MULT_IMPLEMENT      = 1.5,
                TYPE_MULT_TRAILER        = 1.8,
                TYPE_MULT_COMBINE_WITH   = 2.0,
                TYPE_MULT_COMBINE_WITHOUT = 1.5,
                TRACK_TOTAL_RESISTANCE_MAX = 2.0,
                TRACK_MASS_MAX           = 2.0,
            },
        },
    },
    WHEEL_TYPE_EFFECTS = {
        TRACK_80 = { slip = 0.48, resistance = 0.55, sink = 0.65, pressure = 0.65, grip = 1.6, name = "80cm Tracks" },
        TRACK_65 = { slip = 0.55, resistance = 0.62, sink = 0.72, pressure = 0.72, grip = 1.5, name = "65cm Tracks" },
        TRACK_50 = { slip = 0.62, resistance = 0.70, sink = 0.80, pressure = 0.80, grip = 1.4, name = "50cm Tracks" },
        FULL_DUAL = { slip = 0.72, resistance = 0.75, sink = 0.78, pressure = 0.82, grip = 1.3, name = "Full Duals" },
        TWINS = { slip = 0.78, resistance = 0.82, sink = 0.85, pressure = 0.88, grip = 1.2, name = "Twins" },
        DUAL = { slip = 0.75, resistance = 0.78, sink = 0.82, pressure = 0.85, grip = 1.25, name = "Duals" },
        WIDE = { slip = 0.85, resistance = 0.90, sink = 0.90, pressure = 0.95, grip = 1.1, name = "Wide" },
        STANDARD = { slip = 1.0, resistance = 1.0, sink = 1.0, pressure = 1.0, grip = 1.0, name = "Standard" },
        NARROW = { slip = 1.3, resistance = 1.1, sink = 1.1, pressure = 1.0, grip = 0.7, name = "Narrow" },
        MIXED = { slip = 0.85, resistance = 0.85, sink = 0.85, pressure = 0.85, grip = 1.15, name = "Half-tracks" },
        HEAVY = { slip = 0.90, resistance = 0.90, sink = 0.90, pressure = 0.95, grip = 1.1, name = "Multi-axle" },
    },
    WHEEL_DETECTION = {
        NARROW_WIDTH_THRESHOLD = 0.45, WIDE_WIDTH_THRESHOLD = 0.85,
        TRACK_WIDTH_80_THRESHOLD = 0.75, TRACK_WIDTH_65_THRESHOLD = 0.60,
        TRACK_MAJORITY_PERCENT = 0.5, DUAL_MAJORITY_PERCENT = 0.5, NARROW_MAJORITY_PERCENT = 0.5,
    },
    UYT_EFFECTS = { FRICTION_MIN = 0.5, FRICTION_RANGE = 0.5 },
    WHEEL_RECOVERY = {
        MAJORITY_THRESHOLD = 0.6, HARD_GROUND_THRESHOLD = 0.8,
        ACTIVATION_COOLDOWN_MS = 5000, FULL_RECOVERY_PERCENT = 0.9,
    },
    POWER_WEIGHT = {
        POWER_TO_WEIGHT_RATIOS = { VERY_POWERFUL = 15, POWERFUL = 10, MEDIUM = 6, WEAK = 4 },
        POWER_MULTIPLIERS = { VERY_POWERFUL = 0.7, POWERFUL = 0.85, MEDIUM = 1.0, WEAK = 1.2, VERY_WEAK = 1.4 },
        ADDITIONAL_SLIP = { VERY_WEAK = 0.1, WEAK = 0.05, CANNOT_MOVE = 0.3 },
    },
    MASS_CATEGORIES = {
        SMALL_TRACTOR = { min = 3, max = 6.5, baseModifier = 0.7, maxModifier = 1.0 },
        MEDIUM_TRACTOR = { min = 7.5, max = 9.5, baseModifier = 0.8, maxModifier = 1.0 },
        LARGE_TRACTOR = { min = 11, baseModifier = 1.0, maxExtra = 0.8, maxExtraPerTon = 20 },
        GRAIN_COMBINE = { min = 10, max = 27, baseModifier = 0.9, range = 0.6 },
        FORAGE_COMBINE = { min = 3, max = 23, baseModifier = 0.8, range = 0.6 },
        WEIGHT_MODIFIER_MIN = 0.5, WEIGHT_MODIFIER_MAX = 2.0,
    },
    DIG_SPEED_THRESHOLD = {
        small_tractor = 4.0, medium_tractor = 5.0, large_tractor = 8.0,
        grain_combine = 7.0, forage_combine = 6.0,
        other = 5.0, trailer = 6.0, implement = 5.0,
    },
    PUNCTURE = {
        WEAR_FACTOR = 1.0, SLIP_FACTOR = 2.0, MOISTURE_FACTOR = 0.5,
        GROUND_RISK = { [2] = 0.3, [14] = 0.3, [7] = 0.3, [5] = 0.2, [3] = 0.2 },
        MIN_RISK = 1.0, MAX_RISK = 3.0,
    },
    HUD_DISPLAY = {
        GRIP_MULTIPLIERS = { VERY_POWERFUL = 1.1, POWERFUL = 1.05, MEDIUM = 1.0, WEAK = 0.9, VERY_WEAK = 0.8 },
        ROLE_MULTIPLIERS = { PULLER_EMPTY = 1.0, PULLER_WITH_IMPLEMENTS = 0.9, TRAILER = 0.8, IMPLEMENT = 0.7 },
    },
    DEBUG = {
        ENABLED = true,
        LOG_INTERVAL_MS = 10000,
        LOG_SLIP = true, LOG_MUD = false, LOG_MOISTURE = false, LOG_SINK = false,
        LOG_FUEL = false, LOG_RECOVERY = false, LOG_TRAILER = false, LOG_STATE = false,
        LOG_WHEEL = false, LOG_PHYSICS = false, LOG_GROUND = false, LOG_TRANSMISSION = false, LOG_PHYSICS_MATH = true,
    },
    GROUND_CONFIG = {
        [0] = {
            name = "asphalt",
            slipMultiplier = 1.0, wetMultiplier = 1.0,
            sinkMultiplier = 1.00, sinkHighMoisture = 1.00,
            sinkMediumMoisture = 1.00, sinkLowMoisture = 1.00,
            resistanceMultiplier = 0.05, moistureThreshold = 0.0, wetThreshold = 0.0,
            grip = 0.98, categories = {"road", "hard"},
        },
        [1] = {
            name = "ground",
            slipMultiplier = 1.0, wetMultiplier = 1.0,
            sinkMultiplier = 0.98, sinkHighMoisture = 0.96,
            sinkMediumMoisture = 0.97, sinkLowMoisture = 0.98,
            resistanceMultiplier = 0.06, moistureThreshold = 0.0, wetThreshold = 0.0,
            grip = 0.92, categories = {"road", "hard"},
        },
        [2] = {
            name = "stubble",
            slipMultiplier = 1.5, wetMultiplier = 1.2,
            sinkMultiplier = 0.97, sinkHighMoisture = 0.94,
            sinkMediumMoisture = 0.95, sinkLowMoisture = 0.98,
            resistanceMultiplier = 0.12, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.78, categories = {"field", "stubble"},
        },
        [3] = {
            name = "cultivated",
            slipMultiplier = 2.0, wetMultiplier = 1.3,
            sinkMultiplier = 0.93, sinkHighMoisture = 0.86,
            sinkMediumMoisture = 0.89, sinkLowMoisture = 0.95,
            resistanceMultiplier = 0.15, moistureThreshold = 0.5, wetThreshold = 0.7,
            grip = 0.55, categories = {"field", "loose"},
        },
        [4] = {
            name = "seedbed",
            slipMultiplier = 2.2, wetMultiplier = 1.4,
            sinkMultiplier = 0.92, sinkHighMoisture = 0.84,
            sinkMediumMoisture = 0.87, sinkLowMoisture = 0.94,
            resistanceMultiplier = 0.18, moistureThreshold = 0.5, wetThreshold = 0.7,
            grip = 0.52, categories = {"field", "loose"},
        },
        [5] = {
            name = "plowed",
            slipMultiplier = 1.5, wetMultiplier = 1.2,
            sinkMultiplier = 0.90, sinkHighMoisture = 0.82,
            sinkMediumMoisture = 0.87, sinkLowMoisture = 0.93,
            resistanceMultiplier = 0.20, moistureThreshold = 0.5, wetThreshold = 0.7,
            grip = 0.55, categories = {"field", "loose"},
        },
        [6] = {
            name = "rolled",
            slipMultiplier = 1.5, wetMultiplier = 1.2,
            sinkMultiplier = 0.96, sinkHighMoisture = 0.92,
            sinkMediumMoisture = 0.94, sinkLowMoisture = 0.97,
            resistanceMultiplier = 0.10, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.68, categories = {"field", "firm"},
        },
        [7] = {
            name = "ridge",
            slipMultiplier = 2.2, wetMultiplier = 1.3,
            sinkMultiplier = 0.92, sinkHighMoisture = 0.84,
            sinkMediumMoisture = 0.88, sinkLowMoisture = 0.94,
            resistanceMultiplier = 0.18, moistureThreshold = 0.5, wetThreshold = 0.7,
            grip = 0.52, categories = {"field", "loose"},
        },
        [8] = {
            name = "sown",
            slipMultiplier = 1.5, wetMultiplier = 1.2,
            sinkMultiplier = 0.97, sinkHighMoisture = 0.94,
            sinkMediumMoisture = 0.95, sinkLowMoisture = 0.98,
            resistanceMultiplier = 0.10, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.75, categories = {"field", "firm"},
        },
        [9] = {
            name = "directSown",
            slipMultiplier = 1.5, wetMultiplier = 1.2,
            sinkMultiplier = 0.97, sinkHighMoisture = 0.94,
            sinkMediumMoisture = 0.96, sinkLowMoisture = 0.98,
            resistanceMultiplier = 0.09, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.78, categories = {"field", "firm"},
        },
        [10] = {
            name = "planted",
            slipMultiplier = 1.5, wetMultiplier = 1.2,
            sinkMultiplier = 0.97, sinkHighMoisture = 0.94,
            sinkMediumMoisture = 0.96, sinkLowMoisture = 0.98,
            resistanceMultiplier = 0.09, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.76, categories = {"field", "firm"},
        },
        [11] = {
            name = "ridgeSown",
            slipMultiplier = 1.8, wetMultiplier = 1.3,
            sinkMultiplier = 0.94, sinkHighMoisture = 0.88,
            sinkMediumMoisture = 0.91, sinkLowMoisture = 0.96,
            resistanceMultiplier = 0.13, moistureThreshold = 0.5, wetThreshold = 0.7,
            grip = 0.60, categories = {"field", "loose"},
        },
        [12] = {
            name = "rollerLines",
            slipMultiplier = 1.2, wetMultiplier = 1.1,
            sinkMultiplier = 0.98, sinkHighMoisture = 0.96,
            sinkMediumMoisture = 0.97, sinkLowMoisture = 0.99,
            resistanceMultiplier = 0.08, moistureThreshold = 0.5, wetThreshold = 0.9,
            grip = 0.82, categories = {"field", "firm"},
        },
        [13] = {
            name = "readyToHarvest",
            slipMultiplier = 1.8, wetMultiplier = 1.3,
            sinkMultiplier = 0.97, sinkHighMoisture = 0.92,
            sinkMediumMoisture = 0.94, sinkLowMoisture = 0.97,
            resistanceMultiplier = 0.10, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.78, categories = {"field", "crop"},
        },
        [14] = {
            name = "readyToHarvestOther",
            slipMultiplier = 1.8, wetMultiplier = 1.3,
            sinkMultiplier = 0.97, sinkHighMoisture = 0.92,
            sinkMediumMoisture = 0.94, sinkLowMoisture = 0.97,
            resistanceMultiplier = 0.10, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.78, categories = {"field", "crop"},
        },
        [15] = {
            name = "grass",
            slipMultiplier = 1.5, wetMultiplier = 1.2,
            sinkMultiplier = 0.98, sinkHighMoisture = 0.94,
            sinkMediumMoisture = 0.96, sinkLowMoisture = 0.98,
            resistanceMultiplier = 0.10, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.85, categories = {"field", "grass"},
        },
        [16] = {
            name = "grassCut",
            slipMultiplier = 1.5, wetMultiplier = 1.2,
            sinkMultiplier = 0.98, sinkHighMoisture = 0.94,
            sinkMediumMoisture = 0.96, sinkLowMoisture = 0.98,
            resistanceMultiplier = 0.09, moistureThreshold = 0.5, wetThreshold = 0.8,
            grip = 0.83, categories = {"field", "grass"},
        },
    },
    DRYING_MULTIPLIER = {
        [0]=3.0, [1]=1.5, [2]=1.1, [3]=0.7, [4]=0.6, [5]=0.5, [6]=1.2, [7]=0.7,
        [8]=1.0, [9]=1.0, [10]=1.0, [11]=0.8, [12]=1.3, [13]=1.0, [14]=1.0, [15]=0.8, [16]=1.2,
    },
	SURFACE_STATES = {
        field         = { intensity = 1.0,  applyPhysics = true, },
        natural       = { intensity = 0.75, applyPhysics = true, },
        road          = { intensity = 0.0,  applyPhysics = false, },
        object        = { intensity = 0.0,  applyPhysics = false, },
        transitioning = { intensity = 0.0,  applyPhysics = false, },
    },

    NATURAL_FRICTION = {
        [1] = { dry = 0.85, wet = 0.60, dryResistance = 0.20, wetResistance = 0.30 },  -- dirt
        [2] = { dry = 0.90, wet = 0.70, dryResistance = 0.10, wetResistance = 0.18 },  -- grass
        [3] = { dry = 0.65, wet = 0.50, dryResistance = 0.25, wetResistance = 0.40 },  -- sand
        [6] = { dry = 0.90, wet = 0.75, dryResistance = 0.12, wetResistance = 0.20 },  -- gravel
        [7] = { dry = 0.95, wet = 0.85, dryResistance = 0.05, wetResistance = 0.08 },  -- асфальт
    }
}

local SHARED = TTD_Shared
local GROUND_CONFIG = SHARED.GROUND_CONFIG
local WHEEL_EFFECTS = SHARED.WHEEL_TYPE_EFFECTS
local DEFAULT_WHEEL = WHEEL_EFFECTS.STANDARD
local CALC = SHARED.CALCULATION_CONSTANTS
local DEBUG = SHARED.DEBUG

local IMPLEMENT_KEYWORDS = {
    plow=true, cultivator=true, seeder=true, roller=true, harrow=true, mower=true,
    tedder=true, windrower=true, baler=true, wrapper=true, sprayer=true, fertiliser=true, fertilizer=true,
    grubber=true, disc=true, ripper=true, subsoiler=true, planter=true, weeder=true,
    lime=true, manure=true, slurry=true, hoe=true, sower=true, mulcher=true,
}

local CHASSIS_MAP = {
    mixed="MIXED", tracks_80="TRACK_80", tracks_65="TRACK_65", tracks_50="TRACK_50",
    full_dual="FULL_DUAL", twins="TWINS", dual_wheels="DUAL", wide="WIDE",
    narrow="NARROW", heavy="HEAVY", standard="STANDARD",
}

local _groundCache = {}
local _moistureCache = {}
local _interpKeys = setmetatable({}, {__mode="k"})

local _vehicleConfigCache = setmetatable({}, {__mode="k"})

local function fastClamp(v, lo, hi) return v < lo and lo or (v > hi and hi or v) end
local function fastLerp(a, b, t) return a + (b - a) * t end

SHARED.clamp = fastClamp
SHARED.lerp = fastLerp

function SHARED.remap(value, inMin, inMax, outMin, outMax)
    return outMin + (value - inMin) * (outMax - outMin) / (inMax - inMin)
end

function SHARED.getVehicleConfig(vehicle, key)
    if not vehicle then return nil end

    local spec = vehicle.spec_tractorTerrainDynamics
    if spec and spec.ttdProfile and spec.ttdProfile[key] ~= nil then
        return spec.ttdProfile[key]
    end

    local preset = SHARED.CONFIG.DIFFICULTY_PRESETS[SHARED.CONFIG.DIFFICULTY]
    if preset and preset[key] ~= nil then
        return preset[key]
    end

    if g_TTD_Profile and g_TTD_Profile.DEFAULTS[key] ~= nil then
        return g_TTD_Profile.DEFAULTS[key]
    end

    return nil
end

function SHARED.clearWheelCache(vehicle)
    if not vehicle then return end
    vehicle._ttdChassis = nil
    vehicle._ttdWT = nil
    vehicle._ttdWEff = nil
    vehicle._ttdDriven = nil
    vehicle._ttdCachedPower = nil
    vehicle._ttdCachedPowerTime = nil
    vehicle._ttdWheelLogged = nil
    if vehicle.spec_wheels then
        for _, w in ipairs(vehicle.spec_wheels.wheels) do
            if w and w.physics then
                w.physics._ttdTire = nil
                w.physics._ttdCrawl = nil
                w.physics._ttdVis = nil
                w.physics._ttdW = nil
            end
        end
    end
end

function SHARED.getGroundConfig(groundType)
    local c = _groundCache[groundType]
    if c then return c end
    c = GROUND_CONFIG[groundType] or GROUND_CONFIG[0]
    _groundCache[groundType] = c
    return c
end

function SHARED.groundHasCategory(groundType, category)
    local cfg = _groundCache[groundType] or SHARED.getGroundConfig(groundType)
    if not cfg or not cfg.categories then return false end
    for i = 1, #cfg.categories do
        if cfg.categories[i] == category then return true end
    end
    return false
end

function SHARED.getMoistureZoneMultipliers(moisture)
    local k = math.floor(moisture * 100 + 0.5)
    local cached = _moistureCache[k]
    if cached then return cached end
    local zones = CALC.MOISTURE.ZONES
    local r
    if moisture < zones.LIGHT.min then
        r = {slip = 1.0, resistance = 1.0, sink = 1.0, zone = "DEW", name = "Dew"}
    elseif moisture <= zones.LIGHT.max then
        r = {slip = zones.LIGHT.slipMultiplier, resistance = zones.LIGHT.resistMultiplier, sink = zones.LIGHT.sinkMultiplier, zone = "LIGHT", name = zones.LIGHT.name}
    elseif moisture <= zones.MEDIUM.max then
        r = {slip = zones.MEDIUM.slipMultiplier, resistance = zones.MEDIUM.resistMultiplier, sink = zones.MEDIUM.sinkMultiplier, zone = "MEDIUM", name = zones.MEDIUM.name}
    else
        r = {slip = zones.HEAVY.slipMultiplier, resistance = zones.HEAVY.resistMultiplier, sink = zones.HEAVY.sinkMultiplier, zone = "HEAVY", name = zones.HEAVY.name}
    end
    _moistureCache[k] = r
    return r
end

function SHARED.getInterpolatedValue(tbl, key)
    local keys = _interpKeys[tbl]
    if not keys then
        keys = {}
        for k in pairs(tbl) do
            if type(k) == "number" then keys[#keys + 1] = k end
        end
        table.sort(keys)
        _interpKeys[tbl] = keys
    end
    local n = #keys
    if n == 0 then return 0 end
    if key <= keys[1] then return tbl[keys[1]] end
    if key >= keys[n] then return tbl[keys[n]] end
    local lo, hi = 1, n
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if keys[mid] < key then lo = mid + 1 else hi = mid end
    end
    local lower, upper = keys[lo - 1], keys[lo]
    return fastLerp(tbl[lower], tbl[upper], (key - lower) / (upper - lower))
end

function SHARED.getVehicleRole(vehicle)
    if not vehicle then return "unknown" end
    if vehicle._ttdRole then return vehicle._ttdRole end

    local hasMotor = vehicle.spec_motorized ~= nil
    if hasMotor then
        vehicle._ttdRole = "puller"
        return "puller"
    end

    local isImplement = vehicle.spec_sowingMachine ~= nil
        or vehicle.spec_plow ~= nil
        or vehicle.spec_cultivator ~= nil
        or vehicle.spec_sprayer ~= nil
        or vehicle.spec_fertilizingSowingMachine ~= nil
        or vehicle.spec_weeder ~= nil
        or vehicle.spec_mower ~= nil
        or vehicle.spec_baler ~= nil

    if isImplement then
        vehicle._ttdRole = "implement"
    else
        vehicle._ttdRole = "trailer"
    end
    return vehicle._ttdRole
end

function SHARED.hasAttachedImplements(vehicle)
    if not vehicle then return false end
    if vehicle._ttdHasImpl ~= nil and (g_time - vehicle._ttdHasImplTime) < 500 then
        return vehicle._ttdHasImpl
    end
    if not vehicle.getAttachedImplements then
        vehicle._ttdHasImpl = false
        vehicle._ttdHasImplTime = g_time
        return false
    end
    local impls = vehicle:getAttachedImplements()
    if impls then
        for i = 1, #impls do
            local obj = impls[i] and impls[i].object
            if obj and (SHARED.getVehicleRole(obj) == "implement" or SHARED.getVehicleRole(obj) == "trailer") then
                vehicle._ttdHasImpl = true
                vehicle._ttdHasImplTime = g_time
                return true
            end
        end
    end
    vehicle._ttdHasImpl = false
    vehicle._ttdHasImplTime = g_time
    return false
end

function SHARED.getCargoMass(vehicle)
    if not vehicle then return 0, 0, "empty" end
    local cc = vehicle._ttdCargo
    if cc and (g_time - cc.time) < 500 then return cc.mass, cc.fillPct, cc.name end
    local mass, fillPct, name = 0, 0, "empty"
    if vehicle.spec_fillUnit and vehicle.spec_fillUnit.fillUnits then
        for _, fu in ipairs(vehicle.spec_fillUnit.fillUnits) do
            if fu.fillLevel and fu.fillLevel > 0 then
                local ft = fu.lastValidFillType or fu.fillType
                if ft and g_fillTypeManager then
                    local ftd = g_fillTypeManager:getFillTypeByIndex(ft)
                    if ftd then
                        mass = mass + fu.fillLevel * ftd.massPerLiter * 1000
                        name = ftd.name
                        if fu.capacity and fu.capacity > 0 then
                            local pct = fu.fillLevel / fu.capacity
                            if pct > fillPct then fillPct = pct end
                        end
                    end
                end
            end
        end
    end
    vehicle._ttdCargo = {mass = mass, fillPct = fillPct, name = name, time = g_time}
    return mass, fillPct, name
end

function SHARED.getDrivenWheels(vehicle)
    if not vehicle or not vehicle.spec_wheels then return {} end
    if vehicle._ttdDriven then return vehicle._ttdDriven end
    local wheels = vehicle.spec_wheels.wheels
    local driven = {}
    if not vehicle.spec_motorized then
        for i = 1, #wheels do driven[#driven + 1] = i end
        vehicle._ttdDriven = driven
        return driven
    end
    if vehicle.spec_motorized.differentials then
        local seen = {}
        for _, diff in ipairs(vehicle.spec_motorized.differentials) do
            if diff.diffIndex1 and wheels[diff.diffIndex1] and not seen[diff.diffIndex1] then
                seen[diff.diffIndex1] = true
                driven[#driven + 1] = diff.diffIndex1
                wheels[diff.diffIndex1].physics.ttdIsDriven = true
            end
            if diff.diffIndex2 and wheels[diff.diffIndex2] and not seen[diff.diffIndex2] then
                seen[diff.diffIndex2] = true
                driven[#driven + 1] = diff.diffIndex2
                wheels[diff.diffIndex2].physics.ttdIsDriven = true
            end
        end
    end
    if #driven > 0 then
        table.sort(driven)
        vehicle._ttdDriven = driven
        return driven
    end
    local total = #wheels
    if total == 0 then return {} end
    if total <= 2 then driven = {total}
    elseif total <= 4 then driven = {total - 1, total}
    else
        for i = math.floor(total / 2) + 1, total do driven[#driven + 1] = i end
    end
    vehicle._ttdDriven = driven
    return driven
end

function SHARED.isWheelDriven(vehicle, wheelIndex)
    if not vehicle or not vehicle.spec_wheels then return false end
    local w = vehicle.spec_wheels.wheels[wheelIndex]
    if not w or not w.physics then return false end
    return w.physics.ttdIsDriven or w.isDriven or false
end

function SHARED.getChassisType(vehicle)
    if not vehicle then return "standard" end
    if vehicle._ttdChassis then return vehicle._ttdChassis end
    if not vehicle.spec_wheels or not vehicle.spec_wheels.wheels then
        vehicle._ttdChassis = "standard"
        return "standard"
    end
    local wheels = vehicle.spec_wheels.wheels
    local wc = #wheels
    if wc == 0 then vehicle._ttdChassis = "standard"; return "standard" end
    local D = SHARED.WHEEL_DETECTION
    local trk, dual, narrow, wide, std, trkW = 0, 0, 0, 0, 0, 0
    for i = 1, wc do
        local w = wheels[i]
        if w and w.physics then
            local wp = w.physics
            if wp._ttdTire == nil then
                local tt = "STANDARD"
                if WheelsUtil and WheelsUtil.getTireTypeName then
                    tt = WheelsUtil.getTireTypeName(wp.tireType or 0):upper()
                end
                wp._ttdTire = tt
                local cn = w.wheelConfigName and w.wheelConfigName:upper() or ""
                wp._ttdCrawl = (tt == "TRACK" or tt == "CRAWLER" or cn:find("CRAWLER") or cn:find("TRACK"))
                wp._ttdVis = (w.visualWheels and #w.visualWheels) or 1
                wp._ttdW = wp.width or 0.5
            end
            if wp._ttdCrawl then
                trk = trk + 1
                if wp._ttdW > trkW then trkW = wp._ttdW end
            elseif wp._ttdVis >= 2 then dual = dual + 1
            elseif wp._ttdW < D.NARROW_WIDTH_THRESHOLD then narrow = narrow + 1
            elseif wp._ttdW > D.WIDE_WIDTH_THRESHOLD then wide = wide + 1
            else std = std + 1 end
        end
    end
    local r = "standard"
    local nonTrk = std + narrow + dual + wide
    if trk > 0 and nonTrk > 0 then r = "mixed"
    elseif trk >= math.ceil(wc * D.TRACK_MAJORITY_PERCENT) then
        if trkW >= D.TRACK_WIDTH_80_THRESHOLD then r = "tracks_80"
        elseif trkW >= D.TRACK_WIDTH_65_THRESHOLD then r = "tracks_65"
        else r = "tracks_50" end
    elseif dual >= math.ceil(wc * D.DUAL_MAJORITY_PERCENT) then
        local ra = math.floor(wc / 2) + 1
        local rd, fd = 0, 0
        for i = 1, wc do
            if wheels[i] and wheels[i].physics and wheels[i].physics._ttdVis >= 2 then
                if i >= ra then rd = rd + 1 else fd = fd + 1 end
            end
        end
        if fd > 0 and rd > 0 then r = "full_dual"
        elseif rd >= 2 then r = "twins"
        else r = "dual_wheels" end
    elseif wide > 0 and wide >= narrow and wide >= std then r = "wide"
    elseif narrow >= math.ceil(wc * D.NARROW_MAJORITY_PERCENT) then r = "narrow" end
    vehicle._ttdChassis = r
    return r
end

function SHARED.isTracksChassis(vehicle)
    if not vehicle then return false end
    local ct = SHARED.getChassisType(vehicle)
    return ct == "tracks_80" or ct == "tracks_65" or ct == "tracks_50"
end

function SHARED.isMixedChassis(vehicle)
    if not vehicle then return false end
    return SHARED.getChassisType(vehicle) == "mixed"
end

function SHARED.isTrackLikeChassis(vehicle)
    if not vehicle then return false end
    local ct = SHARED.getChassisType(vehicle)
    return ct == "tracks_80" or ct == "tracks_65" or ct == "tracks_50" or ct == "mixed"
end

function SHARED.getVehicleWheelType(vehicle)
    if not vehicle then return "STANDARD", 1.0 end
    if vehicle._ttdWT then
        local eff = WHEEL_EFFECTS[vehicle._ttdWT] or DEFAULT_WHEEL
        return vehicle._ttdWT, eff.resistance
    end
    local wt = CHASSIS_MAP[SHARED.getChassisType(vehicle)] or "STANDARD"
    vehicle._ttdWT = wt
    local eff = WHEEL_EFFECTS[wt] or DEFAULT_WHEEL
    return wt, eff.resistance
end

function SHARED.getWheelEffect(vehicle, effectType, defaultValue)
    if not vehicle then return defaultValue or 1.0 end
    if not vehicle._ttdWEff then
        local wt = CHASSIS_MAP[SHARED.getChassisType(vehicle)] or "STANDARD"
        vehicle._ttdWT = wt
        vehicle._ttdWEff = WHEEL_EFFECTS[wt] or DEFAULT_WHEEL
    end
    return vehicle._ttdWEff[effectType] or defaultValue or 1.0
end

function SHARED.getWheelSlipModifier(vehicle) return SHARED.getWheelEffect(vehicle, "slip", 1.0) end
function SHARED.getWheelResistanceModifier(vehicle) return SHARED.getWheelEffect(vehicle, "resistance", 1.0) end

function SHARED.getWheelSinkModifier(vehicle) return SHARED.getWheelEffect(vehicle, "sink", 1.0) end
function SHARED.getWheelPressureModifier(vehicle) return SHARED.getWheelEffect(vehicle, "pressure", 1.0) end
function SHARED.getWheelGripModifier(vehicle) return SHARED.getWheelEffect(vehicle, "grip", 1.0) end

function SHARED.isValidTTDVehicle(vehicle)
    if not vehicle or not vehicle.typeName then return false end
    if vehicle.typeName:lower():find("player") then return false end
    local role = SHARED.getVehicleRole(vehicle)
    if role == "puller" then return vehicle.spec_wheels ~= nil end
    return true
end

function SHARED.getActualSlipFromVehicle(vehicle)
    if not vehicle or not vehicle.spec_wheels then return 0 end
    if vehicle.getCurrentSlip then
        local slip = vehicle:getCurrentSlip()
        if slip then return fastClamp(slip * 100, 0, 100) end
    end
    if vehicle.spec_wheels.mrAvgDrivenWheelsSlip then
        return fastClamp(vehicle.spec_wheels.mrAvgDrivenWheelsSlip * 100, 0, 100)
    end
    return 0
end

function SHARED.getVehiclePower(vehicle)
    if not vehicle then return 80 end

    -- Engine power never changes at runtime: cache it for the vehicle's lifetime.
    -- (Previously the vehicle XML was re-read from disk every 10 s per vehicle.)
    local now = g_time
    if vehicle.ttdCachedPower then
        return vehicle.ttdCachedPower
    end

    local xmlFile = vehicle.configFileName and loadXMLFile("TTD_PowerXML", vehicle.configFileName)
    if xmlFile then
        local peak = getXMLFloat(xmlFile, "vehicle.motor#peakMotorPower")
        if peak then
            local powerHP = peak / 735.5
            if getXMLBool(xmlFile, "vehicle.MR") then
                powerHP = powerHP * (getXMLFloat(xmlFile, "vehicle.mrTransmission#powerRatio") or 1.0)
            end
            if powerHP >= 20 then
                delete(xmlFile)
                vehicle.ttdCachedPower = powerHP
                vehicle.ttdCachedPowerTime = now
                return powerHP
            end
        end
        delete(xmlFile)
    end

    local motor = vehicle.spec_motorized and vehicle.spec_motorized.motor
    if motor then
        if motor.peakMotorPower then
            local pv = motor.peakMotorPower
            if pv < 1000 then
                vehicle.ttdCachedPower = (pv * 1000) / 735.5
            elseif pv <= 1000000 then
                vehicle.ttdCachedPower = pv / 735.5
            end
            if vehicle.ttdCachedPower then
                vehicle.ttdCachedPowerTime = now
                return vehicle.ttdCachedPower
            end
        end
        if motor.peakMotorTorque and motor.maxRpm and motor.peakMotorTorque > 100 then
            vehicle.ttdCachedPower = (motor.peakMotorTorque * (2 * math.pi * motor.maxRpm / 60)) / 735.5
            vehicle.ttdCachedPowerTime = now
            return vehicle.ttdCachedPower
        end
    end

    local mass = vehicle:getTotalMass() or 10
    local powerHP = 80
    if mass >= 30 then powerHP = 600
    elseif mass >= 20 then powerHP = 450
    elseif mass >= 15 then powerHP = 350
    elseif mass >= 10 then powerHP = 250
    elseif mass >= 5 then powerHP = 150 end

    vehicle.ttdCachedPower = powerHP
    vehicle.ttdCachedPowerTime = now
    return powerHP
end

function SHARED.getWearModifier(vehicle)
    if not vehicle.spec_wheels or not SHARED.UYT_EFFECTS then return 1.0 end
    local total, count = 0, 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if wheel and wheel.physics and wheel.uytWearMultiplier then
            total = total + SHARED.UYT_EFFECTS.FRICTION_MIN
                  + wheel.uytWearMultiplier * SHARED.UYT_EFFECTS.FRICTION_RANGE
            count = count + 1
        end
    end
    return count > 0 and (total / count) or 1.0
end

function SHARED.calculateWearPercent(wheel)
    local dist = wheel.uytTravelledDist
    if not dist or dist <= 0 then return 0 end
    local perimeter = 6.28 * (wheel.physics.radius or 0.8)
    local maxRevs = SHARED.CONFIG.UYT.MAX_DISTANCE_FOR_WEAR / perimeter
    if maxRevs < 1 then maxRevs = 1 end
    return fastClamp((dist / perimeter) / maxRevs, 0, 1)
end

function SHARED.getVehicleMassCategory(vehicle)
    if not vehicle then return "other", 10, 1.0 end
    local mass = vehicle:getTotalMass() or 10
    local CAT = SHARED.MASS_CATEGORIES
    if mass >= CAT.SMALL_TRACTOR.min and mass <= CAT.SMALL_TRACTOR.max then
        return "small_tractor", mass, CAT.SMALL_TRACTOR.baseModifier
    elseif mass >= CAT.MEDIUM_TRACTOR.min and mass <= CAT.MEDIUM_TRACTOR.max then
        return "medium_tractor", mass, CAT.MEDIUM_TRACTOR.baseModifier
    elseif mass >= CAT.LARGE_TRACTOR.min then
        return "large_tractor", mass, CAT.LARGE_TRACTOR.baseModifier
    end
    local nameLower = (vehicle:getName() or ""):lower()
    if string.find(nameLower, "combine") then
        if mass >= CAT.GRAIN_COMBINE.min and mass <= CAT.GRAIN_COMBINE.max then
            return "grain_combine", mass, CAT.GRAIN_COMBINE.baseModifier
        elseif mass >= CAT.FORAGE_COMBINE.min and mass <= CAT.FORAGE_COMBINE.max then
            return "forage_combine", mass, CAT.FORAGE_COMBINE.baseModifier
        end
    end
    return "other", mass, 1.0
end

function SHARED.getVehicleWeightModifier(vehicle)
    local category, massTons, baseModifier = SHARED.getVehicleMassCategory(vehicle)
    local CAT = SHARED.MASS_CATEGORIES
    local exact = baseModifier

    if category == "small_tractor" then
        exact = CAT.SMALL_TRACTOR.baseModifier +
            ((massTons - CAT.SMALL_TRACTOR.min) / (CAT.SMALL_TRACTOR.max - CAT.SMALL_TRACTOR.min)) *
            (CAT.SMALL_TRACTOR.maxModifier - CAT.SMALL_TRACTOR.baseModifier)
    elseif category == "medium_tractor" then
        exact = CAT.MEDIUM_TRACTOR.baseModifier +
            ((massTons - CAT.MEDIUM_TRACTOR.min) / (CAT.MEDIUM_TRACTOR.max - CAT.MEDIUM_TRACTOR.min)) *
            (CAT.MEDIUM_TRACTOR.maxModifier - CAT.MEDIUM_TRACTOR.baseModifier)
    elseif category == "large_tractor" then
        exact = CAT.LARGE_TRACTOR.baseModifier +
            math.min((massTons - CAT.LARGE_TRACTOR.min) / CAT.LARGE_TRACTOR.maxExtraPerTon,
                CAT.LARGE_TRACTOR.maxExtra)
    elseif category == "grain_combine" then
        exact = CAT.GRAIN_COMBINE.baseModifier +
            ((massTons - CAT.GRAIN_COMBINE.min) / (CAT.GRAIN_COMBINE.max - CAT.GRAIN_COMBINE.min)) *
            CAT.GRAIN_COMBINE.range
    elseif category == "forage_combine" then
        exact = CAT.FORAGE_COMBINE.baseModifier +
            ((massTons - CAT.FORAGE_COMBINE.min) / (CAT.FORAGE_COMBINE.max - CAT.FORAGE_COMBINE.min)) *
            CAT.FORAGE_COMBINE.range
    end
    return fastClamp(exact, CAT.WEIGHT_MODIFIER_MIN, CAT.WEIGHT_MODIFIER_MAX)
end

SHARED.HeightCache = {
    _cache = {},
    _cacheCount = 0,
    _cacheMax = 2048,
    _cacheTTL = 500,
    initialized = false,
    terrainNode = nil,
}

function SHARED.HeightCache.init()
    local hc = SHARED.HeightCache
    if hc.initialized then return true end
    if not g_currentMission then return false end
    local tn = g_currentMission.terrainRootNode
    if not tn then return false end
    hc.terrainNode = tn
    hc.initialized = true
    return true
end

function SHARED.HeightCache.reset()
    local hc = SHARED.HeightCache
    hc.initialized = false
    hc.terrainNode = nil
    hc._cache = {}
    hc._cacheCount = 0
end

function SHARED.HeightCache.getHeight(x, z)
    local hc = SHARED.HeightCache
    if not hc.initialized then return 0 end
    return getTerrainHeightAtWorldPos(hc.terrainNode, x, 0, z)
end

function SHARED.HeightCache.getTerrainFeature(vehicle, wheelIndex, radius)
    local hc = SHARED.HeightCache
    if not hc.initialized then if not hc.init() then return "flat", 1.0 end end
    radius = radius or 5
    local w = vehicle.spec_wheels.wheels[wheelIndex]
    if not w or not w.repr then return "flat", 1.0 end
    local x, _, z = getWorldTranslation(w.repr)
    local cx = math.floor(x * 0.5 + 0.5) * 2
    local cz = math.floor(z * 0.5 + 0.5) * 2
    -- numeric key (no string allocation per lookup)
    local key = (cx + 32768) * 131072 + (cz + 32768)
    local cached = hc._cache[key]
    if cached and (g_time - cached.time) < hc._cacheTTL then return cached.feature, cached.mod end
    local cH = hc.getHeight(x, z)
    local tR, tD, rC, dC, mR, mD = 0, 0, 0, 0, 0, 0
    local MIN_D = 0.01
    local checks = {{0, -radius}, {radius, 0}, {0, radius}, {-radius, 0}}
    for i = 1, 4 do
        local h = hc.getHeight(x + checks[i][1], z + checks[i][2])
        local diff = h - cH
        if diff > MIN_D then
            rC = rC + 1; tR = tR + diff
            if diff > mR then mR = diff end
        elseif diff < -MIN_D then
            dC = dC + 1; tD = tD - diff
            if -diff > mD then mD = -diff end
        end
    end
    local feat, mod = "flat", 1.0
    if rC > 0 or dC > 0 then
        if tR > tD then
            mod = (tR / rC) + mR * 0.5 + 1.2
            if mod > 2.0 then mod = 2.0 end
            feat = "depression"
        elseif tD > tR then
            mod = 0.9 - (tD / dC) * 0.6 - mD * 0.3
            if mod < 0.5 then mod = 0.5 end
            feat = "hill"
        else
            if mR > mD then
                mod = mR * 1.5 + 1.2
                if mod > 2.0 then mod = 2.0 end
                feat = "depression"
            else
                mod = 0.9 - mD * 0.8
                if mod < 0.5 then mod = 0.5 end
                feat = "hill"
            end
        end
    end
    -- Bounded cache: the old cache grew forever (one entry per 2 m cell ever
    -- visited), which slowly leaked memory on long-running servers.
    if cached then
        cached.feature, cached.mod, cached.time = feat, mod, g_time
    else
        if hc._cacheCount >= hc._cacheMax then
            hc._cache = {}
            hc._cacheCount = 0
        end
        hc._cache[key] = {feature = feat, mod = mod, time = g_time}
        hc._cacheCount = hc._cacheCount + 1
    end
    return feat, mod
end

-- True on a dedicated server (no local player, no rendering).
function SHARED.isDedicatedServer()
    if g_dedicatedServer ~= nil then return true end
    if g_server ~= nil and g_client == nil then return true end
    return false
end

-- True when the connection belongs to a master user (admin) or is the local host.
function SHARED.isMasterConnection(connection)
    if connection == nil then return true end
    if connection.getIsServer and connection:getIsServer() then return true end
    local mission = g_currentMission
    if mission == nil then return false end
    local user = mission.userManager and mission.userManager:getUserByConnection(connection)
    if user == nil then return false end
    if user.getIsMasterUser and user:getIsMasterUser() then return true end
    if mission.getIsMasterUser and mission:getIsMasterUser(user) then return true end
    if mission.accessHandler and mission.accessHandler.getIsMasterUser
        and mission.accessHandler:getIsMasterUser(user) then return true end
    return false
end

function SHARED.getSharedData(vehicle)
    local spec = vehicle and vehicle.spec_tractorTerrainDynamics
    if not spec or not spec.groundData then return nil end
    local moisture = spec.groundData.moisture or 0.2
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
        moisture = g_TTD_MoistureSystem.getStoredMoisture(vehicle) or moisture
    end
    local state = "unknown"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        state = g_TTD_StateManager.getState(vehicle, spec) or state
    end
    local groundType = 5
    if g_TTD_StateManager and g_TTD_StateManager.getGroundType then
        groundType = g_TTD_StateManager.getGroundType(vehicle) or groundType
    end
    local onField = false
    if g_TTD_StateManager and g_TTD_StateManager.getOnField then
        onField = g_TTD_StateManager.getOnField(vehicle)
    end
    local sink = 0
    if g_TTD_WheelSinkSystem and g_TTD_WheelSinkSystem.getAverageSink then
        sink = g_TTD_WheelSinkSystem.getAverageSink(vehicle) or 0
    end
    return {
        moisture     = moisture,
        onField      = onField,
        slip         = spec.groundData.slipIntensity or 0,
        groundType   = groundType,
        currentState = state,
        sink         = sink,
    }
end

local function deepProtect(tbl, path)
    if type(tbl) ~= "table" then return tbl end
    local proxy = {}
    for k, v in pairs(tbl) do
        if type(v) == "table" then
            proxy[k] = deepProtect(v, path .. "." .. tostring(k))
        else
            proxy[k] = v
        end
    end
    return setmetatable({}, {
        __index = proxy,
        __newindex = function(_, k, _)
            error("[TTD Shared] " .. path .. "." .. tostring(k) .. " is read-only", 2)
        end,
        __metatable = "protected",
    })
end

SHARED.CONFIG.DIFFICULTY_PRESETS  = deepProtect(SHARED.CONFIG.DIFFICULTY_PRESETS,  "CONFIG.DIFFICULTY_PRESETS")
SHARED.CONFIG.WHEEL_SINKING       = deepProtect(SHARED.CONFIG.WHEEL_SINKING,       "CONFIG.WHEEL_SINKING")
SHARED.CONFIG.FRICTION_PHYSICS    = deepProtect(SHARED.CONFIG.FRICTION_PHYSICS,    "CONFIG.FRICTION_PHYSICS")
SHARED.CONFIG.STATE_MANAGER       = deepProtect(SHARED.CONFIG.STATE_MANAGER,       "CONFIG.STATE_MANAGER")
SHARED.CONFIG.UYT                 = deepProtect(SHARED.CONFIG.UYT,                 "CONFIG.UYT")

SHARED.GROUND_CONFIG              = deepProtect(SHARED.GROUND_CONFIG,              "GROUND_CONFIG")
SHARED.NATURAL_FRICTION           = deepProtect(SHARED.NATURAL_FRICTION,           "NATURAL_FRICTION")
SHARED.DRYING_MULTIPLIER          = deepProtect(SHARED.DRYING_MULTIPLIER,          "DRYING_MULTIPLIER")
SHARED.SURFACE_STATES             = deepProtect(SHARED.SURFACE_STATES,             "SURFACE_STATES")
SHARED.CALCULATION_CONSTANTS      = deepProtect(SHARED.CALCULATION_CONSTANTS,      "CALCULATION_CONSTANTS")
SHARED.WHEEL_TYPE_EFFECTS         = deepProtect(SHARED.WHEEL_TYPE_EFFECTS,         "WHEEL_TYPE_EFFECTS")
SHARED.WHEEL_DETECTION            = deepProtect(SHARED.WHEEL_DETECTION,            "WHEEL_DETECTION")
SHARED.UYT_EFFECTS                = deepProtect(SHARED.UYT_EFFECTS,                "UYT_EFFECTS")
SHARED.WHEEL_RECOVERY             = deepProtect(SHARED.WHEEL_RECOVERY,             "WHEEL_RECOVERY")
SHARED.POWER_WEIGHT               = deepProtect(SHARED.POWER_WEIGHT,               "POWER_WEIGHT")
SHARED.MASS_CATEGORIES            = deepProtect(SHARED.MASS_CATEGORIES,            "MASS_CATEGORIES")
SHARED.DIG_SPEED_THRESHOLD        = deepProtect(SHARED.DIG_SPEED_THRESHOLD,        "DIG_SPEED_THRESHOLD")
SHARED.PUNCTURE                   = deepProtect(SHARED.PUNCTURE,                   "PUNCTURE")
SHARED.HUD_DISPLAY                = deepProtect(SHARED.HUD_DISPLAY,                "HUD_DISPLAY")
SHARED.DEBUG                      = deepProtect(SHARED.DEBUG,                      "DEBUG")

if not table.copy then
    function table.copy(t)
        local copy = {}
        for k, v in pairs(t) do
            copy[k] = v
        end
        return copy
    end
end

do
    local required = {"CONFIG", "CALCULATION_CONSTANTS", "GROUND_CONFIG"}
    local ok = true
    for _, f in ipairs(required) do
        if SHARED[f] == nil then
            print("[TTD Shared ERROR] Missing required field: " .. f)
            ok = false
        end
    end

    if ok then
        local nested = {
            {"CONFIG", "WHEEL_SINKING"}, {"CONFIG", "FRICTION_PHYSICS"},
            {"CONFIG", "STATE_MANAGER"}, {"CONFIG", "DIFFICULTY_PRESETS"},
            {"CALCULATION_CONSTANTS", "MOISTURE"},
            {"CALCULATION_CONSTANTS", "SLIP"},
            {"CALCULATION_CONSTANTS", "TRAILER_SPECIFIC"},
        }
        for _, p in ipairs(nested) do
            local t = SHARED
            for _, k in ipairs(p) do
                t = t[k]
                if t == nil then
                    print("[TTD Shared ERROR] Missing: " .. table.concat(p, "."))
                    ok = false
                    break
                end
            end
            if not ok then break end
        end
    end

    if ok and (SHARED.CONFIG.BASE_MOISTURE < 0 or SHARED.CONFIG.BASE_MOISTURE > 1) then
        print("[TTD Shared WARN] BASE_MOISTURE out of range, resetting to 0.20")
        SHARED.CONFIG.BASE_MOISTURE = 0.20
    end
    if ok then
        g_TTD_Shared = SHARED
        print(string.format("[TTD Sh] loaded version %s", SHARED.VERSION))
    else
        print("[TTD Shared ERROR] Configuration contains errors!")
    end
end
