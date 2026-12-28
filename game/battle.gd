extends RefCounted

const R = preload("res://game/rules.gd")
const Fighter = preload("res://game/fighter.gd")
const Motion = preload("res://game/motion.gd")
const Traits = preload("res://game/traits.gd")

signal killed
signal hero_hp_changed(hp: int)

var now := 0.0
# Only the batch simulator opts in. Attack timings and missile arrivals still tick.
var fast_simulation := false
var traits := Traits.new()
var lanes := [[], [], []]
var hero: Fighter
var raise_offset := 1
var attack_level := 0
var castle_hp := R.CASTLE_HP
var kills := 0
var passed := 0
var spawned := 0
var shots: Array = []
var effects: Array = []
var slots := ["", ""]
var last_fired := [-10000.0, -10000.0]

var _deployed := false
var _blocked := 0
var _revived := false
var cover_used := 0
# Guard points are shared. The lane limit counts enemies, even on a two-point block.
var guarded_enemies: Array[int] = [0,0,0]

func begin_round() -> void:
	_deployed = false
	_blocked = 0
	_revived = false
	cover_used = 0
	guarded_enemies.fill(0)

func _freeze(unit: Fighter, duration: int) -> void:
	if duration>0:
		unit.frozen_until = maxf(unit.frozen_until,now+duration)

func _heal(unit: Fighter, amount: int) -> void:
	if amount>0 and unit and unit.alive and unit.hp<unit.stats.hp:
		unit.hp = mini(unit.stats.hp,unit.hp+amount)
		hero_hp_changed.emit(unit.hp)

func add(kind: String, lane: int, x: float, wave := 1) -> Fighter:
	var unit := Fighter.new(kind, lane, x, now, wave)
	if unit.enemy:
		spawned += 1
	elif unit.hero:
		hero = unit
		unit.stats = traits.hero_stats(kind)
		unit.special_at = now + unit.stats.get("special",0)
		unit.hp = unit.stats.hp
		unit.damage = unit.stats.damage
	elif kind == "undead":
		unit.damage += traits.rank("harvest")
	elif kind == "soldier":
		unit.damage += attack_level
	lanes[lane].append(unit)
	return unit

func reinforce(kind: String, lane: int) -> Fighter:
	var x := R.SPAWN
	for other in lanes[lane]:
		if other.enemy:
			x = minf(x, other.x - R.CONTACT)
		elif not other.hero and kind in ["soldier","undead"]:
			x = minf(x, other.x - R.GAP)
	var unit := add(kind,lane,x)
	if kind == "necromancer" and traits.rank("escort"):
		var guard := reinforce("undead",lane)
		if traits.rank("guard"):
			guard.stats = guard.stats.duplicate()
			guard.stats.hp += traits.power("guard")
			guard.hp = guard.stats.hp
		guard.x = minf(guard.x,x - R.GAP)
		effect("soul", unit.pos(), 360, {end=guard.pos()})
	if unit.hero and not _deployed:
		_deployed = true
		if kind=="necromancer":
			for i in traits.power("legion"):
				var ally := reinforce("undead",(lane+i+1)%3)
				effect("soul",unit.pos(),360,{end=ally.pos()})
		elif kind=="ninja" and traits.rank("smoke"):
			for enemy in enemies():
				if enemy.lane==lane or traits.power("smoke")==2:
					_freeze(enemy,1500)
			effect("frost",unit.pos(),420)
	return unit

func summon(kind: String, lane: int, wave := 1) -> bool:
	for unit in lanes[lane]:
		if unit.enemy and R.CAVE - unit.x < R.GAP:
			return false
	var enemy := add(kind, lane, R.CAVE, wave)
	if kind == "boss":
		enemy.start("enter")
	return true

func clear_field() -> void:
	for row in lanes:
		for unit in row.duplicate():
			remove(unit)
	shots.clear()
	effects.clear()

func remove(unit: Fighter) -> void:
	unit.alive = false
	lanes[unit.lane].erase(unit)
	if unit == hero:
		hero = null

