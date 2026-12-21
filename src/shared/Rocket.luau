--!strict
--[[
	Rocket: helpers for the rocket pieces in Config.Rocket.

	`owned` is the list of pieces a player has bought: piece id -> true.

	RocketBuilder on the server makes one group of parts for every thing that can
	stand on the launch site. `groups` says which of them a player sees. Pieces
	can be bought in any order, so a part of the rocket that has nothing to stand
	on yet waits on a stand next to the pad.
]]

local Config = require(script.Parent.Config)

local Rocket = {}

export type Owned = { [string]: boolean }

-- Every group, from the ground up. New ones come down in this order.
Rocket.Groups = {
	"Ruin", -- the old pad, before the new one
	"Foundation",
	"Plans", -- the control room
	"Tower",
	"Fuel",
	"EngineYard", -- engines waiting on their stand
	"EnginePad", -- engines on the launch pad
	"HullYard",
	"HullPad",
	"CapsuleYard",
	"CapsulePad",
	"StarChart",
	"PadLine", -- the fuel pipe over the pad
	"Wiring",
	"Umbilicals", -- the hoses from the tower to the rocket
}

-- The groups that fly, from the ground up.
Rocket.Flying = { "EnginePad", "HullPad", "CapsulePad" }

function Rocket.get(id: string): Config.RocketPiece?
	for _, piece in Config.Rocket.Pieces do
		if piece.Id == id then
			return piece
		end
	end
	return nil
end

function Rocket.count(owned: Owned): number
	local n = 0
	for _, piece in Config.Rocket.Pieces do
		if owned[piece.Id] == true then
			n += 1
		end
	end
	return n
end

function Rocket.isComplete(owned: Owned): boolean
	return Rocket.count(owned) == #Config.Rocket.Pieces
end

-- The groups someone who owns these pieces sees: group name -> true.
function Rocket.groups(owned: Owned): { [string]: boolean }
	local foundation = owned.Foundation == true
	local engine, frame, capsule = owned.Engine == true, owned.Frame == true, owned.StarChart == true
	local engineUp = engine and foundation
	local hullUp = frame and engineUp
	local shown: { [string]: boolean } = {}
	local function show(name: string, visible: boolean)
		if visible then
			shown[name] = true
		end
	end
	show("Ruin", not foundation)
	show("Foundation", foundation)
	show("Plans", owned.Plans == true)
	show("Tower", frame)
	show("Fuel", engine)
	show("EngineYard", engine and not engineUp)
	show("EnginePad", engineUp)
	show("HullYard", frame and not hullUp)
	show("HullPad", hullUp)
	show("CapsuleYard", capsule and not hullUp)
	show("CapsulePad", capsule and hullUp)
	show("StarChart", capsule)
	show("PadLine", engineUp)
	show("Wiring", owned.Wiring == true)
	show("Umbilicals", owned.Wiring == true and hullUp)
	return shown
end

-- A list of ids as text for an attribute, and back.
function Rocket.pack(ids: Owned): string
	local list: { string } = {}
	for _, piece in Config.Rocket.Pieces do
		if ids[piece.Id] == true then
			table.insert(list, piece.Id)
		end
	end
	return table.concat(list, ",")
end

function Rocket.unpack(text: unknown): Owned
	local ids: Owned = {}
	if typeof(text) == "string" then
		for id in text:gmatch("%w+") do
			ids[id] = true
		end
	end
	return ids
end

return Rocket
