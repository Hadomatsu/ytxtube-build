--!strict
-- Everything around the field: rolling hills, mountains, trees and one grand landmark per meadow.
-- Frost creeps outwards over all of it as the meadow freezes. The landmark freezes last.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Build = require(script.Parent.Build)
local Sky = require(script.Parent.Sky)

local Scenery = {}
local half = Config.GRID * Config.CELL / 2
local rng = Random.new(7)
local M = Enum.Material
local rgb = Color3.fromRGB
local V = Vector3.new

local SNOW = rgb(228, 239, 252)
local ICE = rgb(150, 205, 245)
local GLOW_ICE = rgb(150, 225, 255)
local STONE = rgb(122, 120, 128)
local BARK = rgb(74, 52, 42)
local SITE = V(0, 0, -(half + 72)) -- where landmarks stand
local GRAND = 1.35 -- landmarks are drawn at a handy size, then enlarged by this

local folder = Instance.new("Folder")
folder.Name = "Scenery"
folder.Parent = Workspace
local land = Instance.new("Folder", folder)
land.Name = "Land"
local grove = Instance.new("Folder", folder)
grove.Name = "Grove"
local landmark = Instance.new("Folder", folder)
landmark.Name = "Landmark"

type Look = { grass: Color3, rock: Color3, leaf: Color3, leaf2: Color3, bark: Color3, tree: string }
local LOOKS: { Look } = {
	{ grass = rgb(96, 142, 70), rock = rgb(112, 128, 140), leaf = rgb(92, 150, 74), leaf2 = rgb(158, 192, 96), bark = BARK, tree = "round" },
	{ grass = rgb(120, 118, 62), rock = rgb(134, 100, 98), leaf = rgb(62, 92, 54), leaf2 = rgb(98, 112, 58), bark = rgb(84, 56, 44), tree = "tall" },
	{ grass = rgb(176, 148, 66), rock = rgb(158, 128, 96), leaf = rgb(206, 158, 48), leaf2 = rgb(232, 196, 84), bark = rgb(222, 212, 190), tree = "flat" },
	{ grass = rgb(116, 104, 136), rock = rgb(100, 90, 128), leaf = rgb(140, 104, 184), leaf2 = rgb(196, 156, 220), bark = rgb(70, 56, 74), tree = "round" },
	{ grass = rgb(58, 96, 74), rock = rgb(74, 98, 98), leaf = rgb(36, 82, 66), leaf2 = rgb(58, 110, 80), bark = rgb(56, 46, 42), tree = "pine" },
	{ grass = rgb(98, 62, 44), rock = rgb(78, 54, 56), leaf = rgb(204, 78, 32), leaf2 = rgb(240, 142, 44), bark = rgb(38, 30, 32), tree = "flat" },
}

-- Frost ------------------------------------------------------------------------------------
type Frosted = { part: BasePart, warm: Color3, cold: Color3, delay: number, shown: number, light: PointLight?, snowy: Enum.Material?, material: Enum.Material }
type Ground = { item: Frosted, tone: string, shade: number }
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
local SPOKES = 32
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
	local clear = math.clamp(((V(x, 0, z) - SITE).Magnitude - 58) / 36, 0, 1)
	return V(x, math.max(0.6, LIFT[ring] * roll) * clear - 0.4, z)
end

type Slope = { a: Vector3, b: Vector3, c: Vector3, ring: number }
local slopes: { Slope } = {}

local function facet(a: Vector3, b: Vector3, c: Vector3, tone: string, shade: number, delay: number, material: Enum.Material, thick: number)
	for _, p in Build.triangle(land, a, b, c, STONE, material, thick) do
		table.insert(grounds, { item = frost(landItems, p, delay, nil, M.Snow), tone = tone, shade = shade })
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
				facet(t[1], t[2], t[3], "grass", rng:NextNumber(-0.09, 0.09) - ring * 0.03, 0.05 + ring * 0.13 + rng:NextNumber(0, 0.12), M.Grass, 0.5)
			end
		end
	end
end

local lawn = Build.part(land, V(1500, 4, 1500), CFrame.new(0, -2.1, 0), STONE, M.Grass)
lawn.CanCollide = true
table.insert(grounds, { item = frost(landItems, lawn, 0.15, nil, M.Snow), tone = "grass", shade = 0 })
local soil = Build.part(land, V(half * 2 + 6, 0.2, half * 2 + 6), CFrame.new(0, -0.11, 0), Config.Biomes[1].ground, M.Ground)

