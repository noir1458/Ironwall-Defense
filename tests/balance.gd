extends SceneTree
## Opt-in, deterministic campaign comparison. Uses the same combat ticks as play.
const Siege = preload("res://game/siege.gd")
const R = preload("res://game/rules.gd")
const LAST_WAVE := 12
const LIMIT_MS := 300000.0
# One HP history per hero in R.HEROES order. Check when damage occurs, too.
const HP_9_TO_12 := {
	"shop": [[11,8,6,5], [12,12,11,4], [11,11,9,8], [11,11,11,7], [10,10,5,5], [12,8,3,0]],
	"shop_attack": [[11,6,4,4], [12,11,11,11], [11,11,4,0], [12,12,12,11], [12,12,10,10], [12,8,7,7]],
	"gun": [[11,8,3,0], [12,8,8,0], [11,11,11,11], [11,11,11,3], [11,11,6,4], [12,8,8,8]],
	"gun_attack": [[11,9,6,5], [12,8,8,8], [11,11,8,5], [12,12,12,12], [12,12,12,10], [12,9,8,8]],
}
# Separate counterfactuals, excluded from the 24 fixed-lane runs.
const TOP_FINISH_HP := {"archer":5, "mage":0, "ninja":3}
var results := []
var errors := 0
var damage_by_weapon := {"cross":[0,0,0,0], "gun":[0,0,0,0]}
var damage_by_hero := {}
var clears := {"cross":0, "gun":0}

func _initialize() -> void:
	for hero in R.HEROES:
		damage_by_hero[hero] = [0,0,0,0]
		# Independent starts keep earlier breaches, timing and rewards out of base stats.
		for lane in 3:
			for wave in [1,2,3,6]:
				var g := Siege.new()
				g.select_hero(hero)
				g.wave = wave - 1
				g.plan = R.wave_plan(wave)
				_fight(g,lane,"base")
		_check_flanks(hero)
		for mode in ["none","wood"] + HP_9_TO_12.keys():
			_campaign(hero,mode)
		print(hero," castle damage in waves 9–12 ",damage_by_hero[hero],
			" total=",damage_by_hero[hero].reduce(func(a,b): return a+b))
		if hero in TOP_FINISH_HP:
			_campaign(hero,"shop_top")
	var folder := ProjectSettings.globalize_path("res://reports")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		quit(1)
		return
	var file := FileAccess.open(folder.path_join("balance.json"),FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string(JSON.stringify(results,"\t")+"\n")
	file.close()
	for weapon in damage_by_weapon:
		print(weapon," clears=",clears[weapon],"/",R.HEROES.size()*2,
			" castle damage in waves 9–12 ",damage_by_weapon[weapon])
	print("BALANCE rounds=",results.size()," errors=",errors)
	quit(int(errors>0))

func _check_flanks(hero: String) -> void:
	# Change only the lane after a clean eighth round with the shop build.
	for lane in [0,2]:
		var g := Siege.new()
		g.select_hero(hero)
		g.wave = 8
		g.plan = R.wave_plan(9)
		g.gold = 575
		g.field.slots = ["wood","cross"]
		g.field.attack_level = 2
		g.traits.ranks[g.traits.TREE[hero][0]] = 8
		_fight(g,lane,"flank")
		if g.over:
			_fail("%s lost a full castle in wave 9 on lane %d" % [hero,lane+1])

func _campaign(hero: String, mode: String) -> void:
	var g := Siege.new()
	g.select_hero(hero)
	var build := "shop" if mode=="shop_top" else mode
	var weapon := "gun" if mode.begins_with("gun") else "cross"
	var health := []
	var balance := g.gold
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
		_fight(g,lane,mode,balance-g.gold)
		balance = g.gold
		health.append(g.field.castle_hp)
		if not g.choosing:
			break
		var pick := wave % 2 if mode.ends_with("_attack") else 0
		g.choose_trait(g.offers[pick])
	print(hero," ",mode," castle HP ",health)
	if build in HP_9_TO_12:
		var expected: Array = HP_9_TO_12[build][R.HEROES.find(hero)].duplicate()
		if mode=="shop_top":
			expected[-1] = TOP_FINISH_HP[hero]
		if g.wave!=LAST_WAVE or health.slice(8)!=expected or g.over!=(expected.back()==0):
			_fail("%s %s expected HP %s in waves 9–12, got %s" % [hero,mode,expected,health.slice(8)])
		if health.slice(0,8).count(R.CASTLE_HP)!=8:
			_fail("%s %s took damage before wave 9" % [hero,mode])
		# Count actual HP lost, excluding the separate last-wave lane changes.
		if mode in HP_9_TO_12:
			for i in range(8,health.size()):
				var lost: int = health[i-1]-health[i]
				damage_by_weapon[weapon][i-8] += lost
				damage_by_hero[hero][i-8] += lost
			clears[weapon] += int(g.wave==LAST_WAVE and not g.over)

func _fight(g: Siege, lane: int, mode: String, spent := 0) -> void:
	var start := g.now
	var initial_gold := g.gold
	g.queue_hero(lane)
	g.start_round()
	g.step(LIMIT_MS)
	var f := g.field
	if g.active or not (g.over or g.choosing) or f.kills+f.passed+f.enemies().size()!=f.spawned:
		_fail("Unfinished or invalid wave %d for %s in %s" % [g.wave,g.hero_kind,mode])
	var earned := g.gold-initial_gold
	if earned!=f.kills*R.bounty(g.wave):
		_fail("Invalid income in wave %d for %s in %s" % [g.wave,g.hero_kind,mode])
	results.append({hero=g.hero_kind,mode=mode,lane=lane+1,wave=g.wave,
		signature=g.traits.rank(g.traits.TREE[g.hero_kind][0]),weapons=f.slots.duplicate(),
		attack_trait=g.traits.rank(g.traits.TREE[g.hero_kind][1]),
		bounty=R.bounty(g.wave),spent=spent,earned=earned,
		attack_level=f.attack_level,castle_hp=f.castle_hp,killed=f.kills,escaped=f.passed,
		gold=g.gold,clear=g.choosing,elapsed_ms=g.now-start})

func _fail(message: String) -> void:
	push_error(message)
	errors += 1
