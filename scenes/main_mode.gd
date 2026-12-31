extends RefCounted
## Keep the existing internal ID so saved settings and combat tools stay compatible.
const ID := "arcade_horde"
const MAP_ID := "frontier"
const MAP_LIMIT := 52 # Distance from the camp to each edge, in metres.
const HERO_RADIUS := MAP_LIMIT * .5
# Ground movement and approach only. Keep combat and ability clocks unchanged.
const MOVE_SPEED_SCALE := .70
# Linear size of the 3D world on screen in both gameplay views.
const WORLD_VIEW_SCALE := .56
# Character rigs and gear are authored together. Leave terrain, lifts, dash
# distance and base weapon damage unchanged. Melee shapes are in hero/techniques.gd.
const ACTOR_SCALE := .64
const HERO_FOOTPRINT := .32 * ACTOR_SCALE
const HERO_BODY := .46 * ACTOR_SCALE
const HERO_TORSO := .96 * ACTOR_SCALE
const TITLE := "Начать оборону!"
