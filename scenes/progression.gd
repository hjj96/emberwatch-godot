extends Node3D
## Legacy equipment recipes use camp level, never a wallet or pickups.
var camp_level := 1
var rules: Dictionary

func setup(_live: Node3D) -> void:
	rules=JSON.parse_string(FileAccess.get_file_as_string("res://data/rune-v430.json"))
