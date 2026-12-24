--!strict
-- Mood. The sun sets on the left of every meadow while night and its aurora wait on the right.
-- As the meadow freezes the night spreads over the whole sky.
-- The sky is painted with wide unlit beams (no parts, no images); clouds, sun and stars are parts.
-- Also owns what drifts through the air: petals, fireflies and snow.
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Build = require(script.Parent.Build)

local Sky = {}

local UserInputService = game:GetService("UserInputService")
local PHONE = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local rgb = Color3.fromRGB
local function new(class: string, parent: Instance, props: { [string]: any }): any
	local o = Instance.new(class)
	for k, v in props do (o :: any)[k] = v end
	o.Parent = parent
	return o
end

-- Each meadow shifts the sunset a little. low, mid, high: horizon, middle and top of the warm sky.
type Mood = { low: Color3, mid: Color3, high: Color3, firefly: Color3, sun: Vector3? }
local MOODS: { Mood } = {
	{ low = rgb(255, 200, 112), mid = rgb(255, 128, 104), high = rgb(206, 78, 164), firefly = rgb(255, 236, 140) },
	{ low = rgb(255, 190, 84), mid = rgb(255, 118, 92), high = rgb(212, 76, 156), firefly = rgb(255, 170, 110) },
	{ low = rgb(255, 178, 84), mid = rgb(255, 116, 108), high = rgb(222, 82, 166), firefly = rgb(255, 214, 90), sun = Vector3.new(-22, 16.5, 66) },
	{ low = rgb(255, 184, 96), mid = rgb(255, 120, 128), high = rgb(222, 88, 178), firefly = rgb(220, 180, 255), sun = Vector3.new(-21, 17, 66) },
	{ low = rgb(255, 208, 116), mid = rgb(250, 132, 110), high = rgb(208, 84, 158), firefly = rgb(170, 255, 200) },
	{ low = rgb(255, 172, 62), mid = rgb(255, 104, 86), high = rgb(212, 66, 140), firefly = rgb(255, 140, 50), sun = Vector3.new(-22, 16, 72) },
}
-- The night side, horizon to top, and the full night once everything is frozen.
local NIGHT = { rgb(128, 88, 196), rgb(84, 66, 182), rgb(50, 46, 148), rgb(36, 32, 116) }
local FROZEN = { rgb(92, 122, 196), rgb(56, 80, 168), rgb(32, 46, 128), rgb(18, 24, 88) }
local PURPLE = rgb(124, 58, 168) -- the warm sky far above
local ZENITH = rgb(48, 34, 120)
local MINT, TEAL = rgb(70, 255, 170), rgb(40, 200, 190)

Lighting:ClearAllChildren()
Lighting.GlobalShadows = false
-- Pairs are { warm, frozen }.
local LIGHT = {
	clock = { 15.7, 15.2 }, bright = { 2.5, 1.7 }, density = { 0.03, 0.1 }, saturation = { 0.12, 0.05 },
	air = { rgb(196, 160, 214), rgb(120, 150, 215) }, decay = { rgb(150, 110, 190), rgb(40, 50, 120) },
	ambient = { rgb(158, 146, 172), rgb(118, 136, 190) }, tint = { rgb(255, 250, 246), rgb(222, 236, 255) },
}
local atmosphere = new("Atmosphere", Lighting, { Density = 0.03, Haze = 0, Glare = 0 })
local grade = new("ColorCorrectionEffect", Lighting, {})
new("BloomEffect", Lighting, { Intensity = 0.4, Size = 24, Threshold = 1.4 })
new("Sky", Lighting, { StarCount = 5000, CelestialBodiesShown = false })
local clouds = Workspace:WaitForChild("Terrain"):FindFirstChildOfClass("Clouds")
if clouds then clouds:Destroy() end

local folder = new("Folder", Workspace, { Name = "SkyFx" })
local rng = Random.new(21)

-- A direction on the sky: degrees right of straight ahead (-Z), degrees above the horizon.
local function toward(azimuth: number, up: number, distance: number): Vector3
	local a, e = math.rad(azimuth), math.rad(up)
	return Vector3.new(math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)) * distance
end
-- 0 on the sunset side, 1 on the night side.
local function nightAt(azimuth: number): number
	local n = math.clamp((math.sin(math.rad(azimuth)) + 0.46) / 0.96, 0, 1)
	return n * n * (3 - 2 * n)
end

