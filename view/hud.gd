extends Control

const R = preload("res://game/rules.gd")
const Letters = preload("res://view/lettering.gd")
const TABS := ["SOLDIER","WALL","HERO"]
const SPEEDS := [1,2,4]
const YELLOW := "f4d36f"
const MINT := "8fe6b0"
const PALE := "e9eff8"
const SILVER := "b8c6ce"

var game
var bold := Letters.mono()
var normal := Letters.mono(false)
var tab := 1
var pointer := Vector2(-1,-1)
var regions := []
var hovered := ""

func _ready() -> void:
	z_index = 5
	mouse_exited.connect(func(): pointer = Vector2(-1,-1))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		pointer = event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		pointer = event.position
		for item in regions:
			if item.box.has_point(pointer):
				item.run.call()
				accept_event()
				break

func _switch(next: int) -> void:
	tab = next
	game.message = ""

func _speed(value: int) -> void:
	game.speed = value

func _region(id: String, at: Vector2, size_px: Vector2, callback: Callable, enabled := true) -> bool:
	if not enabled:
		return false
	var box := Rect2(at-size_px/2,size_px)
	regions.append({id=id,box=box,run=callback})
	if box.has_point(pointer):
		hovered = id
		return true
	return false

func _panel(at: Vector2, dimensions: Vector2, fill: String, border: String, width := 1, opacity := 1.0) -> void:
	var box := Rect2(at - dimensions/2, dimensions)
	draw_rect(box,Color(Color(fill),opacity))
	draw_rect(box,Color(Color(border),opacity),false,width)

func _text(x: float, y: float, title: String, px: int, color := PALE, centered := true,
		heavy := true, outline := 0, alpha := 1.0, gap := 3) -> void:
	Letters.text(self,bold if heavy else normal,Vector2(x,y),title,px,Color(Color(color),alpha),centered,outline,gap)

func _draw() -> void:
	if not game:
		return
	regions.clear()
	hovered = ""
	_text(28,48,"ENDLESS\nSIEGE",20,PALE,false,true,3,1.0,7)
	_text(32,115,"GOLD  %d" % game.gold,18,YELLOW,false,true,2)
	_text(28,178,"PLAYER  →",14,"8fe9ff",false,true,2)
	_text(1210,178,"←  MONSTER",14,"ff9ba7",true,true,2)
	_panel(Vector2(750,76),Vector2(990,136),"101820","50616d",2,0.96)
	_text(274,31,"SHOP",16,"f2f5f6",false)
	for i in 3:
		var center := Vector2(440+150*i,25)
		_region(TABS[i],center,Vector2(132,28),_switch.bind(i))
		var active: bool = tab == i
		_panel(center,Vector2(132,28),"3d5968" if active else "26333d","7fa6b8" if active else "536671",2 if active else 1)
		_text(center.x,center.y,TABS[i],12,"dce5e9")
	match tab:
		0: _soldiers()
		1: _weapons()
		2: _heroes()
	_status()
	for i in 2:
		_slot(i)
	for i in 3:
		_lane(i)
	_controls()
	mouse_default_cursor_shape = CURSOR_ARROW if hovered.is_empty() else CURSOR_POINTING_HAND

func _card(x: int, width: int, title: String, detail: String, enable: bool, selected: bool, cb: Callable) -> void:
	var at := Vector2(x,94)
	var dims := Vector2(width,62)
	var over := _region(title,at,dims,cb,enable)
	var opacity := 1.0 if enable or selected else (0.5 if tab==2 else 0.58)
	var bg := "2b3b46" if over else "1c2831"
	var border := "536671"
	if selected:
		bg = ("5d5430" if over else "4b4529") if tab==2 else "355c48"
		border = YELLOW if tab==2 else MINT
	_panel(at,dims,bg,border,2 if selected else 1,opacity)
	var left: int = x - [94,70,55][tab]
	var dim := not enable and tab != 2
	var fg := "fff0ad" if selected and tab==2 else ("7e8a90" if dim else "f0f4f5")
	_text(left,73,title,[12,10,8][tab],fg,false,true,0,opacity)
	_text(left,103,detail,[10,9,7][tab],"6e7a80" if dim else "b9c7cd",false,false,0,opacity,5)

