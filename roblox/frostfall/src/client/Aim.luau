--!nonstrict
-- Click to freeze: crosshair aim on the ground, hold to repeat, ground ring and cooldown bar.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Aim = {}

local HOLD_DELAY = 0.3 -- touch: a still finger this long starts repeating

function Aim.new(playerGui, fireClick)
	local player = Players.LocalPlayer
	local levels = {}
	local readyAt, cooldown = 0, Config.CLICK_COOLDOWN
	local mouseHeld, padHeld = false, false
	local touch = nil -- { input, start, position }

	local ring = Theme.make("CylinderHandleAdornment", {
		Adornee = workspace.Terrain,
		Color3 = Theme.ice,
		Transparency = 0.35,
		Height = 0.05,
		AlwaysOnTop = true,
		ZIndex = 1,
		Visible = false,
		Parent = playerGui,
	})

	local screen = Theme.screen("FrostAim", 0, true, playerGui)
	local barBack, barFill = nil, nil
	barBack = Theme.frame({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 12),
		Size = UDim2.fromOffset(36, 5),
		BackgroundColor3 = Theme.slate,
		BackgroundTransparency = 0.3,
		Visible = false,
		Parent = screen,
	})
	Theme.corner(3, barBack)
	barFill = Theme.frame({
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.iceBright,
		BackgroundTransparency = 0,
		Parent = barBack,
	})
	Theme.corner(3, barFill)

	-- Where the crosshair meets the ground, pulled in to CLICK_RANGE. nil when looking up.
	local function aimPoint()
		local camera = workspace.CurrentCamera
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not camera or not root then
			return nil
		end
		local origin, look = camera.CFrame.Position, camera.CFrame.LookVector
		if look.Y > -0.02 then
			return nil
		end
		local hit = origin + look * (-origin.Y / look.Y)
		local from = Vector3.new(root.Position.X, 0, root.Position.Z)
		local offset = Vector3.new(hit.X, 0, hit.Z) - from
		-- the server may measure from the character, which is above the ground
		local reach = Config.CLICK_RANGE - 1
		if offset.Magnitude > reach then
			offset = offset.Unit * reach
		end
		return from + offset
	end

	local function tryClick()
		if Theme.overlayOpen() or os.clock() < readyAt then
			return
		end
		local point = aimPoint()
		if not point then
			return
		end
		readyAt = os.clock() + cooldown + 0.03
		fireClick(point)
	end

	local function release()
		mouseHeld, padHeld, touch = false, false, nil
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if Theme.overlayOpen() then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 and not processed then
			mouseHeld = true
			tryClick()
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			padHeld = true
			tryClick()
		elseif input.UserInputType == Enum.UserInputType.Touch and not processed then
			-- the left side of the screen belongs to the thumbstick
			local camera = workspace.CurrentCamera
			if camera and input.Position.X > camera.ViewportSize.X * 0.4 then
				touch = { input = input, start = os.clock(), position = input.Position }
			end
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if touch and input == touch.input and (input.Position - touch.position).Magnitude > 16 then
			touch = nil -- it is a camera drag
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			mouseHeld = false
		elseif input.KeyCode == Enum.KeyCode.ButtonR2 then
			padHeld = false
		elseif touch and input == touch.input then
			touch = nil
		end
	end)

	UserInputService.WindowFocusReleased:Connect(release)

	UserInputService.TouchTapInWorld:Connect(function(_, processed)
		if not processed then
			tryClick()
		end
	end)

	RunService.RenderStepped:Connect(function()
		if Theme.overlayOpen() then
			release()
			ring.Visible = false
			barBack.Visible = false
			return
		end
		if mouseHeld or padHeld or (touch and os.clock() - touch.start >= HOLD_DELAY) then
			tryClick()
		end
		local point = aimPoint()
		local left = math.max(0, readyAt - os.clock())
		ring.Visible = point ~= nil
		if point then
			local radius = Config.CLICK_RADIUS + (levels.touch or 0) * Config.CLICK_RADIUS_PER_LEVEL
			ring.Radius = radius
			ring.InnerRadius = math.max(0, radius - 0.22)
			ring.CFrame = CFrame.new(point + Vector3.new(0, 0.2, 0)) * CFrame.Angles(math.pi / 2, 0, 0)
			ring.Transparency = if left > 0 then 0.75 else 0.25
		end
		barBack.Visible = left > 0.02
		barFill.Size = UDim2.fromScale(math.clamp(1 - left / math.max(cooldown, 0.05), 0, 1), 1)
	end)

	local api = {}

	function api.setLevels(new)
		levels = new
		cooldown = math.max(0.1, Config.CLICK_COOLDOWN - (levels.quick or 0) * Config.CLICK_COOLDOWN_PER_LEVEL)
	end

	-- The server's own cooldown wins.
	function api.confirm(serverCooldown)
		cooldown = serverCooldown
	end

	return api
end

return Aim
