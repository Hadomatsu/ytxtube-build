--!strict
-- Sparkles on freezing plants, the Cold Snap ring, music and sounds.
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Build = require(script.Parent.Build)
local Ids = require(script.Parent.AssetIds)

local Effects = {}
local folder = Instance.new("Folder")
folder.Name = "Effects"
folder.Parent = Workspace

local PHONE = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local ICE = Color3.fromRGB(190, 230, 255)

local function emitter(parent: Instance, texture: string, life: NumberRange, speed: NumberRange): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = texture
	e.Lifetime, e.Speed = life, speed
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation, e.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-40, 40)
	e.Color = ColorSequence.new(ICE)
	e.Parent = parent
	return e
end

-- Reused spots that puff glitter and cold mist.
local pool: { { part: Part, glitter: ParticleEmitter, mist: ParticleEmitter } } = {}
for i = 1, if PHONE then 12 else 24 do
	local part = Build.part(folder, Vector3.new(1, 1, 1), CFrame.new(0, -50, 0), Color3.new(1, 1, 1))
	part.Transparency = 1
	local glitter = emitter(part, "rbxasset://textures/particles/sparkles_main.dds", NumberRange.new(0.4, 1), NumberRange.new(3, 8))
	glitter.Size = NumberSequence.new(0.35, 0)
	glitter.Acceleration = Vector3.new(0, -5, 0)
	glitter.LightEmission = 1
	local mist = emitter(part, "rbxasset://textures/particles/smoke_main.dds", NumberRange.new(0.7, 1.3), NumberRange.new(0.6, 2))
	mist.Size = NumberSequence.new(1, 4)
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.75), NumberSequenceKeypoint.new(1, 1),
	})
	mist.LightEmission = 0.4
	mist.Drag = 2
	pool[i] = { part = part, glitter = glitter, mist = mist }
end

-- Ice splinters thrown by plants that freeze close by. A fixed set, reused.
type Shard = { part: Part, at: Vector3, speed: Vector3, spin: CFrame, turn: CFrame, live: boolean }
local PARKED = CFrame.new(0, -50, 0)
local shards: { Shard } = {}
local liveShards = 0
for i = 1, if PHONE then 40 else 90 do
	local size = Vector3.new(0.1, 0.3 + i % 4 * 0.1, 0.16 + i % 3 * 0.05)
	local part = Build.part(folder, size, PARKED, ICE:Lerp(Color3.new(1, 1, 1), i % 3 / 3), Enum.Material.Ice)
	part.Shape = Enum.PartType.Wedge
	shards[i] = { part = part, at = Vector3.zero, speed = Vector3.zero, spin = CFrame.identity, turn = CFrame.identity, live = false }
end

type Wave = { at: Vector3, radius: number, age: number, parts: { Part } }
local waves: { Wave } = {}
local WAVE_TIME = 0.65
local WAVE_PARTS = 24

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
local buy = sound(Ids.buy, "rbxasset://sounds/electronicpingshort.wav", 0.4, false)
local complete = sound(Ids.complete, "rbxasset://sounds/electronicpingshort.wav", 0.6, false)
if Ids.music ~= "" then music:Play() end

local nextPool = 0
local nextShard = 0
local burstTokens = 0
local lastChime = 0
local step = 0
local SCALE = { 1, 1.122, 1.26, 1.498, 1.682 } -- pentatonic
local BURSTS_PER_SECOND = if PHONE then 25 else 60

local function puff(position: Vector3, glitter: number, mist: number)
	nextPool = nextPool % #pool + 1
	local p = pool[nextPool]
	p.part.CFrame = CFrame.new(position)
	if glitter > 0 then p.glitter:Emit(glitter) end
	if mist > 0 then p.mist:Emit(mist) end
end

function Effects.buy()
	SoundService:PlayLocalSound(buy)
end

function Effects.complete()
	SoundService:PlayLocalSound(complete)
end

