extends SceneTree
## Internal worker. Keep GDScript number types intact for the exact comparison.
const Team = preload("res://tests/team_case.gd")
const Trial = preload("res://tests/tune_case.gd")
const Balance = preload("res://tests/balance.gd")
const Survival = preload("res://tests/survival.gd")
const Search = preload("res://tests/bot.gd")

func _initialize() -> void:
	var specs = Marshalls.base64_to_variant(OS.get_cmdline_user_args()[0])
	for spec in specs:
		var batch
		if spec.has("survival"):
			batch = Survival.Batch.new(spec.kind,spec.weapon,spec.modes,spec.fast,spec.variant)
		elif spec.has("period"):
			batch = Team.new(spec.kind,spec.weapon,spec.choices,spec.period,spec.schedules)
		elif spec.has("policy"):
			batch = Trial.new(spec.policy,spec.params)
		elif spec.has("modes"):
			batch = Balance.Batch.new(spec.kind,spec.modes,spec.fast,spec.cache)
		else:
			batch = Search.Bot.new(spec.kind,spec.weapon,spec.choices,spec.fast,spec.start_wave)
		batch.run()
		print("RESULT ",Marshalls.variant_to_base64({results=batch.results,problems=batch.problems,
			simulated=batch.simulated,reused=batch.reused,restored=batch.restored}))
	quit()
