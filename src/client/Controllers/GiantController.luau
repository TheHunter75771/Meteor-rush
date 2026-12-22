--!strict
--[[
	GiantController: shows the giant meteor on screen.

	Reads the Workspace attributes GiantService sets and shows:
	- a bar at the top: the four layers, the time left, how many players are
	  helping, and an arrow with the distance while you are far away,
	- a pillar of light over the spot, from the warning until it is gone.

	All of this is visual and local. The server counts the hits and pays.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)
local GateView = require(script.Parent.Parent.GateView)
local GiantEffects = require(script.Parent.Parent.GiantEffects)
local HudController = require(script.Parent.HudController)
local ShowerController = require(script.Parent.ShowerController)

local GiantController = {}

local onPlanet = false
local refresh: (() -> ())? = nil

-- A giant on Earth is out of reach from the planet, so nothing about it shows there.
function GiantController.setAway(on: boolean)
	onPlanet = on
	if refresh then
		refresh()
	end
end

local player = Players.LocalPlayer

local layers = Config.Giant.Layers
local HOT = Color3.fromRGB(255, 106, 74)
local CORE = Color3.fromRGB(255, 205, 60)
local PANEL_HEIGHT = 74
local PILLAR_HEIGHT = 420

local function getNumber(name: string): number
	local value = Workspace:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function getPhase(): string
	local value = Workspace:GetAttribute("GiantPhase")
	return if typeof(value) == "string" then value else "Idle"
end

local function formatTime(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

type Panel = {
	Frame: Frame,
	Title: TextLabel,
	Time: TextLabel,
	Note: TextLabel,
	Arrow: TextLabel,
	Fills: { Frame },
}

local function buildPanel(): Panel
	local frame = Instance.new("Frame")
	frame.Name = "GiantPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	TopBar.onPlaced(function(below)
		frame.Position = UDim2.new(0.5, 0, 0, below + 12)
	end)
	frame.Size = UDim2.fromOffset(400, PANEL_HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.Visible = false
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 15, 3)
	Ui.topper(frame, 130)

	local title = Ui.label({
		Name = "Title",
		Text = "",
		Size = UDim2.fromOffset(280, 23),
		Position = UDim2.fromOffset(13, 5),
		Parent = frame,
	})
	title.TextXAlignment = Enum.TextXAlignment.Left
	local timeLabel = Ui.label({
		Name = "Time",
		Text = "",
		Size = UDim2.fromOffset(80, 23),
		Position = UDim2.new(1, -13, 0, 5),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Gold,
		Parent = frame,
	})
	timeLabel.TextXAlignment = Enum.TextXAlignment.Right

	-- One piece of bar per layer, as long as its share of the hits.
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Position = UDim2.fromOffset(13, 32)
	bar.Size = UDim2.new(1, -26, 0, 15)
	bar.BackgroundTransparency = 1
	bar.Parent = frame
	local total = 0
	for _, layer in layers do
		total += layer.Hits
	end
	local fills: { Frame } = {}
	local at = 0
	for i, layer in layers do
		local share = layer.Hits / total
		local well = Instance.new("Frame")
		well.Name = `Layer{i}`
		well.Position = UDim2.new(at, 2, 0, 0)
		well.Size = UDim2.new(share, -4, 1, 0)
		well.BackgroundColor3 = Ui.Colors.Well
		well.Parent = bar
		Ui.well(well, 4)
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = if i == #layers then CORE else HOT
		fill.BorderSizePixel = 0
		fill.Parent = well
		Ui.tube(fill, 3)
		table.insert(fills, fill)
		at += share
	end

	local note = Ui.label({
		Name = "Note",
		Text = "",
		Size = UDim2.fromOffset(340, 20),
		Position = UDim2.fromOffset(13, 49),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	note.TextXAlignment = Enum.TextXAlignment.Left
	local arrow = Ui.label({
		Name = "Arrow",
		Text = "▲",
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.new(1, -22, 0, 59),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = CORE,
		Parent = frame,
	})
	return { Frame = frame, Title = title, Time = timeLabel, Note = note, Arrow = arrow, Fills = fills }
end

local function buildPillar(): Part
	local pillar = Instance.new("Part")
	pillar.Name = "GiantMarker"
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Material = Enum.Material.Neon
	pillar.Color = HOT
	pillar.Size = Vector3.new(PILLAR_HEIGHT, 10, 10)
	pillar.Transparency = 0.55
	pillar.Anchored = true
	pillar.CanCollide = false
	pillar.CanQuery = false
	pillar.CanTouch = false
	pillar.CastShadow = false
	return pillar
end

function GiantController.init()
	local panel = buildPanel()
	local pillar = buildPillar()

	local function onPhase()
		local phase = getPhase()
		local active = phase ~= "Idle" and not onPlanet
		local showBar = active and not GateView.isNear()
		Ui.setOpen(panel.Frame, showBar)
		-- Messages and the shower banner move down to make room.
		local drop = if showBar then PANEL_HEIGHT + 20 else 0
		HudController.setMessageDrop(drop)
		ShowerController.setBannerDrop(drop)
		local spot = Workspace:GetAttribute("GiantSpot")
		if active and typeof(spot) == "Vector3" then
			-- A cylinder is long along X, so stand it up. It starts above the giant.
			local bottom = if phase == "Landed" then Config.Giant.Size else 0
			pillar.CFrame = CFrame.new(spot + Vector3.new(0, bottom + PILLAR_HEIGHT / 2, 0))
				* CFrame.Angles(0, 0, math.rad(90))
			pillar.Parent = Workspace
		else
			pillar.Parent = nil
		end
	end

	local function refreshBar()
		local layer = getNumber("GiantLayer")
		for i, fill in panel.Fills do
			local share = 1
			if getPhase() == "Landed" then
				if i < layer then
					share = 0
				elseif i == layer then
					share = math.clamp(getNumber("GiantLeft") / math.max(1, getNumber("GiantLayerHits")), 0, 1)
				end
			end
			TweenService:Create(fill, TweenInfo.new(0.15), { Size = UDim2.fromScale(share, 1) }):Play()
		end
	end

	local function refreshText()
		local phase = getPhase()
		local left = getNumber("GiantTime") - Workspace:GetServerTimeNow()
		local layer = layers[getNumber("GiantLayer")]
		local helpers = getNumber("GiantHelpers")
		panel.Time.Text = formatTime(left)

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local spot = Workspace:GetAttribute("GiantSpot")
		local distance = 0
		if root and root:IsA("BasePart") and typeof(spot) == "Vector3" then
			distance = ((spot - root.Position) * Vector3.new(1, 0, 1)).Magnitude
		end
		local far = distance > Config.Giant.CraterWidth
		panel.Arrow.Visible = far
		local where = if far then `{math.floor(distance / 5 + 0.5) * 5} m away` else nil

		if phase == "Warning" then
			panel.Title.Text = "Giant meteor incoming!"
			panel.Note.Text = where or "It lands right here. Stand back!"
		else
			panel.Title.Text = if layer then `Giant meteor: {layer.Name}` else "Giant meteor"
			local needed = Config.Giant.CorePlayers
			if getNumber("GiantLayer") == #layers and helpers < needed then
				panel.Note.Text = `The core takes {needed} players hitting it together`
			else
				local people = if helpers == 1 then "1 player helping" else `{helpers} players helping`
				panel.Note.Text = if where then `{people}, {where}` else people
			end
		end
	end

	-- Turns the arrow toward the giant, as seen from the camera.
	local function pointArrow()
		local camera = Workspace.CurrentCamera
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local spot = Workspace:GetAttribute("GiantSpot")
		if camera and root and root:IsA("BasePart") and typeof(spot) == "Vector3" then
			local away = (spot - root.Position) * Vector3.new(1, 0, 1)
			local right = camera.CFrame.RightVector
			local ahead = -right:Cross(Vector3.yAxis)
			panel.Arrow.Rotation = math.deg(math.atan2(away:Dot(right), away:Dot(ahead)))
		end
	end

	Workspace:GetAttributeChangedSignal("GiantPhase"):Connect(function()
		if getPhase() == "Warning" then
			GiantEffects.incoming()
		end
		onPhase()
		refreshBar()
		refreshText()
	end)
	Workspace:GetAttributeChangedSignal("GiantLeft"):Connect(refreshBar)
	Workspace:GetAttributeChangedSignal("GiantLayer"):Connect(refreshBar)
	refresh = onPhase
	GateView.onChanged(onPhase)
	onPhase()
	refreshBar()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		if getPhase() == "Idle" then
			return
		end
		pointArrow()
		pillar.Transparency = 0.6 + math.sin(os.clock() * 3) * 0.12
		elapsed += dt
		if elapsed >= 0.2 then
			elapsed = 0
			refreshText()
		end
	end)
end

return GiantController
