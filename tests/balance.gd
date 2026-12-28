extends SceneTree
## Opt-in, deterministic campaign comparison. Uses the same combat ticks as play.
const Sim = preload("res://tests/simulation.gd")
const R = preload("res://game/rules.gd")
# One HP history per hero in R.HEROES order. Check when damage occurs, too.
const HP_9_TO_12 := {
	"shop": [[9,6,1,0], [12,11,11,9], [8,8,6,6], [10,10,10,2], [11,11,5,0], [12,6,1,0]],
	"shop_attack": [[9,7,3,3], [11,10,10,7], [8,8,5,5], [10,10,10,8], [12,12,12,0], [12,9,8,8]],
	"gun": [[6,1,0], [12,9,9,7], [7,7,7,7], [9,9,9,7], [11,11,11,0], [12,11,11,7]],
	"gun_attack": [[6,1,0], [12,9,9,7], [7,7,7,7], [9,9,9,8], [12,12,11,7], [10,8,7,7]],
}
# Separate counterfactuals, excluded from the 24 fixed-lane runs.
const TOP_FINISH_HP := {"archer":1, "mage":5, "ninja":1}

class Batch extends Sim:
	var hero: String
	var modes: Array

	func _init(kind: String, builds: Array, quick: bool, cache: bool):
		spec = {kind=kind,modes=builds,fast=quick,cache=cache}
		hero = kind
		modes = builds
		fast = quick
		reuse = cache

	func run() -> void:
		for mode in modes:
			if mode=="base":
				# Independent starts keep earlier breaches and rewards out of base stats.
				for lane in 3:
					for wave in [1,2,3,6]:
						var g := game_for(hero)
						g.wave = wave - 1
						g.plan = R.wave_plan(wave)
						results.append(fight(g,lane,"base"))
				_check_flanks()
			else:
				_campaign(mode)

	func _check_flanks() -> void:
		for lane in [0,2]:
			var g := game_for(hero)
			g.wave = 8
			g.plan = R.wave_plan(9)
			g.gold = 575
			g.field.slots = ["wood","cross"]
			g.field.attack_level = 2
			g.traits.ranks[g.traits.TREE[hero][0]] = 8
			results.append(fight(g,lane,"flank"))
			if g.over:
				problems.append("%s lost a full castle in wave 9 on lane %d" % [hero,lane+1])

	func _campaign(mode: String) -> void:
		var g := game_for(hero)
		var progression := mode.begins_with("core_") or mode.begins_with("evolve_")
		# In mixed runs, keep the first three and last two upgrades in signature.
		var mixed := "_mixed_" in mode
		var build := "shop" if mode=="shop_top" or progression else mode
		var weapon: String = spec.get("weapon","gun" if mode.begins_with("gun") else "cross")
		var balance := g.gold
		var path := ""
		if mode!="none":
			g.select_weapon("wood")
			g.place(0)
		for wave in LAST_WAVE:
			if build in HP_9_TO_12 and wave>0:
				if g.field.slots[1]=="" and g.gold>=R.WALL[weapon].cost:
					g.select_weapon(weapon)
					g.place(1)
				if g.gold>=R.ATTACK_COST:
					g.upgrade(true)
			var lane := 0 if mode=="shop_top" and wave+1==LAST_WAVE else 1
			path += decision(g,lane)
			results.append(fight(g,lane,mode,balance-g.gold,path))
			if progression:
				results.back().ranks = g.traits.ranks.duplicate()
			balance = g.gold
			if not g.choosing:
				break
			var pick := wave % 2 if mode.ends_with("_attack") else 0
			if progression:
				pick = int(mode.right(1)) if not mixed or wave+1 in [4,5,6,7,8,9] else 0
			var id: String = g.traits.TREE[hero][pick]
			if mode.begins_with("evolve_") and wave+1 in ([6,9] if mixed else [3,6]):
				id = g.traits.SKILL[id]
			Sim.pick(g,id)
			if g.choosing or g.traits.points(hero)!=wave+1:
				problems.append("Unreachable choice "+hero+" "+id)
				break

var errors := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mixed := "--mixed" in args
	var compare := "--benchmark" in args
	var quick := "--fast" in args
	var workers := mini(8,OS.get_processor_count())
	for arg in args:
		if arg.begins_with("--jobs=") and arg.trim_prefix("--jobs=").is_valid_int():
			workers = int(arg.trim_prefix("--jobs="))
		elif arg not in ["--fast","--benchmark","--no-cache","--evolution","--mixed"]:
			_fail("Unknown option "+arg)
	if workers<1 or workers>64:
		_fail("Expected --jobs=1..64")
	if mixed and "--evolution" not in args:
		_fail("Use --evolution --mixed")
	if quick and compare:
		_fail("Choose one of --fast and --benchmark")
	if errors:
		quit(1)
		return
	if "--evolution" in args:
		var rows := _evolution(workers,true,"--no-cache" not in args,mixed)
		if compare:
			var reference := _evolution(workers,false,false,mixed)
			if not errors and rows==reference:
				print("EVOLUTION verified rounds=",rows.size())
			else:
				_fail("Evolution replay mismatch")
		quit(int(errors>0))
		return
	var baseline := {}
	if not quick:
		baseline = _measure(false,1,false)
	if quick or compare:
		var accelerated := _measure(true,workers,"--no-cache" not in args)
		if compare:
			if baseline.rows!=accelerated.rows:
				for i in mini(baseline.rows.size(),accelerated.rows.size()):
					if baseline.rows[i]!=accelerated.rows[i]:
						_fail("Row %d differs: %s vs %s" % [i,baseline.rows[i],accelerated.rows[i]])
						break
				_fail("Battle reports differ")
			elif not errors:
				print("BENCHMARK identical=",baseline.rows.size()," speedup=%.2fx" % (baseline.seconds/accelerated.seconds))
	quit(int(errors>0))

