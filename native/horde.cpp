#include <godot_cpp/classes/multi_mesh.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <algorithm>
#include <array>
#include <cmath>
#include <unordered_map>
#include <vector>

using namespace godot;

void prefer_game_cores();

#include "gait.hpp"
#include "contacts.hpp"

// One snapshot for the entire simulation tick. Preserve the order of the nine
// cells and insertion order inside a cell, including ties between neighbours.
class EmberCrowd : public RefCounted {
	GDCLASS(EmberCrowd, RefCounted)
	struct Peer {
		Vector2 at;
		int64_t id;
		double radius;
	};
	std::unordered_map<uint64_t, std::vector<Peer>> cells;
	double cell_size = 1.8;

	static uint64_t key(int x, int z) {
		return (uint64_t(uint32_t(x)) << 32) | uint32_t(z);
	}
	int cell(float x) const { return int(std::floor(x / cell_size)); }

	// Broad phase only. Conservative bounds include depleted resources and
	// destroyed buildings. A possible contact always returns to Siege._enemy.
	struct Bounds { Vector2 lo, hi; };
	std::unordered_map<uint64_t, std::vector<Bounds>> solids;
	std::vector<Vector2> buildings;
	Vector2 hero;
	bool can_advance = false;
	ContactSolver contacts;
	const Variant at_key = "at", goal_key = "goal", stats_key = "stats", stun_key = "stun";
	const Variant radius_key = "radius", speed_key = "speed", route_key = "route";
	const Variant id_key = "march_id", stuck_key = "stuck";
	const Variant raid_key = "raid", point_key = "point", link_key = "raid_link", axis_key = "raid_axis";
	const Variant forest_key = "forest_edge", lane_key = "raid_lane", pack_key = "raid_pack";
	const Variant side_key = "raid_side", pace_key = "raid_pace", velocity_key = "tide_velocity";
	const std::array<Variant, 9> special = { "hero_swing", "wall_order", "hero_follow_until", "wall_recover",
			"gust", "gust_recover", "slow_until", "bypass_until", "axe_recoil" };

// Preserve the script's leader snapshot, lane spacing, speed response
	// and obstacle handling. Do not write to the actor before a full step
	// has passed every check. A rejected proposal is replayed by _enemy.
	Vector2 raid_motion(const Dictionary &foe, const Dictionary &leads, bool on_path, Vector2 at,
			Vector2 forward, double radius, double speed, double dt, double &side) const {
		const Dictionary raw = foe[raid_key];
		const int64_t id = foe[id_key];
		const bool linked = foe[link_key];
		const Forces force = separation(id, at, radius, forward);
		const Vector2 left(-forward.y, forward.x);
		double formation = 0, pace = 1;
		if (linked && at.length_squared() > 117 && !on_path && leads.has(raw[pack_key])) {
			const Array lead = leads[raw[pack_key]];
			const Vector2 offset = at - Vector2(lead[2]);
			const double along = offset.dot(forward);
			if (int64_t(lead[1]) != id && offset.length_squared() < 46 && std::abs(along) < 3.05) {
				double delta = double(raw[lane_key]) - double(lead[3]);
				formation = std::clamp((-delta - offset.dot(left)) * .16, -.26, .26);
				pace += std::clamp(-along * .066, -.12, .13);
			}
		}
		double prior = foe.get(side_key, 0.);
		side = prior + (std::clamp(force.sway * .84 + formation, -.76, .76) - prior) * .22;
		Vector2 step = (forward + left * float(side)).normalized() * float(pace) * float(1 - .33 * force.pressure);
		Vector2 v = step * float(speed) * (on_path ? .83f : 1.f);
		double speed_factor = linked ? double(raw[pace_key]) : 1.;
		if (foe.has(forest_key)) speed_factor *= 1.13;
		Vector2 old = foe.get(velocity_key, Vector2());
		double rate = old.dot(v) >= 0 ? 13.5 : 21.;
		return old.lerp(v * float(speed_factor), 1 - std::exp(-rate * dt));
	}

public:
	PackedVector2Array solve_contacts(const PackedVector2Array &points, const PackedFloat64Array &meta,
			double limit, const Array &walls, const Dictionary &buckets, const Dictionary &resources) {
		return contacts.solve(points, meta, limit, walls, buckets, resources);
	}
	void index_world(const Dictionary &buckets) {
		solids.clear();
		Array keys = buckets.keys();
		for (int i = 0; i < keys.size(); ++i) {
			Vector2i tile = keys[i];
			const Array shapes = buckets[tile];
			auto &dest = solids[key(tile.x, tile.y)];
			for (int j = 0; j < shapes.size(); ++j) {
				const Array shape = shapes[j];
				ERR_FAIL_COND(shape.size() < 5);
				const Vector2 a{float(shape[0]), float(shape[1])}, b{float(shape[2]), float(shape[3])};
				const float pad = float(shape[4]) + .01f;
				dest.push_back({a.min(b) - Vector2(pad, pad), a.max(b) + Vector2(pad, pad)});
			}
		}
	}
	// The first replan can touch every tile in Frontier in one frame.
	// Keep the narrow phase in GDScript so a harvested tree or opened
	// chest is still ignored, even after the snapshot was constructed.
	PackedVector2Array nav_candidates(int half, double spacing, double pad) const {
		PackedVector2Array result;
		ERR_FAIL_COND_V(half < 0 || half > 2048 || spacing <= 0, result);
		for (int z = -half; z <= half; ++z) {
			for (int x = -half; x <= half; ++x) {
				const Vector2 cell(x, z), at = cell * float(spacing);
				const auto it = solids.find(key(int(std::floor(at.x / 5.)), int(std::floor(at.y / 5.))));
				if (it == solids.end()) continue;
				for (const Bounds &b : it->second) {
					if (at.x < b.lo.x - pad || at.x > b.hi.x + pad || at.y < b.lo.y - pad || at.y > b.hi.y + pad) continue;
					result.push_back(cell);
					break;
				}
			}
		}
		return result;
	}
	void obstacles(const Dictionary &records, const Vector2 &host, bool enabled) {
		can_advance = enabled;
		hero = host;
		buildings.clear();
		if (!enabled) return;
		const Array rows = records.values();
		for (int i = 0; i < rows.size(); ++i) {
			const Dictionary row = rows[i];
			buildings.emplace_back(float(row["x"]), float(row["z"]));
		}
	}
	Vector3 advance(const Dictionary &foe, double dt, const Dictionary &leads) const {
		// x/y is the facing direction, z the travel distance. A negative
		// distance delegates the entire step (including collisions) to Siege.
		const Vector3 fallback(0, 0, -1);
		if (!can_advance || double(foe[stun_key]) > 0) return fallback;
		const Vector2 at = foe[at_key];
		if (at.length_squared() < 5 || at.distance_squared_to(hero) < 4) return fallback;
		for (const Variant &k : special) if (foe.has(k)) return fallback;
		const Dictionary stats = foe[stats_key];
		double radius = stats[radius_key], speed = stats[speed_key];
		if (radius > 1 || speed <= 0) return fallback;
		for (const Vector2 &p : buildings) if (at.distance_squared_to(p) < 11) return fallback;
		const bool raid = foe.has(raid_key);
		const PackedVector2Array path = foe[route_key];
		int point = foe[point_key];
		const int initial_point = point;
		Vector2 seek = foe[goal_key];
		if (raid) {
			double along = at.dot(foe[axis_key]);
			if (foe.has(forest_key) && along <= double(foe[forest_key]) + .24) return fallback;
			if (bool(foe[link_key]) && (along < 1.9 || at.distance_squared_to(seek) < 2.25)) return fallback;
			while (point < path.size() && at.distance_to(path[point]) < .56) ++point;
			if (point < path.size()) seek = path[point];
		} else if (!path.is_empty()) return fallback;
		Vector2 forward = at.direction_to(seek);
		if (forward.is_zero_approx()) return fallback;
		double side = 0;
		const Vector2 velocity = raid
			? raid_motion(foe, leads, point < path.size(), at, forward, radius, speed, dt, side)
			: march(foe[id_key], at, radius, forward) * float(speed);
		const Vector2 want = at + velocity * float(dt);
		Vector2 moved = want - at;
		if (moved.length_squared() > .04 || moved.length_squared() < std::pow(speed * dt * .42, 2)) return fallback;
		const auto it = solids.find(key(int(std::floor(want.x / 5.)), int(std::floor(want.y / 5.))));
		if (it != solids.end()) {
			for (const Bounds &b : it->second)
				if (want.x >= b.lo.x - radius && want.x <= b.hi.x + radius &&
						want.y >= b.lo.y - radius && want.y <= b.hi.y + radius) return fallback;
		}
		Dictionary actor = foe;
		if (raid) {
			if (point != initial_point) actor[point_key] = point;
			actor[side_key] = side;
			actor[velocity_key] = velocity.lerp(moved / float(std::max(dt, .001)), .55f);
		}
		actor[at_key] = want;
		actor[stuck_key] = std::max(0., double(foe[stuck_key]) - dt * 1.5);
		if (moved.length_squared() > .00001) forward = moved.normalized();
		return {forward.x, forward.y, moved.length()};
	}

