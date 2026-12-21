--!strict
-- Small helpers for building UI in code, plus the shared ScreenGui.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local Ui = {}

Ui.Colors = {
	Panel = Color3.fromRGB(25, 22, 40),
	PanelLight = Color3.fromRGB(45, 40, 70),
	Accent = Color3.fromRGB(255, 170, 40),
	Good = Color3.fromRGB(80, 210, 120),
	Bad = Color3.fromRGB(235, 80, 80),
	Info = Color3.fromRGB(120, 180, 255),
	Text = Color3.new(1, 1, 1),
	Muted = Color3.fromRGB(180, 175, 200),
	-- The chunky look: bright cards with a thick dark outline.
	Card = Color3.fromRGB(92, 104, 226),
	CardDeep = Color3.fromRGB(62, 58, 168),
	Well = Color3.fromRGB(42, 38, 116), -- sunken boxes inside a card
	Outline = Color3.fromRGB(26, 20, 58),
	Gold = Color3.fromRGB(255, 205, 60),
	Soft = Color3.fromRGB(205, 212, 255), -- quiet text on a card
}

Ui.Font = Enum.Font.FredokaOne

function Ui.corner(parent: Instance, radius: number?)
	local c = parent:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = parent
end

function Ui.stroke(parent: Instance, color: Color3?, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.new(0, 0, 0)
	s.Thickness = thickness or 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

-- A dark outline around the letters, so text reads on any color.
function Ui.outline(label: Instance, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Name = "TextOutline"
	s.Color = Ui.Colors.Outline
	s.Thickness = thickness or 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = label
end

-- Shades a box from its own color at the top to a darker one at the bottom.
function Ui.shade(parent: Instance, darkest: number?)
	local bottom = darkest or 0.75
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(bottom, bottom, bottom))
	g.Rotation = 90
	g.Parent = parent
end

-- A round gold coin to put next to prices.
function Ui.coin(props: { Size: number, Position: UDim2, AnchorPoint: Vector2?, Parent: Instance }): Frame
	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.Size = UDim2.fromOffset(props.Size, props.Size)
	coin.Position = props.Position
	coin.AnchorPoint = props.AnchorPoint or Vector2.zero
	coin.BackgroundColor3 = Ui.Colors.Gold
	coin.Parent = props.Parent
	Ui.corner(coin, props.Size)
	Ui.stroke(coin, Color3.fromRGB(150, 88, 10), 2)
	Ui.shade(coin, 0.8)
	local inner = Instance.new("Frame")
	inner.Name = "Inner"
	inner.Size = UDim2.fromScale(0.56, 0.56)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.BackgroundColor3 = Color3.fromRGB(255, 232, 130)
	inner.Parent = coin
	Ui.corner(inner, props.Size)
	Ui.stroke(inner, Color3.fromRGB(214, 146, 24), 2)
	return coin
end

function Ui.label(props: {
	Name: string,
	Text: string,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Color: Color3?,
	Parent: Instance,
}): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = props.Name
	l.Text = props.Text
	l.Size = props.Size
	l.Position = props.Position or UDim2.new()
	l.AnchorPoint = props.AnchorPoint or Vector2.zero
	l.BackgroundTransparency = 1
	l.TextColor3 = props.Color or Ui.Colors.Text
	l.Font = Ui.Font
	l.TextScaled = true
	l.Parent = props.Parent
	return l
end

function Ui.button(props: {
	Name: string,
	Text: string,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Color: Color3?,
	Parent: Instance,
}): TextButton
	local b = Instance.new("TextButton")
	b.Name = props.Name
	b.Text = props.Text
	b.Size = props.Size
	b.Position = props.Position or UDim2.new()
	b.AnchorPoint = props.AnchorPoint or Vector2.zero
	b.BackgroundColor3 = props.Color or Ui.Colors.Accent
	b.TextColor3 = Ui.Colors.Text
	b.Font = Ui.Font
	b.TextScaled = true
	b.AutoButtonColor = true
	b.Parent = props.Parent
	Ui.corner(b, 16)
	Ui.stroke(b, Ui.Colors.Outline, 3)
	Ui.outline(b)
	-- A darker lip along the bottom makes the button look thick. It only shades,
	-- so changing BackgroundColor3 still recolors the whole button.
	local lip = Instance.new("UIGradient")
	lip.Rotation = 90
	lip.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.84, Color3.new(0.93, 0.93, 0.93)),
		ColorSequenceKeypoint.new(0.85, Color3.new(0.66, 0.66, 0.66)),
		ColorSequenceKeypoint.new(1, Color3.new(0.66, 0.66, 0.66)),
	})
	lip.Parent = b
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.24, 0)
	padding.PaddingLeft = UDim.new(0.08, 0)
	padding.PaddingRight = UDim.new(0.08, 0)
	padding.Parent = b

	-- Squish a little when pressed, so taps feel responsive on touch screens.
	local scale = Instance.new("UIScale")
	scale.Parent = b
	local pressInfo = TweenInfo.new(0.07)
	local releaseInfo = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	b.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			TweenService:Create(scale, pressInfo, { Scale = 0.9 }):Play()
		end
	end)
	b.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			TweenService:Create(scale, releaseInfo, { Scale = 1 }):Play()
		end
	end)
	return b
end

local screens: { [string]: ScreenGui } = {}
local currentScale = 1
local scales: { UIScale } = {}

local function rescale()
	local camera = Workspace.CurrentCamera
	if camera then
		local size = camera.ViewportSize
		currentScale = math.clamp(math.min(size.X, size.Y) / 720, 0.6, 1.3)
		for _, scale in scales do
			scale.Scale = currentScale
		end
	end
end

-- A UIScale keeps everything readable on small phones and not huge on big monitors.
local function makeScreen(name: string, order: number): ScreenGui
	local existing = screens[name]
	if existing then
		return existing
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	gui.Parent = playerGui
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	table.insert(scales, scale)
	screens[name] = gui
	rescale()
	local camera = Workspace.CurrentCamera
	if camera and #scales == 1 then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end
	return gui
end

-- The single ScreenGui all HUD pieces go into.
function Ui.getScreen(): ScreenGui
	return makeScreen("MeteorRushHUD", 0)
end

-- For full-screen views such as the shops. Stays up while the HUD is hidden.
function Ui.getStageScreen(): ScreenGui
	return makeScreen("MeteorRushStage", 5)
end

-- For pop-up messages, which show above everything.
function Ui.getMessageScreen(): ScreenGui
	return makeScreen("MeteorRushMessages", 10)
end

-- How many pixels one UI unit is on this screen.
function Ui.getScale(): number
	return currentScale
end

local focused = false
local focusListeners: { (boolean) -> () } = {}

-- While something fills the screen (a shop), the HUD steps aside.
function Ui.setFocused(on: boolean)
	if on == focused then
		return
	end
	focused = on
	Ui.getScreen().Enabled = not on
	for _, listener in focusListeners do
		task.spawn(listener, on)
	end
end

function Ui.isFocused(): boolean
	return focused
end

function Ui.onFocus(listener: (boolean) -> ())
	table.insert(focusListeners, listener)
end

function Ui.formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

return Ui
