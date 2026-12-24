--!strict
-- Renders the field as seen from first person, in two layers.
--
-- Far layer, every cell: a stalk, a head and a trim part (second tier, seed disc or glowing eye)
-- that keeps the flower's outline. When a plant freezes, its trim part becomes its snow tile.
-- Detail layer: pools of rigs that add to the far parts of the cells around the camera. The
-- nearest cells get "full" rigs (bloom, leaves, grass), a ring around them "bloom" rigs. When you
-- walk, rigs are taken from behind you and reused ahead.
--
-- Part budget with GRID = 64:
--   far     4096 x 3 + 1 turf = 12289
--   detail  at most DETAIL_PARTS: 6780 on desktop, 2680 on phones. The ring of bloom rigs is as
--           wide as that budget allows for the meadow's flower.
-- Only native part shapes, no SpecialMesh, no shadows. Per frame work is limited to plants near
-- the camera (half of them each frame) and to a capped number of freezing plants.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Effects = require(script.Parent.Effects)

local PHONE = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local DETAIL_CELLS = if PHONE then 11 else 16 -- widest radius of the detail layer
local FULL_RIGS = if PHONE then 81 else 253 -- cells within 5 or 9 cells of the camera
local DETAIL_PARTS = if PHONE then 2680 else 6780
-- Meadows with a big landmark get a slightly smaller detail layer, so their total stays the same.
local DETAIL_LESS: { [string]: number } = if PHONE then { clover = 40, sunflower = 350, ember = 30 } else { sunflower = 620 }
local SWAY_RADIUS = if PHONE then 16 else 25 -- studs
local ANIMATE_RADIUS = if PHONE then 48 else 75 -- studs; farther plants just change colour
local MAX_ANIMATED = if PHONE then 50 else 130 -- plants animated in one frame
local MAX_FLIPS = if PHONE then 120 else 250 -- plants that change without animation, per frame
local NEW_RIGS, MOVED_RIGS = 5, 14 -- per frame
local LOAD_SLICE = 0.007 -- seconds of building per frame

local FREEZE_TIME = 0.75
local WAVE_SPEED = 42 -- studs per second
local MAX_DELAY = 0.7
local BRUSH_RADIUS = 4.5 -- plants lean out of your way

local ICE = Color3.fromRGB(178, 226, 255)
local ICE_DEEP = Color3.fromRGB(104, 164, 218)
local SNOW = Color3.fromRGB(234, 243, 255)
local PARKED = CFrame.new(0, -60, 0) -- unused rigs wait here
local FLASH = Color3.new(1, 1, 1)
local CLASSES = { 0.5, 0.74, 0.98, 1.22 } -- plant sizes

local BLOCK, ROUND, WEDGE = Enum.PartType.Block, Enum.PartType.Cylinder, Enum.PartType.Wedge
local PLAIN, FROZEN = Enum.Material.SmoothPlastic, Enum.Material.Ice

type Role = "stem" | "leaf" | "head" | "accent" | "glow" | "crystal"
type Piece = { shape: Enum.PartType, size: Vector3, offset: CFrame, role: Role }
type Look = { shape: Enum.PartType, far: Vector3, near: Vector3, offset: CFrame }
type Trim = { shape: Enum.PartType, size: Vector3, offset: CFrame, role: Role }
type Species = {
	head: Look, trim: Trim, pieces: { Piece },
	bloom: number, -- the first `bloom` pieces make a bloom rig
	roll: number, -- how far the head is turned from one plant size to the next
}
type Sized = {
	height: number, headFar: Vector3, headNear: Vector3, headOffset: CFrame, trimSize: Vector3, trimOffset: CFrame,
	sizes: { Vector3 }, offsets: { CFrame }, rise: { number },
}
type Rig = { parts: { Part }, full: boolean, owner: Plant?, class: number, shade: number, frozen: boolean? }
type Plant = {
	base: Vector3, yaw: number, lean: number, phase: number, class: number, shade: number,
	tiltX: number, tiltZ: number, stage: number, -- 0 alive, 1 freezing, 2 frozen
	startAt: number, instant: boolean, progress: number,
	stalk: Part, head: Part, rig: Rig?,
	tile: Part, tileAt: CFrame, tileSize: number, laid: boolean, round: boolean, -- not laid: the tile part is the trim
}

local Plants = {}
local plants: { Plant } = {}
local fullRigs: { Rig }, bloomRigs: { Rig } = {}, {}
local active: { Plant } = {}
local loaded = false
local loadId = 0
local frame = 0
local lastX, lastZ, settled = -999, -999, false

local folder = Instance.new("Folder")
folder.Name = "Field"
folder.Parent = Workspace
local rigFolder = Instance.new("Folder")
rigFolder.Name = "Detail"
rigFolder.Parent = folder

