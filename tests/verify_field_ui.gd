extends SceneTree
## --script res://tests/verify_field_ui.gd
## Set EMBERWATCH_CAPTURE_DIR to an existing folder for screenshots.
const UI = preload("res://scenes/ember_ui.gd")
const SLOTS := ["wall", "turret", "catapult", "cannon"]
var fort: Node3D
var g: Node3D
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		failures.append(message)
		push_error("Field UI / " + message)
	return ok

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _mouse(code: MouseButton, fine := false, hold := 0.0) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = code
		event.shift_pressed = fine
		event.position = root.get_visible_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		if down and hold>0: g.build.tick_wall(hold)

func _capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	# Only scripted clicks should confirm placement during a rotation sequence.
	var listening: bool = g.is_processing_unhandled_input()
	g.set_process_unhandled_input(false)
	await process_frame
	await RenderingServer.frame_post_draw
	var file := dir.path_join("field-" + tag + ".png")
	_check(root.get_texture().get_image().save_png(file) == OK, "save " + tag)
	g.set_process_unhandled_input(listening)
	# The window can lose OS focus during capture. Restore simulated player
	# input only for the test so the following keypress reaches the live scene.
	g._set_play_focus(true)

func _heading() -> void:
	var heading := UI.heading()
	for glyph in "00:00 4,5 Ё":
		_check(heading.has_char(glyph.unicode_at(0)), "heading misses " + glyph)

func _hud_layout() -> void:
	var hud: Control = g.field_hud
	var bounds := hud.get_global_rect()
	var radar: Rect2 = g.arcade_horde.minimap.get_global_rect()
	_check(g.crosshair.global_position.distance_to(bounds.get_center()) < .6, "centred reticle")
	_check(bounds.encloses(radar) and radar.position.y==14 and radar.end.x==bounds.end.x-UI.EDGE, "upper right minimap")
	var journal: Button = hud.journal
	var frame := journal.get_global_rect()
	_check(hud.find_children("*","Button",true,false)==[journal,g.hero_hud] and journal.is_visible_in_tree() and
		journal.text=="Башни и уровни", "journal and armory are the only field buttons")
	var arsenal:Rect2=g.hero_hud.get_global_rect()
	_check(g.hero_hud.is_visible_in_tree() and bounds.encloses(arsenal) and arsenal.position.y>100 and
		arsenal.end.x<=UI.EDGE+280 and not arsenal.intersects(frame), "armory below hero health and clear of journal")
	_check(bounds.encloses(frame) and frame.position.y>bounds.end.y-hud.RIBBON_TOP and
		frame.end.x<bounds.get_center().x-UI.GAUGE_SIZE.x*.5, "journal clear of bottom ribbon")
	_check(hud.RIBBON_TOP < bounds.size.y * .14, "compact inventory ribbon")
	var full: int = g.battle_forge.HOTKEYS.size()+2
	_check((hud.SLOT.x+hud.GAP)*full-hud.GAP+66 <= UI.GAUGE_SIZE.x,"a full page fits over the gauge")
	hud.refresh()
	_check(hud.inventory==[g.battle_forge.starter_id],"starter next to the wall slot")

func _preview_angle(degrees: int, zoom: float) -> void:
	var b: Node3D = g.build
	b.preview()
	g._update_hud()
	var tag := "%s %d°" % [b.selected, degrees]
	# The controls also contain numbers, so check the current angle before the first separator.
	var title: String = g.prompt.text.get_slice("·",0).strip_edges()
	_check(is_equal_approx(b.rotation_index*90.0, degrees) and title.ends_with(" %d°" % degrees),
		tag+" angle hint: "+g.prompt.text)
	_check(is_zero_approx(angle_difference(b.ghost.rotation.y, -deg_to_rad(degrees))), tag+" preview rotation")
	_check(is_equal_approx(g.distance,zoom),tag+" wheel moved camera")

func _tower_rotation(kind: String) -> void:
	var zoom: float = g.distance
	var b: Node3D = g.build
	b.preview()
	var site: Vector3 = b.ghost.position
	for step in 24:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN)
		var degrees := ((step+1)*15)%360
		_preview_angle(degrees,zoom)
		_check(b.ghost.position.is_equal_approx(site), kind+" wheel moved site")
		if kind == "turret" and degrees%90==0: await _capture("tower-%d" % degrees)
	_mouse(MOUSE_BUTTON_WHEEL_UP,true)
	_preview_angle(359,zoom)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
	_preview_angle(0,zoom)
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_preview_angle(345,zoom)
	_key(KEY_R)
	_preview_angle(75,zoom)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_preview_angle(90,zoom)
	for angle in [180,270,0]:
		_key(KEY_R)
		_preview_angle(angle,zoom)

