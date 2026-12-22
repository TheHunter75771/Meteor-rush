--!strict
--[[
	PlanetController: what changes on this device while you are on the planet.

	- Low gravity and high, floating jumps.
	- Its own sky, with a ringed giant, and a low wind.
	- Rocks and creatures that drift up and down, and glowing specks in the air.
	- A short fade and the planet's name when you arrive.
	- Earth's showers and giant meteors no longer show on screen.

	The server decides which world you are in (the player attribute World, see
	PlanetService). Weather, animals and plants go quiet by themselves, because they
	look at where the camera is (Shared/Planet).
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SoundMix = require(script.Parent.Parent.SoundMix)
local Ui = require(script.Parent.Parent.Ui)
local GiantController = require(script.Parent.GiantController)
local NatureController = require(script.Parent.NatureController)
local ShowerController = require(script.Parent.ShowerController)
local SkyController = require(script.Parent.SkyController)

local PlanetController = {}

local player = Players.LocalPlayer
local settings = Config.Planet
local EARTH_GRAVITY = Workspace.Gravity
local FLOAT_RANGE = 380 -- studs: floating rocks farther away stand still

local there = false
local giant: { { Part: BasePart, Offset: CFrame } } = {}
local giantFolder: Folder? = nil
local wind: Sound

-- Jumps ------------------------------------------------------------------------------

type Jump = { Height: number, Power: number }
local usual: { [Humanoid]: Jump } = setmetatable({}, { __mode = "k" }) :: any

local function setJump(humanoid: Humanoid)
	local before = usual[humanoid]
	if before == nil then
		before = { Height = humanoid.JumpHeight, Power = humanoid.JumpPower }
		usual[humanoid] = before
	end
	local normal = before :: Jump
	humanoid.JumpHeight = if there then settings.JumpHeight else normal.Height
	-- Characters that jump by power instead: the speed that reaches the same height.
	humanoid.JumpPower = if there then math.sqrt(2 * settings.Gravity * settings.JumpHeight) else normal.Power
end

local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		setJump(humanoid)
	end
end

-- The ringed giant in the sky -----------------------------------------------------------

local GIANT_AWAY = Vector3.new(-0.42, 0.3, -0.86).Unit * 640
local GIANT_LEAN = CFrame.Angles(math.rad(18), 0, math.rad(-24))

-- Copies it from the pieces the server shares, so the uploaded meshes are used.
local function buildGiant()
	local shared = ReplicatedStorage:WaitForChild("PlanetSky", 120)
	if shared == nil then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "PlanetSky"
	for _, piece in shared:GetChildren() do
		if piece:IsA("BasePart") then
			local copy = piece:Clone()
			copy.Parent = folder
			table.insert(giant, { Part = copy, Offset = piece.CFrame })
		end
	end
	giantFolder = folder
	folder.Parent = if there then Workspace else nil
end

-- It stays around the camera, so you can never walk closer to it.
local function moveGiant(eye: Vector3)
	local at = CFrame.new(eye + GIANT_AWAY) * GIANT_LEAN
	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	for i, piece in giant do
		parts[i] = piece.Part
		places[i] = at * piece.Offset
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Glowing specks that drift through the air around the camera.
local spores: Part
local specks: ParticleEmitter

local function buildSpores()
	spores = Instance.new("Part")
	spores.Name = "PlanetSpores"
	spores.Size = Vector3.new(110, 34, 110)
	spores.Transparency = 1
	spores.Anchored = true
	spores.CanCollide = false
	spores.CanTouch = false
	spores.CanQuery = false
	spores.CastShadow = false
	specks = Instance.new("ParticleEmitter")
	specks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	specks.Color = ColorSequence.new(Color3.fromRGB(130, 255, 230), Color3.fromRGB(255, 160, 230))
	specks.LightEmission = 1
	specks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	specks.Lifetime = NumberRange.new(5, 9)
	specks.Speed = NumberRange.new(0.5, 2)
	specks.SpreadAngle = Vector2.new(180, 180)
	specks.Parent = spores
end

-- Floating rocks ------------------------------------------------------------------------

type Floater = { Parts: { BasePart }, Home: { CFrame }, Middle: Vector3, Phase: number }
local floaters: { [Instance]: Floater } = {}

local function addFloater(model: Instance)
	local floater: Floater = { Parts = {}, Home = {}, Middle = Vector3.zero, Phase = 0 }
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(floater.Parts, part)
			table.insert(floater.Home, part.CFrame)
			floater.Middle = part.Position
		end
	end
	floater.Phase = floater.Middle.X + floater.Middle.Z
	if #floater.Parts > 0 then
		floaters[model] = floater
	end
end

local function moveFloaters(eye: Vector3, now: number)
	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	for _, floater in floaters do
		if (floater.Middle - eye).Magnitude < FLOAT_RANGE then
			local lift = Vector3.yAxis * math.sin(now * 0.45 + floater.Phase) * 2.4
			local turn = CFrame.new(floater.Middle + lift)
				* CFrame.Angles(0, math.sin(now * 0.11 + floater.Phase) * 0.35, 0)
				* CFrame.new(-floater.Middle)
			for i, part in floater.Parts do
				table.insert(parts, part)
				table.insert(places, turn * floater.Home[i])
			end
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Arriving and leaving ---------------------------------------------------------------------

-- Black for a moment, then the name of the place. `smooth` = no black: you watched
-- yourself land.
local function showArrival(name: string, line: string, smooth: boolean)
	local gui = Instance.new("ScreenGui")
	gui.Name = "Arrival"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.ResetOnSpawn = false
	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new()
	black.BorderSizePixel = 0
	black.Visible = not smooth
	black.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	local title = Ui.label({
		Name = "Title",
		Text = name,
		Size = UDim2.fromScale(0.8, 0.13),
		Position = UDim2.fromScale(0.5, 0.36),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Color3.fromRGB(120, 240, 240),
		Parent = gui,
	})
	local subtitle = Ui.label({
		Name = "Subtitle",
		Text = line,
		Size = UDim2.fromScale(0.8, 0.05),
		Position = UDim2.fromScale(0.5, 0.46),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = gui,
	})
	local outlines = { Ui.outline(title, 3), Ui.outline(subtitle, 2) }
	TweenService:Create(black, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		BackgroundTransparency = 1,
	}):Play()
	task.delay(3.6, function()
		local info = TweenInfo.new(0.8)
		TweenService:Create(title, info, { TextTransparency = 1 }):Play()
		TweenService:Create(subtitle, info, { TextTransparency = 1 }):Play()
		for _, outline in outlines do
			TweenService:Create(outline, info, { Transparency = 1 }):Play()
		end
		task.wait(1)
		gui:Destroy()
	end)
end

local function setThere(on: boolean)
	there = on
	Workspace.Gravity = if on then settings.Gravity else EARTH_GRAVITY
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		setJump(humanoid)
	end
	SkyController.setPlanet(if on then settings.Look else nil)
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		sky.CelestialBodiesShown = not on -- Earth's sun and moon
	end
	ShowerController.setAway(on)
	GiantController.setAway(on)
	if giantFolder then
		giantFolder.Parent = if on then Workspace else nil
	end
	specks.Rate = settings.Spores * NatureController.quality()
	spores.Parent = if on then Workspace else nil
	if on then
		wind:Play()
	else
		wind:Stop()
	end
end

local landing = false
local refreshNow: (() -> ())? = nil

-- The last act of the launch film plays on the planet itself, so its sky, giant and
-- light have to be there before the player is (LaunchController).
function PlanetController.setLanding(on: boolean)
	if on == landing then
		return
	end
	landing = on
	if refreshNow then
		refreshNow()
	end
end

function PlanetController.init()
	wind = Instance.new("Sound")
	wind.Name = "PlanetWind"
	wind.SoundId = Config.Sounds.Wind
	wind.PlaybackSpeed = 0.4 -- slowed down to a deep, hollow howl
	wind.Volume = settings.WindVolume
	wind.Looped = true
	wind.SoundGroup = SoundMix.nature()
	wind.Parent = SoundService
	buildSpores()

	-- Not during the launch film: that has its own sky.
	local arrivedAt = ""
	local landed = false -- the film showed the landing
	local function refresh()
		local world = player:GetAttribute("World")
		local flying = player:GetAttribute("InLaunch") == true
		local on = world == settings.Name and (landing or not flying)
		if on ~= there then
			setThere(on)
		end
		if flying then
			arrivedAt = "" -- landing in the same world again is still an arrival
			landed = landing
			return
		end
		local name = if on then settings.Name else "Earth"
		if name ~= arrivedAt and (on or arrivedAt == settings.Name) then
			local line = if on then "Low gravity. Rare ores. Watch your step." else "Welcome home"
			showArrival(name, line, on and landed)
		end
		landed = false
		arrivedAt = name
	end
	refreshNow = refresh
	-- One moment later, so the film has put Earth's sky back first.
	local function soon()
		task.defer(refresh)
	end
	player:GetAttributeChangedSignal("World"):Connect(soon)
	player:GetAttributeChangedSignal("InLaunch"):Connect(soon)
	refresh()

	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	CollectionService:GetInstanceAddedSignal("PlanetFloat"):Connect(function(model)
		task.wait(0.5) -- its parts can arrive a moment after it
		if model:IsDescendantOf(Workspace) then
			addFloater(model)
		end
	end)
	CollectionService:GetInstanceRemovedSignal("PlanetFloat"):Connect(function(model)
		floaters[model] = nil
	end)
	for _, model in CollectionService:GetTagged("PlanetFloat") do
		addFloater(model)
	end
	task.spawn(buildGiant)

	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		if there and camera then
			moveGiant(camera.CFrame.Position)
			spores.CFrame = CFrame.new(camera.Focus.Position + Vector3.yAxis * 10)
			moveFloaters(camera.CFrame.Position, os.clock())
		end
	end)

	if RunService:IsStudio() then
		UserInputService.InputBegan:Connect(function(input, taken)
			if not taken and input.KeyCode == settings.StudioKey and not Ui.isFocused() then
				Remotes.get().PlanetHop:FireServer()
			end
		end)
	end
end

return PlanetController
