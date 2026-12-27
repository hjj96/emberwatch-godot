extends SceneTree
## The entry point, restart, return path and invalid routes must agree.
const MAIN = preload("res://scenes/main_mode.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	await verify(fort)

static func verify(fort: Node3D) -> void:
	var menu: Control = fort.menu
	var failures := PackedStringArray()
	var start: Button = menu.mode_buttons.get(MAIN.ID)
	if not start or menu.mode_buttons.size()!=1 or start.text!=MAIN.TITLE:
		push_error("Expected a single main-mode button")
		fort.get_tree().quit(1)
		return
	if fort.get_viewport().gui_get_focus_owner()!=start:
		failures.append("Initial keyboard focus")
	var journal := menu.find_child("TowerForge",true,false) as Button
	if journal.text != "Журнал рецептов" or menu.find_child("Graphics",true,false).is_visible_in_tree():
		failures.append("Title should show a short journal caption and keep settings closed")
	for child in menu.find_children("*","Button",true,false):
		if child != start and child.name not in ["TowerForge","Settings","ExitGame","Mute","Back","Language_ru","Language_en","MSAA0","MSAA1","MSAA2","RenderScale100","RenderScale125","Effects0","Effects1","Effects2"]:
			failures.append("Unexpected menu route "+str(child.name))
	for mode in ["normal","creator","fort_test","orc_tide"]:
		menu.launch_requested.emit(MAIN.MAP_ID,mode)
	menu.launch_requested.emit("compact",MAIN.ID)
	if fort.session or not menu.visible: failures.append("Obsolete route started a session")
	await _capture(fort,"menu")
	start.pressed.emit()
	if not fort.session or not fort.session.arcade_horde or fort.session.map_id!="frontier" or menu.visible:
		push_error("Main button did not launch Frontier")
		fort.get_tree().quit(1)
		return
	var prior: Node3D = fort.session
	prior.set_physics_process(false)
	prior._set_play_focus(true)
	if not prior.arcade_horde.auto_spawn or prior.siege.phase!="prep" or not prior.siege.enemies.is_empty():
		failures.append("Autospawn disabled at launch or missing preparation")
	if prior.cam.projection!=Camera3D.PROJECTION_ORTHOGONAL or not is_equal_approx(prior.arcade_horde.PRESSURE.BOSS_AT-prior.siege.assault_time(),825.0) or prior.progress.coins!=18:
		failures.append("Main mode defaults")
	for i in 270: prior.tick(.025,Vector2.ZERO)
	prior._update_view(.025,true)
	prior._update_hud()
	if prior.siege.phase!="wave" or prior.siege.enemies.is_empty() or prior.siege.opening.queue.size()!=34:
		failures.append("First wave")
	await _capture(fort,"frontier")
	fort._open_live("compact")
	if fort.session!=prior: failures.append("Invalid request replaced live game")
	fort._live_key(prior,KEY_BACKSPACE)
	await fort.get_tree().process_frame
	await fort.get_tree().process_frame
	if not fort.session or fort.session==prior or fort.session.map_id!=MAIN.MAP_ID or fort.session.siege.wave!=1 or fort.session.cam.projection!=Camera3D.PROJECTION_ORTHOGONAL or not fort.session.arcade_horde.auto_spawn:
		failures.append("Restart")
	if fort.session:
		var current: Node3D = fort.session
		current._set_play_focus(true)
		fort._live_key(current,KEY_BACKSPACE)
		fort._live_key(current,KEY_ESCAPE)
		if fort.session!=current or not current.pause_menu.opened or not fort.get_tree().paused:
			failures.append("Escape did not open pause menu")
		else:
			current.pause_menu.menu_button.pressed.emit()
			if fort.session!=current or not current.pause_menu.confirm_button.is_visible_in_tree():
				failures.append("Missing return confirmation")
			else:
				current.pause_menu.confirm_button.pressed.emit()
	await fort.get_tree().process_frame
	await fort.get_tree().process_frame
	if fort.session or fort.get_tree().paused or not menu.visible or fort.get_viewport().gui_get_focus_owner()!=start:
		failures.append("Return to menu or stale restart")
	if fort.cam.projection!=Camera3D.PROJECTION_PERSPECTIVE:
		failures.append("Menu retained the gameplay projection")
	for issue in failures: push_error(issue)
	print("MAIN Frontier 1 mode, 1 map, automatic wave, restart and Escape ok=",failures.is_empty())
	await menu.stop_music_for_exit()
	fort.get_tree().quit(0 if failures.is_empty() else 1)

static func _capture(fort: Node3D,tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	fort.get_viewport().get_texture().get_image().save_png(dir.path_join(tag+".png"))
