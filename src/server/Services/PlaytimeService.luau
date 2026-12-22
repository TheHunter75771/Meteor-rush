--!strict
--[[
	PlaytimeService: prizes for the time a player plays each day (see Shared/Playtime).

	- Only the server's clock counts. It runs while a save is being played, not in the
	  main menu, and stops at the last prize.
	- The time and the number of prizes taken are in the save, shared by all slots, so
	  joining again or switching slots never gives a prize twice.
	- The client asks with the Claim remote and gets every prize that is ready.
	- Prizes that are ready but not collected are paid when the player leaves, or when
	  the day ends while they play. So they always go to the save that was played for
	  them, and a new game never starts with Coins from another one.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Playtime = require(ReplicatedStorage.Shared.Playtime)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Claims = require(script.Parent.Claims)
local CosmeticService = require(script.Parent.CosmeticService)
local DataService = require(script.Parent.DataService)
local RefineryService = require(script.Parent.RefineryService)

local PlaytimeService = {}

local COUNT_EVERY = 5 -- seconds between counting; a claim and leaving count at once

local countedAt: { [Player]: number } = {} -- os.clock() up to which time is in the save

-- "A", "A and B", "A, B and C".
local function listWords(words: { string }): string
	local last = table.remove(words) :: string
	return if #words > 0 then `{table.concat(words, ", ")} and {last}` else last
end

-- Gives every prize that is ready and says what was in them, or nil if there was none.
-- Never waits, so a prize can't be paid twice. The caller syncs the data afterwards.
local function pay(player: Player, data: DataService.PlayerData): string?
	local mine = data.Playtime
	local reached = Playtime.reached(mine.Seconds)
	if reached <= mine.Taken then
		return nil
	end
	local perSecond = RefineryService.freeCoinsPerSecond(player, data)
	local coins, boost = 0, 0
	local skins: { string } = {}
	for prize = mine.Taken + 1, reached do
		local numbers = Config.Playtime.Prizes[prize]
		coins += Playtime.coins(prize, perSecond)
		boost += numbers.Boost or 0
		local skin = Cosmetics.skin(numbers.Skin or "")
		if skin then
			-- It goes on right away, but never in place of a skin they chose.
			local worn = data.Cosmetics.Worn.Skin
			if CosmeticService.earnSkin(data, skin.Id) then
				table.insert(skins, `the {skin.DisplayName} skin`)
				if worn ~= "" then
					data.Cosmetics.Worn.Skin = worn
				end
			end
		end
	end
	mine.Taken = reached
	data.Coins += coins -- not in Stats.CoinsEarned: see RefineryService.freeCoinsPerSecond
	data.BoostLeft += boost * 60

	local words = {}
	if coins > 0 then
		table.insert(words, `{coins} Coins`)
	end
	if boost > 0 then
		table.insert(words, `{boost} min of 2x Coins`)
	end
	table.move(skins, 1, #skins, #words + 1, words)
	return listWords(words)
end

-- Adds the time since the last count to the save. On a new day everything starts over,
-- after paying what was left if they were playing. Returns whether that happened.
local function count(player: Player, data: DataService.PlayerData): boolean
	local mine = data.Playtime
	local now = os.clock()
	local last = countedAt[player]
	local passed = now - (last or now)
	countedAt[player] = now

	local today = Playtime.today()
	if mine.Day == today then
		mine.Seconds = math.min(Playtime.Longest, mine.Seconds + passed * Playtime.Speed)
		return false
	end
	-- Someone who only just joined may have opened another save than last time.
	local got = if last then pay(player, data) else nil
	if got then
		Remotes.get().Notify:FireClient(player, `Prizes you had left: {got}`, "good", "Info")
	end
	mine.Day = today
	mine.Seconds = 0
	mine.Taken = 0
	return true
end

local function claim(player: Player, data: DataService.PlayerData): (boolean, string)
	count(player, data)
	local got = pay(player, data)
	DataService.sync(player)
	if got == nil then
		return false, "Your next prize isn't ready yet."
	end
	return true, `You got {got}!`
end

function PlaytimeService.init()
	if not Config.Playtime.Enabled then
		return
	end
	Claims.add("Playtime", claim)

	DataService.onSync(function(player, data)
		local at = countedAt[player]
		if at == nil then
			return -- the first count syncs again
		end
		-- The moment today's clock stood at zero. The client counts on from there, so
		-- nothing has to be sent while it runs.
		local seconds = data.Playtime.Seconds / Playtime.Speed + os.clock() - at
		player:SetAttribute("PlaytimeTaken", data.Playtime.Taken)
		player:SetAttribute("PlaytimeFrom", Workspace:GetServerTimeNow() - seconds)
	end)
	DataService.onLoaded(function(player)
		local data = DataService.getData(player)
		if data then
			count(player, data)
			DataService.sync(player)
		end
	end)
	DataService.onLeaving(function(player, data)
		if countedAt[player] then
			count(player, data)
			pay(player, data)
		end
		countedAt[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(COUNT_EVERY)
			for _, player in Players:GetPlayers() do
				local data = DataService.getData(player)
				if data and countedAt[player] and count(player, data) then
					DataService.sync(player)
				end
			end
		end
	end)
end

return PlaytimeService
