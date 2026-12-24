--!strict
-- The game itself, free of players, remotes and services: field, flakes, upgrade tree, helpers, meadows.
-- Main.server.luau feeds it player positions and sends out the events it collects.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Tuning = require(script.Parent.Tuning)

export type Source = "click" | "player" | "fox" | "owl" | "nova" | "creep"
type Fox = { position: Vector3, target: number? }
type Owl = { position: Vector3, target: number?, wait: number }

local GRID = Config.GRID
local COUNT = GRID * GRID
local SAVE_VERSION = 2
local NEIGHBOURS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local random = Random.new()
type Node = { id: string, max: number, cost: number, growth: number, needs: string?, needsLevel: number? }
local nodes: { [string]: Node } = {}
for _, node in Config.Nodes do
	nodes[node.id] = node :: any
end

local Winter = {}

Winter.biome = 1
Winter.flakes = 0
Winter.levels = {} :: { [string]: number }
Winter.finished = false
Winter.seconds = 0
Winter.frozenCount = 0
Winter.pause = nil :: number? -- seconds left before the next meadow, while the goal is reached

-- What changed since the last takeEvents().
type Events = {
	froze: { [Source]: { number } },
	stats: boolean,
	levels: boolean,
	biome: boolean,
	finished: boolean,
}
local function noEvents(): Events
	return { froze = {}, stats = false, levels = false, biome = false, finished = false }
end
local events = noEvents()

local frozen = buffer.create(COUNT) -- 1 byte per plant
local chill = buffer.create(COUNT * 4) -- f32 per plant
local toughness = table.create(COUNT, 1)
for index = 1, COUNT do
	toughness[index] = 1 + (random:NextNumber() * 2 - 1) * Tuning.TOUGHNESS_VARIATION
end

-- A set of plant indices with O(1) add, remove and random choice.
type Set = { list: { number }, place: { [number]: number } }
local function add(set: Set, index: number)
	if not set.place[index] then
		table.insert(set.list, index)
		set.place[index] = #set.list
	end
end
local function remove(set: Set, index: number)
	local place = set.place[index]
	if place then
		local last = table.remove(set.list) :: number
		if last ~= index then
			set.list[place] = last
			set.place[last] = place
		end
		set.place[index] = nil
	end
end

local blooming: Set = { list = {}, place = {} } -- every unfrozen plant
local frontier: Set = { list = {}, place = {} } -- unfrozen plants next to a frozen one

local foxes: { Fox } = {}
local owls: { Owl } = {}
local creepBudget = 0
local biomeToughness = 1
local helperPower = 1 -- fox, owl and burst keep up with part of the toughness of later meadows

local function level(id: string): number
	return Winter.levels[id] or 0
end

local function isFrozen(index: number): boolean
	return buffer.readu8(frozen, index - 1) == 1
end

local function markFrozen(index: number)
	buffer.writeu8(frozen, index - 1, 1)
	Winter.frozenCount += 1
	remove(blooming, index)
	remove(frontier, index)
	local x, z = (index - 1) % GRID, (index - 1) // GRID
	for _, step in NEIGHBOURS do
		local nx, nz = x + step[1], z + step[2]
		if nx >= 0 and nx < GRID and nz >= 0 and nz < GRID then
			local neighbour = nz * GRID + nx + 1
			if not isFrozen(neighbour) then
				add(frontier, neighbour)
			end
		end
	end
end

local function freeze(index: number, source: Source)
	if isFrozen(index) then
		return
	end
	markFrozen(index)
	Winter.flakes += Config.Biomes[Winter.biome].value * (1 + Config.VALUE_PER_LEVEL * level("value"))
	local batch = events.froze[source]
	if not batch then
		batch = {}
		events.froze[source] = batch
	end
	table.insert(batch, index)
	events.stats = true
end

