--!nonstrict
-- Pick 1 of 3: tall carved ice tablets. Click, tap, keys 1/2/3 or gamepad.
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local CardPicker = {}

local W, H, GAP = 230, 340, 26
local ARM_DELAY = 0.45 -- ignore input while the cards fly in

local KEYS = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.KeypadOne] = 1, [Enum.KeyCode.KeypadTwo] = 2, [Enum.KeyCode.KeypadThree] = 3,
}

local cardById = {}
for _, card in Config.Cards do
	cardById[card.id] = card
end

local function buildTablet(card, level, slot)
	local holder = Theme.frame({ Size = UDim2.fromOffset(W, H) })

	-- icicles hanging under the tablet
	for i, length in { 18, 34, 14, 26, 42, 20, 30 } do
		local icicle = Theme.frame({
			Position = UDim2.fromOffset(i * 27, H - 8),
			Size = UDim2.fromOffset(9, length),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0,
			Parent = holder,
		})
		Theme.corner(5, icicle)
		Theme.make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Theme.ice, Theme.iceBright),
			Transparency = NumberSequence.new(0.15, 0.95),
			Parent = icicle,
		})
	end

	local button = Theme.make("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		Parent = holder,
	})
	Theme.corner(30, button)
	local stone = Theme.fill(button, Color3.new(1, 1, 1), Color3.new(1, 1, 1), 30, 0, 105)
	stone:FindFirstChildOfClass("UIGradient").Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(176, 228, 255)),
		ColorSequenceKeypoint.new(0.25, Color3.fromRGB(78, 140, 200)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(28, 54, 96)),
	})
	local edge = Theme.stroke(Theme.iceBright, 3, 0.1, button)

	-- carved inner face
	local face = Theme.frame({
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -20),
		Parent = button,
	})
	Theme.corner(22, face)
	Theme.fill(face, Color3.fromRGB(36, 66, 104), Theme.slate, 22, 0.12)
	Theme.stroke(Color3.fromRGB(8, 20, 40), 3, 0.2, face)

	local medal = Theme.frame({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.fromOffset(96, 96),
		Parent = face,
	})
	Theme.corner(48, medal)
	Theme.fill(medal, Color3.fromRGB(92, 160, 220), Color3.fromRGB(20, 40, 72), 48)
	Theme.stroke(Theme.ice, 3, 0.15, medal)
	Theme.label({
		Size = UDim2.fromScale(1, 1),
		Text = card.icon,
		TextSize = 54,
		Font = Theme.titleFont,
		Parent = medal,
	})

	Theme.label({
		Position = UDim2.fromOffset(8, 134),
		Size = UDim2.new(1, -16, 0, 30),
		Text = card.name,
		TextSize = 24,
		Font = Theme.titleFont,
		Parent = face,
	})
	Theme.frame({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 170),
		Size = UDim2.new(0.6, 0, 0, 2),
		BackgroundColor3 = Theme.ice,
		BackgroundTransparency = 0.5,
		Parent = face,
	})
	Theme.label({
		Position = UDim2.fromOffset(16, 180),
		Size = UDim2.new(1, -32, 0, 56),
		Text = card.text,
		TextSize = 17,
		TextWrapped = true,
		TextColor3 = Theme.muted,
		Parent = face,
	})

	local pips = Theme.frame({ Position = UDim2.fromOffset(0, 248), Size = UDim2.new(1, 0, 0, 14), Parent = face })
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
		Parent = pips,
	})
	for i = 1, card.max do
		local pip = Theme.frame({
			Size = UDim2.fromOffset(12, 12),
			LayoutOrder = i,
			BackgroundColor3 = if i <= level then Theme.iceBright elseif i == level + 1 then Theme.ice else Theme.slate,
			BackgroundTransparency = 0,
			Parent = pips,
		})
		Theme.corner(3, pip)
		Theme.stroke(Theme.ice, 1, 0.3, pip)
		if i == level + 1 then
			-- the pip you would gain pulses
			local pulse = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			TweenService:Create(pip, pulse, { BackgroundTransparency = 0.7 }):Play()
		end
	end
	Theme.label({
		Position = UDim2.fromOffset(0, 266),
		Size = UDim2.new(1, 0, 0, 16),
		Text = if level == 0 then "New" else `Level {level} to {level + 1}`,
		TextSize = 13,
		TextColor3 = Theme.ice,
		Parent = face,
	})

	local keyBadge
	if not Theme.isTouch() then
		keyBadge = Theme.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.fromOffset(30, 26),
			Text = tostring(slot),
			TextSize = 17,
			Font = Theme.titleFont,
			Parent = face,
		})
		Theme.corner(8, keyBadge)
		Theme.stroke(Theme.ice, 1.5, 0.3, keyBadge)
	end

	return holder, button, edge
