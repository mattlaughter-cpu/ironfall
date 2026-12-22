extends RefCounted
## All tunable game data. Heroes, abilities, platform upgrades, structures, map layout.
## Everything gameplay reads its numbers from here so balancing never touches logic.

const MAP_HALF := 110.0          # playable square is [-MAP_HALF, MAP_HALF] on x and z
const BASE := 92.0               # base corner distance from centre (blue at (-BASE, +BASE), red at (+BASE, -BASE))
const LANE_EDGE := 92.0          # top/bot lane roads run along x/z = ±LANE_EDGE
const ROAD_WIDTH := 11.0

const TEAM_BLUE := 0
const TEAM_RED := 1
const TEAM_NEUTRAL := 2
## Plating/enamel on mechs: blue keeps a deep cobalt, red wears bare titanium.
const TEAM_ENAMEL := [Color(0.1, 0.22, 0.5), Color(0.6, 0.63, 0.68), Color(0.5, 0.4, 0.2)]
const TEAM_COLORS := [Color(0.25, 0.62, 1.0), Color(1.0, 0.28, 0.22), Color(1.0, 0.72, 0.25)]

const START_GOLD := 500
const PASSIVE_GOLD_PER_SEC := 2.0
const MAX_LEVEL := 18
const RESPAWN_BASE := 6.0
const RESPAWN_PER_LEVEL := 2.2
const WAVE_INTERVAL := 30.0
const FIRST_WAVE := 8.0
const XP_SHARE_RADIUS := 16.0
const RECALL_TIME := 6.0

# xp needed to go from level L to L+1 is XP_CURVE[L-1]
const XP_CURVE := [280, 380, 480, 580, 680, 780, 880, 980, 1080, 1180, 1280, 1380, 1480, 1580, 1680, 1780, 1880]

## Ability ranks: Q/W/E max 5, R max 3 at levels 6/11/16 (League rules).
const BASIC_MAX_RANK := 5
const ULT_MAX_RANK := 3
const ULT_LEVELS := [6, 11, 16]

