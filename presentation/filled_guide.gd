extends RefCounted

## The next step for filled pasta in free sale. It reads the pieces on the bench and names the
## choices that they leave; it does not require one of them.

const Copy := preload("res://presentation/filled_copy.gd")

const START := "1mm보다 얇은 면에 속을 올려 주세요.\n큰 면에 여러 개를 올려도, 미리 자른 조각에 하나씩 올려도 돼요."
const COVER := "속을 올렸으면 도구를 내려놓고, 다른 면을 끌어다 덮어 주세요."
const NO_COVER := "덮을 면이 없어요.\n면을 둘로 자르거나 새 반죽을 밀어 한 장 더 준비해 주세요."
const DIVIDE := "속 사이를 커터로 자르거나 둥근 스탬프로 찍어 주세요.\n누르기를 쓰면 더 납작해져요."
const PRESS := "누르기로 속 둘레를 한 바퀴 눌러 가장자리를 붙여 주세요."
const PACK := "완성했어요! 도구를 내려놓고 조각을 골라 봉투에 담아 주세요."
const DELIVER := "봉투가 찼어요. 손님에게 건네 주세요."


## The line for the bench, or "" when no work on filled pasta is going on.
static func line(
	place: CuttingPlace,
	tool: CuttingPlace.Tool,
	free_sale: SaleModel.FreeSale,
	product_name: String = ""
) -> String:
	if free_sale.delivered:
		return ""
	if free_sale.packed_filled and free_sale.packed_grams >= SaleModel.FreeSale.MINIMUM_GRAMS:
		return DELIVER if free_sale.can_deliver(product_name) else Copy.LINES["pack_named"]
	var piece := _in_work(place)
	if piece == null:
		return START if tool in FillingBench.TOOLS else ""
	var reason := piece.filled.pack_reason()
	match reason:
		"":
			var bag_reason := free_sale.pack_filled_reason(piece.filled, product_name)
			return PACK if bag_reason == "" else Copy.LINES[bag_reason]
		"pack_uncovered":
			return COVER if _has_cover_for(place, piece) else NO_COVER
		"pack_uncut":
			return DIVIDE
		"pack_open":
			return PRESS
	# trunk-ignore(gdlint/max-returns): each return is one guidance line.
	return Copy.LINES[reason]


## The selected piece when it has filling, or else the one that is nearest to a bag: finished
## first, then the last one that can still be finished.
static func _in_work(place: CuttingPlace) -> SheetMesh:
	var selected := place.selected
	if is_instance_valid(selected) and place.pieces.has(selected) and selected.filled != null:
		return selected
	var found: SheetMesh = null
	for piece in place.pieces:
		if piece.filled == null or piece.filled.dollops.is_empty():
			continue
		var reason := piece.filled.pack_reason()
		if reason == "":
			return piece
		if reason in ["pack_open", "pack_uncovered", "pack_uncut"]:
			found = piece
	return found


static func _has_cover_for(place: CuttingPlace, target: SheetMesh) -> bool:
	var filled := target.filled as FilledSheet
	if filled == null:
		return false
	for piece in place.pieces:
		if piece != target and piece.filled == null and filled.cover_reason(piece.sheet) == "":
			return true
	return false
