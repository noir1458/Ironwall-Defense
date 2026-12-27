extends SceneTree
## Replay an archived tuning experiment without changing the game's live rules.
const R = preload("res://game/rules.gd")
const DATA := "res://docs/balance/trials.csv"

class TrialBattle extends "res://game/battle.gd":
	var row: Dictionary

	func summon(kind: String, lane: int, wave := 1) -> bool:
		if not super.summon(kind,lane,wave):
			return false
		var unit: Fighter = lanes[lane].back()
		unit.hp = row[kind]
		unit.stats.hp = unit.hp
		unit.stats.speed = R.UNITS[kind].speed * (1.0 + row.speed_pct/100.0)
		if kind=="boss":
			unit.damage = row.boss_attack
			unit.stats.damage = unit.damage
		return true

class TrialGame extends "res://game/siege.gd":
	var trial := TrialBattle.new()

	func _init() -> void:
		field = trial
		traits = field.traits
		super()

	func _on_kill() -> void:
		gold += trial.row.gold

func _initialize() -> void:
	var file := FileAccess.open(DATA,FileAccess.READ)
	if not file:
		quit(1)
		return
	var header := file.get_csv_line()
	var trials := {}
	while file.get_position()<file.get_length():
		var values := file.get_csv_line()
		if values.size()!=header.size():
			push_error("Invalid trial row in "+DATA)
			quit(1)
			return
		var row := {}
		for i in range(1,header.size()):
			row[header[i]] = values[i].to_int()
		if not trials.has(values[0]):
			trials[values[0]] = []
		trials[values[0]].append(row)
	var names := OS.get_cmdline_user_args()
	if names.is_empty():
		names.append("chosen")
	for name in names:
		if not trials.has(name) or trials[name].size()!=12:
			push_error("Choose a complete trial from %s" % [trials.keys()])
			quit(1)
			return
		for hero in R.HEROES:
			if not _replay(name,hero,trials[name]):
				quit(1)
				return
	print("TRIAL rounds=",names.size()*R.HEROES.size()*12," errors=0")
	quit()

func _replay(name: String, hero: String, rows: Array) -> bool:
	var g := TrialGame.new()
	g.select_hero(hero)
	g.select_weapon("wood")
	g.place(0)
	for row in rows:
		g.trial.row = row
		if row.wave==2:
			g.select_weapon("cross")
			g.place(1)
		if g.gold>=R.ATTACK_COST:
			g.upgrade(true)
		g.queue_hero(1)
		g.start_round()
		g.step(300000)
		if g.wave!=row.wave or g.active or g.field.castle_hp!=row[hero]:
			push_error("%s %s wave %d expected HP %d, got %d" % [name,hero,row.wave,row[hero],g.field.castle_hp])
			return false
		if g.choosing:
			g.choose_trait(g.offers[0])
	print(name," ",hero," castle HP ",g.field.castle_hp)
	return true