-- Dome -------------------------------------------------------------------------------------
local root = Build.part(folder, Vector3.new(1, 1, 1), CFrame.new(0, 0, 0), Color3.new(1, 1, 1))
root.Transparency = 1
local FAR, FLOOR, WAIST = 950, -40, 520
type Column = { lower: Beam, upper: Beam, night: number }
local dome: { Column } = {}
do
	local top = new("Attachment", root, { Position = Vector3.new(0, 1000, 0) })
	local azimuth = 0
	while azimuth < 359.9 do
		-- Narrow columns where day turns into night, so no stripes show there.
		local bend = math.abs((azimuth + 90) % 180 - 90)
		local step = if bend < 33 then 1.5 else 9
		local middle = azimuth + step / 2
		local width = 2 * FAR * math.tan(math.rad(step / 2)) * 1.15 + 3
		local foot = toward(middle, 0, FAR)
		local low = new("Attachment", root, { Position = foot + Vector3.new(0, FLOOR, 0) })
		local waist = new("Attachment", root, { Position = foot + Vector3.new(0, WAIST, 0) })
		local lap = new("Attachment", root, { Position = foot + Vector3.new(0, WAIST + 8, 0) }) -- no gap at the seam
		local function beam(from: Attachment, to: Attachment, endWidth: number): Beam
			return new("Beam", root, {
				Attachment0 = from, Attachment1 = to, Width0 = width, Width1 = endWidth, FaceCamera = true, Segments = 10,
				LightEmission = 0, LightInfluence = 0, Transparency = NumberSequence.new(0), ZOffset = -20,
			})
		end
		table.insert(dome, { lower = beam(low, lap, width), upper = beam(waist, top, 1), night = nightAt(middle) })
		azimuth += step
	end
end

-- Aurora: soft curtains that wind over the sky and fold back on themselves.
-- A beam can only fade along its length, so every curtain is woven from many faint upright rays.
-- Each ray is about RAY degrees and an exact number of steps wide: where one ends another begins, so no stripes show, and
-- the light builds up by itself where the curtain folds.
type Ray = { beam: Beam, low: Attachment, high: Attachment, azimuth: number, up: number, tall: number, glow: number, phase: number }
type Ribbon = { rays: { Ray }, early: boolean, shown: number, phase: number }
local ribbons: { Ribbon } = {}
-- Travels with the camera: the rays only join up neatly when seen from their centre.
local auroraRoot = Build.part(folder, Vector3.new(1, 1, 1), CFrame.new(0, 0, 0), Color3.new(1, 1, 1))
auroraRoot.Transparency = 1
local AURORA_FAR, RAY = 820, 11
local AURORA = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb(120, 255, 190)), ColorSequenceKeypoint.new(0.25, MINT),
	ColorSequenceKeypoint.new(0.6, TEAL), ColorSequenceKeypoint.new(1, rgb(60, 110, 220)),
})
-- path: turning points { degrees right, degrees up } of the lower edge; early ones hang on the
-- night side from the start, the others arrive with the frost.
local function ribbon(path: { { number } }, step: number, tall: number, glow: number, phase: number, early: boolean)
	if PHONE then step *= 2.2 end
	local weave = math.max(4, math.round(RAY / step)) -- rays on top of each other; together they give the full glow
	glow /= weave
	local length = 0
	for k = 2, #path do length += math.abs(path[k][1] - path[k - 1][1]) end
	local list: { Ray } = {}
	local walked = 0
	for k = 2, #path do
		local from, to = path[k - 1], path[k]
		local span = math.abs(to[1] - from[1])
		local count = math.round(span / step)
		for i = 0, count - 1 do
			local v = i / count
			-- Steeper towards the turning points, which rounds the folds.
			local ease = 0.5 * v + 0.5 * (0.5 + math.asin(2 * v - 1) / math.pi)
			local azimuth, up = from[1] + (to[1] - from[1]) * v, from[2] + (to[2] - from[2]) * ease
			local u = (walked + span * v) / length
			local ends = math.sin(math.pi * u) -- nothing at both ends
			local fold = math.min(1, (math.min(i, count - i) + 0.6) / weave * 1.3) -- soft where it turns around
			local width = 2 * AURORA_FAR * math.cos(math.rad(up)) * math.tan(math.rad(span / count * weave / 2))
			local low, high = new("Attachment", auroraRoot, { Position = Vector3.zero }), new("Attachment", auroraRoot, { Position = Vector3.zero })
			table.insert(list, {
				beam = new("Beam", auroraRoot, {
					Attachment0 = low, Attachment1 = high, Width0 = width, Width1 = width, FaceCamera = true, Segments = 16,
					LightEmission = 1, LightInfluence = 0, Enabled = false, Color = AURORA,
				}),
				low = low, high = high, azimuth = azimuth, up = up,
				tall = tall * (0.55 + 0.45 * ends) * (1 + 0.22 * math.sin(u * 19 + phase)),
				glow = glow * ends * fold * (0.8 + 0.2 * math.sin(u * 27 + phase * 2)), phase = u * 9 + phase,
			})
		end
		walked += span
	end
	table.insert(ribbons, { rays = list, early = early, shown = -1, phase = phase })
