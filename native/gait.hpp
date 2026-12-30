// The standard walking orc has two world-space foot anchors. Keep the
// integrator state in doubles, with Godot Vector2/3 for the rig and positions.
// Special rigs, the hero and Orc Tide use their existing script controllers.
class EmberGait : public RefCounted {
	GDCLASS(EmberGait, RefCounted)
	enum Joint { LEFT, RIGHT, HAND_L, HAND_R, BODY, HEAD, JOINTS };
	struct Rest {
		ObjectID id;
		Vector3 pos, rot;
	};
	std::array<Rest, 8> rest;
	std::array<Node3D *, 8> joints;
	int joint_count = JOINTS;
	bool spider = false, skeleton = false;
	PackedFloat64Array terrain;
	int limit = 0;
	int64_t number = 0;
	bool runner = true, chief = false;
	Dictionary walk, performance;
	const Variant key_walk = "walk";
	const Variant key_recoil = "axe_recoil";
	const Variant key_swing = "swing";
	const Variant key_u = "u";
	const Variant key_arm = "arm";
	const Variant key_actor_attack = "actor_attack";
	const Variant key_impact_cue = "impact_cue";
	const Variant key_node = "node";
	const Variant key_at = "at";
	const Variant key_stun = "stun";
	const Variant key_lift = "lift";
	const Variant key_gust = "gust";
	const Variant key_stride = "stride";
	Array stamps, soles;
	struct Gait {
		Vector2 root, velocity;
		double support = 0, yaw_amount = 0;
		double clock = -1, yaw[2] = {}, toe_yaw = 0;
		Vector3 stamp[2], from, target, toe;
		double sole[2] = {}, u = 0, span = .8, height = .16, roll = 0;
		int swing = -1, next = 0;
		bool starting = true, settling = false;
	} step;
	Vector4 tune, kinetic, habit;
	double offset = 0, full_speed = 3;
	double lag = 0, brake = 0, rush = 0, heel = 0, tool = 0;
	double balance = 0, curl = 0, scan = 0, yell = 0;
	struct Ground {
		double load = 0, speed = 0, arm = 0, support = 0, roll = 0, turn = 0;
		Vector3 contact;
		bool fresh = false;
	};
	double turn = 0, load = 0, accel = 0, arm = 0, old_yaw = 0, start = -1;

	static double blend(double a, double b, double t) { return a + (b - a) * t; }
	static double gain(double k, double dt) { return 1.0 - std::exp(-k * dt); }
	static double angle(double a, double b) {
		const double d = std::fmod(b - a, Math_TAU);
		return std::fmod(2 * d, Math_TAU) - d;
	}
	static Vector3 flat(Vector2 v) { return {v.x, 0, v.y}; }
	static Vector2 xz(Vector3 v) { return {v.x, v.z}; }

	// The same bilinear sample as Live.ground, with a shared read-only heightmap.
	double ground(Vector2 p) const {
		int w = 2 * limit + 1;
		double x = std::clamp(double(p.x) + limit, 0., double(w - 1));
		double z = std::clamp(double(p.y) + limit, 0., double(w - 1));
		int x0 = int(x), z0 = int(z);
		int x1 = std::min(w - 1, x0 + 1), z1 = std::min(w - 1, z0 + 1);
		const double *h = terrain.ptr();
		return blend(blend(h[z0*w+x0], h[z0*w+x1], x-x0),
				blend(h[z1*w+x0], h[z1*w+x1], x-x0), z-z0);
	}
	Vector3 floor_at(Vector3 p, int i) const {
		p.y = ground(xz(p)) + step.sole[i];
		return p;
	}
	Vector3 neutral(int i) const {
		return joints[i]->get_parent_node_3d()->to_global(rest[i].pos);
	}
	void plant(Vector2 at, Vector3 rot, double clock) {
		step = Gait{};
		step.root = at;
		step.clock = clock;
		step.next = number % 2;
		for (int i = 0; i < 2; ++i) {
			step.sole[i] = double(rest[i].pos.y) * joints[i]->get_parent_node_3d()->get_global_basis().get_scale().y;
			step.stamp[i] = floor_at(neutral(i), i);
			step.yaw[i] = rot.y;
			stamps[i] = step.stamp[i];
			soles[i] = step.sole[i];
		}
	}

