--!strict
--[[
	VillagerPoses: what villagers do with their arms and legs.

	Each pose is worked out from the time alone, so any villager can switch from
	one to another at any moment.
]]

local Villager = require(script.Parent.Villager)

type Pose = Villager.Pose

local VillagerPoses = {}

local sin, cos, pi = math.sin, math.cos, math.pi

-- `stride` goes up as the villager covers ground. `carrying` keeps the left
-- arm bent around a basket.
function VillagerPoses.walk(stride: number, carrying: boolean): Pose
	local s = sin(stride)
	return {
		Lean = 0.05,
		Turn = s * 0.06,
		HeadTurn = -s * 0.04,
		LeftArm = if carrying then 0.35 else -s * 0.55,
		RightArm = s * 0.55,
		LeftElbow = if carrying then 0.5 else 0.3,
		RightElbow = 0.3,
		LeftLeg = s * 0.55,
		RightLeg = -s * 0.55,
		-- The knee bends while its leg swings forward.
		LeftKnee = -math.max(0, cos(stride)) * 0.8,
		RightKnee = -math.max(0, -cos(stride)) * 0.8,
		Lift = math.abs(cos(stride)) * 0.07,
	}
end

function VillagerPoses.stand(time: number): Pose
	return {
		HeadTurn = sin(time * 0.5) * 0.35,
		HeadNod = sin(time * 0.7) * 0.05,
		LeftArm = sin(time * 1.1) * 0.05,
		RightArm = -sin(time * 1.1) * 0.05,
		Turn = sin(time * 0.4) * 0.05,
	}
end

-- `amount` (0 to 1) raises the right arm into a wave.
function VillagerPoses.wave(time: number, amount: number): Pose
	local pose = VillagerPoses.stand(time)
	pose.HeadTurn = (pose.HeadTurn or 0) * (1 - amount)
	pose.RightOut = amount * 2.5
	pose.RightElbow = 0.12
	pose.Turn = amount * sin(time * 8) * 0.04
	pose.RightArm = amount * sin(time * 8) * 0.35
	return pose
end

