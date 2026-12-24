--!nonstrict
-- First person lock, a small dot crosshair and a gentle head bob.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

local Theme = require(script.Parent:WaitForChild("Theme"))

local FirstPerson = {}

function FirstPerson.new(playerGui)
	local player = Players.LocalPlayer
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	pcall(function()
		playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
	end)
	for _, kind in { Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu, Enum.CoreGuiType.PlayerList } do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(kind, false)
		end)
	end

	local screen = Theme.screen("FrostCrosshair", 0, true, playerGui)
	local dot = Theme.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(5, 5),
		BackgroundColor3 = Theme.iceBright,
		BackgroundTransparency = 0.15,
		Parent = screen,
	})
	Theme.corner(3, dot)
	Theme.stroke(Theme.slate, 1, 0.4, dot)

	local phase, weight = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		-- The camera scripts hide the cursor in first person; keep it up while a menu is open.
		if Theme.overlayOpen() then
			UserInputService.MouseIconEnabled = true
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		local still = GuiService.ReducedMotionEnabled
		local moving = not still and humanoid.MoveDirection.Magnitude > 0.1 and humanoid.FloorMaterial ~= Enum.Material.Air
		weight += ((if moving then 1 else 0) - weight) * math.min(1, dt * 8)
		phase += dt * humanoid.WalkSpeed * 0.55
		humanoid.CameraOffset = Vector3.new(math.cos(phase * 0.5) * 0.05, math.sin(phase) * 0.09, 0) * weight
	end)

	local api = {}

	function api.setCrosshair(visible)
		screen.Enabled = visible
	end

	return api
end

return FirstPerson