end
ribbon({ { 8, 13 }, { 42, 18 }, { 23, 26 }, { 80, 38 } }, 0.7, 200, 1.45, 0.4, true)
ribbon({ { -2, 27 }, { 22, 31 }, { 6, 38 }, { 50, 50 } }, 0.7, 220, 1.05, 2.7, true)
ribbon({ { 34, 9 }, { 100, 20 } }, 1.4, 180, 0.35, 4.1, true)
ribbon({ { -82, 18 }, { -38, 25 }, { -56, 32 }, { 6, 40 } }, 1.2, 220, 1.2, 1.2, false)
ribbon({ { 105, 19 }, { 170, 26 }, { 150, 33 }, { 255, 23 } }, 2.4, 230, 0.9, 3.3, false)

-- Flat clouds, sun and stars -------------------------------------------------------------------
type Painted = { part: BasePart, warm: number, night: number, home: CFrame? }
local cloudParts: { Painted } = {}
local function cloud(azimuth: number, up: number, width: number, seed: number)
	local at = toward(azimuth, up, 890)
	local cf = CFrame.lookAt(at, Vector3.new(0, at.Y, 0)) -- its right is our left
	local function tri(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number, z: number, tone: number)
		local function p(x: number, y: number): Vector3 return cf * Vector3.new(-x * width, y * width, -z) end
		for _, part in Build.triangle(folder, p(x1, y1), p(x2, y2), p(x3, y3), Color3.new(1, 1, 1), Enum.Material.Neon, 1) do
			table.insert(cloudParts, { part = part, warm = tone, night = nightAt(azimuth) })
		end
	end
	local a, b = (seed % 3) * 0.05, (seed % 4) * 0.03
	tri(-0.5, 0, 0.16, 0, -0.2 + a, 0.15 + b, 0, 0.75)
	tri(-0.26, 0, 0.5, 0, 0.1 + a, 0.12 + b * 0.6, 3, 1)
	tri(-0.44, 0.012, 0.36, 0.012, 0.02 + a, -0.05, 6, 0.35)
end
for i, c in {
	{ -46, 27, 330 }, { -27, 32, 210 }, { -36, 17, 300 }, { -17, 21, 170 }, { -52, 13, 190 }, { -30, 9, 210 }, { -8, 15, 130 }, { 36, 10, 170 }, { 50, 16, 150 },
	{ -95, 20, 320 }, { 165, 18, 260 },
} do
	cloud(c[1], c[2], c[3], i)
end

local sunParts: { BasePart } = {}
local sunHomes: { CFrame } = {}
for i = 1, 4 do -- four turned squares make a faceted disc
	sunParts[i] = Build.part(folder, Vector3.new(1, 1, 1), CFrame.new(0, -400, 0), rgb(255, 238, 150), Enum.Material.Neon)
	sunHomes[i] = CFrame.new(0, -400, 0)
end
for _ = 1, 10 do
	local at = toward(rng:NextNumber(2, 80), rng:NextNumber(20, 44), 930)
	local size = rng:NextNumber(2, 4)
	Build.part(folder, Vector3.new(size, size, 1), CFrame.lookAt(at, Vector3.zero), rgb(236, 240, 255), Enum.Material.Neon)
end

-- In the air ---------------------------------------------------------------------------------
local snowAnchor = Build.part(folder, Vector3.new(90, 1, 90), CFrame.new(0, 30, 0), Color3.new(1, 1, 1))
snowAnchor.Transparency = 1
local snow = new("ParticleEmitter", snowAnchor, {
	Rate = 0, Lifetime = NumberRange.new(5, 7), Speed = NumberRange.new(4, 7), EmissionDirection = Enum.NormalId.Bottom,
	Size = NumberSequence.new(0.2), SpreadAngle = Vector2.new(15, 15), LightEmission = 0.6,
	Acceleration = Vector3.new(1, 0, 0.5),
})

