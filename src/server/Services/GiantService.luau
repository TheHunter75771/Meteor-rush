--!strict
--[[
	GiantService: the giant meteor that players break together.

	Halfway between two showers a giant falls:
	  1. Warning: Config.Giant.WarningTime seconds before, everyone is told and
	     the spot is marked.
	  2. Landed: it stays for Config.Giant.StayTime seconds. Every swing counts as
	     one hit, whatever the pickaxe. It has the layers in Config.Giant.Layers.
	     When one breaks, everyone who landed enough hits on it is paid Coins,
	     worth some minutes of their own refinery.
	  3. The core only cracks while Config.Giant.CorePlayers players are hitting it.
	     A lone player still breaks, and is paid for, the layers above it.

	What clients need is published as Workspace attributes (see GiantController):
	  GiantPhase     "Idle" | "Warning" | "Landed"
	  GiantSpot      Vector3: the ground where it lands
	  GiantTime      server time it lands (Warning) or burns out (Landed)
	  GiantLayer     number of the layer being worked on
	  GiantLeft      hits left on that layer
	  GiantLayerHits hits that layer takes in all
	  GiantHelpers   how many players are hitting it at the moment
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Film = require(ReplicatedStorage.Shared.Film)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BookService = require(script.Parent.BookService)
local DataService = require(script.Parent.DataService)
local MeteorService = require(script.Parent.MeteorService)
local QuestService = require(script.Parent.QuestService)
local ShowerService = require(script.Parent.ShowerService)

local GiantService = {}

local layers = Config.Giant.Layers

type Giant = {
	Meteor: MeteorService.Meteor,
	Ground: Vector3,
	Layer: number,
	Left: number, -- hits left on this layer
	LayerHits: { number }, -- hits each layer takes
	Hits: { [Player]: number }, -- on this layer
	LastHit: { [Player]: number }, -- os.clock()
}

local current: Giant? = nil
local doneFor = 0 -- the shower that the last giant came before
local lastCoreHint: { [Player]: number } = {}

local function notifyAll(text: string, kind: string, sound: string?)
	Remotes.get().Notify:FireAllClients(text, kind, sound)
end

local function countHelpers(giant: Giant): number
	local n = 0
	for _, at in giant.LastHit do
		if os.clock() - at <= Config.Giant.CoreMemory then
			n += 1
		end
	end
	return n
end

local function publish(giant: Giant)
	Workspace:SetAttribute("GiantLayer", giant.Layer)
	Workspace:SetAttribute("GiantLeft", giant.Left)
	Workspace:SetAttribute("GiantLayerHits", giant.LayerHits[giant.Layer] or 0)
	Workspace:SetAttribute("GiantHelpers", countHelpers(giant))
end

-- Pays everyone who did their part on the layer that just broke.
local function payLayer(giant: Giant)
	local layer = layers[giant.Layer]
	local isCore = giant.Layer == #layers
	for player, hits in giant.Hits do
		local data = DataService.getData(player)
		if data == nil then
			continue
		end
		if hits < Config.Giant.MinHits then
			Remotes.get().Notify
				:FireClient(
					player,
					`{layer.Name} broken! Land {Config.Giant.MinHits} hits on a layer to be paid.`,
					"info"
				)
			continue
		end
		local coins = Quests.refineryCoins(
			layer.Minutes,
			data.Upgrades,
			data.Building,
			data.Quests.Done,
			data.Rebirths,
			data.Book.Pages
		)
		data.Coins += coins
		data.Stats.CoinsEarned += coins
		BookService.add(player, data, "Giant")
		if isCore then
			data.Stats.MeteorsBroken += 1
			QuestService.count(data, "Break", 1)
		end
		DataService.sync(player)
		Remotes.get().Notify:FireClient(player, `{layer.Name} broken! +{coins} Coins`, "good", "Collect")
	end
end

-- One swing at the giant. MiningService has already checked the player, the
-- swing's timing and the distance.
function GiantService.hit(player: Player, meteor: MeteorService.Meteor)
	local giant = current
	if giant == nil or giant.Meteor ~= meteor then
		return
	end
	giant.LastHit[player] = os.clock()

	local position = meteor.Part.Position
	local isCore = giant.Layer == #layers
	if isCore and countHelpers(giant) < Config.Giant.CorePlayers then
		publish(giant)
		Remotes.get().MeteorHit:FireAllClients(meteor.Id, player.UserId, 0, false, position)
		local now = os.clock()
		if now - (lastCoreHint[player] or 0) > 6 then
			lastCoreHint[player] = now
			Remotes.get().Notify
				:FireClient(player, `The core takes {Config.Giant.CorePlayers} players hitting it!`, "info")
		end
		return
	end

	local _, broken = MeteorService.damage(meteor, 1, player)
	giant.Hits[player] = (giant.Hits[player] or 0) + 1
	giant.Left -= 1
	local layerBroke = giant.Left <= 0
	Remotes.get().MeteorHit:FireAllClients(meteor.Id, player.UserId, 0, layerBroke, position)
	if layerBroke then
		payLayer(giant)
		if broken then
			current = nil
			return
		end
		giant.Layer += 1
		giant.Left = giant.LayerHits[giant.Layer]
		giant.Hits = {}
		MeteorService.shrinkGiant(meteor, giant.Ground, layers[giant.Layer].Size, (giant.Layer - 1) / (#layers - 1))
	end
	publish(giant)
end

local function run()
	local ground = MeteorService.reserveGiantSpot()
	if ground == nil then
		return -- no room this time
	end
	local fall = Config.Meteor.FlareTime + Config.Meteor.FallTime
	local landsAt = Workspace:GetServerTimeNow() + Config.Giant.WarningTime
	Workspace:SetAttribute("GiantSpot", ground)
	Workspace:SetAttribute("GiantTime", landsAt)
	Workspace:SetAttribute("GiantPhase", "Warning")
	notifyAll("A GIANT meteor is coming!", "good", "Info")
	task.wait(Config.Giant.WarningTime - fall)
	if Film.isOn() then -- the trailer mode started in the meantime
		MeteorService.releaseGiantSpot()
		Workspace:SetAttribute("GiantPhase", "Idle")
		return
	end

	-- Tougher when more people are there to help.
	local scale = 1 + math.max(0, #Players:GetPlayers() - 2) * Config.Giant.ExtraPerPlayer
	local layerHits, health = {}, 0
	for i, layer in layers do
		layerHits[i] = math.round(layer.Hits * scale)
		health += layerHits[i]
	end
	local meteor = MeteorService.spawn("Giant", nil, { Ground = ground, Health = health })
	assert(meteor, "a giant always has its reserved spot")
	MeteorService.releaseGiantSpot() -- the giant itself keeps others away from now on
	local giant: Giant = {
		Meteor = meteor,
		Ground = ground,
		Layer = 1,
		Left = layerHits[1],
		LayerHits = layerHits,
		Hits = {},
		LastHit = {},
	}
	current = giant
	publish(giant)
	while not meteor.Landed and MeteorService.isAlive(meteor) do
		task.wait(0.1)
	end
	Workspace:SetAttribute("GiantTime", Workspace:GetServerTimeNow() + Config.Giant.StayTime)
	Workspace:SetAttribute("GiantPhase", "Landed")

	while MeteorService.isAlive(meteor) do
		Workspace:SetAttribute("GiantHelpers", countHelpers(giant))
		task.wait(0.5)
	end
	Workspace:SetAttribute("GiantPhase", "Idle")
	if current == giant then
		current = nil
		local broken = giant.Layer - 1
		notifyAll(
			if broken == 0
				then "The giant meteor burned out."
				else `The giant meteor burned out with {broken} of {#layers} layers broken.`,
			"info"
		)
	else
		notifyAll("The giant meteor is broken to the core!", "good", "Info")
	end
end

-- Seconds until the next giant is announced, or nil when none comes before the
-- next shower.
function GiantService.nextIn(): number?
	local nextShower = Workspace:GetAttribute("ShowerStartsAt")
	if typeof(nextShower) ~= "number" or nextShower == doneFor then
		return nil
	end
	local untilShower = nextShower - Workspace:GetServerTimeNow()
	local interval = ShowerService.interval()
	if untilShower <= interval / 4 then
		return nil
	end
	return math.max(0, untilShower - interval / 2 - Config.Giant.WarningTime)
end

function GiantService.init()
	Workspace:SetAttribute("GiantPhase", "Idle")
	Players.PlayerRemoving:Connect(function(player)
		lastCoreHint[player] = nil
		local giant = current
		if giant then
			giant.Hits[player] = nil
			giant.LastHit[player] = nil
		end
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			local nextShower = Workspace:GetAttribute("ShowerStartsAt")
			if typeof(nextShower) ~= "number" or nextShower == doneFor then
				continue
			end
			local untilShower = nextShower - Workspace:GetServerTimeNow()
			local interval = ShowerService.interval()
			-- Lands halfway. Later than that is fine (someone just joined an empty
			-- server), but not so late that it runs into the shower.
			if
				untilShower <= interval / 2 + Config.Giant.WarningTime
				and untilShower > interval / 4
				and Workspace:GetAttribute("ShowerPhase") == "Idle"
				and #Players:GetPlayers() > 0
				and not Film.isOn()
			then
				doneFor = nextShower
				local ok, problem = pcall(run)
				if not ok then
					-- One bad giant must not stop the next ones.
					warn(`[Meteor Rush] Giant meteor: {problem}`)
					current = nil
					MeteorService.releaseGiantSpot()
					Workspace:SetAttribute("GiantPhase", "Idle")
				end
			end
		end
	end)
end

return GiantService
