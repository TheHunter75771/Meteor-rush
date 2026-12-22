--!strict
--[[
	VillageService: opens the village shops for business.

	- Registers each shop counter as a station, so the server can check a
	  player is standing there before it sells anything.
	- Hangs the real pickaxes and backpacks in the shops, built by the same code
	  that builds the ones players use, so the displays always match.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local PickaxeService = require(script.Parent.PickaxeService)
local StationService = require(script.Parent.StationService)
local UpgradeService = require(script.Parent.UpgradeService)

local VillageService = {}

local PICKAXE_SCALE = 2.2 -- times the size players hold
local BACKPACK_SCALE = 1.6
local SHELF_DROP = 1.5 -- how far below its spot the shelf is, in studs
local BACKPACK_ROOM = 4.7 -- studs of height on the shelf

local function showPickaxe(spot: BasePart)
	local id = spot:GetAttribute("Id")
	local pickaxe = if typeof(id) == "string" then Pickaxes.get(id) else nil
	if pickaxe == nil then
		return
	end
	-- The head runs along the pickaxe's Z, so a quarter turn lays it along the wall.
	local cframe = spot.CFrame * CFrame.Angles(0, math.rad(90), 0) * CFrame.new(0, -0.6, 0)
	local model = PickaxeService.display(pickaxe, PICKAXE_SCALE, cframe)
	for _, light in model:GetDescendants() do
		if light:IsA("PointLight") then
			light:Destroy() -- a wall of glowing pickaxes would wash out the shop
		end
	end
	model:SetAttribute("ShopItem", "Pickaxe" .. pickaxe.Id)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- the menu copies it, so never half of it
	model.Parent = spot.Parent
end

local function showBackpack(spot: BasePart)
	local level = spot:GetAttribute("Level")
	if typeof(level) ~= "number" then
		return
	end
	-- A wooden stand shaped like a torso. The bag goes on its back (+Z), so the
	-- stand is turned round to show the bag to the customer.
	local stand = Instance.new("Model")
	stand.Name = "BackpackStand"
	stand.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- the menu copies it, so never half of it
	local torso = Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(1.8, 1.7, 0.9)
	torso.Color = Color3.fromRGB(150, 108, 68)
	torso.Material = Enum.Material.Wood
	torso.Anchored = true
	torso.CanCollide = false
	torso.CanQuery = false
	torso.CFrame = spot.CFrame * CFrame.Angles(0, math.pi, 0)
	torso.Parent = stand
	stand.PrimaryPart = torso
	stand.Parent = spot.Parent
	UpgradeService.putBackpackOn(stand, level)
	local mesh = stand:FindFirstChild("Mesh", true)
	if mesh then
		torso.Transparency = 1 -- the 3D bags stand up by themselves
	end
	-- Make it as big as fits, then set its bottom down on the shelf.
	local _, size = stand:GetBoundingBox()
	stand:ScaleTo(math.min(BACKPACK_SCALE, BACKPACK_ROOM / size.Y))
	local middle, scaled = stand:GetBoundingBox()
	local at, height = middle.Position, scaled.Y
	if mesh and mesh:IsA("BasePart") then
		at, height = mesh.Position, mesh.Size.Y -- the bag itself, in the middle of its base
	end
	local goal = Vector3.new(spot.Position.X, spot.Position.Y - SHELF_DROP + height / 2, spot.Position.Z)
	stand:PivotTo(stand:GetPivot() + goal - at)
	stand:SetAttribute("ShopItem", "Backpack" .. level) -- last, so the shop screen never sees it half built
end

-- A pickaxe wearing a skin, on show at the Skin Stall.
local function showSkin(spot: BasePart)
	local id, pickaxeId = spot:GetAttribute("Id"), spot:GetAttribute("Pickaxe")
	local size = spot:GetAttribute("Size")
	local skin = if typeof(id) == "string" then Cosmetics.skin(id) else nil
	local pickaxe = if typeof(pickaxeId) == "string" then Pickaxes.get(pickaxeId) else nil
	if skin and pickaxe then
		PickaxeService.display(pickaxe, if typeof(size) == "number" then size else 1, spot.CFrame, skin).Parent =
			spot.Parent
	end
end

function VillageService.init()
	for _, counter in CollectionService:GetTagged("ShopStation") do
		local id = counter:GetAttribute("Station")
		if counter:IsA("BasePart") and typeof(id) == "string" then
			StationService.register(id, counter)
		end
	end
	for _, spot in CollectionService:GetTagged("DisplaySpot") do
		if spot:IsA("BasePart") then
			-- The shop screen finds the spot and its item by this name (see ShopItems on the client).
			local kind = spot:GetAttribute("Kind")
			if kind == "Skin" then
				task.spawn(showSkin, spot)
				continue
			end
			spot:SetAttribute("ShopItem", `{kind}{spot:GetAttribute(if kind == "Pickaxe" then "Id" else "Level")}`)
			-- Pickaxe meshes take a moment to load, so don't hold up the server.
			task.spawn(if spot:GetAttribute("Kind") == "Pickaxe" then showPickaxe else showBackpack, spot)
		end
	end
end

return VillageService
