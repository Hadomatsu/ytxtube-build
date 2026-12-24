--!strict
-- Foxglove Fen: the Lantern Caps, giant glowing mushrooms under heavy snow, on rocks beside still water.
-- Only sides that can be seen from the field are built for the rocks.
local M = Enum.Material
local rgb = Color3.fromRGB
local V = Vector3.new

type Kit = {
	block: (size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, delay: number, shape: string?) -> BasePart,
	pole: (a: Vector3, b: Vector3, width: number, color: Color3, material: Enum.Material, delay: number) -> BasePart,
	tri: (a: Vector3, b: Vector3, c: Vector3, color: Color3, material: Enum.Material, delay: number, cold: Color3?, thick: number?) -> { BasePart },
	glow: (at: Vector3, size: Vector3, color: Color3, delay: number, light: number?) -> BasePart,
	SNOW: Color3, ICE: Color3,
	[string]: any,
}

local RED, RED_DARK = rgb(232, 84, 84), rgb(196, 58, 70)
local CREAM, CREAM_DARK = rgb(255, 222, 178), rgb(244, 186, 138)
local GILL, GILL_DARK = rgb(255, 214, 92), rgb(255, 158, 70)
local COLD_GILL, COLD_GILL_DARK = rgb(170, 232, 255), rgb(120, 196, 244)
local ROCK, ROCK_DARK = rgb(104, 88, 124), rgb(78, 66, 100)

