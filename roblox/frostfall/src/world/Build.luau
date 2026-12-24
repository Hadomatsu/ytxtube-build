--!strict
-- Small helpers for building scenery out of parts.
local Build = {}

local function setup(p: BasePart, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = material or Enum.Material.SmoothPlastic
end

function Build.part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: string?): Part
	local p = Instance.new("Part")
	setup(p, size, cf, color, material)
	if shape == "ball" then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	elseif shape == "cylinder" then
		(p :: Part).Shape = Enum.PartType.Cylinder
	end
	p.Parent = parent
	return p
end

-- A cylinder standing between two points.
function Build.limb(parent: Instance, a: Vector3, b: Vector3, width: number, color: Color3, material: Enum.Material?): Part
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
	return Build.part(parent, Vector3.new((b - a).Magnitude, width, width), cf, color, material, "cylinder")
end

-- A wedge: full height at its +Z end, sloping down to nothing at -Z.
function Build.wedge(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): WedgePart
	local p = Instance.new("WedgePart")
	setup(p, size, cf, color, material)
	p.Parent = parent
	return p
end

-- A four sided pyramid standing on cf, its point straight up. Four corner wedges.
function Build.pyramid(parent: Instance, cf: CFrame, width: number, height: number, depth: number, color: Color3, material: Enum.Material?): { BasePart }
	local parts: { BasePart } = {}
	for k = 0, 3 do
		local w, d = width / 2, depth / 2
		if k % 2 == 1 then w, d = d, w end
		local p = Instance.new("CornerWedgePart")
		setup(p, Vector3.new(w, height, d), cf * CFrame.Angles(0, k * math.pi / 2, 0) * CFrame.new(-w / 2, height / 2, d / 2), color, material)
		p.Parent = parent
		parts[k + 1] = p
	end
	return parts
end

-- A flat gable: a triangle seen from the front (Z), depth thick. Two wedges.
function Build.gable(parent: Instance, cf: CFrame, width: number, height: number, depth: number, color: Color3, material: Enum.Material?): { BasePart }
	local parts: { BasePart } = {}
	for k, side in { -1, 1 } do
		parts[k] = Build.wedge(parent, Vector3.new(depth, height, width / 2),
			cf * CFrame.new(side * width / 4, height / 2, 0) * CFrame.Angles(0, -side * math.pi / 2, 0), color, material)
	end
	return parts
end

-- A flat round disc lying on the ground plane.
function Build.disc(parent: Instance, at: Vector3, width: number, height: number, color: Color3, material: Enum.Material?): Part
	return Build.part(parent, Vector3.new(height, width, width), CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2), color, material, "cylinder")
end

-- Any flat triangle, made of two right-angled wedges. Returns both.
function Build.triangle(parent: Instance, a: Vector3, b: Vector3, c: Vector3, color: Color3, material: Enum.Material?, thickness: number?): { BasePart }
	-- Reorder so that b to c is the longest side and the foot of a falls between them.
	local ab, ac, bc = (b - a).Magnitude, (c - a).Magnitude, (c - b).Magnitude
	if ab > ac and ab > bc then
		a, c = c, a
	elseif ac > bc then
		a, b = b, a
	end
	local thick = thickness or 0.6
	local back = (c - b).Unit
	local right = (c - a):Cross(b - a).Unit
	local up = back:Cross(right).Unit
	local height = math.max(0.05, math.abs((b - a):Dot(up)))
	local one = Build.wedge(parent, Vector3.new(thick, height, math.max(0.05, math.abs((b - a):Dot(back)))),
		CFrame.fromMatrix((a + b) / 2, right, up, back), color, material)
	local two = Build.wedge(parent, Vector3.new(thick, height, math.max(0.05, math.abs((c - a):Dot(back)))),
		CFrame.fromMatrix((a + c) / 2, -right, up, -back), color, material)
	return { one, two }
end

return Build
