extends RefCounted
## Tower profiles shared by live combat and the tower gallery.
const LANG = preload("res://scenes/language.gd")
const BALANCE = preload("res://scenes/forge_balance.gd")
const FIRST_LEGEND := 61
const LAST_LEGEND := 65
var catalog: Dictionary = {}
var patterns: Array[Dictionary] = []

func _init() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/tower_forge.json"))
	LANG.localize_rows(rows)
	for row in rows:
		var id := int(row.id)
		row.id = id
		if id==3: row.effect=row.effect%LANG.decimal(str(BALANCE.STARTERS.cannon.base.radius))
		if id in [7,11,15]: row.effect=row.effect%BALANCE.FIRE[id]
		if id in BALANCE.FIRE and BALANCE.FIRE_MIN.has(BALANCE.FIRE[id]):
			var minimum: int=BALANCE.FIRE_MIN[BALANCE.FIRE[id]]
			row.effect+=" "+LANG.t("Раз в секунду прямой удар по цели наносит не менее %d ед. дополнительного урона.")%minimum
		if id==51: row.effect=row.effect%BALANCE.ICE[id]
		if id in BALANCE.SHATTER:
			var bonus: int=BALANCE.SHATTER[id]
			row.effect+=" "+LANG.t("Ядро другой башни раскалывает лёд и наносит на %d%% больше урона.")%bonus
			if BALANCE.SHATTER_MIN.has(bonus):
				row.effect+=" "+LANG.t("Минимальная прибавка при расколе — %d.")%BALANCE.SHATTER_MIN[bonus]
		catalog[id] = row
		# Alternate attack profiles are still exercised by combat tests.
		patterns.append({"row":row, "alternate":false})
		if row.has("alternate"):
			var other: Dictionary = row.duplicate()
			other.merge(row.alternate, true)
			patterns.append({"row":other, "alternate":true})
