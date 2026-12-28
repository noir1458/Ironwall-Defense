extends SceneTree
## Campaigns use exactly one hero. For the same wave schedule, six independent
## sets of 54 outcomes are sufficient to score any combination of six periods.
const Case = preload("res://tests/team_case.gd")
const Search = preload("res://tests/bot.gd")
const Sim = preload("res://tests/simulation.gd")
const R = preload("res://game/rules.gd")
const OPTIONS = Search.OPTIONS
const FIELDS := ["hero","weapon","upgrade","branch","lane"]

# Milliseconds. Specials for archer, swordmaster and mage, attacks for lancer
# and necromancer, and rank 3+ Split Stars for ninja.
const PERIODS := {
	"archer":[10500,10750,11000,11250], "lancer":[1450,1600], "swordmaster":[8500,9000,9050,9250,9500],
	"necromancer":[1800,1850,1900,1960], "mage":[4750,5000,5100,5150,5200,5250,5300], "ninja":[2050,2075,2125,2150,2175,2200]
}
const SCHEDULES := [
	R.ENEMY_INTERVALS,
	{6:R.ENEMY_INTERVALS[6],9:R.ENEMY_INTERVALS[9],10:R.ENEMY_INTERVALS[10],
		11:R.ENEMY_INTERVALS[11],12:[1000,900,1950]},
]
const TARGET_DAMAGE := [0.17,0.25,0.28,0.30]
# Each hero plays 54 campaigns. Limit average HP lost before wave 9 to one
# per hero, even when the roster as a whole is under the early damage cap.
const MAX_EARLY_PER_HERO := 54
# A similar number of clears can hide both extremes in a single hero's 54 runs.
const MAX_FLAWLESS_PER_HERO := 10
const MAX_WAVE_10_DEFEATS_PER_HERO := 2
# Compare the worst weapon with the other two combined, per hero.
const MAX_WAVE_11_EXCESS := 3

func _initialize() -> void:
	var jobs := mini(8,OS.get_processor_count())
	var args := OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="--rescore":
		quit(int(not _rescore()))
		return
	if args.size()==1 and args[0]=="--check":
		quit(int(not _check()))
		return
	for arg in args:
		var value := arg.trim_prefix("--jobs=")
		if arg.begins_with("--jobs=") and value.is_valid_int() and int(value) in range(1,65):
			jobs = int(value)
		else:
			print("./tests/run.sh --tune team [--jobs=1..64 | --rescore | --check]")
			quit(0 if arg=="--help" else 1)
			return
	var batches := []
	# Start the expensive summon battles early. Split each weapon by upgrade
	# so that a worker does not own an entire hero.
	for hero in ["necromancer","archer","lancer","swordmaster","mage","ninja"]:
		for period in PERIODS[hero]:
			for weapon in OPTIONS.weapon:
				for upgrade in OPTIONS.upgrade:
					var choices := {upgrade=[upgrade],branch=OPTIONS.branch,lane=OPTIONS.lane}
					batches.append(Case.new(hero,weapon,choices,period,SCHEDULES))
	var seconds := Sim.execute(batches,jobs)
	var cases := []
	var per_batch: int = OPTIONS.branch.size()*OPTIONS.lane.size()
	for batch in batches:
		if batch.problems or batch.results.size()!=per_batch*SCHEDULES.size():
			push_error("Invalid team trial %s %s %s" % [batch.hero,batch.weapon,batch.problems])
			quit(1)
			return
		for i in SCHEDULES.size():
			cases.append({hero=batch.hero,period=batch.spec.period,schedule=i,
				runs=batch.results.slice(i*per_batch,(i+1)*per_batch)})
	print("TEAM campaigns=",cases.size()*per_batch," seconds=%.3f" % seconds)
	if not Sim.write_report("team-cases",{schedules=SCHEDULES,cases=cases}):
		push_error("Could not save team trials")
		quit(1)
		return
	quit(int(not rank_cases(cases)))

# Reuse measured histories only to change the objective. Changes to combat,
# choices, periods or wave settings need a fresh sweep.
func _rescore() -> bool:
	var file := FileAccess.open("res://reports/team-cases.json",FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text()) if file else null
	if not data is Dictionary or not data.get("cases") is Array or data.get("schedules")!=JSON.parse_string(JSON.stringify(SCHEDULES)):
		push_error("Missing or incompatible team trials. Run --tune team first.")
		return false
	for group in data.cases:
		if not group is Dictionary or not group.has_all(["hero","period","schedule","runs"]) or group.hero not in PERIODS or not group.runs is Array:
			push_error("Invalid team trials")
			return false
		if int(group.period) not in PERIODS[group.hero] or int(group.schedule) not in range(SCHEDULES.size()):
			push_error("Candidate settings changed. Run --tune team first.")
			return false
	return rank_cases(data.cases)

