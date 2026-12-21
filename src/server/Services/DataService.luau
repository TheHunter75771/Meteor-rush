--!strict
--[[
	DataService: loads and saves player data with ProfileStore.

	ProfileStore auto-saves every few minutes and saves again when the player
	leaves or the server shuts down. It also "session locks" each save, so two
	servers can never write the same player's data at once (no lost or duplicated
	progress when a player hops servers).

	Other services read and change data like this:
		local data = DataService.getData(player)
		if data then
			data.Coins += 10
			DataService.sync(player)
		end

	sync() copies the saved values onto the player as Attributes so the client
	UI can show them. The client can read Attributes but cannot change the
	server's copy, so the server stays in charge of all currency.
]]

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore)
local Book = require(ReplicatedStorage.Shared.Book)
local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Overdrive = require(ReplicatedStorage.Shared.Overdrive)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)

export type PlayerData = {
	Coins: number,
	Ore: number, -- carried in the backpack
	RefineryQueue: number, -- ore waiting in the player's refinery
	OnBelt: number, -- ore on the way to the vault that isn't paid yet
	-- Ore from the planet is worth more. It is counted as plain ore above, and what it
	-- is worth on top of that, in plain ore, is kept here. It moves along with the ore.
	Rich: { Bag: number, Queue: number, Belt: number },
	Planet: {
		Visited: boolean, -- has been there
		Mined: { [string]: number }, -- ore mined there, by ore id
	},
	OwnedPickaxes: { [string]: boolean },
	EquippedPickaxe: string,
	Charge: number, -- seconds of Overdrive carried in the backpack (see Shared/Overdrive)
	Overdrive: number, -- seconds of Overdrive the refinery has left
	Upgrades: { [string]: number }, -- upgrade id -> level (1 = starting level)
	Building: { [string]: boolean }, -- warehouse pieces bought (ids from Config.Building)
	Rocket: { [string]: boolean }, -- rocket pieces bought (ids from Config.Rocket)
	Rebirths: number, -- times the player has started over (see Shared/Rebirths)
	BeforeTest: any, -- the save as it was before a free rebirth in Studio (see startOver)
	Quests: {
		Done: { [string]: boolean }, -- quests handed in (ids from Shared/Quests)
		Active: { [string]: number }, -- quests being worked on -> how much has been counted
		Daily: { [string]: number }, -- villager id -> the day their last daily quest was handed in
		Title: string, -- shown over the player's name ("" = none)
	},
	Cosmetics: { -- ids from Shared/Cosmetics
		Shards: number, -- Star Shards, the currency for looks
		Owned: { [string]: boolean },
		Worn: { [string]: string }, -- "Skin" | "Trail" | "Paint" -> what is on ("" = nothing)
		Daily: { [string]: number }, -- villager id -> the day their daily quest last gave shards
	},
	Book: Book.Save, -- the collection book
	Offline: {
		LastSeen: number, -- when they last played (Unix time; 0 = never noted)
		Pending: number, -- Coins made while away that haven't been collected
	},
	Streak: {
		Last: number, -- the day the last daily reward was taken (0 = never)
		Count: number, -- rewards taken without a break
	},
	Codes: { [string]: number }, -- codes used -> when (Unix time)
	BoostLeft: number, -- seconds of the bought Coin boost left; runs only while playing
	Receipts: { [string]: number }, -- purchases already given (purchase id -> when), so none is given twice
	Stats: {
		OreMined: number,
		MeteorsBroken: number,
		CoinsEarned: number,
	},
}

local TEMPLATE: PlayerData = {
	Coins = Config.Player.StartingCoins,
	Ore = 0,
	RefineryQueue = 0,
	OnBelt = 0,
	Rich = { Bag = 0, Queue = 0, Belt = 0 },
	Planet = { Visited = false, Mined = {} },
	Charge = 0,
	Overdrive = 0,
	OwnedPickaxes = { [Config.StarterPickaxe] = true },
	EquippedPickaxe = Config.StarterPickaxe,
	Upgrades = {
		Backpack = 1,
		RefinerySpeed = 1,
		RefineryStorage = 1,
		Washer = 1,
		Smelter = 1,
		Polisher = 1,
		Press = 1,
		BeltMotor = 1,
		Sorter = 1,
		OverdriveEngine = 1,
		Beacons = 1,
	},
	Building = {},
	Rocket = {},
	Rebirths = 0,
	Quests = { Done = {}, Active = {}, Daily = {}, Title = "" },
	Cosmetics = { Shards = 0, Owned = {}, Worn = { Skin = "", Trail = "", Paint = "" }, Daily = {} },
	Book = { Found = {}, Broken = {}, Pages = {} },
	Offline = { LastSeen = 0, Pending = 0 },
	Streak = { Last = 0, Count = 0 },
	Codes = {},
	BoostLeft = 0,
	Receipts = {},
	Stats = {
		OreMined = 0,
		MeteorsBroken = 0,
		CoinsEarned = 0,
	},
}

