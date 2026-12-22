--!strict
-- Written by scripts/make-sounds.py. Don't edit by hand.
-- Where each sound starts and stops in meshes/sounds/World.ogg, in seconds.

return {
	Grass = {
		NumberRange.new(0.000, 0.550),
		NumberRange.new(0.670, 1.220),
		NumberRange.new(1.340, 1.890),
		NumberRange.new(2.010, 2.560),
		NumberRange.new(2.680, 3.230),
		NumberRange.new(3.350, 3.900),
	},
	Dirt = {
		NumberRange.new(4.020, 4.570),
		NumberRange.new(4.690, 5.240),
		NumberRange.new(5.360, 5.910),
		NumberRange.new(6.030, 6.580),
		NumberRange.new(6.700, 7.250),
		NumberRange.new(7.370, 7.920),
	},
	Sand = {
		NumberRange.new(8.040, 8.590),
		NumberRange.new(8.710, 9.260),
		NumberRange.new(9.380, 9.930),
		NumberRange.new(10.050, 10.600),
		NumberRange.new(10.720, 11.270),
		NumberRange.new(11.390, 11.940),
	},
	Stone = {
		NumberRange.new(12.060, 12.610),
		NumberRange.new(12.730, 13.280),
		NumberRange.new(13.400, 13.950),
		NumberRange.new(14.070, 14.620),
		NumberRange.new(14.740, 15.290),
		NumberRange.new(15.410, 15.960),
	},
	Wood = {
		NumberRange.new(16.080, 16.630),
		NumberRange.new(16.750, 17.300),
		NumberRange.new(17.420, 17.970),
		NumberRange.new(18.090, 18.640),
		NumberRange.new(18.760, 19.310),
		NumberRange.new(19.430, 19.980),
	},
	Metal = {
		NumberRange.new(20.100, 20.650),
		NumberRange.new(20.770, 21.320),
		NumberRange.new(21.440, 21.990),
		NumberRange.new(22.110, 22.660),
		NumberRange.new(22.780, 23.330),
		NumberRange.new(23.450, 24.000),
	},
	Snow = {
		NumberRange.new(24.120, 24.670),
		NumberRange.new(24.790, 25.340),
		NumberRange.new(25.460, 26.010),
		NumberRange.new(26.130, 26.680),
		NumberRange.new(26.800, 27.350),
		NumberRange.new(27.470, 28.020),
	},
	Water = {
		NumberRange.new(28.140, 28.690),
		NumberRange.new(28.810, 29.360),
		NumberRange.new(29.480, 30.030),
		NumberRange.new(30.150, 30.700),
		NumberRange.new(30.820, 31.370),
		NumberRange.new(31.490, 32.040),
	},
	ThunderNear = {
		NumberRange.new(32.160, 39.160),
		NumberRange.new(47.400, 54.400),
	},
	ThunderFar = {
		NumberRange.new(39.280, 47.280),
		NumberRange.new(54.520, 62.520),
	},
	CountBeep = {
		NumberRange.new(62.640, 62.940),
	},
	LiftoffBeep = {
		NumberRange.new(63.060, 63.960),
	},
	Steam = {
		NumberRange.new(64.080, 69.080),
	},
	Launch = {
		NumberRange.new(69.200, 87.200),
	},
	Clunk = {
		NumberRange.new(87.320, 88.720),
	},
	Space = {
		NumberRange.new(88.840, 97.840),
	},
	Buy = {
		NumberRange.new(97.960, 98.760),
	},
	Place = {
		NumberRange.new(98.880, 99.330),
		NumberRange.new(99.450, 99.900),
		NumberRange.new(100.020, 100.470),
	},
	Lucky = {
		NumberRange.new(100.590, 101.290),
	},
	Win = {
		NumberRange.new(101.410, 103.410),
	},
	Find = {
		NumberRange.new(103.530, 104.730),
	},
	Rush = {
		NumberRange.new(104.850, 108.450),
	},
	Entry = {
		NumberRange.new(108.570, 112.770),
	},
	Touchdown = {
		NumberRange.new(112.890, 115.090),
	},
	Journey = {
		NumberRange.new(115.210, 162.210),
	},
	Hover = {
		NumberRange.new(162.330, 162.420),
	},
	Press = {
		NumberRange.new(162.540, 162.720),
		NumberRange.new(162.840, 163.020),
		NumberRange.new(163.140, 163.320),
	},
	Pick = {
		NumberRange.new(163.440, 163.640),
		NumberRange.new(163.760, 163.960),
		NumberRange.new(164.080, 164.280),
	},
	Step = {
		NumberRange.new(164.400, 164.640),
	},
	SwitchOn = {
		NumberRange.new(164.760, 165.100),
	},
	SwitchOff = {
		NumberRange.new(165.220, 165.560),
	},
	Open = {
		NumberRange.new(165.680, 166.230),
	},
	Close = {
		NumberRange.new(166.350, 166.750),
	},
	Info = {
		NumberRange.new(166.870, 167.470),
	},
	Good = {
		NumberRange.new(167.590, 168.390),
	},
	Bad = {
		NumberRange.new(168.510, 168.930),
	},
	Equip = {
		NumberRange.new(169.050, 169.700),
	},
	Deposit = {
		NumberRange.new(169.820, 170.620),
		NumberRange.new(170.740, 171.540),
	},
	Collect = {
		NumberRange.new(171.660, 172.960),
	},
	Rebirth = {
		NumberRange.new(173.080, 176.280),
	},
} :: { [string]: { NumberRange } }
