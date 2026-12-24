--!strict
-- Foxes and owls follow server positions smoothly. Uses imported meshes if present.
-- CritterAnim does the walking, flying and so on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Build = require(script.Parent.Build)
local CritterAnim = require(script.Parent.CritterAnim)

local WHITE = Color3.fromRGB(225, 242, 255)
local BLUE = Color3.fromRGB(120, 190, 255)
local DARK = Color3.fromRGB(30, 40, 60)

type Critter = {
	model: Model,
	rig: CritterAnim.Rig,
	motion: CritterAnim.Motion,
	pos: Vector3,
	goal: Vector3,
	yaw: number,
}

local AIRBORNE = 2 -- studs above the ground

local Critters = {}
local folder = Instance.new("Folder")
folder.Name = "Critters"
folder.Parent = Workspace
local foxes: { Critter } = {}
local owls: { Critter } = {}

-- Models face -Z (Roblox forward). name: the part of the animal this shape moves with.
local function piece(m: Model, name: string, size: Vector3, at: Vector3, color: Color3, material: Enum.Material?)
	Build.part(m, size, CFrame.new(at), color, material, "ball").Name = name
end

local function make(kind: CritterAnim.Kind, seed: number, at: Vector3): Critter
	local m: Model
	local imported = ReplicatedStorage:FindFirstChild("Models")
	local mesh = imported and imported:FindFirstChild(kind)
	if mesh then
		m = (mesh :: Model):Clone()
	else
		m = Instance.new("Model")
	end
	if mesh then
		-- Nothing to build.
	elseif kind == "Fox" then
		piece(m, "Body", Vector3.new(1.5, 1.4, 2.8), Vector3.new(0, 1.3, 0), WHITE)
		piece(m, "Head", Vector3.new(1.3, 1.2, 1.3), Vector3.new(0, 2.1, -1.5), WHITE)
		piece(m, "Head", Vector3.new(0.6, 0.5, 0.9), Vector3.new(0, 1.9, -2.2), WHITE)
		piece(m, "Head", Vector3.new(0.2, 0.2, 0.2), Vector3.new(0, 2, -2.65), DARK)
		for _, s in { -1, 1 } do
			piece(m, "Head", Vector3.new(0.35, 0.9, 0.25), Vector3.new(s * 0.4, 2.85, -1.4), BLUE)
			piece(m, "Head", Vector3.new(0.2, 0.2, 0.15), Vector3.new(s * 0.32, 2.3, -2.08), BLUE, Enum.Material.Neon)
			for _, z in { -0.8, 0.8 } do
				local name = "Foot" .. (if z < 0 then "F" else "B") .. (if s < 0 then "L" else "R")
				piece(m, name, Vector3.new(0.35, 1.2, 0.35), Vector3.new(s * 0.45, 0.6, z), BLUE)
			end
		end
		piece(m, "Tail", Vector3.new(1, 1, 2.2), Vector3.new(0, 1.9, 2), WHITE)
		piece(m, "Tail", Vector3.new(0.7, 0.7, 0.9), Vector3.new(0, 2.3, 3.1), BLUE)
	else
		piece(m, "Body", Vector3.new(1.8, 2.3, 1.7), Vector3.zero, WHITE)
		piece(m, "Body", Vector3.new(1.6, 1.4, 1.4), Vector3.new(0, 1.3, -0.2), WHITE)
		for _, s in { -1, 1 } do
			piece(m, "Body", Vector3.new(0.45, 0.45, 0.2), Vector3.new(s * 0.33, 1.4, -0.85), Color3.fromRGB(255, 190, 60), Enum.Material.Neon)
			piece(m, if s < 0 then "WingL" else "WingR", Vector3.new(2.8, 0.25, 1.3), Vector3.new(s * 2, 0.3, 0), BLUE)
			piece(m, if s < 0 then "FootL" else "FootR", Vector3.new(0.3, 0.3, 0.5), Vector3.new(s * 0.4, -1.15, -0.2), DARK)
		end
		piece(m, "Body", Vector3.new(0.3, 0.45, 0.4), Vector3.new(0, 1.15, -0.95), DARK)
	end
	m.Name = kind
	m.Parent = folder
	return {
		model = m,
		rig = CritterAnim.rig(kind, m, mesh == nil),
		motion = CritterAnim.motion(kind, seed),
		pos = at,
		goal = at,
		yaw = 0,
	}
end

local function sync(list: { Critter }, positions: { Vector3 }, kind: CritterAnim.Kind)
	for i, p in positions do
		if not list[i] then list[i] = make(kind, i + (if kind == "Owl" then 0.5 else 0), p) end
		list[i].goal = p
	end
	while #list > #positions do
		(table.remove(list) :: Critter).model:Destroy()
	end
end

function Critters.set(data: { foxes: { Vector3 }, owls: { Vector3 } })
	sync(foxes, data.foxes, "Fox")
	sync(owls, data.owls, "Owl")
end

function Critters.update(dt: number, _clock: number)
	if dt <= 0 then return end
	for _, list in { foxes, owls } do
		for _, c in list do
			local from = c.pos
			c.pos = from:Lerp(c.goal, math.min(1, dt * 10))
			local way = (c.pos - from) * Vector3.new(1, 0, 1)
			local speed = way.Magnitude / dt
			local turn = 0
			if speed > 0.5 then
				-- The short way round to the direction of travel.
				local left = (math.atan2(-way.X, -way.Z) - c.yaw + math.pi) % (2 * math.pi) - math.pi
				local step = left * math.min(1, dt * 7)
				c.yaw += step
				turn = step / dt
			end
			CritterAnim.step(c.motion, dt, speed, turn, c.pos.Y > AIRBORNE)
			CritterAnim.apply(c.rig, c.motion, CFrame.new(c.pos) * CFrame.Angles(0, c.yaw, 0))
		end
	end
end

return Critters
