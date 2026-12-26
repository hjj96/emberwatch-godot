extends Node3D
## One shared PackedScene per species, one skinned mesh per instance.
## The siege clock drives living actors. Death continues after removal from enemies.
const EnemyFall = preload("res://scenes/enemy_fall.gd")
const MELEE = preload("res://scenes/enemy_melee.gd")
const LOOK = preload("res://scenes/mob_gaze.gd")
const RALLY = preload("res://scenes/bestiary/rally.gd")
const BOSSES := {"B01-gorr":"B01", "B02-matriarch":"B02"}
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
const CombatPose = preload("res://scenes/bestiary/combat_pose.gd")
const Stride = preload("res://scenes/bestiary/bestiary_stride.gd")
const BOSS_SCALE := .50
# Main contact frame in each authored one-second attack.
const IMPACT := {
	"01-drummer":.49, "02-horn":.56, "03-sapper":.43, "04-trapper":.57,
	"05-cook":.56, "06-climber":.36, "07-ironmaw":.39, "08-reaver":.40,
	"09-abyss":.49, "10-troll":.56, "11-stinger":.46, "12-hexer":.44,
	"13-stump":.45, "14-toad":.49, "15-cap":.48, "B01-gorr":.56, "B02-matriarch":.51,
}
# First body contact or compression in the 30 fps Death clips, before the rebound.
# Most rigs fall on frame 25. The final frames are the settling pose.
const FALL_FRAME := {
	"08-reaver":24, "11-stinger":27, "13-stump":24, "14-toad":24, "15-cap":22,
	"16-snail":23, "19-hornet":19, "20-gargoyle":18, "22-moth":20, "24-bomber":21,
	"25-wraith":24, "26-mimic":24, "29-ram":23, "30-kiln":24, "34-skull":22,
	"38-magma":14, "40-sand":18, "49-hydra":29, "50-worm":22, "51-cyclops":22,
	"52-slime":32, "53-imp":18, "55-grinder":32, "56-ballista":31, "57-cauldron":27,
	"58-book":29, "59-flail":30, "60-throne":27, "B02-matriarch":22, "B05-elder":29,
	"B07-kraken":19, "B08-minotaur":20, "B09-glacier":32, "B10-dragon":13,
}
static var _sources := {}
static var _loading := {}
var rig: Skeleton3D
var eyes := preload("res://scenes/bestiary/eye_rig.gd").new()
var _gaze := Vector2.ZERO
var _serial := 0
var _next_look := 0.0
var _last_look := -1.0
var cast_bone := -1
var actor: Node3D
var skill: Node3D
var player: AnimationPlayer
var _mesh: MeshInstance3D
var body_scale := 1.0
var crown_height := 2.0
var crowd_radius := 0.0
var hit_height := .93
var _impact := .5
var _fall_frame := 25
var _stride := 0.0
var _gait: Stride
var _species: String
var _acting: CombatPose
var _hurt_at := -5.0
var _next_sample := 0.0
var _next_lod := 0.0
var _period := 0.0
var _dead := false

static func _model_path(id: String) -> String:
	return "res://scenes/bestiary/%s.tscn" % BOSSES[id] if BOSSES.has(id) else "res://assets/bestiary/models/%s.glb" % id

# Read the next models between spawns. Only the main thread instantiates
# scenes or touches bones. Bound outstanding jobs even on a restart.
static func _finish(id: String) -> void:
	var scene:=ResourceLoader.load_threaded_get(_loading[id])
	if scene: _sources[id]=scene
	_loading.erase(id)

static func finish_pending() -> void:
	for id: String in _loading.keys(): _finish(id)

static func prepare(queue: Array, start: int, horizon: float) -> int:
	for id: String in _loading.keys():
		if ResourceLoader.load_threaded_get_status(_loading[id])!=ResourceLoader.THREAD_LOAD_IN_PROGRESS: _finish(id)
	while start<queue.size() and _loading.size()<2:
		var entry: Dictionary=queue[start]
		if float(entry.startAt)>horizon: break
		start+=1
		var id: String=entry.get("bestiary","")
		if id.is_empty() or _sources.has(id) or _loading.has(id): continue
		var path:=_model_path(id)
		if ResourceLoader.load_threaded_request(path,"PackedScene")==OK: _loading[id]=path
	return start