local function newPart(parent: Instance, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Shape, p.Size, p.CFrame = shape, size, cf
	p.Color, p.Material = color, material
	p.Parent = parent
	return p
end

-- Cells around the camera, nearest first.
local around: { { x: number, z: number, d: number } } = {}
for z = -DETAIL_CELLS, DETAIL_CELLS do
	for x = -DETAIL_CELLS, DETAIL_CELLS do
		local d = math.sqrt(x * x + z * z)
		if d <= DETAIL_CELLS then table.insert(around, { x = x, z = z, d = d }) end
	end
end
table.sort(around, function(a: { d: number }, b: { d: number }) return a.d < b.d end)
local detailCells = 0 -- how many of these cells get a rig in the current meadow

---------------------------------------------------------------------------------------------------
-- Flowers. Built at size 1 with the root at the origin; h is the height of the bloom.
---------------------------------------------------------------------------------------------------
local TURN = math.pi * 2
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- turns a cylinder's axis from X to Y

local function species(id: string, h: number): Species
	local rng = Random.new(#id * 31 + 5)
	local pieces: { Piece } = {}
	local function add(shape: Enum.PartType, size: Vector3, offset: CFrame, role: Role)
		table.insert(pieces, { shape = shape, size = size, offset = offset, role = role })
	end
	local function box(x: number, y: number, z: number, at: CFrame, role: Role) add(BLOCK, Vector3.new(x, y, z), at, role) end
	local function disc(d: number, thick: number, at: CFrame, role: Role) add(ROUND, Vector3.new(thick, d, d), at * UPRIGHT, role) end
	-- A pointed leaf rising from `at`, `out` radians away from upright.
	local function blade(length: number, width: number, at: CFrame, out: number, role: Role)
		add(WEDGE, Vector3.new(0.09, length, width), at * CFrame.Angles(out, 0, 0) * CFrame.new(0, length / 2, 0) * CFrame.Angles(0, math.pi / 2, 0), role)
	end
	local function ring(angle: number, radius: number, y: number): CFrame
		return CFrame.new(0, y, 0) * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, radius)
	end
	-- `count` flat points around `at`, each `reach` long from the middle. One wedge makes a whole
	-- point: its sharp corner is the tip and its square corner hides under the next point.
	-- `lift` tilts every other point, so neighbours catch the light differently.
	local function star(count: number, reach: number, tip: number, thick: number, lift: number, at: CFrame, role: Role)
		local half, notch = tip / 2, math.tan(math.pi / count)
		local leg = notch / (math.sin(half) + notch * math.cos(half)) * reach
		local width = leg * math.tan(tip)
		local along = Vector3.new(math.sin(half), 0, math.cos(half))
		local across = Vector3.new(-math.cos(half), 0, math.sin(half))
		for k = 1, count do
			local middle = Vector3.new(0, 0, reach) - along * (leg / 2) - across * (width / 2)
			add(WEDGE, Vector3.new(thick, leg, width),
				at * CFrame.Angles(0, k / count * TURN, 0) * CFrame.Angles(if k % 2 == 0 then lift else -lift, 0, 0) * CFrame.fromMatrix(middle, Vector3.new(0, -1, 0), along, across), role)
		end
	end
	-- A thin side stem from the ground; returns the frame of its tip.
	local function shoot(angle: number, length: number, out: number): CFrame
		local root = ring(angle, 0.12, 0) * CFrame.Angles(out, 0, 0)
		box(0.12, length, 0.12, root * CFrame.new(0, length / 2, 0), "stem")
		return root * CFrame.new(0, length, 0)
	end
	-- Broad pointed leaves around the foot of the plant.
	local function grass(count: number, length: number, width: number)
		for k = 1, count do
			blade(length * rng:NextNumber(0.75, 1.2), width * rng:NextNumber(0.75, 1.25),
				ring(k / count * TURN + rng:NextNumber(-0.5, 0.5), rng:NextNumber(0.3, 1.1), -0.05), rng:NextNumber(0.1, 0.55), "leaf")
		end
	end

	-- Ice that breaks out of the ground when the plant freezes.
	for k = 0, 1 do
		local length = 1.7 - k * 0.5
		add(WEDGE, Vector3.new(0.42, length, 0.5), ring(k * 2.7 + 1, 0.55, 0) * CFrame.Angles(0.35, k, 0) * CFrame.new(0, length / 2 - 0.1, 0), "crystal")
	end

	local top = CFrame.new(0, h, 0)
	local head: Look
	local trim: Trim
	local bloom = 0
	local roll = 0

	if id == "poppy" then
		-- Open cup of broad petals around a black centre.
		top *= CFrame.Angles(0.3, 0, 0)
		-- An upside-down wedge: flat rim, sloping underside.
		head = { shape = WEDGE, far = Vector3.new(1.75, 0.8, 1.75), near = Vector3.new(1.15, 0.14, 1.15), offset = top * CFrame.Angles(0, 0, math.pi) }
		trim = { shape = BLOCK, size = Vector3.new(0.65, 0.3, 0.65), offset = top * CFrame.new(0, 0.45, 0), role = "accent" }
		for k = 0, 5 do
			box(1.05, 0.12, 0.9, top * CFrame.Angles(0, k * TURN / 6, 0) * CFrame.new(0, 0.28, 0.76) * CFrame.Angles(-0.75, 0, 0), "head")
		end
		disc(0.58, 0.36, top * CFrame.new(0, 0.2, 0), "accent")
		bloom = #pieces
		local bud = shoot(2.2, h * 0.7, 0.3)
		box(0.4, 0.5, 0.4, bud, "head")
		grass(6, 1.15, 0.6)
	elseif id == "sunflower" then
		-- Eight chunky pointed petals around a big brown face.
		top *= CFrame.Angles(1.05, 0, 0)
		head = { shape = BLOCK, far = Vector3.new(2.1, 0.2, 2.1), near = Vector3.new(1.4, 0.16, 1.4), offset = top * CFrame.Angles(0, math.pi / 4, 0) }
		roll = 0.45
		trim = { shape = ROUND, size = Vector3.new(0.3, 1.2, 1.2), offset = top * CFrame.new(0, 0.12, 0) * UPRIGHT, role = "accent" }
		star(8, 1.55, math.rad(62), 0.24, 0.05, top, "head")
		disc(1.35, 0.3, top * CFrame.new(0, 0.1, 0), "accent")
		bloom = #pieces
		disc(1.2, 0.2, top * CFrame.new(0, -0.16, 0), "leaf")
		for k = 0, 1 do
			box(0.8, 0.1, 1.25, ring(k * math.pi + 1.3, 0.75, h * (0.42 + k * 0.14)) * CFrame.Angles(0.35, 0, 0), "leaf")
		end
		grass(3, 1.35, 0.75)
	elseif id == "lavender" then
		-- A spike of stacked blocks, each turned against the one below, with a smaller spike beside it.
		head = { shape = BLOCK, far = Vector3.new(0.44, h * 0.56, 0.44), near = Vector3.new(0.4, h * 0.5, 0.4), offset = CFrame.new(0, h * 0.86, 0) }
		trim = { shape = BLOCK, size = Vector3.new(0.74, h * 0.3, 0.74), offset = CFrame.new(0, h * 0.76, 0) * CFrame.Angles(0, 0.7, 0), role = "head" }
		for k = 0, 4 do
			local w = 0.76 - k * k * 0.026
			box(w, 0.34, w, CFrame.new(0, h * 0.62 + k * 0.4, 0) * CFrame.Angles(0, k * 0.8, 0), "head")
		end
		bloom = #pieces
		local tip = shoot(0.8, h * 0.5, 0.3)
		for k = 0, 2 do
			local w = 0.6 - k * 0.12
			box(w, 0.3, w, tip * CFrame.new(0, k * 0.34, 0) * CFrame.Angles(0, k * 0.75, 0), "head")
		end
		grass(6, 1.25, 0.6)
	elseif id == "foxglove" then
		-- A tall spire hung with flared bells, largest at the bottom.
		head = { shape = WEDGE, far = Vector3.new(0.7, h * 0.56, 0.6), near = Vector3.new(0.2, h * 0.5, 0.2), offset = CFrame.new(0, h * 0.78, -0.2) }
		trim = { shape = WEDGE, size = Vector3.new(0.95, h * 0.44, 0.6), offset = CFrame.new(0, h * 0.7, 0.3) * CFrame.Angles(0, math.pi, 0), role = "head" }
		local bells: { { at: CFrame, s: number } } = {}
		for k = 0, 5 do
			local s = 1.15 - k * 0.12
			bells[k + 1] = { at = ring(k * 2.4, 0.4 * s, h * (0.52 + k * 0.085)) * CFrame.Angles(-0.3, 0, 0), s = s }
		end
		for _, b in bells do
			add(WEDGE, Vector3.new(0.56, 0.95, 0.56) * b.s, b.at * CFrame.Angles(0, math.pi, 0), "head")
		end
		bloom = #pieces
		for _, b in bells do
			box(0.74 * b.s, 0.2 * b.s, 0.7 * b.s, b.at * CFrame.new(0, -0.42 * b.s, 0.02), "head")
			box(0.32 * b.s, 0.24 * b.s, 0.32 * b.s, b.at * CFrame.new(0, -0.6 * b.s, 0.02), "accent")
		end
		blade(0.55, 0.24, CFrame.new(0, h, 0), 0.05, "leaf")
		grass(2, 1.5, 0.85)
	elseif id == "ember" then
		-- A flat, chunky five point star with a smaller glowing star in the middle.
		top *= CFrame.Angles(0.7, 0, 0)
		head = { shape = BLOCK, far = Vector3.new(1.45, 0.3, 1.45), near = Vector3.new(0.7, 0.24, 0.7), offset = top }
		trim = { shape = BLOCK, size = Vector3.new(0.8, 0.2, 0.8), offset = top * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, math.pi / 4, 0), role = "glow" }
		star(5, 1.2, math.rad(55), 0.3, 0, top, "head")
		disc(0.52, 0.12, top * CFrame.new(0, 0.15, 0), "glow")
		bloom = #pieces
		star(5, 0.56, math.rad(55), 0.12, 0, top * CFrame.new(0, 0.14, 0), "glow")
		grass(5, 1.2, 0.7)
	else
		-- Clover: a puffy faceted ball over big leaves of three pads.
		-- Three cubes, each turned an eighth about its own axis: together an even, many-sided ball.
		-- The whole ball is tipped so that the far head, a single cube, stands on its corner.
		local corner = top * CFrame.Angles(0.615, 0, math.pi / 4)
		local ball = corner * CFrame.Angles(0, -math.pi / 4, 0)
		head = { shape = BLOCK, far = Vector3.new(0.9, 0.9, 0.9), near = Vector3.new(0.86, 0.86, 0.86), offset = corner }
		-- Far away the trim is a leaf, so the meadow stays green between the white balls.
		trim = { shape = ROUND, size = Vector3.new(0.12, 2.5, 2.5), offset = CFrame.new(0.5, h * 0.42, 0.4) * CFrame.Angles(0.3, 0, 0.1) * UPRIGHT, role = "leaf" }
		box(0.86, 0.86, 0.86, ball * CFrame.Angles(math.pi / 4, 0, 0), "head")
		box(0.86, 0.86, 0.86, ball * CFrame.Angles(0, 0, math.pi / 4), "head")
		for t = 0, 1 do
			local hub = ring(t * 2.8 + 0.6, 1.05, h * (0.46 - t * 0.14)) * CFrame.Angles(0.3, 0, 0)
			for k = 0, 2 do
				disc(1.6, 0.14, hub * CFrame.Angles(0, k * TURN / 3, 0) * CFrame.new(0, 0.03 * k, 0.82) * CFrame.Angles(-0.2, 0, 0), "leaf")
			end
			if t == 0 then bloom = #pieces end -- one big leaf shows from farther away too
		end
		local bud = shoot(2.6, h * 0.6, 0.4)
		for k = 0, 1 do box(0.46, 0.44, 0.46, bud * CFrame.Angles(k * 0.8, 0.4, k * 0.7), "head") end
		grass(2, 1.1, 0.5)
	end
	return { head = head, trim = trim, pieces = pieces, bloom = bloom, roll = roll }
