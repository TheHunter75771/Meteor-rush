--!strict
--[[
	Building: helpers for the warehouse pieces in Config.Building.

	`owned` is the saved list of what a player has bought: piece id -> true.
	Ids that aren't in Config are ignored, never deleted, so taking a piece out
	of Config for a while can't cost anyone their purchase.
]]

local Config = require(script.Parent.Config)

local Building = {}

export type Owned = { [string]: boolean }

function Building.get(id: string): Config.BuildingPiece?
	for _, piece in Config.Building.Pieces do
		if piece.Id == id then
			return piece
		end
	end
	return nil
end

-- How many pieces the player has built.
function Building.count(owned: Owned): number
	local n = 0
	for _, piece in Config.Building.Pieces do
		if owned[piece.Id] == true then
			n += 1
		end
	end
	return n
end

-- The extra Coins all built pieces give, in percent.
function Building.bonus(owned: Owned): number
	return Building.count(owned) * Config.Building.BonusPerPiece
end

-- The pieces that can be bought now: the first few that aren't built and
-- whose needs are met.
function Building.available(owned: Owned): { Config.BuildingPiece }
	local list: { Config.BuildingPiece } = {}
	for _, piece in Config.Building.Pieces do
		if owned[piece.Id] == true then
			continue
		end
		local ready = true
		for _, need in piece.Needs or {} do
			if owned[need] ~= true then
				ready = false
			end
		end
		if ready then
			table.insert(list, piece)
			if #list >= Config.Building.ButtonsShown then
				break
			end
		end
	end
	return list
end

return Building
