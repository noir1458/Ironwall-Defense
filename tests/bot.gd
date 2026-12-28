extends SceneTree
## Deterministic strategy sweep. Bots can see the same wave preview as a player.
const Sim = preload("res://tests/simulation.gd")
const R = preload("res://game/rules.gd")
const OPTIONS := {
	"hero": R.HEROES,
	"weapon": ["cross","gun","cannon"],
	"upgrade": ["attack","speed_first"],
	"branch": ["signature","alternate","guard"],
	"lane": ["center","rush","armor"]
}
const PICKS := {"signature":[0], "alternate":[0,1], "guard":[0,2,0,1]}

# The three lane policies share an opening and then respond to the forecast.
class Bot extends Sim:
	var hero: String
	var weapon: String
	var choices: Dictionary
	var previous := {}

	func _init(kind: String, second: String, selected: Dictionary, quick: bool, start_wave: int):
		spec = {kind=kind,weapon=second,choices=selected,fast=quick,start_wave=start_wave}
		hero = kind
		weapon = second
		choices = selected
		fast = quick
		reuse = quick

	func run() -> void:
		if spec.start_wave>1:
			var file := FileAccess.open("res://reports/bot.json",FileAccess.READ)
			var source = JSON.parse_string(file.get_as_text()) if file else null
			if not source is Dictionary or not source.get("runs") is Array:
				problems.append("Run --bot first to save openings in reports/bot.json")
				return
			for run in source.runs:
				if not run is Dictionary or not run.has_all(["hero","weapon","id","rounds"]) or not run.rounds is Array:
					problems.append("Invalid opening in reports/bot.json")
					return
				if run.hero==hero and run.weapon==weapon:
					previous[run.id] = run.rounds
		for upgrade in choices.upgrade:
			for branch in choices.branch:
				for lane in choices.lane:
					results.append(_play(upgrade,branch,lane))

	func _lane(g: Siege, policy: String) -> int:
		var best := 1
		if g.wave<8 or policy=="center":
			return best
		var enemy := "runner" if policy=="rush" else "brute"
		for i in 3:
			if g.plan[i].count(enemy)>g.plan[best].count(enemy):
				best = i
		return best

	func _shop(g: Siege, policy: String) -> void:
		var f := g.field
		if g.wave==0:
			g.select_weapon("wood")
			g.place(0)
		if f.slots[1].is_empty() and g.gold>=R.WALL[weapon].cost:
			g.select_weapon(weapon)
			g.place(1)
		if policy=="speed_first" and g.speed_level==0:
			if g.gold>=R.SPAWN_COST:
				g.upgrade(false)
		elif g.gold>=R.ATTACK_COST:
			g.upgrade(true)

	func _play(upgrade: String, branch: String, policy: String) -> Dictionary:
		var g := game_for(hero)
		var id := "/".join([hero,weapon,upgrade,branch,policy])
		var path := ""
		var rounds := []
		var picks: Array = PICKS[branch]
		var cleared := 0
		for i in LAST_WAVE:
			var gold := g.gold
			_shop(g,upgrade)
			var lane := _lane(g,policy)
			path += decision(g,lane)
			var saved := {}
			if i+1<spec.start_wave:
				if not previous.has(id) or previous[id].size()<=i:
					problems.append("Missing opening for "+id)
					return {}
				var old = previous[id][i]
				if not old is Dictionary or not old.has("clear"):
					problems.append("Invalid opening for "+id)
					return {}
				# Only cleared waves have an empty field. Replay any defeat.
				if old.clear:
					if not _matches(old,g,lane,gold-g.gold):
						problems.append("Opening changed at wave %d of %s" % [i+1,id])
						return {}
					saved = old
			var row := fight(g,lane,id,gold-g.gold,path,saved)
			row.last_fired = g.field.last_fired.duplicate()
			row.raise_offset = g.field.raise_offset
			row.speed_level = g.speed_level
			row.defense_trait = g.traits.rank(g.traits.TREE[hero][2])
			row.pick = ""
			rounds.append(row)
			if not g.choosing:
				break
			cleared += 1
			if cleared<LAST_WAVE:
				row.pick = g.traits.TREE[hero][picks[i % picks.size()]]
				Sim.pick(g,row.pick)
		return {id=id,hero=hero,weapon=weapon,upgrade=upgrade,branch=branch,lane=policy,
			cleared=cleared,hp=g.field.castle_hp,gold=g.gold,rounds=rounds}

	# Reject a changed decision or economy. Changes to combat rules in earlier
	# waves still require a fresh run, so loading a prefix is always explicit.
	func _matches(row: Dictionary, g: Siege, lane: int, spent: int) -> bool:
		var ids: Array = g.traits.TREE[hero]
		if not row.has_all(["last_fired","raise_offset","wave","lane","weapons","spent","attack_level",
				"speed_level","gold","earned","bounty","signature","attack_trait","defense_trait",
				"castle_hp","killed","escaped","elapsed_ms"]):
			return false
		var enemies: int = g.plan[0].size()+g.plan[1].size()+g.plan[2].size()
		return row.last_fired is Array and row.last_fired.size()==2 and row.wave==g.wave+1 and (
			row.killed+row.escaped==enemies and row.castle_hp>0 and row.castle_hp<=g.field.castle_hp and
			row.lane==lane+1 and row.weapons==g.field.slots and row.spent==spent and
			row.attack_level==g.field.attack_level and row.speed_level==g.speed_level and
			row.gold-row.earned==g.gold and row.bounty==R.bounty(g.wave+1) and
			row.signature==g.traits.rank(ids[0]) and row.attack_trait==g.traits.rank(ids[1]) and
			row.defense_trait==g.traits.rank(ids[2]))

