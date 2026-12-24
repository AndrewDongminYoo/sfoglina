extends RefCounted

## User-facing Korean copy for order refusals, shape reactions, and reorder descriptions.

const REASONS := {
	"broken": "부서진 부분이 있어요. 온전한 면을 골라 주세요.",
	"different_die": "먼저 담은 면과 같은 모양(다이)의 면을 골라 주세요.",
	"different_kind": "먼저 담은 면과 같은 방식(시트/압출)의 면을 골라 주세요.",
	"different_outline": "먼저 담은 면과 모양이 달라요.",
	"different_shape": "먼저 담은 면과 크기, 두께, 모양이 비슷한 조각을 골라 주세요.",
	"empty": "포장할 면을 골라 주세요.",
	"filled_name": "속을 넣은 면에는 아직 이름을 붙일 수 없어요. 상품 이름을 비워 주세요.",
	"filled_bag": "속을 넣은 면과 다른 면은 한 봉투에 담을 수 없어요.",
	"layers": "반죽의 층이 붙지 않았어요.",
	"mixed_bag": "상품 기준에 맞지 않는 조각이 있어요. 이름을 비워 자유 판매를 계속해 주세요.",
	"mixing": "반죽이 아직 고르게 섞이지 않았어요.",
	"piece_area": "5 cm² 이상인 조각을 담아 주세요.",
	"rectangle": "모서리를 정리해 직사각형으로 만들어 주세요.",
	"reserved_name": "레시피북에 있는 이름이에요. 다른 이름을 붙여 주세요.",
	"size": "19~24 × 5.5~8 cm 정도의 면이 필요해요.",
	"tangled": "바닥에 닿아 엉킨 면이에요. 깔끔하게 끊은 다발을 골라 주세요.",
	"thickness": "두께가 1 mm보다 얇아야 해요.",
	"too_long": "먼저 담은 면보다 길이가 길어요.",
	"too_narrow": "먼저 담은 면보다 폭이 좁아요.",
	"too_short": "먼저 담은 면보다 길이가 짧아요.",
	"too_short_bundle": "10 cm 이상인 다발을 담아 주세요.",
	"too_thick": "먼저 담은 면보다 두꺼워요.",
	"too_thin": "먼저 담은 면보다 얇아요.",
	"too_wide": "먼저 담은 면보다 폭이 넓어요.",
}
const REORDER_REASONS := {
	"different_die": "지난번 면과 다른 모양(다이)의 면이에요.",
	"different_kind": "지난번 면과 같은 방식(시트/압출)의 면을 골라 주세요.",
	"different_outline": "지난번 면과 모양이 달라요.",
	"different_shape": "지난번에 판 면과 크기, 두께, 모양이 비슷한 조각을 골라 주세요.",
	"too_long": "지난번 면보다 길이가 길어요.",
	"too_narrow": "지난번 면보다 폭이 좁아요.",
	"too_short": "지난번 면보다 길이가 짧아요.",
	"too_short_bundle": "10 cm 이상인 다발을 담아 주세요.",
	"too_thick": "지난번 면보다 두꺼워요.",
	"too_thin": "지난번 면보다 얇아요.",
	"too_wide": "지난번 면보다 폭이 넓어요.",
}
## Pinch and edge refusals follow "먼저 담은 면처럼" or "지난번 면처럼".
const FINISH_REASONS := {
	"needs_flat": "가운데가 집히지 않은 면을 골라 주세요.",
	"needs_pinch": "가운데를 집은 면을 골라 주세요.",
	"wavy_long_0": "긴 두 변이 모두 곧아야 해요.",
	"wavy_long_1": "긴 변은 한쪽만 물결 모양이어야 해요.",
	"wavy_long_2": "긴 두 변이 모두 물결 모양이어야 해요.",
	"wavy_short_0": "짧은 두 변이 모두 곧아야 해요.",
	"wavy_short_1": "짧은 변은 한쪽만 물결 모양이어야 해요.",
	"wavy_short_2": "짧은 두 변이 모두 물결 모양이어야 해요.",
}
const WAVY_REACTION := "독특하고 예쁜 물결! 소스도 잘 배어 맛있겠어요."
const BOTH_OPEN_LINE := "다중 휠 커터와 핑킹 휠이 열렸어요."
const CUTTER_OPEN_LINE := "이제 다중 휠 커터를 쓸 수 있어요."
const WHEEL_OPEN_LINE := "이제 핑킹 휠을 쓸 수 있어요."
const STAMP_OPEN_LINE := "이제 라비올리 스탬프를 쓸 수 있어요."
const SHAPE_REACTIONS := {
	"farfalle": "이건 파르팔레군요? 딱 좋네요!",
	"lasagna": "이건 라자냐 시트군요? 딱 좋네요!",
	"lasagne_ricce": "이건 라자녜 리체군요? 딱 좋네요!",
	"linguine": "이건 링귀니군요? 딱 좋네요!",
	"pappardelle": "이건 파파르델레군요? 딱 좋네요!",
	"reginette": "이건 레지네테군요? 딱 좋네요!",
	"spaghetti": "이건 스파게티군요? 딱 좋네요!",
	"tagliatelle": "이건 탈리아텔레군요? 딱 좋네요!",
}


