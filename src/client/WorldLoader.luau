--!strict
--[[
	WorldLoader: keeps the loading page up until the world around a place is really there.

	Two things have to arrive. First the map itself, which Roblox sends in pieces
	(streaming): the server says when the pieces around the player are out, see
	SpawnService. Then the 3D models and pictures those pieces use, which every device
	downloads by itself. Without this the page went away with half the world missing.

	The bar shows how many of those models and pictures have arrived. Nobody gets
	stuck: the wait ends at a time limit, or when nothing new has arrived for a while.
	Painted surfaces (SurfaceAppearance) and the ground can't be counted, so on a slow
	line those may still sharpen after the page is gone.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local LoadingScreen = require(ReplicatedFirst:WaitForChild("Loading"):WaitForChild("LoadingScreen"))

local WorldLoader = {}

local LOOK_AGAIN = 1 -- seconds between looks for pieces that came in meanwhile

export type Request = {
	Name: string, -- for the Output
	Stage: string, -- what the loading page says
	From: number, -- how full the bar is when this starts (0 to 1)
	Center: () -> Vector3,
	Radius: number, -- studs around the center that must be there
	Streamed: string, -- the player's attribute that says the map has been sent
	Limit: number, -- seconds
	Ready: (() -> boolean)?, -- anything else to wait for
}

type Item = { thing: Instance, distance: number }

-- The model or picture something shows, or nil if it has none.
local function contentOf(thing: Instance): string?
	if thing:IsA("MeshPart") then
		return thing.MeshId .. "|" .. thing.TextureID
	elseif thing:IsA("SpecialMesh") then
		return thing.MeshId .. "|" .. thing.TextureId
	elseif thing:IsA("Decal") then -- also a Texture
		return thing.Texture
	end
	return nil
end

-- Everything near the center that shows a model or picture not in `seen` yet, nearest first.
local function findNew(center: Vector3, radius: number, seen: { [string]: boolean }): { Item }
	local nearest: { [string]: Item } = {}
	for _, thing in Workspace:GetDescendants() do
		local content = contentOf(thing)
		if content == nil or content == "" or content == "|" or seen[content] then
			continue
		end
		local part = if thing:IsA("BasePart") then thing else thing.Parent
		if part == nil or not part:IsA("BasePart") then
			continue
		end
		local distance = (part.Position - center).Magnitude - part.Size.Magnitude / 2
		local known = nearest[content]
		if distance <= radius and (known == nil or distance < known.distance) then
			nearest[content] = { thing = thing, distance = distance }
		end
	end
	local list: { Item } = {}
	for content, item in nearest do
		seen[content] = true
		table.insert(list, item)
	end
	table.sort(list, function(a: Item, b: Item)
		return a.distance < b.distance
	end)
	return list
end

-- Yields until the world around the center has arrived, or it takes too long.
function WorldLoader.wait(request: Request)
	local player = Players.LocalPlayer
	local tuning = Config.Loading
	local started = os.clock()
	local lastNews = started
	local seen: { [string]: boolean } = {}
	local queue: { Item } = {}
	local nextItem, total, done, workers = 1, 0, 0, 0
	local over = false
	local wasStreamed = false

	-- A few downloads at a time, so the nearest things come first and nothing is still
	-- waiting in line once the player is in.
	local function work()
		while not over and nextItem <= #queue do
			local item = queue[nextItem]
			nextItem += 1
			pcall(function()
				ContentProvider:PreloadAsync({ item.thing })
			end)
			done += 1
			lastNews = os.clock()
		end
		workers -= 1
	end

	local share = 0
	local function show()
		-- New pieces make the total grow, but the bar never goes back.
		local now = if total > 0 then done / total else 0
		share = math.max(share, if wasStreamed then now else math.min(now, 0.9))
		local count = if total > 0 then ` ({done} of {total})` else ""
		LoadingScreen.setStage(request.Stage .. count, request.From + (1 - request.From) * share, true)
	end

	local reason = "all there"
	while true do
		-- These come before the look around: only what was there by then counts.
		local streamed = player:GetAttribute(request.Streamed) == true
		if streamed and not wasStreamed then
			wasStreamed = true
			lastNews = os.clock()
		end
		local ready = request.Ready == nil or request.Ready()

		local new = findNew(request.Center(), request.Radius, seen)
		for _, item in new do
			table.insert(queue, item)
		end
		total += #new
		if #new > 0 then
			lastNews = os.clock()
		end
		for _ = 1, math.min(tuning.Together - workers, #queue - nextItem + 1) do
			workers += 1
			task.spawn(work)
		end
		if streamed and ready and #new == 0 and done == total then
			break
		end

		local busy = #new > 0 or done < total
		local lookedAt = os.clock()
		repeat
			show()
			task.wait()
			local now = os.clock()
			if now - started > request.Limit then
				reason = "time limit"
			elseif now - lastNews > tuning.Stall then
				reason = "nothing new arrived"
			end
		until reason ~= "all there" or now - lookedAt > LOOK_AGAIN or (busy and done == total)
		if reason ~= "all there" then
			break
		end
	end
	over = true
	show()
	print(
		string.format(
			"[Loading] %s after %.1f seconds: %d of %d models and pictures (%s)",
			request.Name,
			os.clock() - started,
			done,
			total,
			reason
		)
	)
end

return WorldLoader