func _slots() -> void:
	_check(g.battle_forge.hand.size()==1 and g.battle_forge.card_count(g.battle_forge.starter_id)==1, "starting tower card")
	g.battle_forge.clear_hand()
	g.field_hud.refresh()
	for key in g.battle_forge.HOTKEYS:
		_key(key)
		_check(g.build.selected=="" and g.battle_forge.pending.is_empty() and g.field_hud.inventory.is_empty(),
			"empty inventory hotkey "+str(key))
	await _capture("no-card")
	_key(KEY_C)
	_check(not paused and g.build.selected=="" and g.battle_forge.pending.is_empty(),"C should be inactive")
	g.experience._rng.seed = 430
	for i in 200:
		g.experience.xp = g.experience.required() - g.experience.XP_PER_KILL
		g.experience.award_kill()
		for slot in g.experience.choices.size():
			if g.experience.choices[slot].stat=="base": g.experience.choose(slot)
			if not g.experience.pending: break
		if g.experience.pending:
			var bonus: int = g.experience.choices.find_custom(func(c): return c.stat not in ["base","walls"])
			_check(bonus>=0 and g.experience.choose(bonus),"complete single-tower draft")
		if g.battle_forge.hand.has_all(["B","K","P"]): break
	_check(g.battle_forge.hand.has_all(["B","K","P"]), "missing earned bases")
	var hand: Dictionary = g.battle_forge.hand.duplicate()
	_key(KEY_F)
	_check(g.hero_kit.weapon==g.hero_kit.T.SWORD and g.build.selected=="" and g.battle_forge.pending.is_empty() and not paused,
		"F must switch weapons without opening construction")
	_key(KEY_1)
	_check(g.build.selected=="" and g.battle_forge.pending.is_empty(), "retired build key")
	for i in SLOTS.size():
		if i==0: _key(KEY_2)
		else:
			var forge: Node = g.battle_forge
			var index: int = forge.cards.find(i)
			if not _check(index>=0,"missing earned card "+SLOTS[i]): return
			var size: int = forge.HOTKEYS.size()
			var page := floori(float(index)/size)
			for step in posmod(page-forge.page,forge.page_count()): _mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
			_key(forge.HOTKEYS[index%size])
			_check(forge.pending.get("slot")==index, "preview the exact inventory card")
		_check(g.build.selected == SLOTS[i], "slot " + str(i+2))
		if i >= 1: _check(g.battle_forge.pending.get("type") == SLOTS[i] and not g.prompt.text.contains("монет"), "card-only preview")
		if i >= 1: await _tower_rotation(SLOTS[i])
		_mouse(MOUSE_BUTTON_RIGHT)
		_check(g.build.selected == "" and g.battle_forge.pending.is_empty(), "cancel " + SLOTS[i])
	_check(g.arcade_horde.sections == 0 and g.battle_forge.hand == hand and g.build.records.is_empty(), "slot preview cost")

func _journal() -> void:
	var button: Button = g.field_hud.journal
	var forge: Node = g.battle_forge
	var cards: Array = forge.cards.duplicate()
	var zoom: float = g.distance
	var cursor := InputEventKey.new()
	cursor.physical_keycode = KEY_ALT
	cursor.pressed = true
	root.push_input(cursor,true)
	# Deliver a real click through the scaled field HUD.
	var point := button.get_global_transform_with_canvas() * (button.size*.5)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event,true)
	cursor.pressed = false
	root.push_input(cursor,true)
	var book: Control = forge.workbench
	if not _check(paused and is_instance_valid(book) and book.is_visible_in_tree(), "journal button opens book"): return
	_check(not g.field_hud.visible and not g.experience.overlay.visible and book._visible_ids.size()==95, "journal catalogue")
	for key in [KEY_F3,KEY_C,KEY_1,KEY_3,KEY_R]:
		_key(key)
		_check(paused and forge.workbench==book and not g.engineering.opened and g.build.selected=="", "journal modal isolation")
	_key(KEY_END)
	_check(book.active==book.LEVELS.LINES.back().back(), "navigate to final tower")
	await _capture("journal")
	_key(KEY_ESCAPE)
	_check(not paused and not is_instance_valid(forge.workbench) and not g.pause_menu.opened and
		g.field_hud.visible and g.experience.overlay.visible, "journal escape")
	_check(g.distance==zoom and forge.cards==cards and g.build.records.is_empty() and g.arcade_horde.sections==0 and
		not g.melee_held and g.contact_at<0, "journal click leaked into world")
	g.arcade_horde.grant_sections(5)
	_key(KEY_2)
	g.build.preview()
	g._update_hud()
	_check(g.build.ghost.visible and g.build.last_hint == "", "valid wall preview")
	await _capture("build")
	_check(g.prompt.get_global_rect().end.y < g.field_hud.size.y - g.field_hud.RIBBON_TOP, "hint above ribbon")
	_key(KEY_C)
	_check(not paused and g.build.selected=="wall" and not is_instance_valid(forge.workbench), "C changed wall preview")

