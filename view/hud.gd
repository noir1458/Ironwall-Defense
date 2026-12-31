extends Control

signal restart_requested
signal language_requested(language: String)

const R = preload("res://game/rules.gd")
const Traits = preload("res://game/traits.gd")
const Letters = preload("res://view/lettering.gd")
const Art = preload("res://view/figures.gd")
const TABS := ["Soldiers","Wall","Heroes","Traits"]
const KO_TABS := ["병사","성벽","영웅","특성"]
const SPEEDS := [1,2,4]
const YELLOW := "ffda83"
const MINT := "72e5c1"
const PALE := "f1f6f7"
const SILVER := "aec3cc"
const RED := "ff929a"
const BASE := "101e2a"
const EDGE := "385160"
const SKY := "90d6f7"
const BRANCH_COLORS := [SKY, YELLOW, MINT]
const BRANCH_TITLES := ["Signature", "Attack", "Survival"]
const KO_BRANCH := ["고유 기술","공격","생존"]
const KO_BASE := {
	"archer":"화살비가 %s초마다 모든 적에게 피해를 1 줍니다.",
	"lancer":"정면 2명 관통. 가로 거리 200 이내 인접 줄마다 1명에게 피해를 1 줍니다.",
	"swordmaster":"%s초마다 발도로 반경 125 안의 모든 적에게 피해를 5 줍니다.",
	"necromancer":"발톱으로 처치하면 다른 줄에 언데드를 소환해 적을 막습니다.",
	"mage":"%s초마다 자기 줄 또는 체력 6 이하의 적을 1초, 나머지는 0.65초간 얼립니다.",
	"ninja":"줄마다 1명씩 표창을 던집니다. 자기 줄에는 피해 2, 다른 줄에는 피해 1을 줍니다."
}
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
var game_title := String(ProjectSettings.get_setting("application/config/name")).to_upper()
var bold := Letters.ui()
var normal := Letters.ui(false)
var tab := 1
var pointer := Vector2(-1,-1)
var regions := []
var hovered := ""
var show_tree := false
var styles := {}

func _t(en: String, ko: String) -> String:
	return game.say(en,ko)

func _name(kind: String) -> String:
	return game.title_for(kind)

func _title(id: String, level := 1) -> String:
	return game.traits.title(id,level,game.language)

func _desc(id: String, level: int) -> String:
	return game.traits.description(id,level,game.language)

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

func _panel(at: Vector2, dimensions: Vector2, fill: String, border: String, width := 1, opacity := 1.0, radius := 10) -> void:
	var key := [fill,border,width,opacity,radius]
	if not styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = Color(Color(fill),opacity)
		style.border_color = Color(Color(border),opacity)
		style.set_border_width_all(width)
		style.set_corner_radius_all(radius)
		styles[key] = style
	draw_style_box(styles[key],Rect2(at-dimensions/2,dimensions))

func _text(x: float, y: float, title: String, px: int, color := PALE, centered := true,
		heavy := true, outline := 0, alpha := 1.0, gap := 3, limit := 0) -> void:
	var font := bold if heavy else normal
	if limit:
		for line in title.split("\n"):
			var w := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
			if w>limit:
				px = maxi(9,floori(px*limit/w))
	Letters.text(self,font,Vector2(x,y),title,px,Color(Color(color),alpha),centered,outline,gap)

func _button(id: String, at: Vector2, dims: Vector2, title: String, callback: Callable, color := MINT, filled := false, enabled := true) -> void:
	var over := _region(id,at,dims,callback,enabled)
	var ink := color if enabled else "6b8391"
	var bright := over or (enabled and filled)
	var bg := ("a4f4d7" if over and filled else ink) if bright else "1c3040"
	_panel(at+Vector2(0,3),dims,"0a141d","0a141d",0)
	_panel(at,dims,bg,ink if enabled else EDGE)
	_text(at.x,at.y,title,17 if filled else 14,BASE if bright else ink)

func _language() -> void:
	_panel(Vector2(1184,28),Vector2(156,34),"0c1823",EDGE,1,1,17)
	for i in 2:
		var at := Vector2(1146+76*i,28)
		var lang := "ko" if i==0 else "en"
		var active: bool = game.language==lang
		var over := _region(lang,at,Vector2(76,32),language_requested.emit.bind(lang))
		if active or over:
			_panel(at,Vector2(74,28),"315460" if active else "203746",EDGE,0,1,14)
		_text(at.x,at.y,"한국어" if i==0 else "English",13,MINT if active else SILVER)

