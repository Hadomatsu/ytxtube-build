--!strict
-- Cloverdown: a giant old tree of braided trunks under tiers of pale blossom.
-- Its left half is still warm, its right half already carries snow and icicles.
local M = Enum.Material
local V = Vector3.new
local rgb = Color3.fromRGB

type Kit = {
	block: (Vector3, CFrame, Color3, Enum.Material, number, string?) -> BasePart,
	tri: (Vector3, Vector3, Vector3, Color3, Enum.Material, number, Color3?, number?) -> { BasePart },
	glow: (Vector3, Vector3, Color3, number, number?) -> BasePart,
	sparks: (BasePart, Color3, number, number) -> (),
	SNOW: Color3, ICE: Color3, STONE: Color3, BARK: Color3,
	[string]: any,
}

local CREAM = rgb(255, 232, 206)
local WHITE = rgb(250, 240, 240)
local LILAC = rgb(214, 218, 248)
local GRASS = rgb(116, 166, 62)

return function(at: Vector3, kit: Kit)
	local rng = Random.new(11)
	local block, tri = kit.block, kit.tri
	local SMOOTH = M.SmoothPlastic
	local barkWarm = kit.BARK:Lerp(rgb(214, 172, 146), 0.85)
	local barkCold = kit.BARK:Lerp(rgb(186, 176, 204), 0.85)

	-- 0 on the warm left side, 1 on the frozen right side.
	local function chill(x: number): number
		return math.clamp(x / 60 + 0.5, 0, 1)
	end
	local function late(x: number, base: number): number
		return base - chill(x) * 0.15
	end
	local function barkAt(x: number, shade: number): Color3
		return barkWarm:Lerp(barkCold, chill(x)):Lerp(Color3.new(0, 0, 0), shade)
	end

	-- One muscle of wood: a long egg reaching deep into its neighbours, so no joint shows.
	local function sinew(a: Vector3, b: Vector3, width: number, color: Color3, delay: number)
		block(V(width, width, (b - a).Magnitude * 2.7), CFrame.lookAt(at + (a + b) / 2, at + b), color, SMOOTH, delay, "ball")
	end
	-- Limbs: a smooth curve through the points, thinning from one width to the next.
	local function limb(points: { Vector3 }, widths: { number }, steps: number, shade: number, snowFrom: number?)
		local n = #points
		local last, lastWidth = points[1], widths[1]
		for i = 1, n - 1 do
			local p0, p1, p2, p3 = points[math.max(1, i - 1)], points[i], points[i + 1], points[math.min(n, i + 2)]
			for k = 1, steps do
				local u = k / steps
				local p = (p1 * 2 + (p2 - p0) * u + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * (u * u) + (p1 * 3 - p0 - p2 * 3 + p3) * (u * u * u)) * 0.5
				local width = widths[i] + (widths[i + 1] - widths[i]) * u
				local w = (lastWidth + width) / 2
				local along = (p - last).Unit
				sinew(last, p, w * 1.06, barkAt(p.X, shade), late(p.X, 0.62))
				-- Snow settles on the upper side of limbs that lie flat enough.
				if snowFrom and p.X > snowFrom and math.abs(along.Y) < 0.6 then
					local lift = V(0, w * 0.26, 0)
					sinew(last + lift, p + lift, w * 0.9, kit.SNOW, 0)
				end
				last, lastWidth = p, width
			end
		end
	end
	local function around(degrees: number, r: number, y: number): Vector3
		local a = math.rad(degrees)
		return V(math.cos(a) * r, y, math.sin(a) * r * 0.85)
	end

	-- The mound, green on the left and white on the right.
	block(V(96, 20, 66), CFrame.new(at + V(-6, -2, 0)), GRASS, M.Grass, 0.45, "ball")
	block(V(82, 19.4, 62), CFrame.new(at + V(19, -1.7, 1)), kit.SNOW, SMOOTH, 0, "ball")

	-- Braided trunks. Each one starts as a root, winds around the middle and leaves as a branch.
	-- Angles: 0 is right, 90 is towards the field, 180 is left.
	local function strand(root: number, reach: number, twist: number, width: number, shade: number, out: { Vector3 })
		local points = {
			around(root - 8, reach, 0.5), around(root, reach * 0.62, 6.5), around(root + 10, 13, 12),
			around(root + twist * 0.55, 6.6, 20), around(root + twist, 5.8, 29),
		}
		local widths = { 2.4, 4.6, 7.2, 8.4, 7.4 }
		for i, p in out do
			table.insert(points, p)
			table.insert(widths, 6.2 - i * (4.2 / #out))
		end
		for i in widths do widths[i] *= width end
		limb(points, widths, 2, shade, 12)
	end
	strand(46, 44, 92, 1.12, 0, { V(-17, 35, 5), V(-34, 44, 3) }) -- crosses in front, to the upper left
	strand(122, 43, -78, 0.98, 0.2, { V(16, 36, 6), V(33, 46, 3) }) -- to the upper right
	strand(150, 45, 50, 0.9, 0.08, { V(-20, 30, -2), V(-46, 33, 2) }) -- low left
	strand(16, 46, -40, 0.92, 0.12, { V(20, 31, -3), V(47, 35, 1) }) -- low right
	strand(192, 38, 70, 0.95, 0.16, { V(-7, 42, -3), V(-14, 63, 0) }) -- up into the crown
	strand(335, 38, 75, 0.95, 0.14, { V(6, 42, 0), V(14, 63, 0) })
	strand(262, 32, 60, 0.9, 0.2, { V(-8, 33, -16) })
	-- More roots between them, and forks.
	limb({ around(84, 41, 0), around(86, 26, 6), around(90, 13, 11), around(112, 6.5, 20) }, { 2, 4, 6, 5 }, 2, 0.06, 12)
		limb({ around(128, 47, 0), around(130, 29, 5), around(134, 13, 10), around(140, 7, 17) }, { 2, 4, 6, 5 }, 2, 0)
	limb({ around(172, 46, 0), around(172, 28, 5), around(170, 12, 10) }, { 2, 4, 6 }, 2, 0.12)
	limb({ around(4, 48, 0), around(6, 28, 5), around(8, 12, 10) }, { 2, 4, 6 }, 2, 0.12, 12)
	limb({ V(0, 24, 1), V(-6, 34, 9), V(-8, 43, 14) }, { 7, 4.4, 2.4 }, 2, 0.06)
	limb({ V(1, 30, 1), V(2, 44, 2), V(0, 63, 3) }, { 6, 4.6, 3 }, 2, 0.04)
	limb({ V(-19, 36, 5), V(-24, 42, 8), V(-26, 48, 9) }, { 4, 3, 2 }, 1, 0.08)
	limb({ V(17, 36, 6), V(21, 42, 9), V(22, 49, 10) }, { 4, 3, 2 }, 1, 0.08)
	block(V(15, 22, 13), CFrame.new(at + V(0, 24, 0)), barkAt(0, 0.3), SMOOTH, 0.6, "ball") -- fills the gaps of the braid

	-- Blossom: a flat cushion shingled with pointed leaves that droop at the rim.
	local function blossom(center: Vector3, rx: number, ry: number, rz: number, leaf: number, snow: boolean?)
		local tone = CREAM:Lerp(WHITE, math.clamp(chill(center.X) * 2, 0, 1)):Lerp(LILAC, math.clamp(chill(center.X) * 2 - 1, 0, 1))
		block(V(rx * 1.74, ry * 1.2, rz * 1.74), CFrame.new(at + center + V(0, ry * 0.12, 0)), tone:Lerp(rgb(232, 184, 190), 0.2), SMOOTH, late(center.X, 0.45), "ball")
		-- { height angle, leaf count, lean }
		local rows = { { -0.95, 0.5, 1.3 }, { -0.4, 0.86, 1 }, { 0.12, 0.92, 0.8 }, { 0.62, 0.62, 0.5 }, { 1.1, 0.3, 0.15 } }
		local round = math.pi * (rx + rz)
		for r, row in rows do
			if (snow and r >= 4) or (leaf < 6 and (r == 1 or r == 5)) then continue end
			local count = math.max(4, math.floor(round * row[2] / (leaf * 1.36)))
			for k = 1, count do
				local a = (k + r * 0.5 + rng:NextNumber(-0.2, 0.2)) / count * math.pi * 2
				local e = row[1] + rng:NextNumber(-0.1, 0.1)
				local flat = V(math.cos(a) * rx, 0, math.sin(a) * rz)
				local spot = center + flat * (math.cos(e) * 0.95) + V(0, math.sin(e) * ry, 0)
				local out = V(math.cos(a) / rx, 0, math.sin(a) / rz).Unit
				local down = (out * math.cos(row[3] + 0.2) - V(0, math.sin(row[3] + 0.2), 0)).Unit
				local side = V(0, 1, 0):Cross(out).Unit
				local x, z = (down + side).Unit, (side - down).Unit -- a corner of the square points outwards
				local s = leaf * rng:NextNumber(0.86, 1.2)
				local color = tone:Lerp(if rng:NextNumber() < 0.5 then rgb(255, 255, 255) else rgb(238, 206, 212), rng:NextNumber(0, 0.4))
				block(V(s, 0.9, s), CFrame.fromMatrix(at + spot, x, z:Cross(x), z) * CFrame.Angles(rng:NextNumber(-0.22, 0.22), 0, rng:NextNumber(-0.22, 0.22)),
					color, SMOOTH, late(spot.X, 0.4) - spot.Y * 0.001)
			end
		end
		if snow then
			block(V(rx * 1.8, ry * 1.5, rz * 1.8), CFrame.new(at + center + V(0, ry * 0.42, 0)), kit.SNOW, SMOOTH, 0, "ball")
			block(V(rx * 1.1, ry * 1.1, rz * 1.2), CFrame.new(at + center + V(-rx * 0.24, ry * 0.78, 0)), kit.SNOW, SMOOTH, 0, "ball")
		end
	end
	blossom(V(0, 63, 0), 27, 9.5, 20, 6.9)
	blossom(V(-33, 48, 3), 21, 7.5, 16, 6.6)
	blossom(V(30, 50, 3), 22, 7, 16, 6.6, true)
	blossom(V(-7, 43, 16), 14, 4.6, 9, 5.8)
	blossom(V(-50, 34, 3), 12, 4.4, 10, 5.8)
	blossom(V(50, 36, 2), 12, 4.2, 10, 5.8, true)
	blossom(V(-24, 32, -16), 14, 4, 9, 6.4)
	blossom(V(24, 33, -16), 14, 4, 9, 6.4)

	-- Icicles under the frozen side.
	for _, spike in {
		{ 14, 44, 13, 8 }, { 20, 43.5, 16, 11 }, { 27, 43, 17, 6 }, { 38, 43.5, 15, 7 }, { 45, 44, 11, 10 }, { 49.5, 45.5, 6, 6 },
		{ 42, 32.5, 9, 10 }, { 47, 32, 11, 6 }, { 51, 32, 11, 8 }, { 55, 32.5, 9, 11 }, { 59, 33.5, 5, 7 }, { 25, 30.5, -7, 8 },
	} do
		local x, y, z, long = spike[1], spike[2], spike[3], spike[4]
		local w = 0.7 + long * 0.1
		tri(at + V(x - w, y, z), at + V(x + w, y, z), at + V(x, y - long, z), kit.ICE:Lerp(kit.SNOW, rng:NextNumber(0.1, 0.5)), SMOOTH, 0, nil, w)
	end

	-- Boulders on the mound, with snow on the right ones.
	local function boulder(x: number, z: number, s: number, turn: number)
		local y = 7.6 * math.max(0, 1 - (x / 46) ^ 2 - (z / 31) ^ 2) - 0.5
		local color = kit.STONE:Lerp(rgb(190, 164, 166), 0.65)
		local cf = CFrame.new(at + V(x, y + 1.6 * s, z)) * CFrame.Angles(0, turn, 0)
		block(V(9, 4.4, 6) * s, cf * CFrame.Angles(0.45, 0, 0.1), color, SMOOTH, late(x, 0.55))
		block(V(6.4, 5, 7.6) * s, cf * CFrame.new(V(1.5, -0.5, 0) * s) * CFrame.Angles(-0.35, 0.7, -0.4), color:Lerp(Color3.new(0, 0, 0), 0.08), SMOOTH, late(x, 0.55))
		if x > 0 then
			block(V(10.5, 2.8, 8.4) * s, cf * CFrame.new(V(0.4, 2.4, 0) * s) * CFrame.Angles(0.1, 0, 0.02), kit.SNOW, SMOOTH, 0, "ball")
		end
	end
	boulder(-8, 31, 1.1, 0.3)
	boulder(7, 32, 1.5, -0.2)
	boulder(-34, 24, 0.9, 0.7)
	boulder(27, 30, 0.9, 0.5)
	boulder(-20, 33, 0.7, -0.4)

	-- Late light caught inside the left crown, and petals drifting out of it.
	kit.glow(at + V(-32, 49, 3), V(3, 3, 3), rgb(255, 196, 128), 0.55, 1.6)
	kit.sparks(kit.glow(at + V(0, 64, 0), V(3, 3, 3), rgb(255, 214, 170), 0.55), rgb(255, 236, 224), 5, 4)
end