func damage(unit: Fighter, amount: int, attacker: Fighter = null) -> bool:
	if not unit or not unit.alive:
		return false
	if unit.kind=="lancer" and _blocked<traits.power("parry"):
		_blocked += 1
		effect("flank",unit.pos(),200,{end=unit.pos()+Vector2(0,-25)})
		return false
	unit.hp = maxi(0, unit.hp - amount)
	if unit.kind=="swordmaster" and unit.hp==0 and not _revived and traits.rank("revive"):
		_revived = true
		unit.hp = ceili(unit.stats.hp*traits.power("revive")/100.0)
		effect("soul",unit.pos(),360,{end=unit.pos()+Vector2(0,-30)})
	unit.hit_at = now
	if unit.hero:
		hero_hp_changed.emit(unit.hp)
		if attacker and attacker.alive:
			if unit.kind=="lancer" and traits.rank("riposte"):
				damage(attacker,1)
			elif unit.kind=="mage" and traits.rank("frost"):
				_freeze(attacker,1000)
				if traits.rank("ice"):
					for other in lanes[attacker.lane]:
						if other.enemy:
							_freeze(other,traits.power("ice"))
	if unit.hp > 0:
		return false
	effect("death", unit.pos(), Motion.duration("die"), {"unit":unit})
	remove(unit)
	if unit.enemy:
		kills += 1
		killed.emit()
	return true

func effect(kind: String, where: Vector2, duration: float, extra := {}) -> void:
	if fast_simulation:
		return
	var fx := {kind=kind, pos=where, born=now, duration=duration}
	fx.merge(extra)
	effects.append(fx)

func enemies() -> Array:
	var result := []
	for row in lanes:
		for unit in row:
			if unit.enemy:
				result.append(unit)
	return result

func _closest(unit: Fighter) -> Fighter:
	var target: Fighter
	var distance := INF
	for other: Fighter in lanes[unit.lane]:
		if unit.enemy == other.enemy:
			continue
		var d: float = (unit.x - other.x) if unit.enemy else (other.x - unit.x)
		if d >= 0 and d < distance:
			target = other
			distance = d
	return target

func _in_reach(unit: Fighter) -> Fighter:
	var other := _closest(unit)
	return other if other and absf(other.x - unit.x) <= unit.stats.reach else null

func _slam_victims(boss: Fighter) -> Array:
	var victims := []
	for row in lanes:
		var front: Fighter
		for ally in row:
			if not ally.enemy and ally.x <= boss.x and (not front or ally.x > front.x):
				front = ally
		if front:
			victims.append(front)
	return victims

func _ninja_targets(ninja: Fighter) -> Array:
	var victims := []
	for row in lanes:
		var targets := []
		for other in row:
			if other.enemy and ninja.pos().distance_squared_to(other.pos()) <= ninja.stats.reach ** 2:
				targets.append(other)
		targets.sort_custom(func(a,b): return absf(ninja.x-a.x) < absf(ninja.x-b.x))
		victims.append_array(targets.slice(0,traits.stars_per_lane(traits.rank("split"))))
	return victims

func _flank_targets(lancer: Fighter) -> Array:
	var victims := []
	var level := traits.rank("pierce")
	for lane in lanes.size():
		var count := traits.flank_targets(level,absi(lane-lancer.lane))
		if count==0:
			continue
		var targets := []
		for foe in lanes[lane]:
			if foe.enemy and absf(foe.x-lancer.x)<=R.FLANK_RANGE:
				targets.append(foe)
		# Prioritize enemies closest to the castle, even if they passed the rider.
		targets.sort_custom(func(a,b): return a.x < b.x)
		victims.append_array(targets.slice(0,count))
	return victims

func _crescent(unit: Fighter) -> Array:
	var radius := traits.arc_radius(traits.rank("arc"))
	return enemies().filter(func(other): return other.pos().distance_squared_to(unit.pos()) <= radius * radius)

