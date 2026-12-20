extends Node
## Owns the three dawns in a single outing. The fort, stock, actors and
## clock belong to Live and stay intact when the player keeps defending.
const suggested := Vector2(4,-6)
var g: Node3D
var clan: Node3D
var endless := false
var nights := 0
var screen := ""
var hud: Control
var dialog: CanvasLayer
var danger := false
var danger_at := Vector2.ZERO
var next_horn := 0.0
var _owns_pause := false
var _camera_before := Transform3D.IDENTITY

func setup(live: Node3D, ui: bool) -> void:
	g=live
	clan=preload("res://scenes/returning_clan.gd").new()
	g.add_child(clan)
	clan.setup(g)
	g.hired_builders.hire()
	g.message_until=0.0
	if ui:
		hud=preload("res://scenes/journey_hud.gd").new()
		g.canvas.add_child(hud)
		hud.setup(g)
		dialog=preload("res://scenes/journey_dialog.gd").new()
		add_child(dialog)
		dialog.setup(self)

func blocked() -> bool:
	return screen!=""

func tick(dt: float) -> void:
	var r: Node3D=g.siege
	if r.phase=="lose":
		_present("defeat")
		return
	if r.wave>nights+1:
		nights=r.wave-1
		if nights<=3: clan.dawn(nights)
		if nights==3:
			g.events.append({"kind":"journeyWon","fire":r.fire,"at":g.now})
		g.cancel_melee_input()
		g.build.hide_selection()
		if g.build_wheel: g.build_wheel.close_wheel()
	clan.tick(dt)
	if r.phase=="prep" and g.day_cycle.phase==&"day": _dawn_choice()
	_check_fire(r)

func _check_fire(r: Node3D) -> void:
	var nearest := 4.5*4.5
	var at := Vector2.INF
	if r.phase=="wave":
		for foe in r.enemies:
			if foe.hp<=0: continue
			var pos: Vector2=foe.at
			if pos.length_squared()<nearest:
				at=pos
				nearest=pos.length_squared()
	if at.is_finite() and not danger and g.now>=next_horn:
		g.events.append({"kind":"hearthAlarm","at":at,"wave":r.wave})
		next_horn=g.now+6.0
	danger=at.is_finite()
	danger_at=at

func _dawn_choice() -> bool:
	if nights==2 and clan.post<0:
		_present("post")
		return true
	if nights==3 and not endless:
		_present("victory")
		return true
	return false

func request_night() -> void:
	if blocked() or g.siege.phase!="prep": return
	# Don't let Enter during dawn skip a decision or start night 4 under
	# the victory screen. The actual day cycle still owns all transitions.
	if _dawn_choice(): return
	g.day_cycle.request_raid()

func pause_game() -> void:
	if not blocked(): _present("pause")

func _present(kind: String) -> void:
	if blocked(): return
	screen=kind
	g.cancel_melee_input()
	if not dialog: return
	if g.build_wheel: g.build_wheel.close_wheel()
	g.canvas.hide()
	_camera_before=g.cam.transform
	if kind!="pause": g.clear_effects()
	if kind=="victory":
		for resident in clan.residents: resident.node.show()
		var pan:=-3.6 if get_viewport().get_visible_rect().size.x>=1000 else 0.0
		g.cam.position=Vector3(pan,5.4,10.6)
		g.cam.look_at(Vector3(pan,1.05,0),Vector3.UP)
	_owns_pause=not get_tree().paused
	if _owns_pause: get_tree().paused=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	dialog.present(kind,g)

func respond(action: String) -> void:
	match screen:
		"pause":
			if action not in ["resume","menu"]: return
		"post":
			if action not in ["north","west","menu"]: return
			if action!="menu": clan.assign_post(0 if action=="north" else 1)
		"victory":
			if action not in ["continue","menu"]: return
			if action=="continue": endless=true
		"defeat":
			if action not in ["retry","menu"]: return
		_: return
	if dialog:
		dialog.hide()
		g.cam.transform=_camera_before
		g.canvas.show()
		_unpause()
	if action=="menu":
		g.return_to_menu.emit()
		return
	if action=="retry":
		g.restart_journey.emit()
		return
	screen=""
	if hud:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		g._update_hud()

func _unpause() -> void:
	if _owns_pause:
		get_tree().paused=false
		_owns_pause=false

func _exit_tree() -> void:
	_unpause()

func refresh_hud(context: StringName) -> void:
	if hud and not blocked(): hud.refresh(context)