return function(at: Vector3, kit: Kit)
	local rng = Random.new(505)
	local SNOW = kit.SNOW
	local SHADE = SNOW:Lerp(rgb(150, 160, 220), 0.3)

	local function round(a: number, r: number, y: number): Vector3
		return V(math.cos(a) * r, y, math.sin(a) * r)
	end
	-- The clearing is level, then slopes down to the field. Height of the ground at a distance in front.
	local function dip(z: number): number
		return if z < 12.6 then 0.37 else 0.37 - 0.126 * (z - 12.6)
	end
	-- A flat slab whose lower edge runs from p to q and whose upper edge is centred on top.
	local function panel(p: Vector3, q: Vector3, top: Vector3, thick: number, color: Color3, material: Enum.Material, delay: number)
		local mid = (p + q) / 2
		local right = (q - p).Unit
		local rise = top - mid
		rise -= right * rise:Dot(right)
		local up = rise.Unit
		kit.block(V((q - p).Magnitude * 1.02, rise.Magnitude, thick), CFrame.fromMatrix((mid + mid + rise) / 2, right, up, right:Cross(up)), color, material, delay)
	end

	-- One side of a tapering column, as two triangles.
	local function face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color3, delay: number)
		kit.tri(a, b, c, color, M.SmoothPlastic, delay, nil, 0.8)
		kit.tri(b, c, d, color, M.SmoothPlastic, delay, nil, 0.8)
	end

	-- foot: where the stem stands, rim: height of the cap's edge above it, r: cap radius, n: sides.
	local function giant(foot: Vector3, lean: Vector3, rim: number, r: number, n: number, grand: boolean)
		local hub = foot + lean + V(0, rim, 0)
		local step = math.pi * 2 / n
		local edge: { [number]: Vector3 }, shoulder: { [number]: Vector3 }, melt: { [number]: Vector3 } = {}, {}, {}
		for i = 0, n - 1 do
			local a = i * step + 0.2
			edge[i] = hub + round(a, r * rng:NextNumber(0.97, 1.03), -r * 0.08)
			shoulder[i] = hub + round(a, r * 0.6, r * 0.34)
			-- The snow hangs down unevenly over the red.
			local reach = if i % 3 == 0 then 1.01 elseif i % 3 == 1 then 0.84 else 0.92
			melt[i] = hub + round(a, r * reach, r * (0.42 - (reach - 0.6) * 1.05))
		end
		local peak = hub + V(r * 0.06, r * 0.6, 0)
		local heart = hub + V(0, r * 0.02, 0)
		for i = 0, n - 1 do
			local j = (i + 1) % n
			panel(edge[i], edge[j], (edge[i] + edge[j]):Lerp(shoulder[i] + shoulder[j], 0.62) / 2, r * 0.04, if i % 2 == 0 then RED else RED_DARK, M.SmoothPlastic, 0.5)
			-- Glowing gills, bright and deep in turn.
			local lipA, lipB = hub + (edge[i] - hub) * 0.95, hub + (edge[j] - hub) * 0.95
			if grand then
				local mid = (lipA + lipB) / 2
				kit.tri(lipA, mid, heart, GILL, M.Neon, 0.68, COLD_GILL, 0.3)
				kit.tri(mid, lipB, heart, GILL_DARK, M.Neon, 0.68, COLD_GILL_DARK, 0.3)
			else
				kit.tri(lipA, lipB, heart, if i % 2 == 0 then GILL else GILL_DARK, M.Neon, 0.68, if i % 2 == 0 then COLD_GILL else COLD_GILL_DARK, 0.3)
			end
			local lift = V(0, r * 0.085, 0)
			local one, two = shoulder[i] + lift, shoulder[j] + lift
			kit.tri(one, two, peak + lift, if i % 2 == 0 then SNOW else SHADE, M.SmoothPlastic, 0.2, SNOW, r * 0.05)
			local tone = if i % 2 == 0 then SHADE else SNOW
			kit.tri(one, two, melt[i], tone, M.SmoothPlastic, 0.25, SNOW, r * 0.05)
			kit.tri(two, melt[i], melt[j], tone, M.SmoothPlastic, 0.25, SNOW, r * 0.05)
		end
		-- The stem: a narrow waist, flaring to the gills and the ground. Its back is never seen.
		local sides = 7
		for i = 0, sides - 1 do
			local a, b = (i - 0.25) / sides * math.pi * 2, (i + 0.75) / sides * math.pi * 2
			if math.sin((a + b) / 2) > -0.5 then
				local tone = if i % 2 == 0 then CREAM else CREAM_DARK
				local waist = foot + lean * 0.6 + V(0, rim * 0.62, 0)
				face(foot + round(a, r * 0.31, -1), foot + round(b, r * 0.31, -1), waist + round(a, r * 0.19, 0), waist + round(b, r * 0.19, 0), tone, 0.62)
				if grand then
					face(waist + round(a, r * 0.19, 0), waist + round(b, r * 0.19, 0), hub + round(a, r * 0.29, 0), hub + round(b, r * 0.29, 0), tone:Lerp(GILL, 0.3), 0.6)
				end
			end
		end
		if not grand then kit.pole(foot + lean * 0.5 + V(0, rim * 0.55, 0), hub, r * 0.37, CREAM, M.SmoothPlastic, 0.6) end
		kit.glow(hub + V(0, -r * 0.05, r * 0.6), V(r * 0.08, 0.4, r * 0.08), GILL, 0.68, if grand then 4 else 3)
	end

	local function small(foot: Vector3, rim: number, r: number, n: number)
		local hub = foot + V(0, rim, 0)
		local top = hub + V(0, r * 0.66, 0)
		for i = 0, n - 1 do
			local a, b = i / n * math.pi * 2 + 0.3, (i + 1) / n * math.pi * 2 + 0.3
			local function drape(k: number, angle: number): Vector3
				return hub + round(angle, r * (if k % 2 == 0 then 0.95 else 0.8), r * (if k % 2 == 0 then 0.2 else 0.3))
			end
			kit.tri(drape(i, a), drape((i + 1) % n, b), top, if i % 2 == 0 then SNOW else SHADE, M.SmoothPlastic, 0.25, SNOW, r * 0.1)
		end
		kit.pole(hub, hub + V(0, r * 0.24, 0), r * 2, RED, M.SmoothPlastic, 0.5)
		kit.glow(hub, V(r * 1.8, r * 0.3, r * 1.8), GILL, 0.68)
		kit.pole(foot - V(0, 1, 0), hub, r * 0.42, CREAM, M.SmoothPlastic, 0.6)
		kit.pole(foot - V(0, 1, 0), foot + V(0, rim * 0.3, 0), r * 0.56, CREAM_DARK, M.SmoothPlastic, 0.6)
	end

	-- A faceted boulder, open at the back, with a slab of snow on top.
	local function rock(foot: Vector3, w: number, d: number, h: number, turn: number)
		local n = 6
		local low: { [number]: Vector3 }, high: { [number]: Vector3 } = {}, {}
		for i = 0, n - 1 do
			local a = i / n * math.pi * 2 + turn
			local k = rng:NextNumber(0.92, 1.08)
			low[i] = foot + V(math.cos(a) * w * k, -2, math.sin(a) * d * k)
			high[i] = foot + V(math.cos(a) * w * 0.8, h * rng:NextNumber(0.86, 1), math.sin(a) * d * 0.78)
		end
		for i = 0, n - 1 do
			local j = (i + 1) % n
			if math.sin((i + 0.5) / n * math.pi * 2 + turn) > -0.3 then
				local tone = ROCK:Lerp(ROCK_DARK, rng:NextNumber())
				kit.tri(low[i], low[j], high[i], tone, M.SmoothPlastic, 0.4, nil, 1)
				kit.tri(low[j], high[i], high[j], tone, M.SmoothPlastic, 0.4, nil, 1)
			end
			kit.tri(high[i] + V(0, 0.6, 0) , high[j] + V(0, 0.6, 0), foot + V(0, h * 1.12 + 0.8, 0), if i % 2 == 0 then SNOW else SHADE, M.SmoothPlastic, 0.2, SNOW, 1.8)
		end
	end

	-- The water leans a little with the slope, too little to notice, so more of it shows from the field.
	local TILT = 0.075
	local function water(z: number): number
		return dip(35) + 0.8 - TILT * (z - 35)
	end
	-- A six sided floe: three crossed slabs of ice with snow on top.
	local function floe(x: number, z: number, w: number, turn: number)
		for k = 0, 2 do
			local cf = CFrame.new(at + V(x, water(z) + 0.3, z)) * CFrame.Angles(TILT, 0, 0) * CFrame.Angles(0, turn + k * math.pi / 3, 0)
			kit.block(V(w, 1.6, w * 0.577), cf, rgb(128, 206, 236), M.SmoothPlastic, 0.3)
			kit.block(V(w * 0.95, 0.7, w * 0.548), cf * CFrame.new(0, 1, 0), SNOW, M.SmoothPlastic, 0.2)
		end
	end

	for _, s in { V(-46, 30, 15), V(-33, 32, 20), V(-17, 33, 21), V(0, 32, 22), V(17, 33, 20), V(31, 31, 16) } do
		local lake = kit.block(V(3, s.Z, s.Z), CFrame.new(at + V(s.X, water(s.Y) - 1.5, s.Y)) * CFrame.Angles(TILT, 0, 0) * CFrame.Angles(0, 0, math.pi / 2),
			rgb(74, 88, 158), M.SmoothPlastic, 0.35, "cylinder")
		lake.Reflectance = 0.25
	end

	rock(at + V(2, 0, -2), 26, 14, 8, 0.2)
	rock(at + V(-27, 0, 6), 15, 9, 4.5, 0.5)
	rock(at + V(31, 0, 2), 15, 11, 5, 0.1)
	local stump = CFrame.new(at + V(14, 3, 10)) * CFrame.Angles(-0.12, 0.85, 0.1)
	kit.block(V(14, 11, 11), stump, ROCK_DARK, M.SmoothPlastic, 0.4)
	kit.block(V(14.6, 1.6, 11.6), stump * CFrame.new(0, 5.8, 0), SNOW, M.SmoothPlastic, 0.2)

	giant(at + V(1, 7, -4), V(2, 0, 0), 37, 31, 11, true)
	giant(at + V(33, 5, 1), V(-1, 0, 0), 20, 18, 8, false)
	small(at + V(-30, 5, 6), 9, 9.5, 7)
	small(at + V(-40, 4, 7), 4, 3, 5)
	small(at + V(41, 5, 7), 6, 4, 5)
	small(at + V(-19, 6, 0), 13, 6, 6)
	small(at + V(-12, 8, -10), 19, 7, 6)
	small(at + V(14, 9, 9), 7, 5.5, 6)

	-- The lamplight of the gills lies on the water.
	for _, s in { V(-11, 36, 9), V(1, 30, 9), V(-31, 35, 7) } do
		kit.block(V(s.Z, 0.5, 2.4), CFrame.new(at + V(s.X, water(s.Y), s.Y)), rgb(226, 142, 96), M.SmoothPlastic, 0.4, "ball")
	end
	floe(-22, 33, 10, 0.2)
	floe(-7, 30, 7, 0.7)
	floe(9, 35, 12, 0.4)
	floe(25, 31, 9, 0.1)
end
