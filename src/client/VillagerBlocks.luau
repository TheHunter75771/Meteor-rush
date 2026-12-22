--!strict
--[[
	VillagerBlocks: the simple villager made from plain parts. It stands in until
	the modeled pieces are uploaded (see VillagerBody).
]]

local VillagerTypes = require(script.Parent.VillagerTypes)

local VillagerBlocks = {}

VillagerBlocks.Rig = {
	Hips = 2,
	HipSide = 0.5,
	Thigh = 1,
	Shin = 0.9,
	Foot = 0.1,
	Shoulder = Vector3.new(1.33, 1.8, 0),
	UpperArm = 0.85,
	Forearm = 0.95,
	Neck = 2,
} :: VillagerTypes.Rig

local LEATHER = Color3.fromRGB(62, 42, 30)
local LIGHT_LEATHER = Color3.fromRGB(134, 90, 54)
local GOLD = Color3.fromRGB(226, 184, 84)
local STRAW = Color3.fromRGB(222, 190, 104)
local CREAM = Color3.fromRGB(240, 232, 212)
local IRON = Color3.fromRGB(96, 98, 108)
local WOOD = Color3.fromRGB(140, 98, 60)

-- Calls `add` for every part. `at` is measured from the limb's joint.
function VillagerBlocks.build(look: VillagerTypes.Look, addPart: VillagerTypes.AddPart)
	local fabric = Enum.Material.Plaster
	local function add(limb: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CastShadow = size.X * size.Y * size.Z > 0.6
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		addPart(limb, p, offset)
		return p
	end
	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(x, y, z)
	end

	-- Body, from the hips up.
	add("Body", Vector3.new(1.9, 1.9, 1), at(0, 1.05, 0), look.Shirt, fabric)
	add("Body", Vector3.new(1.98, 0.3, 1.08), at(0, 0.18, 0), LEATHER, fabric)
	add("Body", Vector3.new(0.36, 0.34, 0.12), at(0, 0.18, -0.56), GOLD, Enum.Material.Metal)
	add("Body", Vector3.new(0.9, 0.24, 1.06), at(0, 1.96, 0), look.Shirt:Lerp(CREAM, 0.6), fabric)
	if look.Vest then
		for _, side in { -1, 1 } do
			add("Body", Vector3.new(0.66, 1.55, 1.1), at(side * 0.66, 1.18, 0), look.Vest, fabric)
		end
	elseif not look.Apron then
		for i = 0, 2 do
			add("Body", Vector3.new(0.14, 0.14, 0.08), at(0, 0.65 + i * 0.45, -0.52), CREAM)
		end
	end
	if look.Dress then
		add("Hips", Vector3.new(2.05, 0.8, 1.2), at(0, -0.25, 0), look.Trousers, fabric)
		add("Hips", Vector3.new(2.3, 0.75, 1.5), at(0, -0.95, 0), look.Trousers, fabric)
		add("Hips", Vector3.new(2.36, 0.14, 1.56), at(0, -1.28, 0), look.Trousers:Lerp(CREAM, 0.5), fabric)
	end
	if look.Apron then
		add("Body", Vector3.new(1.3, 1.3, 0.1), at(0, 1.05, -0.54), CREAM, fabric)
		add("Body", Vector3.new(1.6, 1.2, 0.1), at(0, -0.3, if look.Dress then -0.82 else -0.56), CREAM, fabric)
		add("Body", Vector3.new(0.7, 0.4, 0.06), at(0, 0.9, -0.62), CREAM:Lerp(Color3.new(), 0.12), fabric)
	end
	if look.Scarf then
		add("Body", Vector3.new(1.4, 0.45, 1.25), at(0, 2.05, 0), look.Accent, fabric)
		add("Body", Vector3.new(0.45, 1.2, 0.14), at(0.35, 1.4, -0.6), look.Accent, fabric)
	end
	if look.Carry == "Satchel" then
		add("Body", Vector3.new(0.26, 2.5, 1.12), at(0, 1.1, 0) * CFrame.Angles(0, 0, 0.72), LIGHT_LEATHER, fabric)
		add("Body", Vector3.new(0.5, 0.95, 1.1), at(1.12, 0.05, 0.1), LIGHT_LEATHER, fabric)
		add("Body", Vector3.new(0.54, 0.4, 1.16), at(1.13, 0.36, 0.1), LEATHER, fabric)
	end

	-- Head.
	local head = add("Head", Vector3.new(1.25, 1.25, 1.2), at(0, 0.7, 0), look.Skin)
	local face = Instance.new("Decal")
	face.Face = Enum.NormalId.Front
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head
	add("Head", Vector3.new(0.5, 0.3, 0.5), at(0, 0.02, 0), look.Skin)
	add("Head", Vector3.new(0.2, 0.2, 0.16), at(0, 0.68, -0.64), look.Skin:Lerp(Color3.fromRGB(190, 90, 70), 0.22))
	for _, side in { -1, 1 } do
		add("Head", Vector3.new(0.14, 0.32, 0.26), at(side * 0.68, 0.68, 0.02), look.Skin)
	end
	if look.HairStyle ~= "Bald" then
		add("Head", Vector3.new(1.42, 0.42, 1.38), at(0, 1.34, 0.04), look.Hair, fabric)
		add("Head", Vector3.new(1.42, 0.95, 0.34), at(0, 0.88, 0.58), look.Hair, fabric)
		add("Head", Vector3.new(1.3, 0.24, 0.16), at(0, 1.16, -0.62), look.Hair, fabric)
		for _, side in { -1, 1 } do
			local long = look.HairStyle == "Long"
			add(
				"Head",
				Vector3.new(0.18, if long then 1.25 else 0.5, 0.6),
				at(side * 0.7, if long then 0.62 else 1.02, 0.3),
				look.Hair,
				fabric
			)
		end
		if look.HairStyle == "Long" then
			add("Head", Vector3.new(1.3, 1.1, 0.36), at(0, 0.05, 0.6), look.Hair, fabric)
		elseif look.HairStyle == "Bun" then
			add("Head", Vector3.new(0.7, 0.7, 0.6), at(0, 1.35, 0.9), look.Hair, fabric)
		end
	end
	if look.Beard then
		add("Head", Vector3.new(1.1, 0.5, 0.24), at(0, 0.2, -0.6), look.Hair, fabric)
		add("Head", Vector3.new(0.7, 0.4, 0.2), at(0, -0.16, -0.6), look.Hair, fabric)
	end
	if look.Hat == "Straw" then
		add("Head", Vector3.new(2.6, 0.16, 2.6), at(0, 1.46, 0), STRAW, fabric)
		add("Head", Vector3.new(1.45, 0.65, 1.45), at(0, 1.82, 0), STRAW, fabric)
		add("Head", Vector3.new(1.52, 0.22, 1.52), at(0, 1.62, 0), look.Shirt, fabric)
	elseif look.Hat == "Cap" then
		add("Head", Vector3.new(1.55, 0.5, 1.55), at(0, 1.56, 0.06), look.Trousers, fabric)
		add("Head", Vector3.new(1.3, 0.14, 0.7), at(0, 1.36, -0.95), look.Trousers, fabric)
	elseif look.Hat == "Kerchief" then
		add("Head", Vector3.new(1.6, 0.35, 1.6), at(0, 1.56, 0.08), look.Shirt, fabric)
		add("Head", Vector3.new(1.6, 1.6, 0.35), at(0, 0.8, 0.78), look.Shirt, fabric)
		for _, side in { -1, 1 } do
			add("Head", Vector3.new(0.22, 1.6, 1.1), at(side * 0.76, 0.8, 0.3), look.Shirt, fabric)
		end
	elseif look.Hat == "Baker" then
		add("Head", Vector3.new(1.45, 0.4, 1.45), at(0, 1.58, 0), CREAM, fabric)
		add("Head", Vector3.new(1.8, 0.75, 1.8), at(0, 2.1, 0), CREAM, fabric)
	end

	-- Arms and legs.
	for _, side in { "Left", "Right" } do
		add(side .. "Arm", Vector3.new(0.78, 1, 0.86), at(0, -0.4, 0), look.Shirt, fabric)
		add(side .. "Elbow", Vector3.new(0.7, 0.6, 0.78), at(0, -0.25, 0), look.Shirt, fabric)
		add(side .. "Elbow", Vector3.new(0.78, 0.18, 0.86), at(0, -0.56, 0), look.Shirt:Lerp(CREAM, 0.6), fabric)
		add(side .. "Elbow", Vector3.new(0.6, 0.55, 0.66), at(0, -0.88, 0), look.Skin)
		add(side .. "Leg", Vector3.new(0.9, 1.05, 0.95), at(0, -0.45, 0), look.Trousers, fabric)
		add(side .. "Knee", Vector3.new(0.84, 0.5, 0.88), at(0, -0.15, 0), look.Trousers, fabric)
		add(side .. "Knee", Vector3.new(0.92, 0.62, 0.96), at(0, -0.64, 0), LEATHER)
		add(side .. "Knee", Vector3.new(0.94, 0.24, 1.3), at(0, -0.88, -0.18), LEATHER)
	end
	if look.Carry == "Basket" then
		add("LeftHang", Vector3.new(1, 0.6, 1.3), at(0, -0.9, 0), WOOD, Enum.Material.WoodPlanks)
		add("LeftHang", Vector3.new(0.12, 0.7, 1.1), at(0, -0.3, 0), WOOD, Enum.Material.Wood)
		add("LeftHang", Vector3.new(0.7, 0.3, 1), at(0, -0.55, 0), Color3.fromRGB(214, 90, 70), fabric)
	end

	-- Tools point away along -Z from where they are held.
	if look.Tool == "Hoe" or look.Tool == "Broom" then
		add("Tool", Vector3.new(0.2, 0.2, 4), at(0, 0, -1.5), WOOD, Enum.Material.Wood)
		if look.Tool == "Hoe" then
			add("Tool", Vector3.new(0.9, 0.8, 0.14), at(0, -0.35, -3.5), IRON, Enum.Material.Metal)
		else
			add("Tool", Vector3.new(1.1, 0.45, 1.2), at(0, 0, -3.7), STRAW, fabric)
		end
	elseif look.Tool == "Rod" then
		add("Tool", Vector3.new(0.14, 0.14, 7), at(0, 0, -2.8), WOOD, Enum.Material.Wood)
	elseif look.Tool == "Hammer" then
		add("Tool", Vector3.new(0.2, 0.2, 1.8), at(0, 0, -0.6), WOOD, Enum.Material.Wood)
		add("Tool", Vector3.new(0.5, 1, 0.5), at(0, 0, -1.4), IRON, Enum.Material.Metal)
	elseif look.Tool == "Mug" then
		add("Tool", Vector3.new(0.5, 0.6, 0.5), at(0, 0, -0.5), GOLD, Enum.Material.Metal)
	end
end

return VillagerBlocks
