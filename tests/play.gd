extends SceneTree
## Launch via --script res://tests/play.gd. Use actual mouse and keyboard input paths.
const GAME = preload("res://main.tscn")
# Kills, breaches, gold, castle HP and simulated round duration in ms.
# The archer learns Echo Rain after each of the first two rounds.
const EXPECTED := {
	"idle": [[19,8,290,4,72015.625],[17,4,460,0,51140.625]],
	"wood": [[27,0,270,12,58343.75],[27,0,540,12,55828.125],[19,9,730,1,67468.75]],
	"archer": [[27,0,270,12,40609.375], [27,0,540,12,29312.5], [28,0,820,12,33718.75]]
}
const SPEEDS := {"4x":[4], "1x":[1], "2x":[2], "mixed":[1,4,2,4]}
const SWITCH_AT_MS := [6000,14000,26000]
const CAMPAIGN_HP := {
	"guard":[12,8,2,2],
	"cover":[11,11,11,7],
	"shop":[12,6,1,0], "shop_top":[12,6,1,1], "gun_attack":[10,8,7,7], "cannon_attack":[9,6,6,4],
}
const CAMPAIGN_FINAL := {
	"guard":[75,7,479,2,88625.0],
	"cover":[76,6,849,7,68218.75],
	"shop":[58,1,792,0,44359.375],
	"shop_top":[82,0,864,1,64500.0],
	"gun_attack":[82,0,786,7,64921.875],
	"cannon_attack":[80,2,573,4,78421.875],
}
var folder := ProjectSettings.globalize_path("res://reports")
var record_path: String
var errors := 0
var results := []
var scene
var game

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, info: String) -> void:
	if not ok:
		push_error(info)
		errors += 1

func _move_pointer(x: int, y: int) -> Vector2:
	var local := Vector2(x,y)
	var point := root.get_final_transform() * local
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
	return point

func _click(x: int, y: int) -> void:
	var point := _move_pointer(x,y)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		Input.parse_input_event(click)
		await process_frame
	await process_frame

func _save(title: String) -> void:
	# Drawing can be delayed while a covered window keeps receiving process ticks.
	# Hold the requested instant until the renderer has captured it.
	scene.set_process(false)
	var drawn := Engine.get_frames_drawn()
	await process_frame
	if Engine.get_frames_drawn() == drawn:
		RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	scene.set_process(true)
	check(image != null and image.save_png(folder.path_join(title+".png")) == OK, "Capture failed: "+title)

func _open() -> void:
	scene = GAME.instantiate()
	scene.record_path = record_path
	root.add_child(scene)
	game = scene.game
	await process_frame
	await process_frame
	await process_frame

func _close() -> void:
	scene.queue_free()
	await process_frame
	await process_frame

func _window_mode(key: Key, mode: Window.Mode) -> void:
	var previous_size := root.size
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame
	# macOS may delay the transition while the window is being activated.
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 8000:
		await process_frame
		if root.mode==mode and root.size!=previous_size and Time.get_ticks_msec()-start >= 1200:
			break
	check(root.mode==mode,"window mode after "+OS.get_keycode_string(key))
	print("Window mode ",root.mode,", size ",root.size,", transform ",root.get_final_transform())

func _window_checks() -> void:
	await _window_mode(KEY_F,Window.MODE_FULLSCREEN)
	await _click(620,278)
	check(game.hero_lane==0,"fullscreen preview click")
	await _save("fullscreen")
	await _window_mode(KEY_ESCAPE,Window.MODE_WINDOWED)
	await _click(620,278)
	check(game.hero_lane==-1,"cancel after restoring window")
	await _window_mode(KEY_F11,Window.MODE_FULLSCREEN)
	await _window_mode(KEY_F11,Window.MODE_WINDOWED)