local flyAnchor = Build.part(folder, Vector3.new(80, 7, 80), CFrame.new(0, 5, 0), Color3.new(1, 1, 1))
flyAnchor.Transparency = 1
local fireflies = new("ParticleEmitter", flyAnchor, {
	Rate = 0, Lifetime = NumberRange.new(3, 5), Speed = NumberRange.new(0.4, 1.4), SpreadAngle = Vector2.new(180, 180),
	Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	Size = NumberSequence.new(0.45), LightEmission = 1, LightInfluence = 0,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.1), NumberSequenceKeypoint.new(0.5, 0.7),
		NumberSequenceKeypoint.new(0.75, 0.1), NumberSequenceKeypoint.new(1, 1),
	}),
})

-- Petals are a few real parts that wrap around the camera while they fall.
local PETALS, REACH, DROP = 14, 34, 20
local petals: { BasePart } = {}
local petalSeeds: { Vector3 } = {}
local petalFrames: { CFrame } = {}
for i = 1, PETALS do
	petals[i] = Build.part(folder, Vector3.new(0.3, 0.05, 0.22), CFrame.new(0, -60, 0), Color3.new(1, 1, 1))
	petalSeeds[i] = Vector3.new(rng:NextNumber(0, REACH * 2), rng:NextNumber(0, DROP), rng:NextNumber(0, REACH * 2))
	petalFrames[i] = CFrame.new(0, -60, 0)
end

local function movePetals(clock: number, camera: Vector3, t: number)
	local shownCount = math.ceil(PETALS * math.clamp(1.15 - t * 1.3, 0, 1))
	for i = 1, PETALS do
		if i <= shownCount then
			local seed = petalSeeds[i]
			local x = (seed.X + clock * 2.4 + math.sin(clock + i) * 1.5 - camera.X) % (REACH * 2) - REACH
			local z = (seed.Z + clock * 1.1 + math.cos(clock * 0.8 + i) * 1.5 - camera.Z) % (REACH * 2) - REACH
			local y = (seed.Y - clock * (1.1 + i % 5 * 0.15)) % DROP
			petalFrames[i] = CFrame.new(camera.X + x, y, camera.Z + z) * CFrame.Angles(clock * 1.3 + i, i, math.sin(clock * 1.7 + i))
		else
			petalFrames[i] = CFrame.new(0, -60, 0)
		end
	end
	Workspace:BulkMoveTo(petals, petalFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

local shown = 0
local target = 0
local goal = Config.Biomes[1].goal
local mood = MOODS[1]
local listeners: { (number, number, number) -> () } = {}

function Sky.setProgress(p: number)
	target = math.clamp(p / goal, 0, 1) -- full night exactly when the meadow is won
end

-- Runs every frame with the smoothed progress: callback(progress, dt, clock).
function Sky.listen(callback: (number, number, number) -> ())
	table.insert(listeners, callback)
end

-- Painting ------------------------------------------------------------------------------------
local function key(at: number, color: Color3): ColorSequenceKeypoint
	return ColorSequenceKeypoint.new(at, color)
end

local paintedAt = -1
local function paintSky(t: number)
	if math.abs(t - paintedAt) < 0.015 and not (t ~= paintedAt and (t == 0 or t > 0.998)) then return end
	paintedAt = t
	-- Night first takes the right, then rolls over to the left.
	local function mix(warm: Color3, level: number, night: number): Color3
		return warm:Lerp(NIGHT[level], night):Lerp(FROZEN[level], math.clamp(t * 1.8 - (1 - night) * 0.8, 0, 1))
	end
	for _, c in dome do
		local n = c.night
		local waist = mix(PURPLE:Lerp(mood.high, 0.35), 4, n)
		c.lower.Color = ColorSequence.new({
			key(0, mix(mood.low, 1, n)), key(0.1, mix(mood.low, 1, n)), key(0.4, mix(mood.mid, 2, n)),
			key(0.74, mix(mood.high, 3, n)), key(1, waist),
		})
		c.upper.Color = ColorSequence.new(waist, ZENITH:Lerp(FROZEN[4], t))
	end
	for _, c in cloudParts do
		local warm = rgb(238, 104, 146):Lerp(rgb(255, 168, 116), c.warm)
		local cool = rgb(82, 66, 170):Lerp(rgb(140, 98, 206), c.warm)
		c.part.Color = warm:Lerp(cool, c.night):Lerp(rgb(70, 86, 160):Lerp(rgb(126, 150, 212), c.warm), t)
	end
	for i, p in sunParts do -- the sun goes down
		p.CFrame = sunHomes[i] - Vector3.new(0, 260 * t, 0)
	end
end

local function paintAurora(clock: number, t: number)
	for _, r in ribbons do
		local strength = if r.early then 0.75 + 0.25 * t else math.clamp((t - 0.4) / 0.55, 0, 1)
		local visible = strength > 0.01
		local changed = math.abs(strength - r.shown) > 0.02
		if changed then r.shown = strength end
		local swing = 2.2 * math.sin(clock * 0.06 + r.phase) -- the whole curtain drifts sideways
		for _, ray in r.rays do
			if changed then
				local light = ray.glow * strength
				ray.beam.Enabled = visible
				-- Keys sit on the beam's own segments (sixteenths), so the fades come out as drawn here.
				ray.beam.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1 / 16, 1 - 0.25 * light),
					NumberSequenceKeypoint.new(2 / 16, 1 - 0.7 * light), NumberSequenceKeypoint.new(3 / 16, 1 - light),
					NumberSequenceKeypoint.new(4 / 16, 1 - 0.92 * light), NumberSequenceKeypoint.new(7 / 16, 1 - 0.48 * light),
					NumberSequenceKeypoint.new(11 / 16, 1 - 0.14 * light), NumberSequenceKeypoint.new(1, 1),
				})
			end
			if visible then
				local at = toward(ray.azimuth + swing, ray.up, AURORA_FAR) + Vector3.new(0, math.sin(clock * 0.22 + ray.phase) * 8, 0)
				ray.low.Position = at
				ray.high.Position = at + Vector3.new(0, ray.tall * (1 + 0.1 * math.sin(clock * 0.31 + ray.phase * 1.7)), 0)
			end
		end
	end
