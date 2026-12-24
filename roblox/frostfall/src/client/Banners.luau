--!nonstrict
-- Meadow title banner, how to play hint and the finish screen.
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Banners = {}

local function snowfall(parent, count)
	local random = Random.new()
	for _ = 1, count do
		local x = random:NextNumber()
		local flake = Theme.label({
			Position = UDim2.fromScale(x, -0.08),
			Size = UDim2.fromOffset(30, 30),
			Text = "❄",
			TextSize = random:NextInteger(14, 30),
			TextColor3 = Theme.iceBright,
			TextTransparency = random:NextNumber(0.3, 0.7),
			Parent = parent,
		})
		TweenService:Create(
			flake,
			TweenInfo.new(random:NextNumber(5, 11), Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1, false, random:NextNumber(0, 6)),
			{ Position = UDim2.fromScale(x + random:NextNumber(-0.1, 0.1), 1.08), Rotation = random:NextInteger(-360, 360) }
		):Play()
	end
end

function Banners.new(playerGui, onRestart, onVisibility)
	local screen = Theme.screen("FrostBanners", 3, false, playerGui)

	-- Title banner
	local banner = Theme.make("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.27),
		Size = UDim2.fromOffset(620, 130),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		Parent = screen,
	})
	Theme.autoScale(banner)
	local overline = Theme.label({
		Size = UDim2.new(1, 0, 0, 24),
		Text = "",
		TextSize = 18,
		TextColor3 = Theme.ice,
		TextStrokeTransparency = 0.4,
		Parent = banner,
	})
	local title = Theme.label({
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 66),
		Text = "",
		TextSize = 56,
		Font = Theme.titleFont,
		Parent = banner,
	})
	Theme.make("UIStroke", { Color = Theme.iceDeep, Thickness = 3, Parent = title })
	local rule = Theme.frame({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 104),
		Size = UDim2.fromOffset(0, 3),
		BackgroundColor3 = Theme.iceBright,
		BackgroundTransparency = 0,
		Parent = banner,
	})
	Theme.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = rule,
	})

	-- How to play
	local hint = Theme.panel({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -110),
		Size = UDim2.fromOffset(460, 86),
		Visible = false,
	}, 18)
	hint.Parent = screen
	Theme.autoScale(hint)
	Theme.label({
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 26),
		Text = "You are winter",
		TextSize = 22,
		Font = Theme.titleFont,
		TextColor3 = Theme.ice,
		Parent = hint,
	})
	local hintText = Theme.label({
		Position = UDim2.fromOffset(12, 36),
		Size = UDim2.new(1, -24, 0, 42),
		Text = "",
		TextSize = 16,
		TextWrapped = true,
		Parent = hint,
	})

	-- Finish screen
	local finishScreen = Theme.screen("FrostFinish", 20, true, playerGui)
	finishScreen.Enabled = false
	local backdrop = Theme.backdrop(finishScreen)
	snowfall(backdrop, 36)
	local card = Theme.panel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(460, 320),
		BackgroundTransparency = 0.04,
	}, 28)
	card.Parent = finishScreen
	local cardScale = Theme.make("UIScale", { Parent = card })
	local fit = 1
	Theme.onViewport(function(viewport)
		fit = math.clamp(math.min((viewport.X - 30) / 470, (viewport.Y - 30) / 330), 0.5, 1.3)
		cardScale.Scale = fit
	end)
	Theme.label({ Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 56), Text = "❄", TextSize = 52, TextColor3 = Theme.ice, Parent = card })
	Theme.label({ Position = UDim2.fromOffset(0, 78), Size = UDim2.new(1, 0, 0, 46), Text = "Winter is here", TextSize = 40, Font = Theme.titleFont, Parent = card })
	Theme.label({ Position = UDim2.fromOffset(0, 126), Size = UDim2.new(1, 0, 0, 22), Text = "Every meadow sleeps under your frost", TextSize = 16, TextColor3 = Theme.muted, Parent = card })
	local timeLabel = Theme.label({ Position = UDim2.fromOffset(0, 162), Size = UDim2.new(1, 0, 0, 40), Text = "", TextSize = 32, TextColor3 = Theme.iceBright, Font = Theme.titleFont, Parent = card })
	local again = Theme.make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -28),
		Size = UDim2.fromOffset(240, 64),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		Parent = card,
	})
	Theme.corner(20, again)
	Theme.fill(again, Color3.fromRGB(92, 168, 232), Color3.fromRGB(36, 86, 148), 20)
	local againText = Theme.label({ Size = UDim2.fromScale(1, 1), Text = "Play again", TextSize = 28, Font = Theme.titleFont, Parent = again })
	Theme.stroke(Theme.iceBright, 2, 0.1, again)

	local finished = false
	local bannerToken, hintToken = 0, 0
	local api = {}

	function api.showBiome(index)
		local biome = Config.Biomes[index]
		if not biome then
			return
		end
		bannerToken += 1
		local mine = bannerToken
		overline.Text = `Meadow {index} of {#Config.Biomes}`
		title.Text = biome.name
		banner.Visible = true
		banner.GroupTransparency = 1
		rule.Size = UDim2.fromOffset(0, 3)
		Theme.tween(banner, 0.6, { GroupTransparency = 0 })
		Theme.tween(rule, 1, { Size = UDim2.fromOffset(440, 3) })
		task.delay(3.2, function()
			if bannerToken == mine then
				Theme.tween(banner, 0.8, { GroupTransparency = 1 })
				task.wait(0.8)
				if bannerToken == mine then
					banner.Visible = false
				end
			end
		end)
	end

	function api.hideHint()
		hintToken += 1
		hint.Visible = false
	end

	function api.showHint()
		hintToken += 1
		local mine = hintToken
		hintText.Text = if Theme.isTouch()
			then "Walk through the meadow to freeze it. Collect snowflakes and tap a card to grow stronger."
			elseif Theme.usingGamepad() then "Walk through the meadow to freeze it. Collect snowflakes and choose cards. X releases Cold Snap."
			else "Walk with WASD to freeze the meadow. Pick cards with 1, 2, 3 or a click. Q releases Cold Snap."
		hint.Visible = true
		task.delay(12, function()
			if hintToken == mine then
				hint.Visible = false
			end
		end)
	end

	-- seconds may be nil when joining a server that already finished.
	function api.showFinish(seconds)
		if seconds then
			local total = math.floor(seconds)
			timeLabel.Text = string.format("Your time  %d:%02d", total // 60, total % 60)
		elseif not finished then
			timeLabel.Text = ""
		end
		if finished then
			return
		end
		finished = true
		api.hideHint()
		finishScreen.Enabled = true
		backdrop.Modal = true
		backdrop.BackgroundTransparency = 1
		Theme.tween(backdrop, 0.8, { BackgroundTransparency = 0.35 })
		cardScale.Scale = fit * 0.5
		Theme.tween(cardScale, 0.6, { Scale = fit }, Enum.EasingStyle.Back)
		againText.Text = "Play again"
		again.Active = true
		Theme.setCursorFor("finish", true)
		onVisibility(true)
		if Theme.usingGamepad() then
			GuiService.SelectedObject = again
		end
	end

	-- Returns true if the finish screen was open.
	function api.hideFinish()
		if not finished then
			return false
		end
		finished = false
		finishScreen.Enabled = false
		backdrop.Modal = false
		GuiService.SelectedObject = nil
		Theme.setCursorFor("finish", false)
		onVisibility(false)
		return true
	end

	again.Activated:Connect(function()
		if not finished or not again.Active then
			return
		end
		again.Active = false
		againText.Text = "Thawing..."
		onRestart()
		task.delay(4, function()
			again.Active = true
			againText.Text = "Play again"
		end)
	end)

	return api
end

return Banners