	// Stable priority order lets the script stop at the first unblocked shot.
	// Keep the exact sum order for centroids and the old tie-break by spawn.
	PackedVector2Array ranked_aims(const PackedVector2Array &points, Vector2 from,
			double minimum, double radius_squared, bool area) const {
		struct Target { double score; Vector2 aim; };
		std::vector<Target> targets;
		targets.reserve(points.size());
		const auto *positions = points.ptr();
		const int n = int(points.size());
		for (int i = 0; i < n; ++i) {
			Vector2 aim = positions[i];
			double score = -aim.distance_to(from);
			if (area) {
				int count = 0;
				aim = {};
				for (int j = 0; j < n; ++j) {
					if (positions[j].distance_squared_to(positions[i]) > radius_squared) continue;
					++count;
					aim += positions[j];
				}
				if (count < 2) continue;
				aim /= float(count);
				double distance = aim.distance_to(from);
				if (distance < minimum) continue;
				score = count - distance * .006;
			}
			targets.push_back({score, aim});
		}
		std::stable_sort(targets.begin(), targets.end(), [](const Target &a, const Target &b) {
			return a.score > b.score;
		});
		PackedVector2Array out;
		out.resize(targets.size());
		Vector2 *p = out.ptrw();
		int index = 0;
		for (const Target &t : targets) {
			if (index == 0 || p[index - 1] != t.aim) p[index++] = t.aim;
		}
		out.resize(index);
		return out;
	}

