extends SceneTree
## Exercise the real title, book and battle with --audio-driver Dummy -- --mix-audio.
const AUDIO = preload("res://scenes/siege_audio.gd")
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	var audible := DisplayServer.get_name() != "headless" or OS.get_cmdline_user_args().has("--mix-audio")
	# Keep this test independent of the player's saved volume.
	AUDIO.loaded = true
	AUDIO.levels.music = 70
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	var menu: Control = fort.menu
	var track := menu.get_node("MenuTheme") as AudioStreamPlayer
	var stream := track.stream as AudioStreamOggVorbis
	_check(stream and stream.loop and stream.get_length() > 90.0, "Missing title loop")
	_check(track.playing == audible, "Title playback on boot")
	var poster := menu.get_node("Daylight") as TextureRect
	_check(poster.texture.get_size() == Vector2(3840, 2160), "Expected a 4K daylight illustration")
	if audible:
		var first := track.get_stream_playback().get_instance_id()
		var book := menu.find_child("TowerForge", true, false) as Button
		book.pressed.emit()
		await process_frame
		_check(not menu.visible and track.playing, "Opening book interrupted title")
		menu.get_parent().get_node("Workshop").closed.emit()
		await process_frame
		_check(menu.visible and track.get_stream_playback().get_instance_id() == first, "Book restarted music")
		menu.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		_check(track.stream_paused, "Focus loss")
		menu.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		_check(not track.stream_paused, "Focus return")
		track.seek(stream.get_length() - .08)
		await create_timer(.48).timeout
		_check(track.playing and track.get_playback_position() < 2.0, "Track did not loop")
	fort._open_live()
	await process_frame
	_check(not track.playing, "Title over battle")
	fort.session.siege_audio.set_level("music", 0)
	fort._leave_live()
	await process_frame
	_check(not track.playing, "Zero volume ignored")
	AUDIO.levels.music = 55
	AUDIO.muted_for_run = true
	menu.reopen()
	_check(not track.playing, "Mute ignored")
	AUDIO.muted_for_run = false
	menu.reopen()
	_check(track.playing == audible, "Return to title")
	if audible:
		await process_frame
		_check(is_equal_approx(track.volume_db, menu.MENU_DB + AUDIO.group_gain("music")), "Music slider ignored")
	await menu.stop_music_for_exit()
	_check(not track.playing, "Playback pending on exit")
	fort.queue_free()
	await process_frame
	print("TITLE THEME mix=", audible, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
