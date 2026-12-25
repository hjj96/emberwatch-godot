extends RefCounted
## Drive cues from simulation events and planted steps, including headless
## play. The audio mixer owns playback, voice limits and muting.
const HEAVY := ["champion","guardian","brute"]
# Keep attack and footstep timbres separate from voices and body impacts.
const TIMBRES := {
	"08-reaver":"insect","11-stinger":"insect","19-hornet":"insect","22-moth":"insect",
	"B02-matriarch":"insect","B04-crab":"insect","21-wyvern":"insect","B10-dragon":"insect",
	"13-stump":"timber","18-briar":"timber","29-ram":"timber","39-oak":"timber",
	"56-ballista":"timber","B05-elder":"timber","20-gargoyle":"construct","30-kiln":"construct",
	"37-glacier":"construct","38-magma":"construct","41-copper":"construct","55-grinder":"construct",
	"B09-glacier":"construct","25-wraith":"spirit","32-banshee":"spirit","34-skull":"spirit",
	"58-book":"spirit","B03-lich":"spirit","B06-eclipse":"spirit","14-toad":"slime",
	"16-snail":"slime","50-worm":"slime","52-slime":"slime","B07-kraken":"slime"}
const VOICES := {
	"01-drummer":"orc", "02-horn":"orc", "03-sapper":"orc", "04-trapper":"orc",
	"05-cook":"orc", "06-climber":"orc", "07-ironmaw":"metal", "08-reaver":"insect",
	"09-abyss":"slime", "10-troll":"orc", "11-stinger":"insect", "12-hexer":"stone",
	"13-stump":"wood", "14-toad":"beast", "15-cap":"slime", "16-snail":"stone",
	"17-serpent":"snake", "18-briar":"wood", "19-hornet":"insect", "20-gargoyle":"stone",
	"21-wyvern":"dragon", "22-moth":"insect", "23-ray":"wing", "24-bomber":"wing",
	"25-wraith":"ghost", "26-mimic":"wood", "27-reaper":"bone", "28-bell":"metal",
	"29-ram":"wood", "30-kiln":"stone", "31-mummy":"bone", "32-banshee":"ghost",
	"33-draugr":"bone", "34-skull":"bone", "35-casket":"wood", "36-vampire":"ghost",
	"37-glacier":"stone", "38-magma":"stone", "39-oak":"wood", "40-sand":"stone",
	"41-copper":"metal", "42-church":"stone", "43-pyro":"mage", "44-frost":"mage",
	"45-necro":"bone", "46-storm":"mage", "47-plague":"mage", "48-time":"mage",
	"49-hydra":"snake", "50-worm":"slime", "51-cyclops":"orc", "52-slime":"slime",
	"53-imp":"wing", "54-gorgon":"snake", "55-grinder":"metal", "56-ballista":"wood",
	"57-cauldron":"metal", "58-book":"ghost", "59-flail":"metal", "60-throne":"wood",
	"B01-gorr":"orc", "B02-matriarch":"insect", "B03-lich":"bone", "B04-crab":"metal",
	"B05-elder":"wood", "B06-eclipse":"ghost", "B07-kraken":"slime", "B08-minotaur":"beast",
	"B09-glacier":"beast", "B10-dragon":"dragon",
}
const GUARD_CUES := {"treasure_guard_windup":"attack","treasure_guard_hit":"hurt","treasure_guard_fall":"death"}
const MARCH_SAMPLE := .10
const MARCH_LIMIT := 20
var g: Node3D
var _foot := 0
var _next_foot := 0.0
var _peak := 0.0
var _sample_time := 0.0
var _next_step := 0.0
var _positions := {}
var _previous := {}
var _cells: Array[Vector2i]=[]

func setup(live: Node3D) -> void:
	g=live
	_foot=floori(g.stride*2.0)
	# Visit the cells nearest the hero first, even when the budget is full.
	for x in range(-3,4):
		for y in range(-3,4):
			_cells.append(Vector2i(x,y))
	_cells.sort_custom(func(a,b): return a.length_squared()<b.length_squared())

func _near(at: Vector2) -> bool:
	return at.distance_squared_to(g.position_xz)<38.0*38.0 or (g.crew.local_player and at.distance_squared_to(g.crew.at)<38.0*38.0)

static func voice_family(family: String, species: String) -> String:
	if VOICES.has(species): return VOICES[species]
	match family:
		"bone", "mage": return family
		"brute": return "insect"
		"flyer": return "wing"
		"guardian": return "stone"
		_: return "orc" # Ordinary orcs, runners and champions.

func enemy(kind: String, foe: Dictionary) -> void:
	if _near(foe.at):
		var species: String = foe.get("bestiary","")
		var family: String = voice_family(foe.family,species) if kind in ["hurt","death","land"] else TIMBRES.get(species,foe.family)
		g.siege_audio.actor_cue(kind,foe.at,family,foe.family in HEAVY)

