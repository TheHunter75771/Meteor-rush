--!strict
-- VillagerTypes: what a villager looks like, how the body is jointed, and how a
-- villager is standing. Shared by the Villager modules.

export type Look = {
	Shirt: Color3,
	Trousers: Color3, -- also the skirt
	Skin: Color3,
	Hair: Color3,
	Eyes: Color3,
	Accent: Color3, -- hat ribbon, scarf, kerchief
	Head: "Man" | "Broad" | "Woman" | "Child" | "Old",
	Torso: "Man" | "Woman",
	HairStyle: "Short"
		| "Quiff"
		| "Mop"
		| "Curly"
		| "Puff"
		| "Long"
		| "Bob"
		| "Bun"
		| "Braid"
		| "Pigtails"
		| "Ponytail"
		| "Ring"
		| "Bald",
	Beard: ("Short" | "Long" | "Moustache")?,
	Hat: ("Straw" | "Cap" | "Baker" | "Kerchief")?,
	Dress: boolean?, -- a long skirt instead of trousers
	Rolled: boolean?, -- sleeves rolled up
	Vest: Color3?,
	Suspenders: boolean?,
	Apron: Color3?,
	LeatherApron: boolean?,
	Scarf: boolean?,
	Shawl: Color3?,
	Carry: ("Satchel" | "Basket")?,
	Pattern: ("Stripe" | "Check")?, -- printed on the shirt
	Patch: ("Left" | "Right")?, -- a mended knee
	Freckles: boolean?,
	Earrings: boolean?,
	Necklace: boolean?,
	Feather: Color3?, -- in the band of a straw hat
	Tool: ("Hoe" | "Broom" | "Rod" | "Hammer" | "Mug")?,
	Scale: number, -- 1 = grown-up, about 0.65 = child
	Build: number, -- 1 = average, more is wider
	HeadScale: number, -- children have bigger heads for their size
	Stoop: number, -- how far an elder leans forward, in radians
}

-- Where the joints are, in studs for a villager of scale 1. X is one side; the
-- other side mirrors it.
export type Rig = {
	Hips: number, -- height when standing straight
	HipSide: number,
	Thigh: number,
	Shin: number,
	Foot: number, -- ankle to ground
	Shoulder: Vector3, -- from the hips
	UpperArm: number,
	Forearm: number, -- elbow to the middle of the fist
	Neck: number, -- from the hips up
}

-- Angles are in radians; positive swings a limb forward. Elbows bend up with
-- positive angles, knees bend back with negative.
export type Pose = {
	Lean: number?, -- whole upper body forward
	Turn: number?, -- upper body left or right
	Tip: number?, -- upper body sideways
	Shift: number?, -- hips to the right, over that foot. The feet stay where they are
	HeadTurn: number?,
	HeadNod: number?, -- down
	HeadTip: number?, -- sideways
	LeftArm: number?,
	RightArm: number?,
	LeftOut: number?, -- arm raised sideways
	RightOut: number?,
	LeftElbow: number?,
	RightElbow: number?,
	LeftHand: Vector3?, -- where the hand is, from the hips. Replaces the arm's angles
	RightHand: Vector3?,
	LeftLeg: number?,
	RightLeg: number?,
	LeftKnee: number?,
	RightKnee: number?,
	Lift: number?, -- studs off the ground
	Seat: number?, -- height of the hips when sitting. Otherwise the feet decide
	PalmOut: number?, -- 0 to 1: how far the right palm is turned to face forward, for a wave
	Tool: CFrame?, -- where the tool is, from the ground under them. Otherwise it follows the right hand
	ToolReach: number?, -- how far down the tool the left hand is. Without it only the right hand holds on
}

-- Takes a new part, the joint it moves with and where it sits on that joint.
-- `detail` parts are too small to see from far away.
-- `detail` is hidden far away, `fine` (which goes with it) already at a short distance.
export type AddPart = (limb: string, part: BasePart, offset: CFrame, detail: boolean?, fine: boolean?) -> ()

return nil
