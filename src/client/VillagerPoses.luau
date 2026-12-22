--!strict
--[[
	VillagerPoses: what villagers do with their arms and legs.

	Each pose is worked out from the time alone, so any villager can switch from
	one to another at any moment.
]]

local VillagerTypes = require(script.Parent.VillagerTypes)

type Pose = VillagerTypes.Pose

local VillagerPoses = {}

local MUG = Vector3.new(0.85, 2.95, -0.85) -- where a hand holds a mug, upright

local sin, cos, pi = math.sin, math.cos, math.pi

-- Eases a number from 0 to 1 so movement starts and stops softly.
local function ease(t: number): number
	return t * t * (3 - 2 * t)
end

-- Rises from 0 to 1 during the `up` share of a cycle, then drops back faster and faster.
local function stroke(cycle: number, up: number): number
	return if cycle < up then ease(cycle / up) else 1 - ((cycle - up) / (1 - up)) ^ 2
end

-- `stride` goes up as the villager covers ground. `carrying` keeps the left
-- arm still beside a basket.
function VillagerPoses.walk(stride: number, carrying: boolean): Pose
	local s, c = sin(stride), cos(stride)
	return {
		Lean = 0.05,
		Turn = -s * 0.09,
		Tip = c * 0.025,
		HeadTurn = s * 0.08,
		HeadNod = 0.02,
		LeftArm = if carrying then -s * 0.08 else -s * 0.5,
		RightArm = s * 0.5,
		LeftOut = if carrying then 0.32 else 0.09,
		LeftElbow = if carrying then 0.35 else 0.3 - s * 0.16,
		RightElbow = 0.3 + s * 0.16,
		LeftLeg = s * 0.5 + math.max(0, c) * 0.16,
		RightLeg = -s * 0.5 + math.max(0, -c) * 0.16,
		-- The knee bends while its leg swings forward.
		LeftKnee = -0.06 - math.max(0, c) ^ 1.5 * 0.85,
		RightKnee = -0.06 - math.max(0, -c) ^ 1.5 * 0.85,
	}
end

-- Where the hands go while someone stands around, from the hips. The right hand;
-- the left is its mirror image.
local BESIDE = Vector3.new(0.93, -0.06, -0.2)
local IN_FRONT = Vector3.new(0.09, 0.02, -0.62)
local ON_HIP = Vector3.new(0.66, 0.2, -0.16)
local MIRROR = Vector3.new(-1, 1, 1)

-- Hands hang, then fold in front, hang again, then one goes to the hip.
local function restHands(pose: Pose, time: number)
	local step = time / 14
	local place, share = math.floor(step) % 4, step % 1
	-- In during the first tenth of a step, out during the last tenth.
	local there = ease(math.clamp(math.min(share, 1 - share) * 10, 0, 1))
	local breath = Vector3.new(0, sin(time * 1.6) * 0.012, 0)
	local left, right = BESIDE, BESIDE
	if place == 1 then
		left, right = IN_FRONT + Vector3.new(0, 0.05, -0.05), IN_FRONT
	elseif place == 3 then
		right = ON_HIP
	end
	pose.LeftHand = BESIDE:Lerp(left, there) * MIRROR + breath
	pose.RightHand = BESIDE:Lerp(right, there) + breath
end

-- Puts the weight on one leg: `side` goes from -1 (left) to 1 (right). The hips move
-- over that foot, the shoulders tilt back the other way and the free knee bends.
local function rest(pose: Pose, side: number)
	local left, right = math.max(0, -side), math.max(0, side)
	pose.Shift = side * 0.13
	pose.Tip = (pose.Tip or 0) + side * 0.055
	pose.HeadTip = (pose.HeadTip or 0) - side * 0.04
	pose.LeftLeg = 0.03 + right * 0.2
	pose.LeftKnee = -0.04 - right * 0.3
	pose.RightLeg = 0.03 + left * 0.2
	pose.RightKnee = -0.04 - left * 0.3
end

