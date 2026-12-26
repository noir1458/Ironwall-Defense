extends Node2D

const UnitSprite = preload("res://view/unit_sprite.gd")
const Letters = preload("res://view/lettering.gd")
const Effects = preload("res://view/effects.gd")
const R = preload("res://game/rules.gd")
var game
var sprites := {}
var font := Letters.mono()
var effects := Effects.new()

func _ready() -> void:
	effects.z_index = 1
	add_child(effects)

func _process(_delta: float) -> void:
	if not game:
		return
	var seen := {}
	for row in game.field.lanes:
		for unit in row:
			_sync(unit, seen)
	for fx in game.field.effects:
		if fx.kind == "death":
			_sync(fx.unit, seen, game.now - fx.born)
	for unit in sprites.keys():
		if not seen.has(unit):
			sprites[unit].queue_free()
			sprites.erase(unit)
	effects.field = game.field
	effects.queue_redraw()

func _sync(unit, seen: Dictionary, death := -1.0) -> void:
	seen[unit] = true
	if not sprites.has(unit):
		var sprite := UnitSprite.new()
		sprite.unit = unit
		sprite.font = font
		sprites[unit] = sprite
		add_child(sprite)
	sprites[unit].refresh(game.now, death)

func _draw() -> void:
	for row in game.field.lanes:
		for unit in row:
			if unit.action == "slam" and not unit.impacted:
				var alpha := 0.70 - cos(unit.elapsed * PI / 105) * 0.25
				for y in R.LANES:
					draw_rect(Rect2(155,y-13,unit.x-155,26),Color(Color("ff4f61"),0.13*alpha))
					draw_line(Vector2(155,y),Vector2(unit.x,y),Color(Color("ff4f61"),0.78*alpha),2)
					draw_colored_polygon([Vector2(161,y),Vector2(175,y-7),Vector2(175,y+7)],Color(Color("ff4f61"),0.86*alpha))
