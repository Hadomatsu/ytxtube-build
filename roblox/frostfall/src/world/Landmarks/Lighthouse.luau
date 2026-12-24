--!strict
-- Goldenreach: a red and white lighthouse on a rock headland, half meadow and half snow, above a blue bay.
type Kit = {
	keep: (BasePart, number, Color3?) -> BasePart,
	block: (Vector3, CFrame, Color3, Enum.Material, number, string?) -> BasePart,
	pole: (Vector3, Vector3, number, Color3, Enum.Material, number) -> BasePart,
	tri: (Vector3, Vector3, Vector3, Color3, Enum.Material, number, Color3?, number?) -> { BasePart },
	glow: (Vector3, Vector3, Color3, number, number?) -> BasePart,
	sparks: (BasePart, Color3, number, number) -> (),
	mover: (CFrame, { BasePart }, (number, number, number, number) -> number) -> (),
	pool: (Vector3, number, Color3) -> (),
	SNOW: Color3, ICE: Color3, STONE: Color3, BARK: Color3,
}

local M = Enum.Material
local V = Vector3.new
local rgb = Color3.fromRGB
local PLAIN = M.SmoothPlastic

local RED, WHITE = rgb(206, 34, 46), rgb(246, 236, 226)
local IRON = rgb(44, 40, 56)
local LAMP = rgb(255, 208, 74)
local GRASS, GRASS2 = rgb(104, 164, 54), rgb(84, 142, 50)
local ROCK, ROCK2 = rgb(112, 100, 128), rgb(86, 76, 106)
local SEA, SEA2, SHALLOW = rgb(6, 130, 236), rgb(4, 108, 218), rgb(74, 196, 240)
local PINE, PINE2 = rgb(34, 116, 74), rgb(24, 92, 64)

