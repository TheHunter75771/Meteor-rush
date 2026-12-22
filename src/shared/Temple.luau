--!strict
--[[
	Temple: helpers for the refinery each player has on the planet, from Config.Temple.

	The server uses them to charge and pay, and the client to show the same numbers.
	They work like Shared/Upgrades and Shared/Building do for the refinery on Earth,
	but with levels and pieces of their own.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Book = require(ReplicatedStorage.Shared.Book)
local Community = require(ReplicatedStorage.Shared.Community)
local Config = require(ReplicatedStorage.Shared.Config)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)

local Temple = {}

local settings = Config.Temple

export type Levels = { [string]: number }
export type Pieces = { [string]: boolean }

-- Where things stand on a lot, in studs from its middle. +Z is the front, and the
-- belt runs from left to right (-X to +X).
Temple.Size = Vector3.new(88, 1.6, 46)
Temple.BeltFrom = -36
Temple.BeltTo = 34
Temple.BeltHeight = 2.2 -- its surface, above the floor
Temple.MachineX = { Basin = -38, Rollers = -20, Ring = 0, Bell = 18 } :: { [string]: number }
Temple.BoardZ = 10 -- the machines' displays
Temple.ButtonReach = 5
Temple.PieceSpots = { Vector2.new(-12.5, 18), Vector2.new(12.5, 18), Vector2.new(27, 18) }
Temple.DropSpot = Vector3.new(-30, 0, 17)
Temple.VaultX = 37

-- The level a player has, clamped to a valid range (1 if missing).
function Temple.levelOf(levels: Levels, id: string): number
	local level = levels[id]
	if typeof(level) ~= "number" or level ~= level then
		return 1
	end
	return math.clamp(math.floor(level), 1, #settings.Machines[id].Levels)
end

function Temple.value(levels: Levels, id: string): number
	return settings.Machines[id].Levels[Temple.levelOf(levels, id)].Value
end

-- Machines are built in belt order. One that already has levels stays usable.
function Temple.isUnlocked(levels: Levels, id: string): boolean
	local machine = settings.Machines[id]
	if machine == nil then
		return false
	end
	return machine.After == nil or Temple.levelOf(levels, id) > 1 or Temple.levelOf(levels, machine.After) > 1
end

-- What a level gives, in words. `times` is for buffs that raise it.
function Temple.describe(id: string, level: number, times: number?): string
	local machine = settings.Machines[id]
	local value = math.round(machine.Levels[level].Value * (times or 1) * 100) / 100
	return string.format(machine.Format or "%g", value)
end

function Temple.piece(id: string): Config.BuildingPiece?
	for _, piece in settings.Pieces do
		if piece.Id == id then
			return piece
		end
	end
	return nil
end

-- The extra Coins all pieces give, in percent.
function Temple.bonus(built: Pieces): number
	local count = 0
	for _, piece in settings.Pieces do
		if built[piece.Id] == true then
			count += 1
		end
	end
	return count * settings.BonusPerPiece
end

-- The pieces that can be bought now: the first few that aren't built and whose
-- needs are met.
function Temple.available(built: Pieces): { Config.BuildingPiece }
	local list: { Config.BuildingPiece } = {}
	for _, piece in settings.Pieces do
		local ready = built[piece.Id] ~= true
		for _, need in piece.Needs or {} do
			ready = ready and built[need] == true
		end
		if ready and #list < settings.ButtonsShown then
			table.insert(list, piece)
		end
	end
	return list
end

-- Coins for one ore, with every lasting bonus the player has. `extraPercent` is for
-- the worn skin. The planet ore's own worth comes on top.
function Temple.coinsPerOre(
	levels: Levels,
	built: Pieces,
	done: Quests.Done,
	rebirths: number,
	pages: { [string]: boolean },
	extraPercent: number
): number
	local bonus = Temple.bonus(built) + Quests.boost(done) + Book.bonus(pages) + extraPercent
	return settings.CoinsPerOre
		* Temple.value(levels, "Ring")
		* (1 + Temple.value(levels, "Bell") / 100)
		* (1 + bonus / 100)
		* Rebirths.coins(rebirths)
		* Community.multiplier()
end

return Temple
