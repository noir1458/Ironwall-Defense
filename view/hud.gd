extends Control

signal restart_requested

const R = preload("res://game/rules.gd")
const Traits = preload("res://game/traits.gd")
const Letters = preload("res://view/lettering.gd")
const Art = preload("res://view/figures.gd")
const TABS := ["SOLDIER","WALL","HERO","TRAITS"]
const SPEEDS := [1,2,4]
const YELLOW := "f4d36f"
const MINT := "8fe6b0"
const PALE := "e9eff8"
const SILVER := "b8c6ce"
const RED := "ff8d98"
const BRANCH_COLORS := ["8fe9ff", YELLOW, MINT]
const BRANCH_TITLES := ["SIGNATURE", "ATTACK", "SURVIVAL"]
const BASE_SKILLS := {
	"archer": "Arrow rain deals 1 damage to every enemy every %s.",
	"lancer": "Pierce 2 foes. Hit 1 foe per adjacent lane within %d px for 1 damage." % R.FLANK_RANGE,
	"swordmaster": "Every %s, Iaido deals 5 damage to all enemies within 125 px.",
	"necromancer": "Claw kills raise one undead in another lane to block advancing foes.",
	"mage": "Every %%s, freeze foes for 1s in your lane or at %d HP or less. Others freeze for 0.65s." % Traits.LONG_FREEZE_HP,
	"ninja": "Hit one foe per lane. Stars deal 2 damage in your lane and 1 elsewhere."
}
const ENEMY_COLORS := {"monster":"ffc0c8", "runner":"ffe0a3", "brute":"ffb66e", "boss":YELLOW}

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

func _restart() -> void:
	tab = 1
	regions.clear()
	restart_requested.emit()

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
	if game.choosing:
		_trait_draft()
	else:
		_battle_hud()
	mouse_default_cursor_shape = CURSOR_ARROW if hovered.is_empty() else CURSOR_POINTING_HAND

func _battle_hud() -> void:
	_castle_status()
	_text(28,178,"PLAYER  →",14,"8fe9ff",false,true,2)
	_text(1210,178,"←  MONSTER",14,"ff9ba7",true,true,2)
	_panel(Vector2(750,76),Vector2(990,136),"101820","50616d",2,0.96)
	_text(274,31,"CAMP",16,"f2f5f6",false)
	for i in TABS.size():
		var center := Vector2(440+150*i,25)
		_region(TABS[i],center,Vector2(132,28),_switch.bind(i))
		var active: bool = tab == i
		_panel(center,Vector2(132,28),"3d5968" if active else "26333d","7fa6b8" if active else "536671",2 if active else 1)
		var title: String = TABS[i]
		if i == 3:
			title += "  %d" % game.traits.points(game.hero_kind)
		_text(center.x,center.y,title,12,"dce5e9")
	match tab:
		0: _soldiers()
		1: _weapons()
		2: _heroes()
		3: _trait_summary()
	if tab != 3:
		_status()
	for i in 2:
		_slot(i)
	for i in 3:
		_lane(i)
	if game.over:
		_defeat()
	else:
		if not game.active:
			_forecast()
		_controls()
		if tab == 2:
			_preview_base_stats()
		elif tab == 3:
			_preview_ranks()

func _castle_status() -> void:
	var hp: int = game.field.castle_hp
	var color := RED if hp <= R.CASTLE_HP / 3.0 else MINT
	_text(24,27,"ENDLESS SIEGE",21,PALE,false,true,2)
	_text(24,65,"GOLD %d" % game.gold,15,YELLOW,false,true,2)
	_text(156,65,"BEST %d" % game.best_round,14,"8fe9ff",false,true,2)
	_text(24,101,"CASTLE HP",14,PALE,false,true,2)
	_text(191,101,"%d/%d" % [hp, R.CASTLE_HP],14,color,true,true,2)
	var segment := 204.0 / R.CASTLE_HP
	for i in R.CASTLE_HP:
		draw_rect(Rect2(24 + segment*i,117,segment - 2,13),Color(color if i < hp else "102129"))
	for fx in game.field.effects:
		if fx.kind == "breach":
			var t: float = (game.now - fx.born) / fx.duration
			_text(94,fx.pos.y - 32*t,"-%d HP" % fx.damage,15,RED,true,true,3,1.0-t*t)

