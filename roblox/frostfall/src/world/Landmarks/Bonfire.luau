--!strict
-- Emberbloom: the Last Bonfire, a cone of great logs ringed by snowy boulders, with a stream winding past.
-- The flames sway, slow down with the cold and end as standing ice.
local M = Enum.Material
local rgb = Color3.fromRGB
local V = Vector3.new

type Kit = {
	block: (size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, delay: number, shape: string?) -> BasePart,
	tri: (a: Vector3, b: Vector3, c: Vector3, color: Color3, material: Enum.Material, delay: number, cold: Color3?, thick: number?) -> { BasePart },
	glow: (at: Vector3, size: Vector3, color: Color3, delay: number, light: number?) -> BasePart,
	sparks: (host: BasePart, color: Color3, rate: number, speed: number) -> (),
	mover: (hub: CFrame, parts: { BasePart }, step: (number, number, number, number) -> number) -> (),
	SNOW: Color3, ICE: Color3,
	[string]: any,
}

-- Every flame colour with the ice it turns into.
type Tone = { warm: Color3, cold: Color3 }
local ORANGE: Tone = { warm = rgb(255, 122, 24), cold = rgb(96, 170, 236) }
local AMBER: Tone = { warm = rgb(255, 158, 34), cold = rgb(122, 194, 246) }
local YELLOW: Tone = { warm = rgb(255, 208, 56), cold = rgb(168, 224, 255) }
local PALE: Tone = { warm = rgb(255, 240, 150), cold = rgb(222, 244, 255) }
local LOG, LOG_DARK = rgb(222, 108, 48), rgb(164, 72, 40)
local ROCK, ROCK_DARK = rgb(112, 88, 104), rgb(76, 60, 82)
local WATER = rgb(72, 80, 168)

