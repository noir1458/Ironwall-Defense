extends RefCounted
## A batch owns its games and checkpoints. Only immutable rules cross workers.
const Siege = preload("res://game/siege.gd")
const R = preload("res://game/rules.gd")
const LIMIT_MS := 300000.0
const LAST_WAVE := 12

var spec := {}
var results := []
var fast := false
var reuse := false
var reused := 0
var restored := 0
var simulated := 0
var problems := []
var _checkpoints := {}

static func execute(batches: Array, workers: int) -> float:
	var start := Time.get_ticks_usec()
	var count := mini(workers,batches.size())
	if count==1:
		for batch in batches:
			batch.run()
	else:
		if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://reports"))!=OK:
			batches[0].problems.append("Cannot create reports directory")
			return 0.0
		# RefCounted objects in separate battles still contend in one engine.
		# Use threads just to wait for independent headless processes.
		var group := WorkerThreadPool.add_group_task(
			func(i: int): _worker(batches,i,count),count,count,true)
		WorkerThreadPool.wait_for_group_task_completion(group)
	return (Time.get_ticks_usec()-start)/1000000.0

static func _worker(batches: Array, index: int, count: int) -> void:
	var specs := []
	for i in range(index,batches.size(),count):
		specs.append(batches[i].spec)
	var output := []
	var args := ["--headless","--path",ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path("res://reports/worker-%d.log" % index),
		"--script","res://tests/worker.gd","--",Marshalls.variant_to_base64(specs)]
	var code := OS.execute(OS.get_executable_path(),args,output,true)
	var text := "".join(output)
	var completed := 0
	for line in text.split("\n"):
		if not line.begins_with("RESULT "):
			continue
		var data = Marshalls.base64_to_variant(line.trim_prefix("RESULT ").strip_edges())
		if not data is Dictionary or completed>=specs.size():
			break
		var batch = batches[index+completed*count]
		batch.results = data.results
		batch.problems = data.problems
		batch.simulated = data.simulated
		batch.reused = data.reused
		batch.restored = data.restored
		completed += 1
	if code!=0 or completed!=specs.size() or "SCRIPT ERROR" in text:
		batches[index].problems.append("Worker %d returned %d/%d batches (exit %d): %s" %
			[index,completed,specs.size(),code,text.left(280)])

static func write_report(name: String, data: Variant) -> bool:
	var folder := ProjectSettings.globalize_path("res://reports")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		return false
	var file := FileAccess.open(folder.path_join(name+".json"),FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(data,"\t")+"\n")
	file.flush()
	return file.get_error()==OK

# Reproduce a fixed build using the same free redraw as the player.
static func pick(g: Siege, id: String) -> void:
	if id not in g.offers:
		g.redraw()
	g.choose_trait(id)

func game_for(hero: String) -> Siege:
	var g := Siege.new()
	g.field.fast_simulation = fast
	g.best_round = 12
	g.select_hero(hero)
	return g

# Only for campaigns starting from a new game. A path is the actual decisions,
# not a strategy name. Each node ends at the reward screen before a trait pick.
func decision(g: Siege, lane: int) -> String:
	if not reuse:
		return ""
	return JSON.stringify([g.hero_kind,lane,g.field.slots,g.field.attack_level,g.speed_level,g.traits.ranks])

# A completed wave clears units and missiles. Replay purchases, lane and trait
# decisions normally, restoring only the state that carries out of combat.
func _restore(g: Siege, row: Dictionary, fired: Array, offset: int) -> void:
	var f := g.field
	g.now += row.elapsed_ms
	f.now = g.now
	g.wave = int(row.wave)
	g.best_round = maxi(g.best_round,g.wave)
	g.gold = int(row.gold)
	g.plan = R.wave_plan(g.wave+1)
	g.deal_traits()
	f.castle_hp = int(row.castle_hp)
	f.last_fired = fired.duplicate()
	f.raise_offset = offset
	f.kills = int(row.killed)
	f.passed = int(row.escaped)
	f.spawned = f.kills+f.passed
	g.scheduled = f.spawned

func fight(g: Siege, lane: int, mode: String, spent := 0, path := "", saved := {}) -> Dictionary:
	var f := g.field
	var start := g.now
	var initial_gold := g.gold
	if not saved.is_empty():
		_restore(g,saved,saved.last_fired,int(saved.raise_offset))
		restored += 1
	elif reuse and not path.is_empty() and _checkpoints.has(path):
		var point: Dictionary = _checkpoints[path]
		_restore(g,point.row,point.last_fired,point.raise_offset)
		reused += 1
	else:
		g.queue_hero(lane)
		g.start_round()
		g.step(LIMIT_MS)
		simulated += 1
	if g.active or g.over==g.choosing or f.kills+f.passed+f.enemies().size()!=f.spawned:
		problems.append("Unfinished or invalid wave %d for %s in %s" % [g.wave,g.hero_kind,mode])
	var earned := g.gold-initial_gold
	if earned!=f.kills*R.bounty(g.wave):
		problems.append("Invalid income in wave %d for %s in %s" % [g.wave,g.hero_kind,mode])
	var result := {hero=g.hero_kind,mode=mode,lane=lane+1,wave=g.wave,
		signature=g.traits.rank(g.traits.TREE[g.hero_kind][0]),weapons=f.slots.duplicate(),
		attack_trait=g.traits.rank(g.traits.TREE[g.hero_kind][1]),
		bounty=R.bounty(g.wave),spent=spent,earned=earned,
		attack_level=f.attack_level,castle_hp=f.castle_hp,killed=f.kills,escaped=f.passed,
		gold=g.gold,clear=g.choosing,elapsed_ms=g.now-start}
	if reuse and not path.is_empty() and g.choosing and saved.is_empty():
		_checkpoints[path] = {row=result.duplicate(),last_fired=f.last_fired.duplicate(),raise_offset=f.raise_offset}
	return result
