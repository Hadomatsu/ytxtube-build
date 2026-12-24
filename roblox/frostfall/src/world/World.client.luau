--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Plants = require(script.Parent.Plants)
local Sky = require(script.Parent.Sky)
local Scenery = require(script.Parent.Scenery)
local Critters = require(script.Parent.Critters)
local Effects = require(script.Parent.Effects)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local function event(name: string): RemoteEvent
	return Remotes:WaitForChild(name) :: RemoteEvent
end

local biome = 0
local loading = false
local pending: { number } = {}

local function loadBiome(index: number, frozen: { number }?)
	biome, loading = index, true
	table.clear(pending)
	Scenery.load(index)
	Plants.load(index)
	if frozen then Plants.freeze(frozen, true) end
	Plants.freeze(pending, true)
	loading = false
end

event("Snapshot").OnClientEvent:Connect(function(data)
	Sky.setProgress(data.percent)
	if data.biome ~= biome and not loading then loadBiome(data.biome, data.frozen) end
end)
event("Biome").OnClientEvent:Connect(function(index: number)
	Sky.setProgress(0)
	loadBiome(index)
end)
event("Froze").OnClientEvent:Connect(function(indices: { number })
	if loading then
		table.move(indices, 1, #indices, #pending + 1, pending)
		return
	end
	Plants.freeze(indices)
	for k = 1, #indices, math.max(1, #indices // 6) do
		local at = Plants.positionOf(indices[k])
		if at then Effects.sparkle(at) end
	end
end)
event("Stats").OnClientEvent:Connect(function(data, percent)
	-- Accepts either a table or positional (flakes, percent, nextCost).
	Sky.setProgress(if type(data) == "table" then data.percent else percent)
end)
event("Helpers").OnClientEvent:Connect(Critters.set)
event("NovaFx").OnClientEvent:Connect(function(position: Vector3, radius: number)
	Effects.nova(position, radius)
end)

task.spawn(function()
	while biome == 0 do
		event("Ready"):FireServer()
		task.wait(2)
	end
end)

RunService.RenderStepped:Connect(function(dt)
	local clock = os.clock()
	local camera = (Workspace.CurrentCamera :: Camera).CFrame.Position
	Plants.update(dt, clock, camera)
	Sky.update(dt, clock, camera)
	Critters.update(dt, clock)
end)
