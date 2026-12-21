--!strict
-- The village shops. The server builds them and checks you are standing at one
-- before it sells anything; the client opens the matching screen.
-- (Refinery upgrades are sold at the refinery, not here.)

export type Shop = {
	Id: string, -- also the station id the server checks
	DisplayName: string,
	SignText: string,
	Color: Color3,
	RoofColor: Color3,
	Width: number?, -- studs across the front (26 if left out)
	Open: number?, -- height of the open front (12 if left out)
}

local Shops: { Shop } = {
	{
		Id = "PickaxeShop",
		DisplayName = "Pickaxe Shop",
		SignText = "PICKAXES",
		Color = Color3.fromRGB(62, 118, 190),
		RoofColor = Color3.fromRGB(66, 92, 128),
		Width = 42,
		Open = 16,
	},
	{
		Id = "BackpackShop",
		DisplayName = "Backpack Shop",
		SignText = "BACKPACKS",
		Color = Color3.fromRGB(134, 84, 196),
		RoofColor = Color3.fromRGB(104, 74, 132),
		Width = 42,
		Open = 16,
	},
	{
		Id = "UpgradeShop",
		DisplayName = "Upgrade Shop",
		SignText = "UPGRADES",
		Color = Color3.fromRGB(52, 150, 98),
		RoofColor = Color3.fromRGB(62, 108, 84),
	},
	{
		Id = "PassShop",
		DisplayName = "Game Pass Shop",
		SignText = "GAME PASSES",
		Color = Color3.fromRGB(214, 146, 40),
		RoofColor = Color3.fromRGB(158, 62, 62),
	},
}

return Shops
