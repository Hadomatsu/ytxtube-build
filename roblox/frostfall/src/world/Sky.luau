--!strict
-- Mood. Every meadow has its own warm sky; frost turns it into that meadow's own aurora night.
-- Also owns what drifts through the air: petals, fireflies and snow.
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Build = require(script.Parent.Build)

local Sky = {}

local rgb = Color3.fromRGB
local function new(class: string, parent: Instance, props: { [string]: any }): any
	local o = Instance.new(class)
	for k, v in props do (o :: any)[k] = v end
	o.Parent = parent
	return o
end

-- Number and colour pairs are { warm, frozen }.
type Mood = {
	clock: { number }, bright: { number }, density: { number }, haze: { number }, cover: { number }, saturation: { number },
	air: { Color3 }, decay: { Color3 }, ambient: { Color3 }, tint: { Color3 },
	aurora: { Color3 }, firefly: Color3,
}
local MOODS: { Mood } = {
	{ -- Cloverdown: fresh spring afternoon, green aurora
		clock = { 13.6, 22.6 }, bright = { 2.7, 1.7 }, density = { 0.24, 0.3 }, haze = { 0.8, 1.1 }, cover = { 0.55, 0.25 }, saturation = { 0.16, 0.04 },
		air = { rgb(206, 228, 240), rgb(120, 175, 205) }, decay = { rgb(150, 190, 205), rgb(26, 52, 86) },
		ambient = { rgb(134, 136, 122), rgb(84, 118, 160) }, tint = { rgb(255, 250, 236), rgb(214, 236, 252) },
		aurora = { rgb(70, 255, 170), rgb(70, 160, 255) }, firefly = rgb(255, 236, 140) },
	{ -- Redmere: heavy red sunset, rose aurora
		clock = { 17.1, 23.2 }, bright = { 2.5, 1.6 }, density = { 0.32, 0.32 }, haze = { 2.0, 1.3 }, cover = { 0.66, 0.3 }, saturation = { 0.2, 0.05 },
		air = { rgb(255, 188, 156), rgb(150, 150, 205) }, decay = { rgb(226, 92, 74), rgb(52, 34, 88) },
		ambient = { rgb(146, 118, 112), rgb(98, 104, 160) }, tint = { rgb(255, 236, 224), rgb(230, 230, 255) },
		aurora = { rgb(255, 90, 150), rgb(130, 100, 255) }, firefly = rgb(255, 170, 110) },
	{ -- Goldenreach: honey light, clear gold and green aurora
		clock = { 15.8, 22.9 }, bright = { 3.0, 1.8 }, density = { 0.26, 0.27 }, haze = { 1.6, 0.9 }, cover = { 0.4, 0.18 }, saturation = { 0.18, 0.05 },
		air = { rgb(255, 222, 160), rgb(130, 170, 215) }, decay = { rgb(240, 160, 80), rgb(28, 48, 96) },
		ambient = { rgb(150, 132, 100), rgb(88, 114, 164) }, tint = { rgb(255, 245, 220), rgb(218, 234, 255) },
		aurora = { rgb(200, 255, 110), rgb(50, 220, 200) }, firefly = rgb(255, 214, 90) },
	{ -- Violet Hollow: lilac dusk, violet aurora
		clock = { 17.6, 23.6 }, bright = { 2.3, 1.6 }, density = { 0.35, 0.33 }, haze = { 1.8, 1.4 }, cover = { 0.5, 0.2 }, saturation = { 0.14, 0.08 },
		air = { rgb(226, 196, 240), rgb(140, 140, 220) }, decay = { rgb(178, 120, 200), rgb(40, 30, 100) },
		ambient = { rgb(134, 118, 150), rgb(98, 100, 172) }, tint = { rgb(252, 238, 255), rgb(226, 226, 255) },
		aurora = { rgb(170, 100, 255), rgb(90, 220, 255) }, firefly = rgb(220, 180, 255) },
	{ -- Foxglove Fen: green mist, teal aurora
		clock = { 16.6, 22.4 }, bright = { 2.1, 1.6 }, density = { 0.42, 0.36 }, haze = { 2.6, 1.8 }, cover = { 0.75, 0.32 }, saturation = { 0.1, 0.04 },
		air = { rgb(196, 226, 204), rgb(110, 175, 195) }, decay = { rgb(110, 160, 140), rgb(16, 56, 78) },
		ambient = { rgb(112, 132, 120), rgb(80, 124, 152) }, tint = { rgb(240, 255, 244), rgb(212, 242, 250) },
		aurora = { rgb(40, 255, 220), rgb(255, 120, 210) }, firefly = rgb(170, 255, 200) },
	{ -- Emberbloom: burning evening, ember red turning to ice blue
		clock = { 17.7, 24 }, bright = { 2.6, 1.7 }, density = { 0.38, 0.3 }, haze = { 2.4, 1.2 }, cover = { 0.7, 0.15 }, saturation = { 0.22, 0.06 },
		air = { rgb(255, 164, 110), rgb(126, 162, 226) }, decay = { rgb(206, 62, 36), rgb(20, 34, 92) },
		ambient = { rgb(150, 108, 92), rgb(88, 108, 176) }, tint = { rgb(255, 232, 212), rgb(216, 230, 255) },
		aurora = { rgb(255, 120, 70), rgb(80, 190, 255) }, firefly = rgb(255, 140, 50) },
}

