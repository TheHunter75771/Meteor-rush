--!strict
--[[
	VillagerItems: the painted models of things villagers hold and work at.

	They are made in Meshy and uploaded with upload-meshes.cmd from meshes/items,
	named as below. Until one is uploaded, the plain version stands in.

	Longest  the model's longest side, in studs
	Turn     turns the model so its front faces -Z (or, for things in the hand, so
	         it points along -Z with the grip at the origin)
	Middle   where the middle of the model is, from the spot it stands on or the
	         hand that holds it
]]

export type Item = { Longest: number, Turn: CFrame, Middle: Vector3 }

local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- Things in the hand: the model stands upright with its handle down, so tip it over.
local POINT_AWAY = turn(-90, 0, 0)

local items: { [string]: Item } = {
	-- Standing in the village.
	Anvil = { Longest = 3.6, Turn = turn(0, 0, 0), Middle = Vector3.new(0, 1.5, 0) },
	Forge = { Longest = 6, Turn = turn(0, 0, 0), Middle = Vector3.new(0, 2.4, 0) },
	Grindstone = { Longest = 4.4, Turn = turn(0, 0, 0), Middle = Vector3.new(0, 2.1, 0) },
	Workbench = { Longest = 6.6, Turn = turn(0, 0, 0), Middle = Vector3.new(0, 2, 0) },
	HideFrame = { Longest = 5.4, Turn = turn(0, 0, 0), Middle = Vector3.new(0, 2.7, 0) },
	WoolBasket = { Longest = 2.6, Turn = turn(0, 0, 0), Middle = Vector3.new(0, 1, 0) },

	-- In the hand.
	Hammer = { Longest = 2.1, Turn = POINT_AWAY, Middle = Vector3.new(0, 0, -0.6) },
	Broom = { Longest = 5, Turn = POINT_AWAY, Middle = Vector3.new(0, 0, -1.8) },
	Hoe = { Longest = 4.2, Turn = POINT_AWAY, Middle = Vector3.new(0, 0, -1.5) },
	Mug = { Longest = 0.75, Turn = turn(0, 0, 0), Middle = Vector3.new(0, 0, -0.3) },
	ShoppingBasket = { Longest = 1.5, Turn = turn(0, 0, 0), Middle = Vector3.new(0, -0.55, 0) },
}

local VillagerItems = { Items = items }

-- Sizes a fresh copy of a model and says where it goes, from its spot or the hand.
function VillagerItems.fit(name: string, part: MeshPart): CFrame
	local item = items[name]
	local size = part.Size
	part.Size = size * (item.Longest / math.max(size.X, size.Y, size.Z))
	return CFrame.new(item.Middle) * item.Turn
end

return VillagerItems
