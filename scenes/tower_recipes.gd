extends RefCounted
## Rules shared by the workbench, placement hints and the book.
## "." is unused by a recipe. A spare card never blocks a shorter recipe.
const LANG = preload("res://scenes/language.gd")
const BALANCE = preload("res://scenes/forge_balance.gd")
const WILDCARD := "BKP"
const WEAPONS := WILDCARD + "DC"
const CENTER_IDS := {"B":1, "K":2, "P":3, "D":66, "C":67}
const DECK := "BKPYMLFIDC"
const LIMIT := 5
const FIRST_LEGEND := 61
const LAST_LEGEND := 65
const LEGEND_COUNT := LAST_LEGEND-FIRST_LEGEND+1
const ROTATE := [6,3,0,7,4,1,8,5,2]
const MIRROR := [2,1,0,5,4,3,8,7,6]
var catalog: Dictionary = {}
var patterns: Array[Dictionary] = []

static func is_legend(id: int) -> bool:
	return id >= FIRST_LEGEND and id <= LAST_LEGEND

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
		_register(row, false)
		if row.has("alternate"):
			var other: Dictionary = row.duplicate()
			other.merge(row.alternate, true)
			_register(other, true)

func _transform(grid: String, order: Array) -> String:
	var result := ""
	for i in order:
		result += grid[i]
	return result

func _register(row: Dictionary, alternate: bool) -> void:
	var pattern: String = row.grid
	var forms := {}
	for turn in 4:
		forms[pattern] = true
		forms[_transform(pattern, MIRROR)] = true
		pattern = _transform(pattern, ROTATE)
	# A lone rune works on a side or a corner.
	var cost := 9 - pattern.count(".")
	if cost == 2:
		var rune := pattern.erase(4, 1).replace(".", "")
		for corner in [0,2,6,8]:
			var form := "...." + pattern[4] + "...."
			form[corner] = rune
			forms[form] = true
	patterns.append({"row":row, "alternate":alternate, "cost":cost, "forms":forms.keys()})

func legal(board: String) -> bool:
	if board.length() != 9 or not WEAPONS.contains(board[4]) or 9 - board.count(".") > LIMIT:
		return false
	for k in board:
		if k != "." and not DECK.contains(k):
			return false
	return true

func _fits(board: String, pattern: String) -> bool:
	# A legacy wildcard means one of the original three centre cards.
	if pattern[4] == "*" and not WILDCARD.contains(board[4]): return false
	for i in 9:
		if pattern[i] != "." and pattern[i] != "*" and board[i] != pattern[i]:
			return false
	return true

func resolve(board: String) -> Array[Dictionary]:
	var best: Array[Dictionary] = []
	if not legal(board):
		return best
	var cost := 0
	var count := 9 - board.count(".")
	for recipe in patterns:
		if recipe.cost < cost or recipe.cost > count:
			continue
		for pattern in recipe.forms:
			if not _fits(board, pattern):
				continue
			if recipe.cost > cost:
				best.clear()
				cost = recipe.cost
			best.append({"row":recipe.row, "alternate":recipe.alternate, "cost":cost, "mask":pattern})
			break
	return best

## Mark only cells that use the card to complete a new, longer recipe.
## Replacing a card can also reveal a different recipe of equal length.
func suggestions(board: String, card: String, target := 0) -> Array[int]:
	var result: Array[int] = []
	if card.length() != 1 or not DECK.contains(card) or not legal(board):
		return result
	var present := resolve(board)
	var final_moves: Array[int] = []
	for i in 9:
		if i == 4 or board[i] == card:
			continue
		var candidate := board
		candidate[i] = card
		for hit in resolve(candidate):
			if hit.cost < present[0].cost or hit.mask[i] == ".":
				continue
			if not present.any(func(old): return old.row.id == hit.row.id and old.alternate == hit.alternate):
				if i not in result:
					result.append(i)
				if hit.row.id == target and i not in final_moves:
					final_moves.append(i)
	# If the chosen riddle can be solved now, distinguish its final move from ties.
	return final_moves if final_moves else result