func rank_cases(cases: Array) -> bool:
	var trials := []
	var combinations := []
	for schedule in SCHEDULES.size():
		var pool := {}
		for hero in R.HEROES:
			pool[hero] = []
			for period in PERIODS[hero]:
				var runs := []
				for group in cases:
					if group.hero==hero and group.period==period and group.schedule==schedule:
						runs.append_array(group.runs)
				var stats := summarize(hero,period,runs)
				if stats.is_empty():
					push_error("Incomplete trial for %s at %d" % [hero,period])
					return false
				stats.schedule = schedule
				trials.append(stats)
				pool[hero].append(stats)
				print("TEAM ",schedule," ",hero," ",period," clears=",stats.clears," hp=%.2f" % stats.hp,
					" weapons=",stats.weapons," damage=",stats.damage," fixed=",stats.fixed)
		_combine(pool,[],combinations)
	var best := {}
	for candidate in combinations:
		if candidate.acceptable and (best.is_empty() or candidate.loss<best.loss):
			best = candidate
	if not Sim.write_report("tune-team",{schedules=SCHEDULES,trials=trials,combinations=combinations,recommended=best}):
		push_error("Could not write team scores")
		return false
	if best.is_empty():
		push_error("No candidate meets the campaign, weapon and damage constraints")
		return false
	print("TEAM combinations=",combinations.size()," recommended=",best," errors=0")
	return true

func _combine(pool: Dictionary, selected: Array, out: Array) -> void:
	if selected.size()==R.HEROES.size():
		out.append(score(selected))
		return
	for stats in pool[R.HEROES[selected.size()]]:
		_combine(pool,selected+[stats],out)

# HP is capped at zero by the game. A defeat contributes its actual loss once,
# and contributes nothing to subsequent waves it didn't reach.
static func summarize(hero: String, period: int, runs: Array) -> Dictionary:
	var s := {hero=hero,period=period,clears=0,hp=0.0,flawless=0,early=0,wave11_by_weapon=[0,0,0],
		weapons=[0,0,0],weapon_hp=[0,0,0],damage=[0,0,0,0],defeats=[0,0,0,0],
		fixed=[0,0],fixed_loss=[0,0],fixed_damage=[0,0,0,0],fixed_ok=true}
	var ids := {}
	for run in runs:
		if not run is Dictionary or not run.get("id") is String or not run.get("hp") is Array:
			return {}
		var keys: PackedStringArray = run.id.split("/")
		if keys.size()!=FIELDS.size() or keys[0]!=hero or ids.has(run.id) or run.hp.is_empty() or run.hp.size()>Sim.LAST_WAVE:
			return {}
		ids[run.id] = true
		for i in FIELDS.size():
			if keys[i] not in OPTIONS[FIELDS[i]]:
				return {}
		var weapon: int = OPTIONS.weapon.find(keys[1])
		var fixed := weapon<2 and keys[2]=="attack" and keys[3]!="guard" and keys[4]=="center"
		var hp := R.CASTLE_HP
		for i in run.hp.size():
			var next = run.hp[i]
			if not (next is int or next is float) or int(next)!=next or next>hp or hp==0 or next<0:
				return {}
			var lost := hp-int(next)
			hp = int(next)
			if i<8:
				s.early += lost
				if fixed and lost:
					s.fixed_ok = false
			else:
				s.damage[i-8] += lost
				s.defeats[i-8] += int(hp==0)
				if fixed:
					s.fixed_damage[i-8] += lost
		if run.hp.size()!=Sim.LAST_WAVE:
			if hp>0:
				return {}
			if run.hp.size()==11:
				s.wave11_by_weapon[weapon] += 1
			if fixed and run.hp.size()<Sim.LAST_WAVE-1:
				s.fixed_ok = false
		s.hp += hp/54.0
		s.clears += int(hp>0)
		s.flawless += int(hp==R.CASTLE_HP)
		s.weapons[weapon] += int(hp>0)
		s.weapon_hp[weapon] += hp
		if fixed:
			s.fixed[weapon] += int(hp>0)
			s.fixed_loss[weapon] += R.CASTLE_HP-hp
	return s if ids.size()==54 else {}

static func _curve_loss(damage: Array) -> float:
	var total: int = damage.reduce(func(a,b): return a+b)
	if total==0:
		return 1000.0
	var loss := 0.0
	for i in TARGET_DAMAGE.size():
		loss += absf(100.0*damage[i]/total-100.0*TARGET_DAMAGE[i])
	return loss

