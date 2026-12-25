#pragma once
#include <godot_cpp/variant/utility_functions.hpp>

// Mirror scenes/crowd_motion.gd. Spatial membership is fixed for this tick,
// but a peer can already have committed its movement by the time we plan.
class EmberMotion : public RefCounted {
	GDCLASS(EmberMotion, RefCounted)

	struct Plane {
		Vector2 normal;
		double ceiling;
	};
	std::vector<Plane> planes;
	std::unordered_map<uint64_t, std::vector<Dictionary>> cells;
	double cell_size = 2.4;
	const Variant at_key = "at", hp_key = "hp", gust_key = "gust", lift_key = "lift";
	const Variant radius_key = "crowd_radius", body_key = "body_radius";
	const Variant origin_key = "walk_origin", velocity_key = "walk_velocity";
	const Variant point_key = "point", route_key = "route", bypass_key = "bypass_heading";

	static uint64_t key(int x, int z) {
		return (uint64_t(uint32_t(x)) << 32) | uint32_t(z);
	}
	Vector2i cell(Vector2 p) const {
		return Vector2i((p / float(cell_size)).floor());
	}

	// Project each violated plane against all earlier constraints. Never
	// reverse the desired motion, even when the actor is surrounded.
	Vector2 clip(Vector2 wish, Vector2 axis) const {
		Vector2 step = wish;
		for (size_t i = 0; i < planes.size(); ++i) {
			const auto &[n, limit] = planes[i];
			if (step.dot(n) <= limit + .000001) continue;
			const Vector2 origin = n * float(limit), tangent = n.orthogonal();
			double high = std::sqrt(std::max(0., wish.length_squared() - limit * limit));
			double low = -high;
			for (size_t j = 0; j < i; ++j) {
				const double denom = tangent.dot(planes[j].normal);
				const double room = planes[j].ceiling - origin.dot(planes[j].normal);
				if (denom > .000001) high = std::min(high, room / denom);
				else if (denom < -.000001) low = std::max(low, room / denom);
			}
			const double along = wish.dot(tangent);
			step = origin + tangent * float(along < low ? low : std::min(along, high));
		}
		return step.dot(axis) < .00001 ? Vector2() : step;
	}

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("begin", "enemies"), &EmberMotion::begin);
		ClassDB::bind_method(D_METHOD("plan", "foe", "origin", "wish", "dt"), &EmberMotion::plan);
		ClassDB::bind_method(D_METHOD("straight", "wish"), &EmberMotion::straight);
	}

public:
	void begin(const Array &enemies) {
		cells.clear();
		cell_size = 2.4;
		for (int i = 0; i < enemies.size(); ++i) {
			const Dictionary actor = enemies[i];
			cell_size = std::max(cell_size, 2. * double(actor[radius_key]) + .42);
		}
		for (int i = 0; i < enemies.size(); ++i) {
			Dictionary actor = enemies[i];
			if (double(actor[hp_key]) <= 0 || actor.has(gust_key)) continue;
			const Vector2 at = actor[at_key];
			const Vector2i bin = cell(at);
			cells[key(bin.x, bin.y)].push_back(actor);
			actor[origin_key] = at;
		}
	}

	Vector2 plan(const Dictionary &foe, Vector2 from, Vector2 wish, double dt) {
		const double speed = wish.length();
		if (speed < .00001) return {};
		const Vector2i bin = cell(from);
		const double radius = foe[radius_key], body = foe[body_key], lift = foe[lift_key];
		Vector2 axis = wish / float(speed);
		const PackedVector2Array route = foe[route_key];
		const int point = foe[point_key];
		if (point >= 0 && point < route.size() && !foe.has(bypass_key)) {
			const Vector2 heading = from.direction_to(route[point]);
			if (heading.dot(axis) > .7) axis = heading;
		}
		const Vector2 side(-axis.y, axis.x);
		double steer = 0., pace = 1.;
		planes.clear();
		for (int z = bin.y - 1; z <= bin.y + 1; ++z) {
			for (int x = bin.x - 1; x <= bin.x + 1; ++x) {
				const auto it = cells.find(key(x, z));
				if (it == cells.end()) continue;
				for (const Dictionary &peer : it->second) {
					const Vector2 at = peer[at_key], diff = at - from;
					const double sum = radius + double(peer[radius_key]);
					const double d2 = diff.length_squared();
					if (d2 > (sum + .42) * (sum + .42) || d2 < .00000001 ||
							std::abs(lift - double(peer[lift_key])) >= 1.32 ||
							double(peer[hp_key]) <= 0 || UtilityFunctions::is_same(foe, peer)) continue;
					const double d = std::sqrt(d2);
					const Vector2 n = diff / float(d);
					const double ahead = axis.dot(n);
					const double hard = body + double(peer[body_key]) + .045;
					double gap = std::max(0., d - hard);
					const Vector2 other = peer.get(velocity_key, Vector2());
					const double drift = std::max(0., double(other.dot(n))) * dt;
					if (from.length_squared() > at.length_squared()) {
						const double bound = drift * .95 + std::max(0., gap - (hard < 1.0 ? .20 : .31)) * dt * 9.;
						gap = std::min(gap, bound);
					}
					if (gap < speed) planes.push_back({n, gap});
					if (ahead < -.25) continue;
					if (d < sum) steer -= side.dot(n) * std::clamp((sum - d) * 2.8, 0., .62);
					if (ahead > .35 && d < sum + .34) {
						const double approach = drift + std::max(0., d - sum) * dt * 6.;
						const double closing = std::clamp(ahead - approach / speed, 0., 1.);
						pace = std::min(pace, 1. - .1 * closing * closing);
					}
				}
			}
		}
		const Vector2 step = (axis + side * float(std::clamp(steer, -.56, .56))).normalized() * float(speed) * float(pace);
		return clip(step, axis);
	}

	Vector2 straight(Vector2 wish) const {
		double ratio = 1.;
		for (const Plane &p : planes) {
			const double along = wish.dot(p.normal);
			if (along > p.ceiling) ratio = std::min(ratio, p.ceiling / along);
		}
		return wish * float(ratio);
	}
};
