--!strict
-- Small helpers for building UI in code, plus the shared ScreenGui.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Skin = require(script.Parent.Skin)
local UiSound = require(script.Parent.UiSound)

local Ui = {}

local currentScale = 1
local strokes: { [UIStroke]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Outlines don't follow a UIScale by themselves, so they would look too heavy on
-- a small screen. This keeps them in step with everything else.
local function setThickness(stroke: UIStroke, thickness: number)
	strokes[stroke] = thickness
	stroke.Thickness = math.max(1, thickness * currentScale)
end

-- Painted steel around dark glass, like the machines in the refinery.
Ui.Colors = {
	Panel = Color3.fromRGB(52, 58, 70),
	PanelLight = Color3.fromRGB(92, 102, 120),
	Accent = Color3.fromRGB(244, 150, 24),
	Good = Color3.fromRGB(48, 176, 92),
	Bad = Color3.fromRGB(214, 58, 54),
	Info = Color3.fromRGB(44, 134, 226),
	Text = Color3.new(1, 1, 1),
	Muted = Color3.fromRGB(190, 200, 216),
	Card = Color3.fromRGB(74, 82, 98),
	CardDeep = Color3.fromRGB(56, 62, 76),
	Off = Color3.fromRGB(104, 112, 130), -- buttons that do nothing right now
	Well = Color3.fromRGB(15, 19, 27), -- dark glass: sunken boxes for numbers and pictures
	Tile = Color3.fromRGB(66, 112, 168), -- behind an icon
	Outline = Color3.fromRGB(11, 13, 18),
	Steel = Color3.fromRGB(186, 196, 212), -- rims, bolts and frames
	Hazard = Color3.fromRGB(250, 178, 26), -- with Outline between: warning stripes
	Gold = Color3.fromRGB(255, 200, 64),
	Soft = Color3.fromRGB(196, 206, 222), -- quiet text on a card
}

-- The letters on the signs in the world. Narrow, so words stay big in small boxes.
Ui.Face = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)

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

local function gray(at: number, light: number): ColorSequenceKeypoint
	return ColorSequenceKeypoint.new(at, Color3.new(light, light, light))
end

-- Light and dark bands at a slant, like brushed steel. It only shades, so the
-- plate can be any color.
local BRUSHED = ColorSequence.new({
	gray(0, 1),
	gray(0.16, 0.9),
	gray(0.22, 0.99),
	gray(0.27, 0.9),
	gray(0.46, 0.82),
	gray(0.52, 0.93),
	gray(0.56, 0.95),
	gray(0.62, 0.8),
	gray(0.8, 0.72),
	gray(0.85, 0.8),
	gray(1, 0.64),
})
-- Bare metal catching the light from above.
local RIM = ColorSequence.new({ gray(0, 1), gray(0.35, 0.62), gray(0.55, 0.78), gray(1, 0.34) })

local STRIPES = 9
local function hazardStripes(): ColorSequence
	local points = {}
	for i = 0, STRIPES - 1 do
		local color = if i % 2 == 0 then Ui.Colors.Hazard else Ui.Colors.Outline
		table.insert(points, ColorSequenceKeypoint.new(i / STRIPES + (if i == 0 then 0 else 0.004), color))
		table.insert(points, ColorSequenceKeypoint.new((i + 1) / STRIPES, color))
	end
	return ColorSequence.new(points)
end

