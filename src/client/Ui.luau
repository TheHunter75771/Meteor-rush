--!strict
-- Small helpers for building UI in code, plus the shared ScreenGui.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Ui = {}

local currentScale = 1
local strokes: { [UIStroke]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Outlines don't follow a UIScale by themselves, so they would look too heavy on
-- a small screen. This keeps them in step with everything else.
local function setThickness(stroke: UIStroke, thickness: number)
	strokes[stroke] = thickness
	stroke.Thickness = math.max(1, thickness * currentScale)
end

Ui.Colors = {
	Panel = Color3.fromRGB(62, 58, 168),
	PanelLight = Color3.fromRGB(92, 104, 226),
	Accent = Color3.fromRGB(255, 176, 46),
	Good = Color3.fromRGB(80, 210, 120),
	Bad = Color3.fromRGB(235, 80, 80),
	Info = Color3.fromRGB(74, 164, 255),
	Text = Color3.new(1, 1, 1),
	Muted = Color3.fromRGB(205, 212, 255),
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
	local old = parent:FindFirstChild("Border")
	local s = if old and old:IsA("UIStroke") then old else Instance.new("UIStroke")
	s.Name = "Border"
	s.Color = color or Color3.new(0, 0, 0)
	setThickness(s, thickness or 2)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

-- A dark outline around the letters, so text reads on any color.
function Ui.outline(label: Instance, thickness: number?): UIStroke
	local old = label:FindFirstChild("TextOutline")
	local s = if old and old:IsA("UIStroke") then old else Instance.new("UIStroke")
	s.Name = "TextOutline"
	s.Color = Ui.Colors.Outline
	setThickness(s, thickness or 2)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = label
	return s
end

-- Shades a box from its own color at the top to a darker one at the bottom.
function Ui.shade(parent: Instance, darkest: number?)
	local bottom = darkest or 0.75
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(bottom, bottom, bottom))
	g.Rotation = 90
	g.Parent = parent
end

-- Gives a box the chunky look: round corners, a thick dark outline and shading.
function Ui.chunky(parent: Instance, radius: number?, thickness: number?)
	Ui.corner(parent, radius or 18)
	Ui.stroke(parent, Ui.Colors.Outline, thickness or 4)
	Ui.shade(parent)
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

-- A plain colored shape, for building small pictures out of. Sizes and places are
-- shares of the box it sits in, measured from its middle.
local function shape(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, turn: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Rotation = turn or 0
	f.Parent = parent
	Ui.corner(f, 5)
	Ui.stroke(f, Ui.Colors.Outline, 2)
	return f
end

export type IconProps = { Size: number, Position: UDim2, AnchorPoint: Vector2?, Parent: Instance }

local function iconBox(name: string, props: IconProps): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromOffset(props.Size, props.Size)
	f.Position = props.Position
	f.AnchorPoint = props.AnchorPoint or Vector2.zero
	f.BackgroundTransparency = 1
	f.Parent = props.Parent
	return f
end

function Ui.bagIcon(props: IconProps): Frame
	local f = iconBox("BagIcon", props)
	shape(f, 0.5, 0.16, 0.34, 0.24, Color3.fromRGB(120, 74, 40))
	shape(f, 0.5, 0.56, 0.78, 0.76, Color3.fromRGB(206, 128, 66))
	shape(f, 0.5, 0.36, 0.86, 0.32, Color3.fromRGB(232, 158, 90))
	shape(f, 0.5, 0.72, 0.46, 0.28, Color3.fromRGB(168, 98, 48))
	return f
end

function Ui.calendarIcon(props: IconProps): Frame
	local f = iconBox("CalendarIcon", props)
	shape(f, 0.5, 0.56, 0.84, 0.76, Color3.fromRGB(255, 250, 240))
	shape(f, 0.5, 0.28, 0.84, 0.26, Color3.fromRGB(235, 80, 80))
	shape(f, 0.3, 0.14, 0.1, 0.22, Color3.fromRGB(205, 212, 235))
	shape(f, 0.7, 0.14, 0.1, 0.22, Color3.fromRGB(205, 212, 235))
	shape(f, 0.5, 0.66, 0.34, 0.3, Color3.fromRGB(255, 205, 60))
	return f
end

function Ui.pickIcon(props: IconProps): Frame
	local f = iconBox("PickIcon", props)
	f.Rotation = 40
	shape(f, 0.5, 0.56, 0.15, 0.88, Color3.fromRGB(186, 118, 62))
	local steel = Color3.fromRGB(226, 236, 250)
	shape(f, 0.24, 0.24, 0.42, 0.17, steel, -24)
	shape(f, 0.76, 0.24, 0.42, 0.17, steel, 24)
	shape(f, 0.5, 0.17, 0.3, 0.22, Color3.fromRGB(170, 184, 208))
	return f
end

function Ui.gearIcon(props: IconProps): Frame
	local f = iconBox("GearIcon", props)
	local steel = Color3.fromRGB(226, 236, 250)
	for turn = 0, 135, 45 do
		shape(f, 0.5, 0.5, 0.24, 1, steel, turn)
	end
	Ui.corner(shape(f, 0.5, 0.5, 0.7, 0.7, steel), 40)
	Ui.corner(shape(f, 0.5, 0.5, 0.3, 0.3, Color3.fromRGB(92, 104, 226)), 40)
	return f
end

function Ui.meteorIcon(props: IconProps): Frame
	local f = iconBox("MeteorIcon", props)
	shape(f, 0.68, 0.24, 0.62, 0.16, Color3.fromRGB(255, 205, 60), -42)
	shape(f, 0.74, 0.42, 0.46, 0.14, Color3.fromRGB(255, 130, 50), -42)
	Ui.corner(shape(f, 0.38, 0.62, 0.62, 0.62, Color3.fromRGB(150, 112, 104)), 40)
	return f
end

function Ui.radioIcon(props: IconProps): Frame
	local f = iconBox("RadioIcon", props)
	shape(f, 0.8, 0.2, 0.07, 0.44, Color3.fromRGB(205, 212, 255), 14)
	shape(f, 0.5, 0.63, 0.96, 0.62, Color3.fromRGB(206, 128, 66))
	Ui.corner(shape(f, 0.32, 0.64, 0.42, 0.42, Color3.fromRGB(70, 52, 60)), 40)
	shape(f, 0.74, 0.53, 0.28, 0.15, Color3.fromRGB(255, 225, 130))
	Ui.corner(shape(f, 0.74, 0.78, 0.15, 0.15, Color3.fromRGB(110, 230, 120)), 40)
	return f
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
	-- Small text gets a thinner outline, or it turns to mush on a phone.
	local small = props.Size.Y.Scale == 0 and props.Size.Y.Offset <= 20
	Ui.outline(l, if small then 1.2 else 2)
	return l
end

local HOVER = 1.06
local PRESSED = 0.88
local HOVER_INFO = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PRESS_INFO = TweenInfo.new(0.06)
local RELEASE_INFO = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local clickSound: Sound? = nil
local function click()
	local sound = clickSound
	if sound == nil then
		local new = Instance.new("Sound")
		new.Name = "Click"
		new.SoundId = Config.Sounds.Click
		new.Volume = 0.3
		new.PlaybackSpeed = 1.7
		new.Parent = SoundService
		clickSound = new
		sound = new
	end
	(sound :: Sound):Play()
end

-- Buttons grow a little under the mouse, squash when pressed and spring back.
local function animateButton(b: TextButton, quiet: boolean?)
	local scale = Instance.new("UIScale")
	scale.Parent = b
	local hovered = false
	local function go(size: number, info: TweenInfo)
		TweenService:Create(scale, info, { Scale = size }):Play()
	end
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.KeyCode == Enum.KeyCode.ButtonA
	end
	b.InputBegan:Connect(function(input)
		if isPress(input) then
			go(PRESSED, PRESS_INFO)
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			hovered = true
			go(HOVER, HOVER_INFO)
		end
	end)
	b.InputEnded:Connect(function(input)
		if isPress(input) then
			go(if hovered then HOVER else 1, RELEASE_INFO)
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			hovered = false
			go(1, HOVER_INFO)
		end
	end)
	if not quiet then
		b.Activated:Connect(click)
	end
end

function Ui.button(
	props: {
		Name: string,
		Text: string,
		Size: UDim2,
		Position: UDim2?,
		AnchorPoint: Vector2?,
		Color: Color3?,
		Quiet: boolean?, -- no click sound, for buttons that are held down
		Parent: Instance,
	}
): TextButton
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

	animateButton(b, props.Quiet)
	return b
end

local screens: { [string]: ScreenGui } = {}
local scales: { UIScale } = {}
local chosenSize = 1 -- from the settings menu
local scaledListeners: { () -> () } = {}

-- Windows and cards that open and close with a pop.
type Pop = {
	Scale: UIScale,
	Fits: boolean, -- shrinks when the screen is too small for it
	Full: number, -- its scale when it is all the way open
	Open: boolean,
	Tween: Tween?,
	Turn: number, -- goes up with every opening and closing
}
local pops: { [GuiObject]: Pop } = setmetatable({}, { __mode = "k" }) :: any

local OPEN_FROM, CLOSE_TO = 0.7, 0.8
local OPEN_INFO = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE_TIME = 0.12
local CLOSE_INFO = TweenInfo.new(CLOSE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

-- Shrinks a window that is too big for a small screen.
local function fitWindow(frame: GuiObject, pop: Pop)
	local gui = frame:FindFirstAncestorOfClass("ScreenGui")
	if pop.Fits and gui and gui.AbsoluteSize.Y > 0 then
		local room = gui.AbsoluteSize / currentScale - Vector2.new(16, 16)
		local full = math.min(1, room.X / frame.Size.X.Offset, room.Y / frame.Size.Y.Offset)
		if full ~= pop.Full then
			pop.Full = full
			if pop.Tween then
				pop.Tween:Cancel()
			end
			pop.Scale.Scale = full
		end
	end
end

local function getPop(frame: GuiObject): Pop
	local known = pops[frame]
	if known then
		return known
	end
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local pop: Pop = { Scale = scale, Fits = false, Full = 1, Open = frame.Visible, Tween = nil, Turn = 0 }
	pops[frame] = pop
	return pop
end

local function rescale()
	local camera = Workspace.CurrentCamera
	if camera then
		local size = camera.ViewportSize
		local shortSide = math.min(size.X, size.Y)
		currentScale = math.clamp(shortSide / Config.Ui.FullSizeAt, Config.Ui.MinScale, Config.Ui.MaxScale) * chosenSize
		for _, scale in scales do
			scale.Scale = currentScale
		end
		for stroke, thickness in strokes do
			setThickness(stroke, thickness)
		end
		for frame, pop in pops do
			fitWindow(frame, pop)
		end
		for _, listener in scaledListeners do
			task.spawn(listener)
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

-- For what stands level with Roblox's own buttons (see TopBar). Windows open over it.
function Ui.getTopScreen(): ScreenGui
	local gui = makeScreen("MeteorRushTop", -1)
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	return gui
end

-- For full-screen views such as the shops. Stays up while the HUD is hidden.
function Ui.getStageScreen(): ScreenGui
	return makeScreen("MeteorRushStage", 5)
end

-- For the main menu, which covers the game. The settings window opens above it.
function Ui.getTitleScreen(): ScreenGui
	return makeScreen("MeteorRushTitle", 50)
end

-- For pop-up messages, which show above everything.
function Ui.getMessageScreen(): ScreenGui
	return makeScreen("MeteorRushMessages", 10)
end

-- For the settings window, which can open on top of anything, also the main menu.
function Ui.getMenuScreen(): ScreenGui
	return makeScreen("MeteorRushSettings", 200)
end

-- Makes all of the UI bigger or smaller than normal (1).
function Ui.setSize(size: number)
	if size ~= chosenSize then
		chosenSize = size
		rescale()
	end
end

-- Runs `listener` whenever the size of the UI has changed.
function Ui.onScaled(listener: () -> ())
	table.insert(scaledListeners, listener)
end

-- Keeps a window with a fixed size inside the screen, however small that is.
function Ui.fit(frame: Frame)
	local gui = frame:FindFirstAncestorOfClass("ScreenGui")
	assert(gui, "a window must be on a screen before Ui.fit")
	local pop = getPop(frame)
	pop.Fits = true
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		fitWindow(frame, pop)
	end)
	fitWindow(frame, pop)
end

-- Call this after changing the size of a window that uses Ui.fit.
function Ui.refit(frame: Frame)
	local pop = pops[frame]
	if pop then
		fitWindow(frame, pop)
	end
end

-- Opens or closes a window or card with a little pop. Use this instead of setting
-- Visible. It may be called again and again with the same value.
function Ui.setOpen(frame: GuiObject, on: boolean)
	local pop = getPop(frame)
	if pop.Open == on then
		return
	end
	pop.Open = on
	pop.Turn += 1
	local turn = pop.Turn
	if pop.Tween then
		pop.Tween:Cancel()
	end
	if on then
		if not frame.Visible then
			pop.Scale.Scale = pop.Full * OPEN_FROM
			frame.Visible = true
		end
	else
		task.delay(CLOSE_TIME, function()
			if pop.Turn == turn then
				frame.Visible = false
			end
		end)
	end
	local tween = TweenService:Create(
		pop.Scale,
		if on then OPEN_INFO else CLOSE_INFO,
		{ Scale = if on then pop.Full else pop.Full * CLOSE_TO }
	)
	pop.Tween = tween
	tween:Play()
end

-- False as soon as a window starts to close, while Visible is still true.
function Ui.isOpen(frame: GuiObject): boolean
	local pop = pops[frame]
	return if pop then pop.Open else frame.Visible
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
	Ui.getTopScreen().Enabled = not on
	for _, listener in focusListeners do
		task.spawn(listener, on)
	end
end

-- Runs now and whenever the player starts or stops using the touch screen. The round
-- thumb buttons are only there for touch: a computer has keys and a mouse for them.
local touching: boolean? = nil
local touchListeners: { (boolean) -> () } = {}
function Ui.onTouch(listener: (touching: boolean) -> ())
	if touching == nil then
		touching = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		UserInputService.LastInputTypeChanged:Connect(function(last)
			local now = touching
			if last == Enum.UserInputType.Touch then
				now = true
			elseif last == Enum.UserInputType.Keyboard or last == Enum.UserInputType.MouseButton1 then
				-- A phone without a keyboard always keeps its buttons.
				now = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
			end
			if now ~= touching then
				touching = now
				for _, each in touchListeners do
					task.spawn(each, now == true)
				end
			end
		end)
	end
	table.insert(touchListeners, listener)
	listener(touching == true)
end

function Ui.isFocused(): boolean
	return focused
end

function Ui.onFocus(listener: (boolean) -> ())
	table.insert(focusListeners, listener)
end

-- 950, 12.5K, 3.4M: for places where a long number has no room.
function Ui.shortNumber(n: number): string
	for _, step in { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } :: { { any } } do
		if n >= step[1] then
			local value = math.floor(n / step[1] * 10) / 10
			return if value >= 100 then `{math.floor(value)}{step[2]}` else `{value}{step[2]}`
		end
	end
	return tostring(math.floor(n))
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
