"""Asks Roblox for the game's likes, favorites and group members.

Run by .github/workflows/community-counts.yml:
    python scripts/community-counts.py <counts file>

The ids come from Config.Community. The file is only changed when a number changed.
If Roblox doesn't answer one question, that number keeps its last value.
"""

import json
import pathlib
import re
import sys
import time
import urllib.request

CONFIG = pathlib.Path(__file__).parent.parent / "src/shared/Config.luau"


def read_id(name: str) -> int:
    block = re.search(r"^Config\.Community = \{(.*?)^\}", CONFIG.read_text("utf-8"), re.S | re.M)
    found = block and re.search(rf"^\s*{name} = (\d+),", block[1], re.M)
    if not found:
        sys.exit(f"Config.Community.{name} not found")
    return int(found[1])


def ask(url: str) -> dict:
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={"Accept": "application/json"})
            with urllib.request.urlopen(request, timeout=20) as answer:
                return json.load(answer)
        except (OSError, ValueError) as problem:
            print(f"{url}: {problem}")
            time.sleep(5 * (attempt + 1))
    return {}


def fetch(universe: int, group: int) -> dict:
    """The counts Roblox gave us. One that is missing or not a number is left out."""
    votes = (ask(f"https://games.roblox.com/v1/games/votes?universeIds={universe}").get("data") or [{}])[0]
    favorites = ask(f"https://games.roblox.com/v1/games/{universe}/favorites/count")
    counts = {"Likes": votes.get("upVotes"), "Favorites": favorites.get("favoritesCount")}
    if group:
        counts["Members"] = ask(f"https://groups.roblox.com/v1/groups/{group}").get("memberCount")
    return {key: n for key, n in counts.items() if type(n) is int and n >= 0}


def main() -> None:
    path = pathlib.Path(sys.argv[1])
    universe, group = read_id("UniverseId"), read_id("GroupId")
    if universe == 0:
        print("Config.Community.UniverseId is not set yet, so there is nothing to count.")
        return
    old = json.loads(path.read_text("utf-8")) if path.exists() else {}
    if old.get("UniverseId") != universe:
        old = {}
    new = {"UniverseId": universe, "Likes": 0, "Favorites": 0, "Members": 0}
    new.update({key: old[key] for key in new if key in old})
    if group == 0:
        new["Members"] = 0
    found = fetch(universe, group)
    print("Roblox says:", found)
    if not found:
        sys.exit("Roblox gave no counts")
    new.update(found)
    if new != old:
        path.write_text(json.dumps(new, indent=2) + "\n", "utf-8")


if __name__ == "__main__":
    main()