func _raise_undead(corpse: Fighter, lane: int) -> void:
	var x := minf(corpse.x, R.HOLD)
	# A different lane's front may already be closer to the castle than the corpse.
	for foe in lanes[lane]:
		if foe.enemy:
			x = minf(x, foe.x-R.CONTACT)
	var blockers: Array = lanes[lane].filter(func(u): return not u.hero)
	blockers.sort_custom(func(a, b): return a.x > b.x)
	for blocker in blockers:
		var gap := R.CONTACT if blocker.enemy else R.GAP
		if absf(x - blocker.x) < gap:
			x = blocker.x - gap
	var ally := add("undead", lane, x)
	ally.stats = ally.stats.duplicate()
	ally.stats.hp = traits.summon_hp(traits.rank("twins"))
	ally.hp = ally.stats.hp
	ally.damage += traits.summon_bonus(traits.rank("twins"))
	effect("soul", corpse.pos(), 360, {end=ally.pos() + Vector2(0,-8)})

func _special() -> void:
	if not hero or now < hero.special_at or not hero.stats.has("special"):
		return
	match hero.kind:
		"mage":
			var targets := enemies()
			if targets.is_empty():
				return
			var winter := traits.rank("winter")
			var blizzard := traits.power("blizzard")
			var fronts := {}
			for other in targets:
				var duration := traits.freeze_ms(winter,other.lane==hero.lane,other)
				other.frozen_until = maxf(other.frozen_until,now+duration)
				if winter > 1 and other.lane == hero.lane:
					damage(other,winter-1)
				elif blizzard and other.lane!=hero.lane:
					if not fronts.has(other.lane) or other.x<fronts[other.lane].x:
						fronts[other.lane] = other
			for front in fronts.values():
				if front.hp<=Traits.LONG_FREEZE_HP:
					damage(front,blizzard)
			effect("frost", hero.pos(), 420)
		"archer":
			if not hero.action.is_empty() or enemies().is_empty():
				return
			hero.start("rain")
		"swordmaster":
			if not hero.action.is_empty() or _crescent(hero).is_empty():
				return
			hero.start("iaido")
	hero.special_at = now + hero.stats.special

func _attack(unit: Fighter) -> void:
	if unit.action != "" or now < unit.ready_at or unit.frozen_until > now:
		return
	var target: Fighter
	match unit.kind:
		"boss":
			for candidate in _slam_victims(unit):
				if not target or candidate.x > target.x:
					target = candidate
			if target and unit.x - target.x > unit.stats.reach:
				return
		"lancer":
			target = _in_reach(unit)
			if not target:
				var flanks := _flank_targets(unit)
				if not flanks.is_empty():
					target = flanks[0]
		"ninja":
			var options := _ninja_targets(unit)
			if not options.is_empty():
				target = options[0]
		_:
			target = _in_reach(unit)
	if not target:
		return
	var swing := unit.kind == "soldier" and attack_level > 0
	unit.start("swoosh" if swing else unit.stats.attack, target)
	if unit.hero:
		unit.ready_at = now + unit.stats.cooldown