-- Breathing, looking around and shifting weight from foot to foot. With `resting`
-- the hands also find things to do, for people who stay where they are.
function VillagerPoses.stand(time: number, resting: boolean?): Pose
	local pose: Pose = {
		HeadTurn = sin(time * 0.5) * 0.35,
		HeadNod = sin(time * 0.7) * 0.05,
		HeadTip = sin(time * 0.37) * 0.05,
		Lean = sin(time * 1.6) * 0.008,
		LeftArm = 0.04 + sin(time * 1.1) * 0.04,
		RightArm = 0.04 - sin(time * 1.1) * 0.04,
		LeftOut = 0.1 + sin(time * 1.6) * 0.012,
		RightOut = 0.1 + sin(time * 1.6) * 0.012,
		Turn = sin(time * 0.4) * 0.06,
	}
	-- Stays on one leg for a while, then changes over.
	rest(pose, math.clamp(sin(time * 0.31) * 2.4, -1, 1))
	if resting then
		restHands(pose, time)
	end
	return pose
end

-- `amount` (0 to 1) raises the right arm into a wave.
function VillagerPoses.wave(time: number, amount: number, resting: boolean?): Pose
	local pose = VillagerPoses.stand(time, resting)
	local up = ease(amount)
	pose.HeadTurn = (pose.HeadTurn or 0) * (1 - up)
	pose.HeadTip = (pose.HeadTip or 0) * (1 - up) + up * 0.08
	-- The hand travels up beside the head, then rocks side to side.
	if up > 0.02 then
		local from = pose.RightHand or BESIDE
		local rock = sin(time * 9) * 0.22 * up
		pose.RightHand = from:Lerp(Vector3.new(1.14, 2.15, -0.4), up) + Vector3.new(rock, 0, -sin(up * pi) * 0.5)
		pose.PalmOut = up > 0.5
	end
	return pose
end

-- Facing someone who has come up to them. A tool stays in the right hand, held
-- still and out of the way. `talking` moves the free hand along with the words.
function VillagerPoses.attend(time: number, tool: string?, talking: boolean): Pose
	local pose = VillagerPoses.stand(time)
	pose.HeadTurn, pose.Turn = 0, 0
	if tool == "Hoe" then
		pose.Tool = CFrame.lookAt(Vector3.new(1, 2.75, -0.35), Vector3.new(1.35, 0.3, -2.4))
	elseif tool == "Broom" then
		pose.Tool = CFrame.lookAt(Vector3.new(1, 3.3, -0.4), Vector3.new(1.45, 0.12, -2.8))
	elseif tool == "Hammer" then
		pose.Tool = CFrame.lookAt(Vector3.new(1.05, 2.05, -0.2), Vector3.new(1.2, 0.6, -0.75))
	elseif tool == "Mug" then
		pose.Tool = CFrame.new(MUG) * CFrame.Angles(0, 0.35, 0)
	end
	if talking then
		local beat = 0.5 + 0.5 * sin(time * 2.4)
		pose.LeftHand = Vector3.new(-0.5 - beat * 0.3, 0.5 + beat * 0.45, -0.88)
		pose.HeadNod = sin(time * 3.3) * 0.06
		pose.HeadTip = sin(time * 1.3) * 0.06
	end
	return pose
end

