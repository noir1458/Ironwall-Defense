extends RefCounted

# Each key holds the end time in ms, offset, scale, angle, opacity and easing.
const KEYS := {
	"enter": [
		[518.4, Vector2(0, -7), Vector2(1.34, 1.34), 0.05, 1, Tween.TRANS_BACK, Tween.EASE_OUT],
		[720, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BOUNCE, Tween.EASE_OUT]
	],
	"slam": [
		[420, Vector2(4, 2), Vector2(1.12, 0.9), 0.22, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[545, Vector2(0, -22), Vector2(0.9, 1.16), -0.08, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[640, Vector2(0, 3), Vector2(1.3, 0.7), -0.2, 1, Tween.TRANS_CUBIC, Tween.EASE_IN],
		[795, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"jump": [
		[80, Vector2(0, 2), Vector2(1.12, 0.86), 0, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[225, Vector2(0, -19), Vector2(0.92, 1.1), 0, 1, Tween.TRANS_SINE, Tween.EASE_OUT],
		[330, Vector2(0, 1), Vector2(1.2, 0.78), 0, 1, Tween.TRANS_QUAD, Tween.EASE_IN],
		[445, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"shoot": [
		[120, Vector2(-3, 0), Vector2(1.08, 0.94), -0.04, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[195, Vector2(3, 0), Vector2(0.94, 1.06), 0.04, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[300, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"rain": [
		[130, Vector2(0, 3), Vector2(1.1, 0.9), 0.08, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[235, Vector2(0, -5), Vector2(0.94, 1.08), -0.08, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[370, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"throw": [
		[115, Vector2(-7, 2), Vector2(1.08, 0.93), -0.2, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[197, Vector2(9, -2), Vector2(0.94, 1.07), 0.07, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[322, Vector2(0, 0), Vector2(1, 1), -0.08, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"thrust": [
		[130, Vector2(-6, 1), Vector2(0.96, 1.04), -0.025, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[215, Vector2(11, 0), Vector2(1.08, 0.94), 0.025, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[365, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"combo": [
		[110, Vector2(-4, 0), Vector2(1, 1), -0.12, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[190, Vector2(5, 0), Vector2(1, 1), 0.16, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[245, Vector2(-2, 0), Vector2(1, 1), -0.09, 1, Tween.TRANS_QUAD, Tween.EASE_IN_OUT],
		[325, Vector2(5, 0), Vector2(1, 1), -0.18, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[380, Vector2(-3, 0), Vector2(1, 1), 0.08, 1, Tween.TRANS_QUAD, Tween.EASE_IN_OUT],
		[475, Vector2(8, 0), Vector2(1.08, 0.94), 0.2, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[565, Vector2(8, 0), Vector2(1.08, 0.94), 0.08, 1, Tween.TRANS_SINE, Tween.EASE_OUT],
		[715, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"iaido": [
		[210, Vector2(-3, 2), Vector2(1.04, 0.96), -0.16, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[265, Vector2(18, 0), Vector2(0.95, 1.05), 0.08, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[355, Vector2(4, 0), Vector2(0.95, 1.05), 0.02, 1, Tween.TRANS_SINE, Tween.EASE_OUT],
		[520, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"claw": [
		[125, Vector2(-4, 0), Vector2(0.95, 1.05), -0.08, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[230, Vector2(6, 0), Vector2(1.06, 0.94), 0.1, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[375, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
	"die": [
		[90, Vector2(5, 3), Vector2(1.28, 0.66), 0, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[280, Vector2(0, -14), Vector2(1.48, 1.34), 0, 0, Tween.TRANS_CUBIC, Tween.EASE_OUT]
	],
	"swoosh": [
		[95, Vector2(-2, 0), Vector2(1.08, 0.94), -0.05, 1, Tween.TRANS_QUAD, Tween.EASE_OUT],
		[185, Vector2(3, 0), Vector2(0.96, 1.04), 0.06, 1, Tween.TRANS_CUBIC, Tween.EASE_OUT],
		[305, Vector2(0, 0), Vector2(1, 1), 0, 1, Tween.TRANS_BACK, Tween.EASE_OUT]
	],
}
const IMPACT := {
	"slam": 640,
	"jump": 330,
	"shoot": 195,
	"rain": 235,
	"throw": 197,
	"thrust": 215,
	"combo": 475,
	"iaido": 265,
	"claw": 230,
	"swoosh": 185,
}

static func duration(move: String) -> float:
	return KEYS[move][-1][0]

static func pose(move: String, ms: float) -> Array:
	var prev := [0, Vector2.ZERO, Vector2.ONE, 0.0, 1.0]
	if move == "enter":
		prev = [0, Vector2(8, 10), Vector2(0.18, 0.18), -0.1, 0.0]
	elif move == "throw":
		prev[3] = -0.08
	for key in KEYS[move]:
		if ms <= key[0]:
			var t: float = Tween.interpolate_value(0.0, 1.0, ms - prev[0], key[0] - prev[0], key[5], key[6])
			return [prev[1].lerp(key[1], t), prev[2].lerp(key[2], t), lerpf(prev[3], key[3], t), lerpf(prev[4], key[4], t)]
		prev = key
	return [prev[1], prev[2], prev[3], prev[4]]