## Heroes. "model" is the Quaternius mech, "frame" is the platform class that decides which
## upgrades fit. Abilities: kind decides the code path in abilities.gd, the rest are numbers
## per rank (arrays index rank-1).
const HEROES := {
	"vanguard": {
		"name": "VANGUARD", "title": "Siege Frame", "model": "Stan", "frame": "assault",
		"role": "Melee tank · frontline", "melee": true,
		"hp": 680.0, "hp_lvl": 105.0, "ad": 64.0, "ad_lvl": 3.6, "armor": 34.0, "armor_lvl": 4.2,
		"as": 0.66, "as_lvl": 0.018, "range": 3.4, "speed": 9.2, "regen": 3.2,
		"energy": 300.0, "energy_lvl": 40.0, "scale": 0.86,
		"anim_attack": "Punch", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Rocket Fist", "kind": "dash_strike", "cd": [9, 8.5, 8, 7.5, 7], "cost": 40, "dmg": [80, 125, 170, 215, 260], "ad_ratio": 1.0, "range": 12.0, "radius": 3.2, "stun": 0.6,
				"desc": "Thruster-dash forward, punching the first enemy hit and stunning it."},
			"W": {"name": "Bulwark", "kind": "shield", "cd": [16, 15, 14, 13, 12], "cost": 50, "shield": [90, 140, 190, 240, 290], "hp_ratio": 0.08, "duration": 3.5,
				"desc": "Projects a hard-light shield that absorbs damage."},
			"E": {"name": "Seismic Stomp", "kind": "nova", "cd": [11, 10, 9, 8, 7], "cost": 45, "dmg": [60, 100, 140, 180, 220], "ad_ratio": 0.5, "radius": 7.0, "slow": 0.35, "slow_time": 1.8,
				"desc": "Slams the street, damaging and slowing nearby enemies."},
			"R": {"name": "Orbital Drop", "kind": "leap_slam", "cd": [110, 95, 80], "cost": 100, "dmg": [200, 325, 450], "ad_ratio": 1.0, "range": 24.0, "radius": 8.0, "stun": [1.0, 1.25, 1.5],
				"desc": "Launches skyward and crashes down on a target area, stunning everything caught."},
		},
	},
	"razor": {
		"name": "RAZOR", "title": "Hunter Frame", "model": "Leela", "frame": "skirmish",
		"role": "Melee assassin · jungle", "melee": true,
		"hp": 590.0, "hp_lvl": 92.0, "ad": 68.0, "ad_lvl": 4.0, "armor": 28.0, "armor_lvl": 3.6,
		"as": 0.72, "as_lvl": 0.025, "range": 3.2, "speed": 10.2, "regen": 2.6,
		"energy": 260.0, "energy_lvl": 35.0, "scale": 0.98,
		"anim_attack": "SwordSlash", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Blade Dash", "kind": "dash_through", "cd": [8, 7.5, 7, 6.5, 6], "cost": 35, "dmg": [70, 110, 150, 190, 230], "ad_ratio": 0.9, "range": 13.0, "width": 2.6,
				"first_mult": 0.9, "repeat_mult": 0.65, "repeat_window": 25.0,
				"desc": "Dashes in a line, slicing every enemy passed through at 90% damage. Hitting the same enemy again within 25 seconds deals only 65%."},
			"W": {"name": "Overdrive", "kind": "haste", "cd": [14, 13, 12, 11, 10], "cost": 40, "move": [0.35, 0.4, 0.45, 0.5, 0.55], "as_bonus": [0.3, 0.4, 0.5, 0.6, 0.7], "duration": 4.0,
				"desc": "Overclocks servos: bonus move and attack speed."},
			"E": {"name": "Whirl", "kind": "nova", "cd": [9, 8.5, 8, 7.5, 7], "cost": 40, "dmg": [65, 105, 145, 185, 225], "ad_ratio": 0.8, "radius": 5.5, "slow": 0.0, "slow_time": 0.0,
				"desc": "Spins both blades, cutting everything nearby."},
			"R": {"name": "Execute", "kind": "execute", "cd": [90, 75, 60], "cost": 100, "dmg": [175, 275, 375], "ad_ratio": 1.2, "missing_hp_ratio": 0.3, "range": 9.0,
				"desc": "Blinks to an enemy and strikes for more damage the lower its health. Kills reset the cooldown."},
		},
	},
	"odachi": {
		"name": "ODACHI", "title": "Duelist Frame", "model": "odachi", "frame": "blade", "rig": "custom",
		"role": "Melee duelist · top / jungle", "melee": true, "ghosts_minions": true,
		"hp": 620.0, "hp_lvl": 95.0, "ad": 66.0, "ad_lvl": 4.0, "armor": 30.0, "armor_lvl": 3.6,
		"as": 0.70, "as_lvl": 0.025, "range": 3.7, "speed": 9.8, "regen": 2.7,
		"energy": 280.0, "energy_lvl": 36.0, "scale": 0.96,
		"anim_attack": "SwordSlash", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Iai Draw", "kind": "empower", "cd": [8, 7.25, 6.5, 5.75, 5], "cost": 35, "dmg": [35, 60, 85, 110, 135], "ad_ratio": 0.45, "duration": 5.0,
				"desc": "Resets the basic attack. The next strike within 5 seconds cuts for bonus damage."},
			"W": {"name": "Reactive Plate", "kind": "shield", "cd": [15, 14, 13, 12, 11], "cost": 45, "shield": [80, 125, 170, 215, 260], "hp_ratio": 0.06, "duration": 3.0,
				"desc": "Locks the armor plates, gaining a short shield."},
			"E": {"name": "Vent Step", "kind": "dash_through", "cd": [12, 11, 10, 9, 8], "cost": 40, "dmg": [50, 80, 110, 140, 170], "ad_ratio": 0.5, "range": 9.0, "width": 2.4,
				"desc": "A short thruster dash that cuts every enemy passed through."},
			"R": {"name": "Thousand Cuts", "kind": "blade_storm", "cd": [100, 85, 70], "cost": 100, "dmg": [130, 210, 290], "ad_ratio": 0.7, "radius": 12.0,
				"desc": "Dashes to every enemy in range, one after another, cutting each. If one of these cuts is the killing blow on an enemy mech, the cooldown resets."},
		},
	},
	"longbow": {
		"name": "LONGBOW", "title": "Artillery Frame", "model": "Mike", "frame": "artillery",
		"role": "Ranged marksman · bot", "melee": false, "rocket_feet": true,
		"hp": 560.0, "hp_lvl": 90.0, "ad": 60.0, "ad_lvl": 3.4, "armor": 24.0, "armor_lvl": 3.4,
		"as": 0.68, "as_lvl": 0.03, "range": 14.0, "speed": 9.4, "regen": 2.4,
		"energy": 320.0, "energy_lvl": 45.0, "scale": 0.8,
		"anim_attack": "Shoot", "anim_run": "Run_Holding",
		"abilities": {
			"Q": {"name": "Rocket Lance", "kind": "skillshot", "cd": [7, 6.5, 6, 5.5, 5], "cost": 45, "dmg": [80, 130, 180, 230, 280], "ad_ratio": 1.1, "range": 30.0, "width": 1.6, "speed": 48.0, "pierce": false, "explode": 3.2, "rocket": true,
				"desc": "Fires a heavy steam rocket that bursts on the first enemy hit, damaging everything nearby."},
			"W": {"name": "Overclock", "kind": "haste", "cd": [16, 15, 14, 13, 12], "cost": 40, "move": [0.1, 0.12, 0.14, 0.16, 0.18], "as_bonus": [0.4, 0.55, 0.7, 0.85, 1.0], "duration": 5.0,
				"desc": "Vents the autoloader: big bonus attack speed."},
			"E": {"name": "Grapple Retreat", "kind": "blink", "cd": [18, 16, 14, 12, 10], "cost": 50, "range": 10.0,
				"desc": "Fires a grapple and yanks itself a short distance."},
			"R": {"name": "Rocket Barrage", "kind": "barrage", "cd": [100, 85, 70], "cost": 100, "dmg": [70, 105, 175], "ad_ratio": 0.35, "range": 60.0, "radius": 9.0, "shells": 8, "delay": 0.9,
				"desc": "Calls a rolling barrage of rockets down onto a distant area. Hits harder at max rank."},
		},
	},
	"tesla": {
		"name": "TESLA", "title": "Reactor Frame", "model": "George", "frame": "reactor",
		"role": "Ranged caster · mid", "melee": false,
		"hp": 560.0, "hp_lvl": 88.0, "ad": 52.0, "ad_lvl": 3.0, "armor": 22.0, "armor_lvl": 3.2,
		"as": 0.64, "as_lvl": 0.015, "range": 12.0, "speed": 9.2, "regen": 2.4,
		"energy": 380.0, "energy_lvl": 55.0, "scale": 0.78,
		"anim_attack": "Shoot", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Arc Bolt", "kind": "skillshot", "cd": [5, 4.5, 4, 3.5, 3], "cost": 50, "dmg": [85, 130, 175, 220, 265], "ap_ratio": 0.75, "range": 26.0, "width": 2.2, "speed": 45.0, "pierce": false, "explode": 3.5,
				"desc": "Hurls a ball of plasma that detonates on the first enemy hit."},
			"W": {"name": "EMP Field", "kind": "field", "cd": [12, 11, 10, 9, 8], "cost": 70, "dmg": [30, 45, 60, 75, 90], "ap_ratio": 0.2, "range": 22.0, "radius": 6.5, "duration": 3.0, "slow": 0.3,
				"desc": "Drops a crackling field that burns and slows enemies standing in it."},
			"E": {"name": "Phase Blink", "kind": "blink", "cd": [16, 14.5, 13, 11.5, 10], "cost": 60, "range": 12.0,
				"desc": "Short-range teleport to the cursor."},
			"R": {"name": "Chain Storm", "kind": "chain", "cd": [90, 75, 60], "cost": 100, "dmg": [220, 330, 440], "ap_ratio": 0.9, "range": 22.0, "bounces": 5, "bounce_range": 12.0,
				"desc": "Calls lightning that leaps between up to five enemies."},
		},
	},
	# Tracked platform: a gunner torso bolted onto a steam crawler hull (scripts/chassis.gd).
	"ironclad": {
		"name": "IRONCLAD", "title": "Crawler Frame", "model": "Mike", "frame": "crawler", "chassis": "tracks",
		"role": "Ranged bruiser · top", "melee": false,
		"hp": 650.0, "hp_lvl": 102.0, "ad": 58.0, "ad_lvl": 3.4, "armor": 32.0, "armor_lvl": 4.0,
		"as": 0.62, "as_lvl": 0.02, "range": 11.0, "speed": 8.6, "regen": 3.0,
		"energy": 300.0, "energy_lvl": 40.0, "scale": 0.8,
		"anim_attack": "Shoot", "anim_run": "Idle",
		"abilities": {
			"Q": {"name": "Shrapnel Shell", "kind": "skillshot", "cd": [8, 7.5, 7, 6.5, 6], "cost": 45, "dmg": [75, 120, 165, 210, 255], "ad_ratio": 0.9, "range": 24.0, "width": 1.8, "speed": 40.0, "pierce": false, "explode": 4.0, "rocket": true,
				"desc": "Lobs a shrapnel shell that bursts on the first enemy hit, shredding everything around it."},
			"W": {"name": "Boiler Plate", "kind": "shield", "cd": [15, 14, 13, 12, 11], "cost": 50, "shield": [80, 130, 180, 230, 280], "hp_ratio": 0.1, "duration": 4.0,
				"desc": "Slams armour shutters down over the hull, absorbing damage."},
			"E": {"name": "Steam Ram", "kind": "dash_strike", "cd": [12, 11, 10, 9, 8], "cost": 50, "dmg": [70, 110, 150, 190, 230], "ad_ratio": 0.8, "range": 11.0, "radius": 3.4, "stun": 0.75,
				"desc": "Opens the boiler valves and rams forward, stunning the first enemy hit."},
			"R": {"name": "Siege Mortar", "kind": "barrage", "cd": [110, 95, 80], "cost": 100, "dmg": [90, 135, 180], "ad_ratio": 0.4, "range": 50.0, "radius": 8.0, "shells": 6, "delay": 1.1,
				"desc": "Anchors the treads and shells a distant area with heavy mortar rounds."},
		},
	},
	# Hover platform: a caster torso slung under a pair of ducted steam rotors.
	"zephyr": {
		"name": "ZEPHYR", "title": "Gyro Frame", "model": "George", "frame": "aero", "chassis": "gyro",
		"role": "Ranged harrier · mid / support", "melee": false,
		"hp": 540.0, "hp_lvl": 86.0, "ad": 55.0, "ad_lvl": 3.2, "armor": 21.0, "armor_lvl": 3.2,
		"as": 0.66, "as_lvl": 0.022, "range": 12.5, "speed": 10.0, "regen": 2.3,
		"energy": 340.0, "energy_lvl": 48.0, "scale": 0.78,
		"anim_attack": "Shoot", "anim_run": "Idle",
		"abilities": {
			"Q": {"name": "Harpoon Volley", "kind": "skillshot", "cd": [6, 5.5, 5, 4.5, 4], "cost": 45, "dmg": [70, 110, 150, 190, 230], "ad_ratio": 0.6, "ap_ratio": 0.4, "range": 28.0, "width": 1.4, "speed": 55.0, "pierce": true,
				"desc": "Fires a harpoon that punches through every enemy in a line."},
			"W": {"name": "Tailwind", "kind": "haste", "cd": [14, 13, 12, 11, 10], "cost": 40, "move": [0.3, 0.35, 0.4, 0.45, 0.5], "as_bonus": [0.2, 0.25, 0.3, 0.35, 0.4], "duration": 3.5,
				"desc": "Opens the rotors to full throttle: bonus move and attack speed."},
			"E": {"name": "Updraft", "kind": "blink", "cd": [15, 13.5, 12, 10.5, 9], "cost": 55, "range": 13.0,
				"desc": "Rides a column of steam to the cursor."},
			"R": {"name": "Storm Front", "kind": "field", "cd": [100, 85, 70], "cost": 100, "dmg": [60, 90, 120], "ap_ratio": 0.3, "range": 26.0, "radius": 10.0, "duration": 4.0, "slow": 0.4,
				"desc": "Whips up a squall over an area that batters and slows enemies inside it."},
		},
	},
	# Humanoid automaton marksman (RobotExpressive rig, scripts/robot_rig.gd): glowing lantern head,
	# long rifle, holstered pepperbox and a voltaic capacitor pack.
	"deadeye": {
		"name": "DEADEYE", "title": "Automaton Marksman", "model": "RobotExpressive", "rig": "robot", "frame": "marksman",
		"role": "Ranged sniper · bot / mid", "melee": false,
		"hp": 520.0, "hp_lvl": 84.0, "ad": 63.0, "ad_lvl": 4.4, "armor": 19.0, "armor_lvl": 3.0,
		"as": 0.58, "as_lvl": 0.022, "windup": 0.14, "range": 15.0, "speed": 9.6, "regen": 2.2,
		"energy": 300.0, "energy_lvl": 42.0, "scale": 0.8,
		"anim_attack": "Idle", "anim_run": "Running",
		"abilities": {
			"Q": {"name": "Longshot", "kind": "snipe", "cd": [10, 9.5, 9, 8.5, 8], "cost": 60, "dmg": [110, 170, 230, 290, 350], "ad_ratio": 1.6, "range": 44.0, "width": 1.3, "charge": 0.7, "dist_bonus": [0.1, 0.2, 0.3, 0.4, 0.5],
				"desc": "Shoulders the rifle, charges for a moment behind a laser sight, then fires a round that hits the first enemy in line. Bonus damage at long range grows with rank, +10% at rank 1 up to +50% at rank 5."},
			"W": {"name": "Oil Slick", "kind": "oil", "cd": [14, 13, 12, 11, 10], "cost": 50, "range": 20.0, "radius": [4.5, 4.8, 5.1, 5.4, 5.7], "duration": 6.0, "stun": [0.7, 0.8, 0.9, 1.0, 1.1], "slow": 0.3, "dmg": [0, 60, 110, 170, 240], "ap_ratio": 0.35,
				"desc": "Lobs a canister that bursts into a round slick of engine oil. The first enemy to step in slips and falls, then staggers slowed. From rank 2 the oil also burns for magic damage, and drones take extra."},
			"E": {"name": "Phase Anchor", "kind": "anchor_blink", "cd": [18, 16.5, 15, 13.5, 12], "cost": 55, "range": 13.0, "window": 3.0,
				"desc": "Drops an anchor beacon and teleports to the cursor. Press again within 3 seconds to snap back to the beacon."},
			"R": {"name": "Voltaic Barrier", "kind": "voltaic", "cd": [90, 80, 70], "cost": 100, "duration": [3.5, 4.0, 4.5], "reduce": [0.4, 0.5, 0.6], "zap": [60, 95, 130], "ad_ratio": 0.3,
				"desc": "Charges a crackling barrier: reduces all damage taken, and every attacker that hits Deadeye is electrocuted."},
		},
	},
	# The counter: a tracker built to run snipers down. Hook drags them out of range, the jammer
	# silences teleports and barriers, mag-clamps grip through oil and slows, the breach charge
	# strips shields and barriers and insulates Hound against shocks.
	"hound": {
		"name": "HOUND", "title": "Tracker Frame", "model": "Leela", "frame": "tracker",
		"role": "Melee hunter · jungle / top", "melee": true,
		"hp": 640.0, "hp_lvl": 100.0, "ad": 66.0, "ad_lvl": 3.8, "armor": 30.0, "armor_lvl": 3.8,
		"as": 0.7, "as_lvl": 0.024, "range": 3.3, "speed": 10.4, "regen": 3.0,
		"energy": 280.0, "energy_lvl": 38.0, "scale": 0.94,
		"anim_attack": "Punch", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Seeker Hook", "kind": "hook", "cd": [12, 11, 10, 9, 8], "cost": 55, "dmg": [70, 110, 150, 190, 230], "ad_ratio": 0.7, "range": 22.0, "width": 1.6, "speed": 62.0, "stun": 0.35,
				"desc": "Fires a chain hook that drags the first enemy hit to Hound and briefly stuns it."},
			"W": {"name": "Signal Jammer", "kind": "jammer", "cd": [16, 15, 14, 13, 12], "cost": 60, "dmg": [40, 65, 90, 115, 140], "ad_ratio": 0.4, "range": 14.0, "radius": 6.0, "silence": [1.2, 1.4, 1.6, 1.8, 2.0],
				"desc": "Bursts a jamming field: enemies inside are silenced (no abilities), channels are broken and pending teleport returns are cancelled."},
			"E": {"name": "Mag-Clamps", "kind": "clamps", "cd": [14, 13, 12, 11, 10], "cost": 40, "duration": 3.0, "move": [0.25, 0.3, 0.35, 0.4, 0.45],
				"desc": "Magnetic clamps grip the street: removes slows and grants bonus move speed and immunity to slows and slipping."},
			"R": {"name": "Breach Charge", "kind": "breach", "cd": [90, 75, 60], "cost": 100, "dmg": [200, 300, 400], "ad_ratio": 1.0, "range": 12.0, "stun": 0.6, "strip_bonus": 0.5, "insulate": 4.0,
				"desc": "Leaps onto an enemy and detonates a breaching charge: strips shields and barriers (bonus damage from what was stripped), stuns, and insulates Hound against shocks."},
		},
	},
	# Sword skirmisher: every swing cleaves the minions in front of him, a second sword unlocks as
	# he levels, and his spin attack carries him through a whole wave.
	"ronin": {
		"name": "RONIN", "title": "Blade Frame", "model": "Leela", "frame": "skirmish",
		"role": "Melee skirmisher · top / jungle", "melee": true, "cleave": true, "dual_level": 6,
		"hp": 605.0, "hp_lvl": 94.0, "ad": 64.0, "ad_lvl": 3.8, "armor": 27.0, "armor_lvl": 3.5,
		"as": 0.74, "as_lvl": 0.026, "range": 3.3, "speed": 10.0, "regen": 2.7,
		"energy": 270.0, "energy_lvl": 36.0, "scale": 0.96,
		"anim_attack": "SwordSlash", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Blade Slide", "kind": "dash_through", "cd": [9, 8.5, 8, 7.5, 7], "cost": 40, "dmg": [70, 115, 160, 205, 250], "ad_ratio": 0.9, "range": 16.0, "width": 3.4,
				"desc": "Slides straight through a minion line on a cushion of steam, cutting everyone he passes."},
			"W": {"name": "Cross Cut", "kind": "dash_strike", "cd": [11, 10, 9, 8, 7], "cost": 45, "dmg": [60, 100, 140, 180, 220], "ad_ratio": 0.8, "range": 8.0, "radius": 3.0, "stun": 0.5,
				"desc": "Lunges onto the first enemy in front of him and stuns it with a crossed cut."},
			"E": {"name": "Whirlwind", "kind": "whirlwind", "cd": [12, 11, 10, 9, 8], "cost": 50, "dmg": [40, 65, 90, 115, 140], "ad_ratio": 0.45, "range": 9.0, "radius": [3.4, 3.8, 4.2, 4.6, 5.0], "ticks": [3, 3, 4, 4, 5],
				"desc": "Spins both swords and advances, hitting everything around him again and again. Wider and longer as it ranks up."},
			"R": {"name": "Finisher", "kind": "execute", "cd": [85, 70, 55], "cost": 100, "dmg": [160, 260, 360], "ad_ratio": 1.1, "missing_hp_ratio": 0.35, "range": 10.0,
				"desc": "Blinks to an enemy and cuts it down for more damage the lower its health. A kill refreshes the cooldown."},
		},
	},
	# Field hospital on legs: mends allies, drops a healing vapour and a big restorative burst.
	"salve": {
		"name": "SALVE", "title": "Clinic Frame", "model": "George", "frame": "clinic",
		"role": "Ranged healer · support", "melee": false,
		"hp": 520.0, "hp_lvl": 84.0, "ad": 46.0, "ad_lvl": 2.4, "armor": 20.0, "armor_lvl": 3.0,
		"as": 0.62, "as_lvl": 0.016, "range": 11.0, "speed": 9.5, "regen": 2.8,
		"energy": 360.0, "energy_lvl": 50.0, "scale": 0.82,
		"anim_attack": "Shoot", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Suture", "kind": "mend", "cd": [8, 7.5, 7, 6.5, 6], "cost": 50, "heal": [100, 150, 200, 250, 300], "ap_ratio": 0.55, "range": 16.0,
				"desc": "A beam of warm vapour that knits an ally back together. Heals Salve herself if no ally is aimed."},
			"W": {"name": "Vapour Ward", "kind": "mend_field", "cd": [14, 13, 12, 11, 10], "cost": 70, "heal": [28, 40, 52, 64, 76], "ap_ratio": 0.12, "range": 20.0, "radius": [5.5, 6.0, 6.5, 7.0, 7.5], "duration": 4.0,
				"desc": "Sets a cloud of medicinal steam. Allies standing in it are healed the whole time it lasts."},
			"E": {"name": "House Call", "kind": "blink", "cd": [16, 14.5, 13, 11.5, 10], "cost": 40, "range": 12.0,
				"desc": "A short hop to a patient, or out of trouble."},
			"R": {"name": "Panacea", "kind": "panacea", "cd": [100, 85, 70], "cost": 100, "heal": [220, 340, 460], "ap_ratio": 0.5, "range": 22.0, "radius": 11.0,
				"desc": "Floods an area with restorative vapour, mending every ally caught in it at once."},
		},
	},
	# Hovering support on rocket boots: tonic darts and a forcefield wall only enemies hit.
	"aegis": {
		"name": "AEGIS", "title": "Sentinel Frame", "model": "George", "frame": "sentinel", "hover": true,
		"role": "Hovering warden · support", "melee": false,
		"hp": 560.0, "hp_lvl": 88.0, "ad": 48.0, "ad_lvl": 2.6, "armor": 24.0, "armor_lvl": 3.3,
		"as": 0.64, "as_lvl": 0.018, "range": 10.5, "speed": 9.7, "regen": 2.8,
		"energy": 360.0, "energy_lvl": 48.0, "scale": 0.82,
		"anim_attack": "Shoot", "anim_run": "Idle",
		"abilities": {
			"Q": {"name": "Field Tonic", "kind": "aid", "cd": [7, 6.5, 6, 5.5, 5], "cost": 45, "heal": [55, 80, 105, 130, 155], "ap_ratio": 0.3, "range": 14.0,
				"move": [0.2, 0.24, 0.28, 0.32, 0.36], "move_time": 2.5, "slow": [0.3, 0.35, 0.4, 0.45, 0.5], "slow_time": 2.0,
				"desc": "On an ally (or yourself): a small heal and a burst of speed. On an enemy: slows them."},
			"W": {"name": "Downwash", "kind": "nova", "cd": [12, 11, 10, 9, 8], "cost": 50, "dmg": [45, 70, 95, 120, 145], "ap_ratio": 0.35, "radius": 6.5, "slow": 0.35, "slow_time": 1.5,
				"desc": "Flares the rocket boots, damaging and slowing enemies close by."},
			"E": {"name": "Deflector", "kind": "ally_shield", "cd": [14, 13, 12, 11, 10], "cost": 55, "shield": [80, 125, 170, 215, 260], "ap_ratio": 0.4, "range": 14.0, "duration": 3.0,
				"desc": "Projects a short shield onto an ally, or yourself."},
			"R": {"name": "Hard Light Wall", "kind": "wall", "cd": [80, 70, 60], "cost": 100, "range": 18.0, "length": [13.0, 15.0, 17.0], "duration": [4.0, 5.0, 6.0],
				"desc": "Raises a forcefield wall across your aim. Enemies cannot walk, dash or blink through it. Allies pass freely, and shots cross it."},
		},
	},
	# Walking magnet: enormous armour, and an ult that hauls everyone nearby in and pins them down.
	"lodestone": {
		"name": "LODESTONE", "title": "Bulwark Frame", "model": "Stan", "frame": "bulwark",
		"role": "Melee tank · top / support", "melee": true,
		"hp": 780.0, "hp_lvl": 115.0, "ad": 60.0, "ad_lvl": 3.2, "armor": 42.0, "armor_lvl": 4.6,
		"as": 0.6, "as_lvl": 0.015, "range": 3.2, "speed": 8.3, "regen": 3.6,
		"energy": 280.0, "energy_lvl": 36.0, "scale": 1.02,
		"anim_attack": "Punch", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Ballast", "kind": "shield", "cd": [14, 13, 12, 11, 10], "cost": 50, "shield": [120, 180, 240, 300, 360], "hp_ratio": 0.1, "duration": 4.0,
				"desc": "Locks the plating shut. A heavy shield that soaks a great deal of damage."},
			"W": {"name": "Pile Driver", "kind": "dash_strike", "cd": [12, 11, 10, 9, 8], "cost": 50, "dmg": [70, 110, 150, 190, 230], "ad_ratio": 0.7, "range": 9.0, "radius": 3.4, "stun": 0.8,
				"desc": "Lunges and hammers the first enemy hit, stunning it."},
			"E": {"name": "Trench Slam", "kind": "nova", "cd": [11, 10, 9, 8, 7], "cost": 45, "dmg": [60, 95, 130, 165, 200], "ad_ratio": 0.4, "radius": 7.0, "slow": 0.4, "slow_time": 1.6,
				"desc": "Brings both fists down. Damages and slows everyone nearby."},
			"R": {"name": "Lodestone", "kind": "gravity", "cd": [110, 95, 80], "cost": 100, "dmg": [120, 200, 280], "ap_ratio": 0.2, "radius": [9.0, 10.5, 12.0], "root": [2.0, 2.25, 2.5],
				"desc": "Spins the chest magnet up to full. Hauls every nearby enemy in and roots them in place for a couple of seconds."},
		},
	},
	# Close-range firebox: a cone of flame, slag plating, and a boiler explosion.
	"bellows": {
		"name": "BELLOWS", "title": "Foundry Frame", "model": "Mike", "frame": "foundry",
		"role": "Short-range burner · mid / top", "melee": false,
		"hp": 640.0, "hp_lvl": 100.0, "ad": 58.0, "ad_lvl": 3.3, "armor": 30.0, "armor_lvl": 3.8,
		"as": 0.64, "as_lvl": 0.018, "range": 7.5, "speed": 8.8, "regen": 3.0,
		"energy": 300.0, "energy_lvl": 40.0, "scale": 0.9,
		"anim_attack": "Shoot", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Flamethrower", "kind": "cone", "cd": [8, 7.5, 7, 6.5, 6], "cost": 45, "dmg": [110, 170, 230, 290, 350], "ad_ratio": 1.0, "range": 11.0, "angle": 40.0, "duration": 1.2, "ticks": 8, "slow": 0.3, "slow_time": 0.6,
				"desc": "Sprays a jet of fire for 1.2 seconds. Everything in the narrow cone is burned over time and slowed. Longer reach than a blast, but you have to keep them in front of you."},
			"W": {"name": "Slag Plate", "kind": "shield", "cd": [14, 13, 12, 11, 10], "cost": 50, "shield": [90, 140, 190, 240, 290], "hp_ratio": 0.08, "duration": 3.5,
				"desc": "A skin of cooling slag. Absorbs damage."},
			"E": {"name": "Backdraft", "kind": "blink", "cd": [15, 13.5, 12, 10.5, 9], "cost": 40, "range": 10.0,
				"desc": "A burst of exhaust that throws Bellows a short distance."},
			"R": {"name": "Blowout", "kind": "nova", "cd": [100, 85, 70], "cost": 100, "dmg": [180, 280, 380], "ad_ratio": 0.8, "radius": 8.5, "slow": 0.45, "slow_time": 2.0,
				"desc": "The boiler goes. A blast centred on Bellows that scorches and slows everything around him."},
		},
	},
	# Cryo caster: a freezing ray that slows, a cold snap, rime plating, and a drifting iceberg that
	# flash-freezes everyone it lands on.
	"icebox": {
		"name": "ICEBOX", "title": "Cryo Frame", "model": "George", "frame": "cryo",
		"role": "Ranged controller · mid / support", "melee": false,
		"hp": 580.0, "hp_lvl": 92.0, "ad": 50.0, "ad_lvl": 3.0, "armor": 24.0, "armor_lvl": 3.4,
		"as": 0.62, "as_lvl": 0.015, "range": 12.0, "speed": 9.0, "regen": 2.6,
		"energy": 400.0, "energy_lvl": 55.0, "scale": 0.82,
		"anim_attack": "Shoot", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Frost Ray", "kind": "icebeam", "cd": [8, 7.5, 7, 6.5, 6], "cost": 55, "dmg": [70, 110, 150, 190, 230], "ad_ratio": 0.6, "ap_ratio": 0.35, "range": 18.0, "width": 2.2, "duration": 1.0, "ticks": 6, "slow": [0.35, 0.4, 0.45, 0.5, 0.55], "slow_time": 1.6,
				"desc": "Fires a freezing ray down a line for a second. Everything caught in it takes damage and is heavily slowed."},
			"W": {"name": "Rime Plate", "kind": "shield", "cd": [14, 13, 12, 11, 10], "cost": 50, "shield": [90, 140, 190, 240, 290], "hp_ratio": 0.08, "duration": 3.5,
				"desc": "A skin of frost-hardened plating. Absorbs damage."},
			"E": {"name": "Cold Snap", "kind": "nova", "cd": [14, 13, 12, 11, 10], "cost": 50, "dmg": [50, 85, 120, 155, 190], "ad_ratio": 0.4, "radius": 7.0, "slow": 0.6, "slow_time": 1.5,
				"desc": "Vents the cooling system in a ring. Damages and badly slows everything around Icebox."},
			"R": {"name": "Glacier Drift", "kind": "iceberg", "cd": [110, 95, 80], "cost": 120, "dmg": [150, 230, 310], "ad_ratio": 0.7, "ap_ratio": 0.4, "range": 32.0, "radius": 9.5, "speed": 9.0, "freeze": [2.0, 2.4, 2.8],
				"desc": "Launches a huge slow-moving chunk of ice. When it reaches the target point, or touches an enemy hero, it shatters and flash-freezes everyone in a large circle for a couple of seconds, with moderate damage."},
		},
	},
	# Melee hybrid on the same caterpillar chassis as Ironclad: the treads drive it, a plough blade
	# does the fighting. Hybrid hardpoints take plating, fists and a gun.
	"dozer": {
		"name": "DOZER", "title": "Dozer Frame", "model": "Stan", "frame": "dozer", "chassis": "tracks",
		"role": "Melee hybrid · top", "melee": true, "cleave": true,
		"hp": 720.0, "hp_lvl": 112.0, "ad": 64.0, "ad_lvl": 3.6, "armor": 36.0, "armor_lvl": 4.4,
		"as": 0.62, "as_lvl": 0.016, "range": 3.4, "speed": 8.2, "regen": 3.4,
		"energy": 280.0, "energy_lvl": 36.0, "scale": 0.86,
		"anim_attack": "Punch", "anim_run": "Idle",
		"abilities": {
			"Q": {"name": "Plough", "kind": "dash_strike", "cd": [11, 10, 9, 8, 7], "cost": 45, "dmg": [80, 130, 180, 230, 280], "ad_ratio": 1.0, "range": 13.0, "radius": 3.8, "stun": 0.85,
				"desc": "Drops the blade and drives forward, stunning the first enemy it hits."},
			"W": {"name": "Shutter", "kind": "shield", "cd": [14, 13, 12, 11, 10], "cost": 50, "shield": [100, 155, 210, 265, 320], "hp_ratio": 0.1, "duration": 4.0,
				"desc": "Slams the hull shutters. Absorbs a chunk of damage."},
			"E": {"name": "Grinder", "kind": "whirlwind", "cd": [12, 11, 10, 9, 8], "cost": 55, "dmg": [35, 55, 75, 95, 115], "ad_ratio": 0.45, "range": 7.0, "radius": [3.6, 3.9, 4.2, 4.5, 4.8], "ticks": [3, 3, 4, 4, 5],
				"desc": "Spins the blade and grinds forward. Each enemy in reach is cut several times."},
			"R": {"name": "Overrun", "kind": "dash_through", "cd": [100, 85, 70], "cost": 100, "dmg": [160, 260, 360], "ad_ratio": 0.9, "range": 18.0, "width": 4.2,
				"desc": "Opens the throttle and drives straight through. Everyone in the path is run down, and Dozer does not stop for the first one."},
		},
	},
	# Gatling gunner: a spinning six-barrel cannon on the arm, a backpack ammo drum and a rack of
	# cluster bombs. Sprays a lane, carpets an area in bomblets, and calls in a gatling gunship.
	"rattler": {
		"name": "RATTLER", "title": "Gatling Frame", "model": "Stan", "frame": "gunner",
		"role": "Ranged gunner · bot / top", "melee": false,
		"hp": 610.0, "hp_lvl": 96.0, "ad": 50.0, "ad_lvl": 3.1, "armor": 27.0, "armor_lvl": 3.6,
		"as": 0.82, "as_lvl": 0.03, "range": 11.0, "speed": 9.0, "regen": 2.8,
		"energy": 320.0, "energy_lvl": 44.0, "scale": 0.86, "windup": 0.18,
		"anim_attack": "Punch", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Gatling Sweep", "kind": "gatling", "cd": [10, 9.5, 9, 8.5, 8], "cost": 50, "dmg": [8, 11, 14, 17, 20], "ad_ratio": 0.11, "bullets": [14, 15, 16, 17, 18], "range": 20.0, "width": 1.1, "spinup": 0.35, "duration": 1.3, "spread": 0.11,
				"desc": "Spins the six barrels up, then hoses a stream of rounds down a line for over a second. Each round hits the first enemy in its path. Rattler slows down while firing."},
			"W": {"name": "Cluster Bomb", "kind": "cluster", "cd": [12, 11, 10, 9, 8], "cost": 60, "dmg": [22, 30, 38, 46, 54], "ad_ratio": 0.16, "bomblets": [7, 8, 9, 10, 11], "range": 22.0, "radius": 5.0, "blast": 2.2, "slow": 0.25, "slow_time": 1.0,
				"desc": "Lobs a canister that bursts over the target and scatters a ring of blinking mini bombs. Each one bounces and explodes; enemies caught by several take several hits. The blasts also launch enemies into the air (once per cast)."},
			"E": {"name": "Hot Barrels", "kind": "haste", "cd": [15, 14, 13, 12, 11], "cost": 40, "move": [0.12, 0.14, 0.16, 0.18, 0.2], "as_bonus": [0.4, 0.5, 0.6, 0.7, 0.8], "duration": 4.0,
				"desc": "Dumps coolant and runs the barrels hot: much faster attacks and a burst of speed."},
			"R": {"name": "Gatling Gunship", "kind": "airstrike", "cd": [110, 95, 80], "cost": 100, "dmg": [20, 28, 36], "ad_ratio": 0.06, "range": 34.0, "guns": 3, "rate": 0.07, "radius": 6.5, "blast": 1.7,
				"desc": "Calls in a zeppelin that roars down a long line from behind Rattler with three gatling guns slung under the gondola. All three hose rounds into a wide splash area beneath and ahead of the ship, chewing up everything in the zone."},
		},
	},
	# Combat engineer: builds steam turrets and a heavy cannon emplacement, patches up allies.
	"tinker": {
		"name": "TINKER", "title": "Engineer Frame", "model": "Mike", "frame": "engineer",
		"role": "Ranged engineer · support / mid", "melee": false,
		"hp": 570.0, "hp_lvl": 90.0, "ad": 52.0, "ad_lvl": 3.0, "armor": 25.0, "armor_lvl": 3.5,
		"as": 0.66, "as_lvl": 0.02, "range": 11.5, "speed": 9.1, "regen": 2.6,
		"energy": 380.0, "energy_lvl": 52.0, "scale": 0.8,
		"anim_attack": "Shoot", "anim_run": "Run_Holding",
		"abilities": {
			"Q": {"name": "Rivet Gun", "kind": "skillshot", "cd": [7, 6.5, 6, 5.5, 5], "cost": 45, "dmg": [65, 105, 145, 185, 225], "ad_ratio": 0.5, "ap_ratio": 0.4, "range": 22.0, "width": 1.5, "speed": 62.0, "pierce": true, "explode": 0.0,
				"desc": "Fires a white-hot rivet that punches through every enemy in a line."},
			"W": {"name": "Steam Turret", "kind": "turret", "cd": [14, 13, 12, 11, 10], "cost": 70, "dmg": [32, 46, 60, 76, 94], "ap_ratio": 0.3, "range": 10.0, "duration": [9, 10, 11, 12, 13], "rate": 0.55, "reach": 12.0, "count": [2, 2, 2, 2, 3], "max": 6, "hp": [220, 280, 340, 400, 470],
				"desc": "Bolts down two steam turrets (three at max rank) that rattle away at the nearest enemy. Enemies can shoot them down."},
			"E": {"name": "Patch Up", "kind": "mend", "cd": [10, 9.5, 9, 8.5, 8], "cost": 50, "heal": [80, 120, 160, 200, 240], "ap_ratio": 0.45, "range": 14.0,
				"desc": "Throws a repair kit at an ally (or himself) that welds plating back on."},
			"R": {"name": "Big Bertha", "kind": "turret", "big": true, "cd": [100, 85, 70], "cost": 100, "dmg": [120, 180, 250], "ap_ratio": 0.5, "range": 12.0, "duration": [10, 11, 12], "rate": 1.5, "reach": 20.0, "splash": 3.5, "count": 1, "max": 1, "hp": [800, 1100, 1400],
				"desc": "Drops a heavy siege cannon emplacement that lobs explosive shells at enemies in a wide radius until it runs out of steam. Enemies can destroy it."},
		},
	},
	# Forgeman: a hulking melee smith with a sledgehammer. Swings arcs through crowds, anvils up, and
	# warps across the map to any friendly ward with a crash.
	"sledge": {
		"name": "SLEDGE", "title": "Forge Frame", "model": "Stan", "frame": "forge",
		"role": "Melee bruiser · top / jungle", "melee": true, "cleave": true, "hammer": true, "slim": 0.76,
		"hp": 710.0, "hp_lvl": 110.0, "ad": 66.0, "ad_lvl": 3.8, "armor": 33.0, "armor_lvl": 4.1,
		"as": 0.62, "as_lvl": 0.016, "range": 4.4, "speed": 8.4, "regen": 3.3,
		"energy": 290.0, "energy_lvl": 38.0, "scale": 1.02,
		"anim_attack": "Punch", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Haymaker", "kind": "dash_strike", "cd": [9, 8.5, 8, 7.5, 7], "cost": 45, "dmg": [75, 120, 165, 210, 260], "ad_ratio": 0.9, "range": 10.0, "radius": 3.6, "stun": 0.7,
				"desc": "Winds up and swings the hammer in a lunge, smashing the first enemy hit and stunning it."},
			"W": {"name": "Anvil Plate", "kind": "shield", "cd": [14, 13, 12, 11, 10], "cost": 50, "shield": [100, 150, 200, 250, 300], "hp_ratio": 0.09, "duration": 4.0,
				"desc": "Drops an anvil-iron plate over the hull. Absorbs a chunk of damage."},
			"E": {"name": "Ground Pound", "kind": "nova", "cd": [11, 10, 9, 8, 7], "cost": 45, "dmg": [55, 90, 125, 160, 200], "ad_ratio": 0.5, "radius": 6.5, "snare": [0.9, 0.6, 0.3], "snare_step": 1.0,
				"desc": "Slams the hammer into the street, throwing up debris. Shockwave damages and snares everything around him: 90% slow, easing to 60% then 30% over three seconds."},
			"R": {"name": "Warp Slam", "kind": "ward_warp", "cd": [95, 80, 65], "cost": 100, "dmg": [160, 260, 360], "ad_ratio": 1.0, "range": 160.0, "pick": 14.0, "radius": [6.0, 6.5, 7.0], "stun": [0.9, 1.1, 1.3],
				"desc": "Aim near one of your wards anywhere on the map. Sledge vanishes and crashes down on it, stunning everything around."},
		},
	},
	# Clockwork mage: winds time back, throws a whirling balance wheel and stops the clock.
	"chrono": {
		"name": "CHRONO", "title": "Clockwork Frame", "model": "Leela", "frame": "clockwork",
		"role": "Ranged mage · mid", "melee": false,
		"hp": 545.0, "hp_lvl": 86.0, "ad": 48.0, "ad_lvl": 2.8, "armor": 22.0, "armor_lvl": 3.2,
		"as": 0.64, "as_lvl": 0.015, "range": 12.0, "speed": 9.3, "regen": 2.4,
		"energy": 420.0, "energy_lvl": 58.0, "scale": 0.9,
		"anim_attack": "Shoot", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Balance Wheel", "kind": "pendulum", "cd": [7, 6.5, 6, 5.5, 5], "cost": 50, "dmg": [55, 85, 115, 145, 175], "ap_ratio": 0.5, "range": 18.0, "width": 2.6, "speed": 30.0,
				"desc": "Hurls a whirling brass balance wheel that flies out and swings back. It cuts every enemy it passes, on the way out and again on the way back."},
			"W": {"name": "Rewind", "kind": "rewind", "cd": [20, 18.5, 17, 15.5, 14], "cost": 60, "restore": [0.4, 0.5, 0.6, 0.7, 0.8], "window": 3.0,
				"desc": "Winds the mainspring back: Chrono snaps to where he was three seconds ago, sheds slows, and gets back part of the health he lost since."},
			"E": {"name": "Slow Time", "kind": "field", "cd": [13, 12, 11, 10, 9], "cost": 65, "dmg": [25, 40, 55, 70, 85], "ap_ratio": 0.2, "range": 20.0, "radius": 6.0, "duration": 3.0, "slow": 0.4,
				"desc": "Drags time to a crawl in an area. Enemies inside are heavily slowed and take damage."},
			"R": {"name": "Stop the Clock", "kind": "timestop", "cd": [110, 95, 80], "cost": 110, "dmg": [150, 225, 300], "ap_ratio": 0.65, "range": 24.0, "radius": [6.5, 7.25, 8.0], "delay": 0.7, "stun": [1.5, 1.75, 2.0],
				"desc": "A giant clock face winds up on the ground, then time stops: every enemy inside is frozen. When the clock starts again, all the damage lands at once."},
		},
	},

	# Lightning caster: chain arcs and a stunning EMP pulse.
	"coil": {
		"name": "COIL", "title": "Leyden Frame", "model": "George", "frame": "coil",
		"role": "Magic caster · mid", "melee": false,
		"hp": 540.0, "hp_lvl": 86.0, "ad": 50.0, "ad_lvl": 2.8, "armor": 21.0, "armor_lvl": 3.0,
		"as": 0.62, "as_lvl": 0.012, "range": 11.0, "speed": 9.2, "regen": 2.3,
		"energy": 400.0, "energy_lvl": 60.0, "scale": 0.78,
		"anim_attack": "Shoot", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Arc Leap", "kind": "chain", "cd": [9, 8, 7, 6, 5], "cost": 55, "dmg": [60, 90, 120, 150, 180], "ap_ratio": 0.55, "range": 15.0, "bounces": 3, "bounce_range": 9.0,
				"desc": "Lightning strikes the target and leaps to two more enemies."},
			"W": {"name": "EMP Pulse", "kind": "nova", "cd": [15, 14, 13, 12, 11], "cost": 70, "dmg": [70, 110, 150, 190, 230], "ap_ratio": 0.45, "radius": 6.5, "stun": [0.8, 0.9, 1.0, 1.1, 1.2], "emp": true,
				"desc": "A burst of dead current. Stuns every mech it catches."},
			"E": {"name": "Arc Step", "kind": "blink", "cd": [16, 14.5, 13, 11.5, 10], "cost": 55, "range": 12.0,
				"desc": "Rides an arc to the cursor."},
			"R": {"name": "Storm Cage", "kind": "chain", "cd": [100, 85, 70], "cost": 100, "dmg": [180, 290, 400], "ap_ratio": 0.8, "range": 22.0, "bounces": 6, "bounce_range": 13.0,
				"desc": "A cage of lightning that leaps between up to six enemies."},
		},
	},
	# Gravity artillery: braces into the ground and hits far harder while it cannot move.
	"mantlet": {
		"name": "MANTLET", "title": "Siege Orrery", "model": "Stan", "frame": "mantlet",
		"role": "Magic artillery · mid", "melee": false,
		"hp": 640.0, "hp_lvl": 100.0, "ad": 52.0, "ad_lvl": 3.0, "armor": 28.0, "armor_lvl": 3.8,
		"as": 0.60, "as_lvl": 0.012, "range": 13.0, "speed": 7.6, "regen": 2.8,
		"energy": 360.0, "energy_lvl": 50.0, "scale": 0.9,
		"anim_attack": "Shoot", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Grav Bolt", "kind": "skillshot", "cd": [7, 6.5, 6, 5.5, 5], "cost": 50, "dmg": [90, 135, 180, 225, 270], "ap_ratio": 0.7, "range": 26.0, "width": 2.0, "speed": 40.0, "pierce": false, "explode": 3.2,
				"desc": "A compressed ball of gravity that crushes the first enemy hit and everything beside it."},
			"W": {"name": "Turret Lock", "kind": "turret_lock", "cd": [20, 18, 16, 15, 14], "cost": 40, "duration": 6.0, "amp": [1.5, 1.6, 1.7, 1.8, 2.0],
				"desc": "Braces into the street and reloads Grav Bolt. Rooted in place, but everything it fires hits far harder. Press again to release."},
			"E": {"name": "Gravity Well", "kind": "field", "cd": [13, 12, 11, 10, 9], "cost": 65, "dmg": [30, 45, 60, 75, 90], "ap_ratio": 0.25, "range": 20.0, "radius": 6.5, "duration": 3.5, "slow": 0.55,
				"desc": "A well of heavy air. Enemies inside are dragged slow and crushed."},
			"R": {"name": "Singularity", "kind": "gravity", "cd": [105, 90, 75], "cost": 110, "dmg": [260, 400, 540], "ap_ratio": 1.0, "radius": [9.0, 10.0, 11.0], "root": [1.2, 1.4, 1.6],
				"desc": "Hauls every enemy into point-blank range and crushes them. Devastating while Turret Lock is engaged."},
		},
	},
	# Curse caster: zones of bad air that grind enemies down.
	"hex": {
		"name": "HEX", "title": "Censer Frame", "model": "Leela", "frame": "hex",
		"role": "Magic caster · mid", "melee": false,
		"hp": 560.0, "hp_lvl": 88.0, "ad": 50.0, "ad_lvl": 2.9, "armor": 22.0, "armor_lvl": 3.2,
		"as": 0.64, "as_lvl": 0.014, "range": 12.0, "speed": 9.0, "regen": 2.4,
		"energy": 390.0, "energy_lvl": 55.0, "scale": 0.8,
		"anim_attack": "Shoot", "anim_run": "Run",
		"abilities": {
			"Q": {"name": "Hex Bolt", "kind": "skillshot", "cd": [6, 5.5, 5, 4.5, 4], "cost": 50, "dmg": [85, 130, 175, 220, 265], "ap_ratio": 0.75, "range": 26.0, "width": 1.8, "speed": 46.0, "pierce": false, "explode": 2.8,
				"desc": "A bolt of cursed vapour that bursts on the first enemy."},
			"W": {"name": "Warding Sign", "kind": "shield", "cd": [14, 13, 12, 11, 10], "cost": 55, "shield": [110, 160, 210, 260, 320], "duration": 3.5, "shock": true, "shock_stun": 0.9,
				"desc": "Wraps Hex in an electrical field that absorbs damage. Anyone who strikes him while it holds is stunned."},
			"E": {"name": "Slip", "kind": "blink", "cd": [15, 13.5, 12, 11, 10], "cost": 50, "range": 12.0,
				"desc": "Steps out of its own smoke to the cursor."},
			"R": {"name": "Cursed Acre", "kind": "field", "cd": [95, 80, 65], "cost": 100, "dmg": [45, 70, 95], "ap_ratio": 0.3, "range": 22.0, "radius": [7.0, 8.0, 9.0], "duration": 5.0, "slow": 0.45,
				"desc": "Poisons a wide stretch of street. Enemies caught in it are slowed and ground down for five seconds."},
		},
	},

	# Flyer: rocket boots that stay lit, a hop that clears shots, and a grapple swing.
	"lark": {
		"name": "LARK", "title": "Rocket Frame", "model": "George", "frame": "lark",
		"role": "Ranged skirmisher · mid", "melee": false, "flyer": true, "chassis": "rockets",
		"hp": 520.0, "hp_lvl": 84.0, "ad": 58.0, "ad_lvl": 3.3, "armor": 20.0, "armor_lvl": 3.0,
		"as": 0.7, "as_lvl": 0.024, "range": 11.0, "speed": 10.2, "regen": 2.2,
		"energy": 320.0, "energy_lvl": 42.0, "scale": 0.76,
		"anim_attack": "Shoot", "anim_run": "Idle",
		"abilities": {
			"Q": {"name": "Rocket Salvo", "kind": "skillshot", "cd": [6, 5.5, 5, 4.5, 4], "cost": 45, "dmg": [75, 115, 155, 195, 240], "ad_ratio": 0.85, "range": 24.0, "width": 1.5, "speed": 52.0, "pierce": false, "explode": 2.4, "rocket": true,
				"desc": "A rocket from the boot racks. Bursts on the first enemy hit."},
			"W": {"name": "Boost", "kind": "launch", "cd": [9, 8.5, 8, 7.5, 7], "cost": 35, "duration": 0.7, "height": 6.2,
				"desc": "Boosts straight up off his rockets for a moment. Projectiles and charges pass underneath, then he drops back to the hover."},
			"E": {"name": "Grapple", "kind": "grapple", "cd": [13, 12, 11, 10, 9], "cost": 40, "range": 16.0,
				"desc": "Hooks the street or a wall and swings to it. His way off the ground and across a gap."},
			"R": {"name": "Strafe Run", "kind": "dash_through", "cd": [95, 80, 65], "cost": 100, "dmg": [150, 240, 330], "ad_ratio": 0.8, "range": 18.0, "width": 3.6, "hop": 4.5,
				"desc": "Rockets overhead along a line, raking everyone below. Airborne, so shots pass under him."},
		},
	},
}

