extends SceneTree

const Siege = preload("res://game/siege.gd")
const Battle = preload("res://game/battle.gd")
const R = preload("res://game/rules.gd")
const STEP := 1000.0 / 64
var errors := 0
var checks := 0

func check(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		push_error(what)
		errors += 1

func _initialize() -> void:
	_waves()
	_shop()
	_deployment()
	_combat()
	_weapons()
	_campaigns()
	print("RULES checks=", checks, " errors=",errors)
	quit(int(errors > 0))

func _waves() -> void:
	for i in [1,2,3,4,5,6,8,9,10,11]:
		var g := Siege.new()
		g.wave = i - 1
		g.start_round()
		var count := 27 if i <= 5 else (54 if i <= 10 else 81)
		check(g.scheduled == count + int(i%3==0),"wave %d size" % i)
		check(g.field.spawned == int(i%3==0),"wave %d boss" % i)
	check(R.group_kind(1,2)=="monster" and R.group_kind(2,2)=="runner","runner threshold")
	check(R.group_kind(3,8)=="brute" and R.group_kind(5,1)=="runner","dense runners and brute")
	check(R.group_kind(7,4)=="monster" and R.group_kind(8,13)=="brute","second brute in each set")
	var f := Battle.new()
	check(f.summon_group("monster") and not f.summon_group("monster"),"occupied cave delays wave")
	var g := Siege.new()
	g.start_round()
	for i in 9:
		g.step(1000)
		for m in g.field.enemies():
			m.x = R.EXIT
		g.step(STEP)
	check(g.field.passed == 27 and g.gold == 100 and not g.active,"no bounty for escapes, clear still allowed")
	g.start_round()
	check(g.field.lanes == [[],[],[]],"clear soldiers on new wave")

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
	g.start_round()
	g.queue_hero(0)
	g.select_hero("mage")
	check(g.hero_status == "ready","switch cancels queue")
	g.queue_hero(1)
	g.step(600)
	check(g.hero_status=="queued","wait for selected lane")
	g.step(3000)
	check(g.hero_status=="deployed" and g.field.hero.lane == 1,"deploy")
	g.field.damage(g.field.hero, 8)
	g.recall()
	g.queue_hero(2)
	check(g.hp == 22 and g.hero_status=="cooldown" and not g.field.hero,"no instant recall")
	for i in 127:
		g.step(4*STEP)
	check(g.hero_status=="cooldown","8 second cooldown")
	g.step(4*STEP)
	g.queue_hero(0)
	for i in 150:
		g.step(4*STEP)
		if g.field.hero:
			break
	check(g.field.hero and g.field.hero.hp==22 and g.field.hero.lane==0,"redeploy with original HP")
	g.field.damage(g.field.hero,30)
	g.queue_hero(1)
	check(g.hero_status=="defeated" and not g.field.hero,"defeated hero locked")
	g.active = false
	g.start_round()
	check(g.hero_status=="ready" and g.hp==30,"hero revives next wave")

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
	check(f.enemies().all(func(m): return m.hp==3),"shuriken hits")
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
	a.start("slam")
	_tick(f,60)
	check(a.elapsed==0 and a.x==700 and a.hp==13,"freeze pauses slam but accepts bolt")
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

func _campaigns() -> void:
	for hero in R.HEROES:
		var g := Siege.new()
		g.select_hero(hero)
		for wave in 3:
			g.start_round()
			g.queue_hero(1)
			for i in 5000:
				if not g.active:
					break
				g.step(STEP*4)
			check(not g.active and g.field.spawned==g.scheduled and g.field.passed+g.field.kills==g.scheduled,
				"%s wave %d completes" % [hero,wave+1])
