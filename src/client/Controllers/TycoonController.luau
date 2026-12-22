--!strict
--[[
	TycoonController: the look of buying things for your refinery.

	- Buttons on your own plot (and your lot on the planet) are green when you can afford them and red when
	  you can't. Buttons on other plots stay gray.
	- Something that was just bought flies in see-through and turns solid as it lands,
	  with dust and a soft knock. If
	  it is yours, you hear the purchase sound too.

	Only for show: TycoonService on the server decides what is bought.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local BuySound = require(script.Parent.Parent.BuySound)
local FlyIn = require(script.Parent.Parent.FlyIn)

local player = Players.LocalPlayer

local TycoonController = {}

local GREEN = Color3.fromRGB(75, 225, 95)
local RED = Color3.fromRGB(235, 75, 65)
local GRAY = Color3.fromRGB(92, 96, 106)
local BUTTON_TAG = "TycoonButton"

-- Parts with these tags are moved by BeltController or TempleController, so they fade in where
-- they are instead of flying.
local MOVING_TAGS = { "RefinerySpin", "RefineryGlide", "RefineryWork", "TempleMove" }

-- Buttons ------------------------------------------------------------------------

local function colorButton(button: Instance)
	if not button:IsA("BasePart") then
		return
	end
	local plot = button:FindFirstAncestorOfClass("Model")
	local mine = plot ~= nil and plot:GetAttribute("Index") == player:GetAttribute("PlotIndex")
	local price = button:GetAttribute("Price")
	local coins = player:GetAttribute("Coins")
	local color = GRAY
	if mine and typeof(price) == "number" and typeof(coins) == "number" then
		color = if coins >= price then GREEN else RED
	end
	if button.Color ~= color then
		button.Color = color
	end
end

local function colorButtons()
	for _, button in CollectionService:GetTagged(BUTTON_TAG) do
		colorButton(button)
	end
end

-- Flying into place ------------------------------------------------------------

type Falling = {
	part: BasePart,
	home: CFrame,
	from: Vector3, -- where it starts, from its place
	tilt: Vector3,
	delay: number,
	collides: boolean,
}

-- A cloud of dust along the ground under a box of this size.
local function puff(center: CFrame, size: Vector3)
	local ground = Instance.new("Part")
	ground.Name = "BuildDust"
	ground.Anchored = true
	ground.CanCollide = false
	ground.CanQuery = false
	ground.CanTouch = false
	ground.Transparency = 1
	ground.Size = Vector3.new(math.clamp(size.X, 4, 110), 1, math.clamp(size.Z, 4, 170))
	ground.CFrame = center * CFrame.new(0, 0.5, 0)
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/explosion01_smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(190, 182, 170))
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2),
		NumberSequenceKeypoint.new(1, 6),
	})
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Lifetime = NumberRange.new(0.8, 1.6)
	dust.Speed = NumberRange.new(2, 6)
	dust.SpreadAngle = Vector2.new(70, 70)
	dust.Drag = 2
	dust.LightInfluence = 1
	dust.Rate = 0
	dust.Parent = ground
	ground.Parent = Workspace
	dust:Emit(math.clamp(math.floor(ground.Size.X * ground.Size.Z / 40), 16, 120))
	Debris:AddItem(ground, 3)
end