func _draw() -> void:
	if not game:
		return
	regions.clear()
	hovered = ""
	if show_tree:
		_tree()
	elif game.choosing:
		_trait_draft()
	else:
		_battle_hud()
	_language()
	mouse_default_cursor_shape = CURSOR_ARROW if hovered.is_empty() else CURSOR_POINTING_HAND

func _battle_hud() -> void:
	draw_rect(Rect2(0,0,1280,155),Color(BASE))
	draw_rect(Rect2(0,152,1280,3),Color("315460"))
	draw_line(Vector2(250,16),Vector2(250,138),Color(EDGE),2)
	_castle_status()
	_text(25,177,_t("Castle","아군 성벽"),14,SKY,false,true,2)
	_text(1210,177,_t("Enemy camp","적 기지"),14,"ffb0ad",true,true,2)
	_text(304,28,_t("Camp","주둔지"),15,SILVER)
	for i in TABS.size():
		var center := Vector2(440+150*i,28)
		var over := _region(TABS[i],center,Vector2(144,38),_switch.bind(i))
		var active := tab==i
		if active or over:
			_panel(center,Vector2(144,36),"1c403f" if active else "223847",MINT if active else EDGE)
		var title: String = _t(TABS[i],KO_TABS[i])
		if i==3:
			title += "   %d" % game.traits.points(game.hero_kind)
		_text(center.x,center.y,title,16,MINT if active else PALE)
	match tab:
		0: _soldiers()
		1: _weapons()
		2: _heroes()
		3: _trait_summary()
	if tab!=3:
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
		if tab==2:
			_preview_base_stats()
		elif tab==3:
			_preview_ranks()

func _castle_status() -> void:
	var hp: int = game.field.castle_hp
	var color := RED if hp<=R.CASTLE_HP/3.0 else MINT
	draw_colored_polygon([Vector2(21,15),Vector2(43,15),Vector2(43,33),Vector2(32,41),Vector2(21,33)],Color(MINT))
	_text(32,26,"✦",15,BASE)
	_text(55,28,game_title,20,PALE,false,true,0,1,3,178)
	_panel(Vector2(68,70),Vector2(100,34),"352f28","514532",1,1,16)
	draw_circle(Vector2(38,70),9,Color(YELLOW),true,-1,true)
	draw_circle(Vector2(38,70),6,Color("be8b3f"),false,1,true)
	_text(78,70,str(game.gold),17,YELLOW)
	_text(178,70,_t("Best  %d","최고  %d") % game.best_round,15,SKY)
	_text(21,106,_t("Castle HP","성 체력"),14,PALE,false)
	_text(198,106,"%d / %d" % [hp,R.CASTLE_HP],15,color)
	var segment := 210.0/R.CASTLE_HP
	for i in R.CASTLE_HP:
		_panel(Vector2(29+segment*i,129),Vector2(segment-2,11),color if i<hp else "283b48",BASE,0,1,3)
	for fx in game.field.effects:
		if fx.kind=="cover":
			var t: float = (game.now-fx.born)/fx.duration
			_text(86,fx.pos.y+16-12*t,_t("Guard ×%d","수호 ×%d") % fx.points,15,MINT,true,true,3,1.0-t*t)
			_text(fx.source.x,fx.source.y-55-12*t,_t("Guard −%d HP","수호 −%d HP") % (Traits.COVER_COST*fx.points),13,YELLOW,true,true,3,1.0-t*t)
		if fx.kind == "breach":
			var t: float = (game.now - fx.born) / fx.duration
			_text(94,fx.pos.y - 32*t,"-%d HP" % fx.damage,15,RED,true,true,3,1.0-t*t)