const HERO_ORDER := ["vanguard", "razor", "longbow", "tesla", "ironclad", "dozer", "zephyr", "deadeye", "hound", "ronin", "salve", "lodestone", "bellows", "icebox", "rattler", "tinker", "chrono", "sledge", "coil", "mantlet", "hex", "lark", "odachi", "aegis"]

## Platform frames decide which upgrade lines can be mounted. Hybrid frames take two families.
const FRAMES := {
	"assault":   {"name": "Assault platform",   "families": ["plating", "melee", "servo", "core", "aux"]},
	"sentinel":  {"name": "Sentinel platform",  "families": ["mend", "energy", "plating", "mobility", "aux"]},
	"blade":     {"name": "Duelist platform",   "families": ["melee", "servo", "mobility", "plating", "aux"]},
	"skirmish":  {"name": "Skirmish platform",  "families": ["melee", "servo", "mobility", "core", "aux"]},
	"artillery": {"name": "Artillery platform", "families": ["ballistic", "servo", "mobility", "core", "aux"]},
	"reactor":   {"name": "Reactor platform",   "families": ["energy", "mobility", "plating", "core", "aux"]},
	"crawler":   {"name": "Crawler platform",   "families": ["plating", "ballistic", "servo", "core", "aux"]},
	"dozer":     {"name": "Dozer platform",     "families": ["plating", "melee", "ballistic", "core", "aux"]},
	"aero":      {"name": "Gyro platform",      "families": ["energy", "ballistic", "mobility", "core", "aux"]},
	"marksman":  {"name": "Marksman automaton", "families": ["ballistic", "energy", "mobility", "core", "aux"]},
	"tracker":   {"name": "Tracker platform",   "families": ["melee", "plating", "servo", "mobility", "aux"]},
	"clinic":    {"name": "Clinic platform",    "families": ["mend", "energy", "core", "mobility", "aux"]},
	"bulwark":   {"name": "Bulwark platform",   "families": ["plating", "melee", "servo", "core", "aux"]},
	"cryo":      {"name": "Cryo platform",      "families": ["energy", "plating", "mobility", "core", "aux"]},
	"foundry":   {"name": "Foundry platform",   "families": ["melee", "energy", "plating", "core", "aux"]},
	"gunner":    {"name": "Gunner platform",    "families": ["ballistic", "servo", "plating", "core", "aux"]},
	"engineer":  {"name": "Engineer platform",  "families": ["energy", "ballistic", "plating", "core", "aux"]},
	"forge":     {"name": "Forge platform",     "families": ["plating", "melee", "servo", "core", "aux"]},
	"coil":     {"name": "Leyden platform",   "families": ["energy", "mobility", "core", "servo", "aux"]},
	"mantlet":  {"name": "Orrery platform",   "families": ["energy", "plating", "core", "ballistic", "aux"]},
	"hex":      {"name": "Censer platform",   "families": ["energy", "mobility", "core", "mend", "aux"]},
	"lark":     {"name": "Rocket platform",   "families": ["ballistic", "mobility", "energy", "core", "aux"]},
	"clockwork": {"name": "Clockwork platform", "families": ["energy", "mobility", "servo", "core", "aux"]},
}

