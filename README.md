# Stick Kingdoms

A 3D third-person multiplayer survival/building game made with Godot 4.7 (GDScript).
Every asset is either generated in code or free to use:

| Asset | Source |
|---|---|
| Stick man, pines, oaks, blossom trees, flowers, rocks, tools, house, castle, tool station, campfire, cows, chickens, terrain, clouds | Generated from primitives in `scripts/models/` and `scripts/world/` |
| Wooden buttons, parchment panels, item icons | Drawn in code (`scripts/ui/`) |
| Music (medieval lute loop) and all sound effects | Synthesised at startup (`scripts/autoload/audio.gd`) |
| Font "MedievalSharp" | Google Fonts, SIL Open Font License (`assets/fonts/OFL.txt`) |

## Running it

Open the folder in Godot 4.7 and press **Play**.

1. **Start Playing** asks you to log in or create an account.
   The online server is already filled in, and your account is saved there.
2. To play offline instead, tick **Start a server on this PC**.
   The game then starts a headless server in the background, and stops it again when you quit.
3. Pick a save: an empty one starts a new kingdom (you get a 6-digit PIN). Or join a friend with
   their PIN.

Game and server need the same version (`VERSION` in `scripts/autoload/net.gd`), otherwise the login
is refused with a message.

### Online server (LeoCloud)

A dedicated server runs on LeoCloud. The game uses it by default
(`OFFICIAL_SERVER` in `scripts/autoload/settings.gd`):

```
wss://it220215.cloud.htl-leonding.ac.at/stick-kingdoms
```

LeoCloud only lets traffic in through its HTTPS ingress, so that server speaks WebSocket
(`--websocket`) instead of UDP. Addresses starting with `ws://` or `wss://` use WebSocket,
anything else uses UDP as before.

Every push to `main` deploys it: `.github/workflows/deploy.yml` builds the `Dockerfile` into
`ghcr.io/greggeig/stick-kingdoms` and applies `k8s/` with kubectl (repo secret `KUBECONFIG`).
Saves live on the `stick-kingdoms-data` volume.

After the deploy the same workflow builds the Linux game, checks that it reaches the server and
publishes it as a new GitHub release (v0.2.0, v0.2.1, ...).

### Linux (x86_64) build

Download [stick-kingdoms-linux-x86_64.tar.gz](https://github.com/GregGeig/stick-kingdoms/releases/latest/download/stick-kingdoms-linux-x86_64.tar.gz)
(always the newest version), then:

```sh
tar xzf stick-kingdoms-linux-x86_64.tar.gz
./stick-kingdoms.x86_64                       # play
./stick-kingdoms.x86_64 --headless -- --server  # dedicated server
```

To build it yourself (needs the Godot 4.7 export templates):

```sh
godot --headless --path . --export-release "Linux x86_64" build/linux/stick-kingdoms.x86_64
```

### Playing with friends

Run one dedicated server:

```sh
godot --headless --path /path/to/stick-kingdoms -- --server            # port 24565 (UDP)
godot --headless --path /path/to/stick-kingdoms -- --server --port=25000
godot --headless --path /path/to/stick-kingdoms -- --server --time-scale=8   # days pass 8x faster (testing)
```

Everyone else enters the server's IP address on the login screen (for example `192.168.0.12`,
or `host:port`) and leaves **Start a server on this PC** unticked. To play over the internet,
the server's UDP port has to be reachable: forward the port on the router or rent a small VPS.

The server stores accounts and kingdoms in `user://server/` (on macOS that is
`~/Library/Application Support/Godot/app_userdata/Stick Kingdoms/server/`). Passwords are stored
salted and hashed.

## Preview folder

`preview/` is a copy of v0.2.4, the version from before the caves, monsters, meadows, ore gear, anvil
and minimap. It is a Godot project of its own (`godot --path preview`) called "Stick Kingdoms
Preview" and keeps its saves in a separate folder, so it can't touch the saves of the new version.

## Controls

