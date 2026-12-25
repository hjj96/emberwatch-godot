extends RefCounted
## Both settings screens share the current language. A paused session also
## refreshes formatted messages and the loaded tower catalogue on changes.
const ENGLISH: Translation = preload("res://data/en.po")
const CODES := ["ru", "en"]
const DEFAULT := "en"
static var current := "ru"

static func select(code: String) -> void:
	current = code if code in CODES else DEFAULT
	if current == "en":
		TranslationServer.add_translation(ENGLISH)
	else:
		# Russian source strings must not fall through to Godot's English fallback.
		TranslationServer.remove_translation(ENGLISH)
	TranslationServer.set_locale(current)

# Translate before interpolation, concatenation or custom canvas drawing.
static func t(source: String) -> String:
	return String(TranslationServer.translate(source)) if current == "en" else source

static func decimal(value: String) -> String:
	return value.replace(".", ",") if current == "ru" else value

static func localize_rows(rows: Variant) -> void:
	if current != "en": return
	if rows is Array:
		for row in rows: localize_rows(row)
	elif rows is Dictionary:
		for key in rows:
			if key in ["name", "role", "effect", "detail", "clue", "description"] and rows[key] is String:
				rows[key] = t(rows[key])
			elif rows[key] is Dictionary or rows[key] is Array:
				localize_rows(rows[key])
