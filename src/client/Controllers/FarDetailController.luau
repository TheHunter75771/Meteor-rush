--!strict
--[[
	FarDetailController: stops drawing things that are too far away to notice, on
	this device only.

	The world has tens of thousands of pieces, and a flower box across the map costs
	as much to draw as one in front of you. So a small piece disappears once it
	would be only a few dots on the screen, and it stops casting a shadow a good deal
	sooner. Bigger pieces last longer, and houses, trees and hills always stay.
	The distances are in Config.FarDetail. Slow devices and low graphics use
	shorter ones (see NatureController.quality).

	The map is split into cubes. Each cube sorts its pieces by size once, so
	walking around only touches the few pieces whose turn it is.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NatureController = require(script.Parent.NatureController)

local FarDetailController = {}

local CUBE = 48 -- studs
local CORNER = CUBE * math.sqrt(3) / 2 -- from the middle of a cube to its corner
local BAND = 0.25 -- studs of size per step
local SLACK = 12 -- studs a piece must be too far before it goes, so it doesn't flicker at the edge
local JUMP = 60 -- studs: the view moved this far in one frame, so catch up quickly
local SWEEP = 0.25 -- seconds to look at every cube once
local WRITES, JUMP_WRITES = 500, 4000 -- most pieces changed per frame
local JOINING = 600 -- most new pieces sorted in per frame
local WIDE = math.tan(math.rad(35)) -- the normal lens, 70 degrees

type Pieces = { [BasePart]: boolean }
-- Shown = the first size step that is still drawn; Shaded = the same for shadows.
type Cube = {
	Middle: Vector3,
	Looks: { [number]: Pieces },
	Shadows: { [number]: Pieces },
	Shown: number,
	Shaded: number,
}
type Home = { Cube: Cube, Look: number?, Shadow: number? }

local cubes: { [Vector3]: Cube } = {}
local order: { Cube } = {}
local homes: { [BasePart]: Home } = {}
local waiting: { BasePart } = {}

local rules = Config.FarDetail

local function setLook(part: BasePart, shown: boolean)
	part.LocalTransparencyModifier = if shown then 0 else 1
end

local function setShadow(part: BasePart, shown: boolean)
	part.CastShadow = shown
end

-- Is the piece in something with this mark? "Inside" = indoors on a plot (racks, the
-- office and so on), "Skyline" = a tower you see against the sky.
local function isIn(part: BasePart, mark: string): boolean
	local above = part.Parent
	while above and above ~= Workspace do
		if above:GetAttribute(mark) == true then
			return true
		end
		above = above.Parent
	end
	return false
end

-- How big a piece looks: a long thin beam counts as less than a crate, but you can
-- still see from far away that a tower has lost its posts.
local function lookSize(part: BasePart): number
	local s = part.Size
	local long = math.max(s.X, s.Y, s.Z)
	local short = math.min(s.X, s.Y, s.Z)
	local size = math.max(math.sqrt(long * (s.X + s.Y + s.Z - long - short)), long * rules.Thin)
	if part.Material == Enum.Material.Neon then
		size *= rules.Glowing
	end
	if isIn(part, "Skyline") then
		size *= rules.Skyline
	end
	for _, child in part:GetChildren() do
		if child:IsA("SurfaceGui") then
			size = math.max(size, rules.Sign) -- the text must not outlive its board
		end
	end
	if size > rules.Inside and isIn(part, "Inside") then
		size = rules.Inside
	end
	return size
end

local function getCube(position: Vector3): Cube
	local key = (position / CUBE):Floor()
	local cube = cubes[key]
	if cube == nil then
		cube = { Middle = (key + Vector3.one / 2) * CUBE, Looks = {}, Shadows = {}, Shown = 0, Shaded = 0 }
		cubes[key] = cube
		table.insert(order, cube)
	end
	return cube
end

local function put(bands: { [number]: Pieces }, band: number, part: BasePart)
	local pieces = bands[band]
	if pieces == nil then
		pieces = {}
		bands[band] = pieces
	end
	pieces[part] = true
end

local function add(part: BasePart, map: Instance)
	if homes[part] or not part:IsDescendantOf(map) or part.Transparency >= 1 then
		return
	end
	-- The landing film hides and shows the lander itself.
	if part.Name:sub(1, 6) == "Lander" then
		return
	end
	local size = lookSize(part)
	local look = if size < rules.AlwaysDrawn then math.floor(size / BAND) else nil
	-- Rocks are heavy to draw, and lie so low that their shadow is hard to see.
	local isRock = part.Name:match("^Rock%d") or part.Name:match("^Block%d")
	local dark = if isRock then size * rules.RockShadow else size
	local shadow = if part.CastShadow and dark < rules.AlwaysShadow then math.floor(dark / BAND) else nil
	if look == nil and shadow == nil then
		return
	end
	local cube = getCube(part.Position)
	homes[part] = { Cube = cube, Look = look, Shadow = shadow }
	if look then
		put(cube.Looks, look, part)
		if look < cube.Shown then
			setLook(part, false)
		end
	end
	if shadow then
		put(cube.Shadows, shadow, part)
		if shadow < cube.Shaded then
			setShadow(part, false)
		end
	end
end

-- Leaves the piece as it was, because the same one can come back later.
local function remove(part: BasePart)
	local home = homes[part]
	if home == nil then
		return
	end
	homes[part] = nil
	if home.Look then
		home.Cube.Looks[home.Look][part] = nil
		if home.Look < home.Cube.Shown then
			setLook(part, true)
		end
	end
	if home.Shadow then
		home.Cube.Shadows[home.Shadow][part] = nil
		if home.Shadow < home.Cube.Shaded then
			setShadow(part, true)
		end
	end
end

-- Moves the line between drawn and not drawn from size step `from` to `to`.
-- Returns how many pieces changed.
local function moveLine(
	bands: { [number]: Pieces },
	from: number,
	to: number,
	set: (part: BasePart, shown: boolean) -> ()
): number
	local changed = 0
	for band = math.min(from, to), math.max(from, to) - 1 do
		local pieces = bands[band]
		if pieces then
			for part in pieces do
				set(part, to < from)
				changed += 1
			end
		end
	end
	return changed
end

-- The new line for a cube this far away, or the old one while that is close enough.
local function lineFor(old: number, distance: number, reach: number, last: number): number
	local far = distance - CORNER - rules.Near
	local most = math.clamp(math.floor(far / reach / BAND), 0, last)
	local least = math.clamp(math.floor((far - SLACK) / reach / BAND), 0, last)
	return math.clamp(old, least, most)
end

local LAST_LOOK = math.ceil(rules.AlwaysDrawn / BAND)
local LAST_SHADOW = math.ceil(rules.AlwaysShadow / BAND)

local function refresh(cube: Cube, eye: Vector3, look: number, shadow: number): number
	local distance = (cube.Middle - eye).Magnitude
	local changed = 0
	local shown = lineFor(cube.Shown, distance, look, LAST_LOOK)
	if shown ~= cube.Shown then
		changed += moveLine(cube.Looks, cube.Shown, shown, setLook)
		cube.Shown = shown
	end
	-- Nobody can tell to a few studs when a shadow goes, so measure from the middle.
	local shaded = lineFor(cube.Shaded, distance + CORNER, shadow, LAST_SHADOW)
	if shaded ~= cube.Shaded then
		changed += moveLine(cube.Shadows, cube.Shaded, shaded, setShadow)
		cube.Shaded = shaded
	end
	return changed
end

-- Studs of distance per stud of size, for looks and for shadows.
local function reaches(camera: Camera): (number, number)
	local phone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local base = if phone then rules.Phone else rules.Computer
	local quality = NatureController.quality()
	local share = rules.Slowest + (1 - rules.Slowest) * quality
	-- A narrow lens (films, the shop) brings far things closer. A wide one changes nothing.
	share *= math.max(1, WIDE / math.tan(math.rad(camera.FieldOfView / 2)))
	return base.Look * share, base.Shadow * share
end

local function watch(map: Instance)
	-- These come and go all the time and have their own rules.
	local skipped: { [Instance]: boolean } = {}
	local function isSkipped(thing: Instance): boolean
		for folder in skipped do
			if thing:IsDescendantOf(folder) then
				return true
			end
		end
		return false
	end
	local function lookAt(thing: Instance)
		if thing.Parent == map and (thing.Name == "Meteors" or thing.Name == "Beacons") then
			skipped[thing] = true
		elseif thing:IsA("BasePart") then
			table.insert(waiting, thing)
		end
	end
	map.DescendantAdded:Connect(lookAt)
	map.DescendantRemoving:Connect(function(thing)
		if thing:IsA("BasePart") then
			remove(thing)
		end
	end)
	for _, thing in map:GetDescendants() do
		lookAt(thing)
	end

	local cursor = 0
	local lastEye = Vector3.zero
	local behind = 0 -- cubes still to look at after a jump
	RunService.Heartbeat:Connect(function(dt)
		for _ = 1, math.min(JOINING, #waiting) do
			local part = table.remove(waiting) :: BasePart
			if not isSkipped(part) then
				add(part, map)
			end
		end
		local camera = Workspace.CurrentCamera
		if camera == nil or #order == 0 then
			return
		end
		local eye = camera.CFrame.Position
		if (eye - lastEye).Magnitude > JUMP then
			behind = #order
		end
		lastEye = eye
		local look, shadow = reaches(camera)
		local left = if behind > 0 then JUMP_WRITES else WRITES
		local visits = if behind > 0 then behind else math.min(#order, math.ceil(#order * dt / SWEEP))
		for _ = 1, visits do
			cursor = cursor % #order + 1
			left -= refresh(order[cursor], eye, look, shadow)
			behind = math.max(0, behind - 1)
			if left <= 0 then
				break
			end
		end
	end)
end

function FarDetailController.init()
	task.spawn(function()
		watch(Workspace:WaitForChild("Map"))
	end)
end

return FarDetailController
