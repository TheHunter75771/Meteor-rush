--!strict
--[[
	MiningService: handles the "Mine" remote.

	The client only *asks* to mine. Before giving any ore the server checks:
	  - the argument is a string id or nil (anything else is ignored),
	  - the player's data is loaded and their character is alive,
	  - the swing cooldown of their equipped pickaxe has passed,
	  - they have backpack space,
	  - the meteor exists, has landed, and is within Config.Mining.Range,
	  - their pickaxe is strong enough, if the meteor hardened into obsidian.
	Ore gained = damage dealt x the pickaxe's OreYield x the meteor's ore multiplier
	x the bonus of northern lights and a whetstone (see Shared/WorldEvents)
	(1 normally, 2 for Shower meteors, 5 for Golden ones, more for obsidian).
	Ore from the planet counts like any other in the backpack. What it is worth on top
	of that is kept in data.Rich, which RefineryService pays out with it.
	Now and then a swing is lucky and does more damage (Config.Mining.LuckyChance).
	The server rolls it, and the clients only show it.
	Giant meteors give no ore, so a full backpack doesn't matter there. GiantService
	counts those hits and pays Coins.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Overdrive = require(ReplicatedStorage.Shared.Overdrive)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BookService = require(script.Parent.BookService)
local CosmeticService = require(script.Parent.CosmeticService)
local DataService = require(script.Parent.DataService)
local GiantService = require(script.Parent.GiantService)
local MeteorService = require(script.Parent.MeteorService)
local QuestService = require(script.Parent.QuestService)

local MiningService = {}

local MAX_ID_LENGTH = 16

local lastSwing: { [Player]: number } = {}
local lastFullWarning: { [Player]: number } = {}
local lastHardWarning: { [Player]: number } = {}

local function getRootPart(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function warnFull(player: Player)
	local now = os.clock()
	if now - (lastFullWarning[player] or 0) > 2 then
		lastFullWarning[player] = now
		Remotes.get().Notify:FireClient(player, "Backpack full! Take your ore to your base.", "bad")
	end
end

local function warnTooHard(player: Player, meteor: MeteorService.Meteor)
	local now = os.clock()
	if now - (lastHardWarning[player] or 0) > 2 then
		lastHardWarning[player] = now
		local ore = meteor.Ore
		local needed = Config.Pickaxes[if ore then ore.Pickaxe else Config.Weather.Obsidian.Pickaxe].DisplayName
		local what = if ore then ore.DisplayName else "Obsidian"
		Remotes.get().Notify:FireClient(player, `{what} is too hard! You need the {needed} or better.`, "bad")
	end
end

-- Bumps a counter on the character; every client plays the swing when it changes.
local function showSwing(player: Player)
	local character = player.Character
	if character then
		local swings = character:GetAttribute("Swings")
		character:SetAttribute("Swings", (if typeof(swings) == "number" then swings else 0) + 1)
	end
end

local function onMine(player: Player, meteorId: unknown)
	-- 1. Validate the argument type before using it.
	if meteorId ~= nil and (typeof(meteorId) ~= "string" or #(meteorId :: string) > MAX_ID_LENGTH) then
		return
	end

	local data = DataService.getData(player)
	local root = getRootPart(player)
	if data == nil or root == nil then
		return
	end

	-- 2. Swing cooldown from the equipped pickaxe.
	local pickaxe = Config.Pickaxes[data.EquippedPickaxe] or Config.Pickaxes[Config.StarterPickaxe]
	local now = os.clock()
	local cooldown = Rebirths.cooldown(pickaxe.SwingCooldown, data.Rebirths)
	local due = (lastSwing[player] or 0) + cooldown
	if now < due - Config.Mining.CooldownTolerance then
		return
	end
	-- A swing that comes a little early counts from when it was due. Otherwise the
	-- tolerance would let a cheater swing faster all the time.
	local swungAt = math.max(now, due)

	-- 3. Find the meteor and check range.
	local meteor
	if meteorId == nil then
		meteor = MeteorService.findNearest(root.Position, Config.Mining.Range, pickaxe.Id)
	else
		meteor = MeteorService.get(meteorId :: string)
		if meteor and MeteorService.distanceTo(meteor, root.Position) > Config.Mining.Range then
			meteor = nil
		end
	end
	if meteor and meteor.Kind == "Giant" then
		lastSwing[player] = swungAt
		GiantService.hit(player, meteor)
		showSwing(player)
		return
	end

	-- 4. Backpack space.
	local capacity = Upgrades.value(data.Upgrades, "Backpack")
	local space = capacity - data.Ore
	if space <= 0 then
		warnFull(player)
		return
	end
	if meteor == nil then
		return
	end
	if not MeteorService.canMine(meteor, pickaxe.Id) then
		warnTooHard(player, meteor)
		return
	end

	lastSwing[player] = swungAt

	-- 5. Apply: ore gained is capped by backpack space.
	-- Better pickaxes, and Shower and Golden meteors, give extra ore per point of damage.
	local passMultiplier = Passes.oreMultiplier(player)
	local eventMultiplier = WorldEvents.oreMultiplier(data.Charms)
	local orePerDamage = pickaxe.OreYield * meteor.OreMultiplier * passMultiplier * eventMultiplier
	local power = if math.random() < Config.Mining.LuckyChance then Config.Mining.LuckyPower else 1
	local maxDamage = math.min(pickaxe.Damage * power, math.ceil(space / orePerDamage))
	local dealt, broken = MeteorService.damage(meteor, maxDamage, player)
	local lucky = dealt > pickaxe.Damage -- not when there was too little rock or room left for it
	-- Ore is always a whole number, and every hit gives some.
	local ore = math.min(math.max(1, math.round(dealt * orePerDamage)), space)
	data.Ore += ore
	if meteor.Ore then
		local id = meteor.Ore.Id
		data.Rich.Bag += ore * (meteor.Ore.Worth - 1)
		data.Planet.Carried += ore
		data.Planet.Mined[id] = (data.Planet.Mined[id] or 0) + ore
	end
	-- Special meteors also charge the backpack, by how much of the meteor this was.
	local charge = Overdrive.charge(meteor.Kind, meteor.Obsidian, dealt / meteor.MaxHealth)
	data.Charge = Overdrive.add(data.Charge, charge)
	data.Stats.OreMined += math.ceil(ore / passMultiplier) -- the leaderboard counts mining, not passes
	if broken then
		data.Stats.MeteorsBroken += 1
		QuestService.count(data, "Break", 1)
		CosmeticService.meteorBroken(player, data, meteor.Kind, meteor.Called)
		if meteor.Kind == "Shower" or meteor.Kind == "Golden" then
			QuestService.count(data, "Shower", 1)
		end
		if meteor.Kind == "Golden" then
			QuestService.count(data, "Golden", 1)
		end
	end
	if broken then
		BookService.meteorBroken(meteor)
	end
	QuestService.count(data, "Mine", ore)
	if Workspace:GetAttribute("IsNight") == true then
		QuestService.count(data, "MineNight", ore)
	end
	DataService.sync(player)

	Remotes.get().MeteorHit:FireAllClients(meteor.Id, player.UserId, ore, broken, meteor.Part.Position, lucky)

	showSwing(player)
	if broken and charge > 0 then
		Remotes.get().Notify:FireClient(
			player,
			`Backpack charged: {Overdrive.clock(data.Charge)} of Overdrive. Take it to your refinery!`,
			"good"
		)
	end
	if data.Ore >= capacity then
		warnFull(player)
	end
end

function MiningService.init()
	Remotes.get().Mine.OnServerEvent:Connect(onMine)
	Players.PlayerRemoving:Connect(function(player)
		lastSwing[player] = nil
		lastFullWarning[player] = nil
		lastHardWarning[player] = nil
	end)
end

return MiningService
