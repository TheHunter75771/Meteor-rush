--!strict
-- Small pictures for the collection book, built from plain shapes: meteors, ores
-- and the book itself. Something not found yet is drawn as a dark shape.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Book = require(ReplicatedStorage.Shared.Book)
local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(script.Parent.Ui)

local BookIcons = {}

local UNKNOWN = Color3.fromRGB(26, 22, 74)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function box(name: string, props: Ui.IconProps): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromOffset(props.Size, props.Size)
	f.Position = props.Position
	f.AnchorPoint = props.AnchorPoint or Vector2.zero
	f.BackgroundTransparency = 1
	f.Parent = props.Parent
	return f
end

-- Places and sizes are shares of the picture, measured from the shape's middle.
local function shape(
	parent: Frame,
	x: number,
	y: number,
	w: number,
	h: number,
	color: Color3,
	turn: number?,
	round: number?,
	outlined: boolean?
)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Rotation = turn or 0
	f.Parent = parent
	Ui.corner(f, round or 5)
	if outlined ~= false then
		Ui.stroke(f, Ui.Colors.Outline, 2)
	end
end

local function meteor(parent: Frame, color: Color3, known: boolean, id: string)
	local function paint(c: Color3): Color3
		return if known then c else UNKNOWN
	end
	local size = if id == "Giant" then 0.76 else 0.6
	if id ~= "Obsidian" then -- obsidian has gone cold, so it has no flames
		shape(parent, 0.7, 0.26, 0.6, 0.17, paint(color:Lerp(WHITE, 0.35)), -45)
		shape(parent, 0.76, 0.44, 0.42, 0.14, paint(color), -45)
		shape(parent, 0.56, 0.22, 0.42, 0.14, paint(color), -45)
	end
	local rock = if id == "Golden"
			or id == "Obsidian"
			or Config.RareMeteors[id]
		then color
		else Color3.fromRGB(116, 86, 84):Lerp(color, 0.25)
	shape(parent, 0.4, 0.6, size, size, paint(rock), 0, 60)
	if known then
		shape(parent, 0.34, 0.52, 0.16, 0.14, rock:Lerp(BLACK, 0.35), 0, 20, false)
		shape(parent, 0.5, 0.7, 0.13, 0.12, rock:Lerp(BLACK, 0.35), 0, 20, false)
		shape(parent, 0.3, 0.72, 0.09, 0.08, color:Lerp(WHITE, 0.4), 0, 20, false)
	end
end

local function ore(parent: Frame, color: Color3, known: boolean, rarity: Book.Rarity)
	local function paint(shade: number): Color3
		if not known then
			return UNKNOWN
		end
		return if shade >= 0 then color:Lerp(WHITE, shade) else color:Lerp(BLACK, -shade)
	end
	if rarity == "Common" then
		-- A small heap of rough stones.
		shape(parent, 0.33, 0.62, 0.42, 0.4, paint(-0.25), 14, 7)
		shape(parent, 0.7, 0.66, 0.36, 0.34, paint(-0.12), -18, 7)
		shape(parent, 0.52, 0.42, 0.46, 0.44, paint(0), 28, 8)
	elseif rarity == "Rare" then
		-- One cut gem.
		shape(parent, 0.5, 0.5, 0.58, 0.58, paint(0), 45, 6)
	else
		-- A star with a gem in it.
		shape(parent, 0.5, 0.5, 0.6, 0.6, paint(-0.15), 0, 5)
		shape(parent, 0.5, 0.5, 0.6, 0.6, paint(0), 45, 5)
	end
	if known then
		if rarity ~= "Common" then
			shape(parent, 0.5, 0.5, 0.3, 0.3, paint(0.4), 45, 3, false)
		end
		shape(parent, 0.42, 0.36, 0.13, 0.08, paint(0.75), -45, 4, false)
	end
end

function BookIcons.find(find: Book.Find, known: boolean, props: Ui.IconProps): Frame
	local f = box("FindIcon", props)
	if find.Rarity then
		ore(f, find.Color, known, find.Rarity)
	else
		meteor(f, find.Color, known, find.Id)
	end
	return f
end

function BookIcons.book(props: Ui.IconProps): Frame
	local f = box("BookIcon", props)
	shape(f, 0.5, 0.56, 0.84, 0.8, Color3.fromRGB(146, 52, 60))
	shape(f, 0.53, 0.48, 0.74, 0.74, Color3.fromRGB(250, 240, 216))
	shape(f, 0.5, 0.44, 0.82, 0.72, Color3.fromRGB(224, 84, 84))
	shape(f, 0.18, 0.44, 0.16, 0.72, Color3.fromRGB(180, 62, 70))
	shape(f, 0.6, 0.43, 0.3, 0.3, Ui.Colors.Gold, 45, 3)
	return f
end

return BookIcons