# A 1-HP maximum doesn't occur in the current waves. Render it alongside
# damaged units offscreen and sample the center of each expected cell.
func _check_health_bars() -> void:
	const Sprite = preload("res://view/unit_sprite.gd")
	const Fighter = preload("res://game/fighter.gd")
	var examples := [[1,1], [1,2], [1,5], [3,5], [3,3], [5,5]]
	var viewport := SubViewport.new()
	viewport.size = Vector2i(48*examples.size(),80)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	for i in examples.size():
		var sprite := Sprite.new()
		sprite.font = scene.get_node("Field").font
		sprite.unit = Fighter.new("monster",0,0,0)
		sprite.unit.hp = examples[i][0]
		sprite.unit.stats.hp = examples[i][1]
		viewport.add_child(sprite)
		sprite.refresh(0,-1)
		sprite.position = Vector2(48*i+24,50)
	await process_frame
	RenderingServer.force_draw(false)
	var image := viewport.get_texture().get_image()
	for i in examples.size():
		var cells := maxi(2,examples[i][1])
		for j in cells:
			var x := 48*i+8+floori(32.0*(j+0.5)/cells)
			var expected := Sprite.HP_RED if j<examples[i][0] else Sprite.HP_EMPTY
			check(absf(image.get_pixel(x,20).r-expected.r)<0.05,"health bar %s cell %d" % [examples[i],j])
	viewport.queue_free()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use a display for tests/play.gd. For headless checks run tests/rules.gd.")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--reports="):
			folder = arg.trim_prefix("--reports=")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	FileAccess.open(folder.path_join(".gdignore"),FileAccess.WRITE).close()
	record_path = folder.path_join("record-%d.cfg" % Time.get_ticks_usec())
	if "--campaign" in OS.get_cmdline_user_args():
		for mode in CAMPAIGN_HP:
			_unlocked_record()
			await _campaign(mode)
			if FileAccess.file_exists(record_path):
				DirAccess.remove_absolute(record_path)
		_finish("campaign.json")
		return
	var modes := SPEEDS.keys() if "--speeds" in OS.get_cmdline_user_args() else ["4x"]
	for mode in modes:
		for strategy in EXPECTED:
			await _play_strategy(strategy,mode)
		DirAccess.remove_absolute(record_path)
	if "--heroes" in OS.get_cmdline_user_args():
		_unlocked_record()
		await _hero_gallery()
		DirAccess.remove_absolute(record_path)
	_finish("results.json")

func _unlocked_record() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("siege","best_round",12)
	check(cfg.save(record_path)==OK,"write legacy record for six-hero checks")

func _choose_card(id: String) -> void:
	if id not in game.offers:
		var before: Array = game.offers.duplicate()
		await _click(806,599)
		check(game.offers!=before and game.choosing,"redraw replaces cards without selecting")
		check(game.reserve.is_empty(),"free redraw spent")
	var index: int = game.offers.find(id)
	check(index>=0,"reachable choice "+id)
	if index>=0:
		await _click(316+index*324,512)

func _finish(filename: String) -> void:
	var file := FileAccess.open(folder.path_join(filename),FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"\t")+"\n")
	file.close()
	print("PLAY errors=",errors)
	quit(1 if errors else 0)

