--!strict
--[[
	VillageAge: makes the village's buildings look lived in. Damp creeps up the
	foot of the walls, rain leaves streaks under the windows, plaster has fallen
	off in places and shows the bricks, and moss grows on the roofs.

	It is all thin meshes from scripts/make-village-kit.py. Until those are
	uploaded nothing is placed, and the walls stay clean.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Meshes = require(script.Parent.VillageMeshes)

local AGE = Config.Village.Age

local BRICK = Color3.fromRGB(138, 98, 82)
local DAMP = Color3.fromRGB(92, 88, 66)
local STREAK = Color3.fromRGB(104, 94, 78)
local CRACK = Color3.fromRGB(74, 66, 56)
local MOSS = Color3.fromRGB(94, 112, 54)

local OVER = CFrame.new(0, 0, -0.04) -- in front of the weathered plaster
local PATCHES = { "", "B", "C" } -- shapes of the bare spots

local VillageAge = {}

local function stain(part: MeshPart?, clearness: number)
	if part then
		part.Transparency = clearness
		part.CastShadow = false
	end
end

-- Stained and faded plaster over a whole wall. `face` is the middle of the wall's
-- bottom edge, with -Z pointing away from the wall. `low` is for a ground floor.
function VillageAge.plaster(parent: Instance, face: CFrame, width: number, height: number, color: Color3, low: boolean)
	local count = math.max(1, math.round(width / AGE.PlasterWidth))
	for i = 1, count do
		local at = face * CFrame.new((i - (count + 1) / 2) * width / count, 0, 0)
		local size = Vector3.new(width / count / 20, height / 10, 1)
		local piece = if low then "PlasterLow" else "PlasterHigh"
		stain(Meshes.place(parent, piece, at, color, Enum.Material.Plaster, size), 0)
	end
end

-- Damp along the foot of a wall. `face` is the middle of the wall's bottom edge,
-- with -Z pointing away from the wall.
-- Weathered plaster comes with its own.
function VillageAge.damp(parent: Instance, face: CFrame, width: number, random: Random)
	if Meshes.has("PlasterLow") then
		return
	end
	local count = math.max(1, math.round(width / 9))
	for i = 1, count do
		local at = face * CFrame.new((i - (count + 1) / 2) * width / count, 0, 0)
		local size = Vector3.new(width / count / 8, random:NextNumber(0.8, 1.35), 1)
		stain(Meshes.place(parent, "Damp", at, DAMP, Enum.Material.Plaster, size), AGE.DampClearness)
	end
end

-- Rain streaks hanging down from `at`, as wide as the sill above them.
function VillageAge.streaks(parent: Instance, at: CFrame, width: number)
	local size = Vector3.new(width / 4, 0.85, 1)
	stain(Meshes.place(parent, "Streaks", at * OVER, STREAK, Enum.Material.Plaster, size), AGE.StreakClearness)
end

local function crack(parent: Instance, at: CFrame, size: Vector3)
	stain(Meshes.place(parent, "Cracks", at * OVER, CRACK, Enum.Material.Plaster, size), 0)
end

-- A crack running up from a top corner of some windows, where real walls give way
-- first. `at` is the middle of the window, on the wall.
function VillageAge.windowCrack(parent: Instance, at: CFrame, width: number, height: number)
	-- Taken from where the window is, so it never changes.
	local spot = at.Position
	local random = Random.new(math.floor(spot.X * 11 + spot.Y * 29 + spot.Z * 17))
	if random:NextNumber() > AGE.CrackedWindows then
		return
	end
	local side = if random:NextNumber() < 0.5 then -1 else 1
	local corner = at * CFrame.new(side * width / 2, height / 2, 0)
	-- Leaning the crack instead of mirroring it: a mirrored mesh would be inside out.
	local lean = if side < 0 then 0.9 else -0.2
	crack(parent, corner * CFrame.Angles(0, 0, lean), Vector3.one * random:NextNumber(0.45, 0.75))
end

-- A spot where the plaster fell off and the bricks show. `at` is its middle.
function VillageAge.patch(parent: Instance, at: CFrame, size: number, plaster: Color3, random: Random)
	local by = Vector3.new(size, size * random:NextNumber(0.85, 1.15), 1)
	local kind = PATCHES[random:NextInteger(1, #PATCHES)]
	local bricks = Meshes.place(parent, "BareBricks" .. kind, at, BRICK, Enum.Material.Sand, by)
	if bricks then
		bricks.CastShadow = false
	end
	local edge = plaster:Lerp(Color3.new(), 0.05)
	local rim = Meshes.place(parent, "PlasterEdge" .. kind, at, edge, Enum.Material.Plaster, by)
	if rim then
		rim.CastShadow = false
	end
	crack(parent, at * CFrame.new(2 * size, 1.3 * size, 0), by)
	crack(parent, at * CFrame.new(-1.9 * size, -1.2 * size, 0) * CFrame.Angles(0, 0, 2.6), by * 0.7)
end

-- Moss on one side of a roof. `slope` lies on the tiles at the ridge, with +X
-- running down the roof; `long` is how far down it goes and `wide` how broad.
function VillageAge.moss(parent: Instance, slope: CFrame, long: number, wide: number)
	-- Taken from where the roof is, so every roof differs but never changes.
	local spot = slope.Position
	local random = Random.new(math.floor(spot.X * 7 + spot.Y * 31 + spot.Z * 13))
	for _ = 1, math.floor(wide / AGE.MossEvery) do
		local size = random:NextNumber(0.6, 1)
		local z = random:NextNumber(-0.5, 0.5) * (wide - 6 * size)
		local x = math.max(0, long - 5.6 * size - random:NextNumber(0, long * 0.25))
		local shade = MOSS:Lerp(Color3.fromRGB(122, 122, 70), random:NextNumber(0, 0.6))
		local at = slope * CFrame.new(x, 0, z)
		local moss = Meshes.place(parent, "RoofMoss", at, shade, Enum.Material.Plaster, Vector3.new(size, 1, size))
		if moss then
			moss.CastShadow = false
		end
	end
end

return VillageAge
