extends SceneTree
## Exercise both settings entry points with a disposable profile.
const LENS = preload("res://scenes/frontier_lens.gd")
const AUDIO = preload("res://scenes/siege_audio.gd")
const LANG = preload("res://scenes/language.gd")
var profile := "user://verify-settings-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		push_error(why)

func _bind(panel: Control) -> void:
	panel.graphics_path = profile + "-graphics.cfg"
	panel.audio_path = profile + "-audio.cfg"

func _press(button: Button) -> void:
	var settings := button.find_parent("SettingsOverlay")
	if settings and not button.is_visible_in_tree():
		for i in settings._pages.size():
			if settings._pages[i].is_ancestor_of(button):
				settings._tabs[i].pressed.emit()
				break
	_check(button.is_visible_in_tree() and not button.disabled, "Unavailable button " + str(button.name))
	if button.toggle_mode: button.button_pressed = true
	button.pressed.emit()

func _escape() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.physical_keycode = KEY_ESCAPE
		event.pressed = down
		root.push_input(event, true)

func _capture(tag: String) -> void:
	await process_frame
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var path := dir.path_join("shared-" + tag + ".png")
	_check(root.get_texture().get_image().save_png(path) == OK, "Save " + path)

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	var title: Control = fort.menu
	var home: Control = title._settings
	_bind(home)
	var track := title.get_node("MenuTheme") as AudioStreamPlayer
	var audible := DisplayServer.get_name() != "headless" or OS.get_cmdline_user_args().has("--mix-audio")
	LANG.select("ru")
	await _capture("menu")
	_press(title.find_child("Settings",true,false))
	_press(home.find_child("Language_ru",true,false))
	_press(home.find_child("Effects0",true,false))
	_check(LENS.quality==LENS.Quality.OFF,"Disable screen effects in the title")
	_press(home.find_child("Effects2",true,false))
	_press(home.find_child("MSAA1",true,false))
	_press(home.find_child("RenderScale100",true,false))
	if AUDIO.muted_for_run: _press(home.sound_button)
	home.sliders.effects.value = 60
	home.sliders.nature.value = 35
	home.sliders.music.value = 50
	await _capture("menu-settings")
	if audible:
		_check(track.playing and is_equal_approx(track.volume_db,title.MENU_DB + AUDIO.group_gain("music")), "Title music gain")
	_press(home.sound_button)
	_escape()
	await process_frame
	_check(not home.visible and title.visible and not track.playing, "Mute and Esc to title")
	AUDIO.loaded = false
	AUDIO.muted_for_run = false
	AUDIO.levels = {"effects":100,"nature":100,"music":80}
	AUDIO.read_levels(home.audio_path)
	_check(AUDIO.muted_for_run and AUDIO.levels == {"effects":60,"nature":35,"music":50}, "Reload saved mix")

	fort._open_live()
	var game: Node3D = fort.session
	var pause: Control = game.pause_menu
	var battle: Control = pause.settings
	_bind(battle)
	game._set_play_focus(true)
	game.tick(.1,Vector2.ZERO)
	game._update_view(.025,true)
	game._update_hud()
	_escape()
	await _capture("pause")
	_check(paused and pause.opened and game.siege_audio.muted, "Pause with the title mix")
	var now: float = game.now
	_press(pause.settings_button)
	_check(battle.sliders.music.value == 50 and battle.sliders.nature.value == 35, "Open shared mix")
	_press(battle.sound_button)
	_press(battle.find_child("Language_en",true,false))
	_check(battle.find_child("Effects2",true,false).button_pressed, "Shared screen effects")
	_press(battle.find_child("Effects1",true,false))
	_check(LENS.quality==LENS.Quality.CLEAR,"Disable blur without losing colour")
	_press(battle.find_child("MSAA2",true,false))
	_press(battle.find_child("RenderScale125",true,false))
	battle.sliders.music.value = 65
	battle.sliders.effects.value = 40
	await _capture("pause-settings")
	_check(not game.siege_audio.muted and not track.playing and LANG.current == "en", "Live settings must not start title music")
	_check(root.msaa_3d == Viewport.MSAA_4X and is_equal_approx(root.scaling_3d_scale,1.25), "Live graphics settings")
	_check(game.preview.text.contains("Recipe Journal") and game.battle_forge.combat.rules.catalog[19].name == "Tesla Tower", "Translate the active run")
	_press(battle.find_child("Language_ru",true,false))
	_check(game.preview.text.contains("Журнал рецептов") and game.battle_forge.combat.rules.catalog[19].name == "Башня Теслы", "Restore Russian during play")
	_press(battle.find_child("Language_en",true,false))
	_press(battle.find_child("ExitGame",true,false))
	_check(pause.confirm_button.is_visible_in_tree() and pause.cancel_button.has_focus(), "Confirm exit before losing a run")
	await _capture("exit-confirm")
	_escape()
	_check(paused and battle.is_visible_in_tree() and not pause.panel.visible, "Esc cancels exit back to settings")
	_press(battle.find_child("ExitGame",true,false))
	_press(pause.cancel_button)
	_check(paused and battle.is_visible_in_tree(), "Cancel preserves the settings context")
	_press(battle.find_child("Back",true,false))
	await process_frame
	_check(paused and pause.opened and not battle.visible and fort.session == game and game.now == now, "Back keeps this run paused")
	_press(pause.settings_button)
	_escape()
	_check(paused and not battle.visible and pause.panel.is_visible_in_tree(), "Esc returns to pause")
	_press(pause.menu_button)
	_press(pause.confirm_button)
	await process_frame
	_press(title.find_child("Settings",true,false))
	_check(not paused and home.sliders.music.value == 65 and home.sliders.effects.value == 40 and home.sliders.nature.value == 35, "Updated title mix")
	for id in ["Language_en","MSAA2","RenderScale125","Effects1"]:
		_check(home.find_child(id,true,false).button_pressed, "Stale title option " + id)
	_press(home.find_child("Back",true,false))
	_check(track.playing == audible and not AUDIO.muted_for_run, "Return to title music")
	LENS.quality = LENS.Quality.OFF
	home.load_preferences()
	_check(LENS.quality==LENS.Quality.CLEAR,"Reload the saved graphics profile")
	await title.stop_music_for_exit()
	for path in [home.graphics_path,home.audio_path]:
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "Remove temporary profile")
	fort.queue_free()
	await process_frame
	print("SHARED SETTINGS failures=", failures)
	quit(0 if failures == 0 else 1)
