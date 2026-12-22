--!strict
-- Written by scripts/make-wildlife-kit.py. Don't edit by hand.
-- The pieces in meshes/wildlife: their size, where their middle is measured
-- from their joint, and where that joint is on the standing animal.

export type Piece = { Size: Vector3, Middle: Vector3, Joint: Vector3 }

return {
	DeerBody = {
		Size = Vector3.new(1.04, 1.578, 3.122),
		Middle = Vector3.new(0, -0.04, 0.056),
		Joint = Vector3.new(0, 3, 0),
	},
	DeerBodyFawn = {
		Size = Vector3.new(1.04, 1.578, 3.122),
		Middle = Vector3.new(0, -0.04, 0.056),
		Joint = Vector3.new(0, 3, 0),
	},
	DeerNeck = {
		Size = Vector3.new(0.977, 1.575, 1.296),
		Middle = Vector3.new(0.001, 0.292, -0.156),
		Joint = Vector3.new(0, 3.2, -1),
	},
	DeerNape = {
		Size = Vector3.new(0.562, 1.327, 0.934),
		Middle = Vector3.new(0, 0.364, -0.167),
		Joint = Vector3.new(0, 3.98, -1.51),
	},
	DeerHead = {
		Size = Vector3.new(0.457, 0.693, 1.355),
		Middle = Vector3.new(0, 0.098, -0.463),
		Joint = Vector3.new(0, 4.72, -1.93),
	},
	DeerEarRight = {
		Size = Vector3.new(0.586, 0.668, 0.355),
		Middle = Vector3.new(0.219, 0.262, 0.104),
		Joint = Vector3.new(0.17, 5.02, -1.93),
	},
	DeerEarLeft = {
		Size = Vector3.new(0.586, 0.667, 0.354),
		Middle = Vector3.new(-0.218, 0.263, 0.103),
		Joint = Vector3.new(-0.17, 5.02, -1.93),
	},
	DeerTail = {
		Size = Vector3.new(0.313, 1.029, 0.387),
		Middle = Vector3.new(0, -0.415, 0.094),
		Joint = Vector3.new(0, 3.48, 1.55),
	},
	DeerArmRight = {
		Size = Vector3.new(0.384, 1.937, 0.616),
		Middle = Vector3.new(0, -0.572, 0),
		Joint = Vector3.new(0.27, 2.72, -0.92),
	},
	DeerThighRight = {
		Size = Vector3.new(0.452, 1.439, 0.955),
		Middle = Vector3.new(0, -0.269, 0.03),
		Joint = Vector3.new(0.27, 3.1, 1.02),
	},
	DeerArmLeft = {
		Size = Vector3.new(0.384, 1.937, 0.616),
		Middle = Vector3.new(0, -0.572, 0),
		Joint = Vector3.new(-0.27, 2.72, -0.92),
	},
	DeerThighLeft = {
		Size = Vector3.new(0.45, 1.439, 0.961),
		Middle = Vector3.new(0, -0.269, 0.03),
		Joint = Vector3.new(-0.27, 3.1, 1.02),
	},
	DeerCannon = {
		Size = Vector3.new(0.206, 1.332, 0.345),
		Middle = Vector3.new(0, -0.574, -0.051),
		Joint = Vector3.new(0.27, 1.24, -0.96),
	},
	DeerShank = {
		Size = Vector3.new(0.337, 1.062, 0.923),
		Middle = Vector3.new(0, -0.312, 0.302),
		Joint = Vector3.new(0.28, 2.28, 0.78),
	},
	DeerFoot = {
		Size = Vector3.new(0.168, 1.589, 0.471),
		Middle = Vector3.new(0.001, -0.706, -0.118),
		Joint = Vector3.new(0.28, 1.5, 1.42),
	},
	DeerAntlers = {
		Size = Vector3.new(1.421, 1.585, 0.942),
		Middle = Vector3.new(0, 1.115, -0.267),
		Joint = Vector3.new(0, 4.72, -1.93),
	},
	RabbitRumpBrown = {
		Size = Vector3.new(0.741, 0.948, 1.315),
		Middle = Vector3.new(-0.001, 0.045, 0.279),
		Joint = Vector3.new(0, 0.66, 0),
	},
	RabbitRumpGray = {
		Size = Vector3.new(0.741, 0.948, 1.315),
		Middle = Vector3.new(-0.001, 0.045, 0.279),
		Joint = Vector3.new(0, 0.66, 0),
	},
	RabbitChestBrown = {
		Size = Vector3.new(0.682, 0.904, 1.245),
		Middle = Vector3.new(-0.002, 0.027, -0.245),
		Joint = Vector3.new(0, 0.66, 0),
	},
	RabbitChestGray = {
		Size = Vector3.new(0.682, 0.904, 1.245),
		Middle = Vector3.new(-0.002, 0.027, -0.245),
		Joint = Vector3.new(0, 0.66, 0),
	},
	RabbitHeadBrown = {
		Size = Vector3.new(0.407, 0.462, 0.674),
		Middle = Vector3.new(0, 0.054, -0.167),
		Joint = Vector3.new(0, 0.98, -0.66),
	},
	RabbitHeadGray = {
		Size = Vector3.new(0.407, 0.462, 0.674),
		Middle = Vector3.new(0, 0.054, -0.167),
		Joint = Vector3.new(0, 0.98, -0.66),
	},
	RabbitEarRightBrown = {
		Size = Vector3.new(0.238, 0.746, 0.248),
		Middle = Vector3.new(0.059, 0.291, 0.062),
		Joint = Vector3.new(0.075, 1.19, -0.7),
	},
	RabbitEarRightGray = {
		Size = Vector3.new(0.238, 0.746, 0.248),
		Middle = Vector3.new(0.059, 0.291, 0.062),
		Joint = Vector3.new(0.075, 1.19, -0.7),
	},
	RabbitEarLeftBrown = {
		Size = Vector3.new(0.238, 0.744, 0.249),
		Middle = Vector3.new(-0.059, 0.291, 0.063),
		Joint = Vector3.new(-0.075, 1.19, -0.7),
	},
	RabbitEarLeftGray = {
		Size = Vector3.new(0.238, 0.744, 0.249),
		Middle = Vector3.new(-0.059, 0.291, 0.063),
		Joint = Vector3.new(-0.075, 1.19, -0.7),
	},
	RabbitTailBrown = {
		Size = Vector3.new(0.298, 0.368, 0.259),
		Middle = Vector3.new(-0.001, 0.097, 0.08),
		Joint = Vector3.new(0, 0.72, 0.9),
	},
	RabbitTailGray = {
		Size = Vector3.new(0.298, 0.368, 0.259),
		Middle = Vector3.new(-0.001, 0.097, 0.08),
		Joint = Vector3.new(0, 0.72, 0.9),
	},
	RabbitArmRightBrown = {
		Size = Vector3.new(0.279, 0.654, 0.425),
		Middle = Vector3.new(0, -0.169, -0.074),
		Joint = Vector3.new(0.15, 0.5, -0.5),
	},
	RabbitArmRightGray = {
		Size = Vector3.new(0.279, 0.654, 0.425),
		Middle = Vector3.new(0, -0.169, -0.074),
		Joint = Vector3.new(0.15, 0.5, -0.5),
	},
	RabbitArmLeftBrown = {
		Size = Vector3.new(0.279, 0.654, 0.425),
		Middle = Vector3.new(0, -0.169, -0.074),
		Joint = Vector3.new(-0.15, 0.5, -0.5),
	},
	RabbitArmLeftGray = {
		Size = Vector3.new(0.279, 0.654, 0.425),
		Middle = Vector3.new(0, -0.169, -0.074),
		Joint = Vector3.new(-0.15, 0.5, -0.5),
	},
	RabbitThighRightBrown = {
		Size = Vector3.new(0.344, 0.79, 0.79),
		Middle = Vector3.new(0.003, -0.123, -0.05),
		Joint = Vector3.new(0.27, 0.6, 0.45),
	},
	RabbitThighRightGray = {
		Size = Vector3.new(0.344, 0.79, 0.79),
		Middle = Vector3.new(0.003, -0.123, -0.05),
		Joint = Vector3.new(0.27, 0.6, 0.45),
	},
	RabbitThighLeftBrown = {
		Size = Vector3.new(0.344, 0.791, 0.791),
		Middle = Vector3.new(-0.002, -0.124, -0.05),
		Joint = Vector3.new(-0.27, 0.6, 0.45),
	},
	RabbitThighLeftGray = {
		Size = Vector3.new(0.344, 0.791, 0.791),
		Middle = Vector3.new(-0.002, -0.124, -0.05),
		Joint = Vector3.new(-0.27, 0.6, 0.45),
	},
	RabbitFootBrown = {
		Size = Vector3.new(0.173, 0.22, 0.864),
		Middle = Vector3.new(0, -0.036, -0.328),
		Joint = Vector3.new(0.29, 0.15, 0.68),
	},
	RabbitFootGray = {
		Size = Vector3.new(0.173, 0.22, 0.864),
		Middle = Vector3.new(0, -0.036, -0.328),
		Joint = Vector3.new(0.29, 0.15, 0.68),
	},
	FishBodyKoi = {
		Size = Vector3.new(0.741, 1.067, 2.018),
		Middle = Vector3.new(0, 0.065, 0.026),
		Joint = Vector3.new(0, 0, 0),
	},
	FishBodyTrout = {
		Size = Vector3.new(0.741, 1.067, 2.018),
		Middle = Vector3.new(0, 0.065, 0.026),
		Joint = Vector3.new(0, 0, 0),
	},
	FishTailKoi = {
		Size = Vector3.new(0.067, 0.861, 0.584),
		Middle = Vector3.new(0.001, 0.01, 0.182),
		Joint = Vector3.new(0, 0, 0.9),
	},
	FishTailTrout = {
		Size = Vector3.new(0.067, 0.861, 0.584),
		Middle = Vector3.new(0.001, 0.01, 0.182),
		Joint = Vector3.new(0, 0, 0.9),
	},
	ButterflyWingBlue = {
		Size = Vector3.new(0.621, 0.022, 0.852),
		Middle = Vector3.new(0.273, 0, -0.021),
		Joint = Vector3.new(0, 0, 0),
	},
	ButterflyWingMonarch = {
		Size = Vector3.new(0.621, 0.022, 0.852),
		Middle = Vector3.new(0.273, 0, -0.021),
		Joint = Vector3.new(0, 0, 0),
	},
	ButterflyWingYellow = {
		Size = Vector3.new(0.621, 0.022, 0.852),
		Middle = Vector3.new(0.273, 0, -0.021),
		Joint = Vector3.new(0, 0, 0),
	},
	ButterflyBody = {
		Size = Vector3.new(0.225, 0.139, 0.754),
		Middle = Vector3.new(0, 0.018, -0.056),
		Joint = Vector3.new(0, 0, 0),
	},
	Tumbleweed = {
		Size = Vector3.new(1.824, 1.96, 1.783),
		Middle = Vector3.new(-0.009, -0.031, 0.037),
		Joint = Vector3.new(0, 0, 0),
	},
} :: { [string]: Piece }
