--!strict
--[[
	RebirthBuilder: the rebirth gate in the front yard of every plot.

	A steel ring on a stepped base, with a glowing portal inside. The ring has a
	light for every rebirth there is, and one lights up for each the owner has.
	The sign says what the next one costs. RebirthService does the trade, and
	RebirthController opens the window.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local WorldParts = require(script.Parent.WorldParts)

local RebirthBuilder = {}

local add = WorldParts.detail

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local CYLINDER = Enum.PartType.Cylinder

local STEEL = Color3.fromRGB(62, 66, 74)
local PALE = Color3.fromRGB(150, 155, 164)
local SCREEN = Color3.fromRGB(14, 16, 22)
local GLOW = Color3.fromRGB(176, 96, 255)
local LIT = Color3.fromRGB(255, 214, 90)
local UNLIT = Color3.fromRGB(44, 40, 58)
local WHITE = Color3.new(1, 1, 1)
local GREEN = Color3.fromRGB(120, 230, 130)

local RING = 3.7 -- studs from the middle of the ring to the middle of its rim
local RING_Y = 5.7 -- how high its middle is
local SEGMENTS = 20
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- lays a cylinder on its end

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

-- `base` is the plot's zero point (see RefineryLayout).
function RebirthBuilder.build(plot: Model, base: CFrame)
	local gate = Instance.new("Folder")
	gate.Name = "RebirthGate"
	local spot = Layout.RebirthGate
	-- Turned toward the front doors and the way in from the village.
	local at = base * CFrame.new(spot.X, 0, spot.Y) * CFrame.Angles(0, math.rad(35), 0)

	-- The base: two steps with a lit edge.
	add(gate, "Pad", Vector3.new(0.5, 9.4, 9.4), at * CFrame.new(0, 0.25, 0) * FLAT, STEEL, METAL, {
		Shape = CYLINDER,
		Solid = true,
	})
	add(gate, "PadEdge", Vector3.new(0.12, 8.5, 8.5), at * CFrame.new(0, 0.53, 0) * FLAT, GLOW, NEON, {
		Shape = CYLINDER,
	})
	add(gate, "PadTop", Vector3.new(0.5, 8, 8), at * CFrame.new(0, 0.6, 0) * FLAT, PALE, Enum.Material.DiamondPlate, {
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
			if dark then STEEL else PALE,
			METAL,
			{ Shadow = true }
		)
		add(gate, "RingGlow", Vector3.new(0.12, length, 0.5), around * CFrame.new(RING - 0.48, 0, 0), GLOW, NEON)
	end
	local portal = add(
		gate,
		"Portal",
		Vector3.new(0.1, RING * 2 - 0.8, RING * 2 - 0.8),
		middle * CFrame.Angles(0, math.rad(90), 0),
		GLOW,
		NEON,
		{ Shape = CYLINDER, Transparency = 0.55 }
	)
	WorldParts.light(portal, GLOW, 16, 1.2)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(GLOW, LIT)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(1, 2)
	sparks.Speed = NumberRange.new(0.5, 1.5)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 8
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
			STEEL,
			METAL,
			{ Solid = true, Shadow = true }
		)
	end

	-- The sign on top of the ring reads from both sides.
	local signAt = at * CFrame.new(0, RING_Y + RING + 2.3, 0)
	add(gate, "SignPost", Vector3.new(0.5, 1.4, 0.5), signAt * CFrame.new(0, -1.7, 0), STEEL, METAL)
	add(gate, "SignBack", Vector3.new(7.4, 2.9, 0.4), signAt, STEEL, METAL)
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
		WorldParts.screenText(gui, "Count", "", UDim2.fromScale(0.04, 0.46), small, WHITE, plain)
		WorldParts.screenText(gui, "Price", "", UDim2.fromScale(0.04, 0.7), small, LIT, bold)
	end

	-- Only the owner's device leaves this on (RebirthController).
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
	gate.Parent = plot
end

-- Lights the ring and writes the sign. Pass nil when the plot has no owner.
function RebirthBuilder.show(plot: Model, count: number?)
	local gate = plot:FindFirstChild("RebirthGate")
	if gate == nil then
		return
	end
	local done = count or 0
	local cost = Rebirths.cost(done)
	local coins = Rebirths.coins(done)
	for _, thing in gate:GetChildren() do
		local number = thing:GetAttribute("Number")
		if thing:IsA("BasePart") and typeof(number) == "number" then
			local lit = number <= done
			thing.Color = if lit then LIT else UNLIT
			thing.Material = if lit then NEON else PAINT
		end
		local gui = thing:FindFirstChild("Display")
		if gui then
			for _, label in gui:GetChildren() do
				if not label:IsA("TextLabel") then
					continue
				elseif label.Name == "Count" then
					label.Text = if done == 0
						then "Start over with better buffs"
						else `{done} of {Config.Rebirth.Max} done: x{coins} Coins`
				elseif label.Name == "Price" then
					label.Text = if cost then `{commas(cost)} COINS` else "ALL DONE"
					label.TextColor3 = if cost then LIT else GREEN
				end
			end
		end
	end
end

return RebirthBuilder