-- Gives a box the refinery look: scratched paint inside a bare metal rim. Windows
-- (a thickness of 5) get a heavy bolted frame. All of it sits at ZIndex 0, so it stays
-- under whatever the box holds. The radius is how round it looks next to other boxes:
-- steel is squarer than the number says.
function Ui.chunky(parent: Instance, radius: number?, thickness: number?)
	local edge = thickness or 4
	local round = math.clamp((radius or 18) * 0.45, 4, 9)
	Ui.corner(parent, round)
	Ui.stroke(parent, Ui.Colors.Outline, if edge >= 4 then 2.5 else 2)
	if Skin.has("UiPlate") then
		local shade = Instance.new("UIGradient")
		shade.Color = ColorSequence.new({ gray(0, 1), gray(1, 0.8) })
		shade.Rotation = 90
		shade.Parent = parent
		Skin.paint(parent, math.ceil(round * 0.3))
		if edge >= 5 then
			Skin.cover(parent, "UiShadow")
			Skin.cover(parent, "UiFrame")
		else
			Skin.cover(parent, "UiRim", if edge >= 4 then 1.15 elseif edge >= 3 then 1 else 0.8)
		end
		return
	end
	local shade = Instance.new("UIGradient")
	shade.Color = BRUSHED
	shade.Rotation = 105
	shade.Parent = parent
	local inset = if edge >= 4 then 4 else 2
	local rim = Instance.new("Frame")
	rim.Name = "Rim"
	rim.AnchorPoint = Vector2.new(0.5, 0.5)
	rim.Position = UDim2.fromScale(0.5, 0.5)
	rim.Size = UDim2.new(1, -2 * inset, 1, -2 * inset)
	rim.BackgroundTransparency = 1
	rim.ZIndex = 0
	rim.Parent = parent
	Ui.corner(rim, math.max(2, round - inset))
	Ui.stroke(rim, Ui.Colors.Steel, if edge >= 4 then 2.5 else 1.5)
	local light = Instance.new("UIGradient")
	light.Color = RIM
	light.Rotation = 90
	light.Parent = rim:FindFirstChild("Border")
end

-- A sunken box behind dark glass, for numbers, pictures and bars.
function Ui.well(parent: GuiObject, radius: number?)
	Ui.corner(parent, radius or 6)
	if Skin.cover(parent, "UiWell") == nil then
		Ui.stroke(parent, Ui.Colors.Outline, 2)
	end
end

-- The filled part of a bar: a lit glass tube in the color of the box.
function Ui.tube(parent: GuiObject, radius: number?)
	Ui.corner(parent, radius or 4)
	if Skin.fill(parent, "UiTube") == nil then
		Ui.shade(parent)
	end
end

-- A soft light around a box that is chosen or wants to be pressed.
function Ui.glow(parent: GuiObject, color: Color3): GuiObject?
	local light = Skin.cover(parent, "UiGlow")
	if light then
		light.ImageColor3 = color
	end
	return light
end

-- A round soft light behind something on show, `size` as a share of its box.
function Ui.spot(parent: GuiObject, color: Color3, size: number): ImageLabel?
	local light = Skin.fill(parent, "UiSpot")
	if light then
		light.ImageColor3 = color
		light.ImageTransparency = 0.35
		light.AnchorPoint = Vector2.new(0.5, 0.5)
		light.Position = UDim2.fromScale(0.5, 0.5)
		light.Size = UDim2.fromScale(size, size)
		light.SizeConstraint = Enum.SizeConstraint.RelativeYY
	end
	return light
end

-- A lit tile behind an icon: a color with a soft light in the middle, so the dark
-- outline of the icon stands out.
function Ui.tile(parent: GuiObject, color: Color3?)
	local base = color or Ui.Colors.Tile
	parent.BackgroundColor3 = base
	Ui.well(parent)
	Ui.spot(parent, base:Lerp(Color3.new(1, 1, 1), 0.6), 1.5)
end

-- A bolt head, `at` its middle.
function Ui.bolt(parent: Instance, at: UDim2, size: number?)
	local bolt = Instance.new("Frame")
	bolt.Name = "Bolt"
	bolt.AnchorPoint = Vector2.new(0.5, 0.5)
	bolt.Position = at
	bolt.Size = UDim2.fromOffset(size or 9, size or 9)
	bolt.BackgroundColor3 = Ui.Colors.Steel
	bolt.ZIndex = 0
	bolt.Parent = parent
	if Skin.fill(bolt, "UiBolt") then
		bolt.BackgroundTransparency = 1
		return
	end
	Ui.corner(bolt, 9)
	Ui.stroke(bolt, Ui.Colors.Outline, 1.5)
	Ui.shade(bolt, 0.45)
	local slot = Instance.new("Frame")
	slot.Name = "Slot"
	slot.AnchorPoint = Vector2.new(0.5, 0.5)
	slot.Position = UDim2.fromScale(0.5, 0.5)
	slot.Size = UDim2.new(0.7, 0, 0, 1.5)
	slot.Rotation = -35
	slot.BackgroundColor3 = Ui.Colors.Outline
	slot.BorderSizePixel = 0
	slot.Parent = bolt
