--!strict
--[[
	LoadingScreen: the full-screen picture with the logo, a bar and a tip.

	Shows from the first moment until the main menu opens, and again while a save
	is being opened. It is in ReplicatedFirst, which arrives before everything
	else, so it can't use the game's other modules.

	The first stages only wait for the server, so there the bar creeps toward a goal.
	Once things can be counted (see WorldLoader), it shows how many have arrived.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Backdrop = require(script.Parent.Backdrop)
local Logo = require(script.Parent.Logo)

local LoadingScreen = {}

local FADE_TIME = 0.35
local TIP_TIME = 6 -- seconds each tip stays
local CREEP = 0.9 -- how eagerly the bar moves toward its goal
local FOLLOW = 6 -- the same while the goal is a real count
local PANEL_WIDTH = 940

local TIPS = {
	"Backpack full? Follow the glowing dots to your base.",
	"Beacons in the wilds send your ore home for you.",
	"Look for ! and ? over villagers. They have quests and rewards.",
	"The core of a giant meteor takes two or more players to break.",
	"Meteor showers fill the sky with extra meteors.",
	"Step on the buttons at your base to build your warehouse.",
	"Your refinery keeps earning for a while after you leave.",
	"A rebirth starts you over with more Coins for good.",
	"Come back every day. The reward grows with your streak.",
	"Rain cools hot meteors into Obsidian, which needs an Obsidian Pick.",
}

type Screen = {
	gui: ScreenGui,
	group: CanvasGroup,
	fill: Frame,
	head: Frame,
	stage: TextLabel,
	percent: TextLabel,
	tip: TextLabel,
	card: Frame,
	tag: Frame,
	housing: Frame,
	backdrop: Backdrop.Backdrop,
	resized: RBXScriptConnection?,
}

local screen: Screen? = nil
local goal, shown = 0, 0
local pace = CREEP
local stageText = ""
local failed = false -- it stays on a message for good
local step: RBXScriptConnection? = nil
local tipNumber = math.random(#TIPS)

local function viewport(): Vector2
	local camera = Workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.new(1280, 720)
end

-- The same rule as Config.Ui, which hasn't arrived yet.
local function getScale(): number
	local size = viewport()
	return math.clamp(math.min(size.X, size.Y) / 1200, 0.6, 1.1)
end

local function round(parent: Instance, radius: UDim?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or UDim.new(0.5, 0)
	corner.Parent = parent
end

local function border(parent: Instance, thickness: number, color: Color3?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Logo.Outline
	stroke.Thickness = math.max(1, thickness)
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = parent
end

-- A stretchy steel picture over a box, once uploaded. The same as Skin.cover, which hasn't
-- arrived yet. `edge` and `size` are in the picture's own pixels, 3 to a unit.
local function steel(parent: Instance, name: string, size: number, edge: number, out: number, scale: number): boolean
	local image = Logo.picture(name, parent)
	if image == nil then
		return false
	end
	image.ZIndex = 0
	image.ScaleType = Enum.ScaleType.Slice
	image.SliceCenter = Rect.new(edge, edge, size - edge, size - edge)
	image.SliceScale = scale / 3
	image.Position = UDim2.fromOffset(-out, -out)
	image.Size = UDim2.new(1, 2 * out, 1, 2 * out)
	return true
end

local function paint(parent: Instance)
	local image = Logo.picture("UiPlate", parent)
	if image then
		image.ZIndex = 0
		image.ScaleType = Enum.ScaleType.Tile
		image.TileSize = UDim2.fromOffset(300, 300)
	end
end

local function addText(parent: Instance, name: string, size: UDim2, position: UDim2, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.FontFace = Logo.Face
	label.TextColor3 = color
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = ""
	label.Parent = parent
	return label
end

local function build(): Screen
	local scale = getScale()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LoadingScreen"
	gui.ScreenInsets = Enum.ScreenInsets.None -- every edge, also beside a phone's camera notch
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 300 -- above the settings window too
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local group = Instance.new("CanvasGroup")
	group.Name = "Group"
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundColor3 = Color3.fromRGB(16, 18, 28)
	group.BorderSizePixel = 0
	group.Active = true -- nothing behind it can be pressed
	group.Parent = gui
	local backdrop = Backdrop.create(group, scale)

	local top = Instance.new("Frame")
	top.Name = "Top"
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.BackgroundTransparency = 1
	top.Size = UDim2.fromOffset(460, 220)
	top.Parent = group
	local topScale = Instance.new("UIScale")
	topScale.Parent = top
	Logo.create(top, UDim2.new(), Vector2.zero, scale)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.BackgroundTransparency = 1
	panel.Parent = group
	local panelScale = Instance.new("UIScale")
	panelScale.Parent = panel

	local white = Color3.new(1, 1, 1)
	local stage = addText(panel, "Stage", UDim2.new(1, -130, 0, 34), UDim2.fromOffset(6, 0), white)
	border(stage, 2 * scale)
	local percent =
		addText(panel, "Percent", UDim2.fromOffset(120, 34), UDim2.new(1, -126, 0, 0), Color3.fromRGB(255, 214, 90))
	percent.TextXAlignment = Enum.TextXAlignment.Right
	border(percent, 2 * scale)

	-- A steel housing with a glass tube in it, which fills with fire.
	local housing = Instance.new("Frame")
	housing.Name = "Housing"
	housing.Position = UDim2.fromOffset(0, 44)
	housing.Size = UDim2.new(1, 0, 0, 46)
	housing.BackgroundColor3 = Color3.fromRGB(56, 62, 76)
	housing.BorderSizePixel = 0
	housing.Parent = panel
	round(housing, UDim.new(0, 8))
	paint(housing)
	if not steel(housing, "UiFrame", 270, 90, 8, scale) then
		border(housing, 3 * scale)
	end
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Position = UDim2.fromOffset(9, 9)
	bar.Size = UDim2.new(1, -18, 1, -18)
	bar.BackgroundColor3 = Color3.fromRGB(12, 15, 22)
	bar.BorderSizePixel = 0
	bar.Parent = housing
	round(bar, UDim.new(0, 6))
	steel(bar, "UiWell", 120, 36, 0, scale)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = white
	fill.BorderSizePixel = 0
	fill.Parent = bar
	round(fill, UDim.new(0, 5))
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new(Color3.fromRGB(226, 52, 20), Color3.fromRGB(255, 196, 52))
	shade.Parent = fill
	local tube = Logo.picture("UiTube", fill)
	if tube then
		tube.ZIndex = 0
	end
	-- A meteor flies ahead of the fill.
	local head = Logo.meteor(bar, 54, UDim2.fromScale(0, 0.5), scale, 180)

	local card = Instance.new("Frame")
	card.Name = "TipCard"
	card.Position = UDim2.fromOffset(0, 104)
	card.Size = UDim2.new(1, 0, 0, 54)
	card.BackgroundColor3 = Color3.fromRGB(52, 58, 70)
	card.BackgroundTransparency = 0.08
	card.BorderSizePixel = 0
	card.Parent = panel
	round(card, UDim.new(0, 7))
	paint(card)
	if not steel(card, "UiRim", 120, 40, 2, scale) then
		border(card, 2 * scale, Color3.fromRGB(150, 160, 178))
	end
	local tag = Instance.new("Frame")
	tag.Name = "Tag"
	tag.Position = UDim2.fromOffset(10, 10)
	tag.Size = UDim2.fromOffset(74, 34)
	tag.BackgroundColor3 = Color3.fromRGB(250, 170, 26)
	tag.BorderSizePixel = 0
	tag.Parent = card
	round(tag, UDim.new(0, 4))
	local word = addText(tag, "Word", UDim2.new(1, 0, 1, -8), UDim2.fromOffset(0, 4), Logo.Outline)
	word.Text = "TIP"
	word.TextXAlignment = Enum.TextXAlignment.Center
	local tip = addText(card, "Tip", UDim2.new(1, -116, 0, 28), UDim2.fromOffset(98, 13), white)

	local function place()
		local size = viewport()
		local now = getScale()
		local upright = size.Y > size.X
		topScale.Scale = math.min(now * 1.5, (size.X - 24) / 460)
		top.Position = UDim2.fromScale(0.5, if upright then 0.1 else 0.05)
		panelScale.Scale = now
		panel.Size = UDim2.fromOffset(math.min(PANEL_WIDTH, (size.X - 40) / now), 158)
		panel.Position = UDim2.new(0.5, 0, 1, (if upright then -70 else -34) * now)
	end
	place()
	local camera = Workspace.CurrentCamera
	local resized = if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(place) else nil

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return {
		gui = gui,
		group = group,
		fill = fill,
		head = head,
		stage = stage,
		percent = percent,
		tip = tip,
		card = card,
		tag = tag,
		housing = housing,
		backdrop = backdrop,
		resized = resized,
	}
end

local function fillTo(view: Screen, share: number)
	-- Never thinner than it is tall, or the round ends look broken.
	local full = math.clamp(share, 0.06, 1)
	view.fill.Size = UDim2.fromScale(full, 1)
	view.head.Position = UDim2.new(full, -78, 0.5, 0) -- its rock sits at the very end
	view.percent.Text = `{math.floor(math.clamp(share, 0, 1) * 100)}%`
end

local function animate(view: Screen)
	local started = os.clock()
	local tipAt = -math.huge
	local function draw(dt: number)
		local now = os.clock()
		view.backdrop.step(dt)
		if failed then
			return
		end
		shown += (goal - shown) * math.min(1, dt * pace)
		fillTo(view, shown)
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
-- `counted` means that number is how much has really arrived. The bar never goes back.
function LoadingScreen.setStage(what: string, upTo: number, counted: boolean?)
	stageText = what
	goal = math.max(shown, upTo)
	pace = if counted then FOLLOW else CREEP
end

-- Swaps the bar and the tips for a message that stays. For when the game can't start.
function LoadingScreen.fail(title: string, message: string)
	LoadingScreen.show()
	local view = screen
	if view == nil then
		return
	end
	failed = true
	view.stage.Text = title
	view.percent.Visible = false
	view.housing.Visible = false
	view.tag.Visible = false
	view.card.Position = UDim2.fromOffset(0, 44)
	view.card.Size = UDim2.new(1, 0, 0, 114)
	view.tip.Position = UDim2.fromOffset(16, 10)
	view.tip.Size = UDim2.new(1, -32, 1, -20)
	view.tip.TextWrapped = true
	view.tip.Text = message
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 28
	limit.Parent = view.tip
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
	if view.resized then
		view.resized:Disconnect()
	end
	fillTo(view, 1)
	view.group.Active = false
	local fade = TweenService:Create(view.group, TweenInfo.new(FADE_TIME), { GroupTransparency = 1 })
	fade.Completed:Once(function()
		view.gui:Destroy()
	end)
	fade:Play()
end

return LoadingScreen
