--!nonstrict
-- Slots for owned upgrades, plus Cold Snap input (Q, gamepad X / R1, touch button) and cooldown.
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Abilities = {}

local SLOT = 62

function Abilities.new(playerGui, fireNova)
	local screen = Theme.screen("FrostAbilities", 2, false, playerGui)
	local touch = Theme.isTouch()

	-- On touch the bottom right belongs to the jump button, so the slots sit at the top.
	local row = Theme.frame({
		AnchorPoint = if touch then Vector2.new(0.5, 0) else Vector2.new(1, 1),
		Position = if touch then UDim2.new(0.58, 0, 0, 8) else UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromOffset(#Config.Nodes * (SLOT + 8), SLOT + 8),
		Parent = screen,
	})
	Theme.autoScale(row)
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = if touch then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
		Parent = row,
	})

	local levels = {}
	local readyAt, cooldown = 0, Config.NOVA_COOLDOWN
	local sentAt = -math.huge
	local shades = {} -- cooldown overlays: {frame, label}

	local function tryNova()
		if (levels.nova or 0) <= 0 or Theme.overlayOpen() then
			return
		end
		local now = os.clock()
		if now < readyAt or now - sentAt < 0.4 then
			return
		end
		sentAt = now
		fireNova()
	end

	local function addShade(parent, radius)
		local shade = Theme.frame({
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = Color3.fromRGB(4, 8, 16),
			BackgroundTransparency = 0.3,
			ZIndex = 3,
			Parent = parent,
		})
		Theme.corner(radius, shade)
		local seconds = Theme.label({
			Size = UDim2.fromScale(1, 1),
			Text = "",
			TextSize = 24,
			Font = Theme.titleFont,
			TextStrokeTransparency = 0.3,
			ZIndex = 4,
			Parent = parent,
		})
		table.insert(shades, { shade, seconds })
	end

	local slots = {}
	for order, node in Config.Nodes do
		local slot = Theme.panel({
			Name = node.id,
			Size = UDim2.fromOffset(SLOT, SLOT),
			LayoutOrder = if node.id == "nova" then 100 else order,
			Visible = false,
		}, 14)
		slot.Parent = row
		Theme.label({ Size = UDim2.fromScale(1, 1), Text = node.icon, TextSize = 32, Font = Theme.titleFont, Parent = slot })
		local badge = Theme.label({
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -4, 1, -2),
			Size = UDim2.fromOffset(24, 16),
			Text = "1",
			TextSize = 15,
			TextColor3 = Theme.iceBright,
			TextStrokeTransparency = 0.2,
			TextXAlignment = Enum.TextXAlignment.Right,
			Font = Theme.titleFont,
			ZIndex = 5,
			Parent = slot,
		})
		if node.id == "nova" then
			addShade(slot, 14)
			Theme.label({
				Position = UDim2.fromOffset(5, 2),
				Size = UDim2.fromOffset(20, 16),
				Text = "Q",
				TextSize = 14,
				TextColor3 = Theme.ice,
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Theme.titleFont,
				Visible = not touch,
				ZIndex = 5,
				Parent = slot,
			})
		end
		slots[node.id] = { frame = slot, badge = badge, scale = Theme.make("UIScale", { Parent = slot }) }
	end

	local touchButton
	if touch then
		touchButton = Theme.make("TextButton", {
			AnchorPoint = Vector2.new(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			Visible = false,
			Parent = screen,
		})
		Theme.corner(100, touchButton)
		Theme.fill(touchButton, Theme.iceDeep, Theme.slate, 100)
		Theme.label({ Size = UDim2.fromScale(1, 1), Text = "✸", TextSize = 40, Font = Theme.titleFont, Parent = touchButton })
		Theme.stroke(Theme.ice, 3, 0.15, touchButton)
		addShade(touchButton, 100)
		-- Sits just left of Roblox's jump button, which has two sizes.
		Theme.onViewport(function(viewport)
			local small = math.min(viewport.X, viewport.Y) <= 500
			local size = if small then 70 else 104
			touchButton.Size = UDim2.fromOffset(size, size)
			touchButton.Position = if small then UDim2.new(1, -108, 1, -20) else UDim2.new(1, -190, 1, -90)
		end)
		touchButton.Activated:Connect(tryNova)
	end

	ContextActionService:BindAction("FrostNova", function(_, state)
		if state == Enum.UserInputState.Begin then
			if (levels.nova or 0) > 0 then
				tryNova()
				return Enum.ContextActionResult.Sink
			end
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Q, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonR1)

	RunService.RenderStepped:Connect(function()
		local left = math.max(0, readyAt - os.clock())
		for _, pair in shades do
			pair[1].Visible = left > 0
			pair[1].Size = UDim2.fromScale(1, math.clamp(left / math.max(cooldown, 0.1), 0, 1))
			pair[2].Text = if left > 0 then tostring(math.ceil(left)) else ""
		end
	end)

	local api = {}

	function api.setLevels(new, instant)
		for id, slot in slots do
			local level = new[id] or 0
			local gained = level > (levels[id] or 0)
			slot.frame.Visible = level > 0
			slot.badge.Text = tostring(level)
			if gained and not instant then
				slot.scale.Scale = 1.6
				Theme.tween(slot.scale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end
		levels = table.clone(new)
		if touchButton then
			touchButton.Visible = (levels.nova or 0) > 0
		end
		if (levels.nova or 0) == 0 then
			readyAt = 0
		end
	end

	function api.startCooldown(seconds)
		if os.clock() - sentAt > 3 then
			return -- someone else's burst
		end
		cooldown = seconds
		readyAt = os.clock() + seconds
	end

	return api
end

return Abilities