func _pause() -> void:
	var menu: Control = g.pause_menu
	var time: float = g.now
	var zoom: float = g.distance
	_mouse(MOUSE_BUTTON_WHEEL_UP,true)
	_preview_angle(359,zoom)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
	_preview_angle(0,zoom)
	for step in 2:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN)
		_preview_angle(15*(step+1),zoom)
	for step in 7:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
		_preview_angle(31+step,zoom)
	var site: Vector3 = g.build.ghost.position
	var rotation: float = g.build.rotation_index
	await _capture("wall-37")
	_key(KEY_ESCAPE)
	if not _check(paused and menu.opened and menu.is_visible_in_tree(), "Escape opens pause over preview"): return
	g.set_physics_process(true)
	await physics_frame
	await physics_frame
	g.set_physics_process(false)
	_check(g.now == time, "pause stops simulation")
	await _capture("pause")
	_check(menu.panel.size.x <= 330 and menu.panel.size.y <= 420 and not menu.guide.visible, "compact pause")
	_key(KEY_F1)
	_check(menu.guide.visible and not menu.panel.get_global_rect().intersects(menu.guide.get_global_rect()), "control guide")
	for i in menu.GUIDES.size():
		var key := menu.guide.get_child(1+2*i) as Label
		var hint := menu.guide.get_child(2+2*i) as Label
		_check(key.get_rect().end.x+4<=hint.position.x,"control guide key overlaps action "+key.text)
		_check(hint.get_rect().end.y<=menu.guide.size.y-12,"control guide bottom margin")
	await _capture("guide")
	_key(KEY_F1)
	_check(not menu.guide.visible and menu.opened, "return to pause from guide")
	var settings: Control = menu.settings
	settings.audio_path = "user://verify-pause-%d-%d.cfg" % [OS.get_process_id(),Time.get_ticks_usec()]
	menu.settings_button.pressed.emit()
	_check(settings.is_visible_in_tree() and not menu.panel.visible and paused, "settings over pause")
	_key(KEY_F1)
	_check(not menu.guide.visible and settings.visible, "settings own keyboard input")
	var muted: bool = g.siege_audio.muted
	settings.sound_button.pressed.emit()
	_check(g.siege_audio.muted != muted and paused, "sound switch on pause")
	settings.sound_button.pressed.emit()
	_check(g.siege_audio.muted == muted, "restore audio preference")
	var mix: Dictionary = g.siege_audio.levels.duplicate()
	settings.sliders.effects.value = 50
	settings.sliders.nature.value = 0
	settings.sliders.music.value = 25
	_check(is_equal_approx(g.siege_audio.group_gain("effects"),linear_to_db(.25)) and
		g.siege_audio.group_gain("nature")<=-80 and paused and
		is_equal_approx(g.siege_audio.group_gain("music"),linear_to_db(.0625)),"independent volume controls")
	for group in mix: settings.sliders[group].value = mix[group]
	_key(KEY_ESCAPE)
	_check(paused and menu.opened and menu.panel.visible and not settings.visible and menu.settings_button.has_focus(), "Escape back to pause")
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.audio_path)) == OK, "saved volume fixture")
	for key in [KEY_F3, KEY_TAB, KEY_C, KEY_F, KEY_1, KEY_R, KEY_BACKSPACE]:
		_key(key)
		_check(paused and menu.opened and not g.engineering.opened and
			not is_instance_valid(g.battle_forge.workbench), "pause input isolation " + str(key))
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_mouse(MOUSE_BUTTON_WHEEL_UP,true)
	await process_frame
	if not _check(fort.session == g, "restart leaked through pause"): return
	_key(KEY_ESCAPE)
	_check(not paused and not menu.opened and g.build.selected == "wall" and g.build.ghost.visible and
		is_equal_approx(g.build.rotation_index,rotation), "Escape resumes previous preview")
	_preview_angle(37,zoom)
	_key(KEY_ESCAPE)
	menu.resume_button.pressed.emit()
	_check(not paused and g.build.selected == "wall", "resume button")
	_mouse(MOUSE_BUTTON_LEFT,false,3.0)
	if not _check(g.build.records.size() == 1 and g.arcade_horde.sections == 4 and g.build.selected == "wall", "place one section after resume"): return
	var wall: Dictionary = g.build.records.values().front()
	var edge: Array = g.build.shape(wall)
	var axis := Vector2(edge[2]-edge[0],edge[3]-edge[1])
	_check(Vector2(wall.x,wall.z).is_equal_approx(Vector2(site.x,site.z)) and
		is_zero_approx(angle_difference(wall.yaw,deg_to_rad(37))) and
		is_zero_approx(angle_difference(wall.node.rotation.y,-wall.yaw)), "wall lost 37° after placement")
	_check(is_equal_approx(axis.length(),2.0) and is_equal_approx(absf(axis.normalized().dot(Vector2.RIGHT.rotated(wall.yaw))),1.0),
		"wall collision must follow the model")
	_preview_angle(37,zoom)
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(g.build.selected == "" and g.build.records.size() == 1, "cancel after build")

