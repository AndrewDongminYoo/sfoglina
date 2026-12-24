class_name PastaBook
extends RefCounted

## The pasta forms a customer has recognized, in book order, and the tools they open.

const CHAPTER_ONE: Array[String] = [
	"lasagna", "tagliatelle", "pappardelle", "spaghetti", "linguine"
]
const CHAPTER_TWO: Array[String] = ["farfalle", "lasagne_ricce", "reginette"]
const FORMS: Array[String] = CHAPTER_ONE + CHAPTER_TWO
## Recording all of these forms opens the multi-wheel cutter.
const CUT_FORMS: Array[String] = ["lasagna", "tagliatelle", "pappardelle"]
const NAMES := {
	"farfalle": "파르팔레",
	"lasagna": "라자냐",
	"lasagne_ricce": "라자녜 리체",
	"linguine": "링귀니",
	"pappardelle": "파파르델레",
	"reginette": "레지네테",
	"spaghetti": "스파게티",
	"tagliatelle": "탈리아텔레",
}
## Each note has an intended reading that the recognizer accepts; tests/test_book.gd checks it.
## The chapter 2 readings follow docs/specs/2026-12-12-cutting-tools-design.md.
const NOTES := {
	"farfalle":
	(
		"나비를 닮은 작은 면. 얇게 민 시트를 엄지손가락 폭, 그 두 배 길이로 자른다. "
		+ "긴 변은 곧게, 짧은 두 변은 물결 모양으로 자르고 가운데를 손가락으로 꼭 집는다."
	),
	"lasagna": "오븐에 켜켜이 쌓는 넓은 판. 얇게 민 시트를 손바닥 폭, 한 뼘 길이로 네모나게 자른다.",
	"lasagne_ricce": "가장자리가 물결치는 라자냐. 얇게 민 시트를 손바닥 폭, 한 뼘 길이로 자르되, 긴 두 변을 모두 물결 모양으로 자른다.",
	"linguine": "조개 소스와 어울리는 납작한 국수. 납작한 틀로 뽑아 한 뼘 남짓에서 끊는다.",
	"pappardelle": "진한 소스를 잘 붙잡는 넓은 리본. 엄지손가락 폭쯤으로, 한 뼘보다 길게 썬다.",
	"reginette": "‘작은 왕비’라는 뜻의 물결 리본. 얇게 민 시트를 새끼손가락 폭으로, 한 뼘보다 길게 썰되, 긴 두 변을 모두 물결 모양으로 자른다.",
	"spaghetti": "가장 친숙한 둥근 국수. 둥근 틀로 뽑아 한 뼘 남짓에서 끊는다.",
	"tagliatelle": "라구와 짝을 이루는 리본. 얇게 민 시트를 새끼손가락 폭으로, 한 뼘보다 길게 썬다.",
}
const EXTRUDED := ["spaghetti", "linguine"]
const LOCKED_LINE := "압출기가 있어야 뽑을 수 있다."

static var _whitespace := RegEx.create_from_string("\\p{White_Space}+")

var _recorded := {}


func record(form: String) -> bool:
	if not FORMS.has(form) or _recorded.has(form):
		return false
	_recorded[form] = true
	return true


func is_recorded(form: String) -> bool:
	return _recorded.has(form)


func recorded_forms() -> Array[String]:
	var forms: Array[String] = []
	for form in FORMS:
		if _recorded.has(form):
			forms.append(form)
	return forms


## The tools are derived from the records, so a loaded save opens them without its own field.
func multi_wheel_cutter_open() -> bool:
	return _recorded.has_all(CUT_FORMS)


func pinking_wheel_open() -> bool:
	return _recorded.has_all(CHAPTER_ONE)


func ravioli_stamp_open() -> bool:
	return _recorded.has_all(CHAPTER_TWO)


## The forms the book shows: chapter 2 stays hidden until the pinking wheel opens.
func shown_forms() -> Array[String]:
	return FORMS if pinking_wheel_open() else CHAPTER_ONE


## Replace the recorded set; a list with any unknown item changes nothing.
func restore(forms: Array) -> bool:
	var restored := {}
	for form: Variant in forms:
		if not (form is String and FORMS.has(form)):
			return false
		restored[form] = true
	_recorded = restored
	return true


## A product name equal to a book entry, ignoring case and spaces, is reserved.
static func is_reserved_name(product_name: String, forms := FORMS) -> bool:
	var key := _name_key(product_name)
	if key.is_empty():
		return false
	for form in forms:
		# A form id of two words is written with a space in a name.
		for entry: String in [form, form.replace("_", " "), NAMES[form]]:
			if key == _name_key(entry):
				return true
	return false


static func _name_key(value: String) -> String:
	var trimmed := SaleModel.FreeSale.normalized_name(value)
	return _whitespace.sub(trimmed, "", true).to_lower()
