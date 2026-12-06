extends Control

enum CustomerKind { FIRST, ANONYMOUS, RETURNING }

const CUSTOMER_PORTRAITS: Array[Texture2D] = [
	preload("res://assets/customer_portrait.png"),
	preload("res://assets/customer_portrait_2.png"),
	preload("res://assets/customer_portrait_3.png"),
]
const PASTA_BAG := preload("res://assets/pasta_bag.png")
const CELEBRATE_DURATION := 0.7

var customer_kind := CustomerKind.FIRST
var customer_present := true
var packed := false
var portrait_index := 0
var sealed := false
var sold := false
var _celebrate := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(230, 166)
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Show the free-sale customer for the current bag kind and the bag state.
func show_free_sale(free_sale: SaleModel.FreeSale) -> void:
	sold = free_sale.delivered
	if free_sale.is_reorder():
		customer_kind = CustomerKind.RETURNING
		portrait_index = 2
	elif free_sale.is_first_bag():
		customer_kind = CustomerKind.FIRST
		portrait_index = 2
	else:
		customer_kind = CustomerKind.ANONYMOUS
		portrait_index = 1
	customer_present = not (free_sale.is_reorder() and sold)
	packed = not sold and free_sale.packed_grams > 0.0


func trigger_celebration() -> void:
	_celebrate = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if _celebrate <= 0.0:
		return
	_celebrate = maxf(0.0, _celebrate - delta / CELEBRATE_DURATION)
	queue_redraw()


func _draw() -> void:
	draw_style_box(_panel(), Rect2(Vector2.ZERO, size))
	if customer_present:
		var portrait := CUSTOMER_PORTRAITS[clampi(portrait_index, 0, CUSTOMER_PORTRAITS.size() - 1)]
		draw_texture_rect(portrait, Rect2(80, 10, 150, 150), false)
		_draw_customer_badge()
	if (packed or sold) and customer_present:
		var pulse := sin(_celebrate * PI)
		var lift := -pulse * 6.0
		var grow := pulse * 4.0
		var bag_rect := Rect2(-grow * 0.5, 60.0 + lift - grow * 0.5, 100.0 + grow, 100.0 + grow)
		draw_texture_rect(PASTA_BAG, bag_rect, false)
		if sealed:
			_draw_sticker(lift, 1.0 + pulse * 0.08)


func _draw_customer_badge() -> void:
	if customer_kind == CustomerKind.FIRST:
		return
	var label := "단골" if customer_kind == CustomerKind.RETURNING else "새 손님"
	var bg := (
		Color(0.84, 0.62, 0.24, 0.95)
		if customer_kind == CustomerKind.RETURNING
		else Color(0.28, 0.38, 0.46, 0.92)
	)
	var fg := Color("#231c10") if customer_kind == CustomerKind.RETURNING else Color("#edf4fa")
	var badge := StyleBoxFlat.new()
	badge.bg_color = bg
	badge.set_corner_radius_all(5)
	var width := 48.0 if customer_kind == CustomerKind.RETURNING else 60.0
	var rect := Rect2(size.x - width - 8.0, 8.0, width, 20.0)
	draw_style_box(badge, rect)
	draw_string(
		ThemeDB.fallback_font,
		Vector2(rect.position.x, rect.position.y + 14.0),
		label,
		HORIZONTAL_ALIGNMENT_CENTER,
		width,
		11,
		fg
	)


func _draw_sticker(lift: float, scale_factor: float) -> void:
	# Match the tilt of the front label in the bag texture.
	draw_set_transform(Vector2(47, 110 + lift), 0.065, Vector2.ONE * scale_factor)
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
	if customer_kind == CustomerKind.RETURNING or _celebrate > 0.0:
		var glow := maxf(_celebrate, 0.65 if customer_kind == CustomerKind.RETURNING else 0.0)
		style.border_color = Color(0.95, 0.76, 0.34, glow)
		style.set_border_width_all(2)
	return style
