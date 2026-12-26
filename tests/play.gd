extends SceneTree
## Launch via --script res://tests/play.gd. Play exclusively through viewport mouse events.
const GAME = preload("res://main.tscn")
const EXPECTED := {
	"idle": [[27,0,370],[27,0,640],[12,16,760]],
	"archer": [[27,0,270],[27,0,540],[28,0,820]]
}
var folder := ProjectSettings.globalize_path("res://reports")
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

func _click(x: int, y: int) -> void:
	var local := Vector2(x,y)
	var point := root.get_final_transform() * local
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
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
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(folder.path_join(title+".png")) == OK, "Capture failed: "+title)

func _open() -> void:
	scene = GAME.instantiate()
	root.add_child(scene)
	game = scene.game
	await process_frame
	await process_frame
	await process_frame

func _close() -> void:
	scene.queue_free()
	await process_frame
	await process_frame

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
	for strategy in ["idle","archer"]:
		await _open()
		if strategy == "idle":
			print("Window ",root.size, ", world ",root.content_scale_size, ", transform ",root.get_final_transform())
			await _save("initial")
		else:
			await _click(405,94)
			check(game.selected == "wood", "wood selection")
			await _click(137,310)
			check(game.gold == 0 and game.field.slots[0] == "wood", "purchase")
			await _click(740,25)
			await _click(365,94)
			check(scene.get_node("HUD").tab == 2 and game.hero_kind == "archer", "hero tab")
		await _click(1192,630)
		check(game.speed == 4,"speed")
		for wave in range(1,4):
			await _click(640,630)
			check(game.active and game.wave == wave,"round start")
			if errors:
				await _save("failed")
				quit(1)
				return
			if strategy == "archer":
				await _click(230,360)
				check(game.hero_lane==1 and game.hero_status=="queued","queue central archer")
			var ticks := 0
			var action_shot := false
			var rain := false
			var deployed := false
			while game.active and ticks < 6000:
				await process_frame
				ticks += 1
				if game.field.hero and game.field.hero.lane == 1:
					deployed = true
				if not action_shot and game.field.spawned == game.scheduled and ticks >= 205:
					await _save("%s-battle%d" % [strategy,wave])
					action_shot = true
				if wave == 3 and not rain and game.field.shots.any(func(p): return p.kind=="rain" and game.now > p.born+245):
					rain = true
					await _save("rain")
			check(not game.active,"timeout")
			check(action_shot and deployed == (strategy=="archer"), "deployment")
			if wave == 3 and strategy == "archer":
				check(rain,"arrow rain")
			var f = game.field
			var actual := [f.kills,f.passed,game.gold]
			check(actual==EXPECTED[strategy][wave-1], "Result mismatch: %s wave %d %s" % [strategy,wave,actual])
			check(f.spawned == game.scheduled and f.kills+f.passed==f.spawned and f.enemies().is_empty(),"accounting")
			var record := {strategy=strategy,wave=wave,spawned=f.spawned,killed=f.kills,escaped=f.passed,gold=game.gold,clear=not game.active}
			print(JSON.stringify(record))
			results.append(record)
			await _save("%s-clear%d" % [strategy,wave])
		await _check_upgrades(strategy)
		await _close()
	if "--heroes" in OS.get_cmdline_user_args():
		await _hero_gallery()
	var file := FileAccess.open(folder.path_join("results.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"\t")+"\n")
	file.close()
	print("PLAY errors=",errors)
	quit(1 if errors else 0)

func _check_upgrades(strategy: String) -> void:
	await _click(440,25)
	if strategy == "idle":
		await _click(470,94)
		check(game.gold == 260 and game.speed_level == 1, "spawn speed purchase")
		await _click(590,25)
		await _click(575,94)
		await _click(137,418)
		check(game.gold == 60 and game.field.slots[1]=="cross", "second wall slot")
	else:
		await _click(700,94)
		check(game.field.attack_level==1 and game.gold==120,"soldier damage purchase")
		await _save("upgrades")
	await _click(1068,630)
	check(game.speed == 1, "1x")
	await _click(1130,630)
	check(game.speed == 2, "2x")

func _hero_gallery() -> void:
	for i in range(1,6):
		await _open()
		await _click(740,25)
		await _click(365 + i*132,94)
		var kind: String = game.R.HEROES[i]
		check(game.hero_kind==kind, "select "+kind)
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
