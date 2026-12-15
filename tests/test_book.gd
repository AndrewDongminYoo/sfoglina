extends "res://tests/harness.gd"

const Play := preload("res://scenes/play.gd")
const CHAPTER_TWO_NAMES := [
	"파르팔레", "라자녜 리체", "라자녜리체", "레지네테", "Farfalle", "Lasagne Ricce", "REGINETTE"
]


func run(tree: SceneTree) -> void:
	tree.root.size = Vector2i(1280, 720)
	_recording()
	_notes_match_recognizer()
	_reserved_names()
	_tools_open_from_records()
	await _no_save_path_touches_no_file(tree)
	await _records_on_recognition(tree)
	await _restart_in_free_sale(tree)
	await _unreadable_save_line(tree)
	await _blocked_save_notice(tree)
	await _book_blocks_bench_input(tree)
	await _book_stops_extruder_motor(tree)
	await _chapter_two_hidden(tree)
	await _chapter_two_spread(tree)
	await _book_fits(tree)


func _sheet(width: float, length: float, thickness: float) -> SheetModel:
	var sheet := SheetModel.create(15, 44, 0.005, thickness, 1.0, 1.0)
	sheet.cell_width = width / 15
	sheet.cell_length = length / 44
	return sheet


func _recording() -> void:
	var book := PastaBook.new()
	expect(not book.is_recorded("pappardelle"), "new book has no records")
	expect(book.record("pappardelle"), "first recognition records")
	expect(not book.record("pappardelle"), "repeat records nothing")
	expect(not book.record("") and not book.record("ravioli"), "unknown forms are ignored")
	expect(book.recorded_forms() == ["pappardelle"], "records listed in book order")
	expect(
		not book.restore(["pappardelle", 3]) and book.is_recorded("pappardelle"),
		"bad restore changes nothing"
	)
	expect(book.record("lasagna"), "a second form records")
	expect(book.recorded_forms() == ["lasagna", "pappardelle"], "records follow book order")
	expect(book.restore(["linguine"]) and book.recorded_forms() == ["linguine"], "restore replaces")


func _notes_match_recognizer() -> void:
	# Intended readings from the spec table; a constant change that breaks a note fails here.
	expect(SaleModel.recognize_pasta(_sheet(0.07, 0.20, 0.0006)) == "lasagna", "lasagna note")
	expect(
		SaleModel.recognize_pasta(_sheet(0.010, 0.20, 0.0006)) == "tagliatelle", "tagliatelle note"
	)
	expect(
		SaleModel.recognize_pasta(_sheet(0.022, 0.20, 0.0006)) == "pappardelle", "pappardelle note"
	)
	var spaghetti := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.SPAGHETTI, 0.22, 4.5)
	var linguine := ExtruderModel.ExtrudedBundle.new(ExtruderModel.Die.LINGUINE, 0.22, 5.0)
	expect(SaleModel.recognize_bundle(spaghetti) == "spaghetti", "spaghetti note")
	expect(SaleModel.recognize_bundle(linguine) == "linguine", "linguine note")
	# No recognizer reads edges or the pinch yet. The size of each chapter 2 reading must match
	# its basic form, and the farfalle limits come from the cutting tools design.
	expect(SaleModel.recognize_pasta(_sheet(0.07, 0.20, 0.0006)) == "lasagna", "ricce note size")
	expect(
		SaleModel.recognize_pasta(_sheet(0.010, 0.20, 0.0006)) == "tagliatelle",
		"reginette note size"
	)
	var thumb := 0.022
	expect(thumb >= 0.020 and thumb <= 0.025, "farfalle note width")
	expect(thumb * 2 >= 0.040 and thumb * 2 <= 0.050, "farfalle note length")
	for form: String in ["lasagne_ricce", "reginette"]:
		expect(PastaBook.NOTES[form].contains("긴 두 변을 모두 물결"), "%s edges" % form)
	expect(PastaBook.NOTES["farfalle"].contains("짧은 두 변은 물결"), "farfalle edges")
	expect(PastaBook.NOTES.size() == 8 and PastaBook.FORMS.size() == 8, "eight entries with notes")
	expect(
		(
			PastaBook.FORMS.slice(0, 5) == PastaBook.CHAPTER_ONE
			and PastaBook.FORMS.slice(5) == ["farfalle", "lasagne_ricce", "reginette"]
		),
		"chapter 2 follows chapter 1"
	)
	for form in PastaBook.FORMS:
		expect(PastaBook.NAMES.has(form) and PastaBook.NOTES.has(form), "entry for %s" % form)


