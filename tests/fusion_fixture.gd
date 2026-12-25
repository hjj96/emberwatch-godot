extends RefCounted
## Assemble a catalogue tower through the live inventory. Keep the legacy
## attack variants available to isolated model, focus and damage probes.
const RECIPES = preload("res://scenes/fusion_recipes.gd")

static func deploy(forge: Node, id: int, point: Vector2, alternate := false) -> String:
	var path := RECIPES.chain(id)
	var first: int = path.front()
	forge.grant_card(first)
	var key: String = forge.place_card(first, point)
	if key.is_empty(): return ""
	var hero: Vector2 = forge.game.position_xz
	forge.game.position_xz = point + Vector2.DOWN*2
	for next in path.slice(1):
		var card: int = RECIPES.PAIRS[next][1]
		forge.grant_card(card)
		if not forge.fuse(key, card):
			forge.game.position_xz = hero
			return ""
	forge.game.position_xz = hero
	var row: Dictionary = forge.game.build.records[key]
	if alternate:
		row.forge_alternate = true
		row.forge_board = forge.combat.rules.catalog[id].alternate.grid
	return key
