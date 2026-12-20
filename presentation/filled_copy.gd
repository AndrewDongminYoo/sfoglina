extends RefCounted

## User-facing Korean copy for filled pasta: what FillingBench reports and what is selected.

const LINES := {
	"cover_filled": "속을 넣은 반죽으로는 덮을 수 없어요.",
	"cover_filling": "덮는 면이 속을 다 덮지 못해요. 더 큰 면을 올려 주세요.",
	"cover_off_bench": "덮는 면이 작업대 밖으로 나가요. 작업대 안쪽에서 덮어 주세요.",
	"cover_over": "덮는 면이 옆에 놓인 면 위로 나가요. 옆의 면을 치우고 덮어 주세요.",
	"cover_pinched": "가운데를 집은 면으로는 덮을 수 없어요.",
	"cover_small": "덮는 면이 작아요. 아래 면을 다 덮는 면을 올려 주세요.",
	"cover_thick": "덮는 면이 두꺼워요. 1mm보다 얇게 밀어 주세요.",
	"cover_thickness": "두 면의 두께가 너무 달라요. 비슷한 두께로 밀어 주세요.",
	"cover_thin": "덮는 면이 너무 얇아요. 0.5mm보다 얇으면 속이 비치고 찢어져요.",
	"cover_twice": "이미 다른 면으로 덮었어요.",
	"covered": "면을 덮었어요. 속 둘레를 손가락으로 눌러 공기를 빼 주세요.",
	"filled": "속을 올렸어요. 빈손으로 다른 면을 끌어 와 덮어 주세요.",
	"filling_covered": "덮은 뒤에는 속을 올리거나 덜어 낼 수 없어요.",
	"filling_edge": "속이 면 밖으로 나가요. 조금 안쪽에 올려 주세요.",
	"filling_miss": "펼쳐 놓은 면 위에 속을 올려 주세요.",
	"filling_overlap": "속이 서로 겹쳐요. 조금 떨어뜨려 올려 주세요.",
	"filling_pinched": "가운데를 집은 면에는 속을 올릴 수 없어요.",
	"filling_taken": "속을 덜어 냈어요.",
	"filling_thick": "면이 두꺼워요. 1mm보다 얇게 민 면에 속을 올려 주세요.",
	"filling_thin": "면이 너무 얇아요. 0.5mm보다 얇으면 속이 비치고 찢어져요.",
	"no_cut": "속을 넣은 반죽은 커터로 자를 수 없어요.",
	"no_pack": "속을 넣은 반죽은 아직 봉투에 담을 수 없어요.",
	"no_pinch": "속을 넣은 반죽은 집을 수 없어요.",
	"no_roll": "속을 넣은 반죽은 롤러에 다시 넣을 수 없어요.",
	"press_dry": "반죽이 너무 말라서 붙지 않아요. 새 반죽으로 다시 만들어 주세요.",
	"press_stamped": "찍어 낸 뒤에는 눌러도 다시 붙지 않아요.",
	"press_uncovered": "먼저 다른 면으로 덮은 뒤 눌러 주세요.",
	"sealed": "",
	"stamp_empty": "속이 없는 자리예요. 속이 가운데 오게 찍어 주세요.",
	"stamp_hole": "이미 찍어 낸 자리와 겹쳐요.",
	"stamp_off": "스탬프가 두 겹 반죽 밖으로 나가요.",
	"stamp_uncovered": "먼저 다른 면으로 덮은 뒤 찍어 주세요.",
	"stamped": "라비올리를 잘 찍어 냈어요.",
	"stamped_air": "안에 공기가 남아 이음새가 벌어졌어요.",
	"stamped_cut": "스탬프가 속을 잘라 이음새가 벌어졌어요.",
}
const SEAMS := {"": "잘 붙음", "air": "공기가 남아 벌어짐", "cut": "속이 잘려 벌어짐"}


static func selected(layers: DoughLayers) -> String:
	var piece := layers as StampedPiece
	if piece != null:
		return "둥근 라비올리 · 반죽 약 %.1f g\n%s" % [piece.grams(), SEAMS[piece.seam_reason]]
	return "선택한 면 · 속을 올림" if layers.cover == null else "선택한 면 · 속을 넣고 덮음"