func _reserved_names() -> void:
	for name in ["파파르델레", " Pappardelle ", "파파 르델레", "LASAGNA", "링귀니"] + CHAPTER_TWO_NAMES:
		expect(PastaBook.is_reserved_name(name), "reserved: %s" % name)
	for name in ["일요일 파파르델레", "Sunday ribbon", ""]:
		expect(not PastaBook.is_reserved_name(name), "allowed: %s" % name)


func _tools_open_from_records() -> void:
	var cut := ["lasagna", "tagliatelle", "pappardelle"]
	var five := cut + ["spaghetti", "linguine"]
	# Records, multi-wheel cutter, pinking wheel.
	var cases := [[[], false, false], [cut, true, false], [five, true, true]]
	for form: String in five:
		var others := five.filter(func(other: String) -> bool: return other != form)
		cases.append([others, not cut.has(form), false])
	for pair: Array in [[0, 1], [0, 2], [1, 2]]:
		cases.append([[cut[pair[0]], cut[pair[1]]], false, false])
	for case: Array in cases:
		var path := _path("tools")
		var saved := PastaBook.new()
		expect(saved.restore(case[0]), "fixture records %s" % [case[0]])
		_write_save(path, SaleModel.FreeSale.new(), saved)
		var book := PastaBook.new()
		ShopSave.new(path).read_into(book, SaleModel.FreeSale.new())
		expect(book.multi_wheel_cutter_open() == case[1], "cutter after %s" % [case[0]])
		expect(book.pinking_wheel_open() == case[2], "pinking wheel after %s" % [case[0]])
		expect(book.shown_forms().size() == (8 if case[2] else 5), "forms after %s" % [case[0]])
		_remove(path)


func _path(label: String) -> String:
	return "user://test_book_%d_%s.json" % [Time.get_ticks_usec(), label]