local function dropIn(group: Instance)
	local plot = group:FindFirstAncestorOfClass("Model")
	local floor = plot and plot:FindFirstChild("Floor")
	if floor == nil or not floor:IsA("BasePart") then
		return
	end
	if plot and plot:GetAttribute("Index") == player:GetAttribute("PlotIndex") then
		BuySound.bought()
	end
	local camera = Workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - floor.Position).Magnitude else 0
	if group:GetAttribute("Inside") == true and distance > Config.Refinery.InteriorViewDistance - 40 then
		return -- BeltController hides or is about to hide it from here
	end
	local tuning = Config.Building
	local falling: { Falling } = {}
	local hidden: { BasePart } = {}
	local waiting: { () -> () } = {} -- shows the signs again
	local low: Vector3 = Vector3.one * math.huge
	local high: Vector3 = Vector3.one * -math.huge
	for _, thing in group:GetDescendants() do
		if thing:IsA("BasePart") then
			local at = floor.CFrame:PointToObjectSpace(thing.Position)
			low = low:Min(at)
			high = high:Max(at)
		end
	end

	local function take(thing: Instance)
		local show = FlyIn.holdBack(thing)
		if show then
			table.insert(waiting, show)
		end
		if not thing:IsA("BasePart") then
			return
		end
		for _, tag in MOVING_TAGS do
			if thing:HasTag(tag) then
				thing.LocalTransparencyModifier = 1
				table.insert(hidden, thing)
				return
			end
		end
		local at = floor.CFrame:PointToObjectSpace(thing.Position)
		low = low:Min(at)
		high = high:Max(at)
		-- What is low lands first, so it looks built from the ground up.
		local delay = math.clamp(at.Y / 42, 0, 1) * tuning.DropSpread + math.random() * 0.12
		-- It comes from above and from its own side of the piece, a little tilted.
		-- Long sheets tilt less, so their ends don't swing through everything.
		local middle = (low + high) / 2
		local out = Vector3.new(at.X - middle.X, 0, at.Z - middle.Z)
		local angle = math.random() * math.pi * 2
		out = if out.Magnitude > 0.5 then out.Unit else Vector3.new(math.cos(angle), 0, math.sin(angle))
		local from = floor.CFrame:VectorToWorldSpace(out * tuning.DropSide + Vector3.new(0, tuning.DropHeight, 0))
		local most = math.min(0.6, 5 / thing.Size.Magnitude)
		local tilt = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * most
		table.insert(falling, {
			part = thing,
			home = thing.CFrame,
			from = from,
			tilt = tilt,
			delay = delay,
			collides = thing.CanCollide,
		})
		thing.CanCollide = false
		thing.LocalTransparencyModifier = 1
		thing.CFrame = thing.CFrame + from
	end
	for _, thing in group:GetDescendants() do
		take(thing)
	end
	-- A big piece can reach this device in several batches.
	local late = group.DescendantAdded:Connect(take)

	local started = os.clock()
	local total = tuning.DropSpread + 0.12 + tuning.DropTime
	local step: RBXScriptConnection
	step = RunService.Heartbeat:Connect(function()
		local now = os.clock() - started
		local finished = now > total + 0.2
		local parts: { BasePart } = {}
		local cframes: { CFrame } = {}
		for _, item in falling do
			local t = if finished then 1 else math.clamp((now - item.delay) / tuning.DropTime, 0, 1)
			local left = (1 - t) ^ 3 -- fast at first, then it eases into place
			local tilt = item.tilt * left
			table.insert(parts, item.part)
			table.insert(cframes, (item.home + item.from * left) * CFrame.fromEulerAnglesXYZ(tilt.X, tilt.Y, tilt.Z))
			FlyIn.show(item.part, FlyIn.fade(t))
		end
		if #parts > 0 then
			Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end
		-- Parts that another script moves can't fly, so they turn solid with the last ones.
		local shown = math.clamp((now - tuning.DropSpread) / tuning.DropTime, 0, 1)
		for _, part in hidden do
			FlyIn.show(part, if finished then 0 else FlyIn.fade(shown))
		end
		if finished then
			step:Disconnect()
			late:Disconnect()
			for _, item in falling do
				item.part.CanCollide = item.collides
			end
			for _, show in waiting do
				show()
			end
		end
	end)

	task.delay(tuning.DropTime * 0.75, function()
		if #falling == 0 then
			return
		end
		local middle = (low + high) / 2
		local spot = floor.CFrame * CFrame.new(middle.X, floor.Size.Y / 2, middle.Z)
		puff(spot, high - low)
		BuySound.landed(spot.Position, 260)
	end)
end

function TycoonController.init()
	for _, button in CollectionService:GetTagged(BUTTON_TAG) do
		colorButton(button)
	end
	CollectionService:GetInstanceAddedSignal(BUTTON_TAG):Connect(colorButton)
	player:GetAttributeChangedSignal("Coins"):Connect(colorButtons)
	player:GetAttributeChangedSignal("PlotIndex"):Connect(colorButtons)

	local map = Workspace:WaitForChild("Map")
	local function watch(plot: Instance, names: { string })
		for _, name in names do
			plot:WaitForChild(name).ChildAdded:Connect(function(group)
				if group:GetAttribute("Fresh") == true then
					dropIn(group)
				end
			end)
		end
	end
	local function watchAll(folder: Instance, names: { string })
		for _, plot in folder:GetChildren() do
			task.spawn(watch, plot, names)
		end
		folder.ChildAdded:Connect(function(plot)
			watch(plot, names)
		end)
	end
	watchAll(map:WaitForChild("Plots"), { "Building", "Machines", "DroneBay" })
	-- The lots on the planet, which is built later or not at all.
	task.spawn(function()
		local planet = map:WaitForChild("Planet", math.huge) :: Instance
		watchAll(planet:WaitForChild("Temples", math.huge) :: Instance, { "Building", "Machines" })
	end)
end

return TycoonController
