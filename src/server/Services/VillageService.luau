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

local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local PickaxeService = require(script.Parent.PickaxeService)
local StationService = require(script.Parent.StationService)
local UpgradeService = require(script.Parent.UpgradeService)

local VillageService = {}

local PICKAXE_SCALE = 2.2 -- times the size players hold
local BACKPACK_SCALE = 1.15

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
	stand:ScaleTo(BACKPACK_SCALE)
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
			-- Pickaxe meshes take a moment to load, so don't hold up the server.
			task.spawn(if spot:GetAttribute("Kind") == "Pickaxe" then showPickaxe else showBackpack, spot)
		end
	end
end

return VillageService