	// Same planted-foot choice and swing limits as orc_tide_locomotion.gd.
	int trailing(Vector2 dir, double span, double yaw) const {
		int chosen = step.next;
		double score = 0;
		for (int i = 0; i < 2; ++i) {
			Vector2 offset = xz(neutral(i) - step.stamp[i]);
			double strain = std::max(double(offset.dot(dir)), offset.length() * .72);
			strain = std::max(strain, span * .30 * std::abs(angle(yaw, step.yaw[i])));
			if (i == step.next) strain += span * .12;
			if (strain > score) {
				score = strain;
				chosen = i;
			}
		}
		return chosen;
	}

	Ground feet(Vector2 at, Vector3 rot, double dt, double clock, bool hit) {
		Ground g;
		const Vector2 heading(-std::sin(double(rot.y)), -std::cos(double(rot.y)));
		if (step.clock < 0 || step.root.distance_squared_to(at) > 2.25 || clock - step.clock > .09)
			plant(at, rot, clock);
		const Vector2 moved = at - step.root;
		const Vector2 velocity = moved / float(std::max(dt, .001));
		step.velocity = step.velocity.lerp(velocity, gain(hit ? 24 : 15, dt));
		step.root = at;
		step.clock = clock;
		const double speed = velocity.length();
		const double weight = std::clamp(step.velocity.length() / 3.15, 0., 1.);
		const double reach_scale = blend(.67, .92, Math::smoothstep(.15, 2.25, double(step.velocity.length())));
		const double span = hit ? .48 : blend(.69, .86, weight) * blend(1.055, .94, .52) * (chief ? 1.22 : .91) * reach_scale;
		if (step.swing >= 0) {
			int i = step.swing;
			const bool settle = speed < .25 || hit || step.settling;
			const Vector3 base = neutral(i);
			const Vector3 hip = neutral(1-i), held = step.stamp[1-i];
			const Vector2 across = xz(base - hip);
			const double width2 = std::max(.001, double(across.length_squared()));
			const double twist = std::abs(angle(step.yaw[1-i], rot.y));
			double advance = dt / .16;
			if (!settle) {
				Vector3 target = base + flat(velocity.normalized()) * float(step.span) * float(1.47 - step.u);
				step.target = step.target.lerp(target, gain(15, dt));
				double reach = xz(hip - held).length();
				double strain = std::max(reach / span, twist * .55);
				double hurry = Math::smoothstep(.08, .51, strain - .42 * step.u);
				double rate = std::max(speed / step.span, 2.85) * (1. + 1.45 * hurry);
				advance = dt * std::min(rate, std::max(6.4, 2.1 * speed));
			} else if (!step.settling) {
				step.from = step.toe;
				step.target = base + flat(step.velocity.limit_length(1.8)) * .12f;
				step.u = 0;
				step.height = .025;
				step.settling = true;
			}
			if (settle) step.target = step.target.lerp(base, gain(12, dt));
			const double stretch = std::abs(xz(held - hip).dot(across)) / width2;
			const double urgency = Math::smoothstep(.13, .41, std::max(stretch, twist * .38));
			advance = std::max(advance, dt * 8.3 * urgency);
			double t = std::min(1., step.u + advance);
			step.u = t;
			// Carry the current toe heading across a change of target.
			const double correction = angle(step.toe_yaw, rot.y);
			const double steer = std::min(1., dt * 12. / std::max(.05, 1. - t));
			step.toe_yaw += std::clamp(correction * steer, -12. * dt, 12. * dt);
			double limit = span * (.39 + .74 * (1. - t));
			Vector2 offset = xz(step.target - base);
			if (offset.length_squared() > limit * limit)
				step.target = base + flat(offset.limit_length(limit));
			step.target = floor_at(step.target, i);
			const double ease = t*t*(3 - 2*t) + 1.55*t*t*(1-t)*(1-t)*(1-2*t);
			Vector3 p = step.from.lerp(step.target, ease);
			p.y += std::sin(t * Math_PI) * step.height;
			// Adjust only the airborne boot, preserving the support contact.
			const double width = xz(p - held).dot(across) / width2;
			if (width < .68) {
				p += flat(across) * float(.68 - width);
				if (t >= 1) step.target = floor_at(p, i);
			}
			if (t >= 1) {
				g.fresh = !step.settling || hit;
				g.contact = step.target;
				step.stamp[i] = step.target;
				stamps[i] = step.target;
				step.yaw[i] = angle(0., step.toe_yaw);
				step.next = 1 - i;
				step.swing = -1;
			} else {
				step.toe = p;
				joints[i]->set_global_position(p);
				double boot_turn = angle(rot.y, step.toe_yaw);
				joints[i]->set_rotation(rest[i].rot + Vector3(-rot.x - (settle ? 0 : .14 * std::sin(t * Math_TAU)), boot_turn, -rot.z));
			}
		}
		if (step.swing < 0) {
			Vector2 dir = speed > .25 ? velocity.normalized() : heading;
			int i = trailing(dir, span, rot.y);
			Vector3 base = neutral(i);
			Vector2 error = xz(base - step.stamp[i]);
			bool go = speed > .25 && (error.dot(dir) > span * .31 || step.starting);
			if (go || error.length() > span * .48 || std::abs(angle(rot.y, step.yaw[i])) > .48) {
				step.target = floor_at(base + flat(dir) * float(span) * (speed > .25 ? 1.1f : 0.f), i);
				step.next = step.swing = i;
				step.toe = step.from = step.stamp[i];
				step.toe_yaw = step.yaw[i];
				step.u = 0;
				step.span = span;
				step.height = hit ? .09 : (speed > .25 ? blend(.075, .17, weight) : .067) * (chief ? .73 : runner ? 1.13 : .93);
				step.settling = speed < .25;
				step.starting = false;
			}
		}
		for (int i = 0; i < 2; ++i) {
			if (step.swing == i && step.u > 0) continue;
			joints[i]->set_global_position(step.stamp[i]);
			joints[i]->set_rotation(rest[i].rot + Vector3(-rot.x, angle(rot.y, step.yaw[i]), -rot.z));
		}
		double phase = step.swing >= 0 ? step.u : 0;
		double side = step.next == 0 ? 1 : -1;
		step.support = blend(step.support, side * std::cos(phase * Math_PI) * weight, gain(16, dt));
		step.yaw_amount = blend(step.yaw_amount, std::clamp(velocity.dot(Vector2(-heading.y, heading.x)) * .11, -.22, .22), gain(11, dt));
		step.roll = blend(step.roll, side * std::sin(phase * Math_PI * .72) * weight, gain(14, dt));
		Vector2 axis = step.velocity.length_squared() > .12 ? step.velocity.normalized() : heading;
		Vector2 gap = xz(joints[LEFT]->get_global_position() - joints[RIGHT]->get_global_position());
		double swing = std::clamp(gap.dot(axis) / std::max(.34, span), -1., 1.) * weight;
		walk[key_swing] = step.swing;
		walk[key_u] = step.u;
		g.arm = swing;
		g.load = weight;
		g.speed = speed;
		g.support = step.support;
		g.roll = step.roll;
		g.turn = step.yaw_amount;
		return g;
	}