# Play both sides of the round-12 decision through the same controls as a player.
func _campaign(mode: String) -> void:
	var gun := mode=="gun_attack"
	var cannon := mode=="cannon_attack"
	var guard := mode=="guard"
	var survival := mode=="cover"
	var hero := "archer" if survival else ("necromancer" if cannon else "ninja")
	var weapon := "cannon" if cannon or guard else ("gun" if gun else "cross")
	await _open()
	await _click(405,94)
	await _click(137,310)
	await _click(740,25)
	await _click(365+132*game.R.HEROES.find(hero),94)
	await _set_speed(4)
	check(game.hero_kind==hero and game.field.slots[0]=="wood","campaign opening")
	for wave in range(1,13):
		if wave==(2 if weapon=="cross" else 3):
			await _click(590,25)
			if cannon:
				await _save("cannon-shop")
			await _click(405+170*game.R.WEAPONS.find(weapon),94)
			await _click(137,418)
			check(game.field.slots[1]==weapon,"second weapon")
		if game.gold>=game.R.ATTACK_COST:
			var level: int = game.field.attack_level
			await _click(440,25)
			await _click(700,94)
			check(game.field.attack_level==level+1,"buy attack")
		var top := mode=="shop_top" and wave==12
		await _click(610,278 if top else 360)
		check(game.hero_lane==(0 if top else 1),"reserve "+hero)
		if wave>=9:
			await _save(mode+"-forecast"+str(wave))
		var start: float = game.now
		await _click(640,630)
		check(game.active and game.wave==wave,"start campaign wave")
		var captured := false
		var boss_shot := false
		var guard_shot := false
		for frame in 1500:
			if not game.active:
				break
			await process_frame
			if cannon and wave==3 and not captured and game.now-game.field.last_fired[1]>=300:
				var volley: Array = game.field.shots.filter(func(p): return p.kind=="cannon" and p.born==game.field.last_fired[1])
				if volley.size()==3:
					await _save("cannon-volley")
					captured = true
			if guard and not guard_shot and game.active:
				if wave==11 and game.field.passed>=6:
					await _save("guard-limit11")
					guard_shot = true
				if wave==12 and game.field.effects.any(func(fx): return fx.kind=="cover" and fx.points==2):
					await _save("guard-double12")
					guard_shot = true
			if wave==12 and gun and not boss_shot and game.now-start>=5000:
				await _save("health-boss12")
				boss_shot = true
			if wave>=9 and wave<12 and not captured and game.field.passed>0:
				await _save(mode+"-breach"+str(wave))
				captured = true
			if wave==12 and not captured and game.now-start>14000:
				await _save(mode+"-battle12")
				captured = true
		var f = game.field
		var elapsed: float = game.now-start
		results.append({mode=mode,hero=game.hero_kind,wave=wave,killed=f.kills,escaped=f.passed,
			castle_hp=f.castle_hp,gold=game.gold,attack_level=f.attack_level,elapsed_ms=elapsed,clear=game.choosing})
		check(game.choosing==(wave<12 or CAMPAIGN_HP[mode][-1]>0) and not game.active,"campaign outcome %s %d" % [mode,wave])
		if survival or guard:
			results.back().guarded_enemies = f.guarded_enemies.duplicate()
			results.back().cover_used = f.cover_used
		if guard and wave==11:
			check(guard_shot and f.guarded_enemies==[5,0,2] and f.cover_used==7,"lane limit leaves guard for the other lane")
		if guard and wave==12:
			check(guard_shot and f.guarded_enemies==[5,0,2] and f.cover_used==9,"two heavy blocks count as two enemies")
		if survival and wave==9:
			check(f.cover_used==2 and f.passed==3,"deployed archer guards two crossings")
		if wave>=9:
			check(f.castle_hp==CAMPAIGN_HP[mode][wave-9],"campaign castle HP %s %d" % [mode,wave])
		if wave==12:
			check([f.kills,f.passed,game.gold,f.castle_hp,elapsed]==CAMPAIGN_FINAL[mode],"final result "+mode)
			await _save(mode+"-result12")
			print(JSON.stringify(results.back()))
		if not game.choosing:
			break
		if cannon and wave==2:
			await _save("harvest-offer")
		if cannon and wave==3:
			check(captured,"cannon fires at three lanes in one volley")
		var attack := mode.ends_with("_attack") and wave%2==0
		var pick: String = game.traits.TREE[hero][1 if attack else 0]
		if guard:
			pick = "smoke" if wave in [3,6] else "vanish"
		elif survival and wave>=4 and wave<=9:
			pick = "siphon" if wave in [6,9] else "pin"
			if wave==9:
				await _save("cover-evolution")
				await _click(474,599)
				await _save("cover-tree")
				await _click(640,654)
		await _choose_card(pick)
		check(not game.choosing and game.traits.points(hero)==wave,"choose campaign trait")
		if wave==12:
			await _click(890,25)
			await _save(mode+"-summary12")
	await _close()

func _set_speed(value: int) -> void:
	await _click({1:1068,2:1130,4:1192}[value],630)
	check(game.speed == value,"select %dx" % value)