return function(at: Vector3, kit: Kit)
	local rng = Random.new(606)
	local SNOW = kit.SNOW
	local SHADE = SNOW:Lerp(rgb(150, 160, 220), 0.3)

	-- The clearing is level, then slopes down to the field. Height of the ground at a distance in front.
	local function dip(z: number): number
		return if z < 12.6 then 0.37 else 0.37 - 0.126 * (z - 12.6)
	end

	-- Flames ---------------------------------------------------------------------------------
	local function sway(hub: CFrame, parts: { BasePart }, reach: number)
		local pace, phase = rng:NextNumber(1.6, 2.6), rng:NextNumber(0, 6)
		kit.mover(hub, parts, function(_, _, clock, t)
			local calm = math.clamp((0.9 - t) * 2.5, 0, 1)
			return (math.sin(clock * pace + phase) + 0.4 * math.sin(clock * pace * 2.3)) * reach * calm
		end)
	end
	-- One flat tongue of fire, curling sideways as it climbs. turn faces it left or right of the field.
	local function tongue(x: number, z: number, foot: number, tall: number, wide: number, bend: number, turn: number, tone: Tone, delay: number)
		local hub = CFrame.new(at + V(x, foot, z)) * CFrame.Angles(0, turn, 0)
		local parts: { BasePart } = {}
		local function side(u: number, half: number): Vector3
			return hub * V(bend * 1.5 * math.sin(u * 5) * (0.35 + u * 0.65) + half * wide, u * tall, 0)
		end
		local function add(a: Vector3, b: Vector3, c: Vector3)
			for _, p in kit.tri(a, b, c, tone.warm, M.Neon, delay, tone.cold, 0.5) do
				p.CastShadow = false
				table.insert(parts, p)
			end
		end
		local a, b, c, d = side(0, -0.4), side(0, 0.4), side(0.28, -0.5), side(0.34, 0.48)
		local e, f, tip = side(0.6, -0.27), side(0.68, 0.2), side(1, 0)
		add(a, b, c)
		add(b, c, d)
		add(c, d, e)
		add(d, e, f)
		add(e, f, tip)
		sway(hub, parts, 0.035)
	end
	-- Orange behind, yellow in front, palest at the heart.
	tongue(0, -5, 1, 76, 34, 8, 0, ORANGE, 0.66)
	for _, s in { -1, 1 } do
		tongue(s * 12, -4, 1, if s < 0 then 58 else 51, 25, s * -5, s * 0.3, ORANGE, 0.63)
		tongue(s * 22, -2, 1, if s < 0 then 33 else 39, 18, s * 4, s * 0.45, ORANGE, 0.6)
		tongue(s * 31, 0, 1, if s < 0 then 21 else 17, 10, s * 2, s * 0.6, AMBER, 0.56)
		tongue(s * 15, -6, if s < 0 then 34 else 30, 21, 9, s * -4, s * 0.2, AMBER, 0.6)
		tongue(s * 10, 0, 1, if s < 0 then 43 else 49, 20, s * 4, s * 0.25, YELLOW, 0.67)
		tongue(s * 20, 2, 1, if s < 0 then 28 else 24, 14, s * -2.5, s * 0.4, YELLOW, 0.65)
	end
	tongue(0, -2, 1, 63, 24, 6.5, 0, YELLOW, 0.68)
	tongue(1, 2, 1, 40, 18, -4, 0, PALE, 0.69)
	-- Shreds torn off the top.
	for k, s in { V(-3, 82, 5), V(3, 90, 3), V(10, 74, 2.6), V(-14, 70, 2.8), V(20, 58, 2.4) } do
		local mid = at + V(s.X, s.Y, -4)
		local one, two = mid + V(-s.Z * 0.5, -s.Z * 0.2, 0), mid + V(s.Z * 0.45, s.Z * 0.25, 0)
		local parts = kit.tri(one, two, mid + V(s.Z * 0.2, s.Z * 1.2, 0), if k % 2 == 0 then ORANGE.warm else AMBER.warm, M.Neon, 0.6, AMBER.cold, 0.5)
		table.move(kit.tri(one, two, mid + V(-s.Z * 0.3, -s.Z * 1.1, 0), ORANGE.warm, M.Neon, 0.6, ORANGE.cold, 0.5), 1, 2, 3, parts)
		for _, p in parts do p.CastShadow = false end
		sway(CFrame.new(mid - V(0, 30, 0)), parts, 0.07)
	end
	local heart = kit.glow(at + V(0, 9, 2), V(20, 14, 12), YELLOW.warm, 0.7, 5)
	kit.sparks(heart, rgb(255, 160, 60), 26, 19)
	kit.sparks(heart, rgb(255, 214, 110), 10, 13)

	-- Logs -----------------------------------------------------------------------------------
	local function log(a: Vector3, b: Vector3, width: number, delay: number)
		kit.block(V(width, width, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, 0, rng:NextNumber(-0.3, 0.3)),
			LOG:Lerp(LOG_DARK, rng:NextNumber()), M.Wood, delay)
	end
	for k = 0, 9 do
		local a = (k + rng:NextNumber(-0.15, 0.15)) / 10 * math.pi * 2 + 0.2
		local out = V(math.cos(a), 0, math.sin(a) * 0.8)
		log(at + out * 28, at + out * rng:NextNumber(2, 5) + V(rng:NextNumber(-3, 3), rng:NextNumber(38, 50), 0), rng:NextNumber(3.4, 4.4), 0.55)
	end
	log(at + V(-20, 13, 15), at + V(9, 38, 7), 3.6, 0.52)
	log(at + V(23, 9, 14), at + V(4, 31, 9), 3.4, 0.52)
	for k = 0, 4 do -- fallen logs and embers around the foot
		local x = (k - 2) * 12
		log(at + V(x - 6, 2, 25 - math.abs(k - 2) * 3), at + V(x + 6, 4, 23 - math.abs(k - 2) * 4), 3.4, 0.5)
		kit.glow(at + V(x + 5, 3, 21 - math.abs(k - 2) * 2), V(5, 4, 4), if k % 2 == 0 then ORANGE.warm else AMBER.warm, 0.6)
	end

	-- Boulders -------------------------------------------------------------------------------
	-- Faceted towards the field, open at the back, with snow lying on top.
	local function boulder(foot: Vector3, w: number, d: number, h: number, turn: number)
		local n = 6
		local low: { [number]: Vector3 }, high: { [number]: Vector3 } = {}, {}
		for i = 0, n - 1 do
			local a = i / n * math.pi * 2 + turn
			local k = rng:NextNumber(0.92, 1.08)
			low[i] = foot + V(math.cos(a) * w * k, -4, math.sin(a) * d * k)
			high[i] = foot + V(math.cos(a) * w * 0.82, h * rng:NextNumber(0.8, 1), math.sin(a) * d * 0.72)
		end
		local top = foot + V(0, h * 1.1 + 0.9, 0)
		for i = 0, n - 1 do
			local j = (i + 1) % n
			if math.sin((i + 0.5) / n * math.pi * 2 + turn) > -0.2 then
				local tone = ROCK:Lerp(ROCK_DARK, rng:NextNumber())
				kit.tri(low[i], low[j], high[i], tone, M.SmoothPlastic, 0.35, nil, 0.8)
				kit.tri(low[j], high[i], high[j], tone, M.SmoothPlastic, 0.35, nil, 0.8)
			end
			kit.tri(high[i] + V(0, 0.5, 0), high[j] + V(0, 0.5, 0), top, if i % 2 == 0 then SNOW else SHADE, M.SmoothPlastic, 0.2, SNOW, 1.5)
		end
	end
	for k = 0, 6 do
		local a = math.pi * (0.5 + (k - 3) * 0.17)
		boulder(at + V(math.cos(a) * 43, 0, math.sin(a) * 26), rng:NextNumber(12.5, 14), 6.5, if k % 2 == 1 then rng:NextNumber(6.5, 7.8) else rng:NextNumber(4, 5.2), k * 0.7)
	end
	for k = 0, 4 do -- the far side only peeks out behind the fire
		local a = -math.pi * (0.5 + (k - 2) * 0.22)
		local cf = CFrame.new(at + V(math.cos(a) * 40, 3, math.sin(a) * 28)) * CFrame.Angles(0.1, k * 1.1, 0.12)
		kit.block(V(15, 10, 11), cf, ROCK_DARK, M.SmoothPlastic, 0.35)
		kit.block(V(14, 1.6, 10), cf * CFrame.new(0, 5.4, 0), SNOW, M.SmoothPlastic, 0.2)
	end

	-- Stream ---------------------------------------------------------------------------------
	-- A winding ribbon: x, z and half width of each bend.
	local bends = { V(64, 14, 1.6), V(52, 24, 2.2), V(38, 28, 2.4), V(28, 35, 2.8), V(14, 38.5, 3), V(0, 35.5, 2.6), V(-14, 35, 2.8), V(-26, 39, 3.6), V(-40, 38, 4.2), V(-54, 30, 4) }
	local function bank(i: number, side: number): Vector3
		local b, p, q = bends[i], bends[math.max(1, i - 1)], bends[math.min(#bends, i + 1)]
		local along = V(q.X - p.X, 0, q.Y - p.Y).Unit
		local z = b.Y + along.X * side * b.Z
		return at + V(b.X - along.Z * side * b.Z, dip(z) - 0.3, z)
	end
	for i = 1, #bends - 1 do
		local a, b, c, d = bank(i, -1), bank(i, 1), bank(i + 1, -1), bank(i + 1, 1)
		for _, half in { kit.tri(a, b, c, WATER, M.SmoothPlastic, 0.35, kit.ICE, 1.6), kit.tri(b, c, d, WATER, M.SmoothPlastic, 0.35, kit.ICE, 1.6) } do
			for _, p in half do p.Reflectance = 0.25 end
		end
	end
	for _, s in { V(15, 38.4, 7), V(1, 35.6, 6), V(-13, 35.2, 6), V(-28, 39, 8) } do -- firelight on the water
		kit.block(V(s.Z, 0.4, 1.8), CFrame.new(at + V(s.X, dip(s.Y) + 0.4, s.Y)) * CFrame.Angles(0.126, 0, 0), AMBER.warm, M.SmoothPlastic, 0.4, "ball")
	end
	for k, s in { V(27, 40.5, 2.6), V(6, 40.5, 2.2), V(-6, 40, 2), V(-22, 33.6, 2.4), V(-37, 31.5, 3.4), V(43, 33, 3.6) } do -- snowy stones on the banks
		local cf = CFrame.new(at + V(s.X, dip(s.Y) + s.Z * 0.2, s.Y)) * CFrame.Angles(0.06, k * 0.9, 0.08)
		kit.block(V(s.Z * 2, s.Z, s.Z * 1.5), cf, ROCK, M.SmoothPlastic, 0.3)
		kit.block(V(s.Z * 1.9, 0.6, s.Z * 1.4), cf * CFrame.new(0, s.Z * 0.5 + 0.2, 0), SNOW, M.SmoothPlastic, 0.2)
	end
end
