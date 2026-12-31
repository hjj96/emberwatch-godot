extends SceneTree
## Real GUI input while combat is paused, including two levels earned at once.
var errors := 0
var completed := false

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

func _expect(expected: Array, card: Dictionary) -> void:
	if card.stat=="walls": return # Granted directly to section stock.
	expected.append(card.tower if card.stat=="base" else card.duplicate())

func _bounds(hud: Control) -> void:
	var panel := hud.get_global_rect()
	var previous := Rect2()
	for button in hud.cards:
		var bounds: Rect2 = button.get_global_rect()
		_check(panel.encloses(bounds) and not bounds.intersects(previous), "overlapping or clipped card")
		previous = bounds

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
	if not _check(hud.cards.size()==4 and xp.choices.size()==4, "expected four cards"): return
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud.size = Vector2(1024,576)
	_bounds(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bounds(hud)
	_key(KEY_1)
	_check(not hud._animating_pick and xp.pending == 2, "opening input chose a card")
	await create_timer(.65).timeout

	for slot_id in xp.choices.size():
		var item:Dictionary=xp.choices[slot_id]
		var face:Button=hud.cards[slot_id]
		if item.stat=="base":
			_check(face.badge==face.LANG.t("УР. %d")%face._tier,"upper tower badge")
		elif item.has("percent"):
			_check(face.badge=="+%d%%"%item.percent,"upper boost badge")
	var slot: int = xp.choices.find_custom(func(card): return card.stat == "base")
	if not _check(slot >= 0, "missing tower"): return
	var tower: Button = hud.cards[slot]
	var other: Button = hud.cards[(slot+1)%4]
	var draft: Array = xp.choices.duplicate(true)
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
	if DisplayServer.get_name()!="headless":
		var lens=preload("res://scenes/frontier_lens.gd")
		await RenderingServer.frame_post_draw
		var shine:=tower.get_node("Foil") as Sprite2D
		_check(shine.visible==(lens.quality==lens.Quality.CINEMA),"foil ignored graphics settings")
		if shine.visible:
			_check(shine.texture==tower.art and shine.material is ShaderMaterial,"foil lost illustration mask")

	_move(point+Vector2(70,-85))
	await create_timer(.2).timeout
	_check(tower._lean.x>.2 and tower._lean.y<-.2, "illustration did not follow the pointer")
	_move(Vector2(30,40))
	await create_timer(.25).timeout
	_check(hud._selected==-1 and tower.focus_amount<.15, "hover stuck after mouse exit")
	_move(point)
	g._set_play_focus(true)
	_click(point)
	_check(not hud._animating_pick and paused and xp.pending==2 and xp.picked==[slot] and tower.disabled,
		"first click must seal its card immediately")
	_click(point)
	_key([KEY_1,KEY_2,KEY_3,KEY_4][slot])
	_key(KEY_ESCAPE)
	await create_timer(.8).timeout
	if not _check(paused and hud.opened and not hud._animating_pick and xp.pending == 2
		and xp.choices==draft and xp.picked==[slot] and g.battle_forge.cards == expected,
		"first pick changed the draft or granted another card"): return
	_check(tower.disabled and tower.visible and not tower.highlight and other.visible and not other.disabled,
		"first pick is not marked or other cards disappeared")
	_click(point)
	_key([KEY_1,KEY_2,KEY_3,KEY_4][slot])
	_check(not hud._animating_pick and xp.picked==[slot],"same slot selected twice")
	# Keyboard focus must cycle around the three remaining cards.
	g._set_play_focus(true)
	_key(KEY_LEFT)
	_check(hud._selected==posmod(slot-1,4), "keyboard moved to the wrong neighbour")
	_key(KEY_RIGHT)
	var second := (slot+1)%4
	_check(hud._selected==second and hud.cards[second].highlight, "keyboard did not skip the taken slot")
	_expect(expected,xp.choices[second])
	_key(KEY_ENTER)
	_check(hud._animating_pick and paused, "keyboard skipped confirmation")
	_key(KEY_3)
	await create_timer(.9).timeout
	if not _check(paused and hud.opened and xp.pending==1 and xp.picked.is_empty()
		and g.battle_forge.cards==expected and not tower.disabled, "next level lost or not reset"): return

	# All four hotkeys, including the last one, are owned by the overlay.
	_expect(expected,xp.choices[3])
	_key(KEY_4)
	_check(xp.picked==[3] and paused and g.battle_forge.cards==expected,"fourth card hotkey")
	_expect(expected,xp.choices[1])
	_key(KEY_2)
	await create_timer(.55).timeout
	_check(not paused and not hud.opened and xp.pending == 0 and g.battle_forge.cards == expected,
		"final reward missing or duplicated")
	_check(Input.mouse_mode == mouse and g.build.selected == "", "mouse state or building hotkey leaked")

	# Reopen after combat has resumed, then navigate and accept via the D-pad.
	xp.xp = xp.required() - xp.XP_PER_KILL
	xp.award_kill()
	# Exercise the artwork, level indicators and accessible names together.
	xp.choices.assign([xp.tower_card(1),xp.tower_card(2),xp.tower_card(3),{"stat":"level"}])
	g._offer_level_reward()
	await create_timer(.55).timeout
	for i in 3:
		var b: Button = hud.cards[i]
		var rank: String = b.LANG.t("УРОВЕНЬ  %d") % 1
		_check(b._tier==1 and b.art!=null and b.accessibility_name.ends_with(rank), "tower tier")
	var upgrade: Button=hud.cards[3]
	_check(upgrade.badge=="+1" and upgrade.ICONS.level!=null and upgrade.accessibility_name.contains("+1"),"tower level card and badge")
	_move(Vector2(30,40))
	var before: int = hud._selected
	_pad(JOY_BUTTON_DPAD_LEFT)
	var next := posmod(before-1,4) if before>=0 else 3
	_check(hud._selected==next and hud.cards[next].highlight, "gamepad selection")
	_expect(expected,xp.choices[next])
	g._set_play_focus(true)
	_pad(JOY_BUTTON_A)
	await create_timer(.55).timeout
	_check(paused and xp.picked==[3] and g.battle_forge.cards==expected and xp.boosts.back()=={"stat":"level"}, "gamepad level reward")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	_expect(expected,xp.choices[(next+1)%4])
	_pad(JOY_BUTTON_A)
	await create_timer(.55).timeout
	_check(not paused and g.battle_forge.cards==expected, "gamepad second reward")
	completed = true

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	fort.session.set_physics_process(false)
	fort.session._set_play_focus(true)
	await _exercise(fort.session)
	_check(completed, "reward input scenario interrupted")
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("REWARD MOTION errors=", errors)
	quit(0 if errors == 0 else 1)
