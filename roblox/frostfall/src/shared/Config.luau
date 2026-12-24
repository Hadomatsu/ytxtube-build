--!strict
-- Frostfall: shared contract. You are winter. Walk blooming meadows and freeze them.
local Config = {}

-- Field: GRID x GRID cells, centred on the world origin, ground top at y = 0.
Config.GRID = 64
Config.CELL = 3 -- studs

function Config.cellPosition(index: number): Vector3 -- index is 1..GRID*GRID
	local i = index - 1
	local x, z = i % Config.GRID, i // Config.GRID
	local half = (Config.GRID - 1) / 2
	return Vector3.new((x - half) * Config.CELL, 0, (z - half) * Config.CELL)
end

function Config.indexAt(position: Vector3): (number, number) -- grid x, z (may be outside 0..GRID-1)
	local half = (Config.GRID - 1) / 2
	return math.floor(position.X / Config.CELL + half + 0.5), math.floor(position.Z / Config.CELL + half + 0.5)
end

-- Meadows, played in order. value = flakes per frozen plant. goal = share frozen to advance.
Config.Biomes = {
	{ id = "clover", name = "Cloverdown", value = 1, goal = 0.95,
		stem = Color3.fromRGB(62, 130, 58), head = Color3.fromRGB(245, 245, 255), accent = Color3.fromRGB(255, 190, 60),
		ground = Color3.fromRGB(52, 74, 40), height = 2.2 },
	{ id = "poppy", name = "Redmere Poppies", value = 3, goal = 0.95,
		stem = Color3.fromRGB(70, 118, 52), head = Color3.fromRGB(222, 48, 44), accent = Color3.fromRGB(40, 24, 30),
		ground = Color3.fromRGB(70, 56, 36), height = 2.8 },
	{ id = "sunflower", name = "Goldenreach", value = 9, goal = 0.95,
		stem = Color3.fromRGB(90, 130, 40), head = Color3.fromRGB(255, 200, 30), accent = Color3.fromRGB(96, 56, 24),
		ground = Color3.fromRGB(84, 62, 34), height = 4.2 },
	{ id = "lavender", name = "Violet Hollow", value = 27, goal = 0.95,
		stem = Color3.fromRGB(84, 120, 82), head = Color3.fromRGB(150, 108, 224), accent = Color3.fromRGB(226, 204, 255),
		ground = Color3.fromRGB(54, 50, 66), height = 3.0 },
	{ id = "foxglove", name = "Foxglove Fen", value = 81, goal = 0.95,
		stem = Color3.fromRGB(46, 108, 82), head = Color3.fromRGB(238, 112, 176), accent = Color3.fromRGB(255, 226, 238),
		ground = Color3.fromRGB(36, 58, 52), height = 4.6 },
	{ id = "ember", name = "Emberbloom", value = 243, goal = 0.95,
		stem = Color3.fromRGB(96, 70, 44), head = Color3.fromRGB(255, 120, 30), accent = Color3.fromRGB(255, 226, 90),
		ground = Color3.fromRGB(52, 32, 28), height = 3.6 },
}

-- Upgrade cards. A pick is offered each time flakes reach the next cost; 3 random non-maxed cards.
Config.Cards = {
	{ id = "reach", name = "Long Winter", text = "Your frost reaches further", icon = "◎", max = 8 },
	{ id = "stride", name = "North Wind", text = "You walk faster", icon = "≋", max = 6 },
	{ id = "value", name = "Sharp Crystals", text = "Each plant gives more flakes", icon = "❄", max = 8 },
	{ id = "fox", name = "Rime Fox", text = "A fox runs and freezes for you", icon = "🦊", max = 5 },
	{ id = "owl", name = "Snow Owl", text = "An owl drops frost from above", icon = "🦉", max = 4 },
	{ id = "nova", name = "Cold Snap", text = "Press Q for a burst of frost", icon = "✸", max = 5 },
	{ id = "creep", name = "Creeping Ice", text = "Frozen plants spread the frost", icon = "✶", max = 5 },
}

Config.BASE_RADIUS = 5
Config.RADIUS_PER_LEVEL = 1.6
Config.BASE_WALKSPEED = 16
Config.SPEED_PER_LEVEL = 2.5
Config.VALUE_PER_LEVEL = 0.5 -- multiplier added per level
Config.NOVA_COOLDOWN = 8
Config.NOVA_RADIUS = 14
Config.NOVA_RADIUS_PER_LEVEL = 4

function Config.cardCost(picksSoFar: number): number
	return math.floor(25 * 1.32 ^ picksSoFar + 10 * picksSoFar)
end

--[[
NETWORK. Server creates folder ReplicatedStorage.Remotes with RemoteEvents:
  Snapshot (server -> client, on request): { biome: number, frozen: {number}, flakes: number,
      percent: number (0..1 of current biome), levels: {[cardId]: number}, offer: {cardId}?,
      nextCost: number, finished: boolean }
  Ready     (client -> server, no args): client asks for a Snapshot. Client fires it once its
      listeners are connected, and may repeat until a Snapshot arrives.
  Froze     (server -> all): indices: {number}, source: "player"|"fox"|"owl"|"nova"|"creep"
  Stats     (server -> all): flakes, percent, nextCost
  Offer     (server -> all): {cardId, cardId, cardId}  (1..3 entries)
  Pick      (client -> server): cardId
  Levels    (server -> all): {[cardId]: number}
  Biome     (server -> all): biomeIndex  (field resets, all plants alive)
  Nova      (client -> server, no args)
  NovaFx    (server -> all): position: Vector3, radius: number, cooldown: number
  Helpers   (server -> all, ~10/s): { foxes: {Vector3}, owls: {Vector3} }  ground / air positions
  Finished  (server -> all): seconds: number  (last biome done)
  Restart   (client -> server, no args): only valid when finished
World is co-op: one shared field, flakes and upgrades per server.
]]
return Config