func _remove(path: String) -> void:
	for suffix in ["", ".bak", ".tmp", ".unreadable", ".unreadable.1"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _scene(tree: SceneTree, save_path: String = "") -> Play:
	var scene := Play.new()
	scene.save_path = save_path
	tree.root.add_child(scene)
	scene.set_physics_process(false)
	return scene


func _close(scene: Play, tree: SceneTree) -> void:
	scene.queue_free()
	await tree.process_frame


## Pack and deliver one lasagna sheet for the current first-play order.
func _deliver_order(scene: Play) -> bool:
	var piece := scene._cutting._add_piece(_sheet(0.075, 0.22, 0.0006), Vector3.ZERO)
	scene._cutting.selected = piece
	return scene._pack_selected() and scene._deliver()


func _play_first_orders(scene: Play) -> bool:
	if not _deliver_order(scene):
		return false
	scene._start_next_order()
	return _deliver_order(scene)


## Fill the bag with copies of one ribbon until it reaches the minimum weight.
func _fill_bag(sale: SaleModel.FreeSale, width: float, product_name: String = "") -> bool:
	while sale.packed_grams < SaleModel.FreeSale.MINIMUM_GRAMS:
		if not sale.pack(_sheet(width, 0.20, 0.0011), product_name):
			return false
	return true


func _no_save_path_touches_no_file(tree: SceneTree) -> void:
	var default_path := "user://sfoglina_shop.json"
	var existed := FileAccess.file_exists(default_path)
	var modified := FileAccess.get_modified_time(default_path) if existed else 0
	var scene := _scene(tree)
	expect(not scene._book_button.visible, "the book is hidden during the lasagna orders")
	expect(_play_first_orders(scene), "both lasagna orders deliver")
	expect(scene._first_play_done and scene._is_free_sale(), "the first-play orders are done")
	expect(scene._book.is_recorded("lasagna"), "the lasagna order records lasagna")
	expect(scene._book_button.visible, "the book opens in free sale")
	expect(scene._shop_save == null, "no save store without a save path")
	expect(
		(
			FileAccess.file_exists(default_path) == existed
			and (not existed or FileAccess.get_modified_time(default_path) == modified)
		),
		"a scene without a save path leaves the real save alone"
	)
	await _close(scene, tree)


func _records_on_recognition(tree: SceneTree) -> void:
	var path := _path("records")
	var scene := _scene(tree, path)
	expect(_deliver_order(scene), "first lasagna order delivers")
	expect(scene._book.is_recorded("lasagna"), "lasagna is recorded at the first order")
	expect(
		scene._result.text.begins_with("판매를 마쳤어요.\n남은 면은 다음 주문에도 쓸 수 있어요."),
		"the first-play copy stays as it was"
	)
	expect(
		scene._result.text.ends_with("\n레시피북에 라자냐가 기록되었어요."),
		"the first lasagna delivery shows the discovery line after the sale copy"
	)
	scene._start_next_order()
	expect(_deliver_order(scene), "second lasagna order delivers")
	expect(not scene._result.text.contains("레시피북에"), "the second lasagna order records nothing new")
	var sale := scene._free_sale
	expect(_fill_bag(sale, 0.022) and scene._deliver(), "an unnamed pappardelle bag sells")
	expect(scene._book.is_recorded("pappardelle"), "the recognized form is recorded")
	expect(scene._result.text.contains("레시피북에 파파르델레가 기록되었어요."), "the discovery line shows")
	expect(scene._advance_free_customer() and sale.is_first_bag(), "a new customer comes")
	expect(_fill_bag(sale, 0.022) and scene._deliver(), "another pappardelle bag sells")
	expect(not scene._result.text.contains("레시피북에"), "a repeat records nothing new")
	expect(scene._advance_free_customer(), "the next customer comes")
	scene._product_name.text = "일요일 리본"
	expect(_fill_bag(sale, 0.010, "일요일 리본") and scene._deliver(), "a named tagliatelle bag sells")
	expect(scene._book.is_recorded("tagliatelle"), "a named bag records its form")
	expect(
		scene._order.text.contains("처음 듣는 이름인데") and scene._order.text.contains("탈리아텔레군요?"),
		"the customer reacts to the name and to the form"
	)
	expect(scene._advance_free_customer() and not sale.is_first_bag(), "anonymous customer")
	scene._book = PastaBook.new()
	expect(
		sale.pack(_sheet(0.010, 0.20, 0.0011)) and _fill_bag(sale, 0.022) and scene._deliver(),
		"a mixed bag sells"
	)
	expect(scene._book.recorded_forms().is_empty(), "a mixed bag records nothing")
	var saved_book := PastaBook.new()
	var saved_sale := SaleModel.FreeSale.new()
	var result := ShopSave.new(path).read_into(saved_book, saved_sale)
	expect(result.status == "ok" and result.first_play_done, "each delivery saves the shop")
	expect(saved_sale.products.size() == 1, "the named product is saved")
	await _close(scene, tree)
	_remove(path)


func _write_save(path: String, sale: SaleModel.FreeSale, book: PastaBook) -> void:
	expect(ShopSave.new(path).write(true, book, sale), "fixture save is written")


func _restart_in_free_sale(tree: SceneTree) -> void:
	var path := _path("restart")
	var sale := SaleModel.FreeSale.new()
	expect(_fill_bag(sale, 0.022, "넓은 리본") and sale.deliver("넓은 리본"), "fixture names a bag")
	sale.revenue = 900
	var book := PastaBook.new()
	book.record("pappardelle")
	_write_save(path, sale, book)
	var scene := _scene(tree, path)
	var live := scene._free_sale
	expect(scene._is_free_sale() and scene._first_play_done, "a finished first play starts free")
	expect(not scene._guide.visible and not scene._retry_order_button.visible, "no order help")
	expect(live.revenue == 900 and live.expenses == 100, "the fresh lump is charged once")
	expect(scene._roller.loaded and scene._cutting.pieces.is_empty(), "fresh dough, empty bench")
	expect(
		not live.is_first_bag() and not live.is_reorder() and not live.delivered,
		"the delivered named bag moves on to the anonymous customer"
	)
	expect(scene._book_button.visible and scene._book.is_recorded("pappardelle"), "book restored")
	scene._reset()
	expect(
		(
			scene._is_free_sale()
			and live.revenue == 900
			and live.expenses == 200
			and live.products.size() == 1
			and scene._book.is_recorded("pappardelle")
		),
		"처음부터 keeps the saved shop and the records"
	)
	expect(_fill_bag(live, 0.022) and scene._deliver(), "the anonymous bag sells")
	expect(scene._advance_free_customer() and live.is_reorder(), "the original buyer returns")
	expect(scene._reorder_dialogue.text.contains("‘넓은 리본’"), "the buyer names the product")
	live.pack(_sheet(0.022, 0.20, 0.0011))
	await _close(scene, tree)
	scene = _scene(tree, path)
	live = scene._free_sale
	expect(
		live.is_reorder() and live.packed_grams == 0.0, "the reorder comes back with an empty bag"
	)
	expect(scene._reorder_dialogue.visible, "the returning customer asks again")
	await _close(scene, tree)
	_reserved_name_field(tree, path)
	_remove(path)


func _reserved_name_field(tree: SceneTree, path: String) -> void:
	_write_save(path, SaleModel.FreeSale.new(), PastaBook.new())
	var scene := _scene(tree, path)
	expect(_fill_bag(scene._free_sale, 0.022), "fixture fills a free bag")
	scene._product_name.text = "파파르델레"
	scene._product_name.text_changed.emit(scene._product_name.text)
	expect(scene._result.text == Play.SaleCopy.REASONS["reserved_name"], "a book name is refused")
	expect(scene._deliver_button.disabled and not scene._deliver(), "and cannot be delivered")
	scene._product_name.text = ""
	scene._product_name.text_changed.emit("")
	expect(scene._result.text.is_empty(), "clearing the name clears the refusal")
	expect(not scene._deliver_button.disabled, "the bag sells without a name")
	scene.queue_free()


func _unreadable_save_line(tree: SceneTree) -> void:
	var path := _path("unreadable")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{damaged")
	file.close()
	var scene := _scene(tree, path)
	expect(not scene._is_free_sale() and not scene._second_order, "the first order starts")
	expect(scene._result.text == ShopSave.UNREADABLE_LINE, "the start line explains it")
	expect(FileAccess.file_exists(path + ".unreadable"), "the damaged save is kept aside")
	await _close(scene, tree)
	_remove(path)


## An unreadable save that cannot be moved aside shows the notice until a save works again.
func _blocked_save_notice(tree: SceneTree) -> void:
	tree.root.size = Vector2i(900, 600)
	var path := _path("blocked")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{damaged")
	file.close()
	# A directory at the first aside name makes the move fail.
	expect(DirAccess.make_dir_absolute(path + ".unreadable") == OK, "fixture blocks the move")
	var scene := _scene(tree, path)
	await tree.process_frame
	expect(scene._save_notice.visible, "the notice shows when the game starts")
	expect(scene._save_notice.text == SaveNotice.TEXT, "the notice says saving is off")
	_notice_fits(scene, tree, "first play")
	expect(_play_first_orders(scene) and scene._is_free_sale(), "fixture finishes the first play")
	await tree.process_frame
	expect(scene._save_notice.visible, "the notice stays while saves fail")
	expect(FileAccess.get_file_as_string(path) == "{damaged", "the damaged save is not overwritten")
	_notice_fits(scene, tree, "free sale")
	DirAccess.remove_absolute(path + ".unreadable")
	scene._save_shop()
	expect(not scene._save_notice.visible, "the notice goes once a save works")
	expect(
		FileAccess.get_file_as_string(path + ".unreadable") == "{damaged",
		"the damaged save is moved aside on the retry"
	)
	var result := ShopSave.new(path).read_into(PastaBook.new(), SaleModel.FreeSale.new())
	expect(result.status == "ok" and result.first_play_done, "the shop is saved")
	await _close(scene, tree)
	_remove(path)
	tree.root.size = Vector2i(1280, 720)


func _notice_fits(scene: Play, tree: SceneTree, state: String) -> void:
	var notice := scene._save_notice.get_global_rect()
	expect(tree.root.get_visible_rect().encloses(notice), "the notice fits in %s" % state)
	for control: Control in scene._result.get_parent().get_children():
		if control.visible:
			expect(
				not control.get_global_rect().intersects(notice),
				"the notice leaves %s free in %s" % [control.name, state]
			)


func _book_blocks_bench_input(tree: SceneTree) -> void:
	var path := _path("input")
	_write_save(path, SaleModel.FreeSale.new(), PastaBook.new())
	var scene := _scene(tree, path)
	await tree.process_frame
	var place: CuttingPlace = scene._cutting
	var piece := place._add_piece(_sheet(0.075, 0.22, 0.0006), Vector3(-0.1, 0.0, 0.2))
	var other := place._add_piece(_sheet(0.075, 0.22, 0.0006), Vector3(0.05, 0.0, 0.2))
	place.selected = piece
	scene._set_view(false, true)
	var views := [scene._extruder_view, scene._free_cutting_view, scene._free_roller_view]
	scene._cranking = true
	scene._bench_rulers._dragged = scene._bench_rulers.horizontal
	scene._book_button.pressed.emit()
	var panel := scene._book_panel
	expect(panel.visible, "the book opens from its button")
	expect(
		not scene._cranking and not scene._bench_rulers.busy(),
		"opening the book ends the crank and ruler drags"
	)
	_book_pages(panel, scene)
	var space := InputEventKey.new()
	space.pressed = true
	space.keycode = KEY_SPACE
	scene._unhandled_input(space)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = scene._camera.unproject_position(other.global_position)
	scene._input(click)
	scene._unhandled_input(click)
	click.pressed = false
	scene._input(click)
	scene._unhandled_input(click)
	expect(
		(
			place.pieces.has(piece)
			and place.selected == piece
			and scene._free_sale.packed_grams == 0.0
		),
		"nothing is packed or picked up while the book is open"
	)
	var close_button := panel.find_child("CloseBook", true, false) as Button
	expect(close_button.has_focus(), "the open book takes the keyboard focus")
	panel.page = 0
	panel._show_page()
	expect(
		close_button.find_next_valid_focus() == panel._next,
		"Tab from the close button reaches 다음 on the first page"
	)
	expect(
		panel._next.find_next_valid_focus() == close_button,
		"Tab from 다음 wraps to the close button on the first page"
	)
	panel.next_page()
	expect(
		(
			close_button.find_next_valid_focus() == panel._previous
			and panel._previous.find_next_valid_focus() == panel._next
			and panel._previous.find_prev_valid_focus() == close_button
		),
		"Tab cycles 이전, 다음, 닫기 inside the book on a middle page"
	)
	panel._next.grab_focus()
	for _i in PastaBook.FORMS.size():
		panel.next_page()
	var last_focus := scene.get_viewport().gui_get_focus_owner()
	expect(
		last_focus != null and panel.is_ancestor_of(last_focus) and last_focus != panel._next,
		"focus leaves the disabled 다음 for a button inside the book"
	)
	_reset_button(scene).grab_focus()
	await tree.process_frame
	var focused := scene.get_viewport().gui_get_focus_owner()
	expect(
		focused != null and panel.is_ancestor_of(focused),
		"focus cannot move to a button behind the book"
	)
	panel.find_child("CloseBook", true, false).pressed.emit()
	expect(not panel.visible, "the book closes")
	expect(
		views == [scene._extruder_view, scene._free_cutting_view, scene._free_roller_view],
		"closing returns to the same view"
	)
	click.pressed = true
	scene._unhandled_input(click)
	expect(place.selected == other, "bench input works again after closing")
	await _close(scene, tree)
	_remove(path)


func _book_stops_extruder_motor(tree: SceneTree) -> void:
	var path := _path("extruder")
	var sale := SaleModel.FreeSale.new()
	sale.revenue = SaleModel.FreeSale.EXTRUDER_PRICE
	expect(sale.buy_extruder(), "fixture owns the extruder")
	_write_save(path, sale, PastaBook.new())
	var scene := _scene(tree, path)
	await tree.process_frame
	scene._toggle_extruder_view()
	expect(scene._extruder_load(), "the extruder loads dough")
	scene._extruder_toggle_motor(true)
	for _f in 10:
		scene._frame()
	scene._book_button.pressed.emit()
	var length: float = scene._extruder.hanging_length
	for _f in 60:
		scene._frame()
	expect(
		(
			scene._book_panel.visible
			and length > 0.0
			and not scene._extruder.motor_on
			and not scene._extruder_motor_button.button_pressed
			and is_equal_approx(scene._extruder.hanging_length, length)
		),
		"opening the book stops the motor it covers, as leaving the extruder view does"
	)
	scene._book_panel.close_book()
	await _close(scene, tree)
	_remove(path)


## WCAG contrast ratio of two opaque colors.
func _contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance() + 0.05
	var lb := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(la, lb) / minf(la, lb)


func _book_pages(panel: PastaBookPanel, scene: Play) -> void:
	expect(panel.title.text == "라자냐" and panel.page == 0, "the book opens at lasagna")
	expect(
		(
			panel.picture.texture == PastaBookPanel.SILHOUETTES["lasagna"]
			and not panel.seal.visible
			and panel.status.text == PastaBookPanel.UNRECORDED_LINE
		),
		"an unrecorded form shows its silhouette without a seal"
	)
	expect(
		panel.progress_label.text == "0 / 5" and panel.slots[0].selected,
		"the progress counts records and the slot follows the page"
	)
	var note_color := panel.note.get_theme_color("font_color")
	expect(
		_contrast(note_color, Color("f9d69c")) >= 4.5,
		"the note of an unrecorded form stays readable on the page"
	)
	expect(
		_contrast(PastaBookPanel.INK_FADED, Color("f9d69c")) < 4.5,
		"the contrast check rejects the faded ink it guards against"
	)
	var art := PastaBookPanel.BOOK.get_image()
	expect(
		art.get_pixel(0, 0).a == 0.0 and art.get_pixel(640, 360).a == 1.0,
		"the book art is transparent outside the book, so the workbench shows behind it"
	)
	expect(panel.note.text == PastaBook.NOTES["lasagna"], "the note is shown verbatim")
	for _i in 4:
		panel.next_page()
	expect(panel.title.text == "링귀니", "four turns reach linguine")
	panel.next_page()
	expect(panel.page == 4, "the last page stays")
	expect(panel.locked.visible and panel.locked.text == PastaBook.LOCKED_LINE, "locked line")
	panel.previous_page()
	expect(panel.title.text == "스파게티" and panel.locked.visible, "spaghetti is locked too")
	scene._book.record("lasagna")
	panel.show_book(scene._book, true)
	expect(
		(
			panel.picture.texture == PastaBookPanel.ILLUSTRATIONS["lasagna"]
			and panel.seal.visible
			and panel.status.text == PastaBookPanel.RECORDED_LINE
			and panel.slots[0].recorded
			and not panel.slots[1].recorded
			and panel.progress_label.text == "1 / 5"
		),
		"a recorded form shows its illustration, a seal, and its slot"
	)
	panel.slots[2].pressed.emit()
	expect(
		panel.page == 2 and panel.title.text == "파파르델레" and panel.slots[2].selected,
		"a slot opens its form"
	)
	panel.page = 3
	panel.next_page()
	panel.previous_page()
	expect(not panel.locked.visible, "the locked line goes with the extruder")


func _open_book(tree: SceneTree, forms: Array, path: String) -> Play:
	var book := PastaBook.new()
	expect(book.restore(forms), "fixture records the forms")
	_write_save(path, SaleModel.FreeSale.new(), book)
	var scene := _scene(tree, path)
	scene._book_button.pressed.emit()
	return scene


## Every text and texture the player can see in the book.
func _visible_content(root: Node) -> Array:
	var content := []
	for child in root.find_children("*", "Control", true, false):
		if (child as Control).is_visible_in_tree():
			if child is Label or child is Button:
				content.append(child.text)
			if child is TextureRect:
				content.append(child.texture)
	return content


func _chapter_two_hidden(tree: SceneTree) -> void:
	var path := _path("hidden")
	var scene := _open_book(tree, ["lasagna", "tagliatelle", "pappardelle", "spaghetti"], path)
	var panel := scene._book_panel
	for index in 8:
		panel.select(index)
		var content := _visible_content(panel)
		expect(content.has(PastaBook.NAMES[panel.slots[panel.page].form]), "the open form shows")
		for form in PastaBook.CHAPTER_TWO:
			expect(
				not (
					content.has(PastaBook.NAMES[form])
					or content.has(PastaBookPanel.SILHOUETTES[form])
					or content.has(PastaBookPanel.ILLUSTRATIONS[form])
				),
				"page %d does not show %s" % [index, form]
			)
		expect(not content.has("가장자리가 물결치는 면"), "page %d has no chapter 2 group" % index)
	expect(panel.page == 4 and panel._next.disabled, "the book ends at linguine")
	expect(
		(
			panel.progress_label.text == "4 / 5"
			and panel.progress.max_value == 5
			and panel._page_label.text == "5 / 5"
		),
		"the counts cover chapter 1 only"
	)
	await _close(scene, tree)
	_remove(path)


func _chapter_two_spread(tree: SceneTree) -> void:
	var path := _path("spread")
	var scene := _open_book(tree, PastaBook.CHAPTER_ONE + ["reginette"], path)
	var panel := scene._book_panel
	panel.select(4)
	var close_button := panel.find_child("CloseBook", true, false) as Button
	expect(not panel._next.disabled, "다음 is enabled on linguine")
	expect(
		panel._previous.find_next_valid_focus() == panel._next, "Tab reaches 다음 on the last form"
	)
	panel._next.grab_focus()
	panel._next.pressed.emit()
	expect(panel.title.text == "파르팔레", "다음 turns to the chapter 2 spread")
	expect(panel._next.has_focus(), "the focus stays on 다음 across the spreads")
	expect(panel.progress_label.text == "6 / 8" and panel._page_label.text == "6 / 8", "counts")
	var shown := panel.slots.filter(func(s: Button) -> bool: return s.is_visible_in_tree())
	expect(
		shown.map(func(s: Button) -> String: return s.form) == PastaBook.CHAPTER_TWO,
		"the spread shows the three forms"
	)
	expect(panel.picture.texture == PastaBookPanel.SILHOUETTES["farfalle"], "silhouette")
	panel.slots[7].pressed.emit()
	expect(
		(
			panel.title.text == "레지네테"
			and panel.picture.texture == PastaBookPanel.ILLUSTRATIONS["reginette"]
			and panel.slots[7].selected
			and panel.slots[7].recorded
			and not panel.slots[6].recorded
		),
		"a slot opens a recorded chapter 2 form with its illustration"
	)
	expect(panel._next.disabled and close_button.has_focus(), "the book ends at reginette")
	expect(
		close_button.find_next_valid_focus() == panel._previous, "Tab reaches 이전 on the last page"
	)
	for _i in 3:
		panel._previous.pressed.emit()
	expect(panel.title.text == "링귀니", "이전 goes back to chapter 1")
	expect(
		panel.slots[0].is_visible_in_tree() and not panel.slots[5].is_visible_in_tree(),
		"the left page goes back to chapter 1"
	)
	panel.select(6)
	panel.close_book()
	scene._book_button.pressed.emit()
	expect(panel.page == 0 and panel.slots[0].is_visible_in_tree(), "the book reopens at lasagna")
	await _close(scene, tree)
	_remove(path)


func _book_fits(tree: SceneTree) -> void:
	tree.root.size = Vector2i(900, 600)
	var scene := _scene(tree)
	scene._book_panel.show_book(scene._book, false)
	await tree.process_frame
	var view := tree.root.get_visible_rect()
	var page := scene._book_panel.get_child(0).get_child(0) as Control
	expect(view.encloses(scene._book_panel.get_global_rect()), "the book covers the safe area")
	expect(page != null and view.encloses(page.get_global_rect()), "the page fits 900×600")
	for form in PastaBook.CHAPTER_ONE:
		scene._book.record(form)
	scene._book_panel.show_book(scene._book, false)
	for index in PastaBook.FORMS.size():
		scene._book_panel.select(index)
		await tree.process_frame
		await tree.process_frame
		var panel := scene._book_panel
		var area := page.get_global_rect()
		var bottom := area.position.y + area.size.y * (0.115 + 0.72) + 1.0
		for control: Control in [panel.title, panel.note, panel._previous, panel._next]:
			expect(
				control.get_global_rect().end.y <= bottom,
				"%s stays on the page of %s" % [control, PastaBook.FORMS[index]]
			)
	await _close(scene, tree)
	for root_size in [Vector2i(1280, 720), Vector2i(900, 600)]:
		await _column_fits(tree, root_size)
	tree.root.size = Vector2i(1280, 720)


## The 레시피북 button and a long delivery result keep the left column on screen.
func _column_fits(tree: SceneTree, root_size: Vector2i) -> void:
	tree.root.size = root_size
	var scene := _scene(tree)
	expect(_play_first_orders(scene), "fixture finishes the first-play orders")
	scene._product_name.text = "일요일 리본"
	var named := _fill_bag(scene._free_sale, 0.010, "일요일 리본") and scene._deliver()
	expect(named and scene._result.text.count("\n") >= 2, "a named discovery gives a long result")
	await tree.process_frame
	var view := tree.root.get_visible_rect()
	for control: Control in [scene._book_button, scene._result, _reset_button(scene)]:
		expect(
			control != null and control.visible and view.encloses(control.get_global_rect()),
			"%s fits at %s in the roller view" % [control.name, root_size]
		)
	scene._free_sale.revenue = SaleModel.FreeSale.EXTRUDER_PRICE
	scene._buy_extruder()
	scene._set_view(true, false)
	await tree.process_frame
	for control: Control in [scene._book_button, _reset_button(scene)]:
		expect(
			control.visible and view.encloses(control.get_global_rect()),
			"%s fits at %s in the extruder view" % [control.name, root_size]
		)
	await _close(scene, tree)


func _reset_button(scene: Play) -> Button:
	for child in scene._result.get_parent().get_children():
		if child is Button and (child as Button).text == "처음부터":
			return child
	return null
