--!strict
--[[
	StepStones: how high the small loose stones are under a foot.

	Small stones are not solid and rays pass through them, so that clicks, meteors
	and animals don't notice them. Feet should, so everything tagged "StepStone"
	(see World.NatureKit on the server) is sorted into squares of ground here, and
	a foot only looks at the few stones in its own square. A stone counts as a
	rounded lump that fills its box, so this needs no rays at all.

	Stones that are solid are left out, because the ray for the ground finds those.
]]

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local StepStones = {}

local TAG = "StepStone"
local CELL = 4 -- studs, the side of a square
local FOOT = 1.5 -- a stone is also listed in the squares this close to it, for the feet that stick out
local ROW = 65536 -- more squares than the map has from side to side

type Stones = { [BasePart]: boolean }

local cells: { [number]: Stones } = {}
local cellsOf: { [BasePart]: { number } } = {}

local function add(stone: Instance)
	-- The originals that are copied from ReplicatedStorage have the tag as well.
	if not stone:IsA("BasePart") or cellsOf[stone] or not stone:IsDescendantOf(Workspace) then
		return
	end
	local at, reach = stone.Position, stone.Size.Magnitude / 2 + FOOT
	local keys: { number } = {}
	for x = math.floor((at.X - reach) / CELL), math.floor((at.X + reach) / CELL) do
		for z = math.floor((at.Z - reach) / CELL), math.floor((at.Z + reach) / CELL) do
			local key = x * ROW + z
			local cell = cells[key]
			if cell == nil then
				cell = {}
				cells[key] = cell
			end
			cell[stone] = true
			table.insert(keys, key)
		end
	end
	cellsOf[stone] = keys
end

local function remove(stone: Instance)
	local part = stone :: BasePart
	local keys = cellsOf[part]
	if keys == nil then
		return
	end
	cellsOf[part] = nil
	for _, key in keys do
		local cell = cells[key]
		cell[part] = nil
		if next(cell) == nil then
			cells[key] = nil
		end
	end
end

-- How far a sole has to go up so that no stone sticks through it. `sole` is the middle
-- of the sole, turned like the foot and lying on the ground, `half` is half its width
-- and length. Stones with their top above `highest` are too tall to step on.
function StepStones.lift(sole: CFrame, half: Vector2, highest: number): number
	local at, up = sole.Position, sole.UpVector
	local cell = cells[math.floor(at.X / CELL) * ROW + math.floor(at.Z / CELL)]
	local lift, reach = 0, half.Magnitude
	if cell == nil or up.Y < 0.1 then
		return lift
	end
	for stone in cell do
		-- A healing crater shrinks its stones, so sizes are read each time.
		local middle, size = stone.Position, stone.Size / 2
		local far = size.Magnitude + reach
		local x, z = middle.X - at.X, middle.Z - at.Z
		if x * x + z * z > far * far or stone.CanCollide then
			continue
		end
		local place = stone.CFrame
		-- The top of the lump.
		local straight = place:VectorToObjectSpace(Vector3.yAxis)
		local rise = straight * size
		local tall = rise.Magnitude
		if middle.Y + tall > highest or middle.Y + tall < at.Y - reach then
			continue
		end
		local top = sole:PointToObjectSpace(place:PointToWorldSpace(rise * size / tall))
		local center = sole:PointToObjectSpace(middle)
		local way = straight / size
		local a = way:Dot(way)
		-- The spots of the sole closest to its top and to its middle: a long stone that
		-- leans can touch the sole at either one first.
		for _, spot in { top, center } do
			local under = sole
				* Vector3.new(math.clamp(spot.X, -half.X, half.X), 0, math.clamp(spot.Z, -half.Y, half.Y))
			-- How high the lump is there: straight up through a ball, in the lump's own measure.
			local from = place:PointToObjectSpace(Vector3.new(under.X, middle.Y, under.Z)) / size
			local b, c = from:Dot(way), from:Dot(from) - 1
			local inside = b * b - a * c
			if inside > 0 then
				lift = math.max(lift, middle.Y + (math.sqrt(inside) - b) / a - under.Y)
			end
		end
	end
	return lift
end

function StepStones.init()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	for _, stone in CollectionService:GetTagged(TAG) do
		add(stone)
	end
end

return StepStones