## Platform upgrades (items). "from" is the lower tier it upgrades from: owning it discounts the price.
## stats: hp, ad, ap, armor, as (bonus %), speed (flat), cdr (fraction), regen, energy, lifesteal
const ITEMS := {
	"repair":      {"name": "Field Repair Kit", "family": "consumable", "cost": 50, "tier": 0, "stats": {}, "desc": "Restores 150 HP over 10s. Consumed on use (key 1)."},
	"tonic":       {"name": "Boiler Tonic",     "family": "consumable", "cost": 60, "tier": 0, "stats": {}, "desc": "Instantly restores 150 energy and 60 HP. Consumed on use (key 2)."},
	"draught":     {"name": "Overpressure Draught", "family": "consumable", "cost": 140, "tier": 0, "stats": {}, "desc": "For 90s: +20 ATK and +35 POWER. Consumed on use (key 3)."},
	"flask_might":   {"name": "Flask of Might",   "family": "consumable", "cost": 650, "tier": 0, "stats": {}, "min_time": 720.0, "desc": "For 4 minutes: +32 ATK and +12% attack speed. Lost if you die. On sale after 12:00. Consumed on use (click it)."},
	"flask_arcana":  {"name": "Flask of Arcana",  "family": "consumable", "cost": 650, "tier": 0, "stats": {}, "min_time": 720.0, "desc": "For 4 minutes: +60 POWER and +10% cooldown reduction. Lost if you die. On sale after 12:00. Consumed on use (click it)."},
	"flask_bulwark": {"name": "Flask of Bulwark", "family": "consumable", "cost": 650, "tier": 0, "stats": {}, "min_time": 720.0, "desc": "For 4 minutes: +35 armor and +300 max health. Lost if you die. On sale after 12:00. Consumed on use (click it)."},
	"flask_swift":   {"name": "Flask of Swiftness", "family": "consumable", "cost": 550, "tier": 0, "stats": {}, "min_time": 720.0, "desc": "For 4 minutes: +1.5 move speed and +7 health regen. Lost if you die. On sale after 12:00. Consumed on use (click it)."},
	"lantern":     {"name": "Spare Watch-Lantern", "family": "consumable", "cost": 75, "tier": 0, "stats": {}, "desc": "Adds a ward charge immediately (up to 3). Takes no slot."},
	"plate1":      {"name": "Ferro Plating",     "family": "plating",   "cost": 400, "tier": 1, "stats": {"hp": 180, "armor": 10}, "desc": "Bolted-on armour."},
	"plate2":      {"name": "Reactive Bulwark",  "family": "plating",   "cost": 1250, "tier": 2, "from": "plate1", "stats": {"hp": 450, "armor": 35}, "desc": "Explosive-reactive panels."},
	"plate3":      {"name": "Juggernaut Hull",   "family": "plating",   "cost": 2900, "tier": 3, "from": "plate2", "stats": {"hp": 900, "armor": 60, "regen": 6}, "desc": "Capital-grade hull with self-repair."},
	"melee1":      {"name": "Hydraulic Fists",   "family": "melee",     "cost": 450, "tier": 1, "stats": {"ad": 18}, "desc": "Bigger pistons, bigger hits."},
	"melee2":      {"name": "Mono-Edge Blades",  "family": "melee",     "cost": 1300, "tier": 2, "from": "melee1", "stats": {"ad": 45, "lifesteal": 0.08}, "desc": "Molecular edge. Heals on hit."},
	"melee3":      {"name": "Breaker Claws",     "family": "melee",     "cost": 3100, "tier": 3, "from": "melee2", "stats": {"ad": 80, "lifesteal": 0.15, "hp": 250}, "desc": "Rip plating straight off."},
	"ball1":       {"name": "Autocannon",        "family": "ballistic", "cost": 450, "tier": 1, "stats": {"ad": 15, "as": 0.1}, "desc": "Belt-fed 30mm."},
	"ball2":       {"name": "Gauss Rifle",       "family": "ballistic", "cost": 1400, "tier": 2, "from": "ball1", "stats": {"ad": 40, "as": 0.2}, "desc": "Magnetic accelerator."},
	"ball3":       {"name": "Siege Railgun",     "family": "ballistic", "cost": 3200, "tier": 3, "from": "ball2", "stats": {"ad": 75, "as": 0.3, "lifesteal": 0.1}, "desc": "Punches through a building."},
	"energy1":     {"name": "Capacitor Bank",    "family": "energy",    "cost": 435, "tier": 1, "stats": {"ap": 25, "energy": 150}, "desc": "Stores a heavier charge."},
	"energy2":     {"name": "Plasma Lattice",    "family": "energy",    "cost": 1300, "tier": 2, "from": "energy1", "stats": {"ap": 65, "energy": 300, "cdr": 0.1}, "desc": "Faster recharge cycles."},
	"energy3":     {"name": "Fusion Overcore",   "family": "energy",    "cost": 3000, "tier": 3, "from": "energy2", "stats": {"ap": 120, "energy": 400, "cdr": 0.2}, "desc": "Star in a bottle."},
	"servo1":      {"name": "Servo Actuators",   "family": "servo",     "cost": 300, "tier": 1, "stats": {"as": 0.15}, "desc": "Snappier joints."},
	"servo2":      {"name": "Targeting Uplink",  "family": "servo",     "cost": 1100, "tier": 2, "from": "servo1", "stats": {"as": 0.35, "ad": 15}, "desc": "Fire-control computer."},
	"mob1":        {"name": "Jump Jets",         "family": "mobility",  "cost": 300, "tier": 1, "stats": {"speed": 1.2}, "desc": "Bonus movement speed."},
	"mob2":        {"name": "Afterburners",      "family": "mobility",  "cost": 1000, "tier": 2, "from": "mob1", "stats": {"speed": 2.2, "cdr": 0.1}, "desc": "Faster everywhere."},
	"core1":       {"name": "Coolant Loop",      "family": "core",      "cost": 450, "tier": 1, "stats": {"regen": 3, "cdr": 0.08}, "desc": "Runs cooler, cycles faster."},
	"core2":       {"name": "Command Module",    "family": "core",      "cost": 1500, "tier": 2, "from": "core1", "stats": {"hp": 200, "ad": 15, "ap": 30, "cdr": 0.15}, "desc": "Hybrid module: fits every platform."},
	# Alternate branches: each family can go a second way from tier 1, plus tier-3 caps everywhere.
	"plate2b":     {"name": "Riveted Ram Plate", "family": "plating",  "cost": 1200, "tier": 2, "from": "plate1", "stats": {"hp": 300, "armor": 20, "ad": 20}, "desc": "Armour with a cutting edge: tank and hit back."},
	"plate3b":     {"name": "Dreadnought Ram",   "family": "plating",  "cost": 2800, "tier": 3, "from": "plate2b", "stats": {"hp": 550, "armor": 40, "ad": 45, "lifesteal": 0.06}, "desc": "Battleship prow plating. Heals on hit."},
	"melee2b":     {"name": "Chain Saw-Arm",     "family": "melee",    "cost": 1250, "tier": 2, "from": "melee1", "stats": {"ad": 35, "as": 0.2}, "desc": "Fast, ragged cuts."},
	"melee3b":     {"name": "Steam Hammer",      "family": "melee",    "cost": 3000, "tier": 3, "from": "melee2b", "stats": {"ad": 70, "as": 0.25, "hp": 200}, "desc": "A foundry hammer on a piston."},
	"melee2d":     {"name": "Snare Gauntlet",    "family": "melee",    "cost": 1150, "tier": 2, "from": "melee1", "stats": {"ad": 28, "hp": 120}, "active": "snare", "active_dur": 1.25, "active_cd": 16.0, "active_range": 4.5, "desc": "Active (click it): snare your target, or the nearest enemy in reach, for 1.25s. They cannot move. 16s cooldown."},
	"melee3d":     {"name": "Bear-Trap Claws",   "family": "melee",    "cost": 2750, "tier": 3, "from": "melee2d", "stats": {"ad": 55, "hp": 250, "lifesteal": 0.08}, "active": "snare", "active_dur": 1.6, "active_cd": 12.0, "active_range": 5.0, "desc": "Active (click it): a heavier snare, 1.6s, on a 12s cooldown."},
	"melee2e":     {"name": "Tar-Coated Knuckles", "family": "melee",   "cost": 1200, "tier": 2, "from": "melee1", "stats": {"ad": 30, "hp": 100, "hit_slow": 0.2}, "desc": "Sticky pitch on the fists. Every hit slows the target 20% for 1.5s."},
	"melee3e":     {"name": "Pitch-Pot Mauler",    "family": "melee",   "cost": 2800, "tier": 3, "from": "melee2e", "stats": {"ad": 60, "hp": 220, "lifesteal": 0.06, "hit_slow": 0.35}, "desc": "Smears boiling pitch on everything it hits. Every hit slows the target 35% for 1.5s."},
	"ball2b":      {"name": "Gatling Battery",   "family": "ballistic", "cost": 1350, "tier": 2, "from": "ball1", "stats": {"ad": 25, "as": 0.35}, "desc": "Six barrels, hand-cranked by clockwork."},
	"ball3b":      {"name": "Volley Organ",      "family": "ballistic", "cost": 3100, "tier": 3, "from": "ball2b", "stats": {"ad": 50, "as": 0.55}, "desc": "A pipe organ that fires shells."},
	"energy2b":    {"name": "Tesla Accumulator", "family": "energy",   "cost": 1250, "tier": 2, "from": "energy1", "stats": {"ap": 50, "energy": 200, "regen": 3}, "desc": "Leyden jars wired in series."},
	"energy3b":    {"name": "Aether Dynamo",     "family": "energy",   "cost": 2900, "tier": 3, "from": "energy2b", "stats": {"ap": 95, "energy": 350, "hp": 300, "cdr": 0.1}, "desc": "Spins power out of thin air."},
	"energy2c":    {"name": "Stun Capacitor",    "family": "energy",   "cost": 1250, "tier": 2, "from": "energy1", "stats": {"ap": 50, "cdr": 0.05}, "active": "stun", "active_dur": 0.55, "active_cd": 18.0, "active_range": 12.0, "desc": "Active (click it): a brief stun on your target, or the nearest enemy in range. 0.55s, 18s cooldown."},
	"energy3c":    {"name": "Concussion Core",   "family": "energy",   "cost": 2900, "tier": 3, "from": "energy2c", "stats": {"ap": 95, "cdr": 0.1, "hp": 150}, "active": "stun", "active_dur": 0.85, "active_cd": 14.0, "active_range": 14.0, "desc": "Active (click it): stun an enemy for 0.85s. 14s cooldown."},
	"servo2b":     {"name": "Gyro Stabiliser",   "family": "servo",    "cost": 1000, "tier": 2, "from": "servo1", "stats": {"as": 0.25, "armor": 20}, "desc": "Steady footing under fire."},
	"servo3":      {"name": "Clockwork Overdrive", "family": "servo",  "cost": 2600, "tier": 3, "from": "servo2", "stats": {"as": 0.6, "ad": 30, "speed": 0.6}, "desc": "Every joint wound to bursting."},
	"mob2b":       {"name": "Steam Skates",      "family": "mobility", "cost": 950, "tier": 2, "from": "mob1", "stats": {"speed": 1.8, "as": 0.15}, "desc": "Skids on jets of steam."},
	"mob3":        {"name": "Aether Turbines",   "family": "mobility", "cost": 2400, "tier": 3, "from": "mob2", "stats": {"speed": 3.2, "cdr": 0.15, "hp": 150}, "desc": "Practically flying."},
	"core2b":      {"name": "Boiler Heart",      "family": "core",     "cost": 1300, "tier": 2, "from": "core1", "stats": {"hp": 350, "regen": 8, "cdr": 0.1}, "desc": "A bigger furnace: tougher and self-repairing."},
	"core3":       {"name": "Difference Engine", "family": "core",     "cost": 3200, "tier": 3, "from": "core2", "stats": {"hp": 350, "ad": 30, "ap": 60, "cdr": 0.25}, "desc": "Babbage's masterpiece, battle-hardened."},
	"ampoule":     {"name": "Field Ampoule",    "family": "consumable", "cost": 60, "tier": 0, "stats": {}, "desc": "Instantly restores 220 HP. Consumed on use (click it)."},
	"mend1":       {"name": "Lint and Laudanum", "family": "mend",    "cost": 400, "tier": 1, "stats": {"ap": 20, "regen": 4, "heal": 0.1}, "desc": "Dressings and a measure of laudanum. Mends a little harder."},
	"mend2":       {"name": "Infirmary Pump",   "family": "mend",     "cost": 1200, "tier": 2, "from": "mend1", "stats": {"ap": 45, "regen": 8, "heal": 0.2, "hp": 200}, "desc": "A hand pump that keeps the vapour coming."},
	"mend3":       {"name": "Panacea Engine",   "family": "mend",     "cost": 2800, "tier": 3, "from": "mend2", "stats": {"ap": 85, "regen": 14, "heal": 0.35, "cdr": 0.1}, "desc": "Hospital-grade. Every treatment lands harder."},
	"plate2c":     {"name": "Lamellar Coat",    "family": "plating",  "cost": 1150, "tier": 2, "from": "plate1", "stats": {"hp": 250, "armor": 45, "regen": 4}, "desc": "Overlapping scales. Less bulk, more steel."},
	"plate3c":     {"name": "Citadel Scales",   "family": "plating",  "cost": 2750, "tier": 3, "from": "plate2c", "stats": {"hp": 500, "armor": 80, "regen": 8}, "desc": "A walking keep."},
	# Auxiliary hardpoint: fits every platform. One specialist per ability type. Each needs a built
	# tier II+ damage or plating part first (see Hero.can_buy).
	"aux_blood":   {"name": "Sanguine Pistons",   "family": "aux", "cost": 2300, "tier": 3, "needs_built": true, "stats": {"ad": 35, "hp": 150, "phys_vamp": 0.12}, "desc": "For physical damage builds. 12% of all physical damage you deal, attacks and abilities, comes back as health. Needs a tier II+ damage or plating part first."},
	"aux_siphon":  {"name": "Aether Siphon",      "family": "aux", "cost": 2300, "tier": 3, "needs_built": true, "stats": {"ap": 55, "energy": 150, "spell_vamp": 0.12}, "desc": "For caster builds. 12% of the damage your abilities deal comes back as health. Needs a tier II+ damage or plating part first."},
	"aux_thorn":   {"name": "Thornback Carapace", "family": "aux", "cost": 2400, "tier": 3, "needs_built": true, "stats": {"hp": 300, "armor": 35, "thorns": 0.2}, "desc": "For plating builds. Reflects 20% of the damage you take back at whoever dealt it. Needs a tier II+ damage or plating part first."},
}
const ITEM_ORDER := ["repair", "tonic", "draught", "lantern", "ampoule",
	"plate1", "plate2", "plate3", "plate2b", "plate3b", "plate2c", "plate3c",
	"mend1", "mend2", "mend3",
	"melee1", "melee2", "melee3", "melee2b", "melee3b", "melee2d", "melee3d", "melee2e", "melee3e",
	"ball1", "ball2", "ball3", "ball2b", "ball3b",
	"energy1", "energy2", "energy3", "energy2b", "energy3b", "energy2c", "energy3c",
	"servo1", "servo2", "servo3", "servo2b",
	"mob1", "mob2", "mob3", "mob2b",
	"core1", "core2", "core3", "core2b", "aux_blood", "aux_siphon", "aux_thorn"]
