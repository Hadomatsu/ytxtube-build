--!strict
-- Mood: warm afternoon at 0 percent, clear aurora night at 100 percent. Plus falling snow.
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local Build = require(script.Parent.Build)

local Sky = {}

local function new(class: string, parent: Instance, props: { [string]: any }): any
	local o = Instance.new(class)
	for k, v in props do (o :: any)[k] = v end
	o.Parent = parent
	return o
end

Lighting:ClearAllChildren()
local atmosphere = new("Atmosphere", Lighting, { Density = 0.28, Haze = 1.4, Glare = 0.2 })
local grade = new("ColorCorrectionEffect", Lighting, {})
new("BloomEffect", Lighting, { Intensity = 0.5, Size = 28, Threshold = 1.3 })
new("SunRaysEffect", Lighting, { Intensity = 0.06, Spread = 0.7 })
new("Sky", Lighting, { StarCount = 5000 })

local folder = new("Folder", Workspace, { Name = "SkyFx" })
local aurora: { BasePart } = {}
for band = 1, 3 do
	for i = 0, 27 do
		local a = math.rad(-95 + i * 7) + band * 0.5
		local r = 420 + band * 40
		local pos = Vector3.new(math.sin(a) * r, 150 + band * 28 + math.sin(i * 0.7) * 22, -math.cos(a) * r)
		local p = Build.part(folder, Vector3.new(r * math.rad(7.4), 60, 1), CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)),
			Color3.fromRGB(70, 255, 190):Lerp(Color3.fromRGB(150, 110, 255), (band - 1) / 2), Enum.Material.Neon)
		p.Transparency = 1
		p:SetAttribute("Phase", i * 0.45 + band)
		p:SetAttribute("Y", pos.Y)
		table.insert(aurora, p)
	end
end

local snowAnchor = Build.part(folder, Vector3.new(90, 1, 90), CFrame.new(0, 30, 0), Color3.new(1, 1, 1))
snowAnchor.Transparency = 1
local snow = new("ParticleEmitter", snowAnchor, {
	Rate = 0, Lifetime = NumberRange.new(6, 8), Speed = NumberRange.new(4, 7), EmissionDirection = Enum.NormalId.Bottom,
	Size = NumberSequence.new(0.18), SpreadAngle = Vector2.new(15, 15), LightEmission = 0.6,
	Acceleration = Vector3.new(1, 0, 0.5),
})

local shown = 0
local target = 0
function Sky.setProgress(p: number)
	target = math.clamp(p, 0, 1)
end

local function mix(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, t)
end

local accumulator = 0
function Sky.update(dt: number, clock: number, camera: Vector3)
	shown += (target - shown) * math.min(1, dt * 1.5)
	local t = shown
	snowAnchor.CFrame = CFrame.new(camera.X, camera.Y + 24, camera.Z)
	accumulator += dt
	if accumulator < 0.1 then return end
	accumulator = 0
	Lighting.ClockTime = 15.5 + t * 7
	Lighting.Brightness = 2.6 - t * 0.9
	Lighting.Ambient = mix(Color3.fromRGB(110, 100, 90), Color3.fromRGB(70, 90, 140), t)
	Lighting.OutdoorAmbient = mix(Color3.fromRGB(140, 130, 120), Color3.fromRGB(95, 125, 185), t)
	atmosphere.Color = mix(Color3.fromRGB(255, 214, 170), Color3.fromRGB(120, 165, 220), t)
	atmosphere.Decay = mix(Color3.fromRGB(255, 150, 100), Color3.fromRGB(30, 45, 95), t)
	grade.TintColor = mix(Color3.fromRGB(255, 244, 230), Color3.fromRGB(215, 232, 255), t)
	grade.Saturation = 0.15 - t * 0.1
	grade.Contrast = 0.05 + t * 0.08
	snow.Rate = t * t * 220
	for _, p in aurora do
		local phase = p:GetAttribute("Phase") :: number
		p.Transparency = 1 - math.max(0, t - 0.35) * (0.28 + 0.12 * math.sin(clock * 0.8 + phase))
		local pos = p.Position
		p.CFrame = p.CFrame.Rotation + Vector3.new(pos.X, (p:GetAttribute("Y") :: number) + math.sin(clock * 0.5 + phase) * 9, pos.Z)
	end
end

return Sky