-- The parts of a ProfileStore profile this game uses. (Declared here so the
-- type checker does not depend on how Wally re-exports ProfileStore's types.)
type Profile = {
	Data: PlayerData,
	LastSavedData: PlayerData,
	Save: (self: Profile) -> (),
	IsActive: (self: Profile) -> boolean,
	Reconcile: (self: Profile) -> (),
	EndSession: (self: Profile) -> (),
	AddUserId: (self: Profile, userId: number) -> (),
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> any },
}

local PlayerStore = ProfileStore.New(Config.Data.StoreName, TEMPLATE :: any)

local profiles: { [Player]: Profile } = {}
local loadedCallbacks: { (Player) -> () } = {}
local syncCallbacks: { (Player, PlayerData) -> () } = {}
local leavingCallbacks: { (Player, PlayerData) -> () } = {}

local DataService = {}

local SAVE_WAIT = 60 -- most seconds to wait for a save to go through

function DataService.getData(player: Player): PlayerData?
	local profile = profiles[player]
	if profile == nil or not profile:IsActive() then
		return nil
	end
	return profile.Data
end

-- Saves now, and waits until `isSaved` finds what it looks for in the saved copy.
-- Returns false if that didn't happen. Used for purchases: Roblox may only be told
-- that one was delivered when it can no longer be lost.
function DataService.saveNow(player: Player, isSaved: (PlayerData) -> boolean): boolean
	local profile = profiles[player]
	if profile == nil or not profile:IsActive() then
		return false
	end
	if not isSaved(profile.LastSavedData) then
		profile:Save()
	end
	local giveUp = os.clock() + SAVE_WAIT
	while not isSaved(profile.LastSavedData) do
		if os.clock() > giveUp or not profile:IsActive() then
			return isSaved(profile.LastSavedData)
		end
		task.wait(0.25)
	end
	return true
end

-- Runs `callback(player)` once each player's data has loaded.
function DataService.onLoaded(callback: (Player) -> ())
	table.insert(loadedCallbacks, callback)
	for player in profiles do
		task.spawn(callback, player)
	end
end

-- Runs `callback(player, data)` when a player leaves, just before their save is
-- closed. It must not wait for anything: the save closes right after.
function DataService.onLeaving(callback: (Player, PlayerData) -> ())
	table.insert(leavingCallbacks, callback)
end

-- Runs `callback(player, data)` every time a player's data has changed. It must
-- not call sync() itself.
function DataService.onSync(callback: (Player, PlayerData) -> ())
	table.insert(syncCallbacks, callback)
end

-- A number in the player list.
local function getLeaderstat(player: Player, name: string): IntValue
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats == nil then
		local folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
		leaderstats = folder
	end
	assert(leaderstats, "leaderstats missing")

	local stat = leaderstats:FindFirstChild(name)
	if stat == nil then
		local value = Instance.new("IntValue")
		value.Name = name
		value.Parent = leaderstats
		stat = value
	end
	return stat :: IntValue
end

local function ownedList(owns: { [string]: boolean }): string
	local ids = {}
	for id, owned in owns do
		if owned then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

-- Copies saved values onto the player so the client UI can show them.
function DataService.sync(player: Player)
	local data = DataService.getData(player)
	if data == nil then
		return
	end

	player:SetAttribute("Rebirths", data.Rebirths) -- first, because prices depend on it
	player:SetAttribute("Coins", data.Coins)
	player:SetAttribute("Ore", data.Ore)
	player:SetAttribute("Capacity", Upgrades.value(data.Upgrades, "Backpack"))
	player:SetAttribute("RefineryRate", Rebirths.refineryRate(data.Upgrades, data.Rebirths))
	player:SetAttribute("RefineryMax", Upgrades.value(data.Upgrades, "RefineryStorage"))
	for id in Config.Upgrades do
		player:SetAttribute("Upgrade" .. id, Upgrades.levelOf(data.Upgrades, id))
	end
	player:SetAttribute("RefineryQueue", data.RefineryQueue + data.OnBelt)
	player:SetAttribute("EquippedPickaxe", data.EquippedPickaxe)
	player:SetAttribute("OwnedPickaxes", ownedList(data.OwnedPickaxes))
	player:SetAttribute("Shards", data.Cosmetics.Shards)
	player:SetAttribute("OwnedCosmetics", ownedList(data.Cosmetics.Owned))
	for _, kind in Cosmetics.Kinds do
		player:SetAttribute("Worn" .. kind, data.Cosmetics.Worn[kind])
	end
	for _, callback in syncCallbacks do
		task.spawn(callback, player, data) -- an error here can't stop whatever changed the data
	end
	player:SetAttribute("DataLoaded", true)

	getLeaderstat(player, "Coins").Value = data.Coins
	getLeaderstat(player, "Rebirths").Value = data.Rebirths
