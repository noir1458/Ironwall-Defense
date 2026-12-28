extends RefCounted
## Branch IDs belong to one hero each. Only this run's ranks are mutable.
const R = preload("res://game/rules.gd")
const Fighter = preload("res://game/fighter.gd")
const LONG_FREEZE_HP := 6
const SPLIT_COOLDOWN := 2125
const TREE := {
	"archer":       ["echo","longbow","pin"],
	"lancer":       ["pierce","breaker","riposte"],
	"swordmaster":  ["arc","cleave","blood"],
	"necromancer":  ["twins","harvest","escort"],
	"mage":         ["winter","shatter","frost"],
	"ninja":        ["split","ambush","vanish"]
}
const NAMES := {
	"echo":"ECHO RAIN", "longbow":"LONGBOW", "pin":"PINNING SHOT",
	"pierce":"LONG THRUST", "breaker":"GUARD BREAK", "riposte":"RIPOSTE",
	"arc":"WIDE ARC", "cleave":"CLEAVE", "blood":"BLOOD OATH",
	"twins":"TWIN SOULS", "harvest":"SOUL HARVEST", "escort":"GRAVE GUARD",
	"winter":"DEEP FREEZE", "shatter":"SHATTER", "frost":"FROST ARMOR",
	"split":"SPLIT STARS", "ambush":"AMBUSH", "vanish":"VANISH"
}
var ranks := {}
# SOUL HARVEST always improves undead. Zero disables its extra claw damage.
var claw_every := 0

func claw_bonus(level: int) -> int:
	return floori(float(level)/claw_every) if claw_every>0 else 0

func rank(id: String) -> int:
	return ranks.get(id,0)

func points(hero: String) -> int:
	var total := 0
	for id in TREE[hero]:
		total += rank(id)
	return total

func max_hp(hero: String) -> int:
	return R.UNITS[hero].hp + 5 * rank(TREE[hero][2])

func hero_stats(hero: String) -> Dictionary:
	var stats: Dictionary = R.UNITS[hero].duplicate()
	stats.hp = max_hp(hero)
	if hero == "archer" and rank("longbow"):
		stats.reach += 100
		stats.damage += rank("longbow")
	elif hero == "necromancer":
		stats.damage += claw_bonus(rank("harvest"))
	elif hero == "ninja" and rank("split")>=3:
		stats.cooldown = SPLIT_COOLDOWN
	return stats

func recall_ms(hero: String) -> float:
	return 4000.0 if hero=="ninja" and rank("vanish") else R.RECALL_MS

func thrust_targets(level: int) -> int:
	return 4 if level>=3 else (3 if level else 2)

func flank_targets(level: int, distance := 1) -> int:
	if distance==0:
		return 0
	if distance==2:
		return 1 if level>=3 else 0
	return 2 if level>=2 else 1

func flank_damage(level: int) -> int:
	return mini(level+1,3)

func summon_hp(level: int) -> int:
	return R.UNITS.undead.hp + maxi(0,level-1)

func summon_bonus(level: int) -> int:
	return floori(level/4.0)

func arc_radius(level: int) -> int:
	return 250 if level>=3 else (200 if level else 125)

func arc_damage(level: int, same_lane: bool) -> int:
	return 5 + (2*maxi(0,level-1) if same_lane else floori(level/4.0))

func freeze_ms(level: int, same_lane: bool, enemy: Fighter) -> int:
	# Check remaining HP at cast time. A hit from an ally can set up a longer freeze.
	if same_lane or enemy.hp<=LONG_FREEZE_HP:
		return 1500 if level else 1000
	return 650

func shatter_damage(level: int, same_lane: bool) -> int:
	return level if same_lane else mini(level,1)

func stars_per_lane(level: int) -> int:
	return 3 if level>=3 else (2 if level else 1)

func skill_label(index: int) -> String:
	var id: String = TREE[R.HEROES[index]][0]
	var level := rank(id)
	if level==0:
		var stats: Dictionary = R.UNITS[R.HEROES[index]]
		return R.SKILLS[index] % R.seconds_label(stats.special) if stats.has("special") else R.SKILLS[index]
	match id:
		"echo": return "RAIN ×2"
		"pierce": return "PIERCE %d" % thrust_targets(level)
		"arc": return "IAIDO %dpx" % arc_radius(level)
		"twins": return "RAISE ×3" if level>=3 else "RAISE ×2"
		"winter": return "FREEZE+"
		"split": return "%d SHURIKEN" % (stars_per_lane(level)*3)
	return ""

# Describe total effects at the displayed rank, including the first unlock.
func description(id: String, level: int) -> String:
	match id:
		"echo":
			if level>=3:
				return "Rain repeats after 0.8s.\n2 DMG, +%d in your lane." % (level-2)
			return "Rain repeats after 0.8s.\nSecond volley deals %d DMG." % level
		"longbow": return "Basic arrows gain 100 range\nand deal +%d damage." % level
		"pin": return "Basic arrows freeze for 0.8s.\n+%d max HP." % (level*5)
		"pierce":
			var side := "Hit %d per side for %d DMG." % [flank_targets(level),flank_damage(level)]
			if level>=3:
				side = "%d per side, %d far • %d DMG each." % [flank_targets(level),flank_targets(level,2),flank_damage(level)]
			return "Pierce %d, rear hits %d DMG.\n" % [thrust_targets(level),2+level] + side
		"breaker": return "The first enemy struck\ntakes +%d damage." % (2*level)
		"riposte": return "Deal 1 DMG back when hit.\n+%d max HP." % (level*5)
		"arc": return "Iaido reaches %d px.\n%d DMG here, %d in other lanes." % [
			arc_radius(level),arc_damage(level,true),arc_damage(level,false)]
		"cleave": return "Combos hit a second foe\nbehind the first for %d DMG." % (3*level)
		"blood": return "Combo kills restore 3 HP.\n+%d max HP." % (level*5)
		"twins": return "Raise in %d lanes per kill.\nUndead get %d HP, +%d DMG." % [
			3 if level>=3 else 2,summon_hp(level),summon_bonus(level)]
		"harvest":
			if claw_every==0:
				return "Undead attacks deal\n+%d damage." % level
			return "Undead +%d DMG. Claws +%d.\nClaws +1 every %d ranks." % [level,claw_bonus(level),claw_every]
		"escort": return "Deploy with an undead ally.\n+%d max HP." % (level*5)
		"winter":
			var duration := "1.5s here or at %d HP or less.\n" % LONG_FREEZE_HP
			if level==1:
				return duration + "Other foes freeze for 0.65s."
			return duration + "Deal %d DMG in your lane." % (level-1)
		"shatter": return "Bolt splash within 100 px.\n%d DMG here, %d in other lanes." % [
			shatter_damage(level,true),shatter_damage(level,false)]
		"frost": return "Freeze attackers for 1s.\n+%d max HP." % (level*5)
		"split":
			if level==1:
				return "2 stars per lane. Side hits\nnow deal 2 DMG each."
			if level>=3:
				return "%d stars per lane every %.3fs.\nExtra stars +%d in own lane." % [
					stars_per_lane(level),SPLIT_COOLDOWN/1000.0,level-1]
			return "%d stars per lane for 2 DMG.\nExtra stars +%d in own lane." % [stars_per_lane(level),level-1]
		"ambush": return "Targets in your own lane\ntake +%d shuriken DMG." % (level*2)
		"vanish": return "Recall takes only 4s.\n+%d max HP." % (level*5)
	return ""
