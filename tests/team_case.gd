extends "res://tests/bot.gd".Bot
## One hero, one weapon and one candidate. Keep checkpoints local to the candidate.
class TeamTraits extends "res://game/traits.gd":
	var period: int

	func hero_stats(hero: String) -> Dictionary:
		var stats := super.hero_stats(hero)
		if hero in ["archer","mage","swordmaster"]:
			stats.special = period
		elif hero!="ninja" or rank("split")>=3:
			stats.cooldown = period
		return stats

class TeamGame extends "res://game/siege.gd":
	var intervals: Dictionary

	func _init(period: int, timing: Dictionary) -> void:
		var trial := TeamTraits.new()
		trial.period = period
		field.traits = trial
		traits = trial
		intervals = timing
		super()

	func _enemy_interval_ms(lane: int) -> int:
		return intervals[wave][lane] if wave in intervals else super._enemy_interval_ms(lane)

var timing: Dictionary

func _init(kind: String, second: String, selected: Dictionary, period: int, schedules: Array):
	super(kind,second,selected,true,1)
	spec.period = period
	spec.schedules = schedules

func run() -> void:
	for schedule in spec.schedules:
		timing = schedule
		var start := results.size()
		super.run()
		for i in range(start,results.size()):
			var campaign: Dictionary = results[i]
			if campaign.is_empty() or campaign.rounds.size()!=mini(LAST_WAVE,campaign.cleared+1) or (campaign.hp>0)!=(campaign.cleared==LAST_WAVE):
				problems.append("Incomplete campaign for "+hero)
				return
			# Retain the complete HP history without shipping all battle details.
			results[i] = {id=campaign.id,hp=campaign.rounds.map(func(row): return row.castle_hp)}

func decision(g: Siege, lane: int) -> String:
	# Two schedules may share their opening only until the first differing spawn.
	return super.decision(g,lane) + JSON.stringify(timing.get(g.wave+1,[]))

func game_for(kind: String) -> Siege:
	var g := TeamGame.new(spec.period,timing)
	g.field.fast_simulation = true
	g.best_round = 12
	g.select_hero(kind)
	return g
