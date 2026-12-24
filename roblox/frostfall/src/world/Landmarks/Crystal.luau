--!strict
-- Violet Hollow: one huge leaning crystal, pink where the sunset meets it and icy on its far edge,
-- with smaller shards around it on snowy rocks.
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

local V = Vector3.new
local rgb = Color3.fromRGB
local PLAIN = Enum.Material.SmoothPlastic

local BLUSH, PINK, ORCHID = rgb(255, 206, 250), rgb(246, 152, 244), rgb(214, 112, 244)
local VIOLET, DEEP = rgb(166, 78, 240), rgb(122, 52, 222)
local CYAN = rgb(142, 222, 250)
local ROCK, ROCK2 = rgb(132, 106, 134), rgb(100, 80, 114)

return function(at: Vector3, kit: Kit)
	-- Players only ever stand on the field side, so faces that nobody can see are left out.
	local function face(core: Vector3, a: Vector3, b: Vector3, c: Vector3, color: Color3, delay: number, cold: Color3?, thick: number?, shine: number?, lit: boolean?)
		local n = (b - a):Cross(c - a)
		if n:Dot(a - core) < 0 then n = -n end
		for _, x in { -80, 80 } do
			for _, y in { 2, 14 } do
				for _, z in { 46, 190 } do
					if n:Dot(at + V(x, y, z) - a) > 0 then
						for _, p in kit.tri(a, b, c, color, PLAIN, delay, cold, thick) do
							p.Reflectance = shine or 0
							if lit then p.Material = Enum.Material.Neon end
						end
						return
					end
				end
			end
		end
	end

	-- The great crystal: six sides around a leaning axis, cut to a long point.
	local foot, tip = at + V(-15, -3, -4), at + V(36, 90, -4)
	local axis = (tip - foot).Unit
	local right = axis:Cross(V(0, 0, 1)).Unit -- to the lower right, square to the axis
	local function around(along: number, angle: number, r: number): Vector3
		return foot + axis * along + right * (math.cos(angle) * r) + V(0, 0, math.sin(angle) * r)
	end
	local length = (tip - foot).Magnitude
	-- Per side, from the right edge over the front to the left edge: angle, shoulder height.
	local edges = { { -0.12, 0.7 }, { 0.84, 0.62 }, { 1.55, 0.73 }, { 2.4, 0.6 }, { 3.25, 0.66 }, { 4.7, 0.68 } }
	-- Lower half, inner facet, upper half and point of each side.
	local shades = {
		{ rgb(136, 206, 250), rgb(112, 176, 246), rgb(124, 192, 250), CYAN }, -- this side shines
		{ rgb(140, 106, 246), VIOLET, DEEP, rgb(136, 66, 240) },
		{ rgb(190, 104, 250), VIOLET, ORCHID, rgb(240, 150, 250) },
		{ ORCHID, PINK, rgb(236, 134, 244), BLUSH },
		{ PINK, BLUSH, PINK, BLUSH },
		{ ORCHID, PINK, ORCHID, PINK },
	}
	for i, e in edges do
		local f = edges[i % 6 + 1]
		local a, b = around(0, e[1], 15.5), around(0, f[1], 15.5)
		local c, d = around(length * e[2], e[1], 18.5), around(length * f[2], f[1], 18.5)
		local s = shades[i]
		local mid = foot + axis * (length * 0.4)
		-- Every side breaks into four facets around an off-centre point that stands out slightly.
		local hub = a:Lerp(b, 0.42):Lerp(c:Lerp(d, 0.6), if i % 2 == 0 then 0.42 else 0.6)
		hub += (hub - mid - axis * (hub - mid):Dot(axis)).Unit * 0.9
		local cold = if i % 2 == 0 then kit.ICE else kit.SNOW
		face(mid, a, b, hub, s[1], 0.68, cold, 0.3, 0.06, i == 1)
		face(mid, a, c, hub, s[2], 0.6, kit.SNOW, 0.3, 0.06, i == 1)
		face(mid, b, d, hub, s[3], 0.6, kit.ICE, 0.3, 0.06, i == 1)
		face(mid, c, d, hub, s[4]:Lerp(s[3], 0.5), 0.52, cold, 0.3, 0.06, i == 1)
		face(mid, c, d, tip, s[4], 0.45, cold, 0.3, 0.1, i == 1)
	end

	-- A shard: five sides and a short point. lean is where its tip stands, seen from its foot.
	local function shard(root: Vector3, lean: Vector3, w: number, turn: number, delay: number)
		local a0, top = at + root, at + root + lean
		local up = lean.Unit
		local x = up:Cross(V(0, 0, 1)).Unit
		local z = x:Cross(up)
		local core = a0 + lean * 0.4
		local tones = { VIOLET, ORCHID, PINK, ORCHID, PINK }
		local function point(i: number, u: number, r: number): Vector3
			local a = i / 5 * math.pi * 2 + turn
			return a0 + lean * u + x * (math.cos(a) * r) + z * (math.sin(a) * r)
		end
		for i = 1, 5 do
			local c, d = point(i, 0.66, w), point(i + 1, 0.66, w)
			-- Sides turned right are violet, sides turned left are pink, like on the great one.
			local facing = ((c + d) / 2 - core - up * ((c + d) / 2 - core):Dot(up)).Unit.X
			local tone = if facing > 0.45 then VIOLET elseif facing > -0.2 then tones[i] else PINK
			local cold = if i % 2 == 0 then kit.ICE else kit.SNOW
			-- One slab per side.
			local along = (d - c).Unit
			local mid = (c + d) / 2 - lean * 0.33
			local slab = kit.block(V((d - c).Magnitude, lean.Magnitude * 0.66, 0.4), CFrame.fromMatrix(mid, along, up, along:Cross(up)), tone, PLAIN, delay)
			slab.Reflectance = 0.06
			face(core, c, d, top, tone:Lerp(BLUSH, 0.6), delay - 0.05, cold, 0.4, 0.06)
		end
	end
	shard(V(-25, 4, -8), V(1, 40, 0), 6.6, 0.3, 0.55)
	shard(V(-34, 2, -3), V(-8, 27, 0), 5.2, 0.9, 0.5)
	shard(V(-43, 1, -1), V(-9, 13, 0), 3.4, 0.2, 0.45)
	shard(V(2, 5, 15), V(2.5, 21, 1), 5, 0.5, 0.5)
	shard(V(-7, 5, 17), V(-3, 12, 1), 3.4, 1, 0.45)
	shard(V(16, 3, 9), V(9, 25, 0), 4.6, 0.1, 0.5)
	shard(V(25, 2, 2), V(20, 27, 0), 5.6, 0.7, 0.5)
	shard(V(42, 1, 2), V(9, 12, 0), 3.2, 0.4, 0.45)
	shard(V(-50, -3, 9), V(-7, 12, 1), 2.6, 0.8, 0.4)
	shard(V(23, -4, 27), V(9, 13, 1), 2.6, 0.2, 0.4)

	-- Snow capped rocks around the foot.
	local function boulder(c: Vector3, w: number, h: number, sides: number, turn: number, delay: number)
		local mid = at + c + V(0, h * 0.4, 0)
		local peak = at + c + V(w * 0.08, h, -w * 0.1)
		local function point(i: number, high: boolean): Vector3
			i = i % sides
			local a = i / sides * math.pi * 2 + turn
			local r = w * (0.92 + 0.13 * math.sin(i * 2.7 + turn))
			if not high then return at + c + V(math.cos(a) * r, -0.5, math.sin(a) * r * 0.75) end
			return at + c + V(math.cos(a) * r * 0.72, h * (0.7 + 0.12 * math.cos(i * 2.1 + turn)), math.sin(a) * r * 0.52)
		end
		for i = 1, sides do
			local a, b, d, e = point(i, false), point(i + 1, false), point(i, true), point(i + 1, true)
			local tone = if i % 2 == 0 then ROCK else ROCK2
			face(mid, a, b, d, tone, delay)
			face(mid, b, d, e, tone:Lerp(ROCK, 0.5), delay)
			-- The snow reaches a little past the rock and hangs down in points.
			local function past(p: Vector3): Vector3
				return p + V(p.X - mid.X, 0, p.Z - mid.Z).Unit * 0.7
			end
			face(mid, past(d), past(e), peak, kit.SNOW, delay - 0.15, kit.SNOW, 0.6)
			local drip = d:Lerp(e, if i % 2 == 0 then 0.35 else 0.65):Lerp(a:Lerp(b, 0.5), if i % 2 == 0 then 0.45 else 0.28)
			face(mid, past(d), past(e), past(drip), kit.SNOW, delay - 0.15, kit.SNOW, 0.6)
		end
	end
	boulder(V(-17, 0, 14), 11, 17, 6, 0.5, 0.45)
	boulder(V(-34, 0, 15), 14, 11, 6, 0.2, 0.45)
	boulder(V(-1, 0, 28), 14, 8, 6, 0.8, 0.4)
	boulder(V(30, 0, 15), 15, 11, 6, 0.1, 0.45)
	boulder(V(-50, 0, 14), 7, 5, 5, 0.6, 0.35)
	boulder(V(50, 0, 14), 7, 5, 5, 0.3, 0.35)

	-- Light from inside the cluster, and drifting motes.
	kit.glow(at + V(10, 9, 16), V(1.6, 1.6, 1.6), rgb(255, 176, 250), 0.7, 1.5)
	kit.glow(at + V(-6, 44, 26), V(0.7, 0.7, 0.7), rgb(255, 214, 255), 0.7, 3)
	local mote = kit.glow(at + V(-9, 12, 20), V(1.2, 1.2, 1.2), rgb(236, 190, 255), 0.7, 2)
	kit.sparks(mote, rgb(236, 186, 255), 7, 5)
end
