--!strict
--[[
	StationService: "you have to be standing at the shop to buy".

	A station is a place in the world where something is sold, such as a shop
	counter in the village or a machine in a refinery. Each one is registered
	with a part. Before the server sells anything, it checks the player really
	is near a part of that station, so an exploiter can't buy from across the map.

	The same station id can have many parts (every plot has its own machines).
	`canUse` limits a part to certain players, such as the plot's owner.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

type Station = {
	part: BasePart,
	canUse: ((player: Player) -> boolean)?,
}

local StationService = {}

local stations: { [string]: { Station } } = {}

function StationService.register(stationId: string, part: BasePart, canUse: ((player: Player) -> boolean)?)
	local list = stations[stationId]
	if list == nil then
		list = {}
		stations[stationId] = list
	end
	table.insert(list, { part = part, canUse = canUse })
end

-- How far a point is from the nearest edge of a part's box (0 = inside it).
local function distanceToPart(part: BasePart, point: Vector3): number
	local offset = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	local x = math.max(0, math.abs(offset.X) - half.X)
	local y = math.max(0, math.abs(offset.Y) - half.Y)
	local z = math.max(0, math.abs(offset.Z) - half.Z)
	return Vector3.new(x, y, z).Magnitude
end

-- True if the player is standing at any part of this station they can use.
function StationService.isNear(player: Player, stationId: string): boolean
	local list = stations[stationId]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if list == nil or root == nil or not root:IsA("BasePart") then
		return false
	end
	for _, station in list do
		-- Skip parts that were removed (a machine that has been rebuilt).
		if
			station.part:IsDescendantOf(workspace)
			and distanceToPart(station.part, root.Position) <= Config.Stations.Range
			and (station.canUse == nil or station.canUse(player))
		then
			return true
		end
	end
	return false
end

return StationService