	// Spider legs and skeleton hands use fixed phases instead of foot IK.
	void rigid_limbs(const Dictionary &foe, double distance, double dt, double clock, double wind, const Vector4 &bounce, bool recoil, bool overlay) {
		const double run = std::min(1., distance / std::max(.001, dt) / 2.5);
		const double stride = foe[key_stride];
		if (overlay) wind = 0;
		const double swing = overlay ? 0 : std::sin(Math_PI * std::clamp((clock - double(foe["strike"])) / .31, 0., 1.));
		int end = spider || skeleton ? joint_count : 2;
		for (int i = 0; i < end; ++i) {
			Vector3 pos = rest[i].pos, rot = rest[i].rot;
			double pulse = stride + ((spider || i % 2) ? Math_PI : 0.);
			if (spider) {
				double beat = pulse + (i % 4) * Math_PI + .54 * (i / 4);
				double side = pos.x < 0 ? -1 : 1;
				rot.y += std::cos(beat) * .15 * run * side;
				rot.z -= std::max(0., std::sin(beat)) * .19 * run * side;
			} else if (i <= RIGHT) {
				if (recoil) {
					pos.z += bounce.w * (i == RIGHT ? 1. : -1.);
					rot.x -= bounce.y * (i == RIGHT ? .65 : .42);
				} else {
					pos.y += std::max(0., std::sin(pulse)) * .21 * run;
					pos.z += std::cos(pulse) * .27 * run;
				}
			} else {
				pos.z -= std::cos(pulse) * .20 * run;
				if (i == HAND_R) {
					pos.z += swing * .52 - wind * .43;
					pos.y += wind * .23;
					rot.x += swing * 1.05 - wind * .78;
				}
			}
			joints[i]->set_position(joints[i]->get_position().lerp(pos, gain(26, dt)));
			joints[i]->set_rotation(rot);
		}
	}