end

---------------------------------------------------------------------------------------------------
-- Current meadow
---------------------------------------------------------------------------------------------------
local current: Species
local sized: { Sized } = {}
local alive: { { [string]: Color3 } } = {} -- [shade][role]
local iced: { [string]: Color3 } = {}

local function prepare(biome: any)
	current = species(biome.id, biome.height)
	detailCells = math.min(#around, FULL_RIGS + (DETAIL_PARTS - (DETAIL_LESS[biome.id] or 0) - FULL_RIGS * #current.pieces) // current.bloom)
	table.clear(sized)
	for c, scale in CLASSES do
		local s: Sized = {
			height = biome.height * scale, headFar = current.head.far * scale, headNear = current.head.near * scale,
			headOffset = current.head.offset.Rotation * CFrame.Angles(0, (c - 2) * current.roll, 0) + current.head.offset.Position * scale,
			trimSize = current.trim.size * scale,
			trimOffset = current.trim.offset.Rotation + current.trim.offset.Position * scale,
			sizes = {}, offsets = {}, rise = {},
		}
		for k, piece in current.pieces do
			s.sizes[k] = piece.size * scale
			s.offsets[k] = piece.offset.Rotation + piece.offset.Position * scale
			s.rise[k] = math.clamp(piece.offset.Y / biome.height, 0, 1)
		end
		sized[c] = s
	end
	local white, dark = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
	table.clear(alive)
	for shade = 1, 3 do
		local function vary(c: Color3, by: number): Color3
			return if shade == 1 then c:Lerp(dark, by) elseif shade == 3 then c:Lerp(white, by) else c
		end
		alive[shade] = {
			stem = vary(biome.stem, 0.12), leaf = vary(biome.stem:Lerp(Color3.fromRGB(112, 184, 52), 0.6), 0.14),
			head = vary(biome.head, 0.1), accent = biome.accent, glow = biome.accent, crystal = ICE,
		}
	end
	iced = {
		stem = ICE_DEEP, leaf = ICE_DEEP:Lerp(ICE, 0.45), head = ICE:Lerp(biome.head, 0.14),
		accent = SNOW, glow = SNOW, crystal = ICE:Lerp(SNOW, 0.4),
	}
end

---------------------------------------------------------------------------------------------------
-- Posing and painting
---------------------------------------------------------------------------------------------------
local function stalkSize(plant: Plant, stretch: number): Vector3
	local h = sized[plant.class].height * stretch
	-- Far away one leafy wedge stands in for stem and leaves; up close it is only the stem.
	local rig = plant.rig
	return if rig and rig.full then Vector3.new(0.2, h, 0.2) else Vector3.new(0.26, h, 1.1)
end

local function pose(plant: Plant, stretch: number, sunk: number, list: { BasePart }, cfs: { CFrame })
	local s = sized[plant.class]
	local root = CFrame.new(plant.base) * CFrame.Angles(plant.tiltX, 0, plant.tiltZ) * CFrame.Angles(0, plant.yaw, 0)
	local rig = plant.rig
	local n = #list
	list[n + 1] = plant.stalk
	-- The wedge's point is on its back edge, so shift it to end under the bloom.
	cfs[n + 1] = root * CFrame.Angles(0, math.pi / 2, 0) * CFrame.new(0, s.height * stretch / 2, if rig and rig.full then 0 else -0.5)
	list[n + 2] = plant.head
	local headAt = s.headOffset
	cfs[n + 2] = root * (headAt + Vector3.new(0, headAt.Y * (stretch - 1), 0))
	if rig then
		n += 2
		local pieces, offsets = current.pieces, s.offsets
		for k, part in rig.parts do
			local offset = offsets[k]
			if pieces[k].role == "crystal" then
				if sunk > 0 then offset += Vector3.new(0, -1.5 * sunk, 0) end
			elseif stretch ~= 1 then
				offset += Vector3.new(0, offset.Y * (stretch - 1), 0)
			end
			list[n + k] = part
			cfs[n + k] = root * offset
		end
	elseif not plant.laid then
		list[n + 3] = plant.tile
		cfs[n + 3] = root * s.trimOffset
	end
end

local function paintRig(plant: Plant, rig: Rig, frozen: boolean)
	if rig.frozen == frozen and (frozen or rig.shade == plant.shade) then return end
	local palette = if frozen then iced else alive[plant.shade]
	for k, part in rig.parts do
		local role = current.pieces[k].role
		part.Color = palette[role]
		part.Material = if frozen then FROZEN elseif role == "glow" then Enum.Material.Neon else PLAIN
		if role == "crystal" then part.Transparency = if frozen then 0 else 1 end
	end
	rig.frozen, rig.shade = frozen, plant.shade
end

-- Sizes the far parts for a plant with or without a rig. The rig replaces the trim.
local function setHeadAndStalk(plant: Plant)
	local s = sized[plant.class]
	plant.head.Size = if plant.rig then s.headNear else s.headFar
	plant.stalk.Size = stalkSize(plant, 1)
	if not plant.laid then plant.tile.Transparency = if plant.rig then 1 else 0 end
end

local function setTrim(plant: Plant)
	local tile, trim = plant.tile, current.trim
	plant.laid, plant.round = false, false
	tile.Shape, tile.Size = trim.shape, sized[plant.class].trimSize
	tile.Color = alive[plant.shade][trim.role]
	tile.Material = if trim.role == "glow" then Enum.Material.Neon else PLAIN
end

-- Turns the trim into the plant's snow tile.
local function layTile(plant: Plant, round: boolean)
	local tile = plant.tile
	plant.laid, plant.round = true, round
	tile.Shape = if round then ROUND else BLOCK
	tile.Color, tile.Material, tile.Transparency = SNOW, Enum.Material.Snow, 0
	tile.CFrame = if round then plant.tileAt * UPRIGHT else plant.tileAt
end

local function setTile(plant: Plant, spread: number)
	local size = plant.tileSize * spread
	-- A circle has to be wider than a square to reach the corners of its cell.
	plant.tile.Size = if plant.round then Vector3.new(0.1, size * 1.22, size * 1.22) else Vector3.new(size, 0.1, size)
end

local function finish(plant: Plant, list: { BasePart }, cfs: { CFrame })
	plant.stage, plant.progress = 2, 1
	plant.stalk.Color, plant.stalk.Material = iced.stem, FROZEN
	plant.head.Color, plant.head.Material = iced.head, FROZEN
	if not plant.laid then layTile(plant, false) end
	setTile(plant, 1)
	setHeadAndStalk(plant)
	if plant.rig then paintRig(plant, plant.rig, true) end
	pose(plant, 1, 0, list, cfs)
end

-- One frame of freezing. Frost climbs from root to bloom in a white front, the plant shivers and
-- hunches, then snaps upright with a pop while ice breaks through the soil.
local function animate(plant: Plant, n: number, age: number, list: { BasePart }, cfs: { CFrame })
	local before = plant.progress
	plant.progress = n
	local old = alive[plant.shade]
	local function climb(part: Part, role: Role, rise: number)
		local a, b = math.clamp(before * 3 - rise * 0.9, 0, 1), math.clamp(n * 3 - rise * 0.9, 0, 1)
		if a == b then return end
		part.Color = if b < 0.4 then old[role]:Lerp(FLASH, b / 0.4) else FLASH:Lerp(iced[role], (b - 0.4) / 0.6)
	end
	climb(plant.stalk, "stem", 0.4)
	climb(plant.head, "head", 1)
	local s = sized[plant.class]
	local rig = plant.rig
	if rig then
		rig.frozen = nil -- half painted
		for k, part in rig.parts do
			local role = current.pieces[k].role
			if role ~= "crystal" then
				climb(part, role, s.rise[k])
			elseif before < 0.4 and n >= 0.4 then
				part.Transparency = 0
			end
		end
	end

	local stretch, bloom = 1, 1
	if n < 0.38 then
		stretch = 1 - 0.09 * math.sin(n / 0.38 * math.pi / 2)
		bloom = 1 - 0.2 * (n / 0.38)
	else
		local m = (n - 0.38) / 0.62
		local spring = math.exp(-4.5 * m) * math.cos(m * 11)
		stretch, bloom = 1 - 0.09 * spring, 1 - 0.2 * spring + 0.35 * math.exp(-9 * m) * math.min(1, m * 8)
	end
	plant.head.Size = (if rig then s.headNear else s.headFar) * bloom
	plant.stalk.Size = stalkSize(plant, stretch)

	if before <= 0 then
		-- Close by, the snow spreads as a round patch; far away a cheaper block does.
		layTile(plant, true)
	end
	if before < 0.6 then setTile(plant, math.clamp(n / 0.6, 0.1, 1)) end
	if before < 0.38 and n >= 0.38 then
		Effects.burst(plant.base + Vector3.new(0, s.height * 0.85, 0))
	end

	-- Settle from the wind-blown pose to the resting one.
	local shiver = if n < 0.38 then math.sin(age * 70 + plant.phase) * 0.045 else 0
	plant.tiltX += (plant.lean - plant.tiltX) * 0.2
	plant.tiltZ += (shiver - plant.tiltZ) * 0.5
	pose(plant, stretch, 1 - math.clamp((n - 0.4) / 0.2, 0, 1), list, cfs)
end

---------------------------------------------------------------------------------------------------
-- Near layer
---------------------------------------------------------------------------------------------------
local function giveRig(plant: Plant, rig: Rig, list: { BasePart }, cfs: { CFrame })
	local previous = rig.owner
	if previous then
		previous.rig = nil
		setHeadAndStalk(previous)
		pose(previous, 1, 0, list, cfs)
	end
	rig.owner, plant.rig = plant, rig
	if rig.class ~= plant.class then
		rig.class = plant.class
		local sizes = sized[plant.class].sizes
		for k, part in rig.parts do part.Size = sizes[k] end
	end
	paintRig(plant, rig, plant.stage == 2)
	setHeadAndStalk(plant)
	pose(plant, 1, 0, list, cfs)
end

-- Takes a rig off its plant and parks it out of sight until it is needed again.
local function dropRig(rig: Rig, list: { BasePart }, cfs: { CFrame })
	local owner = rig.owner
	if owner then owner.rig = nil end
	rig.owner = nil
	for _, part in rig.parts do
		table.insert(list, part)
		table.insert(cfs, PARKED)
	end
end

local function newRig(plant: Plant, full: boolean): Rig
	local rig: Rig = { parts = {}, full = full, owner = nil, class = plant.class, shade = 0, frozen = nil }
	local s = sized[plant.class]
	for k = 1, if full then #current.pieces else current.bloom do
		rig.parts[k] = newPart(rigFolder, current.pieces[k].shape, s.sizes[k], CFrame.new(plant.base), ICE, PLAIN)
	end
	table.insert(if full then fullRigs else bloomRigs, rig)
	return rig
end

-- Rigs of one kind that are parked or stand outside the cells meant for that kind.
local function spareRigs(pool: { Rig }, wanted: { [Plant]: boolean }): { Rig }
	local found: { Rig } = {}
	for _, rig in pool do
		local owner = rig.owner
		if not owner or wanted[owner] ~= rig.full then table.insert(found, rig) end
	end
	return found
end

local function placeRigs(cx: number, cz: number, list: { BasePart }, cfs: { CFrame })
	if cx == lastX and cz == lastZ and settled then return end
	lastX, lastZ, settled = cx, cz, true
	local wanted: { [Plant]: boolean } = {} -- true: full rig, false: bloom rig
	local order: { Plant } = {}
	for k = 1, detailCells do
		local x, z = cx + around[k].x, cz + around[k].z
		if x >= 0 and z >= 0 and x < Config.GRID and z < Config.GRID then
			local plant = plants[z * Config.GRID + x + 1]
			wanted[plant] = k <= FULL_RIGS
			table.insert(order, plant)
		end
	end
	local spareFull: { Rig }?, spareBloom: { Rig }? = nil, nil
	local made, moved = 0, 0
	for _, plant in order do
		local full = wanted[plant]
		local old = plant.rig
		-- A plant in the middle of freezing keeps its rig until it is done.
		if old and old.full ~= full and plant.stage == 1 and plant.progress > 0 then
			settled = false
		elseif not old or old.full ~= full then
			if made >= NEW_RIGS or moved >= MOVED_RIGS then
				settled = false
				return
			end
			local pool = if full then fullRigs else bloomRigs
			local rig: Rig?
			if #pool < (if full then FULL_RIGS else detailCells - FULL_RIGS) then
				made += 1
				rig = newRig(plant, full)
			else
				local spare = if full then spareFull else spareBloom
				if not spare then
					spare = spareRigs(pool, wanted)
					if full then spareFull = spare else spareBloom = spare end
				end
				rig = table.remove(spare :: { Rig })
				moved += 1
			end
			if rig then
				if old then
					dropRig(old, list, cfs)
					-- It may serve another plant in this same pass.
					local spare = if old.full then spareFull else spareBloom
					if spare and not table.find(spare, old) then table.insert(spare, old) end
				end
				giveRig(plant, rig, list, cfs)
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------------------------------
local turf: Part? = nil

function Plants.load(biomeIndex: number)
	local biome = Config.Biomes[biomeIndex] or Config.Biomes[1]
	loadId += 1
	local mine = loadId
	loaded = false
	table.clear(active)
	table.clear(fullRigs)
	table.clear(bloomRigs)
	rigFolder:ClearAllChildren()
	for _, plant in plants do plant.rig = nil end
	prepare(biome)

	local side = (Config.GRID + 1) * Config.CELL
	local ground = turf or newPart(folder, BLOCK, Vector3.new(side, 0.1, side), CFrame.new(0, -0.02, 0), biome.ground, Enum.Material.Grass)
	turf = ground
	ground.Color = biome.ground:Lerp(biome.stem, 0.75)

	local rng = Random.new(1000 + biomeIndex)
	local facing = biome.id == "sunflower" -- sunflowers all look the same way
	local list, cfs = {}, {}
	local slice = os.clock()
	for i = 1, Config.GRID * Config.GRID do
		local cell = Config.cellPosition(i)
		local base = cell + Vector3.new(rng:NextNumber(-1.2, 1.2), 0, rng:NextNumber(-1.2, 1.2))
		-- Tall drifts and low clearings, and lower towards the landmark and the snow so the ground there shows.
		local growth = 0.5 + 1.1 * math.noise(cell.X / 17 + biomeIndex * 9.3, cell.Z / 13 + 4.1) + rng:NextNumber(-0.3, 0.3)
			- 0.45 * math.clamp(math.max((-cell.Z - 60) / 30, (cell.X - 30) / 30), 0, 1)
		local class, shade = math.clamp(math.ceil(growth * #CLASSES), 1, #CLASSES), rng:NextInteger(1, 3)
		local yaw = if facing then rng:NextNumber(-0.55, 0.55) else rng:NextNumber(0, TURN)
		local lean = rng:NextNumber(-0.12, 0.12)
		local tileSize = Config.CELL * rng:NextNumber(1.12, 1.3)
		-- Turned a little and at slightly different heights: a soft snow edge, no flicker.
		local tileAt = CFrame.new(cell + Vector3.new(0, rng:NextNumber(0.01, 0.06), 0)) * CFrame.Angles(0, rng:NextNumber(-0.35, 0.35), 0)
		local s = sized[class]
		local stem, bloom = alive[shade].stem, alive[shade].head
		local plant = plants[i]
		if plant then
			plant.head.Shape = current.head.shape
			plant.stalk.Color, plant.stalk.Material = stem, PLAIN
			plant.head.Color, plant.head.Material = bloom, PLAIN
			plant.base, plant.yaw, plant.lean, plant.class, plant.shade = base, yaw, lean, class, shade
			plant.tileAt, plant.tileSize = tileAt, tileSize
		else
			plant = {
				base = base, yaw = yaw, lean = lean, phase = rng:NextNumber(0, 6), class = class, shade = shade,
				tiltX = lean, tiltZ = 0, stage = 0, startAt = 0, instant = false, progress = 0,
				stalk = newPart(folder, WEDGE, Vector3.new(0.26, s.height, 1.1), CFrame.new(base), stem, PLAIN),
				head = newPart(folder, current.head.shape, s.headFar, CFrame.new(base), bloom, PLAIN),
				tile = newPart(folder, current.trim.shape, s.trimSize, CFrame.new(base), bloom, PLAIN),
				tileAt = tileAt, tileSize = tileSize, laid = false, round = false, rig = nil,
			} :: Plant
			plants[i] = plant
		end
		plant.tiltX, plant.tiltZ, plant.stage, plant.progress = lean, 0, 0, 0
		setTrim(plant)
		setHeadAndStalk(plant)
		pose(plant, 1, 0, list, cfs)
		if os.clock() - slice > LOAD_SLICE then
			Workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
			table.clear(list)
			table.clear(cfs)
			task.wait()
			if loadId ~= mine then return end -- another meadow started loading
			slice = os.clock()
		end
	end
	Workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	settled = false
	loaded = true
end

function Plants.freeze(indices: { number }, instant: boolean?)
	local fresh: { Plant } = {}
	local sum = Vector3.zero
	for _, i in indices do
		local plant = plants[i]
		if plant and plant.stage == 0 then
			plant.stage = 1
			sum += plant.base
			table.insert(fresh, plant)
			table.insert(active, plant)
		end
	end
	if #fresh == 0 then return end
	-- The wave runs outward from the middle of the patch. Scattered cells (creeping ice) have no
	-- meaningful middle, so they crackle at random instead.
	local middle = sum / #fresh
	local reach = 0
	for _, plant in fresh do reach = math.max(reach, (plant.base - middle).Magnitude) end
	local patch = reach < 45 and reach < 6 * math.sqrt(#fresh) + 4
	local now = os.clock()
	for _, plant in fresh do
		plant.instant = instant == true
		local delay = if patch then (plant.base - middle).Magnitude / WAVE_SPEED + plant.phase * 0.012 else plant.phase / 6 * 0.35
		plant.startAt = if instant then 0 else now + math.min(delay, MAX_DELAY)
	end
end

function Plants.positionOf(i: number): Vector3?
	local p = plants[i]
	return if p then p.base + Vector3.new(0, sized[p.class].height, 0) else nil
end

function Plants.update(_dt: number, clock: number, camera: Vector3)
	if not loaded then return end
	frame += 1
	local list: { BasePart }, cfs: { CFrame } = {}, {}
	local cx, cz = Config.indexAt(camera)
	placeRigs(cx, cz, list, cfs)

	local animated, flips, kept = 0, 0, 0
	for k = 1, #active do
		local plant = active[k]
		local age = clock - plant.startAt
		local keep = true
		if age >= 0 then
			local dx, dz = plant.base.X - camera.X, plant.base.Z - camera.Z
			local close = not plant.instant and dx * dx + dz * dz < ANIMATE_RADIUS * ANIMATE_RADIUS
			-- A plant that has begun always finishes its animation.
			if close and age < FREEZE_TIME and (plant.progress > 0 or animated < MAX_ANIMATED) then
				animated += 1
				animate(plant, math.max(age / FREEZE_TIME, 0.001), age, list, cfs)
			elseif plant.progress > 0 or flips < MAX_FLIPS then
				flips += 1
				plant.tiltX, plant.tiltZ = plant.lean, 0
				finish(plant, list, cfs)
				keep = false
			end
		end
		if keep then
			kept += 1
			active[kept] = plant
		end
	end
	for k = #active, kept + 1, -1 do active[k] = nil end

	-- Wind and brushing past, nearest cells only, half of them per frame.
	local reach = math.ceil(SWAY_RADIUS / Config.CELL) + 1
	for k, cell in around do
		if cell.d > reach then break end
		local x, z = cx + cell.x, cz + cell.z
		if (x + z + frame) % 2 == 0 and x >= 0 and z >= 0 and x < Config.GRID and z < Config.GRID then
			local plant = plants[z * Config.GRID + x + 1]
			if plant and plant.stage == 0 then
				local dx, dz = plant.base.X - camera.X, plant.base.Z - camera.Z
				local d = math.sqrt(dx * dx + dz * dz)
				local calm = math.max(0, 1 - (d / SWAY_RADIUS) ^ 2)
				local gust = math.sin(clock * 1.6 - (plant.base.X + plant.base.Z * 0.6) * 0.11)
				local flutter = math.sin(clock * 3.3 + plant.phase)
				local tx = plant.lean + (gust * 0.075 + flutter * 0.03) * calm
				local tz = (gust * -0.05 + math.cos(clock * 2.6 + plant.phase) * 0.03) * calm
				if d < BRUSH_RADIUS and d > 0.01 then
					local push = (1 - d / BRUSH_RADIUS) ^ 2 * 0.9 / d
					tx += push * dz
					tz -= push * dx
				end
				plant.tiltX, plant.tiltZ = tx, tz
				pose(plant, 1, 1, list, cfs)
			end
		end
	end
	if #list > 0 then
		Workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return Plants