## Consumables usable from the item bar, and their hotkeys.
const CONSUMABLE_KEYS := {"repair": "1", "tonic": "2", "draught": "3", "flask_might": "", "flask_arcana": "", "flask_bulwark": "", "flask_swift": ""}

## Late-game flasks: a 4 minute buff that is lost the moment you die. Sold from FLASK_UNLOCK seconds.
const FLASK_TIME := 240.0
const FLASK_UNLOCK := 720.0
const FLASKS := {
	"flask_might":   {"name": "Flask of Might",   "stats": {"ad": 32.0, "as": 0.12}, "col": Color(1.0, 0.45, 0.3), "glyph": "⚔", "info": "+32 attack, +12% attack speed"},
	"flask_arcana":  {"name": "Flask of Arcana",  "stats": {"ap": 60.0, "cdr": 0.1}, "col": Color(0.75, 0.5, 1.0), "glyph": "✦", "info": "+60 power, +10% cooldown reduction"},
	"flask_bulwark": {"name": "Flask of Bulwark", "stats": {"armor": 35.0, "hp": 300.0}, "col": Color(0.65, 0.78, 1.0), "glyph": "⛨", "info": "+35 armor, +300 max health"},
	"flask_swift":   {"name": "Flask of Swiftness", "stats": {"speed": 1.5, "regen": 7.0}, "col": Color(0.5, 1.0, 0.65), "glyph": "➤", "info": "+1.5 move speed, +7 health regen"},
}
## Shop categories (tabs) and suggested builds per hero.
const FAMILY_NAMES := {"consumable": "Supplies", "plating": "Plating", "melee": "Melee", "ballistic": "Ballistic", "energy": "Energy", "servo": "Servos", "mobility": "Mobility", "core": "Core", "mend": "Infirmary", "aux": "Auxiliary"}
const RECOMMENDED := {
	"vanguard": ["plate1", "melee1", "plate2", "melee2d", "core2b", "melee3d"],
	"razor": ["melee1", "servo1", "melee2d", "mob2", "melee3d"],
	"longbow": ["ball1", "servo1", "ball2", "mob2", "ball3"],
	"aegis": ["mend1", "energy1", "mend2", "mob2", "mend3"],
	"odachi": ["melee1", "servo1", "melee2d", "plate2", "melee3d"],
	"tesla": ["energy1", "energy2c", "mob2", "core2", "energy3c"],
	"icebox": ["energy1", "plate1", "energy2c", "mob2", "core2", "energy3c"],
	"rattler": ["ball1", "servo1", "ball2b", "plate2", "servo2", "ball3b"],
	"tinker": ["energy1", "plate1", "energy2c", "ball1", "core2", "energy3c"],
	"chrono": ["energy1", "mob1", "energy2c", "mob2", "core2", "energy3c"],
	"sledge": ["plate1", "melee1", "plate2c", "melee2d", "core2b", "melee3d"],
	"coil": ["energy1", "mob1", "energy2c", "mob2", "core2", "energy3c"],
	"mantlet": ["energy1", "plate1", "energy2c", "plate2", "core2", "energy3c"],
	"hex": ["energy1", "mob1", "energy2c", "mob2", "core2", "energy3c"],
	"lark": ["ball1", "mob1", "ball2", "mob2", "core2", "ball3"],
	"ironclad": ["plate1", "ball1", "plate2b", "ball2b", "core2b"],
	"dozer": ["plate1", "melee1", "plate2c", "melee2d", "core2b", "melee3d"],
	"zephyr": ["energy1", "mob1", "energy2c", "mob2", "energy3c"],
	"deadeye": ["ball1", "mob1", "ball2", "core2", "ball3"],
	"hound": ["melee1", "servo1", "melee2e", "mob2", "melee3e"],
	"ronin": ["melee1", "servo1", "melee2d", "mob2", "melee3d"],
	"salve": ["mend1", "energy1", "mend2", "energy2c", "mend3"],
	"lodestone": ["plate1", "melee1", "plate2c", "melee2d", "plate3c"],
	"bellows": ["energy1", "melee1", "energy2c", "plate2", "energy3c"],
}
const MAX_ITEMS := 6

