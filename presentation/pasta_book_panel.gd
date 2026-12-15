class_name PastaBookPanel
extends PanelContainer

## The recipe book over the workbench, drawn as an open hardcover book.
## The left page lists the forms of one chapter in slots; the right page shows the selected form.
## Turning past the last form of chapter 1 opens the chapter 2 spread, once the book shows it.
## A recorded form shows its illustration and a seal; a form not yet recorded shows a silhouette.
## It covers the screen and stops the mouse, so bench input does not reach the scene.
## While it is open it keeps the keyboard focus, so Tab cannot reach the buttons behind it.

signal closed

const BOOK := preload("res://assets/recipe_book/book_spread.png")
const FONT := preload("res://assets/fonts/NanumMyeongjo-Regular.ttf")
const FONT_BOLD := preload("res://assets/fonts/NanumMyeongjo-Bold.ttf")
const ILLUSTRATIONS := {
	"farfalle": preload("res://assets/recipe_book/farfalle.png"),
	"lasagna": preload("res://assets/recipe_book/lasagna.png"),
	"lasagne_ricce": preload("res://assets/recipe_book/lasagne_ricce.png"),
	"linguine": preload("res://assets/recipe_book/linguine.png"),
	"pappardelle": preload("res://assets/recipe_book/pappardelle.png"),
	"reginette": preload("res://assets/recipe_book/reginette.png"),
	"spaghetti": preload("res://assets/recipe_book/spaghetti.png"),
	"tagliatelle": preload("res://assets/recipe_book/tagliatelle.png"),
}
const SILHOUETTES := {
	"farfalle": preload("res://assets/recipe_book/farfalle_silhouette.png"),
	"lasagna": preload("res://assets/recipe_book/lasagna_silhouette.png"),
	"lasagne_ricce": preload("res://assets/recipe_book/lasagne_ricce_silhouette.png"),
	"linguine": preload("res://assets/recipe_book/linguine_silhouette.png"),
	"pappardelle": preload("res://assets/recipe_book/pappardelle_silhouette.png"),
	"reginette": preload("res://assets/recipe_book/reginette_silhouette.png"),
	"spaghetti": preload("res://assets/recipe_book/spaghetti_silhouette.png"),
	"tagliatelle": preload("res://assets/recipe_book/tagliatelle_silhouette.png"),
}
## Colors sampled from the book art and the approved mock.
const INK := Color("4a2a14")
const INK_FADED := Color("8a6a4a")
const LEATHER := Color("60270d")
const GOLD := Color("c8923a")
const SEAL := Color("7b0e0b")
const SEAL_TEXT := Color("f7d9b0")
const BUTTON_TEXT := Color("f3dcb0")
const RECORDED_LINE := "손님이 알아봤어요"
const UNRECORDED_LINE := "아직 손님이 알아보지 못했어요"
## The slot groups of each chapter's spread: a label and its forms.
const CHAPTER_GROUPS := [
	[
		["손으로 써는 면", PastaBook.CUT_FORMS],
		["압출기로 뽑는 면", PastaBook.EXTRUDED],
	],
	[["가장자리가 물결치는 면", PastaBook.CHAPTER_TWO]],
]

var page := 0
var picture := TextureRect.new()
var title := Label.new()
var status := Label.new()
var note := Label.new()
var locked := Label.new()
var seal := Label.new()
var unknown := Label.new()
var progress := ProgressBar.new()
var progress_label := Label.new()
var slots: Array[RecipeSlot] = []
var _chapters: Array[VBoxContainer] = []
var _book := PastaBook.new()
var _extruder_owned := false
var _previous := Button.new()
var _next := Button.new()
var _page_label := Label.new()
var _close := Button.new()