## What a typed product name can be refused with.
static func name_refusals() -> Array[String]:
	return [REASONS["filled_name"], REASONS["mixed_bag"], REASONS["reserved_name"]]


static func refusal(reason: String, is_reorder: bool) -> String:
	if FINISH_REASONS.has(reason):
		return "%s 면처럼 %s" % ["지난번" if is_reorder else "먼저 담은", FINISH_REASONS[reason]]
	if is_reorder and REORDER_REASONS.has(reason):
		return REORDER_REASONS[reason]
	if REASONS.has(reason):
		return REASONS[reason]
	return ""


## What a reorder or returning customer says on arrival; empty for any other customer.
static func reorder_line(free_sale: SaleModel.FreeSale) -> String:
	if not free_sale.is_reorder() or free_sale.requested == null:
		return ""
	if free_sale.returning:
		return "오랜만이에요. 예전에 샀던 ‘%s’, 아직 만들어요?\n한 봉투 주세요." % free_sale.requested.name
	return "지난번에 맛있게 먹었어요.\n‘%s’ 한 봉투 더 주세요." % free_sale.requested.name


static func first_order(sold: bool) -> String:
	return "고마워요! 집에서 맛있게 구워 먹을게요." if sold else "라자냐 한 봉투 주세요.\n19~24 × 5.5~8 cm, 1 mm보다 얇게요."


## What the customer asks for or, after the sale, says about it.
static func free_request(free_sale: SaleModel.FreeSale) -> String:
	var line := _request(free_sale)
	if free_sale.delivered and free_sale.packed_wavy:
		line += "\n" + WAVY_REACTION
	return line


static func _request(free_sale: SaleModel.FreeSale) -> String:
	var sold := free_sale.delivered
	if free_sale.is_reorder():
		if sold:
			return (
				"단골 손님이 돌아갔어요. 이제 압출기를 구매해 보세요!"
				if free_sale.can_buy_extruder()
				else "역시 이 맛이에요! 다음에도 또 올게요."
			)
		if free_sale.requested.is_extruded():
			var b_ref := free_sale.requested.bundle_reference
			return "%s · 길이 %.1f cm" % [ExtruderModel.die_label(b_ref.die), b_ref.length * 100.0]
		var profile := free_sale.requested.reference
		var finish := edge_label(profile)
		if profile.pinched:
			finish += " · 가운데 집음" if finish != "" else "가운데 집음"
		if finish != "":
			# As many lines as a straight product, so the delivery button stays on screen.
			return (
				"폭 %.2f × 길이 %.2f cm · %.2f mm\n%s · %s"
				% [
					profile.width * 100.0,
					profile.length * 100.0,
					profile.mean_thickness * 1000.0,
					outline_label(profile.coverage),
					finish
				]
			)
		return (
			"폭 %.2f × 길이 %.2f cm\n두께 %.2f mm · %s"
			% [
				profile.width * 100.0,
				profile.length * 100.0,
				profile.mean_thickness * 1000.0,
				outline_label(profile.coverage)
			]
		)
	if sold:
		if free_sale.last_delivered_named and free_sale.product != null:
			var reaction := "‘%s’? 처음 듣는 이름인데, 맛있겠네요." % free_sale.product.name
			if PastaBook.NAMES.has(free_sale.recognized_shape):
				reaction += " %s군요?" % PastaBook.NAMES[free_sale.recognized_shape]
			return reaction
		if SHAPE_REACTIONS.has(free_sale.recognized_shape):
			return SHAPE_REACTIONS[free_sale.recognized_shape]
		return "고마워요! 집에서 맛있게 먹어 볼게요."
	# trunk-ignore(gdlint/max-returns): each return is one customer line.
	return "자유 판매"


