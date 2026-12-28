extends RefCounted

static func ui(bold := true) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Avenir Next","Apple SD Gothic Neo","Malgun Gothic","Noto Sans CJK KR","Noto Sans KR","DejaVu Sans"])
	f.font_weight = 700 if bold else 500
	return f

static func mono(bold := true) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Courier", "Courier New", "Menlo", "Consolas", "DejaVu Sans Mono", "Liberation Mono"])
	f.font_weight = 700 if bold else 400
	return f

static func text(c: CanvasItem, font: Font, pos: Vector2, value: String, size: int,
		color: Color, center := true, outline := 0, spacing := 3) -> void:
	var lines := value.split("\n")
	var y := pos.y + (font.get_ascent(size) - font.get_descent(size)) / 2.0
	y -= (lines.size()-1) * (size + spacing) / 2.0
	for line in lines:
		var x := pos.x
		if center:
			x -= font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2
		var at := Vector2(x,y).round()
		if outline > 0:
			c.draw_string_outline(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color("0b1b10"))
		c.draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		y += size + spacing
