--!strict
--[[
	MapService: builds the arena and the player plots from simple parts.

	The map is made in code so it lives in Git with everything else. Later,
	when real art exists, a hand-built map can replace this one as long as it
	keeps the same names (Map/Plots/Plot1 with Floor, DepositPad, Refinery,
	Spawn).
]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local MapService = {}

local GROUND_TOP = 0 -- Y position of the top of the ground

local function part(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	CanCollide: boolean?,
	Transparency: number?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Anchored = true
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Shape = props.Shape or Enum.PartType.Block
	p.CanCollide = if props.CanCollide == nil then true else props.CanCollide
	p.Transparency = props.Transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

local function billboard(adornee: BasePart, name: string, text: string, offsetY: number, size: UDim2): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = size
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 150
	gui.Adornee = adornee
	gui.Parent = adornee

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	return label
end

local function buildPlot(index: number, plotsFolder: Folder)
	local angle = (index - 1) / Config.Map.PlotCount * math.pi * 2
	local center = Vector3.new(math.cos(angle), 0, math.sin(angle)) * Config.Map.PlotRingRadius
	-- Face the plot toward the middle of the arena.
	local facing = CFrame.lookAt(center, Vector3.zero)
	local size = Config.Map.PlotSize

	local plot = Instance.new("Model")
	plot.Name = "Plot" .. index
	plot:SetAttribute("Index", index)
	plot:SetAttribute("OwnerUserId", 0)

	local floor = part({
		Name = "Floor",
		Size = Vector3.new(size, 1, size),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 0.5, 0),
		Color = Color3.fromRGB(70, 75, 90),
		Material = Enum.Material.Concrete,
		Parent = plot,
	})
	plot.PrimaryPart = floor

	-- Refinery at the back of the plot (away from the arena center).
	local refinery = part({
		Name = "Refinery",
		Size = Vector3.new(14, 12, 10),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 7, size / 2 - 7),
		Color = Color3.fromRGB(230, 120, 40),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	part({
		Name = "Chimney",
		Size = Vector3.new(3, 8, 3),
		CFrame = refinery.CFrame * CFrame.new(4, 10, 0),
		Color = Color3.fromRGB(90, 90, 100),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	billboard(refinery, "Status", "Refinery", 10, UDim2.fromOffset(220, 60))

	-- Deposit pad in front of the refinery. Step on it to unload ore.
	local pad = part({
		Name = "DepositPad",
		Size = Vector3.new(10, 1, 8),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 1.1, size / 2 - 18),
		Color = Color3.fromRGB(255, 200, 60),
		Material = Enum.Material.Neon,
		Parent = plot,
	})
	billboard(pad, "Hint", "Drop ore here", 4, UDim2.fromOffset(180, 40))

	-- Owner sign at the front edge.
	local signPost = part({
		Name = "Sign",
		Size = Vector3.new(10, 4, 1),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 4, -size / 2 + 1),
		Color = Color3.fromRGB(40, 40, 50),
		Parent = plot,
	})
	billboard(signPost, "Owner", "Free plot", 4, UDim2.fromOffset(220, 50))

	-- Where the owner spawns (invisible, no collision).
	part({
		Name = "Spawn",
		Size = Vector3.new(4, 1, 4),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 4, -4),
		Color = Color3.new(1, 1, 1),
		Transparency = 1,
		CanCollide = false,
		Parent = plot,
	})

	plot.Parent = plotsFolder
end

function MapService.init()
	-- Remove the default Baseplate template parts if this is a fresh place.
	for _, name in { "Baseplate", "SpawnLocation" } do
		local existing = Workspace:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end

	local old = Workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end

	local map = Instance.new("Folder")
	map.Name = "Map"

	local radius = Config.Map.ArenaRadius
	part({
		Name = "Ground",
		Size = Vector3.new(4, radius * 2, radius * 2),
		CFrame = CFrame.new(0, GROUND_TOP - 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(95, 80, 110),
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		Parent = map,
	})

	-- The landing zone, a slightly darker circle so players see where meteors fall.
	part({
		Name = "ImpactZone",
		Size = Vector3.new(0.2, Config.Map.MeteorZoneRadius * 2, Config.Map.MeteorZoneRadius * 2),
		CFrame = CFrame.new(0, GROUND_TOP + 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(70, 55, 85),
		Material = Enum.Material.Basalt,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = map,
	})

	-- Invisible wall ring so nobody walks off the edge.
	local wallCount = 32
	for i = 1, wallCount do
		local angle = (i - 1) / wallCount * math.pi * 2
		local pos = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (radius + 1)
		local length = 2 * math.pi * radius / wallCount + 2
		part({
			Name = "Wall",
			Size = Vector3.new(length, 40, 2),
			CFrame = CFrame.lookAt(pos, Vector3.zero) * CFrame.new(0, 20, 0),
			Color = Color3.new(0, 0, 0),
			Transparency = 1,
			Parent = map,
		})
	end

	-- A neutral spawn in the middle, used only if a plot is missing.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CenterSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, GROUND_TOP + 0.5, 0)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Parent = map

	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = map
	for i = 1, Config.Map.PlotCount do
		buildPlot(i, plots)
	end

	local meteors = Instance.new("Folder")
	meteors.Name = "Meteors"
	meteors.Parent = map

	map.Parent = Workspace

	-- Space-y evening sky.
	Lighting.ClockTime = 19.5
	Lighting.Brightness = 2
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 110, 150)
end

function MapService.getPlots(): { Model }
	local map = Workspace:WaitForChild("Map")
	local list: { Model } = {}
	for _, child in map:WaitForChild("Plots"):GetChildren() do
		if child:IsA("Model") then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute("Index") :: number) < (b:GetAttribute("Index") :: number)
	end)
	return list
end

function MapService.getMeteorFolder(): Folder
	return Workspace:WaitForChild("Map"):WaitForChild("Meteors") :: Folder
end

return MapService