func _forecast() -> void:
	var wave: int = game.wave+1
	var total := 0
	var kinds := []
	for row in game.plan:
		total += row.size()
	for kind in ENEMY_COLORS:
		if game.plan.any(func(row): return kind in row):
			kinds.append(kind)
	_panel(Vector2(646,202),Vector2(756,64),"102630","3b6467",1,0.98,14)
	_text(291,202,_t("Round %d","%d라운드") % wave,22,PALE,false)
	_text(492,202,_t("%d incoming","적 %d명") % total,15,SILVER)
	_text(624,202,_t("+%dG per kill","처치당 +%d 골드") % R.bounty(wave),15,YELLOW)
	var order := _t("Pick a lane","출전할 줄 선택") if game.hero_lane<0 else _t("Lane %d reserved","%d번 줄 예약") % (game.hero_lane+1)
	_text(870,202,_name(game.hero_kind)+"   ·   "+order,15,MINT,true,true,0,1,3,275)
	for i in 3:
		var y: int = R.LANES[i]
		var row: Array = game.plan[i]
		var at := Vector2(646,y)
		var dims := Vector2(756,68)
		var over := _region("plan%d"%i,at,dims,game.queue_hero.bind(i))
		var queued: bool = game.hero_lane==i
		var border := YELLOW if queued else (MINT if over else ("cf7f79" if "boss" in row else "4a716f"))
		_panel(at+Vector2(0,3),dims,"162f26","162f26",0,0.7)
		_panel(at,dims,"3a3528" if queued else ("234448" if over else "162e38"),border,2 if queued or over else 1)
		_panel(Vector2(301,y),Vector2(38,38),border if queued or over else "26444e",border,1,1,19)
		_text(301,y,str(i+1),17,BASE if queued or over else PALE)
		_text(360,y-10,_t("Lane %d","%d번 줄") % (i+1),14,YELLOW if queued else PALE)
		_text(360,y+11,_t("%d units","%d명") % row.size(),13,SILVER)
		draw_line(Vector2(404,y-21),Vector2(404,y+21),Color(EDGE))
		for j in kinds.size():
			var x := 404+(j+0.5)*620/kinds.size()
			var kind: String = kinds[j]
			var count := row.count(kind)
			if not count:
				_text(x,y,"—",15,"5e7680")
				continue
			draw_set_transform(Vector2(x-36,y+3),0,Vector2.ONE*0.92)
			match kind:
				"monster": Art.monster(self)
				"runner": Art.runner(self)
				"brute": Art.brute(self)
				"boss": Art.boss(self)
			draw_set_transform(Vector2.ZERO)
			_text(x+18,y-10,_name(kind),13,ENEMY_COLORS[kind])
			_text(x+18,y+11,"×%d" % count,18)
	_panel(Vector2(646,518),Vector2(756,66),"102630","3b6467",1,0.97)
	var bonus := R.speed_bonus_percent(wave)
	_text(336,507,_t("Enemy speed","적 이동 속도"),13,SILVER)
	_text(336,529,"+%d%%" % bonus if bonus else _t("Base","기본"),15,YELLOW if bonus else PALE)
	draw_line(Vector2(404,497),Vector2(404,540),Color(EDGE))
	for i in kinds.size():
		var kind: String = kinds[i]
		var x := 404+(i+0.5)*620/kinds.size()
		var stats := R.enemy_stats(kind,wave)
		_text(x,499,_name(kind),12,ENEMY_COLORS[kind])
		_text(x,518,_t("HP %d   ATK %d","체력 %d   공격 %d") % [stats.hp,stats.damage],13)
		_text(x,537,_t("Breach  −%d HP","통과 시 성 체력 −%d") % R.BREACH_DAMAGE[kind],12,SILVER)

func _defeat() -> void:
	regions.clear()
	hovered = ""
	draw_rect(Rect2(0,0,1280,720),Color("071119c9"))
	_panel(Vector2(640,360),Vector2(490,312),BASE,"af626d",2,1,22)
	_text(640,247,_t("Castle fallen","성이 함락됐어요"),26,RED)
	_text(640,283,game.round_text(),14)
	draw_line(Vector2(458,309),Vector2(822,309),Color(EDGE))
	_text(550,338,_t("Rounds cleared","클리어 라운드"),14,SILVER)
	_text(730,338,_t("Best round","최고 기록"),14,YELLOW)
	_text(550,371,str(game.wave-1),26)
	_text(730,371,str(game.best_round),26,YELLOW)
	_button("restart",Vector2(640,449),Vector2(260,48),_t("Restart","다시 시작"),_restart,MINT,true)