func _init() -> void:
	name = "PastaBookPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := StyleBoxFlat.new()
	shade.bg_color = Color(0.05, 0.03, 0.02, 0.72)
	add_theme_stylebox_override("panel", shade)
	theme = _book_theme()
	var frame := AspectRatioContainer.new()
	frame.ratio = float(BOOK.get_width()) / BOOK.get_height()
	add_child(frame)
	var cover := TextureRect.new()
	cover.name = "Book"
	cover.texture = BOOK
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_SCALE
	frame.add_child(cover)
	cover.add_child(_left_page())
	cover.add_child(_right_page())
	_close.name = "CloseBook"
	_close.text = "닫기"
	_close.pressed.connect(close_book)
	_close.add_theme_stylebox_override("normal", _tab_box(SEAL))
	_close.add_theme_stylebox_override("hover", _tab_box(SEAL.lightened(0.15)))
	_close.add_theme_stylebox_override("pressed", _tab_box(SEAL.darkened(0.2)))
	_close.add_theme_stylebox_override("focus", _tab_box(SEAL.lightened(0.15), GOLD))
	for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		_close.add_theme_color_override(color_name, SEAL_TEXT)
	_close.add_theme_font_size_override("font_size", 13)
	_place(_close, Rect2(0.86, 0.015, 0.06, 0.06))
	cover.add_child(_close)


func show_book(book: PastaBook, extruder_owned: bool) -> void:
	_book = book
	_extruder_owned = extruder_owned
	page = 0
	_show_page()
	show()
	_close.grab_focus()


func next_page() -> void:
	select(page + 1)


func previous_page() -> void:
	select(page - 1)


func select(index: int) -> void:
	page = clampi(index, 0, _book.shown_forms().size() - 1)
	_show_page()


func close_book() -> void:
	_close.release_focus()
	hide()
	closed.emit()


func _enter_tree() -> void:
	get_viewport().gui_focus_changed.connect(_keep_focus)


func _exit_tree() -> void:
	get_viewport().gui_focus_changed.disconnect(_keep_focus)


## Focus that leaves the open book goes back to its close button.
func _keep_focus(control: Control) -> void:
	if visible and control != null and not is_ancestor_of(control):
		_close.grab_focus.call_deferred()


func _left_page() -> Control:
	var column := VBoxContainer.new()
	column.name = "LeftPage"
	column.add_theme_constant_override("separation", 6)
	_place(column, Rect2(0.135, 0.115, 0.335, 0.72))
	var heading := Label.new()
	heading.text = "레시피북"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font", FONT_BOLD)
	heading.add_theme_font_size_override("font_size", 26)
	column.add_child(heading)
	column.add_child(_gold_rule())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var caption := Label.new()
	caption.text = "손님이 알아본 면"
	caption.add_theme_font_size_override("font_size", 13)
	row.add_child(caption)
	progress.show_percentage = false
	progress.custom_minimum_size.y = 8
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.add_theme_stylebox_override("background", _bar_box(Color(0.43, 0.31, 0.2, 0.18)))
	progress.add_theme_stylebox_override("fill", _bar_box(GOLD))
	row.add_child(progress)
	progress_label.add_theme_font_override("font", FONT_BOLD)
	progress_label.add_theme_font_size_override("font_size", 13)
	row.add_child(progress_label)
	column.add_child(row)
	for groups: Array in CHAPTER_GROUPS:
		var chapter := _chapter_slots(groups)
		_chapters.append(chapter)
		column.add_child(chapter)
	return column


func _chapter_slots(groups: Array) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	for group: Array in groups:
		var label := Label.new()
		label.text = group[0]
		label.add_theme_color_override("font_color", INK_FADED)
		label.add_theme_font_size_override("font_size", 12)
		column.add_child(label)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		for form: String in group[1]:
			var slot := RecipeSlot.new(form)
			slot.pressed.connect(select.bind(PastaBook.FORMS.find(form)))
			slots.append(slot)
			grid.add_child(slot)
		column.add_child(grid)
	return column


