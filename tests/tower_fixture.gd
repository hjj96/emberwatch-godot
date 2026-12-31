extends RefCounted
## Assemble a catalogue tower through the live inventory. Keep the legacy
## attack variants available to isolated model, focus and damage probes.
const LEVELS = preload("res://scenes/tower_levels.gd")

static func deploy(forge: Node, id: int, point: Vector2, alternate := false) -> String:
	var path := LEVELS.line(id)
	if path.is_empty(): return ""
	var first: int = path.front()
	forge.grant_card(first)
	var key: String = forge.place_card(first, point)
	if key.is_empty(): return ""
	var hero: Vector2 = forge.game.position_xz
	forge.game.position_xz = point + Vector2.DOWN*2
	for step in range(1,LEVELS.level(id)):
		if not upgrade(forge,key):
			forge.game.position_xz = hero
			return ""
	forge.game.position_xz = hero
	var row: Dictionary = forge.game.build.records[key]
	if alternate:
		row.forge_alternate = true
		row.forge_board = forge.combat.rules.catalog[id].alternate.grid
	return key

static func upgrade(forge: Node, key: String) -> bool:
	var card:={"stat":"level"}
	forge.grant_boost(card)
	return forge.apply_boost(key,card)