func _shop_card(at: Vector2, width: int, title: String, detail: String, price: int, enabled: bool, selected: bool, cb: Callable, icon := "") -> void:
	var dims := Vector2(width,84)
	var over := _region(title,at,dims,cb,enabled)
	var border := YELLOW if selected else (MINT if over else EDGE)
	_panel(at,dims,"353525" if selected else ("23454a" if over else "1a2d3d"),border,2 if selected else 1)
	if icon!="":
		draw_set_transform(at+Vector2(-width/2.0+23,-20),0,Vector2.ONE*0.9)
		_weapon_icon(icon)
		draw_set_transform(Vector2.ZERO)
	_text(at.x+(15 if icon!="" else 0),at.y-21,title,15,PALE if enabled or selected else SILVER,true,true,0,1,3,width-44)
	_text(at.x,at.y+3,detail,12,SILVER,true,false,0,1,3,width-8)
	_text(at.x,at.y+24,_t("%d G","%d 골드") % price,14,YELLOW if enabled else "92a6b0")

func _weapons() -> void:
	for i in 4:
		var key: String = R.WEAPONS[i]
		var w: Dictionary = R.WALL[key]
		var detail := _t("DMG %d  ·  %d px  ·  %.2f/s","공격 %d   거리 %d   초당 %.2f") % [w.damage,roundi(w.reach),1000.0/w.cooldown]
		var title := _name(key)
		if key=="cannon":
			title += _t("  ×3","  ·  세 줄")
		_shop_card(Vector2(379+i*192,97),182,title,detail,w.cost,game.gold>=w.cost and "" in game.field.slots,
			game.selected==key,game.select_weapon.bind(key),key)

func _soldiers() -> void:
	var seconds: float = game.cycle/1000
	var level: int = game.field.attack_level
	_shop_card(Vector2(448,97),260,_t("Recruitment   Lv. %d","생산 속도   %d단계") % game.speed_level,
		_t("Interval   %.2fs  →  %.2fs","생산 간격   %.2f초  →  %.2f초") % [seconds,seconds*0.95],
		R.SPAWN_COST,game.gold>=R.SPAWN_COST,false,game.upgrade.bind(false))
	_shop_card(Vector2(726,97),260,_t("Soldier attack   Lv. %d","병사 공격력   %d단계") % level,
		_t("Damage   %d  →  %d","공격 피해   %d  →  %d") % [level+1,level+2],
		R.ATTACK_COST,game.gold>=R.ATTACK_COST,false,game.upgrade.bind(true))
	draw_set_transform(Vector2(953,100),0,Vector2.ONE*1.55)
	Art.soldier(self)
	draw_set_transform(Vector2.ZERO)

func _heroes() -> void:
	var count := 0
	for i in R.HEROES.size():
		var kind: String = R.HEROES[i]
		var open: bool = game.is_unlocked(kind)
		var chosen: bool = game.hero_kind==kind
		var x := 365+i*132
		var at := Vector2(x,97)
		var dims := Vector2(126,84)
		var over := _region(kind,at,dims,game.select_hero.bind(kind),open and game.can_select())
		var border := YELLOW if chosen else (MINT if over else EDGE)
		_panel(at,dims,"393727" if chosen else ("23454a" if over else ("1c3040" if open else "132330")),border,2 if chosen else 1)
		_text(x,73,_name(kind),14,YELLOW if chosen else (PALE if open else SILVER),true,true,0,1,3,116)
		if open:
			count += 1
			_portrait(Vector2(x-40,109),0.63 if kind=="lancer" else 0.82,kind)
			var stats: Dictionary = game.traits.hero_stats(kind)
			_text(x+19,101,"HP %d/%d" % [game.hp if chosen else stats.hp,stats.hp],12)
			_text(x+19,121,_t("Traits %d","특성 %d") % game.traits.points(kind),12,MINT)
		else:
			draw_arc(Vector2(x,99),6,PI,TAU,18,Color(SILVER),2,true)
			_panel(Vector2(x,104),Vector2(18,12),SILVER,SILVER,0,1,3)
			draw_circle(Vector2(x,104),2,Color(BASE))
			_text(x,123,_t("Clear round %d","%d라운드 클리어") % R.UNLOCK_AT[kind],12,YELLOW)
	_text(1030,28,_t("Owned %d / 6","보유 %d / 6") % count,13,SILVER)

