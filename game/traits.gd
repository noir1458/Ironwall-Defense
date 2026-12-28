extends RefCounted
## Branch IDs belong to one hero each. Only this run's ranks are mutable.
const R = preload("res://game/rules.gd")
const Fighter = preload("res://game/fighter.gd")
const COVER_COST := 4
const COVER_UNLOCK := 4
const COVER_PER_LANE := 5
const COVER_PER_ENEMY := 2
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
const KO_NAMES := {
	"echo":"메아리 화살비", "longbow":"장궁", "pin":"속박 화살",
	"pierce":"긴 창", "breaker":"방어 파괴", "riposte":"반격",
	"arc":"광역 발도", "cleave":"가르기", "blood":"피의 맹세",
	"twins":"쌍둥이 영혼", "harvest":"영혼 수확", "escort":"무덤지기",
	"winter":"한파", "shatter":"파편", "frost":"서리 갑옷",
	"split":"분열 표창", "ambush":"기습", "vanish":"은신"
}
const SKILL := {
	"echo":"hail", "longbow":"fork", "pin":"siphon",
	"pierce":"impale", "breaker":"skewer", "riposte":"parry",
	"arc":"shock", "cleave":"whirl", "blood":"revive",
	"twins":"legion", "harvest":"drain", "escort":"guard",
	"winter":"blizzard", "shatter":"nova", "frost":"ice",
	"split":"mist", "ambush":"venom", "vanish":"smoke"
}
# A skill uses a single rank. Evolution replaces its first effect.
const LEARN_AT := 2
const EVOLVE_AT := 4
# Localized entries contain the skill name, evolved name and shared effect. Times use ms.
const SKILL_INFO := {
	"hail": {power=[100, 200], timed=true,
		ko=["진눈깨비", "우박 폭풍", "화살비가 체력 6 이하 적을\n%s초간 얼립니다."],
		en=["Sleet", "Hailstorm", "Rain freezes foes at ≤6 HP\nfor %ss."]},
	"fork": {power=[1, 2],
		ko=["갈래 화살", "부채꼴 사격", "기본 사격이 사거리 내 뒤쪽 적\n%d명에게도 적중합니다."],
		en=["Forked Shot", "Fan Shot", "Extra targets behind the first\nwithin range: %d."]},
	"siphon": {power=[1, 2],
		ko=["생명 화살", "영혼 화살", "기본 사격으로 처치할 때마다\n체력을 %d 회복합니다."],
		en=["Life Arrow", "Soul Arrow", "Heal %d HP per kill\nwith basic shots."]},
	"impale": {power=[100, 200], timed=true,
		ko=["발 묶기", "서릿발 창", "측면에서 맞은 중장갑병과 보스를\n%s초간 얼립니다."],
		en=["Snare", "Ice Lance", "Freeze flanked brutes and bosses\nfor %ss."]},
	"skewer": {power=[3, 6],
		ko=["파쇄창", "공성창", "첫 대상이 중장갑병이나 보스면\n추가 피해를 %d 줍니다."],
		en=["Heavy Spear", "Siege Spear", "Deal +%d to the front target\nif it is a brute or boss."]},
	"parry": {power=[2, 4],
		ko=["받아치기", "철벽", "매 라운드 처음 %d회\n피해를 막습니다."],
		en=["Parry", "Iron Guard", "Block the first %d hits\neach round."]},
	"shock": {power=[300, 600], timed=true,
		ko=["칼바람", "폭풍 발도", "발도에 맞은 적을\n%s초간 얼립니다."],
		en=["Gale", "Tempest", "Iaido freezes its targets\nfor %ss."]},
	"whirl": {power=[3, 4],
		ko=["회전 베기", "회오리 베기", "연속 공격이 최대 %d명까지\n적을 가릅니다."],
		en=["Whirl", "Whirlwind", "Combos cleave through\nup to %d enemies."]},
	"revive": {power=[30, 60],
		ko=["불굴", "불사", "라운드당 한 번, 치명상을 입으면\n최대 체력의 %d%%로 부활합니다."],
		en=["Last Stand", "Rebirth", "Survive a lethal hit at %d%% HP\nonce per round."]},
	"legion": {power=[1, 2],
		ko=["망자의 행군", "망자의 군단", "매 라운드 첫 출전 시 다른 줄\n%d곳에 언데드를 하나씩 보냅니다."],
		en=["Dead March", "Legion", "First deployment summons aid\nin other lanes (%d per round)."]},
	"drain": {power=[1, 2],
		ko=["흡혈", "생명 흡수", "발톱이 적중할 때마다\n체력을 %d 회복합니다."],
		en=["Leech", "Soul Drain", "Heal %d HP on each\nsuccessful claw hit."]},
	"guard": {power=[5, 10],
		ko=["친위대", "불멸의 호위", "호위 언데드의 최대 체력과\n현재 체력이 %d 증가합니다."],
		en=["Vanguard", "Death Guard", "Your escort gains\n%d extra HP."]},
	"blizzard": {power=[1, 2],
		ko=["눈보라", "대설", "다른 줄의 선두가 체력 6 이하면\n한파로 피해를 %d 줍니다."],
		en=["Snowfall", "Blizzard", "Freeze hits the front of other\nlanes for %d if at ≤6 HP."]},
	"nova": {power=[140, 185],
		ko=["서리 폭발", "빙하 폭발", "마법탄의 파편 반경이\n%d까지 늘어납니다."],
		en=["Frost Nova", "Glacial Nova", "Bolt splash radius\nincreases to %d px."]},
	"ice": {power=[500, 1000], timed=true,
		ko=["얼음 장벽", "빙벽", "피격 시 공격자의 줄 전체를\n%s초간 얼립니다."],
		en=["Ice Wall", "Glacier", "When hit, freeze the attacker's\nlane for %ss."]},
	"mist": {power=[75, 150], timed=true,
		ko=["냉기 표창", "얼음 표창", "자기 줄에서 표창에 맞은 적을\n%s초간 얼립니다."],
		en=["Chill Stars", "Ice Stars", "Stars freeze foes in your lane\nfor %ss."]},
	"venom": {power=[1, 2],
		ko=["독 표창", "맹독 표창", "표창에 맞고 체력이 %d 이하로\n남은 일반 적을 처치합니다."],
		en=["Venom", "Death Mark", "Execute non-bosses left with\n%d HP or less after a star."]},
	"smoke": {power=[1, 2], scope={ko=["자기 줄","모든 줄"],en=["your lane","all lanes"]},
		ko=["연막", "암흑 장막", "매 라운드 첫 출전 시\n%s 적을 1.5초간 얼립니다."],
		en=["Smoke", "Blackout", "First deployment each round\nfreezes %s for 1.5s."]},
}
var ranks := {}
# SOUL HARVEST always improves undead. Zero disables its extra claw damage.
var claw_every := 0

