--!strict
-- Foxes and owls follow server positions smoothly. Uses imported meshes if present.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Build = require(script.Parent.Build)

local WHITE = Color3.fromRGB(225, 242, 255)
local BLUE = Color3.fromRGB(120, 190, 255)
local DARK = Color3.fromRGB(30, 40, 60)

type Critter = { model: Model, pos: Vector3, goal: Vector3, look: Vector3, wings: { BasePart } }

local Critters = {}
local folder = Instance.new("Folder")
folder.Name = "Critters"
folder.Parent = Workspace
local foxes: { Critter } = {}
local owls: { Critter } = {}

-- Models face -Z (Roblox forward).
local function piece(m: Model, size: Vector3, at: Vector3, color: Color3, material: Enum.Material?): BasePart
	return Build.part(m, size, CFrame.new(at), color, material, "ball")
end

local function make(kind: string): Critter
	local m = Instance.new("Model")
	local wings: { BasePart } = {}
	local imported = ReplicatedStorage:FindFirstChild("Models")
	local mesh = imported and imported:FindFirstChild(kind)
	if mesh then
		m:Destroy()
		m = (mesh :: Model):Clone()
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then d.Anchored, d.CanCollide = true, false end
		end
	elseif kind == "Fox" then
		m.PrimaryPart = piece(m, Vector3.new(1.5, 1.4, 2.8), Vector3.new(0, 1.3, 0), WHITE) :: BasePart
		piece(m, Vector3.new(1.3, 1.2, 1.3), Vector3.new(0, 2.1, -1.5), WHITE)
		piece(m, Vector3.new(0.6, 0.5, 0.9), Vector3.new(0, 1.9, -2.2), WHITE)
		piece(m, Vector3.new(0.2, 0.2, 0.2), Vector3.new(0, 2, -2.65), DARK)
		for _, s in { -1, 1 } do
			piece(m, Vector3.new(0.35, 0.9, 0.25), Vector3.new(s * 0.4, 2.85, -1.4), BLUE)
			piece(m, Vector3.new(0.2, 0.2, 0.15), Vector3.new(s * 0.32, 2.3, -2.08), BLUE, Enum.Material.Neon)
			for _, z in { -0.8, 0.8 } do
				piece(m, Vector3.new(0.35, 1.2, 0.35), Vector3.new(s * 0.45, 0.6, z), BLUE)
			end
		end
		piece(m, Vector3.new(1, 1, 2.2), Vector3.new(0, 1.9, 2), WHITE)
		piece(m, Vector3.new(0.7, 0.7, 0.9), Vector3.new(0, 2.3, 3.1), BLUE)
	else
		m.PrimaryPart = piece(m, Vector3.new(1.8, 2.3, 1.7), Vector3.zero, WHITE) :: BasePart
		piece(m, Vector3.new(1.6, 1.4, 1.4), Vector3.new(0, 1.3, -0.2), WHITE)
		for _, s in { -1, 1 } do
			piece(m, Vector3.new(0.45, 0.45, 0.2), Vector3.new(s * 0.33, 1.4, -0.85), Color3.fromRGB(255, 190, 60), Enum.Material.Neon)
			local w = piece(m, Vector3.new(2.8, 0.25, 1.3), Vector3.new(s * 2, 0.3, 0), BLUE)
			w:SetAttribute("Side", s)
			table.insert(wings, w)
		end
		piece(m, Vector3.new(0.3, 0.45, 0.4), Vector3.new(0, 1.15, -0.95), DARK)
	end
	m.Name = kind
	m.Parent = folder
	-- Imported meshes may carry separate wings: remember where they sit so they can flap.
	for _, d in m:GetDescendants() do
		if mesh and d:IsA("BasePart") and (d.Name == "WingL" or d.Name == "WingR") then
			d:SetAttribute("Side", if d.Name == "WingR" then 1 else -1)
			d:SetAttribute("Rest", m:GetPivot():ToObjectSpace(d.CFrame))
			table.insert(wings, d)
		end
	end
	return { model = m, pos = Vector3.zero, goal = Vector3.zero, look = Vector3.new(0, 0, -1), wings = wings }
end

local function sync(list: { Critter }, positions: { Vector3 }, kind: string)
	for i, p in positions do
		if not list[i] then
			list[i] = make(kind)
			list[i].pos = p
		end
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

function Critters.update(dt: number, clock: number)
	for _, list in { foxes, owls } do
		for i, c in list do
			local prev = c.pos
			c.pos = c.pos:Lerp(c.goal, math.min(1, dt * 10))
			local flat = (c.goal - prev) * Vector3.new(1, 0, 1)
			if flat.Magnitude > 0.05 then c.look = c.look:Lerp(flat.Unit, math.min(1, dt * 8)) end
			local bob = if list == foxes then math.abs(math.sin(clock * 9 + i)) * 0.7 else math.sin(clock * 2 + i)
			local at = c.pos + Vector3.new(0, bob, 0)
			local root = CFrame.lookAt(at, at + c.look)
			if c.model.PrimaryPart then
				local old = c.model:GetPivot()
				local pivotPart = c.model.PrimaryPart :: BasePart
				local offset = pivotPart.CFrame:ToObjectSpace(old)
				c.model:PivotTo(root * offset)
			else
				c.model:PivotTo(root)
			end
			for _, w in c.wings do
				local s = w:GetAttribute("Side") :: number
				local flap = CFrame.Angles(0, 0, s * math.sin(clock * 9 + i) * 0.6)
				local rest = w:GetAttribute("Rest")
				if rest then
					-- Turn about the shoulder, half a wing width in from the wing's centre.
					local shoulder = CFrame.new((rest :: CFrame).Position - Vector3.new(s * w.Size.X / 2, -w.Size.Y / 4, 0))
					w.CFrame = root * shoulder * flap * shoulder:Inverse() * (rest :: CFrame)
				else
					w.CFrame = root * CFrame.new(0, 0.3, 0) * flap * CFrame.new(s * 2, 0, 0)
				end
			end
		end
	end
end

return Critters
