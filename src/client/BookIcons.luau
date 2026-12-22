--!strict
-- Small flat pictures for the collection book, built from plain shapes: the book
-- itself and one for each page. The finds are 3D (see BookModels).

local Ui = require(script.Parent.Ui)

local BookIcons = {}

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
	round: number?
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
	Ui.stroke(f, Ui.Colors.Outline, 2)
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

local PAGES: { [string]: (Frame) -> () } = {
	Forest = function(f)
		shape(f, 0.5, 0.84, 0.18, 0.3, Color3.fromRGB(140, 88, 52), 0, 3)
		shape(f, 0.5, 0.58, 0.56, 0.56, Color3.fromRGB(58, 150, 84), 45, 4)
		shape(f, 0.5, 0.34, 0.42, 0.42, Color3.fromRGB(96, 196, 104), 45, 4)
	end,
	Lake = function(f)
		shape(f, 0.5, 0.6, 0.7, 0.7, Color3.fromRGB(74, 170, 240), 0, 40)
		shape(f, 0.5, 0.34, 0.42, 0.42, Color3.fromRGB(150, 220, 255), 45, 4)
	end,
	Canyon = function(f)
		shape(f, 0.34, 0.52, 0.42, 0.8, Color3.fromRGB(206, 104, 62), 0, 4)
		shape(f, 0.72, 0.68, 0.4, 0.5, Color3.fromRGB(240, 164, 104), 0, 4)
		shape(f, 0.34, 0.3, 0.46, 0.2, Color3.fromRGB(240, 164, 104), 0, 3)
	end,
	Meadow = function(f)
		for i = 0, 4 do
			local a = i * math.pi * 2 / 5
			shape(f, 0.5 + math.sin(a) * 0.27, 0.5 - math.cos(a) * 0.27, 0.42, 0.42, Color3.new(1, 1, 1), 0, 40)
		end
		shape(f, 0.5, 0.5, 0.36, 0.36, Ui.Colors.Gold, 0, 40)
	end,
}

-- The picture on a page's tab.
function BookIcons.page(id: string, props: Ui.IconProps): Frame
	local draw = PAGES[id]
	if draw == nil then
		return Ui.meteorIcon(props)
	end
	local f = box("PageIcon", props)
	draw(f)
	return f
end

return BookIcons
