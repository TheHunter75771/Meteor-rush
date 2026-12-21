--!strict
--[[
	Villager: a simple blocky person made from parts.

	Drawn only on this player's device, so villagers cost the server nothing.
	Call pose() to put one somewhere with its arms and legs mid-stride.
]]

local Workspace = game:GetService("Workspace")

local Villager = {}

export type Look = {
	Shirt: Color3,
	Trousers: Color3,
	Skin: Color3,
	Hair: Color3,
	Hat: boolean,
	Apron: boolean,
}

export type Villager = {
	model: Model,
	parts: { BasePart },
	offsets: { CFrame }, -- where each part sits on its limb
	limbs: { string }, -- which limb each part belongs to
}

-- Where each limb swings from, above the ground.
local JOINTS: { [string]: CFrame } = {
	Body = CFrame.new(0, 2, 0),
	Head = CFrame.new(0, 4, 0),
	LeftArm = CFrame.new(-1.35, 3.8, 0),
	RightArm = CFrame.new(1.35, 3.8, 0),
	LeftLeg = CFrame.new(-0.5, 2, 0),
	RightLeg = CFrame.new(0.5, 2, 0),
}

function Villager.new(look: Look, parent: Instance): Villager
	local model = Instance.new("Model")
	model.Name = "Villager"
	local villager: Villager = { model = model, parts = {}, offsets = {}, limbs = {} }

	local function add(limb: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = limb
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		table.insert(villager.parts, p)
		table.insert(villager.offsets, offset)
		table.insert(villager.limbs, limb)
		return p
	end

	local fabric = Enum.Material.Fabric
	add("Body", Vector3.new(1.9, 2, 1), CFrame.new(0, 1, 0), look.Shirt, fabric)
	add("Body", Vector3.new(1.96, 0.3, 1.06), CFrame.new(0, 0.15, 0), Color3.fromRGB(62, 42, 30), fabric)
	if look.Apron then
		add("Body", Vector3.new(1.4, 2.2, 0.12), CFrame.new(0, 0.7, -0.54), Color3.fromRGB(238, 228, 206), fabric)
	end
	local head = add("Head", Vector3.new(1.25, 1.25, 1.25), CFrame.new(0, 0.65, 0), look.Skin)
	local face = Instance.new("Decal")
	face.Face = Enum.NormalId.Front
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head
	add("Head", Vector3.new(1.4, 0.45, 1.4), CFrame.new(0, 1.3, 0.05), look.Hair, fabric)
	add("Head", Vector3.new(1.4, 1, 0.35), CFrame.new(0, 0.85, 0.58), look.Hair, fabric)
	if look.Hat then
		local straw = Color3.fromRGB(222, 190, 104)
		add("Head", Vector3.new(2.5, 0.2, 2.5), CFrame.new(0, 1.45, 0), straw, fabric)
		add("Head", Vector3.new(1.4, 0.6, 1.4), CFrame.new(0, 1.8, 0), straw, fabric)
	end
	for _, side in { "Left", "Right" } do
		add(side .. "Arm", Vector3.new(0.75, 1.4, 0.85), CFrame.new(0, -0.6, 0), look.Shirt, fabric)
		add(side .. "Arm", Vector3.new(0.65, 0.7, 0.75), CFrame.new(0, -1.6, 0), look.Skin)
		add(side .. "Leg", Vector3.new(0.9, 1.6, 0.95), CFrame.new(0, -0.8, 0), look.Trousers, fabric)
		add(side .. "Leg", Vector3.new(0.95, 0.4, 1.2), CFrame.new(0, -1.8, -0.1), Color3.fromRGB(62, 42, 30))
	end

	model.Parent = parent
	return villager
end

-- `ground` is where the villager stands, -Z facing forward. `swing` is the arm
-- and leg angle in radians. `wave` (0 to 1) raises the right arm.
function Villager.pose(villager: Villager, ground: CFrame, swing: number, wave: number, time: number)
	local angles: { [string]: CFrame } = {
		Body = CFrame.new(),
		Head = CFrame.Angles(math.sin(time * 0.7) * 0.05, math.sin(time * 0.5) * 0.25, 0),
		LeftArm = CFrame.Angles(swing, 0, 0),
		RightArm = CFrame.Angles(-swing, 0, wave * (2.5 + math.sin(time * 9) * 0.3)),
		LeftLeg = CFrame.Angles(-swing, 0, 0),
		RightLeg = CFrame.Angles(swing, 0, 0),
	}
	local cframes = table.create(#villager.parts)
	for i, limb in villager.limbs do
		cframes[i] = ground * JOINTS[limb] * angles[limb] * villager.offsets[i]
	end
	Workspace:BulkMoveTo(villager.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return Villager
