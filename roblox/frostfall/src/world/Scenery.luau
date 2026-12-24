--!strict
-- Everything around the field: rolling hills, mountains, trees, rocks and one grand landmark per meadow.
-- The land left of the meadow is still summer, the land right of it already lies under snow. Frost
-- creeps outwards over the rest as the meadow freezes. The landmark freezes last.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Build = require(script.Parent.Build)
local Sky = require(script.Parent.Sky)
local Landmarks = script.Parent.Landmarks

local Scenery = {}
local PHONE = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local half = Config.GRID * Config.CELL / 2
local rng = Random.new(7)
local M = Enum.Material
local rgb = Color3.fromRGB
local V = Vector3.new

local SNOW = rgb(232, 234, 252)
local ICE = rgb(150, 205, 245)
local GLOW_ICE = rgb(150, 225, 255)
local STONE = rgb(122, 120, 128)
local BARK = rgb(74, 52, 42)
local SITE = V(20, 0, -(half + 84)) -- the clearing where landmarks stand
local GRAND = 1.85 -- landmarks are drawn at a handy size, then enlarged by this

local folder = Instance.new("Folder")
folder.Name = "Scenery"
folder.Parent = Workspace
local land = Instance.new("Folder", folder)
land.Name = "Land"
local grove = Instance.new("Folder", folder)
grove.Name = "Grove"
local landmark = Instance.new("Folder", folder)
landmark.Name = "Landmark"

-- at: how far right of the middle the landmark stands. trees: what grows on the summer side.
type Look = { grass: Color3, leaf: Color3, leaf2: Color3, trees: string, at: number, build: (Vector3, any) -> () }
local LOOKS: { Look } = {
	{ grass = rgb(122, 178, 54), leaf = rgb(58, 122, 46), leaf2 = rgb(84, 146, 50), trees = "pine", at = 6, build = require(Landmarks.Tree) },
	{ grass = rgb(146, 156, 54), leaf = rgb(38, 96, 62), leaf2 = rgb(58, 118, 66), trees = "pine", at = 40, build = require(Landmarks.Arch) },
	{ grass = rgb(94, 162, 58), leaf = rgb(32, 112, 72), leaf2 = rgb(48, 134, 78), trees = "pine", at = 46, build = require(Landmarks.Lighthouse) },
	{ grass = rgb(120, 168, 60), leaf = rgb(86, 136, 48), leaf2 = rgb(112, 156, 54), trees = "broad", at = 14, build = require(Landmarks.Crystal) },
	{ grass = rgb(138, 162, 50), leaf = rgb(44, 104, 62), leaf2 = rgb(70, 130, 60), trees = "pine", at = 46, build = require(Landmarks.Mushrooms) },
	{ grass = rgb(104, 134, 52), leaf = rgb(46, 98, 56), leaf2 = rgb(66, 118, 58), trees = "pine", at = 50, build = require(Landmarks.Bonfire) },
}

-- 0 where it is summer, 1 where winter has already come. The border wanders.
local function winterAt(x: number, z: number): boolean
	return x + 26 * math.noise(x / 40 + 1.7, z / 26 + 5.2) > 14
end

-- Frost ------------------------------------------------------------------------------------
type Frosted = { part: BasePart, warm: Color3, cold: Color3, delay: number, shown: number, light: PointLight?, snowy: Enum.Material?, material: Enum.Material }
type Ground = { item: Frosted, home: CFrame, seaside: boolean, tone: string, shade: number, right: number } -- right: 0 far left, 1 far right
local landItems: { Frosted } = {} -- hills and mountains, kept for the whole game
local biomeItems: { Frosted } = {} -- trees and landmark, rebuilt per meadow
local grounds: { Ground } = {}
local progress = 0

local function paint(item: Frosted, force: boolean?)
	local f = math.clamp((progress - item.delay) / 0.3, 0, 1)
	if not force and math.abs(f - item.shown) < 0.04 and not ((f == 0 or f == 1) and f ~= item.shown) then return end
	item.shown = f
	local color = item.warm:Lerp(item.cold, f)
	item.part.Color = color
	if item.light then item.light.Color = color end
	if item.snowy then
		local wanted = if f > 0.65 then item.snowy else item.material
		if item.part.Material ~= wanted then item.part.Material = wanted end
	end
end

