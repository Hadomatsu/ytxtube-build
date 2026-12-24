--!strict
-- Ground, hills, pines, standing stones and one landmark per meadow.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Build = require(script.Parent.Build)

local Scenery = {}
local half = Config.GRID * Config.CELL / 2
local folder = Instance.new("Folder")
folder.Name = "Scenery"
folder.Parent = Workspace

local rng = Random.new(7)
local STONE = Color3.fromRGB(110, 112, 125)
local BARK = Color3.fromRGB(70, 48, 38)

local function around(angle: number, radius: number): Vector3
	return Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

local function pine(parent: Instance, at: Vector3, s: number)
	Build.limb(parent, at, at + Vector3.new(0, 7 * s, 0), 2 * s, BARK, Enum.Material.Wood)
	local green = Color3.fromRGB(38, 82, 62):Lerp(Color3.fromRGB(60, 105, 70), rng:NextNumber())
	for tier = 0, 4 do
		local w = (12 - tier * 2.2) * s
		Build.part(parent, Vector3.new(w, 4.5 * s, w), CFrame.new(at + Vector3.new(0, (6 + tier * 2.6) * s, 0)),
			green, Enum.Material.Grass, "ball")
	end
end

local hills = Instance.new("Folder", folder)
local lawn = Build.part(folder, Vector3.new(1400, 4, 1400), CFrame.new(0, -2.1, 0), Color3.fromRGB(70, 100, 58), Enum.Material.Grass)
lawn.CanCollide = true
local soil = Build.part(folder, Vector3.new(half * 2 + 6, 0.2, half * 2 + 6), CFrame.new(0, -0.11, 0), Config.Biomes[1].ground, Enum.Material.Ground)

for i = 1, 26 do
	local at = around(i / 26 * math.pi * 2, rng:NextNumber(300, 380))
	local h = rng:NextNumber(50, 130)
	Build.part(hills, Vector3.new(h * 2.2, h, h * 2.2), CFrame.new(at), Color3.fromRGB(78, 100, 88), Enum.Material.Slate, "ball")
	Build.part(hills, Vector3.new(h * 0.8, h * 0.28, h * 0.8), CFrame.new(at + Vector3.new(0, h * 0.42, 0)),
		Color3.fromRGB(232, 240, 250), Enum.Material.Snow, "ball")
end
for _ = 1, 90 do
	pine(folder, around(rng:NextNumber(0, math.pi * 2), rng:NextNumber(half * 1.5, half * 2.4)), rng:NextNumber(0.8, 1.7))
end
for i = 1, 9 do
	local at = around(i / 9 * math.pi * 2, half + 14)
	Build.part(folder, Vector3.new(4, rng:NextNumber(9, 16), 2.5),
		CFrame.new(at + Vector3.new(0, 5, 0)) * CFrame.Angles(rng:NextNumber(-0.1, 0.1), rng:NextNumber(0, 3), rng:NextNumber(-0.1, 0.1)),
		STONE, Enum.Material.Slate)
end
-- Low invisible wall so players stay near the meadow.
for side = 0, 3 do
	local cf = CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 20, half + 10)
	local wall = Build.part(folder, Vector3.new(half * 2 + 22, 40, 2), cf, STONE)
	wall.Transparency, wall.CanCollide = 1, true
end

local landmark = Instance.new("Folder", folder)

-- Clover: an ancient silver-leaf tree.
local function greatTree(at: Vector3)
	local top = at + Vector3.new(4, 34, 0)
	Build.limb(landmark, at, at + Vector3.new(-2, 18, 1), 11, BARK, Enum.Material.Wood)
	Build.limb(landmark, at + Vector3.new(-2, 17, 1), top, 8, BARK, Enum.Material.Wood)
	for i = 1, 9 do
		local tip = top + Vector3.new(rng:NextNumber(-26, 26), rng:NextNumber(2, 20), rng:NextNumber(-16, 16))
		Build.limb(landmark, top - Vector3.new(0, rng:NextNumber(0, 10), 0), tip, 2.4, BARK, Enum.Material.Wood)
		for _ = 1, 4 do
			local s = rng:NextNumber(10, 18)
			Build.part(landmark, Vector3.new(s, s * 0.7, s), CFrame.new(tip + Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(-3, 6), rng:NextNumber(-7, 7))),
				Color3.fromRGB(170, 215, 190):Lerp(Color3.fromRGB(225, 240, 235), i / 9), Enum.Material.Grass, "ball")
		end
	end
end

