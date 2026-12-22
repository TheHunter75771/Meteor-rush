--!strict
--[[
	DeerRig: puts a deer together from its painted pieces and bends it.

	The legs are worked out from the feet: a hoof is given a spot on the ground,
	and the joints above it follow. That way hooves stay planted while the body
	moves over them, instead of sliding.

	All numbers are studs on a full-grown deer that looks along -Z with the
	ground at Y 0. An angle turns about the X axis: positive lifts the front.
]]

local WildlifeMeshes = require(script.Parent.WildlifeMeshes)

local DeerRig = {}

export type Look = "Buck" | "Doe" | "Fawn"
export type Leg = { Reach: number, Lift: number } -- how far ahead of its standing spot, and how high
export type Pose = {
	Bob: number, -- body up or down
	Pitch: number, -- body tilt
	Neck: number, -- the whole neck, 0 = standing
	Head: number,
	Yaw: number, -- looking to the side with neck and head
	EarLeft: number,
	EarRight: number,
	Tail: number, -- 0 hangs down, 1 is flagged up
	Legs: { Leg }, -- front right, front left, hind right, hind left
}
type Piece = { Piece: WildlifeMeshes.Placed, Joint: Vector3 }
export type Rig = { Scale: number, Pieces: { [string]: Piece } }
type Move = (BasePart, CFrame) -> ()

local function joint(piece: string): Vector3
	return WildlifeMeshes.joint(piece)
end
local NECK, NAPE, HEAD, TAIL = joint("DeerNeck"), joint("DeerNape"), joint("DeerHead"), joint("DeerTail")
local SHOULDER, KNEE = joint("DeerArmRight"), joint("DeerCannon")
local HIP, STIFLE, HOCK = joint("DeerThighRight"), joint("DeerShank"), joint("DeerFoot")
local FRONT_HOOF, HIND_HOOF = Vector3.new(0.27, 0, -1.03), Vector3.new(0.28, 0, 1.22)
local CENTER = Vector3.new(0, 3, 0) -- the body tilts about this

local SHADOWS = { DeerBody = true, DeerBodyFawn = true, DeerNeck = true, DeerNape = true, DeerHead = true }

-- The direction of a line seen from the side, as an angle about X.
local function side(from: Vector3, to: Vector3): number
	return math.atan2(to.Z - from.Z, to.Y - from.Y)
end

local function span(from: Vector3, to: Vector3): number
	return math.sqrt((to.Y - from.Y) ^ 2 + (to.Z - from.Z) ^ 2)
end

local ARM, CANNON = span(SHOULDER, KNEE), span(KNEE, FRONT_HOOF)
local ARM_REST, CANNON_REST = side(SHOULDER, KNEE), side(KNEE, FRONT_HOOF)
local THIGH, SHANK = span(HIP, STIFLE), span(STIFLE, HOCK)
local THIGH_REST, SHANK_REST = side(HIP, STIFLE), side(STIFLE, HOCK)
local SCAPULA = 0.24 -- the shoulder blade glides this far to help a leg reach

-- Two bones from `top` to `goal`, with the middle joint bending forward.
-- Returns the top (it may glide a little), and the two angles.
local function reach(
	top: Vector3,
	goal: Vector3,
	upper: number,
	lower: number,
	glide: number
): (Vector3, number, number)
	local far = span(top, goal)
	local longest = (upper + lower) * 0.998
	if far > longest then
		local help = math.min(far - longest, glide) / far
		top += Vector3.new(0, goal.Y - top.Y, goal.Z - top.Z) * help
		far = span(top, goal)
	end
	far = math.clamp(far, math.abs(upper - lower) + 0.05, longest)
	local bend = math.acos(math.clamp((upper ^ 2 + far ^ 2 - lower ^ 2) / (2 * upper * far), -1, 1))
	local first = side(top, goal) + bend
	-- Where the middle joint is now, and on to the goal from there.
	local middle = top + Vector3.new(0, math.cos(first), math.sin(first)) * upper
	return top, first, side(middle, goal)
end

local function mirror(v: Vector3, flip: number): Vector3
	return Vector3.new(v.X * flip, v.Y, v.Z)
end

function DeerRig.new(parent: Instance, look: Look, scale: number): Rig
	local rig: Rig = { Scale = scale, Pieces = {} }
	local function add(name: string, piece: string)
		rig.Pieces[name] = {
			Piece = WildlifeMeshes.make(parent, piece, scale, SHADOWS[piece] == true),
			Joint = joint(piece),
		}
	end
	add("Body", if look == "Fawn" then "DeerBodyFawn" else "DeerBody")
	for _, name in { "Neck", "Nape", "Head", "EarRight", "EarLeft", "Tail" } do
		add(name, "Deer" .. name)
	end
	for _, end_ in { "Right", "Left" } do
		add("Arm" .. end_, "DeerArm" .. end_)
		add("Thigh" .. end_, "DeerThigh" .. end_)
		add("Cannon" .. end_, "DeerCannon")
		add("Shank" .. end_, "DeerShank")
		add("Foot" .. end_, "DeerFoot")
	end
	if look == "Buck" then
		add("Antlers", "DeerAntlers")
	end
	return rig