end

function Sky.setBiome(index: number)
	mood = MOODS[index] or MOODS[1]
	local biome = Config.Biomes[index] or Config.Biomes[1]
	goal = biome.goal
	for i, p in petals do
		p.Color = biome.head:Lerp(biome.accent, if i % 4 == 0 then 0.6 else 0.1)
	end
	local sun = mood.sun
	for i, p in sunParts do
		if sun then
			local at = toward(sun.X, sun.Y, 940)
			p.Size = Vector3.new(sun.Z * 1.45, sun.Z * 1.45, 1)
			sunHomes[i] = CFrame.lookAt(at, Vector3.new(0, at.Y, 0)) * CFrame.Angles(0, 0, i * math.pi / 8)
		else
			sunHomes[i] = CFrame.new(0, -400, 0)
		end
	end
	paintedAt = -1
	paintSky(shown)
end
Sky.setBiome(1)

local function pick(pair: { any }, t: number): any
	return if type(pair[1]) == "number" then pair[1] + (pair[2] - pair[1]) * t else pair[1]:Lerp(pair[2], t)
end

local accumulator = 1
function Sky.update(dt: number, clock: number, camera: Vector3)
	shown += (target - shown) * math.min(1, dt * 1.5)
	if math.abs(target - shown) < 0.0005 then shown = target end
	local t = shown
	for _, callback in listeners do callback(t, dt, clock) end
	movePetals(clock, camera, t)
	auroraRoot.CFrame = CFrame.new(camera)
	snowAnchor.CFrame = CFrame.new(camera.X, camera.Y + 24, camera.Z)
	flyAnchor.CFrame = CFrame.new(camera.X, 5, camera.Z)
	accumulator += dt
	if accumulator < 0.1 then return end
	accumulator = 0

	Lighting.ClockTime = pick(LIGHT.clock, t)
	Lighting.Brightness = pick(LIGHT.bright, t)
	local ambient: Color3 = pick(LIGHT.ambient, t)
	Lighting.OutdoorAmbient = ambient
	Lighting.Ambient = ambient:Lerp(Color3.new(0, 0, 0), 0.15)
	atmosphere.Density = pick(LIGHT.density, t)
	atmosphere.Color = pick(LIGHT.air, t)
	atmosphere.Decay = pick(LIGHT.decay, t)
	grade.TintColor = pick(LIGHT.tint, t)
	grade.Saturation = pick(LIGHT.saturation, t)
	grade.Contrast = 0.05 + t * 0.04
	snow.Rate = t * t * 130
	-- Fireflies wake with the dusk and are gone once everything is frozen.
	fireflies.Rate = 40 * math.clamp(0.2 + t * 2, 0, 1) * math.clamp((0.95 - t) * 3, 0, 1)
	fireflies.Color = ColorSequence.new(mood.firefly:Lerp(Color3.fromRGB(170, 225, 255), t * t))
	paintSky(t)
	paintAurora(clock, t)
end

return Sky