func _restart_and_leave() -> void:
	var menu: Control = g.pause_menu
	_key(KEY_ESCAPE)
	menu.restart_button.pressed.emit()
	_check(paused and menu.confirm_button.is_visible_in_tree(), "confirm restart")
	await _capture("confirm")
	_key(KEY_ESCAPE)
	await process_frame
	if not _check(fort.session == g and paused and menu.opened and not menu.confirm_button.is_visible_in_tree(), "Escape cancels restart"): return
	menu.restart_button.pressed.emit()
	menu.confirm_button.pressed.emit()
	await process_frame
	await process_frame
	if not _check(is_instance_valid(fort.session) and fort.session != g and not paused, "confirmed restart"): return
	g = fort.session
	g._set_play_focus(true)
	_check(g.arcade_horde.sections == 0 and g.build.records.is_empty() and g.build.selected == "", "restart defaults")
	_key(KEY_ESCAPE)
	g.pause_menu.menu_button.pressed.emit()
	_check(paused and g.pause_menu.confirm_button.is_visible_in_tree(), "confirm return")
	g.pause_menu.confirm_button.pressed.emit()
	_check(not paused and fort.session == null and fort.menu.visible, "return to title")

func _run() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	_heading()
	await process_frame
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.tick(0.1, Vector2.ZERO)
	# Keep both corners of the 37° wall beyond the apron with the new depth.
	g.position_xz = Vector2(1, 10.3)
	g.yaw = 0.0
	g.pitch = 0.43
	g.message_until = g.now
	g._update_view(0.025, true)
	g._update_hud()
	await process_frame
	_hud_layout()
	await _capture("hud")
	_key(KEY_F1)
	_check(g.preview.visible and g.preview.text.contains("Башни и уровни") and
		g.preview.text.contains("Shift + колесо   Страницы карт") and not g.preview.text.contains("Колесо строительства") and
		g.preview.text.contains("У (E)") and g.preview.text.contains("ремонта") and g.preview.text.contains("20%") and
		g.preview.text.contains("Й (Q)   Разобрать · держать 0,5 с") and g.preview.text.contains("Пауза"), "F1 help")
	await _capture("help")
	_key(KEY_ESCAPE)
	_check(g.pause_menu.opened and not g.preview.visible,"pause covers field help")
	_key(KEY_ESCAPE)
	_check(not paused and g.preview.visible,"resume restores field help")
	_key(KEY_F1)
	_check(not g.preview.visible, "close help")
	_key(KEY_TAB)
	_check(paused and is_instance_valid(g.battle_forge.workbench), "open tower gallery")
	await _capture("book")
	_key(KEY_TAB)
	_check(not paused and not is_instance_valid(g.battle_forge.workbench), "close tower gallery")
	await _slots()
	await _journal()
	if failures.is_empty(): await _pause()
	if failures.is_empty(): await _restart_and_leave()
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	print("FIELD UI errors=", failures.size())
	quit(0 if failures.is_empty() else 1)
