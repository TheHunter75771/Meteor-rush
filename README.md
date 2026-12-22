# Meteor Rush

A Roblox mining simulator with a small base. Meteors fall into the crater. You mine them for ore, carry the ore to your own base, and your refinery turns it into Coins. Then you spend the Coins on better gear at the shops in the village.

All the code lives in this repo. **Rojo** copies it into Roblox Studio while you work, so you never edit scripts inside Studio.

## Quick start (Windows): double-click `start.cmd`

After you install Roblox Studio and clone the repo (steps 1 and 2 below), double-click **`start.cmd`** in the repo folder. It's safe to run every time. It does the following:

- checks you're on `main` with the latest code, and offers to switch and pull for you;
- installs the tools and packages (steps 3 and 4);
- on the **first run only**, builds `MeteorRush.rbxl` and opens it so you can publish it (step 5);
- **after that**, opens Studio. You then open your **published** Meteor Rush from *Recent* or *My Games*. Don't open the `.rbxl` again: local place files can't use DataStores, so saves wouldn't work there;
- starts Rojo. Keep the black window open.

**Every time, click *Plugins > Rojo > Connect* in Studio.** Until Rojo says *Connected*, Studio runs whatever old code the place had, so the game looks out of date.

## One-time setup (Windows), by hand

You only do this once per computer. `start.cmd` does steps 3 and 4 for you, and builds the place for step 5.