function Effects.sparkle(position: Vector3)
	puff(position, 6, 1)
	if os.clock() - lastChime > 0.09 then
		lastChime = os.clock()
		step = step % (#SCALE * 2) + 1
		freeze.PlaybackSpeed = SCALE[(step - 1) % #SCALE + 1] * (if step > #SCALE then 2 else 1)
		SoundService:PlayLocalSound(freeze)
	end
end

-- A plant snaps to ice: splinters, glitter and mist. Silently skipped when too many ask at once
-- or the plant is too far away for it to be seen.
function Effects.burst(position: Vector3)
	local camera = Workspace.CurrentCamera
	if burstTokens < 1 or not camera then return end
	local distance = (camera.CFrame.Position - position).Magnitude
	if distance > 55 then return end
	burstTokens -= 1
	puff(position, 3, 1)
	if distance > 32 then return end
	for _ = 1, 3 do
		nextShard = nextShard % #shards + 1
		local s = shards[nextShard]
		if not s.live then liveShards += 1 end
		local angle = math.random() * math.pi * 2
		local out = 3 + math.random() * 4
		s.live, s.at = true, position
		s.speed = Vector3.new(math.cos(angle) * out, 5 + math.random() * 5, math.sin(angle) * out)
		s.spin = CFrame.Angles(angle, angle * 2, 0)
		s.turn = CFrame.Angles(0.15 + math.random() * 0.2, 0.1, 0.2)
	end
end

-- Cold Snap: a jagged wall of ice races outward, mist rolls behind it.
function Effects.nova(position: Vector3, radius: number)
	SoundService:PlayLocalSound(nova)
	local wave: Wave = { at = Vector3.new(position.X, 0, position.Z), radius = radius, age = 0, parts = {} }
	for k = 1, WAVE_PARTS do
		local p = Build.part(folder, Vector3.new(0.5, 1, 1), PARKED, ICE, Enum.Material.Neon)
		p.Shape = Enum.PartType.Wedge
		p.Transparency = 0.25
		wave.parts[k] = p
	end
	table.insert(waves, wave)
	puff(wave.at + Vector3.new(0, 2, 0), 30, 4)
	for k = 1, 8 do
		local angle = k / 8 * math.pi * 2
		puff(wave.at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * 0.55 + Vector3.new(0, 1.2, 0), 4, 3)
	end
end

RunService.RenderStepped:Connect(function(dt: number)
	burstTokens = math.min(8, burstTokens + dt * BURSTS_PER_SECOND)
	if liveShards == 0 and #waves == 0 then return end
	local list: { BasePart }, cfs: { CFrame } = {}, {}
	if liveShards > 0 then
		for _, s in shards do
			if s.live then
				s.speed += Vector3.new(0, -26 * dt, 0)
				s.at += s.speed * dt
				s.spin *= s.turn
				if s.at.Y < -0.3 then
					s.live = false
					liveShards -= 1
				end
				table.insert(list, s.part)
				table.insert(cfs, if s.live then CFrame.new(s.at) * s.spin else PARKED)
			end
		end
	end
	for w = #waves, 1, -1 do
		local wave = waves[w]
		wave.age += dt
		local n = wave.age / WAVE_TIME
		if n >= 1 then
			for _, p in wave.parts do p:Destroy() end
			table.remove(waves, w)
		else
			local r = wave.radius * (1 - (1 - n) ^ 2)
			local width = r * math.pi * 2 / WAVE_PARTS * 1.15
			local height = 3.2 * math.sin(math.pi * math.min(1, n * 0.85 + 0.15))
			for k, p in wave.parts do
				local tall = height * (0.7 + k * 7 % 5 * 0.12)
				p.Size = Vector3.new(0.45, tall, width)
				p.Transparency = 0.25 + 0.75 * n * n
				table.insert(list, p)
				table.insert(cfs, CFrame.new(wave.at) * CFrame.Angles(0, k / WAVE_PARTS * math.pi * 2, 0)
					* CFrame.new(r, tall / 2, 0) * CFrame.Angles(0, 0, -0.3))
			end
		end
	end
	if #list > 0 then Workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged) end
end)

return Effects
