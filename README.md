# Meteor Rush

A Roblox mining simulator with a small base. Meteors fall into the crater. You mine them for ore, carry the ore to your own base, and your refinery turns it into Coins. Then you spend the Coins on better pickaxes.

All the code lives in this repo. **Rojo** copies it into Roblox Studio while you work, so you never edit scripts inside Studio.

## Quick start (Windows): double-click `start.cmd`

After you install Roblox Studio and clone the repo (steps 1 and 2 below), double-click **`start.cmd`** in the repo folder. It does steps 3 and 4 for you, builds `MeteorRush.rbxl` the first time, opens it in Studio and starts Rojo. It's safe to run every time.

You still do two things by hand:
- **Every time:** in Studio, click *Plugins > Rojo > Connect*, then press Play. Rojo can't connect for you.
- **First time only:** the publish, API access and Max Players settings from step 5. The script prints these steps.

Keep the black window open while you work. Close it when you're done.

## One-time setup (Windows), by hand

You only do this once per computer. `start.cmd` does steps 3 to 5.1 for you.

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

1. In GitHub Desktop, switch to the branch you want to test (for a pull request, use *Branch > Fetch*, then pick its branch).
2. In PowerShell, in the repo folder, run:

   ```powershell
   wally install     # only needed when wally.toml changed, but it is safe to run every time
   rojo serve
   ```

   Leave this window open. It shows `Rojo server listening`.
3. In Studio, open the **Plugins** tab and click **Rojo**, then **Connect**. The code appears under `ServerScriptService`, `ReplicatedStorage` and `StarterPlayer`.
4. Press **Play** (F5). To test with more than one player, use *Test > Clients and Servers > 2 Players > Start*.

When you edit a file in `src/` and save it, Rojo updates Studio right away. Stop and start Play again to see the change.

## Tuning the game

Every price, rate and timer is in **`src/shared/Config.luau`**, with a comment on each line. Change a number, save, and press Play. You never need to touch the other files to rebalance the game.

| Want to... | Change |
| --- | --- |
| Make meteors fall more often | `Config.Meteor.SpawnInterval` |
| Make meteors bigger or tougher | `MinHealth` / `MaxHealth` |
| Let players carry more | `Config.Player.BackpackCapacity` |
| Make the base earn faster | `Config.Refinery.OrePerSecond` or `CoinsPerOre` |
| Change pickaxe prices or power | `Config.Pickaxes` |

## How the code is laid out

```
src/
  shared/        Code both sides can read (ReplicatedStorage.Shared)
    Config.luau    every tunable number
    Remotes.luau   the list of client <-> server messages
  server/        Runs on Roblox's server (ServerScriptService.Server)
    Services/      Map, Data (saves), Plots, Meteors, Mining, Refinery, Shop
  client/        Runs on each player's device (StarterPlayerScripts.Client)
    Controllers/   HUD, Mining input, Shop screen
```

The **server is in charge** of Coins, ore, purchases and saves. The client only asks ("I want to mine this meteor"), and the server checks the request before doing anything. That stops exploiters from giving themselves Coins.

Player data is saved with [ProfileStore](https://github.com/MadStudioRoblox/ProfileStore), which locks each save so two servers can't overwrite each other.

## Checks

Every pull request runs these automatically (GitHub Actions). You can also run them yourself:

```powershell
stylua src          # auto-format the code
selene src          # find common mistakes
```

## Troubleshooting

- **`rojo serve` says ServerPackages not found:** run `wally install` first.
- **Output says `Roblox API services unavailable - data will not be saved`:** the place isn't published, or *Enable Studio Access to API Services* is off. Do step 5 of the setup again.
- **Rojo button won't connect:** make sure the `rojo serve` window is still open, and that Studio and PowerShell are on the same computer.
- **`rokit` / `wally` / `rojo` "is not recognized":** close and reopen PowerShell after installing Rokit.
