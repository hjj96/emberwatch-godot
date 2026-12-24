extends Control
## Short-lived forest signs, one per imminent front. No additional particles,
## lights, per-enemy nodes or simulation changes. Forecast the real queue,
## including its scheduler delay. An arrow on the rim points off camera.
const HORIZON := 3.2
const CHAR := Color("#281e24")
const GOLD := Color("#ffd487")
const CORAL := Color("#ff9a79")
var horde: Node
var cues: Array[Dictionary]=[]

func setup(mode: Node) -> void:
	horde=mode
	name="WoodlineSignals"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func forecast(mode: Node) -> Array[Dictionary]:
	var found: Array[Dictionary]=[]
	var g: Node3D=mode.g
	var b: Node3D=g.siege
	if not mode.auto_spawn or b.phase not in ["wave","prep"] or b.opening.is_empty(): return found
	var prep: bool=b.phase=="prep"
	if not prep and b.enemies.size()>=int(b.opening.cap): return found
	var queue: Array=b.opening.queue
	var t: float=-maxf(0.0,mode.due-g.now) if prep else b.elapsed-b.departure_delay
	var sides:=0
	for i in range(0 if prep else int(b.spawn_index),queue.size()):
		var entry: Dictionary=queue[i]
		var eta:=maxf(0,float(entry.startAt)-t)
		if eta>HORIZON: break
		if not entry.get("arcade",false): continue
		var side:=int(entry.portal)
		if sides & (1<<side): continue
		sides|=1<<side
		var origin: Dictionary=g.data.meta.portals[side]
		var spot:=Vector2(origin.x,origin.z)
		var gate:=int(entry.get("gate",-1))
		if is_instance_valid(g.raid_forest) and gate>=0 and gate<g.raid_forest.gates.size():
			var site: Dictionary=g.raid_forest.gates[gate]
			if site.has("start"): spot=site.start
		found.append({"side":side,"gate":gate,"pack":int(entry.raid_pack),"at":spot,"eta":eta})
		if found.size()>=4: break
	return found

func sample() -> void:
	var fresh:=forecast(horde)
	var changed:=not fresh.is_empty() or not cues.is_empty()
	cues=fresh
	if changed: queue_redraw()

func _draw() -> void:
	if cues.is_empty() or not is_instance_valid(horde) or size.x<160 or size.y<155: return
	var g: Node3D=horde.g
	var camera: Camera3D=g.cam
	if not is_instance_valid(camera): return
	# Clip to a quiet inner frame, clear of the top title and the bottom build prompt.
	var frame:=Rect2(Vector2(30,157),size-Vector2(60,317))
	var middle:=frame.get_center()
	for signal_row in cues:
		var at: Vector2=signal_row.at
		var world:=Vector3(at.x,g.ground(at)+1.85,at.y)
		var screen:=camera.unproject_position(world)
		var delta:=screen-middle
		var rim:=not frame.has_point(screen)
		var point:=screen
		if rim:
			var half:=frame.size*.5
			var edge:=minf(half.x/maxf(.001,absf(delta.x)),half.y/maxf(.001,absf(delta.y)))
			point=middle+delta*edge
		var axis:=delta.normalized() if rim else Vector2.DOWN
		var normal:=Vector2(-axis.y,axis.x)
		var warm:=1.0-clampf(float(signal_row.eta)/HORIZON,0.0,1.0)
		var tint:=GOLD.lerp(CORAL,warm)
		# Two small stitched chevrons, not an opaque panel or a red floor decal.
		for band in 2:
			var tip:=point-axis*(float(band)*6.0)
			var wing:=6.0 if band==0 else 4.5
			var path:=PackedVector2Array([tip-axis*5.0+normal*wing,tip,tip-axis*5.0-normal*wing])
			draw_polyline(path,CHAR,5.5,true)
			draw_polyline(path,tint if band==0 else GOLD.darkened(.17),2.6,true)