func _preview_base_stats() -> void:
	for i in R.HEROES.size():
		if not Rect2(302+132*i,55,126,84).has_point(pointer):
			continue
		var kind: String = R.HEROES[i]
		var stats: Dictionary = R.UNITS[kind]
		var current: Dictionary = game.traits.hero_stats(kind)
		_panel(Vector2(686,196),Vector2(888,88),BASE,YELLOW)
		_text(686,169,_name(kind)+_t("   ·   Base HP %d   DMG %d   Range %d   Interval %ss","   ·   기본 체력 %d   피해 %d   사거리 %d   공격 간격 %s초") % [
			stats.hp,stats.damage,roundi(stats.reach),String.num(stats.cooldown/1000.0,3)],14,YELLOW)
		var skill := _t(BASE_SKILLS[kind],KO_BASE[kind])
		if stats.has("special"):
			skill = skill % _t(R.seconds_label(stats.special),String.num(stats.special/1000.0,3))
		_text(686,196,skill,14,PALE,true,false)
		var line := _t("Current   HP %d   DMG %d   Range %d   Interval %ss","현재   체력 %d   피해 %d   사거리 %d   공격 간격 %s초") % [
			current.hp,current.damage,roundi(current.reach),String.num(current.cooldown/1000.0,3)]
		if not game.is_unlocked(kind):
			line = _t("Unlock permanently after clearing round %d","%d라운드를 클리어하면 영구 해금됩니다") % R.UNLOCK_AT[kind]
		_text(686,222,line,13,MINT)
		return

func _branch_box(i: int) -> Rect2:
	return Rect2(396+i*282,55,270,84)

func _toggle_tree() -> void:
	show_tree = not show_tree

func _trait_summary() -> void:
	var hero: String = game.hero_kind
	if not game.active:
		_button("tree",Vector2(1031,28),Vector2(108,32),_t("Skill tree","스킬 트리"),_toggle_tree,SKY)
	_portrait(Vector2(321,82),1.1)
	_text(323,125,_name(hero),13,YELLOW)
	for i in 3:
		var box := _branch_box(i)
		var x := box.get_center().x
		var over := _region("branch%d"%i,box.get_center(),box.size,_toggle_tree,not game.active)
		var id: String = game.traits.TREE[hero][i]
		var level: int = game.traits.rank(id)
		var color: String = BRANCH_COLORS[i]
		_panel(box.get_center(),box.size,"233b4b" if over else "192f3e",color if over else EDGE)
		_text(x,75,_title(id)+_t("  ·  Rank %d","  ·  %d단계") % level,15,color)
		var skill: String = Traits.SKILL[id]
		var tier: int = game.traits.rank(skill)
		_text(x,99,_title(skill,tier) if tier else _t("No skill learned","스킬 미습득"),13,PALE if tier else SILVER)
		_text(x,122,_t("View skill tree  ›","스킬 트리 보기  ›") if not game.active else _t("Hover for ranks","마우스를 올려 단계 확인"),12,SILVER)

func _preview_ranks() -> void:
	for i in 3:
		if not _branch_box(i).has_point(pointer):
			continue
		var id: String = game.traits.TREE[game.hero_kind][i]
		var current: int = game.traits.rank(id)
		var color: String = BRANCH_COLORS[i]
		_panel(Vector2(702,196),Vector2(894,86),BASE,color)
		for j in 3:
			var x := 404+298*j
			var level := maxi(1,current-1)+j
			var label := _t("Rank %d","%d단계") % level
			if level==current:
				label += _t("   ·   Current","   ·   현재")
			elif level==current+1:
				label += _t("   ·   Next","   ·   다음")
			if j:
				draw_line(Vector2(x-149,167),Vector2(x-149,225),Color(EDGE))
			_text(x,172,label,13,color if level==current+1 else SILVER)
			_text(x,207,_desc(id,level),13,PALE,true,false,0,1,5,278)
		return

func _portrait(at: Vector2, zoom: float, kind := "") -> void:
	draw_set_transform(at,0,Vector2.ONE*zoom)
	match game.hero_kind if kind=="" else kind:
		"archer": Art.archer(self)
		"lancer": Art.lancer(self)
		"swordmaster": Art.swordmaster(self)
		"necromancer": Art.necromancer(self)
		"mage": Art.mage(self)
		"ninja": Art.ninja(self)
	draw_set_transform(Vector2.ZERO)