| Key | Action |
|---|---|
| W A S D | Move (Shift: sprint, Space: jump) |
| Mouse | Look around, navigate the inventory |
| Left click | Attack / mine / place a building (hold to keep swinging) |
| Right click | Eat food |
| E | Pick up items / cook raw meat at a campfire / use a tool station / bring materials to a castle site / open doors and chests / sit down |
| Tab | Inventory (16 slots) and crafting, with your character on the right |
| 1-5 / mouse wheel | Choose a hotbar slot |
| R | Rotate the building you're placing |
| Esc | Pause menu (continue, settings, main menu, exit) |

## Rules

- The world is endless. It is generated from the kingdom's seed in 32 m chunks, and only the
  chunks around you (about 220 m) are built; the rest appears as you walk. Cows, chickens and bears
  follow the players around.
- You start with nothing. Sticks (1 wood) and small rocks (1 stone) lie on the ground, pick them
  up with E. A tree or big rock takes 4 hits with the right tool, or 10 by hand, and drops 3 wood
  or 3 stone. Everything grows back after 5 minutes.
- **Flower meadows** are the rarest biome (about a tenth of the land): open fields full of flowers, and groves of big oaks
  and pink blossom trees, about twice as tall as the pines. A big tree takes 6 hits with an axe
  (15 by hand) and drops 6 wood.
- Caves are inside the mountains, never near spawn: look for a stone entrance in a mountainside.
  Behind it is a system of tunnels, junctions, small rooms and halls, about 260 m long and 21 m
  deep, lit by glowing mushrooms. Ore is spread all over it and can only be mined with a
  pickaxe: iron and copper are common (about 37% each), gold is rare (about 11%), and
  diamonds, emeralds and rubies are the rarest (about 5% each). There is more gold and more
  gems deeper down, and always a gem in the deepest room. Gems glow in the dark. Mined ore
  grows back after 5 minutes. You can't build inside a cave, at its entrance or on thin ground
  above one, and castles need even more distance.
- **Stone golems** live in every cave, up to 4 at a time and in any room. They notice you from 13 m,
  follow you through the tunnels and hit for 16 damage, but they are slower than you, go back
  after 30 m and never leave the cave. A pickaxe does the most damage (6 hits), a sword takes 9
  and anything else 18. They drop 3 stone and often a copper, iron or gold. After you beat
  one, the next appears after 30 seconds at the earliest.
- **Brown bears** walk around outside and don't do anything until you hit one. Then it runs after
  you and strikes for 14 damage until you get away, hide in a house or it calms down. It takes 10
  sword hits and drops 3 raw beef.
- **Minimap** at the top right, 70 m in every direction, north is up. It shows the land, houses,
  friends, your castle and skulls at the last 5 places where you were defeated. The castle and the
  newest skull stick to the edge with their distance when they are further away.
- **Whip plants** are rooted next to about one in 13 trees, always the same ones, but never within
  32 m of the middle of the kingdom or right beside a building. They wake up when you are 10 m away,
  raise their vines and lash out up to 6.5 m for 12 damage. That takes half a second, so you can
  step out of the way. An axe or sword needs 6 hits, anything else 18. They drop 3 wood and grow
  back after 5 minutes. Cut the tree down as well and none grows there until the tree is back.