## The counter text: the request, the bag weight, and the accounts.
static func free_order(free_sale: SaleModel.FreeSale) -> String:
	var minimum := free_sale.minimum_bag_grams()
	var grams := free_sale.packed_grams
	if not free_sale.delivered and not free_sale.can_deliver():
		grams = minf(grams, minimum - 0.1)
	return (
		"%s\n봉투 %.1f / %.0f g\n보유 %d (판매 수입 %d · 재료비 %d)"
		% [
			free_request(free_sale),
			grams,
			minimum,
			free_sale.balance(),
			free_sale.revenue,
			free_sale.expenses
		]
	)


static func discovery_line(form: String) -> String:
	return "레시피북에 %s가 기록되었어요." % PastaBook.NAMES[form]


## What a delivery that recorded `form` adds to the result: the discovery, and one line for
## what it opened, so that the column below stays on screen. `had` tells if the multi-wheel
## cutter, the pinking wheel, and the ravioli stamp were open before.
static func record_lines(form: String, had: Array, book: PastaBook) -> String:
	var lines := "\n" + discovery_line(form)
	var cutter: bool = book.multi_wheel_cutter_open() and not had[0]
	var wheel: bool = book.pinking_wheel_open() and not had[1]
	if cutter and wheel:
		return lines + "\n" + BOTH_OPEN_LINE
	if cutter:
		return lines + "\n" + CUTTER_OPEN_LINE
	if book.ravioli_stamp_open() and not had[2]:
		return lines + "\n" + STAMP_OPEN_LINE
	return lines + "\n" + WHEEL_OPEN_LINE if wheel else lines


## The wavy sides of a product; empty when all sides are straight.
static func edge_label(profile: SaleModel.PieceProfile) -> String:
	var sides: Array[String] = []
	if profile.wavy_long > 0:
		sides.append("긴 두 변" if profile.wavy_long == 2 else "긴 한 변")
	if profile.wavy_short > 0:
		sides.append("짧은 두 변" if profile.wavy_short == 2 else "짧은 한 변")
	return "" if sides.is_empty() else "%s 물결" % "·".join(sides)


static func delivery_label(free_sale: SaleModel.FreeSale) -> String:
	var minimum := roundi(free_sale.minimum_bag_grams() * SaleModel.FreeSale.PRICE_PER_GRAM)
	return "손님에게 건네기 · %d" % maxi(minimum, free_sale.current_bag_price())


static func selected_sheet(sheet: SheetModel, show_pinch_hint := false) -> String:
	var label := "선택한 면 · 약 %.1f g" % SaleModel.FreeSale.grams(sheet)
	if sheet.pinched:
		return label + " · 가운데 집음"
	if show_pinch_hint:
		return label + "\n도구를 내려놓고 길게 눌러 가운데 집기"
	return label


static func selected_bundle(bundle: ExtruderModel.ExtrudedBundle) -> String:
	if bundle == null:
		return "선택한 면"
	return (
		"%s · %.1f cm (약 %.1f g)"
		% [ExtruderModel.die_label(bundle.die), bundle.length * 100.0, bundle.grams]
	)


static func outline_label(coverage: float) -> String:
	if coverage >= 0.95:
		return "반듯한 모양"
	if coverage >= 0.80:
		return "모서리가 둥근 모양"
	return "굴곡진 모양"


static func extruder_buy_label(free_sale: SaleModel.FreeSale) -> String:
	if free_sale.can_buy_extruder():
		return "압출기 구매 · %d (구매 가능)" % SaleModel.FreeSale.EXTRUDER_PRICE
	return "압출기 구매 (판매 수입 %d / %d)" % [free_sale.revenue, SaleModel.FreeSale.EXTRUDER_PRICE]


static func extruder_status(extruder: ExtruderModel) -> String:
	var tangle_note := " · 바닥에 닿아 엉킴!" if extruder.hanging_tangled else ""
	return (
		"%s · 호퍼 %.1f g\n나온 길이 %.1f cm%s\n적정 18~32 cm (34 cm 초과 시 엉킴)"
		% [
			ExtruderModel.die_label(extruder.die),
			extruder.hopper_grams,
			extruder.hanging_length * 100.0,
			tangle_note
		]
	)


static func style_buy_button(button: Button, highlighted: bool) -> void:
	if highlighted:
		var hl := StyleBoxFlat.new()
		hl.bg_color = Color(0.82, 0.56, 0.16)
		hl.set_corner_radius_all(5)
		button.add_theme_stylebox_override("normal", hl)
		button.add_theme_color_override("font_color", Color("#1b1408"))
	else:
		button.remove_theme_stylebox_override("normal")
		button.remove_theme_color_override("font_color")