func _tree() -> void:
	draw_rect(Rect2(0,0,1280,720),Color("0b1924f5"))
	_text(640,59,_name(game.hero_kind)+_t("   ·   Skill tree","   ·   스킬 트리"),28)
	_text(640,101,_t("Choose a skill card after rank 2. Learn the skill and reach rank 4 to evolve it.",
		"기본 특성 2단계부터 스킬을 선택할 수 있어요. 스킬을 배운 뒤 기본 특성을 4단계로 올리면 진화 카드가 나와요."),15,SILVER)
	for j in 3:
		_text(270+j*370,147,[_t("Core trait","기본 특성"),_t("Skill","스킬 습득"),_t("Evolution","스킬 진화")][j],16,PALE)
	for i in 3:
		var id: String = game.traits.TREE[game.hero_kind][i]
		var skill: String = Traits.SKILL[id]
		var rank: int = game.traits.rank(id)
		var tier: int = game.traits.rank(skill)
		var color: String = BRANCH_COLORS[i]
		var y := 230+i*148
		for j in 3:
			var x := 270+j*370
			var learned := rank>0 if j==0 else tier>=j
			var requirement := Traits.LEARN_AT if j==1 else Traits.EVOLVE_AT
			var ready := j>0 and tier==j-1 and rank>=requirement
			if j:
				_text(x-185,y,"›",32,color if learned or ready else EDGE)
			_panel(Vector2(x,y),Vector2(326,126),"1c3643" if learned else BASE,color if learned or ready else EDGE,2 if ready else 1,1,16)
			var state := _t("Rank %d","%d단계") % rank
			if j==0 and rank==0:
				state = _t("Rank 1 preview","1단계 미리보기")
			if j:
				state = _t("Active","적용 중") if learned else _t("Requires rank %d","기본 특성 %d단계 필요") % requirement
				if j==1 and tier==2:
					state = _t("Replaced by evolution","진화 전 효과")
				if ready:
					state = _t("Available in rewards","보상 후보")
				elif j==2 and tier==0:
					state = _t("Skill + rank 4 required","스킬 습득 및 기본 특성 4단계 필요")
			_text(x,y-41,state,13,color if learned or ready else SILVER)
			_text(x,y-12,_title(id) if not j else _title(skill,j),18,PALE if learned or ready else SILVER)
			_text(x,y+28,_desc(id,maxi(rank,1)) if not j else _desc(skill,j),14,PALE if learned else SILVER,true,false,0,1,5,306)
	_text(640,602,_t("Guard starts at %d Survival picks. Gain 1 point per round, +1 per further pick and +1 extra on evolution.",
		"생존 %d장부터 라운드당 수호 1점  ·  이후 한 장마다 1점 증가  ·  생존 스킬 진화 시 추가 1점") % Traits.COVER_UNLOCK,14,MINT)
	_text(640,624,_t("While deployed, spend %d HP per damage blocked in other lanes. Keep 1 HP. Max %d points per enemy and %d enemies per lane.",
		"출전 중 다른 줄의 성 피해를 1점당 체력 %d로 막아요. 체력은 1 이상 남기며 적 하나당 최대 %d점, 한 줄당 %d명까지 막아요.") % [
		Traits.COVER_COST,Traits.COVER_PER_ENEMY,Traits.COVER_PER_LANE],13,SILVER)
	_button("back",Vector2(640,664),Vector2(244,46),_t("Back to rewards","카드 선택으로") if game.choosing else _t("Back to camp","주둔지로"),_toggle_tree,MINT,true)