-- Mountains --------------------------------------------------------------------------------
-- Only the side facing the meadow exists: a lit and a shaded face with a jagged snow cap.
local function mountain(angle: number, radius: number, width: number, height: number, far: number)
	local out = V(math.cos(angle), 0, math.sin(angle))
	local side = V(-out.Z, 0, out.X)
	local foot = out * radius + V(0, -4, 0)
	local peak = foot + V(0, height, 0) + side * width * rng:NextNumber(-0.12, 0.12)
	local left, right = foot - side * width * 0.5, foot + side * width * 0.5
	local front = foot - out * width * 0.3 + side * width * rng:NextNumber(-0.14, 0.14)
	facet(left, front, peak, "rock", 0.07 + far, 0.3 + far, M.Slate, 1)
	facet(front, right, peak, "rock", -0.07 + far, 0.3 + far, M.Slate, 1)
	local pull = V(0, 1.5, 0) - out * 3
	local l = peak:Lerp(left, rng:NextNumber(0.26, 0.36)) + pull
	local f = peak:Lerp(front, rng:NextNumber(0.36, 0.5)) + pull
	local r = peak:Lerp(right, rng:NextNumber(0.26, 0.36)) + pull
	facet(l, f, peak + pull, "cap", 0, 0, M.Snow, 1)
	facet(f, r, peak + pull, "cap", -0.1, 0, M.Snow, 1)
	if far > 0 then -- a lower shoulder breaks up the outline of the great peaks
		local lean = if rng:NextNumber() < 0.5 then -1 else 1
		local spur = foot + side * width * 0.3 * lean - out * width * 0.12 + V(0, height * rng:NextNumber(0.5, 0.64), 0)
		local toe = foot + side * width * 0.26 * lean - out * width * 0.45
		facet(foot + side * width * (0.3 * lean - 0.36) - out * width * 0.2, toe, spur, "rock", 0.03 + far, 0.25 + far, M.Slate, 1)
		facet(toe, foot + side * width * (0.3 * lean + 0.36) - out * width * 0.1, spur, "rock", -0.1 + far, 0.25 + far, M.Slate, 1)
	end
end
for i = 1, 14 do
	mountain((i + rng:NextNumber(-0.2, 0.2)) / 14 * math.pi * 2, rng:NextNumber(540, 600), rng:NextNumber(300, 390), rng:NextNumber(190, 290), 0.12)
end
for i = 1, 16 do
	mountain((i + rng:NextNumber(-0.25, 0.25)) / 16 * math.pi * 2, rng:NextNumber(370, 420), rng:NextNumber(150, 230), rng:NextNumber(85, 150), 0)
end

-- Invisible wall so players stay near the meadow.
for side = 0, 3 do
	local cf = CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 20, half + 10)
	local wall = Build.part(folder, V(half * 2 + 22, 40, 2), cf, STONE)
	wall.Transparency, wall.CanCollide = 1, true
end

-- Trees, bushes, rocks and flower drifts -----------------------------------------------------
type Spot = { at: Vector3, normal: Vector3, scale: number, ring: number }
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
		if (at - SITE).Magnitude > 74 and not (at.Z < 0 and at.Z > SITE.Z and math.abs(at.X) < 62) then
			local n = (s.b - s.a):Cross(s.c - s.a).Unit
			table.insert(spots, { at = at, normal = if n.Y < 0 then -n else n, scale = rng:NextNumber(low, high), ring = s.ring })
		end
	end
	return spots
end
local treeSpots = scatter(26, { 1 }, 0.8, 1.3)
table.move(scatter(46, { 2, 3 }, 1.1, 2), 1, 46, 27, treeSpots)
local bushSpots = scatter(22, { 1 }, 0.7, 1.4)
local rockSpots = scatter(16, { 1, 2 }, 0.7, 1.8)
local driftSpots = scatter(34, { 1, 2, 3 }, 0.8, 1.5)

local function blob(at: Vector3, size: Vector3, color: Color3, delay: number)
	frost(biomeItems, Build.part(grove, size, CFrame.new(at), color, M.Grass, "ball"), delay, nil, M.Snow)
end