- Axes and pickaxes break after 20 trees or stones. Swords break after 50 hits.
- Crafting:
  - House: 4 wood + 2 stone. On a slope it stands on the highest ground under it, on a plank deck
    with wooden posts (and braces where they get tall) down to the ground, plus steps up to the
    door.
  - Castle: free to craft. Place it like a house: it appears as a see-through building site and
    clears the trees and stones under it. Walk up to it and press **E** to hand over materials
    (any amount, as often as you like). Once it has 300 stone, 150 wood, 20 iron, 3 gold and
    5 diamonds it turns into a solid stone castle on a stone base. Shadow bushes can't get in.
    - The gate and the tower door open and close with **E**, like the door of a house.
    - Second floor: stairs in the courtyard and in the big tower lead to a walkway along the
      walls.
    - The stairs in the big tower go on to its roof, with a chair to sit on (**E**) and a chest.
    - Sitting down opens the castle's upgrades. They are paid from the chest next to the chair:
      - Cannons (50 iron + 100 wood): one on each corner tower, they shoot at shadow bushes
        within 24 m on their own.
      - Catapult (20 iron + 150 wood + 40 stone): stands in the courtyard and throws a boulder
        over the walls every 7 seconds, 9 to 45 m far. It hurts shadow bushes and whip plants
        within 4 m of where it lands: one boulder for a shadow bush, three for a plant.
      - Moat with drawbridge (20 iron + 200 wood): dug into the ground around the castle.
        Raise and lower the bridge with **E** at the winch inside the gate or the lever on the
        other bank. In the water, hold Space to swim and climb out.
      - Stronger door (10 iron): iron plates on the gate and the tower door.
      - Extra door (60 iron): a second, iron gate behind the first one.
  - Chest: 10 wood + 3 iron, once the kingdom has a finished castle. Holds 20 stacks and is shared
    by everyone in the kingdom. It can stand outside, in a house or on any floor of a castle.
  - Tool station: 6 stone + 1 wood
  - Anvil: 5 iron + 4 stone. Press **E** next to it to reforge the sword in your hand for 2 iron. It
    keeps its material and wear. Every shape can be changed into every other:
    - Normal sword: balanced
    - Long sword: 35% more damage and 1 m more reach, but slower
    - Katana: a third faster, 15% less damage per hit
    - Ottoman sword: 10% more damage, a bit slower, and also cuts a second monster of the
      same kind within 3 m
  - Campfire: 3 wood
  - Sword (2 stone + 1 wood), pickaxe (1 stone + 2 wood) and axe (2 wood + 1 stone) can only be
    crafted at a tool station: walk up to it and press **E** to open its menu.
  - The same three also come in better versions, for the same wood and 3 ore (2 for gems):

    | Material | Strength | Tool lasts | Sword lasts |
    |---|---|---|---|
    | Stone | 1 | 20 | 50 |
    | Copper | 1.3 | 40 | 90 |
    | Iron | 1.6 | 80 | 160 |
    | Emerald | 1.8 | 300 | 500 |
    | Gold | 2.2 | 30 | 70 |
    | Diamond | 2.5 | 160 | 320 |

  - Rings (1 ruby + 3 gold, at the tool station): healing (health comes back 3 times as fast),
    protection (30% less damage) or strength (animals and enemies are hit 50% harder). A ring only
    works in slot 6 next to the hotbar, which shows up in the inventory only. One ring at a time.
- Day and night: one full day takes 10 minutes, and about 3.5 minutes of that is night. When it
  gets dark, **shadow bushes** (small dark bushes with glowing eyes) spawn around players, chase
  them and bite for 9 damage. Hide inside a house, where they can't follow, or fight back: any
  weapon hurts them, and a sword does double damage. They won't come close to campfires and they
  burn at sunrise. If your health reaches 0 you wake up in the middle of the kingdom and keep your
  inventory. Health comes back slowly while your food bar is above 25%.
- Cows die after 5 sword hits and drop 2 raw beef. Chickens die after 3 hits and drop 1 raw
  chicken. An axe or pickaxe needs twice as many hits, bare hands three times as many. Cook the meat at a campfire with E and eat it with right click. The food bar empties
  over 20 minutes. If it reaches zero you walk slower.

## Project layout

```
scripts/autoload/  settings, lang (EN/DE), audio, net (all RPCs)
scripts/server/    game server: accounts, kingdoms, inventories, animals, persistence
scripts/world/     endless deterministic world generation (shared by server and client), chunk
                   streaming (chunk_world.gd) and visuals
scripts/models/    procedural meshes and the animated stick man
scripts/game/      client game scene and local player controller
scripts/ui/        theme, main menu, HUD, inventory/crafting, settings
tests/             check.tscn (compiles every script), net_test.tscn (plays against a
                   running server), visual_test.tscn (windowed screenshots),
                   grip_test.tscn (close-ups of the held tools), cave_test.tscn (walks into
                   caves, cave pictures and ore rarity statistics), castle_test.tscn (castle, castle site and a
                   house on stilts), enemy_test.tscn
                   (bears and golems, against a running server), meadow_test.tscn (biome shares and
                   pictures), anvil_look_test.tscn (sword shapes), castle_play_test.tscn (doors, stairs, upgrades, chair and
                   chests in the real game, starts its own server)
```

To run the tests, start a server first (`--time-scale=8` for the night part of net_test), then:

```sh
godot --headless --path . res://tests/check.tscn
godot --headless --path . res://tests/net_test.tscn
```
