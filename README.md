# Ironfall

A 5v5 steampunk mech MOBA built in Godot 4.8. Three lanes run along old tramways through a shattered steam city. The jungle is the rubble between them, and a polluted canal plays the part of the river.

**Play it:**
- **Windows:** download [Ironfall-Windows.zip](https://github.com/mattlaughter-cpu/ironfall/releases/latest/download/Ironfall-Windows.zip), unzip it, and run `Ironfall.exe`. If SmartScreen appears, click More info, then Run anyway.
- **Linux (x86_64):** download [Ironfall-Linux.tar.gz](https://github.com/mattlaughter-cpu/ironfall/releases/latest/download/Ironfall-Linux.tar.gz), then `tar xzf Ironfall-Linux.tar.gz && cd Ironfall && ./Ironfall.x86_64`. It is one self-contained file and needs a Vulkan GPU driver and glibc 2.34 or newer (Ubuntu 22.04, Debian 12, Fedora 35 or later).
- **macOS (Apple Silicon and Intel):** download [Ironfall-macOS.dmg](https://github.com/mattlaughter-cpu/ironfall/releases/latest/download/Ironfall-macOS.dmg), open it and drag Ironfall into Applications, then **right-click Ironfall and choose Open** the first time (the app is not notarized; on macOS 15+ use System Settings > Privacy & Security > Open Anyway). If macOS calls it damaged, run `xattr -cr /Applications/Ironfall.app` in Terminal. A plain [zip](https://github.com/mattlaughter-cpu/ironfall/releases/latest/download/Ironfall-macOS.zip) is also there. This build has not been tested on a Mac by the author.
- All come from the [latest release](https://github.com/mattlaughter-cpu/ironfall/releases/latest). Mac, Linux and Windows players can play online together as long as the versions match.

**Style:** mechs wear brass, gunmetal and team-coloured enamel. Towers are copper steam-cannon boilers, reactors are pressure tanks, and each nexus is a grand engine with flywheels and smokestacks. The streets add gas lamps, copper steam mains, steam vents, tram rails, cobbles showing through the asphalt, and airships circling the skyline.

Launch it from Super+Space → **Ironfall**, or run:

```
godot --path ~/Projects/moba
```

## What's in it

- **Map:** three lanes (top, mid, bot) on cracked asphalt with burnt-out cars, street props, craters, fires and smoke. Each lane has an outer, inner and base turret, then a reactor (inhibitor). Each base has two core turrets and a command core (nexus). As in League, a structure can't be damaged until the one in front of it falls.
- **Jungle:** a dense grid of ruins carved into alleys. It has scrap-drone, sentry and Power Cell camps (the Power Cell is a buff camp), plus two Colossus boss pits that buff the team that kills one.
- **Minions:** waves every 30 s with melee, ranged and siege drones. If you destroy a lane's reactor, a super drone joins your waves in that lane. It is a rocket gunner: it stays back and fires small steam rockets that burst for splash damage on everything near the target.
- **Heroes (mechs):**

  | Hero | Platform | Kit |
  |---|---|---|
  | Vanguard | Assault | Rocket Fist dash-stun, Bulwark shield, Seismic Stomp, Orbital Drop |
  | Razor | Skirmish | Blade Dash, Overdrive, Whirl, Execute (resets on kill) |
  | Longbow | Artillery | Rail Shot (piercing), Overclock, Grapple Retreat, Artillery Barrage |
  | Tesla | Reactor | Arc Bolt, EMP Field, Phase Blink, Chain Storm |
  | Rattler | Gunner | Gatling Sweep, Cluster Bomb, Hot Barrels, Gatling Gunship (zeppelin) |
  | Tinker | Engineer | Rivet Gun, Steam Turret, Patch Up, Big Bertha |
  | Chrono | Clockwork | Balance Wheel, Rewind, Slow Time, Stop the Clock |

- **Progression:** levels 1–18, one skill point per level. Basic abilities are capped at rank ⌈level/2⌉. The ultimate (R) unlocks at levels 6, 11 and 16. HP, damage, armor, attack speed and energy all scale with level.
- **Scrap and platform upgrades:** you earn scrap from last hits, kills, assists, camps and turrets, plus a passive trickle. Spend it at your dropship (P). Whenever you get the last hit or the kill credit, a brass scrap cog pops up over the wreck, spins and shows what you salvaged. Each platform mounts only certain upgrade families (plating, melee, ballistic, energy, servo, mobility, core). Owning the previous tier discounts the upgrade. The Command Module fits every platform.
- **Bots:** they lane behind their wave, last-hit, respect turret range, trade when ahead, use abilities, retreat and recall, and shop. Junglers clear camps and gank.
- **Fog of war:** you only see what your team's units can see.

## Playing with friends (online)

Up to 10 people can play: one hosts, the rest connect by IP address. Everyone needs the same version of the game.

1. **Host:** on the title screen click **HOST ONLINE GAME**. The lobby shows the address to share: your public IP for friends on the internet, and your local address for friends on the same network or VPN. Choose **Co-op** (friends join your team against the bots) or **Versus** (friends are split between the two teams), pick your hero, and press **START MATCH** when everyone has arrived. Empty slots are filled with bots.
2. **Friends:** click **JOIN A FRIEND**, type the host's address, press **CONNECT**, pick a hero and wait for the host to start.
3. **Connecting over the internet:** the game uses **UDP port 7777**. It asks the router to open that port itself (UPnP), and the lobby says whether that worked. If friends can't connect, forward UDP 7777 to the host's PC in the router settings, or use a VPN such as Tailscale and give friends the VPN address. The first time the host runs the game, Windows asks whether to let it through the firewall: allow it.
4. If a friend drops out mid-match, a bot takes over their hero. If the host leaves, the match ends for everyone.

How it works: the host runs the whole match, and friends send their clicks and key presses to it. The host sends back where everything is (15 times a second) plus what happened (attacks, spells, deaths, waves), and each friend's game replays that, so it needs no extra setup beyond the address. Because there is no local prediction, a friend's hero reacts after one round trip to the host (about a tenth of a second on a good connection).

## Platform kits (Blender)

Bellows and Icebox wear kits modelled in Blender, not built from primitives at runtime. Each kit
slot belongs to one shop family and comes in four tiers. Buying or upgrading an item of that
family swaps the slot for the next tier with the assembly animation, and selling drops it back.
The purchase popup shows the new piece.

| Hero | Slot (family) | Tier 0 to tier 3 |
|---|---|---|
| Bellows | Boiler (core) | riveted boiler, then steam dome and safety valve, then superheater coil and twin stacks, then side drums, triple stacks with spark arresters and a spinning flyball governor |
| Bellows | Fuel plant (energy) | pumping bellows, then fuel tank with sight glass, then second tank and working hand pump, then pressurised oil sphere with swinging hoses |
| Bellows | Flame lance (melee) | finned lance with pilot flame, then igniter cage, then twin barrels and bayonet, then rotary three-barrel flamer with heat shield |
| Bellows | Armour (plating) | chest heat shield and shoulder caps, then pauldrons and nameplate, then firebrick apron and swinging chains, then furnace grille and shoulder stacks |
| Icebox | Coolant plant (core) | glass coolant tank with turning coil, then pumping compressor, then twin tanks and radiator, then triple-tank plant with condenser fan |
| Icebox | Ray emitter (energy) | frosted emitter with crystal, then focusing rings, then cooling coil and capacitor jars, then orbiting crystal array |
| Icebox | Armour (plating) | shoulder vents, then rime-crusted chest plate, then pauldrons with swaying icicles, then ice collar |
| Icebox | Cryo jets (mobility) | single jet, then skates under the feet, then twin jets, then turbine jets |

Moving parts are animated in `scripts/kits.gd`: spinning fans, governors and barrels, pumping pistons,
flickering flames, recoil that kicks barrels back when a shot or ability fires, and a pendulum
model for hanging chains, hoses and icicles that lag behind the mech's real acceleration as it
walks, starts, stops and turns.

To change a kit, edit `tools/kits/<hero>.py` (shared helpers in `tools/kits/kitlib.py`), then run
`blender -b --python tools/kits/<hero>.py -- --preview out.png` (writes `assets/kits/<hero>.glb`
and an optional Cycles preview grid) and `godot --headless --path . --import`. Mount points and
which family drives which slot are in `scripts/kits.gd` (`KITS`).

## Controls

| Input | Action |
|---|---|
| Right-click | Move / attack |
| Q W E R | Cast. Hold to see the indicator, release to fire at the cursor |
| Ctrl + Q/W/E/R | Level an ability (or click the + above it) |
| A, then left-click | Attack-move |
| S | Stop |
| B | Recall to base |
| P | Shop (only at your dropship) |
| 1 | Use repair kit |
| Tab (hold) | Scoreboard |
| Y | Toggle camera lock |
| Space (hold) | Snap camera to your mech |
| Mouse wheel | Zoom |
| Minimap | Left-click pans the camera, right-click moves |
| Esc | Menu |

## Layout

- `scripts/data.gd`: every number (heroes, abilities, items, minions, structures, camps). Balance here.
- `scripts/map.gd`: city generation, roads, canal, ruins, props, fires, navmesh.
- `scripts/main.gd`: match flow, combat, rewards, vision, input.
- `scripts/hero.gd`, `minion.gd`, `structure.gd`, `monster.gd`, `unit.gd`: the unit types.
- `scripts/abilities.gd`: ability logic. `bot.gd`: AI. `hud.gd`: UI. `fx.gd`: effects.
- `scripts/steam.gd`: steampunk kit (aged-metal materials, gears, pipes, chimneys, steam).
- `shaders/`: mech_steam (mech skin), steam_metal (brass/copper/iron), ruin damage, asphalt, ground, canal, rubble, fog of war, team tint, particles.

## Testing

- `tools/shot.sh res://scenes/main.tscn out.png --hero=longbow --botplayer --timescale=4 --shotat=120` renders a screenshot offscreen through gamescope.
- `godot --headless --path . -- --hero=tesla --botplayer --timescale=10 --simtest=2400` runs a full bot match and prints a report.
- `tools/nettest.sh 80 --versus` hosts a match on this machine and joins it with two scripted friends (headless), then prints what each side saw. The host and both friends should report the same kills, minion counts and structures.

## Asset credits (all CC0)

- Mechs: Quaternius, *Animated Mech Pack* (quaternius.com)
- City buildings, roads, cars, drones and turret heads: Kenney, *City Kit Commercial / Industrial / Roads*, *Car Kit* and *Tower Defense Kit* (kenney.nl)
- Automaton model (DEADEYE): Quaternius, *RobotExpressive* (CC0), via the three.js examples.
- Surface textures (albedo, normal and AO/roughness/metal maps): Poly Haven (polyhaven.com, CC0): *Cobblestone Floor 04*, *Worn Brick Floor*, *Large Sandstone Blocks 01*, *Metal Grate Rusty*, *Castle Brick 07*, *Clay Roof Tiles 02*, *Precast Stone Paving*, *Concrete Debris*, *Brown Mud Rocks 01*, *Rubble*, *Broken Brick Wall*, *Red Brick 03*, *Metal Plate 02*, *Rust Coarse 01* and *Weathered Planks*. They are in `assets/textures/`.
- Music: *Duel on the Rim* (V1 and V2), supplied by the project owner, plays in a shuffled playlist with the synthesised dusk theme.
- Announcer: match-start and lane-battle lines spoken by the Microsoft Edge neural voice en-GB-LibbyNeural, slowed and quiet (not CC0). Generated clips live in `assets/audio/voice/`.
- Sound effects: Kenney, *Sci-Fi Sounds*, *Impact Sounds*, *Interface Sounds* and *RPG Audio* (kenney.nl; licences in `assets/audio/licenses/`). The cannon, rifle, rocket, steam, footstep, harpoon and arc sounds, the stingers, the city ambience and the dusk music theme are synthesised by `tools/make_audio.py`. Rifle and cannon reports, and Rattler's minigun spin-up/fire, are sliced from kurt's CC0 *Gunshots* and rubberduck's *25 CC0 bang / firework SFX* (opengameart.org). The energy-weapon set (capacitor-discharge beam shots, impact sizzles, Tesla-coil crackle, the Frost Ray's glassy cryo beam, cryo and drone blaster shots, charge-up whines) is synthesised by `tools/sfx/make_sfx.py`. Metal-on-metal melee impacts are rubberduck's *100 CC0 metal and wood SFX* and *75 CC0 breaking/falling/hit SFX* (opengameart.org, CC0).

## Recent additions

- **Lane gates:** minions on top and bot take the short canal-cut by default. The top gate unlocks at 2:00, the bot gate at 3:00, then each repeats every 7 minutes. A HUD timer counts down; an announcement fires 30 seconds before each unlock. Stand on a gate to capture it (paused if both teams are there). Diamonds on the minimap: dark locked, gold contestable, team colour held. The team that holds a gate gets a 10% max-HP shield on every minion that marches through it. Super drones hit 10% harder.
- **Watch-lantern wards (4 or G):** place a clockwork lantern up to 9 m away. It reveals a 15 m radius for 150 s and lights the area around it. You hold 2 charges, each recharging in 80 s. Enemy wards show up when you stand next to one; press **F** to smash it.
- **Rockets:** towers fire steam rockets from four-tube pods. Longbow's basic attacks are mini rockets with light splash damage, **Rocket Lance** (Q) fires a heavy rocket that explodes on hit, and **Rocket Barrage** (R) rains rockets onto the target area.
- **Victorian city:** brick and stucco buildings with slate roofs and gaslit sash windows. A grand quarter surrounds each base (clock towers, copper cupolas, automatons) and industrial slums fill the middle (factories, smokestacks, coal smoke). Also added: iron bridges over the canal, derailed locomotives, steam carriages, gliders and airships.
- **Jungle side streets** are now broken cobbled alleys instead of paved roads.
- **Visible upgrades:** every shop item bolts real hardware onto the mech. Plating adds chest armour, melee adds forearm blades, ballistic a shoulder gun pod, energy a capacitor bank, servo knee gears, mobility jet thrusters, and core a gyro module on the head. Higher tiers swap in bigger versions. Buying plays an assembly animation in which the pieces fly in and snap into place, and the player also gets a popup with a 3D close-up of the part and its stats.
- **Progressive structure damage:** at 75/50/25% health, towers, reactors and the core lose parts, gain scorch marks and glowing breaches, vent steam, catch fire and start to lean.
- **Actives:** Snare Gauntlet and Bear-Trap Claws (melee, attack builds) root an enemy in place. Stun Capacitor and Concussion Core (power builds) stun briefly. Click the item outside the shop. Recommended builds for each platform include the one that fits. IRONCLAD (Crawler frame) is a gunner torso on a steam crawler with moving caterpillar treads, a boiler, a smokestack and a ram plough. DOZER is the melee hybrid on the same treads: a plough blade and a spinning saw, and the links roll as it drives. ZEPHYR (Gyro frame) hovers on two ducted steam rotors under a lacquered gondola. Bots pick from role pools, so teams vary from match to match.
- **Lark** (new flyer): rocket boots that stay lit. Launch hops him straight up so projectiles and charges pass underneath, Grapple swings him off the street or a wall, and Strafe Run rakes a line from overhead.
- **Three magic mechs** (19th to 21st): **Coil** chains lightning and fires an EMP pulse that stuns; **Mantlet** locks into a rooted turret and its gravity damage doubles while braced; **Hex** lays cursed ground that slows and grinds enemies down.
- **Sledge** (new, 18th hero): melee smith with a sledgehammer. Haymaker (a visible hammer swing) lunge-stun, Anvil Plate shield, Ground Pound (throws up debris, then a 90% snare easing to 60% and 30% over three seconds), and **Warp Slam**, which teleports him to any of your wards (aim near it) and crashes down on it, stunning everything around.
- **Tinker's turrets** now come two at a time (three at max rank), hit harder, and have health: enemies can shoot them down. Big Bertha hits harder and can be destroyed too. **Longbow's** Rocket Barrage does more damage at max rank.
- **Flasks** (shop, Supplies tab, on sale from 12:00): Might, Arcana, Bulwark and Swiftness. Each gives a strong 4-minute buff and is lost if you die.
- **Buff window** (top-left): every active buff and status as a small chip with its timer; hover one to read what it does. The soundtrack is now the two *Duel on the Rim* tracks, looping.
- **Auxiliary hardpoint (every platform):** three specialist parts, one per ability type, each needing a built tier II+ damage or plating part first. **Sanguine Pistons** (physical): 12% of physical damage dealt, attacks and abilities, returns as health. **Aether Siphon** (caster): 12% of ability damage returns as health. **Thornback Carapace** (plating): reflects 20% of damage taken at the attacker. Every hero's primary damage ability (Q) now damages turrets. Red team's plating is bare titanium.
- **Shop rework:** category tabs, an upgrade tree for each hardpoint family, search and an "affordable only" filter, a detail panel, and a hardpoint row where you can sell parts (double- or right-click a card to buy). 17 new items: alternate tier-2/3 branches, tier-3 parts for servo, mobility and core, and consumables (Boiler Tonic on key 2, Overpressure Draught on key 3, Spare Watch-Lantern). Each hardpoint family holds one part.
- **Canal:** jade water with animated ripples and caustics, warm lamp reflections, brick-and-granite quay walls, iron railings, bollards, landing steps and quay gas lamps.
- **Controls & Settings (F1):** a full key reference with drawn keycaps, plus live settings for edge pan, pan speed, camera lock, health bars, HUD numbers and master volume. Settings are saved to `user://ironfall_settings.cfg`.
- **DEADEYE (humanoid automaton sniper):** a brass robot with a smaller lantern head and a long sniper rifle (scope, bolt handle, magazine, folded bipod) held in both hands with the barrel pointing the way he faces, a holstered pepperbox and a voltaic capacitor backpack. **Longshot** (Q) charges behind a laser sight and hits the first enemy in line, harder at range. **Oil Slick** (W) bursts a round pool of engine oil: the first enemy to step in slips and falls, then staggers slowed. From rank 2 the oil also burns for magic damage, and drones take extra, so it helps clear waves later. Tracked platforms only skid and hover platforms float over it. **Phase Anchor** (E) drops a beacon and teleports to the cursor; press E again within 3 seconds to snap back (the button shows a RETURN countdown), and the window expiring puts it on cooldown. **Voltaic Barrier** (R) cuts all damage taken and electrocutes anyone who hits him.
- **HOUND (the counter):** a dark tracker built to run snipers down. **Seeker Hook** (Q) drags the first enemy in line to Hound and stuns it. **Signal Jammer** (W) silences enemies in an area, breaks channels and cancels pending teleport returns. **Mag-Clamps** (E) clears slows and grants slow immunity plus move speed, so oil can't topple him. **Breach Charge** (R) leaps onto an enemy, strips shields and barriers for bonus damage, stuns, and insulates Hound against shocks.
- **SALVE (clinic, support):** a field hospital on legs. **Suture** (Q) heals the ally you aim at, or Salve herself. **Vapour Ward** (W) leaves a cloud that heals allies standing in it. **House Call** (E) is a short hop. **Panacea** (R) mends every ally in an area at once. Infirmary upgrades (Lint and Laudanum through the Panacea Engine) make every heal land harder. A Field Ampoule consumable restores 220 HP on the spot.
- **LODESTONE (bulwark tank):** heavy iron with a spinning chest magnet. **Lodestone** (R) hauls every nearby enemy in and roots them in place for a couple of seconds: they can still shoot, but they cannot move. Ballast, Pile Driver and Trench Slam are the shield, the stun lunge and the slam.
- **BELLOWS (foundry):** a short-range burner. **Flamethrower** (Q) sprays a long jet of fire for over a second that burns and slows. Slag Plate absorbs damage, Backdraft throws him clear, and **Blowout** (R) bursts the boiler on everyone around him.
- **ICEBOX (cryo):** a ranged controller. **Frost Ray** (Q) fires a beam down a line that damages and heavily slows everything in it. Rime Plate absorbs damage, **Cold Snap** (E) is a slowing ring around him, and **Glacier Drift** (R) launches a huge, slow-moving chunk of ice that shatters at the target point (or on touching an enemy hero) and freezes everyone in a large circle for 2 to 2.8 seconds.
- **RATTLER (gatling gunner):** six spinning barrels on the right arm, an ammo drum on the back and a rack of red-lamped bombs on the left shoulder. **Gatling Sweep** (Q) spins up and hoses a stream of skillshot rounds down a line. **Cluster Bomb** (W) lobs a canister that bursts into a ring of blinking mini bombs. **Hot Barrels** (E) dumps coolant for attack speed. **Gatling Gunship** (R) calls a zeppelin down a long line with three gatling guns that hose a wide splash area beneath and ahead of it. Cluster Bomb blasts also knock enemies into the air (once per cast).
- **TINKER (combat engineer):** a tool locker, crane hook, welding torch and rivet gun. **Rivet Gun** (Q) punches through a line. **Steam Turret** (W) bolts down a little steam gun (up to two). **Patch Up** (E) welds an ally. **Big Bertha** (R) drops a wheeled siege mortar that lobs explosive shells.
- **CHRONO (clockwork mage):** a clock face on the back with turning hands, a pendulum and forearm escapement wheels. **Balance Wheel** (Q) flies out and swings back, cutting twice. **Rewind** (W) snaps him to where he was three seconds ago and returns lost health. **Slow Time** (E) crawls an area. **Stop the Clock** (R) freezes everyone inside a giant clock face, then dumps the damage when time restarts.
- **Look and sound:** mech plating now has brushed grain, edge grime and darker creases, and screen-space indirect light is on. Weapon reports and metal strikes are resynthesised as struck metal (a boom and a ring) instead of the old cartoon hits.
- **The canal:** it now snakes between the bases instead of running straight. It has been shelled dry: a mud and silt bed, cracked where it has dried out, with a murky trickle winding down the middle. The brick embankments are breached in places, with masonry spilled into the bed. Wrecked narrowboats, a sunken boiler, blown lock gates, a tipped carriage and burst steam mains lie in the mud. It still runs under the mid-lane bridge and through both boss pits.
- **Repair and fuel cubes:** glowing glass cubes on brass plinths sit at 12 spots across the map, mirrored for both teams: on the side streets, in the alleys and down in the canal bed. Walk onto a green **repair cube** to heal 30% of your HP, or a blue **fuel cube** to refill 40% of your energy. A cube is only used up if you need it, and it respawns after 60 s (its plinth ring brightens as it comes back). Cubes show on the minimap as filled squares when ready and hollow while respawning. Bots detour to them when they're hurt or low on energy and no enemies are close.
- **Battlefield clutter:** piles of loose bricks, broken masonry and steampunk scrap (gears, burst pipes, girders, riveted plates, barrels, half-buried cog wheels) line the roads, side streets, camps and ruins. It's visual only, so pathing is unchanged.
- **RONIN (sword skirmisher):** every basic swing also cleaves the enemies in a widening arc in front of him, so he slides through a minion line. At level 6 he draws a second sword and each swing gains a follow-up hit. **Blade Slide** (Q) dashes straight through a wave, **Whirlwind** (E) spins him forward hitting everything around him repeatedly, wider and longer as it ranks up, **Cross Cut** (W) lunges and stuns, and **Finisher** (R) executes a wounded target.
- **Target marker & ignore:** the enemy you're attacking gets a pulsing square bracket on screen. Shift + right-click an enemy to ignore it: auto-attack skips it (shown greyed, with "IGNORING" in the status line) until you click that enemy directly, click the ground, or attack-move.
- **Sound:** a dusk music theme (strings, brass pad, music box and a ticking clock) over a city ambience of wind, foundry hum and distant steam. Every weapon has its own report: steam cannons, rocket launches, Tesla-coil discharges, cryo shots, harpoons and drone blasters. Ability beams and rays have their own sounds: a capacitor whine and discharge on energy skillshots, and a humming, glassy, crackling Frost Ray. Melee hits are real metal striking metal. Also explosions, mech footfalls, crawler and gyro engine loops, ability sounds, recall hum, level-up bells, announcement chimes, coins when you buy, sell or last-hit, ward latch and smash, button clicks, and victory/defeat stingers. Sounds pan with their position on screen and fade with distance from the camera. Master, Music & ambience, and Effects volumes are in F1. `tools/make_audio.py` rebuilds the sound bank; `tools/record_audio.sh` records a match's audio offscreen for testing.
