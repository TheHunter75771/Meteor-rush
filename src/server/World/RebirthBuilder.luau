--!strict
--[[
	RebirthBuilder: the rebirth gate in the hidden cave (see RebirthCave).

	An old stone ring on a stepped base, with a portal inside. The ring has a light
	for every rebirth there is. It is built asleep: dark, with no portal. Everyone
	shares it, but each player's device wakes it up and lights it for that player
	(RebirthController). RebirthService does the trade.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldParts = require(script.Parent.WorldParts)

local RebirthBuilder = {}

local add = WorldParts.detail

local STONE = Enum.Material.Slate
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local CYLINDER = Enum.PartType.Cylinder

local DARK = Color3.fromRGB(66, 62, 76)
local PALE = Color3.fromRGB(142, 136, 150)
local SCREEN = Color3.fromRGB(14, 16, 22)
local GLOW = Color3.fromRGB(176, 96, 255)
local ASLEEP = Color3.fromRGB(58, 46, 78) -- what glows once the gate is awake
local GOLD = Color3.fromRGB(255, 214, 90)
local UNLIT = Color3.fromRGB(44, 40, 58)
local WHITE = Color3.new(1, 1, 1)

local RING = 3.7 -- studs from the middle of the ring to the middle of its rim
local RING_Y = 5.7 -- how high its middle is
local SEGMENTS = 20
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- lays a cylinder on its end

-- `at` is the middle of its foot on the ground. The front is -Z.
function RebirthBuilder.build(parent: Instance, at: CFrame): Model
	local gate = Instance.new("Model")
	gate.Name = "RebirthGate"
	gate.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- a device gets all of it or none

	-- The base: two steps with a lit edge.
	add(gate, "Pad", Vector3.new(0.5, 9.4, 9.4), at * CFrame.new(0, 0.25, 0) * FLAT, DARK, STONE, {
		Shape = CYLINDER,
		Solid = true,
	})
	add(gate, "PadEdge", Vector3.new(0.12, 8.5, 8.5), at * CFrame.new(0, 0.53, 0) * FLAT, ASLEEP, PAINT, {
		Shape = CYLINDER,
	})
	add(gate, "PadTop", Vector3.new(0.5, 8, 8), at * CFrame.new(0, 0.6, 0) * FLAT, PALE, Enum.Material.Cobblestone, {
		Shape = CYLINDER,
		Solid = true,
	})

	-- The ring, with the portal inside.
	local middle = at * CFrame.new(0, RING_Y, 0)
	local length = 2 * math.pi * (RING + 0.45) / SEGMENTS + 0.06
	for i = 1, SEGMENTS do
		local around = middle * CFrame.Angles(0, 0, 2 * math.pi * (i - 0.5) / SEGMENTS)
		local dark = i % 2 == 0
		add(
			gate,
			"Ring",
			Vector3.new(0.9, length, if dark then 1.1 else 1.3),
			around * CFrame.new(RING, 0, 0),
			if dark then DARK else PALE,
			STONE,
			{ Shadow = true }
		)
		add(gate, "RingGlow", Vector3.new(0.12, length, 0.5), around * CFrame.new(RING - 0.48, 0, 0), ASLEEP, PAINT)
	end
	local portal = add(
		gate,
		"Portal",
		Vector3.new(0.1, RING * 2 - 0.8, RING * 2 - 0.8),
		middle * CFrame.Angles(0, math.rad(90), 0),
		GLOW,
		NEON,
		{ Shape = CYLINDER, Transparency = 1 }
	)
	local shine = Instance.new("PointLight")
	shine.Color = GLOW
	shine.Range = 30
	shine.Brightness = 2
	shine.Enabled = false
	shine.Parent = portal
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(GLOW, GOLD)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(1, 2)
	sparks.Speed = NumberRange.new(0.5, 1.5)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 8
	sparks.Enabled = false
	sparks.Parent = portal

	-- One light per rebirth, on both sides, filling up from the left.
	for i = 1, Config.Rebirth.Max do
		local share = if Config.Rebirth.Max > 1 then (i - 1) / (Config.Rebirth.Max - 1) else 0.5
		-- Seen from the front (-Z), +X is on the left.
		local turn = math.rad(-20 + 220 * share)
		for _, side in { -1, 1 } do
			local light = add(
				gate,
				"Light",
				Vector3.new(0.24, 0.86, 0.86),
				middle
					* CFrame.Angles(0, 0, turn)
					* CFrame.new(RING, 0, side * 0.68)
					* CFrame.Angles(0, math.rad(90), 0),
				UNLIT,
				PAINT,
				{ Shape = CYLINDER }
			)
			light:SetAttribute("Number", i)
		end
	end

	-- Two braces hold the ring up.
	for _, side in { -1, 1 } do
		add(
			gate,
			"Brace",
			Vector3.new(0.8, 4.6, 1.7),
			at * CFrame.new(side * 3.3, 2.4, 0) * CFrame.Angles(0, 0, math.rad(side * 14)),
			DARK,
			STONE,
			{ Solid = true, Shadow = true }
		)
	end

	-- The sign on top of the ring reads from both sides.
	local signAt = at * CFrame.new(0, RING_Y + RING + 2.3, 0)
	add(gate, "SignPost", Vector3.new(0.5, 1.4, 0.5), signAt * CFrame.new(0, -1.7, 0), DARK, STONE)
	add(gate, "SignBack", Vector3.new(7.4, 2.9, 0.4), signAt, DARK, STONE)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local out = if face == Enum.NormalId.Front then -0.24 else 0.24
		local screen =
			add(gate, "SignScreen", Vector3.new(7.1, 2.6, 0.08), signAt * CFrame.new(0, 0, out), SCREEN, PAINT)
		local gui = WorldParts.surfaceScreen(screen, "Display", face)
		gui.PixelsPerStud = 60
		local bold, plain = Enum.Font.FredokaOne, Enum.Font.GothamBold
		local width = UDim2.fromScale(0.92, 0.38)
		WorldParts.screenText(gui, "Title", "REBIRTH", UDim2.fromScale(0.04, 0.06), width, GLOW, bold)
		local small = UDim2.fromScale(0.92, 0.2)
		WorldParts.screenText(gui, "Count", "The ring is asleep", UDim2.fromScale(0.04, 0.46), small, WHITE, plain)
		WorldParts.screenText(gui, "Price", "", UDim2.fromScale(0.04, 0.7), small, GOLD, bold)
	end

	-- Each device turns this on once the gate is awake for its player.
	local spotForPrompt = add(gate, "PromptSpot", Vector3.one, at * CFrame.new(0, 3.4, 0), WHITE, PAINT, {
		Transparency = 1,
		Shadow = false,
	})
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RebirthPrompt"
	prompt.ActionText = "Rebirth"
	prompt.ObjectText = "Rebirth gate"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = Config.Village.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = spotForPrompt
	CollectionService:AddTag(prompt, "RebirthPrompt")
	CollectionService:AddTag(gate, "RebirthGate")
	gate.Parent = parent
	return gate
end

return RebirthBuilder
