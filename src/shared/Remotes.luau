--!strict
--[[
	Remotes: the only ways the client and server talk.

	The server creates these on startup. The client waits for them.
	Every client-to-server remote is validated on the server: the client
	only *asks*, the server decides.

	Client -> Server
		Mine (RemoteEvent)          (meteorId: string?) -- nil means "nearest meteor in range"
		BuyPickaxe (RemoteFunction) (pickaxeId: string) -> (ok: boolean, message: string)
		EquipPickaxe (RemoteEvent)  (pickaxeId: string)
		BuyUpgrade (RemoteFunction) (upgradeId: string) -> (ok: boolean, message: string)
		Launch (RemoteEvent)        (action: "Skip" | "Test") -- "Test" only works in Studio. Boarding is a prompt, not a remote
		PlanetHop (RemoteEvent)     () -- jump to the planet or back; only works in Studio
		Rebirth (RemoteFunction)    (count: number) -> (ok: boolean, message: string) -- count = rebirths the player has now
		BuyMerchant (RemoteFunction) (itemId: string) -> (ok: boolean, message: string) -- only while the merchant is in the village
		Quest (RemoteFunction)      (action: "Accept" | "HandIn", giverId: string) -> (ok: boolean, message: string)
		SaveSlot (RemoteFunction)   (action: "List" | "Play" | "Erase" | "Restore", slot: number?) -> (ok: boolean, message: string, slots: { SlotInfo }) -- main menu only
		Cosmetic (RemoteFunction)   (action: "Buy" | "Wear" | "TakeOff", id: string) -> (ok: boolean, message: string)
		                            (action: "OpenCrate") -> (ok: boolean, message: string, skinId: string?, shardsBack: number?)
		Claim (RemoteFunction)      (what: "Offline" | "Streak" | "Playtime") -> (ok: boolean, message: string) -- collect a reward that is waiting
		UpgradeDrones (RemoteFunction) (upgradeId: string, level: number) -> (ok: boolean, message: string) -- level = the level the player has now
		RedeemCode (RemoteFunction) (code: string) -> (ok: boolean, message: string)
		BuyPass (RemoteEvent)       (key: string) -- the Key of a pass or a product; the server opens Roblox's purchase window
		BeamHome (RemoteEvent)      () -- Pocket Beacon: send my ore home
		Teleport (RemoteEvent)      (place: string) -- Teleport pass: the Key of one of Config.TeleportPlaces
		SaveSettings (RemoteEvent)  (settings: table) -- see Shared/Settings; the server cleans it

	Server -> Client
		Notify (RemoteEvent)        (text: string, kind: "info" | "good" | "bad", sound: string?) -- sound: a name from client/UiSound, or "None". "good" sounds like the player did something, so news for everyone needs "Info"
		MeteorHit (RemoteEvent)     (meteorId: string, minerUserId: number, oreGained: number, broken: boolean, position: Vector3, lucky: boolean) -- sent to everyone
		MeteorFalling (RemoteEvent) (meteorId: string, star: number, landing: Vector3, size: number, kind: string, fallsAt: number) -- sent to everyone; fallsAt is server time
		MeteorLanded (RemoteEvent)  (groundPosition: Vector3, size: number, kind: string) -- sent to everyone, for impact effects
		BookFind (RemoteEvent)      (findId: string, count: number) -- something for the collection book; count 1 = the first one
		LightningStrike (RemoteEvent) (position: Vector3, seed: number) -- sent to everyone; where a bolt hit the land
		World events: Workspace attributes WorldEvent, WorldEventEndsAt, WorldEventSpot and MerchantStock (see Shared/WorldEvents)
		Rocket launch: Workspace attributes RocketLaunchStart (server time) and RocketLaunchPilot (user id), and InLaunch on the pilot
		World: attribute on each player, "Earth" or "Vesper" (nil = Earth). PlanetService sets it
		ShowerState: Workspace attributes ShowerPhase ("Idle"|"Warning"|"Active"), ShowerStartsAt, ShowerEndsAt
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

export type Remotes = {
	Mine: RemoteEvent,
	BuyPickaxe: RemoteFunction,
	BuyUpgrade: RemoteFunction,
	BuyMerchant: RemoteFunction,
	Quest: RemoteFunction,
	Cosmetic: RemoteFunction,
	Rebirth: RemoteFunction,
	SaveSlot: RemoteFunction,
	Claim: RemoteFunction,
	UpgradeDrones: RemoteFunction,
	RedeemCode: RemoteFunction,
	EquipPickaxe: RemoteEvent,
	BuyPass: RemoteEvent,
	BeamHome: RemoteEvent,
	Teleport: RemoteEvent,
	SaveSettings: RemoteEvent,
	Notify: RemoteEvent,
	MeteorHit: RemoteEvent,
	MeteorFalling: RemoteEvent,
	MeteorLanded: RemoteEvent,
	LightningStrike: RemoteEvent,
	BookFind: RemoteEvent,
	Launch: RemoteEvent,
	PlanetHop: RemoteEvent,
}

local EVENTS = {
	"Mine",
	"EquipPickaxe",
	"BuyPass",
	"BeamHome",
	"Teleport",
	"SaveSettings",
	"Notify",
	"MeteorHit",
	"MeteorFalling",
	"MeteorLanded",
	"LightningStrike",
	"BookFind",
	"Launch",
	"PlanetHop",
}
local FUNCTIONS = {
	"BuyPickaxe",
	"BuyUpgrade",
	"BuyMerchant",
	"Quest",
	"Rebirth",
	"SaveSlot",
	"Claim",
	"RedeemCode",
	"Cosmetic",
	"UpgradeDrones",
}

local cached: Remotes? = nil

local function build(folder: Instance): Remotes
	return {
		Mine = folder:WaitForChild("Mine") :: RemoteEvent,
		BuyPickaxe = folder:WaitForChild("BuyPickaxe") :: RemoteFunction,
		BuyUpgrade = folder:WaitForChild("BuyUpgrade") :: RemoteFunction,
		BuyMerchant = folder:WaitForChild("BuyMerchant") :: RemoteFunction,
		Quest = folder:WaitForChild("Quest") :: RemoteFunction,
		Cosmetic = folder:WaitForChild("Cosmetic") :: RemoteFunction,
		Rebirth = folder:WaitForChild("Rebirth") :: RemoteFunction,
		SaveSlot = folder:WaitForChild("SaveSlot") :: RemoteFunction,
		Claim = folder:WaitForChild("Claim") :: RemoteFunction,
		UpgradeDrones = folder:WaitForChild("UpgradeDrones") :: RemoteFunction,
		RedeemCode = folder:WaitForChild("RedeemCode") :: RemoteFunction,
		EquipPickaxe = folder:WaitForChild("EquipPickaxe") :: RemoteEvent,
		BuyPass = folder:WaitForChild("BuyPass") :: RemoteEvent,
		BeamHome = folder:WaitForChild("BeamHome") :: RemoteEvent,
		Teleport = folder:WaitForChild("Teleport") :: RemoteEvent,
		SaveSettings = folder:WaitForChild("SaveSettings") :: RemoteEvent,
		Notify = folder:WaitForChild("Notify") :: RemoteEvent,
		MeteorHit = folder:WaitForChild("MeteorHit") :: RemoteEvent,
		MeteorFalling = folder:WaitForChild("MeteorFalling") :: RemoteEvent,
		MeteorLanded = folder:WaitForChild("MeteorLanded") :: RemoteEvent,
		LightningStrike = folder:WaitForChild("LightningStrike") :: RemoteEvent,
		BookFind = folder:WaitForChild("BookFind") :: RemoteEvent,
		Launch = folder:WaitForChild("Launch") :: RemoteEvent,
		PlanetHop = folder:WaitForChild("PlanetHop") :: RemoteEvent,
	}
end

local function get(): Remotes
	if cached then
		return cached
	end

	local folder: Instance
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing then
			folder = existing
		else
			local newFolder = Instance.new("Folder")
			newFolder.Name = FOLDER_NAME
			for _, name in EVENTS do
				local remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = newFolder
			end
			for _, name in FUNCTIONS do
				local remote = Instance.new("RemoteFunction")
				remote.Name = name
				remote.Parent = newFolder
			end
			newFolder.Parent = ReplicatedStorage
			folder = newFolder
		end
	else
		folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	end

	local remotes = build(folder)
	cached = remotes
	return remotes
end

return {
	get = get,
}
