extends "res://tests/bot.gd".Bot
## Candidate stats belong to one game. Never mutate the shared wall table.
class TrialField extends "res://game/battle.gd":
	var cannon := R.WALL.cannon.duplicate()

	func _wall_stats(kind: String) -> Dictionary:
		return cannon if kind=="cannon" else super._wall_stats(kind)

class TrialGame extends "res://game/siege.gd":
	func _init(params: Dictionary) -> void:
		var battle := TrialField.new()
		if params.has("ms"):
			battle.cannon.cooldown = params.ms
			battle.cannon.damage = params.damage
		if params.has("claw_every"):
			battle.traits.claw_every = params.claw_every
		field = battle
		traits = field.traits
		super()

func _init(policy: String, params: Dictionary):
	var keys := policy.split("/")
	super(keys[0],keys[1],{upgrade=[keys[2]],branch=[keys[3]],lane=[keys[4]]},true,1)
	spec = {policy=policy,params=params,start_wave=1}

func game_for(kind: String) -> Siege:
	var g := TrialGame.new(spec.params)
	g.field.fast_simulation = true
	g.best_round = 12
	g.select_hero(kind)
	return g