end

-- A bolt in every corner of a box.
function Ui.bolts(parent: Instance, inset: number?, size: number?)
	local d = inset or 12
	Ui.bolt(parent, UDim2.fromOffset(d, d), size)
	Ui.bolt(parent, UDim2.new(1, -d, 0, d), size)
	Ui.bolt(parent, UDim2.new(0, d, 1, -d), size)
	Ui.bolt(parent, UDim2.new(1, -d, 1, -d), size)
end

-- A strip of warning stripes, as on the refinery's gates.
function Ui.hazard(parent: Instance, size: UDim2, position: UDim2, anchor: Vector2?): Frame
	local strip = Instance.new("Frame")
	strip.Name = "Hazard"
	strip.Size = size
	strip.Position = position
	strip.AnchorPoint = anchor or Vector2.zero
	strip.BackgroundColor3 = Color3.new(1, 1, 1)
	strip.BorderSizePixel = 0
	strip.ZIndex = 0
	strip.Parent = parent
	Ui.corner(strip, 3)
	Ui.stroke(strip, Ui.Colors.Outline, 2)
	if size.Y.Offset > 0 and Skin.stripes(strip, size.Y.Offset) then
		return strip
	end
	local stripes = Instance.new("UIGradient")
	stripes.Color = hazardStripes()
	stripes.Rotation = 45
	stripes.Parent = strip
	return strip
end

-- The striped bar bolted onto the top edge of windows and warnings.
function Ui.topper(parent: Instance, width: number)
	local bar = Ui.hazard(parent, UDim2.fromOffset(width, 13), UDim2.fromScale(0.5, 0), Vector2.new(0.5, 0.5))
	bar.Name = "Topper"
	for side = 0, 1 do
		local plate = Instance.new("Frame")
		plate.Name = "Clamp"
		plate.AnchorPoint = Vector2.new(0.5, 0.5)
		plate.Position = UDim2.fromScale(side, 0.5)
		plate.Size = UDim2.fromOffset(20, 19)
		plate.BackgroundColor3 = Color3.fromRGB(128, 138, 164)
		plate.Parent = bar
		Ui.corner(plate, 5)
		Ui.stroke(plate, Ui.Colors.Outline, 2)
		Ui.shade(plate, 0.6)
		Ui.bolt(plate, UDim2.fromScale(0.5, 0.5))
	end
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
	if Skin.icon(coin, "Coin") then
		coin.BackgroundTransparency = 1
		return coin
	end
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
	-- A star stamped in the middle, and a glint on the edge.
	for turn = 0, 45, 45 do
		local point = Instance.new("Frame")
		point.Name = "Star"
		point.AnchorPoint = Vector2.new(0.5, 0.5)
		point.Position = UDim2.fromScale(0.5, 0.5)
		point.Size = UDim2.fromScale(0.56, 0.56)
		point.Rotation = turn
		point.BackgroundColor3 = Color3.fromRGB(232, 156, 28)
		point.BorderSizePixel = 0
		point.Parent = inner
	end
	local glint = Instance.new("Frame")
	glint.Name = "Glint"
	glint.AnchorPoint = Vector2.new(0.5, 0.5)
	glint.Position = UDim2.fromScale(0.27, 0.22)
	glint.Size = UDim2.fromScale(0.24, 0.1)
	glint.Rotation = -42
	glint.BackgroundColor3 = Color3.new(1, 1, 1)
	glint.BackgroundTransparency = 0.15
	glint.BorderSizePixel = 0
	glint.Parent = coin
	Ui.corner(glint, 4)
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

-- An empty square for a picture, `true` if the 3D one is in it already.
function Ui.iconBox(name: string, picture: string, props: IconProps): (Frame, boolean)
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromOffset(props.Size, props.Size)
	f.Position = props.Position
	f.AnchorPoint = props.AnchorPoint or Vector2.zero
	f.BackgroundTransparency = 1
	f.Parent = props.Parent
	return f, Skin.icon(f, picture) ~= nil
end

