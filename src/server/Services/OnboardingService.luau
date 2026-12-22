--!strict
--[[
	OnboardingService: tells Roblox's own analytics how far new players get.

	The Creator Hub draws it as a funnel (Analytics > Funnel): how many players
	joined, saw the menu, pressed Play, mined their first ore, and so on. The step
	where many of them are gone is the one to improve.

	Only the step is sent, never anything about the player's save. Roblox ignores a
	step it already has, so a player who comes back changes nothing. It sends
	nothing from Studio (Roblox wouldn't take it), but prints the steps there.

	Nothing in the game waits for this, and a failure here never reaches it.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local OnboardingService = {}

local JOINED, MENU, PLAY = 1, 2, 3

-- In the order a new player gets there. Adding a step in the middle, or renaming one,
-- mixes old and new numbers in the chart, so put new steps at the end.
local STEPS = {
	"Joined",
	"Saw the main menu",
	"Pressed Play",
	"Mined the first ore",
	"Mined enough for Maren",
	"Dropped off ore",
	"Earned the first Coins",
	"Bought the Iron Pick",
	"Met Maren in the village",
	"Bought the Steel Pick",
}

local furthest: { [Player]: number } = {}
local opened: { [Player]: boolean } = {} -- players whose save has been looked at

local function reach(player: Player, step: number)
	if step <= (furthest[player] or 0) or player.Parent ~= Players then
		return
	end
	furthest[player] = step
	if RunService:IsStudio() then
		print(`[OnboardingService] {player.Name}, step {step}: {STEPS[step]}`)
		return
	end
	local ok, problem = pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, STEPS[step])
	end)
	if not ok then
		warn(`[OnboardingService] Could not send step {step}: {problem}`)
	end
end

-- The last step this save shows, or 0 for a new one.
local function stepOf(data: DataService.PlayerData): number
	local done = data.Quests.Done
	if data.OwnedPickaxes.Steel then
		return 10
	elseif done.Elder4 then
		return 9
	elseif data.OwnedPickaxes.Iron then
		return 8
	elseif done.Elder3 then
		return 7
	elseif done.Elder2 then
		return 6
	elseif done.Elder1 then
		return 5
	elseif data.Stats.OreMined > 0 then
		return 4
	end
	return 0
end

local function onSync(player: Player, data: DataService.PlayerData)
	local step = stepOf(data)
	if opened[player] then
		reach(player, step)
	else
		-- What the save already had was sent on an earlier visit.
		opened[player] = true
		furthest[player] = math.max(furthest[player] or 0, step)
	end
end

-- The player's device has loaded the game and is about to show the menu.
function OnboardingService.sawMenu(player: Player)
	if Config.Onboarding.Enabled then
		reach(player, MENU)
	end
end

-- Call it before the world is built, so players who leave while it loads count too.
function OnboardingService.init()
	if not Config.Onboarding.Enabled then
		return
	end
	local function onPlayerAdded(player: Player)
		reach(player, JOINED)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		furthest[player] = nil
		opened[player] = nil
	end)
	DataService.onSync(onSync)
	DataService.onLoaded(function(player)
		reach(player, PLAY)
	end)
end

return OnboardingService
