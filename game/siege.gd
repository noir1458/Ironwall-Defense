extends RefCounted

const R = preload("res://game/rules.gd")
const Battle = preload("res://game/battle.gd")
const STEP_MS := 1000.0 / 64.0

signal new_record(round_number: int)

var field := Battle.new()
var traits := field.traits
var offers: Array[String] = []
var choosing: bool:
	get: return not offers.is_empty()
var now := 0.0
var _pending_ms := 0.0
var wave := 0
var best_round := 0
var over: bool:
	get: return field.castle_hp == 0
var plan := R.wave_plan(1)
var scheduled := 0
var active := false
var next_enemy := [0, 0, 0]
var enemy_due := [0.0, 0.0, 0.0]
var soldier_due := [0.0, 0.0, 0.0]
var speed_level := 0
var cycle := 9000.0
var gold := R.START_GOLD
var speed := 1
var selected := ""
var hero_kind := "archer"
var hp := traits.max_hp(hero_kind)
var hero_status := "inactive"
var hero_lane := -1
var ready_at := 0.0
var message := ""
var ink := "b8c6ce"

func _init():
	field.killed.connect(_on_kill)
	field.hero_hp_changed.connect(_on_hero_hp_changed)

func notify(text: String, color := "8fe6b0") -> void:
	message = text
	ink = color

func _on_kill() -> void:
	var reward := R.bounty(wave)
	gold += reward
	notify("MONSTER DEFEATED\n+%d GOLD" % reward, "f4d36f")

func _on_hero_hp_changed(health: int) -> void:
	hp = health
	message = ""
	if hp <= 0:
		hero_status = "defeated"
		hero_lane = -1
		notify(hero_kind.to_upper() + " DEFEATED\nUNAVAILABLE THIS ROUND", "ff8d98")

func start_round() -> void:
	if active or over or choosing:
		return
	_pending_ms = 0.0
	active = true
	wave += 1
	field.kills = 0
	field.passed = 0
	field.spawned = 0
	scheduled = 0
	hp = traits.max_hp(hero_kind)
	if hero_status != "queued":
		hero_status = "ready"
		hero_lane = -1
	message = ""
	for i in 3:
		scheduled += plan[i].size()
		next_enemy[i] = 0
		enemy_due[i] = now
		soldier_due[i] = now + (600 + 3000 * i) * cycle / 9000
	_spawn()

func round_text() -> String:
	if over:
		return "ROUND %d  •  %d KILLED  •  %d BREACHED" % [wave,field.kills,field.passed]
	if wave == 0:
		return "CHOOSE A HERO  •  CLICK A LANE TO RESERVE" if hero_lane < 0 else "HERO RESERVED  •  START WHEN READY"
	if not active:
		return "ROUND %d CLEAR  •  %d KILLED  •  %d BREACHED" % [wave,field.kills,field.passed]
	return "ROUND %d  •  %d LEFT  •  %d KILLED  •  %d BREACHED" % [
		wave, scheduled - field.kills - field.passed, field.kills, field.passed]

func progress(lane: int) -> float:
	return clampf(1.0 - (soldier_due[lane] - now) / cycle, 0, 1) if active else 0.0

func select_weapon(kind: String) -> void:
	if not over and not choosing and gold >= R.WALL[kind].cost and "" in field.slots:
		selected = kind
		message = ""

func place(index: int) -> void:
	if over or choosing:
		return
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
	if over or choosing or gold < price:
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
	return not over and not choosing and hero_status in ["inactive", "ready", "queued"]

func select_hero(kind: String) -> void:
	if not can_select():
		return
	if hero_kind != kind:
		hero_kind = kind
		hp = traits.max_hp(kind)
		if hero_status == "queued":
			hero_status = "ready" if active else "inactive"
			hero_lane = -1
	notify(kind.to_upper() + " SELECTED\nCHOOSE A FIELD LANE")

func queue_hero(lane: int) -> void:
	if not can_select() or hp <= 0:
		return
	if hero_status == "queued" and hero_lane == lane:
		hero_status = "ready" if active else "inactive"
		hero_lane = -1
		message = ""
	else:
		hero_lane = lane
		hero_status = "queued"
		notify("%s QUEUED\nNEXT UP ON LANE %d" % [hero_kind.to_upper(), lane+1], "f4d36f")

func recall() -> void:
	if over or hero_status != "deployed" or not field.hero:
		return
	hp = field.hero.hp
	field.remove(field.hero)
	hero_status = "cooldown"
	hero_lane = -1
	var delay := traits.recall_ms(hero_kind)
	ready_at = now + delay
	notify("%s RETURNED • HP %d\nREADY IN %ds" % [hero_kind.to_upper(),hp,delay/1000], "f4d36f")

func _enemy_interval_ms(lane: int) -> int:
	return R.ENEMY_INTERVALS[wave][lane] if wave in R.ENEMY_INTERVALS else 900

func _spawn() -> void:
	for i in 3:
		if next_enemy[i] < plan[i].size() and now >= enemy_due[i]:
			if field.summon(plan[i][next_enemy[i]], i, wave):
				next_enemy[i] += 1
				enemy_due[i] = now + _enemy_interval_ms(i)
			else:
				enemy_due[i] = now + 180
		if now < soldier_due[i]:
			continue
		soldier_due[i] = now + cycle
		if hero_status == "queued" and hero_lane == i:
			field.reinforce(hero_kind, i).hp = hp
			hero_status = "deployed"
			notify("%s DEPLOYED\nLANE %d" % [hero_kind.to_upper(), i+1])
		else:
			field.reinforce("soldier", i)

# Scale elapsed time once. Combat always advances in the same 1/64-second ticks,
# including when a speed change occurs partway through a tick.
func step(real_ms: float) -> void:
	if not active:
		return
	_pending_ms += real_ms * speed
	while active and _pending_ms >= STEP_MS:
		_pending_ms -= STEP_MS
		_tick()

func _tick() -> void:
	var previous := now
	now += STEP_MS
	_spawn()
	field.advance(now, STEP_MS)
	if over:
		active = false
		return
	if hero_status == "cooldown":
		if now >= ready_at:
			hero_status = "ready"
			notify(hero_kind.to_upper() + " READY\nCHOOSE A LANE")
		elif ceil((ready_at-now)/1000) != ceil((ready_at-previous)/1000):
			message = ""
	if field.kills + field.passed == scheduled:
		active = false
		field.clear_field()
		plan = R.wave_plan(wave + 1)
		hero_status = "inactive"
		hero_lane = -1
		hp = traits.max_hp(hero_kind)
		message = ""
		offers.assign(traits.TREE[hero_kind])
		if wave > best_round:
			best_round = wave
			new_record.emit(wave)

func choose_trait(id: String) -> void:
	if id not in offers:
		return
	offers.clear()
	traits.ranks[id] = traits.rank(id) + 1
	hp = traits.max_hp(hero_kind)
	notify("%s  •  RANK %d\n%s" % [hero_kind.to_upper(),traits.rank(id),traits.NAMES[id]], "f4d36f")