func _trait_draft() -> void:
	draw_rect(Rect2(0,0,1280,720),Color("0b1924ed"))
	_text(640,43,game.round_text(),15,MINT)
	if game.unlocked_hero:
		_panel(Vector2(640,103),Vector2(484,68),"3d3525",YELLOW,1,1,20)
		_portrait(Vector2(446,104),1.1,game.unlocked_hero)
		_text(669,92,_t("%s unlocked","%s 해금") % _name(game.unlocked_hero),19,YELLOW)
		_text(669,118,_t("Available from the next round and in future runs","다음 라운드부터 선택할 수 있고 새 판에도 남아요"),13)
	else:
		_portrait(Vector2(638,106),1.45)
	_text(640,169,_t("Choose a reward for %s","%s 보상 선택") % _name(game.hero_kind),26)
	_text(640,208,_t("Pick one card for this hero. Your build lasts until the end of the run.","한 장을 고르세요. 선택한 영웅에게 이번 판 동안 적용돼요."),15,SILVER)
	for i in 3:
		var id: String = game.offers[i]
		var root: String = game.traits.root_for(id)
		var branch: int = game.traits.TREE[game.hero_kind].find(root)
		var level: int = game.traits.rank(id)
		var advanced := root!=id
		var x := 640+(i-1)*324
		var at := Vector2(x,400)
		var dims := Vector2(300,322)
		var over := _region("trait_"+id,at,dims,game.choose_trait.bind(id))
		var color: String = BRANCH_COLORS[branch]
		_panel(at+Vector2(0,6),dims,"09141e","09141e",0,1,20)
		_panel(at,dims,"244151" if over else ("1d3546" if advanced else "152937"),color if over or advanced else EDGE,2 if over or advanced else 1,1,20)
		var label := _t(BRANCH_TITLES[branch],KO_BRANCH[branch])
		if advanced:
			label = _title(root)+"   ·   "+(_t("Evolve","진화") if level else _t("New skill","새 스킬"))
		_text(x,268,label,15,color)
		_branch_icon(Vector2(x,333),branch,Color(color))
		if advanced:
			draw_arc(Vector2(x,333),43,0,TAU,64,Color(color),2,true)
		_text(x,401,_title(id,level+1),21,PALE,true,true,0,1,3,274)
		_text(x,449,_desc(id,level+1),15,"d5e1ea",true,false,0,1,6,274)
		if branch==2:
			var points: int = game.traits.survival_points(game.hero_kind)+1
			var limit: int = game.traits.cover_limit(game.hero_kind,id)
			var note := _t("Unlock Guard   ·   %d / %d","수호 해금까지   %d / %d") % [points,Traits.COVER_UNLOCK]
			if limit:
				note = _t("Guard %d pts / round   ·   %d HP per pt","라운드당 수호 %d점   ·   1점당 체력 %d") % [limit,Traits.COVER_COST]
			_text(x,481,note,13,MINT)
		var button := _t("Rank %d  →  %d","%d단계  →  %d단계") % [level,level+1] if level else _t("Learn trait","특성 습득")
		if advanced:
			button = _t("Evolve skill","스킬 진화") if level else _t("Learn skill","스킬 습득")
		_panel(Vector2(x,516),Vector2(250,44),color if over else BASE,color)
		_text(x,516,button,16,BASE if over else color)
	var can_draw: bool = not game.reserve.is_empty()
	_button("tree",Vector2(474 if can_draw else 640,599),Vector2(254,44),_t("View skill tree","스킬 트리 보기"),_toggle_tree,SKY)
	if can_draw:
		_button("redraw",Vector2(806,599),Vector2(254,44),_t("Free redraw   ·   1 left","무료 다시 뽑기   ·   1회"),game.redraw,YELLOW)
		var more := PackedStringArray()
		for id in game.reserve:
			if id not in game.offers:
				more.append(_title(id,game.traits.rank(id)+1))
		_text(640,660,_t("New on redraw   ·   ","다시 뽑으면 나오는 카드   ·   ")+"  /  ".join(more),14,SILVER)
	else:
		_text(640,660,_t("Core rank 2 opens a skill. Rank 4 allows it to evolve.","기본 특성 2단계에 스킬이 열리고, 4단계에 배운 스킬을 진화시킬 수 있어요."),14,SILVER)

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
	if game.message:
		hint = game.message
		color = game.ink
	elif tab==0:
		hint = _t("Upgrades apply to\nall soldiers","모든 병사에게\n적용됩니다")
	elif tab==1:
		if "" not in game.field.slots:
			hint = _t("Both wall slots\nare occupied","두 자리 모두\n설치 완료")
			color = YELLOW
		elif game.selected:
			hint = _t("Click an empty\nwall slot (+)","성벽의 빈 자리\n+ 를 누르세요")
			color = MINT
		else:
			hint = _t("Pick a weapon,\nthen a wall slot","무기를 고른 뒤\n성벽에 설치하세요")
	else:
		hint = _t("Hover to inspect\nhero stats","마우스를 올려\n능력치를 확인하세요")
	_text(1174,96,hint,14,color,true,true,0,1,6,162)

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
		_text(at.x,at.y,_t("H","영"),15,YELLOW,true,true,2)
	else:
		draw_colored_polygon([at+Vector2(-4,-8),at+Vector2(9,0),at+Vector2(-4,8)],Color(Color("d6e2e7"),alpha*(0.9 if enable else 0.42)))
	if not game.active:
		return
	_panel(Vector2(179,y+27.5),Vector2(38,7),"102a32","6c9eaa",1,0.86)
	draw_rect(Rect2(161,y+25,36*game.progress(i),5),Color(YELLOW if queued else "4cc9f0"))