func _weapons() -> void:
	for i in 4:
		var key: String = R.WEAPONS[i]
		var w: Dictionary = R.WALL[key]
		var title := "%s  %dG" % [w.title,w.cost]
		var detail := "DMG %d  RNG %dpx\nATK %.1f/s" % [w.damage,roundi(w.reach),1000.0/w.cooldown]
		if key == "cannon":
			detail += "  3 LANES"
		_card(405+i*170,156,title,detail,game.gold >= w.cost and "" in game.field.slots,
			game.selected == key,game.select_weapon.bind(key))

func _soldiers() -> void:
	var factor: float = game.cycle / 9000
	var level: int = game.field.attack_level
	_card(470,210,"SPAWN SPEED   %dG" % R.SPAWN_COST,
		"LV %d  TIME ×%.3f\nNEXT ×%.3f" % [game.speed_level,factor,factor*0.95],
		game.gold >= R.SPAWN_COST,false,game.upgrade.bind(false))
	_card(700,210,"SOLDIER ATK   %dG" % R.ATTACK_COST,
		"LV %d  DMG %d → %d\nLV 1+  SWOOSH HIT" % [level,1+level,2+level],
		game.gold >= R.ATTACK_COST,false,game.upgrade.bind(true))

func _heroes() -> void:
	for i in 6:
		var kind: String = R.HEROES[i]
		var stats: Dictionary = R.UNITS[kind]
		var chosen: bool = game.hero_kind == kind
		var title := "%s%s HP %d/%d" % ["◆ " if chosen else "",kind.to_upper(),game.hp if chosen else stats.hp,stats.hp]
		var detail := "DMG %d  RNG %dpx\nATK %.2f/s  %s" % [stats.damage,roundi(stats.reach),roundf(100000.0/stats.cooldown)/100.0,R.SKILLS[i]]
		_card(365+132*i,122,title,detail,game.can_select(),chosen,game.select_hero.bind(kind))

func _status() -> void:
	var hint := ""
	var color := SILVER
	var name_tag: String = game.hero_kind.to_upper()
	if game.message:
		hint = game.message
		color = game.ink
	elif tab == 0:
		hint = "UPGRADES APPLY TO\nALL SOLDIERS"
	elif tab == 1:
		if "" not in game.field.slots:
			hint = "BOTH WALL SLOTS\nARE OCCUPIED"
			color = "f1ad75"
		elif game.selected:
			hint = "WEAPON SELECTED\nCLICK AN EMPTY SLOT"
			color = MINT
		else:
			hint = "SELECT A WEAPON\nTHEN CLICK A WALL SLOT"
	else:
		color = MINT
		match game.hero_status:
			"inactive":
				hint = "START A ROUND\nTO DEPLOY HERO"
				color = SILVER
			"ready": hint = name_tag + " READY\nCHOOSE A FIELD LANE"
			"queued":
				hint = "QUEUED FOR LANE %d\nREPLACES NEXT SOLDIER" % (game.hero_lane+1)
				color = YELLOW
			"deployed": hint = "%s • LANE %d\nUSE RETURN BUTTON" % [name_tag,game.hero_lane+1]
			"defeated":
				hint = "HERO DEFEATED\nUNAVAILABLE THIS ROUND"
				color = "ff8d98"
			"cooldown":
				hint = "RETURN COOLDOWN\n%.1fs" % ((game.ready_at-game.now)/1000.0)
				color = YELLOW
	_text(1168,94,hint,10,color,true,false,0,1.0,5)

func _lane(i: int) -> void:
	var y: int = R.LANES[i]
	var queued: bool = game.hero_status=="queued" and game.hero_lane==i
	var enable: bool = game.active and game.can_select()
	var at := Vector2(230,y)
	var over := _region("lane%d"%i,at,Vector2(38,38),game.queue_hero.bind(i),enable)
	var alpha := 1.0 if queued or over else (0.62 if enable else 0.2)
	draw_circle(at,17,Color(Color("6a5930" if queued else "14262e"),alpha*0.62),true,-1,true)
	draw_circle(at,17,Color(Color(YELLOW if queued else "91a7b0"),alpha*0.7),false,2 if queued else 1,true)
	draw_colored_polygon([at+Vector2(-4,-8),at+Vector2(9,0),at+Vector2(-4,8)],Color(Color(YELLOW if queued else "d6e2e7"),alpha*(0.9 if enable else 0.42)))
	_panel(Vector2(179,y+27.5),Vector2(38,7),"102a32","6c9eaa",1,0.86)
	draw_rect(Rect2(161,y+25,36*game.progress(i),5),Color(YELLOW if queued else "4cc9f0"))
	if queued:
		_text(204,y+27,"H",10,YELLOW,true,true,2)

