--!strict
--[[
	GateFilm: the two short films at the old ring in the cave.

	- wake(gate): the first time a player finds the ring. Close on their face in the
	  dark, then the ring lights up piece by piece, everything goes black and silent,
	  and the portal bursts open. About 7 seconds.
	- rebirth(gate, trade): the player walks into the portal, the dark hides the
	  trip, and they come out at their own plot. `trade` asks the server and says
	  whether it worked. SKIP goes straight to the trade, so it is never left out.
	  About 8 seconds.

	Everything here is only drawn on this device. RebirthController paints the gate
	again afterward.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cutscene = require(script.Parent.Cutscene)
local LaunchPilot = require(script.Parent.LaunchPilot)
local WorldSound = require(script.Parent.WorldSound)

local GateFilm = {}

local ease = Cutscene.ease

local RING_Y = 5.7 -- how high the middle of the ring is above its foot (RebirthBuilder)
local START = Vector3.new(0, 0, -9.5) -- where the player stands, seen from the ring's foot
local GLOW = Color3.fromRGB(176, 96, 255)
local ASLEEP = Color3.fromRGB(58, 46, 78)
local GOLD = Color3.fromRGB(255, 214, 90)
local FLASH = Color3.fromRGB(228, 206, 255)
local STONE = Color3.fromRGB(84, 78, 96)
local HOME_TIME = 3.4 -- seconds of the last act of a rebirth
local GONE = 60 -- studs: farther than this from the ring, the player is home

type Lamp = { Light: PointLight, Brightness: number }
type Crystal = { Part: BasePart, Color: Color3 }
-- Where the two close cameras stand, seen from the foot of the ring. No stone may rise
-- right in front of them.
local CLOSE_CAMERAS = { Vector3.new(-3.8, 0, -8.2), Vector3.new(5.8, 0, -5.5) }

type Pebble = { Part: Part, From: Vector3, Up: number, Delay: number }
type Set = {
	Foot: CFrame, -- the middle of the ring's foot; its front is -Z
	Portal: BasePart,
	Shine: PointLight?,
	Rim: { BasePart }, -- the glowing pieces, in the order they light up
	Crystals: { Crystal },
	Lamps: { Lamp },
	Pebbles: { Pebble },
	Wave: Part,
	Face: Part, -- carries the light that falls on the player
	FaceLight: PointLight,
	Folder: Folder,
}

local function plain(name: string, size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function inTheWay(spot: Vector3): boolean
	for _, camera in CLOSE_CAMERAS do
		if ((spot - camera) * Vector3.new(1, 0, 1)).Magnitude < 3.6 then
			return true
		end
	end
	return false
end

local function build(gate: Model): Set?
	local portal = gate:FindFirstChild("Portal")
	if portal == nil or not portal:IsA("BasePart") then
		return nil
	end
	-- RebirthBuilder turned the portal a quarter around.
	local middle = portal.CFrame * CFrame.Angles(0, math.rad(-90), 0)
	local rim: { BasePart } = {}
	local turns: { [BasePart]: number } = {}
	for _, part in gate:GetChildren() do
		if part.Name == "RingGlow" and part:IsA("BasePart") then
			local at = middle:PointToObjectSpace(part.Position)
			-- From the bottom, up both sides at once.
			turns[part] = math.abs(math.atan2(at.X, -at.Y))
			table.insert(rim, part)
		end
	end
	table.sort(rim, function(a, b)
		return turns[a] < turns[b]
	end)
	local crystals: { Crystal }, lamps: { Lamp } = {}, {}
	local cave = gate.Parent
	if cave and cave ~= Workspace then
		for _, thing in cave:GetDescendants() do
			if thing:IsDescendantOf(gate) then
				continue
			end
			if thing:IsA("PointLight") then
				table.insert(lamps, { Light = thing, Brightness = thing.Brightness })
			elseif thing:IsA("BasePart") and thing.Material == Enum.Material.Neon then
				table.insert(crystals, { Part = thing, Color = thing.Color })
			end
		end
	end

	local foot = middle * CFrame.new(0, -RING_Y, 0)
	local folder = Instance.new("Folder")
	folder.Name = "GateFilm"
	local random = Random.new(7)
	local pebbles: { Pebble } = {}
	for i = 1, Config.Cutscenes.Pebbles do
		local angle = i * 2.39996
		local out = random:NextNumber(4.8, 7.4)
		local size = Vector3.new(1, 0.7, 0.8) * random:NextNumber(0.25, 0.7)
		local spot = Vector3.new(math.cos(angle) * out, -0.4, math.sin(angle) * out)
		if inTheWay(spot) then
			spot = -spot * Vector3.new(1, 0, 1) - Vector3.new(0, 0.4, 0) -- the other side of the ring
		end
		if inTheWay(spot) then
			continue
		end
		local from = (foot * CFrame.new(spot)).Position
		table.insert(pebbles, {
			Part = plain("Pebble", size, STONE, Enum.Material.Slate, folder),
			From = from,
			Up = random:NextNumber(2.5, 7),
			Delay = random:NextNumber(0, 0.4),
		})
	end
	local wave = plain("Wave", Vector3.new(0.2, 1, 1), GLOW, Enum.Material.Neon, folder)
	wave.Shape = Enum.PartType.Cylinder
	wave.Transparency = 1
	local face = plain("Face", Vector3.one, GLOW, Enum.Material.SmoothPlastic, folder)
	face.Transparency = 1
	local faceLight = Instance.new("PointLight")
	faceLight.Color = GLOW
	faceLight.Range = 14
	faceLight.Brightness = 0
	faceLight.Parent = face
	folder.Parent = Workspace
	return {
		Foot = foot,
		Portal = portal,
		Shine = portal:FindFirstChildOfClass("PointLight"),
		Rim = rim,
		Crystals = crystals,
		Lamps = lamps,
		Pebbles = pebbles,
		Wave = wave,
		Face = face,
		FaceLight = faceLight,
		Folder = folder,
	}
end

-- `lit` = how much of the rim glows, `open` = how far the portal is there,
-- `lift` = how high the stones float, `glow` = how bright the cave is (1 = as always).
local function light(set: Set, lit: number, open: number, lift: number, glow: number)
	local count = lit * #set.Rim
	for i, part in set.Rim do
		local on = math.clamp(count - i + 1, 0, 1)
		part.Color = ASLEEP:Lerp(GLOW, on)
		part.Material = if on > 0.5 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
	set.Portal.Transparency = 1 - 0.45 * math.min(open, 1)
	if set.Shine then
		set.Shine.Enabled = open > 0
		set.Shine.Brightness = 2 * open
	end
	for _, crystal in set.Crystals do
		crystal.Part.Color = if glow > 1
			then crystal.Color:Lerp(Color3.new(1, 1, 1), math.min(glow - 1, 1) * 0.6)
			else Color3.new(0, 0, 0):Lerp(crystal.Color, 0.15 + 0.85 * glow)
	end
	for _, lamp in set.Lamps do
		lamp.Light.Brightness = lamp.Brightness * glow
	end
	for i, pebble in set.Pebbles do
		local up = ease(lift, pebble.Delay, 1)
		pebble.Part.CFrame = CFrame.new(pebble.From + Vector3.new(0, up * pebble.Up, 0))
			* CFrame.Angles(up * (2 + i % 3), i + up * 3, up * 2)
	end
end

-- A ring of light that runs out over the ground.
local function wave(set: Set, at: CFrame, t: number, seconds: number, reach: number)
	local x = math.clamp(t / seconds, 0, 1)
	local wide = 4 + reach * (1 - (1 - x) ^ 3)
	set.Wave.Size = Vector3.new(0.15, wide, wide)
	set.Wave.CFrame = at * CFrame.Angles(0, 0, math.rad(90))
	set.Wave.Transparency = if t <= 0 or x >= 1 then 1 else 0.5 + 0.5 * x
end

local function destroy(set: Set)
	for _, crystal in set.Crystals do
		crystal.Part.Color = crystal.Color
	end
	for _, lamp in set.Lamps do
		lamp.Light.Brightness = lamp.Brightness
	end
	if set.Shine then
		set.Shine.Brightness = 2
	end
	set.Folder:Destroy()
end

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- How high a character's middle and eyes are above the ground.
local function heights(character: Model, root: BasePart): (number, number)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head")
	local middle = (if humanoid then humanoid.HipHeight else 2) + root.Size.Y / 2
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 then
		middle += 2
	end
	local above = if head and head:IsA("BasePart") then head.Position.Y - root.Position.Y else 1.6
	return middle, middle + above
end

-- Puts the player in front of the ring, facing it. Returns how high their eyes are.
local function takePlace(set: Set, character: Model, root: BasePart): number
	local middle, eyes = heights(character, root)
	local spot = set.Foot * CFrame.new(START + Vector3.new(0, middle + 0.4, 0))
	character:PivotTo(CFrame.lookAt(spot.Position, (set.Foot * CFrame.new(0, middle + 0.4, 0)).Position))
	root.AssemblyLinearVelocity = Vector3.zero
	return eyes
end

-- The first look at the player: close, from the side of the ring.
local function faceView(set: Set, eyes: number, near: number, side: number): (Vector3, Vector3)
	local face = START + Vector3.new(0, eyes, 0)
	set.Face.CFrame = set.Foot * CFrame.new(face + Vector3.new(-1.4, -0.4, 3.4))
	return (set.Foot * CFrame.new(face + Vector3.new(side, 0.1, near))).Position, (set.Foot * CFrame.new(face)).Position
end

local function between(set: Set, from: Vector3, to: Vector3, x: number): Vector3
	return (set.Foot * CFrame.new(from:Lerp(to, x))).Position
end

function GateFilm.wake(gate: Model)
	local character = Players.LocalPlayer.Character
	local root = rootOf(character)
	if character == nil or root == nil then
		return
	end
	local stage = Cutscene.start()
	if stage == nil then
		return
	end
	local set = build(gate)
	if set == nil then
		stage.finish()
		return
	end
	local ok, problem = pcall(function()
		local eyes = takePlace(set, character, root)
		stage.setTitle("The ring is awake", "Step in when you are ready to start over, stronger", GLOW)
		local rumble = Cutscene.sound("ThunderFar", 0.8, 0.7)
		light(set, 0, 0, 0, 0.5)

		-- Something in the dark lights up your face.
		local going = stage.play(1.7, function(t)
			local eye, look = faceView(set, eyes, 4.6 - 0.9 * t / 1.7, 1.1)
			local flicker = if t > 0.7 then ease(t, 0.7, 1.7) * (0.7 + 0.3 * math.sin(t * 31)) else 0
			set.FaceLight.Brightness = 0.9 * flicker
			light(set, 0.12 * flicker, 0, 0, 0.5)
			return { Eye = eye, Look = look, Fov = 38, Dark = 0.55, Shake = 0.05 * ease(t, 0.6, 1.7) }
		end)

		-- Low by the ring: it lights up faster and faster, and the stones rise.
		local chimes = 0
		going = going
			and stage.play(2.5, function(t)
				local x = t / 2.5
				local lit = 0.12 + 0.88 * x ^ 2.2
				if lit * 7 > chimes + 1 then
					chimes += 1
					Cutscene.sound("CountBeep", 0.35, 0.7 + chimes * 0.12)
				end
				set.FaceLight.Brightness = 1.3
				light(set, lit, 0, x, 0.5 + 0.5 * x)
				return {
					Eye = between(set, Vector3.new(-4.6, 1.6, -9), Vector3.new(-3, 2.2, -7.4), x),
					Look = (set.Foot * CFrame.new(0, RING_Y + 0.4, 0)).Position,
					Fov = 66 - 8 * x,
					Dark = 0.5 - 0.15 * x,
					Shake = 0.08 + 0.3 * x * x,
				}
			end)

		-- Black and silent, for a breath. Only the rim is still there.
		if going then
			if rumble then
				rumble:Stop()
			end
			going = stage.play(0.55, function(t)
				set.FaceLight.Brightness = 0
				light(set, 1, 0, 1 - 0.1 * t, 0.05)
				return {
					Eye = between(set, Vector3.new(-3, 2.2, -7.4), Vector3.new(-3, 2.2, -7.4), 0),
					Look = (set.Foot * CFrame.new(0, RING_Y + 0.4, 0)).Position,
					Fov = 58,
					Dark = 0.92,
					Hush = 1,
				}
			end)
		end

		-- It opens. The camera is far behind you now, and takes its time.
		if going then
			Cutscene.sound("ThunderNear", 0.9, 1.35)
			Cutscene.sound("Win", 0.6, 0.8)
			stage.play(3.4, function(t)
				set.FaceLight.Brightness = 0
				local burst = 1 - ease(t, 0, 1.4)
				light(set, 1, 1 + 1.5 * burst, (1 - ease(t, 0, 0.7)) * 0.9, 1 + burst)
				wave(set, set.Foot * CFrame.new(0, 0.5, 0), t, 1.3, 44)
				return {
					Eye = between(set, Vector3.new(2.2, 3.4, -15), Vector3.new(4.6, 6.4, -21), ease(t, -1, 3.4)),
					Look = (set.Foot * CFrame.new(0, 5, 0)).Position,
					Fov = 60,
					Shake = 0.7 * (1 - ease(t, 0, 0.9)),
					Cover = 0.85 * (1 - ease(t, 0, 0.5)),
					CoverColor = FLASH,
					Hush = 1 - ease(t, 0.6, 2),
					Title = ease(t, 0.5, 0.9) * (1 - ease(t, 3, 3.4)),
				}
			end)
		end
	end)
	destroy(set)
	stage.finish()
	if not ok then
		warn(`[GateFilm] {problem}`)
	end
end

-- How far the camera can go before it meets a wall.
local function clear(from: Vector3, to: Vector3, character: Model): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(from, to - from, params)
	return if hit then from + (to - from).Unit * math.max(hit.Distance - 1, 0.5) else to
end

-- Your real character waits out of sight while its double walks into the portal.
local function hider(character: Model): (on: boolean) -> ()
	local parts: { BasePart | Decal } = {}
	local signs: { BillboardGui } = {}
	for _, thing in character:GetDescendants() do
		if thing:IsA("BasePart") or thing:IsA("Decal") then
			table.insert(parts, thing)
		elseif thing:IsA("BillboardGui") and thing.Enabled then
			table.insert(signs, thing)
		end
	end
	return function(hidden)
		for _, part in parts do
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
		for _, sign in signs do
			sign.Enabled = not hidden
		end
	end
end

-- `trade` returns whether the rebirth worked, and the words to show then.
-- Returns false if there was no film and nothing was asked, so the caller can do the
-- trade without one.
function GateFilm.rebirth(gate: Model, trade: () -> (boolean, string, string)): boolean
	local character = Players.LocalPlayer.Character
	local root = rootOf(character)
	if character == nil or root == nil then
		return false
	end
	local stage = Cutscene.start()
	if stage == nil then
		return false
	end
	local set = build(gate)
	if set == nil then
		stage.finish()
		return false
	end
	local hide = hider(character)
	local double: LaunchPilot.Double? = nil
	local asked = false
	local ok, problem = pcall(function()
		local eyes = takePlace(set, character, root)
		double = LaunchPilot.build(character)
		local walker = double
		if walker then
			-- What the double carries stays visible: it only leaves that out when it sits.
			LaunchPilot.update(walker, "Stand", set.Foot * CFrame.new(START) * CFrame.Angles(0, math.pi, 0))
		end
		local rumble = Cutscene.sound("ThunderFar", 0.8, 0.75)

		-- From the grass in front of the ring to the middle of the portal, up two steps.
		local function walk(pose: string, x: number)
			if walker then
				hide(true)
				local z = START.Z * (1 - x)
				local up = 0.85 * ease(z, -5.4, -3.8)
				LaunchPilot.update(walker, pose, set.Foot * CFrame.new(0, up, z) * CFrame.Angles(0, math.pi, 0))
			end
		end

		-- One last look at who you were.
		local going = stage.play(1.4, function(t)
			local eye, look = faceView(set, eyes, 4.8 - 1.2 * ease(t, 0, 1.4), -1)
			walk("Stand", 0)
			set.FaceLight.Brightness = 0.5 + 0.3 * math.sin(t * 5)
			light(set, 1, 1, 0.2 * t, 1 - 0.4 * t / 1.4)
			return { Eye = eye, Look = look, Fov = 40 - 4 * t / 1.4, Dark = 0.3 * t / 1.4 }
		end)
		-- Behind you: the ring pulls you in.
		going = going
			and stage.play(2, function(t)
				local x = t / 2
				walk("Walk", 0.72 * x)
				set.FaceLight.Brightness = 0
				light(set, 1, 1 + x, 0.28 + 0.6 * x, 0.6)
				return {
					Eye = between(set, Vector3.new(1.8, 5.4, -14.5), Vector3.new(3.4, 4.2, -18), ease(t, -0.6, 2)),
					Look = (set.Foot * CFrame.new(0, 4.8, 0)).Position,
					Fov = 58,
					Dark = 0.3,
					Shake = 0.06 + 0.16 * x,
				}
			end)
		-- From the side, close: the last step.
		going = going
			and stage.play(0.8, function(t)
				local x = t / 0.8
				walk("Walk", 0.72 + 0.28 * x)
				light(set, 1, 1.5 + 0.5 * x, 0.9, 0.6 - 0.4 * x)
				return {
					Eye = between(set, Vector3.new(6.2, 4.4, -6), Vector3.new(5.4, 4.4, -5), x),
					Look = (set.Foot * CFrame.new(0, 4, START.Z * 0.14)).Position,
					Fov = 48,
					Dark = 0.35,
					Shake = 0.25,
				}
			end)
		if stage.isStopped() then
			return -- died on the way, so there is nothing to trade
		end

		-- Black and silent. The server does the rebirth in here.
		stage.setSkip(false)
		if rumble then
			rumble:Stop()
		end
		local worked, title, below = false, "", ""
		local answered = false
		asked = true
		task.spawn(function()
			local fine, a, b, c = pcall(trade)
			if fine then
				worked, title, below = a, b, c
			end
			answered = true
		end)
		local eye, look = faceView(set, eyes, 4, 0)
		local function black(): Cutscene.View
			hide(true)
			return { Eye = eye, Look = look, Fov = 40, Cover = 1, Hush = 1 }
		end
		local waited = os.clock()
		repeat
			stage.play(0.1, black)
			local home = (root.Position - set.Foot.Position).Magnitude > GONE
			local long = os.clock() - waited
			-- Never shorter than a breath. The move home can arrive after the answer.
			local ready = answered and (not worked or home or long > Config.Cutscenes.AnswerTime)
		until (ready and long > 0.6) or long > Config.Cutscenes.AnswerTime * 2 or stage.isStopped()
		if walker then
			LaunchPilot.destroy(walker)
			double = nil
		end
		hide(false)
		if not worked or stage.isStopped() then
			return
		end

		-- Home. Close on you, then the camera swings around behind you and pulls back, to
		-- show where you start again. It ends about where your own camera takes over.
		stage.setSkip(true)
		stage.setTitle(title, below, GOLD)
		Cutscene.sound("ThunderNear", 0.9, 1.35)
		Cutscene.sound(if WorldSound.has("Rebirth") then "Rebirth" else "Win", 0.7, 1)
		local middle = heights(character, root)
		stage.play(HOME_TIME, function(t)
			local head = root.Position + Vector3.new(0, eyes - middle, 0)
			local ahead = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			ahead = if ahead.Magnitude > 0.01 then ahead.Unit else Vector3.zAxis
			local pull = ease(t, 0.7, HOME_TIME)
			local around = CFrame.Angles(0, math.rad(160) * pull, 0) * ahead
			local at = head + around * (5 + 12 * pull) + Vector3.new(0, 0.2 + 7.5 * pull, 0)
			wave(set, CFrame.new(root.Position - Vector3.new(0, middle - 0.2, 0)), t, 1.5, 90)
			return {
				Eye = clear(head, at, character),
				Look = head + ahead * 7 * pull,
				Fov = 44 + 22 * pull,
				Shake = 0.6 * (1 - ease(t, 0, 0.8)),
				Cover = 1 - ease(t, 0, 0.7),
				CoverColor = FLASH,
				Hush = 1 - ease(t, 0.5, 2),
				Title = ease(t, 0.35, 0.75) * (1 - ease(t, HOME_TIME - 0.4, HOME_TIME)),
			}
		end)
	end)
	if double then
		LaunchPilot.destroy(double)
	end
	hide(false)
	destroy(set)
	stage.finish()
	if not ok then
		warn(`[GateFilm] {problem}`)
	end
	return asked or ok
end

return GateFilm
