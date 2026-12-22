--!strict
--[[
	RabbitRig: puts a rabbit together from its painted pieces and bends it. A hop
	is a short row of key poses: crouch, push off, stretch, gather, land.
	Numbers are studs, it looks along -Z, and angles turn about X.
]]

local WildlifeMeshes = require(script.Parent.WildlifeMeshes)

local RabbitRig = {}

export type Coat = "Brown" | "Gray"
export type Pose = {
	Hop: number, -- 0 to 1 through a hop, 0 = sitting
	Power: number, -- 0 to 1, how long and high the hops are
	Sit: number, -- 1 = up on its hind legs, looking around
	Head: number, -- nod, negative is down
	Yaw: number,
	Ears: number, -- 0 = up, 1 = flat on the back
	Twitch: number, -- one ear turns
}
type Piece = { Piece: WildlifeMeshes.Placed, Joint: Vector3 }
export type Rig = { Scale: number, Pieces: { [string]: Piece } }
type Move = (BasePart, CFrame) -> ()

local SPINE, HEAD = WildlifeMeshes.joint("RabbitChestBrown"), WildlifeMeshes.joint("RabbitHeadBrown")
local TAIL, FOOT = WildlifeMeshes.joint("RabbitTailBrown"), WildlifeMeshes.joint("RabbitFootBrown")
local ARM, THIGH = WildlifeMeshes.joint("RabbitArmRightBrown"), WildlifeMeshes.joint("RabbitThighRightBrown")
local HAUNCH = Vector3.new(0, 0.1, 0.5) -- it rocks about its hind feet

-- How far through the hop, then: height, tilt, spine, arms, thighs, hind feet.
local KEYS: { { number } } = {
	{ 0, 0, 0, 0, 0, 0, 0 },
	{ 0.14, 0.02, 0.2, 0.1, 0.35, -0.35, -0.55 },
	{ 0.32, 0.75, 0.24, 0.22, 1.05, -1, -1.75 },
	{ 0.52, 1, 0, 0, 0.75, -0.75, -1.9 },
	{ 0.7, 0.62, -0.26, -0.3, 0.35, 0.2, -0.8 },
	{ 0.85, 0.08, -0.22, -0.34, -0.35, 0.55, 0.1 },
	{ 1, 0, 0, 0, 0, 0, 0 },
}

local function key(hop: number, column: number): number
	for i = 2, #KEYS do
		if hop <= KEYS[i][1] then
			local a, b = KEYS[i - 1], KEYS[i]
			local t = (hop - a[1]) / (b[1] - a[1])
			t = t * t * (3 - 2 * t)
			return a[column] + (b[column] - a[column]) * t
		end
	end
	return 0
end

function RabbitRig.new(parent: Instance, coat: Coat, scale: number): Rig
	local rig: Rig = { Scale = scale, Pieces = {} }
	local function add(name: string, piece: string)
		piece = `Rabbit{piece}{coat}`
		local shadow = name == "Rump" or name == "Chest" or name == "Head"
		rig.Pieces[name] =
			{ Piece = WildlifeMeshes.make(parent, piece, scale, shadow), Joint = WildlifeMeshes.joint(piece) }
	end
	for _, name in { "Rump", "Chest", "Head", "Tail" } do
		add(name, name)
	end
	for _, name in { "EarRight", "EarLeft", "ArmRight", "ArmLeft", "ThighRight", "ThighLeft" } do
		add(name, name)
	end
	add("FootRight", "Foot")
	add("FootLeft", "Foot")
	return rig
end

function RabbitRig.destroy(rig: Rig)
	for _, piece in rig.Pieces do
		piece.Piece.Part:Destroy()
	end
end

function RabbitRig.pose(rig: Rig, ground: CFrame, pose: Pose, move: Move)
	local scale, hop, power = rig.Scale, pose.Hop, 0.55 + pose.Power * 0.45
	local function put(name: string, at: CFrame)
		local piece = rig.Pieces[name].Piece
		move(piece.Part, ground * CFrame.new(at.Position * scale) * at.Rotation * piece.Offset)
	end
	local height = key(hop, 2) * (0.35 + pose.Power * 0.75)
	local rump = CFrame.new(0, height, 0)
		* CFrame.new(HAUNCH)
		* CFrame.Angles(key(hop, 3) * power + pose.Sit * 0.35, 0, 0)
		* CFrame.new(-HAUNCH)
	put("Rump", rump * CFrame.new(SPINE))
	put("Tail", rump * CFrame.new(TAIL))
	local chest = rump * CFrame.new(SPINE) * CFrame.Angles(key(hop, 4) * power + pose.Sit * 0.5, 0, 0)
	put("Chest", chest)
	local head = chest
		* CFrame.new(HEAD - SPINE)
		* CFrame.Angles(0, pose.Yaw, 0)
		* CFrame.Angles(pose.Head - pose.Sit * 0.75 - (key(hop, 3) + key(hop, 4)) * power * 0.8, 0, 0)
	put("Head", head)
	for _, flip in { 1, -1 } do
		local name = if flip == 1 then "Right" else "Left"
		local ear = rig.Pieces["Ear" .. name].Joint - HEAD
		local turn = if flip == 1 then pose.Twitch else 0
		put("Ear" .. name, head * CFrame.new(ear) * CFrame.Angles(pose.Ears * 1.15, -turn * 0.7, 0))

		-- The left legs run a touch behind the right ones.
		local own = math.clamp(hop - (if flip == 1 then 0 else 0.035), 0, 1)
		local arm = Vector3.new(ARM.X * flip, ARM.Y, ARM.Z) - SPINE
		put("Arm" .. name, chest * CFrame.new(arm) * CFrame.Angles(key(own, 5) * power - pose.Sit * 0.95, 0, 0))

		local thigh = CFrame.new(THIGH.X * flip, THIGH.Y, THIGH.Z)
		local leg = rump * thigh * CFrame.Angles(key(own, 6) * power - pose.Sit * 0.35, 0, 0)
		put("Thigh" .. name, leg)
		local heel = leg * CFrame.new((FOOT.X - THIGH.X) * flip, FOOT.Y - THIGH.Y, FOOT.Z - THIGH.Z)
		put("Foot" .. name, CFrame.new(heel.Position) * CFrame.Angles(key(own, 7) * power, 0, 0))
	end
end

return RabbitRig