local JOBS: { [string]: (time: number) -> Pose } = {
	-- Chatting with both hands.
	Talk = function(t)
		local beat, other = 0.5 + 0.5 * sin(t * 2.1), 0.5 + 0.5 * sin(t * 1.7 + 1)
		return {
			HeadNod = sin(t * 3.3) * 0.07,
			HeadTurn = sin(t * 0.8) * 0.12,
			HeadTip = sin(t * 1.3) * 0.07,
			LeftHand = Vector3.new(-0.5 - other * 0.25, 0.55 + other * 0.35, -0.85),
			RightHand = Vector3.new(0.5 + beat * 0.3, 0.55 + beat * 0.5, -0.9),
			Turn = sin(t * 1.2) * 0.08,
			Shift = 0.12,
			Tip = 0.05,
			LeftLeg = 0.24,
			LeftKnee = -0.34,
		}
	end,
	-- Arms folded, nodding along.
	Listen = function(t)
		local nod = math.max(0, sin(t * 1.6)) ^ 4
		return {
			HeadNod = nod * 0.18,
			HeadTurn = sin(t * 0.45) * 0.1,
			HeadTip = 0.06 + sin(t * 0.6) * 0.04,
			LeftHand = Vector3.new(0.34, 0.92 + sin(t * 1.6) * 0.012, -0.55),
			RightHand = Vector3.new(-0.34, 0.8 + sin(t * 1.6) * 0.012, -0.68),
			Turn = sin(t * 0.6) * 0.05,
			Shift = -0.13,
			Tip = -0.06,
			RightLeg = 0.24,
			RightKnee = -0.32,
		}
	end,
	-- Seats are 1.65 studs high. Hands rest on the knees.
	Sit = function(t)
		return {
			Seat = 1.93,
			Lean = 0.06 + sin(t * 0.9) * 0.015,
			HeadTurn = sin(t * 0.4) * 0.45,
			HeadNod = 0.04,
			LeftHand = Vector3.new(-0.38, 0.34, -0.86),
			RightHand = Vector3.new(0.38, 0.34, -0.86),
			LeftLeg = pi / 2 - 0.12,
			RightLeg = pi / 2 - 0.08,
			LeftKnee = -pi / 2 + 0.02 + sin(t * 1.3) * 0.05,
			RightKnee = -pi / 2 + 0.22,
		}
	end,
	-- Sitting on the end of the jetty with a rod.
	Fish = function(t)
		local tug = math.max(0, sin(t * 0.55)) ^ 12
		return {
			Seat = 0.3,
			Lean = 0.08 - tug * 0.2,
			HeadNod = 0.1,
			HeadTurn = sin(t * 0.3) * 0.15,
			Tool = CFrame.new(0.32, 1.1 + tug * 0.15, -1.15)
				* CFrame.Angles(0.42 + tug * 0.3 + sin(t * 1.1) * 0.02, 0, 0),
			ToolReach = -0.35,
			LeftLeg = pi / 2 - 0.05,
			RightLeg = pi / 2 - 0.05,
			LeftKnee = -pi / 2 + sin(t * 1.7) * 0.18,
			RightKnee = -pi / 2 - sin(t * 1.7) * 0.18,
		}
	end,
	-- The hoe goes up slowly and down fast.
	Hoe = function(t)
		local up = stroke((t * 0.5) % 1, 0.62)
		local grip = Vector3.new(0.22, 2.75 + up * 0.55, -0.5 - up * 0.1)
		return {
			Lean = 0.42 - up * 0.24,
			HeadNod = 0.12,
			Turn = 0.12,
			Tool = CFrame.lookAt(grip, Vector3.new(0, 0.95 + up * 3.1, -3.1)),
			ToolReach = 1.25,
			LeftLeg = 0.38,
			RightLeg = -0.3,
			LeftKnee = -0.42 + up * 0.14,
			RightKnee = -0.08,
		}
	end,
	Smith = function(t)
		local up = stroke((t * 1.05) % 1, 0.65)
		return {
			Lean = 0.2 - up * 0.06,
			HeadNod = 0.24,
			Turn = up * -0.16,
			Tool = CFrame.new(0.42 + up * 0.35, 3.15 + up * 0.95, -1.1 + up * 0.4)
				* CFrame.Angles(-0.05 + up * 1.75, 0, 0),
			LeftHand = Vector3.new(-0.42, 0.5, -1.05),
			LeftLeg = 0.22,
			LeftKnee = -0.26,
			RightLeg = -0.18,
		}
	end,
	Sweep = function(t)
		local s = sin(t * 2.2)
		return {
			Lean = 0.16,
			Turn = s * 0.22,
			HeadNod = 0.22,
			HeadTurn = -s * 0.1,
			Tool = CFrame.lookAt(Vector3.new(0.18 + s * 0.12, 3.45, -0.72), Vector3.new(-s * 1.15, 0.12, -2.95)),
			ToolReach = 1.2,
			LeftLeg = 0.2,
			LeftKnee = -0.2,
			RightLeg = -0.12,
		}
	end,
	-- Reaching up into a tree, then down to a basket.
	Pick = function(t)
		local up = ease(0.5 + 0.5 * sin(t * 1.1))
		return {
			Lean = 0.34 * (1 - up),
			HeadNod = 0.25 - up * 0.6,
			RightHand = Vector3.new(0.42, 0.45 + up * 2.25, -0.95 + up * 0.25),
			LeftHand = Vector3.new(-0.42, 0.4 + up * 1.3, -0.9),
			LeftLeg = 0.15,
			LeftKnee = -0.22,
		}
	end,
	-- Rearranging the goods and calling out to customers.
	Seller = function(t)
		local calling = math.max(0, sin(t * 0.5)) ^ 3
		local busy = 1 - calling
		return {
			Lean = 0.14 * busy,
			HeadNod = 0.16 * busy - calling * 0.05,
			HeadTurn = sin(t * 0.6) * 0.4,
			LeftHand = Vector3.new(-0.42 + sin(t * 1.7) * 0.12 * busy, 0.3 + calling * 0.25, -1.0),
			RightHand = Vector3.new(
				0.42 + sin(t * 1.4) * 0.14 * busy + calling * 0.55,
				0.3 + calling * 1.0,
				-1.0 + calling * 0.1
			),
		}
	end,
	-- Looking up at the northern lights. Now and then an arm goes up to point.
	Gaze = function(t)
		local pose = VillagerPoses.stand(t)
		local point = ease(math.clamp(sin(t * 0.42) * 4 - 2.6, 0, 1))
		pose.Lean = -0.09
		pose.HeadNod = -0.52 + sin(t * 0.4) * 0.06
		pose.HeadTurn = sin(t * 0.23) * 0.3
		if point > 0.02 then
			pose.RightHand = Vector3.new(0.92, -0.2 + point * 2.4, -0.1 - point * 0.95)
		end
		return pose
	end,
	-- The same, sitting on a blanket and leaning back on both hands.
	GazeSit = function(t)
		return {
			Seat = 0.42,
			Lean = -0.34 + sin(t * 0.8) * 0.012,
			HeadNod = -0.34 + sin(t * 0.4) * 0.05,
			HeadTurn = sin(t * 0.27) * 0.3,
			HeadTip = sin(t * 0.33) * 0.06,
			LeftArm = -0.55,
			RightArm = -0.55,
			LeftOut = 0.3,
			RightOut = 0.3,
			LeftElbow = 0.1,
			RightElbow = 0.1,
			LeftLeg = pi / 2 - 0.04,
			RightLeg = pi / 2 + 0.52,
			LeftKnee = -0.05,
			RightKnee = -1.12 + sin(t * 1.1) * 0.03,
		}
	end,
	-- Bent over the eyepiece of a telescope.
	Stargaze = function(t)
		return {
			Lean = 0.4 + sin(t * 0.7) * 0.02,
			HeadNod = -0.42,
			HeadTip = 0.12,
			LeftHand = Vector3.new(-0.3, 1.05, -1.05),
			RightHand = Vector3.new(0.34, 0.9 + sin(t * 0.9) * 0.03, -1.15),
			LeftLeg = 0.3,
			LeftKnee = -0.32,
			RightLeg = -0.16,
			RightKnee = -0.1,
		}
	end,
	Serve = function(t)
		local pose = VillagerPoses.stand(t)
		pose.HeadTurn = sin(t * 0.5) * 0.5
		pose.Tool = CFrame.new(MUG + Vector3.new(0, sin(t * 0.9) * 0.06, 0)) * CFrame.Angles(0, 0.35, 0)
		pose.Turn = sin(t * 0.35) * 0.2
		return pose
	end,
}

JOBS.GazeChild = JOBS.Gaze
JOBS.Skins = JOBS.Seller

function VillagerPoses.forJob(job: string, time: number): Pose
	local pose = JOBS[job]
	return if pose then pose(time) else VillagerPoses.stand(time, true)
end

return VillagerPoses