func claw_bonus(level: int) -> int:
	return floori(float(level)/claw_every) if claw_every>0 else 0

func rank(id: String) -> int:
	return ranks.get(id,0)

func available_skills(hero: String) -> Array[String]:
	var result: Array[String] = []
	for root in TREE[hero]:
		var id: String = SKILL[root]
		if rank(id)<2 and rank(root)>=(LEARN_AT if rank(id)==0 else EVOLVE_AT):
			result.append(id)
	return result

func power(id: String) -> int:
	var level := rank(id)
	if not level:
		return 0
	return SKILL_INFO[id].power[level-1]

func root_for(id: String) -> String:
	return id if id in SKILL else SKILL.find_key(id)

func title(id: String, level: int, language: String) -> String:
	if id in SKILL:
		return KO_NAMES[id] if language=="ko" else NAMES[id]
	return SKILL_INFO[id][language][clampi(level,1,2)-1]

func points(hero: String) -> int:
	var total := 0
	for id in TREE[hero]:
		total += rank(id) + rank(SKILL[id])
	return total

# Both learning and evolving cost a reward, just like a core rank.
func survival_points(hero: String) -> int:
	var root: String = TREE[hero][2]
	return rank(root) + rank(SKILL[root])

func cover_limit(hero: String, preview := "") -> int:
	var root: String = TREE[hero][2]
	var skill: String = SKILL[root]
	var spent := survival_points(hero) + int(preview==root or preview==skill)
	var evolved := rank(skill)+int(preview==skill)==2
	return spent-COVER_UNLOCK+1+int(evolved) if spent>=COVER_UNLOCK else 0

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