function Ui.bagIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("BagIcon", "Bag2", props)
	if done then
		return f
	end
	shape(f, 0.5, 0.16, 0.34, 0.24, Color3.fromRGB(120, 74, 40))
	shape(f, 0.5, 0.56, 0.78, 0.76, Color3.fromRGB(206, 128, 66))
	shape(f, 0.5, 0.36, 0.86, 0.32, Color3.fromRGB(232, 158, 90))
	shape(f, 0.5, 0.72, 0.46, 0.28, Color3.fromRGB(168, 98, 48))
	shape(f, 0.5, 0.52, 0.16, 0.2, Color3.fromRGB(255, 205, 60)) -- the buckle
	-- Ore peeking out of the top
	shape(f, 0.3, 0.16, 0.2, 0.2, Color3.fromRGB(190, 120, 255), 45)
	shape(f, 0.68, 0.14, 0.17, 0.17, Color3.fromRGB(120, 220, 255), 30)
	return f
end

function Ui.calendarIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("CalendarIcon", "Calendar", props)
	if done then
		return f
	end
	shape(f, 0.5, 0.56, 0.84, 0.76, Color3.fromRGB(255, 250, 240))
	shape(f, 0.5, 0.28, 0.84, 0.26, Color3.fromRGB(235, 80, 80))
	shape(f, 0.3, 0.14, 0.1, 0.22, Color3.fromRGB(205, 212, 235))
	shape(f, 0.7, 0.14, 0.1, 0.22, Color3.fromRGB(205, 212, 235))
	shape(f, 0.5, 0.66, 0.34, 0.3, Color3.fromRGB(255, 205, 60))
	return f
end

function Ui.pickIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("PickIcon", "PickSteel", props)
	if done then
		return f
	end
	f.Rotation = 40
	shape(f, 0.5, 0.56, 0.15, 0.88, Color3.fromRGB(186, 118, 62))
	local steel = Color3.fromRGB(226, 236, 250)
	shape(f, 0.24, 0.24, 0.42, 0.17, steel, -24)
	shape(f, 0.76, 0.24, 0.42, 0.17, steel, 24)
	shape(f, 0.5, 0.17, 0.3, 0.22, Color3.fromRGB(170, 184, 208))
	return f
end

function Ui.gearIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("GearIcon", "Gear", props)
	if done then
		return f
	end
	local steel = Color3.fromRGB(226, 236, 250)
	for turn = 0, 135, 45 do
		shape(f, 0.5, 0.5, 0.24, 1, steel, turn)
	end
	Ui.corner(shape(f, 0.5, 0.5, 0.7, 0.7, steel), 40)
	Ui.corner(shape(f, 0.5, 0.5, 0.3, 0.3, Color3.fromRGB(255, 176, 46)), 40)
	return f
end

function Ui.meteorIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("MeteorIcon", "Meteor", props)
	if done then
		return f
	end
	shape(f, 0.68, 0.24, 0.62, 0.16, Color3.fromRGB(255, 205, 60), -42)
	shape(f, 0.74, 0.42, 0.46, 0.14, Color3.fromRGB(255, 130, 50), -42)
	Ui.corner(shape(f, 0.38, 0.62, 0.62, 0.62, Color3.fromRGB(150, 112, 104)), 40)
	Ui.corner(shape(f, 0.28, 0.54, 0.17, 0.17, Color3.fromRGB(104, 72, 74)), 40)
	Ui.corner(shape(f, 0.48, 0.72, 0.2, 0.2, Color3.fromRGB(255, 130, 50)), 40)
	return f
end

function Ui.friendsIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("FriendsIcon", "Friends", props)
	if done then
		return f
	end
	for side, color in { Color3.fromRGB(90, 160, 255), Color3.fromRGB(120, 220, 255) } do
		local x = if side == 1 then 0.68 else 0.36
		Ui.corner(shape(f, x, 0.8, 0.52, 0.4, color), 8)
		Ui.corner(shape(f, x, 0.36, 0.38, 0.38, Color3.fromRGB(255, 214, 170)), 40)
	end
	return f
end