func _play_strategy(strategy: String, mode: String) -> void:
	var capture := mode=="4x"
	var speeds: Array = SPEEDS[mode]
	await _open()
	if strategy == "idle":
		check(game.best_round==0,"fresh test record")
		if capture:
			print("Window ",root.size, ", world ",root.content_scale_size, ", transform ",root.get_final_transform())
			check(game.language=="ko","default Korean")
			await _save("initial")
			await _click(740,25)
			await _click(893,94)
			check(game.hero_kind=="archer" and not game.is_unlocked("mage"),"locked hero cannot be selected")
			await _save("heroes-locked")
			await _click(590,25)
			await _click(1222,28)
			check(game.language=="en","switch to English")
			await _save("initial-en")
			await _window_checks()
			await _check_health_bars()
	else:
		check(game.best_round==(1 if strategy=="wood" else 3),"load best clear from disk")
		if capture and strategy=="wood":
			check(game.language=="en","language kept after best update and reopening")
			await _click(1146,28)
			check(game.language=="ko" and game.best_round==1,"return to Korean keeps best")
		if strategy=="archer":
			check(game.is_unlocked("lancer") and not game.is_unlocked("mage"),"first boss unlock persisted")
		await _click(405,94)
		check(game.selected == "wood", "wood selection")
		await _click(137,310)
		check(game.gold == 0 and game.field.slots[0] == "wood", "purchase")
	if strategy == "archer":
		await _click(740,25)
		await _click(365,94)
		check(scene.get_node("HUD").tab == 2 and game.hero_kind == "archer", "hero tab")
		if capture:
			await _save("base-archer")
	for wave in range(1,EXPECTED[strategy].size()+1):
		await _set_speed(speeds[0])
		var switches := 0
		var start_ms: float = game.now
		if strategy == "archer":
			await _click(610,360)
			check(game.hero_lane==1 and game.hero_status=="queued","reserve central archer")
			if capture and wave == 3:
				await _save("forecast3")
		await _click(640,630)
		check(game.active and game.wave == wave,"round start")
		if not game.active or game.wave != wave:
			await _save("failed")
			await _close()
			return
		if strategy == "archer":
			check(game.hero_lane==1 and game.hero_status=="queued","keep reservation")
		var ticks := 0
		var action_shot := false
		var health_shot := false
		var rain := false
		var breach := false
		var deployed := false
		while game.active and ticks < 6000:
			await process_frame
			ticks += 1
			if switches+1 < speeds.size() and game.now-start_ms >= SWITCH_AT_MS[switches]:
				switches += 1
				await _set_speed(speeds[switches])
				check(game.active, "speed change during combat")
			if game.field.hero and game.field.hero.lane == 1:
				deployed = true
			if not capture:
				continue
			# In the wood-only run the first three enemies have 1, 2 and 3 HP together.
			if strategy=="wood" and wave==2 and not health_shot and game.now-start_ms>=13000:
				var front: Array = game.field.lanes[0].slice(0,3)
				check(front.map(func(u): return u.hp)==[1,2,3],"low health bar examples")
				await _save("health-123")
				health_shot = true
			if strategy=="wood" and wave==3 and not health_shot and game.now-start_ms>=47250:
				var pair: Array = game.field.lanes[1].slice(0,2)
				check(pair.map(func(u): return [u.hp,u.stats.hp])==[[3,5],[3,3]],"equal HP with different maxima")
				await _save("health-max")
				health_shot = true
			if not action_shot and game.field.spawned == game.scheduled and ticks >= 205:
				await _save("%s-battle%d" % [strategy,wave])
				action_shot = true
			if wave == 3 and not rain and game.field.shots.any(func(p):
				return p.kind=="rain" and p.volley.damage==2 and game.now > p.born+245):
				rain = true
				await _save("rain")
			if not breach and game.field.passed > 0 and game.active:
				breach = true
				await _save("%s-breach%d" % [strategy,wave])
		check(not game.active,"timeout")
		check(switches==speeds.size()-1,"all speed changes applied")
		check(deployed == (strategy=="archer"), "deployment")
		if capture:
			check(action_shot, "battle capture")
		if capture and wave == 3 and strategy == "archer":
			check(rain,"arrow rain")
		var f = game.field
		var elapsed_ms: float = game.now - start_ms
		var actual := [f.kills,f.passed,game.gold,f.castle_hp,elapsed_ms]
		check(actual==EXPECTED[strategy][wave-1], "Result mismatch: %s %s wave %d %s" % [mode,strategy,wave,actual])
		check(game.over==(strategy=="idle" and wave==2),"defeat only in idle round 2")
		var remaining: int = f.enemies().size()
		check(f.spawned == game.scheduled and f.kills+f.passed+remaining==f.spawned and
			(game.over or remaining==0),"accounting")
		var record := {strategy=strategy,speed=mode,wave=wave,elapsed_ms=elapsed_ms,
			spawned=f.spawned,killed=f.kills,escaped=f.passed,
			remaining=remaining,gold=game.gold,castle_hp=f.castle_hp,clear=not game.active and not game.over,best=game.best_round}
		check(game.choosing==record.clear,"one reward on victory only")
		if game.choosing:
			await _pick_trait(strategy,capture,record)
		print(JSON.stringify(record))
		results.append(record)
		if capture:
			await _save("defeat" if game.over else "%s-clear%d" % [strategy,wave])
	if capture:
		if strategy=="idle":
			await _check_restart()
		else:
			await _check_upgrades(strategy)
			if strategy=="archer":
				await _evolve_archer()
	await _close()

