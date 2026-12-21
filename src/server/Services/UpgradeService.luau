--!strict
--[[
	UpgradeService: buying upgrades and showing them in the world.

	- BuyUpgrade (RemoteFunction): the client asks for an upgrade id. The
	  server checks the id is real, the upgrade isn't maxed, and the player
	  can afford the next level. The client never sets Coins or levels.
	- A backpack model on every character that grows and glows as the
	  Backpack upgrade goes up, so other players can see your progress.
	- Machine consoles in the refinery: the owner buys that machine's upgrade by
	  tapping its prompt. RefineryBuilder shows the levels.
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
local MeshAssets = require(script.Parent.MeshAssets)
local RefineryBuilder = require(script.Parent.Parent.World.RefineryBuilder)
local StationService = require(script.Parent.StationService)

local UpgradeService = {}

local BACKPACK_NAME = "BackpackModel"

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

local function addGlow(part: BasePart, color: Color3)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 6
	light.Brightness = 1
	light.Parent = part
end

local function addSparkles(part: BasePart, color: Color3)
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	sparkles.Color = ColorSequence.new(color)
	sparkles.LightEmission = 1
	sparkles.Size = NumberSequence.new(0.2, 0)
	sparkles.Lifetime = NumberRange.new(0.3, 0.6)
	sparkles.Rate = 10
	sparkles.Speed = NumberRange.new(1, 2)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Parent = part
end

-- The 3D model for a level, sized for a player's back, or nil. May wait for it to load.
local function backpackMesh(level: number): MeshPart?
	local entry = MeshAssets.backpack(level)
	if entry == nil then
		return nil
	end
	local size = Config.Meshes.BackpackSize
	local t = (level - 1) / math.max(1, Upgrades.maxLevel("Backpack") - 1)
	return MeshAssets.make(entry, size.First + (size.Last - size.First) * t)
end

local function buildBackpack(character: Model, level: number)
	-- Loading can take a moment. If the level changed meanwhile, a newer call has
	-- taken over and this one stops.
	character:SetAttribute("BackpackLevel", level)
	local mesh = backpackMesh(level)
	if character:GetAttribute("BackpackLevel") ~= level then
		return
	end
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
	local parts: { BasePart } = {}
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

	if mesh then
		local longest = math.max(mesh.Size.X, mesh.Size.Y, mesh.Size.Z)
		local straps = (Config.Meshes.BackpackStraps[level] or 0.1) * longest
		mesh.Name = "Mesh"
		mesh.CanQuery = false
		mesh.CFrame = torso.CFrame
			* CFrame.new(0, 0.1, torso.Size.Z / 2 + mesh.Size.Z / 2 - straps)
			* CFrame.Angles(0, math.rad(Config.Meshes.BackpackTurn), 0)
		mesh.Parent = model
		table.insert(parts, mesh)
		if level >= 6 then
			addGlow(mesh, glow)
		end
		if level >= maxLevel then
			addSparkles(mesh, glow)
		end
	else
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
			addGlow(tip, glow)
		end
		if level >= maxLevel then
			addSparkles(window, glow)
		end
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

-- Refinery machines --------------------------------------------------------------

local function refreshRefinery(player: Player)
	local plot = PlotService.getPlot(player)
	local data = DataService.getData(player)
	if plot and data then
		RefineryBuilder.setLevels(plot, data.Upgrades)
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

-- Buying at a machine: the prompt runs on the server, which then makes the
-- same checks as any other purchase (owner, distance, level, Coins).
local lastMachineBuy: { [Player]: number } = {}

local function connectMachines(plot: Model)
	local factory = plot:FindFirstChild("Factory")
	if factory == nil then
		return
	end
	local function isOwner(player: Player): boolean
		return PlotService.getOwner(plot) == player
	end
	for _, console in factory:GetChildren() do
		local prompt = console:FindFirstChild("MachinePrompt")
		local id = console:GetAttribute("UpgradeId")
		if not console:IsA("BasePart") or prompt == nil or not prompt:IsA("ProximityPrompt") then
			continue
		end
		local upgrade = if typeof(id) == "string" then Config.Upgrades[id] else nil
		if upgrade == nil then
			continue
		end
		if upgrade.Station then
			StationService.register(upgrade.Station, console, isOwner)
		end
		prompt.Triggered:Connect(function(player)
			local now = os.clock()
			if now - (lastMachineBuy[player] or 0) < Config.Refinery.BuyCooldown then
				return
			end
			lastMachineBuy[player] = now
			if not isOwner(player) then
				Remotes.get().Notify
					:FireClient(player, "This refinery isn't yours. Upgrade the one on your plot!", "bad")
				return
			end
			local ok, message = onBuy(player, upgrade.Id)
			Remotes.get().Notify:FireClient(player, message, if ok then "good" else "bad")
		end)
	end
end

function UpgradeService.init()
	Remotes.get().BuyUpgrade.OnServerInvoke = onBuy

	-- Before onLoaded, so an early player's levels aren't wiped by the empty look.
	for _, plot in MapService.getPlots() do
		RefineryBuilder.setLevels(plot, nil)
		connectMachines(plot)
	end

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
	Players.PlayerRemoving:Connect(function(player)
		lastMachineBuy[player] = nil
	end)

	-- Clear a plot's machinery when its owner leaves.
	for _, plot in MapService.getPlots() do
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			if plot:GetAttribute("OwnerUserId") == 0 then
				RefineryBuilder.setLevels(plot, nil)
			end
		end)
	end
end

return UpgradeService