func _impact(unit: Fighter) -> void:
	var victim: Fighter = unit.target.get_ref() if unit.target else null
	match unit.action:
		"jump", "swoosh":
			damage(victim, unit.damage,unit)
		"slam":
			effect("slam", unit.pos(), 260)
			for ally in _slam_victims(unit):
				damage(ally, unit.damage,unit)
		"shoot":
			if victim and victim.alive:
				var offset_y := -6 if unit.kind == "mage" else -2
				var origin := unit.pos()+Vector2(12,offset_y)
				_launch(unit.kind, origin, victim, unit.damage)
				if unit.kind=="archer" and traits.rank("fork"):
					var rear := []
					for other in lanes[unit.lane]:
						if other.enemy and other.x>victim.x and other.x-unit.x<=unit.stats.reach:
							rear.append(other)
					rear.sort_custom(func(a,b): return a.x<b.x)
					for other in rear.slice(0,traits.power("fork")):
						_launch("archer",origin,other,unit.damage)
		"throw":
			var last_lane := -1
			var split := traits.rank("split")
			for other in _ninja_targets(unit):
				var amount := unit.damage
				if other.lane == unit.lane:
					amount += 2*traits.rank("ambush")
					if last_lane == other.lane:
						amount += split-1
				elif not split:
					amount = 1
				_launch("ninja", unit.pos() + Vector2(8, -3), other, amount)
				last_lane = other.lane
		"thrust":
			var pierce := traits.rank("pierce")
			for other in _flank_targets(unit):
				effect("flank",unit.pos()+Vector2(6,-7),200,{end=other.pos()})
				if other.kind in ["brute","boss"]:
					_freeze(other,traits.power("impale"))
				damage(other,traits.flank_damage(pierce))
			_melee(unit,traits.thrust_targets(pierce),2*traits.rank("breaker"),unit.damage+maxi(0,pierce-1))
		"combo":
			var cleave := traits.rank("cleave")
			if _melee(unit,maxi(2,traits.power("whirl")) if cleave else 1,0,3*cleave) and traits.rank("blood"):
				unit.hp = mini(unit.stats.hp,unit.hp+3)
				hero_hp_changed.emit(unit.hp)
		"claw":
			var front := _in_reach(unit)
			if front:
				_heal(unit,traits.power("drain"))
			if damage(front,unit.damage):
				var twins := traits.rank("twins")
				if twins:
					for lane in 3:
						if lane != front.lane or twins>=3:
							_raise_undead(front,lane)
				else:
					_raise_undead(front,(front.lane + raise_offset) % 3)
					raise_offset = 3 - raise_offset
		"iaido":
			var arc := traits.rank("arc")
			for other in _crescent(unit):
				effect("slash", other.pos(), 650)
				_freeze(other,traits.power("shock"))
				damage(other,traits.arc_damage(arc,other.lane==unit.lane))
		"rain":
			var start := unit.pos() + Vector2(14, -10)
			shots.append({kind="signal", start=start, end=Vector2(start.x,166), born=now, duration=360, lane=unit.lane})

func _melee(unit: Fighter, count: int, bonus: int, rear_damage: int) -> bool:
	var front := _in_reach(unit)
	if not front:
		return false
	var targets := []
	if count > 1:
		for other in lanes[unit.lane]:
			var gap: float = other.x - front.x
			if other.enemy and other != front and gap >= 0 and gap <= (count-1+0.35)*R.GAP:
				targets.append(other)
		targets.sort_custom(func(a,b): return a.x < b.x)
	if unit.kind=="lancer" and front.kind in ["brute","boss"]:
		bonus += traits.power("skewer")
	var killed_any := damage(front,unit.damage+bonus)
	for other in targets.slice(0,count-1):
		if damage(other,rear_damage):
			killed_any = true
	return killed_any

func _advance_action(unit: Fighter, dt: float) -> void:
	if unit.action.is_empty() or unit.frozen_until > now:
		return
	# Phaser chains initialize each new tween on its first render tick.
	if unit.pending:
		unit.pending = false
		return
	var end_time: float = Motion.KEYS[unit.action][unit.frame][0]
	unit.elapsed = minf(unit.elapsed + dt, end_time)
	if unit.elapsed == end_time:
		unit.frame += 1
		unit.pending = true
	if not unit.impacted and unit.elapsed >= Motion.IMPACT.get(unit.action, INF):
		unit.impacted = true
		_impact(unit)
	if unit.elapsed >= Motion.duration(unit.action):
		if not unit.hero and unit.action != "enter":
			var enraged := unit.kind == "boss" and unit.hp <= 5
			unit.ready_at = now + unit.stats.cooldown * (0.65 if enraged else 1.0)
		unit.action = ""
		unit.target = null

