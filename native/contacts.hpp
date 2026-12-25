#pragma once

// Mirror scenes/body_contacts.gd for ordinary, equally weighted actors. Work on
// one snapshot, preserve cell/pair order, return positions only. GDScript owns
// scene nodes and updates transforms AFTER all iterations, as in the fallback.
class ContactSolver {
	struct Shape {
		Vector2 a,b;
		double width,height;
		Shape(const Array &row) : a(float(row[0]),float(row[1])), b(float(row[2]),float(row[3])),
			width(row[4]), height(row[5]) {}
		double gap(Vector2 p) const {
			if (a==b) return p.distance_to(a);
			const Vector2 d=b-a;
			const float t=std::clamp((p-a).dot(d)/d.length_squared(),0.f,1.f);
			return p.distance_to(a+d*t);
		}
		bool blocks(Vector2 from, Vector2 to, double lift, double pad) const {
			if (lift>=height) return false;
			const double dist=gap(to);
			return dist<width+pad && dist<=gap(from)+.0001;
		}
	};
	std::vector<Shape> structures;
	std::unordered_map<uint64_t, std::vector<Shape>> tiles;
	std::unordered_map<uint64_t, std::vector<int>> bins;
	std::vector<std::pair<int,int>> pairs;
	static uint64_t key(int x,int y) { return uint64_t(uint32_t(x))<<32 | uint32_t(y); }

	// Read only touched tiles each solve, so opened chests, chopped trees,
	// destroyed rocks and new forest props never leave stale colliders.
	const std::vector<Shape> &tile(Vector2 p, const Dictionary &buckets, const Dictionary &resources) {
		Vector2i cell(int(std::floor(p.x/5.)),int(std::floor(p.y/5.)));
		auto [it,inserted]=tiles.try_emplace(key(cell.x,cell.y));
		if (inserted && buckets.has(cell)) {
			const Array rows=buckets[cell];
			for (int i=0;i<rows.size();i++) {
				const Array row=rows[i];
				if (row.size()<7) continue;
				if (row[6].get_type()!=Variant::NIL && resources.has(row[6])) {
					const Dictionary resource=resources[row[6]];
					if (int(resource["hp"])<=0) continue;
				}
				it->second.emplace_back(row);
			}
		}
		return it->second;
	}

	void candidates(const Vector2 *p,const double *data,int count) {
		bins.clear();
		pairs.clear();
		for (int i=0;i<count;i++) {
			const Vector2 cell=(p[i]/1.8f).floor();
			for (int x=int(cell.x)-1;x<=int(cell.x)+1;x++) {
				for (int y=int(cell.y)-1;y<=int(cell.y)+1;y++) {
					const auto it=bins.find(key(x,y));
					if (it==bins.end()) continue;
					for (int j:it->second) {
						const double reach=data[3*i]+data[3*j]+.18;
						if (std::abs(data[3*i+1]-data[3*j+1])<1.32 && p[i].distance_squared_to(p[j])<reach*reach)
							pairs.emplace_back(j,i);
					}
				}
			}
			bins[key(int(cell.x),int(cell.y))].push_back(i);
		}
	}
public:
	PackedVector2Array solve(PackedVector2Array points,const PackedFloat64Array &meta,double limit,
			const Array &walls,const Dictionary &buckets,const Dictionary &resources) {
		const int count=int(points.size());
		ERR_FAIL_COND_V(meta.size()!=3LL*count,points);
		structures.clear();
		for (int i=0;i<walls.size();i++) {
			const Array row=walls[i];
			ERR_FAIL_COND_V(row.size()<6,points);
			structures.emplace_back(row);
		}
		tiles.clear();
		auto *p=points.ptrw();
		const double *data=meta.ptr();
		auto shift=[&](int i,Vector2 d) {
			const Vector2 to=p[i]+d;
			if (std::max(std::abs(to.x),std::abs(to.y))>limit && to.length_squared()>p[i].length_squared()) return false;
			const double lift=data[3*i+1],pad=data[3*i+2];
			for (const Shape &s:structures)
				if (to.distance_squared_to((s.a+s.b)*.5f)<=9 && s.blocks(p[i],to,lift,pad)) return false;
			for (const Shape &s:tile(to,buckets,resources))
				if (s.blocks(p[i],to,lift,pad)) return false;
			p[i]=to;
			return true;
		};
		candidates(p,data,count);
		for (int n=0;n<4;n++) {
			double worst=0;
			for (const auto &[a,b]:pairs) {
				const Vector2 axis=p[b]-p[a];
				const double width=data[3*a]+data[3*b];
				if (axis.length_squared()>=width*width) continue;
				const double dist=axis.length(), depth=width-dist;
				if (depth<.001) continue;
				worst=std::max(worst,depth);
				const float angle=float(b*2.39996);
				const Vector2 normal=dist>.0001 ? axis/float(dist) : Vector2(std::cos(angle),std::sin(angle));
				const Vector2 corr=normal*float(std::min(depth*.5,.135));
				const bool moved=shift(a,-corr);
				if (!shift(b,moved?corr:corr*2.f) && moved) shift(a,-corr);
			}
			if (worst<.006) break;
			if (n==1 && worst>.15) candidates(p,data,count);
		}
		return points;
	}
};