Lighting:ClearAllChildren()
local atmosphere = new("Atmosphere", Lighting, { Density = 0.28, Haze = 1.4, Glare = 0.2 })
local grade = new("ColorCorrectionEffect", Lighting, {})
new("BloomEffect", Lighting, { Intensity = 0.5, Size = 28, Threshold = 1.3 })
new("SunRaysEffect", Lighting, { Intensity = 0.06, Spread = 0.7 })
new("Sky", Lighting, { StarCount = 5000 })
local terrain = Workspace:WaitForChild("Terrain")
local clouds = terrain:FindFirstChildOfClass("Clouds") or new("Clouds", terrain, {})
clouds.Density = 0.5

local folder = new("Folder", Workspace, { Name = "SkyFx" })
local rng = Random.new(21)

-- Aurora: two winding curtains of tall soft light rays (beams, so no parts and no hard edges).
type Ray = { beam: Beam, low: Attachment, high: Attachment, at: Vector3, tall: number, phase: number, blend: number }
local rays: { Ray } = {}
local auroraRoot = Build.part(folder, Vector3.new(1, 1, 1), CFrame.new(0, 0, 0), Color3.new(1, 1, 1))
auroraRoot.Transparency = 1
for band = 0, 1 do
	for i = 0, 17 do
		local a = math.rad(-100 + i * 11.5 + band * 14)
		local r = 470 + band * 90 + math.sin(i * 0.9 + band * 2) * 45
		local at = Vector3.new(math.sin(a) * r, 165 + band * 70 + math.sin(i * 0.6 + band) * 24, -math.cos(a) * r)
		local low = new("Attachment", auroraRoot, { Position = at })
		local high = new("Attachment", auroraRoot, { Position = at + Vector3.new(0, 150, 0) })
		local beam = new("Beam", auroraRoot, {
			Attachment0 = low, Attachment1 = high, Width0 = 120, Width1 = 150, FaceCamera = true, Segments = 8,
			LightEmission = 1, LightInfluence = 0, Enabled = false,
		})
		table.insert(rays, { beam = beam, low = low, high = high, at = at, tall = rng:NextNumber(120, 210), phase = i * 0.55 + band * 2, blend = i / 17 })
	end
end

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
local PETALS, REACH, DROP = 26, 34, 20
local petals: { BasePart } = {}
local petalSeeds: { Vector3 } = {}
local petalFrames: { CFrame } = {}
for i = 1, PETALS do
	petals[i] = Build.part(folder, Vector3.new(0.42, 0.06, 0.28), CFrame.new(0, -60, 0), Color3.new(1, 1, 1), nil, "ball")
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

