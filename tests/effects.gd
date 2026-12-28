extends SceneTree
## Isolate the signature on the same wave, with a fresh castle for each case.
const Archive = preload("res://tests/trial.gd")
const Siege = preload("res://game/siege.gd")
const R = preload("res://game/rules.gd")
const CASES := {
	"swordmaster": {"original":0, "radius125":6, "damage5":7, "own_only":12, "hero_pass":6},
	"mage": {"original":0, "no_damage":0, "no_freeze":12, "own_only":12, "hero_pass":6},
}

# At the time of the first hero comparison, all runners got the longer freeze.
class HeroPass extends "res://game/traits.gd":
	func hero_stats(hero: String) -> Dictionary:
		var stats := super.hero_stats(hero)
		stats.special = 5000 if hero=="mage" else 10000
		return stats

	func freeze_ms(level: int, same_lane: bool, enemy: Fighter) -> int:
		if same_lane or enemy.kind=="runner":
			return 1500 if level else 1000
		return 650

class Variant extends Archive.TrialTraits:
	var scenario: String

	func arc_radius(level: int) -> int:
		return 125 if scenario=="radius125" else super.arc_radius(level)

	func arc_damage(level: int, same_lane: bool) -> int:
		if scenario=="own_only" and not same_lane:
			return 0
		return 5 if scenario=="damage5" else super.arc_damage(level,same_lane)

	func freeze_ms(level: int, same_lane: bool, enemy: Fighter) -> int:
		if scenario=="no_freeze" or (scenario=="own_only" and not same_lane):
			return 0
		return super.freeze_ms(level,same_lane,enemy)

class Meter extends Archive.LegacyBattle:
	var measuring := false
	var casts := 0
	var hits := 0
	var peak := 0
	var total := 0
	var side := 0
	var finishes := 0

	func _impact(unit: Fighter) -> void:
		measuring = unit.action=="iaido"
		if measuring:
			hits = 0
			casts += 1
		super._impact(unit)
		measuring = false

	func _special() -> void:
		if not hero or hero.kind!="mage" or now<hero.special_at:
			super._special()
			return
		hits = 0
		measuring = true
		super._special()
		measuring = false
		if hero.special_at>now:
			casts += 1

	func damage(unit: Fighter, amount: int, attacker: Fighter = null) -> bool:
		if measuring and unit and unit.alive and amount>0:
			hits += 1
			peak = maxi(peak,hits)
			var dealt := mini(unit.hp,amount)
			total += dealt
			if unit.lane!=hero.lane:
				side += dealt
			if dealt==unit.hp:
				finishes += 1
		return super.damage(unit,amount,attacker)

class Experiment extends Siege:
	var meter := Meter.new()

	func _init(scenario: String) -> void:
		if scenario=="hero_pass":
			meter.traits = HeroPass.new()
		else:
			var variant := Variant.new()
			variant.scenario = scenario
			meter.traits = variant
		field = meter
		traits = field.traits
		super()

	# Keep the hero comparison on its original fourth boss wave.
	func _enemy_interval_ms(lane: int) -> int:
		return 1800 if lane==2 else 900

func _initialize() -> void:
	var errors := 0
	for hero in CASES:
		for scenario in CASES[hero]:
			var g := Experiment.new(scenario)
			g.wave = 11
			g.plan = R.standard_wave_plan(12)
			g.best_round = 12
			g.select_hero(hero)
			var f := g.meter
			f.slots = ["wood","cross"]
			f.attack_level = 3
			# Winter rank 1 has the full duration and no direct damage.
			g.traits.ranks[g.traits.TREE[hero][0]] = 1 if scenario=="no_damage" else 11
			g.queue_hero(1)
			g.start_round()
			g.step(300000)
			var loss := R.CASTLE_HP-f.castle_hp
			print(hero," ",scenario," castle_loss=",loss," ms=",g.now," kills=",f.kills,
				" casts=",f.casts," peak=",f.peak," signature_kills=",f.finishes,
				" damage=",f.total," side_damage=",f.side)
			if g.active or loss!=CASES[hero][scenario]:
				push_error("%s %s expected castle loss %d" % [hero,scenario,CASES[hero][scenario]])
				errors += 1
	print("EFFECTS errors=",errors)
	quit(int(errors>0))