local function tree(look: Look, spot: Spot)
	local s, at, d = spot.scale, spot.at, spot.ring * 0.13 + rng:NextNumber(0, 0.15)
	local color = look.leaf:Lerp(look.leaf2, rng:NextNumber())
	local dark = color:Lerp(Color3.new(0, 0, 0), 0.16)
	local function up(x: number, y: number, z: number): Vector3
		return at + V(x, y, z) * s
	end
	local trunk = if look.tree == "flat" then 11 else 7
	frost(biomeItems, Build.limb(grove, at - V(0, 1, 0), up(0, trunk, 0), 1.5 * s, look.bark, M.Wood), d + 0.2, look.bark:Lerp(SNOW, 0.5))
	-- The crown freezes from the top down.
	if look.tree == "round" then
		local w = rng:NextNumber(-1, 1)
		blob(up(w, 13.5, 0), V(8, 7, 8) * s, color, d)
		blob(up(-3, 9.5, w), V(9, 7, 9) * s, dark, d + 0.12)
		blob(up(3.2, 9, -w), V(8.5, 6.5, 8.5) * s, dark, d + 0.12)
	elseif look.tree == "tall" then
		blob(up(0, 17, 0), V(4, 15, 4) * s, color, d)
		blob(up(0, 10, 0), V(5.6, 14, 5.6) * s, dark, d + 0.12)
	elseif look.tree == "flat" then
		blob(up(0, 14, 0), V(9, 3.4, 9) * s, color, d)
		blob(up(3.4, 11.5, 1), V(9, 3, 8) * s, dark, d + 0.12)
		blob(up(-3.6, 10.5, -1), V(8, 2.8, 9) * s, dark, d + 0.12)
	else
		blob(up(0, 17, 0), V(3.6, 9, 3.6) * s, color, d)
		blob(up(0, 12, 0), V(7.4, 6, 7.4) * s, color, d + 0.06)
		blob(up(0, 7.5, 0), V(10.5, 6, 10.5) * s, dark, d + 0.12)
	end
end

local function plantGrove(index: number)
	local look, biome = LOOKS[index], Config.Biomes[index]
	for _, spot in treeSpots do tree(look, spot) end
	for _, spot in bushSpots do
		local s = spot.scale
		blob(spot.at + V(0, 0.8 * s, 0), V(6, 4, 5) * s, look.leaf:Lerp(look.leaf2, rng:NextNumber()), rng:NextNumber(0, 0.15))
	end
	for _, spot in rockSpots do
		local s = spot.scale
		frost(biomeItems, Build.part(grove, V(5, 4, 3.6) * s, CFrame.new(spot.at) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), 0.3),
			look.rock, M.Slate), 0.1, nil, M.Snow)
	end
	-- Wide drifts of this meadow's flower, seen from afar, lying flat on the slope.
	for _, spot in driftSpots do
		local w = 15 * spot.scale
		local front = spot.normal:Cross(V(1, 0, 0)).Unit
		local cf = CFrame.fromMatrix(spot.at, spot.normal:Cross(front), spot.normal, -front)
		frost(biomeItems, Build.part(grove, V(w, 1.8, w * 0.6), cf, biome.head:Lerp(look.grass, 0.25), M.Grass, "ball"),
			0.1 + spot.ring * 0.12, nil, M.Snow)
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

