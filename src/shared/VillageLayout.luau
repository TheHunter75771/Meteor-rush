--!strict
--[[
	VillageLayout: where everything in the village goes, in studs from the middle.

	The server builds from this and the client walks villagers along the same
	roads, so the two always match.

	From the middle outward: the square, six wide lots facing it, a ring road,
	twelve more lots around that, and the village edge. Six streets run from the
	square to the edge (every 60 degrees) and six lanes run out from the ring
	road between them.
]]

local Config = require(script.Parent.Config)

local VillageLayout = {
	SquareRadius = 52,
	InnerLotRadius = 92, -- middle of the lots around the square
	RingRadius = 126, -- middle of the ring road
	OuterLotRadius = 160, -- middle of the outer lots
	Edge = Config.Map.VillageRadius, -- where the roads meet the trails

	StreetWidth = 14,
	RingWidth = 11,
	LaneWidth = 10,

	-- How high each surface sits above the grass.
	RoadTop = 0.4,
	SquareTop = 0.5,

	-- Lots around the square: 30, 90, 150, 210, 270 and 330 degrees.
	InnerLots = { "PickaxeShop", "Leaderboards", "BackpackShop", "UpgradeShop", "Market", "PassShop" },
	-- Lots outside the ring road: 15, 45, 75 ... 345 degrees.
	OuterLots = {
		"CottageBlue",
		"Windmill",
		"Inn",
		"Pond",
		"CottageGreen",
		"Farm",
		"CottageRed",
		"Orchard",
		"CottageStone",
		"Bakery",
		"CottageGold",
		"Campfire",
	},
}

function VillageLayout.innerAngle(index: number): number
	return 30 + (index - 1) * 60
end

function VillageLayout.outerAngle(index: number): number
	return 15 + (index - 1) * 30
end

-- Roads as a grid that villagers walk on: three rings (1 = around the square,
-- 2 = the ring road, 3 = the village edge) crossed by twelve spokes.
export type Node = { ring: number, spoke: number }

local WALK_RADII = { VillageLayout.SquareRadius - 9, VillageLayout.RingRadius, VillageLayout.Edge - 14 }

function VillageLayout.walkRadius(ring: number): number
	return WALK_RADII[ring]
end

-- Every crossing you can walk straight to from this one.
function VillageLayout.neighbors(node: Node): { Node }
	local ring, spoke = node.ring, node.spoke
	if ring == 3 then
		return { { ring = 2, spoke = spoke } }
	end
	local list = { { ring = ring, spoke = (spoke + 1) % 12 }, { ring = ring, spoke = (spoke - 1) % 12 } }
	if spoke % 2 == 0 then -- a street, which joins the square to the ring road
		table.insert(list, { ring = 3 - ring, spoke = spoke })
	end
	if ring == 2 then
		table.insert(list, { ring = 3, spoke = spoke })
	end
	return list
end

return VillageLayout
