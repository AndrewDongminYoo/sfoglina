extends Control

## Simple customer and paper-bag silhouettes beside the existing workbench.
var packed := false
var sold := false


func _init() -> void:
	custom_minimum_size = Vector2(290, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var coat := Color(0.55, 0.52, 0.48)
	var skin := Color(0.85, 0.69, 0.53)
	draw_style_box(_panel(), Rect2(0, 0, 290, 150))
	draw_circle(Vector2(82, 53), 25, skin)
	draw_arc(Vector2(82, 50), 25, PI, TAU, 20, Color(0.22, 0.17, 0.13), 12, true)
	draw_style_box(_coat(coat), Rect2(39, 82, 86, 60))
	draw_circle(Vector2(74, 54), 2, Color(0.15, 0.12, 0.1))
	draw_circle(Vector2(91, 54), 2, Color(0.15, 0.12, 0.1))
	draw_arc(Vector2(82, 62), 7, 0, PI, 12, Color(0.35, 0.2, 0.16), 2, true)
	if packed or sold:
		var bag := Rect2(183, 41, 66, 95)
		draw_rect(bag, Color(0.65, 0.48, 0.3))
		draw_rect(Rect2(183, 41, 66, 12), Color(0.75, 0.58, 0.39))
		draw_rect(Rect2(196, 70, 40, 35), Color(0.93, 0.87, 0.72))
		draw_line(Vector2(201, 86), Vector2(230, 86), Color(0.62, 0.44, 0.23), 3)


func _panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.15, 0.14, 0.95)
	style.set_corner_radius_all(8)
	return style


func _coat(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(18)
	return style