-- Plants closer than `sure` freeze at once however tough they are.
-- Returns how many froze, and the closest plant that is still blooming.
local function chillAround(
	position: Vector3,
	radius: number,
	amount: number,
	source: Source,
	sure: number?
): (number, number?)
	local count = 0
	local nearest: number?, nearestDistance = nil, math.huge
	local reach = math.ceil(radius / Config.CELL)
	local cx, cz = Config.indexAt(position)
	for z = math.max(cz - reach, 0), math.min(cz + reach, GRID - 1) do
		for x = math.max(cx - reach, 0), math.min(cx + reach, GRID - 1) do
			local index = z * GRID + x + 1
			if not isFrozen(index) then
				local plant = Config.cellPosition(index)
				local dx, dz = plant.X - position.X, plant.Z - position.Z
				local distance = math.sqrt(dx * dx + dz * dz)
				if distance <= radius then
					local offset = (index - 1) * 4
					local cold = buffer.readf32(chill, offset)
						+ amount * (1 - (1 - Tuning.RIM_POWER) * distance / radius)
					buffer.writef32(chill, offset, cold)
					if cold >= biomeToughness * toughness[index] or (sure and distance <= sure) then
						freeze(index, source)
						count += 1
					elseif distance < nearestDistance then
						nearest, nearestDistance = index, distance
					end
				end
			end
		end
	end
	return count, nearest
end

local function resetField()
	buffer.fill(frozen, 0, 0)
	buffer.fill(chill, 0, 0)
	Winter.frozenCount = 0
	blooming.list, blooming.place = {}, {}
	frontier.list, frontier.place = {}, {}
	for index = 1, COUNT do
		add(blooming, index)
	end
	creepBudget = 0
	for _, fox in foxes do
		fox.target = nil
	end
	for _, owl in owls do
		owl.target = nil
	end
end

local function flat(position: Vector3): Vector3
	return Vector3.new(position.X, 0, position.Z)
end

local function moveTowards(from: Vector3, to: Vector3, step: number): Vector3
	local way = to - from
	local distance = way.Magnitude
	return if distance <= step then to else from + way * (step / distance)
end

local function syncHelpers(start: Vector3)
	while #foxes < level("fox") do
		table.insert(foxes, { position = flat(start), target = nil })
	end
	while #owls < level("owl") do
		table.insert(owls, {
			position = Vector3.new(start.X, Tuning.OWL_HEIGHT, start.Z),
			target = nil,
			wait = 1,
		})
	end
end

