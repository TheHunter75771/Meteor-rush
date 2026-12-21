--!strict
--[[
	Backdrop: the picture behind the loading page.

	The real one is painted (meshes/pictures/Loading.jpg, uploaded by
	upload-meshes.cmd). Under it is a night over the village drawn from plain
	shapes, for the moment before the picture arrives. Embers drift over both.
]]

local Logo = require(script.Parent.Logo)

local Backdrop = {}

local ZOOM_TIME = 40 -- seconds for the painted picture to grow to ZOOM
local ZOOM = 1.08
local EMBERS = 26

local random = Random.new(11) -- the same stars every time

local function shape(
	parent: Instance,
	name: string,
	size: UDim2,
	position: UDim2,
	color: Color3,
	roundness: number?
): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	if roundness then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(roundness, 0)
		corner.Parent = frame
	end
	return frame
end

-- A soft light: circles in circles.
local function glow(parent: Instance, position: UDim2, size: number, color: Color3)
	for i = 1, 5 do
		local ring = shape(parent, "Glow", UDim2.fromOffset(size * i / 5, size * i / 5), position, color, 0.5)
		ring.BackgroundTransparency = 0.9
	end
end

local function paintSky(sky: Frame, scale: number)
	local shades = Instance.new("UIGradient")
	shades.Rotation = 90
	shades.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(16, 12, 50)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(70, 38, 134)),
		ColorSequenceKeypoint.new(0.72, Color3.fromRGB(196, 74, 138)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 158, 92)),
	})
	shades.Parent = sky
	for i = 1, 90 do
		local size = random:NextNumber(1.5, 5)
		local star = shape(
			sky,
			"Star",
			UDim2.fromOffset(size, size),
			UDim2.fromScale(random:NextNumber(), random:NextNumber() * 0.6),
			if i % 4 == 0 then Color3.fromRGB(255, 224, 150) else Color3.new(1, 1, 1),
			0.5
		)
		star.BackgroundTransparency = random:NextNumber(0, 0.6)
	end
	local moon = UDim2.fromScale(0.8, 0.2)
	glow(sky, moon, 420 * scale, Color3.fromRGB(190, 170, 255))
	shape(sky, "Moon", UDim2.fromOffset(130 * scale, 130 * scale), moon, Color3.fromRGB(240, 232, 255), 0.5)
	for _, crater in { Vector3.new(-28, -18, 30), Vector3.new(22, 8, 40), Vector3.new(-12, 34, 22) } do
		shape(
			sky,
			"Crater",
			UDim2.fromOffset(crater.Z * scale, crater.Z * scale),
			moon + UDim2.fromOffset(crater.X * scale, crater.Y * scale),
			Color3.fromRGB(208, 196, 238),
			0.5
		)
	end
end

-- Mountains: squares standing on a corner, mostly below the edge, with snow on top.
local function paintMountains(sky: Frame, scale: number)
	for _, layer in
		{
			{ Color = Color3.fromRGB(150, 82, 160), Size = 520, Sink = 40, Shift = 0.03, Snow = true },
			{ Color = Color3.fromRGB(98, 50, 126), Size = 420, Sink = 60, Shift = 0.1, Snow = false },
		}
	do
		for i = 0, 6 do
			local size = (layer.Size + random:NextNumber(-90, 60)) * scale
			local at = UDim2.new(i / 6 + layer.Shift - 0.06, 0, 1, layer.Sink * scale)
			shape(sky, "Mountain", UDim2.fromOffset(size, size), at, layer.Color).Rotation = 45
			if layer.Snow then
				local cap = shape(
					sky,
					"Snow",
					UDim2.fromOffset(size * 0.2, size * 0.2),
					at - UDim2.fromOffset(0, size * 0.566),
					Color3.fromRGB(246, 220, 240)
				)
				cap.Rotation = 45
			end
		end
	end
end

