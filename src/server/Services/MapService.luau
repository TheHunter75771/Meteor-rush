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

-- Rocks and glowing crystals scattered between the crater and the plots.
-- Uses a fixed seed so every server looks the same.
local function buildDecor(map: Folder)
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	folder.Parent = map

	local random = Random.new(Config.Decor.Seed)
	local inner = Config.Map.MeteorZoneRadius + 6
	local outer = Config.Map.ArenaRadius - 6
	local plotAngles = {}
	for i = 1, Config.Map.PlotCount do
		plotAngles[i] = (i - 1) / Config.Map.PlotCount * math.pi * 2
	end
	-- Angle (radians) around each plot to keep clear, so plots and paths stay open.
	local keepClear = math.atan((Config.Map.PlotSize * 0.8) / Config.Map.PlotRingRadius)

	local placed = 0
	local attempts = 0
	while placed < Config.Decor.RockCount and attempts < Config.Decor.RockCount * 10 do
		attempts += 1
		local angle = random:NextNumber() * math.pi * 2
		local distance = random:NextNumber(inner, outer)

		local blocked = false
		for _, plotAngle in plotAngles do
			local diff = math.abs((angle - plotAngle + math.pi) % (math.pi * 2) - math.pi)
			if diff < keepClear and distance > Config.Map.PlotRingRadius - Config.Map.PlotSize then
				blocked = true
				break
			end
		end
		if blocked then
			continue
		end

		placed += 1
		local scale = random:NextNumber(2, 6)
		local position = Vector3.new(math.cos(angle) * distance, GROUND_TOP + scale * 0.3, math.sin(angle) * distance)
		local rock = part({
			Name = "Rock",
			Size = Vector3.new(scale * random:NextNumber(0.8, 1.4), scale, scale * random:NextNumber(0.8, 1.4)),
			CFrame = CFrame.new(position) * CFrame.Angles(
				random:NextNumber(-0.3, 0.3),
				random:NextNumber(0, math.pi * 2),
				random:NextNumber(-0.3, 0.3)
			),
			Color = Color3.fromRGB(random:NextInteger(70, 95), random:NextInteger(60, 75), random:NextInteger(85, 105)),
			Material = Enum.Material.Slate,
			Parent = folder,
		})

		if random:NextNumber() < Config.Decor.CrystalChance then
			local hue = random:NextNumber(0.5, 0.85) -- blues to pinks
			local crystalColor = Color3.fromHSV(hue, 0.7, 1)
			for _ = 1, random:NextInteger(1, 3) do
				local height = random:NextNumber(1.5, 3.5)
				part({
					Name = "Crystal",
					Size = Vector3.new(height * 0.35, height, height * 0.35),
					CFrame = rock.CFrame * CFrame.new(
						random:NextNumber(-0.5, 0.5) * scale * 0.5,
						scale * 0.5,
						random:NextNumber(-0.5, 0.5) * scale * 0.5
					) * CFrame.Angles(
						random:NextNumber(-0.5, 0.5),
						random:NextNumber(0, math.pi),
						random:NextNumber(-0.5, 0.5)
					),
					Color = crystalColor,
					Material = Enum.Material.Neon,
					CanCollide = false,
					Parent = folder,
				})
			end
		end
	end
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
	local chimney = part({
		Name = "Chimney",
		Size = Vector3.new(3, 8, 3),
		CFrame = refinery.CFrame * CFrame.new(4, 10, 0),
		Color = Color3.fromRGB(90, 90, 100),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	-- Turned on by RefineryService while ore is being refined.
	local smoke = Instance.new("Smoke")
	smoke.Name = "Smoke"
	smoke.Color = Color3.fromRGB(200, 190, 210)
	smoke.Opacity = 0.25
	smoke.RiseVelocity = 6
	smoke.Size = 3
	smoke.Enabled = false
	smoke.Parent = chimney

	-- Glowing window strip that lights up with the smoke.
	part({
		Name = "Window",
		Size = Vector3.new(10, 1.2, 0.2),
		CFrame = refinery.CFrame * CFrame.new(0, 2, -5.05),
		Color = Color3.fromRGB(90, 70, 60),
		Material = Enum.Material.Glass,
		CanCollide = false,
		Parent = plot,
	})

	-- Low border around the plot, trimmed in the plot's color.
	local trimColor = Color3.fromHSV((index - 1) / Config.Map.PlotCount, 0.6, 1)
	plot:SetAttribute("TrimColor", trimColor)
	for _, edge in { { 0, size / 2 }, { size / 2, 0 }, { -size / 2, 0 } } do
		local x, z = edge[1], edge[2]
		local alongX = z ~= 0
		part({
			Name = "Border",
			Size = if alongX then Vector3.new(size, 1.2, 1) else Vector3.new(1, 1.2, size),
			CFrame = facing * CFrame.new(x, GROUND_TOP + 1.6, z),
			Color = Color3.fromRGB(55, 58, 70),
			Material = Enum.Material.Concrete,
			Parent = plot,
		})
		part({
			Name = "Trim",
			Size = if alongX then Vector3.new(size, 0.2, 1.05) else Vector3.new(1.05, 0.2, size),
			CFrame = facing * CFrame.new(x, GROUND_TOP + 2.3, z),
			Color = trimColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = plot,
		})
	end

	-- Two lamp posts at the open (front) side of the plot.
	for _, side in { -1, 1 } do
		local post = part({
			Name = "LampPost",
			Size = Vector3.new(0.6, 9, 0.6),
			CFrame = facing * CFrame.new(side * (size / 2 - 1.5), GROUND_TOP + 5, -size / 2 + 1.5),
			Color = Color3.fromRGB(50, 50, 60),
			Material = Enum.Material.Metal,
			Parent = plot,
		})
		local bulb = part({
			Name = "Lamp",
			Size = Vector3.new(1.4, 1.4, 1.4),
			CFrame = post.CFrame * CFrame.new(0, 5, 0),
			Color = trimColor,
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = plot,
		})
		local light = Instance.new("PointLight")
		light.Color = trimColor
		light.Range = 16
		light.Brightness = 1.2
		light.Parent = bulb
	end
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

	buildDecor(map)

	map.Parent = Workspace

	-- Space-y evening sky with stars, a light haze and soft glow on neon.
	Lighting.ClockTime = 19.5
	Lighting.Brightness = 2
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 110, 150)
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("BloomEffect") then
			child:Destroy()
		end
	end
	local sky = Instance.new("Sky")
	sky.StarCount = 3000
	sky.Parent = Lighting
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.3
	atmosphere.Color = Color3.fromRGB(150, 120, 190)
	atmosphere.Decay = Color3.fromRGB(80, 60, 120)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.5
	atmosphere.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.6
	bloom.Size = 24
	bloom.Threshold = 1.6
	bloom.Parent = Lighting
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
