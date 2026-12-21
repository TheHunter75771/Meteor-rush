--!strict
--[[
	VillagerBody: a villager made from the pieces of scripts/make-villager-kit.py.

	The server puts one of each piece in ReplicatedStorage.VillagerKit. Each piece
	is one mesh without a texture that gets its color and material here, so the
	same few meshes make people who all look different.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local VillagerItems = require(ReplicatedStorage.Shared.VillagerItems)
local VillagerPieces = require(ReplicatedStorage.Shared.VillagerPieces)
local VillagerTypes = require(script.Parent.VillagerTypes)

local VillagerBody = {}

local ALONG = CFrame.Angles(0, math.rad(90), 0) -- points a round part along the tool
local BAMBOO = Color3.fromRGB(196, 158, 92)
local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)
local M = Enum.Material
local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.fromRGB(236, 233, 226)
local PUPIL = Color3.fromRGB(22, 18, 18)
local LINEN = Color3.fromRGB(222, 212, 192)
local BOOT = Color3.fromRGB(74, 53, 39)
local LEATHER = Color3.fromRGB(116, 80, 52)
local BRASS = Color3.fromRGB(190, 154, 84)
local STRAW = Color3.fromRGB(206, 178, 112)
local IRON = Color3.fromRGB(92, 94, 100)
local WOOD = Color3.fromRGB(134, 100, 68)
local WICKER = Color3.fromRGB(158, 120, 76)
local CORK = Color3.fromRGB(190, 146, 98)
local BLOOD = Color3.fromRGB(168, 62, 54) -- what makes lips and noses redder than the rest

function VillagerBody.rig(look: VillagerTypes.Look): VillagerTypes.Rig
	local woman = look.Torso == "Woman"
	return {
		Hips = 2.45,
		HipSide = 0.33 * look.Build,
		Thigh = 1.05,
		Shin = 1.05,
		Foot = 0.35,
		Shoulder = Vector3.new((if woman then 0.63 else 0.76) * look.Build, 1.4, 0.02),
		UpperArm = 0.78,
		Forearm = 0.9,
		Neck = 1.56,
	}
end

-- True once every piece has arrived on this device.
function VillagerBody.ready(): boolean
	local kit = ReplicatedStorage:FindFirstChild("VillagerKit")
	if kit == nil then
		return false
	end
	for piece in VillagerPieces do
		if kit:FindFirstChild(piece) == nil then
			return false
		end
	end
	return true
end

function VillagerBody.build(look: VillagerTypes.Look, addPart: VillagerTypes.AddPart)
	local kit = ReplicatedStorage:FindFirstChild("VillagerKit") :: Instance

	local function add(
		limb: string,
		piece: string,
		color: Color3,
		material: Enum.Material?,
		scale: Vector3?,
		offset: CFrame?,
		detail: boolean?
	): BasePart
		local info = VillagerPieces[piece]
		local by = scale or Vector3.one
		local p = (kit:FindFirstChild(piece) :: BasePart):Clone()
		p.Size = info.Size * by
		p.Color = color
		p.Material = material or M.Fabric
		p.CastShadow = not detail and info.Size.Magnitude > 1
		addPart(limb, p, (offset or CFrame.identity) * CFrame.new(info.Middle * by) * TURN, detail)
		return p
	end

	-- Puts a painted item in a hand. False if it isn't uploaded yet.
	local items = ReplicatedStorage:FindFirstChild("VillagerItems")
	local function hold(limb: string, name: string): boolean
		local original = items and items:FindFirstChild(name)
		if original == nil then
			return false
		end
		local p = (original :: MeshPart):Clone()
		addPart(limb, p, VillagerItems.fit(name, p), false)
		return true
	end

	-- A plain round part along the tool.
	local function round(limb: string, long: number, wide: number, at: CFrame, color: Color3, material: Enum.Material)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(long, wide, wide)
		p.Color = color
		p.Material = material
		p.CastShadow = false
		addPart(limb, p, at, true)
	end

	local woman = look.Torso == "Woman"
	local skin = M.SmoothPlastic
	local wide = Vector3.new(look.Build, 1, look.Build)
	local limb = 1 + (look.Build - 1) * 0.6
	local arms = Vector3.new(limb, 1, limb) * (if woman then Vector3.new(0.88, 1, 0.88) else Vector3.one)
	local legs = Vector3.new(limb, 1, limb)
	-- Bibs and straps are made to fit the wider torso.
	local fitted = if woman then wide * Vector3.new(0.84, 1, 0.94) else wide

	-- Legs.
	add("Hips", "Hips", look.Trousers, nil, wide)
	for _, side in { "Left", "Right" } do
		if not look.Dress then
			add(side .. "Leg", "Thigh", look.Trousers, nil, legs)
		end
		add(side .. "Knee", "Shin", if look.Dress then look.Trousers:Lerp(BLACK, 0.45) else look.Trousers, nil, legs)
		add(side .. "Foot", "Boot", BOOT, M.Leather)
	end
	if look.Dress then
		add("Hips", "Skirt", look.Trousers, nil, wide)
	end

	-- Upper body.
	add("Body", if woman then "TorsoWoman" else "TorsoMan", look.Shirt, nil, wide)
	add("Body", "Collar", look.Shirt:Lerp(LINEN, 0.55), nil, fitted)
	if look.Vest then
		add("Body", if woman then "VestWoman" else "VestMan", look.Vest, nil, wide)
	end
	if not woman and not look.Apron then
		add("Body", "Buttons", LINEN, skin, wide, nil, true)
	end
	if look.Suspenders then
		add("Body", "Suspenders", LEATHER, M.Leather, wide)
	end
	if look.Apron then
		local cloth = if look.LeatherApron then M.Leather else M.Fabric
		add("Body", "ApronBib", look.Apron, cloth, fitted)
		add("Hips", if look.Dress then "ApronLong" else "ApronShort", look.Apron, cloth, wide)
	elseif not look.Vest then
		add("Hips", "Belt", BOOT, M.Leather, wide)
		add("Hips", "Buckle", BRASS, M.Metal, wide, nil, true)
	end
	if look.Shawl then
		add("Body", "Shawl", look.Shawl, nil, fitted)
	elseif look.Scarf then
		add("Body", "Scarf", look.Accent, nil, fitted)
	end
	if look.Carry == "Satchel" then
		add("Body", "SatchelStrap", LEATHER, M.Leather, fitted)
		add("Hips", "Satchel", LEATHER, M.Leather, nil, CFrame.new((look.Build - 1) * 0.7, 0, 0))
	end

	-- Arms. A hand that holds something is a fist.
	local grips = {
		Left = look.Carry == "Basket" or look.Tool == "Hoe" or look.Tool == "Broom" or look.Tool == "Rod",
		Right = look.Tool ~= nil,
	}
	for _, side in { "Left", "Right" } do
		add(side .. "Arm", "UpperArm", look.Shirt, nil, arms)
		if look.Rolled then
			add(side .. "Elbow", "Forearm", look.Skin, skin, arms)
			add(side .. "Elbow", "SleeveRoll", look.Shirt:Lerp(LINEN, 0.2), nil, arms)
		else
			add(side .. "Elbow", "Sleeve", look.Shirt, nil, arms)
		end
		local hand = "Hand" .. (if grips[side] then "Grip" else "Open") .. side:sub(1, 1)
		add(side .. "Elbow", hand, look.Skin, skin, nil, CFrame.new(0, -0.71, 0))
	end

	-- Head. Every face shares the same eyes, so the pieces fit them all.
	local big = Vector3.one * look.HeadScale
	add("Head", "Head" .. look.Head, look.Skin, skin, big)
	add("Head", "EyeWhites", WHITE, skin, big, nil, true)
	add("Head", "Iris", look.Eyes, skin, big, nil, true)
	add("Head", "Pupils", PUPIL, skin, big, nil, true)
	add("Head", "EyeShine", Color3.new(1, 1, 1), M.Neon, big, nil, true)
	if woman or look.Head == "Child" then
		add("Head", "Lashes", PUPIL, skin, big, nil, true)
	end
	add("Head", "Eyelids", look.Skin:Lerp(BLOOD, 0.06), skin, big, nil, true)
	local man = look.Head == "Man" or look.Head == "Broad" or (look.Head == "Old" and not woman)
	add("Head", if man then "BrowsThick" else "Brows", look.Hair:Lerp(BLACK, 0.2), skin, big, nil, true)
	add(
		"Head",
		if man then "MouthWide" else "Mouth",
		look.Skin:Lerp(BLOOD, if woman then 0.5 else 0.32):Lerp(BLACK, 0.12),
		skin,
		big,
		nil,
		true
	)
	if look.HairStyle ~= "Bald" then
		add("Head", "Hair" .. look.HairStyle, look.Hair, skin, big)
	end
	if look.Beard then
		add("Head", if look.Beard == "Moustache" then "Moustache" else "Beard" .. look.Beard, look.Hair, skin, big)
	end
	if look.Hat == "Straw" then
		add("Head", "HatStraw", STRAW, nil, big)
		add("Head", "HatBand", look.Accent, nil, big, nil, true)
	elseif look.Hat == "Cap" then
		add("Head", "HatCap", look.Accent, nil, big)
	elseif look.Hat == "Baker" then
		add("Head", "HatBaker", LINEN, nil, big)
	elseif look.Hat == "Kerchief" then
		add("Head", "Kerchief", look.Accent, nil, big)
	end

	-- Things they hold.
	if look.Carry == "Basket" and not hold("LeftHang", "ShoppingBasket") then
		add("LeftHang", "HandBasket", WICKER, M.Wood)
		add("LeftHang", "BasketGoods", Color3.fromRGB(172, 58, 44), skin)
	end
	if look.Tool and look.Tool ~= "Rod" and hold("Tool", look.Tool) then
		return
	end
	if look.Tool == "Hoe" then
		add("Tool", "Staff", WOOD, M.Wood)
		add("Tool", "HoeBlade", IRON, M.Metal)
	elseif look.Tool == "Broom" then
		add("Tool", "Staff", WOOD, M.Wood)
		add("Tool", "BroomStraw", STRAW, M.Wood)
		add("Tool", "BroomTies", LEATHER, nil, nil, nil, true)
	elseif look.Tool == "Rod" then
		add("Tool", "Rod", BAMBOO, M.SmoothPlastic)
		-- Cork above and below the hands, and a brass reel under the rod.
		round("Tool", 0.95, 0.17, CFrame.new(0, 0, 0.15) * ALONG, CORK, M.Sand)
		round("Tool", 0.1, 0.19, CFrame.new(0, 0, -0.36) * ALONG, BRASS, M.Metal)
		round("Tool", 0.14, 0.24, CFrame.new(0, -0.22, -0.62), LINEN, M.Fabric)
		for _, x in { -0.09, 0.09 } do
			round("Tool", 0.03, 0.34, CFrame.new(x, -0.22, -0.62), BRASS, M.Metal)
		end
		round("Tool", 0.12, 0.05, CFrame.new(0.16, -0.33, -0.62), IRON, M.Metal)
	elseif look.Tool == "Hammer" then
		add("Tool", "HammerHandle", WOOD, M.Wood)
		add("Tool", "HammerHead", IRON, M.Metal)
	elseif look.Tool == "Mug" then
		add("Tool", "Mug", WOOD, M.Wood)
		add("Tool", "MugFoam", Color3.fromRGB(240, 230, 206), skin, nil, nil, true)
	end
end

return VillagerBody