func _controls() -> void:
	_text(640,582,game.round_text(),15,PALE,true,true,2)
	if not game.active:
		var at := Vector2(640,630)
		var over := _region("start",at,Vector2(260,46),game.start_round)
		_panel(at,Vector2(260,46),"3f9567" if over else "2f7650",MINT,2)
		_text(640,630,"START ROUND %d" % (game.wave+1),15,"f2fff7")
	var can_return: bool = game.hero_status=="deployed"
	var alpha := 1.0 if can_return else 0.42
	_region("return",Vector2(112,630),Vector2(176,42),game.recall,can_return)
	_panel(Vector2(112,630),Vector2(176,42),"654b35" if can_return else "26333d","ffcf87" if can_return else "50616d",2 if can_return else 1,alpha)
	_text(112,630,"RETURN HERO",13,"e8f0f3",true,true,0,alpha)
	match game.hero_status:
		"ready": _text(112,598,"HERO READY",11,MINT,true,true,2)
		"defeated": _text(112,598,"HERO DEFEATED",11,"ff8d98",true,true,2)
		"cooldown": _text(112,598,"REDEPLOY IN %ds" % ceili((game.ready_at-game.now)/1000),11,YELLOW,true,true,2)
	_text(1017,630,"SPEED",11,"aebcc3")
	for i in 3:
		var speed: int = SPEEDS[i]
		var at := Vector2(1068+62*i,630)
		_region("speed%d"%speed,at,Vector2(52,36),_speed.bind(speed))
		var selected: bool = game.speed == speed
		_panel(at,Vector2(52,36),"3b7182" if selected else "24343d","8ed5e7" if selected else "51616c",2 if selected else 1)
		_text(at.x,630,"%d×" % speed,13,"e8f0f3")

func _slot(i: int) -> void:
	var key: String = game.field.slots[i]
	var at := Vector2(137,R.SLOT_Y[i])
	var over := _region("slot%d"%i,at,Vector2(44,54),game.place.bind(i))
	var scale_factor := Vector2.ONE * (1.08 if over else 1.0)
	var angle := 0.0
	if key != "":
		var t: float = game.now - game.field.last_fired[i]
		var recoil := sin(PI * clampf(t / {"cannon":170,"gun":130}.get(key,90),0,1))
		if key == "cannon":
			at.x -= 7*recoil
			angle = -0.08*recoil
		else:
			scale_factor.x -= recoil*(0.28 if key=="gun" else 0.18)
	draw_set_transform(at,angle,scale_factor)
	draw_circle(Vector2.ZERO,20,Color("172129eb"),true,-1,true)
	draw_circle(Vector2.ZERO,20,Color("91a2ad" if key=="" else "f4d27b"),false,2,true)
	var ink := Color("91a2ad" if key=="" else R.WALL[key].color)
	match key:
		"":
			draw_line(Vector2(-7,0),Vector2(7,0),ink,2)
			draw_line(Vector2(0,-7),Vector2(0,7),ink,2)
		"wood","cross":
			var bow := [Vector2(-8,-11),Vector2(-12,0),Vector2(-8,11)] if key=="wood" else [Vector2(-12,-9),Vector2(-7,0),Vector2(-12,9)]
			draw_polyline(bow+[bow[0]],ink,3,true)
			if key=="cross":
				draw_line(Vector2(-2,-7),Vector2(5,7),ink,3,true)
			draw_line(Vector2(-8,0),Vector2(12,0),ink,3,true)
			draw_colored_polygon([Vector2(13,0),Vector2(6,-4),Vector2(6,4)],ink)
		"gun":
			draw_line(Vector2(-13,-2),Vector2(13,-2),ink,3)
			draw_line(Vector2(-10,2),Vector2(9,2),ink,3)
			draw_polyline([Vector2(-12,-2),Vector2(-7,8),Vector2(1,8),Vector2(4,2)],ink,3,true)
			draw_rect(Rect2(12,-4,4,4),ink)
		"cannon":
			for x in [-7,7]:
				draw_circle(Vector2(x,8),6,Color("46505a"))
			draw_line(Vector2(-10,1),Vector2(14,-5),ink,6,true)
			draw_circle(Vector2(-3,1),8,Color("252d33"))
			draw_rect(Rect2(10,-8,7,6),ink)
	_text(0,28,key.to_upper() if key!="" else ("SLOT %d" % (i+1)),9,"d9e5e8",true,true,2)
	draw_set_transform(Vector2.ZERO)
