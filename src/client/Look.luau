--!strict
--[[
	Look: the pieces that give the big screens one style, taken from the save cards on
	the main menu. Used by the main menu, the Skin Stall and the collection book.

	Sizes and places are in pixels before scaling. The 3D models in the scenes come
	from each screen itself.
]]

local Ui = require(script.Parent.Ui)
local UiSound = require(script.Parent.UiSound)

local Look = {}

Look.Night = Ui.Colors.Well -- dark glass
Look.Gold = Color3.fromRGB(255, 206, 84)

local WHITE = Color3.new(1, 1, 1)
local RAYS = 6

-- A plain box without a border. No color makes it invisible.
function Look.box(name: string, size: UDim2, position: UDim2, color: Color3?, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.BorderSizePixel = 0
	if color then
		frame.BackgroundColor3 = color
	else
		frame.BackgroundTransparency = 1
	end
	frame.Parent = parent
	return frame
end

function Look.leftLabel(parent: Instance, name: string, size: Vector2, at: Vector2, color: Color3?): TextLabel
	local label = Ui.label({
		Name = name,
		Text = "",
		Size = UDim2.fromOffset(size.X, size.Y),
		Position = UDim2.fromOffset(at.X, at.Y),
		Color = color,
		Parent = parent,
	})
	label.TextXAlignment = Enum.TextXAlignment.Left
	return label
end

-- A small dark pill with a picture and a few words. Without a picture, the words are
-- in the middle.
function Look.chip(
	parent: Instance,
	name: string,
	width: number,
	at: Vector2,
	icon: ((Ui.IconProps) -> GuiObject)?
): TextLabel
	local pill = Look.box(name, UDim2.fromOffset(width, 34), UDim2.fromOffset(at.X, at.Y), Look.Night, parent)
	Ui.well(pill)
	if icon == nil then
		local words = Look.leftLabel(pill, "Text", Vector2.new(width - 24, 20), Vector2.new(12, 7))
		words.TextXAlignment = Enum.TextXAlignment.Center
		return words
	end
	icon({ Size = 24, Position = UDim2.new(0, 8, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Parent = pill })
	return Look.leftLabel(pill, "Text", Vector2.new(width - 50, 20), Vector2.new(40, 7))
end

export type Bar = { set: (number, number) -> () }

-- How much of something is done: its name and "7/16", with a bar below. 40 high.
function Look.bar(parent: Instance, name: string, width: number, at: Vector2, color: Color3): Bar
	local holder = Look.box(name, UDim2.fromOffset(width, 40), UDim2.fromOffset(at.X, at.Y), nil, parent)
	Look.leftLabel(holder, "What", Vector2.new(width - 70, 19), Vector2.new(2, 0), Ui.Colors.Soft).Text = name
	local count = Ui.label({
		Name = "Count",
		Text = "",
		Size = UDim2.fromOffset(66, 19),
		Position = UDim2.new(1, -68, 0, 0),
		Parent = holder,
	})
	count.TextXAlignment = Enum.TextXAlignment.Right
	local track = Look.box("Track", UDim2.new(1, 0, 0, 14), UDim2.fromOffset(0, 24), Look.Night, holder)
	Ui.well(track, 4)
	local fill = Look.box("Fill", UDim2.fromScale(0, 1), UDim2.new(), color, track)
	Ui.tube(fill, 3)
	return {
		set = function(have, all)
			count.Text = `{have}/{all}`
			fill.Visible = have > 0
			fill.Size = UDim2.fromScale(math.clamp(have / math.max(1, all), 0.05, 1), 1)
		end,
	}
end

-- A round badge with a number or a letter, for the corner of a card.
function Look.badge(parent: Instance, text: string, size: number, at: Vector2, color: Color3): (Frame, TextLabel)
	local badge = Look.box("Badge", UDim2.fromOffset(size, size), UDim2.fromOffset(at.X, at.Y), color, parent)
	badge.ZIndex = 3
	Ui.chunky(badge, size / 2, 3)
	local label = Ui.label({
		Name = "Number",
		Text = text,
		Size = UDim2.fromScale(0.7, 0.7),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = badge,
	})
	return badge, label
end

-- A small flag with a word on it, in the top left corner of a card's picture.
function Look.ribbon(parent: Instance, text: string, color: Color3): (Frame, TextLabel)
	local ribbon = Look.box("Ribbon", UDim2.fromOffset(18 + #text * 8, 20), UDim2.fromOffset(6, 6), color, parent)
	ribbon.ZIndex = 3
	Ui.corner(ribbon, 3)
	Ui.stroke(ribbon, Ui.Colors.Outline, 1.5)
	Ui.shade(ribbon, 0.8)
	local label = Ui.label({
		Name = "Word",
		Text = text,
		Size = UDim2.new(1, -10, 0, 16),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = ribbon,
	})
	return ribbon, label
end

export type Scene = {
	Frame: Frame,
	-- Colors the sky. `strength` is how much of the color it takes, 0.85 if left out.
	setColor: (Color3, number?) -> (),
	setRays: (boolean) -> (),
}

export type SceneOptions = {
	Color: Color3,
	Rays: boolean?, -- soft light beams, for rare things
	Stars: number?,
	Seed: number?, -- other stars for every seed
}

-- A night sky over a dark floor, in the color of what is on show. Put the 3D picture
-- in its Frame.
function Look.scene(parent: Instance, size: Vector2, at: Vector2, options: SceneOptions): Scene
	local panel = Look.box("Scene", UDim2.fromOffset(size.X, size.Y), UDim2.fromOffset(at.X, at.Y), WHITE, parent)
	Ui.well(panel)
	local sky = Instance.new("UIGradient")
	sky.Rotation = 90
	sky.Parent = panel
	-- Soft light behind whatever is on show.
	local glow = Ui.spot(panel, options.Color, 1.25)
	if glow then
		glow.ImageTransparency = 0.12
		glow.Position = UDim2.fromScale(0.5, 0.46)
	end
	local random = Random.new(options.Seed or size.X)
	for _ = 1, options.Stars or 14 do
		local wide = random:NextNumber(2, 5)
		local star = Look.box(
			"Star",
			UDim2.fromOffset(wide, wide),
			UDim2.fromScale(random:NextNumber(0.04, 0.94), random:NextNumber(0.05, 0.6)),
			Ui.Colors.Text,
			panel
		)
		star.BackgroundTransparency = random:NextNumber(0.1, 0.6)
		Ui.corner(star, 3)
	end

	-- The beams fade out before they reach the edge, because Roblox doesn't clip
	-- things that are turned.
	local rays: Frame? = nil
	local function setRays(on: boolean)
		if on and rays == nil then
			local holder = Look.box("Rays", UDim2.fromScale(1, 1), UDim2.new(), nil, panel)
			local long = math.min(size.X, size.Y) - 6
			for i = 0, RAYS - 1 do
				local ray =
					Look.box("Ray", UDim2.fromOffset(long, long * 0.11), UDim2.fromScale(0.5, 0.5), WHITE, holder)
				ray.AnchorPoint = Vector2.new(0.5, 0.5)
				ray.Rotation = 15 + i * 180 / RAYS
				local fade = Instance.new("UIGradient")
				fade.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.32, 0.62),
					NumberSequenceKeypoint.new(0.68, 0.62),
					NumberSequenceKeypoint.new(1, 1),
				})
				fade.Parent = ray
			end
			rays = holder
		end
		if rays then
			rays.Visible = on
		end
	end

	local function setColor(color: Color3, strength: number?)
		if glow then
			glow.ImageColor3 = color:Lerp(WHITE, 0.4)
		end
		sky.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Look.Night:Lerp(color, 0.2)),
			ColorSequenceKeypoint.new(0.74, Look.Night:Lerp(color, strength or 0.85)),
			ColorSequenceKeypoint.new(0.75, Look.Night:Lerp(color, 0.3)), -- the ground
			ColorSequenceKeypoint.new(1, Look.Night),
		})
	end
	setColor(options.Color)
	setRays(options.Rays == true)
	return { Frame = panel, setColor = setColor, setRays = setRays }
