class_name PastaBookPanel
extends PanelContainer

## The pasta book over the workbench: one entry a page with its name, picture, and note.
## It covers the screen and stops the mouse, so bench input does not reach the scene.
## While it is open it keeps the keyboard focus, so Tab cannot reach the buttons behind it.

signal closed

const FADED := Color(0.6, 0.6, 0.6, 0.35)

var page := 0
var picture := PastaPicture.new()
var title := Label.new()
var note := Label.new()
var locked := Label.new()
var _book: PastaBook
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
	shade.bg_color = Color(0.05, 0.04, 0.03, 0.6)
	add_theme_stylebox_override("panel", shade)
	var center := CenterContainer.new()
	add_child(center)
	var sheet := PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.96, 0.92, 0.82)
	paper.set_corner_radius_all(8)
	paper.set_content_margin_all(24)
	sheet.add_theme_stylebox_override("panel", paper)
	center.add_child(sheet)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(480, 0)
	column.add_theme_constant_override("separation", 12)
	sheet.add_child(column)
	var ink := Color(0.22, 0.16, 0.1)
	for label: Label in [title, note, locked, _page_label]:
		label.add_theme_color_override("font_color", ink)
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	picture.custom_minimum_size = Vector2(480, 150)
	column.add_child(picture)
	for label: Label in [note, locked]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 480
		column.add_child(label)
	locked.add_theme_color_override("font_color", Color(0.55, 0.3, 0.15))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	for entry in [[_previous, "이전", previous_page], [_next, "다음", next_page]]:
		var button: Button = entry[0]
		button.text = entry[1]
		button.pressed.connect(entry[2])
		buttons.add_child(button)
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	buttons.add_child(_page_label)
	_close.name = "CloseBook"
	_close.text = "닫기"
	_close.pressed.connect(close_book)
	buttons.add_child(_close)


func show_book(book: PastaBook, extruder_owned: bool) -> void:
	_book = book
	_extruder_owned = extruder_owned
	page = 0
	_show_page()
	show()
	_close.grab_focus()


func next_page() -> void:
	page = mini(page + 1, PastaBook.FORMS.size() - 1)
	_show_page()


func previous_page() -> void:
	page = maxi(page - 1, 0)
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


func _show_page() -> void:
	var form := PastaBook.FORMS[page]
	var recorded := _book != null and _book.is_recorded(form)
	title.text = PastaBook.NAMES[form]
	note.text = PastaBook.NOTES[form]
	locked.text = PastaBook.LOCKED_LINE
	locked.visible = PastaBook.EXTRUDED.has(form) and not _extruder_owned
	picture.form = form
	picture.modulate = Color.WHITE if recorded else FADED
	picture.queue_redraw()
	_page_label.text = "%d / %d" % [page + 1, PastaBook.FORMS.size()]
	_previous.disabled = page == 0
	_next.disabled = page == PastaBook.FORMS.size() - 1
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


## A plain drawing of one form; the panel fades it while the form is not recorded.
class PastaPicture:
	extends Control

	const DOUGH := Color(0.95, 0.8, 0.45)
	const EDGE := Color(0.7, 0.52, 0.22)

	var form := ""

	func _draw() -> void:
		var middle := size * 0.5
		match form:
			"lasagna":
				_sheet(Rect2(middle - Vector2(150, 50), Vector2(300, 100)))
			"tagliatelle", "pappardelle":
				var width := 10.0 if form == "tagliatelle" else 22.0
				for index in 3:
					var y := middle.y + (index - 1) * (width + 14.0) - width * 0.5
					_sheet(Rect2(middle.x - 200, y, 400, width))
			"spaghetti", "linguine":
				var thickness := 2.0 if form == "spaghetti" else 5.0
				for index in 7:
					var y := middle.y + (index - 3) * 12.0
					draw_line(
						Vector2(middle.x - 200, y),
						Vector2(middle.x + 200, y),
						EDGE,
						thickness + 1.5
					)
					draw_line(
						Vector2(middle.x - 200, y), Vector2(middle.x + 200, y), DOUGH, thickness
					)

	func _sheet(rect: Rect2) -> void:
		draw_rect(rect, DOUGH)
		draw_rect(rect, EDGE, false, 2.0)