func boss_landed(point: Vector3, web: bool) -> void:
	var at:=Vector2(point.x,point.z)
	if _near(at):
		g.siege_audio.actor_cue("land" if web else "slam",at,"champion",true)

func event(ev: Dictionary) -> void:
	match ev.kind:
		"heroHit","crewHit":
			if ev.hp>0: g.siege_audio.actor_cue("hurt",ev.at,"hero",ev.get("heavy",false))
		"heroDown","crewDown":
			g.siege_audio.actor_cue("death",ev.at,"hero")
		"foeDown": enemy("death",ev)
		"enemyRecoilLand","gustLanding": enemy("land",ev)
		"treasure_guard_windup","treasure_guard_hit","treasure_guard_fall":
			if ev.kind=="treasure_guard_hit" and ev.hp<=0: return
			var kind: String = GUARD_CUES[ev.kind]
			var family := "guardian" if ev.runic else "orc"
			if kind!="attack": family=voice_family(family,"")
			g.siege_audio.actor_cue(kind,ev.at,family,ev.runic)
		"batHuntWindup": g.siege_audio.actor_cue("attack",ev.origin,"flyer")
		"spiderWindup": g.siege_audio.actor_cue("attack",ev.origin,"brute",true)
		"guardianRaidWindup": g.siege_audio.actor_cue("attack",ev.origin,"guardian",true)
		"guardianRaidContact":
			if ev.slam: g.siege_audio.actor_cue("slam",ev.at,"guardian",true)
		"orcArrowLaunch": g.siege_audio.actor_cue("bow",ev.origin,ev.family)
		"hexLaunch": g.siege_audio.actor_cue("cast",ev.origin,"mage")
		"bossCast":
			if ev.model=="B02-matriarch": g.siege_audio.actor_cue("cast",ev.origin,"champion",true)
			else: g.siege_audio.actor_cue("attack",ev.origin,TIMBRES.get(ev.model,"champion"),true)
		"orcBoulderLaunch": g.siege_audio.actor_cue("throw",ev.origin,ev.family,true)
		"crewStoneLaunch": g.siege_audio.actor_cue("throw",ev.origin,"hero")
		"orcBoulderImpact","crewStoneImpact": g.siege_audio.actor_cue("land",ev.at,"boulder",true)

func planted(at: Vector2) -> void:
	if g.now<_next_foot: return
	_next_foot=g.now+.135
	g.siege_audio.actor_cue("step",at,"hero")

func tick(dt: float) -> void:
	if dt<=0.0: return
	var foot:=floori(g.stride*2.0)
	if g.hp<=0:
		_peak=0.0
	elif g.floor_id=="" and g.air>.02:
		_peak=maxf(_peak,g.air)
	else:
		if _peak>.28:
			g.siege_audio.actor_cue("land",g.position_xz,"hero",_peak>1.3)
			_next_foot=g.now+.16
		# On level ground, the foot IK reports the actual planted boot.
		# Elevated supports and simulations without a pose use the gait phase.
		elif foot!=_foot and g.stride_speed>.7 and not g.tide_stride.has("walk"):
			planted(g.position_xz)
		_peak=0.0
	_foot=foot
	_sample_time+=dt
	if _sample_time>=MARCH_SAMPLE:
		_march(_sample_time)
		_sample_time=0.0

# Reuse the collision bins. Compare a bounded local sample with its previous
# positions, so no distant crowd scan or steps from stationary attackers.
func _march(dt: float) -> void:
	var spare:=_previous
	_previous=_positions
	_positions=spare
	_positions.clear()
	var contacts=g.contacts
	if contacts.count<2: return
	var center:=Vector2i((g.position_xz/contacts.CELL).floor())
	var nearest: Dictionary={}
	var best:=36.0
	var travel:=0.0
	var budget:=MARCH_LIMIT
	for offset in _cells:
		if budget<=0: break
		var key:=center+offset
		if not contacts.bins.has(key): continue
		for index: int in contacts.bins[key]:
			if budget<=0: break
			budget-=1
			var body=contacts.bodies[index]
			if body.height>.05 or (body.kind!=0 and body.kind!=contacts.GUARD): continue
			var foe: Dictionary=body.actor
			if foe.hp<=0 or (body.kind==0 and (foe.stun>0 or foe.family=="flyer")): continue
			var at: Vector2=foe.at
			var gap:=at.distance_squared_to(g.position_xz)
			if gap>36.0: continue
			_positions[foe.id]=at
			if gap<best and _previous.has(foe.id):
				var moved:=at.distance_to(_previous[foe.id])
				if moved>.30*dt and moved<8.0*dt:
					nearest=foe
					travel=moved
					best=gap
	if not nearest.is_empty() and g.now>=_next_step:
		if nearest.has("runic"):
			g.siege_audio.actor_cue("step",nearest.at,"guardian" if nearest.runic else "orc",nearest.runic)
		else: enemy("step",nearest)
		_next_step=g.now+clampf(.66*dt/travel,.22,.52)
