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
		stem = Color3.fromRGB(70, 148, 48), head = Color3.fromRGB(250, 247, 252), accent = Color3.fromRGB(255, 206, 120),
		ground = Color3.fromRGB(70, 132, 40), height = 1.7 },
	{ id = "poppy", name = "Redmere Poppies", value = 3, goal = 0.95,
		stem = Color3.fromRGB(74, 134, 46), head = Color3.fromRGB(230, 34, 28), accent = Color3.fromRGB(38, 24, 34),
		ground = Color3.fromRGB(104, 136, 42), height = 1.9 },
	{ id = "sunflower", name = "Goldenreach", value = 9, goal = 0.95,
		stem = Color3.fromRGB(70, 142, 46), head = Color3.fromRGB(255, 198, 24), accent = Color3.fromRGB(98, 50, 32),
		ground = Color3.fromRGB(70, 132, 44), height = 2.5 },
	{ id = "lavender", name = "Violet Hollow", value = 27, goal = 0.95,
		stem = Color3.fromRGB(70, 132, 54), head = Color3.fromRGB(164, 78, 238), accent = Color3.fromRGB(222, 176, 255),
		ground = Color3.fromRGB(74, 134, 48), height = 2.1 },
	{ id = "foxglove", name = "Foxglove Fen", value = 81, goal = 0.95,
		stem = Color3.fromRGB(72, 128, 50), head = Color3.fromRGB(246, 96, 156), accent = Color3.fromRGB(255, 184, 128),
		ground = Color3.fromRGB(104, 142, 44), height = 2.8 },
	{ id = "ember", name = "Emberbloom", value = 243, goal = 0.95,
		stem = Color3.fromRGB(78, 124, 44), head = Color3.fromRGB(255, 122, 26), accent = Color3.fromRGB(255, 230, 80),
		ground = Color3.fromRGB(74, 112, 42), height = 1.9 },
}

-- Upgrade TREE, bought with flakes (flakes are spent). Play starts with clicking; "trail" later
-- unlocks freezing by walking. A node is buyable once `needs` reaches `needsLevel`.
-- `col`/`row` place it in the tree UI (col -2..2, row 0 at the top).
Config.Nodes = {
	{ id = "touch", name = "Frost Touch", text = "Your click freezes a bigger patch", icon = "❄", max = 6, cost = 10, growth = 3.6, col = 0, row = 0 },
	{ id = "quick", name = "Quick Breath", text = "Click again sooner", icon = "≋", max = 5, cost = 30, growth = 4, needs = "touch", needsLevel = 1, col = -1, row = 1 },
	{ id = "value", name = "Sharp Crystals", text = "Each plant gives more flakes", icon = "◆", max = 8, cost = 50, growth = 3.6, needs = "touch", needsLevel = 1, col = 1, row = 1 },
	{ id = "trail", name = "Frozen Footsteps", text = "Plants freeze as you walk over them", icon = "✶", max = 6, cost = 2000, growth = 2.9, needs = "touch", needsLevel = 3, col = 0, row = 2 },
	{ id = "fox", name = "Rime Fox", text = "A fox runs and freezes for you", icon = "🦊", max = 5, cost = 350, growth = 5, needs = "quick", needsLevel = 2, col = -2, row = 2 },
	{ id = "creep", name = "Creeping Ice", text = "Frozen plants spread the frost", icon = "✺", max = 5, cost = 600, growth = 4.6, needs = "value", needsLevel = 3, col = 2, row = 2 },
	{ id = "stride", name = "North Wind", text = "You walk faster", icon = "➤", max = 6, cost = 700, growth = 3.7, needs = "trail", needsLevel = 1, col = -1, row = 3 },
	{ id = "nova", name = "Cold Snap", text = "Press Q for a burst of frost", icon = "✸", max = 5, cost = 1800, growth = 4.4, needs = "trail", needsLevel = 2, col = 1, row = 3 },
	{ id = "owl", name = "Snow Owl", text = "An owl drops frost from above", icon = "🦉", max = 4, cost = 1500, growth = 6.5, needs = "fox", needsLevel = 2, col = -2, row = 3 },
}

Config.CLICK_RADIUS = 3.5
Config.CLICK_RADIUS_PER_LEVEL = 1.3
Config.CLICK_COOLDOWN = 1.1
Config.CLICK_COOLDOWN_PER_LEVEL = 0.15 -- subtracted per level of "quick"
Config.CLICK_RANGE = 45 -- studs from the player

-- Walking aura radius; 0 until "trail" is bought.
function Config.trailRadius(level: number): number
	return if level <= 0 then 0 else 4 + (level - 1) * 1.6
end

Config.BASE_WALKSPEED = 16
Config.SPEED_PER_LEVEL = 2.5
Config.VALUE_PER_LEVEL = 0.5 -- multiplier added per level
Config.NOVA_COOLDOWN = 8
Config.NOVA_RADIUS = 14
Config.NOVA_RADIUS_PER_LEVEL = 4

function Config.nodeCost(node, level: number): number -- price of going from level to level+1
	return math.floor(node.cost * node.growth ^ level + 0.5)
end

--[[
NETWORK. Server creates folder ReplicatedStorage.Remotes with RemoteEvents:
  Snapshot (server -> client, on request): { biome: number, frozen: {number}, flakes: number,
      percent: number (0..1 of current biome), levels: {[nodeId]: number}, finished: boolean }
  Ready     (client -> server, no args): client asks for a Snapshot. Client fires it once its
      listeners are connected, and may repeat until a Snapshot arrives.
  Froze     (server -> all): indices: {number}, source: "click"|"player"|"fox"|"owl"|"nova"|"creep"
  Stats     (server -> all): flakes, percent   (positional)
  Click     (client -> server): point: Vector3 on the ground the player is aiming at
  ClickFx   (server -> clicking player): point: Vector3, radius: number, cooldown: number
  Buy       (client -> server): nodeId
  Levels    (server -> all): {[nodeId]: number}
  Biome     (server -> all): biomeIndex  (field resets, all plants alive)
  Nova      (client -> server, no args)
  NovaFx    (server -> all): position: Vector3, radius: number, cooldown: number
  Helpers   (server -> all, ~10/s): { foxes: {Vector3}, owls: {Vector3} }  ground / air positions
  Finished  (server -> all): seconds: number  (last biome done)
  Restart   (client -> server, no args): only valid when finished
World is co-op: one shared field, flakes and upgrades per server.
]]
return Config