	// Same motion channels as OrcPerformance.state / pose for melee actors.
	// The rig constants come from the script at spawn. Keep the order and
	// precision of the blends, including the independent hand carrying gear.
	double upper_body(Dictionary &foe, double dt, double clock, double yaw, const Ground &g, bool overlay) {
		if (start < 0) {
			start = clock;
			old_yaw = yaw;
		}
		double stop = Math::smoothstep(.15, full_speed * .68, lag - g.speed) * Math::smoothstep(.28, full_speed * .72, lag);
		lag = blend(lag, g.speed, gain(11, dt));
		brake = std::max(stop, brake * std::exp(-dt * 12.3));
		rush = blend(rush, Math::smoothstep(.45, 1.02, g.speed / full_speed), gain(9.5, dt));
		double stomp = g.fresh ? Math::smoothstep(.72, full_speed * .94, g.speed) : 0.;
		heel = std::max(stomp, heel * std::exp(-dt * (chief ? 15. : 21.)));
		double rate = angle(old_yaw, yaw) / std::max(.001, dt);
		old_yaw = yaw;
		turn = blend(turn, std::clamp(rate * .05, -.22, .22) * Math::smoothstep(.48, 1.85, g.speed), gain(12, dt));
		double d = std::clamp((g.load - load) / std::max(.001, dt) * .055, -.20, .20);
		load = blend(load, g.load, gain(chief ? 9 : 13, dt));
		accel = blend(accel, d, gain(chief ? 9 : 15, dt));
		arm = blend(arm, g.arm, gain(21, dt));
		tool = blend(tool, g.arm, gain(kinetic.w, dt));
		balance = blend(balance, g.support - g.roll * .38, gain(12, dt));
		curl = blend(curl, g.turn, gain(12, dt));
		performance[key_arm] = arm;
		double wind = 0, cut = 0, impact = 0, side = 0, recover = 0;
		int style = 0;
		const bool attacking = foe.has(key_actor_attack);
		if (attacking) {
			Dictionary attack = foe[key_actor_attack];
			double contact = attack["contact"], end = attack["end"];
			double stroke = Math::smoothstep(contact - .088, contact + .044, clock);
			wind = float(Math::smoothstep(double(attack["start"]), contact - .023, clock) * (1 - stroke));
			cut = float(stroke * (1 - Math::smoothstep(contact + .055, end, clock)));
			style = int(attack["style"]);
			if (clock > end) foe.erase(key_actor_attack);
		}
		if (foe.has(key_impact_cue)) {
			Vector3 cue = foe[key_impact_cue];
			double age = clock - cue.x;
			impact = (1 - Math::smoothstep(.05, .34, age)) * cue.y;
			recover = Math::smoothstep(.16, .31, age) * (1 - Math::smoothstep(.32, .54, age)) * cue.y;
			side = cue.z;
		}
		const double lanes = std::max(0., (1 - std::max(wind, cut) * .94) * (1 - impact * .82));
		const double t = clock - start;
		const double breath = std::sin(t * (chief ? 3.4 : 4.1) + number * .87) * (1 - g.load) * .012;
		const double phase = std::fmod(t + offset * habit.w, habit.w);
		const double look = Math::smoothstep(.08, .30, phase) * (1 - Math::smoothstep(.37, .69, phase));
		const double free = lanes * Math::smoothstep(.27, 1.1, g.speed) * (1 - brake * .82);
		scan = blend(scan, (number % 7 % 2 == 0 ? -1. : 1.) * look * free, gain(9, dt));
		yell = blend(yell, number % 5 == 2 && t > .40 && !attacking ? look * free : 0., gain(13, dt));
		const double stride = arm * lanes, drive = rush * lanes, rally = yell * lanes;
		stop = brake * lanes;
		if (overlay) wind = cut = 0;
		const double alpha = gain(chief ? 23 : 30, dt);
		bool chop = style == 1, sweep = style == 2;
		for (int i = HAND_L; i <= HEAD; ++i) {
			Vector3 pos = rest[i].pos, rot = rest[i].rot;
			if (i == HAND_L || i == HAND_R) {
				bool armed = i == HAND_R;
				double hand = armed ? 1 : -1;
				double reach = armed ? habit.y : habit.x;
				double carry = armed ? tool * lanes : stride;
				pos.z -= carry * hand * tune.z * reach * (1.17 + .54 * drive);
				pos.y += impact * .094 + std::abs(carry) * tune.y * .63 + stop * (armed ? .13 : .19) - recover * .049;
				rot.x += carry * hand * tune.x * reach * (2.44 + .92 * drive) + stop * (armed ? .21 : -.28);
				rot.z += hand * (.023 + load * .066 + stop * .15) + impact * hand * .25 - recover * hand * .11;
				if (armed) {
					double tucked = (chief ? .36 : runner ? .09 : .15) * drive;
					pos.y += tucked * .55;
					rot.x -= tucked;
					pos.y += (chop ? .38 : .15) * wind + .10 * cut;
					pos.z += -.30 * wind + (sweep ? .41 : .53) * cut;
					rot.x += (chop ? -1.16 : -.68) * wind + (chief ? 1.23 : .92) * cut;
					rot.y += sweep ? -.31 * wind + .89 * cut : -.23 * wind + .24 * cut;
					rot.z += .34 * wind - .48 * cut;
				} else {
					pos.y += rally * .21;
					pos.z += rally * .13;
					rot.x -= rally * .63;
					pos.z += .18 * wind - .20 * cut;
					rot.x -= .22 * wind - .29 * cut;
				}
			} else if (i == BODY) {
				pos.y += breath - heel * lanes * kinetic.y - stop * .095 - .11 * wind + .043 * cut - .115 * impact - .055 * recover;
				pos.x += balance * .098 * habit.z + std::clamp(-curl * .33, -.065, .065) + side * impact * .081;
				pos.z += stride * .037 + cut * .13 - wind * .057 + drive * .052 - stop * .096;
				rot.x += .057 * load + drive * kinetic.x + accel * .72 - stop * .23 - .24 * impact + .17 * recover - .065 * wind + .19 * cut - rally * .077;
				rot.z += -turn * .91 * habit.z + balance * kinetic.z + curl * .32 + side * (impact * .35 + recover * .10);
				rot.y += stride * .22 - turn * .51 + scan * lanes * .08 + wind * (sweep ? -.47 : -.32) + cut * (sweep ? .46 : .29);
			} else {
				rot.y += turn * .60 - stride * .12 + scan * lanes * .38 + wind * .20 - cut * .19;
				rot.z += turn * .51 * habit.z - balance * .053 - side * impact * .17;
				rot.x -= load * .045 + accel * .25 + drive * .094 + impact * .16 + rally * .16 + recover * .05;
			}
			joints[i]->set_position(joints[i]->get_position().lerp(pos, alpha));
			joints[i]->set_rotation(joints[i]->get_rotation().lerp(rot, alpha));
		}
		return impact;
	}

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("setup", "actor", "terrain", "limit", "tune", "weight", "habit"), &EmberGait::setup);
		ClassDB::bind_method(D_METHOD("pose", "actor", "forward", "dist", "dt", "clock", "bounce", "overlay"), &EmberGait::pose);
	}
