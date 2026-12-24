--!strict
-- Server-only pacing numbers. Config holds the shared contract, this holds how fast frost bites.
-- Every frost source adds "chill" to the plants it touches; a plant freezes once its chill
-- reaches its toughness. Plants under your feet chill fastest, plants at the rim slowest.
local Tuning = {}

-- Toughness per meadow: seconds a plant right next to an unupgraded player needs to freeze.
-- Both lists give a run of roughly 30 to 45 minutes. Few meadows have to be much tougher for that.
local FEW_MEADOWS = { 0.33, 6.5, 14 }
local MANY_MEADOWS = { 0.33, 2.1, 3.7, 5.3, 7, 8.6 } -- tuned for six
function Tuning.toughness(biome: number, meadows: number): number
	local list = if meadows <= 4 then FEW_MEADOWS else MANY_MEADOWS
	return list[math.min(biome, #list)]
end
Tuning.TOUGHNESS_VARIATION = 0.3 -- each plant is up to this share tougher or weaker (uneven frost edge)
Tuning.COOP_TOUGHNESS = 0.8 -- extra toughness per additional player, from the second meadow on

Tuning.RIM_POWER = 0.2 -- chill at the edge of a radius, relative to its centre

Tuning.FOX_SPEED = 13
Tuning.FOX_RADIUS = 4
Tuning.FOX_POWER = 0.9 -- chill per second

Tuning.OWL_SPEED = 20
Tuning.OWL_HEIGHT = 20
Tuning.OWL_INTERVAL = 6 -- shortest time between two drops of one owl
Tuning.OWL_RADIUS = 7
Tuning.OWL_DOSE = 2.2

Tuning.NOVA_DOSE = 1.5
Tuning.NOVA_DOSE_PER_LEVEL = 0.35

Tuning.CREEP_PER_LEVEL = 0.35 -- plants per second and level, on a 64 x 64 field

Tuning.ADVANCE_PAUSE = 3.5 -- seconds between reaching the goal and the next meadow

return Tuning