func _guard_status(limit: int) -> void:
	var remaining: int = game.field.cover_left(game.hero_kind) if game.active else limit
	var ready: bool = game.hero_status=="deployed" and game.hp>Traits.COVER_COST and remaining>0
	var usable := false
	if game.active and limit>Traits.COVER_PER_LANE:
		_text(311,588,_t("Guard by lane","줄별 수호"),14,PALE)
		for i in 3:
			var count: int = game.field.guarded_enemies[i]
			var full := count>=Traits.COVER_PER_LANE
			var available: bool = ready and game.hero_lane!=i and not full
			usable = usable or available
			var color := YELLOW if full else (MINT if available else SILVER)
			_text(311,618+28*i,_t("Lane %d   %d / %d","%d번 줄   %d / %d") % [i+1,count,Traits.COVER_PER_LANE],13,color)
	else:
		usable = ready
	_text(125,693,_t("Guard  %d / %d   ·   %d HP per pt","수호  %d / %d   ·   1점당 체력 %d") % [
		remaining,limit,Traits.COVER_COST],13,MINT if usable else SILVER)

func _controls() -> void:
	draw_rect(Rect2(0,558,1280,162),Color(BASE))
	draw_rect(Rect2(0,558,1280,2),Color("315460"))
	var state := ""
	var color := MINT
	match game.hero_status:
		"inactive","ready":
			state = _t("Ready","출전 대기")
		"queued":
			state = _t("Lane %d reserved","%d번 줄 예약") % (game.hero_lane+1)
			color = YELLOW
		"deployed": state = _t("Lane %d   ·   HP %d","%d번 줄   ·   체력 %d") % [game.hero_lane+1,game.hp]
		"defeated":
			state = _t("Defeated","전사")
			color = RED
		"cooldown":
			state = _t("Ready in %ds","%d초 뒤 재출전") % ceili((game.ready_at-game.now)/1000)
			color = YELLOW
	_portrait(Vector2(48,598),1.0)
	_text(86,584,_name(game.hero_kind),14,PALE,false)
	_text(86,606,state,13,color,false)
	var limit: int = game.traits.cover_limit(game.hero_kind)
	if limit:
		_guard_status(limit)
	_button("return",Vector2(125,650),Vector2(200,44),_t("Recall hero","영웅 회수"),game.recall,YELLOW,false,game.hero_status=="deployed")
	if not game.active:
		_text(640,586,game.round_text(),15,PALE)
		_button("start",Vector2(640,635),Vector2(282,54),_t("Start round %d   ▶","%d라운드 시작   ▶") % (game.wave+1),game.start_round,MINT,true)
		var hint := _t("Click the reserved lane again to cancel","예약한 줄을 다시 누르면 취소돼요") if game.hero_lane>=0 else _t("Your hero replaces the next soldier in the chosen lane","선택한 줄의 다음 병사 대신 영웅이 출전해요")
		_text(640,687,hint,13,SILVER)
	else:
		_text(640,607,game.round_text(),19)
		var done: float = float(game.field.kills+game.field.passed)/game.scheduled
		_panel(Vector2(640,643),Vector2(480,10),"2a4351",EDGE,0,1,5)
		if done>0:
			_panel(Vector2(400+240*done,643),Vector2(480*done,10),MINT,MINT,0,1,5)
		_text(640,673,_t("Wave progress  %d%%","전투 진행도  %d%%") % floori(done*100),13,SILVER)
	_text(1130,591,_t("Battle speed","전투 배속"),14,SILVER)
	for i in 3:
		var speed: int = SPEEDS[i]
		var at := Vector2(1068+62*i,636)
		var over := _region("speed%d"%speed,at,Vector2(56,42),_speed.bind(speed))
		var selected: bool = game.speed==speed
		_panel(at,Vector2(56,42),"23514f" if selected else "1c3040",MINT if selected or over else EDGE)
		_text(at.x,at.y,"%d×" % speed,16,MINT if selected else PALE)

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
	_weapon_icon(key)
	_text(0,30,_name(key) if key!="" else (_t("Slot %d","성벽 %d") % (i+1)),11,PALE,true,true,2)
	draw_set_transform(Vector2.ZERO)

func _weapon_icon(key: String) -> void:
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