function Ui.crownIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("CrownIcon", "Crown", props)
	if done then
		return f
	end
	local gold = Color3.fromRGB(255, 226, 110)
	shape(f, 0.2, 0.46, 0.26, 0.5, gold, -18)
	shape(f, 0.8, 0.46, 0.26, 0.5, gold, 18)
	shape(f, 0.5, 0.42, 0.3, 0.6, gold)
	shape(f, 0.5, 0.78, 0.86, 0.26, Color3.fromRGB(255, 180, 50))
	return f
end

function Ui.heartIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("HeartIcon", "Heart", props)
	if done then
		return f
	end
	local red = Color3.fromRGB(255, 96, 120)
	Ui.corner(shape(f, 0.3, 0.36, 0.48, 0.48, red), 40)
	Ui.corner(shape(f, 0.7, 0.36, 0.48, 0.48, red), 40)
	shape(f, 0.5, 0.52, 0.5, 0.5, red, 45)
	return f
end

function Ui.radioIcon(props: IconProps): Frame
	local f, done = Ui.iconBox("RadioIcon", "Radio", props)
	if done then
		return f
	end
	shape(f, 0.8, 0.2, 0.07, 0.44, Color3.fromRGB(205, 212, 255), 14)
	shape(f, 0.5, 0.63, 0.96, 0.62, Color3.fromRGB(206, 128, 66))
	Ui.corner(shape(f, 0.32, 0.64, 0.42, 0.42, Color3.fromRGB(70, 52, 60)), 40)
	shape(f, 0.74, 0.53, 0.28, 0.15, Color3.fromRGB(255, 225, 130))
	Ui.corner(shape(f, 0.74, 0.78, 0.15, 0.15, Color3.fromRGB(110, 230, 120)), 40)
	return f
end

local LINE = 1.2

-- A 3D picture by its name (meshes/pictures/Icon...). `plain` draws something close to
-- it until that picture is there.
function Ui.picture(name: string, props: IconProps, plain: ((IconProps) -> Frame)?): Frame
	if plain and not Skin.has("Icon" .. name) then
		return plain(props)
	end
	return (Ui.iconBox(name .. "Icon", name, props))
end

-- The pickaxe a player really holds.
function Ui.pickaxeIcon(id: string, props: IconProps): Frame
	return Ui.picture("Pick" .. id, props, Ui.pickIcon)
end

-- The backpack of a level, from 1.
function Ui.backpackIcon(level: number, props: IconProps): Frame
	return Ui.picture("Bag" .. level, props, Ui.bagIcon)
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
	-- These letters have more air above and below than others, so a line gets a taller
	-- box around the same middle.
	if props.Size.Y.Scale == 0 then
		local more = props.Size.Y.Offset * (LINE - 1)
		l.Size += UDim2.fromOffset(0, more)
		l.Position += UDim2.fromOffset(0, more * (l.AnchorPoint.Y - 0.5))
	end
	l.BackgroundTransparency = 1
	l.TextColor3 = props.Color or Ui.Colors.Text
	l.FontFace = Ui.Face
	l.TextScaled = true
	l.Parent = props.Parent
	-- Small text gets a thinner outline, or it turns to mush on a phone.
	local small = props.Size.Y.Scale == 0 and props.Size.Y.Offset <= 20
	Ui.outline(l, if small then 1 else 1.5)
	return l
end

local HOVER = 1.06
local PRESSED = 0.96
local LIP = 8 -- height of the lower layer of a button in its picture
local SINK = 5 -- how far the face goes down, the same as in the picture of a pressed button
local HOVER_INFO = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PRESS_INFO = TweenInfo.new(0.06)
local RELEASE_INFO = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- Pushes the face of a button down onto its lower layer, with everything on it.
local function makeSink(b: TextButton): (boolean) -> ()
	local steel = b:FindFirstChild("UiButton") :: ImageLabel?
	if steel == nil or not Skin.has("UiButtonDown") then
		return function() end
	end
	local moved: { [GuiObject]: UDim2 } = {} -- where each thing was put
	local isDown = false
	return function(down)
		if down == isDown then
			return
		end
		isDown = down
		Skin.swap(steel, if down then "UiButtonDown" else "UiButton")
		if down then
			for _, child in b:GetChildren() do
				if child:IsA("GuiObject") and child.ZIndex > 0 then
					child.Position += UDim2.fromOffset(0, SINK)
					moved[child] = child.Position
				end
			end
		else
			for child, at in moved do
				if child.Position == at then -- else the screen has placed it again
					child.Position -= UDim2.fromOffset(0, SINK)
				end
			end
			table.clear(moved)
		end
	end
