# Ironfall

A 5v5 steampunk mech MOBA built in Godot 4.8. Three lanes run along old tramways through a shattered steam city. The jungle is the rubble between them, and a polluted canal plays the part of the river.

**Play it on Windows:** download [Ironfall-Windows.zip](https://github.com/mattlaughter-cpu/ironfall/releases/latest/download/Ironfall-Windows.zip) from the [latest release](https://github.com/mattlaughter-cpu/ironfall/releases/latest), unzip it, and run `Ironfall.exe`. If SmartScreen appears, click More info, then Run anyway.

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

- **Progression:** levels 1–18, one skill point per level. Basic abilities are capped at rank ⌈level/2⌉. The ultimate (R) unlocks at levels 6, 11 and 16. HP, damage, armor, attack speed and energy all scale with level.
- **Scrap and platform upgrades:** you earn scrap from last hits, kills, assists, camps and turrets, plus a passive trickle. Spend it at your dropship (P). Whenever you get the last hit or the kill credit, a brass scrap cog pops up over the wreck, spins and shows what you salvaged. Each platform mounts only certain upgrade families (plating, melee, ballistic, energy, servo, mobility, core). Owning the previous tier discounts the upgrade. The Command Module fits every platform.
- **Bots:** they lane behind their wave, last-hit, respect turret range, trade when ahead, use abilities, retreat and recall, and shop. Junglers clear camps and gank.
- **Fog of war:** you only see what your team's units can see.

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

## Asset credits (all CC0)

- Mechs: Quaternius, *Animated Mech Pack* (quaternius.com)
- City buildings, roads, cars, drones and turret heads: Kenney, *City Kit Commercial / Industrial / Roads*, *Car Kit* and *Tower Defense Kit* (kenney.nl)
- Automaton model (DEADEYE): Quaternius, *RobotExpressive* (CC0), via the three.js examples.
- Surface textures (albedo, normal and AO/roughness/metal maps): Poly Haven (polyhaven.com, CC0): *Square Cobblestone*, *Cobblestone 05*, *Precast Stone Paving*, *Concrete Debris*, *Brown Mud Rocks 01*, *Rubble*, *Broken Brick Wall*, *Red Brick 03*, *Metal Plate 02*, *Rust Coarse 01* and *Weathered Planks*. They are in `assets/textures/`.
- Sound effects: Kenney, *Sci-Fi Sounds*, *Impact Sounds*, *Interface Sounds* and *RPG Audio* (kenney.nl; licences in `assets/audio/licenses/`). The cannon, rifle, rocket, steam, footstep, harpoon and arc sounds, the stingers, the city ambience and the dusk music theme are synthesised by `tools/make_audio.py`.

## Recent additions

- **Watch-lantern wards (4 or G):** place a clockwork lantern up to 9 m away. It reveals a 15 m radius for 150 s and lights the area around it. You hold 2 charges, each recharging in 80 s. Enemy wards show up when you stand next to one; press **F** to smash it.
- **Rockets:** towers fire steam rockets from four-tube pods. Longbow's basic attacks are mini rockets with light splash damage, **Rocket Lance** (Q) fires a heavy rocket that explodes on hit, and **Rocket Barrage** (R) rains rockets onto the target area.
- **Victorian city:** brick and stucco buildings with slate roofs and gaslit sash windows. A grand quarter surrounds each base (clock towers, copper cupolas, automatons) and industrial slums fill the middle (factories, smokestacks, coal smoke). Also added: iron bridges over the canal, derailed locomotives, steam carriages, gliders and airships.
- **Jungle side streets** are now broken cobbled alleys instead of paved roads.
- **Visible upgrades:** every shop item bolts real hardware onto the mech. Plating adds chest armour, melee adds forearm blades, ballistic a shoulder gun pod, energy a capacitor bank, servo knee gears, mobility jet thrusters, and core a gyro module on the head. Higher tiers swap in bigger versions. Buying plays an assembly animation in which the pieces fly in and snap into place, and the player also gets a popup with a 3D close-up of the part and its stats.
- **Progressive structure damage:** at 75/50/25% health, towers, reactors and the core lose parts, gain scorch marks and glowing breaches, vent steam, catch fire and start to lean.
- **Actives:** Snare Gauntlet and Bear-Trap Claws (melee, attack builds) root an enemy in place. Stun Capacitor and Concussion Core (power builds) stun briefly. Click the item outside the shop. Recommended builds for each platform include the one that fits. IRONCLAD (Crawler frame) is a gunner torso on a steam crawler with moving caterpillar treads, a boiler, a smokestack and a ram plough. DOZER is the melee hybrid on the same treads: a plough blade and a spinning saw, and the links roll as it drives. ZEPHYR (Gyro frame) hovers on two ducted steam rotors under a lacquered gondola. Bots pick from role pools, so teams vary from match to match.
- **Shop rework:** category tabs, an upgrade tree for each hardpoint family, search and an "affordable only" filter, a detail panel, and a hardpoint row where you can sell parts (double- or right-click a card to buy). 17 new items: alternate tier-2/3 branches, tier-3 parts for servo, mobility and core, and consumables (Boiler Tonic on key 2, Overpressure Draught on key 3, Spare Watch-Lantern). Each hardpoint family holds one part.
- **Canal:** jade water with animated ripples and caustics, warm lamp reflections, brick-and-granite quay walls, iron railings, bollards, landing steps and quay gas lamps.
- **Controls & Settings (F1):** a full key reference with drawn keycaps, plus live settings for edge pan, pan speed, camera lock, health bars, HUD numbers and master volume. Settings are saved to `user://ironfall_settings.cfg`.
- **DEADEYE (humanoid automaton sniper):** a brass robot with a smaller lantern head and a long sniper rifle (scope, bolt handle, magazine, folded bipod) held in both hands with the barrel pointing the way he faces, a holstered pepperbox and a voltaic capacitor backpack. **Longshot** (Q) charges behind a laser sight and hits the first enemy in line, harder at range. **Oil Slick** (W) bursts a round pool of engine oil: the first enemy to step in slips and falls, then staggers slowed. From rank 2 the oil also burns for magic damage, and drones take extra, so it helps clear waves later. Tracked platforms only skid and hover platforms float over it. **Phase Anchor** (E) drops a beacon and teleports to the cursor; press E again within 3 seconds to snap back (the button shows a RETURN countdown), and the window expiring puts it on cooldown. **Voltaic Barrier** (R) cuts all damage taken and electrocutes anyone who hits him.
- **HOUND (the counter):** a dark tracker built to run snipers down. **Seeker Hook** (Q) drags the first enemy in line to Hound and stuns it. **Signal Jammer** (W) silences enemies in an area, breaks channels and cancels pending teleport returns. **Mag-Clamps** (E) clears slows and grants slow immunity plus move speed, so oil can't topple him. **Breach Charge** (R) leaps onto an enemy, strips shields and barriers for bonus damage, stuns, and insulates Hound against shocks.
- **SALVE (clinic, support):** a field hospital on legs. **Suture** (Q) heals the ally you aim at, or Salve herself. **Vapour Ward** (W) leaves a cloud that heals allies standing in it. **House Call** (E) is a short hop. **Panacea** (R) mends every ally in an area at once. Infirmary upgrades (Lint and Laudanum through the Panacea Engine) make every heal land harder. A Field Ampoule consumable restores 220 HP on the spot.
- **LODESTONE (bulwark tank):** heavy iron with a spinning chest magnet. **Lodestone** (R) hauls every nearby enemy in and roots them in place for a couple of seconds: they can still shoot, but they cannot move. Ballast, Pile Driver and Trench Slam are the shield, the stun lunge and the slam.
- **BELLOWS (foundry):** a short-range burner. **Firebox** (Q) vents a cone of flame that burns and slows. Slag Plate absorbs damage, Backdraft throws him clear, and **Blowout** (R) bursts the boiler on everyone around him.
- **Look and sound:** mech plating now has brushed grain, edge grime and darker creases, and screen-space indirect light is on. Weapon reports and metal strikes are resynthesised as struck metal (a boom and a ring) instead of the old cartoon hits.
- **The canal:** it now snakes between the bases instead of running straight. It has been shelled dry: a mud and silt bed, cracked where it has dried out, with a murky trickle winding down the middle. The brick embankments are breached in places, with masonry spilled into the bed. Wrecked narrowboats, a sunken boiler, blown lock gates, a tipped carriage and burst steam mains lie in the mud. It still runs under the mid-lane bridge and through both boss pits.
- **Repair and fuel cubes:** glowing glass cubes on brass plinths sit at 12 spots across the map, mirrored for both teams: on the side streets, in the alleys and down in the canal bed. Walk onto a green **repair cube** to heal 30% of your HP, or a blue **fuel cube** to refill 40% of your energy. A cube is only used up if you need it, and it respawns after 60 s (its plinth ring brightens as it comes back). Cubes show on the minimap as filled squares when ready and hollow while respawning. Bots detour to them when they're hurt or low on energy and no enemies are close.
- **Battlefield clutter:** piles of loose bricks, broken masonry and steampunk scrap (gears, burst pipes, girders, riveted plates, barrels, half-buried cog wheels) line the roads, side streets, camps and ruins. It's visual only, so pathing is unchanged.
- **RONIN (sword skirmisher):** every basic swing also cleaves the enemies in a widening arc in front of him, so he slides through a minion line. At level 6 he draws a second sword and each swing gains a follow-up hit. **Blade Slide** (Q) dashes straight through a wave, **Whirlwind** (E) spins him forward hitting everything around him repeatedly, wider and longer as it ranks up, **Cross Cut** (W) lunges and stuns, and **Finisher** (R) executes a wounded target.
- **Target marker & ignore:** the enemy you're attacking gets a pulsing square bracket on screen. Shift + right-click an enemy to ignore it: auto-attack skips it (shown greyed, with "IGNORING" in the status line) until you click that enemy directly, click the ground, or attack-move.
- **Sound:** a dusk music theme (strings, brass pad, music box and a ticking clock) over a city ambience of wind, foundry hum and distant steam. Every weapon has its own report: steam cannons, rocket launches, Tesla arcs, harpoons and minion rifles. Also explosions, clanging melee hits, mech footfalls, crawler and gyro engine loops, ability sounds, recall hum, level-up bells, announcement chimes, coins when you buy, sell or last-hit, ward latch and smash, button clicks, and victory/defeat stingers. Sounds pan with their position on screen and fade with distance from the camera. Master, Music & ambience, and Effects volumes are in F1. `tools/make_audio.py` rebuilds the sound bank; `tools/record_audio.sh` records a match's audio offscreen for testing.