end

-- Fixes data that is missing or broken (for example after a config change
-- removes a pickaxe), so the rest of the game can trust it.
local function sanitize(data: PlayerData)
	if Config.Pickaxes[data.EquippedPickaxe] == nil or not data.OwnedPickaxes[data.EquippedPickaxe] then
		data.EquippedPickaxe = Config.StarterPickaxe
	end
	data.OwnedPickaxes[Config.StarterPickaxe] = true
	for id in Config.Upgrades do
		data.Upgrades[id] = Upgrades.levelOf(data.Upgrades, id)
	end
	data.Rebirths = math.max(0, math.floor(data.Rebirths))
	data.Ore = math.clamp(data.Ore, 0, Upgrades.value(data.Upgrades, "Backpack"))
	data.Coins = math.max(0, data.Coins)
	data.Cosmetics.Shards = math.max(0, data.Cosmetics.Shards)
	for _, kind in Cosmetics.Kinds do
		local id = data.Cosmetics.Worn[kind] or ""
		local item = Cosmetics.get(id)
		if item == nil or item.Kind ~= kind or not data.Cosmetics.Owned[id] then
			data.Cosmetics.Worn[kind] = ""
		end
	end
	-- Ore that was on the belt when the last session ended goes through again.
	data.RefineryQueue = math.max(0, data.RefineryQueue) + math.max(0, data.OnBelt)
	data.OnBelt = 0
	-- No ore can be worth more than the best kind.
	local most = 0
	for _, ore in Config.Planet.Ores do
		most = math.max(most, ore.Worth - 1)
	end
	local rich = data.Rich
	rich.Bag = math.clamp(rich.Bag, 0, data.Ore * most)
	rich.Queue = math.clamp(rich.Queue + rich.Belt, 0, data.RefineryQueue * most)
	rich.Belt = 0
	data.Charge = Overdrive.add(data.Charge, 0)
	data.Overdrive = Overdrive.add(data.Overdrive, 0)
end

-- A deep copy, so changing one never changes the other.
local function copy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local new = {}
	for key, inner in value do
		new[key] = copy(inner)
	end
	return new
end

-- Puts back the save from before a free Studio rebirth.
local function undoTest(data: PlayerData)
	local before = data.BeforeTest
	if typeof(before) ~= "table" then
		return
	end
	local save = data :: any
	table.clear(save)
	for key, value in before do
		save[key] = value
	end
end

-- Everything a rebirth takes away goes back to how a new player has it. What
-- isn't named here stays: quests, titles, the rocket, the collection book, stats and anything added
-- to the save later. It never waits, so a save can't catch it halfway.
-- `isTest` keeps a copy of the old save, which comes back at the next join.
function DataService.startOver(data: PlayerData, isTest: boolean)
	if isTest and data.BeforeTest == nil then
		data.BeforeTest = copy(data)
	end
	data.Coins = TEMPLATE.Coins
	data.Ore = 0
	data.RefineryQueue = 0
	data.OnBelt = 0
	data.Rich = copy(TEMPLATE.Rich)
	data.Charge = 0
	data.Overdrive = 0
	data.OwnedPickaxes = copy(TEMPLATE.OwnedPickaxes)
	data.EquippedPickaxe = TEMPLATE.EquippedPickaxe
	data.Upgrades = copy(TEMPLATE.Upgrades)
	data.Building = {}
	data.Offline.Pending = 0 -- or Coins could be saved up for after a rebirth
	data.Rebirths += 1
end

local function onPlayerAdded(player: Player)
	local profile: Profile? = PlayerStore:StartSessionAsync(
		tostring(player.UserId),
		{
			Cancel = function()
				return player.Parent ~= Players
			end,
		} :: any
	) :: any

	if profile == nil then
		-- Roblox servers or DataStores are having trouble. Kicking is safer than
		-- letting the player play on data that will not save.
		player:Kick("Your save could not be loaded. Please rejoin in a moment.")
		return
	end

	profile:AddUserId(player.UserId) -- GDPR compliance
	undoTest(profile.Data)
	profile:Reconcile() -- fills in any fields added to TEMPLATE since the last save

	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Your save was opened on another server. Please rejoin.")
	end)

	if player.Parent ~= Players then
		-- The player left while their data was loading.
		profile:EndSession()
		return
	end

	profiles[player] = profile
	sanitize(profile.Data)
	DataService.sync(player)

	for _, callback in loadedCallbacks do
		task.spawn(callback, player)
	end
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if profile then
		for _, callback in leavingCallbacks do
			task.spawn(callback, player, profile.Data) -- an error here can't stop the save
		end
		profile:EndSession() -- saves and releases the lock
	end
	profiles[player] = nil
end

function DataService.init()
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return DataService
