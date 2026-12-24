--!nonstrict
-- The upgrade tree. Tab, the on-screen button or gamepad Y. Flakes are spent on nodes.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local TreeScreen = {}

local NODE_W, NODE_H = 148, 100
local COL, ROW = 164, 124
local PANEL_W, PANEL_H = 860, 660
local TOP = 84

local nodeById = {}
for _, node in Config.Nodes do
	nodeById[node.id] = node
end

local function centre(node)
	return Vector2.new(PANEL_W / 2 + node.col * COL, TOP + node.row * ROW + NODE_H / 2)
end

-- onBuy(nodeId) asks the server; onVisibility() tells the caller the screen opened or closed.
function TreeScreen.new(playerGui, hudRoot, onBuy, onVisibility)
	local screen = Theme.screen("FrostTree", 10, true, playerGui)
	screen.Enabled = false
	local backdrop = Theme.backdrop(screen)
	backdrop.Modal = false

	local panel = Theme.panel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(PANEL_W, PANEL_H),
		BackgroundTransparency = 0.06,
		Active = true,
	}, 28)
	panel.Parent = screen
	local panelScale = Theme.make("UIScale", { Parent = panel })
	local fit = 1
	Theme.onViewport(function(viewport)
		fit = math.clamp(math.min((viewport.X - 16) / PANEL_W, (viewport.Y - 16) / PANEL_H), 0.35, 1.25)
		panelScale.Scale = fit
	end)

	Theme.label({ Position = UDim2.fromOffset(24, 16), Size = UDim2.fromOffset(360, 40), Text = "Tree of Winter", TextSize = 34, Font = Theme.titleFont, TextXAlignment = Enum.TextXAlignment.Left, Parent = panel })
	local wallet = Theme.label({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -84, 0, 18), Size = UDim2.fromOffset(300, 36), Text = "❄ 0", TextSize = 28, TextColor3 = Theme.ice, Font = Theme.titleFont, TextXAlignment = Enum.TextXAlignment.Right, Parent = panel })

	local close = Theme.make("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 14),
		Size = UDim2.fromOffset(48, 48),
		BackgroundColor3 = Theme.slateLight,
		BorderSizePixel = 0,
		Text = "X",
		TextSize = 24,
		Font = Theme.titleFont,
		TextColor3 = Theme.text,
		Parent = panel,
	})
	Theme.corner(14, close)
	Theme.stroke(Theme.ice, 1.5, 0.3, close)

	-- footer: details of the hovered or selected node
	local footer = Theme.label({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -12), Size = UDim2.new(1, -48, 0, 56), Text = "", TextSize = 19, TextWrapped = true, Parent = panel })

	-- connectors first, so nodes draw over them
	local lines = {}
	for _, node in Config.Nodes do
		local parent = node.needs and nodeById[node.needs]
		if parent then
			local a, b = centre(parent), centre(node)
			local delta = b - a
			local line = Theme.frame({
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2),
				Size = UDim2.fromOffset(delta.Magnitude, 4),
				Rotation = math.deg(math.atan2(delta.Y, delta.X)),
				BackgroundColor3 = Theme.slateLight,
				BackgroundTransparency = 0,
				Parent = panel,
			})
			Theme.corner(2, line)
			lines[node.id] = line
		end
	end

	local levels, flakes = {}, 0
	local widgets = {}
	local buttonsById = {}
	local focused = nil
	local lastBuy = 0
	local isOpen = false

	local function state(node)
		local level = levels[node.id] or 0
		if level >= node.max then
			return "maxed", level
		end
		if node.needs and (levels[node.needs] or 0) < node.needsLevel then
			return "locked", level
		end
		local price = Config.nodeCost(node, level)
		return if flakes >= price then "affordable" else "poor", level, price
	end

	local function describe(node)
		if not node then
			footer.Text = if Theme.isTouch()
				then "Tap an upgrade to read it, tap again to buy."
				else "Point at an upgrade to read it. Buy with a click."
			return
		end
		local kind, level = state(node)
		local note = `Level {level} of {node.max}`
		if kind == "locked" then
			note = `Needs {nodeById[node.needs].name} level {node.needsLevel}`
		elseif kind == "maxed" then
			note = "Fully grown"
		end
		footer.Text = `{node.name}: {node.text}\n{note}`
	end

	-- floating button in the HUD with a badge counting affordable nodes
	local openButton = Theme.make("TextButton", {
		Position = UDim2.fromOffset(0, 152),
		Size = UDim2.fromOffset(196, 48),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		Selectable = false,
		Parent = hudRoot,
	})
	Theme.fill(openButton, Theme.iceDeep, Theme.slate, 16, 0.05)
	Theme.stroke(Theme.ice, 2, 0.25, openButton)
	Theme.label({ Size = UDim2.fromScale(1, 1), Text = if Theme.isTouch() then "✶ Upgrades" else "✶ Upgrades (Tab)", TextSize = 20, Font = Theme.titleFont, Parent = openButton })
	local badge = Theme.label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.fromOffset(28, 28), Text = "", TextSize = 17, TextColor3 = Theme.slate, Font = Theme.titleFont, Visible = false, ZIndex = 3, Parent = openButton })
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = Theme.iceBright
	Theme.corner(14, badge)

	local function refresh()
		local affordable = 0
		for _, node in Config.Nodes do
			local kind, level, price = state(node)
			local w = widgets[node.id]
			local locked = kind == "locked"
			if kind == "affordable" then
				affordable += 1
			end
			w.fill.BackgroundTransparency = if locked then 0.55 else 0
			w.gradient.Color = if kind == "maxed"
				then ColorSequence.new(Color3.fromRGB(150, 210, 250), Color3.fromRGB(70, 130, 190))
				elseif kind == "affordable" then ColorSequence.new(Color3.fromRGB(70, 136, 200), Color3.fromRGB(28, 62, 104))
				else ColorSequence.new(Theme.slateLight, Theme.slate)
			w.edge.Color = if kind == "affordable" or kind == "maxed" then Theme.iceBright else Theme.ice
			w.edge.Thickness = if kind == "affordable" then 4 else 2
			w.edge.Transparency = if locked then 0.75 elseif kind == "poor" then 0.5 else 0
			w.icon.TextTransparency = if locked then 0.6 else 0
			w.name.TextTransparency = if locked then 0.5 else 0
			w.level.Text = `{level}/{node.max}`
			w.level.TextTransparency = if locked then 0.5 else 0
			w.price.Text = if kind == "maxed" then "MAX" elseif locked then "Locked" else `❄ {Theme.commas(price)}`
			w.price.TextColor3 = if kind == "affordable" or kind == "maxed"
				then Color3.new(1, 1, 1)
				elseif kind == "poor" then Color3.fromRGB(226, 150, 160)
				else Theme.muted
			local line = lines[node.id]
			if line then
				line.BackgroundColor3 = if locked then Theme.slateLight else Theme.ice
			end
		end
		wallet.Text = `❄ {Theme.commas(flakes)}`
		badge.Visible = affordable > 0
		badge.Text = tostring(affordable)
		describe(focused)
	end

	local function buy(node)
		if not isOpen or state(node) ~= "affordable" or os.clock() - lastBuy < 0.25 then
			return
		end
		lastBuy = os.clock()
		onBuy(node.id)
	end

	for _, node in Config.Nodes do
		local c = centre(node)
		local button = Theme.make("TextButton", {
			Name = node.id,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(c.X, c.Y),
			Size = UDim2.fromOffset(NODE_W, NODE_H),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			Parent = panel,
		})
		-- solid backing hides the lines behind a dimmed node
		local backing = Theme.frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.slate, BackgroundTransparency = 0, ZIndex = 0, Parent = button })
		Theme.corner(16, backing)
		local fill = Theme.fill(button, Theme.slateLight, Theme.slate, 16)
		local edge = Theme.stroke(Theme.ice, 2, 0.4, button)
		local scale = Theme.make("UIScale", { Parent = button })
		local function text(y, height, size, value)
			return Theme.label({ Position = UDim2.fromOffset(4, y), Size = UDim2.new(1, -8, 0, height), Text = value, TextSize = size, Font = Theme.titleFont, ZIndex = 2, Parent = button })
		end
		widgets[node.id] = {
			fill = fill,
			gradient = fill:FindFirstChildOfClass("UIGradient"),
			edge = edge,
			scale = scale,
			icon = text(5, 34, 28, node.icon),
			name = text(40, 20, 17, node.name),
			price = text(74, 20, 18, ""),
			level = Theme.label({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), Size = UDim2.fromOffset(40, 16), Text = "", TextSize = 14, TextColor3 = Theme.muted, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2, Parent = button }),
		}
		buttonsById[node.id] = button

		local function focus(on)
			Theme.tween(scale, 0.12, { Scale = if on then 1.07 else 1 })
			if on then
				focused = node
				describe(node)
			elseif focused == node and not Theme.isTouch() then
				focused = nil
				describe(nil)
			end
		end
		button.MouseEnter:Connect(function() focus(true) end)
		button.MouseLeave:Connect(function() focus(false) end)
		button.SelectionGained:Connect(function() focus(true) end)
		button.SelectionLost:Connect(function() focus(false) end)
		button.Activated:Connect(function(input)
			if input and input.UserInputType == Enum.UserInputType.Touch and focused ~= node then
				focused = node
				describe(node)
				return
			end
			focused = node
			buy(node)
		end)
	end

	local api = {}
	local blocked = false

	function api.setOpen(open)
		if open == isOpen or (open and (blocked or Theme.overlayOpen())) then
			return
		end
		isOpen = open
		screen.Enabled = open
		backdrop.Modal = open
		Theme.setCursorFor("tree", open)
		focused = nil
		if open then
			refresh()
			backdrop.BackgroundTransparency = 1
			Theme.tween(backdrop, 0.2, { BackgroundTransparency = 0.45 })
			panelScale.Scale = fit * 0.85
			Theme.tween(panelScale, 0.3, { Scale = fit }, Enum.EasingStyle.Back)
			if Theme.usingGamepad() then
				GuiService.SelectedObject = buttonsById.touch
			end
		else
			GuiService.SelectedObject = nil
		end
		onVisibility()
	end

	-- used while the finish screen is up
	function api.setBlocked(value)
		if value then
			api.setOpen(false)
		end
		blocked = value
		openButton.Visible = not value
	end

	openButton.Activated:Connect(function()
		api.setOpen(true)
	end)
	close.Activated:Connect(function()
		api.setOpen(false)
	end)

	ContextActionService:BindActionAtPriority("FrostTree", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			api.setOpen(not isOpen)
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Tab, Enum.KeyCode.ButtonY)

	UserInputService.InputBegan:Connect(function(input)
		if isOpen and input.KeyCode == Enum.KeyCode.ButtonB then
			api.setOpen(false)
		end
	end)

	function api.setFlakes(value)
		flakes = value
		refresh()
	end

	function api.setLevels(new, instant)
		for id, w in widgets do
			if not instant and (new[id] or 0) > (levels[id] or 0) then
				w.scale.Scale = 1.25
				Theme.tween(w.scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end
		levels = table.clone(new)
		refresh()
	end

	refresh()
	return api
end

return TreeScreen
