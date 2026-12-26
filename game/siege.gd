extends RefCounted

const R = preload("res://game/rules.gd")
const Battle = preload("res://game/battle.gd")

var field := Battle.new()
var now := 0.0
var wave := 0
var sets := 0
var scheduled := 0
var active := false
var groups := 0
var group_due := 0.0
var soldier_due := [0.0, 0.0, 0.0]
var speed_level := 0
var cycle := 9000.0
var gold := R.START_GOLD
var speed := 1
var selected := ""
var hero_kind := "archer"
var hp := 30
var hero_status := "inactive"
var hero_lane := -1
var ready_at := 0.0
var message := ""
var ink := "b8c6ce"

func _init():
	field.killed.connect(_on_kill)
	field.hero_damaged.connect(_on_hit)

func notify(text: String, color := "8fe6b0") -> void:
	message = text
	ink = color

func _on_kill() -> void:
	gold += R.BOUNTY
	notify("MONSTER DEFEATED\n+%d GOLD" % R.BOUNTY, "f4d36f")

func _on_hit(health: int) -> void:
	hp = health
	message = ""
	if hp <= 0:
		hero_status = "defeated"
		hero_lane = -1
		notify(hero_kind.to_upper() + " DEFEATED\nUNAVAILABLE THIS ROUND", "ff8d98")

func start_round() -> void:
	if active:
		return
	active = true
	wave += 1
	sets = 1 + floori((wave - 1) / 5.0)
	groups = 0
	group_due = now
	var boss := wave % 3 == 0
	scheduled = 27 * sets + int(boss)
	field.reset_wave(boss)
	hp = R.UNITS[hero_kind].hp
	hero_status = "ready"
	hero_lane = -1
	message = ""
	for i in 3:
		soldier_due[i] = now + (600 + 3000 * i) * cycle / 9000

func round_text() -> String:
	if wave == 0:
		return "PREPARE YOUR WALL  •  START ROUND 1 WHEN READY"
	if not active:
		return "ROUND %d CLEAR  •  PREPARE FOR THE NEXT ROUND" % wave
	var label := "ROUND %d  •  %d ENEMIES  •  %d SET" % [wave, scheduled, sets]
	return label + ("S" if sets > 1 else "") + ("  •  HERO" if wave % 3 == 0 else "")

func progress(lane: int) -> float:
	return clampf(1.0 - (soldier_due[lane] - now) / cycle, 0, 1) if active else 0.0

func select_weapon(kind: String) -> void:
	if gold >= R.WALL[kind].cost and "" in field.slots:
		selected = kind
		message = ""

func place(index: int) -> void:
	if selected == "":
		notify("SELECT A WEAPON\nFROM THE WALL TAB", "ffcf87")
	elif field.slots[index] != "":
		notify("THIS SLOT IS OCCUPIED", "ffb078")
	elif gold < R.WALL[selected].cost:
		notify("NOT ENOUGH GOLD", "ff8d98")
	else:
		var data: Dictionary = R.WALL[selected]
		gold -= data.cost
		field.slots[index] = selected
		selected = ""
		notify("%s PLACED\n-%d GOLD" % [data.title, data.cost])

func upgrade(attack: bool) -> void:
	var price := R.ATTACK_COST if attack else R.SPAWN_COST
	if gold < price:
		return
	gold -= price
	if attack:
		field.attack_level += 1
		for row in field.lanes:
			for unit in row:
				if unit.kind == "soldier":
					unit.damage = 1 + field.attack_level
		notify("SOLDIER ATTACK LV %d\nDAMAGE %d" % [field.attack_level, field.attack_level + 1])
	else:
		speed_level += 1
		var new_cycle := 9000 * pow(0.95, speed_level)
		if active:
			for i in 3:
				soldier_due[i] = now + (1 - progress(i)) * new_cycle
		cycle = new_cycle
		notify("SPAWN SPEED LV %d\nTIME ×%.3f" % [speed_level, cycle / 9000])

func can_select() -> bool:
	return hero_status in ["inactive", "ready", "queued"]

func select_hero(kind: String) -> void:
	if not can_select():
		return
	if hero_kind != kind:
		hero_kind = kind
		hp = R.UNITS[kind].hp
		if hero_status == "queued":
			hero_status = "ready"
			hero_lane = -1
	var hint := "CHOOSE A FIELD LANE" if active else "START A ROUND TO DEPLOY"
	notify(kind.to_upper() + " SELECTED\n" + hint)

func queue_hero(lane: int) -> void:
	if hero_status in ["ready", "queued"] and hp > 0:
		hero_lane = lane
		hero_status = "queued"
		notify("%s QUEUED\nLANE %d NEXT REINFORCEMENT" % [hero_kind.to_upper(), lane+1], "f4d36f")

func recall() -> void:
	if hero_status != "deployed" or not field.hero:
		return
	hp = field.hero.hp
	field.remove(field.hero)
	hero_status = "cooldown"
	hero_lane = -1
	ready_at = now + R.RECALL_MS
	notify("%s RETURNED • HP %d\nREADY IN 8s" % [hero_kind.to_upper(), hp], "f4d36f")

func _spawn() -> void:
	if groups < sets * 9 and now >= group_due:
		if field.summon_group(R.group_kind(wave, groups)):
			groups += 1
			group_due = now + 900
		else:
			group_due = now + 180
	for i in 3:
		if now < soldier_due[i]:
			continue
		soldier_due[i] = now + cycle
		if hero_status == "queued" and hero_lane == i:
			field.reinforce(hero_kind, i).hp = hp
			hero_status = "deployed"
			notify("%s DEPLOYED\nLANE %d" % [hero_kind.to_upper(), i+1])
		else:
			field.reinforce("soldier", i)

func step(dt: float) -> void:
	var previous := now
	now += dt
	if active:
		_spawn()
	field.advance(now, dt)
	if hero_status == "cooldown":
		if now >= ready_at:
			hero_status = "ready"
			notify(hero_kind.to_upper() + " READY\nCHOOSE A LANE")
		elif ceil((ready_at-now)/1000) != ceil((ready_at-previous)/1000):
			message = ""
	# Escaped enemies leave the field without paying a bounty. Like the prototype,
	# the wave ends when the last enemy leaves, even if the castle was breached.
	if active and groups == sets * 9 and field.kills + field.passed == scheduled:
		active = false
		hero_status = "inactive"
		hero_lane = -1
		message = ""