-- Cloverdown: the Lantern Elder, an ancient tree on two legs you can see through, hung with lanterns.
local function lanternElder(at: Vector3)
	local fork = at + V(0, 27, 0)
	local crown = at + V(3, 46, 0)
	for _, side in { -1, 1 } do
		pole(at + V(side * 17, -1, 2), at + V(side * 12, 13, 0), 8.5, BARK, M.Wood, 0.6)
		pole(at + V(side * 12.6, 11, 0), fork, 9.5, BARK, M.Wood, 0.58)
		for k = -1, 1 do -- roots
			pole(at + V(side * 16, 4, 2), at + V(side * (27 - math.abs(k) * 4), -1, k * 13), 3.6, BARK, M.Wood, 0.62)
		end
	end
	block(V(17, 15, 14), CFrame.new(fork), BARK, M.Wood, 0.55, "ball")
	pole(fork, crown, 11, BARK, M.Wood, 0.55)
	local lanterns = 0
	for i = 0, 8 do
		local a = i / 9 * math.pi * 2 + 0.3
		local tip = crown + V(math.cos(a) * 27, 4 + (i % 3) * 7, math.sin(a) * 18)
		pole(crown - V(0, 8, 0), tip, 3, BARK, M.Wood, 0.5)
		for k = 1, 2 do
			local s = rng:NextNumber(17, 23)
			local spot = tip + V(rng:NextNumber(-6, 6), k * 5 - 5, rng:NextNumber(-6, 6))
			block(V(s, s * 0.62, s), CFrame.new(spot), rgb(104, 164, 84):Lerp(rgb(190, 216, 120), rng:NextNumber()), M.Grass, 0.4 - k * 0.05, "ball")
		end
		if math.sin(a) > -0.5 then
			lanterns += 1
			local hang = tip - V(0, 15 + lanterns % 3 * 4, 0)
			pole(tip, hang, 0.35, BARK, M.Wood, 0.6)
			glow(hang, V(3.4, 4.2, 3.4), rgb(255, 206, 110), 0.65, if lanterns % 3 == 1 then 2 else nil)
		end
	end
	for k = 1, 5 do
		block(V(24, 13, 22), CFrame.new(crown + V((k - 3) * 9, 20 - math.abs(k - 3) * 3, rng:NextNumber(-4, 4))), rgb(150, 196, 104), M.Grass, 0.3, "ball")
	end
end

-- Redmere: the Mere Bell, a vast bronze bell in a broken arch above a red lake.
local function mereBell(at: Vector3)
	pool(at, 70, rgb(120, 36, 40))
	local function stone(size: Vector3, cf: CFrame, delay: number)
		block(size, cf * CFrame.Angles(0, rng:NextNumber(-0.09, 0.09), 0), STONE:Lerp(rgb(158, 122, 108), rng:NextNumber()), M.Slate, delay)
	end
	for _, side in { -1, 1 } do
		for k = 0, 4 do
			stone(V(11 - k * 0.4, 7.2, 11 - k * 0.4), CFrame.new(at + V(side * 25, 3 + k * 7, 0)), 0.65 - k * 0.03)
		end
		-- Half fallen side arches.
		for k = 0, 2 do stone(V(7, 7, 7), CFrame.new(at + V(side * 46, 3 + k * 7, -8)), 0.6 - k * 0.03) end
		for k = 1, if side < 0 then 3 else 2 do
			local a = k * 0.42
			stone(V(7, 6, 6), CFrame.new(at + V(side * (46 - 11 * (1 - math.cos(a))), 21 + 11 * math.sin(a), -8)) * CFrame.Angles(0, 0, side * a), 0.5)
		end
		stone(V(9, 6, 7), CFrame.new(at + V(side * 38, 1.5, 9)) * CFrame.Angles(0.3, side, 0.4), 0.6)
	end
	for k = 0, 12 do
		local a = k / 12 * math.pi
		stone(V(9, 7.4, 9), CFrame.new(at + V(math.cos(a) * 25, 37 + math.sin(a) * 25, 0)) * CFrame.Angles(0, 0, a), 0.5)
	end
	for k = 1, 14 do -- climbing poppies
		local a = k / 15 * math.pi
		block(V(5, 4, 4), CFrame.new(at + V(math.cos(a) * 28, 38 + math.sin(a) * 29, 3 + k % 3)),
			if k % 3 == 0 then rgb(74, 108, 56) else rgb(216, 52, 46), M.Grass, 0.4, "ball")
	end
	local bronze = rgb(186, 128, 62)
	local yoke = at + V(0, 58, 0)
	local bell: { BasePart } = {}
	local function ring(y0: number, y1: number, width: number, color: Color3)
		table.insert(bell, pole(yoke - V(0, y0, 0), yoke - V(0, y1, 0), width, color, M.Metal, 0.7))
	end
	ring(0, 9, 2, STONE)
	table.insert(bell, block(V(18, 17, 18), CFrame.new(yoke - V(0, 15, 0)), bronze, M.Metal, 0.66, "ball"))
	ring(15, 26, 18, bronze)
	ring(19, 20.5, 18.8, rgb(232, 180, 96))
	ring(26, 29, 21, bronze)
	ring(29, 31, 24, rgb(210, 150, 78))
	table.insert(bell, glow(yoke - V(0, 33, 0), V(6, 7, 6), rgb(255, 150, 80), 0.7, 3))
	mover(CFrame.new(yoke), bell, function(_, _, clock, t)
		return math.sin(clock * 0.9) * 0.13 * math.clamp((0.95 - t) * 2.5, 0, 1)
	end)