end

-- A round gold stand along the bottom of a scene, for the big preview.
function Look.stand(parent: Instance): Frame
	local stand = Look.box("Stand", UDim2.fromOffset(150, 34), UDim2.new(0.5, 0, 1, -8), nil, parent)
	stand.AnchorPoint = Vector2.new(0.5, 1)
	local function layer(y: number, wide: number, tall: number, color: Color3, dark: number)
		local part = Look.box("Layer", UDim2.fromOffset(wide, tall), UDim2.new(0.5, 0, 0, y), color, stand)
		part.AnchorPoint = Vector2.new(0.5, 0)
		Ui.corner(part, tall / 2)
		Ui.stroke(part, Ui.Colors.Outline, 2)
		Ui.shade(part, dark)
	end
	layer(13, 150, 20, Ui.Colors.Panel, 0.6)
	layer(6, 132, 20, Color3.fromRGB(214, 150, 44), 0.6)
	layer(0, 132, 17, Look.Gold, 0.85)
	return stand
end

-- A title bar in the color of the screen: a picture behind dark glass, then the name.
-- 50 high, and it leaves room for a close button of 50 at the right of the window.
function Look.header(
	parent: Instance,
	title: string,
	color: Color3,
	icon: (Ui.IconProps) -> GuiObject
): (Frame, TextLabel)
	local header = Look.box("Header", UDim2.new(1, -78, 0, 50), UDim2.fromOffset(10, 10), color, parent)
	Ui.chunky(header, 18, 3)
	local disc = Look.box("Disc", UDim2.fromOffset(44, 40), UDim2.fromOffset(6, 5), Look.Night, header)
	Ui.tile(disc, color:Lerp(Look.Night, 0.45))
	icon({
		Size = 34,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = disc,
	})
	local label = Look.leftLabel(header, "Title", Vector2.new(230, 34), Vector2.new(58, 9))
	label.Text = title
	return header, label