-- Registers a part for frosting. delay is the progress (0 to 0.7) at which it starts to freeze.
local function frost(list: { Frosted }, part: BasePart, delay: number, cold: Color3?, snowy: Enum.Material?): Frosted
	local item: Frosted = {
		part = part, warm = part.Color, cold = cold or part.Color:Lerp(SNOW, 0.84), delay = delay,
		shown = -1, snowy = snowy, material = part.Material,
	}
	table.insert(list, item)
	return item
end

-- Hills ------------------------------------------------------------------------------------
local SPOKES = 24
local RINGS = { half + 13, half + 40, half + 86, half + 156 }
local LIFT = { 0, 5, 17, 30 }

local function ground(ring: number, spoke: number): Vector3
	local a = spoke / SPOKES * math.pi * 2
	local c, s = math.cos(a), math.sin(a)
	-- Square near the field, round further out.
	local square = 1 / math.max(math.abs(c), math.abs(s))
	local r = RINGS[ring] * (square + (1 - square) * (ring - 1) / 3)
	local x, z = c * r, s * r
	if ring == 1 then return V(x, -0.4, z) end
	local roll = 0.35 + 0.65 * math.clamp(math.noise(x / 70 + 3.3, z / 70 + 8.1) + 0.5, 0, 1) + 0.25 * math.sin(spoke * 2.4 + ring)
	-- Keep a level clearing for the landmark.
	local clear = math.clamp(((V(x, 0, z) - SITE).Magnitude - 84) / 36, 0, 1)
	return V(x, math.max(0.6, LIFT[ring] * roll) * clear - 0.4, z)
end

type Slope = { a: Vector3, b: Vector3, c: Vector3, ring: number }
local slopes: { Slope } = {}

-- Goldenreach lies by the sea: there the hills behind the landmark make way for water.
local function onSea(at: Vector3): boolean
	return at.Z < -half - 80
end
local function facet(a: Vector3, b: Vector3, c: Vector3, tone: string, shade: number, delay: number, material: Enum.Material, thick: number)
	local x = (a.X + b.X + c.X) / 3
	for _, p in Build.triangle(land, a, b, c, STONE, material, thick) do
		table.insert(grounds, { item = frost(landItems, p, delay), home = p.CFrame, seaside = tone ~= "rock" and tone ~= "cap" and onSea(V(x, 0, (a.Z + b.Z + c.Z) / 3)), tone = tone, shade = shade, right = math.clamp(x / 500 + 0.5, 0, 1) })
	end
end
local function soil(a: Vector3, b: Vector3, c: Vector3, shade: number, delay: number)
	local x, z = (a.X + b.X + c.X) / 3, (a.Z + b.Z + c.Z) / 3
	if winterAt(x, z) then
		facet(a, b, c, "snow", shade * 0.7, 0, M.SmoothPlastic, 0.5)
	else
		facet(a, b, c, "grass", shade, delay, M.Grass, 0.5)
	end
end

for ring = 1, 3 do
	for spoke = 0, SPOKES - 1 do
		local a, b = ground(ring, spoke), ground(ring, (spoke + 1) % SPOKES)
		local c, d = ground(ring + 1, spoke), ground(ring + 1, (spoke + 1) % SPOKES)
		local flip = (ring + spoke) % 2 == 0
		for _, t in (if flip then { { a, b, c }, { b, d, c } } else { { a, b, d }, { a, d, c } }) :: { { Vector3 } } do
			table.insert(slopes, { a = t[1], b = t[2], c = t[3], ring = ring })
			if math.max(t[1].Y, t[2].Y, t[3].Y) > 0.1 then -- flat ones are covered by the lawn
				soil(t[1], t[2], t[3], rng:NextNumber(-0.09, 0.09) - ring * 0.03, 0.05 + ring * 0.13 + rng:NextNumber(0, 0.12))
			end
		end
	end
end

-- The ground rises gently from the field to the landmark, so the clearing shows above the flowers.
-- Landmarks with water follow this slope: see dip() in Mushrooms and Bonfire before changing it.
local RISE = 7
local function rise(x: number, z: number): number
	local along = math.clamp((-z - half - 3) / 57.7, 0, 1)
	local across = math.clamp((150 - math.abs(x - SITE.X)) / 45, 0, 1)
	return RISE * along * across - 0.3 * (1 - along)
