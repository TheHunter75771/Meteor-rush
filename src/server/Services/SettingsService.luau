--!strict
--[[
	SettingsService: remembers each player's settings (volume, graphics, UI size).

	They live in their own small data store, apart from the save slots, so they
	are there before a slot is picked and can never harm a save. They are read
	once on joining and written once on leaving, if something changed.

	The client reads them from the player's "Settings" attribute (JSON).
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Settings = require(ReplicatedStorage.Shared.Settings)

local SettingsService = {}

local CLOSE_WAIT = 20 -- most seconds a closing server waits for the last writes

local store: DataStore? = nil
local changed: { [Player]: Settings.Settings } = {} -- not written yet
local writing = 0

local function load(player: Player)
	local saved: unknown = nil
	local from = store
	if from then
		local ok, value = pcall(function()
			return from:GetAsync(tostring(player.UserId))
		end)
		if ok then
			saved = value
		else
			warn(`[Settings] Could not load settings: {value}`)
		end
	end
	if player.Parent == Players then
		player:SetAttribute("Settings", HttpService:JSONEncode(Settings.clean(saved)))
	end
end

local function save(player: Player)
	local settings, to = changed[player], store
	changed[player] = nil
	if settings == nil or to == nil then
		return
	end
	writing += 1
	local ok, problem = pcall(function()
		to:SetAsync(tostring(player.UserId), settings, { player.UserId })
	end)
	writing -= 1
	if not ok then
		warn(`[Settings] Could not save settings: {problem}`)
	end
end

function SettingsService.init()
	-- Fails in Studio when API access is off; settings then last for one session.
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.Settings.StoreName)
	end)
	if ok then
		store = result
	end

	Remotes.get().SaveSettings.OnServerEvent:Connect(function(player: Player, raw: unknown)
		if player.Parent == Players then
			changed[player] = Settings.clean(raw)
		end
	end)
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(save)
	game:BindToClose(function()
		for player in table.clone(changed) do
			task.spawn(save, player)
		end
		local giveUp = os.clock() + CLOSE_WAIT
		while writing > 0 and os.clock() < giveUp do
			task.wait(0.1)
		end
	end)
end

return SettingsService