func _launch(kind: String, start: Vector2, target: Fighter, amount: int) -> void:
	var dest := target.pos()
	if kind == "mage":
		dest.y -= 5
	elif kind == "ninja":
		dest.y -= 4
	var cfg: Dictionary = R.MISSILES[kind]
	var ms := clampf(start.distance_to(dest) * 1000 / cfg.speed, cfg.minimum, cfg.maximum)
	var shot := {kind=kind, start=start, end=dest, born=now, duration=ms, target=target, damage=amount}
	if kind=="ninja" and hero:
		shot.throw_lane = hero.lane
	shots.append(shot)

func _rain(delay := 0.0, amount := 1, lane := -1) -> void:
	# Share a counter so the entire volley inflicts only one hit per living target.
	# Keep the firing lane even if the archer is recalled before the arrows land.
	var volley := {remaining=21,damage=mini(amount,2),lane=lane,bonus=maxi(0,amount-2)}
	var last_hit := now
	for i in 21:
		var born := now + delay + (i%7)*34
		var duration := 360 + (i%4)*32
		if fast_simulation:
			last_hit = maxf(last_hit,born+duration)
			continue
		var x := 175 + (i * 149) % 973
		var dest := Vector2(x, R.LANES[i % 3] - 20 + (i * 23) % 41)
		shots.append({kind="rain", start=Vector2(x,174-(i%4)*15), end=dest,
			born=born, duration=duration, volley=volley, angle=-0.1 + (i%3)*0.1})
	# The volley does damage once, when the last arrow lands.
	if fast_simulation:
		volley.remaining = 1
		shots.append({kind="rain",end=Vector2.ZERO,born=last_hit,duration=0,volley=volley})

func _advance_missiles() -> void:
	if shots.is_empty():
		return
	for p in shots.duplicate():
		if now < p.born + p.duration:
			continue
		shots.erase(p)
		match p.kind:
			"signal":
				_rain()
				if traits.rank("echo"):
					_rain(800,traits.rank("echo"),p.lane)
			"rain":
				effect("drop", p.end, 130)
				p.volley.remaining -= 1
				if p.volley.remaining == 0:
					for enemy in enemies():
						if enemy.hp<=Traits.LONG_FREEZE_HP:
							_freeze(enemy,traits.power("hail"))
						damage(enemy,p.volley.damage + (p.volley.bonus if enemy.lane==p.volley.lane else 0))
			_:
				if p.kind == "cannon":
					effect("blast", p.end, 180)
				if p.kind=="archer" and p.target.alive and traits.rank("pin"):
					p.target.frozen_until = maxf(p.target.frozen_until,now+800)
				if p.kind=="mage" and traits.rank("shatter"):
					var radius := maxi(100,traits.power("nova"))
					effect("frost",p.end,260)
					for other in enemies():
						if other != p.target and other.pos().distance_squared_to(p.end)<=radius*radius:
							damage(other,traits.shatter_damage(traits.rank("shatter"),other.lane==p.target.lane))
				if p.kind=="ninja" and p.target.alive:
					if p.get("throw_lane",-1)==p.target.lane:
						_freeze(p.target,traits.power("mist"))
					if p.target.kind!="boss" and p.target.hp-p.damage<=traits.power("venom"):
						p.damage = maxi(p.damage,p.target.hp)
				if damage(p.target,p.damage) and p.kind=="archer" and hero and hero.kind=="archer":
					_heal(hero,traits.power("siphon"))

func _wall_stats(kind: String) -> Dictionary:
	return R.WALL[kind]

func _fire_wall(index: int) -> void:
	var kind: String = slots[index]
	if kind.is_empty():
		return
	var weapon := _wall_stats(kind)
	if now - last_fired[index] < weapon.cooldown:
		return
	var targets := []
	var nearest: Fighter
	for row in lanes:
		var front: Fighter
		for unit in row:
			if unit.enemy and unit.x >= 137 and unit.x - 137 <= weapon.reach:
				if not front or unit.x < front.x:
					front = unit
		if front:
			targets.append(front)
			if not nearest or front.x < nearest.x:
				nearest = front
	if not nearest:
		return
	last_fired[index] = now
	var y: int = R.SLOT_Y[index]
	if kind == "cannon":
		effect("muzzle", Vector2(158,y-5), 130)
		for target in targets:
			_launch(kind, Vector2(154,y-5), target, weapon.damage)
	else:
		if kind == "gun":
			effect("flash", Vector2(154,y), 90)
		_launch(kind, Vector2(149,y), nearest, weapon.damage)

