extends SceneTree
## Pair identical shopping and deployment policies with different reward paths.
const Sim = preload("res://tests/simulation.gd")
const R = preload("res://game/rules.gd")

# Keep historical controls in the experiment, never in the live player.
class ControlTraits extends "res://game/traits.gd":
	var variant: String

	func max_hp(hero: String) -> int:
		var extra := 5*rank(TREE[hero][2]) if variant=="hp-only" else 0
		return super(hero)+extra

	func cover_limit(_hero: String, _preview := "") -> int:
		return 0

class Meter extends "res://game/battle.gd":
	var breaches := []
	var end_hp := 0
	var previous_hp := 0
	var previous_guard := 0
	var original_guard := false

	func _guard_points(unit: Fighter, damage_due: int) -> int:
		if original_guard:
			return int(hero!=null and hero.lane!=unit.lane and hero.hp>Traits.COVER_COST and cover_left(hero.kind)>0)
		return super(unit,damage_due)

	func begin_round() -> void:
		super()
		breaches = []
		end_hp = 0
		previous_hp = castle_hp
		previous_guard = 0

	func clear_field() -> void:
		end_hp = hero.hp if hero else 0
		super()

	func remove(unit: Fighter) -> void:
		if unit.enemy and unit.hp>0 and unit.x<=R.EXIT:
			breaches.append({guard=cover_used-previous_guard,lane=unit.lane+1,kind=unit.kind,hp=unit.hp,
				hero_hp=hero.hp if hero else 0,loss=previous_hp-castle_hp})
			previous_hp = castle_hp
			previous_guard = cover_used
		super(unit)

class MeasuredGame extends "res://game/siege.gd":
	func _init(variant: String):
		field = Meter.new()
		field.original_guard = variant in ["original-guard","guard-trace"]
		if variant in ["baseline","hp-only","trace"]:
			var control := ControlTraits.new()
			control.variant = variant
			field.traits = control
		traits = field.traits
		super()

class Batch extends "res://tests/balance.gd".Batch:
	func _init(kind: String, weapon: String, builds: Array, quick: bool, variant: String):
		super(kind,builds,quick,false)
		spec.survival = true
		spec.variant = variant
		spec.weapon = weapon

	func game_for(kind: String) -> Siege:
		var g := MeasuredGame.new(spec.variant)
		g.field.fast_simulation = fast
		if spec.variant in ["trace","guard-trace"]:
			# Finish all twelve waves even if the regular castle would fall.
			g.field.castle_hp = 10000
		g.best_round = 12
		g.select_hero(kind)
		return g

	func fight(g: Siege, lane: int, mode: String, spent := 0, path := "", saved := {}) -> Dictionary:
		var before := g.field.castle_hp
		var row := super(g,lane,mode,spent,path,saved)
		var meter := g.field as Meter
		row.breaches = meter.breaches
		row.cover_used = meter.cover_used
		row.hero_hp = g.hp if g.over else meter.end_hp
		row.max_hp = g.traits.max_hp(g.hero_kind)
		row.weapon = spec.weapon
		var expected := before
		var counts := [0,0,0]
		for breach in meter.breaches:
			if breach.guard:
				counts[breach.lane-1] += 1
			var loss := mini(expected,R.BREACH_DAMAGE[breach.kind]-breach.guard)
			if breach.loss!=loss or breach.guard<0 or breach.guard>g.traits.COVER_PER_ENEMY:
				problems.append("Invalid damage accounting "+mode)
			expected -= loss
		if counts!=meter.guarded_enemies or (not meter.original_guard and counts.max()>g.traits.COVER_PER_LANE):
			problems.append("Invalid guard count "+mode)
		if row.escaped!=meter.breaches.size() or meter.previous_guard!=row.cover_used or expected!=row.castle_hp:
			problems.append("Invalid breach telemetry "+mode)
		return row

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var variant := "live"
	var weapons := ["cross","gun","cannon"]
	var branch := "2"
	for arg in args:
		if arg in weapons:
			weapons = [arg]
		elif arg=="--attack":
			branch = "1"
		elif arg in ["--baseline","--hp-only","--trace","--original-guard","--guard-trace"]:
			if variant!="live":
				push_error("Choose a single control variant")
				quit(1)
				return
			variant = arg.trim_prefix("--")
		elif arg!="--normal":
			push_error("Unknown option "+arg)
			quit(1)
			return
	var modes := ["core_"+branch,"evolve_"+branch,"core_mixed_"+branch,"evolve_mixed_"+branch]
	var batches := []
	for hero in R.HEROES:
		for weapon in weapons:
			for mode in modes:
				batches.append(Batch.new(hero,weapon,[mode],"--normal" not in args,variant))
	var seconds := Sim.execute(batches,mini(8,OS.get_processor_count()))
	var rows := []
	var errors := 0
	var totals := {}
	var by_hero := {}
	var by_weapon := {}
	var perfect_by_weapon := {}
	var defeats := {}
	var off_lane := 0
	var alive := 0
	var escaped := 0
	var guarded := 0
	var clears := 0
	var flawless := 0
	for batch in batches:
		for issue in batch.problems:
			push_error(issue)
			errors += 1
		if batch.results.is_empty() or (batch.results.size()<Sim.LAST_WAVE and batch.results.back().clear):
			push_error("Incomplete campaign "+str(batch.spec))
			errors += 1
			continue
		rows.append_array(batch.results)
		var last: Dictionary = batch.results.back()
		var key: String = last.weapon+" "+last.mode
		totals[key] = totals.get(key,0)+int(last.clear)
		by_hero[last.hero] = by_hero.get(last.hero,0)+int(last.clear)
		by_weapon[last.weapon] = by_weapon.get(last.weapon,0)+int(last.clear)
		clears += int(last.clear)
		flawless += int(last.castle_hp==R.CASTLE_HP)
		perfect_by_weapon[last.weapon] = perfect_by_weapon.get(last.weapon,0)+int(last.castle_hp==R.CASTLE_HP)
		if not last.clear:
			defeats[last.wave] = defeats.get(last.wave,0)+1
		for row in batch.results:
			guarded += row.cover_used
			for breach in row.breaches:
				escaped += 1
				off_lane += int(breach.lane!=row.lane)
				alive += int(breach.hero_hp>0)
	if variant not in ["trace","guard-trace"]:
		for key in totals:
			print(key," cleared=",totals[key],"/6")
		print("Clears=",clears," perfect=",flawless," heroes=",by_hero," weapons=",by_weapon)
		print("Perfect by weapon=",perfect_by_weapon," defeats by wave=",defeats)
	print("Crossings=",escaped," off lane=",off_lane," with hero alive=",alive," guarded=",guarded)
	var report := "survival"
	if variant!="live":
		report += "-"+variant
	if branch=="1":
		report += "-attack"
	if weapons.size()==1:
		report += "-"+weapons[0]
	if "--normal" in args:
		report += "-normal"
	if not errors and not Sim.write_report(report,rows):
		errors += 1
	print("SURVIVAL campaigns=",batches.size()," rounds=",rows.size()," errors=",errors," seconds=%.2f" % seconds)
	quit(int(errors>0))
