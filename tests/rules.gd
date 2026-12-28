extends SceneTree
const Sim = preload("res://tests/simulation.gd")

const Siege = preload("res://game/siege.gd")
const Battle = preload("res://game/battle.gd")
const R = preload("res://game/rules.gd")
const STEP := Siege.STEP_MS
var errors := 0
var checks := 0

func check(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		push_error(what)
		errors += 1

func _initialize() -> void:
	_waves()
	_necromancer_opening()
	_necromancer_cannon()
	_growth()
	_castle()
	_cover()
	_shop()
	_deployment()
	_combat()
	_base_heroes()
	_traits()
	_progression()
	_skill_combat()
	_trait_combat()
	_advanced_traits()
	_team_search()
	_fast_combat()
	_weapons()
	_speed()
	_campaigns()
	print("RULES checks=", checks, " errors=",errors)
	quit(int(errors > 0))

func _waves() -> void:
	for i in range(1,13):
		var g := Siege.new()
		g.wave = i - 1
		g.plan = R.wave_plan(i)
		var preview := g.plan.duplicate(true)
		g.start_round()
		# A soldier can reach the cave before the last enemy in a long queue.
		# Inspect spawn HP before any allied attacks.
		g.soldier_due.fill(INF)
		var count := 27 if i <= 5 else (54 if i <= 10 else 81)
		check(g.scheduled == count + int(i%3==0),"wave %d size" % i)
		check(preview[0].size() != preview[1].size() and preview[1].size() != preview[2].size()
			and preview[0].size() != preview[2].size(),"different lane sizes %d" % i)
		var bosses := g.field.enemies().filter(func(m): return m.kind=="boss")
		check(bosses.size() == int(i%3==0) and (bosses.is_empty() or bosses[0].lane==[1,2,0,1][floori(i/3.0)-1]),
			"rotating boss %d" % i)
		var seen := [[],[],[]]
		var correct_stats := true
		# Allow each lane to finish even when spawns are more than a second apart.
		var timeout_seconds := 0
		for lane in 3:
			var seconds_per_spawn := ceili((g.enemy_due[lane]+STEP)/1000.0)
			timeout_seconds = maxi(timeout_seconds,preview[lane].size()*seconds_per_spawn)
		for tick in timeout_seconds:
			for m in g.field.enemies():
				seen[m.lane].append(m.kind)
				var stats := R.enemy_stats(m.kind,i)
				if m.stats!=stats or m.hp!=stats.hp or m.damage!=stats.damage:
					correct_stats = false
				g.field.damage(m,m.hp)
			g.step(1000)
			if not g.active:
				break
		check(not g.active and seen==preview and g.plan==R.wave_plan(i+1),"preview matches entire wave %d" % i)
		check(correct_stats,"all spawns use previewed stats in wave %d" % i)
		var bounty := 10 if i<=5 else (5 if i<=10 else 3)
		check(g.gold==100+g.scheduled*bounty,"kill income including boss in wave %d" % i)
		check(g.best_round==i and g.field.lanes==[[],[],[]],"next round ready %d" % i)
	var third := R.wave_plan(3)
	check(third[0].count("brute")==2 and third[1][0]=="boss" and third[2].count("runner")==6,
		"heavy, boss and fast lanes in round 3")
	check(R.wave_plan(5)[1].count("runner")==11 and R.wave_plan(8)[0].count("brute")==6,"later reinforcements")
	var sixth := R.wave_plan(6)
	check(sixth[0][5]=="monster" and sixth[0].count("runner")==21
		and sixth[1][0]=="runner" and sixth[1].count("runner")==1
		and sixth[1].count("brute")==4 and sixth[2][0]=="boss","wave 6 split rush")
	var ninth := R.wave_plan(9)
	check(ninth[1].count("brute")==6 and ninth[2].count("runner")==20
		and ninth[2][10]=="monster" and ninth[2][21]=="monster","two bottom rushes at wave 9")
	var tenth := R.wave_plan(10)
	check(tenth[1][1]=="brute" and tenth[1][8]=="runner"
		and tenth[1].count("brute")==2 and tenth[1].count("runner")==8,"wave 10 early center brute")
	var eleventh := R.wave_plan(11)
	check(eleventh[0].count("runner")==33 and eleventh[1].count("brute")==9
		and eleventh[2].count("monster")==12 and eleventh[2].count("brute")==3,"wave 11 flanks")
	var twelfth := R.wave_plan(12)
	check(twelfth[0].count("brute")==8 and twelfth[0][11]=="monster"
		and twelfth[1][0]=="boss" and twelfth[2].count("runner")==33,"wave 12 lighter middle group")
	var intervals := {
		6:[1025.0,1250.0,900.0],
		9:[900.0,1800.0,575.0],
		10:[900.0,900.0,925.0],
		11:[1300.0,1000.0,900.0],
		12:[950.0,900.0,1900.0],
	}
	for wave in [5,6,7,8,9,10,11,12,13]:
		var g := Siege.new()
		g.wave = wave-1
		g.plan = R.wave_plan(wave)
		g.start_round()
		check(g.enemy_due==intervals.get(wave,[900.0,900.0,900.0]),
			"initial spawn times in wave %d, got %s" % [wave,g.enemy_due])
	var f := Battle.new()
	check(f.summon("monster",0) and not f.summon("runner",0) and f.summon("runner",1),
		"occupied cave delays only its own lane")

func _necromancer_opening() -> void:
	# The escort used to take the second kill, delaying the first raise
	# until after the top rush had already reached the castle.
	var g := Siege.new()
	g.wave = 5
	g.plan = R.wave_plan(6)
	g.field.slots = ["wood","cannon"]
	g.gold = R.SPAWN_COST
	g.upgrade(false)
	g.traits.ranks = {"twins":3,"escort":1,"harvest":1}
	g.best_round = 12
	g.select_hero("necromancer")
	g.queue_hero(1)
	g.start_round()
	g.step(12000)
	check(g.field.lanes[0].any(func(u): return u.kind=="undead"),"wave 6 early raise covers top lane")
	g.step(120000)
	check(g.choosing and g.field.castle_hp==R.CASTLE_HP,"wave 6 cannon and escort protect castle")

	# The gun and speed-first build used to lose the bottom lane at 31.125 s
	# while the necromancer was still trying to land a kill on the top lane.
	g = Siege.new()
	g.wave = 9
	g.plan = R.wave_plan(10)
	g.field.slots = ["wood","gun"]
	g.gold = R.SPAWN_COST
	g.upgrade(false)
	g.field.attack_level = 2
	g.traits.ranks = {"twins":9}
	g.best_round = 12
	g.select_hero("necromancer")
	g.queue_hero(0)
	g.start_round()
	g.step(29000)
	check(g.field.lanes[2].any(func(u): return u.kind=="undead"),"wave 10 top kill protects bottom before rush")
	g.step(120000)
	check(g.choosing and g.field.castle_hp==R.CASTLE_HP,"wave 10 gun and speed-first hold all lanes")

func _necromancer_cannon() -> void:
	# Center and armor policies both deploy in the middle on wave 11.
	# Exercise each distinct build that used to fall before its first raise.
	for ranks in [{"twins":10}, {"twins":5,"harvest":5}, {"twins":5,"harvest":2,"escort":3}]:
		var g := Siege.new()
		g.wave = 10
		g.plan = R.wave_plan(11)
		g.field.slots = ["wood","cannon"]
		if ranks.has("escort"):
			g.field.attack_level = 3
		else:
			g.gold = R.SPAWN_COST
			g.upgrade(false)
			g.field.attack_level = 2
		g.traits.ranks = ranks
		g.best_round = 12
		g.select_hero("necromancer")
		g.queue_hero(1)
		g.start_round()
		# The escort takes the second kill. Its first raise comes later.
		var deadline := 29000 if ranks.has("escort") else 16000
		g.step(deadline)
		for lane in [0,2]:
			check(g.field.lanes[lane].any(func(u): return u.kind=="undead"),
				"wave 11 cannon supports lane %d by %d ms with %s" % [lane,deadline,ranks])
		g.step(280000)
		check(g.choosing and g.field.castle_hp==R.CASTLE_HP,"wave 11 cannon holds both flanks with %s" % ranks)

func _growth() -> void:
	for row in [[3,5,3,12,15,0],[4,7,4,16,24,5],[6,7,4,16,24,5],
			[7,9,5,20,33,10],[9,9,5,20,33,10],[10,11,9,24,42,15],[11,11,9,24,42,15],
			[12,11,8,24,42,15],[13,13,7,28,51,15]]:
		var wave: int = row[0]
		var kinds := ["monster","runner","brute","boss"]
		for i in kinds.size():
			var kind: String = kinds[i]
			var stats := R.enemy_stats(kind,wave)
			check(stats.hp==row[i+1] and is_equal_approx(stats.speed,R.UNITS[kind].speed*(1.0+row[5]/100.0)),
				"%s health and movement in wave %d" % [kind,wave])
	check(R.enemy_stats("boss",6).damage==2 and R.enemy_stats("boss",3).damage==1
		and R.UNITS.boss.hp==15 and R.UNITS.runner.speed==86,"growth leaves earlier waves intact")
	check(R.bounty(16)==2 and R.bounty(100)==1,"late kills always pay at least one gold")
	var g := Siege.new()
	g.wave = 10
	g.plan = [["runner"],["brute"],[]]
	g.start_round()
	var runner = g.field.lanes[0][0]
	g.field.damage(runner,runner.hp)
	check(g.gold==103 and g.message.ends_with("+3 GOLD"),"late reward matches notification")
	g.field.lanes[1][0].x = R.EXIT
	g.step(STEP)
	check(g.choosing and g.gold==103 and g.field.castle_hp==10,"late breaches still pay nothing")

func _cover() -> void:
	for kind in R.HEROES:
		var f := Battle.new()
		var root: String = f.traits.TREE[kind][2]
		var skill: String = f.traits.SKILL[root]
		f.traits.ranks[root] = 2
		f.traits.ranks[skill] = 1
		check(f.cover_left(kind)==0 and f.traits.cover_limit(kind,root)==1,"fourth pick preview "+kind)
		f.traits.ranks[root] = 3
		var h := f.reinforce(kind,1)
		var hp := h.hp
		f._breach(f.add("runner",1,R.EXIT))
		check(f.castle_hp==11 and f.cover_used==0 and h.hp==hp,"own lane is not covered "+kind)
		f._breach(f.add("runner",0,R.EXIT))
		check(f.castle_hp==11 and f.cover_used==1 and h.hp==hp-4,"other lane protection "+kind)
		f.remove(h)
		f.reinforce(kind,0)
		f._breach(f.add("runner",2,R.EXIT))
		check(f.castle_hp==10 and f.cover_left(kind)==0,"recall cannot refill cover "+kind)
		f.begin_round()
		f._breach(f.add("brute",2,R.EXIT))
		check(f.castle_hp==9 and f.cover_used==1,"new wave and partial block "+kind)
		f.traits.ranks[root] = 4
		check(f.traits.cover_limit(kind)==2 and f.traits.cover_limit(kind,skill)==4,"evolution preview "+kind)
		f.traits.ranks[skill] = 2
		check(f.traits.cover_limit(kind)==4,"evolution adds one extra use "+kind)
		f.hero.hp = 4
		f._breach(f.add("runner",1,R.EXIT))
		check(f.hero.hp==4 and f.castle_hp==8 and f.cover_used==1,"guard cannot kill hero "+kind)
		f.hero.hp = 5
		f._breach(f.add("boss",1,R.EXIT))
		check(f.hero.hp==1 and f.castle_hp==4 and f.cover_used==2,"5 HP only buys one point against a boss "+kind)
		f.begin_round()
		f.hero.hp = 8
		f._breach(f.add("brute",1,R.EXIT))
		check(f.hero.hp==4 and f.castle_hp==3 and f.cover_used==1,"partial block at 8 HP "+kind)
		f.hero.hp = 9
		f._breach(f.add("brute",1,R.EXIT))
		check(f.hero.hp==1 and f.castle_hp==3 and f.cover_used==3 and f.guarded_enemies[1]==2,
			"two points at 9 HP still count as one enemy "+kind)
		f.begin_round()
		f.castle_hp = R.CASTLE_HP
		f.hero.hp = 20
		f._breach(f.add("boss",1,R.EXIT))
		check(f.hero.hp==12 and f.castle_hp==9 and f.cover_left(kind)==2,"boss can only lose two damage "+kind)
	_guard_limits()
	var g := Siege.new()
	g.traits.ranks = {pin=4}
	g.plan = [[],["monster"],["runner"]]
	g.field.castle_hp = 1
	g.queue_hero(0)
	g.start_round()
	g.step(700)
	g.field.lanes[2][0].x = R.EXIT
	g.step(STEP)
	check(g.active and g.field.castle_hp==1 and g.hp==36 and g.field.hero.hp==36 and
		g.field.passed==1 and g.field.kills==0 and g.gold==100,"intercept at last HP counts as a breach and pays nothing")
	g.recall()
	g.field.lanes[1][0].x = R.EXIT
	g.step(STEP)
	check(g.over and g.field.passed==2 and g.hp==36,"no cover during recall")
	var lone := Battle.new()
	lone.traits.ranks = {pin=8}
	lone.reinforce("mage",1)
	lone._breach(lone.add("runner",0,R.EXIT))
	check(lone.castle_hp==11 and lone.cover_used==0,"no cover from another hero's survival points")

func _guard_limits() -> void:
	var f := Battle.new()
	f.traits.ranks = {pin=10}
	var h := f.reinforce("archer",1)
	var original := h.hp
	for i in 4:
		f._breach(f.add("runner",0,R.EXIT))
	f._breach(f.add("brute",0,R.EXIT))
	check(f.castle_hp==12 and f.guarded_enemies==[5,0,0] and f.cover_used==6 and h.hp==original-24,
		"fifth enemy can use two guard points")
	f.remove(h)
	h = f.reinforce("archer",1)
	var before := h.hp
	f._breach(f.add("runner",0,R.EXIT))
	check(f.castle_hp==11 and f.cover_left("archer")==1 and h.hp==before and f.guarded_enemies[0]==5,
		"sixth enemy bypasses guard after redeploy without spending the last point")
	f._breach(f.add("brute",2,R.EXIT))
	check(f.castle_hp==10 and f.cover_left("archer")==0 and h.hp==before-4 and f.guarded_enemies==[5,0,1],
		"another lane can spend the last shared point")
	f.begin_round()
	check(f.cover_left("archer")==7 and f.guarded_enemies==[0,0,0],"new round resets both guard limits")

func _castle() -> void:
	for kind in R.BREACH_DAMAGE:
		var f := Battle.new()
		f.add(kind,0,R.EXIT)
		_tick(f,2)
		check(f.passed==1 and f.kills==0 and f.castle_hp==R.CASTLE_HP-R.BREACH_DAMAGE[kind],
			"single breach: "+kind)
	var g := Siege.new()
	g.plan = [["brute"],[],[]]
	g.start_round()
	g.field.enemies()[0].x = R.EXIT
	g.step(STEP)
	check(not g.active and not g.over and g.field.castle_hp==10 and g.gold==100 and g.best_round==1,
		"surviving a breach pays no bounty")
	g.choose_trait("pin")
	g.plan = [["monster"],["boss"],[]]
	g.start_round()
	check(g.field.castle_hp==10,"damage carries over")
	g.field.castle_hp = 1
	g.field.lanes[1][0].x = R.EXIT
	g.step(STEP)
	check(g.over and not g.active and g.field.castle_hp==0 and g.field.enemies().size()==1,"immediate defeat")
	var stopped := g.now
	g.step(10000)
	g.start_round()
	g.queue_hero(0)
	g.select_weapon("wood")
	g.place(0)
	check(g.now==stopped and g.best_round==1 and g.wave==2 and g.gold==100 and g.hero_lane==-1,
		"defeat freezes combat, score and purchases")
	g = Siege.new()
	g.plan = [[],["monster"],[]]
	g.field.castle_hp = 1
	g.start_round()
	g.field.lanes[1][0].x = R.EXIT
	g.step(STEP)
	check(g.over and g.best_round==0 and not g.choosing,"fatal final enemy takes precedence over clearing")
	g = Siege.new()
	g.best_round = 6
	g.plan = [["monster"],[],[]]
	g.start_round()
	g.field.damage(g.field.lanes[0][0],5)
	g.step(STEP)
	check(g.best_round==6 and g.gold==110,"existing best survives a lower clear")

func _shop() -> void:
	var g := Siege.new()
	g.select_weapon("cross")
	check(g.selected == "", "insufficient gold")
	g.select_weapon("wood")
	g.place(0)
	check(g.gold == 0 and g.field.slots[0]=="wood","first slot")
	g.gold = 2000
	g.select_weapon("cannon")
	g.place(0)
	check(g.gold == 2000,"occupied slot")
	g.place(1)
	check(g.gold == 1500 and g.field.slots[1]=="cannon","second slot")
	g.start_round()
	g.step(610)
	var p := g.progress(0)
	g.upgrade(false)
	check(is_equal_approx(p,g.progress(0)) and g.cycle == 8550,"speed upgrade preserves progress")
	g.upgrade(true)
	check(g.field.lanes[0][-1].damage == 2 and g.gold == 300,"current attack upgrade")
	check(g.field.reinforce("soldier",2).damage == 2,"future attack upgrade")
	g.start_round()
	check(g.wave == 1 and g.field.slots == ["wood","cannon"],"cannot skip active wave")

func _deployment() -> void:
	var g := Siege.new()
	g.queue_hero(2)
	g.queue_hero(1)
	check(g.hero_lane==1 and g.hero_status=="queued","change reserved lane")
	g.queue_hero(1)
	check(g.hero_lane==-1 and g.hero_status=="inactive","cancel reservation")
	g.queue_hero(0)
	g.start_round()
	g.step(600)
	check(not g.field.hero and g.now==38*STEP,"no spawn before the first tick at or after 600 ms")
	g.step(STEP)
	check(g.field.hero and g.field.hero.lane==0,"reserve before starting")
	g = Siege.new()
	g.start_round()
	g.queue_hero(0)
	g.best_round = 12
	g.select_hero("mage")
	check(g.hero_status == "ready","switch cancels queue")
	g.queue_hero(1)
	g.step(600)
	check(g.hero_status=="queued","wait for selected lane")
	g.step(3000 + STEP)
	check(g.hero_status=="deployed" and g.field.hero.lane == 1,"deploy")
	g.field.damage(g.field.hero, 8)
	var remaining_hp: int = R.UNITS.mage.hp-8
	g.recall()
	g.queue_hero(2)
	check(g.hp == remaining_hp and g.hero_status=="cooldown" and not g.field.hero,"no instant recall")
	g.speed = 4
	for i in 127:
		g.step(STEP)
	check(g.hero_status=="cooldown","8 second cooldown")
	g.step(STEP)
	g.queue_hero(0)
	for i in 150:
		g.step(STEP)
		if g.field.hero:
			break
	check(g.field.hero and g.field.hero.hp==remaining_hp and g.field.hero.lane==0,"redeploy with original HP")
	check(g.field.hero.stats.hp==R.UNITS.mage.hp,"redeployment preserves maximum HP")
	g.field.damage(g.field.hero,30)
	g.queue_hero(1)
	check(g.hero_status=="defeated" and not g.field.hero,"defeated hero locked")
	g.active = false
	g.start_round()
	check(g.hero_status=="ready" and g.hp==R.UNITS.mage.hp,"hero revives next wave")

func _tick(f: Battle, frames: int) -> void:
	for i in frames:
		f.advance(f.now + STEP,STEP)

func _combat() -> void:
	var f := Battle.new()
	f.add("lancer",1,400)
	var a := f.add("monster",1,454)
	var b := f.add("monster",1,498)
	var c := f.add("monster",1,542)
	_tick(f,20)
	check(a.hp==2 and b.hp==2 and c.hp==5, "lancer pierces two")
	f = Battle.new()
	f.add("ninja",1,500)
	for lane in 3:
		f.add("monster",lane,720)
	_tick(f,20)
	check(f.shots.size()==3,"three shuriken")
	_tick(f,20)
	check(f.enemies().all(func(m): return m.hp==(3 if m.lane==1 else 4)),"base stars favor ninja's lane")
	f = Battle.new()
	f.add("necromancer",1,400)
	a = f.add("monster",1,460)
	a.hp = 2
	_tick(f,22)
	check(f.lanes[2].size()==1 and f.lanes[2][0].kind=="undead","necromancer raises in adjacent lane")
	f = Battle.new()
	f.add("swordmaster",1,500).special_at = 0
	for lane in 3:
		f.add("monster",lane,560)
	a = f.add("monster",2,900)
	_tick(f,25)
	check(f.kills==3 and a.hp==5,"iaido limited radius across lanes")
	f = Battle.new()
	f.add("swordmaster",1,500)
	a = f.add("brute",1,560)
	b = f.add("brute",1,604)
	_tick(f,42)
	check(a.hp==3 and b.hp==12,"combo deals 9 to first enemy only")
	f = Battle.new()
	f.add("mage",1,500).special_at = 0
	a = f.add("boss",1,700)
	b = f.add("runner",0,900)
	c = f.add("monster",2,900,4)
	a.start("slam")
	_tick(f,60)
	check(a.elapsed==0 and a.x==700 and a.hp==13,"freeze pauses slam but accepts bolt")
	check(b.frozen_until==STEP+1000 and c.frozen_until==STEP+650,"base freeze checks remaining HP outside the mage lane")
	_tick(f,14)
	check(a.elapsed>0,"resume slam")
	f = Battle.new()
	a = f.add("boss",1,500)
	for lane in 3:
		f.add("soldier",lane,455 if lane==1 else 250)
	_tick(f,47)
	for lane in 3:
		check(f.lanes[lane][-1].hp==4,"slam across lane %d" % lane)
	f = Battle.new()
	f.add("archer",1,300).special_at = 0
	for lane in 3:
		f.add("monster",lane,1000)
	_tick(f,50)
	check(f.shots.size()==21,"rain arrow count")
	_tick(f,50)
	check(f.enemies().all(func(m): return m.hp==4),"rain one damage per target")

func _base_heroes() -> void:
	var g := Siege.new()
	check(g.hp==20,"starting archer has ranged HP")
	for hero in R.HEROES:
		g.best_round = 12
		g.select_hero(hero)
		var base := 30 if hero in ["lancer","swordmaster"] else (25 if hero=="necromancer" else 20)
		check(g.hp==base and R.UNITS[hero].hp==base,"base HP for "+hero)
	var f := Battle.new()
	f.add("lancer",1,500)
	var front := f.add("monster",0,400)
	var rear := f.add("monster",0,505)
	var distant := f.add("monster",2,820)
	_tick(f,20)
	check(front.hp==4 and rear.hp==5 and distant.hp==5,"flank covers one nearby enemy without a main target")
	f = Battle.new()
	f.traits.ranks = {pierce=2,breaker=2}
	f.add("lancer",0,500)
	front = f.add("monster",1,450)
	rear = f.add("monster",1,510)
	distant = f.add("monster",2,500)
	_tick(f,20)
	check(front.hp==2 and rear.hp==2 and distant.hp==5,"rank two flank hits adjacent lane only, without breaker")
	f = Battle.new()
	f.add("necromancer",1,700)
	f.add("monster",1,760).hp = 2
	front = f.add("monster",2,380)
	_tick(f,22)
	var guard = f.lanes[2][-1]
	check(guard.kind=="undead" and guard.x<=front.x-R.CONTACT,"raised ally blocks a more advanced enemy")

func _clear_one(g: Siege) -> void:
	g.plan = [["monster"],[],[]]
	g.start_round()
	var enemy = g.field.lanes[0][0]
	g.field.damage(enemy,enemy.hp)
	g.step(STEP)

func _traits() -> void:
	var seen := []
	var g := Siege.new()
	g.choose_trait("pin")
	check(g.traits.ranks.is_empty() and not g.choosing,"no free trait before victory")
	g.gold = 1700
	for hero in R.HEROES:
		var base_hp: int = R.UNITS[hero].hp
		g.best_round = 12
		g.select_hero(hero)
		_clear_one(g)
		check(g.choosing and g.offers.size()==3 and g.offers==g.traits.TREE[hero],"three choices for "+hero)
		for id in g.offers:
			check(id not in seen and g.traits.NAMES.has(id) and g.traits.description(id,1)!="" and
				g.traits.description(id,1)!=g.traits.description(id,2),"unique branch and upgrade "+id)
			seen.append(id)
		var gold := g.gold
		g.start_round()
		g.select_hero("ninja" if hero!="ninja" else "mage")
		g.queue_hero(0)
		g.select_weapon("wood")
		g.place(0)
		g.upgrade(true)
		g.upgrade(false)
		g.choose_trait("pin" if hero!="archer" else "winter")
		check(not g.active and g.choosing and g.hero_kind==hero and g.hero_lane==-1 and g.gold==gold and
			g.selected=="" and g.traits.points(hero)==0,"choice blocks other actions and wrong hero traits")
		var pick := g.offers[2]
		g.choose_trait(pick)
		g.choose_trait(pick)
		check(not g.choosing and g.gold==gold and g.traits.points(hero)==1 and g.hp==base_hp+5 and
			R.UNITS[hero].hp==base_hp,"one free upgrade without changing base stats for "+hero)
	g.select_hero("archer")
	_clear_one(g)
	g.choose_trait("pin")
	check(g.hp==30 and g.traits.rank("pin")==2,"repeated picks level one branch")
	g.select_hero("mage")
	check(g.hp==25 and g.traits.points("mage")==1,"switched hero uses own ranks")
	g.select_hero("archer")
	g.queue_hero(0)
	g.start_round()
	g.step(700)
	check(g.field.hero.hp==30 and g.field.hero.stats.hp==30,"returning hero retains upgrades on deployment")
	check(g.cycle==9000 and g.field.reinforce("soldier",1).damage==1 and g.field.slots==["",""],
		"hero rewards leave soldiers and wall alone")
	g.select_weapon("wood")
	g.place(0)
	g.upgrade(true)
	g.upgrade(false)
	check(g.gold==460 and g.field.slots[0]=="wood" and g.field.attack_level==1 and g.speed_level==1,
		"wall and soldier upgrades still cost gold")
	g = Siege.new()
	check(g.traits.ranks.is_empty() and g.hp==R.UNITS.archer.hp,"new run starts with base hero")

func _progression() -> void:
	var g := Siege.new()
	g.queue_hero(1)
	g.select_hero("mage")
	check(g.hero_kind=="archer" and g.hero_lane==1,"locked choice preserves reservation")
	check(g.is_unlocked("swordmaster") and not g.is_unlocked("lancer"),"starter roster")
	for hero in ["lancer","mage","ninja","necromancer"]:
		var target: int = R.UNLOCK_AT[hero]
		g.wave = target-1
		g.best_round = g.wave
		check(not g.is_unlocked(hero),"locked before round %d" % target)
		_clear_one(g)
		check(g.unlocked_hero==hero and g.is_unlocked(hero),"unlock on clear "+hero)
		g.choose_trait(g.offers[0])
		g.select_hero(hero)
		check(g.hero_kind==hero and g.unlocked_hero=="","new pick available "+hero)
	g = Siege.new()
	g.best_round = 12
	g.wave = 2
	_clear_one(g)
	check(g.unlocked_hero.is_empty(),"no duplicate unlock")
	for hero in R.HEROES:
		for root in g.traits.TREE[hero]:
			g = Siege.new()
			g.best_round = 12
			g.select_hero(hero)
			var id: String = g.traits.SKILL[root]
			for language in ["ko","en"]:
				check(g.traits.title(id,1,language)!=g.traits.title(id,2,language) and
					g.traits.description(id,1,language)!=g.traits.description(id,2,language) and
					g.traits.description(root,4,language)!="","localized upgrades "+id+language)
			for index in 6:
				_clear_one(g)
				var skill := index in [2,5]
				check((id in g.offers)==skill,"prerequisites for %s at reward %d" % [id,index+1])
				if skill:
					var missing: String = root
					g.choose_trait(missing)
					check(g.choosing and g.traits.points(hero)==index,"cannot take hidden choice "+id)
				Sim.pick(g,id if skill else root)
			check(g.traits.rank(id)==2 and g.traits.points(hero)==6 and
				g.traits.available_skills(hero).is_empty(),"evolution capped "+id)
		# All six eligible cards must be reachable without duplicate choices.
		g.traits.ranks.clear()
		for root in g.traits.TREE[hero]:
			g.traits.ranks[root] = 2
		_clear_one(g)
		var first := g.offers.duplicate()
		var second := g.reserve.duplicate()
		g.redraw()
		g.redraw()
		var pool := first+second
		check(second.size()==3 and g.offers==second and g.reserve.is_empty() and
			pool.all(func(id): return pool.count(id)==1),"one redraw covers six choices "+hero)
		g.choose_trait(first[0])
		check(g.choosing,"replaced card cannot be chosen "+hero)
		g.choose_trait(second[0])
		check(not g.choosing and g.traits.points(hero)==7,"one reward after redraw "+hero)

func _skill_combat() -> void:
	for tier in [1,2]:
		var f := Battle.new()
		f.traits.ranks = {hail=tier,fork=tier,siphon=tier}
		var h := f.add("archer",1,300)
		h.hp = 10
		var a := f.add("runner",1,400)
		var b := f.add("brute",1,444)
		var c := f.add("brute",1,488)
		h.start("shoot",a)
		f._impact(h)
		f.now = 1000
		f._advance_missiles()
		check(h.hp==10+tier and b.hp==9 and c.hp==(9 if tier==2 else 12),"fork arrows and healing")
		b.hp = 6
		f._rain()
		f.now = 2000
		f._advance_missiles()
		check(b.frozen_until==f.now+100*tier,"rain freeze")
		f = Battle.new()
		f.traits.ranks = {parry=tier,impale=tier,skewer=tier}
		h = f.reinforce("lancer",1)
		a = f.add("brute",1,h.x+50)
		b = f.add("brute",0,h.x+50)
		h.start("thrust",a)
		f._impact(h)
		check(a.hp==9-3*tier and b.frozen_until==100*tier,"skewer and flank freeze")
		for i in 2*tier:
			f.damage(h,3,a)
		check(h.hp==30,"parry budget")
		f.remove(h)
		h = f.reinforce("lancer",1)
		f.damage(h,3,a)
		check(h.hp==27,"recall does not refill parry")
		f.begin_round()
		f.damage(h,3,a)
		check(h.hp==27,"new round refills parry")
		f = Battle.new()
		f.traits.ranks = {cleave=1,whirl=tier,revive=tier,shock=tier}
		h = f.add("swordmaster",1,300)
		for j in 4:
			f.add("brute",1,350+44*j)
		h.start("combo")
		f._impact(h)
		check(f.lanes[1][3].hp==9 and f.lanes[1][4].hp==(9 if tier==2 else 12),"expanded cleave")
		a = f.add("brute",0,330)
		h.start("iaido")
		f._impact(h)
		check(a.frozen_until==300*tier,"iaido freeze")
		check(not f.damage(h,100) and h.hp==9*tier and f.damage(h,100),"revive exactly once")
		f = Battle.new()
		f.traits.ranks = {escort=1,guard=tier,drain=tier,legion=tier}
		h = f.reinforce("necromancer",1)
		check(f.lanes[1][1].hp==5+5*tier and f.lanes[1][1].stats.hp==5+5*tier and
			f.lanes[2].size()+f.lanes[0].size()==tier,"escort and other lanes")
		h.hp = 10
		a = f.add("brute",1,h.x+50)
		h.start("claw",a)
		f._impact(h)
		check(h.hp==10+tier,"claw drain on nonlethal hit")
		f.remove(h)
		f.reinforce("necromancer",1)
		check(f.lanes[0].size()+f.lanes[2].size()==tier,"no extra legion on redeployment")
		f = Battle.new()
		f.traits.ranks = {winter=2,blizzard=tier,shatter=1,nova=tier,frost=1,ice=tier}
		h = f.add("mage",1,300)
		h.special_at = 0
		a = f.add("brute",0,400)
		b = f.add("brute",0,530)
		c = f.add("brute",0,570)
		a.hp = 6
		f._special()
		check(a.hp==6-tier and b.hp==12,"blizzard hits only front of other lanes")
		f._launch("mage",h.pos(),a,2)
		f.now = 2000
		f._advance_missiles()
		check(b.hp==11 and c.hp==12-int(tier==2),"splash radius")
		f.damage(h,1,a)
		check(b.frozen_until==2000+tier*500 and a.frozen_until==3000,"ice wall preserves longer freeze")
		f = Battle.new()
		f.traits.ranks = {smoke=tier,mist=tier,venom=tier}
		a = f.add("monster",1,400)
		b = f.add("boss",0,500)
		h = f.reinforce("ninja",1)
		check(a.frozen_until==1500 and b.frozen_until==(1500 if tier==2 else 0),"smoke reach")
		f.remove(h)
		f.now = 2000
		h = f.reinforce("ninja",1)
		check(a.frozen_until==1500,"smoke only on first deployment")
		c = f.add("brute",1,555)
		f._launch("ninja",h.pos(),c,2)
		for enemy in [a,b]:
			enemy.hp = 2+tier
			f._launch("ninja",h.pos(),enemy,2)
		f.now = 3000
		f._advance_missiles()
		check(not a.alive and b.hp==tier and c.frozen_until==3000+tier*75 and b.frozen_until<3000,"venom excludes boss and stars freeze")

func _trait_combat() -> void:
	var f := Battle.new()
	f.traits.ranks = {echo=2,longbow=1,pin=1}
	f.add("archer",1,300).special_at = 0
	var a := f.add("monster",1,1000)
	_tick(f,100)
	check(a.hp==4 and f.shots.size()==21,"first volley precedes echo")
	_tick(f,55)
	check(a.hp==2 and f.shots.is_empty(),"rank two echo hits once for two")
	a = f.add("monster",1,f.hero.x+320)
	_tick(f,50)
	check(a.hp==1 and a.frozen_until>f.now,"longbow extends basic range and pin freezes")
	f = Battle.new()
	f.traits.ranks = {pierce=2,breaker=1,riposte=1}
	f.add("lancer",1,400)
	a = f.add("brute",1,454)
	var b := f.add("monster",1,498)
	var c := f.add("monster",1,542)
	_tick(f,20)
	check(a.hp==7 and b.hp==1 and c.hp==1,"lancer deals extra damage to front and pierces three")
	f.damage(f.hero,1,a)
	check(a.hp==6,"riposte damages the attacker")
	f = Battle.new()
	f.traits.ranks = {arc=2,cleave=1,blood=1}
	f.add("swordmaster",1,500).special_at = 0
	a = f.add("brute",2,660)
	_tick(f,25)
	check(a.hp==7,"wide iaido hits at extended radius with reduced side damage")
	f.clear_field()
	f.add("swordmaster",1,500).hp = 28
	a = f.add("monster",1,560)
	b = f.add("brute",1,604)
	_tick(f,42)
	check(not a.alive and b.hp==9 and f.hero.hp==31,"cleave and healing on combo kill")
	check(f.hero.stats.hp==35,"healing preserves the upgraded maximum HP")
	f = Battle.new()
	f.traits.ranks = {twins=2,harvest=1,escort=1}
	f.reinforce("necromancer",1)
	check(f.lanes[1].size()==2 and f.lanes[1][1].kind=="undead" and f.lanes[1][1].damage==2,"undead escort")
	check(f.hero.damage==2,"first harvest rank leaves the claw at base damage")
	a = f.add("monster",1,R.SPAWN+60)
	a.hp = 2
	_tick(f,22)
	check(not a.alive and f.lanes[0].size()==1 and f.lanes[2].size()==1 and f.lanes[2][0].hp==6 and
		f.lanes[0][0].damage==2,"claw kills still raise stronger twins in both other lanes")
	var raised = f.lanes[2][0]
	f.damage(raised,3)
	check(raised.hp==3 and raised.stats.hp==6 and f.lanes[1][1].stats.hp==5 and R.UNITS.undead.hp==5,
		"raised undead retain their own maximum HP without changing escorts or base stats")
	var candidate := preload("res://tests/tune_case.gd").TrialGame.new({damage=1,ms=2000,claw_every=1})
	var live := Siege.new()
	for g in [candidate,live]:
		g.traits.ranks = {harvest=5}
		g.field.add("necromancer",0,400)
		check(g.field.add("undead",1,400).damage==6,"harvest still improves every undead")
	check(candidate.field.hero.damage==7 and live.field.hero.damage==2,
		"trial can reproduce old harvest without changing live claws")
	check(candidate.field._wall_stats("cannon").cooldown==2000 and live.field._wall_stats("cannon").cooldown==1300
		and R.WALL.cannon.damage==2,"trial cannon is isolated from live wall slots")
	check("Undead" in live.traits.description("harvest",5) and "+5" in live.traits.description("harvest",5),
		"harvest card lists the actual undead bonus")
	f = Battle.new()
	f.traits.ranks = {winter=2,shatter=3,frost=1}
	f.add("mage",1,500).special_at = 0
	a = f.add("brute",1,700)
	b = f.add("brute",2,700)
	c = f.add("brute",1,750)
	_tick(f,70)
	check(a.frozen_until>f.now and b.frozen_until<f.now and a.hp==9 and b.hp==11 and c.hp==8,
		"shatter scales in the bolt lane and deals one damage in the adjacent lane")
	c = f.add("monster",1,542)
	f.damage(f.hero,1,c)
	check(c.frozen_until==f.now+1000,"frost armor freezes attacker")
	f = Battle.new()
	f.traits.ranks = {split=2,ambush=1}
	f.add("ninja",1,500)
	check(f.hero.stats.cooldown==2400,"second split rank keeps base throw interval")
	for lane in 3:
		f.add("brute",lane,720)
		f.add("brute",lane,764)
	_tick(f,45)
	check(f.lanes[0][0].hp==10 and f.lanes[0][1].hp==10 and f.lanes[1][1].hp==8 and
		f.lanes[1][2].hp==7 and f.lanes[2][1].hp==10,"split stars and extra damage in ninja lane")
	var g := Siege.new()
	g.traits.ranks = {vanish=1}
	g.best_round = 12
	g.select_hero("ninja")
	g.queue_hero(0)
	g.start_round()
	g.step(700)
	g.recall()
	check(g.ready_at-g.now==4000 and g.hp==25 and g.traits.recall_ms("mage")==8000,"only ninja recalls faster")

func _advanced_traits() -> void:
	var f := Battle.new()
	f.traits.ranks = {echo=3}
	f.add("archer",1,300).special_at = 0
	var a := f.add("monster",1,1000)
	var b := f.add("monster",2,1000)
	_tick(f,50)
	f.remove(f.hero)
	_tick(f,105)
	check(a.hp==1 and b.hp==2,"third echo rank retains original lane after recall")
	f = Battle.new()
	f.traits.ranks = {pierce=3}
	f.add("lancer",1,400)
	for i in 5:
		f.add("monster",1,454+i*R.GAP)
	_tick(f,20)
	check(f.kills==3 and f.enemies().size()==2,"four-target thrust")
	f = Battle.new()
	f.traits.ranks = {pierce=3,breaker=2}
	f.add("lancer",0,500)
	a = f.add("monster",2,400)
	b = f.add("monster",2,490)
	var distant := f.add("monster",2,820)
	_tick(f,20)
	check(a.hp==2 and b.hp==5 and distant.hp==5,"rank three hits only the closest distant-lane foe for flank damage")
	f = Battle.new()
	f.traits.ranks = {arc=3}
	f.add("swordmaster",1,400).special_at = 0
	a = f.add("brute",1,640)
	_tick(f,25)
	check(a.hp==3,"third iaido rank extends radius and damage")
	f = Battle.new()
	f.traits.ranks = {arc=11}
	f.add("swordmaster",0,400).special_at = 0
	a = f.add("brute",0,550,12)
	b = f.add("brute",1,550,12)
	_tick(f,25)
	check(not a.alive and b.hp==17,"late iaido kills a fresh brute only in the swordmaster's lane")
	f = Battle.new()
	f.traits.ranks = {twins=3}
	f.add("necromancer",1,400)
	f.add("monster",1,460).hp = 2
	_tick(f,22)
	check(f.lanes.all(func(row): return row.any(func(u): return u.kind=="undead" and u.hp==7 and u.stats.hp==7 and u.damage==1)),
		"third rank raises one undead in every lane before the first attack increase")
	check(f.traits.summon_bonus(4)==1 and f.traits.summon_bonus(11)==2,"twins gain damage every four ranks")
	f = Battle.new()
	f.traits.ranks = {winter=3}
	f.add("mage",1,300).special_at = 0
	a = f.add("monster",1,1000,11)
	b = f.add("monster",2,1000,11)
	var runner := f.add("runner",0,1000,11)
	f.damage(b,5)
	f.damage(runner,2)
	_tick(f,1)
	check(a.hp==9 and b.hp==6 and runner.hp==7,"extra freeze damage stays in mage lane")
	check(a.frozen_until==f.now+1500 and b.frozen_until==a.frozen_until and runner.frozen_until==f.now+650,
		"deep freeze lasts longer in the mage lane or at 6 HP, even on a wounded monster")
	f.damage(runner,1)
	check(runner.frozen_until==f.now+650,"later damage does not extend an existing freeze")
	f.hero.special_at = f.now
	_tick(f,1)
	check(runner.frozen_until==f.now+1500,"next cast checks the runner's remaining HP again")
	f = Battle.new()
	f.traits.ranks = {split=3}
	f.add("ninja",1,500)
	for lane in 3:
		for i in 4:
			f.add("monster",lane,720+i*R.GAP)
	_tick(f,20)
	check(f.shots.size()==9,"three stars per lane")
	check(f.hero.stats.cooldown==2125 and R.UNITS.ninja.cooldown==2400,"faster throws leave base ninja intact")
	check(f.hero.ready_at==STEP+136*STEP,"third split rank schedules the next throw after 136 ticks")

func _team_search() -> void:
	const Case = preload("res://tests/team_case.gd")
	const Team = preload("res://tests/team.gd")
	var live := Siege.new()
	var trial := Case.TeamGame.new(12345,{9:[900,1800,625]})
	for g in [live,trial]:
		g.field.now = 500
		g.field.add("archer",1,300)
		g.wave = 9
	check(trial.field.hero.special_at==12845 and live.field.hero.special_at==500+R.UNITS.archer.special,
		"trial period determines the first cast without changing live stats")
	check(trial._enemy_interval_ms(2)==625 and live._enemy_interval_ms(2)==R.ENEMY_INTERVALS[9][2],
		"trial spawn schedule isolated from the live game")
	check(trial.traits.hero_stats("ninja").cooldown==R.UNITS.ninja.cooldown,"trial keeps initial throws")
	trial.traits.ranks = {split=3}
	check(trial.traits.hero_stats("ninja").cooldown==12345,"trial tunes only upgraded throws")
	var batch := Case.new("archer","cross",{},12345,[])
	batch.timing = {9:[900,1800,625]}
	live.wave = 7
	var opening := batch.decision(live,1)
	live.wave = 8
	var changed := batch.decision(live,1)
	batch.timing = {9:[900,1800,750]}
	check(changed!=batch.decision(live,1),"distinct spawn timings cannot share a checkpoint")
	live.wave = 7
	check(opening==batch.decision(live,1),"schedules can share identical opening waves")
	# Use a full matrix of known outcomes to exercise the scoring independently
	# of live combat balance. Losing on wave 11 must not count again on wave 12.
	var runs := []
	for weapon in Team.OPTIONS.weapon:
		for upgrade in Team.OPTIONS.upgrade:
			for branch in Team.OPTIONS.branch:
				for lane in Team.OPTIONS.lane:
					var hp := [12,12,12,12,12,12,12,12,11,9,7,5] if lane!="rush" else [12,12,12,12,12,12,12,12,10,8,0]
					runs.append({id="/".join(["archer",weapon,upgrade,branch,lane]),hp=hp})
	var s := Team.summarize("archer",10000,runs)
	check(s.clears==36 and s.weapons==[12,12,12] and s.damage==[72,108,216,72] and s.defeats==[0,0,18,0],
		"campaign totals include the last hit once")
	check(s.fixed_ok and s.fixed==[2,2] and s.fixed_damage==[4,8,8,8],"fixed strategies counted as a subset")
	runs[0].hp = [12,12,12,12,12,12,12,12,11,6,0]
	check(Team.summarize("archer",10000,runs).fixed_ok,"wave 11 defeat has no invented wave 12")
	check(Team.summarize("archer",10000,runs).wave11_by_weapon==[7,6,6],"wave 11 losses use the second wall slot")
	runs[0].hp = [12,12,12,12,12,12,12,12,11,0]
	check(not Team.summarize("archer",10000,runs).fixed_ok,"fixed builds must reach wave 11")
	runs[1] = runs[0]
	check(Team.summarize("archer",10000,runs).is_empty(),"reject repeated policies")
	var roster := []
	for kind in R.HEROES:
		var member := s.duplicate(true)
		member.hero = kind
		member.schedule = 0
		member.damage = [80,117,131,140]
		roster.append(member)
	check(Team.score(roster).acceptable,"admit a balanced roster")
	roster[0].defeats = [0,0,5,13]
	roster[0].wave11_by_weapon = [1,0,4]
	check(Team.score(roster).acceptable,"allow three more wave 11 defeats than the other weapons combined")
	roster[0].wave11_by_weapon = [0,0,5]
	check(not Team.score(roster).acceptable,"reject five wave 11 defeats on cannon alone")
	roster[0].wave11_by_weapon = [0,5,0]
	check(not Team.score(roster).acceptable,"moving all wave 11 defeats to gun is still a regression")
	roster[0].wave11_by_weapon = [6,5,5]
	roster[0].flawless = 10
	roster[0].defeats = [0,2,16,0]
	check(Team.score(roster).acceptable,"allow both per-hero limits at the boundary")
	roster[0].flawless = 11
	check(not Team.score(roster).acceptable,"reject too many flawless clears for one hero")
	roster[0].flawless = 0
	roster[0].defeats = [0,3,15,0]
	roster[0].wave11_by_weapon = [5,5,5]
	check(not Team.score(roster).acceptable,"reject wave 10 losses concentrated on one hero")
	roster[0].defeats = [0,0,18,0]
	roster[0].wave11_by_weapon = [6,6,6]
	roster[0].early = 54
	check(Team.score(roster).acceptable,"allow one early HP lost per campaign for one hero")
	roster[0].early = 55
	check(not Team.score(roster).acceptable,"reject concentrated early damage below the roster cap")
	for member in roster:
		member.early = 22
	check(not Team.score(roster).acceptable,"reject excess early breaches")
	for member in roster:
		member.early = 0
	for member in roster:
		member.defeats = [0,2,4,12]
		member.wave11_by_weapon = [1,2,1]
	check(Team.score(roster).acceptable,"allow exactly two thirds of late defeats in wave 12")
	roster[0].defeats = [0,2,3,13]
	roster[0].wave11_by_weapon = [1,1,1]
	check(not Team.score(roster).acceptable,"balanced damage can still hide a final wave defeat spike")
	roster[0].defeats = [0,2,4,12]
	roster[0].wave11_by_weapon = [1,2,1]
	roster[0].clears = 30
	check(not Team.score(roster).acceptable,"reject a wider hero gap")
	roster[0].clears = 36
	roster[0].weapon_hp[2] += 100
	check(not Team.score(roster).acceptable,"reject unequal weapon HP even with equal wins")
	roster[0].weapon_hp[2] -= 100
	roster[0].fixed[1] = 0
	check(not Team.score(roster).acceptable,"aggregate wins must not hide a weak fixed weapon")
	roster[0].fixed[1] = 2
	for member in roster:
		member.weapons = [11,12,13]
	check(not Team.score(roster).acceptable,"reject a wider weapon gap")
	for member in roster:
		member.weapons = [12,12,12]
		member.damage = [30,80,145,213]
	check(not Team.score(roster).acceptable,"reject a late damage spike")

func _fast_combat() -> void:
	var live := Battle.new()
	var fast := Battle.new()
	fast.fast_simulation = true
	for f in [live,fast]:
		f.add("monster",1,1000)
		f.add("monster",2,1000)
		f._rain(800,3,1)
	check(live.shots.size()==21 and fast.shots.size()==1,"collapse only the visual rain arrows")
	# The last landing is at 800+628 ms, between tick 91 and tick 92.
	var same := true
	for i in 92:
		_tick(live,1)
		_tick(fast,1)
		for lane in [1,2]:
			var hp: int = live.lanes[lane][0].hp
			if hp!=fast.lanes[lane][0].hp or hp!=(5 if i<91 else lane+1):
				same = false
	check(same and live.shots.is_empty() and fast.shots.is_empty(),"echo rain exact tick and lane bonus")
	check(not live.effects.is_empty() and fast.effects.is_empty(),"only the simulator drops cosmetic effects")
	for f in [live,fast]:
		f.clear_field()
		f.add("soldier",0,500).frozen_until = 5000
		f.add("lancer",0,499)
		f.add("monster",0,600)
		f._move(0,0.5)
		# An enemy behind a player must not block that player's movement.
		f.add("soldier",1,600)
		f.add("monster",1,580)
		f._move(1,0.5)
	check(fast.hero.x>500 and fast.lanes[0][2].x==live.lanes[0][2].x
		and fast.lanes[0][2].x==fast.hero.x+R.CONTACT,"enemy follows the overtaking hero")
	check(fast.lanes[1][0].x==live.lanes[1][0].x and fast.lanes[1][0].x>600,
		"crossed lines fall back to directional targeting")

func _weapons() -> void:
	for kind in R.WEAPONS:
		var f := Battle.new()
		f.slots[0] = kind
		for lane in 3:
			f.add("monster",lane,395 + lane * 15)
		_tick(f,1)
		check(f.shots.size() == (3 if kind=="cannon" else 1),kind+" volley size")
		# Use the measured flight duration of the slowest shot. At 64 Hz
		# the far cannonball can still be in flight after 31 ticks.
		var last_flight := 0.0
		for shot in f.shots:
			last_flight = maxf(last_flight,shot.duration)
		if kind == "cannon":
			_tick(f,ceili(last_flight/STEP)-1)
			check(f.lanes[2][0].hp == 5,"no damage before far cannonball lands")
			_tick(f,1)
		else:
			_tick(f,ceili(last_flight/STEP))
		check(f.lanes[0][0].hp==5-R.WALL[kind].damage,kind+" damage")
		check(f.lanes[2][0].hp==(3 if kind=="cannon" else 5),kind+" targeting")
	var battery := Battle.new()
	battery.slots[0] = "cannon"
	for lane in 3:
		battery.add("brute",lane,420)
	_tick(battery,1)
	var fired: float = battery.last_fired[0]
	_tick(battery,83)
	check(battery.last_fired[0]==fired and battery.enemies().all(func(u): return u.hp==10),
		"cannon deals 2 to all three lanes, still reloading after 1296.875 ms")
	_tick(battery,1)
	check(battery.last_fired[0]==fired+84*STEP,"cannon reloads on first tick at or after 1300 ms")

	# At 64 Hz a 480 ms reload takes 31 ticks and a 1250 ms reload takes 80.
	for kind in ["cross","gun"]:
		var f := Battle.new()
		f.slots[1] = kind
		f.add("brute",2,500)
		var ticks := 31 if kind=="cross" else 80
		_tick(f,ticks)
		check(f.last_fired[1]==STEP,kind+" waits for its full reload")
		_tick(f,1)
		check(f.last_fired[1]==STEP*(ticks+1),kind+" fires on the first ready tick")

func _speed() -> void:
	var g := Siege.new()
	g.start_round()
	g.step(STEP / 2)
	g.speed = 4
	g.step(STEP / 8)
	check(g.now==STEP,"speed change preserves partial game time")
	g.step(STEP)
	check(g.now==5*STEP,"4x runs four combat ticks")
	g.speed = 2
	g.step(STEP)
	check(g.now==7*STEP,"2x runs two combat ticks")
	g = Siege.new()
	g.plan = [["monster"],[],[]]
	g.start_round()
	g.field.damage(g.field.lanes[0][0],5)
	g.speed = 4
	g.step(STEP)
	check(not g.active and g.now==STEP,"stop on the exact clear tick")
	Sim.pick(g,"echo")
	g.start_round()
	g.step(STEP / 8)
	check(g.active and g.now==STEP,"no extra time carried to the next round")

	# Compare the original 1x outcomes, including the exact game time of defeat.
	for speeds in [[1],[2],[4],[1,4,2,4]]:
		g = Siege.new()
		var rounds := []
		for wave in 2:
			g.start_round()
			for frame in 6000:
				if not g.active:
					break
				g.speed = speeds[frame % speeds.size()]
				g.step(STEP)
			rounds.append([g.now,g.field.kills,g.field.passed,g.gold,g.field.castle_hp,g.over])
			if g.choosing:
				Sim.pick(g,"echo")
		check(rounds==[[72015.625,19,8,290,4,false],[123156.25,17,4,460,0,true]],
			"same clear and defeat at speeds %s" % [speeds])
		# Continue from the archer's eighth clear so breaches and gold carry over.
		g = Siege.new()
		g.wave = 8
		g.plan = R.wave_plan(9)
		g.gold = 575
		g.field.slots = ["wood","cross"]
		g.field.attack_level = 2
		g.traits.ranks = {echo=8}
		for expected in [[43625.0,52,3,835,9], [51921.875,51,3,390,6],
				[58859.375,76,5,618,1], [45171.875,55,1,783,0]]:
			if g.gold>=R.ATTACK_COST:
				g.upgrade(true)
			g.queue_hero(1)
			var start := g.now
			g.start_round()
			for frame in 6000:
				if not g.active:
					break
				g.speed = speeds[frame % speeds.size()]
				g.step(STEP)
			var finished := g.over if expected[-1]==0 else g.choosing
			check(finished and [g.now-start,g.field.kills,g.field.passed,g.gold,g.field.castle_hp]==expected,
				"wave %d growth and rewards at speeds %s" % [g.wave,speeds])
			if g.choosing:
				Sim.pick(g,"echo")

func _campaigns() -> void:
	# The same weapon and hero can yield different outcomes by changing lanes.
	for lane in [1,2]:
		var g := Siege.new()
		g.wave = 2
		g.plan = R.wave_plan(3)
		g.select_weapon("wood")
		g.place(0)
		g.speed = 4
		g.queue_hero(lane)
		g.start_round()
		for tick in 5000:
			if not g.active:
				break
			g.step(STEP)
		check(not g.active and g.field.castle_hp==(12 if lane==1 else 9),"archer lane %d on boss wave" % lane)
	# All heroes should reach the end of the first boss wave with their signature.
	for hero in R.HEROES:
		var g := Siege.new()
		g.speed = 4
		g.best_round = 12
		g.select_hero(hero)
		for wave in 3:
			g.start_round()
			g.queue_hero(1)
			for i in 5000:
				if not g.active:
					break
				g.step(STEP)
			var remaining := g.field.enemies().size()
			check(not g.active and g.wave==wave+1 and g.field.spawned==g.scheduled
				and g.field.passed+g.field.kills+remaining==g.scheduled
				and not g.over and g.choosing,
				"%s wave %d outcome" % [hero,wave+1])
			if g.over:
				break
			Sim.pick(g,g.traits.TREE[hero][0])
