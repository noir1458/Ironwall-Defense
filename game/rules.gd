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
const SKILLS := ["RAIN 10s", "PIERCE 2", "IAIDO 10s", "RAISE", "FREEZE 5s", "3 SHURIKEN"]
const WEAPONS := ["wood", "cross", "gun", "cannon"]
const SPAWN_COST := 500
const ATTACK_COST := 700
const RECALL_MS := 8000.0
const START_GOLD := 100
const BOUNTY := 10
const HALF := (CAVE - SPAWN) / 2.0

# Times in simulation milliseconds, distances in world pixels.
const UNITS := {
	"soldier": {hp=5, damage=1, speed=62, reach=46, cooldown=700, attack="jump"},
	"monster": {hp=5, damage=1, speed=54, reach=46, cooldown=820, attack="jump"},
	"runner": {hp=3, damage=1, speed=86, reach=44, cooldown=600, attack="jump"},
	"brute": {hp=12, damage=2, speed=34, reach=48, cooldown=1250, attack="jump"},
	"undead": {hp=5, damage=1, speed=50, reach=46, cooldown=900, attack="jump"},
	"boss": {hp=15, damage=1, speed=54, reach=46, cooldown=820, attack="slam"},
	"archer": {hp=30, damage=3, speed=48, reach=HALF/2, cooldown=2000, attack="shoot", special=10000},
	"lancer": {hp=30, damage=3, speed=72, reach=68, cooldown=1600, attack="thrust"},
	"swordmaster": {hp=30, damage=9, speed=64, reach=60, cooldown=2400, attack="combo", special=10000},
	"necromancer": {hp=30, damage=2, speed=50, reach=76, cooldown=1800, attack="claw"},
	"mage": {hp=30, damage=2, speed=46, reach=HALF/2, cooldown=2000, attack="shoot", special=5000},
	"ninja": {hp=30, damage=2, speed=68, reach=HALF, cooldown=2000, attack="throw"}
}
const WALL := {
	"wood": {title="WOOD ARROW", cost=100, damage=1, reach=HALF, cooldown=1000, color="e4c07a"},
	"cross": {title="CROSSBOW", cost=200, damage=1, reach=HALF, cooldown=500, color="d5e4ea"},
	"gun": {title="MATCHLOCK", cost=300, damage=3, reach=HALF, cooldown=1000, color="ffb45f"},
	"cannon": {title="CANNON", cost=500, damage=1, reach=HALF*1.5, cooldown=2000, color="f29b49"}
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

static func group_kind(wave: int, group: int) -> String:
	var i := group % 9
	if (wave >= 3 and i == 8) or (wave >= 8 and i == 4):
		return "brute"
	var frequency := 2 if wave >= 5 else 3
	if wave >= 2 and (i + 1) % frequency == 0:
		return "runner"
	return "monster"