func _init(id: String, serial: int) -> void:
	var boss := id.begins_with("B")
	if _loading.has(id): _finish(id)
	if not _sources.has(id):
		_sources[id] = load(_model_path(id))
	actor = (_sources[id] as PackedScene).instantiate()
	if RALLY.POWERS.has(id):
		var body := actor
		body.name = "Body"
		actor = RALLY.new()
		actor.add_child(body)
	body_scale = ROSTER.UNITS[id].scale
	if boss:
		skill = actor
		if BOSSES.has(id): skill.manual = true
		# Scale the foot-anchored rig, never the world-space skill field.
		actor.get_node("Body").scale *= body_scale
	else:
		actor.scale *= body_scale
	add_child(actor)
	_impact = IMPACT.get(id, .5)
	_fall_frame = FALL_FRAME.get(id, 25)
	rig = actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	cast_bone = rig.find_bone("Mandible" if id == "08-reaver" else "CastPoint")
	_species = id
	_serial = serial
	_mesh=actor.find_children("*","MeshInstance3D",true,false)[0]
	eyes.bind(id,rig,_mesh)
	_gait = Stride.new(id,rig,body_scale,serial)
	_stride = fposmod(serial * .305573, Stride.CYCLE)

func _ready() -> void:
	player = actor.find_child("AnimationPlayer", true, false) as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var bounds:=_mesh.mesh.get_aabb()
	# Mean horizontal half-extent, trimmed to the occupied silhouette.
	# A weapon tip, wing or tail should not claim a whole empty lane.
	crowd_radius = (bounds.size.x + bounds.size.z) * body_scale * .19
	crown_height = bounds.end.y * body_scale
	hit_height = (bounds.position.y + bounds.size.y * .52) * body_scale
	_mesh.extra_cull_margin = 3.0 if skill else .6 * maxf(1.0, body_scale)
	_sample(&"Move", _stride)

func _sample(clip: StringName, moment: float, now := 0.0) -> void:
	var previous := player.current_animation
	if not _acting and (clip==&"Attack" or clip==&"Hurt"):
		_acting = CombatPose.new(_species,rig)
	if previous!=clip and _acting and clip!=&"Skill":
		_acting.capture(rig,clip,now)
	if previous==&"Move": _gait.release(rig)
	if previous!=clip: player.play(clip, 0.0)
	player.seek(moment, true)
	match clip:
		&"Move": _gait.apply(rig,moment,now)
		&"Attack": _acting.strike(rig,moment,_impact)
		&"Hurt": _acting.recoil(rig,moment)
	if _acting and _acting.blending() and clip!=&"Skill":
		_acting.blend(rig,now,moment/_impact if clip==&"Attack" else 0.0)

func sync_skill() -> void:
	if skill and skill.is_casting() and not _dead:
		_sample(&"Skill", skill.elapsed)
		_gaze = _gaze.lerp(Vector2(0,-.46),smoothstep(.0,.32,skill.elapsed))
		eyes.apply(rig,_gaze)

func hurt(now: float, push := Vector2.ZERO, strength := 0.0) -> void:
	if _dead or (skill and skill.is_casting()): return
	# Repeated projectiles must let the flinch reach its peak.
	if now - _hurt_at < .21: return
	_hurt_at = now
	if not _acting: _acting = CombatPose.new(_species,rig)
	_acting.impact(push.rotated(rotation.y),strength)
	_sample(&"Hurt", 0.0, now)

func die(landed := Callable(), fall: EnemyFall = null) -> void:
	if _dead: return
	_dead = true
	_gait.release(rig)
	eyes.apply(rig,Vector2.ZERO)
	if skill: skill.cancel()
	set_meta(&"trial_effect", true)
	if not fall:
		rotation.x = 0.0
		rotation.z = 0.0
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	player.play(&"Death", .06)
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	var collapse := create_tween()
	collapse.tween_interval(player.get_animation(&"Death").length + .10)
	if fall:
		collapse.parallel().tween_method(fall.skinned_pose,0.0,1.0,_fall_frame / 30.0)
	if landed.is_valid():
		collapse.parallel().tween_callback(landed).set_delay(_fall_frame / 30.0)
	collapse.tween_callback(queue_free)

func _attack(foe: Dictionary, now: float) -> float:
	# Follow the lighting-up of the actual attack marker, including clock slows.
	var order: Dictionary
	var contact := -1.0
	if foe.has("ranged_order"):
		order = foe.ranged_order
		contact = order.contact
	elif foe.has("hex_order"):
		order = foe.hex_order
		contact = foe.hex_end
	elif foe.has("throw_order"):
		order = foe.throw_order
		contact = order.end
	elif foe.has("heavy_order"):
		order = foe.heavy_order
		contact = order.contact
	elif foe.has("actor_attack"):
		order = foe.actor_attack
		contact = order.contact
	elif foe.has("hero_swing"):
		order = foe.hero_swing
		contact = order.contact
	if contact > now:
		return _impact * clampf(inverse_lerp(float(order.start), contact, now), 0.0, 1.0)
	var last := maxf(float(foe.strike), float(foe.get("throw_released", -5.0)))
	if last < 0.0 or last < _hurt_at or now - last >= .39: return -1.0
	return lerpf(_impact, 1.0, (now - last) / .39)

