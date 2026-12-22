--!strict
--[[
	BookService: the collection book (see Shared/Book).

	Only the server decides what is found. MiningService reports every broken
	meteor, and GiantService every broken layer of a giant. The client never asks
	for anything: it reads the player's "Book" attribute, and BookFind tells it
	when something turned up.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Book = require(ReplicatedStorage.Shared.Book)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local MeteorService = require(script.Parent.MeteorService)
local QuestService = require(script.Parent.QuestService)
local MeshAssets = require(script.Parent.MeshAssets)
local EarthShape = require(script.Parent.Parent.World.EarthShape)

local BookService = {}

local random = Random.new()
local luck = if RunService:IsStudio() then Config.Book.StudioLuck else 1

local function publish(player: Player, data: DataService.PlayerData)
	player:SetAttribute("Book", HttpService:JSONEncode({ Found = data.Book.Found, Pages = data.Book.Pages }))
end

-- Gives the reward for any page that has just been filled.
local function checkPages(player: Player, data: DataService.PlayerData)
	local save = data.Book
	for _, page in Book.Pages do
		if save.Pages[page.Id] or Book.countFound(page, save.Found) < #page.Finds then
			continue
		end
		save.Pages[page.Id] = true
		Remotes.get().Notify
			:FireClient(player, `{page.Name} page finished! +{Config.Book.BonusPerPage}% Coins for good`, "good", "Win")
		if Book.isFull(save.Pages) then
			QuestService.giveTitle(player, data, Config.Book.FullTitle)
			Remotes.get().Notify
				:FireAllClients(`{player.DisplayName} filled the whole collection book!`, "good", "Info")
		end
	end
end

-- Writes one find in the player's book. Unknown ids are ignored.
function BookService.add(player: Player, data: DataService.PlayerData, findId: string)
	if Book.find(findId) == nil then
		return
	end
	local count = (data.Book.Found[findId] or 0) + 1
	data.Book.Found[findId] = count
	checkPages(player, data)
	publish(player, data)
	Remotes.get().BookFind:FireClient(player, findId, count)
end

-- Everyone who did a fair share of the damage gets the meteor in their book, and
-- each of them has their own chance of an ore from that part of the map. Not from a
-- called shower: it was bought with Robux, and random finds must never be.
function BookService.meteorBroken(meteor: MeteorService.Meteor)
	-- The planet has no page in the book yet.
	local page = if Config.Map.World == "Earth"
			and meteor.Kind ~= "Planet"
			and not meteor.Called
		then Book.page(EarthShape.regionAt(meteor.Landing.X, meteor.Landing.Z))
		else nil
	for player, contribution in meteor.Contributors do
		local data = DataService.getData(player)
		if data == nil or contribution.Damage < meteor.MaxHealth * Config.Book.FairShare then
			continue
		end
		BookService.add(player, data, if meteor.Obsidian then "Obsidian" else meteor.Kind)
		if page then
			local broken = (data.Book.Broken[page.Id] or 0) + 1
			data.Book.Broken[page.Id] = broken
			local find = Book.roll(page, data.Book.Found, broken, luck, random:NextNumber(), random:NextNumber())
			if find then
				BookService.add(player, data, find.Id)
			end
		end
	end
end

-- One copy of every meteor rock, so clients can show them in the book.
local function shareRocks()
	local folder = Instance.new("Folder")
	folder.Name = "BookRocks"
	folder.Parent = ReplicatedStorage
	local function share(name: string, entry: Config.MeshEntry)
		local rock = MeshAssets.make(entry, 4)
		if rock then
			rock.Name = name
			rock.Anchored = true
			rock.Parent = folder
		end
	end
	for i, entry in MeshAssets.meteors() do
		share("Rock" .. i, entry)
	end
	local giant = MeshAssets.giant()
	if giant then
		share("Giant", giant)
	end
end

function BookService.init()
	task.spawn(shareRocks)
	DataService.onLoaded(function(player)
		local data = DataService.getData(player)
		if data then
			checkPages(player, data) -- in case an update took something off a page
			publish(player, data)
		end
	end)
end

return BookService