end

-- onPick(cardId) is called once per offer.
function CardPicker.new(playerGui, onPick, onVisibility)
	local screen = Theme.screen("FrostPicker", 10, true, playerGui)
	screen.Enabled = false
	local backdrop = Theme.backdrop(screen)

	local stage = Theme.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(3 * W + 2 * GAP, H + 110),
		Parent = screen,
	})
	local stageScale = Theme.make("UIScale", { Parent = stage })
	Theme.onViewport(function(viewport)
		stageScale.Scale = math.clamp(math.min((viewport.X - 40) / (3 * W + 2 * GAP), (viewport.Y - 30) / (H + 130)), 0.4, 1.3)
	end)

	local title = Theme.label({
		Size = UDim2.new(1, 0, 0, 46),
		Text = "Choose a gift of winter",
		TextSize = 36,
		Font = Theme.titleFont,
		TextStrokeColor3 = Theme.iceDeep,
		TextStrokeTransparency = 0.3,
		Parent = stage,
	})

	local tablets = {}
	local buttons = {}
	local offered = nil -- list of card ids while open
	local armedAt = 0
	local generation = 0
	local api = {}

	local function clear()
		for _, tablet in tablets do
			tablet:Destroy()
		end
		table.clear(tablets)
		table.clear(buttons)
	end

	local function setOpen(open)
		Theme.setCursorFor("picker", open)
		onVisibility(open)
	end

	function api.close(chosen)
		if not offered then
			return
		end
		offered = nil
		generation += 1
		local mine = generation
		backdrop.Modal = false
		GuiService.SelectedObject = nil
		setOpen(false)
		for i, tablet in tablets do
			local y = if i == chosen then 20 else H + 500
			Theme.tween(tablet, 0.3, { Position = UDim2.fromOffset(tablet.Position.X.Offset, y) }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		end
		Theme.tween(backdrop, 0.25, { BackgroundTransparency = 1 })
		task.delay(0.32, function()
			if generation == mine then
				screen.Enabled = false
				clear()
			end
		end)
	end

	local function choose(slot)
		if not offered or os.clock() < armedAt then
			return
		end
		local id = offered[slot]
		if id then
			api.close(slot)
			onPick(id)
		end
	end

	function api.open(offer, levels)
		local ids = {}
		for i = 1, 3 do
			if offer[i] and cardById[offer[i]] then
				table.insert(ids, offer[i])
			end
		end
		if #ids == 0 then
			api.close()
			return
		end
		if offered and table.concat(offered, ",") == table.concat(ids, ",") then
			return
		end
		generation += 1
		clear()
		offered = ids
		armedAt = os.clock() + ARM_DELAY
		screen.Enabled = true
		backdrop.Modal = true
		backdrop.BackgroundTransparency = 1
		title.TextTransparency = 1
		Theme.tween(backdrop, 0.3, { BackgroundTransparency = 0.45 })
		Theme.tween(title, 0.4, { TextTransparency = 0 })
		setOpen(true)

		local total = #ids * W + (#ids - 1) * GAP
		local left = (3 * W + 2 * GAP - total) / 2
		for i, id in ids do
			local holder, button, edge = buildTablet(cardById[id], levels[id] or 0, i)
			local x = left + (i - 1) * (W + GAP)
			holder.Position = UDim2.fromOffset(x, H + 400)
			holder.Parent = stage
			local scale = Theme.make("UIScale", { Parent = holder })
			Theme.tween(holder, 0.5, { Position = UDim2.fromOffset(x, 64) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out, (i - 1) * 0.08)

			local function highlight(on)
				Theme.tween(scale, 0.15, { Scale = if on then 1.06 else 1 })
				edge.Color = if on then Color3.new(1, 1, 1) else Theme.iceBright
				edge.Thickness = if on then 5 else 3
			end
			button.MouseEnter:Connect(function() highlight(true) end)
			button.MouseLeave:Connect(function() highlight(false) end)
			button.SelectionGained:Connect(function() highlight(true) end)
			button.SelectionLost:Connect(function() highlight(false) end)
			button.Activated:Connect(function()
				choose(i)
			end)
			tablets[i] = holder
			buttons[i] = button
		end

		if Theme.usingGamepad() then
			GuiService.SelectedObject = buttons[1]
		end
	end

	UserInputService.InputBegan:Connect(function(input)
		if not offered or UserInputService:GetFocusedTextBox() then
			return
		end
		local slot = KEYS[input.KeyCode]
		if slot then
			choose(slot)
		elseif string.find(input.UserInputType.Name, "Gamepad") and not GuiService.SelectedObject then
			GuiService.SelectedObject = buttons[1]
		end
	end)

	return api
end

return CardPicker
