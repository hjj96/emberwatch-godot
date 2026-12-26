extends SceneTree
## Real GUI input while combat is paused, including two levels earned at once.
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		errors += 1
		push_error(message)
	return ok

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _pad(code: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		root.push_input(event, true)

func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = point - root.get_mouse_position()
	event.position = point
	root.push_input(event, true)

func _click(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)

func _exercise(g: Node3D) -> void:
	var xp: Node = g.experience
	var hud: Control = xp.overlay
	var expected: Array = g.battle_forge.cards.duplicate(true)
	var mouse := Input.mouse_mode
	xp._rng.seed = 7
	for i in 2:
		xp.xp = xp.required() - xp.XP_PER_KILL
		xp.award_kill()
	g._offer_level_reward()
	if not _check(paused and hud.opened and xp.pending == 2, "missing queued drafts"): return
	_key(KEY_1)
	_check(not hud._animating_pick and xp.pending == 2, "opening input chose a card")
	await create_timer(.65).timeout

	var slot: int = xp.choices.find_custom(func(card): return card.stat == "base")
	if not _check(slot >= 0, "missing tower"): return
	var tower: Button = hud.cards[slot]
	var other: Button = hud.cards[(slot+1)%3]
	var bounds := tower.get_global_rect()
	var point := bounds.get_center()
	expected.append(xp.choices[slot].tower)
	_move(other.get_global_rect().get_center())
	await create_timer(.35).timeout
	_check(other.highlight and other.focus_amount > .75, "hover did not animate during pause")
	_move(point)
	_check(tower.focus_amount < .5, "hover snapped without an animation")
	await create_timer(.35).timeout
	_check(tower.highlight and tower.focus_amount > .75 and not other.highlight and other.focus_amount < .25,
		"hover did not transfer to the next card")
	_check(bounds.is_equal_approx(tower.get_global_rect()), "hover moved the click target")

	_move(point+Vector2(70,-85))
	await create_timer(.2).timeout
	_check(tower._lean.x>.2 and tower._lean.y<-.2, "illustration did not follow the pointer")
	_move(Vector2(30,40))
	await create_timer(.25).timeout
	_check(hud._selected==-1 and tower.focus_amount<.15, "hover stuck after mouse exit")
	_move(point)
	g._set_play_focus(true)
	_click(point)
	_check(hud._animating_pick and paused and xp.pending == 2, "click skipped confirmation")
	_click(point)
	_key(KEY_2)
	_key(KEY_ESCAPE)
	await create_timer(.8).timeout
	if not _check(paused and hud.opened and not hud._animating_pick and xp.pending == 1
		and g.battle_forge.cards == expected, "repeated input changed the queued reward"): return

	# Select the next upgrade by arrow and Enter, regardless of the initial focus.
	g._set_play_focus(true)
	var boost: int = xp.choices.find_custom(func(card): return card.stat != "base")
	expected.append(xp.choices[boost].duplicate())
	for i in 3:
		_key(KEY_RIGHT)
		if hud._selected == boost: break
	_check(hud._selected == boost and hud.cards[boost].highlight, "keyboard did not move focus")
	_key(KEY_ENTER)
	_check(hud._animating_pick and paused, "keyboard skipped confirmation")
	_key(KEY_3)
	await create_timer(.6).timeout
	_check(not paused and not hud.opened and xp.pending == 0 and g.battle_forge.cards == expected,
		"final reward missing or duplicated")
	_check(Input.mouse_mode == mouse and g.build.selected == "", "mouse state or building hotkey leaked")

	# Reopen after combat has resumed, then navigate and accept via the D-pad.
	xp.xp = xp.required() - xp.XP_PER_KILL
	xp.award_kill()
	g._offer_level_reward()
	await create_timer(.55).timeout
	var before: int = hud._selected
	_pad(JOY_BUTTON_DPAD_LEFT)
	var next := posmod(before-1,3) if before>=0 else 2
	_check(hud._selected==next and hud.cards[next].highlight, "gamepad selection")
	var card: Dictionary = xp.choices[next]
	expected.append(card.tower if card.stat=="base" else card.duplicate())
	g._set_play_focus(true)
	_pad(JOY_BUTTON_A)
	await create_timer(.55).timeout
	_check(not paused and g.battle_forge.cards==expected, "gamepad reward")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	fort.session.set_physics_process(false)
	fort.session._set_play_focus(true)
	await _exercise(fort.session)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("REWARD MOTION errors=", errors)
	quit(0 if errors == 0 else 1)
