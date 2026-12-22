--!strict
--[[
	MiningController: everything the player does to mine.

	- On a computer: hold the left mouse button. It mines the meteor you point at,
	  or else the nearest one. E does the same as clicking beside a meteor.
	- On a phone: a big MINE button (hold it to keep swinging) for the nearest
	  meteor, or tap a meteor to mine that one. Computers don't show the button.
	- On a gamepad: hold the right trigger.
	- A guide beam: points to the nearest meteor, or, when your backpack is
	  full, to whichever is closer: your base or a deposit beacon. On a new
	  player's first quests it points to the shop and to Elder Maren too.
	- While a new player learns to mine, a ring pulses around the MINE button, or on
	  the meteor itself where there is no button.

	The client only sends requests. The server checks range, cooldown and
	backpack space (MiningService) and decides how much ore you get.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)
local BeaconController = require(script.Parent.BeaconController)
local SwingController = require(script.Parent.SwingController)

local player = Players.LocalPlayer

local MiningController = {}

local lastRequest = 0
local lastHint = 0
local guide: Vector3? = nil
local teaching = false
local mineRing: Frame? = nil
local mineMark: BillboardGui? = nil -- the ring on the meteor, for players without the button
local markText: TextLabel? = nil
local touching = false -- playing on a touch screen
local inReach = false -- a meteor you can mine is close enough

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function cooldown(): number
	local equipped = player:GetAttribute("EquippedPickaxe")
	local pickaxe = if typeof(equipped) == "string" then Pickaxes.get(equipped) else nil
	return Rebirths.cooldown(if pickaxe then pickaxe.SwingCooldown else 0.6, Rebirths.of(player))
end

local function isFull(): boolean
	local ore = player:GetAttribute("Ore")
	local capacity = player:GetAttribute("Capacity")
	return typeof(ore) == "number" and typeof(capacity) == "number" and ore >= capacity
end

-- Meteors you could walk to: the ones in your own world.
local function landedMeteors(): { BasePart }
	local list: { BasePart } = {}
	local map = Workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Meteors")
	local root = getRoot()
	if folder == nil or root == nil then
		return list
	end
	for _, child in folder:GetChildren() do
		if
			child:IsA("BasePart")
			and child:GetAttribute("Landed") == true
			and Planet.sameWorld(child.Position, root.Position)
		then
			local health = child:GetAttribute("Health")
			if typeof(health) == "number" and health > 0 then
				table.insert(list, child)
			end
		end
	end
	return list
end

-- Obsidian and the planet's ores need a strong pickaxe. The server checks this too.
local function canMine(meteor: BasePart): boolean
	local equipped = player:GetAttribute("EquippedPickaxe")
	local ore = Planet.ore(meteor:GetAttribute("Ore"))
	if ore then
		return typeof(equipped) == "string" and Planet.canBreak(ore, equipped)
	end
	if meteor:GetAttribute("Obsidian") ~= true then
		return true
	end
	local pickaxe = if typeof(equipped) == "string" then Pickaxes.get(equipped) else nil
	local needed = Pickaxes.get(Config.Weather.Obsidian.Pickaxe)
	return pickaxe ~= nil and needed ~= nil and pickaxe.Order >= needed.Order
end

local function surfaceDistance(meteor: BasePart, position: Vector3): number
	return math.max(0, (meteor.Position - position).Magnitude - meteor.Size.X / 2)
end

-- Giants pay Coins instead of ore, so a full backpack doesn't matter there.
local function isGiant(meteor: BasePart): boolean
	return meteor:GetAttribute("Kind") == "Giant"
end

-- Where the nearest meteor you can mine is, for the quest tracker's arrow.
-- `kinds` limits it to some kinds of meteor, such as { Golden = true }. Giants
-- are left out unless asked for: they have their own marker and give no ore.
function MiningController.nearestMeteor(position: Vector3, kinds: { [string]: boolean }?): Vector3?
	local nearest: Vector3? = nil
	local best = math.huge
	for _, meteor in landedMeteors() do
		local distance = surfaceDistance(meteor, position)
		local wanted = if kinds then kinds[meteor:GetAttribute("Kind") :: string] == true else not isGiant(meteor)
		if wanted and distance < best and canMine(meteor) then
			nearest, best = meteor.Position, distance
		end
	end
	return nearest
end

-- Sends the beam to this place instead of the nearest meteor. nil = back to normal.
function MiningController.setGuide(place: Vector3?)
	guide = place
end

-- While on, a ring shows where to press whenever there is a meteor in reach.
function MiningController.setTeaching(on: boolean)
	teaching = on
end

local function hint(text: string)
	-- Avoid spamming the same hint while the button is held.
	local now = os.clock()
	if now - lastHint > 2 then
		lastHint = now
		HudController.notify(text, "info")
	end
end

-- Sends one mine request if the cooldown has passed. `meteorId` nil = nearest.
-- `quiet` leaves out the hints, for Auto Mine.
local function requestMine(meteorId: string?, quiet: boolean?)
	local now = os.clock()
	if now - lastRequest < cooldown() or Ui.isFocused() then
		return
	end

	local root = getRoot()
	if root == nil then
		return
	end

	-- Quick local check so players get instant feedback. The server checks again.
	-- Also finds the meteor you'll hit (the nearest one when none was tapped),
	-- so your character can turn to face it.
	local target: BasePart? = nil
	local targetDistance = math.huge
	for _, meteor in landedMeteors() do
		local matches = if meteorId then meteor:GetAttribute("MeteorId") == meteorId else canMine(meteor)
		local distance = surfaceDistance(meteor, root.Position)
		if matches and distance <= Config.Mining.Range and distance < targetDistance then
			target = meteor
			targetDistance = distance
		end
	end
	if isFull() and not (target and isGiant(target)) then
		if not quiet then
			hint("Backpack full! Follow the beam to your base or a beacon.")
		end
		return
	end
	if target == nil then
		if not quiet then
			hint(if meteorId then "Get closer to that meteor!" else "No meteor in reach. Follow the beam!")
		end
		return
	end

	if not canMine(target) then
		local ore = Planet.ore(target:GetAttribute("Ore"))
		local needed = Pickaxes.get(if ore then ore.Pickaxe else Config.Weather.Obsidian.Pickaxe)
		hint(
			`{if ore then ore.DisplayName else "Obsidian"} is too hard! You need the {if needed
				then needed.DisplayName
				else "right pickaxe"} or better.`
		)
		return
	end

	lastRequest = now
	Remotes.get().Mine:FireServer(meteorId)
	-- Start the swing now instead of waiting for the server, so it feels instant.
	SwingController.playLocal(target.Position)
end

-- One swing at the nearest meteor, if there is one in reach (the Auto Mine pass).
function MiningController.autoMine()
	requestMine(nil, true)
end

local function meteorAtScreenPoint(screenPoint: Vector2): string?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	-- Input positions start under Roblox's top bar, as ScreenPointToRay expects.
	local ray = camera:ScreenPointToRay(screenPoint.X, screenPoint.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if result then
		local id = result.Instance:GetAttribute("MeteorId")
		if typeof(id) == "string" then
			return id
		end
	end
	return nil
end

local function isStanding(meteorId: string): boolean
	for _, meteor in landedMeteors() do
		if meteor:GetAttribute("MeteorId") == meteorId then
			return true
		end
	end
	return false
end

-- A gold ring that keeps growing out of its middle.
local function pulse(ring: Frame, from: UDim2, to: UDim2)
	ring.Size = from
	TweenService:Create(ring, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1), { Size = to })
		:Play()
end

local function buildMark()
	local board = Instance.new("BillboardGui")
	board.Name = "MineMark"
	board.Size = UDim2.fromOffset(200, 200)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.ResetOnSpawn = false
	board.Enabled = false
	board.Parent = player:WaitForChild("PlayerGui")
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.BackgroundTransparency = 1
	ring.Parent = board
	Ui.corner(ring, 100)
	Ui.stroke(ring, Ui.Colors.Gold, 6)
	pulse(ring, UDim2.fromOffset(70, 70), UDim2.fromOffset(130, 130))
	markText = Ui.label({
		Name = "Text",
		Text = "",
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = board,
	})
	mineMark = board
end

local function buildMineButton()
	local screen = Ui.getScreen()
	-- Sits above the mobile jump button, in easy reach of the right thumb.
	local button = Ui.button({
		Quiet = true,
		Name = "MineButton",
		Text = "MINE",
		Size = UDim2.fromOffset(108, 108),
		Position = UDim2.new(1, -24, 1, -190),
		AnchorPoint = Vector2.new(1, 1),
		Color = Color3.fromRGB(255, 134, 40),
		Parent = screen,
	})
	Ui.corner(button, 54)
	Ui.stroke(button, Ui.Colors.Outline, 4)
	-- A pickaxe above the word. Places inside a button count from its padding.
	local padding = button:FindFirstChildOfClass("UIPadding")
	if padding then
		padding.PaddingTop = UDim.new(0.52, 0)
		padding.PaddingBottom = UDim.new(0.2, 0)
	end
	Ui.pickIcon({
		Size = 48,
		Position = UDim2.fromScale(0.5, -0.62),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = button,
	})

	-- The ring that shows a new player where to press.
	local ring = Instance.new("Frame")
	ring.Name = "MineRing"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.new(1, -78, 1, -244) -- the middle of the button
	ring.BackgroundTransparency = 1
	ring.Visible = false
	ring.Parent = screen
	Ui.corner(ring, 90)
	Ui.stroke(ring, Ui.Colors.Gold, 6)
	pulse(ring, UDim2.fromOffset(108, 108), UDim2.fromOffset(152, 152))
	mineRing = ring
	Ui.onTouch(function(on)
		touching = on
		button.Visible = on
	end)

	-- What is being held down right now: a finger on the button, the mouse button, E or R2.
	local held: InputObject? = nil
	local presses = 0
	local function letGo()
		held = nil
		presses += 1 -- ends the loop of the last press
	end
	-- `meteorId`: the meteor to mine until it is gone, then the nearest one.
	-- `clicked`: a click can be meant for anything, so away from meteors it says nothing.
	local function hold(input: InputObject, meteorId: string?, clicked: boolean?)
		letGo()
		held = input
		local press = presses
		task.spawn(function()
			local id = meteorId
			while presses == press do
				if id and not isStanding(id) then
					id = nil
				end
				requestMine(id, clicked and id == nil and not inReach)
				task.wait(0.05)
			end
		end)
	end

	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			hold(input)
		end
	end)
	-- Keyboard players can also hold E, and gamepad players the right trigger.
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return -- the click or tap hit a button
		end
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonR2 then
			hold(input)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			hold(input, meteorAtScreenPoint(Vector2.new(input.Position.X, input.Position.Y)), true)
		elseif input.UserInputType == Enum.UserInputType.Touch then
			-- One swing: a finger on the world is mostly there to turn the camera.
			local id = meteorAtScreenPoint(Vector2.new(input.Position.X, input.Position.Y))
			if id then
				requestMine(id)
			end
		end
	end)
	-- Heard for the whole screen, so sliding off the button before letting go also stops.
	UserInputService.InputEnded:Connect(function(input)
		if held == nil then
			return
		end
		-- Another finger can lift while this one keeps mining.
		local touch = input.UserInputType == Enum.UserInputType.Touch
		local same = input.UserInputType == held.UserInputType and input.KeyCode == held.KeyCode
		if input == held or (same and not touch) then
			letGo()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(letGo)
end

local function buildGuideBeam()
	local beam = Instance.new("Beam")
	beam.Name = "GuideBeam"
	beam.FaceCamera = true
	beam.Width0 = 0.6
	beam.Width1 = 0.6
	beam.LightEmission = 1
	beam.Transparency = NumberSequence.new(0.3, 0.8)
	beam.Segments = 1
	beam.Enabled = false

	local targetAttachment = Instance.new("Attachment")
	targetAttachment.Name = "GuideTarget"
	targetAttachment.Parent = Workspace.Terrain
	beam.Attachment1 = targetAttachment
	beam.Parent = Workspace.Terrain

	local function myPad(): BasePart?
		local index = player:GetAttribute("PlotIndex")
		local map = Workspace:FindFirstChild("Map")
		local plots = map and map:FindFirstChild("Plots")
		local plot = plots and typeof(index) == "number" and plots:FindFirstChild("Plot" .. index)
		local pad = plot and plot:FindFirstChild("DepositPad")
		return if pad and pad:IsA("BasePart") then pad else nil
	end

	-- Closest place to drop ore: your own pad or any beacon.
	local function nearestDropOff(from: Vector3): Vector3?
		local best: Vector3? = nil
		local bestDistance = math.huge
		local function consider(part: Instance?)
			if part and part:IsA("BasePart") and Planet.sameWorld(part.Position, from) then
				local distance = (part.Position - from).Magnitude
				if distance < bestDistance then
					best = part.Position
					bestDistance = distance
				end
			end
		end
		consider(myPad())
		local map = Workspace:FindFirstChild("Map")
		local beacons = map and map:FindFirstChild("Beacons")
		if beacons then
			for _, beacon in beacons:GetChildren() do
				local pad = beacon:FindFirstChild("Pad")
				-- Only beacons you've unlocked count.
				if pad and pad:IsA("BasePart") and BeaconController.isUnlocked(pad) then
					consider(pad)
				end
			end
		end
		local planet = map and map:FindFirstChild("Planet")
		local cargo = planet and planet:FindFirstChild("CargoPads")
		if cargo then
			for _, model in cargo:GetChildren() do
				consider(model:FindFirstChild("Pad"))
			end
		end
		return best
	end

	task.spawn(function()
		while true do
			task.wait(0.2)
			local root = getRoot()
			local rootAttachment = root and root:FindFirstChild("RootAttachment")
			if root == nil or rootAttachment == nil or not rootAttachment:IsA("Attachment") then
				beam.Enabled = false
				continue
			end
			beam.Attachment0 = rootAttachment

			local target: Vector3? = nil
			local guided = guide
			local atGiant = false
			local closest: BasePart? = nil
			local closestDistance = Config.Mining.Range
			for _, meteor in landedMeteors() do
				local distance = surfaceDistance(meteor, root.Position)
				if distance <= Config.Mining.Range then
					atGiant = atGiant or isGiant(meteor)
					if distance <= closestDistance and canMine(meteor) then
						closest, closestDistance = meteor, distance
					end
				end
			end
			inReach = closest ~= nil
			local show = teaching and inReach and not isFull()
			local ring = mineRing
			if ring then
				ring.Visible = show and touching
			end
			local mark, words = mineMark, markText
			if mark and words then
				mark.Enabled = show and not touching and not Ui.isFocused()
				if closest then
					mark.Adornee = closest
				end
				local gamepad = string.find(UserInputService:GetLastInputType().Name, "Gamepad") ~= nil
				words.Text = if gamepad then "Hold R2" else "Hold click"
			end
			if atGiant then
				target = nil -- busy with the giant: no beam pulling you away
			elseif guided then
				local away = (guided - root.Position) * Vector3.new(1, 0, 1)
				target = if away.Magnitude > Config.FirstSteps.GuideDistance then guided else nil
				beam.Color = ColorSequence.new(Color3.fromRGB(255, 200, 60))
			elseif isFull() then
				target = nearestDropOff(root.Position)
				beam.Color = ColorSequence.new(Color3.fromRGB(255, 200, 60))
			else
				local best: BasePart? = nil
				local bestDistance = math.huge
				for _, meteor in landedMeteors() do
					local distance = surfaceDistance(meteor, root.Position)
					if distance < bestDistance and canMine(meteor) and not isGiant(meteor) then
						best = meteor
						bestDistance = distance
					end
				end
				-- Hide the beam once you are already next to the meteor.
				if best and bestDistance > Config.Mining.Range then
					target = best.Position
				end
				beam.Color = ColorSequence.new(Color3.fromRGB(200, 120, 255))
			end

			if target then
				targetAttachment.WorldPosition = target
				beam.Enabled = true
			else
				beam.Enabled = false
			end
		end
	end)
end

function MiningController.init()
	buildMark()
	buildMineButton()
	buildGuideBeam()
end

return MiningController
