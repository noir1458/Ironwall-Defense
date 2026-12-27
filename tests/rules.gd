extends SceneTree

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
	_growth()
	_castle()
	_shop()
	_deployment()
	_combat()
	_base_heroes()
	_traits()
	_trait_combat()
	_advanced_traits()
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
	var ninth := R.wave_plan(9)
	check(ninth[1].count("brute")==6 and ninth[2].count("runner")==20
		and ninth[2][10]=="monster" and ninth[2][21]=="monster","two bottom rushes at wave 9")
	var eleventh := R.wave_plan(11)
	check(eleventh[0].count("runner")==33 and eleventh[1].count("brute")==9
		and eleventh[2].count("monster")==12 and eleventh[2].count("brute")==3,"wave 11 flanks")
	var twelfth := R.wave_plan(12)
	check(twelfth[0].count("brute")==8 and twelfth[0][11]=="monster"
		and twelfth[1][0]=="boss" and twelfth[2].count("runner")==33,"wave 12 lighter middle group")
	var intervals := {
		9:[900.0,1800.0,800.0], 10:[900.0,900.0,1025.0],
		11:[1300.0,1300.0,900.0], 12:[900.0,900.0,1800.0],
	}
	for wave in [8,9,10,11,12,13]:
		var g := Siege.new()
		g.wave = wave-1
		g.plan = R.wave_plan(wave)
		g.start_round()
		check(g.enemy_due==intervals.get(wave,[900.0,900.0,900.0]),
			"initial spawn times in wave %d, got %s" % [wave,g.enemy_due])
	var f := Battle.new()
	check(f.summon("monster",0) and not f.summon("runner",0) and f.summon("runner",1),
		"occupied cave delays only its own lane")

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
	a = f.add("monster",1,R.SPAWN+60)
	a.hp = 3
	_tick(f,22)
	check(not a.alive and f.lanes[0].size()==1 and f.lanes[2].size()==1 and f.lanes[2][0].hp==6 and
		f.lanes[0][0].damage==2,"harvest claws raise stronger twins in both other lanes")
	var raised = f.lanes[2][0]
	f.damage(raised,3)
	check(raised.hp==3 and raised.stats.hp==6 and f.lanes[1][1].stats.hp==5 and R.UNITS.undead.hp==5,
		"raised undead retain their own maximum HP without changing escorts or base stats")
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
		check(f.lanes[2][0].hp==(4 if kind=="cannon" else 5),kind+" targeting")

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
	g.choose_trait("echo")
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
				g.choose_trait("echo")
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
		for expected in [[43984.375,54,1,845,11],[50750.0,51,3,400,8],
				[57875.0,79,2,637,6],[65859.375,81,1,880,5]]:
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
				g.choose_trait("echo")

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
			g.choose_trait(g.traits.TREE[hero][0])