public:
	bool setup(Dictionary foe, const PackedFloat64Array &terrain_in, int half, Vector4 profile, Vector4 weights, Vector4 habits) {
		if (half < 0 || half > 32767 || int64_t(2*half+1)*(2*half+1) != terrain_in.size()) return false;
		Dictionary parts = foe["parts"];
		const char *keys[] = {"FootL", "FootR", "HandL", "HandR", "BodyPivot", "HeadPivot"};
		const char *legs[] = {"Leg0", "Leg1", "Leg2", "Leg3", "Leg4", "Leg5", "Leg6", "Leg7"};
		spider = String(foe["family"]) == "brute";
		skeleton = String(foe["family"]) == "bone";
		joint_count = spider ? 8 : skeleton ? 4 : int(JOINTS);
		if (parts.size() != joint_count) return false;
		for (int i = 0; i < joint_count; ++i) {
			const char *key = spider ? legs[i] : keys[i];
			if (!parts.has(key)) return false;
			Array row = parts[key];
			if (row.size() < 3) return false;
			Node3D *joint = Object::cast_to<Node3D>(row[0]);
			if (!joint) return false;
			rest[i] = { ObjectID(joint->get_instance_id()), row[1], row[2] };
		}
		number = int64_t(foe["march_id"]);
		runner = String(foe["family"]) == "runner";
		chief = String(foe["family"]) == "champion";
		terrain = terrain_in;
		limit = half;
		if (spider || skeleton) return true;
		tune = profile;
		kinetic = weights;
		habit = habits;
		offset = double(number * 23 % 43) / 43.;
		const Dictionary stats = foe["stats"];
		full_speed = std::max(1.25, double(stats.get("speed", 3.)));
		stamps.resize(2);
		soles.resize(2);
		walk["stamp"] = stamps;
		walk["sole"] = soles;
		foe["walk"] = walk;
		foe["performance"] = performance;
		return true;
	}

	// xyz is a boot strike eligible for dust (INF if none). w is the
	// current hit reaction used by the shared woodland animation.
	Vector4 pose(Dictionary foe, Vector2 forward, double distance, double dt, double clock, Vector4 bounce, bool overlay) {
		Vector4 out(INFINITY, INFINITY, INFINITY, 0);
		Node3D *root = Object::cast_to<Node3D>(foe[key_node]);
		ERR_FAIL_COND_V(!root || terrain.is_empty(), out);
		for (int i = 0; i < joint_count; ++i) {
			joints[i] = Object::cast_to<Node3D>(ObjectDB::get_instance(rest[i].id));
			ERR_FAIL_NULL_V(joints[i], out);
		}
		Vector2 at = foe[key_at];
		bool hit = double(foe[key_stun]) > 0;
		const double lift = foe[key_lift];
		const bool recoil = foe.has(key_recoil);
		root->set_position({at.x, float(ground(at) + (lift + bounce.x)), at.y});
		Vector3 rot = root->get_rotation();
		if (!foe.has(key_gust)) rot.z = bounce.z;
		if (forward.length_squared() > .001) {
			double yaw = -std::atan2(double(forward.x), -double(forward.y));
			double steer = spider || skeleton ? 14. : (chief ? 10.5 : 15.4) * (hit ? .42 : 1.);
			rot.y = Math::lerp_angle(double(rot.y), yaw, gain(steer, dt));
		}
		// Match EnemyMelee.brace_weight before planting the feet. A strike
		// can outlive its target order or be aimed at a wall. Use the same
		// root lean as EnemyMelee.LEAN for the whole attack and recovery.
		double wind = 0;
		if (!recoil && foe.has(key_actor_attack)) {
			const Dictionary order = foe[key_actor_attack];
			const double begin = order["start"], contact = order["contact"], end = order["end"];
			wind = Math::smoothstep(begin, blend(begin, contact, .83), clock)
					* (1. - Math::smoothstep(contact, end, clock));
			rot.x = -.112 * wind;
		} else {
			rot.x = recoil ? bounce.y : blend(rot.x, 0., gain(10, dt));
		}
		root->set_rotation(rot);
		foe[key_stride] = double(foe[key_stride]) + distance * 5.25;
		Ground g;
		if (spider || skeleton || recoil || lift >= .1) {
			rigid_limbs(foe, distance, dt, clock, wind, bounce, recoil, overlay);
			if (spider || skeleton) return out;
		} else {
			if (!foe.has(key_walk)) {
				step.clock = -1;
				foe[key_walk] = walk;
			}
			g = feet(at, rot, dt, clock, hit);
			if (g.fresh && g.speed > .95) {
				out.x = g.contact.x;
				out.y = g.contact.y;
				out.z = g.contact.z;
			}
		}
		out.w = upper_body(foe, dt, clock, rot.y, g, overlay);
		return out;
	}
};