end
do
	local xs = { -132, -96, -62, -34, -10, 12, 36, 66, 100, 136, 172 }
	local zs = { -half - 3, -half - 31, -half - 61, -half - 132 }
	local function corner(i: number, j: number): Vector3
		local wobble = if j == 1 or j == #zs then 0 else math.noise(i * 3.7, j * 5.3)
		local x, z = xs[i] + wobble * 16, zs[j] + wobble * 4
		return V(x, rise(x, z) - math.abs(wobble) * 0.3, z)
	end
	for j = 1, #zs - 1 do
		for i = 1, #xs - 1 do
			local a, b, c, d = corner(i, j), corner(i + 1, j), corner(i, j + 1), corner(i + 1, j + 1)
			local delay = 0.1 + j * 0.08
			if (i + j) % 2 == 0 then
				soil(a, b, c, rng:NextNumber(-0.05, 0.07), delay)
				soil(b, d, c, rng:NextNumber(-0.05, 0.07), delay)
			else
				soil(a, b, d, rng:NextNumber(-0.05, 0.07), delay)
				soil(a, d, c, rng:NextNumber(-0.05, 0.07), delay)
			end
		end
	end
end

-- The plain below it all: green on the left, white on the right.
for side = 0, 1 do
	local lawn = Build.part(land, V(750, 4, 1500), CFrame.new(if side == 0 then -361 else 389, -2.1, 0), STONE, if side == 0 then M.Grass else M.SmoothPlastic)
	lawn.CanCollide = true
	table.insert(grounds, { item = frost(landItems, lawn, 0.15), home = lawn.CFrame, seaside = false, tone = if side == 0 then "grass" else "snow", shade = 0, right = side })
end
local bed = Build.part(land, V(half * 2 + 6, 0.2, half * 2 + 6), CFrame.new(0, -0.11, 0), Config.Biomes[1].ground, M.Ground)

-- Snow drifts reach over the right side of the field, under the flowers.
for _, d in { { 62, -80, 76, 40, 0.12 }, { 66, -44, 66, 44, -0.18 }, { 70, -8, 56, 42, 0.22 }, { 40, -62, 30, 20, 0.5 }, { 42, -24, 28, 16, -0.5 }, { 76, 24, 44, 34, -0.12 } } do
	Build.part(land, V(d[3], 0.1, d[4]), CFrame.new(d[1], 0.01 + d[3] * 0.001, d[2]) * CFrame.Angles(0, d[5], 0), SNOW, M.SmoothPlastic)
end

-- Mountains --------------------------------------------------------------------------------
-- Only the side facing the meadow exists: a lit and a shaded face under a jagged cap of snow.
local function mountain(angle: number, radius: number, width: number, height: number, far: number)
	local out = V(math.cos(angle), 0, math.sin(angle))
	local side = V(-out.Z, 0, out.X)
	local foot = out * radius + V(0, -4, 0)
	local peak = foot + V(0, height, 0) + side * width * rng:NextNumber(-0.12, 0.12)
	local left, right = foot - side * width * 0.5, foot + side * width * 0.5
	local front = foot - out * width * 0.3 + side * width * rng:NextNumber(-0.14, 0.14)
	-- Seen from the meadow, side points right. The sunset lights the left faces.
	facet(left, front, peak, "rock", 0.1 + far, 0.3 + far, M.SmoothPlastic, 1)
	facet(front, right, peak, "rock", -0.12 + far, 0.3 + far, M.SmoothPlastic, 1)
	local pull = V(0, 1.5, 0) - out * 3
	local function edge(base: Vector3, low: number, high: number): Vector3
		return peak:Lerp(base, rng:NextNumber(low, high)) + pull
	end
	local top = peak + pull
	local l, r = edge(left, 0.26, 0.38), edge(right, 0.26, 0.38)
	local f = edge(front, 0.4, 0.55)
	-- Long and short teeth.
	local lm, rm = edge(left:Lerp(front, 0.5), 0.17, 0.24), edge(front:Lerp(right, 0.5), 0.17, 0.24)
	facet(l, lm, top, "cap", 0, 0, M.SmoothPlastic, 1)
	facet(lm, f, top, "cap", 0, 0, M.SmoothPlastic, 1)
	facet(f, rm, top, "cap", -0.12, 0, M.SmoothPlastic, 1)
	facet(rm, r, top, "cap", -0.12, 0, M.SmoothPlastic, 1)
	if far > 0 and not PHONE then -- a lower shoulder breaks up the outline of the great peaks
		local lean = if rng:NextNumber() < 0.5 then -1 else 1
		local spur = foot + side * width * 0.3 * lean - out * width * 0.12 + V(0, height * rng:NextNumber(0.5, 0.64), 0)
		local toe = foot + side * width * 0.26 * lean - out * width * 0.45
		facet(foot + side * width * (0.3 * lean - 0.36) - out * width * 0.2, toe, spur, "rock", 0.03 + far, 0.25 + far, M.SmoothPlastic, 1)
		facet(toe, foot + side * width * (0.3 * lean + 0.36) - out * width * 0.1, spur, "rock", -0.12 + far, 0.25 + far, M.SmoothPlastic, 1)
	end
