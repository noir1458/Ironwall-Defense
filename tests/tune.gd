extends SceneTree
## Bounded, deterministic search. Run from wave 1 for every candidate. Never read
## bot.json here: a change in combat cadence invalidates previous openings.
const Trial = preload("res://tests/tune_case.gd")
const Search = preload("res://tests/bot.gd")
const Sim = preload("res://tests/simulation.gd")
const R = preload("res://game/rules.gd")

# Independent panels. Keep the cannon/necromancer combination out of selection.
const NECRO := [
	"cross/attack/signature/center", "gun/attack/signature/center",
	"cross/attack/alternate/center", "gun/attack/alternate/center",
	"gun/speed_first/guard/armor", "cross/speed_first/alternate/rush"
]
const CANNON := ["attack/alternate/center","speed_first/signature/armor"]
const TARGETS := {
	"cannon": {rate=0.80,hp=5.5},
	"necromancer": {rate=0.75,hp=5.5}
}

var jobs := mini(8,OS.get_processor_count())
var failed := false
var selected := {}

func _initialize() -> void:
	var areas := TARGETS.keys()
	for arg in OS.get_cmdline_user_args():
		if arg in TARGETS:
			areas = [arg]
		elif arg.begins_with("--jobs=") and arg.trim_prefix("--jobs=").is_valid_int() and int(arg.trim_prefix("--jobs=")) in range(1,65):
			jobs = int(arg.trim_prefix("--jobs="))
		else:
			print("./tests/run.sh --tune [cannon|necromancer] [--jobs=1..64]")
			quit(0 if arg=="--help" else 1)
			return
	for area in areas:
		_search(area)
		if failed:
			quit(1)
			return
	if areas.size()==TARGETS.size():
		_check_pair()
	quit(int(failed))

# These builds never influence the selection. Check all 18 combinations when
# both searches run, including policies that never appeared in either panel.
func _check_pair() -> void:
	var policies := []
	for upgrade in Search.OPTIONS.upgrade:
		for branch in Search.OPTIONS.branch:
			for lane in Search.OPTIONS.lane:
				policies.append("/".join(["necromancer","cannon",upgrade,branch,lane]))
	var trials := _evaluate("combined",policies,[selected],{})
	if failed:
		return
	if not Sim.write_report("tune-combined",{policies=policies,result=trials[0]}):
		push_error("Could not write the combined validation")
		failed = true
		return
	print("TUNE combined campaigns=",policies.size()," settings=",selected," errors=0")

func _panel(area: String) -> Array:
	var ids := []
	if area=="cannon":
		for hero in R.HEROES:
			if hero!="necromancer":
				for end in CANNON:
					ids.append(hero+"/cannon/"+end)
	else:
		for end in NECRO:
			ids.append("necromancer/"+end)
	return ids

func _search(area: String) -> void:
	var ids := _panel(area)
	var target: Dictionary = TARGETS[area]
	var seeds := []
	if area=="cannon":
		# Keep the old settings as a control. Try heavier shots across a broad range.
		seeds = [{damage=1,ms=2000},{damage=1,ms=700}]
		for ms in [1000,1300,1600,2000]:
			seeds.append({damage=2,ms=ms})
	else:
		for every in [1,3,0]:
			seeds.append({claw_every=every})
	var trials := _evaluate(area,ids,seeds,target)
	if failed:
		return
	var best := _best(trials)
	var proposals := []
	for direction in [-1,1]:
		var next: Dictionary = best.params.duplicate()
		if area=="cannon":
			next.ms = clampi(next.ms+direction*100,600,2200)
		else:
			# Zero is off. The latest possible first bonus on these paths is rank five.
			if next.claw_every==0:
				next.claw_every = 4 if direction<0 else 5
			else:
				next.claw_every = maxi(1,next.claw_every+direction)
		if next not in seeds and next not in proposals:
			proposals.append(next)
	if not proposals.is_empty():
		trials.append_array(_evaluate(area,ids,proposals,target))
	if failed:
		return
	var winner := _best(trials)
	selected.merge(winner.params)
	var report := {area=area,target=target,policies=ids,initial=seeds.size(),
		trials=trials,refined_from=best.params,recommendation=winner.params}
	if not Sim.write_report("tune-"+area,report):
		push_error("Could not write tuning report")
		failed = true
		return
	print("TUNE ",area," candidates=",trials.size()," campaigns=",ids.size()*trials.size(),
		" recommended=",winner.params," loss=%.3f" % winner.loss)

func _best(trials: Array) -> Dictionary:
	var best: Dictionary = trials[0]
	for result in trials:
		if result.loss<best.loss:
			best = result
	return best

func _evaluate(area: String, ids: Array, params: Array, target: Dictionary) -> Array:
	var batches := []
	for id in ids:
		for values in params:
			batches.append(Trial.new(id,values))
	var seconds := Sim.execute(batches,jobs)
	var scored := []
	for i in params.size():
		var records := []
		for j in ids.size():
			var batch = batches[j*params.size()+i]
			if not batch.problems.is_empty() or batch.results.size()!=1:
				push_error("Tuning failed for %s %s %s" % [ids[j],params[i],batch.problems])
				failed = true
				return []
			var run: Dictionary = batch.results[0]
			if run.is_empty() or run.id!=ids[j] or run.rounds.size()!=mini(Sim.LAST_WAVE,run.cleared+1) or (run.hp>0)!=(run.cleared==Sim.LAST_WAVE):
				push_error("Incomplete run for "+ids[j])
				failed = true
				return []
			records.append(run)
		var result := _score(records,target)
		result.params = params[i]
		scored.append(result)
		print(area," ",params[i]," clears=",result.clears,"/",ids.size()," flawless=",result.flawless,
			" avg_hp=%.2f early=%d" % [result.avg_hp,result.early],
			"" if target.is_empty() else " loss=%.3f" % result.loss)
	print("TUNE evaluated=",batches.size()," seconds=%.3f" % seconds)
	return scored

func _score(records: Array, target: Dictionary) -> Dictionary:
	var clears := 0
	var flawless := 0
	var hp := 0
	var early := 0
	var histories := []
	var fixed_early := false
	for run in records:
		clears += int(run.hp>0)
		flawless += int(run.hp==R.CASTLE_HP)
		hp += run.hp
		var history: Array = run.rounds.map(func(row): return row.castle_hp)
		histories.append(history)
		var lost: int = R.CASTLE_HP-history[mini(7,history.size()-1)]
		early += lost
		if run.weapon!="cannon" and run.lane=="center" and lost>0:
			fixed_early = true
	var n := float(records.size())
	var summary := {clears=clears,flawless=flawless,avg_hp=hp/n,early=early,histories=histories}
	if not target.is_empty():
		var loss := 10.0*absf(clears/n-target.rate) + absf(hp/n-target.hp)
		loss += 6.0*flawless/n + 1.5*early/n
		# Existing center builds must still reach the ninth wave at full HP.
		summary.loss = loss + (100.0 if fixed_early else 0.0)
	return summary
