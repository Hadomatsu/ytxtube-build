--!strict
-- Renders the field. One plant per cell; freezing is animated, only nearby plants sway.
local Workspace = game:GetService("Workspace")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local Build = require(script.Parent.Build)

local ICE = Color3.fromRGB(175, 225, 255)
local ICE_DEEP = Color3.fromRGB(110, 165, 215)
local SNOW = Color3.fromRGB(232, 242, 255)
local SWAY_RADIUS = 36
local FREEZE_TIME = 0.55

type Plant = {
	base: Vector3, yaw: number, lean: number, phase: number, height: number,
	parts: { BasePart }, offsets: { CFrame }, tile: BasePart, frozen: boolean,
}

local Plants = {}
local plants: { Plant } = {}
local folder = Instance.new("Folder")
folder.Name = "Field"
folder.Parent = Workspace
local animating: { [number]: number } = {} -- index -> progress 0..1
local biome = Config.Biomes[1]

local function pose(plant: Plant, angle: number, list: { BasePart }, cfs: { CFrame })
	local root = CFrame.new(plant.base) * CFrame.Angles(0, plant.yaw, 0) * CFrame.Angles(angle, 0, 0)
	for k, part in plant.parts do
		table.insert(list, part)
		table.insert(cfs, root * plant.offsets[k])
	end
end

local function add(plant: Plant, size: Vector3, offset: CFrame, color: Color3, shape: string?)
	local p = Build.part(folder, size, CFrame.new(plant.base) * offset, color, nil, shape)
	table.insert(plant.parts, p)
	table.insert(plant.offsets, offset)
end

function Plants.load(biomeIndex: number)
	biome = Config.Biomes[biomeIndex] or Config.Biomes[1]
	folder:ClearAllChildren()
	table.clear(plants)
	table.clear(animating)
	local rng = Random.new(1000 + biomeIndex)
	for i = 1, Config.GRID * Config.GRID do
		local jitter = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
		local h = biome.height * rng:NextNumber(0.75, 1.15)
		local tile = Build.part(folder, Vector3.new(Config.CELL, 0.1, Config.CELL),
			CFrame.new(Config.cellPosition(i) + Vector3.new(0, 0.02, 0)), SNOW, Enum.Material.Snow)
		tile.Transparency = 1
		local plant: Plant = {
			base = Config.cellPosition(i) + jitter, yaw = rng:NextNumber(0, math.pi * 2),
			lean = rng:NextNumber(-0.12, 0.12), phase = rng:NextNumber(0, 6), height = h,
			parts = {}, offsets = {}, tile = tile, frozen = false,
		}
		add(plant, Vector3.new(0.16, h, 0.16), CFrame.new(0, h / 2, 0), biome.stem)
		add(plant, Vector3.new(0.9, 0.12, 0.35), CFrame.new(0.35, h * 0.35, 0) * CFrame.Angles(0, 0, 0.6), biome.stem, "ball")
		local tilt = CFrame.new(0, h, 0) * CFrame.Angles(rng:NextNumber(0.15, 0.5), 0, 0)
		add(plant, Vector3.new(1.25, 0.38, 1.25) * (0.7 + biome.height * 0.14), tilt, biome.head, "ball")
		add(plant, Vector3.new(0.5, 0.45, 0.5), tilt * CFrame.new(0, 0.12, 0), biome.accent, "ball")
		pose(plant, plant.lean, {}, {})
		plants[i] = plant
		local list, cfs = {}, {}
		pose(plant, plant.lean, list, cfs)
		Workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		if i % 512 == 0 then task.wait() end
	end
end

local function finish(plant: Plant)
	for k, part in plant.parts do
		part.Color = if k <= 2 then ICE_DEEP elseif k == 3 then ICE else SNOW
		part.Material = if k == 3 then Enum.Material.Glass else Enum.Material.Ice
	end
	plant.tile.Transparency = 0
end

function Plants.freeze(indices: { number }, instant: boolean?)
	for _, i in indices do
		local plant = plants[i]
		if plant and not plant.frozen then
			plant.frozen = true
			if instant then
				finish(plant)
			else
				animating[i] = 0
			end
		end
	end
end

function Plants.positionOf(i: number): Vector3?
	local p = plants[i]
	return if p then p.base + Vector3.new(0, p.height, 0) else nil
end

function Plants.update(dt: number, clock: number, camera: Vector3)
	local list, cfs = {}, {}
	for i, t in animating do
		local plant = plants[i]
		local n = math.min(1, t + dt / FREEZE_TIME)
		for k, part in plant.parts do
			local from = if k <= 2 then biome.stem elseif k == 3 then biome.head else biome.accent
			local to = if k <= 2 then ICE_DEEP elseif k == 3 then ICE else SNOW
			part.Color = from:Lerp(to, n)
		end
		plant.tile.Transparency = 1 - n
		pose(plant, plant.lean + math.sin(n * math.pi * 3) * (1 - n) * 0.25, list, cfs)
		if n >= 1 then
			finish(plant)
			animating[i] = nil
		else
			animating[i] = n
		end
	end
	local cx, cz = Config.indexAt(camera)
	local r = math.ceil(SWAY_RADIUS / Config.CELL)
	for z = math.max(0, cz - r), math.min(Config.GRID - 1, cz + r) do
		for x = math.max(0, cx - r), math.min(Config.GRID - 1, cx + r) do
			local plant = plants[z * Config.GRID + x + 1]
			if plant and not plant.frozen then
				local wind = math.sin(clock * 1.7 + plant.phase + plant.base.X * 0.08) * 0.09
				pose(plant, plant.lean + wind, list, cfs)
			end
		end
	end
	if #list > 0 then
		Workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return Plants