## Minions
const MINIONS := {
	"melee":  {"hp": 480.0, "ad": 14.0, "armor": 0.0, "as": 1.25, "range": 2.4, "speed": 6.5, "gold": 21, "xp": 60, "hp_min": 4.0},
	"ranged": {"hp": 300.0, "ad": 24.0, "armor": 0.0, "as": 0.67, "range": 10.0, "speed": 6.5, "gold": 14, "xp": 30, "hp_min": 2.5},
	"siege":  {"hp": 900.0, "ad": 42.0, "armor": 20.0, "as": 0.5, "range": 13.0, "speed": 6.0, "gold": 60, "xp": 92, "hp_min": 9.0},
	"super":  {"hp": 1600.0, "ad": 68.2, "armor": 40.0, "as": 0.8, "range": 11.0, "speed": 6.5, "gold": 60, "xp": 97, "hp_min": 12.0, "splash": 3.4},
}

## Structures. Damage ramps on consecutive hero hits like League towers.
const STRUCTURES := {
	"outer":   {"hp": 3500.0, "ad": 150.0, "armor": 60.0, "range": 18.0, "gold": 250, "team_gold": 50},
	"inner":   {"hp": 3300.0, "ad": 170.0, "armor": 60.0, "range": 18.0, "gold": 225, "team_gold": 50},
	"base":    {"hp": 3300.0, "ad": 170.0, "armor": 60.0, "range": 18.0, "gold": 200, "team_gold": 50},
	"inhib":   {"hp": 3000.0, "ad": 0.0, "armor": 20.0, "range": 0.0, "gold": 50, "team_gold": 50},
	"nexus_t": {"hp": 2700.0, "ad": 150.0, "armor": 60.0, "range": 18.0, "gold": 50, "team_gold": 50},
	"nexus":   {"hp": 5500.0, "ad": 0.0, "armor": 0.0, "range": 0.0, "gold": 0, "team_gold": 0},
}
const INHIB_RESPAWN := 240.0
## Jungle catch-up: camp XP drops 15% per level the killer is above the lobby average (min 40%),
## and camp gold drops 8% per level above (min 60%), so a fed jungler can't snowball off camps.
const CAMP_XP_PENALTY := 0.15
const CAMP_XP_FLOOR := 0.4
const CAMP_GOLD_PENALTY := 0.08
const CAMP_GOLD_FLOOR := 0.6

## Jungle camps (neutral). Positions are filled by map.gd (mirrored).
const CAMPS := {
	"scrap":   {"name": "Scrap Drones",   "hp": 420.0,  "ad": 16.0, "armor": 5.0, "gold": 22, "xp": 34, "respawn": 135.0, "count": 3, "size": 0.9},
	"sentry":  {"name": "Rogue Sentry",   "hp": 1000.0, "ad": 28.0, "armor": 12.0, "gold": 60, "xp": 85, "respawn": 135.0, "count": 1, "size": 1.5},
	"buff":    {"name": "Power Cell",     "hp": 1500.0, "ad": 38.0, "armor": 18.0, "gold": 80, "xp": 130, "respawn": 300.0, "count": 1, "size": 1.8, "buff": true},
	"boss":    {"name": "Colossus",       "hp": 6500.0, "ad": 140.0, "armor": 40.0, "gold": 300, "xp": 600, "respawn": 360.0, "count": 1, "size": 3.0, "boss": true},
}

## Bot behaviour lanes: each team: top, jungle, mid, bot carry, bot support.
const BOT_ROLES := ["top", "jungle", "mid", "bot", "bot"]
