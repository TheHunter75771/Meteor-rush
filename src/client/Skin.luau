--!strict
--[[
	Skin: the pictures that make the menus look like real steel, and the 3D icons.

	They are drawn by scripts/make-ui-kit.py into meshes/pictures and uploaded by
	upload-meshes.cmd, which writes their ids to src/first/Pictures.luau. Until a picture is
	uploaded, every function here answers nil and the screens draw plain shapes instead,
	so nothing breaks without them. Use the helpers in Ui, which take care of both.

	Most pictures only hold light and shadow, so the box under them can be any color.
]]

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedFirst = game:GetService("ReplicatedFirst")

local pictures: { [string]: string } = require(ReplicatedFirst:WaitForChild("Loading"):WaitForChild("Pictures"))

local Skin = {}

local UNIT = 1 / 3 -- the pictures have 3 pixels for each unit of the UI

-- How each stretchy picture is cut: its size, how much of its edges must keep their
-- shape, and how far it sticks out of the box it is on, all in its own pixels.
type Cut = { Size: number, Edge: number, Out: number }
local CUTS: { [string]: Cut } = {
	UiFrame = { Size = 270, Edge = 90, Out = 24 },
	UiRim = { Size = 120, Edge = 40, Out = 6 },
	UiButton = { Size = 132, Edge = 44, Out = 0 },
	UiButtonDown = { Size = 132, Edge = 44, Out = 0 },
	UiWell = { Size = 120, Edge = 36, Out = 0 },
	UiShadow = { Size = 264, Edge = 110, Out = 84 },
	UiGlow = { Size = 192, Edge = 74, Out = 48 },
}

local scale = 1
local cuts: { [ImageLabel]: number } = setmetatable({}, { __mode = "k" }) :: any

-- The picture itself, for things that are not on the screen, like smoke.
function Skin.id(name: string): string?
	local id = pictures[name]
	return if id then `rbxassetid://{id}` else nil
end

function Skin.has(name: string): boolean
	return pictures[name] ~= nil
end

local function image(name: string, parent: Instance): ImageLabel?
	local id = pictures[name]
	if id == nil then
		return nil
	end
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Image = `rbxassetid://{id}`
	label.Size = UDim2.fromScale(1, 1)
	label.ZIndex = 0 -- under whatever the box holds
	label.Parent = parent
	return label
end

-- A stretchy picture over the whole of a box. `size` makes its edges thicker or thinner.
function Skin.cover(parent: Instance, name: string, size: number?): ImageLabel?
	local label = image(name, parent)
	if label then
		local cut, share = CUTS[name], size or 1
		local out = cut.Out * UNIT * share
		label.ScaleType = Enum.ScaleType.Slice
		label.SliceCenter = Rect.new(cut.Edge, cut.Edge, cut.Size - cut.Edge, cut.Size - cut.Edge)
		label.SliceScale = UNIT * share * scale
		label.Position = UDim2.fromOffset(-out, -out)
		label.Size = UDim2.new(1, 2 * out, 1, 2 * out)
		cuts[label] = share
	end
	return label
end

-- Shows another picture in a box that already has one, like a pressed button.
function Skin.swap(label: ImageLabel, name: string)
	local id = pictures[name]
	if id then
		label.Image = `rbxassetid://{id}`
	end
end

-- Scratched paint over a box, a little inside its edge so round corners stay clean.
function Skin.paint(parent: Instance, inset: number): ImageLabel?
	local label = image("UiPlate", parent)
	if label then
		label.ScaleType = Enum.ScaleType.Tile
		label.TileSize = UDim2.fromOffset(300, 300)
		label.Position = UDim2.fromOffset(inset, inset)
		label.Size = UDim2.new(1, -2 * inset, 1, -2 * inset)
	end
	return label
end

-- Warning stripes that repeat along a strip `height` high.
function Skin.stripes(parent: Instance, height: number): ImageLabel?
	local label = image("UiHazard", parent)
	if label then
		label.ScaleType = Enum.ScaleType.Tile
		label.TileSize = UDim2.new(0, height * 2, 1, 0)
	end
	return label
end

-- A picture that is simply as big as its box.
function Skin.fill(parent: Instance, name: string): ImageLabel?
	return image(name, parent)
end

-- A 3D icon in a square box, a bit bigger than the box because of its soft shadow.
function Skin.icon(parent: Instance, name: string): ImageLabel?
	local label = image("Icon" .. name, parent)
	if label then
		label.ScaleType = Enum.ScaleType.Fit
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(1.24, 1.24)
		label.ZIndex = 1
	end
	return label
end

-- Edges don't follow the size of the UI by themselves. Ui calls this when it changes.
function Skin.setScale(now: number)
	scale = now
	for label, share in cuts do
		label.SliceScale = UNIT * share * now
	end
end

-- Fetches everything early, so windows don't open half drawn.
function Skin.preload()
	local list = {}
	for name, id in pictures do
		if name:sub(1, 2) == "Ui" or name:sub(1, 4) == "Icon" then
			table.insert(list, `rbxassetid://{id}`)
		end
	end
	if #list > 0 then
		task.spawn(function()
			ContentProvider:PreloadAsync(list)
		end)
	end
end

return Skin
