--!nonstrict
-- Frostfall client UI and controls. Plants, sky, sound and effects live in src/world.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local modules = script.Parent
local Theme = require(modules:WaitForChild("Theme"))
local FirstPerson = require(modules:WaitForChild("FirstPerson"))
local Hud = require(modules:WaitForChild("Hud"))
local TreeScreen = require(modules:WaitForChild("TreeScreen"))
local Aim = require(modules:WaitForChild("Aim"))
local Abilities = require(modules:WaitForChild("Abilities"))
local Banners = require(modules:WaitForChild("Banners"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local function remote(name)
	return remotes:WaitForChild(name)
end

local levels = {}
local gotSnapshot = false
local biomeShown = nil
local hinted = false

local view = FirstPerson.new(playerGui)
local function onOverlay()
	view.setCrosshair(not Theme.overlayOpen())
end

local hud = Hud.new(playerGui)
local tree = TreeScreen.new(playerGui, hud.root, function(nodeId)
	remote("Buy"):FireServer(nodeId)
end, onOverlay)
local aim = Aim.new(playerGui, function(point)
	remote("Click"):FireServer(point)
end)
local abilities = Abilities.new(playerGui, function()
	remote("Nova"):FireServer()
end)

-- Ask for a Snapshot until one arrives. Also used after a restart to resync.
local requestToken = 0
local function requestSnapshot()
	requestToken += 1
	local mine = requestToken
	gotSnapshot = false
	task.spawn(function()
		while not gotSnapshot and requestToken == mine do
			remote("Ready"):FireServer()
			task.wait(1)
		end
	end)
end

local banners = Banners.new(playerGui, function()
	remote("Restart"):FireServer()
end, onOverlay)

local function showFinish(seconds)
	tree.setBlocked(true)
	banners.showFinish(seconds)
end

local function hideFinish()
	tree.setBlocked(false)
	return banners.hideFinish()
end

local function setBiome(index)
	hud.setBiome(index)
	if biomeShown ~= index then
		biomeShown = index
		banners.showBiome(index)
	end
end

remote("Snapshot").OnClientEvent:Connect(function(data)
	gotSnapshot = true
	levels = data.levels or {}
	setBiome(data.biome)
	hud.setPercent(data.percent)
	hud.setFlakes(data.flakes, true)
	tree.setFlakes(data.flakes)
	tree.setLevels(levels, true)
	aim.setLevels(levels)
	abilities.setLevels(levels, true)
	if data.finished then
		showFinish(nil)
		return
	end
	hideFinish()
	if not hinted then
		hinted = true
		banners.showHint()
	end
end)

remote("Stats").OnClientEvent:Connect(function(flakes, percent)
	hud.setFlakes(flakes, false)
	tree.setFlakes(flakes)
	hud.setPercent(percent)
end)

remote("ClickFx").OnClientEvent:Connect(function(_, _, cooldown)
	aim.confirm(cooldown)
end)

remote("Levels").OnClientEvent:Connect(function(new)
	levels = new
	tree.setLevels(levels, false)
	aim.setLevels(levels)
	abilities.setLevels(levels, false)
end)

remote("Biome").OnClientEvent:Connect(function(index)
	local restarted = hideFinish()
	biomeShown = nil
	setBiome(index)
	hud.setPercent(0)
	if restarted or index == 1 then
		tree.setOpen(false)
		requestSnapshot()
	end
end)

remote("NovaFx").OnClientEvent:Connect(function(_, _, cooldown)
	abilities.startCooldown(cooldown)
end)

remote("Finished").OnClientEvent:Connect(function(seconds)
	showFinish(seconds)
end)

requestSnapshot()