	PackedInt32Array ranked_enemies(const Array &enemies, Vector2 at, double range, bool air) const {
		struct Target { double score; int index; };
		std::vector<Target> targets;
		targets.reserve(enemies.size());
		const Variant hp = "hp", lift = "lift";
		for (int i = 0; i < enemies.size(); ++i) {
			const Dictionary foe = enemies[i];
			const bool flying = double(foe[lift]) > .67;
			if ((flying && !air) || int64_t(foe[hp]) <= 0) continue;
			double distance = at.distance_to(foe[at_key]);
			if (distance < range) targets.push_back({distance - (flying ? 20. : 0.), i});
		}
		std::stable_sort(targets.begin(), targets.end(), [](const Target &a, const Target &b) {
			return a.score < b.score;
		});
		PackedInt32Array out;
		out.resize(targets.size());
		int32_t *p = out.ptrw();
		for (const Target &t : targets) *p++ = t.index;
		return out;
	}

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("ranked_aims", "points", "from", "minimum", "radius_squared", "area"), &EmberCrowd::ranked_aims);
		ClassDB::bind_method(D_METHOD("ranked_enemies", "enemies", "at", "range", "air"), &EmberCrowd::ranked_enemies);
		ClassDB::bind_method(D_METHOD("index_world", "buckets"), &EmberCrowd::index_world);
		ClassDB::bind_method(D_METHOD("solve_contacts", "points", "meta", "limit", "walls", "buckets", "resources"), &EmberCrowd::solve_contacts);
		ClassDB::bind_method(D_METHOD("nav_candidates", "half", "spacing", "padding"), &EmberCrowd::nav_candidates);
		ClassDB::bind_method(D_METHOD("obstacles", "records", "host", "enabled"), &EmberCrowd::obstacles);
		ClassDB::bind_method(D_METHOD("advance", "foe", "dt", "leads"), &EmberCrowd::advance);
		ClassDB::bind_method(D_METHOD("prefer_game_cores"), &EmberCrowd::prefer_cores);
		ClassDB::bind_method(D_METHOD("begin_tick", "size"), &EmberCrowd::begin_tick);
		ClassDB::bind_method(D_METHOD("sample", "id", "at", "radius"), &EmberCrowd::sample);
		ClassDB::bind_method(D_METHOD("steering", "id", "at", "radius", "forward"), &EmberCrowd::steering);
	}
