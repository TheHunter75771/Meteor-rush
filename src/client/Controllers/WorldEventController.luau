--!strict
--[[
	WorldEventController: a small bar at the top while a world event is on. It
	shows what it is, the time left, and the way there. It makes room while a
	giant meteor is around, which uses the same place on the screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local GateView = require(script.Parent.Parent.GateView)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)
local ShowerController = require(script.Parent.ShowerController)

local WorldEventController = {}

local player = Players.LocalPlayer

local HEIGHT = 58
local NEAR = 45 -- studs: close enough to need no arrow

local LOOKS: { [WorldEvents.Event]: { Title: string, Note: string, Color: Color3 } } = {
	Aurora = {
		Title = "Northern lights",
		Note = `+{Config.WorldEvents.Aurora.OreBonus}% ore from every hit`,
		Color = Color3.fromRGB(110, 240, 180),
	},
	Bloom = {
		Title = "Crystal bloom",
		Note = `Gather up to {Config.WorldEvents.Bloom.MaxEach} crystals`,
		Color = Color3.fromRGB(196, 140, 255),
	},
	Merchant = {
		Title = "Traveling merchant",
		Note = "Rare goods in the village",
		Color = Color3.fromRGB(255, 205, 60),
	},
}

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

function WorldEventController.init()
	local frame = Instance.new("Frame")
	frame.Name = "WorldEventPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	TopBar.onPlaced(function(below)
		frame.Position = UDim2.new(0.5, 0, 0, below + 12)
	end)
	frame.Size = UDim2.fromOffset(360, HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.Visible = false
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 15, 3)
	Ui.topper(frame, 130)
	local title = Ui.label({
		Name = "Title",
		Text = "",
		Size = UDim2.fromOffset(250, 23),
		Position = UDim2.fromOffset(13, 5),
		Parent = frame,
	})
	title.TextXAlignment = Enum.TextXAlignment.Left
	local timeLabel = Ui.label({
		Name = "Time",
		Text = "",
		Size = UDim2.fromOffset(76, 23),
		Position = UDim2.new(1, -13, 0, 5),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Gold,
		Parent = frame,
	})
	timeLabel.TextXAlignment = Enum.TextXAlignment.Right
	local note = Ui.label({
		Name = "Note",
		Text = "",
		Size = UDim2.fromOffset(300, 20),
		Position = UDim2.fromOffset(13, 31),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	note.TextXAlignment = Enum.TextXAlignment.Left
	local arrow = Ui.label({
		Name = "Arrow",
		Text = "▲",
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.new(1, -22, 0, 41),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = frame,
	})

	local function refresh()
		local event = WorldEvents.current()
		if event == nil or not frame.Visible then
			return
		end
		local look = LOOKS[event]
		local left = math.ceil(WorldEvents.timeLeft())
		title.Text = look.Title
		title.TextColor3 = look.Color
		arrow.TextColor3 = look.Color
		timeLabel.Text = string.format("%d:%02d", left // 60, left % 60)

		local spot = Workspace:GetAttribute("WorldEventSpot")
		local from = rootPosition()
		local far = false
		if typeof(spot) == "Vector3" and from then
			local distance = ((spot - from) * Vector3.new(1, 0, 1)).Magnitude
			far = distance > (if event == "Bloom" then Config.WorldEvents.Bloom.Reach else NEAR)
			note.Text = if far then `{look.Note}, {math.floor(distance / 5 + 0.5) * 5} m` else look.Note
		else
			note.Text = look.Note
		end
		arrow.Visible = far
	end

	-- Turns the arrow toward the event, as seen from the camera.
	local function pointArrow()
		local camera = Workspace.CurrentCamera
		local spot = Workspace:GetAttribute("WorldEventSpot")
		local from = rootPosition()
		if camera and from and typeof(spot) == "Vector3" then
			local away = (spot - from) * Vector3.new(1, 0, 1)
			local right = camera.CFrame.RightVector
			local ahead = -right:Cross(Vector3.yAxis)
			arrow.Rotation = math.deg(math.atan2(away:Dot(right), away:Dot(ahead)))
		end
	end

	local function update()
		local giant = Workspace:GetAttribute("GiantPhase")
		local giantHere = giant == "Warning" or giant == "Landed"
		local from = rootPosition()
		local away = from ~= nil and Planet.isAt(from) -- too far to take part
		giantHere = giantHere and not away
		local on = WorldEvents.current() ~= nil and not giantHere and not away and not GateView.isNear()
		Ui.setOpen(frame, on)
		if not giantHere then -- GiantController moves these for its own bar
			local drop = if on then HEIGHT + 20 else 0
			HudController.setMessageDrop(drop)
			ShowerController.setBannerDrop(drop)
		end
		refresh()
	end
	Workspace:GetAttributeChangedSignal("WorldEvent"):Connect(update)
	Workspace:GetAttributeChangedSignal("GiantPhase"):Connect(function()
		task.defer(update) -- after GiantController is done
	end)
	player:GetAttributeChangedSignal("World"):Connect(function()
		task.wait(0.5) -- once the character has arrived
		update()
	end)
	GateView.onChanged(update)
	update()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		if not frame.Visible then
			return
		end
		pointArrow()
		elapsed += dt
		if elapsed >= 0.25 then
			elapsed = 0
			refresh()
		end
	end)
end

return WorldEventController
