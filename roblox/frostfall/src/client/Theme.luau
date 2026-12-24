--!nonstrict
-- Frostfall UI style: dark slate panels, ice-blue glow, rounded friendly type.
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = {}

Theme.slate = Color3.fromRGB(18, 26, 40)
Theme.slateLight = Color3.fromRGB(34, 48, 70)
Theme.ice = Color3.fromRGB(140, 214, 255)
Theme.iceBright = Color3.fromRGB(222, 245, 255)
Theme.iceDeep = Color3.fromRGB(54, 112, 176)
Theme.text = Color3.fromRGB(238, 248, 255)
Theme.muted = Color3.fromRGB(160, 188, 214)
Theme.titleFont = Enum.Font.FredokaOne
Theme.bodyFont = Enum.Font.GothamMedium

function Theme.make(className, props, children)
	local object = Instance.new(className)
	local parent = nil
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		else
			object[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = object
	end
	object.Parent = parent
	return object
end

local make = Theme.make

function Theme.corner(radius, parent)
	return make("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

function Theme.stroke(color, thickness, transparency, parent)
	return make("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

function Theme.gradient(top, bottom, parent, rotation)
	return make("UIGradient", {
		Color = ColorSequence.new(top, bottom),
		Rotation = rotation or 90,
		Parent = parent,
	})
end

function Theme.frame(props)
	props.BorderSizePixel = 0
	if props.BackgroundTransparency == nil then
		props.BackgroundTransparency = 1
	end
	return make("Frame", props)
end

function Theme.label(props)
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	props.Font = props.Font or Theme.bodyFont
	props.TextColor3 = props.TextColor3 or Theme.text
	props.TextSize = props.TextSize or 16
	return make("TextLabel", props)
end

-- Gradient background kept on its own child, so it does not tint the parent's stroke or text.
function Theme.fill(parent, top, bottom, radius, transparency, rotation)
	local fill = Theme.frame({
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = transparency or 0,
		ZIndex = 0,
		Parent = parent,
	})
	Theme.corner(radius, fill)
	Theme.gradient(top, bottom, fill, rotation)
	return fill
end

-- A frosted slate panel with a soft two-layer glow edge.
function Theme.panel(props, radius)
	local transparency = props.BackgroundTransparency or 0.14
	props.BackgroundTransparency = 1
	local panel = Theme.frame(props)
	radius = radius or 16
	Theme.corner(radius, panel)
	Theme.fill(panel, Theme.slateLight, Theme.slate, radius, transparency)
	Theme.stroke(Theme.ice, 1.5, 0.35, panel)
	local glow = Theme.frame({
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 8, 1, 8),
		ZIndex = 0,
		Parent = panel,
	})
	Theme.corner(radius + 4, glow)
	Theme.stroke(Theme.ice, 3, 0.82, glow)
	return panel
end

-- Frosted progress bar. Returns (bar, setFraction).
function Theme.bar(props, height)
	props.Size = props.Size or UDim2.new(1, 0, 0, height)
	props.BackgroundColor3 = Color3.fromRGB(8, 14, 24)
	props.BackgroundTransparency = 0.2
	local bar = Theme.frame(props)
	Theme.corner(height, bar)
	Theme.stroke(Theme.ice, 1, 0.55, bar)
	local fill = Theme.frame({
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		Visible = false,
		Parent = bar,
	})
	Theme.corner(height, fill)
	Theme.gradient(Theme.iceBright, Theme.iceDeep, fill)
	local function set(fraction)
		fraction = math.clamp(fraction, 0, 1)
		fill.Visible = fraction > 0.001
		Theme.tween(fill, 0.25, { Size = UDim2.fromScale(fraction, 1) })
	end
	return bar, set
end

function Theme.tween(object, seconds, goal, style, direction, delay)
	local tween = TweenService:Create(
		object,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out, 0, false, delay or 0),
		goal
	)
	tween:Play()
	return tween
end

function Theme.screen(name, order, fullScreen, parent)
	return make("ScreenGui", {
		Name = name,
		DisplayOrder = order,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = if fullScreen then Enum.ScreenInsets.None else Enum.ScreenInsets.CoreUISafeInsets,
		Parent = parent,
	})
end

-- Calls fn(viewportSize) now and whenever the screen changes size.
function Theme.onViewport(fn)
	local connection
	local function watch()
		if connection then
			connection:Disconnect()
		end
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			fn(camera.ViewportSize)
		end)
		fn(camera.ViewportSize)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watch)
	watch()
end

function Theme.hudScale(viewport)
	return math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), 0.62, 1.3)
end

-- Adds a UIScale that follows the screen size. Scales around the object's AnchorPoint.
function Theme.autoScale(object)
	local scale = make("UIScale", { Parent = object })
	Theme.onViewport(function(viewport)
		scale.Scale = Theme.hudScale(viewport)
	end)
	return scale
end

function Theme.isTouch()
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function Theme.usingGamepad()
	return string.find(UserInputService:GetLastInputType().Name, "Gamepad") ~= nil
end

function Theme.commas(n)
	local s = tostring(math.floor(n + 0.5))
	local out = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	return (string.gsub(out, "^,", ""))
end

-- Overlays call this so the cursor shows while any of them is open, and hides again after.
local openOverlays = {}
local iconBefore = true

function Theme.setCursorFor(key, open)
	local wasOpen = next(openOverlays) ~= nil
	openOverlays[key] = if open then true else nil
	local isOpen = next(openOverlays) ~= nil
	if isOpen and not wasOpen then
		iconBefore = UserInputService.MouseIconEnabled
		UserInputService.MouseIconEnabled = true
	elseif wasOpen and not isOpen then
		UserInputService.MouseIconEnabled = iconBefore
	end
end

function Theme.overlayOpen()
	return next(openOverlays) ~= nil
end

-- Full screen dim that is also a Modal button, which frees the mouse in first person.
function Theme.backdrop(parent)
	return make("TextButton", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 12, 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		Modal = true,
		Parent = parent,
	})
end

return Theme
