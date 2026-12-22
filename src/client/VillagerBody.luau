--!strict
--[[
	VillagerBody: a villager made from the pieces of scripts/make-villager-kit.py.

	The server puts one of each piece in ReplicatedStorage.VillagerKit. Each piece
	is one mesh without a texture that gets its color and material here, so the
	same few meshes make people who all look different.

	Pieces named Trim... are extras: stripes, stitches, laces and so on. They are
	left out if they aren't uploaded yet, and hidden far away. Only the patterns in
	PATTERNS stay as long as the eyes do; the rest can't be made out sooner.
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
local CLOTH = M.Plaster -- a fine, dull weave. Fabric turns every color nearly black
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
local SOLE = Color3.fromRGB(46, 34, 28)
local LACE = Color3.fromRGB(178, 146, 102)
local NAIL = Color3.fromRGB(246, 214, 200)
local FRECKLE = Color3.fromRGB(140, 74, 40)
local BLOOD = Color3.fromRGB(168, 62, 54) -- what makes lips and noses redder than the rest

local PATTERNS = {
	TrimStripeMan = true,
	TrimStripeWoman = true,
	TrimStripeUpperArm = true,
	TrimStripeSleeve = true,
	TrimCheckMan = true,
	TrimCheckWoman = true,
	TrimCheckUpperArm = true,
	TrimCheckSleeve = true,
	TrimPatch = true,
	TrimSkirt = true,
	TrimPetticoat = true,
	TrimApronLong = true,
	TrimApronShort = true,
	TrimShawl = true,
	TrimScarf = true,
	TrimCap = true,
	TrimKerchief = true,
	TrimFeather = true,
}

-- Stripes are light on dark cloth and dark on light cloth.
local function patternColor(cloth: Color3): Color3
	local _, _, value = cloth:ToHSV()
	return if value > 0.62 then cloth:Lerp(Color3.fromRGB(96, 62, 50), 0.5) else cloth:Lerp(LINEN, 0.5)
end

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
	return #kit:GetChildren() >= (kit:GetAttribute("Pieces") :: number? or math.huge)
end

-- These lie so close to the body that their shadow falls inside its shadow.
local IN_BODY_SHADOW: { [string]: boolean } = {
	ApronBib = true,
	BasketGoods = true,
	Belt = true,
	Collar = true,
	Hips = true,
	Moustache = true,
	SatchelStrap = true,
	Scarf = true,
	SleeveRoll = true,
	Suspenders = true,
	VestMan = true,
	VestWoman = true,
}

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
		p.Material = material or CLOTH
		p.CastShadow = not detail and info.Size.Magnitude > 1 and not IN_BODY_SHADOW[piece]
		local fine = detail and piece:sub(1, 4) == "Trim" and not PATTERNS[piece]
		addPart(limb, p, (offset or CFrame.identity) * CFrame.new(info.Middle * by) * TURN, detail, fine)
		return p
	end

	-- Something small in a color of its own on top of another piece.
	local function trim(
		limb: string,
		piece: string,
		color: Color3,
		material: Enum.Material?,
		scale: Vector3?,
		offset: CFrame?
	)
		if kit:FindFirstChild("Trim" .. piece) then
			add(limb, "Trim" .. piece, color, material, scale, offset, true)
		end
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

	local sex = if woman then "Woman" else "Man"
	local thread = look.Shirt:Lerp(BLACK, 0.4)
	local legThread = look.Trousers:Lerp(LINEN, 0.55)
	local print = if look.Pattern then patternColor(look.Shirt) else look.Shirt

	-- Legs.
	add("Hips", "Hips", look.Trousers, nil, wide)
	if not look.Dress then
		trim("Hips", "Hips", legThread, nil, wide)
	end
	for _, side in { "Left", "Right" } do
		if not look.Dress then
			add(side .. "Leg", "Thigh", look.Trousers, nil, legs)
			trim(side .. "Leg", "Thigh", legThread, nil, legs)
			trim(side .. "Knee", "Shin", legThread, nil, legs)
			if look.Patch == side then
				trim(side .. "Leg", "Patch", look.Accent:Lerp(LINEN, 0.15), nil, legs)
				trim(side .. "Leg", "PatchStitch", LINEN, nil, legs)
			end
		end
		add(side .. "Knee", "Shin", if look.Dress then look.Trousers:Lerp(BLACK, 0.45) else look.Trousers, nil, legs)
		add(side .. "Foot", "Boot", BOOT, M.Leather)
		trim(side .. "Foot", "Sole", SOLE, M.Leather)
		trim(side .. "Foot", "Laces", LACE, nil)
	end
	if look.Dress then
		add("Hips", "Skirt", look.Trousers, nil, wide)
		trim("Hips", "Skirt", look.Accent:Lerp(LINEN, 0.35), nil, wide)
		trim("Hips", "Petticoat", LINEN, nil, wide)
	end

	-- Upper body.
	add("Body", if woman then "TorsoWoman" else "TorsoMan", look.Shirt, nil, wide)
	if look.Pattern then
		trim("Body", "Stripe" .. sex, print, nil, wide)
		if look.Pattern == "Check" then
			trim("Body", "Check" .. sex, print:Lerp(look.Shirt, 0.35), nil, wide)
		end
	end
	trim("Body", "Seam" .. sex, thread, nil, wide)
	add("Body", "Collar", look.Shirt:Lerp(LINEN, 0.55), nil, fitted)
	if look.Vest then
		add("Body", if woman then "VestWoman" else "VestMan", look.Vest, nil, wide)
		if not woman then
			trim("Body", "VestMan", look.Vest:Lerp(BLACK, 0.35), nil, wide)
			trim("Body", "VestButtons", BRASS, M.Metal, wide)
		end
	end
	if not woman and not look.Apron then
		add("Body", "Buttons", LINEN, skin, wide, nil, true)
		if not (look.Vest or look.Shawl) then
			trim("Body", "Pocket", look.Shirt:Lerp(BLACK, 0.1), nil, wide)
			trim("Body", "PocketStitch", look.Shirt:Lerp(LINEN, 0.6), nil, wide)
		end
	end
	if woman and not (look.Shawl or look.Scarf) and look.Necklace then
		trim("Body", "Necklace", look.Accent, skin, wide)
	end
	if look.Suspenders then
		add("Body", "Suspenders", LEATHER, M.Leather, wide)
		trim("Body", "Braces", BRASS, M.Metal, wide)
	end
	if look.Apron then
		local cloth = if look.LeatherApron then M.Leather else CLOTH
		add("Body", "ApronBib", look.Apron, cloth, fitted)
		add("Hips", if look.Dress then "ApronLong" else "ApronShort", look.Apron, cloth, wide)
		local seam = if look.LeatherApron then STRAW else look.Apron:Lerp(BLACK, 0.45)
		trim("Body", "Bib", seam, nil, fitted)
		if look.LeatherApron then
			trim("Body", "Rivets", BRASS, M.Metal, fitted)
		end
		local band = if look.LeatherApron then look.Apron:Lerp(BLACK, 0.35) else look.Accent
		trim("Hips", if look.Dress then "ApronLong" else "ApronShort", band, nil, wide)
	elseif not look.Vest then
		add("Hips", "Belt", BOOT, M.Leather, wide)
		add("Hips", "Buckle", BRASS, M.Metal, wide, nil, true)
		if not look.Dress then
			trim("Hips", "BeltLoops", look.Trousers:Lerp(BLACK, 0.12), nil, wide)
		end
	end
	if look.Shawl then
		add("Body", "Shawl", look.Shawl, nil, fitted)
		trim("Body", "Shawl", look.Shawl:Lerp(LINEN, 0.6), nil, fitted)
	elseif look.Scarf then
		add("Body", "Scarf", look.Accent, nil, fitted)
		trim("Body", "Scarf", look.Accent:Lerp(LINEN, 0.6), nil, fitted)
	end
	if look.Carry == "Satchel" then
		add("Body", "SatchelStrap", LEATHER, M.Leather, fitted)
		local out = CFrame.new((look.Build - 1) * 0.7, 0, 0)
		add("Hips", "Satchel", LEATHER, M.Leather, nil, out)
		trim("Hips", "Satchel", STRAW, nil, nil, out)
		trim("Hips", "SatchelBuckle", BRASS, M.Metal, nil, out)
	end

	-- Arms. A hand that holds something is a fist.
	local grips = {
		Left = look.Carry == "Basket" or look.Tool == "Hoe" or look.Tool == "Broom" or look.Tool == "Rod",
		Right = look.Tool ~= nil,
	}
	for _, side in { "Left", "Right" } do
		add(side .. "Arm", "UpperArm", look.Shirt, nil, arms)
		if look.Pattern then
			trim(side .. "Arm", "StripeUpperArm", print, nil, arms)
			if look.Pattern == "Check" then
				trim(side .. "Arm", "CheckUpperArm", print:Lerp(look.Shirt, 0.35), nil, arms)
			end
		end
		if look.Rolled then
			add(side .. "Elbow", "Forearm", look.Skin, skin, arms)
			add(side .. "Elbow", "SleeveRoll", look.Shirt:Lerp(LINEN, 0.2), nil, arms)
		else
			add(side .. "Elbow", "Sleeve", look.Shirt, nil, arms)
			trim(side .. "Elbow", "Cuff", thread, nil, arms)
			if look.Pattern then
				trim(side .. "Elbow", "StripeSleeve", print, nil, arms)
				if look.Pattern == "Check" then
					trim(side .. "Elbow", "CheckSleeve", print:Lerp(look.Shirt, 0.35), nil, arms)
				end
			end
		end
		local pose = (if grips[side] then "Grip" else "Open") .. side:sub(1, 1)
		add(side .. "Elbow", "Hand" .. pose, look.Skin, skin, nil, CFrame.new(0, -0.71, 0))
		trim(side .. "Elbow", "Nails" .. pose, look.Skin:Lerp(NAIL, 0.4), skin, nil, CFrame.new(0, -0.71, 0))
	end

	-- Head. Every face shares the same eyes, so the pieces fit them all.
	local big = Vector3.one * look.HeadScale
	add("Head", "Head" .. look.Head, look.Skin, skin, big)
	add("Head", "EyeWhites", WHITE, skin, big, nil, true)
	add("Head", "Iris", look.Eyes, skin, big, nil, true)
	trim("Head", "Iris", look.Eyes:Lerp(BLACK, 0.5), skin, big)
	add("Head", "Pupils", PUPIL, skin, big, nil, true)
	add("Head", "EyeShine", Color3.new(1, 1, 1), M.Neon, big, nil, true)
	if woman or look.Head == "Child" then
		add("Head", "Lashes", PUPIL, skin, big, nil, true)
	else
		add("Head", "Lashes", look.Skin:Lerp(BLACK, 0.55), skin, big, nil, true)
	end
	if look.Freckles then
		trim("Head", "Freckles", look.Skin:Lerp(FRECKLE, 0.45), skin, big)
	end
	if look.Earrings then
		trim("Head", "Earrings", BRASS, M.Metal, big)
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
	trim("Head", "MouthLine", look.Skin:Lerp(BLOOD, 0.4):Lerp(BLACK, 0.55), skin, big)
	if look.HairStyle ~= "Bald" then
		add("Head", "Hair" .. look.HairStyle, look.Hair, skin, big)
	end
	if look.Beard then
		add("Head", if look.Beard == "Moustache" then "Moustache" else "Beard" .. look.Beard, look.Hair, skin, big)
	end
	if look.Hat == "Straw" then
		add("Head", "HatStraw", STRAW, nil, big)
		trim("Head", "Straw", STRAW:Lerp(BOOT, 0.4), nil, big)
		add("Head", "HatBand", look.Accent, nil, big, nil, true)
		if look.Feather then
			trim("Head", "Feather", look.Feather, nil, big)
		end
	elseif look.Hat == "Cap" then
		add("Head", "HatCap", look.Accent, nil, big)
		trim("Head", "Cap", look.Accent:Lerp(LINEN, 0.4), nil, big)
	elseif look.Hat == "Baker" then
		add("Head", "HatBaker", LINEN, nil, big)
	elseif look.Hat == "Kerchief" then
		add("Head", "Kerchief", look.Accent, nil, big)
		trim("Head", "Kerchief", LINEN, nil, big)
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
		round("Tool", 0.14, 0.24, CFrame.new(0, -0.22, -0.62), LINEN, CLOTH)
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