end
for i = 1, 11 do
	mountain((i + rng:NextNumber(-0.2, 0.2)) / 11 * math.pi * 2, rng:NextNumber(540, 600), rng:NextNumber(400, 520), rng:NextNumber(150, 225), 0.12)
end
for i = 1, 14 do
	mountain((i + rng:NextNumber(-0.25, 0.25)) / 14 * math.pi * 2, rng:NextNumber(390, 440), rng:NextNumber(190, 280), rng:NextNumber(62, 105), 0)
end

-- Invisible wall so players stay near the meadow.
for side = 0, 3 do
	local cf = CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 20, half + 10)
	local wall = Build.part(folder, V(half * 2 + 22, 40, 2), cf, STONE)
	wall.Transparency, wall.CanCollide = 1, true
end

-- Trees, rocks and flowers beyond the field ---------------------------------------------
type Spot = { at: Vector3, scale: number, ring: number, winter: boolean }
local function scatter(count: number, rings: { number }, low: number, high: number): { Spot }
	local pool: { Slope } = {}
	for _, s in slopes do
		if table.find(rings, s.ring) then table.insert(pool, s) end
	end
	local spots: { Spot } = {}
	while #spots < count do
		local s = pool[rng:NextInteger(1, #pool)]
		local u, v = rng:NextNumber(), rng:NextNumber()
		if u + v > 1 then u, v = 1 - u, 1 - v end
		local at = s.a + (s.b - s.a) * u + (s.c - s.a) * v
		-- Leave the landmark and the view of it open.
		if not (at.Z < -half and at.Z > SITE.Z - 60 and math.abs(at.X - SITE.X) < 118) then
			table.insert(spots, { at = V(at.X, math.max(at.Y, rise(at.X, at.Z)), at.Z), scale = rng:NextNumber(low, high), ring = s.ring, winter = winterAt(at.X, at.Z) })
		end
	end
	return spots
end
local function placed(list: { { number } }): { Spot }
	local spots: { Spot } = {}
	for i, p in list do
		spots[i] = { at = V(p[1], math.max(0, rise(p[1], p[2])) - 0.3, p[2]), scale = p[3], ring = 1, winter = winterAt(p[1], p[2]) }
	end
	return spots
end
-- Big trees frame the view of the landmark, the rest is scattered over the hills.
local bigTrees = placed({ { -112, -78, 2 }, { -122, -112, 1.7 }, { -98, -122, 1.25 }, { -84, -140, 0.95 }, { 128, -84, 2 }, { 142, -118, 1.7 }, { 156, -134, 1.3 }, { 168, -158, 1.1 } })
table.move(scatter(if PHONE then 0 else 6, { 1 }, 0.9, 1.5), 1, 6, #bigTrees + 1, bigTrees)
local farTrees = scatter(if PHONE then 12 else 30, { 2, 3 }, 1, 1.9)
local rockSpots = placed({ { -100, -102, 1.5 }, { -70, -106, 1.1 }, { -44, -118, 0.8 }, { 104, -98, 1.9 }, { 84, -107, 1.2 }, { 62, -103, 0.8 }, { 106, -40, 1.6 }, { -106, -30, 1.4 } })
table.move(scatter(if PHONE then 0 else 4, { 1, 2 }, 0.8, 1.9), 1, 4, #rockSpots + 1, rockSpots)
local flowerSpots: { Spot } = {}
for i = 1, if PHONE then 12 else 36 do
	local x, z = rng:NextNumber(-125, if i % 4 == 0 then 120 else 10), rng:NextNumber(-half - 34, -half - 6)
	flowerSpots[i] = { at = V(x, rise(x, z), z), scale = rng:NextNumber(0.8, 1.3), ring = 1, winter = winterAt(x, z) }
end

local function piece(p: BasePart, delay: number, cold: Color3?): BasePart
	frost(biomeItems, p, delay, cold)
	return p
end

-- A pine of three tiers. Close ones are full pyramids, far ones flat gables turned to the meadow.
local function pine(spot: Spot, color: Color3, near: boolean)
	local s = spot.scale
	local face = CFrame.lookAt(V(spot.at.X, 0, spot.at.Z), V(0, 0, -40)).Rotation + spot.at
	local dark = color:Lerp(rgb(12, 40, 48), 0.3)
	local d = spot.ring * 0.13 + rng:NextNumber(0, 0.15)
	piece(Build.part(grove, V(1.9, 5, 1.9) * s, face * CFrame.new(0, 2 * s, 0), rgb(112, 62, 48), M.SmoothPlastic), d + 0.2, rgb(150, 130, 150))
	for tier = 0, 2 do
		local wide, tall, foot = (10.5 - tier * 2.6) * s, (6.4 - tier * 0.4) * s, (3.6 + tier * 3.8) * s
		local at = face * CFrame.new(0, foot, 0)
		local tint = color:Lerp(Color3.new(1, 1, 1), tier * 0.05)
		if spot.winter then -- snow on every tier, green only below
			if near or tier == 0 then piece(Build.part(grove, V(wide * 0.9, 1.5 * s, wide * 0.9), at * CFrame.new(0, -0.6 * s, 0), dark, M.SmoothPlastic), d) end
			tint = SNOW
		end
		for k, p in if near then Build.pyramid(grove, at, wide, tall, wide, tint) else Build.gable(grove, at, wide, tall, wide * 0.6, tint) do
			if not spot.winter then p.Color = tint:Lerp(dark, if k % 2 == 0 then 0.55 else 0) else p.Color = tint:Lerp(rgb(168, 172, 226), if k % 2 == 0 then 0.35 else 0) end
			piece(p, d + 0.1 - tier * 0.05)
		end
	end
end

-- A summer tree with a square crown.
local function broad(spot: Spot, color: Color3)
	local s, d = spot.scale, spot.ring * 0.13 + rng:NextNumber(0, 0.15)
	local face = CFrame.new(spot.at) * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0)
	piece(Build.part(grove, V(2.4, 10, 2.4) * s, face * CFrame.new(0, 4, 0), rgb(120, 66, 50), M.SmoothPlastic), d + 0.2, rgb(150, 130, 150))
	for k, b in { { 0, 11, 0, 11, 6, 10 }, { 1, 15, 0.5, 7, 4, 7 }, { 5, 9, 1, 6, 4.5, 6 }, { -5, 9.6, -1, 6, 4, 7 } } do
		piece(Build.part(grove, V(b[4], b[5], b[6]) * s, face * CFrame.new(b[1] * s, b[2] * s, b[3] * s), color:Lerp(Color3.new(0, 0, 0), k % 3 * 0.07), M.SmoothPlastic), d + k * 0.02)
	end
end

local function tree(look: Look, spot: Spot, near: boolean)
	local color = look.leaf:Lerp(look.leaf2, rng:NextNumber())
	if look.trees == "broad" and not spot.winter then
		if near or spot.ring == 2 then broad(spot, color) end
	else
		pine(spot, color, near)
	end
end

-- A boulder of two crossed blocks, under a slab of snow on the winter side.
local function boulder(spot: Spot)
	local s = spot.scale
	local cf = CFrame.new(spot.at) * CFrame.Angles(0, rng:NextNumber(0, 6), 0)
	local color = rgb(118, 100, 124):Lerp(rgb(98, 88, 128), rng:NextNumber())
	piece(Build.part(grove, V(9, 5, 6) * s, cf * CFrame.new(0, 1 * s, 0) * CFrame.Angles(0.12, 0, 0.1), color, M.SmoothPlastic), 0.1)
	piece(Build.part(grove, V(6, 5.6, 7.4) * s, cf * CFrame.new(0.6 * s, 0.9 * s, 0) * CFrame.Angles(0.1, 0.7, -0.08), color:Lerp(Color3.new(0, 0, 0), 0.14), M.SmoothPlastic), 0.1)
	if spot.winter then
		piece(Build.part(grove, V(8.4, 1.6, 5.8) * s, cf * CFrame.new(0, 4 * s, 0) * CFrame.Angles(0.12, 0, 0.1), SNOW, M.SmoothPlastic), 0)
		piece(Build.part(grove, V(6.2, 1.8, 6.8) * s, cf * CFrame.new(0.6 * s, 4.1 * s, 0) * CFrame.Angles(0.1, 0.7, -0.08), SNOW:Lerp(rgb(190, 194, 238), 0.25), M.SmoothPlastic), 0)
	end
end

-- Goldenreach looks out over the sea. It tilts up a little towards the horizon, or the bank would hide it.
local function sea()
	local function water(size: Vector3, cf: CFrame, color: Color3, shine: number)
		piece(Build.part(grove, size, cf, color, M.SmoothPlastic), 0.3, ICE).Reflectance = shine
	end
	local cf = CFrame.new(0, 4.5, -half - 112) * CFrame.Angles(math.rad(6), 0, 0)
	water(V(1000, 1, 410), cf * CFrame.new(0, 0, -205), rgb(58, 84, 186), 0.08)
	water(V(420, 1, 300), cf * CFrame.new(240, 0.3, -150), rgb(34, 108, 200), 0.08)
	for k = 0, 4 do -- the sunset on the waves
		water(V(64 - k * 7, 1, 7), cf * CFrame.new(-98 - k * 14 + k % 2 * 8, 0.6, -60 - k * 42), rgb(255, 176, 110), 0)
	end
end

local function plantGrove(index: number)
	local look, biome = LOOKS[index], Config.Biomes[index]
	if index == 3 then sea() end
	for _, spot in bigTrees do tree(look, spot, true) end
	for _, spot in farTrees do
		if index ~= 3 or not onSea(spot.at) then tree(look, spot, false) end
	end
	for _, spot in rockSpots do boulder(spot) end
	-- This meadow's flower keeps growing up the slope.
	for _, spot in flowerSpots do
		local s = spot.scale
		local cf = CFrame.new(spot.at + V(0, 0.9 * s, 0)) * CFrame.Angles(0.5, rng:NextNumber(0, 6), 0)
		piece(Build.part(grove, V(2.1, 0.9, 2.1) * s, cf, biome.head, M.SmoothPlastic), 0.2)
		piece(Build.part(grove, V(1.5, 1.2, 1.5) * s, cf * CFrame.new(0, 0.1 * s, 0) * CFrame.Angles(0, 0.8, 0),
			if biome.id == "poppy" or biome.id == "sunflower" or biome.id == "ember" then biome.accent else biome.head:Lerp(Color3.new(0, 0, 0), 0.1), M.SmoothPlastic), 0.2)
	end
end

-- Landmarks ----------------------------------------------------------------------------------
type Mover = { hub: CFrame, parts: { BasePart }, offsets: { CFrame }, angle: number, step: (number, number, number, number) -> number }
local movers: { Mover } = {}
local emitters: { ParticleEmitter } = {}

local function keep(p: BasePart, delay: number, cold: Color3?): BasePart
	p.CastShadow = true
	frost(biomeItems, p, delay, cold or p.Color:Lerp(rgb(190, 224, 255), 0.7)) -- keeps a hint of its own colour under the ice
	return p
end
local function block(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, delay: number, shape: string?): BasePart
	return keep(Build.part(landmark, size, cf, color, material, shape), delay)
end
local function pole(a: Vector3, b: Vector3, width: number, color: Color3, material: Enum.Material, delay: number): BasePart
	return keep(Build.limb(landmark, a, b, width, color, material), delay)
end
local function tri(a: Vector3, b: Vector3, c: Vector3, color: Color3, material: Enum.Material, delay: number, cold: Color3?, thick: number?): { BasePart }
	local parts = Build.triangle(landmark, a, b, c, color, material, thick)
	for _, p in parts do keep(p, delay, cold) end
	return parts
end
local function glow(at: Vector3, size: Vector3, color: Color3, delay: number, light: number?): BasePart
	local p = Build.part(landmark, size, CFrame.new(at), color, M.Neon, "ball")
	local item = frost(biomeItems, p, delay, GLOW_ICE)
	if light then
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color = 60, light, color
		l.Parent = p
		item.light = l
	end
	return p
end
local function sparks(host: BasePart, color: Color3, rate: number, speed: number)
	local e = Instance.new("ParticleEmitter")
	e.Rate, e.Lifetime, e.Speed = rate, NumberRange.new(3, 6), NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle, e.Size = Vector2.new(35, 35), NumberSequence.new(1.1, 0)
	e.Color, e.LightEmission, e.LightInfluence = ColorSequence.new(color), 1, 0
	e:SetAttribute("Rate", rate)
	e.Parent = host
	table.insert(emitters, e)
end
-- Turns parts around the hub's Z axis. step(angle, dt, clock, progress) gives the new angle.
local function mover(hub: CFrame, parts: { BasePart }, step: (number, number, number, number) -> number)
	local offsets = {}
	for i, p in parts do offsets[i] = hub:ToObjectSpace(p.CFrame) end
	table.insert(movers, { hub = hub, parts = parts, offsets = offsets, angle = 0, step = step })
end
local function pool(at: Vector3, width: number, color: Color3)
	local p = Build.disc(landmark, at + V(0, 0.05, 0), width, 0.3, color, M.SmoothPlastic)
	p.Reflectance = 0.25
	frost(biomeItems, p, 0.35, ICE)
end

local kit = {
	keep = keep, block = block, pole = pole, tri = tri, glow = glow, sparks = sparks, mover = mover, pool = pool,
	SNOW = SNOW, ICE = ICE, STONE = STONE, BARK = BARK,
}

-- Enlarges the finished landmark around the spot it stands on.
local function enlarge(at: Vector3)
	for _, child in landmark:GetChildren() do
		local p = child :: BasePart
		p.Size *= GRAND
		p.CFrame = p.CFrame.Rotation + at + (p.Position - at) * GRAND
	end
	for _, m in movers do
		m.hub = m.hub.Rotation + at + (m.hub.Position - at) * GRAND
		for i, p in m.parts do m.offsets[i] = m.hub:ToObjectSpace(p.CFrame) end
	end
end

-- Public -----------------------------------------------------------------------------------
function Scenery.load(biomeIndex: number)
	local index = if LOOKS[biomeIndex] then biomeIndex else 1
	landmark:ClearAllChildren()
	grove:ClearAllChildren()
	table.clear(biomeItems)
	table.clear(movers)
	table.clear(emitters)
	Sky.setBiome(index)
	rng = Random.new(100 + index)
	bed.Color = Config.Biomes[index].ground
	local look = LOOKS[index]
	for _, g in grounds do
		g.item.part.CFrame = if index == 3 and g.seaside then g.home - V(0, 80, 0) else g.home
		-- Mountains are warm purple towards the sunset and deep blue towards the night.
		local base = if g.tone == "grass" then look.grass
			elseif g.tone == "rock" then rgb(136, 92, 172):Lerp(rgb(66, 56, 154), g.right)
			elseif g.tone == "cap" then rgb(255, 236, 240):Lerp(rgb(214, 218, 252), g.right)
			else SNOW
		g.item.warm = base:Lerp(if g.shade > 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0), math.abs(g.shade))
		g.item.cold = g.item.warm:Lerp(SNOW, if g.tone == "rock" then 0.5 else 0.84)
	end
	plantGrove(index)
	local at = V(look.at, RISE - 0.37 * GRAND, SITE.Z)
	look.build(at, kit)
	enlarge(at)
	for _, item in landItems do paint(item, true) end
	for _, item in biomeItems do paint(item, true) end
end

-- Repaints a slice of the list per call, so frost costs little on any single frame.
local cursor = 0
local function creep()
	local lands = #landItems
	local total = lands + #biomeItems
	if total == 0 then return end
	for _ = 1, math.min(total, 40) do
		cursor = cursor % total + 1
		paint(if cursor <= lands then landItems[cursor] else biomeItems[cursor - lands])
	end
end

Sky.listen(function(t: number, dt: number, clock: number)
	progress = t
	creep()
	for _, m in movers do
		local angle = m.step(m.angle, dt, clock, t)
		if math.abs(angle - m.angle) > 1e-5 then
			m.angle = angle
			local root = m.hub * CFrame.Angles(0, 0, angle)
			local frames = table.create(#m.parts)
			for i, offset in m.offsets do frames[i] = root * offset end
			Workspace:BulkMoveTo(m.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
	for _, e in emitters do
		e.Rate = (e:GetAttribute("Rate") :: number) * math.clamp((1 - t) * 2, 0, 1)
	end
end)

return Scenery
