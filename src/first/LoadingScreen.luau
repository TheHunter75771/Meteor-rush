--!strict
--[[
	LoadingScreen: the full-screen picture with a bar and a tip.

	Shows from the first moment until the main menu opens, and again while a save
	is being opened. It is in ReplicatedFirst, which arrives before everything
	else, so it can't use the game's other modules.

	Nobody can know how long loading takes, so the bar creeps toward the goal of
	the current stage and only fills up when loading is really done.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Logo = require(script.Parent.Logo)

local LoadingScreen = {}

local FADE_TIME = 0.35
local TIP_TIME = 6 -- seconds each tip stays
local CREEP = 0.9 -- how eagerly the bar moves toward its goal

local TIPS = {
	"Backpack full? Follow the beam to your base.",
	"Beacons in the wilds send your ore home for you.",
	"Look for ! and ? over villagers. They have quests and rewards.",
	"The core of a giant meteor takes two or more players to break.",
	"Meteor showers fill the sky with extra meteors.",
	"Step on the buttons at your base to build your warehouse.",
}

type Screen = { gui: ScreenGui, group: CanvasGroup, fill: Frame, stage: TextLabel, tip: TextLabel }

local screen: Screen? = nil
local goal, shown = 0, 0
local stageText = ""
local step: RBXScriptConnection? = nil
local tipNumber = math.random(#TIPS)

-- The same rule as Config.Ui, which hasn't arrived yet.
local function getScale(): number
	local camera = Workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	return math.clamp(math.min(size.X, size.Y) / 1200, 0.6, 1.1)
end

local function round(parent: Instance)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = parent
end

local function addText(
	parent: Instance,
	name: string,
	height: number,
	y: number,
	color: Color3,
	scale: number
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Position = UDim2.fromOffset(0, y)
	label.Size = UDim2.new(1, 0, 0, height)
	label.BackgroundTransparency = 1
	label.Font = Logo.Font
	label.TextColor3 = color
	label.TextScaled = true
	label.Text = ""
	label.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Color = Logo.Outline
	stroke.Thickness = math.max(1, 2 * scale)
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
	return label
end

local function paintSky(parent: Instance, scale: number)
	local shades = Instance.new("UIGradient")
	shades.Rotation = 90
	shades.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(22, 18, 62)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(74, 44, 140)),
		ColorSequenceKeypoint.new(0.85, Color3.fromRGB(206, 84, 132)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 158, 92)),
	})
	shades.Parent = parent

	local random = Random.new(11) -- the same stars every time
	for i = 1, 46 do
		local star = Instance.new("Frame")
		star.Name = "Star"
		local size = random:NextNumber(2, 6)
		star.Size = UDim2.fromOffset(size, size)
		star.Position = UDim2.fromScale(random:NextNumber(), random:NextNumber() * 0.62)
		star.BackgroundColor3 = if i % 4 == 0 then Color3.fromRGB(255, 224, 150) else Color3.new(1, 1, 1)
		star.BackgroundTransparency = random:NextNumber(0, 0.5)
		star.BorderSizePixel = 0
		star.Parent = parent
		round(star)
	end

	-- Mountains: squares standing on a corner, mostly below the edge.
	for _, layer in
		{
			{ Color = Color3.fromRGB(112, 50, 122), Size = 420, Sink = 130, Shift = 0 },
			{ Color = Color3.fromRGB(58, 32, 96), Size = 340, Sink = 150, Shift = 0.09 },
		}
	do
		for i = 0, 6 do
			local peak = Instance.new("Frame")
			peak.Name = "Mountain"
			peak.AnchorPoint = Vector2.new(0.5, 0.5)
			peak.Size = UDim2.fromOffset(layer.Size * scale, layer.Size * scale)
			local sink = (layer.Sink + random:NextNumber(-60, 60)) * scale
			peak.Position = UDim2.new(i / 6 + layer.Shift, 0, 1, sink)
			peak.Rotation = 45
			peak.BackgroundColor3 = layer.Color
			peak.BorderSizePixel = 0
			peak.Parent = parent
		end
	end

	Logo.meteor(parent, 90 * scale, UDim2.fromScale(0.86, 0.2), 1)
	Logo.meteor(parent, 42 * scale, UDim2.fromScale(0.13, 0.3), 1)