-- Values glide towards the current mood, so changing meadow never snaps.
local now: { [string]: any } = {}
local function glide(key: string, pair: { any }, t: number, k: number): any
	local goal: any = if type(pair[1]) == "number" then pair[1] + (pair[2] - pair[1]) * t else pair[1]:Lerp(pair[2], t)
	local old = now[key]
	if old == nil then
		now[key] = goal
	elseif type(goal) == "number" then
		now[key] = old + (goal - old) * k
	else
		now[key] = old:Lerp(goal, k)
	end
	return now[key]
end

function Sky.setBiome(index: number)
	mood = MOODS[index] or MOODS[1]
	local biome = Config.Biomes[index] or Config.Biomes[1]
	goal = biome.goal
	for i, p in petals do
		p.Color = biome.head:Lerp(biome.accent, if i % 4 == 0 then 0.6 else 0.1)
	end
	for _, ray in rays do
		local base = mood.aurora[1]:Lerp(mood.aurora[2], ray.blend * 0.45)
		ray.beam.Color = ColorSequence.new(base, mood.aurora[2])
	end
end
Sky.setBiome(1)

local function paintAurora(clock: number, t: number)
	local strength = math.clamp((t - 0.4) / 0.55, 0, 1)
	for _, ray in rays do
		ray.beam.Enabled = strength > 0.01
		if strength > 0.01 then
			local wave = math.sin(clock * 0.35 + ray.phase)
			local alpha = strength * (0.3 + 0.2 * math.sin(clock * 0.7 + ray.phase * 1.7))
			local at = ray.at + Vector3.new(wave * 14, math.sin(clock * 0.25 + ray.phase) * 10, 0)
			ray.low.Position = at
			ray.high.Position = at + Vector3.new(wave * 22, ray.tall + wave * 24, 0)
			ray.beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.14, 1 - alpha),
				NumberSequenceKeypoint.new(0.45, 1 - alpha * 0.55), NumberSequenceKeypoint.new(1, 1),
			})
		end
	end
end

local accumulator = 1
function Sky.update(dt: number, clock: number, camera: Vector3)
	shown += (target - shown) * math.min(1, dt * 1.5)
	local t = shown
	for _, callback in listeners do callback(t, dt, clock) end
	movePetals(clock, camera, t)
	snowAnchor.CFrame = CFrame.new(camera.X, camera.Y + 24, camera.Z)
	flyAnchor.CFrame = CFrame.new(camera.X, 5, camera.Z)
	accumulator += dt
	if accumulator < 0.1 then return end
	local k = math.min(1, accumulator * 1.6)
	accumulator = 0

	Lighting.ClockTime = glide("clock", mood.clock, t, k) % 24
	Lighting.Brightness = glide("bright", mood.bright, t, k)
	local ambient: Color3 = glide("ambient", mood.ambient, t, k)
	Lighting.OutdoorAmbient = ambient
	Lighting.Ambient = ambient:Lerp(Color3.new(0, 0, 0), 0.22)
	atmosphere.Density = glide("density", mood.density, t, k)
	atmosphere.Haze = glide("haze", mood.haze, t, k)
	atmosphere.Color = glide("air", mood.air, t, k)
	atmosphere.Decay = glide("decay", mood.decay, t, k)
	grade.TintColor = glide("tint", mood.tint, t, k)
	grade.Saturation = glide("saturation", mood.saturation, t, k)
	grade.Contrast = 0.05 + t * 0.08
	clouds.Cover = glide("cover", mood.cover, t, k)
	clouds.Color = atmosphere.Color:Lerp(Color3.new(1, 1, 1), 0.6 - t * 0.4)
	snow.Rate = t * t * 130
	-- Fireflies wake with the dusk and are gone once everything is frozen.
	fireflies.Rate = 40 * math.clamp(0.2 + t * 2, 0, 1) * math.clamp((0.95 - t) * 3, 0, 1)
	fireflies.Color = ColorSequence.new(mood.firefly:Lerp(Color3.fromRGB(170, 225, 255), t * t))
	paintAurora(clock, t)
end

return Sky
