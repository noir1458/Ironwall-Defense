extends SceneTree
## Opt-in, deterministic campaign comparison. Uses the same combat ticks as play.
const Siege = preload("res://game/siege.gd")
const R = preload("res://game/rules.gd")
const LAST_WAVE := 12
const LIMIT_MS := 300000.0
# Rows follow R.HEROES. A zero means defeat in round 12, never earlier.
const END_HP := {
	"shop": [6,0,11,1,12,0],
	"shop_attack": [12,3,11,8,12,0],
	"gun": [10,0,12,2,10,0],
	"gun_attack": [12,7,12,9,12,7],
}
var results := []
var errors := 0

func _initialize() -> void:
	for hero in R.HEROES:
		# Independent starts keep earlier breaches, timing and rewards out of base stats.
		for lane in 3:
			for wave in [1,2,3,6]:
				var g := Siege.new()
				g.select_hero(hero)
				g.wave = wave - 1
				g.plan = R.wave_plan(wave)
				_fight(g,lane,"base")
		for mode in ["none","wood"] + END_HP.keys():
			_campaign(hero,mode)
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
	print("BALANCE rounds=",results.size()," errors=",errors)
	quit(int(errors>0))

func _campaign(hero: String, mode: String) -> void:
	var g := Siege.new()
	g.select_hero(hero)
	var weapon := "gun" if mode.begins_with("gun") else "cross"
	var health := []
	var balance := g.gold
	if mode!="none":
		g.select_weapon("wood")
		g.place(0)
	for wave in LAST_WAVE:
		if mode in END_HP and wave>0:
			if g.field.slots[1]=="" and g.gold>=R.WALL[weapon].cost:
				g.select_weapon(weapon)
				g.place(1)
			if g.gold>=R.ATTACK_COST:
				g.upgrade(true)
		_fight(g,1,mode,balance-g.gold)
		balance = g.gold
		health.append(g.field.castle_hp)
		if not g.choosing:
			break
		var pick := wave % 2 if mode.ends_with("_attack") else 0
		g.choose_trait(g.offers[pick])
	print(hero," ",mode," castle HP ",health)
	if mode in END_HP:
		var expected: int = END_HP[mode][R.HEROES.find(hero)]
		if g.wave!=LAST_WAVE or g.field.castle_hp!=expected or g.over!=(expected==0):
			_fail("%s %s expected HP %d at wave %d" % [hero,mode,expected,LAST_WAVE])
		if health.slice(0,3)!=[12,12,12]:
			_fail("%s %s took damage before clearing the first boss" % [hero,mode])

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