end

-- Goldenreach: the Sunmill, a windmill whose sails are the petals of a giant sunflower.
local function sunmill(at: Vector3)
	local plaster, timber = rgb(238, 226, 200), rgb(112, 74, 46)
	for k = 0, 5 do
		pole(at + V(0, k * 9, 0), at + V(0, k * 9 + 9, 0), 29 - k * 2.3, plaster:Lerp(rgb(222, 200, 160), k % 2), M.Concrete, 0.6 - k * 0.03)
		pole(at + V(0, k * 9 - 0.6, 0), at + V(0, k * 9 + 0.8, 0), 31 - k * 2.3, timber, M.Wood, 0.6 - k * 0.03)
	end
	block(V(23, 24, 23), CFrame.new(at + V(0, 54, 0)), rgb(170, 82, 48), M.Slate, 0.3, "ball")
	block(V(8, 12, 3), CFrame.new(at + V(0, 6, 14.2)), timber, M.Wood, 0.6)
	for k, x in { -6, 6, 0 } do
		glow(at + V(x, if k == 3 then 27 else 19, if k == 3 then 11.6 else 11.4), V(3, 4.4, 2), rgb(255, 214, 120), 0.7, if k == 3 then 2 else nil)
	end
	for _, side in { -1, 1 } do -- hay stooks
		for k = 0, 2 do block(V(9, 8, 9), CFrame.new(at + V(side * (26 + k * 8), 3, 8 - k * 7)), rgb(222, 180, 82), M.Grass, 0.45, "ball") end
	end
	local hub = CFrame.new(at + V(0, 55, 17))
	pole(at + V(0, 55, 0), hub.Position, 4, timber, M.Wood, 0.6)
	local sails: { BasePart } = {}
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		local dir, side = V(math.cos(a), math.sin(a), 0), V(-math.sin(a), math.cos(a), 0)
		local z = V(0, 0, if i % 2 == 0 then 0.6 else -0.6)
		local root, tip = hub.Position + dir * 5 + z, hub.Position + dir * 37 + z
		local wide = hub.Position + dir * 21 + z
		local gold = if i % 2 == 0 then rgb(255, 204, 52) else rgb(246, 172, 34)
		for s = -1, 1, 2 do
			table.move(tri(root, tip, wide + side * s * 7.5 + V(0, 0, 2), gold, M.Fabric, 0.62), 1, 2, #sails + 1, sails)
		end
		table.insert(sails, pole(hub.Position, hub.Position + dir * 34 + z - V(0, 0, 0.8), 1, timber, M.Wood, 0.62))
	end
	table.insert(sails, block(V(15, 15, 5), hub, rgb(96, 58, 28), M.Fabric, 0.68, "ball"))
	table.insert(sails, block(V(8, 8, 6.4), hub, rgb(150, 98, 40), M.Fabric, 0.68, "ball"))
	-- The mill slows with the cold and stands still once frozen.
	mover(hub, sails, function(angle, dt, _, t)
		return angle + dt * 0.45 * math.clamp((0.92 - t) * 1.6, 0, 1)
	end)
end

-- A four sided crystal: base corners around the foot, one leaning tip.
local function spire(foot: Vector3, tip: Vector3, width: number, a: Color3, b: Color3, delay: number)
	for k = 0, 3 do
		local p, q = k * math.pi / 2 + 0.5, (k + 1) * math.pi / 2 + 0.5
		tri(foot + V(math.cos(p) * width, 0, math.sin(p) * width), foot + V(math.cos(q) * width, 0, math.sin(q) * width), tip,
			if k % 2 == 0 then a else b, M.SmoothPlastic, delay, if k % 2 == 0 then SNOW else ICE, 0.8)
	end
end

-- Violet Hollow: the Moon Gate, a turning ring of amethyst around a captive moon.
local function moonGate(at: Vector3)
	local deep, pale = rgb(112, 76, 190), rgb(182, 146, 246)
	local hub = CFrame.new(at + V(0, 42, 0))
	local moon = glow(hub.Position, V(24, 24, 24), rgb(236, 208, 255), 0.7, 4)
	sparks(moon, rgb(220, 180, 255), 7, 5)
	local ring: { BasePart } = {}
	for i = 0, 23 do
		local a = i / 24 * math.pi * 2
		local cf = hub * CFrame.Angles(0, 0, a) * CFrame.new(29, 0, 0) * CFrame.Angles(0, math.pi / 4, 0)
		local big = i % 3 == 0
		local p = block(if big then V(7, 6.6, 7) else V(4, 6.6, 4), cf, if big then pale else deep, M.SmoothPlastic, 0.45 + i % 4 * 0.05)
		p.Reflectance = 0.12
		table.insert(ring, p)
		if big then table.insert(ring, glow((cf * CFrame.new(3, 0, 3)).Position, V(2.2, 2.2, 2.2), rgb(224, 186, 255), 0.6)) end
	end
	mover(hub, ring, function(angle, dt, _, t) return angle + dt * 0.12 * math.clamp((1 - t) * 1.5, 0.08, 1) end)
	for i = -4, 4 do
		if i ~= 0 then
			local n = math.abs(i)
			local foot = at + V(i * 9 + (if i > 0 then 3 else -3), -1, 4 - n * 2)
			spire(foot, foot + V(i * 3.4, ({ 17, 30, 46, 26 })[n], rng:NextNumber(-3, 3)), 5 + n % 3, deep, pale, 0.4 + n * 0.05)
		end
	end
	pool(at, 40, rgb(84, 62, 130))
end

-- Foxglove Fen: the Great Foxglove, a bending stem taller than towers with lamplit bells.
local function greatFoxglove(at: Vector3)
	pool(at, 66, rgb(24, 58, 56))
	local green = rgb(64, 124, 84)
	local function stem(foot: Vector3, tall: number, bend: number, bells: number, s: number, lit: boolean)
		local function along(u: number): Vector3
			return foot + V(bend * u * u * u, tall * u - math.abs(bend) * 0.25 * u ^ 6, 0)
		end
		for k = 0, 8 do
			pole(along(k / 9), along((k + 1) / 9), (6 - k * 0.52) * s, green, M.Grass, 0.62 - k * 0.03)
		end
		for k = 1, bells do
			local u = 0.24 + 0.68 * (k - 1) / (bells - 1)
			local size = (1.25 - u * 0.75) * s
			local a = (k % 3 - 1) * 1.05 + math.pi / 2 -- facing the meadow: left, middle, right
			local out = V(math.cos(a), 0, math.sin(a))
			local top = along(u) + out * 2 * s
			local dir = (out * 0.75 - V(0, 1, 0)).Unit
			local pink = rgb(232, 98, 168):Lerp(rgb(255, 176, 214), u)
			local delay = 0.6 - u * 0.25
			block(V(8, 8, 8) * size, CFrame.new(top + dir * 3 * size), pink, M.SmoothPlastic, delay, "ball")
			pole(top + dir * 3 * size, top + dir * 11 * size, 8 * size, pink, M.SmoothPlastic, delay)
			pole(top + dir * 11 * size, top + dir * 12.6 * size, 11 * size, rgb(255, 206, 230), M.SmoothPlastic, delay)
			glow(top + dir * 12.6 * size, V(7, 7, 7) * size, rgb(255, 226, 150), delay + 0.1, if lit and k % 5 == 2 then 2 else nil)
		end
		for k = 0, 2 do
			block(V(3, 4, 3) * s * (1 - k * 0.2), CFrame.new(along(0.95 + k * 0.03)), rgb(170, 200, 130), M.SmoothPlastic, 0.3, "ball")
		end
	end
	stem(at + V(-4, 0, 0), 92, 20, 15, 1.15, true)
	stem(at + V(-27, 0, -6), 54, -13, 7, 0.7, false)
	stem(at + V(26, 0, -4), 44, 11, 6, 0.62, false)
	for k = 0, 6 do -- broad leaves around the foot
		local a = k / 7 * math.pi * 2 + 0.4
		local out, side = V(math.cos(a), 0, math.sin(a)), V(-math.sin(a), 0, math.cos(a))
		local foot, tip = at + V(-4, 1, 0), at + V(-4, 7 + k % 2 * 6, 0) + out * 25
		tri(foot, tip, foot + out * 12 + side * 7 + V(0, 9, 0), green, M.Grass, 0.55)
		tri(foot, tip, foot + out * 12 - side * 7 + V(0, 9, 0), rgb(48, 100, 70), M.Grass, 0.55)
	end
	local haze = Build.part(landmark, V(50, 2, 40), CFrame.new(at + V(0, 3, 0)), green)
	haze.Transparency = 1
	sparks(haze, rgb(170, 255, 210), 12, 6)
end

-- Emberbloom: the Last Ember, a colossal fire lily among black basalt. Its heart turns to ice.
local function lastEmber(at: Vector3)
	local heart = glow(at + V(0, 27, 0), V(21, 28, 21), rgb(255, 150, 44), 0.7, 5)
	sparks(heart, rgb(255, 160, 60), 26, 17)
	glow(at + V(0, 44, 0), V(9, 20, 9), rgb(255, 214, 110), 0.7)
	pole(at, at + V(0, 15, 0), 12, rgb(50, 34, 34), M.Slate, 0.6)
	local function petal(a: number, reach: number, tall: number, wide: number, one: Color3, two: Color3, delay: number)
		local out, side = V(math.cos(a), 0, math.sin(a)), V(-math.sin(a), 0, math.cos(a))
		local root = at + V(0, 11, 0) + out * 5
		local tip = at + V(0, tall, 0) + out * reach
		local belly = at + V(0, 11 + (tall - 11) * 0.4, 0) + out * (reach * 0.72)
		tri(root, belly + side * wide, tip, one, M.SmoothPlastic, delay, SNOW, 0.9)
		tri(root, belly - side * wide, tip, two, M.SmoothPlastic, delay, ICE, 0.9)
	end
	for k = 0, 8 do petal(k / 9 * math.pi * 2 + 0.17, 43, 34, 13, rgb(214, 62, 26), rgb(168, 38, 24), 0.42) end
	for k = 0, 6 do petal(k / 7 * math.pi * 2 + 0.45, 25, 60, 9.5, rgb(255, 136, 36), rgb(236, 96, 26), 0.55) end
	for k = 0, 19 do -- basalt columns, higher towards the back
		local a = k / 20 * math.pi * 2
		local tall = 8 + 13 * (1 - math.sin(a)) + rng:NextNumber(-3, 5)
		local foot = at + V(math.cos(a) * 46, 0, math.sin(a) * 33)
		pole(foot - V(0, 1, 0), foot + V(0, tall, 0), rng:NextNumber(7, 10), rgb(56, 44, 48):Lerp(rgb(78, 60, 62), rng:NextNumber()), M.Basalt, 0.4)
		if k % 4 == 1 then glow(foot + V(0, 1, 5), V(6, 1.6, 3), rgb(255, 96, 30), 0.6) end
	end
end

local function enlarge()
	for _, child in landmark:GetChildren() do
		local p = child :: BasePart
		p.Size *= GRAND
		p.CFrame = p.CFrame.Rotation + SITE + (p.Position - SITE) * GRAND
	end
	for _, m in movers do
		m.hub = m.hub.Rotation + SITE + (m.hub.Position - SITE) * GRAND
		for i, p in m.parts do m.offsets[i] = m.hub:ToObjectSpace(p.CFrame) end
	end
end

local builders: { (Vector3) -> () } = { lanternElder, mereBell, sunmill, moonGate, greatFoxglove, lastEmber }

-- Public -----------------------------------------------------------------------------------
function Scenery.load(biomeIndex: number)
	local index = if builders[biomeIndex] then biomeIndex else 1
	landmark:ClearAllChildren()
	grove:ClearAllChildren()
	table.clear(biomeItems)
	table.clear(movers)
	table.clear(emitters)
	Sky.setBiome(index)
	rng = Random.new(100 + index)
	soil.Color = Config.Biomes[index].ground
	local look = LOOKS[index]
	for _, g in grounds do
		local base = if g.tone == "grass" then look.grass elseif g.tone == "rock" then look.rock else rgb(236, 240, 246):Lerp(look.rock, 0.1)
		g.item.warm = base:Lerp(if g.shade > 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0), math.abs(g.shade))
		g.item.cold = g.item.warm:Lerp(SNOW, if g.tone == "rock" then 0.62 else 0.84)
	end
	plantGrove(index)
	builders[index](SITE)
	enlarge()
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