func _evolve_archer() -> void:
	check(game.traits.rank("hail")==1,"learn first archer skill")
	await _set_speed(4)
	for wave in range(4,7):
		if game.gold>=200 and game.field.slots[1]=="":
			await _click(590,25)
			await _click(575,94)
			await _click(137,418)
		await _click(610,360)
		await _click(640,630)
		for tick in 2200:
			if not game.active:
				break
			await process_frame
		check(game.choosing and game.wave==wave,"progression wave %d" % wave)
		if not game.choosing:
			return
		if wave==6:
			check(game.unlocked_hero=="mage" and "hail" in game.offers,"second boss and evolution")
			await _save("evolution")
			await _click(474,599)
			await _save("tree-before")
			await _click(640,654)
		await _choose_card("hail" if wave==6 else "echo")
	check(game.traits.rank("hail")==2 and game.traits.rank("echo")==4,"evolved archer")
	await _click(890,25)
	await _click(531,92)
	check(scene.get_node("HUD").show_tree,"open learned skill tree")
	await _save("skill-tree")
	await _click(1222,28)
	await _save("skill-tree-en")
	await _click(640,654)
	await _click(1031,28)
	check(scene.get_node("HUD").show_tree,"skill tree tab button")
	await _click(640,654)
	await _click(740,25)
	await _click(893,94)
	check(game.hero_kind=="mage" and game.traits.points("mage")==0,"newly unlocked hero immediately available")
	await _save("heroes-unlocked")

func _pick_trait(strategy: String, capture: bool, record: Dictionary) -> void:
	var hero: String = game.hero_kind
	var card := 0
	if strategy=="wood":
		card = 1
	elif strategy=="idle" or game.wave==3:
		card = 2
	check(game.offers.size()==3 and game.offers.all(func(x): return game.traits.root_for(x) in game.traits.TREE[hero]),"all cards belong to selected hero")
	var id: String = game.traits.TREE[hero][card]
	if strategy=="archer" and game.wave==3:
		id = "hail"
	if strategy=="wood" and game.wave==3:
		check(game.unlocked_hero=="lancer","first boss unlock")
		if capture:
			await _save("new-unlock")
	var rank_after: int = game.traits.rank(id)+1
	if capture:
		var hud = scene.get_node("HUD")
		var old_tab: int = hud.tab
		await _click(440,25)
		await _click(640,630)
		check(game.choosing and not game.active and hud.tab==old_tab and game.hero_lane==-1,
			"reward blocks shop and round start")
		if strategy=="archer":
			await _save("traits-archer%d" % game.wave)
		if hero=="swordmaster" and game.wave==2:
			await _save("traits-swordmaster")
	await _choose_card(id)
	check(not game.choosing and game.traits.rank(id)==rank_after and game.gold==record.gold and
		game.hero_lane==-1 and game.field.attack_level==0 and game.speed_level==0,"pick exactly one free trait")
	record.hero = hero
	record.trait_id = id
	record.rank_after = rank_after
	if strategy=="wood" and game.wave==1:
		await _click(740,25)
		await _click(629,94)
		check(game.hero_kind=="swordmaster" and game.traits.points("swordmaster")==0,"new hero starts with no traits")
	if strategy=="archer" and game.wave==2:
		await _click(740,25)
		await _click(629,94)
		check(game.hero_kind=="swordmaster" and game.traits.points("swordmaster")==0,"echo is archer-only")
		await _click(365,94)
		await _click(890,25)
		check(scene.get_node("HUD").tab==3 and game.hero_kind=="archer" and game.traits.rank("echo")==2,
			"return to ranked archer and inspect traits")
		if capture:
			await _save("traits-summary")
			_move_pointer(531,92)
			await process_frame
			await process_frame
			await _save("traits-ranks")
		await _click(740,25)