# Describe total effects at the displayed rank, including the first unlock.
func description(id: String, level: int, language := "en") -> String:
	if id in SKILL_INFO:
		var info: Dictionary = SKILL_INFO[id]
		var value: int = info.power[clampi(level,1,2)-1]
		if info.has("scope"):
			return info[language][2] % info.scope[language][value-1]
		if info.get("timed",false):
			return info[language][2] % String.num(value/1000.0,3)
		return info[language][2] % value
	if language=="ko":
		return _korean(id,level)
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

func _korean(id: String, level: int) -> String:
	match id:
		"echo":
			if level>=3:
				return "0.8초 뒤 두 번째 화살비\n전체 피해 2, 자기 줄 추가 피해 %d" % (level-2)
			return "0.8초 뒤 두 번째 화살비가\n모든 적에게 피해를 %d 줍니다." % level
		"longbow": return "기본 사격의 사거리 +100\n피해 +%d" % level
		"pin": return "기본 사격으로 0.8초 빙결\n최대 체력 +%d" % (level*5)
		"pierce": return "정면 %d명 관통, 뒤쪽 피해 %d\n인접 줄 %d명%s, 피해 %d" % [
			thrust_targets(level),2+level,flank_targets(level),", 먼 줄 1명" if level>=3 else "",flank_damage(level)]
		"breaker": return "맨 앞의 적에게\n추가 피해를 %d 줍니다." % (2*level)
		"riposte": return "피격 시 반격 피해 1\n최대 체력 +%d" % (level*5)
		"arc": return "발도 반경 %d\n자기 줄 피해 %d, 다른 줄 피해 %d" % [arc_radius(level),arc_damage(level,true),arc_damage(level,false)]
		"cleave": return "연속 공격으로 뒤쪽 적에게도\n피해를 %d 줍니다." % (3*level)
		"blood": return "연속 공격으로 처치 시 체력 3 회복\n최대 체력 +%d" % (level*5)
		"twins": return "발톱으로 처치 시 %d개 줄에 소환\n언데드 체력 %d, 피해 +%d" % [3 if level>=3 else 2,summon_hp(level),summon_bonus(level)]
		"harvest": return "언데드의 공격 피해가\n%d 증가합니다." % level
		"escort": return "출전 시 호위 언데드 1명 소환\n최대 체력 +%d" % (level*5)
		"winter": return "자기 줄 또는 체력 %d 이하 1.5초 빙결\n그 외 0.65초%s" % [LONG_FREEZE_HP,", 자기 줄 피해 %d" % (level-1) if level>1 else ""]
		"shatter": return "마법탄 반경 100 안에 파편 피해\n자기 줄 %d, 다른 줄 %d" % [shatter_damage(level,true),shatter_damage(level,false)]
		"frost": return "공격자를 1초간 빙결\n최대 체력 +%d" % (level*5)
		"split": return "줄마다 표창 %d개%s\n%s" % [stars_per_lane(level),", 2.125초 간격" if level>=3 else "", "다른 줄 피해 2" if level==1 else "자기 줄 추가 표창 피해 +%d" % (level-1)]
		"ambush": return "자기 줄의 적에게 주는\n표창 피해 +%d" % (level*2)
		"vanish": return "회수 후 4초 뒤 재배치\n최대 체력 +%d" % (level*5)
	return ""
