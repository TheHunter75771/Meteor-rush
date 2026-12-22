--!strict
--[[
	RocketController: draws this player's own rocket at the shared launch site.

	The server keeps one model per group (Shared/Rocket) in
	ReplicatedStorage.RocketSite, already at its place. This copies the ones the
	player has built into the world. A new one is lowered from above, and parts
	that move from their stand to the pad are lowered in turn.

	It also fills in the signs and colors of the step-on buttons.

	Only for show: RocketService on the server decides what is built.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Rocket = require(ReplicatedStorage.Shared.Rocket)
local FlyIn = require(script.Parent.Parent.FlyIn)

local player = Players.LocalPlayer
local tuning = Config.Rocket

local RocketController = {}

local GREEN = Color3.fromRGB(75, 225, 95)
local RED = Color3.fromRGB(235, 75, 65)
local GRAY = Color3.fromRGB(92, 96, 106)
local BLUE = Color3.fromRGB(80, 160, 235)
local GOLD = Color3.fromRGB(255, 205, 80)
local PALE = Color3.fromRGB(196, 202, 214)

local shown: { [string]: Model } = {} -- group name -> this player's copy
local folder: Folder

-- 12500 -> "12,500"
local function commas(n: number): string
	local text = tostring(math.floor(n))
	while true do
		local changed, count = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
		text = changed
		if count == 0 then
			return text
		end
	end
end

-- Lowering a new piece --------------------------------------------------------------

local function playSound(position: Vector3, id: string, volume: number, speed: number)
	local spot = Instance.new("Attachment")
	spot.WorldPosition = position
	spot.Parent = Workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = speed
	sound.RollOffMinDistance = 40
	sound.RollOffMaxDistance = 320
	sound.Parent = spot
	sound:Play()
	Debris:AddItem(spot, 5)
end

local function dust(at: CFrame, size: Vector3)
	local ground = Instance.new("Part")
	ground.Name = "BuildDust"
	ground.Anchored = true
	ground.CanCollide = false
	ground.CanQuery = false
	ground.CanTouch = false
	ground.Transparency = 1
	ground.Size = Vector3.new(math.clamp(size.X, 4, 50), 1, math.clamp(size.Z, 4, 50))
	ground.CFrame = at
	local puff = Instance.new("ParticleEmitter")
	puff.Texture = "rbxasset://textures/particles/explosion01_smoke_main.dds"
	puff.Color = ColorSequence.new(Color3.fromRGB(196, 184, 164))
	puff.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 9) })
	puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	puff.Lifetime = NumberRange.new(1, 2)
	puff.Speed = NumberRange.new(3, 8)
	puff.SpreadAngle = Vector2.new(80, 80)
	puff.Drag = 2
	puff.LightInfluence = 1
	puff.Rate = 0
	puff.Parent = ground
	ground.Parent = Workspace
	puff:Emit(math.clamp(math.floor(ground.Size.X * ground.Size.Z / 30), 14, 60))
	Debris:AddItem(ground, 4)
end

