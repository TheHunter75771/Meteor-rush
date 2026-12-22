--!strict
--[[
	WorldParts: small helpers every world builder uses (make a part, a light,
	a sign, or find the ground).
]]

local Workspace = game:GetService("Workspace")

local WorldParts = {}

local GROUND_TOP = 0 -- Y position of the hub floor
WorldParts.GROUND_TOP = GROUND_TOP
local terrain = Workspace.Terrain

function WorldParts.part(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	CanCollide: boolean?,
	Transparency: number?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Anchored = true
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Shape = props.Shape or Enum.PartType.Block
	p.CanCollide = if props.CanCollide == nil then true else props.CanCollide
	p.CanTouch = false -- nothing in the game listens for touches, so the engine needn't look for them
	p.Transparency = props.Transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

export type DetailOptions = {
	Shape: Enum.PartType?,
	Solid: boolean?, -- can players bump into it? (default: no)
	Transparency: number?,
	Shadow: boolean?, -- casts a shadow (default: only solid parts do)
}

-- Shorthand for WorldParts.part, for builders with lots of small parts. Decoration is non-solid and casts no shadow
-- unless asked, which keeps detailed builds cheap on phones.
function WorldParts.detail(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	options: DetailOptions?
): Part
	local o: DetailOptions = options or {}
	local solid = o.Solid == true
	local p = WorldParts.part({
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material,
		Shape = o.Shape,
		CanCollide = solid,
		Transparency = o.Transparency,
		Parent = parent,
	})
	p.CastShadow = if o.Shadow == nil then solid else o.Shadow
	p.CanTouch = false
	return p
end

function WorldParts.light(parent: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = parent
end

-- A sign that floats above a part. It is sized in studs (not pixels), so it
-- looks like a real sign: big up close, small far away, and hidden past
-- maxDistance so labels from across the map don't clutter the screen.
function WorldParts.worldLabel(props: {
	Adornee: BasePart,
	Name: string,
	Title: string,
	Subtitle: string?,
	OffsetY: number,
	Width: number,
	Height: number,
	MaxDistance: number,
	Accent: Color3,
}): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = props.Name
	gui.Size = UDim2.fromScale(props.Width, props.Height)
	gui.StudsOffset = Vector3.new(0, props.OffsetY, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = props.MaxDistance
	gui.Adornee = props.Adornee
	gui.Parent = props.Adornee

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Color3.fromRGB(20, 18, 32)
	panel.BackgroundTransparency = 0.2
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Color = props.Accent
	stroke.Thickness = 2
	stroke.Parent = panel

	local hasSubtitle = props.Subtitle ~= nil
	local title = Instance.new("TextLabel")
	title.Name = "Label"
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.fromScale(0.5, if hasSubtitle then 0.08 else 0.15)
	title.Size = UDim2.fromScale(0.9, if hasSubtitle then 0.5 else 0.7)
	title.Text = props.Title
	title.TextScaled = true
	title.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	title.TextColor3 = props.Accent
	title.Parent = panel
	if hasSubtitle then
		local sub = Instance.new("TextLabel")
		sub.Name = "Subtitle"
		sub.BackgroundTransparency = 1
		sub.AnchorPoint = Vector2.new(0.5, 0)
		sub.Position = UDim2.fromScale(0.5, 0.58)
		sub.Size = UDim2.fromScale(0.9, 0.32)
		sub.Text = props.Subtitle :: string
		sub.TextScaled = true
		sub.Font = Enum.Font.GothamBold
		sub.TextColor3 = Color3.fromRGB(225, 225, 240)
		sub.Parent = panel
	end
	return gui
end

-- A screen printed on a face of a part (like a monitor or a painted sign).
function WorldParts.surfaceScreen(host: BasePart, name: string, face: Enum.NormalId): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 150
	gui.Parent = host
	return gui
end

function WorldParts.screenText(
	parent: Instance,
	name: string,
	text: string,
	position: UDim2,
	size: UDim2,
	color: Color3,
	font: Enum.Font
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.Text = text
	label.TextScaled = true
	label.Font = font
	label.TextColor3 = color
	label.Parent = parent
	return label
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { terrain }

-- The ground point and surface normal at (x, z).
function WorldParts.groundAt(x: number, z: number): (Vector3, Vector3)
	local result = Workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -600, 0), groundParams)
	if result then
		return result.Position, result.Normal
	end
	return Vector3.new(x, GROUND_TOP, z), Vector3.yAxis
end

-- The height of the water at (x, z), or `fallback` if there is none.
function WorldParts.waterAt(x: number, z: number, fallback: number): number
	local result = Workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -600, 0), groundParams)
	return if result and result.Material == Enum.Material.Water then result.Position.Y else fallback
end

local bedParams = RaycastParams.new()
bedParams.FilterType = Enum.RaycastFilterType.Include
bedParams.FilterDescendantsInstances = { terrain }
bedParams.IgnoreWater = true

-- The ground at (x, z), looking straight through any water.
function WorldParts.bedAt(x: number, z: number): Vector3
	local result = Workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -600, 0), bedParams)
	return if result then result.Position else Vector3.new(x, GROUND_TOP, z)
end

function WorldParts.polar(angle: number, distance: number): Vector3
	return Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
end

return WorldParts