end

-- Buttons grow a little under the mouse, sink when pressed and spring back.
local function animateButton(b: TextButton)
	local sink = makeSink(b)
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
			sink(true)
			go(PRESSED, PRESS_INFO)
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			hovered = true
			go(HOVER, HOVER_INFO)
		end
	end)
	b.InputEnded:Connect(function(input)
		if isPress(input) then
			sink(false)
			go(if hovered then HOVER else 1, RELEASE_INFO)
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			hovered = false
			sink(false)
			go(1, HOVER_INFO)
		end
	end)
end

-- The steel of a button lies over its own text, so the words go on a label on top.
-- Scripts keep changing the button's Text and TextColor3 as always.
local function buttonWords(b: TextButton, round: boolean?)
	local lip = if round then 0 else LIP
	b.TextTransparency = 1
	local words = Ui.label({
		Name = "ButtonText",
		Text = b.Text,
		Size = if round then UDim2.fromScale(0.74, 0.44) else UDim2.new(0.86, 0, 0.8, -lip),
		Position = UDim2.new(0.5, 0, 0.5, -lip / 2),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = b,
	})
	for _, property in { "Text", "TextColor3", "TextScaled", "TextSize" } do
		b:GetPropertyChangedSignal(property :: any):Connect(function()
			(words :: any)[property] = (b :: any)[property]
		end)
	end
end

-- A button without the steel picture. The darker lip along the bottom makes it look
-- thick. It only shades, so changing BackgroundColor3 still recolors the whole button.
local function drawButton(b: TextButton)
	Ui.stroke(b, Ui.Colors.Outline, 3)
	Ui.outline(b)
	local lip = Instance.new("UIGradient")
	lip.Rotation = 90
	lip.Color = ColorSequence.new({
		gray(0, 1),
		gray(0.09, 1),
		gray(0.1, 0.9),
		gray(0.45, 0.95),
		gray(0.46, 0.88),
		gray(0.84, 0.84),
		gray(0.85, 0.66),
		gray(1, 0.66),
	})
	lip.Parent = b
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.24, 0)
	padding.PaddingLeft = UDim.new(0.08, 0)
	padding.PaddingRight = UDim.new(0.08, 0)
	padding.Parent = b
end

