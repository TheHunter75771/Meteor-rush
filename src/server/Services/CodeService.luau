--!strict
--[[
	CodeService: codes players type in for Coins.

	The list is a text that Noah edits on the Creator Hub (see Config.Codes), so a
	new code needs no publishing. The server checks every code: that it exists,
	hasn't ended, and that this player hasn't had it before.
]]

local ConfigService = game:GetService("ConfigService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local RefineryService = require(script.Parent.RefineryService)

local CodeService = {}

export type Code = {
	Minutes: number, -- of the player's refinery income
	EndsAt: number?, -- Unix time
}

local LOAD_RETRY = 60 -- seconds before asking Roblox for the list again after a failure

local codes: { [string]: Code } = {}
local lastTry: { [Player]: number } = {}

-- Codes are compared in capitals, without spaces or dashes.
local function clean(text: string): string
	return (text:upper():gsub("[^%w]", ""))
end

-- Reads "LAUNCH 10, STORM 5 2027-01-31". Something it can't read is left out,
-- with a warning, so one typo doesn't break the other codes.
function CodeService.parse(text: string): { [string]: Code }
	local list: { [string]: Code } = {}
	for entry in text:gmatch("[^,;\n]+") do
		local words = entry:split(" ")
		for i = #words, 1, -1 do
			words[i] = words[i]:gsub("%s", "")
			if words[i] == "" then
				table.remove(words, i)
			end
		end
		if #words == 0 then
			continue
		end
		local name = clean(words[1])
		local minutes = tonumber(words[2])
		local endsAt: number? = nil
		local readable = name ~= ""
			and #name <= Config.Codes.MaxLength
			and minutes ~= nil
			and minutes > 0 -- also false for nan
			and #words <= 3
		if readable and words[3] then
			local year, month, day = words[3]:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
			if year then
				-- It works until the end of that day.
				endsAt = os.time({
					year = tonumber(year) :: number,
					month = tonumber(month) :: number,
					day = tonumber(day) :: number,
					hour = 0,
				}) + 86400
			else
				readable = false
			end
		end
		if readable and minutes then
			list[name] = { Minutes = math.min(minutes, Config.Codes.MaxMinutes), EndsAt = endsAt }
		else
			warn(`[CodeService] Can't read this code: "{entry}". Write it like: LAUNCH 10 2027-01-31`)
		end
	end
	return list
end

local function setCodes(value: unknown)
	local text = if typeof(value) == "string" then value else ""
	if RunService:IsStudio() then
		text ..= "," .. Config.Codes.StudioList
	end
	codes = CodeService.parse(text)
end

-- Gets the list from Roblox, and again each time it changes there.
local function follow()
	while true do
		local ok, problem = pcall(function()
			local snapshot = ConfigService:GetConfigAsync()
			setCodes(snapshot:GetValue(Config.Codes.Key))
			snapshot.UpdateAvailable:Connect(function()
				snapshot:Refresh()
				setCodes(snapshot:GetValue(Config.Codes.Key))
			end)
		end)
		if ok then
			return
		end
		warn(`[CodeService] Could not load the codes, trying again soon: {problem}`)
		task.wait(LOAD_RETRY)
	end
end

local function redeem(player: Player, typed: unknown): (boolean, string)
	if typeof(typed) ~= "string" or #typed > 200 then
		return false, "That code doesn't work."
	end
	local now = os.clock()
	if now - (lastTry[player] or -math.huge) < Config.Codes.Cooldown then
		return false, "Not so fast! Try again in a second."
	end
	lastTry[player] = now
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end
	local name = clean(typed)
	local code = codes[name]
	if code == nil then
		return false, "That code doesn't work. Check the spelling."
	end
	if data.Codes[name] then
		return false, "You already used that code."
	end
	if code.EndsAt and os.time() >= code.EndsAt then
		return false, "That code has ended."
	end
	-- Nothing waits between here and the end, so it can't be paid twice.
	local coins = RefineryService.freeCoins(player, data, code.Minutes)
	data.Codes[name] = os.time()
	data.Coins += coins -- not in Stats.CoinsEarned: see RefineryService.freeCoinsPerSecond
	DataService.sync(player)
	return true, `Code accepted! You got {coins} Coins.`
end

function CodeService.init()
	setCodes(nil)
	task.spawn(follow)
	Remotes.get().RedeemCode.OnServerInvoke = redeem
	Players.PlayerRemoving:Connect(function(player)
		lastTry[player] = nil
	end)
end

return CodeService
