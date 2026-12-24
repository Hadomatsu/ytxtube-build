--!strict
-- Small helpers for building scenery out of parts.
local Build = {}

function Build.part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: string?): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = material or Enum.Material.SmoothPlastic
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

return Build