func _right_page() -> Control:
	var column := VBoxContainer.new()
	column.name = "RightPage"
	column.add_theme_constant_override("separation", 4)
	_place(column, Rect2(0.545, 0.115, 0.325, 0.72))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT_BOLD)
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 13)
	column.add_child(status)
	var hero := Control.new()
	hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero.custom_minimum_size.y = 120
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# The art is about 150 px, so it stays near half the page width to keep its line work sharp.
	_place(picture, Rect2(0.25, 0.06, 0.5, 0.88))
	hero.add_child(picture)
	unknown.text = "?"
	unknown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	unknown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	unknown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	unknown.add_theme_font_override("font", FONT_BOLD)
	unknown.add_theme_font_size_override("font_size", 52)
	unknown.add_theme_color_override("font_color", Color(0.43, 0.31, 0.2, 0.6))
	hero.add_child(unknown)
	_stamp(seal, 58, 14)
	seal.anchor_left = 1.0
	seal.anchor_right = 1.0
	seal.offset_left = -66
	seal.offset_right = -8
	seal.offset_top = 0
	seal.offset_bottom = 58
	hero.add_child(seal)
	column.add_child(hero)
	column.add_child(_gold_rule())
	for label: Label in [note, locked]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 15)
		column.add_child(label)
	locked.text = PastaBook.LOCKED_LINE
	locked.add_theme_color_override("font_color", SEAL)
	locked.add_theme_font_size_override("font_size", 13)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	for entry in [[_previous, "‹ 이전", previous_page], [_next, "다음 ›", next_page]]:
		var button: Button = entry[0]
		button.text = entry[1]
		button.pressed.connect(entry[2])
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(state, _pill_box(state))
		for color_name in [
			"font_color", "font_hover_color", "font_focus_color", "font_pressed_color"
		]:
			button.add_theme_color_override(color_name, BUTTON_TEXT)
		button.add_theme_color_override("font_disabled_color", BUTTON_TEXT.darkened(0.45))
		button.add_theme_font_size_override("font_size", 13)
	buttons.add_child(_previous)
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.add_theme_font_size_override("font_size", 13)
	buttons.add_child(_page_label)
	buttons.add_child(_next)
	return column


func _show_page() -> void:
	var forms := _book.shown_forms()
	var form := forms[page]
	var recorded := _book.is_recorded(form)
	title.text = PastaBook.NAMES[form]
	note.text = PastaBook.NOTES[form]
	# The note is the player's guide to an unrecorded form, so it keeps full ink in both states.
	note.add_theme_color_override("font_color", INK)
	status.text = RECORDED_LINE if recorded else UNRECORDED_LINE
	status.add_theme_color_override("font_color", SEAL if recorded else INK_FADED)
	locked.visible = PastaBook.EXTRUDED.has(form) and not _extruder_owned
	picture.texture = ILLUSTRATIONS[form] if recorded else SILHOUETTES[form]
	seal.visible = recorded
	unknown.visible = not recorded
	_chapters[0].visible = PastaBook.CHAPTER_ONE.has(form)
	_chapters[1].visible = PastaBook.CHAPTER_TWO.has(form)
	for index in slots.size():
		var slot_form := slots[index].form
		var slot_recorded := _book.is_recorded(slot_form)
		var slot_locked := PastaBook.EXTRUDED.has(slot_form) and not _extruder_owned
		slots[index].show_state(slot_recorded, slot_locked, index == page)
	var count := forms.filter(_book.is_recorded).size()
	progress.max_value = forms.size()
	progress.value = count
	progress_label.text = "%d / %d" % [count, forms.size()]
	_page_label.text = "%d / %d" % [page + 1, forms.size()]
	_previous.disabled = page == 0
	_next.disabled = page == forms.size() - 1
	_link_focus()


## Tab and Shift+Tab cycle through the enabled buttons only, so both page buttons are reachable.
func _link_focus() -> void:
	var ring: Array[Button] = []
	for button: Button in [_previous, _next, _close]:
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		if not button.disabled:
			ring.append(button)
	for index in ring.size():
		ring[index].focus_next = ring[index].get_path_to(ring[(index + 1) % ring.size()])
		ring[index].focus_previous = ring[index].get_path_to(ring[index - 1])
	if not is_visible_in_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or (focused is Button and (focused as Button).disabled):
		_close.grab_focus()


static func _book_theme() -> Theme:
	var book_theme := Theme.new()
	book_theme.default_font = FONT
	book_theme.set_color("font_color", "Label", INK)
	return book_theme


## Anchor a control to a fraction of the book art, so it scales with the book.
static func _place(control: Control, area: Rect2) -> void:
	control.anchor_left = area.position.x
	control.anchor_top = area.position.y
	control.anchor_right = area.end.x
	control.anchor_bottom = area.end.y
	control.offset_left = 0
	control.offset_top = 0
	control.offset_right = 0
	control.offset_bottom = 0


static func _gold_rule() -> ColorRect:
	var rule := ColorRect.new()
	rule.color = Color(GOLD, 0.7)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