func _forecast() -> void:
	var wave: int = game.wave + 1
	var total := 0
	var kinds := []
	for row in game.plan:
		total += row.size()
	for kind in ENEMY_COLORS:
		if game.plan.any(func(row): return kind in row):
			kinds.append(kind)
	_text(268,205,"ROUND %d  •  %d INCOMING" % [wave,total],17,PALE,false,true,2)
	_text(600,205,"%dG / KILL" % R.bounty(wave),15,YELLOW,true,true,2)
	var hero: String = game.hero_kind.to_upper()
	var order := "CHOOSE A LANE" if game.hero_lane < 0 else "LANE %d RESERVED" % (game.hero_lane+1)
	_text(872,205,hero + "  →  " + order,14,YELLOW,true,true,2)
	for i in 3:
		var y: int = R.LANES[i]
		var row: Array = game.plan[i]
		var at := Vector2(646,y)
		var size_px := Vector2(756,62)
		var over := _region("plan%d"%i,at,size_px,game.queue_hero.bind(i))
		var queued: bool = game.hero_lane == i
		var border := YELLOW if queued else ("8fe9ff" if over else ("dd7980" if "boss" in row else "54717a"))
		_panel(at,size_px,"353425" if queued else ("233d47" if over else "14262e"),border,2 if queued or over else 1)
		_text(325,y-9,"LANE %d" % (i+1),14,YELLOW if queued else PALE)
		_text(325,y+11,"%d UNITS" % row.size(),11,SILVER)
		draw_line(Vector2(383,y-20),Vector2(383,y+20),Color("49626b"))
		for j in kinds.size():
			var x := 383 + (j+0.5) * 640 / kinds.size()
			var kind: String = kinds[j]
			var count := row.count(kind)
			if not count:
				_text(x,y,"—",15,"5e7680")
				continue
			draw_set_transform(Vector2(x-35,y+3),0,Vector2.ONE*0.82)
			match kind:
				"monster": Art.monster(self)
				"runner": Art.runner(self)
				"brute": Art.brute(self)
				"boss": Art.boss(self)
			draw_set_transform(Vector2.ZERO)
			_text(x+18,y-9,kind.to_upper(),11,ENEMY_COLORS[kind])
			_text(x+18,y+10,"×%d" % count,16,PALE)
	_panel(Vector2(646,519),Vector2(756,66),"101c25","49626b",1,0.94)
	var bonus := R.speed_bonus_percent(wave)
	_text(325,509,"ENEMY SPEED",12,SILVER)
	_text(325,530,"+%d%%" % bonus if bonus else "BASE",15,YELLOW if bonus else PALE)
	draw_line(Vector2(383,498),Vector2(383,540),Color("49626b"))
	for i in kinds.size():
		var kind: String = kinds[i]
		var x := 383 + (i+0.5) * 640 / kinds.size()
		var stats := R.enemy_stats(kind,wave)
		_text(x,501,kind.to_upper(),12,ENEMY_COLORS[kind])
		_text(x,519,"HP %d  •  ATK %d" % [stats.hp,stats.damage],12,PALE)
		_text(x,537,"BREACH  -%d HP" % R.BREACH_DAMAGE[kind],11,SILVER)

func _defeat() -> void:
	regions.clear()
	hovered = ""
	draw_rect(Rect2(0,0,1280,720),Color("071119b8"))
	_panel(Vector2(640,360),Vector2(460,304),"101c25","af626d",2)
	_text(640,247,"CASTLE FALLEN",26,RED)
	_text(640,283,game.round_text(),14,PALE)
	draw_line(Vector2(458,309),Vector2(822,309),Color("3d505c"))
	_text(550,338,"ROUNDS CLEARED",12,SILVER)
	_text(730,338,"BEST ROUND",12,YELLOW)
	_text(550,371,str(game.wave-1),26,PALE)
	_text(730,371,str(game.best_round),26,YELLOW)
	var at := Vector2(640,449)
	var over := _region("restart",at,Vector2(260,48),_restart)
	_panel(at,Vector2(260,48),"3f9567" if over else "2f7650",MINT,2)
	_text(640,449,"RESTART",16,"f2fff7")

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
	_text(1104,25,"HOVER FOR BASE STATS",12,SILVER)
	for i in R.HEROES.size():
		var kind: String = R.HEROES[i]
		var stats: Dictionary = game.traits.hero_stats(kind)
		var chosen: bool = game.hero_kind == kind
		var title := "%s%s HP %d/%d" % ["◆ " if chosen else "",kind.to_upper(),game.hp if chosen else stats.hp,stats.hp]
		var skill: String = game.traits.skill_label(i)
		var detail := "DMG %d  RNG %dpx\nATK %.2f/s  %s" % [stats.damage,roundi(stats.reach),roundf(100000.0/stats.cooldown)/100.0,skill]
		_card(365+132*i,122,title,detail,game.can_select(),chosen,game.select_hero.bind(kind))
		var points: int = game.traits.points(kind)
		if points:
			_text(365+132*i,135,"TRAITS  %d" % points,9,YELLOW)