static func score(selected: Array) -> Dictionary:
	var result := {schedule=selected[0].schedule,periods={},heroes=[],clears=0,flawless=0,early=0,
		weapons=[0,0,0],weapon_hp=[0,0,0],damage=[0,0,0,0],defeats=[0,0,0,0],
		fixed=[0,0],fixed_loss=[0,0],fixed_damage=[0,0,0,0],acceptable=true}
	var loss := 0.0
	for s in selected:
		result.periods[s.hero] = s.period
		result.heroes.append(s.clears)
		var worst: int = s.wave11_by_weapon.max()
		var others: int = s.defeats[2]-worst
		result.acceptable = result.acceptable and s.fixed_ok and s.early<=MAX_EARLY_PER_HERO and (
			s.flawless<=MAX_FLAWLESS_PER_HERO and s.defeats[1]<=MAX_WAVE_10_DEFEATS_PER_HERO and
			worst-others<=MAX_WAVE_11_EXCESS)
		for key in ["clears","flawless","early"]:
			result[key] += s[key]
		for key in ["weapons","weapon_hp","damage","defeats","fixed","fixed_loss","fixed_damage"]:
			for i in s[key].size():
				result[key][i] += s[key][i]
		loss += abs(s.clears-36) + 3*absf(s.hp-4.6) + maxi(0,s.flawless-5)
	# The two original fixed-lane weapons are a subset, not 24 more campaigns.
	var weapon_gap: int = result.weapons.max()-result.weapons.min()
	var hp_gap: int = result.weapon_hp.max()-result.weapon_hp.min()
	var fixed_gap := absi(result.fixed[0]-result.fixed[1])
	var hero_gap: int = result.heroes.max()-result.heroes.min()
	loss += hero_gap*1.5 + weapon_gap + hp_gap/18.0
	loss += abs(result.clears-216)*0.7
	loss += _curve_loss(result.damage) + 0.35*_curve_loss(result.fixed_damage)
	loss += fixed_gap*2 + abs(result.fixed_loss[0]-result.fixed_loss[1])*0.2
	result.loss = snappedf(loss,0.001)
	var total: int = result.damage.reduce(func(a,b): return a+b)
	# A low-HP defeat can have very little effect on the damage curve.
	# Check the share of defeats separately, counting each campaign once.
	var late_defeats: int = result.defeats.reduce(func(a,b): return a+b)
	result.acceptable = result.acceptable and weapon_gap<=8 and hp_gap<=99 and fixed_gap<=1 and (
		abs(result.clears-216)<=16 and hero_gap<=5 and total>0 and
		result.early<=129 and 3*result.defeats[3]<=2*late_defeats and
		result.damage[0]>=0.13*total and result.damage[3]<=0.32*total)
	return result


# After applying the recommendation and running --bot from a new game,
# compare each campaign, not just the final totals.
func _check() -> bool:
	var reports := {}
	for name in ["tune-team","team-cases","bot"]:
		var file := FileAccess.open("res://reports/"+name+".json",FileAccess.READ)
		var data = JSON.parse_string(file.get_as_text()) if file else null
		if not data is Dictionary:
			push_error("Missing or invalid reports/"+name+".json")
			return false
		reports[name] = data
	var best: Dictionary = reports["tune-team"].recommended
	if best.is_empty():
		push_error("No recommendation to check")
		return false
	var schedule: Dictionary = reports["tune-team"].schedules[int(best.schedule)]
	for wave in schedule:
		if schedule[wave].map(func(delay): return int(delay))!=R.ENEMY_INTERVALS[int(wave)]:
			push_error("Live wave %s differs from the recommendation" % wave)
			return false
	for hero in R.HEROES:
		var stats: Dictionary = R.UNITS[hero]
		var period: int = preload("res://game/traits.gd").SPLIT_COOLDOWN if hero=="ninja" else stats.get("special",stats.cooldown)
		if period!=best.periods[hero]:
			push_error("Live period differs for "+hero)
			return false
	var expected := {}
	for group in reports["team-cases"].cases:
		if group.schedule==best.schedule and group.period==best.periods[group.hero]:
			for run in group.runs:
				expected[run.id] = run.hp
	if expected.size()!=324 or reports.bot.runs.size()!=324:
		push_error("Expected 324 campaigns in both reports")
		return false
	for run in reports.bot.runs:
		if expected.get(run.id)!=run.rounds.map(func(row): return row.castle_hp):
			push_error("HP history differs for "+run.id)
			return false
		expected.erase(run.id)
	print("TEAM verified 324 HP histories against reports/bot.json")
	return true