end

-- The red X in the corner of a window, next to its header.
function Look.close(parent: Instance, onClose: () -> ()): TextButton
	local button = Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.new(1, -10, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = parent,
	})
	button.Activated:Connect(function()
		onClose()
	end)
	return button
end

-- What stands in for a 3D picture that isn't uploaded yet. The others show a bolt.
local PLAIN: { [string]: (Ui.IconProps) -> Frame } = {
	Coin = Ui.coin,
	PickSteel = Ui.pickIcon,
	Gear = Ui.gearIcon,
	Bag2 = Ui.bagIcon,
	Bag3 = Ui.bagIcon,
	Clock = Ui.calendarIcon,
	Gift = Ui.coin,
}

local function plainBolt(props: Ui.IconProps): Frame
	local box = Look.box("PlainIcon", UDim2.fromOffset(props.Size, props.Size), props.Position, nil, props.Parent)
	box.AnchorPoint = props.AnchorPoint or Vector2.zero
	Ui.bolt(box, UDim2.fromScale(0.5, 0.5), math.floor(props.Size * 0.5))
	return box
end

-- One of the 3D pictures, for everything that takes a function drawing an icon.
function Look.icon(name: string): (Ui.IconProps) -> Frame
	return function(props)
		return Ui.picture(name, props, PLAIN[name] or plainBolt)
	end
end

-- A picture on a lit tile, blue if no color is given.
function Look.disc(
	parent: Instance,
	icon: (Ui.IconProps) -> GuiObject,
	size: number,
	at: Vector2,
	color: Color3?
): Frame
	local disc = Look.box("Disc", UDim2.fromOffset(size, size), UDim2.fromOffset(at.X, at.Y), Look.Night, parent)
	Ui.tile(disc, color)
	icon({
		Size = math.floor(size * 0.82),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = disc,
	})
	return disc
end

-- Marks the picked one of a row of cards: a gold edge, and gold light around it.
function Look.pick(card: GuiObject, on: boolean)
	Ui.stroke(card, if on then Look.Gold else Ui.Colors.Outline, if on then 3 else 2)
	local light = card:FindFirstChild("PickLight")
	if light == nil and on then
		light = Ui.glow(card, Look.Gold)
		if light then
			light.Name = "PickLight"
		end
	end
	if light and light:IsA("GuiObject") then
		light.Visible = on
	end
end

export type IconButtonProps = {
	Name: string,
	Text: string,
	Icon: (Ui.IconProps) -> GuiObject,
	IconSize: number,
	IconAt: number, -- middle of the picture, from the left
	TextHeight: number,
	Size: UDim2,
	Position: UDim2,
	Color: Color3,
	Sound: UiSound.Name?,
	Parent: Instance,
}

-- A button with a picture in front of its words.
function Look.iconButton(props: IconButtonProps): TextButton
	local button = Ui.button({
		Name = props.Name,
		Text = "",
		Size = props.Size,
		Position = props.Position,
		Color = props.Color,
		Sound = props.Sound,
		Parent = props.Parent,
	})
	local padding = button:FindFirstChildOfClass("UIPadding")
	if padding then
		padding:Destroy()
	end
	props.Icon({
		Size = props.IconSize,
		Position = UDim2.new(0, props.IconAt, 0.5, -3),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = button,
	})
	local left = props.IconAt + props.IconSize / 2 + 8
	local words = Ui.label({
		Name = "Words",
		Text = props.Text,
		Size = UDim2.new(1, -left - 16, 0, props.TextHeight),
		Position = UDim2.new(0, left, 0.5, -3),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = button,
	})
	words.TextXAlignment = Enum.TextXAlignment.Left
	return button
end

-- A tab: a small button with a picture. 44 high.
function Look.tab(
	parent: Instance,
	name: string,
	text: string,
	width: number,
	at: Vector2,
	icon: (Ui.IconProps) -> GuiObject
): TextButton
	return Look.iconButton({
		Name = name,
		Text = text,
		Icon = icon,
		IconSize = 26,
		IconAt = 25,
		TextHeight = 25,
		Size = UDim2.fromOffset(width, 44),
		Position = UDim2.fromOffset(at.X, at.Y),
		Color = Ui.Colors.CardDeep,
		Sound = "Pick",
		Parent = parent,
	})
end

return Look
