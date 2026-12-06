class_name SaveNotice
extends Label

## A short line at the top of the screen while the shop save cannot be written.

const TEXT := "기록을 저장하지 못하고 있어요. 지금 게임을 끄면 이번 진행이 사라질 수 있어요."


func _init() -> void:
	name = "SaveNotice"
	text = TEXT
	# Right of the left column and above the customer, inside the 900×600 safe area.
	position = Vector2(320, 20)
	custom_minimum_size.x = 360
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_color_override("font_color", Color(1.0, 0.93, 0.85))
	add_theme_font_size_override("font_size", 15)
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.45, 0.12, 0.08, 0.85)
	background.set_corner_radius_all(6)
	background.set_content_margin_all(8)
	add_theme_stylebox_override("normal", background)
	hide()


## Show the notice while the store's latest attempt failed; a null store never saves.
func refresh(store: ShopSave) -> void:
	visible = store != null and store.saving_off