local JOBS: { [string]: (time: number) -> Pose } = {
	-- Chatting with both hands.
	Talk = function(t)
		local beat = 0.5 + 0.5 * sin(t * 2.1)
		return {
			HeadNod = sin(t * 3.3) * 0.08,
			HeadTurn = sin(t * 0.8) * 0.12,
			LeftArm = 0.25 + beat * 0.4,
			RightArm = 0.3 + (1 - beat) * 0.6,
			LeftOut = 0.12,
			RightOut = 0.15,
			LeftElbow = 1.1 + sin(t * 2.7) * 0.3,
			RightElbow = 1.2 + sin(t * 3.4) * 0.35,
			Turn = sin(t * 1.2) * 0.08,
		}
	end,
	-- Arms folded, nodding along.
	Listen = function(t)
		return {
			HeadNod = math.max(0, sin(t * 1.6)) ^ 4 * 0.22,
			HeadTurn = sin(t * 0.45) * 0.1,
			LeftArm = 0.55,
			RightArm = 0.5,
			LeftElbow = 1.75,
			RightElbow = 1.8,
			Turn = sin(t * 0.6) * 0.05,
		}
	end,
	-- Seats are 1.65 studs high, and the hips are 2 up when standing.
	Sit = function(t)
		return {
			Lift = -0.1,
			Lean = -0.08 + sin(t * 0.9) * 0.02,
			HeadTurn = sin(t * 0.4) * 0.45,
			LeftArm = 0.6,
			RightArm = 0.6,
			LeftElbow = 0.55,
			RightElbow = 0.55,
			LeftLeg = pi / 2,
			RightLeg = pi / 2,
			LeftKnee = -pi / 2 + sin(t * 1.3) * 0.08,
			RightKnee = -pi / 2,
		}
	end,
	-- Sitting on the end of the jetty with a rod.
	Fish = function(t)
		local tug = math.max(0, sin(t * 0.55)) ^ 12
		return {
			Lift = -1.55,
			Lean = -tug * 0.2,
			HeadNod = 0.12,
			LeftArm = 0.75,
			RightArm = 0.75 + tug * 0.4,
			LeftElbow = 0.5,
			RightElbow = -0.1 + tug * 0.3 + sin(t * 1.1) * 0.03,
			LeftLeg = pi / 2,
			RightLeg = pi / 2,
			LeftKnee = -pi / 2 + sin(t * 1.7) * 0.2,
			RightKnee = -pi / 2 - sin(t * 1.7) * 0.2,
		}
	end,
	-- Up slowly, down fast.
	Hoe = function(t)
		local cycle = (t * 0.55) % 1
		local up = if cycle < 0.6 then sin(cycle / 0.6 * pi / 2) else 1 - ((cycle - 0.6) / 0.4) ^ 0.5
		return {
			Lean = 0.45 - up * 0.35,
			HeadNod = 0.25,
			RightArm = 0.35 + up * 1.2,
			LeftArm = 0.75 + up * 1.1,
			RightElbow = 0.1,
			LeftElbow = 0.35,
			LeftLeg = 0.25,
			RightLeg = -0.3,
			LeftKnee = -0.3,
		}
	end,
	Smith = function(t)
		local cycle = (t * 1.1) % 1
		local up = if cycle < 0.65 then sin(cycle / 0.65 * pi / 2) else 1 - ((cycle - 0.65) / 0.35) ^ 0.5
		return {
			Lean = 0.18,
			HeadNod = 0.3,
			RightArm = 0.55 + up * 1.3,
			RightElbow = 0.35 + up * 0.5,
			LeftArm = 0.8,
			LeftElbow = 0.35,
			LeftLeg = 0.15,
			RightLeg = -0.15,
		}
	end,
	Sweep = function(t)
		local s = sin(t * 2.4)
		return {
			Lean = 0.2,
			Turn = s * 0.4,
			HeadNod = 0.2,
			RightArm = 0.5,
			RightElbow = 0.05,
			LeftArm = 0.75,
			LeftElbow = 0.5,
		}
	end,
	-- Reaching up into a tree, then down to a basket.
	Pick = function(t)
		local up = 0.5 + 0.5 * sin(t * 1.1)
		return {
			Lean = 0.3 * (1 - up),
			HeadNod = 0.35 - up * 0.8,
			RightArm = 0.6 + up * 2.2,
			LeftArm = 0.5 + up * 1.2,
			RightElbow = 0.3,
			LeftElbow = 0.6,
		}
	end,
	-- Rearranging the goods and calling out to customers.
	Seller = function(t)
		local calling = math.max(0, sin(t * 0.5)) ^ 3
		return {
			Lean = 0.12 * (1 - calling),
			HeadNod = 0.12 * (1 - calling),
			HeadTurn = sin(t * 0.6) * 0.4,
			LeftArm = 0.7 + sin(t * 1.7) * 0.2 * (1 - calling),
			RightArm = 0.7 - sin(t * 1.7) * 0.2 * (1 - calling) + calling * 0.5,
			LeftElbow = 0.7 + calling,
			RightElbow = 0.7 + calling * 0.6,
			RightOut = calling * 0.7,
		}
	end,
	Serve = function(t)
		return {
			HeadTurn = sin(t * 0.5) * 0.5,
			RightArm = 0.5,
			RightElbow = 1.05 + sin(t * 0.9) * 0.1,
			LeftArm = 0.05,
			LeftElbow = 0.2,
			Turn = sin(t * 0.35) * 0.2,
		}
	end,
}

function VillagerPoses.forJob(job: string, time: number): Pose
	local pose = JOBS[job]
	return if pose then pose(time) else VillagerPoses.stand(time)
end

return VillagerPoses