return function(at: Vector3, kit: Kit)
	local tri, block, pole = kit.tri, kit.block, kit.pole

	-- Players only ever stand on the field side, so faces that nobody can see are left out.
	local function face(core: Vector3, a: Vector3, b: Vector3, c: Vector3, color: Color3, delay: number, cold: Color3?, thick: number?)
		local n = (b - a):Cross(c - a)
		if n:Dot(a - core) < 0 then n = -n end
		for _, x in { -80, 80 } do
			for _, y in { 2, 14 } do
				for _, z in { 46, 190 } do
					if n:Dot(at + V(x, y, z) - a) > 0 then
						tri(a, b, c, color, PLAIN, delay, cold, thick)
						return
					end
				end
			end
		end
	end

	-- A flat topped rock. foot and rim are matching outlines, peak is the middle of its top.
	-- top gives the colour of each slice of the top. Snowy slices hang over the edge.
	local function crag(foot: { Vector3 }, rim: { Vector3 }, peak: Vector3, top: (number) -> Color3, delay: number)
		local n = #foot
		local core = peak - V(0, 6, 0)
		for i = 1, n do
			local j = i % n + 1
			local a, b, c, d = at + foot[i], at + foot[j], at + rim[i], at + rim[j]
			local one, two = ROCK, ROCK2
			if i % 2 == 0 then one, two = two, one end
			local mid = at + core
			face(mid, a, b, if i % 2 == 0 then c else d, one, delay)
			face(mid, c, d, if i % 2 == 0 then b else a, one:Lerp(two, 0.45), delay)
			-- The top layer reaches a little past the rock.
			local function past(p: Vector3): Vector3
				return p + V(p.X - mid.X, 0, p.Z - mid.Z).Unit * 0.7
			end
			local color = top(i)
			face(mid, past(c), past(d), at + peak, color, delay - 0.15, kit.SNOW, 0.6)
			if color == kit.SNOW then
				local drip = c:Lerp(d, if i % 2 == 0 then 0.36 else 0.62):Lerp(a:Lerp(b, 0.5), if i % 2 == 0 then 0.42 else 0.28)
				face(mid, past(c), past(d), past(drip), color, delay - 0.15, kit.SNOW, 0.6)
			end
		end
	end
	-- A simple round rock with a ragged outline.
	local function boulder(c: Vector3, w: number, h: number, sides: number, turn: number, delay: number)
		local foot, rim = {}, {}
		for i = 1, sides do
			local a = i / sides * math.pi * 2 + turn
			local r = w * (0.9 + 0.12 * math.sin(i * 2.7 + turn))
			foot[i] = c + V(math.cos(a) * r, 0, math.sin(a) * r * 0.8)
			rim[i] = c + V(math.cos(a) * r * 0.7, h * (0.72 + 0.12 * math.cos(i * 2.1 + turn)), math.sin(a) * r * 0.55)
		end
		crag(foot, rim, c + V(0, h, -w * 0.1), function() return kit.SNOW end, delay)
	end

	-- The bay. It climbs a little towards the headland, so that it shows above the flowers.
	local shore = { V(-31, 0.2, 43), V(-5, 0.2, 45), V(29, 0.2, 44), V(56, 0.2, 26), V(57, 0.2, -12) }
	local near = { V(-27, 1.2, 36), V(-4, 1.1, 40), V(27, 1, 39), V(51, 1, 23), V(53, 1, -12) }
	local deep = { V(-25, 5, 11), V(-4, 5.4, 12), V(20, 5.2, 11), V(36, 4.4, 4), V(38, 4, -12) }
	local function strip(one: { Vector3 }, two: { Vector3 }, color: Color3, color2: Color3, shine: number)
		for i = 1, #one - 1 do
			for k, t in { { one[i], one[i + 1], two[i] }, { one[i + 1], two[i + 1], two[i] } } do
				for _, p in tri(at + t[1], at + t[2], at + t[3], if (i + k) % 2 == 0 then color else color2, PLAIN, 0.35, kit.ICE, 0.6) do
					p.Reflectance = shine
				end
			end
		end
	end
	strip(shore, near, SHALLOW, rgb(196, 236, 248), 0.05)
	strip(near, deep, SEA, SEA2, 0.06)

	-- The headland: a meadow slope on the left, the tall snowy crag of the lighthouse on the right.
	crag(
		{ V(33, 4, 4), V(24, 4, 12), V(10, 4, 15), V(-6, 4, 13), V(-18, 2, 9), V(-20, 0, -16), V(8, 0, -30), V(34, 0, -20) },
		{ V(29, 15.5, 2), V(21, 14.6, 8.5), V(9, 14, 11), V(-5, 13.4, 9.5), V(-16, 11.6, 6), V(-18, 13, -14), V(8, 18, -26), V(30, 18, -18) },
		V(7, 19.6, -6),
		function(i) return if i == 4 then GRASS elseif i == 5 then GRASS2 else kit.SNOW end, 0.55)
	crag( -- meadow slope
		{ V(-13, 1, 14), V(-27, 0.5, 21), V(-44, 0, 17), V(-56, 0, 3), V(-46, 0, -16), V(-14, 0, -18) },
		{ V(-13, 11.4, 7.5), V(-26, 7.4, 14), V(-42, 4.4, 11.5), V(-52, 2, 1), V(-43, 8, -13), V(-13, 13, -14) },
		V(-26, 11.6, -4),
		function(i) return if i % 2 == 0 then GRASS else GRASS2 end, 0.5)
	crag( -- the high shoulder behind the lighthouse
		{ V(48, 0, -10), V(36, 0, -2), V(22, 0, -8), V(24, 0, -28), V(44, 0, -26) },
		{ V(43, 20, -13), V(35, 21, -7), V(24, 20, -11), V(26, 24, -24), V(41, 24, -23) },
		V(34, 25.5, -16), function() return kit.SNOW end, 0.5)
	boulder(V(41, 1, 6), 11.5, 10.5, 5, 0.4, 0.5)
	boulder(V(15, 1, 26), 7.4, 9, 5, 1.1, 0.45)
	boulder(V(44, 0.5, 24), 5, 5.5, 5, 0.3, 0.45)
	for _, f in { V(15, 3.6, 26), V(44, 2.3, 24) } do -- foam around the two rocks in the water
		local w = if f.X < 20 then 21 else 14
		block(V(0.7, w, w * 0.8), CFrame.new(at + f) * CFrame.Angles(0.17, 0, 0) * CFrame.Angles(0, 0, math.pi / 2), rgb(206, 240, 250), PLAIN, 0.35, "ball")
	end

	-- Low sunflower drifts and pines on the slope.
	for k, f in { V(-24, 10.6, 5), V(-36, 7.4, 6), V(-15, 12.2, 5), V(-31, 8.6, 9) } do
		block(V(9 - k, 1.4, 3), CFrame.new(at + f) * CFrame.Angles(0.35, 0.2, 0.22), rgb(250, 200, 40), M.Grass, 0.4, "ball")
	end
	local function pine(foot: Vector3, s: number, snowy: boolean)
		pole(at + foot - V(0, 1, 0), at + foot + V(0, 3 * s, 0), 1.3 * s, kit.BARK, M.Wood, 0.5)
		for k = 0, 2 do
			local y, w = (2 + k * 3.1) * s, (4.3 - k * 1.05) * s
			local tip = at + foot + V(0, y + 5 * s, 0)
			local core = at + foot + V(0, y + s, 0)
			local ring = {}
			for i = 0, 3 do
				local a = i / 4 * math.pi * 2 + k * 0.35 + 0.5
				ring[i + 1] = at + foot + V(math.cos(a) * w, y, math.sin(a) * w)
			end
			for i = 1, 4 do
				local color = if snowy and k > 0 then kit.SNOW elseif i % 2 == 0 then PINE else PINE2
				face(core, ring[i], ring[i % 4 + 1], tip, color, 0.35 - k * 0.05, kit.SNOW, 0.5)
			end
		end
	end
	pine(V(-34, 9, -5), 1.2, false)
	pine(V(-12, 15, -13), 1.5, false)
	pine(V(33, 24.5, -15), 1.2, true)

	-- The tower: eight sides, narrowing upwards.
	local base = at + V(8, 16.6, -7)
	local TURN = math.pi / 8
	local function corner(k: number, r: number, y: number): Vector3
		local a = k / 8 * math.pi * 2 + TURN * 2
		return base + V(math.cos(a) * r, y, math.sin(a) * r)
	end
	-- True for the three sides at the back, which nobody sees.
	local function back(k: number): boolean
		return corner(k, 1, 0).Z + corner(k + 1, 1, 0).Z < base.Z * 2 - 0.5
	end
	local function ring(y0: number, y1: number, r0: number, r1: number, color: Color3, delay: number, cold: Color3?)
		for k = 0, 7 do
			local a, b, c, d = corner(k, r0, y0), corner(k + 1, r0, y0), corner(k, r1, y1), corner(k + 1, r1, y1)
			local core = base + V(0, (y0 + y1) / 2, 0)
			if back(k) then continue end
			face(core, a, b, c, color, delay, cold, 0.2)
			if (d - c).Magnitude > 0.2 then face(core, b, d, c, color, delay, cold, 0.2) end
		end
	end
	-- Upright slabs around the tower.
	local function band(y: number, r: number, size: Vector3, color: (number) -> Color3, material: Enum.Material, delay: number)
		for k = 0, 7 do
			if back(k) then continue end
			local mid = (corner(k, r, y) + corner(k + 1, r, y)) / 2
			block(size, CFrame.lookAt(mid, base + V(0, y, 0)), color(k), material, delay)
		end
	end
	local function radius(y: number): number return 13 - y * 0.088 end
	ring(0, 45, radius(0), radius(45), WHITE, 0.62)
	for _, y in { 10.5, 27.5 } do ring(y, y + 8.5, radius(y) + 0.3, radius(y + 8.5) + 0.3, RED, 0.62 - y * 0.004) end
	-- Something set into one of the tower's faces. side: 1 is front left, 0 is front right.
	local function inset(side: number, y: number, size: Vector3, color: Color3, material: Enum.Material, delay: number)
		local a = (side + 0.5) / 8 * math.pi * 2 + TURN * 2
		local r = radius(y) * math.cos(TURN)
		local cf = CFrame.new(base + V(math.cos(a) * r, y, math.sin(a) * r)) * CFrame.Angles(0, math.pi / 2 - a, 0) * CFrame.Angles(-0.081, 0, 0)
		block(size, cf, color, material, delay)
	end
	for _, w in { { 1, 14.8 }, { 1, 31.8 }, { 1, 40 }, { 0, 40 } } do
		inset(w[1], w[2], V(3, 4.8, 1.1), rgb(196, 120, 44), PLAIN, 0.6)
		inset(w[1], w[2] - 0.1, V(1.8, 3.6, 1.5), LAMP, M.Neon, 0.7)
	end
	inset(0, 3.6, V(5.6, 8.4, 1.2), rgb(196, 176, 168), PLAIN, 0.6)
	inset(0, 3.2, V(3.8, 7.2, 1.7), rgb(92, 44, 48), M.Wood, 0.6)

	-- Gallery with its railing.
	ring(43.5, 46.5, 9.4, 12.6, IRON, 0.5)
	band(47.4, 12.6, V(10.6, 2, 1.4), function() return IRON end, PLAIN, 0.5)
	for k = 0, 7 do
		local a, b = corner(k, 12.6, 48), corner(k + 1, 12.6, 48)
		if back(k) and back((k + 7) % 8) then continue end
		pole(a, a + V(0, 5, 0), 1, IRON, PLAIN, 0.5)
		pole(a + V(0, 4.4, 0), b + V(0, 4.4, 0), 0.9, IRON, PLAIN, 0.5)
	end
	-- Lamp room: bright panes between dark bars.
	pole(base + V(0, 46, 0), base + V(0, 48, 0), 23, IRON, PLAIN, 0.5)
	band(53, 7.8, V(6, 11, 0.6), function(k) return if k % 2 == 0 then LAMP else rgb(255, 224, 112) end, M.Neon, 0.7)
	for k = 0, 7 do
		local a = corner(k, 7.9, 53)
		if a.Z < base.Z - 4 then continue end
		pole(a - V(0, 5.5, 0), a + V(0, 5.5, 0), 0.9, rgb(204, 120, 40), PLAIN, 0.6)
	end
	kit.glow(base + V(0, 53, 9), V(2.6, 4.4, 1), rgb(255, 250, 214), 0.7, 4)
	-- Red roof with a small lantern on top.
	pole(base + V(0, 57.6, 0), base + V(0, 58.6, 0), 20, rgb(150, 40, 40), PLAIN, 0.4)
	band(58, 10.5, V(8.6, 1.6, 0.8), function() return rgb(176, 26, 40) end, PLAIN, 0.4)
	ring(58.6, 65, 10.8, 2.6, RED, 0.35)
	pole(base + V(0, 64, 0), base + V(0, 67.4, 0), 4, RED, PLAIN, 0.35)
	ring(67.2, 70.4, 2.9, 0.05, rgb(224, 48, 54), 0.3)
end