func _look(foe: Dictionary, forward: Vector2, now: float) -> void:
	if now<_next_look: return
	var camera:=get_viewport().get_camera_3d()
	var gap:=camera.global_position.distance_squared_to(global_position) if camera else 0.0
	if gap>1600.0 or (not skill and gap>841.0):
		_next_look=now+.2
		return
	var delta:=clampf(now-_last_look,0.0,.12)
	_last_look=now
	_next_look=now+(.05 if gap>196.0 else .015)
	var focus:=foe.has("hero_swing") or foe.has("ranged_order") or foe.has("wall_order") or foe.has("actor_attack")
	var side:=Vector2(cos(rotation.y),-sin(rotation.y)).dot(forward)
	var aim:=Vector2(clampf(side*1.7,-.85,.85),0)
	if foe.has("ranged_order"):
		var to: Vector3=foe.ranged_order.to
		aim.y=clampf((to.y-global_position.y-hit_height)*.32,-.6,.6)
	elif focus:
		aim.y=clampf((1.05-hit_height)*.68,-.58,.44)
	var target:=LOOK.offset(now,_serial,aim,focus)
	if now-_hurt_at<.21: target*=.18
	_gaze=_gaze.lerp(target,1.0-exp(-delta*(24.0 if focus else 18.0)))
	eyes.apply(rig,_gaze)

func pose(foe: Dictionary, forward: Vector2, distance: float, dt: float, now: float) -> void:
	if _dead: return
	if foe.has("actor_attack") and now >= float(foe.actor_attack.end):
		foe.erase("actor_attack")
	if skill and skill.is_casting():
		sync_skill()
		return
	if dt>0.0: _look(foe,forward,now)
	var facing:=rotation
	if forward.length_squared() > .001:
		facing.y = lerp_angle(facing.y, -atan2(forward.x, -forward.y), 1.0 - exp(-14.0 * dt))
	if foe.has("axe_recoil"):
		var bounce: Vector4 = MELEE.recoil_pose(foe.axe_recoil, now)
		position.y += bounce.x
		facing.x = bounce.y
		facing.z = bounce.z
	elif not foe.has("gust"):
		facing.x = 0.0
		facing.z = 0.0
	if rotation!=facing: rotation=facing
	# Only a newer wind-up can supersede an earlier flinch. A fresh
	# interruption during a swing must still display the Hurt clip.
	if now - _hurt_at < .42:
		var latest := float(foe.get("strike",-1.0))
		if foe.has("hero_swing"): latest=maxf(latest,foe.hero_swing.start)
		if latest <= _hurt_at:
			_sample(&"Hurt", now - _hurt_at, now)
			return
	var strike := _attack(foe, now)
	if strike >= 0.0:
		_sample(&"Attack", strike, now)
		return
	# Advance by actual travel even when a distant actor skips animation samples.
	var advance := 0.0
	if _gait.metres>0.0:
		advance=distance*Stride.CYCLE/_gait.metres
	else:
		# Gliding, burrowing and airborne creatures have no supporting feet.
		advance=minf(distance*Stride.CYCLE/((4.8 if skill else 1.85)*body_scale),dt*1.8)
	if dt>0.0: _stride=fposmod(_stride+advance,Stride.CYCLE)
	if now < _next_sample and player.current_animation == &"Move": return
	if now >= _next_lod:
		var camera := get_viewport().get_camera_3d()
		if camera and not skill:
			var range_sq := camera.global_position.distance_squared_to(global_position)
			_period = .1 if range_sq > 2304.0 else .05 if range_sq > 625.0 else 0.0
		_next_lod = now + .25 + _stride * .1
	_next_sample = now + _period
	if dt>0.0:
		_gait.balance.steer(facing.y,distance/dt,now,forward.length_squared()>.001,_period>=.1)
	if player.current_animation!=&"Move" or player.current_animation_position!=_stride or (_acting and _acting.blending()):
		_sample(&"Move", _stride, now)
	elif dt>0.0:
		_gait.rest_pose(rig,now,forward.length_squared()>.001)
