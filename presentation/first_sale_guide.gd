extends RefCounted

const RETRY_ORDER_LABEL := "이번 주문 다시 만들기"


## Guidance reads the live models; it never advances a separate tutorial counter.
static func rolling(roller: RollerModel) -> String:
	var sheet := roller.sheet
	if roller.in_pass():
		return "크랭크를 시계 방향으로 끝까지 돌려 주세요.\n반죽이 다 나온 뒤에 다음 동작을 해요."
	if roller.loaded:
		return _loaded(roller)
	if sheet.folded:
		return (
			"접은 반죽은 넓은 간격에서 밀어요.\n다이얼을 0이나 1로 돌리고 다시 넣기를 눌러 주세요."
			if roller.dial >= RollerModel.FREE_SETTINGS
			else "접은 반죽을 다시 넣기로 넣고 밀어 주세요.\n밀가루 색과 둥근 모서리가 사라지는지 살펴봐요."
		)
	var mixed := _mixed(sheet)
	if not mixed or not _rectangular(sheet):
		var reason := "색이 고르게 섞였어요. 둥근 모서리도 정리해 볼까요?" if mixed else "밀가루 색이 아직 남아 있어요."
		return reason + "\n세 겹 접기를 누르고, 넓은 간격에서 다시 넣어 밀어 주세요."
	if sheet.thickest() < SaleModel.LASAGNA_THICKNESS_LIMIT:
		return "색이 고르고 모양도 반듯해졌어요. 두께도 준비됐어요.\n펼치기를 눌러 자를 자리에 놓아 주세요."
	return _thinning(roller)


static func _loaded(roller: RollerModel) -> String:
	if not roller.fits():
		return "반죽이 롤러보다 넓어요. 처음부터 눌러 새 반죽으로 시작해 주세요."
	if not roller.can_feed():
		if roller.dial == RollerModel.GAPS.size() - 1:
			return "가장 얇은 간격이에요. 세 겹 접기로 꺼내 접고, 다이얼을 0이나 1로 돌려 다시 밀어 주세요."
		return "같은 두께로는 반죽이 들어가지 않아요.\n다이얼을 시계 방향으로 두 단계 정도 돌려 간격을 좁혀 보세요."
	if roller.slipping():
		return "크랭크가 헛돌면 반죽은 그대로 두세요.\n다이얼을 반시계 방향으로 돌려 롤러 간격을 조금 넓혀 보세요."
	return "크랭크 손잡이를 누르고 시계 방향으로 돌려 보세요.\n반죽이 롤러를 지나며 길어지고 얇아져요."


static func _thinning(roller: RollerModel) -> String:
	if not roller.sheet.thicker_than(roller.gap()):
		return "색이 고르고 모양도 반듯해졌어요.\n다이얼을 시계 방향으로 두 단계 정도 돌려 간격을 좁혀 주세요."
	if roller.slipping():
		return "한 번에 너무 얇게 줄이려 하고 있어요.\n롤러 간격을 조금 넓혀 주세요."
	return "다시 넣기를 누르고 크랭크를 돌려 주세요.\n한 번에 두 단계 정도씩, 1 mm보다 얇아질 때까지 밀어요."


static func cutting(place: CuttingPlace, knife: bool, can_feed_again: bool) -> String:
	if not place.has_pieces():
		return "작업대에 남은 반죽이 없어요.\n%s를 눌러 새 반죽을 꺼내 보세요." % RETRY_ORDER_LABEL
	var usable := false
	for piece in place.pieces:
		usable = usable or _can_cut_to_order(piece.sheet)
	if not usable:
		if can_feed_again:
			return "아직 자르지 않은 면이에요.\n다시 넣기를 눌러 롤러에서 반죽을 더 다듬어 보세요."
		return "남은 면은 주문에 맞지 않아요.\n%s를 눌러 새 반죽을 꺼내 보세요." % RETRY_ORDER_LABEL
	var selected := place.selected
	if is_instance_valid(selected) and place.pieces.has(selected):
		var assessment := SaleModel.assess(selected.sheet)
		if assessment.accepted:
			var action := "파스타 커터를 한 번 더 눌러 내려놓아 주세요." if knife else "선택한 면 봉투에 담기를 눌러 주세요."
			return "이 면은 봉투에 담을 수 있어요.\n" + action
		if not _can_cut_to_order(selected.sheet):
			return "이 조각은 주문에 쓸 수 없어요.\n작업대에 남은 다른 면을 골라 주세요."
	if knife:
		return "자를 대듯 누른 채 끌었다 놓으면 잘려요.\n19~24 × 5.5~8 cm로 자른 뒤 파스타 커터를 내려놓고 면을 골라 주세요."
	# trunk-ignore(gdlint/max-returns): each return is one guidance line.
	return "파스타 커터를 눌러 면을 잘라 보세요.\n19~24 × 5.5~8 cm의 직사각형이면 돼요. 이미 맞는 면은 눌러 고르세요."


static func _can_cut_to_order(sheet: SheetModel) -> bool:
	var assessment := SaleModel.assess(sheet)
	if assessment.quality != "" or assessment.order == "thickness":
		return false
	var bounds := SaleModel.footprint(sheet)
	var width := bounds.size.x * sheet.cell_width
	var length := bounds.size.y * sheet.cell_length
	# The sale predicate permits 1 mm at the nominal 55 mm and 190 mm boundaries.
	return (
		minf(width, length) >= SaleModel.LASAGNA_SHORT_MIN - 1e-9
		and maxf(width, length) >= SaleModel.LASAGNA_LONG_MIN - 1e-9
	)


static func _mixed(sheet: SheetModel) -> bool:
	for i in sheet.present.size():
		if sheet.present[i] != 0 and sheet.kneading[i] < 1.0:
			return false
	return true


static func _rectangular(sheet: SheetModel) -> bool:
	var bounds := SaleModel.footprint(sheet)
	if not bounds.has_area():
		return false
	for row in range(bounds.position.y, bounds.end.y):
		for column in range(bounds.position.x, bounds.end.x):
			if sheet.present[sheet.index(row, column)] == 0:
				return false
	return true