public:
	void prefer_cores() { prefer_game_cores(); }
	void begin_tick(double size) {
		ERR_FAIL_COND(size <= 0);
		cell_size = size;
		for (auto &bucket : cells) bucket.second.clear();
	}
	void sample(int64_t id, Vector2 at, double radius) {
		cells[key(cell(at.x), cell(at.y))].push_back({at, id, radius});
	}
	struct Forces { double sway, pressure; };
	Forces separation(int64_t id, Vector2 at, double radius, Vector2 forward) const {
		const Vector2 left(-forward.y, forward.x);
		double sway = 0, pressure = 0;
		const int cx = cell(at.x), cz = cell(at.y);
		for (int z = cz - 1; z <= cz + 1; ++z) {
			for (int x = cx - 1; x <= cx + 1; ++x) {
				auto it = cells.find(key(x, z));
				if (it == cells.end()) continue;
				for (const Peer &p : it->second) {
					if (p.id == id) continue;
					Vector2 offset = p.at - at;
					double ahead = offset.dot(forward);
					if (ahead < -.26 || ahead > 1.3) continue;
					double side = offset.dot(left);
					double width = radius + p.radius + .23;
					if (std::abs(side) >= width) continue;
					double influence = (1 - std::abs(side) / width) * (1 - std::max(ahead, 0.) / 1.3);
					bool right = std::abs(side) > .055 ? side > 0 : id < p.id;
					sway += right ? -influence : influence;
					if (ahead >= -.05) pressure = std::max(pressure, influence);
				}
			}
		}
		return {sway, pressure};
	}
	PackedFloat64Array steering(int64_t id, Vector2 at, double radius, Vector2 forward) const {
		const Forces f = separation(id, at, radius, forward);
		PackedFloat64Array out;
		out.resize(2);
		out[0] = f.sway;
		out[1] = f.pressure;
		return out;
	}
	Vector2 march(int64_t id, Vector2 at, double radius, Vector2 forward) const {
		const Forces f = separation(id, at, radius, forward);
		const Vector2 left(-forward.y, forward.x);
		return (forward + left * float(std::clamp(f.sway, -.82, .82))).normalized() * float(1 - .36 * f.pressure);
	}
};

// Upload a single contiguous buffer per imported detail, retaining transforms
// for all joints. This runs after animation and death tweens, before draw.
class EmberDraw : public RefCounted {
	GDCLASS(EmberDraw, RefCounted)
	struct Detail {
		Ref<MultiMesh> mesh;
		int pivot;
		Transform3D offset;
		PackedFloat32Array buffer;
	};
	static constexpr int MAX_PIVOTS = 9; // eight legs plus gaze
	using Rig = std::array<Transform3D, MAX_PIVOTS + 1>;
	std::vector<Rig> poses;
	std::vector<Detail> details;

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("add_detail", "mesh", "pivot", "offset"), &EmberDraw::add_detail);
		ClassDB::bind_method(D_METHOD("draw", "actors", "local"), &EmberDraw::draw);
		ClassDB::bind_method(D_METHOD("max_pivots"), &EmberDraw::max_pivots);
	}

public:
	int max_pivots() const { return MAX_PIVOTS; }
	void add_detail(const Ref<MultiMesh> &mesh, int pivot, const Transform3D &offset) {
		ERR_FAIL_COND(mesh.is_null() || pivot < 0 || pivot > MAX_PIVOTS);
		details.push_back({mesh, pivot, offset, {}});
	}
	void draw(const Array &actors, const Transform3D &local) {
		poses.clear();
		for (int i = 0; i < actors.size(); ++i) {
			const Array points = actors[i];
			ERR_FAIL_COND(points.is_empty() || points.size() > MAX_PIVOTS+1);
			Rig pose;
			bool visible = true;
			for (int j = 0; j < points.size(); ++j) {
				Node3D *point = Object::cast_to<Node3D>(points[j]);
				if (!point || (j == 0 && !point->is_visible_in_tree())) {
					visible = false;
					break;
				}
				pose[j] = local * point->get_global_transform();
			}
			if (visible) poses.push_back(pose);
		}
		const int count = int(poses.size());
		for (Detail &detail : details) {
			auto &mesh = detail.mesh;
			if (mesh->get_visible_instance_count() != count) mesh->set_visible_instance_count(count);
			if (!count) continue;
			int size = mesh->get_instance_count() * 12;
			ERR_FAIL_COND(size < count * 12 || mesh->is_using_colors() || mesh->is_using_custom_data());
			if (detail.buffer.size() != size) detail.buffer.resize(size);
			float *dst = detail.buffer.ptrw();
			for (const Rig &pose : poses) {
				const Transform3D t = pose[detail.pivot] * detail.offset;
				for (int row = 0; row < 3; ++row) {
					*dst++ = t.basis[row].x;
					*dst++ = t.basis[row].y;
					*dst++ = t.basis[row].z;
					*dst++ = t.origin[row];
				}
			}
			mesh->set_buffer(detail.buffer);
		}
	}
};

static void initialize(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE) return;
	GDREGISTER_CLASS(EmberCrowd);
	GDREGISTER_CLASS(EmberDraw);
	GDREGISTER_CLASS(EmberGait);
}
static void terminate(ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT ember_horde_init(
		GDExtensionInterfaceGetProcAddress proc, GDExtensionClassLibraryPtr library,
		GDExtensionInitialization *init) {
	GDExtensionBinding::InitObject object(proc, library, init);
	object.register_initializer(initialize);
	object.register_terminator(terminate);
	object.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return object.init();
}
