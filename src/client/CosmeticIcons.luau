--!strict
-- Small flat pictures for the Skin Stall screen: its tabs, prices and ticks.

local Ui = require(script.Parent.Ui)

local CosmeticIcons = {}

CosmeticIcons.Shard = Color3.fromRGB(120, 232, 255)

local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local STEEL = rgb(226, 236, 250)
local GOLD = rgb(255, 206, 84)

type Piece = (x: number, y: number, w: number, h: number, color: Color3, turn: number?, round: number?) -> Frame

-- An empty square to draw in, and a function that adds outlined shapes. Sizes and
-- places are shares of the square.
-- With the 3D picture there, nothing needs drawing.
local function canvas(name: string, picture: string, props: Ui.IconProps): (Frame, Piece, boolean)
	local icon, done = Ui.iconBox(name, picture, props)
	return icon,
		function(x, y, w, h, color, turn, round)
			local f = Instance.new("Frame")
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Position = UDim2.fromScale(x, y)
			f.Size = UDim2.fromScale(w, h)
			f.Rotation = turn or 0
			f.BackgroundColor3 = color
			f.BorderSizePixel = 0
			f.Parent = icon
			Ui.corner(f, round or 4)
			Ui.stroke(f, Ui.Colors.Outline, 2)
			return f
		end,
		done
end

-- A gem on its corner, with a bright side.
function CosmeticIcons.shard(props: Ui.IconProps): Frame
	local icon, piece, done = canvas("Shard", "Shard", props)
	if done then
		return icon
	end
	Ui.shade(piece(0.5, 0.5, 0.66, 0.66, CosmeticIcons.Shard, 45), 0.6)
	local gleam = piece(0.42, 0.4, 0.2, 0.2, WHITE, 45, 2)
	gleam.BackgroundTransparency = 0.3
	local edge = gleam:FindFirstChild("Border")
	if edge then
		edge:Destroy()
	end
	return icon
end

function CosmeticIcons.crate(props: Ui.IconProps): Frame
	local icon, piece, done = canvas("CrateIcon", "Crate", props)
	if done then
		return icon
	end
	piece(0.5, 0.64, 0.84, 0.56, rgb(128, 74, 206))
	piece(0.5, 0.3, 0.94, 0.26, rgb(164, 108, 240))
	piece(0.5, 0.46, 0.26, 0.26, GOLD, 45)
	return icon
end

-- Three streaks, long to short.
function CosmeticIcons.trail(props: Ui.IconProps): Frame
	local icon, piece, done = canvas("TrailIcon", "Meteor", props)
	if done then
		return icon
	end
	piece(0.42, 0.76, 0.5, 0.16, rgb(255, 90, 90), -24, 10)
	piece(0.48, 0.52, 0.76, 0.18, rgb(255, 160, 60), -24, 10)
	piece(0.56, 0.28, 0.88, 0.2, rgb(255, 224, 110), -24, 10)
	return icon
end

-- A paint roller.
function CosmeticIcons.paint(props: Ui.IconProps): Frame
	local icon, piece, done = canvas("PaintIcon", "Paint", props)
	if done then
		return icon
	end
	piece(0.88, 0.36, 0.1, 0.34, STEEL)
	piece(0.68, 0.52, 0.46, 0.1, STEEL)
	piece(0.5, 0.78, 0.18, 0.42, rgb(206, 128, 66))
	piece(0.44, 0.22, 0.82, 0.32, rgb(110, 214, 140))
	return icon
end

function CosmeticIcons.drone(props: Ui.IconProps): Frame
	local icon, piece, done = canvas("DroneIcon", "Drone", props)
	if done then
		return icon
	end
	piece(0.5, 0.4, 0.8, 0.12, rgb(96, 104, 130))
	piece(0.18, 0.24, 0.4, 0.12, STEEL, 0, 10)
	piece(0.82, 0.24, 0.4, 0.12, STEEL, 0, 10)
	piece(0.5, 0.56, 0.52, 0.52, rgb(255, 184, 60), 0, 8)
	piece(0.5, 0.56, 0.24, 0.24, rgb(80, 220, 255), 0, 20)
	return icon
end

-- A present, for the Starter Bundle.
function CosmeticIcons.gift(props: Ui.IconProps): Frame
	local icon, piece, done = canvas("GiftIcon", "Gift", props)
	if done then
		return icon
	end
	local ribbon = rgb(255, 92, 120)
	piece(0.34, 0.16, 0.34, 0.2, ribbon, 28, 8)
	piece(0.66, 0.16, 0.34, 0.2, ribbon, -28, 8)
	piece(0.5, 0.68, 0.78, 0.54, rgb(64, 214, 200))
	piece(0.5, 0.38, 0.92, 0.24, rgb(110, 240, 226))
	piece(0.5, 0.6, 0.2, 0.68, ribbon)
	return icon
end

-- A white tick in a green circle: you own this.
function CosmeticIcons.tick(props: Ui.IconProps): Frame
	local icon, _, done = canvas("Tick", "Tick", props)
	icon.ZIndex = 4
	if done then
		return icon
	end
	icon.BackgroundTransparency = 0
	icon.BackgroundColor3 = Ui.Colors.Good
	Ui.corner(icon, props.Size)
	Ui.stroke(icon, Ui.Colors.Outline, 2)
	for _, line in { { 0.34, 0.57, 0.28, 45 }, { 0.58, 0.48, 0.5, -50 } } do
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(line[1], line[2])
		f.Size = UDim2.fromScale(line[3], 0.16)
		f.Rotation = line[4]
		f.BackgroundColor3 = WHITE
		f.BorderSizePixel = 0
		f.Parent = icon
	end
	return icon
end

return CosmeticIcons
