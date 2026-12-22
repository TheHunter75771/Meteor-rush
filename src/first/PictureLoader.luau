--!strict
--[[
	PictureLoader: fetches the pictures of the menus while the loading page is up.

	Roblox only fetches a picture once something shows it. By then the whole world is
	downloading too, and on a phone the icons came in last: buttons stood blank for a
	long time. So they are asked for here, before the world has arrived, in the order
	the player gets to see them. MainMenu waits a moment for the first ones.
]]

local ContentProvider = game:GetService("ContentProvider")

local Pictures = require(script.Parent.Pictures)

local PictureLoader = {}

-- What the main menu and the main screen show, and Welcome back, which opens over it.
local FIRST = {
	"UiButton",
	"UiButtonDown",
	"IconPlay",
	"IconSaves",
	"IconGear",
	"IconCoin",
	"UiHazard",
	"UiBolt",
	"UiShadow",
	"UiGlow",
	"UiSpot",
	"IconMeteor",
	"IconPickSteel",
	"IconBag2",
	"IconBook",
	"IconCalendar",
	"IconFriends",
	"IconSpeed",
	"IconClock",
	"IconCrown",
}

local started = false
local firstReady = false

-- Yields until every picture in the list has arrived or failed.
local function fetch(names: { string })
	local images: { Instance } = {}
	for _, name in names do
		local id = Pictures[name]
		if id then
			local image = Instance.new("ImageLabel")
			image.Image = "rbxassetid://" .. id
			table.insert(images, image)
		end
	end
	if #images > 0 then
		ContentProvider:PreloadAsync(images)
	end
	for _, image in images do
		image:Destroy()
	end
end

-- Starts fetching and returns at once.
function PictureLoader.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local began = os.clock()
		fetch(FIRST)
		firstReady = true
		print(string.format("[Loading] First pictures ready after %.1f seconds", os.clock() - began))

		local rest: { string } = {}
		for name in Pictures do
			-- The others belong to the loading page itself, or to things in the world.
			local isMenu = name:sub(1, 2) == "Ui" or name:sub(1, 4) == "Icon"
			if isMenu and table.find(FIRST, name) == nil then
				table.insert(rest, name)
			end
		end
		table.sort(rest)
		fetch(rest)
		print(string.format("[Loading] All pictures ready after %.1f seconds", os.clock() - began))
	end)
end

-- Waits for the first pictures, but never longer than `limit` seconds.
function PictureLoader.waitForFirst(limit: number)
	local giveUpAt = os.clock() + limit
	while not firstReady and os.clock() < giveUpAt do
		task.wait()
	end
end

return PictureLoader
