--!strict
--[[
	BeltController: brings the refineries to life on this device.

	- Ore flies into the hopper when a player drops it off (or falls through
	  the portal when it was sent by a beacon).
	- Chunks ride the belt through the machines while the refinery works.
	- Rollers, fans and flywheels turn, and the hopper shows how full it is.
	- Only the owner sees the "Upgrade" prompts on their machines.

	All of this is for show. The server counts the ore and pays the Coins; it
	only tells clients the numbers (attributes on each plot). Refineries far
	from the camera are skipped to keep phones fast.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)

local player = Players.LocalPlayer

local BeltController = {}

local ORE_COLOR = Color3.fromRGB(150, 90, 215)
local CLEAT_COLOR = Color3.fromRGB(62, 62, 72)
local CLEAT_GAP = 5 -- studs between the ridges on the belt
local FLIGHT_TIME = 0.7 -- seconds for ore to fly from the pad to the hopper
local FLIGHT_HEIGHT = 7
local STORE = CFrame.new(0, -500, 0) -- where unused parts wait

type Chunk = { part: Part, z: number, x: number, turn: CFrame, stage: number }
type Flight = { part: Part, from: Vector3, to: Vector3, startsAt: number, arc: number }

-- What ore turns into as it passes each machine, in belt order.
type Stage = { z: number, size: Vector3, color: Color3, material: Enum.Material, turn: CFrame? }
local STAGES: { Stage } = {
	{ z = math.huge, size = Vector3.zero, color = ORE_COLOR, material = Enum.Material.Slate }, -- raw
	{
		z = Layout.CrusherZ,
		size = Vector3.new(1, 0.85, 0.95),
		color = Color3.fromRGB(205, 150, 255),
		material = Enum.Material.Neon,
	},
	{ -- glowing ingot, lying flat across the belt
		z = Layout.SmelterZ,
		size = Vector3.new(1.9, 0.65, 0.9),
		color = Color3.fromRGB(255, 170, 60),
		material = Enum.Material.Neon,
		turn = CFrame.new(),
	},
	{ -- polished gem, standing on a corner (only once the Polisher is bought)
		z = Layout.PolisherZ,
		size = Vector3.new(1, 1, 1),
		color = Color3.fromRGB(110, 235, 220),
		material = Enum.Material.Neon,
		turn = CFrame.Angles(math.rad(45), 0, math.rad(35)),
	},
}

-- Everything being animated for one nearby plot.
type View = {
	plot: Model,
	base: CFrame,
	folder: Folder,
	cleats: { Part },
	cleatOffset: number,
	chunks: { Chunk },
	flights: { Flight },
	spare: { Part },
	untilNext: number,
	running: boolean,
	deposit: RBXScriptConnection,
}

local views: { [Model]: View } = {}
local effectsFolder: Folder

-- Moving parts of the machines: part -> how it turns.
type Spinner = { pivot: CFrame, offset: CFrame, speed: number, plot: Model? }
local spinners: { [BasePart]: Spinner } = {}
local spinAngle = 0

-- Parts that slide back and forth, like the crane.
type Glider = { base: CFrame, offset: CFrame, reach: Vector3, time: Vector3, plot: Model? }
local gliders: { [BasePart]: Glider } = {}

local function numberOf(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function newPart(name: string, size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = material
	p.CFrame = STORE
	p.Parent = parent
	return p
end

-- Ore parts are reused, so a busy belt doesn't keep making new ones.
local function takePart(view: View): Part
	local p = table.remove(view.spare)
	if p == nil then
		p = newPart("BeltOre", Vector3.one, ORE_COLOR, Enum.Material.Slate, view.folder)
	end
	assert(p, "part")
	p.Size = Vector3.new(1.5, 1.3, 1.4) * (0.8 + math.random() * 0.45)
	p.Color = ORE_COLOR
	p.Material = Enum.Material.Slate
	return p
end

local function givePart(view: View, p: Part)
	p.CFrame = STORE
	table.insert(view.spare, p)
end

local function randomTurn(): CFrame
	return CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
end

-- Deposits ---------------------------------------------------------------------

local function throwOre(view: View)
	local byBeacon = view.plot:GetAttribute("DepositByBeacon") == true
	local amount = numberOf(view.plot, "DepositAmount")
	local count = math.clamp(math.ceil(amount / 3), 1, Config.Refinery.DepositChunks)
	local now = os.clock()
	for i = 1, count do
		local from = if byBeacon
			then view.base * Vector3.new(
				math.random(-20, 20) / 10,
				Layout.PortalY,
				Layout.HopperZ + math.random(-20, 20) / 10
			)
			else view.base * Vector3.new(math.random(-40, 40) / 10, 3, Layout.PadZ + math.random(-20, 20) / 10)
		table.insert(view.flights, {
			part = takePart(view),
			from = from,
			to = view.base * Vector3.new(math.random(-15, 15) / 10, Layout.HopperMouthY - 2, Layout.HopperZ),
			startsAt = now + i * 0.06,
			arc = if byBeacon then 0 else FLIGHT_HEIGHT,
		})
	end
end

-- Views ------------------------------------------------------------------------

local function openView(plot: Model, floor: BasePart)
	local folder = Instance.new("Folder")
	folder.Name = "Belt" .. plot.Name
	folder.Parent = effectsFolder

	local cleats: { Part } = {}
	local length = Layout.BeltStartZ - Layout.BeltEndZ
	for _ = 1, math.floor(length / CLEAT_GAP) do
		table.insert(
			cleats,
			newPart(
				"Cleat",
				Vector3.new(Layout.BeltWidth - 0.4, 0.16, 0.5),
				CLEAT_COLOR,
				Enum.Material.SmoothPlastic,
				folder
			)
		)
	end

	local view: View = {
		plot = plot,
		base = Layout.base(floor),
		folder = folder,
		cleats = cleats,
		cleatOffset = 0,
		chunks = {},
		flights = {},
		spare = {},
		untilNext = 0,
		running = false,
		deposit = plot:GetAttributeChangedSignal("DepositCount"):Connect(function()
			local open = views[plot]
			if open then
				throwOre(open)
			end
		end),
	}
	views[plot] = view
end

local function closeView(view: View)
	view.deposit:Disconnect()
	view.folder:Destroy()
	views[view.plot] = nil
end

-- Opens and closes views as the camera moves around the map.
-- Hides what is inside a far-away warehouse, so many bases stay smooth.
local hiddenInteriors: { [Instance]: boolean } = {}
local function refreshInterior(plot: Instance, distance: number)
	local factory = plot:FindFirstChild("Factory")
	local interior = factory and factory:FindFirstChild("Interior")
	if interior == nil then
		return
	end
	local limit = Config.Refinery.InteriorViewDistance
	local hidden = hiddenInteriors[interior] == true
	-- The gap between the two limits stops it from flickering at the edge.
	local hide = distance > (if hidden then limit - 20 else limit)
	if hide == hidden then
		return
	end
	hiddenInteriors[interior] = if hide then true else nil
	for _, thing in interior:GetDescendants() do
		if thing:IsA("BasePart") then
			thing.LocalTransparencyModifier = if hide then 1 else 0
		end
	end
end

local function refreshViews()
	local camera = Workspace.CurrentCamera
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if camera == nil or plots == nil then
		return
	end
	local eye = camera.CFrame.Position
	for _, plot in plots:GetChildren() do
		local floor = plot:FindFirstChild("Floor")
		if not plot:IsA("Model") then
			continue
		end
		if floor and floor:IsA("BasePart") then
			refreshInterior(plot, (floor.Position - eye).Magnitude)
		end
		local near = floor ~= nil
			and floor:IsA("BasePart")
			and (floor.Position - eye).Magnitude <= Config.Refinery.BeltViewDistance
		local view = views[plot]
		if near and view == nil and floor and floor:IsA("BasePart") then
			openView(plot, floor)
		elseif view and not near then
			closeView(view)
		end
	end
	for plot, view in views do
		if plot.Parent == nil then
			closeView(view)
		end
	end
end

-- Animation ----------------------------------------------------------------------

local function stepView(view: View, dt: number, parts: { BasePart }, cframes: { CFrame })
	local function move(p: BasePart, cframe: CFrame)
		table.insert(parts, p)
		table.insert(cframes, cframe)
	end

	local working = numberOf(view.plot, "Queue") > 0
	-- The belt keeps rolling until the last chunk reaches the vault.
	view.running = working or #view.chunks > 0

	local now = os.clock()
	for i = #view.flights, 1, -1 do
		local flight = view.flights[i]
		local t = (now - flight.startsAt) / FLIGHT_TIME
		if t >= 1 then
			table.remove(view.flights, i)
			givePart(view, flight.part)
		elseif t >= 0 then
			local height = math.sin(t * math.pi) * flight.arc
			move(
				flight.part,
				CFrame.new(flight.from:Lerp(flight.to, t) + Vector3.new(0, height, 0)) * CFrame.Angles(t * 6, t * 4, 0)
			)
		end
	end

	if working then
		view.untilNext -= dt
		if view.untilNext <= 0 then
			local rate = math.clamp(numberOf(view.plot, "Rate"), 0.5, Config.Refinery.MaxBeltOrePerSecond)
			view.untilNext = 1 / rate
			table.insert(view.chunks, {
				part = takePart(view),
				z = Layout.HopperZ,
				x = (math.random() - 0.5) * 2.6,
				turn = randomTurn(),
				stage = 1,
			})
		end
	end

	if not view.running then
		return
	end
	local distance = Config.Refinery.BeltSpeed * dt
	local lastStage = if numberOf(view.plot, "PolisherLevel") > 1 then #STAGES else #STAGES - 1
	for i = #view.chunks, 1, -1 do
		local chunk = view.chunks[i]
		chunk.z -= distance
		if chunk.z <= Layout.BeltEndZ then
			table.remove(view.chunks, i)
			givePart(view, chunk.part)
			continue
		end
		local nextStage = STAGES[chunk.stage + 1]
		if nextStage and chunk.z <= nextStage.z and chunk.stage < lastStage then
			chunk.stage += 1
			chunk.part.Size = nextStage.size
			chunk.part.Color = nextStage.color
			chunk.part.Material = nextStage.material
			chunk.turn = nextStage.turn or chunk.turn
		end
		move(chunk.part, view.base * CFrame.new(chunk.x, Layout.BeltTop + chunk.part.Size.Y / 2, chunk.z) * chunk.turn)
	end

	local length = Layout.BeltStartZ - Layout.BeltEndZ
	view.cleatOffset = (view.cleatOffset + distance) % length
	for i, cleat in view.cleats do
		local along = (view.cleatOffset + (i - 1) * length / #view.cleats) % length
		move(cleat, view.base * CFrame.new(0, Layout.BeltTop + 0.06, Layout.BeltStartZ - along))
	end
end

-- The heap in the hopper rises with the refinery's storage.
local function updateFill(view: View)
	local factory = view.plot:FindFirstChild("Factory")
	local fill = factory and factory:FindFirstChild("HopperFill")
	if fill and fill:IsA("BasePart") then
		local queue = numberOf(view.plot, "Queue")
		local full = math.clamp(queue / math.max(1, numberOf(view.plot, "MaxQueue")), 0, 1)
		-- Shaped to stay inside the funnel, which is wider at the top.
		local width = 4.4 + full * 3
		fill.Size = Vector3.new(width, 0.5 + full * 1.5, width)
		fill.CFrame = view.base * CFrame.new(0, Layout.HopperMouthY - 4.2 + full * 3, Layout.HopperZ)
		fill.Transparency = if queue > 0 then 0.1 else 1
	end
end

local function placeIdleCleats(view: View)
	local length = Layout.BeltStartZ - Layout.BeltEndZ
	for i, cleat in view.cleats do
		cleat.CFrame = view.base
			* CFrame.new(0, Layout.BeltTop + 0.06, Layout.BeltStartZ - (i - 1) * length / #view.cleats)
	end
end

-- Prompts and spinners -------------------------------------------------------------

local function isMyPlot(instance: Instance): boolean
	local plot = instance:FindFirstAncestorOfClass("Model")
	return plot ~= nil and plot:GetAttribute("Index") == player:GetAttribute("PlotIndex")
end

local function refreshPrompt(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompt.Enabled = isMyPlot(prompt)
	end
end

local function addSpinner(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local pivot = instance:GetAttribute("SpinPivot")
	if typeof(pivot) ~= "CFrame" then
		return
	end
	spinners[instance] = {
		pivot = pivot,
		offset = pivot:ToObjectSpace(instance.CFrame),
		speed = numberOf(instance, "SpinSpeed"),
		plot = instance:FindFirstAncestorOfClass("Model"),
	}
end

local function addGlider(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local base = instance:GetAttribute("GlideBase")
	local reach = instance:GetAttribute("GlideReach")
	local time = instance:GetAttribute("GlideTime")
	if typeof(base) ~= "CFrame" or typeof(reach) ~= "Vector3" or typeof(time) ~= "Vector3" then
		return
	end
	gliders[instance] = {
		base = base,
		offset = base:ToObjectSpace(instance.CFrame),
		reach = reach,
		time = time,
		plot = instance:FindFirstAncestorOfClass("Model"),
	}
end

-- Where a glider is on its way, from -1 to 1. It rests a moment at each end.
local function glideAt(time: number, now: number): number
	if time <= 0 then
		return 0
	end
	return math.clamp(math.sin(now / time * math.pi * 2) * 1.25, -1, 1)
end

-- Sunlight through the skylights is full by day and gone at night, when the
-- lamps take over.
local function refreshSun()
	local hour = Lighting.ClockTime
	local day = math.clamp(math.min(hour - 6, 18.5 - hour) / 1.5, 0, 1)
	for _, shaft in CollectionService:GetTagged("RefinerySun") do
		if shaft:IsA("Beam") then
			shaft.Enabled = day > 0
			shaft.Brightness = day
		end
	end
	for _, cone in CollectionService:GetTagged("RefineryLampCone") do
		if cone:IsA("Beam") then
			cone.Brightness = 1 - day * 0.75
		end
	end
end

function BeltController.init()
	local folder = Instance.new("Folder")
	folder.Name = "BeltEffects"
	folder.Parent = Workspace
	effectsFolder = folder

	for _, instance in CollectionService:GetTagged("RefinerySpin") do
		addSpinner(instance)
	end
	CollectionService:GetInstanceAddedSignal("RefinerySpin"):Connect(addSpinner)
	CollectionService:GetInstanceRemovedSignal("RefinerySpin"):Connect(function(instance)
		spinners[instance :: BasePart] = nil
	end)

	for _, instance in CollectionService:GetTagged("RefineryGlide") do
		addGlider(instance)
	end
	CollectionService:GetInstanceAddedSignal("RefineryGlide"):Connect(addGlider)
	CollectionService:GetInstanceRemovedSignal("RefineryGlide"):Connect(function(instance)
		gliders[instance :: BasePart] = nil
	end)

	local function refreshPrompts()
		for _, prompt in CollectionService:GetTagged("MachinePrompt") do
			refreshPrompt(prompt)
		end
	end
	refreshPrompts()
	CollectionService:GetInstanceAddedSignal("MachinePrompt"):Connect(refreshPrompt)
	player:GetAttributeChangedSignal("PlotIndex"):Connect(refreshPrompts)

	local sinceRefresh = math.huge
	RunService.Heartbeat:Connect(function(dt)
		sinceRefresh += dt
		if sinceRefresh >= 0.3 then
			sinceRefresh = 0
			refreshViews()
			refreshSun()
			for _, view in views do
				updateFill(view)
				if not view.running and view.cleats[1] and view.cleats[1].Position.Y < -100 then
					placeIdleCleats(view)
				end
			end
		end

		local parts: { BasePart } = {}
		local cframes: { CFrame } = {}
		for _, view in views do
			stepView(view, dt, parts, cframes)
		end
		spinAngle += dt
		for p, spinner in spinners do
			local view = spinner.plot and views[spinner.plot]
			if view and view.running then
				table.insert(parts, p)
				table.insert(cframes, spinner.pivot * CFrame.Angles(spinAngle * spinner.speed, 0, 0) * spinner.offset)
			end
		end
		local now = Workspace:GetServerTimeNow() % 86400
		for p, glider in gliders do
			if glider.plot and views[glider.plot] then
				local shift = Vector3.new(
					glider.reach.X * glideAt(glider.time.X, now),
					glider.reach.Y * glideAt(glider.time.Y, now),
					glider.reach.Z * glideAt(glider.time.Z, now)
				)
				table.insert(parts, p)
				table.insert(cframes, glider.base * CFrame.new(shift) * glider.offset)
			end
		end
		if #parts > 0 then
			Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return BeltController
