extends Control
## Field reference. Keep captions, keycaps and the accessible copy in sync.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const GROUPS := [
	[
		["WASD", "Движение", "Shift", "Бег"],
		["Пробел", "Прыжок", "Левая кнопка", "Удар"],
		["H", "Оружие и навыки", "F", "Сменить оружие"],
		["ПКМ", "Рывок", "Удерживай ЛКМ", "Серия ударов"],
		["G", "Зов от костра", "Shift+G", "Зов от героя"],
		["", "Радиус 12 м. Побеждай врагов для заряда."],
	],
	[
		["3–9, 0", "Карты над шкалой опыта"],
		["На земле", "Выбери карту башни для установки"],
		["На башне", "Выбери карту · ЛКМ или повтор цифры"],
		["Колесо", "Масштаб", "Shift + колесо", "Страницы карт"],
		["Z", "Мощь", "X", "Контроль"],
	],
	[
		["2", "Веди ЛКМ вдоль стены · 1 с, под угрозой 3 с"],
		["", "Наборы секций стены выпадают в картах"],
		["Колесо", "Поворот", "Shift", "Точнее", "R", "90°"],
		["Левая кнопка", "Поставить", "Правая кнопка", "Отмена"],
		["У (E)", "Удерживай для ремонта · 20% прочности в секунду"],
		["Й (Q)", "Разобрать · держать 0,5 с"],
	],
	[
		["Tab", "Журнал рецептов", "F3", "Инженерное меню"],
		["V", "Вид камеры", "F2", "Второй игрок", "F5", "Звук"],
		["Backspace", "Начать заново", "Esc", "Пауза"],
		["C", "Слияние башен", "Enter", "Начать волну досрочно"],
	],
]
var text := ""
var _rows: Array[PackedStringArray] = []
var _contexts: Array[String] = []
var _socket := UI.box(Color("#0b151e"),Color("#8b7454"),5)

func _init() -> void:
	name = "FieldGuide"
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(496,577)

func refresh_language() -> void:
	_rows.clear()
	_contexts.assign([LANG.t("На земле"),LANG.t("На башне")])
	var lines := PackedStringArray([LANG.t("УПРАВЛЕНИЕ")+"   ·   F1"])
	for section: Array in GROUPS:
		if not _rows.is_empty(): _rows.append(PackedStringArray())
		for bindings: Array in section:
			var row := PackedStringArray()
			for source: String in bindings:
				row.append(LANG.t(source) if not source.is_empty() else "")
			lines.append("   ".join(row).strip_edges())
			_rows.append(row)
	text = "\n".join(lines)
	accessibility_name = text
	queue_redraw()

func _draw() -> void:
	UI.plank(self, Rect2(Vector2.ZERO,size),9)
	draw_texture_rect(UI.HELM,Rect2(21,16,42,25),false)
	draw_string(UI.heading(),Vector2(75,36),LANG.t("УПРАВЛЕНИЕ"),HORIZONTAL_ALIGNMENT_LEFT,240,23,UI.GOLD)
	UI.divider(self,Vector2(332,28),78)
	_keycap("F1",size.x-59,29)
	draw_line(Vector2(20,49),Vector2(size.x-20,49),UI.LINE)
	var y := 67.0
	for row in _rows:
		if row.is_empty():
			draw_line(Vector2(21,y-7),Vector2(size.x-21,y-7),Color(UI.LINE,.56))
			y+=10
			continue
		for i in range(0,row.size(),2):
			var x := 21.0
			if i>0: x = 240.0 if row.size()==4 else (183.0 if i==2 else 358.0)
			var label := row[i+1]
			var hint := row[i].is_empty()
			if hint:
				x+=62
			elif row[i] in _contexts:
				draw_string(UI.body(),Vector2(x,y+5),row[i],HORIZONTAL_ALIGNMENT_LEFT,76,14,UI.MINT)
				x+=84
			else:
				var width := _keycap(row[i],x,y)
				x+=maxf(width+9,62.0 if i==0 else 44.0)
			draw_string(UI.body(),Vector2(x,y+5),label,HORIZONTAL_ALIGNMENT_LEFT,size.x-x-18,14 if hint else 15,UI.MUTED if hint else UI.TEXT)
		y+=23

func _keycap(key: String, x: float, y: float) -> float:
	var width := maxf(33,ceilf(UI.body().get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x)+14)
	draw_style_box(_socket,Rect2(x,y-10,width,21))
	draw_string(UI.body(),Vector2(x,y+5),key,HORIZONTAL_ALIGNMENT_CENTER,width,14,UI.GOLD)
	return width