-- The closest of a few random blooming plants: cheap, and keeps several foxes apart.
local function foxTarget(fox: Fox): number?
	local best: number?, bestDistance = nil, math.huge
	local list = blooming.list
	if #list == 0 then
		return nil
	end
	for _ = 1, 24 do
		local index = list[random:NextInteger(1, #list)]
		local distance = (Config.cellPosition(index) - fox.position).Magnitude
		if distance < bestDistance then
			best, bestDistance = index, distance
		end
	end
	return best
end

-- The random blooming plant with the most blooming plants around it.
local function owlTarget(): number?
	local best: number?, bestCount = nil, -1
	local list = blooming.list
	if #list == 0 then
		return nil
	end
	local reach = math.floor(Tuning.OWL_RADIUS / Config.CELL)
	for _ = 1, 6 do
		local index = list[random:NextInteger(1, #list)]
		local x, z = (index - 1) % GRID, (index - 1) // GRID
		local count = 0
		for nz = math.max(z - reach, 0), math.min(z + reach, GRID - 1) do
			for nx = math.max(x - reach, 0), math.min(x + reach, GRID - 1) do
				if not isFrozen(nz * GRID + nx + 1) then
					count += 1
				end
			end
		end
		if count > bestCount then
			best, bestCount = index, count
		end
	end
	return best
end

local function stepHelpers(dt: number)
	for _, fox in foxes do
		local target = fox.target
		if not target or isFrozen(target) then
			target = foxTarget(fox)
			fox.target = target
		end
		if target then
			fox.position = moveTowards(fox.position, Config.cellPosition(target), Tuning.FOX_SPEED * dt)
			chillAround(fox.position, Tuning.FOX_RADIUS, Tuning.FOX_POWER * helperPower * dt, "fox")
		end
	end
	for _, owl in owls do
		owl.wait -= dt
		local target = owl.target
		if not target then
			target = owlTarget()
			owl.target = target
		end
		if target then
			local above = Config.cellPosition(target) + Vector3.new(0, Tuning.OWL_HEIGHT, 0)
			owl.position = moveTowards(owl.position, above, Tuning.OWL_SPEED * dt)
			if owl.wait <= 0 and (owl.position - above).Magnitude < 0.1 then
				chillAround(owl.position, Tuning.OWL_RADIUS, Tuning.OWL_DOSE * helperPower, "owl")
				owl.wait = Tuning.OWL_INTERVAL
				owl.target = nil
			end
		end
	end
end

local function stepCreep(dt: number)
	local creep = level("creep")
	if creep == 0 or #frontier.list == 0 then
		return
	end
	creepBudget += creep * Tuning.CREEP_PER_LEVEL * dt * COUNT / 4096
	while creepBudget >= 1 and #frontier.list > 0 do
		creepBudget -= 1
		freeze(frontier.list[random:NextInteger(1, #frontier.list)], "creep")
	end
end

local function checkGoal()
	if Winter.pause or Winter.frozenCount < Config.Biomes[Winter.biome].goal * COUNT then
		return
	end
	-- The last scattered plants give in at once, so the meadow ends fully white.
	for _, index in table.clone(blooming.list) do
		freeze(index, "creep")
	end
	Winter.pause = Tuning.ADVANCE_PAUSE
end

local function advance()
	Winter.pause = nil
	if Winter.biome >= #Config.Biomes then
		Winter.finished = true
		events.finished = true
		return
	end
	Winter.biome += 1
	resetField()
	events.biome = true
	events.stats = true
end

local function setToughness(players: number)
	local base = Tuning.toughness(Winter.biome)
	helperPower = (base / Tuning.toughness(1)) ^ Tuning.HELPER_KEEPS_UP
	local extra = if Winter.biome == 1 then 0 else math.max(players - 1, 0)
	biomeToughness = base * (1 + Tuning.COOP_TOUGHNESS * extra)
end

function Winter.walkSpeed(): number
	return Config.BASE_WALKSPEED + Config.SPEED_PER_LEVEL * level("stride")
end

function Winter.percent(): number
	return Winter.frozenCount / COUNT
end

-- positions: everyone able to freeze right now. players: how many share the field.
function Winter.step(dt: number, positions: { Vector3 }, players: number)
	if Winter.finished then
		return
	end
	Winter.seconds += dt
	setToughness(players)
	syncHelpers(positions[1] or Vector3.zero)
	if Winter.pause then
		Winter.pause -= dt
		if Winter.pause <= 0 then
			advance()
		end
	else
		local trail = level("trail")
		if trail > 0 then
			-- Walking faster must not mean freezing less, so the wind carries the same cold per stud.
			local power = Winter.walkSpeed()
				/ Config.BASE_WALKSPEED
				* (Tuning.TRAIL_POWER + Tuning.TRAIL_POWER_PER_LEVEL * (trail - 1))
			for _, position in positions do
				chillAround(position, Config.trailRadius(trail), power * dt, "player", Tuning.TRAIL_SURE)
			end
		end
		stepHelpers(dt)
		stepCreep(dt)
		checkGoal()
	end
end

-- Returns the burst radius, or nil when the burst is not possible now.
function Winter.nova(position: Vector3): number?
	local nova = level("nova")
	if nova == 0 or Winter.finished or Winter.pause then
		return nil
	end
	local radius = Config.NOVA_RADIUS + Config.NOVA_RADIUS_PER_LEVEL * (nova - 1)
	local dose = Tuning.NOVA_DOSE + Tuning.NOVA_DOSE_PER_LEVEL * (nova - 1)
	chillAround(position, radius, dose * helperPower, "nova")
	checkGoal()
	return radius
end

-- Returns the patch radius, or nil when clicking does nothing now.
function Winter.click(point: Vector3): number?
	if Winter.finished or Winter.pause then
		return nil
	end
	local touch = level("touch")
	local radius = Config.CLICK_RADIUS + Config.CLICK_RADIUS_PER_LEVEL * touch
	local dose = Tuning.CLICK_DOSE + Tuning.CLICK_DOSE_PER_LEVEL * touch
	local count, nearest = chillAround(point, radius, dose, "click")
	if count == 0 and nearest then
		freeze(nearest, "click") -- a click on blooming plants always pays off
	end
	checkGoal()
	return radius
end

function Winter.clickCooldown(): number
	return Config.CLICK_COOLDOWN - Config.CLICK_COOLDOWN_PER_LEVEL * level("quick")
end

function Winter.buy(id: string): boolean
	local node = nodes[id]
	if not node or Winter.finished or level(id) >= node.max then
		return false
	end
	if node.needs and level(node.needs) < (node.needsLevel or 1) then
		return false
	end
	local cost = Config.nodeCost(node, level(id))
	if Winter.flakes < cost then
		return false
	end
	Winter.flakes -= cost
	Winter.levels[id] = level(id) + 1
	events.levels = true
	events.stats = true
	return true
end

function Winter.reset()
	Winter.biome = 1
	Winter.flakes = 0
	Winter.levels = {}
	for _, node in Config.Nodes do
		Winter.levels[node.id] = 0
	end
	Winter.finished = false
	Winter.seconds = 0
	Winter.pause = nil
	table.clear(foxes)
	table.clear(owls)
	resetField()
	setToughness(1)
	events = noEvents()
end

function Winter.takeEvents(): Events
	local taken = events
	events = noEvents()
	return taken
end

function Winter.frozenList(): { number }
	local list = table.create(Winter.frozenCount)
	for index = 1, COUNT do
		if isFrozen(index) then
			table.insert(list, index)
		end
	end
	return list
end

function Winter.helperPositions(): ({ Vector3 }, { Vector3 })
	local ground, air = {}, {}
	for _, fox in foxes do
		table.insert(ground, fox.position)
	end
	for _, owl in owls do
		table.insert(air, owl.position)
	end
	return ground, air
end

-- Plain data for the DataStore. Version 1 had cards instead of the tree, such a run starts over. A finished run saves nothing to resume.
function Winter.serialize(): { [string]: any }
	if Winter.finished then
		return { version = SAVE_VERSION, fresh = true }
	end
	local bits = table.create(COUNT // 4 + 1)
	for start = 0, COUNT - 1, 4 do
		local digit = 0
		for bit = 0, 3 do
			if start + bit < COUNT and buffer.readu8(frozen, start + bit) == 1 then
				digit += 2 ^ bit
			end
		end
		table.insert(bits, string.format("%x", digit))
	end
	return {
		version = SAVE_VERSION,
		biome = Winter.biome,
		flakes = Winter.flakes,
		levels = table.clone(Winter.levels),
		seconds = Winter.seconds,
		grid = GRID,
		frozen = table.concat(bits),
	}
end

local function saneNumber(value: any, low: number, high: number): number
	if type(value) ~= "number" or value ~= value then
		return low
	end
	return math.clamp(value, low, high)
end

function Winter.restore(data: any)
	Winter.reset()
	if type(data) ~= "table" or data.version ~= SAVE_VERSION or data.fresh then
		return
	end
	Winter.biome = math.floor(saneNumber(data.biome, 1, #Config.Biomes))
	Winter.flakes = saneNumber(data.flakes, 0, 1e12)
	Winter.seconds = saneNumber(data.seconds, 0, 1e9)
	if type(data.levels) == "table" then
		for id, node in nodes do
			Winter.levels[id] = math.floor(saneNumber(data.levels[id], 0, node.max))
		end
	end
	if data.grid == GRID and type(data.frozen) == "string" then
		for place = 1, math.min(#data.frozen, math.ceil(COUNT / 4)) do
			local digit = tonumber(string.sub(data.frozen, place, place), 16) or 0
			for bit = 0, 3 do
				local index = (place - 1) * 4 + bit + 1
				if index <= COUNT and bit32.btest(digit, 2 ^ bit) then
					markFrozen(index)
				end
			end
		end
	end
	-- Saved during the pause after the goal: the first step starts that pause again.
end

Winter.reset()

return Winter