func _preview_base_stats() -> void:
	for i in R.HEROES.size():
		if not Rect2(304+132*i,63,122,62).has_point(pointer):
			continue
		var kind: String = R.HEROES[i]
		var stats: Dictionary = R.UNITS[kind]
		_panel(Vector2(702,196),Vector2(894,82),"101c25",YELLOW)
		_text(702,178,"%s   •   BASE HP %d   •   DMG %d   •   RANGE %d px   •   COOLDOWN %s" % [
			kind.to_upper(),stats.hp,stats.damage,roundi(stats.reach),R.seconds_label(stats.cooldown)],14,YELLOW)
		var skill: String = BASE_SKILLS[kind]
		if stats.has("special"):
			skill = skill % R.seconds_label(stats.special)
		_text(702,213,skill,14,PALE,true,false)
		return

func _branch_box(i: int) -> Rect2:
	return Rect2(396+i*282,51,270,82)

func _trait_summary() -> void:
	var hero: String = game.hero_kind
	_text(1104,25,"HOVER TO PREVIEW RANKS",12,SILVER)
	_portrait(Vector2(321,81),1.15)
	_text(323,123,hero.to_upper(),13,YELLOW)
	for i in 3:
		var box := _branch_box(i)
		var x := box.get_center().x
		var over := box.has_point(pointer)
		var id: String = game.traits.TREE[hero][i]
		var level: int = game.traits.rank(id)
		var color: String = BRANCH_COLORS[i] if level or over else SILVER
		_panel(box.get_center(),box.size,"1c2d37" if level or over else "14202a",color if level or over else "344552",2 if over else 1)
		var stage := "RANK %d" % level if level else "UNLEARNED"
		_text(x,70,"%s  •  %s" % [game.traits.NAMES[id],stage],13,color)
		_text(x,105,game.traits.description(id,maxi(level,1)),12,PALE if level else "899eaa",true,false)

func _preview_ranks() -> void:
	for i in 3:
		if not _branch_box(i).has_point(pointer):
			continue
		var id: String = game.traits.TREE[game.hero_kind][i]
		var current: int = game.traits.rank(id)
		var color: String = BRANCH_COLORS[i]
		_panel(Vector2(702,196),Vector2(894,82),"101c25",color)
		for j in 3:
			var x := 404 + 298*j
			var level := maxi(1,current-1)+j
			var label := "RANK %d" % level
			if level==current:
				label += "  •  CURRENT"
			elif level==current+1:
				label += "  •  NEXT"
			if j:
				draw_line(Vector2(x-149,167),Vector2(x-149,225),Color("3d505c"))
			_text(x,174,label,12,color if level==current+1 else SILVER)
			_text(x,210,game.traits.description(id,level),12,PALE,true,false)
		return

func _portrait(at: Vector2, zoom: float) -> void:
	draw_set_transform(at,0,Vector2.ONE*zoom)
	match game.hero_kind:
		"archer": Art.archer(self)
		"lancer": Art.lancer(self)
		"swordmaster": Art.swordmaster(self)
		"necromancer": Art.necromancer(self)
		"mage": Art.mage(self)
		"ninja": Art.ninja(self)
	draw_set_transform(Vector2.ZERO)