1. **Install the apps**
   - [Roblox Studio](https://create.roblox.com/)
   - [GitHub Desktop](https://desktop.github.com/), the easiest way to download this repo and switch branches
   - [VS Code](https://code.visualstudio.com/) (optional), a good editor for the `.luau` files

2. **Download the repo.** In GitHub Desktop, choose *File > Clone repository*, pick `thehunter75771/meteor-rush`, and note the folder it saves to (for example `Documents\GitHub\meteor-rush`).

3. **Install Rokit**, the tool that installs all our other tools at the right versions. Open **PowerShell** and paste:

   ```powershell
   Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
   ```

   Close PowerShell and open it again afterwards, so it can find the new command.

4. **Install the project's tools and packages.** In PowerShell, go to the repo folder and run these three commands:

   ```powershell
   cd "$HOME\Documents\GitHub\meteor-rush"
   rokit install          # installs Rojo, Wally, StyLua, Selene and luau-lsp (answer "y" if it asks to trust them)
   wally install          # downloads ProfileStore into the ServerPackages folder
   rojo plugin install    # adds the Rojo plugin to Roblox Studio
   ```

5. **Make the Studio place.**
   1. Open Roblox Studio and create a new **Baseplate** place. The game deletes the default baseplate and builds its own map when it runs.
   2. *File > Publish to Roblox*, and make a new experience named **Meteor Rush**. Saves only work in a published place.
   3. *Home > Game Settings > Security*: turn on **Enable Studio Access to API Services**, then click Save.
   4. *Game Settings > Places*: click the place, open *Edit*, and set **Max Players** to **6**, the same as the number of plots.

## Every time you work on the game

1. In GitHub Desktop, switch to the branch you want to test (`main`, or a pull request's branch), then click *Pull origin*.
2. In PowerShell, in the repo folder, run:

   ```powershell
   wally install     # only needed when wally.toml changed (start.cmd checks for you)
   rojo serve
   ```

   Leave this window open. It shows `Rojo server listening`.
3. In Studio, open your **published** Meteor Rush (not a local `.rbxl` file). Then open the **Plugins** tab and click **Rojo**, then **Connect**. The code appears under `ServerScriptService`, `ReplicatedStorage` and `StarterPlayer`.
4. Press **Play** (F5). To test with more than one player, use *Test > Clients and Servers > 2 Players > Start*.

When you edit a file in `src/` and save it, Rojo updates Studio right away. Stop and start Play again to see the change.

## Tuning the game

Every price, rate and timer is in **`src/shared/Config.luau`**, with a comment on each line. Change a number, save, and press Play. You never need to touch the other files to rebalance the game.

| Want to... | Change |
| --- | --- |
| Make meteors fall more often | `Config.Meteor.SpawnInterval` |
| Make meteors bigger or tougher | `MinHealth` / `MaxHealth` |
| Change backpack, storage, speed, smelter or polisher upgrades (levels and prices) | `Config.Upgrades` |
| Change how fast the refinery belt moves, or how much ore it shows | `Config.Refinery.BeltSpeed` / `MaxBeltOrePerSecond` |
| Change what the warehouse pieces cost, their order, or their bonus | `Config.Building` |
| Change how small free Coins (away, daily, playtime, codes) stay for new players | `Config.FreeCoins` |
| Change what players earn while away | `Config.Offline` |
| Change the daily rewards | `Config.Streak` |
| Change the playtime prizes, or turn them off (`Enabled = false`) | `Config.Playtime` |
| Add a code for players to type in | Not in this file: see [Codes](#codes) |
| Change what the machines cost or give | `Config.Upgrades` (the ones with `InRefinery`) |
| Make each refined ore worth more | `Config.Refinery.CoinsPerOre` |
| Change what rebirths cost or give, or test them for free in Studio | `Config.Rebirth` |
| Change how long special meteors speed up the refinery, or by how much | `Config.Overdrive` |
| Change how many rebirths the rocket needs | `Config.Rocket.RebirthsNeeded` |
| Keep more meteors close to each plot | `Config.Meteor.NearShare` / `NearMinimum` / `NearZoneWidth` |
| Change pickaxe prices, power, or how much ore they get from a meteor | `Config.Pickaxes` (`OreYield` is the ore) |
| Change how often meteor showers come | `Config.Shower.Interval` (live game) / `StudioInterval` (Studio testing) |
| Make showers longer or busier | `Config.Shower.Duration` / `SpawnEvery` / `MaxActive` |
| Change shower and Golden rewards | `ShowerOreMultiplier` / `GoldenChance` / `GoldenOreMultiplier` |
| Change walk or sprint speed | `Config.Player.WalkSpeed` / `SprintSpeed` |
| Move a player plot | `Config.Map.PlotSpots` (angle and distance; the land and trails follow) |
| Change map size or plot size | `Config.Map.ArenaRadius` / `PlotSize` and `PlotLength` |
| Add or remove trees, flowers, rocks and other nature on Earth | `Config.Earth` (`Density` scales everything; lower it if phones lag) |
| Change how often lucky hits happen and how strong they are | `Config.Mining.LuckyChance` / `LuckyPower` |
| Make meteors land closer to or farther from the hub | `Config.Meteor.FarBias` |
| Move lakes, trails, the river or landmarks | the lists at the top of `src/server/World/EarthShape.luau` |
| Make days or nights longer, or turn the cycle off | `Config.DayCycle.DayLength` / `NightLength` / `Enabled` (`StudioSpeed` is for testing) |
| Change how many stars there are | `Config.Stars.Count` (big ones meteors fall from) / `SkyStars` (tiny ones) |
| Change how long a meteor takes to fall, or when it starts to burn | `Config.Meteor.FallTime` / `FlareTime` / `BurnFrom` |
| Change how often it is breezy, foggy or rainy | `Config.Weather.Chances` |
| Change how often the northern lights, crystal bloom and merchant come, or test one in Studio | `Config.WorldEvents` |
| Change what the traveling merchant sells and its prices | `Config.WorldEvents.Merchant` |
| Change how many animals there are | `Config.Life` (`Amount` scales everything; 0 turns animals off) |
| Change how many camps, ruins and other small places there are | `Config.Earth.Scenes` |
| Change the grass tufts and pebbles around you | `Config.Earth.GroundCoverRange` (0 turns them off) |
| Change the hot-air balloons | `Config.Life.Balloons` / `BalloonSpeed` |
| Change background sounds | `Config.Sounds` (ids) / `Config.AmbientVolume` (loudness; `Master` changes all of them) |
| Look at the space (Moon) map in Studio | set `Config.Map.World = "Moon"` (players start on `"Earth"`) |
| Change the sky, time of day or clouds for a world | `Config.Worlds` |
| Make holes fill in faster or slower | `Config.Meteor.CraterHealDelay` / `CraterFillTime` |
| Change meteor health and size range | `Config.Meteor.MinHealth` / `MaxHealth` / `MinSize` / `MaxSize` |
| Change pickaxe size on the character | `Config.PickaxeScale` |
| Change the card and confetti for a finished quest | `Config.Moments` |
| Change the leaderboards (names shown, how often they refresh) | `Config.Leaderboards` |
| Turn off feet that follow the ground, heads that look around and the reaching hand, or change how strong they are | `Config.BodyMotion` (`Enabled`; in Studio press K to compare) |
| Change how many villagers walk around the village | `Config.Village.VillagerCount` |
| Make every screen and button bigger or smaller | `Config.Ui` |
| Change what the settings menu does and starts with | `Config.Settings` |
| Change how the camera zooms in on pickaxes and backpacks | `Config.ShopView` |
| Change how close you must be to a shop to buy | `Config.Stations.Range` / `Config.Village.PromptDistance` |
| Change Star Shard prices, rewards or skin bonuses | `Config.Cosmetics` |
| Add or recolor a skin, trail or paint | `src/shared/Cosmetics.luau` |
| Change the Coin bonus for playing with friends | `Config.FriendBoost` |
| Change the Coin boost from likes, favorites and group members | `Config.Community` |
| Change beacon unlock prices | `Config.Upgrades.Beacons` |
| Change how many save slots a player has | `Config.SaveSlots.Count` |
| Change the main menu's camera and where your avatar stands in it | `Config.Menu` |
| Change the loading page's picture, logo or meteor | `meshes/pictures`, then `upload-meshes.cmd` |

## How the code is laid out

```
src/
  first/         The loading page, shown before anything else has loaded (ReplicatedFirst.Loading)
  shared/        Code both sides can read (ReplicatedStorage.Shared)
    Config.luau    every tunable number
    RefineryLayout.luau   where each machine and button stands inside a refinery
    Rebirths.luau  what rebirths cost and give
    Building.luau  which warehouse pieces a player can buy next, and their bonus
    Remotes.luau   the list of client <-> server messages
  server/        Runs on Roblox's server (ServerScriptService.Server)
    World/         builds the map in code: village (HubBuilder, VillageBuildings, VillageGrounds; the layout is in Shared/VillageLayout), plots, refineries (RefineryBuilder, buttons in ButtonBuilder, small props in DetailBuilder), plot grounds (YardBuilder)
    Services/      Map, Data (saves), Slot (the save slots on the main menu), Spawn (characters appear after Play), Plots, Meteors, Shower, Mining, Refinery, Tycoon (step-on buttons), Rebirth, Shop, Pickaxe, Upgrades, Station (shop range checks), Village, Leaderboards
  client/        Runs on each player's device (StarterPlayerScripts.Client)
    MainMenu.luau  the main screen with the save slots (MenuHero is your avatar there, Gear the 3D pickaxe and backpack pictures)
    Controllers/   HUD, Mining input, Sprint, Shower timer, shop screens, Village life, refinery Belt, Tycoon (button colors, pieces dropping in), Effects
```

The **server is in charge** of Coins, ore, purchases and saves. The client only asks ("I want to mine this meteor"), and the server checks the request before doing anything. That stops exploiters from giving themselves Coins.

Player data is saved with [ProfileStore](https://github.com/MadStudioRoblox/ProfileStore), which locks each save so two servers can't overwrite each other.

A player has one save file with up to three slots in it. In `DataService`, a new field goes in `TEMPLATE` if each slot has its own (Coins, gear) and in `SHARED` if the player keeps it across slots (purchases, skins).

## Checks

Every pull request runs these automatically (GitHub Actions). You can also run them yourself:

```powershell
stylua src          # auto-format the code
selene src          # find common mistakes
```

## Troubleshooting

- **`rojo serve` says ServerPackages not found:** run `wally install` first.
- **The loading page says "The game could not start", or Output says `_Index is not a valid member`:** the package download was cut off. Close the `start.cmd` window and run `start.cmd` again. It downloads what is missing. Then connect Rojo and press Play.
- **Output says `Roblox API services unavailable - data will not be saved`:** you opened a local `.rbxl` file instead of the published game, or *Enable Studio Access to API Services* is off.
- **`rojo serve` says the address or port 34872 is already in use:** an older Rojo is still running. Run `start.cmd`, which offers to stop it.
- **The game looks like an older version:** Rojo isn't connected (click *Plugins > Rojo > Connect*), or you're not on the latest `main` (run `start.cmd`, which checks for you).
- **Shift doesn't toggle shift lock:** on purpose. Shift is the sprint key, so shift lock is turned off in `default.project.json`.
- **Rojo button won't connect:** make sure the `rojo serve` window is still open, and that Studio and PowerShell are on the same computer.
- **`rokit` / `wally` / `rojo` "is not recognized":** close and reopen PowerShell after installing Rokit.
- **Output says `[MeshAssets] Could not load mesh model:...`:** Roblox may still be reviewing a new upload. Wait a few minutes and press Play again. If it keeps failing, check the model shows up under *Creations > Development Items > Models* on the Creator Dashboard.
- **`upload-meshes.cmd` says the key was not accepted:** run `upload-meshes.cmd -ResetKey` and paste the key again, or make a new key.

## The community boost

Likes, favorites and group members earn everyone more Coins. Roblox doesn't let a
game read its own likes, so GitHub does it: `.github/workflows/community-counts.yml`
asks Roblox twice an hour and saves the numbers on the `community-counts` branch.
The game reads that file, so the repo has to stay public. To switch it on:

1. In Studio, press Play and copy the line that starts with `[Community]` from the
   Output. Put its number in `Config.Community.UniverseId`.
2. Turn on *Game Settings > Security > Allow HTTP Requests*, then click Save.
3. Once there is a Roblox group, put its number in `Config.Community.GroupId`.

Studio uses the pretend numbers in `Config.Community.StudioCounts`.

## The warehouse pieces

The refineries are built from 3D pieces (wall sheets, trusses, doors and so on)
in `meshes/refinery`. They come with the repo, so there is nothing to download.

1. Double-click `upload-meshes.cmd`. It uploads every new or changed piece. The
   first time that is about 100 pieces, so leave the window open until it is done.
2. Click **Push origin** in GitHub Desktop.
3. Press Play. Until a piece is uploaded, a plain box stands in for it.

Roblox turns uploaded pieces half way around, so `MeshTurn` under
`Config.Refinery` turns them back. To change a piece, edit `scripts/make-refinery-kit.py` and
run it with Python 3.13 after `pip install bpy`, then upload again.

The footstep, thunder and purchase sounds are in `meshes/sounds/World.ogg`, made by
`scripts/make-sounds.py`. The same `upload-meshes.cmd` uploads that file. Roblox
allows 10 sound uploads a month (100 if your account is ID-verified), which is why
every sound is in one file. Until it is uploaded, the plain Roblox footstep plays.

## The villagers

The people of the village are put together from about 75 pieces (heads, hair,
clothes, tools) in `meshes/villagers`. Upload them the same way: double-click
`upload-meshes.cmd`, then **Push origin**. Until all of them are uploaded, the
old blocky villagers stand in.

| To change | Edit |
| --- | --- |
| Who people are: hair, clothes, colors, ages | `src/client/VillagerLooks.luau` |
| How they move at each job | `src/client/VillagerPoses.luau` |
| The shape of a piece | `scripts/make-villager-kit.py`, then run it and upload again |

## Quests and talking to villagers

| To change | Edit |
| --- | --- |
| How much a quest asks for and pays | `Config.Quests` in `src/shared/Config.luau` |
| The story and what quest givers say | `src/shared/Quests.luau` |
| How the six quest givers look | `GIVERS` in `src/client/VillagerLooks.luau` |
| Names, jobs and small talk of everyone else | `src/client/VillagerPeople.luau` |

After a villager's last story quest they give one daily quest a day. Those change at
midnight UTC and pay a few minutes of the player's own refinery income
(`Config.Quests.DailyMinutes`).

Never rename a quest: players' saves remember them by name.

## The mining drones

The third rebirth puts the first drone up for sale, on a step-on button beside the
plot, by the back gate; the next three follow at rebirths 4 to 6. Nothing of the drone area shows
before that. Drones bring their ore to the hopper and rest on that deck; the places are the
`Drone` lines in `src/shared/RefineryLayout.luau`. A drone's painted model, one more for every drone
skin, and its moving pieces are in `meshes/drones`: double-click `upload-meshes.cmd`, then
**Push origin**. Until then a simpler drone stands in.

| To change | Edit |
|---|---|
| Price, pay, speed, how many, which rebirth | `Config.Drones` |
| The propeller and the cargo | `scripts/make-drone-kit.py`, then run it and upload again |
| The paint of a skin | `scripts/paint-drones.py`, then run it and upload again |
| Horns, wings and other ornaments of a skin | `src/client/DroneDecor.luau` |
| Turn the drone skins off | `DroneSkins` under `Config.Cosmetics` |

## The rocket and its launch site

The launch site stands in the meadow east of the farm. Finishing a villager's quest
line unlocks one of six pieces, and stepping on its button at the site pays for
it. Everyone shares the site but sees their own rocket. The 3D pieces are in
`meshes/rocket`; upload them with `upload-meshes.cmd`, then **Push origin**. Until
then, plain shapes stand in.

In Studio every piece is unlocked and free, and nothing built there is saved. Set
`StudioTest = false` under `Config.Rocket` to test the real prices and quests.

Finishing it gives the Rocketeer pickaxe skin and the title "Rocket Builder"
(`Config.Rocket.Reward`), also to players who finished before that existed. Studio gives and
saves these two as well.

A finished rocket can be launched from the hatch on the tower's bridge. The launch
ends on the first planet. Both work only in Studio while `Config.Rocket.Launch.Open`
is `false`; set it to `true` to open them to players. In Studio, press **L** anywhere
to launch without building anything.

| To change | Edit |
| --- | --- |
| Prices, which quest unlocks what, how pieces come down | `Config.Rocket` |
| How long each part of the launch takes, shake, loudness | `Config.Rocket.Launch` |
| Cameras and how the rocket flies | `src/shared/Launch.luau` |
| Where things stand on the site | `src/server/World/RocketBuilder.luau` |
| The shape of a piece | `scripts/make-rocket-kit.py`, then run it and upload again |

## The first planet, Vesper

A second world on the same map, 6,000 studs east of Earth: low gravity, three ores
and its own meteors. In the live game it is only built when `Config.Rocket.Launch.Open`
is `true`. In Studio it is always there: press **P** to jump there and back.

The 3D pieces are in `meshes/planet`; upload them with `upload-meshes.cmd`, then
**Push origin**. Until then plain shapes stand in for them.

If phones struggle there, lower `Config.Planet.Density` first, then `GroundCover`.

Planet ore fills the backpack like any other. What it is worth on top of Earth's ore is
saved separately (`Rich` in the save) and paid when that ore comes off the belt.

| What | Where |
| --- | --- |
| Gravity, ores, prices, how many meteors, crystals and craters | `Config.Planet` |
| Where the Heart, the glow forest, the ruins, the pools, the bones, the river and the trails are | `Config.Planet` (`Places`, `Mesas`, `River`, `Trails`) |
| Hills, craters, the river bed, colors of the ground | `src/server/World/PlanetShape.luau` |
| Landing site, cargo pads, what stands where | `src/server/World/PlanetBuilder.luau` |
| Pebbles, moss and small crystals around your feet | `growPlanet` in `src/client/Controllers/GroundCoverController.luau` |
| Arriving, going home, when meteors fall | `src/server/Services/PlanetService.luau` |
| Sky, jumps, floating rocks | `src/client/Controllers/PlanetController.luau` |
| The shape of a piece | `scripts/make-planet-kit.py`, then run it and upload again |

## Filming the trailer

Roblox only takes videos of the real game, so the game can film itself. In Studio,
press Play, pick a save, wait until you stand at your base, start your screen
recorder and press **T**. The screen goes clean and 14 shots play one after another,
each after a few seconds of black with its number. It takes about four minutes. Press
**T** again to stop early.

Nothing it shows is saved: the full refinery, the drones, the rocket and the pickaxes
are only put on show, and everything goes back when it ends. It never works in the
live game. The other miners at the giant meteor are stand-ins for other players.

| To change | Edit |
| --- | --- |
| Which shots, their order, length, time of day and wait | `Config.Trailer` (`Only = "Storm"` films just that one) |
| Where the camera goes | `src/client/Controllers/TrailerController.luau` |
| What stands where | `src/server/Services/TrailerService.luau` |

## The Skin Stall

The purple stall in the village market sells looks for Star Shards: 12 pickaxe
skins, 6 swing trails and 6 warehouse paints. Rare, Epic and Legendary skins add a
few percent to refinery Coins while worn; only the worn one counts.

Star Shards come from breaking shower and Golden meteors (with a limit per shower)
and from daily quests. They are never sold. A shower called with Robux gives none,
because then shards would count as bought. It has no Golden meteors either, so
no luck is sold. Studio gives 20 times more, for testing.

A skin needs its pickaxe cut into three meshes (handle, picks, glowing parts). They
are made by `scripts/make-skin-pieces.py` and go in `meshes\skins`. Double-click
`upload-meshes.cmd`, then **Push origin**. Until then the whole pickaxe gets one
color, with bands on the handle.

The stall itself is built in `SkinStall`. The ornaments on each skin (flames, icicles,
planets and so on) are in `Shared/SkinDecor` and fit every pickaxe.
Each device adds them only to its own player's pickaxe and the nearest others. If phones
lag near skins, lower `Config.Cosmetics.Ornaments`.

The screen is `CosmeticsController`. Its 3D pictures come from `CosmeticPicture`, its small
icons from `CosmeticIcons`, and its style from `Look`, which the main menu and the
collection book use too.

A Star Crate costs 12 shards and has one random skin. Its odds are in
`Config.Cosmetics.Rarities` (`CrateOdds`, must add up to 100) and the screen shows
them. A skin you already own gives some shards back. Keep crates away from Robux: if
shards were ever sold, Roblox's rules for paid random items would apply.

Exact skins can also be sold for Robux, but every id in
`Config.Cosmetics.SkinProducts` is 0, so nobody in the live game sees a Robux button.
To sell one, create a developer product on Roblox and put its id there. Suggested
prices are in `Config.Cosmetics.Rarities` (`Robux`). In Studio the button says ROBUX
TEST and gives the skin free. A skin bought twice gives another skin at least as rare,
never shards.

Never rename the id of a look: players' saves remember what they own by it.

## Adding 3D meshes (meteors and pickaxes)

Meteors and pickaxes use part-built models until you add meshes. A mesh that
is missing or fails to load falls back to the part-built look, so a bad file
never breaks the game.

1. **Make the model in Meshy.** Use text to 3D with a stylized, low poly look.
   Turn **PBR off** so you get one plain color texture. Keep it under about
   5,000 triangles so it runs well on phones. Export as **FBX** (or **GLB** if
   an FBX comes in without its colors).
   - Meteors (make 3): a rough, craggy meteor rock in dark charcoal stone
     with glowing orange lava cracks. Try a round one, a long one and a chunky one.
   - Pickaxes (one each): a stylized cartoon pickaxe **standing upright,
     handle pointing down**.
     - Rusty Pick: worn wood handle, chipped rusty head.
     - Iron Pick: leather-wrapped handle, clean steel head.
     - Crystal Pick: dark handle, glowing blue crystal head.
     - Plasma Pick: dark metal handle, glowing purple energy core in the head.
     - Steel, Obsidian, Magma, Frost, Void and Starforged: a simpler scripted
       version from `scripts/make-village-kit.py` shows until yours is uploaded.
2. **Drop the file in the `meshes` folder** of the repo:
   - meteors go in `meshes\meteors\`, with any name (for example `Round.fbx`);
   - pickaxes go in `meshes\pickaxes\`, named after the pickaxe id:
     `Starter.fbx`, `Iron.fbx`, `Steel.glb` and so on;
   - villagers' things go in `meshes\items\`, named as in
     `src/shared/VillagerItems.luau` (`Anvil.glb`, `Broom.glb` and so on). That
     file also says how big they are and how a hand holds them.
   - backpacks go in `meshes\backpacks\`, named after the level:
     `Level1.glb` to `Level9.glb`.

   The mesh files stay on your PC. Git ignores them.
3. **Double-click `upload-meshes.cmd`.** It uploads every new or changed file
   to the Roblox group, Hunter Game Productions, writes the ids into the game, and commits them.
   Then click **Push origin** in GitHub Desktop. Running it again skips files
   it already uploaded. If you delete a file from `meshes`, it asks whether to
   take that mesh out of the game.
   The loading page's pictures (`Loading.jpg`, `Logo.png` and `Meteor.png` in
   `meshes/pictures`) come with the repo and upload the same way. Until then,
   and until they have arrived on a player's screen, the page draws a simpler
   night scene. Their ids go into `src/first/Pictures.luau`.
4. **If a pickaxe comes in sideways,** set its `Rotation` in `Config.Meshes`
   in `src/shared/Config.luau` (for example `Vector3.new(0, 0, 90)`).

### One-time setup: an Open Cloud API key

`upload-meshes.cmd` needs a key that lets it upload to the group. Make it on the
Roblox account that owns the group. You make it once, and a key you already use
for this should keep working. The group's id is `$GroupId` in
`scripts/upload-meshes.ps1`.

1. Open the [Creator Dashboard](https://create.roblox.com/dashboard/credentials),
   go to **Open Cloud > API Keys**, and click **Create API Key**.
2. **Name:** `meteor-rush-mesh-upload`.
3. **Access Permissions:** in *Select API System*, pick **Assets**, then in
   *Select Operations* tick **Read** and **Write**.
4. **Security:** leave *Restrict IP addresses* off, unless you know your home
   IP never changes.
5. **Expiration:** leave it blank. Roblox turns a key off after 60 days of no
   use. If that happens, make a new one and run `upload-meshes.cmd -ResetKey`.
6. Click **Save & Generate key**, then **Copy Key to Clipboard**.
7. Find your **user id**: open your Roblox profile. It's the number in the
   web address, `roblox.com/users/<this number>/profile`.
8. Double-click `upload-meshes.cmd`. The first time, it asks for the user id
   and the key. Paste the key with right-click (it stays hidden).

The key is saved encrypted for your Windows login in
`%APPDATA%\MeteorRush\open-cloud.json`, outside the repo. **Never paste the
key into the repo, a chat or a pull request.** It works like a password. If
it ever leaks, delete it on the same dashboard page and make a new one.

### Pasting ids by hand (the old way)

You can still import a mesh in Studio (*File > Import 3D*), click the new
MeshPart, and paste its **MeshId** and **TextureID** numbers into
`Config.Meshes`. An uploaded mesh wins over a pasted one for the same pickaxe.

On Meshy's free plan the models are CC BY 4.0, so add "3D models created with
Meshy" to the game description. On a paid plan you own them and no credit is
needed.

## The pickaxe swing animation

The swing is a real Roblox animation: `src/shared/Animations/PickaxeSwing.rbxmx`
(a KeyframeSequence). It is generated by `scripts/make-swing-animation.py`, which
holds the key poses; change a pose there and run `python scripts/make-swing-animation.py`.
How fast it plays for each pickaxe, the trail and the whoosh are in `Config.Swing`.

**In Studio it works right away**: while `Config.Swing.AnimationId` is blank,
Studio makes a temporary animation from the file.

### Publishing the swing animation (once, before you publish the game)

The temporary animation only works in Studio. Before players can see the swing:

1. In Studio, open the Explorer: ReplicatedStorage > Shared > Animations > PickaxeSwing.
2. Right-click PickaxeSwing > **Save to Roblox**. Upload it under the same owner as
   the game (your account, or the group if the game is in a group).
3. Copy the new animation's id (Creator Hub > Creations > Animations, or the link it shows).
4. Paste it into `src/shared/Config.luau`: `AnimationId = "rbxassetid://YOUR_ID"`.
   Or send the id to Claude and it will do it.

Only R15 avatars play the swing (the animation moves R15 body parts).

## Codes

Players type codes in the Daily rewards window (the calendar button). You add codes on Roblox's website, and they work without publishing the game again.

1. Open your game on the [Creator Hub](https://create.roblox.com/dashboard/creations) and go to its **Configs** page.
2. The first time, click **Create config**. Name it `Codes`, exactly like that, and choose the type **string**. After that, click **Edit** on it.
3. Write the codes with commas between them, for example: `LAUNCH 10, STORM 5 2027-01-31`
   - First the code (letters and numbers only).
   - Then how many minutes of the player's own refinery income it pays (at most 14). New players get less: `LAUNCH 10` pays a brand new player 100 Coins.
   - Then, if you like, the last day it works, as year-month-day.
4. Click **Publish now**. It reaches players within a few minutes.

Each code works once per player. Remove a code from the list to end it. Never use the same name twice: players who had the old one can't get the new one.
