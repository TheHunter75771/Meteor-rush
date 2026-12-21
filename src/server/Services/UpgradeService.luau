--!strict
--[[
	UpgradeService: buying upgrades and showing them in the world.

	- BuyUpgrade (RemoteFunction): the client asks for an upgrade id. The
	  server checks the id is real, the upgrade isn't maxed, and the player
	  can afford the next level. The client never sets Coins or levels.
	- A backpack model on every character that grows and glows as the
	  Backpack upgrade goes up, so other players can see your progress.
	- Extra machinery on each refinery for its Speed and Storage levels.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local RefineryService = require(script.Parent.RefineryService)
local MapService = require(script.Parent.MapService)
local StationService = require(script.Parent.StationService)

local UpgradeService = {}

local BACKPACK_NAME = "BackpackModel"
local EXTRAS_NAME = "RefineryExtras"

local function newPart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	cframe: CFrame,
	parent: Instance,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.CFrame = cframe
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Backpack on the character ---------------------------------------------------

local function buildBackpack(character: Model, level: number)
	local old = character:FindFirstChild(BACKPACK_NAME)
	if old then
		if old:GetAttribute("Level") == level then
			return
		end
		old:Destroy()
	end
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if torso == nil or not torso:IsA("BasePart") then
		return
	end

	local maxLevel = Upgrades.maxLevel("Backpack")
	local t = (level - 1) / math.max(1, maxLevel - 1) -- 0 at start, 1 when maxed
	local scale = 1 + t * 0.7
	local glow = Config.Upgrades.Backpack.Color

	local model = Instance.new("Model")
	model.Name = BACKPACK_NAME
	model:SetAttribute("Level", level)

	-- Everything is placed relative to the back of the torso, then welded.
	local back = torso.CFrame * CFrame.new(0, 0.1, torso.Size.Z / 2 + 0.55 * scale)
	local parts: { Part } = {}
	local function add(
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		offset: CFrame,
		shape: Enum.PartType?
	)
		local p = newPart(name, size, color, material, back * offset, model, shape)
		table.insert(parts, p)
		return p
	end

	local bodyColor = Color3.fromRGB(70, 75, 95):Lerp(Color3.fromRGB(45, 40, 70), t)
	add("Body", Vector3.new(1.5, 1.8, 0.9) * scale, bodyColor, Enum.Material.Fabric, CFrame.new())
	add(
		"Lid",
		Vector3.new(1.6, 0.35, 1.0) * scale,
		bodyColor:Lerp(Color3.new(0, 0, 0), 0.2),
		Enum.Material.Fabric,
		CFrame.new(0, 0.95 * scale, 0)
	)
	-- A glass window showing the ore inside; it glows brighter with each level.
	local window = add(
		"OreWindow",
		Vector3.new(1.0, 1.0, 0.1) * scale,
		glow,
		if level >= 3 then Enum.Material.Neon else Enum.Material.Glass,
		CFrame.new(0, -0.05 * scale, 0.46 * scale)
	)
	window.Transparency = if level >= 3 then 0.1 else 0.4
	-- Straps over the shoulders.
	for _, side in { -1, 1 } do
		add(
			"Strap",
			Vector3.new(0.25, 2.0, 0.15),
			Color3.fromRGB(40, 35, 30),
			Enum.Material.Leather,
			CFrame.new(side * 0.5, 0.2, -0.55 * scale)
		)
	end
	-- Higher levels add side canisters, then an antenna light.
	if level >= 4 then
		for _, side in { -1, 1 } do
			add(
				"Canister",
				Vector3.new(1.1, 0.5, 0.5) * scale,
				Color3.fromRGB(150, 150, 165),
				Enum.Material.Metal,
				CFrame.new(side * 0.95 * scale, -0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
				Enum.PartType.Cylinder
			)
		end
	end
	if level >= 6 then
		add(
			"Antenna",
			Vector3.new(0.12, 1.4, 0.12),
			Color3.fromRGB(60, 60, 70),
			Enum.Material.Metal,
			CFrame.new(0.5 * scale, 1.6 * scale, 0)
		)
		local tip = add(
			"AntennaTip",
			Vector3.one * 0.35,
			glow,
			Enum.Material.Neon,
			CFrame.new(0.5 * scale, 2.3 * scale, 0),
			Enum.PartType.Ball
		)
		local light = Instance.new("PointLight")
		light.Color = glow
		light.Range = 6
		light.Brightness = 1
		light.Parent = tip
	end
	if level >= maxLevel then
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
		sparkles.Color = ColorSequence.new(glow)
		sparkles.LightEmission = 1
		sparkles.Size = NumberSequence.new(0.2, 0)
		sparkles.Lifetime = NumberRange.new(0.3, 0.6)
		sparkles.Rate = 10
		sparkles.Speed = NumberRange.new(1, 2)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Parent = window
	end

	for _, p in parts do
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = torso
		weld.Part1 = p
		weld.Parent = p
	end
	model.Parent = character
end

-- Puts a backpack of this level on any model with an UpperTorso, such as the
-- wooden stands in the Backpack Shop.
UpgradeService.putBackpackOn = buildBackpack

local function refreshBackpack(player: Player)
	local character = player.Character
	local data = DataService.getData(player)
	if character and data then
		buildBackpack(character, Upgrades.levelOf(data.Upgrades, "Backpack"))
	end
end

-- Refinery machinery ------------------------------------------------------------

local function buildRefineryExtras(plot: Model, speedLevel: number, storageLevel: number)
	local old = plot:FindFirstChild(EXTRAS_NAME)
	if old then
		old:Destroy()
	end
	local refinery = plot:FindFirstChild("Refinery")
	if refinery == nil or not refinery:IsA("BasePart") then
		return
	end
	local folder = Instance.new("Model")
	folder.Name = EXTRAS_NAME

	local function anchored(
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		offset: CFrame,
		shape: Enum.PartType?
	): Part
		local p = newPart(name, size, color, material, refinery.CFrame * offset, folder, shape)
		p.Anchored = true
		p.CanCollide = false
		return p
	end

	-- Speed: a row of glowing turbines on the roof, one per level above 1.
	local speedColor = Config.Upgrades.RefinerySpeed.Color
	for i = 2, speedLevel do
		local x = -8 + (i - 2) * 2.3
		anchored(
			"Turbine",
			Vector3.new(1.6, 1.6, 1.6),
			Color3.fromRGB(80, 80, 95),
			Enum.Material.Metal,
			CFrame.new(x, 9.9, -4),
			Enum.PartType.Cylinder
		)
		anchored(
			"TurbineGlow",
			Vector3.new(0.3, 1.2, 1.2),
			speedColor,
			Enum.Material.Neon,
			CFrame.new(x, 10.9, -4) * CFrame.Angles(0, 0, math.rad(90)),
			Enum.PartType.Cylinder
		)
	end

	-- Storage: silos beside the refinery, one per level above 1.
	local storageColor = Config.Upgrades.RefineryStorage.Color
	for i = 2, storageLevel do
		local side = if i % 2 == 0 then -1 else 1
		local row = math.floor((i - 2) / 2)
		local silo = anchored(
			"Silo",
			Vector3.new(10, 4.5, 4.5),
			Color3.fromRGB(170, 175, 190),
			Enum.Material.Metal,
			CFrame.new(side * (20.5 + row * 5), -3, 4) * CFrame.Angles(0, 0, math.rad(90)),
			Enum.PartType.Cylinder
		)
		-- Glowing band near the top of the silo (the cylinder's X axis points up).
		local band = newPart(
			"SiloBand",
			Vector3.new(0.5, 4.7, 4.7),
			storageColor,
			Enum.Material.Neon,
			silo.CFrame * CFrame.new(3, 0, 0),
			folder,
			Enum.PartType.Cylinder
		)
		band.Anchored = true
		band.CanCollide = false
		local cap = newPart(
			"SiloCap",
			Vector3.new(0.6, 4.2, 4.2),
			Color3.fromRGB(90, 90, 105),
			Enum.Material.DiamondPlate,
			silo.CFrame * CFrame.new(5.2, 0, 0),
			folder,
			Enum.PartType.Cylinder
		)
		cap.Anchored = true
		cap.CanCollide = false
	end

	folder.Parent = plot
end

local function refreshRefinery(player: Player)
	local plot = PlotService.getPlot(player)
	local data = DataService.getData(player)
	if plot and data then
		buildRefineryExtras(
			plot,
			Upgrades.levelOf(data.Upgrades, "RefinerySpeed"),
			Upgrades.levelOf(data.Upgrades, "RefineryStorage")
		)
	end
end

-- Buying --------------------------------------------------------------------------

local function onBuy(player: Player, rawId: unknown): (boolean, string)
	if typeof(rawId) ~= "string" then
		return false, "That upgrade does not exist."
	end
	local id = rawId :: string
	local upgrade = Config.Upgrades[id]
	if upgrade == nil then
		return false, "That upgrade does not exist."
	end
	if upgrade.Station and not StationService.isNear(player, upgrade.Station) then
		return false, `Walk up to where {upgrade.DisplayName} is sold to buy it.`
	end
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end

	local level = Upgrades.levelOf(data.Upgrades, id)
	if level >= #upgrade.Levels then
		return false, `{upgrade.DisplayName} is already maxed!`
	end
	local nextLevel = upgrade.Levels[level + 1]
	if data.Coins < nextLevel.Price then
		return false, `You need {nextLevel.Price - data.Coins} more Coins.`
	end

	data.Coins -= nextLevel.Price
	data.Upgrades[id] = level + 1
	DataService.sync(player)
	if id == "Backpack" then
		refreshBackpack(player)
	else
		refreshRefinery(player)
		RefineryService.refresh(player)
	end
	return true, `{upgrade.DisplayName} upgraded to level {level + 1}!`
end

function UpgradeService.init()
	Remotes.get().BuyUpgrade.OnServerInvoke = onBuy

	DataService.onLoaded(function(player)
		refreshBackpack(player)
		refreshRefinery(player)
	end)

	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid")
			character:WaitForChild("UpperTorso", 5)
			refreshBackpack(player)
		end)
	end
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	-- Clear a plot's machinery when its owner leaves.
	for _, plot in MapService.getPlots() do
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			if plot:GetAttribute("OwnerUserId") == 0 then
				local extras = plot:FindFirstChild(EXTRAS_NAME)
				if extras then
					extras:Destroy()
				end
			end
		end)
	end
end

return UpgradeService
