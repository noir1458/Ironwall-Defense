extends RefCounted

const R = preload("res://game/rules.gd")

var kind: String
var lane: int
var x: float
var hp: int
var damage: int
var stats: Dictionary
var enemy: bool
var hero: bool
var alive := true
var action := ""
var elapsed := 0.0
var frame := 0
var pending := true
var impacted := false
var target: WeakRef
var ready_at := 0.0
var special_at := 0.0
var frozen_until := 0.0
var hit_at := -1000.0
var born_at: float

func _init(type: String, row: int, at: float, now: float, wave := 1):
	kind = type
	lane = row
	x = at
	born_at = now
	enemy = kind in R.BREACH_DAMAGE
	stats = R.enemy_stats(kind,wave) if enemy else R.UNITS[kind]
	hp = stats.hp
	damage = stats.damage
	hero = kind in R.HEROES
	special_at = now + stats.get("special", 0)

func pos() -> Vector2:
	return Vector2(x, R.LANES[lane])

func start(move: String, victim = null) -> void:
	action = move
	impacted = false
	elapsed = 0
	frame = 0
	pending = true
	target = weakref(victim) if victim != null else null