end

local function build(): Screen
	local scale = getScale()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LoadingScreen"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 300 -- above the settings window too
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local group = Instance.new("CanvasGroup") -- so everything fades as one
	group.Size = UDim2.fromScale(1, 1)
	group.BorderSizePixel = 0
	group.Active = true -- taps don't reach what is behind it
	group.Parent = gui
	local sky = Instance.new("Frame") -- its own box, because shading the group would tint everything
	sky.Name = "Sky"
	sky.Size = UDim2.fromScale(1, 1)
	sky.BackgroundColor3 = Color3.new(1, 1, 1)
	sky.BorderSizePixel = 0
	sky.Parent = group
	paintSky(sky, scale)

	local middle = Instance.new("Frame")
	middle.Name = "Middle"
	middle.AnchorPoint = Vector2.new(0.5, 0.5)
	middle.Position = UDim2.fromScale(0.5, 0.5)
	middle.Size = UDim2.fromOffset(600, 420)
	middle.BackgroundTransparency = 1
	middle.Parent = group
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = scale
	uiScale.Parent = middle
	Logo.create(middle, UDim2.fromScale(0.5, 0), Vector2.new(0.5, 0), scale)

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 272)
	bar.Size = UDim2.fromOffset(420, 30)
	bar.BackgroundColor3 = Logo.Outline
	bar.Parent = middle
	round(bar)
	local border = Instance.new("UIStroke")
	border.Color = Logo.Outline
	border.Thickness = 4 * scale
	border.Parent = bar
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = Color3.fromRGB(255, 184, 52)
	fill.BorderSizePixel = 0
	fill.Parent = bar
	round(fill)
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.78, 0.78, 0.78))
	shade.Parent = fill

	local stage = addText(middle, "Stage", 30, 316, Color3.new(1, 1, 1), scale)
	local tip = addText(middle, "Tip", 23, 380, Color3.fromRGB(255, 226, 170), scale)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return { gui = gui, group = group, fill = fill, stage = stage, tip = tip }
end

local function animate(view: Screen)
	local started = os.clock()
	local tipAt = -math.huge
	local function draw(dt: number)
		local now = os.clock()
		shown += (goal - shown) * math.min(1, dt * CREEP)
		-- Never thinner than it is tall, or the round ends look broken.
		view.fill.Size = UDim2.fromScale(math.clamp(shown, 0.075, 1), 1)
		view.stage.Text = stageText .. string.rep(".", math.floor((now - started) * 2) % 4)
		if now - tipAt > TIP_TIME then
			tipAt = now
			tipNumber = tipNumber % #TIPS + 1
			view.tip.Text = TIPS[tipNumber]
		end
	end
	draw(0)
	step = RunService.RenderStepped:Connect(draw)
end

function LoadingScreen.show()
	if screen then
		return
	end
	goal, shown = 0, 0
	local view = build()
	screen = view
	animate(view)
end

-- What is happening now, and how full the bar may get before the next stage (0 to 1).
function LoadingScreen.setStage(what: string, upTo: number)
	stageText = what
	goal = upTo
end

function LoadingScreen.hide()
	local view = screen
	if view == nil then
		return
	end
	screen = nil
	if step then
		step:Disconnect()
		step = nil
	end
	view.fill.Size = UDim2.fromScale(1, 1)
	view.group.Active = false
	local fade = TweenService:Create(view.group, TweenInfo.new(FADE_TIME), { GroupTransparency = 1 })
	fade.Completed:Once(function()
		view.gui:Destroy()
	end)
	fade:Play()
end

return LoadingScreen