func _move(lane: int, seconds: float) -> void:
	var players := []
	var monsters := []
	for unit: Fighter in lanes[lane]:
		if unit.enemy:
			monsters.append(unit)
		else:
			players.append(unit)
	if players.size()>1:
		players.sort_custom(func(a,b): return a.x > b.x)
	if monsters.size()>1:
		monsters.sort_custom(func(a,b): return a.x < b.x)
	# Until the lines cross, everyone on one side faces the same nearest opponent.
	# Allies move first. A hero can overtake a soldier, so track the new front.
	var front: Fighter = null if monsters.is_empty() else monsters[0]
	var ordered: bool = fast_simulation and (not front or players.is_empty() or players[0].x<=front.x)
	for side in [players, monsters]:
		var ahead: Fighter
		var next_front: Fighter
		for unit: Fighter in side:
			var stopped: bool = unit.action != "" or unit.frozen_until > now
			var other := front if ordered or stopped else _closest(unit)
			if not stopped and (not other or absf(unit.x - other.x) > unit.stats.reach):
				var distance: float = unit.stats.speed * seconds
				if unit.enemy:
					var limit := ahead.x + R.GAP if ahead else -INF
					if other:
						limit = maxf(limit, other.x + R.CONTACT)
					unit.x = maxf(unit.x - distance, limit)
				else:
					var limit := R.HOLD
					if not unit.hero and ahead:
						limit = minf(limit, ahead.x - R.GAP)
					if other:
						limit = minf(limit, other.x - R.CONTACT)
					unit.x = minf(unit.x + distance, limit)
			if not unit.hero:
				ahead = unit
			if ordered and not unit.enemy and (not next_front or unit.x>next_front.x):
				next_front = unit
		front = next_front

func cover_left(kind: String) -> int:
	return maxi(0,traits.cover_limit(kind)-cover_used)

func _guard_points(unit: Fighter, damage_due: int) -> int:
	if not hero or hero.lane==unit.lane or hero.hp<=Traits.COVER_COST:
		return 0
	if guarded_enemies[unit.lane]>=Traits.COVER_PER_LANE:
		return 0
	var available := mini(cover_left(hero.kind),Traits.COVER_PER_ENEMY)
	var affordable := floori(float(hero.hp-1)/Traits.COVER_COST)
	return mini(damage_due,mini(available,affordable))

func _breach(unit: Fighter) -> void:
	passed += 1
	var loss: int = R.BREACH_DAMAGE[unit.kind]
	var points := _guard_points(unit,loss)
	if points>0:
		# Paying HP is not an attack. It cannot proc retaliation, parry or revival.
		cover_used += points
		guarded_enemies[unit.lane] += 1
		hero.hp -= Traits.COVER_COST*points
		hero_hp_changed.emit(hero.hp)
		loss -= points
		effect("cover",unit.pos(),1100,{source=hero.pos(),points=points})
	if loss>0:
		castle_hp = maxi(0,castle_hp-loss)
		effect("breach",unit.pos(),1400,{damage=loss})
	remove(unit)

func advance(time: float, dt: float) -> void:
	now = time
	if not effects.is_empty():
		effects = effects.filter(func(fx): return now < fx.born + fx.duration)
	_advance_missiles()
	for row in lanes:
		for unit: Fighter in row.duplicate():
			if unit.alive and not unit.action.is_empty():
				_advance_action(unit, dt)
	_special()
	for i in 3:
		for unit: Fighter in lanes[i].duplicate():
			if unit.enemy and unit.x <= R.EXIT:
				_breach(unit)
				if castle_hp == 0:
					return
			else:
				_attack(unit)
		_move(i, dt / 1000.0)
	for index in 2:
		_fire_wall(index)