end

function DeerRig.destroy(rig: Rig)
	for _, piece in rig.Pieces do
		piece.Piece.Part:Destroy()
	end
end

-- Moves every piece. `ground` is the spot between the feet, looking along -Z.
function DeerRig.pose(rig: Rig, ground: CFrame, pose: Pose, move: Move)
	local scale = rig.Scale
	local body = CFrame.new(CENTER + Vector3.yAxis * pose.Bob) * CFrame.Angles(pose.Pitch, 0, 0) * CFrame.new(-CENTER)
	-- `at` is where a joint is, in the deer's own studs, and which way it turned.
	local function put(name: string, at: CFrame)
		local piece = rig.Pieces[name]
		if piece then
			move(piece.Piece.Part, ground * CFrame.new(at.Position * scale) * at.Rotation * piece.Piece.Offset)
		end
	end
	put("Body", body * CFrame.new(rig.Pieces.Body.Joint))
	put("Tail", body * CFrame.new(TAIL) * CFrame.Angles(-pose.Tail * 2.3, 0, 0))

	local neck = body * CFrame.new(NECK) * CFrame.Angles(0, pose.Yaw * 0.25, 0) * CFrame.Angles(pose.Neck * 0.55, 0, 0)
	local nape = neck
		* CFrame.new(NAPE - NECK)
		* CFrame.Angles(0, pose.Yaw * 0.35, 0)
		* CFrame.Angles(pose.Neck * 0.45, 0, 0)
	local head = nape * CFrame.new(HEAD - NAPE) * CFrame.Angles(0, pose.Yaw * 0.4, 0) * CFrame.Angles(pose.Head, 0, 0)
	put("Neck", neck)
	put("Nape", nape)
	put("Head", head)
	put("Antlers", head)
	for _, ear in { { "EarRight", pose.EarRight, -1 }, { "EarLeft", pose.EarLeft, 1 } } do
		local name = ear[1] :: string
		put(
			name,
			head
				* CFrame.new(rig.Pieces[name].Joint - HEAD)
				* CFrame.Angles(0, (ear[2] :: number) * (ear[3] :: number), 0)
		)
	end

	for i, leg in pose.Legs do
		local flip = if i % 2 == 1 then 1 else -1
		local name = if flip == 1 then "Right" else "Left"
		local front = i <= 2
		local rest = mirror(if front then FRONT_HOOF else HIND_HOOF, flip)
		-- The hoof stays on the ground, whatever the body does.
		local hoof = body:PointToObjectSpace(rest + Vector3.new(0, leg.Lift, -leg.Reach))
		if front then
			local top, arm, cannon = reach(mirror(SHOULDER, flip), hoof, ARM, CANNON, SCAPULA)
			local upper = body * CFrame.new(top) * CFrame.Angles(arm - ARM_REST, 0, 0)
			put("Arm" .. name, upper)
			local knee = (upper * CFrame.new(mirror(KNEE - SHOULDER, flip))).Position
			put("Cannon" .. name, CFrame.new(knee) * body.Rotation * CFrame.Angles(cannon - CANNON_REST, 0, 0))
		else
			-- The long foot leans with the step, and folds when it is lifted.
			local lean = math.clamp(leg.Reach * 0.34 - leg.Lift * 0.75, -1.5, 0.6)
			local turned = CFrame.Angles(lean, 0, 0)
			local goal = hoof + turned * mirror(HOCK - HIND_HOOF, flip)
			local top, thigh, shank = reach(mirror(HIP, flip), goal, THIGH, SHANK, 0.12)
			local upper = body * CFrame.new(top) * CFrame.Angles(thigh - THIGH_REST, 0, 0)
			put("Thigh" .. name, upper)
			local stifle = upper * CFrame.new(mirror(STIFLE - HIP, flip))
			local lower = CFrame.new(stifle.Position) * body.Rotation * CFrame.Angles(shank - SHANK_REST, 0, 0)
			put("Shank" .. name, lower)
			local hock = (lower * CFrame.new(mirror(HOCK - STIFLE, flip))).Position
			put("Foot" .. name, CFrame.new(hock) * body.Rotation * turned)
		end
	end
end

return DeerRig
