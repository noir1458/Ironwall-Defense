extends Node2D

const Letters = preload("res://view/lettering.gd")
var label_font := Letters.ui(false)
const R = preload("res://game/rules.gd")
const Art = preload("res://view/figures.gd")

var language := "en"

func _draw() -> void:
	draw_rect(Rect2(0,0,1280,720), Color("17351f"))
	draw_rect(Rect2(0,155,1280,400), Color("234f2d"))
	for i in 72:
		var pos := Vector2(16 + i*173 % 1248,168 + i*89 % 400)
		for offset in [Vector2(-2,-5), Vector2(3,-4)]:
			draw_line(pos, pos+offset, Color("2f64386b"))
	for i in 3:
		var y: int = R.LANES[i]
		draw_rect(Rect2(145,y-32,1033,64), Color("2f64386b" if i == 1 else "376b3c6b"))
		for dy in [-32,32]:
			draw_line(Vector2(155,y+dy),Vector2(1168,y+dy),Color("c3d6ad38"))
		draw_line(Vector2(155,y),Vector2(1168,y),Color("94b484b3"))
		Letters.text(self,label_font,Vector2(640,y-24),("%d번 줄" if language=="ko" else "LANE %d") % (i+1),10,Color("c6dbba"))
	_castle()
	_cave()

func _castle() -> void:
	var dark := Color("3d4a5a")
	var stone := Color("77879a")
	var light := Color("a8b4c0")
	draw_colored_polygon(Art.oval(Vector2(78,472),122,24),Color("10251957"))
	draw_rect(Rect2(28,292,104,168),dark)
	draw_rect(Rect2(39,306,82,154),stone)
	for x in [20,104]:
		draw_rect(Rect2(x,270,36,190),stone)
	for x in [20,38,104,122]:
		draw_rect(Rect2(x,256,14,25),light)
	for x in [45,67,89,111]:
		draw_rect(Rect2(x,291,14,22),light)
	for y in [406,444]:
		draw_circle(Vector2(80,y),16,dark)
	draw_rect(Rect2(63,406,34,38),dark)
	draw_rect(Rect2(31,325,12,25),dark)
	draw_rect(Rect2(117,325,12,25),dark)
	draw_rect(Rect2(74,338,12,24),dark)
	draw_line(Vector2(80,256),Vector2(80,226),light,3)
	draw_colored_polygon([Vector2(82,228),Vector2(82,247),Vector2(106,237)],Color("4cc9f0"))

func _cave() -> void:
	draw_colored_polygon(Art.oval(Vector2(1204,470),132,25),Color("10251957"))
	for part in [[1216,358,88],[1162,384,58],[1175,316,49],[1252,404,54]]:
		draw_circle(Vector2(part[0],part[1]),part[2],Color("4c443e"),true,-1,true)
	for part in [[1171,318,28],[1232,307,32],[1249,393,27]]:
		draw_circle(Vector2(part[0],part[1]),part[2],Color("71665bd1"),true,-1,true)
	draw_colored_polygon(Art.oval(Vector2(1176,390),82,128),Color("151413"))
	draw_colored_polygon(Art.oval(Vector2(1168,401),56,104),Color("080908"))
