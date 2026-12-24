--!strict
-- Server-only pacing numbers. Config holds the shared contract, this holds how fast frost bites.
-- Every frost source adds "chill" to the plants it touches; a plant freezes once its chill
-- reaches its toughness. Plants under your feet chill fastest, plants at the rim slowest.
local Tuning = {}

-- Toughness per meadow: seconds a plant right next to a level 1 trail walker needs to freeze.
Tuning.Toughness = { 0.33, 5, 10, 17, 26, 37 }
function Tuning.toughness(biome: number): number
	return Tuning.Toughness[math.min(biome, #Tuning.Toughness)]
end
Tuning.TOUGHNESS_VARIATION = 0.3 -- each plant is up to this share tougher or weaker (uneven frost edge)
Tuning.COOP_TOUGHNESS = 0.8 -- extra toughness per additional player, from the second meadow on

Tuning.RIM_POWER = 0.2 -- chill at the edge of a radius, relative to its centre

Tuning.CLICK_DOSE = 2.2 -- enough to freeze the whole patch in the first meadow
Tuning.CLICK_DOSE_PER_LEVEL = 0.3

Tuning.TRAIL_SURE = 1.5 -- plants this close to a walker freeze at once, in every meadow
Tuning.TRAIL_POWER = 1 -- chill per second
Tuning.TRAIL_POWER_PER_LEVEL = 0.4

-- Share (as a power, 0 to 1) of the later meadows' extra toughness that fox, owl and burst make up for.
Tuning.HELPER_KEEPS_UP = 0.4

Tuning.FOX_SPEED = 13
Tuning.FOX_RADIUS = 4
Tuning.FOX_POWER = 0.9 -- chill per second

Tuning.OWL_SPEED = 20
Tuning.OWL_HEIGHT = 20
Tuning.OWL_INTERVAL = 6 -- shortest time between two drops of one owl
Tuning.OWL_RADIUS = 7
Tuning.OWL_DOSE = 2.2

Tuning.NOVA_DOSE = 1
Tuning.NOVA_DOSE_PER_LEVEL = 0.2

Tuning.CREEP_PER_LEVEL = 0.35 -- plants per second and level, on a 64 x 64 field

Tuning.ADVANCE_PAUSE = 3.5 -- seconds between reaching the goal and the next meadow

return Tuning
