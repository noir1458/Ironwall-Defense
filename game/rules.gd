extends RefCounted

const LANES := [278, 360, 442]
const SPAWN := 155.0
const CAVE := 1168.0
const HOLD := 1085.0
const EXIT := 145.0
const GAP := 44.0
const CONTACT := 42.0
const SLOT_Y := [310, 418]
const HEROES := ["archer", "lancer", "swordmaster", "necromancer", "mage", "ninja"]
const UNLOCK_AT := {"archer":0, "swordmaster":0, "lancer":3, "mage":6, "ninja":9, "necromancer":12}
const KO_NAMES := {
	"archer":"궁수", "lancer":"창기병", "swordmaster":"검객", "necromancer":"강령술사", "mage":"마법사", "ninja":"닌자",
	"wood":"나무 화살", "cross":"석궁", "gun":"화승총", "cannon":"대포",
	"monster":"괴물", "runner":"돌진병", "brute":"중장갑병", "boss":"보스"
}
const FLANK_RANGE := 200.0
const WEAPONS := ["wood", "cross", "gun", "cannon"]
const SPAWN_COST := 500
const ATTACK_COST := 700
const RECALL_MS := 8000.0
const START_GOLD := 100
const BASE_BOUNTY := 10
const HP_PER_TIER := {"monster":2, "runner":1, "brute":4, "boss":9}
# Keep runners at 9 HP when the third set arrives, then ease the boss escort.
const RUNNER_HP_BONUS := {10:3, 11:3, 12:2}
# Minimum delays in ms, from the top lane to the bottom lane.
const ENEMY_INTERVALS := {
	6: [1025, 1250, 900],
	9: [900, 1800, 575],
	10: [900, 900, 925],
	11: [1300, 1000, 900],
	12: [950, 900, 1900],
}
const CASTLE_HP := 12
const BREACH_DAMAGE := {"monster":1, "runner":1, "brute":2, "boss":5}
const HALF := (CAVE - SPAWN) / 2.0

# Times in simulation milliseconds, distances in world pixels.
const UNITS := {
	"soldier": {hp=5, damage=1, speed=62, reach=46, cooldown=700, attack="jump"},
	"monster": {hp=5, damage=1, speed=54, reach=46, cooldown=820, attack="jump"},
	"runner": {hp=3, damage=1, speed=86, reach=44, cooldown=600, attack="jump"},
	"brute": {hp=12, damage=2, speed=34, reach=48, cooldown=1250, attack="jump"},
	"undead": {hp=5, damage=1, speed=53, reach=51, cooldown=925, attack="jump"},
	"boss": {hp=15, damage=1, speed=54, reach=46, cooldown=820, attack="slam"},
	"archer": {hp=20, damage=3, speed=48, reach=HALF/2, cooldown=2000, attack="shoot", special=11000},
	"lancer": {hp=30, damage=3, speed=72, reach=68, cooldown=1600, attack="thrust"},
	"swordmaster": {hp=30, damage=9, speed=64, reach=60, cooldown=2400, attack="combo", special=9050},
	"necromancer": {hp=25, damage=2, speed=63, reach=69, cooldown=1850, attack="claw"},
	"mage": {hp=20, damage=2, speed=46, reach=HALF/2, cooldown=2000, attack="shoot", special=5150},
	"ninja": {hp=20, damage=2, speed=68, reach=350.0, cooldown=2400, attack="throw"}
}
const WALL := {
	"wood": {title="WOOD ARROW", cost=100, damage=1, reach=HALF, cooldown=1000, color="e4c07a"},
	"cross": {title="CROSSBOW", cost=200, damage=1, reach=HALF, cooldown=480, color="d5e4ea"},
	"gun": {title="MATCHLOCK", cost=300, damage=3, reach=HALF, cooldown=1250, color="ffb45f"},
	"cannon": {title="CANNON", cost=500, damage=2, reach=HALF*1.5, cooldown=1300, color="f29b49"}
}
const MISSILES := {
	"wood": {speed=760, minimum=100, maximum=600},
	"cross": {speed=900, minimum=100, maximum=600},
	"gun": {speed=1200, minimum=100, maximum=600},
	"cannon": {speed=620, minimum=280, maximum=1600},
	"archer": {speed=920, minimum=90, maximum=500},
	"mage": {speed=760, minimum=100, maximum=560},
	"ninja": {speed=900, minimum=90, maximum=600}
}

static func seconds_label(ms: int) -> String:
	return String.num(ms/1000.0,3).trim_suffix(".0")+"s"

static func wave_sets(wave: int) -> int:
	return 1 + floori((wave - 1) / 5.0)

static func bounty(wave: int) -> int:
	# A bigger wave shouldn't also pay for an extra upgrade every round.
	return maxi(1, floori(float(BASE_BOUNTY) / wave_sets(wave)))

static func enemy_tier(wave: int) -> int:
	return floori((wave - 1) / 3.0)

static func speed_bonus_percent(wave: int) -> int:
	return mini(15, 5 * enemy_tier(wave))

static func enemy_stats(kind: String, wave: int) -> Dictionary:
	var stats: Dictionary = UNITS[kind].duplicate()
	var tier := enemy_tier(wave)
	stats.hp += tier * HP_PER_TIER[kind]
	if kind == "runner":
		stats.hp += RUNNER_HP_BONUS.get(wave, 0)
	stats.speed *= 1.0 + speed_bonus_percent(wave) / 100.0
	if kind == "boss" and tier > 0:
		stats.damage = 2
	return stats

# Each row is an ordered queue. The scout view and the spawner share this plan.
static func wave_plan(wave: int) -> Array:
	var rows := standard_wave_plan(wave)
	if wave == 6:
		# Trade the sixth top runner for the first middle monster. This
		# breaks the rush and gives the center an early low-HP target.
		rows[0][5] = "monster"
		rows[1][0] = "runner"
	if wave == 9:
		# The bottom lane gets its first defender last. Break up the two
		# rushes with a slower unit at the end of each set.
		var rush: Array = rows[1]
		for i in range(10, rush.size(), 11):
			rush[i] = "monster"
		return [rows[0], rows[2], rows[1]]
	if wave == 10:
		# Put the first brute second in the center during the bottom rush.
		# The runner takes its old place at the end of the set.
		rows[1][1] = "brute"
		rows[1][8] = "runner"
	if wave == 12:
		# Break up the middle group of seven without removing a kill or its bounty.
		rows[0][7+4] = "monster"
	return rows

static func standard_wave_plan(wave: int) -> Array:
	var rows := [[], [], []]
	var sets := wave_sets(wave)
	# Rotate the main formation by one extra lane each boss round.
	var main_lane := (wave + floori(wave / 3.0)) % 3
	var rush: Array = rows[(main_lane + 1) % 3]
	var heavy: Array = rows[(main_lane + 2) % 3]
	var main: Array = rows[main_lane]
	if wave % 3 == 0:
		main.append("boss")
	for s in sets:
		for i in 11:
			var fast := i < 2 if wave == 1 else (i % 2 == 0 or wave >= 5)
			rush.append("runner" if fast else "monster")
		for i in 7:
			var armored := wave >= 3 and (i == 2 or i == 6 or (wave >= 8 and i == 4))
			heavy.append("brute" if armored else "monster")
		for i in 9:
			if wave >= 3 and i == 8:
				main.append("brute")
			elif wave >= 2 and i % (2 if wave >= 5 else 3) == 1:
				main.append("runner")
			else:
				main.append("monster")
	return rows
