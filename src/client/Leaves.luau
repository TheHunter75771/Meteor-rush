--!strict
--[[
	Leaves: loose leaves and petals that drift down in the wind around you, tumble
	over, and lie on the ground for a while. On this device only.

	NatureController says which part of the map you are in and how many there may be.
]]

local Workspace = game:GetService("Workspace")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local NatureMeshes = require(script.Parent.NatureMeshes)

local Leaves = {}

type Kind = { Piece: string, Colors: { Color3 }, Share: number }
type Leaf = {
	Part: BasePart,
	Region: string,
	At: Vector3,
	Floor: number, -- where it comes to rest
	Sink: number, -- studs per second
	Seed: number,
	Turn: number, -- which way it lies
	Age: number,
	Rest: number, -- seconds it has been lying still
	Awake: boolean,
}

local rng = Random.new()
local REACH = 42 -- studs around you
local LIE = 9 -- seconds on the ground before it is used again
local FADE = 0.7

local KINDS: { [string]: Kind } = {
	Hub = {
		Piece = "DriftLeaf1",
		Colors = { Color3.fromRGB(168, 118, 52), Color3.fromRGB(134, 128, 58) },
		Share = 0.35,
	},
	Forest = {
		Piece = "DriftLeaf1",
		Colors = { Color3.fromRGB(150, 104, 44), Color3.fromRGB(118, 122, 52), Color3.fromRGB(172, 134, 56) },
		Share = 1,
	},
	Lake = {
		Piece = "DriftPetal",
		Colors = { Color3.fromRGB(236, 178, 196), Color3.fromRGB(246, 212, 220) },
		Share = 1,
	},
	Meadow = {
		Piece = "DriftLeaf2",
		Colors = { Color3.fromRGB(176, 158, 84), Color3.fromRGB(140, 142, 70) },
		Share = 0.5,
	},
	Canyon = {
		Piece = "DriftLeaf2",
		Colors = { Color3.fromRGB(164, 126, 78), Color3.fromRGB(140, 104, 66) },
		Share = 0.3,
	},
}

local folder: Folder? = nil
local leaves: { Leaf } = {}
local region = "Meadow"
local wanted = 0

local ray = RaycastParams.new()
ray.RespectCanCollide = true

function Leaves.setPlace(place: string, share: number)
	region = place
	local kind = KINDS[place]
	wanted = if kind then math.floor(Config.Life.Leaves * kind.Share * math.clamp(share, 0, 1) + 0.5) else 0
end

local function make(holder: Folder, place: string): BasePart
	local kind = KINDS[place]
	local color = kind.Colors[rng:NextInteger(1, #kind.Colors)]
	color = color:Lerp(Color3.new(), rng:NextNumber(0, 0.25))
	local material = Enum.Material.SmoothPlastic
	local part = NatureMeshes.place(holder, kind.Piece, CFrame.identity, rng:NextNumber(0.75, 1.15), color, material)
	if part == nil then
		-- Until the leaves are uploaded: a small, thin flake.
		local flake = Instance.new("Part")
		flake.Size = Vector3.new(0.17, 0.05, 0.3)
		flake.Color = color
		flake.Material = material
		flake.Parent = holder
		part = flake
	end
	local leaf = part :: BasePart
	leaf.Name = "Leaf"
	leaf.Anchored = true
	leaf.CanCollide = false
	leaf.CanQuery = false
	leaf.CanTouch = false
	leaf.CastShadow = false
	leaf.Transparency = 1
	return leaf
end

-- Puts a leaf in the air somewhere around you. Not under a roof.
local function drop(leaf: Leaf, eye: Vector3, first: boolean): boolean
	local angle, away = rng:NextNumber(0, math.pi * 2), REACH * math.sqrt(rng:NextNumber(0.02, 1))
	local x, z = eye.X + math.cos(angle) * away, eye.Z + math.sin(angle) * away
	local hit = Workspace:Raycast(Vector3.new(x, eye.Y + 60, z), Vector3.new(0, -160, 0), ray)
	if hit == nil or hit.Material == Enum.Material.Water or hit.Position.Y > eye.Y + 14 then
		return false
	end
	leaf.Floor = hit.Position.Y + 0.06
	leaf.At = Vector3.new(x, leaf.Floor + rng:NextNumber(if first then 1 else 8, 15), z)
	leaf.Sink = rng:NextNumber(1.3, 2.3)
	leaf.Seed = rng:NextNumber(0, 100)
	leaf.Turn = rng:NextNumber(0, math.pi * 2)
	leaf.Age = 0
	leaf.Rest = 0
	return true
end

function Leaves.step(eye: Vector3, gust: number, direction: Vector3, dt: number)
	if folder == nil then
		local new = Instance.new("Folder")
		new.Name = "Leaves"
		new.Parent = Workspace
		folder = new
	end
	local holder = folder :: Folder
	local tries = 2 -- a few at a time, each one looks for the ground
	while #leaves < wanted and tries > 0 do
		tries -= 1
		table.insert(leaves, {
			Part = make(holder, region),
			Region = region,
			At = eye,
			Floor = 0,
			Sink = 1,
			Seed = 0,
			Turn = 0,
			Age = 0,
			Rest = 0,
			Awake = false,
		})
	end

	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	local now = os.clock()
	for i = #leaves, 1, -1 do
		local leaf = leaves[i]
		if not leaf.Awake then
			if i > wanted or leaf.Region ~= region then
				leaf.Part:Destroy()
				table.remove(leaves, i)
			elseif tries > 0 then
				tries -= 1
				leaf.Awake = drop(leaf, eye, false)
			end
			continue
		end
		leaf.Age += dt
		local flying = leaf.At.Y > leaf.Floor
		local swing = now * 2.1 + leaf.Seed
		if flying then
			-- Slides to and fro like a sheet of paper, and faster at the end of each swing.
			local slide = Vector3.new(math.cos(leaf.Turn), 0, math.sin(leaf.Turn)) * math.cos(swing) * 1.6
			local sink = leaf.Sink * (0.65 + 0.5 * math.abs(math.cos(swing)) - gust * 0.35)
			leaf.At += (direction * gust * 11 + slide - Vector3.yAxis * sink) * dt
			if leaf.At.Y <= leaf.Floor then
				-- The wind carried it off, so look again how high the ground is here.
				local hit = Workspace:Raycast(leaf.At + Vector3.yAxis * 6, Vector3.new(0, -14, 0), ray)
				local floor = if hit then hit.Position.Y + 0.06 else leaf.Floor
				if leaf.At.Y - floor < 0.4 then
					leaf.At = Vector3.new(leaf.At.X, floor, leaf.At.Z)
				end
				leaf.Floor = floor
			end
		else
			leaf.Rest += dt
		end
		local far = ((leaf.At - eye) * Vector3.new(1, 0, 1)).Magnitude > REACH + 12
		if leaf.Rest > LIE or far then
			leaf.Awake = false
			leaf.Part.Transparency = 1
			continue
		end
		leaf.Part.Transparency = 1 - math.min(1, leaf.Age / FADE, (LIE - leaf.Rest) / FADE)
		if flying or leaf.Rest <= dt then
			local tumble = if flying then math.sin(swing) * 0.9 + leaf.Age * 0.8 * (0.3 + gust) else 0
			local roll = if flying then math.cos(swing * 0.8) * 0.8 else 0
			table.insert(parts, leaf.Part)
			table.insert(places, CFrame.new(leaf.At) * CFrame.Angles(tumble, leaf.Turn + leaf.Age * 0.4, roll))
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return Leaves
