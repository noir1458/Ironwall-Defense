extends RefCounted

const R = preload("res://game/rules.gd")
const Fighter = preload("res://game/fighter.gd")
const Motion = preload("res://game/motion.gd")

signal killed
signal hero_damaged(hp: int)

var now := 0.0
var lanes := [[], [], []]
var hero: Fighter
var raise_offset := 1
var attack_level := 0
var kills := 0
var passed := 0
var spawned := 0
var shots: Array = []
var effects: Array = []
var slots := ["", ""]
var last_fired := [-10000.0, -10000.0]

func add(kind: String, lane: int, x: float) -> Fighter:
	var unit := Fighter.new(kind, lane, x, now)
	if unit.enemy:
		spawned += 1
	elif unit.hero:
		hero = unit
	elif kind == "soldier":
		unit.damage += attack_level
	lanes[lane].append(unit)
	return unit

func reinforce(kind: String, lane: int) -> Fighter:
	var x := R.SPAWN
	for other in lanes[lane]:
		if other.enemy:
			x = minf(x, other.x - R.CONTACT)
		elif not other.hero and kind == "soldier":
			x = minf(x, other.x - R.GAP)
	return add(kind, lane, x)

func summon_group(kind: String) -> bool:
	for row in lanes:
		for unit in row:
			if unit.enemy and R.CAVE - unit.x < R.GAP:
				return false
	for lane in 3:
		add(kind, lane, R.CAVE)
	return true

func reset_wave(boss: bool) -> void:
	for row in lanes:
		for unit in row.duplicate():
			if not unit.enemy:
				remove(unit)
	kills = 0
	passed = 0
	spawned = 0
	if boss:
		add("boss", 1, R.CAVE).start("enter")

func remove(unit: Fighter) -> void:
	unit.alive = false
	lanes[unit.lane].erase(unit)
	if unit == hero:
		hero = null

func damage(unit: Fighter, amount: int) -> bool:
	if not unit or not unit.alive:
		return false
	unit.hp = maxi(0, unit.hp - amount)
	unit.hit_at = now
	if unit.hero:
		hero_damaged.emit(unit.hp)
	if unit.hp > 0:
		return false
	effect("death", unit.pos(), Motion.duration("die"), {"unit":unit})
	remove(unit)
	if unit.enemy:
		kills += 1
		killed.emit()
	return true

func effect(kind: String, where: Vector2, duration: float, extra := {}) -> void:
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
	for other in lanes[unit.lane]:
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
		var closest: Fighter
		var best := INF
		for other in row:
			if other.enemy:
				var d := ninja.pos().distance_squared_to(other.pos())
				if d < best and d <= ninja.stats.reach ** 2:
					closest = other
					best = d
		if closest:
			victims.append(closest)
	return victims

func _crescent(unit: Fighter) -> Array:
	return enemies().filter(func(other): return other.pos().distance_squared_to(unit.pos()) <= 125 * 125)

func _raise_undead(corpse: Fighter) -> void:
	var lane := (corpse.lane + raise_offset) % 3
	raise_offset = 3 - raise_offset
	var x := minf(corpse.x, R.HOLD)
	var blockers: Array = lanes[lane].filter(func(u): return not u.hero)
	blockers.sort_custom(func(a, b): return a.x > b.x)
	for blocker in blockers:
		var gap := R.CONTACT if blocker.enemy else R.GAP
		if absf(x - blocker.x) < gap:
			x = blocker.x - gap
	var ally := add("undead", lane, x)
	effect("soul", corpse.pos(), 360, {end=ally.pos() + Vector2(0,-8)})

func _special() -> void:
	if not hero or now < hero.special_at or not hero.stats.has("special"):
		return
	match hero.kind:
		"mage":
			var targets := enemies()
			if targets.is_empty():
				return
			for other in targets:
				other.frozen_until = now + 1000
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
			damage(victim, unit.damage)
		"slam":
			effect("slam", unit.pos(), 260)
			for ally in _slam_victims(unit):
				damage(ally, unit.damage)
		"shoot":
			if victim and victim.alive:
				var offset_y := -6 if unit.kind == "mage" else -2
				_launch(unit.kind, unit.pos() + Vector2(12, offset_y), victim, unit.damage)
		"throw":
			for other in _ninja_targets(unit):
				_launch("ninja", unit.pos() + Vector2(8, -3), other, unit.damage)
		"thrust":
			var front := _in_reach(unit)
			if front:
				var next: Fighter
				for other in lanes[unit.lane]:
					if other.enemy and other != front and other.x >= front.x and other.x <= front.x + 1.35 * R.GAP:
						if not next or other.x < next.x:
							next = other
				damage(front, unit.damage)
				damage(next, unit.damage)
		"combo", "claw":
			var front := _in_reach(unit)
			if damage(front, unit.damage) and unit.action == "claw":
				_raise_undead(front)
		"iaido":
			for other in _crescent(unit):
				effect("slash", other.pos(), 650)
				damage(other, 5)
		"rain":
			var start := unit.pos() + Vector2(14, -10)
			shots.append({kind="signal", start=start, end=Vector2(start.x,166), born=now, duration=360})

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
	shots.append({kind=kind, start=start, end=dest, born=now, duration=ms, target=target, damage=amount})

func _rain() -> void:
	# Share a counter so the entire volley inflicts only one hit per living target.
	var volley := {remaining=21}
	for i in 21:
		var x := 175 + (i * 149) % 973
		var dest := Vector2(x, R.LANES[i % 3] - 20 + (i * 23) % 41)
		shots.append({kind="rain", start=Vector2(x,174-(i%4)*15), end=dest,
			born=now + (i%7)*34, duration=360 + (i%4)*32, volley=volley, angle=-0.1 + (i%3)*0.1})

func _advance_missiles() -> void:
	for p in shots.duplicate():
		if now < p.born + p.duration:
			continue
		shots.erase(p)
		match p.kind:
			"signal":
				_rain()
			"rain":
				effect("drop", p.end, 130)
				p.volley.remaining -= 1
				if p.volley.remaining == 0:
					for enemy in enemies():
						damage(enemy, 1)
			_:
				if p.kind == "cannon":
					effect("blast", p.end, 180)
				damage(p.target, p.damage)

func _fire_wall(index: int) -> void:
	var kind: String = slots[index]
	if kind.is_empty():
		return
	var weapon: Dictionary = R.WALL[kind]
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
	var players: Array = lanes[lane].filter(func(u): return not u.enemy)
	var monsters: Array = lanes[lane].filter(func(u): return u.enemy)
	players.sort_custom(func(a,b): return a.x > b.x)
	monsters.sort_custom(func(a,b): return a.x < b.x)
	for side in [players, monsters]:
		var ahead: Fighter
		for unit in side:
			var other := _closest(unit)
			var stopped: bool = unit.action != "" or unit.frozen_until > now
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

func advance(time: float, dt: float) -> void:
	now = time
	effects = effects.filter(func(fx): return now < fx.born + fx.duration)
	_advance_missiles()
	for row in lanes:
		for unit in row.duplicate():
			if unit.alive:
				_advance_action(unit, dt)
	_special()
	for i in 3:
		for unit in lanes[i].duplicate():
			if unit.enemy and unit.x <= R.EXIT:
				passed += 1
				remove(unit)
			else:
				_attack(unit)
		_move(i, dt / 1000.0)
	for index in 2:
		_fire_wall(index)
