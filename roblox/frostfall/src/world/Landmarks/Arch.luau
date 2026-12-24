--!strict
-- Redmere: a broken stone arch on a rise, with a bronze bell on a wooden beam.
-- Ivy climbs the left pillar, snow lies on the ruined right one.
local M = Enum.Material
local V = Vector3.new
local rgb = Color3.fromRGB

type Kit = {
	block: (Vector3, CFrame, Color3, Enum.Material, number, string?) -> BasePart,
	pole: (Vector3, Vector3, number, Color3, Enum.Material, number) -> BasePart,
	glow: (Vector3, Vector3, Color3, number, number?) -> BasePart,
	mover: (CFrame, { BasePart }, (number, number, number, number) -> number) -> (),
	SNOW: Color3, STONE: Color3, BARK: Color3,
	[string]: any,
}

local GRASS = rgb(132, 146, 48)
local IVY = { rgb(96, 142, 40), rgb(74, 114, 36), rgb(120, 160, 52) }
local POPPY = rgb(222, 40, 32)
local BRONZE = rgb(206, 138, 48)

return function(at: Vector3, kit: Kit)
	local rng = Random.new(12)
	local block, pole = kit.block, kit.pole
	local SMOOTH = M.SmoothPlastic
	local FLOOR = 5 -- top of the rise
	local SPRING = 44 -- where the pillars end and the arch begins
	local REACH = 20 -- half the distance between the pillars' middles

	local function stone(x: number, y: number, z: number, size: Vector3, turn: number?)
		local color = kit.STONE:Lerp(rgb(186, 164, 158), rng:NextNumber(0.4, 1)):Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.1))
		-- Uneven depths keep the joints visible.
		block(size + V(0, 0, rng:NextNumber(0, 1)), CFrame.new(at + V(x, y, z)) * CFrame.Angles(0, rng:NextNumber(-0.035, 0.035), turn or 0),
			color, SMOOTH, 0.66 - y * 0.002 - (if x > 0 then 0.08 else 0))
	end
	-- Snow with a thick rounded edge, lying on something whose top is at y.
	local function snow(x: number, y: number, z: number, w: number, d: number, turn: number?)
		local cf = CFrame.new(at + V(x, y, z)) * CFrame.Angles(0, 0, turn or 0)
		block(V(w + 1.4, 1.7, d + 1.4), cf * CFrame.new(0, 0.5, 0), kit.SNOW, SMOOTH, 0)
		block(V(w - 0.8, 1.6, d - 0.8), cf * CFrame.new(0, 1.7, 0), kit.SNOW, SMOOTH, 0)
	end

	-- The rise.
	block(V(108, 18, 70), CFrame.new(at + V(-7, -4, 0)), GRASS, M.Grass, 0.45, "ball")
	block(V(90, 17.6, 66), CFrame.new(at + V(19, -3.7, 1)), kit.SNOW, SMOOTH, 0, "ball")

	-- Left pillar: a plinth, courses of one or two stones, and a ledge.
	stone(-REACH - 0.5, FLOOR + 1.5, 0, V(17, 6, 14))
	stone(-REACH - 11, FLOOR + 1.5, 1, V(6, 8, 9))
	for k = 0, 3 do
		local y = FLOOR + 7.4 + k * 5.8
		if k % 2 == 0 then
			stone(-REACH - 3.6, y, 0, V(7, 5.7, 11.4))
			stone(-REACH + 3.6, y, 0, V(7.2, 5.7, 11.4))
		else
			stone(-REACH - 1.8, y, 0, V(10.6, 5.7, 11.4))
			stone(-REACH + 5.4, y, 0, V(3.8, 5.7, 11.4))
		end
	end
	stone(-REACH - 0.4, FLOOR + 29.2, 0, V(17, 3.2, 13.4))
	stone(-REACH - 3, FLOOR + 33.6, 0, V(9, 5.6, 11.4))
	stone(-REACH + 4.2, FLOOR + 33.6, 0, V(6, 5.6, 11.4))
	stone(-REACH - 0.4, FLOOR + 38, 0, V(14, 3.4, 11.4))
	stone(-REACH - 6, FLOOR + 41.6, 0, V(5, 5, 10)) -- stub of an older wall

	-- Right pillar: narrower courses, with the torn wall beside it.
	stone(REACH - 1, FLOOR + 1.5, 0, V(12, 6, 14))
	for k = 0, 5 do
		local y = FLOOR + 7.4 + k * 5.8
		local w = if k % 2 == 0 then 5 else 7.4
		stone(REACH - 5 + w / 2, y, 0, V(w, 5.7, 11.4))
		stone(REACH + 5 - (10 - w) / 2, y, 0, V(10 - w + 0.2, 5.7, 11.4))
	end
	for _, s in {
		{ 9.5, 1.5, 9, 6 }, { 9.8, 7.4, 9, 5.8 }, { 8, 13.2, 6, 5.8 }, { 7.4, 19, 5, 5.8 }, { 10, 24.6, 9, 5.6 }, { 11, 30, 11.6, 5.8 },
	} do
		stone(REACH + s[1], FLOOR + s[2], -0.6, V(s[3], s[4], 10))
	end
	stone(REACH - 1, FLOOR + 14, 5.6, V(7, 5, 5))
	snow(REACH - 1, FLOOR + 16.4, 5.8, 6.4, 5)
	snow(REACH + 11, FLOOR + 33, -0.6, 11.4, 10.4)

	-- The arch, a ring of wedge-like stones. The outer row has fallen away on the right.
	local STONES = 11
	for k = 0, STONES do
		local a = k / STONES * math.pi
		local thick = if k % 2 == 0 then 10.4 else 9.2
		local r = REACH + (thick - 10) / 2
		stone(math.cos(a) * r, SPRING + math.sin(a) * r, 0, V(thick, 6.9, 11.2), a)
	end
	stone(0, SPRING + REACH + 2.4, 0, V(8, 9, 12.4)) -- keystone
	snow(0, SPRING + REACH + 7, 0, 8, 12.4, 0.03)
	for _, a in { 1.16, 0.88 } do
		snow(math.cos(a) * (REACH + 5.4), SPRING + math.sin(a) * (REACH + 5.4), 0, 7, 11.4, a - math.pi / 2)
	end
	stone(REACH + 1.4, SPRING + 8, 0, V(9.6, 7, 11.6))
	snow(REACH + 1.4, SPRING + 11.5, 0, 9.4, 11.6)

	-- The beam and the two iron loops.
	local beam = at + V(0, SPRING - 3, 0)
	local wood = kit.BARK:Lerp(rgb(140, 62, 38), 0.6)
	block(V(REACH * 2 - 6, 4.6, 4.6), CFrame.new(beam), wood, M.WoodPlanks, 0.6)
	block(V(REACH * 2 - 5, 1.2, 5), CFrame.new(beam + V(0, -1.9, 0)), wood:Lerp(Color3.new(0, 0, 0), 0.25), M.WoodPlanks, 0.6)
	local iron = rgb(88, 62, 52)
	for _, x in { -3.4, 3.4 } do
		block(V(1.5, 1.2, 7.2), CFrame.new(beam + V(x, 2.9, 0)), iron, M.Metal, 0.66)
		for _, z in { -3, 3 } do
			block(V(1.5, 7.4, 1.2), CFrame.new(beam + V(x, -0.6, z)), iron, M.Metal, 0.66)
		end
		pole(beam + V(x, -4, -3), beam + V(x, -4, 3), 1.5, iron, M.Metal, 0.66)
	end

	-- The bell, turned out of thin rings, swinging from the beam.
	local bell: { BasePart } = {}
	local function ring(y0: number, y1: number, width: number, color: Color3)
		table.insert(bell, pole(beam - V(0, y0, 0), beam - V(0, y1, 0), width, color, M.Metal, 0.7))
	end
	table.insert(bell, block(V(8.2, 1.5, 1.8), CFrame.new(beam - V(0, 4.6, 0)), iron, M.Metal, 0.7))
	ring(4.6, 8, 2.6, iron)
	-- { depth, width } of the outline, cut into even slices so that no step stands out.
	local outline = { { 7.4, 5 }, { 7.9, 8.4 }, { 9.2, 10.4 }, { 14, 11.8 }, { 18.5, 14 }, { 21.6, 16.8 }, { 23.4, 19.2 }, { 24.8, 22 } }
	for i = 1, #outline - 1 do
		local a, b = outline[i], outline[i + 1]
		local cuts = math.ceil((b[2] - a[2]) / 0.75)
		for k = 1, cuts do
			ring(a[1] + (b[1] - a[1]) * (k - 1) / cuts, a[1] + (b[1] - a[1]) * k / cuts + 0.05, a[2] + (b[2] - a[2]) * (k - 0.5) / cuts, BRONZE)
		end
	end
	ring(10, 10.8, 11.6, rgb(232, 172, 78))
	ring(18.4, 19.2, 15.2, rgb(232, 172, 78))
	ring(24.7, 26, 22.6, rgb(222, 156, 62))
	ring(25.9, 26.1, 19.6, rgb(92, 54, 30)) -- the dark mouth
	ring(25, 28, 1.6, iron)
	table.insert(bell, block(V(4, 4, 4), CFrame.new(beam - V(0, 28.6, 0)) * CFrame.Angles(0, 0.78, 0), rgb(150, 92, 40), M.Metal, 0.7))
	table.insert(bell, kit.glow(beam - V(0, 23, 0), V(3, 3, 3), rgb(255, 170, 90), 0.7, 1.4)) -- hidden, warms the stones
	kit.mover(CFrame.new(beam), bell, function(_, _, clock, t)
		return math.sin(clock * 0.9) * 0.11 * math.clamp((0.95 - t) * 2.5, 0, 1)
	end)

	-- Ivy: leaves along a vine that climbs the left pillar and follows the arch.
	local vine = { V(-29, 5, 7), V(-27, 14, 7), V(-22, 23, 7), V(-24, 31, 8), V(-19, 39, 7), V(-20.6, 49, 7), V(-15, 58, 7), V(-7, 64.5, 7) }
	for i = 1, #vine - 1 do
		local a, b = vine[i], vine[i + 1]
		pole(at + a, at + b, 0.8, rgb(84, 88, 40), SMOOTH, 0.5)
		for k = 0, 6 do
			local spread = rng:NextNumber(-3.2, 3.2)
			local p = a:Lerp(b, (k + rng:NextNumber()) / 7) + V(spread, rng:NextNumber(-1, 1), rng:NextNumber(0, 0.9))
			local s = rng:NextNumber(2.2, 4)
			block(V(s, s, 0.7), CFrame.new(at + p) * CFrame.Angles(rng:NextNumber(-0.4, 0.2), rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 1.6)),
				IVY[rng:NextInteger(1, 3)], SMOOTH, 0.4 - p.Y * 0.002)
		end
	end
	for _, p in { V(-27.5, 47.5, 2), V(-25, 49.5, 4), V(-23, 53, 2), V(-28, 44, 4.6), V(-17, 61, 3), V(-12.5, 65.5, 3), V(-8, 68, 2), V(-28.4, 36, 3), V(-28.6, 20, 4) } do
		block(V(4, 2.6, 4), CFrame.new(at + p) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 3), rng:NextNumber(-0.4, 0.4)), IVY[rng:NextInteger(1, 3)], SMOOTH, 0.3)
	end

	-- Fallen stones around the foot.
	local function rise(x: number, z: number): number
		return 5 * math.max(0, 1 - ((x + 2) / 54) ^ 2 - (z / 32) ^ 2)
	end
	local function fallen(x: number, z: number, size: Vector3, tilt: number, turn: number)
		local color = kit.STONE:Lerp(rgb(176, 156, 156), rng:NextNumber(0.3, 0.8))
		local cf = CFrame.new(at + V(x, rise(x, z) + size.Y * 0.3, z)) * CFrame.Angles(0, turn, tilt)
		block(size, cf, color, SMOOTH, if x > 0 then 0.45 else 0.6)
		if x > 0 then
			block(V(size.X + 1.2, 1.8, size.Z + 1.2), cf * CFrame.new(0, size.Y / 2 + 0.4, 0), kit.SNOW, SMOOTH, 0)
			block(V(size.X - 1, 1.6, size.Z - 1), cf * CFrame.new(0, size.Y / 2 + 1.5, 0), kit.SNOW, SMOOTH, 0)
		end
	end
	fallen(-40, 5, V(8, 12, 7), -0.16, 0.2)
	fallen(-47, 12, V(9, 9, 8), 0.2, 0.5)
	fallen(-33, 11, V(7, 5, 6), 0.15, -0.4)
	fallen(-52, 18, V(5, 4, 5), 0.3, 0.9)
	fallen(39, 8, V(14, 11, 10), -0.2, 0.25)
	fallen(24, 16, V(9, 7, 7), 0.22, -0.3)
	fallen(32, 18, V(6, 5, 5), -0.3, 0.6)
	fallen(17, 22, V(7, 4, 5), 0.12, 0.4)

	-- Poppies on the rise.
	for _ = 1, 46 do
		local x, z = rng:NextNumber(-48, 44), rng:NextNumber(9, 27)
		local y, s = rise(x, z), rng:NextNumber(2.4, 3.8)
		block(V(1.1, s, s), CFrame.new(at + V(x, y + 1.4, z)) * CFrame.Angles(rng:NextNumber(0.25, 0.7), 0, math.pi / 2 + rng:NextNumber(-0.3, 0.3)), POPPY, SMOOTH, if x > 0 then 0.2 else 0.35, "cylinder")
	end
end
