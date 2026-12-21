--!strict
--[[
	Villager: a blocky person made from parts, with elbows and knees.

	Drawn only on this player's device, so villagers cost the server nothing.
	Call pose() to put one somewhere and bend its limbs.
]]

local Workspace = game:GetService("Workspace")

local Villager = {}

export type Look = {
	Shirt: Color3,
	Trousers: Color3,
	Skin: Color3,
	Hair: Color3,
	HairStyle: "Short" | "Long" | "Bun" | "Bald",
	Hat: ("Straw" | "Cap" | "Hood" | "Chef")?,
	Beard: boolean?,
	Dress: boolean?, -- a long skirt instead of trousers
	Vest: Color3?,
	Apron: boolean?,
	Scarf: Color3?,
	Carry: ("Satchel" | "Basket")?,
	Tool: ("Hoe" | "Broom" | "Rod" | "Hammer" | "Mug")?, -- held in the right hand
	Scale: number?, -- 1 = grown-up, about 0.65 = child
}

export type Villager = {
	model: Model,
	scale: number,
	parts: { BasePart },
	offsets: { CFrame }, -- where each part sits on its limb
	limbs: { string }, -- which limb each part belongs to
}

-- How a villager is standing. Angles are in radians; positive swings a limb
-- forward. Elbows bend up with positive angles, knees bend back with negative.
export type Pose = {
	Lean: number?, -- whole upper body forward
	Turn: number?, -- upper body left or right
	HeadTurn: number?,
	HeadNod: number?,
	LeftArm: number?,
	RightArm: number?,
	LeftOut: number?, -- arm raised sideways
	RightOut: number?,
	LeftElbow: number?,
	RightElbow: number?,
	LeftLeg: number?,
	RightLeg: number?,
	LeftKnee: number?,
	RightKnee: number?,
	Lift: number?, -- studs up (for a walking bob, a jump or a seat)
}

local LEATHER = Color3.fromRGB(62, 42, 30)
local LIGHT_LEATHER = Color3.fromRGB(134, 90, 54)
local GOLD = Color3.fromRGB(226, 184, 84)
local STRAW = Color3.fromRGB(222, 190, 104)
local CREAM = Color3.fromRGB(240, 232, 212)
local IRON = Color3.fromRGB(96, 98, 108)
local WOOD = Color3.fromRGB(140, 98, 60)

