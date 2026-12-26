extends Node2D

const Art = preload("res://view/figures.gd")
const Motion = preload("res://game/motion.gd")
const Letters = preload("res://view/lettering.gd")
const HP_Y := {"boss":-50, "brute":-45, "lancer":-38, "swordmaster":-36, "ninja":-30, "necromancer":-30}
var unit
var font: Font
var now: float
var death: float
var idle := 0.0

func refresh(time: float, dying: float) -> void:
	position = unit.pos()
	if time >= unit.frozen_until:
		idle = time - unit.born_at
	now = time
	death = dying
	queue_redraw()

func _draw() -> void:
	var ninja: bool = unit.kind == "ninja"
	var move: String = "die" if death >= 0 else unit.action
	var t: float = death if death >= 0 else unit.elapsed
	var pulse := (1.0 - cos(PI * idle / (145 if ninja else 620))) / 2.0
	var stretch := (0.055 if ninja else 0.035) * pulse
	var pose := [Vector2.ZERO, Vector2(1+stretch,1-stretch), 0.0, 1.0]
	if move != "":
		pose = Motion.pose(move,t)
	elif ninja:
		pose[0].y = -2 * pulse
		pose[2] = -0.08 * pulse
	var hit: float = now - unit.hit_at
	if hit < 228 and death < 0:
		pose[0].x += 5 * absf(sin(PI*hit/76))
		if hit < 76:
			pose[3] *= 1 - 0.45*sin(PI*hit/76)
	modulate.a = clampf(pose[3],0,1)
	var width: float = {"lancer":50, "brute":42}.get(unit.kind,30.6)
	draw_colored_polygon(Art.oval(Vector2(0,17),width * clampf(1.0+pose[0].y/60,0.55,1.3),10 if width>40 else 8),Color("07140b47"))
	if ninja:
		var tail := (1 - cos(PI*idle/110)) / 2.0
		var base := Transform2D(pose[2],pose[1],0,pose[0])
		var flap := Transform2D(0.09*tail, Vector2(1+0.24*tail,1-0.12*tail),0,Vector2(-3*tail,tail))
		if move == "throw":
			flap = Transform2D(-0.13,Vector2(1.38,0.82),0,Vector2(-6,0))
		draw_set_transform_matrix(base*flap)
		Art.bandana(self)
	draw_set_transform(pose[0],pose[2],pose[1])
	match unit.kind:
		"soldier": Art.soldier(self)
		"monster": Art.monster(self)
		"runner": Art.runner(self)
		"brute": Art.brute(self)
		"undead": Art.undead(self)
		"archer": Art.archer(self)
		"lancer": Art.lancer(self)
		"swordmaster": Art.swordmaster(self)
		"necromancer": Art.necromancer(self)
		"mage": Art.mage(self)
		"ninja": Art.ninja(self)
		"boss":
			Art.boss(self)
			draw_polyline(Art.oval(Vector2.ZERO,58,66),Color("ffd36fb8"),2,true)
			if unit.hp <= 5 and death < 0:
				var radius := 27 + sin(idle / 80) * 3
				draw_circle(Vector2.ZERO,radius,Color("ff342fb8"),false,3,true)
				for i in 8:
					var dir := Vector2.from_angle(i * TAU / 8)
					draw_line(dir*(radius-3),dir*(radius+5),Color("ff8a5294"),2,true)
	_attack_art(move, t)
	Letters.text(self,font,Vector2(0,HP_Y.get(unit.kind,-35)),str(unit.hp),13,Color("e9eff8"),true,3)
	draw_set_transform(Vector2.ZERO)
	if death < 0 and unit.frozen_until > now:
		draw_colored_polygon(Art.oval(Vector2(0,-3),44,52),Color("75d9ff33"))
		for dir in [Vector2(14,24),Vector2(-14,24),Vector2(22,0)]:
			draw_line(Vector2(0,-3)-dir,Vector2(0,-3)+dir,Color("e6fbffdc"),2,true)

func _attack_art(move: String, t: float) -> void:
	match move:
		"enter":
			draw_circle(Vector2.ZERO, 12 + 64 * t/720, Color("ffd36faa"), false, 4,true)
		"swoosh":
			if t >= 77 and t < 193:
				var a := -0.82 + 1.6 * (t-77)/116
				draw_arc(Vector2.ZERO,27,-1.9+a,0.82+a,20,Color("ffdfa0"),4,true)
				draw_colored_polygon([Vector2(18,20).rotated(a),Vector2(9,19).rotated(a),Vector2(16,11).rotated(a)],Color("ffdfa0"))
		"thrust":
			if t >= 115 and t < 275:
				draw_line(Vector2(23,-7),Vector2(56,-7),Color("ffefad"),3,true)
				for h in [-11,-3]:
					draw_line(Vector2(18,h),Vector2(48,h),Color("ffffffbb"))
				draw_colored_polygon([Vector2(61,-7),Vector2(52,-13),Vector2(52,-1)],Color("ffefad"))
		"claw":
			if t >= 105 and t < 315:
				for i in 3:
					draw_arc(Vector2(11+4*i,-4+4*i),24,-1.12,0.7,16,Color("b7ff75e0"),4 if i==1 else 3,true)
		"combo","iaido":
			var special := move == "iaido"
			var times := [180,215,245] if special else [105,240,375]
			for i in 3:
				if t < times[i] or (special and t-times[i] > 110):
					continue
				var center := Vector2(6+i*2,0)
				var a: float = [-1.5,-0.55,-1.15][i]
				var b: float = [0.35,1.25,0.85][i]
				draw_arc(center,26+i*2,a,b,24,Color("7ff7ff38"),7,true)
				draw_arc(center,26+i*2,a,b,24,Color("f2ffffeb"),2,true)
			if special and t >= 185 and t <= 365:
				draw_arc(Vector2.ZERO,42,-2.35,0.82,30,Color("7ff7ff66"),12,true)
				draw_arc(Vector2.ZERO,45,-2.35,0.82,30,Color("f4ffff"),2,true)
			var since: float = t - (250 if special else 455)
			if since >= 0 and since < 162:
				var p := Vector2(29,0)
				draw_circle(p,15,Color("7ff7ff57"))
				for i in 8:
					var dir := Vector2.from_angle(i*PI/4)
					draw_line(p+dir*8,p+dir*24,Color("f2ffffeb"),3,true)