-- A round button, for what a thumb presses while playing. Like the others it is lit from
-- above, with a bright steel edge, and BackgroundColor3 colors all of it.
local function drawRound(b: TextButton)
	Ui.corner(b, 200) -- never more than half of its size
	Ui.stroke(b, Ui.Colors.Outline, 3)
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new({ gray(0, 1), gray(0.5, 0.92), gray(1, 0.62) })
	shade.Parent = b
	local rim = Instance.new("Frame")
	rim.Name = "Rim"
	rim.Size = UDim2.new(1, -8, 1, -8)
	rim.Position = UDim2.fromScale(0.5, 0.5)
	rim.AnchorPoint = Vector2.new(0.5, 0.5)
	rim.BackgroundColor3 = Color3.new(1, 1, 1)
	rim.ZIndex = 0
	rim.Parent = b
	Ui.corner(rim, 200)
	Ui.stroke(rim, Ui.Colors.Steel, 3)
	local shine = Instance.new("UIGradient")
	shine.Rotation = 90
	shine.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.68),
		NumberSequenceKeypoint.new(0.48, 0.92),
		NumberSequenceKeypoint.new(0.5, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	shine.Parent = rim
end

function Ui.button(
	props: {
		Name: string,
		Text: string,
		Size: UDim2,
		Position: UDim2?,
		AnchorPoint: Vector2?,
		Color: Color3?,
		Quiet: boolean?, -- no sounds, for buttons that are held down
		Round: boolean?, -- for thumbs on a touch screen
		Sound: UiSound.Name?, -- when pressed; "Press" if left out, "Pick" for one of several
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
	b.FontFace = Ui.Face
	b.TextScaled = true
	b.AutoButtonColor = true
	b.Parent = props.Parent
	Ui.corner(b, 8)
	if props.Round then
		drawRound(b)
		buttonWords(b, true)
	elseif Skin.cover(b, "UiButton") then
		buttonWords(b)
	else
		drawButton(b)
	end

	animateButton(b)
	if not props.Quiet then
		UiSound.button(b, props.Sound)
	end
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
local focused = false -- something fills the screen
local windowsOpen = 0 -- how many windows (Ui.fit) are open

-- On a phone, what you play with makes room for an open window.
local function updateScreens()
	local show: { [string]: boolean } = {
		MeteorRushHUD = not focused,
		MeteorRushTop = not focused,
		MeteorRushPlay = not focused and windowsOpen == 0,
	}
	for name, on in show do
		local gui = screens[name]
		if gui then
			gui.Enabled = on
		end
	end
end

local OPEN_FROM, CLOSE_TO = 0.7, 0.8
local OPEN_INFO = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE_TIME = 0.12
local CLOSE_INFO = TweenInfo.new(CLOSE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

-- Shrinks a window that is too big for a small screen.
local function fitWindow(frame: GuiObject, pop: Pop)
	local gui = frame:FindFirstAncestorOfClass("ScreenGui")
	if pop.Fits and gui and gui.AbsoluteSize.Y > 0 then
		local room = gui.AbsoluteSize / currentScale - Vector2.new(24, 24) -- the frame sticks out a little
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
		Skin.setScale(currentScale)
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

-- A phone or tablet without a keyboard. Its screen is small and shared with two thumbs,
-- so it shows less at once than a computer does. This never changes while playing.
local phone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
function Ui.isPhone(): boolean
	return phone
end

-- For what you play with: thumb buttons, quest cards, boosts. On a phone all of it steps
-- aside while a window is open. On a computer it is the same as Ui.getScreen.
function Ui.getPlayScreen(): ScreenGui
	return if Ui.isPhone() then makeScreen("MeteorRushPlay", -2) else Ui.getScreen()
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

-- For every window: stripes and bolts on its frame, and a fixed size that still fits
-- inside the screen, however small that is.
function Ui.fit(frame: Frame)
	local gui = frame:FindFirstAncestorOfClass("ScreenGui")
	assert(gui, "a window must be on a screen before Ui.fit")
	local pop = getPop(frame)
	pop.Fits = true
	if not Skin.has("UiFrame") then
		Ui.bolts(frame, 13)
	end
	Ui.topper(frame, 170)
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
-- Visible. It may be called again and again with the same value. Windows (Ui.fit) are
-- heard too; bars and cards that come and go by themselves are not.
function Ui.setOpen(frame: GuiObject, on: boolean)
	local pop = getPop(frame)
	if pop.Open == on then
		return
	end
	pop.Open = on
	pop.Turn += 1
	local turn = pop.Turn
	if pop.Fits then
		UiSound.play(if on then "Open" else "Close")
		windowsOpen += if on then 1 else -1
		updateScreens()
	end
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

local focusListeners: { (boolean) -> () } = {}

-- While something fills the screen (a shop), the HUD steps aside.
function Ui.setFocused(on: boolean)
	if on == focused then
		return
	end
	focused = on
	updateScreens()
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
		touching = Ui.isPhone()
		UserInputService.LastInputTypeChanged:Connect(function(last)
			local now = touching
			if last == Enum.UserInputType.Touch then
				now = true
			elseif last == Enum.UserInputType.Keyboard or last == Enum.UserInputType.MouseButton1 then
				-- A phone without a keyboard always keeps its buttons.
				now = Ui.isPhone()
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

-- Whether a message that comes by itself should wait: something fills the screen, or a
-- phone has a window open.
function Ui.isCovered(): boolean
	return focused or (Ui.isPhone() and windowsOpen > 0)
end

function Ui.onFocus(listener: (boolean) -> ())
	table.insert(focusListeners, listener)
end

-- Like "4:05".
function Ui.formatClock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- Like "5 h 12 min", rounded up to whole minutes.
function Ui.formatWait(seconds: number): string
	local minutes = math.ceil(seconds / 60)
	local hours = minutes // 60
	return if hours > 0 then `{hours} h {minutes % 60} min` else `{minutes} min`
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
