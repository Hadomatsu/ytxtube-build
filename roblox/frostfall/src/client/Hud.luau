--!nonstrict
-- Top-left panel: snowflakes, meadow name, frozen percent, progress to the next card.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Hud = {}

function Hud.new(playerGui)
	local screen = Theme.screen("FrostHud", 1, false, playerGui)
	local root = Theme.frame({
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.fromOffset(300, 196),
		Parent = screen,
	})
	Theme.autoScale(root)

	local counter = Theme.panel({ Size = UDim2.fromOffset(230, 68), Parent = root }, 22)
	local flake = Theme.label({
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(52, 52),
		Text = "❄",
		TextSize = 44,
		TextColor3 = Theme.ice,
		Font = Theme.titleFont,
		Parent = counter,
	})
	Theme.make("UIStroke", { Color = Theme.iceDeep, Thickness = 1.5, Parent = flake })
	local amount = Theme.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 70, 0.5, 0),
		Size = UDim2.new(1, -80, 0, 44),
		Text = "0",
		TextSize = 36,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Theme.titleFont,
		Parent = counter,
	})
	local amountScale = Theme.make("UIScale", { Parent = amount })
	local flakeScale = Theme.make("UIScale", { Parent = flake })

	local meadow = Theme.panel({ Position = UDim2.fromOffset(0, 80), Size = UDim2.fromOffset(300, 116) }, 16)
	meadow.Parent = root
	local name = Theme.label({
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -92, 0, 24),
		Text = Config.Biomes[1].name,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Theme.titleFont,
		Parent = meadow,
	})
	local percentLabel = Theme.label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 8),
		Size = UDim2.fromOffset(72, 24),
		Text = "0%",
		TextSize = 22,
		TextColor3 = Theme.ice,
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Theme.titleFont,
		Parent = meadow,
	})
	local percentBar, setPercent = Theme.bar({ Position = UDim2.fromOffset(14, 40), Size = UDim2.new(1, -28, 0, 14) }, 14)
	percentBar.Parent = meadow
	local goalMark = Theme.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, 2, 1, 6),
		BackgroundColor3 = Theme.iceBright,
		BackgroundTransparency = 0.2,
		ZIndex = 3,
		Parent = percentBar,
	})

	local nextLabel = Theme.label({
		Position = UDim2.fromOffset(14, 66),
		Size = UDim2.new(1, -28, 0, 18),
		Text = "Next card",
		TextSize = 14,
		TextColor3 = Theme.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = meadow,
	})
	local nextBar, setNext = Theme.bar({ Position = UDim2.fromOffset(14, 92), Size = UDim2.new(1, -28, 0, 8) }, 8)
	nextBar.Parent = meadow

	local target, shown, nextCost = 0, 0, Config.cardCost(0)
	local lastPop = 0

	local function refreshNext()
		setNext(target / math.max(nextCost, 1))
		nextLabel.Text = `Next card  {Theme.commas(math.min(target, nextCost))} / {Theme.commas(nextCost)}`
	end

	local function floatGain(gain)
		local plus = Theme.label({
			Position = UDim2.fromOffset(240, 22),
			Size = UDim2.fromOffset(100, 24),
			Text = "+" .. Theme.commas(gain),
			TextSize = 22,
			TextColor3 = Theme.iceBright,
			TextStrokeTransparency = 0.5,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Theme.titleFont,
			Parent = root,
		})
		Theme.tween(plus, 0.7, { Position = UDim2.fromOffset(240, -4), TextTransparency = 1, TextStrokeTransparency = 1 })
		task.delay(0.75, function()
			plus:Destroy()
		end)
	end

	RunService.RenderStepped:Connect(function(dt)
		if shown ~= target then
			shown += (target - shown) * math.min(1, dt * 12)
			if math.abs(target - shown) < 0.6 then
				shown = target
			end
			amount.Text = Theme.commas(shown)
		end
	end)

	local api = {}

	function api.setBiome(index)
		local biome = Config.Biomes[index]
		if biome then
			name.Text = biome.name
			goalMark.Position = UDim2.fromScale(biome.goal, 0.5)
		end
	end

	function api.setPercent(percent)
		percentLabel.Text = `{math.floor(math.clamp(percent, 0, 1) * 100 + 1e-6)}%`
		setPercent(percent)
	end

	-- instant = true for snapshots, so joining does not count up from zero.
	function api.setFlakes(flakes, cost, instant)
		local gain = flakes - target
		target = flakes
		nextCost = cost or nextCost
		if instant then
			shown = flakes
			amount.Text = Theme.commas(flakes)
		elseif gain > 0 and os.clock() - lastPop > 0.12 then
			lastPop = os.clock()
			amountScale.Scale = 1.22
			flakeScale.Scale = 1.3
			Theme.tween(amountScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
			Theme.tween(flakeScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			floatGain(gain)
		end
		refreshNext()
	end

	api.setBiome(1)
	refreshNext()
	return api
end

return Hud