# Same shop, lane and number of rewards. Exchange two core picks for skills.
func _evolution(workers: int, fast: bool, cache: bool, mixed: bool) -> Array:
	var batches := []
	for hero in R.HEROES:
		for branch in ([1,2] if mixed else [0,1,2]):
			var suffix := ("mixed_" if mixed else "")+str(branch)
			batches.append(Batch.new(hero,["core_"+suffix,"evolve_"+suffix],fast,cache))
	var elapsed := Sim.execute(batches,workers)
	var rows := []
	for batch in batches:
		for issue in batch.problems:
			_fail(issue)
		for mode in batch.modes:
			var run: Array = batch.results.filter(func(r): return r.mode==mode)
			if run.is_empty() or (run.size()<Sim.LAST_WAVE and run.back().clear):
				_fail("Missing campaign "+batch.hero+" "+mode)
			print(batch.hero," ",mode," HP ",run.map(func(r): return r.castle_hp))
			rows.append_array(run)
	if fast and not errors and not Sim.write_report("evolution-mixed" if mixed else "evolution",rows):
		_fail("Cannot save evolution results")
	print("EVOLUTION fast=",fast," rounds=",rows.size()," errors=",errors," seconds=%.3f" % elapsed)
	return rows

func _measure(fast: bool, workers: int, cache: bool) -> Dictionary:
	var batches := []
	for hero in R.HEROES:
		# Keep the two final-lane alternatives in the same worker.
		batches.append(Batch.new(hero,["base","none","wood"],fast,cache))
		batches.append(Batch.new(hero,["shop","shop_top"] if hero in TOP_FINISH_HP else ["shop"],fast,cache))
		for mode in ["shop_attack","gun","gun_attack"]:
			batches.append(Batch.new(hero,[mode],fast,cache))
	var seconds := Sim.execute(batches,workers)
	var results := []
	var reused := 0
	var damage := {"cross":[0,0,0,0], "gun":[0,0,0,0]}
	var clears := {"cross":0, "gun":0}
	var by_hero := {}
	for batch in batches:
		reused += batch.reused
		for issue in batch.problems:
			_fail(issue)
		if not by_hero.has(batch.hero):
			by_hero[batch.hero] = {}
		for row in batch.results:
			if not by_hero[batch.hero].has(row.mode):
				by_hero[batch.hero][row.mode] = []
			by_hero[batch.hero][row.mode].append(row)
	for hero in R.HEROES:
		var total := [0,0,0,0]
		var runs: Dictionary = by_hero[hero]
		for mode in ["base","flank"]:
			var rows: Array = runs.get(mode,[])
			if rows.size()!=(12 if mode=="base" else 2):
				_fail("Missing "+hero+" "+mode+" waves")
			results.append_array(rows)
		for mode in ["none","wood"] + HP_9_TO_12.keys() + (["shop_top"] if hero in TOP_FINISH_HP else []):
			var rows: Array = runs.get(mode,[])
			results.append_array(rows)
			var hp := rows.map(func(row): return row.castle_hp)
			print(hero," ",mode," castle HP ",hp)
			if hp.is_empty():
				_fail("Missing campaign "+hero+" "+mode)
				continue
			if mode in ["none","wood"]:
				continue
			var build: String = "shop" if mode=="shop_top" else mode
			var expected: Array = HP_9_TO_12[build][R.HEROES.find(hero)].duplicate()
			if mode=="shop_top":
				expected[-1] = TOP_FINISH_HP[hero]
			if hp.slice(8)!=expected or hp.slice(0,8).count(R.CASTLE_HP)!=8:
				_fail("%s %s expected HP %s in waves 9–12, got %s" % [hero,mode,expected,hp])
				continue
			if mode=="shop_top":
				continue
			var weapon := "gun" if mode.begins_with("gun") else "cross"
			# The final zero is the defeat wave. Do not count missed waves as damage.
			for i in range(hp.size()-8):
				var lost: int = hp[7+i]-hp[8+i]
				damage[weapon][i] += lost
				total[i] += lost
			clears[weapon] += int(hp.back()>0)
		print(hero," castle damage in waves 9–12 ",total," total=",total.reduce(func(a,b): return a+b))
	for weapon in damage:
		print(weapon," clears=",clears[weapon],"/",R.HEROES.size()*2," castle damage in waves 9–12 ",damage[weapon])
	if not errors and not Sim.write_report("fast" if fast else "balance",results):
		_fail("Cannot save balance report")
	print("FAST" if fast else "BALANCE"," rounds=",results.size()," errors=",errors,
		" jobs=",workers," reused=",reused," seconds=%.3f" % seconds)
	return {rows=results,seconds=seconds}

func _fail(message: String) -> void:
	push_error(message)
	errors += 1