func _initialize() -> void:
	var choices := OPTIONS.duplicate(true)
	var workers := mini(8,OS.get_processor_count())
	var check := false
	var start_wave := 1
	for arg in OS.get_cmdline_user_args():
		if arg=="--verify":
			check = true
			continue
		if arg=="--help":
			_usage()
			quit()
			return
		var parts := arg.trim_prefix("--").split("=",true,1)
		if parts.size()==2 and parts[0]=="jobs" and parts[1].is_valid_int() and int(parts[1]) in range(1,65):
			workers = int(parts[1])
		elif parts.size()==2 and parts[0]=="from" and parts[1].is_valid_int() and int(parts[1]) in range(2,Sim.LAST_WAVE+1):
			start_wave = int(parts[1])
		elif parts.size()==2 and parts[0] in OPTIONS and parts[1] in OPTIONS[parts[0]]:
			choices[parts[0]] = [parts[1]]
		else:
			push_error("Invalid bot option "+arg)
			_usage()
			quit(1)
			return
	var runs := _sweep(choices,workers,true,start_wave)
	if runs.is_empty():
		quit(1)
		return
	if check:
		var reference := _sweep(choices,workers,false,1)
		if runs!=reference:
			if runs.size()!=reference.size():
				push_error("Reference returned %d/%d campaigns" % [reference.size(),runs.size()])
			for i in mini(runs.size(),reference.size()):
				if runs[i]!=reference[i]:
					var wave := 0
					while wave<mini(runs[i].rounds.size(),reference[i].rounds.size()) and runs[i].rounds[wave]==reference[i].rounds[wave]:
						wave += 1
					push_error("Replay mismatch for %s at wave %d" % [runs[i].id,wave+1])
					break
			quit(1)
			return
		print("BOT verified campaigns=",runs.size())
	var summary := _summarize(runs)
	var name := "bot" if choices==OPTIONS else "bot-filtered"
	if start_wave>1:
		name += "-from-%d" % start_wave
	if not Sim.write_report(name,{choices=choices,summary=summary,runs=runs}):
		push_error("Cannot write reports/"+name+".json")
		quit(1)
		return
	print("BOT campaigns=",runs.size()," errors=0 reports/",name,".json")
	quit()

func _usage() -> void:
	print("./tests/run.sh --bot [--jobs=N] [--from=2..12] [--verify]")
	for key in OPTIONS:
		print("  --",key,"=","|".join(OPTIONS[key]))

func _sweep(choices: Dictionary, workers: int, fast: bool, start_wave: int) -> Array:
	var batches := []
	for hero in choices.hero:
		for weapon in choices.weapon:
			batches.append(Bot.new(hero,weapon,choices,fast,start_wave))
	var seconds := Sim.execute(batches,workers)
	var runs := []
	var simulated := 0
	var reused := 0
	var restored := 0
	var expected: int = choices.upgrade.size()*choices.branch.size()*choices.lane.size()
	for batch in batches:
		if not batch.problems.is_empty() or batch.results.size()!=expected:
			push_error("Invalid bot batch %s %s %s" % [batch.hero,batch.weapon,batch.problems])
			return []
		for run in batch.results:
			if run.is_empty() or run.rounds.size()!=mini(Sim.LAST_WAVE,run.cleared+1) or (run.hp>0)!=(run.cleared==Sim.LAST_WAVE):
				push_error("Incomplete bot campaign")
				return []
		simulated += batch.simulated
		reused += batch.reused
		restored += batch.restored
		runs.append_array(batch.results)
	print("Fast" if fast else "Reference"," jobs=",mini(workers,batches.size()),
		" simulated=",simulated," reused=",reused," restored=",restored," seconds=%.3f" % seconds)
	return runs

func _summarize(runs: Array) -> Dictionary:
	var groups := {}
	var waves := []
	for i in Sim.LAST_WAVE:
		waves.append({wave=i+1,reached=0,defeats=0,damage=0})
	for run in runs:
		var hp := R.CASTLE_HP
		for row in run.rounds:
			var wave: Dictionary = waves[row.wave-1]
			wave.reached += 1
			wave.defeats += int(not row.clear)
			wave.damage += hp-row.castle_hp
			hp = row.castle_hp
		for key in ["all"]+OPTIONS.keys():
			var label: String = "all" if key=="all" else key+"="+run[key]
			if label not in groups:
				groups[label] = {runs=0,clears=0,flawless=0,hp=0,cleared_waves=0}
			var s: Dictionary = groups[label]
			s.runs += 1
			s.clears += int(run.cleared==Sim.LAST_WAVE)
			s.flawless += int(hp==R.CASTLE_HP)
			s.hp += hp
			s.cleared_waves += run.cleared
	for label in groups:
		var s: Dictionary = groups[label]
		print(label," clears=",s.clears,"/",s.runs," flawless=",s.flawless,
			" avg_hp=%.2f avg_cleared=%.2f" % [float(s.hp)/s.runs,float(s.cleared_waves)/s.runs])
	for wave in waves:
		print("wave ",wave.wave," defeats=",wave.defeats,"/",wave.reached," damage=",wave.damage)
	return {groups=groups,waves=waves}