local function paintVillage(sky: Frame, scale: number)
	local dark = Color3.fromRGB(40, 24, 74)
	local lit = Color3.fromRGB(255, 208, 110)
	for i = 0, 4 do -- hills
		shape(
			sky,
			"Hill",
			UDim2.new(0.5, 0, 0, 420 * scale),
			UDim2.new(i / 4, 0, 1, (110 + (i % 2) * 40) * scale),
			dark,
			0.5
		)
	end
	for i = 0, 8 do
		local x = 0.04 + i * 0.115
		local width = random:NextNumber(74, 104) * scale
		local tall = random:NextNumber(60, 90) * scale
		local ground = UDim2.new(x, 0, 1, -76 * scale)
		local roof =
			shape(sky, "Roof", UDim2.fromOffset(width * 0.8, width * 0.8), ground - UDim2.fromOffset(0, tall), dark)
		roof.Rotation = 45
		shape(sky, "House", UDim2.fromOffset(width, tall * 2), ground, dark)
		for side = -1, 1, 2 do
			local window = ground + UDim2.fromOffset(side * width * 0.24, -tall * 0.5)
			glow(sky, window, 70 * scale, lit)
			shape(sky, "Window", UDim2.fromOffset(width * 0.2, width * 0.24), window, lit, 0.15)
		end
	end
end

export type Backdrop = { step: (number) -> () }

function Backdrop.create(parent: Instance, scale: number): Backdrop
	local sky = Instance.new("Frame") -- its own box, because shading the group would tint everything
	sky.Name = "Sky"
	sky.Size = UDim2.fromScale(1, 1)
	sky.BackgroundColor3 = Color3.new(1, 1, 1)
	sky.BorderSizePixel = 0
	sky.ClipsDescendants = true
	sky.Parent = parent
	paintSky(sky, scale)
	paintMountains(sky, scale)
	Logo.meteor(sky, 110 * scale, UDim2.fromScale(0.9, 0.44), 1)
	Logo.meteor(sky, 54 * scale, UDim2.fromScale(0.13, 0.3), 1)
	Logo.meteor(sky, 34 * scale, UDim2.fromScale(0.3, 0.55), 1)
	paintVillage(sky, scale)

	local painting = Logo.picture("Loading", parent)
	local zoom = Instance.new("UIScale")
	if painting then
		painting.AnchorPoint = Vector2.new(0.5, 0.5)
		painting.Position = UDim2.fromScale(0.5, 0.5)
		painting.ScaleType = Enum.ScaleType.Crop
		painting.ImageTransparency = 1
		zoom.Parent = painting
	end

	-- Darker along the bottom, where the bar and the tip are.
	local shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.AnchorPoint = Vector2.new(0, 1)
	shade.Position = UDim2.fromScale(0, 1)
	shade.Size = UDim2.fromScale(1, 0.42)
	shade.BackgroundColor3 = Color3.fromRGB(16, 8, 40)
	shade.BorderSizePixel = 0
	shade.Parent = parent
	local fade = Instance.new("UIGradient")
	fade.Rotation = 90
	fade.Transparency = NumberSequence.new(1, 0.08)
	fade.Parent = shade

	local embers: { { frame: Frame, x: number, speed: number, late: number } } = {}
	for i = 1, EMBERS do
		local size = random:NextNumber(3, 8) * scale
		local color = if i % 3 == 0 then Color3.fromRGB(255, 226, 130) else Color3.fromRGB(255, 140, 56)
		local ember = shape(parent, "Ember", UDim2.fromOffset(size, size), UDim2.fromScale(0, 1), color, 0.5)
		table.insert(embers, {
			frame = ember,
			x = random:NextNumber(),
			speed = random:NextNumber(0.05, 0.13),
			late = random:NextNumber(),
		})
	end

	local age = 0
	return {
		step = function(dt)
			age += dt
			for _, ember in embers do
				local way = (ember.late + age * ember.speed) % 1 -- 0 at the bottom, 1 gone
				ember.frame.Position =
					UDim2.fromScale(ember.x + 0.02 * math.sin(age + ember.late * 9), 1.02 - way * 0.8)
				ember.frame.BackgroundTransparency = 0.15 + 0.85 * way
			end
			if painting then
				zoom.Scale = 1 + (ZOOM - 1) * math.min(1, age / ZOOM_TIME)
				if painting.IsLoaded and painting.ImageTransparency > 0 then
					painting.ImageTransparency = math.max(0, painting.ImageTransparency - dt * 3)
					sky.Visible = painting.ImageTransparency > 0 -- nothing of it shows anymore
				end
			end
		end,
	}
end

return Backdrop