func _trait_draft() -> void:
	draw_rect(Rect2(0,0,1280,720),Color("071119ce"))
	_text(640,83,game.round_text(),15,MINT)
	_portrait(Vector2(636,140),1.55)
	_text(640,200,"CHOOSE A TRAIT FOR " + game.hero_kind.to_upper(),24)
	for i in 3:
		var id: String = game.offers[i]
		var level: int = game.traits.rank(id)
		var x := 640 + (i-1)*324
		var at := Vector2(x,400)
		var dims := Vector2(298,316)
		var over := _region("trait_"+id,at,dims,game.choose_trait.bind(id))
		var color: String = BRANCH_COLORS[i]
		_panel(at,dims,"1c3340" if over else "101e29",color if over else "4b6472",2 if over else 1)
		draw_rect(Rect2(x-149,242,298,4),Color(color))
		_text(x,271,BRANCH_TITLES[i],12,color)
		_branch_icon(Vector2(x,329),i,Color(color))
		_text(x,391,game.traits.NAMES[id],21,PALE)
		_text(x,442,game.traits.description(id,level+1),14,"d5e1ea",true,false,0,1,6)
		var button := "UPGRADE   %d → %d" % [level,level+1] if level else "LEARN   •   RANK 1"
		_panel(Vector2(x,512),Vector2(248,42),color if over else "192e3b",color)
		_text(x,512,button,14,"10202a" if over else color)
	_text(640,607,"Pick one. Only your %s keeps it for the rest of this run." % game.hero_kind.capitalize(),14,SILVER)

func _branch_icon(at: Vector2, index: int, color: Color) -> void:
	draw_set_transform(at)
	draw_circle(Vector2.ZERO,38,Color(color,0.08),true,-1,true)
	draw_arc(Vector2.ZERO,38,0,TAU,64,Color(color,0.45),1,true)
	match index:
		0:
			# Starburst
			for i in 8:
				var axis := Vector2.UP.rotated(i*PI/4)
				var side := axis.orthogonal()*5
				draw_colored_polygon([axis*(28 if i%2==0 else 18),axis*9+side,axis*5,axis*9-side],color)
		1:
			# Sword
			draw_set_transform(at,PI/4)
			draw_colored_polygon([Vector2(-6,9),Vector2(-6,-16),Vector2(0,-26),Vector2(6,-16),Vector2(6,9)],color)
			draw_line(Vector2(0,-16),Vector2(0,6),Color("152732"),2,true)
			draw_line(Vector2(-14,11),Vector2(14,11),color,4,true)
			draw_line(Vector2(0,11),Vector2(0,25),color,5,true)
		2:
			# Shield
			var shield := [Vector2(0,-22),Vector2(19,-15),Vector2(16,9),Vector2(0,24),Vector2(-16,9),Vector2(-19,-15),Vector2(0,-22)]
			draw_polyline(shield,color,3,true)
			draw_line(Vector2(0,-11),Vector2(0,10),color,5,true)
			draw_line(Vector2(-10,0),Vector2(10,0),color,5,true)
	draw_set_transform(Vector2.ZERO)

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
				hint = "CLICK A LANE\nTO RESERVE YOUR HERO"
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
	var enable: bool = game.can_select()
	var at := Vector2(230,y)
	var over := _region("lane%d"%i,at,Vector2(38,38),game.queue_hero.bind(i),enable)
	var alpha := 1.0 if queued or over else (0.62 if enable else 0.2)
	draw_circle(at,17,Color(Color("6a5930" if queued else "14262e"),alpha*0.62),true,-1,true)
	draw_circle(at,17,Color(Color(YELLOW if queued else "91a7b0"),alpha*0.7),false,2 if queued else 1,true)
	if queued:
		_text(at.x,at.y,"H",15,YELLOW,true,true,2)
	else:
		draw_colored_polygon([at+Vector2(-4,-8),at+Vector2(9,0),at+Vector2(-4,8)],Color(Color("d6e2e7"),alpha*(0.9 if enable else 0.42)))
	if not game.active:
		return
	_panel(Vector2(179,y+27.5),Vector2(38,7),"102a32","6c9eaa",1,0.86)
	draw_rect(Rect2(161,y+25,36*game.progress(i),5),Color(YELLOW if queued else "4cc9f0"))

func _controls() -> void:
	_text(640,582,game.round_text(),15,PALE,true,true,2)
	if not game.active:
		var at := Vector2(640,630)
		var over := _region("start",at,Vector2(260,46),game.start_round)
		_panel(at,Vector2(260,46),"3f9567" if over else "2f7650",MINT,2)
		_text(640,630,"START ROUND %d" % (game.wave+1),15,"f2fff7")
		if game.hero_lane >= 0:
			_text(640,676,"CLICK THE RESERVED LANE AGAIN TO CANCEL",11,SILVER)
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
