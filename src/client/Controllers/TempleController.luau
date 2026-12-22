--!strict
--[[
	TempleController: brings the refineries on the planet to life on this device.

	- Ore rides the belt while a refinery works. What it looks like depends on the
	  machines its owner has: raw crystal, crushed, star-lit, then a gold bar.
	- The rollers and the ring turn, the star and its hoops spin, and the bell swings
	  when ore passes under it.
	- Floating stones bob, and the strings of the gate tremble.

	All for show. The server counts the ore and pays; it only tells clients whether a
	lot is working and which level its machines are (see TempleBuilder). Lots far from
	the camera, and all of them while you are on Earth, stand still.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Temple = require(ReplicatedStorage.Shared.Temple)

local TempleController = {}

local player = Players.LocalPlayer
local settings = Config.Temple
local TAG = "TempleMove"
local GAP = 3.6 -- studs between pieces of ore on the belt
local LENGTH = Temple.BeltTo - Temple.BeltFrom
local SLOTS = math.floor(LENGTH / GAP)
local STORE = CFrame.new(0, -500, 0) -- where hidden ore waits
local BELL_SWING = 0.2 -- radians
local LOOK_EVERY = 0.5 -- seconds between checks of which lots are near

local RAW = { Color3.fromRGB(170, 100, 255), Color3.fromRGB(70, 235, 225), Color3.fromRGB(255, 120, 190) }

type Look = { Size: Vector3, Color: Color3?, Material: Enum.Material, Flat: boolean }
local LOOKS: { Look } = {
	{ Size = Vector3.new(1.5, 1.2, 1.3), Material = Enum.Material.Glass, Flat = false },
	{ Size = Vector3.new(1, 0.8, 0.9), Material = Enum.Material.Neon, Flat = false },
	{
		Size = Vector3.new(1.2, 1, 1),
		Color = Color3.fromRGB(255, 140, 200),
		Material = Enum.Material.Neon,
		Flat = false,
	},
	{
		Size = Vector3.new(1.2, 0.6, 2.3),
		Color = Color3.fromRGB(255, 205, 90),
		Material = Enum.Material.Foil,
		Flat = true,
	},
}
-- Which machine makes each look, in belt order.
local MAKERS = { "Rollers", "Ring", "Bell" }

type Mover = { Part: BasePart, Kind: string, Pivot: CFrame, Offset: CFrame }
type Chunk = { Part: Part, On: boolean, Look: number, Color: Color3, Turn: CFrame, Side: number }
type View = {
	Lot: Model,
	Base: CFrame,
	Folder: Folder,
	Chunks: { Chunk },
	Movers: { [Instance]: Mover },
	Moved: number, -- studs the belt has moved
	Turned: number, -- seconds the machines have run
	Rung: number, -- when the bell was last hit
}
local views: { [Model]: View } = {}

local function addMover(view: View, part: Instance)
	local kind, pivot = part:GetAttribute("Move"), part:GetAttribute("Pivot")
	if part:IsA("BasePart") and typeof(kind) == "string" and typeof(pivot) == "CFrame" then
		view.Movers[part] = { Part = part, Kind = kind, Pivot = pivot, Offset = pivot:ToObjectSpace(part.CFrame) }
	end
end

local function open(lot: Model, floor: BasePart)
	local folder = Instance.new("Folder")
	folder.Name = "TempleOre"
	folder.Parent = Workspace
	local view: View = {
		Lot = lot,
		Base = floor.CFrame * CFrame.new(0, floor.Size.Y / 2 + Temple.BeltHeight, 0),
		Folder = folder,
		Chunks = {},
		Movers = {},
		Moved = 0,
		Turned = 0,
		Rung = -10,
	}
	for i = 1, SLOTS do
		local part = Instance.new("Part")
		part.Name = "Ore"
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.CFrame = STORE
		part.Parent = folder
		view.Chunks[i] = {
			Part = part,
			On = false,
			Look = 0,
			Color = RAW[i % #RAW + 1],
			Turn = CFrame.Angles(i * 1.7, i * 2.9, i * 0.8),
			Side = math.sin(i * 12.9) * 0.9,
		}
	end
	views[lot] = view
	for _, part in CollectionService:GetTagged(TAG) do
		if part:IsDescendantOf(lot) then
			addMover(view, part)
		end
	end
end

local function close(view: View)
	-- Put everything back where the server has it.
	for _, mover in view.Movers do
		if mover.Part.Parent then
			mover.Part.CFrame = mover.Pivot * mover.Offset
		end
	end
	view.Folder:Destroy()
	views[view.Lot] = nil
end

-- Starts and stops views as the camera comes near and leaves.
local function look()
	local map = Workspace:FindFirstChild("Map")
	local planet = map and map:FindFirstChild("Planet")
	local lots = planet and planet:FindFirstChild("Temples")
	local camera = Workspace.CurrentCamera
	local there = player:GetAttribute("World") == Config.Planet.Name
	local seen: { [Model]: boolean } = {}
	if lots and camera and there then
		for _, lot in lots:GetChildren() do
			local floor = lot:FindFirstChild("Floor")
			if lot:IsA("Model") and floor and floor:IsA("BasePart") then
				if (floor.Position - camera.CFrame.Position).Magnitude < settings.ViewDistance then
					seen[lot] = true
					if views[lot] == nil then
						open(lot, floor)
					end
				end
			end
		end
	end
	for lot, view in views do
		if not seen[lot] then
			close(view)
		end
	end
end

local function level(lot: Model, id: string): number
	local value = lot:GetAttribute("Level" .. id)
	return if typeof(value) == "number" then value else 1
end

-- How a piece of ore looks this far along the belt.
local function lookAtX(lot: Model, x: number): number
	local best = 1
	for i, id in MAKERS do
		if x >= Temple.MachineX[id] and level(lot, id) > 1 then
			best = i + 1
		end
	end
	return best
end

local function moveOre(view: View, now: number, dt: number, parts: { BasePart }, places: { CFrame })
	local working = view.Lot:GetAttribute("Working") == true
	local bell = Temple.MachineX.Bell
	for i, chunk in view.Chunks do
		local before = (view.Moved + i * GAP) % (SLOTS * GAP)
		local along = (view.Moved + i * GAP + settings.BeltSpeed * dt) % (SLOTS * GAP)
		if along < before then -- back at the start: only new ore while there is some
			chunk.On = working
			chunk.Look = 0
			if not working then
				table.insert(parts, chunk.Part)
				table.insert(places, STORE)
			end
		end
		if chunk.On then
			local x = Temple.BeltFrom + 3 + along
			local kind = if x > Temple.BeltTo - 2 then 0 else lookAtX(view.Lot, x)
			if kind == 0 then -- it went into the vault
				chunk.On = false
				table.insert(parts, chunk.Part)
				table.insert(places, STORE)
				continue
			end
			local style = LOOKS[kind]
			if kind ~= chunk.Look then
				if chunk.Look ~= 0 and x >= bell and x < bell + 2 then
					view.Rung = now
				end
				chunk.Look = kind
				chunk.Part.Size = style.Size
				chunk.Part.Color = style.Color or chunk.Color
				chunk.Part.Material = style.Material
			end
			local at = view.Base * CFrame.new(x, style.Size.Y / 2, if style.Flat then 0 else chunk.Side)
			table.insert(parts, chunk.Part)
			table.insert(places, if style.Flat then at else at * chunk.Turn)
		end
	end
end

-- Where a moving part is now, turned around its pivot.
local function motion(view: View, mover: Mover, now: number): CFrame?
	local kind = mover.Kind
	local turned = view.Turned
	if kind == "RollerA" then
		return CFrame.Angles(0, 0, -turned * 2.4)
	elseif kind == "RollerB" then
		return CFrame.Angles(0, 0, turned * 2.4 + 0.39)
	elseif kind == "Ring" then
		return CFrame.Angles(0, 0, turned * 0.35)
	elseif kind == "Star" then
		return CFrame.new(0, math.sin(now * 1.3) * 0.35, 0) * CFrame.Angles(0, now * 0.9, 0)
	elseif kind == "Bell" or kind == "Clapper" then
		local since = now - view.Rung
		if since > 4 then
			return CFrame.identity
		end
		local swing = math.sin(since * 5 - (if kind == "Clapper" then 0.7 else 0)) * math.exp(-since * 0.8)
		return CFrame.Angles(0, 0, swing * BELL_SWING)
	end
	local name, number = kind:match("^(%a+)(%d+)$")
	local n = tonumber(number) or 1
	if name == "Halo" then
		return CFrame.Angles(now * (0.4 + n * 0.17), 0, now * (0.7 - n * 0.2))
	elseif name == "Float" then
		return CFrame.new(0, math.sin(now * 0.7 + n * 1.9) * 0.8, 0) * CFrame.Angles(0, now * 0.12, 0)
	elseif name == "String" then
		return CFrame.new(0, math.sin(now * (21 + n * 4)) * 0.05 * math.max(0, math.sin(now * 0.8 + n)), 0)
	end
	return nil
end

local function step(view: View, now: number, dt: number)
	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	moveOre(view, now, dt, parts, places)
	view.Moved += settings.BeltSpeed * dt
	if view.Lot:GetAttribute("Working") == true then
		view.Turned += dt
	end
	for part, mover in view.Movers do
		if part.Parent == nil then
			view.Movers[part] = nil
			continue
		end
		local move = motion(view, mover, now)
		if move then
			table.insert(parts, mover.Part)
			table.insert(places, mover.Pivot * move * mover.Offset)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function TempleController.init()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(part)
		for lot, view in views do
			if part:IsDescendantOf(lot) then
				addMover(view, part)
			end
		end
	end)
	local sinceLook = 0
	RunService.Heartbeat:Connect(function(dt)
		sinceLook += dt
		if sinceLook >= LOOK_EVERY then
			sinceLook = 0
			look()
		end
		local now = os.clock()
		for _, view in views do
			step(view, now, dt)
		end
	end)
end

return TempleController