func _check_restart() -> void:
	var stopped: float = game.now
	await _click(440,25)
	await _click(640,630)
	check(game.now==stopped and game.wave==2 and game.best_round==1 and scene.get_node("HUD").tab==1,
		"game over blocks other controls")
	await _click(640,449)
	game = scene.game
	check(game.language=="en","restart retains language")
	check(not game.over and not game.active and game.wave==0 and game.best_round==1 and game.gold==100
		and game.field.castle_hp==12 and game.speed==1 and game.field.lanes==[[],[],[]],"fresh game after restart")
	check(not game.choosing and game.traits.ranks.is_empty() and game.hp==game.R.UNITS.archer.hp,
		"restart clears all hero traits")
	await _save("restart")
	await _click(640,630)
	check(game.active and game.wave==1,"start after restart")

func _check_upgrades(strategy: String) -> void:
	await _click(440,25)
	if strategy == "wood":
		await _click(470,94)
		check(game.gold == 230 and game.speed_level == 1, "spawn speed purchase")
		await _click(590,25)
		await _click(575,94)
		await _click(137,418)
		check(game.gold == 30 and game.field.slots[1]=="cross", "second wall slot")
	else:
		await _click(700,94)
		check(game.field.attack_level==1 and game.gold==120,"soldier damage purchase")
		await _save("upgrades")
	await _click(1068,630)
	check(game.speed == 1, "1x")
	await _click(1130,630)
	check(game.speed == 2, "2x")
	if strategy == "wood":
		await _click(640,630)
		check(game.active and game.wave==4 and game.field.castle_hp==1,"partial HP carries into round 4")

func _hero_gallery() -> void:
	for i in range(1,6):
		await _open()
		await _click(740,25)
		await _click(365 + i*132,94)
		var kind: String = game.R.HEROES[i]
		print("Checking combat and redeployment: ",kind)
		check(game.hero_kind==kind, "select "+kind)
		await _save("base-"+kind)
		if kind in ["lancer","swordmaster","mage","ninja"]:
			await _click(890,25)
			_move_pointer(531,92)
			await process_frame
			await process_frame
			await _save("ranks-"+kind)
		await _click(1192,630)
		await _click(640,630)
		await _click(230,360)
		var seen := false
		for tick in 450:
			await process_frame
			var hero = game.field.hero
			if not hero:
				continue
			var found: bool = hero.elapsed > 100 and hero.action in ["thrust","combo","claw","throw"]
			if kind=="mage":
				found = game.field.effects.any(func(fx): return fx.kind=="frost")
			elif kind=="lancer":
				found = game.field.effects.any(func(fx): return fx.kind=="flank")
			if found:
				seen = true
				await _save(kind)
				break
		check(seen and game.hero_status=="deployed", "deployed "+kind)
		var prev: int = game.hp
		await _click(112,630)
		check(game.hero_status=="cooldown" and not game.field.hero,"recall "+kind)
		for tick in 140:
			if game.hero_status=="ready":
				break
			await process_frame
		await _click(230,442)
		for tick in 155:
			if game.hero_status=="deployed":
				break
			await process_frame
		check(game.field.hero and game.field.hero.lane==2 and game.hp==prev, "return to bottom lane "+kind)
		await _close()
