--!strict
--[[
	SaveSlots: moves a player's save slots around inside their one save.

	The slot being played sits at the top of the save, where every service reads
	it (data.Coins and so on). The other slots wait in data.Slots, and erased ones
	in data.Erased. So everything is saved together, and a save from before slots
	existed is already a correct slot 1.

	Some things belong to the player and not to a slot, such as purchases. Those
	are the names in SHARED (see DataService), and nothing here moves them.

	Nothing here may ever wait, or a save could catch it halfway.
]]

local SaveSlots = {}

type Save = { [string]: any }

-- What the main menu shows about a slot.
export type SlotInfo = {
	Slot: number,
	Used: boolean,
	Coins: number,
	Rebirths: number,
	Pickaxe: string,
	Backpack: number, -- level
	Warehouse: number, -- pieces built
	Rocket: number, -- pieces built
	Meteors: number, -- broken so far
	PlayedAt: number, -- os.time(), 0 = unknown
	CanRestore: boolean, -- empty, but what was erased here can come back
}

local shared: { [string]: any } = {}

-- `names` has a key for everything that belongs to the player.
function SaveSlots.setup(names: { [string]: any })
	shared = names
end

-- Takes one slot out of the top of the save.
local function lift(data: Save): Save
	local slot: Save = {}
	for key, value in data do
		if shared[key] == nil then
			slot[key] = value
		end
	end
	for key in slot do
		data[key] = nil
	end
	return slot
end

-- Puts one there. Only into a save that was just lifted empty.
local function place(data: Save, slot: Save?)
	if slot then
		for key, value in slot do
			if shared[key] == nil then
				data[key] = value
			end
		end
	end
end

local function isUsed(slot: Save?): boolean
	return slot ~= nil and typeof(slot.PlayedAt) == "number" and slot.PlayedAt > 0
end

-- A deep copy, so changing one never changes the other.
function SaveSlots.copy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local new = {}
	for key, inner in value do
		new[key] = SaveSlots.copy(inner)
	end
	return new
end

-- Keeps a copy of the slot being played, for undoing a free Studio rebirth.
function SaveSlots.backUp(data: Save)
	local copy: Save = {}
	for key, value in data do
		if shared[key] == nil then
			copy[key] = SaveSlots.copy(value)
		end
	end
	data.BeforeTest = copy
end

local function undoTest(slot: Save)
	local before = slot.BeforeTest
	if typeof(before) == "table" then
		lift(slot)
		place(slot, before)
	end
end

-- Call when a save has loaded, before missing fields are filled in.
function SaveSlots.prepare(data: Save, now: number)
	undoTest(data)
	if data.Slot == nil then
		-- From before there were slots: this is slot 1, and it is in use.
		data.Slot = 1
		data.PlayedAt = now
	end
	for _, slot in data.Slots or {} do
		undoTest(slot)
	end
end

-- Makes `slot` the one being played. Fill in missing fields afterwards.
function SaveSlots.open(data: Save, slot: number)
	if data.Slot == slot then
		return
	end
	local old = lift(data)
	if isUsed(old) then
		data.Slots[tostring(data.Slot)] = old
	end
	place(data, data.Slots[tostring(slot)])
	data.Slots[tostring(slot)] = nil
	data.Slot = slot
end

local function find(data: Save, slot: number): Save?
	return if data.Slot == slot then data else data.Slots[tostring(slot)]
end

-- Empties a slot, but keeps what was in it so it can come back. It is only gone
-- for good once a newer game in the same slot is erased too. Fill in missing
-- fields afterwards.
function SaveSlots.erase(data: Save, slot: number): boolean
	if not isUsed(find(data, slot)) then
		return false
	end
	local key = tostring(slot)
	if data.Slot == slot then
		data.Erased[key] = lift(data)
	else
		data.Erased[key] = data.Slots[key]
		data.Slots[key] = nil
	end
	return true
end

-- Brings back what was erased from a slot, if nothing new was started there.
function SaveSlots.restore(data: Save, slot: number): boolean
	local key = tostring(slot)
	local erased = data.Erased[key]
	if erased == nil or isUsed(find(data, slot)) then
		return false
	end
	if data.Slot == slot then
		lift(data)
		place(data, erased)
	else
		data.Slots[key] = erased
	end
	data.Erased[key] = nil
	return true
end

local function countOf(owned: unknown): number
	local n = 0
	if typeof(owned) == "table" then
		for _ in owned :: { [unknown]: unknown } do
			n += 1
		end
	end
	return n
end

function SaveSlots.list(data: Save, count: number): { SlotInfo }
	local infos: { SlotInfo } = {}
	for i = 1, count do
		local slot: Save = find(data, i) or {}
		local used = isUsed(slot)
		local upgrades: Save, stats: Save = slot.Upgrades or {}, slot.Stats or {}
		infos[i] = {
			Slot = i,
			Used = used,
			Coins = if used then slot.Coins or 0 else 0,
			Rebirths = if used then slot.Rebirths or 0 else 0,
			Pickaxe = if used then slot.EquippedPickaxe or "" else "",
			Backpack = if used then upgrades.Backpack or 1 else 1,
			Warehouse = if used then countOf(slot.Building) else 0,
			Rocket = if used then countOf(slot.Rocket) else 0,
			Meteors = if used then stats.MeteorsBroken or 0 else 0,
			PlayedAt = if used then slot.PlayedAt else 0,
			CanRestore = not used and data.Erased[tostring(i)] ~= nil,
		}
	end
	return infos
end

-- The player's best score for a stat over all their slots. The leaderboards rank
-- players, so starting a new slot must not lower anyone's place.
function SaveSlots.best(data: Save, stat: string): number
	local best = 0
	local function look(slot: Save)
		local value = slot.Stats and slot.Stats[stat]
		if typeof(value) == "number" then
			best = math.max(best, math.floor(value))
		end
	end
	look(data)
	for _, slot in data.Slots or {} do
		look(slot)
	end
	return best
end

return SaveSlots
