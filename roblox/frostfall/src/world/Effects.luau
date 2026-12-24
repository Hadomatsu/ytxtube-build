--!strict
-- Sparkles on freezing plants, the Cold Snap ring, music and sounds.
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Build = require(script.Parent.Build)
local Ids = require(script.Parent.AssetIds)

local Effects = {}
local folder = Instance.new("Folder")
folder.Name = "Effects"
folder.Parent = Workspace

local pool: { { part: Part, emitter: ParticleEmitter } } = {}
for i = 1, 16 do
	local part = Build.part(folder, Vector3.new(1, 1, 1), CFrame.new(0, -50, 0), Color3.new(1, 1, 1))
	part.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Lifetime = NumberRange.new(0.4, 0.9)
	e.Speed = NumberRange.new(3, 7)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new(0.3, 0)
	e.Color = ColorSequence.new(Color3.fromRGB(200, 235, 255))
	e.LightEmission = 1
	e.Parent = part
	pool[i] = { part = part, emitter = e }
end

local function sound(id: string, fallback: string, volume: number, looped: boolean): Sound
	local s = Instance.new("Sound")
	s.SoundId = if id ~= "" then id else fallback
	s.Volume, s.Looped = volume, looped
	s.Parent = SoundService
	return s
end

local music = sound(Ids.music, "", 0.35, true)
local freeze = sound(Ids.freeze, "rbxasset://sounds/electronicpingshort.wav", 0.12, false)
local nova = sound(Ids.nova, "rbxasset://sounds/swoosh.wav", 0.5, false)
if Ids.music ~= "" then music:Play() end

local nextPool = 0
local lastChime = 0
local step = 0
local SCALE = { 1, 1.122, 1.26, 1.498, 1.682 } -- pentatonic

function Effects.sparkle(position: Vector3)
	nextPool = nextPool % #pool + 1
	local p = pool[nextPool]
	p.part.CFrame = CFrame.new(position)
	p.emitter:Emit(8)
	if os.clock() - lastChime > 0.09 then
		lastChime = os.clock()
		step = step % (#SCALE * 2) + 1
		freeze.PlaybackSpeed = SCALE[(step - 1) % #SCALE + 1] * (if step > #SCALE then 2 else 1)
		SoundService:PlayLocalSound(freeze)
	end
end

function Effects.nova(position: Vector3, radius: number)
	SoundService:PlayLocalSound(nova)
	local ring = Build.part(folder, Vector3.new(0.6, 2, 2), CFrame.new(position.X, 1.5, position.Z) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(170, 225, 255), Enum.Material.Neon, "cylinder")
	ring.Transparency = 0.4
	local t = TweenService:Create(ring, TweenInfo.new(0.55, Enum.EasingStyle.Quad), { Size = Vector3.new(0.6, radius * 2, radius * 2), Transparency = 1 })
	t.Completed:Connect(function() ring:Destroy() end)
	t:Play()
end

return Effects
