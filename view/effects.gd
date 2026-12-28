extends Node2D

const R = preload("res://game/rules.gd")
var field

func _draw() -> void:
	if not field:
		return
	for p in field.shots:
		var t: float = (field.now-p.born)/p.duration
		if t >= 0:
			_projectile(p,t)
	for fx in field.effects:
		if fx.kind != "death":
			_effect(fx,(field.now-fx.born)/fx.duration)

func _projectile(p: Dictionary, t: float) -> void:
	var start: Vector2 = p.start
	var dest: Vector2 = p.end
	var at := start.lerp(dest,t)
	var angle := start.angle_to_point(dest)
	draw_set_transform(at,angle)
	match p.kind:
		"wood","cross","archer":
			var ink := Color("ffdf7f" if p.kind=="archer" else R.WALL[p.kind].color)
			draw_line(Vector2(-10,0),Vector2(7,0),ink,3,true)
			draw_colored_polygon([Vector2(10,0),Vector2(3,-4),Vector2(3,4)],ink)
		"gun":
			draw_line(Vector2(-9,0),Vector2.ZERO,Color("ffb45fb3"),2,true)
			draw_circle(Vector2(3,0),3,Color("ffe0a3"))
		"cannon":
			at.y -= sin(t * PI)*95
			draw_set_transform(at,t*8)
			draw_circle(Vector2.ZERO,6,Color("15191c"))
			draw_circle(Vector2.ZERO,6,Color("f29b49"),false,2,true)
			draw_circle(Vector2(-2,-2),2,Color("ffdda0b3"))
		"mage":
			draw_set_transform(at,t*TAU)
			draw_circle(Vector2.ZERO,10,Color("75d9ff4d"))
			draw_circle(Vector2.ZERO,5,Color("e6fbff"))
			draw_line(Vector2(-17,0),Vector2(-7,0),Color("75d9ffd9"),2,true)
		"ninja":
			draw_circle(Vector2.ZERO,14,Color("8c9aaa38"))
			for i in 4:
				draw_set_transform(at,t*PI*5+i*PI/2)
				draw_colored_polygon([Vector2(0,-12),Vector2(4,-2),Vector2(-3,-4)],Color("e8eef5"))
			draw_circle(Vector2.ZERO,5,Color("ffffffcc"),false,1,true)
			draw_circle(Vector2.ZERO,2.6,Color("111722"))
		"signal":
			draw_set_transform(start.lerp(dest,t*t*t),0,Vector2.ONE*(0.75+0.6*t))
			draw_line(Vector2(0,18),Vector2(0,-18),Color("ffdf7f"),6)
			draw_colored_polygon([Vector2(0,-31),Vector2(-10,-16),Vector2(10,-16)],Color("ffdf7f"))
			for x in [-8,8]:
				draw_line(Vector2(0,12),Vector2(x,20),Color("f2efe0"),3,true)
		"rain":
			draw_set_transform(start.lerp(dest,t*t),p.angle)
			draw_line(Vector2(0,-13),Vector2(0,9),Color(0.95,0.94,0.88,t),3,true)
			var head := Color(Color("ffdf7f"),t)
			draw_colored_polygon([Vector2(0,17),Vector2(-5,8),Vector2(5,8)],head)
			for x in [-5,5]:
				draw_line(Vector2(0,-9),Vector2(x,-15),head,2,true)

func _effect(fx: Dictionary, t: float) -> void:
	draw_set_transform(fx.pos)
	var gold := Color(Color("ffdf7f"), 1-t)
	match fx.kind:
		"cover":
			var tint := Color(Color("72e5c1"),1-t)
			draw_set_transform(fx.pos+Vector2(34,-14*t))
			var shield := PackedVector2Array([Vector2(0,-17),Vector2(14,-12),Vector2(11,7),Vector2(0,17),Vector2(-11,7),Vector2(-14,-12),Vector2(0,-17)])
			draw_colored_polygon(shield,Color(Color("164544"),1-t))
			draw_polyline(shield,tint,2,true)
			draw_line(Vector2(0,-8),Vector2(0,8),tint,3,true)
			draw_line(Vector2(-7,-2),Vector2(7,-2),tint,3,true)
		"flank":
			var tip: Vector2 = fx.end - fx.pos
			draw_line(tip*t,tip,Color(gold,0.55*(1-t)),3,true)
			draw_set_transform(fx.end,tip.angle())
			draw_colored_polygon([Vector2(8,0),Vector2(-7,-5),Vector2(-7,5)],gold)
		"flash","muzzle":
			var large: bool = fx.kind == "muzzle"
			draw_set_transform(fx.pos,0,Vector2.ONE*(1+t*0.75))
			draw_circle(Vector2.ZERO,8 if large else 5,gold)
			draw_colored_polygon([Vector2(0,-8),Vector2(27 if large else 18,0),Vector2(0,8)],Color(1,0.6,0.27,1-t))
		"blast","slash","frost":
			var frost: bool = fx.kind == "frost"
			var radius := (25 if frost else 11) * (1 + t*0.45)
			var tint := Color(Color("f29b49" if fx.kind == "blast" else "7ff7ff"),1-t)
			draw_circle(Vector2.ZERO,radius,tint,false,4,true)
			for i in 8:
				var v := Vector2.from_angle(i*PI/4)
				draw_line(v*(radius-4),v*(radius+9),tint,2,true)
		"drop":
			draw_line(Vector2(-7,0),Vector2(7,0),gold,2)
			draw_line(Vector2(0,-4),Vector2(0,4),gold,2)
		"soul":
			draw_set_transform(fx.pos.lerp(fx.end,(1-cos(PI*t))*0.5),0,Vector2.ONE*(1-0.45*t))
			draw_circle(Vector2.ZERO,11,Color("8dff7847"))
			draw_circle(Vector2.ZERO,6,Color("8dff78"))
			for x in [-2,2]:
				draw_circle(Vector2(x,-1),1.5,Color("17351f"))
		"slam":
			var k := 1-pow(1-t,3)
			draw_set_transform(fx.pos+Vector2(0,13),0,Vector2(1+11*k,1+2.5*k))
			draw_circle(Vector2.ZERO,12,Color(1,0.3,0.36,0.2*(1-t)))
			draw_circle(Vector2.ZERO,12,gold,false,3,true)
			draw_set_transform(fx.pos+Vector2(0,11-18*t),0,Vector2(1+0.45*t,1+0.3*t))
			for i in 12:
				var dust := Color("d6ad73" if i%2==0 else "8c674b")
				draw_circle(Vector2(-38+i*7,2+i%3*4),3+i%3,Color(dust,0.72*(1-t)))
