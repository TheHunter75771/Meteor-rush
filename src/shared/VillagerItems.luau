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
	Anvil = { Longest = 2.9, Turn = CFrame.identity, Middle = Vector3.new(0, 1.45, 0) },
	Forge = { Longest = 6.4, Turn = CFrame.identity, Middle = Vector3.new(0, 3.2, 0) },
	Grindstone = { Longest = 4.2, Turn = CFrame.identity, Middle = Vector3.new(0, 1.78, 0) },
	Workbench = { Longest = 5.4, Turn = CFrame.identity, Middle = Vector3.new(0, 1.75, 0) },
	HideFrame = { Longest = 5.2, Turn = CFrame.identity, Middle = Vector3.new(0, 2.6, 0) },
	WoolBasket = { Longest = 2.4, Turn = CFrame.identity, Middle = Vector3.new(0, 0.86, 0) },

	-- In the hand.
	Hammer = { Longest = 1.95, Turn = POINT_AWAY * turn(0, -90, 0), Middle = Vector3.new(0, 0, -0.62) },
	Broom = { Longest = 4.7, Turn = POINT_AWAY, Middle = Vector3.new(0, 0, -1.95) },
	Hoe = { Longest = 3.95, Turn = POINT_AWAY, Middle = Vector3.new(0, -0.37, -1.58) },
	Mug = { Longest = 0.78, Turn = turn(0, 90, 0), Middle = Vector3.new(0, 0, -0.32) },
	ShoppingBasket = { Longest = 1.5, Turn = turn(0, 90, 0), Middle = Vector3.new(0, -0.72, 0) },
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