-- Poppy: a ruined bell arch.
local function bellArch(at: Vector3)
	for _, side in { -1, 1 } do
		for k = 0, 6 do
			Build.part(landmark, Vector3.new(8, 5, 8), CFrame.new(at + Vector3.new(side * 13, 2.5 + k * 5, 0)) * CFrame.Angles(0, rng:NextNumber(-0.12, 0.12), 0),
				STONE:Lerp(Color3.fromRGB(150, 130, 120), rng:NextNumber()), Enum.Material.Brick)
		end
	end
	Build.part(landmark, Vector3.new(38, 6, 9), CFrame.new(at + Vector3.new(0, 38, 0)), STONE, Enum.Material.Slate)
	Build.limb(landmark, at + Vector3.new(0, 35, 0), at + Vector3.new(0, 30, 0), 1, BARK)
	Build.part(landmark, Vector3.new(11, 12, 11), CFrame.new(at + Vector3.new(0, 25, 0)), Color3.fromRGB(176, 128, 60), Enum.Material.Metal, "ball")
end

-- Sunflower: a lighthouse on the plain.
local function lighthouse(at: Vector3)
	for k = 0, 5 do
		local w = 18 - k * 1.8
		Build.limb(landmark, at + Vector3.new(0, k * 8, 0), at + Vector3.new(0, (k + 1) * 8, 0), w,
			if k % 2 == 0 then Color3.fromRGB(235, 230, 220) else Color3.fromRGB(70, 90, 130), Enum.Material.Concrete)
	end
	local lamp = Build.part(landmark, Vector3.new(8, 8, 8), CFrame.new(at + Vector3.new(0, 52, 0)), Color3.fromRGB(255, 210, 120), Enum.Material.Neon, "ball")
	local light = Instance.new("PointLight")
	light.Range, light.Brightness, light.Color = 60, 3, lamp.Color
	light.Parent = lamp
	Build.part(landmark, Vector3.new(13, 6, 13), CFrame.new(at + Vector3.new(0, 58, 0)), Color3.fromRGB(70, 90, 130), Enum.Material.Metal, "ball")
end

-- Lavender: a ring of violet crystals.
local function crystals(at: Vector3)
	for i = -4, 4 do
		local base = at + Vector3.new(i * 7, 0, math.abs(i) * 3)
		local h = 46 - math.abs(i) * 8 + rng:NextNumber(-3, 3)
		local tip = base + Vector3.new(i * 2.5, h, rng:NextNumber(-4, 4))
		local p = Build.limb(landmark, base, tip, 6 - math.abs(i) * 0.6, Color3.fromRGB(160, 130, 240), Enum.Material.Glass)
		p.Transparency = 0.2
		Build.part(landmark, Vector3.new(3, 3, 3), CFrame.new(tip), Color3.fromRGB(215, 195, 255), Enum.Material.Neon, "ball")
	end
end

-- Foxglove: giant glowing mushrooms of the fen.
local function mushrooms(at: Vector3)
	for i, x in { -30, -6, 22, 40 } do
		local h = ({ 24, 46, 32, 18 })[i]
		local base = at + Vector3.new(x, 0, rng:NextNumber(-10, 10))
		Build.limb(landmark, base, base + Vector3.new(0, h, 0), h * 0.16, Color3.fromRGB(225, 220, 205))
		Build.part(landmark, Vector3.new(h * 0.85, h * 0.3, h * 0.85), CFrame.new(base + Vector3.new(0, h, 0)),
			Color3.fromRGB(70, 160, 160), Enum.Material.SmoothPlastic, "ball")
		for k = 0, 5 do
			local a = k / 6 * math.pi * 2
			Build.part(landmark, Vector3.new(2, 1, 2), CFrame.new(base + Vector3.new(math.cos(a) * h * 0.3, h + h * 0.1, math.sin(a) * h * 0.3)),
				Color3.fromRGB(170, 255, 230), Enum.Material.Neon, "ball")
		end
	end
end

-- Emberbloom: the last bonfire of summer.
local function bonfire(at: Vector3)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		Build.limb(landmark, at + Vector3.new(math.cos(a) * 16, 0, math.sin(a) * 16), at + Vector3.new(0, 24, 0), 3.5, BARK, Enum.Material.Wood)
	end
	local core = Build.part(landmark, Vector3.new(14, 26, 14), CFrame.new(at + Vector3.new(0, 14, 0)), Color3.fromRGB(255, 120, 30), Enum.Material.Neon, "ball")
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat = 30, 25
	fire.Parent = core
	local light = Instance.new("PointLight")
	light.Range, light.Brightness, light.Color = 60, 4, core.Color
	light.Parent = core
end

function Scenery.load(biomeIndex: number)
	landmark:ClearAllChildren()
	soil.Color = (Config.Biomes[biomeIndex] or Config.Biomes[1]).ground
	local at = Vector3.new(0, 0, -(half + 55))
	local builders = { greatTree, bellArch, lighthouse, crystals, mushrooms, bonfire }
	builders[biomeIndex](at)
end

return Scenery
