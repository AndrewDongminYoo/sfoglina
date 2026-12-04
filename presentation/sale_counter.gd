extends Control

const CUSTOMER_PORTRAIT := preload("res://assets/customer_portrait.png")
const PASTA_BAG := preload("res://assets/pasta_bag.png")

var packed := false
var sealed := false
var sold := false


func _init() -> void:
	custom_minimum_size = Vector2(230, 166)
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_style_box(_panel(), Rect2(Vector2.ZERO, size))
	draw_texture_rect(CUSTOMER_PORTRAIT, Rect2(80, 10, 150, 150), false)
	if packed or sold:
		draw_texture_rect(PASTA_BAG, Rect2(0, 60, 100, 100), false)
		if sealed:
			_draw_sticker()


func _draw_sticker() -> void:
	# Match the tilt of the front label in the bag texture.
	draw_set_transform(Vector2(47, 110), 0.065)
	draw_rect(Rect2(-24, -8, 48, 16), Color("#f6e7c4"))
	draw_string(
		ThemeDB.fallback_font,
		Vector2(-24, 4),
		"SFOGLINA",
		HORIZONTAL_ALIGNMENT_CENTER,
		48,
		9,
		Color("#303b2c")
	)
	draw_set_transform(Vector2.ZERO)


func _panel() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.15, 0.14, 0.95)
	style.set_corner_radius_all(8)
	return style