static func _stamp(label: Label, diameter: int, font_size: int) -> void:
	label.text = "기록"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(diameter, diameter)
	label.size = Vector2(diameter, diameter)
	label.pivot_offset = Vector2(diameter, diameter) * 0.5
	label.rotation = deg_to_rad(-12.0)
	label.add_theme_font_override("font", FONT_BOLD)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", SEAL_TEXT)
	var circle := StyleBoxFlat.new()
	circle.bg_color = SEAL
	circle.set_corner_radius_all(diameter / 2)
	circle.shadow_color = Color(0, 0, 0, 0.4)
	circle.shadow_size = 2
	circle.shadow_offset = Vector2(0, 1)
	label.add_theme_stylebox_override("normal", circle)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _bar_box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(4)
	return box


static func _pill_box(state: String) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = LEATHER.lightened(0.12) if state == "hover" else LEATHER
	if state == "disabled":
		box.bg_color = Color(LEATHER, 0.45)
	box.border_color = SEAL_TEXT if state == "focus" else GOLD
	box.set_border_width_all(2 if state == "focus" else 1)
	box.set_corner_radius_all(14)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box


static func _tab_box(color: Color, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_bottom_left = 8
	box.corner_radius_bottom_right = 8
	box.border_color = border
	box.set_border_width_all(2 if border.a > 0.0 else 0)
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 2
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box


## One slot of the left page: an illustration and a seal once recorded, a silhouette in a
## dashed frame until then. It is chosen with the mouse; keyboard focus stays on the page buttons.
class RecipeSlot:
	extends Button

	const PAPER := Color("fce6bc")
	const EMPTY := Color(0.43, 0.31, 0.2, 0.14)
	const DASH := Color(0.43, 0.31, 0.2, 0.5)
	const SHADOW := Color(0.29, 0.16, 0.08, 0.3)

	var form: String
	var recorded := false
	var locked := false
	var selected := false
	var _image := TextureRect.new()
	var _name := Label.new()
	var _seal := Label.new()

	func _init(slot_form: String) -> void:
		form = slot_form
		name = "Slot_" + form
		focus_mode = Control.FOCUS_NONE
		flat = true
		custom_minimum_size = Vector2(78, 112)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var column := VBoxContainer.new()
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.offset_top = 6
		column.offset_bottom = -4
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 2)
		add_child(column)
		_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_image.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(_image)
		_name.text = PastaBook.NAMES[form]
		_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name.add_theme_font_size_override("font_size", 12)
		_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(_name)
		PastaBookPanel._stamp(_seal, 28, 10)
		_seal.anchor_left = 1.0
		_seal.anchor_right = 1.0
		_seal.offset_left = -22
		_seal.offset_right = 6
		_seal.offset_top = -8
		_seal.offset_bottom = 20
		add_child(_seal)

	func show_state(is_recorded: bool, is_locked: bool, is_selected: bool) -> void:
		recorded = is_recorded
		locked = is_locked
		selected = is_selected
		var textures: Dictionary = (
			PastaBookPanel.ILLUSTRATIONS if recorded else PastaBookPanel.SILHOUETTES
		)
		_image.texture = textures[form]
		_name.add_theme_color_override(
			"font_color", PastaBookPanel.INK if recorded else PastaBookPanel.INK_FADED
		)
		_seal.visible = recorded
		queue_redraw()

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		if recorded:
			draw_rect(Rect2(area.position + Vector2(0, 2), area.size), SHADOW)
			draw_rect(area, PAPER)
			draw_rect(area.grow(-1), PastaBookPanel.GOLD, false, 2.0)
		else:
			draw_rect(area, EMPTY)
			_dashed(area.grow(-1))
		if locked:
			_padlock(Vector2(size.x - 13, size.y - 14))
		if selected:
			draw_rect(area.grow(3), PastaBookPanel.SEAL, false, 3.0)

	func _dashed(rect: Rect2) -> void:
		var corners := [
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		]
		for index in 4:
			draw_dashed_line(corners[index], corners[(index + 1) % 4], DASH, 2.0, 5.0)

	func _padlock(at: Vector2) -> void:
		draw_arc(at + Vector2(0, -3), 3.5, PI, TAU, 8, PastaBookPanel.INK_FADED, 1.5)
		draw_rect(Rect2(at + Vector2(-5, -3), Vector2(10, 8)), PastaBookPanel.INK_FADED)