function Villager.new(look: Look, parent: Instance): Villager
	local model = Instance.new("Model")
	model.Name = "Villager"
	local scale = look.Scale or 1
	local villager: Villager = { model = model, scale = scale, parts = {}, offsets = {}, limbs = {} }
	local fabric = Enum.Material.Fabric
	local smooth = Enum.Material.SmoothPlastic

	local function add(limb: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = limb
		p.Size = size * scale
		p.Color = color
		p.Material = material or smooth
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = size.X * size.Y * size.Z > 0.6
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		table.insert(villager.parts, p)
		table.insert(villager.offsets, CFrame.new(offset.Position * scale) * offset.Rotation)
		table.insert(villager.limbs, limb)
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
		add("Body", Vector3.new(2.05, 0.8, 1.2), at(0, -0.25, 0), look.Trousers, fabric)
		add("Body", Vector3.new(2.3, 0.75, 1.5), at(0, -0.95, 0), look.Trousers, fabric)
		add("Body", Vector3.new(2.36, 0.14, 1.56), at(0, -1.28, 0), look.Trousers:Lerp(CREAM, 0.5), fabric)
	end
	if look.Apron then
		add("Body", Vector3.new(1.3, 1.3, 0.1), at(0, 1.05, -0.54), CREAM, fabric)
		add("Body", Vector3.new(1.6, 1.2, 0.1), at(0, -0.3, if look.Dress then -0.82 else -0.56), CREAM, fabric)
		add("Body", Vector3.new(0.7, 0.4, 0.06), at(0, 0.9, -0.62), CREAM:Lerp(Color3.new(), 0.12), fabric)
	end
	if look.Scarf then
		add("Body", Vector3.new(1.4, 0.45, 1.25), at(0, 2.05, 0), look.Scarf, fabric)
		add("Body", Vector3.new(0.45, 1.2, 0.14), at(0.35, 1.4, -0.6), look.Scarf, fabric)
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
	elseif look.Hat == "Hood" then
		add("Head", Vector3.new(1.6, 0.35, 1.6), at(0, 1.56, 0.08), look.Shirt, fabric)
		add("Head", Vector3.new(1.6, 1.6, 0.35), at(0, 0.8, 0.78), look.Shirt, fabric)
		for _, side in { -1, 1 } do
			add("Head", Vector3.new(0.22, 1.6, 1.1), at(side * 0.76, 0.8, 0.3), look.Shirt, fabric)
		end
	elseif look.Hat == "Chef" then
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
		add("LeftElbow", Vector3.new(1.3, 0.7, 1.7), at(-0.1, -1.7, 0), WOOD, Enum.Material.WoodPlanks)
		add("LeftElbow", Vector3.new(0.12, 0.7, 1.3), at(-0.1, -1.15, 0), WOOD, Enum.Material.Wood)
		add("LeftElbow", Vector3.new(0.9, 0.4, 1.2), at(-0.1, -1.3, 0), Color3.fromRGB(214, 90, 70), fabric)
	end

	-- Tools stick out forward (-Z) from the right hand.
	local hand = at(0, -0.95, 0)
	if look.Tool == "Hoe" or look.Tool == "Broom" then
		-- Tipped down, so the far end reaches the ground.
		hand *= CFrame.Angles(if look.Tool == "Hoe" then -0.47 else -0.8, 0, 0)
		add("RightElbow", Vector3.new(0.22, 0.22, 6), hand * at(0, 0, -1.4), WOOD, Enum.Material.Wood)
		if look.Tool == "Hoe" then
			add("RightElbow", Vector3.new(1, 0.95, 0.16), hand * at(0, -0.4, -4.3), IRON, Enum.Material.Metal)
		else
			add("RightElbow", Vector3.new(1.3, 0.5, 1.4), hand * at(0, 0, -4.8), STRAW, fabric)
		end
	elseif look.Tool == "Rod" then
		add("RightElbow", Vector3.new(0.16, 0.16, 7), hand * at(0, 0, -3.2), WOOD, Enum.Material.Wood)
		add("RightElbow", Vector3.new(0.04, 5.4, 0.04), hand * at(0, -2.7, -6.7), CREAM, fabric)
	elseif look.Tool == "Hammer" then
		add("RightElbow", Vector3.new(0.22, 0.22, 2.2), hand * at(0, 0, -0.8), WOOD, Enum.Material.Wood)
		add("RightElbow", Vector3.new(0.55, 1.1, 0.55), hand * at(0, 0, -1.9), IRON, Enum.Material.Metal)
	elseif look.Tool == "Mug" then
		add("RightElbow", Vector3.new(0.5, 0.6, 0.5), hand * at(0, 0, -0.5), GOLD, Enum.Material.Metal)
	end

	model.Parent = parent
	return villager
end

-- Stands a villager on `ground`, facing its -Z.
function Villager.pose(villager: Villager, ground: CFrame, pose: Pose)
	local s = villager.scale
	local function joint(x: number, y: number, z: number): CFrame
		return CFrame.new(x * s, y * s, z * s)
	end
	local hips = ground * joint(0, 2 + (pose.Lift or 0), 0)
	local body = hips * CFrame.Angles(-(pose.Lean or 0), pose.Turn or 0, 0)
	local leftArm = body * joint(-1.33, 1.8, 0) * CFrame.Angles(pose.LeftArm or 0, 0, -(pose.LeftOut or 0))
	local rightArm = body * joint(1.33, 1.8, 0) * CFrame.Angles(pose.RightArm or 0, 0, pose.RightOut or 0)
	local leftLeg = hips * joint(-0.5, 0, 0) * CFrame.Angles(pose.LeftLeg or 0, 0, 0)
	local rightLeg = hips * joint(0.5, 0, 0) * CFrame.Angles(pose.RightLeg or 0, 0, 0)
	local joints: { [string]: CFrame } = {
		Body = body,
		Head = body * joint(0, 2, 0) * CFrame.Angles(-(pose.HeadNod or 0), pose.HeadTurn or 0, 0),
		LeftArm = leftArm,
		RightArm = rightArm,
		LeftElbow = leftArm * joint(0, -0.85, 0) * CFrame.Angles(pose.LeftElbow or 0.12, 0, 0),
		RightElbow = rightArm * joint(0, -0.85, 0) * CFrame.Angles(pose.RightElbow or 0.12, 0, 0),
		LeftLeg = leftLeg,
		RightLeg = rightLeg,
		LeftKnee = leftLeg * joint(0, -1, 0) * CFrame.Angles(pose.LeftKnee or 0, 0, 0),
		RightKnee = rightLeg * joint(0, -1, 0) * CFrame.Angles(pose.RightKnee or 0, 0, 0),
	}
	local cframes: { CFrame } = {}
	for i, limb in villager.limbs do
		cframes[i] = joints[limb] * villager.offsets[i]
	end
	Workspace:BulkMoveTo(villager.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return Villager