local function lower(model: Model)
	local parts: { BasePart } = {}
	local homes: { CFrame } = {}
	local touchable: { BasePart } = {}
	local waiting: { () -> () } = {} -- shows the signs again
	for _, thing in model:GetDescendants() do
		local show = FlyIn.holdBack(thing)
		if show then
			table.insert(waiting, show)
		end
		if thing:IsA("BasePart") then
			thing.LocalTransparencyModifier = 1
			table.insert(parts, thing)
			table.insert(homes, thing.CFrame)
			if thing.CanCollide then
				table.insert(touchable, thing)
				thing.CanCollide = false -- so nobody is pushed down by it
			end
		end
	end
	local frames = table.create(#parts, CFrame.identity)
	local function moveTo(height: number)
		for i, home in homes do
			frames[i] = home + Vector3.new(0, height, 0)
		end
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	moveTo(tuning.LowerHeight)
	model.Parent = folder
	local box, size = model:GetBoundingBox()
	local foot = box.Position - Vector3.new(0, size.Y / 2 + tuning.LowerHeight, 0)
	playSound(foot, Config.Sounds.BuildClank, 0.8, 0.5)

	local started = os.clock()
	local step: RBXScriptConnection
	step = RunService.Heartbeat:Connect(function()
		if model.Parent == nil then
			step:Disconnect()
			return
		end
		local t = math.clamp((os.clock() - started) / tuning.LowerTime, 0, 1)
		local eased = TweenService:GetValue(t, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut)
		moveTo((1 - eased) * tuning.LowerHeight)
		local modifier = FlyIn.fade(t)
		for _, part in parts do
			FlyIn.show(part, modifier)
		end
		if t >= 1 then
			step:Disconnect()
			for _, part in touchable do
				part.CanCollide = true
			end
			for _, show in waiting do
				show()
			end
			dust(CFrame.new(foot), size)
			playSound(foot, Config.Sounds.BuildThud, 0.8, 0.45)
			playSound(foot, Config.Sounds.BuildClank, 0.9, 0.7)
		end
	end)
end

-- What stands on the site --------------------------------------------------------------

local landed: { [string]: boolean } = {} -- groups to put back without lowering them
local first = true
local held = false -- a launch is on (LaunchController), which draws the rocket itself
local function refresh(site: Instance)
	if held then
		return
	end
	local wanted = Rocket.groups(Rocket.unpack(player:GetAttribute("RocketOwned")))
	for name, model in shown do
		if not wanted[name] then
			model:Destroy()
			shown[name] = nil
		end
	end
	local turn = 0
	for _, name in Rocket.Groups do
		if not wanted[name] or shown[name] then
			continue
		end
		local original = site:WaitForChild(name, 30)
		if original == nil then
			warn(`[Rocket] {name} never arrived from the server`)
			continue
		end
		local copy = original:Clone() :: Model
		shown[name] = copy
		if first or name == "Ruin" or landed[name] then
			copy.Parent = folder
			continue
		end
		task.delay(turn * tuning.LowerGap, function()
			if shown[name] == copy then
				lower(copy)
			end
		end)
		turn += 1
	end
	first = false
	table.clear(landed)
end

-- Groups a launch draws for itself, because they move.
local MOVING = { "Tower", "Umbilicals", table.unpack(Rocket.Flying) }

-- Steps aside for a launch: takes down what the launch draws, and what isn't there
-- once a rocket is finished. Returns the groups that still stand.
function RocketController.hold(): { [string]: boolean }
	held = true
	local complete: Rocket.Owned = {}
	for _, piece in tuning.Pieces do
		complete[piece.Id] = true
	end
	local finished = Rocket.groups(complete)
	local standing: { [string]: boolean } = {}
	for name, model in shown do
		if finished[name] and not table.find(MOVING, name) then
			standing[name] = true
		else
			model:Destroy()
			shown[name] = nil
		end
	end
	return standing
end

-- After a launch: a new rocket is lowered onto the pad, everything else is back at once.
function RocketController.release()
	held = false
	for _, name in Rocket.Groups do
		if not table.find(Rocket.Flying, name) then
			landed[name] = true
		end
	end
	local site = ReplicatedStorage:FindFirstChild("RocketSite")
	if site then
		refresh(site)
	end
end

-- Signs and buttons ---------------------------------------------------------------------

local function setText(gui: Instance?, name: string, text: string, color: Color3?)
	local label = gui and gui:FindFirstChild(name)
	if label and label:IsA("TextLabel") then
		label.Text = text
		if color then
			label.TextColor3 = color
		end
	end
end

-- The parts of the site that show something. Looked up only when the site changes,
-- because the signs are written again every time the player earns Coins.
local function findSigns(launchSite: Instance): { BasePart }
	local list: { BasePart } = {}
	for _, thing in launchSite:GetDescendants() do
		if
			thing:IsA("BasePart")
			and (
				thing:GetAttribute("RocketGate")
				or thing:GetAttribute("RocketPiece")
				or thing:GetAttribute("RocketSign")
			)
		then
			table.insert(list, thing)
		end
	end
	return list
end

local function refreshSigns(signs: { BasePart })
	local owned = Rocket.unpack(player:GetAttribute("RocketOwned"))
	local open = Rocket.unpack(player:GetAttribute("RocketOpen"))
	local rebirths = player:GetAttribute("RocketRebirths")
	local rebirthsLeft = if typeof(rebirths) == "number" then rebirths else 0
	local free = player:GetAttribute("RocketFree") == true
	local coins = player:GetAttribute("Coins")
	local purse = if typeof(coins) == "number" then coins else 0
	for _, thing in signs do
		if thing:GetAttribute("RocketGate") then
			local done = Rocket.count(owned)
			local text = if Rocket.isComplete(owned)
				then "ROCKET READY FOR LAUNCH DAY"
				else `{done} OF {#Config.Rocket.Pieces} BUILT. FINISH IT FOR A SKIN`
			setText(thing:FindFirstChild("Display"), "Progress", text)
			continue
		end
		local id = thing:GetAttribute("RocketPiece") or thing:GetAttribute("RocketSign")
		local piece = if typeof(id) == "string" then Rocket.get(id) else nil
		if piece == nil then
			continue
		end
		local price = if free then 0 else piece.Price
		local cost = if price == 0 then "FREE" else commas(price)
		if thing:GetAttribute("RocketPiece") then
			local color = BLUE
			local text = "BUILT"
			if not owned[piece.Id] then
				color = if not open[piece.Id] then GRAY elseif purse >= price then GREEN else RED
				text = if open[piece.Id] then cost else "LOCKED"
			end
			thing.Color = color
			setText(thing:FindFirstChild("Paint"), "Price", text)
		else
			local gui = thing:FindFirstChild("Display")
			if owned[piece.Id] then
				setText(gui, "Status", "Yours for good", PALE)
				setText(gui, "Price", "BUILT", BLUE)
			elseif open[piece.Id] then
				setText(gui, "Status", "Step on the button to build", PALE)
				setText(gui, "Price", if price == 0 then "FREE" else `{cost} COINS`, GOLD)
			else
				local need = if rebirthsLeft > 0
					then `Rebirth {rebirthsLeft} more {if rebirthsLeft == 1 then "time" else "times"}`
					else `Finish {piece.Giver}'s quests`
				setText(gui, "Status", need, GOLD)
				setText(gui, "Price", `{cost} COINS`, GRAY)
			end
		end
	end
end

-- Small movements: blinking lamps, the turning dish and star chart -------------------------

local function animate()
	local blinking: { BasePart } = {}
	local turning: { { part: BasePart, pivot: CFrame, offset: CFrame } } = {}
	local function found(thing: Instance)
		if not thing:IsA("BasePart") then
			return
		end
		if thing:GetAttribute("Blink") then
			table.insert(blinking, thing)
		end
		local pivot = thing:GetAttribute("TurnAround")
		if typeof(pivot) == "CFrame" then
			-- Copies arrive high up while they are lowered, so wait for them to land.
			task.delay(tuning.LowerTime + 0.5, function()
				if thing.Parent then
					table.insert(turning, { part = thing, pivot = pivot, offset = pivot:ToObjectSpace(thing.CFrame) })
				end
			end)
		end
	end
	folder.DescendantAdded:Connect(found)
	for _, thing in folder:GetDescendants() do
		found(thing)
	end
	folder.DescendantRemoving:Connect(function(thing)
		local i = table.find(blinking, thing :: any)
		if i then
			table.remove(blinking, i)
		end
		for k = #turning, 1, -1 do
			if turning[k].part == thing then
				table.remove(turning, k)
			end
		end
	end)

	local lit = true
	RunService.Heartbeat:Connect(function()
		local camera = Workspace.CurrentCamera
		local anything = blinking[1] or (turning[1] and turning[1].part)
		if camera == nil or anything == nil then
			return
		end
		if (anything.Position - camera.CFrame.Position).Magnitude > tuning.ViewDistance then
			return
		end
		local now = os.clock()
		local on = now % 1.8 < 0.9
		if on ~= lit then
			lit = on
			for _, lamp in blinking do
				lamp.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
				local light = lamp:FindFirstChildOfClass("PointLight")
				if light then
					light.Enabled = on
				end
			end
		end
		for _, item in turning do
			item.part.CFrame = item.pivot * CFrame.Angles(0, now * 0.25, 0) * item.offset
		end
	end)
end

local function start()
	local launchSite = Workspace:WaitForChild("Map"):WaitForChild("LaunchSite", 60)
	local site = ReplicatedStorage:WaitForChild("RocketSite", 60)
	if launchSite == nil or site == nil then
		return -- this world has no launch site
	end
	folder = Instance.new("Folder")
	folder.Name = "MyRocket"
	folder.Parent = Workspace
	animate()

	local found = findSigns(launchSite)
	local function signs()
		refreshSigns(found)
	end
	for _, name in { "RocketOwned", "RocketOpen", "RocketRebirths", "RocketFree", "Coins" } do
		player:GetAttributeChangedSignal(name):Connect(signs)
	end
	player:GetAttributeChangedSignal("RocketOwned"):Connect(function()
		refresh(site)
	end)
	refresh(site)
	signs()
	-- A sign can arrive a moment after its folder.
	local waiting = false
	launchSite.DescendantAdded:Connect(function()
		if not waiting then
			waiting = true
			task.delay(0.5, function()
				waiting = false
				found = findSigns(launchSite)
				signs()
			end)
		end
	end)
end

function RocketController.init()
	task.spawn(start)
end

return RocketController
