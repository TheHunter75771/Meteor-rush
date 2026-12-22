--!strict
--[[
	BareGround: wears the grass away under floors, pads and roofs in the wilds.

	Roblox draws blades of grass about a stud high on every bit of Grass terrain,
	also where a low floor or a button lies on it. So once the buildings stand,
	the grass under them is swapped for bare earth. (The small plants each device
	adds are kept out by GroundCoverController.)
]]

local Workspace = game:GetService("Workspace")

local EarthShape = require(script.Parent.EarthShape)

local BareGround = {}

local terrain = Workspace.Terrain
local CELL = 4 -- studs; terrain is made of blocks this wide
local BLADES = 1.3 -- studs: grass sticks through anything lower than this
local MARGIN = 2 -- studs of bare earth around a floor

-- How wide a part is on the ground: the smaller of its two level sides.
local function widthOf(part: BasePart): number
	local size, at = part.Size, part.CFrame
	local sides = {
		size.X * math.sqrt(math.max(0, 1 - at.RightVector.Y ^ 2)),
		size.Y * math.sqrt(math.max(0, 1 - at.UpVector.Y ^ 2)),
		size.Z * math.sqrt(math.max(0, 1 - at.LookVector.Y ^ 2)),
	}
	table.sort(sides)
	return sides[2]
end

-- Half of the level box around a turned part.
local function halfExtents(part: BasePart): Vector3
	local size, at = part.Size / 2, part.CFrame
	local right, up, look = at.RightVector * size.X, at.UpVector * size.Y, at.LookVector * size.Z
	return Vector3.new(
		math.abs(right.X) + math.abs(up.X) + math.abs(look.X),
		math.abs(right.Y) + math.abs(up.Y) + math.abs(look.Y),
		math.abs(right.Z) + math.abs(up.Z) + math.abs(look.Z)
	)
end

local function bare(x: number, z: number)
	local y = math.floor(EarthShape.heightAt(x, z) / CELL) * CELL
	local corner = Vector3.new(math.floor(x / CELL) * CELL, y - CELL, math.floor(z / CELL) * CELL)
	local region = Region3.new(corner, corner + Vector3.new(CELL, CELL * 3, CELL))
	terrain:ReplaceMaterial(region, CELL, Enum.Material.Grass, Enum.Material.Ground)
end

-- Calls `visit` with the middle of every terrain cell of grass in a level box.
local function eachGrassCell(middle: Vector3, half: Vector3, visit: (x: number, z: number) -> ())
	for cx = math.floor((middle.X - half.X) / CELL), math.floor((middle.X + half.X) / CELL) do
		for cz = math.floor((middle.Z - half.Z) / CELL), math.floor((middle.Z + half.Z) / CELL) do
			local x, z = (cx + 0.5) * CELL, (cz + 0.5) * CELL
			if EarthShape.groundCodeAt(x, z) == EarthShape.Ground.Grass then
				visit(x, z)
			end
		end
	end
end

local function clearUnder(part: BasePart)
	local width = widthOf(part)
	if not part.CanQuery or width < 1.5 then
		return
	end
	local middle, half = part.CFrame.Position, halfExtents(part)
	local ground = EarthShape.heightAt(middle.X, middle.Z)
	local bottom, top = middle.Y - half.Y - ground, middle.Y + half.Y - ground
	local floor = top > -1.5 and top < BLADES and bottom < 1
	local roof = width >= 6 and bottom >= 2 and bottom < 16
	if not (floor or roof) then
		return
	end
	local reach = part.Size / 2 + Vector3.one * MARGIN
	eachGrassCell(middle, half + Vector3.one * MARGIN, function(x, z)
		local inside = part.CFrame:PointToObjectSpace(Vector3.new(x, middle.Y, z))
		if math.abs(inside.X) <= reach.X and math.abs(inside.Y) <= reach.Y and math.abs(inside.Z) <= reach.Z then
			bare(x, z)
		end
	end)
end

-- Clears the grass under everything built in these places.
function BareGround.under(places: { Instance })
	for _, place in places do
		for _, thing in place:GetDescendants() do
			if thing:IsA("BasePart") then
				clearUnder(thing)
			end
		end
	end
end

-- Clears a round spot, for things that only stand there some of the time.
function BareGround.spot(x: number, z: number, radius: number)
	eachGrassCell(Vector3.new(x, 0, z), Vector3.one * radius, function(cx, cz)
		if (cx - x) ^ 2 + (cz - z) ^ 2 <= radius * radius then
			bare(cx, cz)
		end
	end)
end

return BareGround
