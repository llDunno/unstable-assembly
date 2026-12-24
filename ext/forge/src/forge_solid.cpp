#include "forge_solid.h"
#include "forge_vhacd.h"
#include <godot_cpp/variant/utility_functions.hpp>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <thread>
#include <unordered_map>

using namespace godot;
using manifold::Manifold;
using manifold::vec3;

namespace {
constexpr size_t MAX_TRIS = 400000;
constexpr size_t MAX_INPUT_POINTS = 20000;

// ---- time budgets: a watchdog thread cancels the Manifold execution context of calls that run too long ----
struct Budget {
	manifold::ExecutionContext ctx;
	std::chrono::steady_clock::time_point deadline;
	std::atomic<bool> expired{false};
};
std::mutex g_budget_mx;
std::vector<std::shared_ptr<Budget>> g_budgets;
std::atomic<bool> g_watchdog{false};
thread_local std::shared_ptr<Budget> t_budget;

void watchdog_loop() {
	for (;;) {
		std::this_thread::sleep_for(std::chrono::milliseconds(4));
		std::lock_guard<std::mutex> l(g_budget_mx);
		auto now = std::chrono::steady_clock::now();
		for (auto &b : g_budgets) if (!b->expired && now > b->deadline) { b->expired = true; b->ctx.Cancel(); }
	}
}

Manifold settle(Manifold r, String &err) {
	manifold::Manifold::Error st;
	if (t_budget) {
		if (t_budget->expired) { err = "time budget exceeded"; return Manifold(); }
		st = r.WithContext(t_budget->ctx).Status();
	} else st = r.Status();
	if (st == Manifold::Error::Cancelled) { err = "time budget exceeded"; return Manifold(); }
	if (st != Manifold::Error::NoError) { err = String("kernel error ") + String::num_int64((int64_t)st); return Manifold(); }
	if (r.NumTri() > MAX_TRIS) { err = "result too large"; return Manifold(); }
	return r;
}

bool finite3(const Vector3 &v) { return std::isfinite(v.x) && std::isfinite(v.y) && std::isfinite(v.z); }

forge::TriMesh to_trimesh(const Manifold &m) {
	forge::TriMesh tm;
	manifold::MeshGL g = m.GetMeshGL();
	size_t np = g.numProp, nv = g.vertProperties.size() / np;
	std::unordered_map<uint64_t, uint32_t> key;
	std::vector<uint32_t> remap(nv);
	auto q = [](float f) { return (int64_t)std::llround((double)f * 1e5); };
	for (size_t i = 0; i < nv; i++) {
		int64_t a = q(g.vertProperties[i * np]), b = q(g.vertProperties[i * np + 1]), c = q(g.vertProperties[i * np + 2]);
		uint64_t k = (uint64_t)(a * 73856093LL) ^ (uint64_t)(b * 19349663LL) ^ (uint64_t)(c * 83492791LL);
		for (;; k++) {
			auto it = key.find(k);
			if (it == key.end()) {
				uint32_t id = (uint32_t)tm.v.size();
				tm.v.push_back(forge::V3(g.vertProperties[i * np], g.vertProperties[i * np + 1], g.vertProperties[i * np + 2]));
				key[k] = id; remap[i] = id; break;
			}
			const forge::V3 &p = tm.v[it->second];
			if (q((float)p.x) == a && q((float)p.y) == b && q((float)p.z) == c) { remap[i] = it->second; break; }
		}
	}
	tm.t.reserve(g.triVerts.size());
	for (size_t i = 0; i + 2 < g.triVerts.size(); i += 3) {
		uint32_t a = remap[g.triVerts[i]], b = remap[g.triVerts[i + 1]], c = remap[g.triVerts[i + 2]];
		if (a == b || b == c || a == c) continue;
		tm.t.push_back(a); tm.t.push_back(b); tm.t.push_back(c);
	}
	return tm;
}

forge::V3 tri_normal(const forge::TriMesh &m, size_t t, double *area = nullptr) {
	const forge::V3 &a = m.v[m.t[t * 3]], &b = m.v[m.t[t * 3 + 1]], &c = m.v[m.t[t * 3 + 2]];
	forge::V3 n = (b - a).cross(c - a);
	double l = n.len();
	if (area) *area = l * 0.5;
	return l > 1e-18 ? n * (1.0 / l) : forge::V3(0, 0, 1);
}

struct DSU {
	std::vector<int> p;
	DSU(size_t n) : p(n) { for (size_t i = 0; i < n; i++) p[i] = (int)i; }
	int f(int x) { while (p[x] != x) { p[x] = p[p[x]]; x = p[x]; } return x; }
	void u(int a, int b) { a = f(a); b = f(b); if (a != b) p[a] = b; }
};

inline uint64_t ekey(uint32_t a, uint32_t b) { return a < b ? ((uint64_t)a << 32 | b) : ((uint64_t)b << 32 | a); }

Vector3 gv(const forge::V3 &v) { return Vector3((real_t)v.x, (real_t)v.y, (real_t)v.z); }

Array to_array(const manifold::Polygons &ps) {
	Array out;
	for (auto &p : ps) {
		PackedVector2Array a; a.resize((int64_t)p.size());
		for (size_t i = 0; i < p.size(); i++) a[(int64_t)i] = Vector2((real_t)p[i].x, (real_t)p[i].y);
		out.push_back(a);
	}
	return out;
}

bool to_polygons(const Array &c, manifold::Polygons &out, String &err) {
	size_t total = 0;
	if (c.size() == 0 || c.size() > 64) { err = "bad contour count"; return false; }
	for (int i = 0; i < c.size(); i++) {
		PackedVector2Array a = c[i];
		if (a.size() < 3) { err = "contour needs 3 points"; return false; }
		total += (size_t)a.size();
		if (total > MAX_INPUT_POINTS) { err = "too many contour points"; return false; }
		manifold::SimplePolygon sp;
		for (int j = 0; j < a.size(); j++) {
			Vector2 p = a[j];
			if (!std::isfinite(p.x) || !std::isfinite(p.y) || std::fabs(p.x) > 1000 || std::fabs(p.y) > 1000) { err = "bad contour point"; return false; }
			sp.push_back(manifold::vec2(p.x, p.y));
		}
		out.push_back(std::move(sp));
	}
	return true;
}

// Godot render arrays: flat across patch borders, smooth inside a patch. Indices are clockwise (Godot).
Dictionary render(const forge::TriMesh &m, double patch_deg, const PackedColorArray &colors) {
	forge::Patches pt = forge::build_patches(m, patch_deg);
	std::unordered_map<uint64_t, uint32_t> remap;
	std::vector<forge::V3> vs, ns;
	std::vector<int> vg;
	std::vector<std::array<uint32_t, 3>> tmp(m.tris());
	for (size_t t = 0; t < m.tris(); t++) {
		double area; forge::V3 n = tri_normal(m, t, &area);
		int g = pt.tri_group[t];
		for (int k = 0; k < 3; k++) {
			uint32_t vi = m.t[t * 3 + k];
			uint64_t key = ((uint64_t)vi << 32) | (uint32_t)g;
			auto it = remap.find(key);
			uint32_t id;
			if (it == remap.end()) { id = (uint32_t)vs.size(); remap[key] = id; vs.push_back(m.v[vi]); ns.push_back(forge::V3()); vg.push_back(g); }
			else id = it->second;
			ns[id] = ns[id] + n * area;
			tmp[t][k] = id;
		}
	}
	PackedVector3Array pv, pn; PackedInt32Array pi, ptg; PackedColorArray pc;
	pv.resize((int64_t)vs.size()); pn.resize((int64_t)vs.size()); pc.resize((int64_t)vs.size());
	for (size_t i = 0; i < vs.size(); i++) {
		pv[(int64_t)i] = gv(vs[i]); pn[(int64_t)i] = gv(ns[i].norm());
		pc[(int64_t)i] = (vg[i] < colors.size()) ? colors[vg[i]] : Color(1, 1, 1, 1);
	}
	pi.resize((int64_t)m.tris() * 3);
	for (size_t t = 0; t < m.tris(); t++) { pi[(int64_t)t * 3] = (int32_t)tmp[t][0]; pi[(int64_t)t * 3 + 1] = (int32_t)tmp[t][2]; pi[(int64_t)t * 3 + 2] = (int32_t)tmp[t][1]; }
	ptg.resize((int64_t)m.tris());
	for (size_t t = 0; t < m.tris(); t++) ptg[(int64_t)t] = pt.tri_group[t];
	Dictionary d;
	d["vertices"] = pv; d["normals"] = pn; d["indices"] = pi; d["colors"] = pc; d["tri_group"] = ptg; d["patch_count"] = pt.count;
	return d;
}

uint64_t fnv(uint64_t h, int64_t v) { h ^= (uint64_t)v; h *= 1099511628211ULL; return h; }
} // namespace

namespace forge {
Patches build_patches(const TriMesh &m, double patch_deg) {
	Patches p;
	size_t nt = m.tris();
	p.tri_group.assign(nt, 0);
	std::vector<V3> nrm(nt); std::vector<double> ar(nt);
	for (size_t t = 0; t < nt; t++) {
		const V3 &a = m.v[m.t[t * 3]], &b = m.v[m.t[t * 3 + 1]], &c = m.v[m.t[t * 3 + 2]];
		V3 n = (b - a).cross(c - a); double l = n.len(); ar[t] = l * 0.5; nrm[t] = l > 1e-18 ? n * (1.0 / l) : V3(0, 0, 1);
	}
	double cs = std::cos(patch_deg * 3.14159265358979 / 180.0);
	DSU d(nt);
	std::unordered_map<uint64_t, int> edge;
	for (size_t t = 0; t < nt; t++)
		for (int k = 0; k < 3; k++) {
			uint64_t e = ekey(m.t[t * 3 + k], m.t[t * 3 + (k + 1) % 3]);
			auto it = edge.find(e);
			if (it == edge.end()) edge[e] = (int)t;
			else if (nrm[t].dot(nrm[it->second]) >= cs) d.u((int)t, it->second);
		}
	std::unordered_map<int, int> ids;
	for (size_t t = 0; t < nt; t++) { int r = d.f((int)t); auto it = ids.find(r); if (it == ids.end()) { int id = (int)ids.size(); ids[r] = id; p.tri_group[t] = id; } else p.tri_group[t] = it->second; }
	p.count = (int)ids.size();
	p.normal.assign(p.count, V3()); p.center.assign(p.count, V3()); p.area.assign(p.count, 0.0); p.offset.assign(p.count, 0.0); p.planar.assign(p.count, true);
	for (size_t t = 0; t < nt; t++) {
		int g = p.tri_group[t];
		p.normal[g] = p.normal[g] + nrm[t] * ar[t]; p.area[g] += ar[t];
		V3 c = (m.v[m.t[t * 3]] + m.v[m.t[t * 3 + 1]] + m.v[m.t[t * 3 + 2]]) * (1.0 / 3.0);
		p.center[g] = p.center[g] + c * ar[t];
	}
	for (int g = 0; g < p.count; g++) {
		if (p.area[g] > 0) p.center[g] = p.center[g] * (1.0 / p.area[g]);
		p.normal[g] = p.normal[g].norm(); p.offset[g] = p.normal[g].dot(p.center[g]);
	}
	for (size_t t = 0; t < nt; t++) {
		int g = p.tri_group[t];
		if (!p.planar[g]) continue;
		if (nrm[t].dot(p.normal[g]) < 0.99985) { p.planar[g] = false; continue; }
		for (int k = 0; k < 3; k++) if (std::fabs(p.normal[g].dot(m.v[m.t[t * 3 + k]]) - p.offset[g]) > 3e-4) { p.planar[g] = false; break; }
	}
	return p;
}
} // namespace forge

namespace godot {

void ForgeSolid::begin_budget(int p_ms) {
	auto b = std::make_shared<Budget>();
	b->deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(std::max(1, p_ms));
	{
		std::lock_guard<std::mutex> l(g_budget_mx);
		g_budgets.push_back(b);
	}
	if (!g_watchdog.exchange(true)) std::thread(watchdog_loop).detach();
	t_budget = b;
}

void ForgeSolid::end_budget() {
	if (!t_budget) return;
	std::lock_guard<std::mutex> l(g_budget_mx);
	g_budgets.erase(std::remove(g_budgets.begin(), g_budgets.end(), t_budget), g_budgets.end());
	t_budget.reset();
}

Ref<ForgeSolid> ForgeSolid::wrap(const Manifold &p_m, const String &p_err) {
	Ref<ForgeSolid> s; s.instantiate();
	if (!p_err.is_empty()) { s->err = p_err; return s; }
	String e;
	Manifold r = settle(p_m, e);
	if (!e.is_empty()) { s->err = e; return s; }
	s->m = r;
	return s;
}

Ref<ForgeSolid> ForgeSolid::fail(const String &p_err) { return wrap(Manifold(), p_err); }

#define TRY try {
#define CATCH } catch (const std::exception &ex) { return fail(String("kernel exception: ") + ex.what()); } catch (...) { return fail("kernel exception"); }

Ref<ForgeSolid> ForgeSolid::box(Vector3 s, bool c) {
	if (!finite3(s) || s.x <= 0 || s.y <= 0 || s.z <= 0 || s.x > 1000 || s.y > 1000 || s.z > 1000) return fail("bad box size");
	TRY return wrap(Manifold::Cube(vec3(s.x, s.y, s.z), c)); CATCH
}

Ref<ForgeSolid> ForgeSolid::cylinder(double h, double rl, double rh, int seg, bool c) {
	if (!(h > 0) || !(rl >= 0) || h > 1000 || rl > 1000 || rh > 1000 || (rl <= 0 && rh <= 0)) return fail("bad cylinder");
	seg = std::clamp(seg, 3, 256);
	TRY return wrap(Manifold::Cylinder(h, rl, rh < 0 ? -1.0 : rh, seg, c)); CATCH
}

Ref<ForgeSolid> ForgeSolid::sphere(double r, int seg) {
	if (!(r > 0) || r > 1000) return fail("bad sphere");
	seg = std::clamp(seg, 4, 256);
	TRY return wrap(Manifold::Sphere(r, seg)); CATCH
}

Ref<ForgeSolid> ForgeSolid::extrude(const Array &c, double h, int div, double twist, Vector2 st) {
	manifold::Polygons ps; String e;
	if (!to_polygons(c, ps, e)) return fail(e);
	if (!std::isfinite(h) || std::fabs(h) < 1e-5 || std::fabs(h) > 1000 || !std::isfinite(twist) || !std::isfinite(st.x) || !std::isfinite(st.y) || st.x < 0 || st.y < 0) return fail("bad extrude");
	div = std::clamp(div, 0, 128);
	TRY
	Manifold r = Manifold::Extrude(ps, std::fabs(h), div, twist, manifold::vec2(st.x, st.y));
	if (h < 0) r = r.Translate(vec3(0, 0, h));
	return wrap(r);
	CATCH
}

Ref<ForgeSolid> ForgeSolid::revolve(const Array &c, int seg, double deg) {
	manifold::Polygons ps; String e;
	if (!to_polygons(c, ps, e)) return fail(e);
	if (!std::isfinite(deg) || deg <= 0 || deg > 360) return fail("bad revolve angle");
	for (auto &p : ps) for (auto &v : p) if (v.x < -1e-9) return fail("revolve profile must be on x >= 0");
	seg = std::clamp(seg, 3, 256);
	TRY return wrap(Manifold::Revolve(ps, seg, deg)); CATCH
}

Ref<ForgeSolid> ForgeSolid::from_mesh(const PackedVector3Array &v, const PackedInt32Array &idx) {
	if (v.size() < 4 || idx.size() < 12 || idx.size() % 3 != 0 || (size_t)idx.size() / 3 > MAX_TRIS || (size_t)v.size() > MAX_TRIS * 2) return fail("bad mesh size");
	manifold::MeshGL g;
	g.numProp = 3;
	g.vertProperties.resize((size_t)v.size() * 3);
	for (int64_t i = 0; i < v.size(); i++) {
		Vector3 p = v[i];
		if (!finite3(p) || std::fabs(p.x) > 1e4 || std::fabs(p.y) > 1e4 || std::fabs(p.z) > 1e4) return fail("bad vertex");
		g.vertProperties[i * 3] = p.x; g.vertProperties[i * 3 + 1] = p.y; g.vertProperties[i * 3 + 2] = p.z;
	}
	g.triVerts.resize((size_t)idx.size());
	for (int64_t i = 0; i < idx.size(); i++) {
		if (idx[i] < 0 || idx[i] >= v.size()) return fail("index out of range");
		g.triVerts[i] = (uint32_t)idx[i];
	}
	g.Merge();
	TRY return wrap(Manifold(g)); CATCH
}

Ref<ForgeSolid> ForgeSolid::hull_points(const PackedVector3Array &p) {
	if (p.size() < 4 || p.size() > 100000) return fail("bad point count");
	std::vector<vec3> pts;
	for (int64_t i = 0; i < p.size(); i++) { Vector3 q = p[i]; if (!finite3(q)) return fail("bad point"); pts.push_back(vec3(q.x, q.y, q.z)); }
	TRY return wrap(Manifold::Hull(pts)); CATCH
}

Ref<ForgeSolid> ForgeSolid::unite_all(const Array &a) {
	std::vector<Manifold> v;
	for (int i = 0; i < a.size(); i++) { Ref<ForgeSolid> s = a[i]; if (s.is_valid() && s->is_valid() && !s->m.IsEmpty()) v.push_back(s->m); }
	if (v.empty()) return fail("nothing to unite");
	TRY return wrap(Manifold::BatchBoolean(v, manifold::OpType::Add)); CATCH
}

Ref<ForgeSolid> ForgeSolid::transformed(const Transform3D &xf) const {
	if (!is_valid()) return fail(err);
	Vector3 c0 = xf.basis.get_column(0), c1 = xf.basis.get_column(1), c2 = xf.basis.get_column(2), o = xf.origin;
	if (!finite3(c0) || !finite3(c1) || !finite3(c2) || !finite3(o)) return fail("bad transform");
	TRY
	manifold::mat3x4 mt(vec3(c0.x, c0.y, c0.z), vec3(c1.x, c1.y, c1.z), vec3(c2.x, c2.y, c2.z), vec3(o.x, o.y, o.z));
	return wrap(m.Transform(mt));
	CATCH
}

Ref<ForgeSolid> ForgeSolid::mirrored(Vector3 n) const {
	if (!is_valid()) return fail(err);
	if (!finite3(n) || n.length_squared() < 1e-12) return fail("bad mirror normal");
	TRY return wrap(m.Mirror(vec3(n.x, n.y, n.z))); CATCH
}

#define BOOL_OP(name, op) \
Ref<ForgeSolid> ForgeSolid::name(const Ref<ForgeSolid> &o) const { \
	if (!is_valid()) return fail(err); \
	if (o.is_null() || !o->is_valid()) return fail(o.is_null() ? String("no operand") : o->err); \
	TRY return wrap(m.Boolean(o->m, manifold::OpType::op)); CATCH }
BOOL_OP(unite, Add)
BOOL_OP(subtract, Subtract)
BOOL_OP(intersect, Intersect)

Ref<ForgeSolid> ForgeSolid::hull() const {
	if (!is_valid()) return fail(err);
	TRY return wrap(t_budget ? m.WithContext(t_budget->ctx).Hull() : m.Hull()); CATCH
}

Ref<ForgeSolid> ForgeSolid::minkowski_sum(const Ref<ForgeSolid> &o) const {
	if (!is_valid()) return fail(err);
	if (o.is_null() || !o->is_valid()) return fail("bad operand");
	if (m.NumTri() * (size_t)std::max<size_t>(o->m.NumTri(), 1) > 40000000) return fail("minkowski input too large");
	TRY return wrap(t_budget ? m.WithContext(t_budget->ctx).MinkowskiSum(o->m) : m.MinkowskiSum(o->m)); CATCH
}

Ref<ForgeSolid> ForgeSolid::minkowski_diff(const Ref<ForgeSolid> &o) const {
	if (!is_valid()) return fail(err);
	if (o.is_null() || !o->is_valid()) return fail("bad operand");
	if (m.NumTri() * (size_t)std::max<size_t>(o->m.NumTri(), 1) > 40000000) return fail("minkowski input too large");
	TRY return wrap(t_budget ? m.WithContext(t_budget->ctx).MinkowskiDifference(o->m) : m.MinkowskiDifference(o->m)); CATCH
}

Ref<ForgeSolid> ForgeSolid::trim_by_plane(Vector3 n, double off) const {
	if (!is_valid()) return fail(err);
	if (!finite3(n) || n.length_squared() < 1e-12 || !std::isfinite(off)) return fail("bad plane");
	TRY return wrap(m.TrimByPlane(vec3(n.x, n.y, n.z), off)); CATCH
}

Ref<ForgeSolid> ForgeSolid::simplified(double tol) const {
	if (!is_valid()) return fail(err);
	TRY return wrap(m.Simplify(std::max(0.0, tol))); CATCH
}

Ref<ForgeSolid> ForgeSolid::decimated(int max_tris) const {
	if (!is_valid()) return fail(err);
	TRY
	Manifold cur = m;
	manifold::Box b = m.BoundingBox();
	double size = std::max({b.max.x - b.min.x, b.max.y - b.min.y, b.max.z - b.min.z});
	double tol = std::max(size * 1e-5, 1e-6);
	for (int i = 0; i < 16 && (int)cur.NumTri() > max_tris && tol <= size * 0.004; i++) { cur = m.Simplify(tol); tol *= 2.0; }
	return wrap(cur);
	CATCH
}

Ref<ForgeSolid> ForgeSolid::refined(int n) const {
	if (!is_valid()) return fail(err);
	n = std::clamp(n, 1, 8);
	if (m.NumTri() * (size_t)n * n > MAX_TRIS) return fail("refine too large");
	TRY return wrap(t_budget ? m.WithContext(t_budget->ctx).Refine(n) : m.Refine(n)); CATCH
}

Array ForgeSolid::slice(double h) const { return is_valid() ? to_array(m.Slice(h)) : Array(); }
Array ForgeSolid::project() const { return is_valid() ? to_array(m.Project()) : Array(); }

bool ForgeSolid::is_valid() const { return err.is_empty(); }
bool ForgeSolid::is_empty() const { return !is_valid() || m.IsEmpty(); }
int ForgeSolid::tri_count() const { return is_valid() ? (int)m.NumTri() : 0; }
int ForgeSolid::vert_count() const { return is_valid() ? (int)m.NumVert() : 0; }
double ForgeSolid::volume() const { return is_valid() ? m.Volume() : 0.0; }
double ForgeSolid::surface_area() const { return is_valid() ? m.SurfaceArea() : 0.0; }
int ForgeSolid::genus() const { return is_valid() ? m.Genus() : 0; }

AABB ForgeSolid::bounds() const {
	if (!is_valid() || m.IsEmpty()) return AABB();
	manifold::Box b = m.BoundingBox();
	return AABB(Vector3(b.min.x, b.min.y, b.min.z), Vector3(b.max.x - b.min.x, b.max.y - b.min.y, b.max.z - b.min.z));
}

Dictionary ForgeSolid::mass_properties(double density) const {
	Dictionary d;
	if (!is_valid() || m.IsEmpty()) return d;
	forge::TriMesh tm = to_trimesh(m);
	double vol = 0; forge::V3 c1; double C[3][3] = {{0, 0, 0}, {0, 0, 0}, {0, 0, 0}};
	for (size_t t = 0; t < tm.tris(); t++) {
		const forge::V3 &a = tm.v[tm.t[t * 3]], &b = tm.v[tm.t[t * 3 + 1]], &c = tm.v[tm.t[t * 3 + 2]];
		double v = a.dot(b.cross(c)) / 6.0;
		vol += v; c1 = c1 + (a + b + c) * (v / 4.0);
		forge::V3 s = a + b + c;
		const forge::V3 *vv[3] = {&a, &b, &c};
		double sv[3] = {s.x, s.y, s.z};
		for (int i = 0; i < 3; i++)
			for (int j = 0; j < 3; j++) {
				double acc = sv[i] * sv[j];
				for (int k = 0; k < 3; k++) {
					double pi = i == 0 ? vv[k]->x : i == 1 ? vv[k]->y : vv[k]->z;
					double pj = j == 0 ? vv[k]->x : j == 1 ? vv[k]->y : vv[k]->z;
					acc += pi * pj;
				}
				C[i][j] += v / 20.0 * acc;
			}
	}
	forge::V3 com = vol > 1e-12 ? c1 * (1.0 / vol) : forge::V3();
	double cc[3] = {com.x, com.y, com.z};
	double I[3][3], tr = 0;
	for (int i = 0; i < 3; i++) tr += C[i][i] - vol * cc[i] * cc[i];
	for (int i = 0; i < 3; i++)
		for (int j = 0; j < 3; j++) { double cij = C[i][j] - vol * cc[i] * cc[j]; I[i][j] = (i == j ? tr : 0.0) - cij; }
	d["volume"] = vol; d["mass"] = vol * density; d["com"] = gv(com);
	Basis ib;
	for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) ib[i][j] = (real_t)(I[i][j] * density);
	d["inertia"] = ib; d["area"] = m.SurfaceArea();
	return d;
}

Dictionary ForgeSolid::mesh_arrays(double deg, const PackedColorArray &colors) const {
	if (!is_valid() || m.IsEmpty()) return Dictionary();
	return render(to_trimesh(m), deg, colors);
}

Dictionary ForgeSolid::raw_mesh() const {
	Dictionary d;
	if (!is_valid() || m.IsEmpty()) return d;
	forge::TriMesh tm = to_trimesh(m);
	PackedVector3Array v; PackedInt32Array t;
	v.resize((int64_t)tm.v.size()); t.resize((int64_t)tm.t.size());
	for (size_t i = 0; i < tm.v.size(); i++) v[(int64_t)i] = gv(tm.v[i]);
	for (size_t i = 0; i < tm.t.size(); i++) t[(int64_t)i] = (int32_t)tm.t[i];
	d["vertices"] = v; d["indices"] = t;
	return d;
}

Dictionary ForgeSolid::patches(double deg) const {
	Dictionary d;
	if (!is_valid() || m.IsEmpty()) return d;
	forge::TriMesh tm = to_trimesh(m);
	forge::Patches p = forge::build_patches(tm, deg);
	PackedVector3Array n, c; PackedFloat32Array a, o; PackedInt32Array pl, tg;
	for (int g = 0; g < p.count; g++) { n.push_back(gv(p.normal[g])); c.push_back(gv(p.center[g])); a.push_back((float)p.area[g]); o.push_back((float)p.offset[g]); pl.push_back(p.planar[g] ? 1 : 0); }
	for (int g : p.tri_group) tg.push_back(g);
	d["normals"] = n; d["centers"] = c; d["areas"] = a; d["offsets"] = o; d["planar"] = pl; d["tri_group"] = tg; d["count"] = p.count;
	return d;
}

Array ForgeSolid::patch_edges(double deg) const {
	Array out;
	if (!is_valid() || m.IsEmpty()) return out;
	forge::TriMesh tm = to_trimesh(m);
	forge::Patches p = forge::build_patches(tm, deg);
	struct Seg { uint32_t a, b; int g1, g2; double convex; forge::V3 na, nb; };
	std::unordered_map<uint64_t, std::pair<int, int>> first;
	std::vector<Seg> segs;
	for (size_t t = 0; t < tm.tris(); t++)
		for (int k = 0; k < 3; k++) {
			uint32_t a = tm.t[t * 3 + k], b = tm.t[t * 3 + (k + 1) % 3];
			uint64_t e = ekey(a, b);
			auto it = first.find(e);
			if (it == first.end()) { first[e] = {(int)t, k}; continue; }
			int t1 = it->second.first;
			int g1 = p.tri_group[t1], g2 = p.tri_group[t];
			if (g1 == g2) continue;
			forge::V3 n1 = tri_normal(tm, (size_t)t1), n2 = tri_normal(tm, t);
			uint32_t opp = tm.t[t * 3 + (k + 2) % 3];
			double side = n1.dot(tm.v[opp] - tm.v[a]);
			double ang = std::acos(std::clamp(n1.dot(n2), -1.0, 1.0)) * 180.0 / 3.14159265358979;
			bool swap = g1 > g2;
			segs.push_back({a, b, std::min(g1, g2), std::max(g1, g2), side < 0 ? ang : -ang, swap ? n2 : n1, swap ? n1 : n2});
		}
	std::map<std::pair<int, int>, std::vector<int>> by;
	for (size_t i = 0; i < segs.size(); i++) by[{segs[i].g1, segs[i].g2}].push_back((int)i);
	for (auto &kv : by) {
		std::unordered_map<uint32_t, std::vector<int>> at;
		for (int s : kv.second) { at[segs[s].a].push_back(s); at[segs[s].b].push_back(s); }
		std::vector<bool> used(segs.size(), false);
		int first_seg = 0;
		auto other = [&](int s, uint32_t v) { return segs[s].a == v ? segs[s].b : segs[s].a; };
		auto walk = [&](int s, uint32_t from, std::vector<uint32_t> &chain, double &conv) {
			first_seg = s;
			uint32_t cur = from; int curs = s;
			for (;;) {
				used[curs] = true; conv = segs[curs].convex;
				uint32_t nx = other(curs, cur);
				chain.push_back(nx);
				auto &lst = at[nx];
				if (lst.size() != 2) return;
				int ns = lst[0] == curs ? lst[1] : lst[0];
				if (used[ns]) return;
				cur = nx; curs = ns;
			}
		};
		auto emit = [&](std::vector<uint32_t> &chain, double conv) {
			PackedVector3Array pts;
			for (uint32_t v : chain) pts.push_back(gv(tm.v[v]));
			bool straight = true;
			for (size_t i = 1; i + 1 < chain.size() && straight; i++) {
				forge::V3 d1 = (tm.v[chain[i]] - tm.v[chain[i - 1]]).norm(), d2 = (tm.v[chain[i + 1]] - tm.v[chain[i]]).norm();
				if (d1.dot(d2) < 0.99996) straight = false;
			}
			bool closed = chain.size() > 2 && chain.front() == chain.back();
			if (straight && pts.size() > 2 && !closed) { PackedVector3Array two; two.push_back(pts[0]); two.push_back(pts[pts.size() - 1]); pts = two; }
			Dictionary e; e["points"] = pts; e["a"] = kv.first.first; e["b"] = kv.first.second; e["angle"] = conv; e["straight"] = straight && !closed; e["closed"] = closed; e["na"] = gv(segs[first_seg].na); e["nb"] = gv(segs[first_seg].nb);
			out.push_back(e);
		};
		for (int s : kv.second) {
			if (used[s]) continue;
			uint32_t a = segs[s].a, b = segs[s].b;
			if (at[a].size() == 2 && at[b].size() == 2) continue;
			uint32_t start = at[a].size() != 2 ? a : b;
			std::vector<uint32_t> chain; chain.push_back(start); double conv = 0;
			walk(s, start, chain, conv); emit(chain, conv);
		}
		for (int s : kv.second) {
			if (used[s]) continue;
			std::vector<uint32_t> chain; chain.push_back(segs[s].a); double conv = 0;
			walk(s, segs[s].a, chain, conv); emit(chain, conv);
		}
	}
	return out;
}

Dictionary ForgeSolid::raycast(Vector3 from, Vector3 dir) const {
	Dictionary d; d["hit"] = false;
	if (!is_valid() || m.IsEmpty() || !finite3(from) || !finite3(dir) || dir.length_squared() < 1e-12) return d;
	forge::TriMesh tm = to_trimesh(m);
	forge::V3 o(from.x, from.y, from.z), dv = forge::V3(dir.x, dir.y, dir.z).norm();
	double best = 1e30; int bt = -1;
	for (size_t t = 0; t < tm.tris(); t++) {
		const forge::V3 &a = tm.v[tm.t[t * 3]], &b = tm.v[tm.t[t * 3 + 1]], &c = tm.v[tm.t[t * 3 + 2]];
		forge::V3 e1 = b - a, e2 = c - a, pv = dv.cross(e2);
		double det = e1.dot(pv);
		if (std::fabs(det) < 1e-14) continue;
		double inv = 1.0 / det; forge::V3 tv = o - a;
		double u = tv.dot(pv) * inv; if (u < 0 || u > 1) continue;
		forge::V3 qv = tv.cross(e1);
		double v = dv.dot(qv) * inv; if (v < 0 || u + v > 1) continue;
		double tt = e2.dot(qv) * inv;
		if (tt > 1e-6 && tt < best) { best = tt; bt = (int)t; }
	}
	if (bt < 0) return d;
	forge::V3 n = tri_normal(tm, (size_t)bt);
	d["hit"] = true; d["t"] = best; d["tri"] = bt; d["point"] = gv(o + dv * best); d["normal"] = gv(n);
	return d;
}

Array ForgeSolid::convex_hulls(int max_hulls, int max_verts, int resolution, int time_ms) const {
	Array out;
	if (!is_valid() || m.IsEmpty()) return out;
	max_hulls = std::clamp(max_hulls, 1, 32); max_verts = std::clamp(max_verts, 8, 64); resolution = std::clamp(resolution, 1000, 400000);
	forge::TriMesh tm = to_trimesh(m);
	std::vector<std::vector<forge::V3>> hulls;
	bool ok = false;
	if (max_hulls > 1) { try { ok = forge::decompose(tm, max_hulls, max_verts, resolution, std::clamp(time_ms, 10, 20000), hulls); } catch (...) { ok = false; } }
	if (!ok) {
		hulls.clear();
		try {
			Manifold h = m.Hull();
			forge::TriMesh hm = to_trimesh(h);
			hulls.push_back(hm.v);
		} catch (...) { return out; }
	}
	for (auto &h : hulls) {
		PackedVector3Array a;
		for (auto &p : h) a.push_back(gv(p));
		out.push_back(a);
	}
	return out;
}

PackedByteArray ForgeSolid::to_stl() const {
	PackedByteArray b;
	if (!is_valid() || m.IsEmpty()) return b;
	forge::TriMesh tm = to_trimesh(m);
	size_t n = tm.tris();
	b.resize((int64_t)(84 + n * 50));
	uint8_t *w = b.ptrw();
	memset(w, 0, 80);
	const char *hdr = "Blockyard Forge STL";
	memcpy(w, hdr, strlen(hdr));
	uint32_t nn = (uint32_t)n; memcpy(w + 80, &nn, 4);
	for (size_t t = 0; t < n; t++) {
		forge::V3 nv = tri_normal(tm, t);
		float f[12] = {(float)nv.x, (float)nv.y, (float)nv.z};
		for (int k = 0; k < 3; k++) { const forge::V3 &p = tm.v[tm.t[t * 3 + k]]; f[3 + k * 3] = (float)p.x; f[4 + k * 3] = (float)p.y; f[5 + k * 3] = (float)p.z; }
		uint8_t *r = w + 84 + t * 50; memcpy(r, f, 48); r[48] = r[49] = 0;
	}
	return b;
}

PackedByteArray ForgeSolid::pack_mesh() const {
	PackedByteArray b;
	if (!is_valid() || m.IsEmpty()) return b;
	forge::TriMesh tm = to_trimesh(m);
	uint32_t nv = (uint32_t)tm.v.size(), nt = (uint32_t)tm.tris();
	bool wide = nv > 65535;
	size_t sz = 16 + (size_t)nv * 12 + (size_t)nt * 3 * (wide ? 4 : 2);
	b.resize((int64_t)sz);
	uint8_t *w = b.ptrw();
	memcpy(w, "FGM1", 4); memcpy(w + 4, &nv, 4); memcpy(w + 8, &nt, 4); uint32_t fl = wide ? 1 : 0; memcpy(w + 12, &fl, 4);
	uint8_t *fvp = w + 16;
	for (uint32_t i = 0; i < nv; i++) { float f[3] = {(float)tm.v[i].x, (float)tm.v[i].y, (float)tm.v[i].z}; memcpy(fvp + (size_t)i * 12, f, 12); }
	uint8_t *ip = w + 16 + (size_t)nv * 12;
	for (size_t i = 0; i < tm.t.size(); i++) {
		if (wide) memcpy(ip + i * 4, &tm.t[i], 4);
		else { uint16_t s = (uint16_t)tm.t[i]; memcpy(ip + i * 2, &s, 2); }
	}
	return b;
}

static bool unpack(const PackedByteArray &b, forge::TriMesh &tm) {
	if (b.size() < 16) return false;
	const uint8_t *r = b.ptr();
	if (memcmp(r, "FGM1", 4) != 0) return false;
	uint32_t nv, nt, fl; memcpy(&nv, r + 4, 4); memcpy(&nt, r + 8, 4); memcpy(&fl, r + 12, 4);
	if (nv > 1000000 || nt > MAX_TRIS) return false;
	size_t need = 16 + (size_t)nv * 12 + (size_t)nt * 3 * (fl ? 4 : 2);
	if ((size_t)b.size() != need) return false;
	for (uint32_t i = 0; i < nv; i++) {
		float f[3]; memcpy(f, r + 16 + (size_t)i * 12, 12);
		if (!std::isfinite(f[0]) || !std::isfinite(f[1]) || !std::isfinite(f[2])) return false;
		tm.v.push_back(forge::V3(f[0], f[1], f[2]));
	}
	const uint8_t *ip = r + 16 + (size_t)nv * 12;
	for (size_t i = 0; i < (size_t)nt * 3; i++) {
		uint32_t v;
		if (fl) memcpy(&v, ip + i * 4, 4); else { uint16_t s; memcpy(&s, ip + i * 2, 2); v = s; }
		if (v >= nv) return false;
		tm.t.push_back(v);
	}
	return true;
}

Dictionary ForgeSolid::unpack_mesh(const PackedByteArray &bytes, double deg, const PackedColorArray &colors) {
	forge::TriMesh tm;
	if (!unpack(bytes, tm)) return Dictionary();
	return render(tm, deg, colors);
}

Ref<ForgeSolid> ForgeSolid::from_packed(const PackedByteArray &bytes) {
	forge::TriMesh tm;
	if (!unpack(bytes, tm)) return fail("bad packed mesh");
	PackedVector3Array v; PackedInt32Array t;
	for (auto &p : tm.v) v.push_back(gv(p));
	for (uint32_t i : tm.t) t.push_back((int32_t)i);
	return from_mesh(v, t);
}

int64_t ForgeSolid::content_hash() const {
	if (!is_valid()) return 0;
	uint64_t h = 1469598103934665603ULL;
	h = fnv(h, (int64_t)m.NumTri());
	manifold::Box b = m.BoundingBox();
	for (int i = 0; i < 3; i++) { h = fnv(h, std::llround(b.min[i] * 1e4)); h = fnv(h, std::llround(b.max[i] * 1e4)); }
	h = fnv(h, std::llround(m.Volume() * 1e6));
	h = fnv(h, std::llround(m.SurfaceArea() * 1e4));
	return (int64_t)(h & 0x7fffffffffffffffULL);
}

void ForgeSolid::_bind_methods() {
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("invalid", "error"), &ForgeSolid::fail);
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("begin_budget", "ms"), &ForgeSolid::begin_budget);
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("end_budget"), &ForgeSolid::end_budget);
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("box", "size", "center"), &ForgeSolid::box, DEFVAL(true));
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("cylinder", "height", "radius_low", "radius_high", "segments", "center"), &ForgeSolid::cylinder, DEFVAL(-1.0), DEFVAL(32), DEFVAL(true));
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("sphere", "radius", "segments"), &ForgeSolid::sphere, DEFVAL(32));
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("extrude", "contours", "height", "divisions", "twist_deg", "scale_top"), &ForgeSolid::extrude, DEFVAL(0), DEFVAL(0.0), DEFVAL(Vector2(1, 1)));
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("revolve", "contours", "segments", "degrees"), &ForgeSolid::revolve, DEFVAL(32), DEFVAL(360.0));
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("from_mesh", "vertices", "indices"), &ForgeSolid::from_mesh);
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("hull_points", "points"), &ForgeSolid::hull_points);
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("unite_all", "solids"), &ForgeSolid::unite_all);
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("unpack_mesh", "bytes", "patch_deg", "group_colors"), &ForgeSolid::unpack_mesh, DEFVAL(PackedColorArray()));
	ClassDB::bind_static_method("ForgeSolid", D_METHOD("from_packed", "bytes"), &ForgeSolid::from_packed);
	ClassDB::bind_method(D_METHOD("transformed", "xf"), &ForgeSolid::transformed);
	ClassDB::bind_method(D_METHOD("mirrored", "normal"), &ForgeSolid::mirrored);
	ClassDB::bind_method(D_METHOD("unite", "other"), &ForgeSolid::unite);
	ClassDB::bind_method(D_METHOD("subtract", "other"), &ForgeSolid::subtract);
	ClassDB::bind_method(D_METHOD("intersect", "other"), &ForgeSolid::intersect);
	ClassDB::bind_method(D_METHOD("hull"), &ForgeSolid::hull);
	ClassDB::bind_method(D_METHOD("minkowski_sum", "other"), &ForgeSolid::minkowski_sum);
	ClassDB::bind_method(D_METHOD("minkowski_diff", "other"), &ForgeSolid::minkowski_diff);
	ClassDB::bind_method(D_METHOD("trim_by_plane", "normal", "offset"), &ForgeSolid::trim_by_plane);
	ClassDB::bind_method(D_METHOD("simplified", "tolerance"), &ForgeSolid::simplified);
	ClassDB::bind_method(D_METHOD("decimated", "max_tris"), &ForgeSolid::decimated);
	ClassDB::bind_method(D_METHOD("refined", "n"), &ForgeSolid::refined);
	ClassDB::bind_method(D_METHOD("slice", "height"), &ForgeSolid::slice);
	ClassDB::bind_method(D_METHOD("project"), &ForgeSolid::project);
	ClassDB::bind_method(D_METHOD("is_valid"), &ForgeSolid::is_valid);
	ClassDB::bind_method(D_METHOD("is_empty"), &ForgeSolid::is_empty);
	ClassDB::bind_method(D_METHOD("get_error"), &ForgeSolid::get_error);
	ClassDB::bind_method(D_METHOD("tri_count"), &ForgeSolid::tri_count);
	ClassDB::bind_method(D_METHOD("vert_count"), &ForgeSolid::vert_count);
	ClassDB::bind_method(D_METHOD("volume"), &ForgeSolid::volume);
	ClassDB::bind_method(D_METHOD("surface_area"), &ForgeSolid::surface_area);
	ClassDB::bind_method(D_METHOD("genus"), &ForgeSolid::genus);
	ClassDB::bind_method(D_METHOD("bounds"), &ForgeSolid::bounds);
	ClassDB::bind_method(D_METHOD("mass_properties", "density"), &ForgeSolid::mass_properties);
	ClassDB::bind_method(D_METHOD("mesh_arrays", "patch_deg", "group_colors"), &ForgeSolid::mesh_arrays, DEFVAL(PackedColorArray()));
	ClassDB::bind_method(D_METHOD("raw_mesh"), &ForgeSolid::raw_mesh);
	ClassDB::bind_method(D_METHOD("patches", "patch_deg"), &ForgeSolid::patches);
	ClassDB::bind_method(D_METHOD("patch_edges", "patch_deg"), &ForgeSolid::patch_edges);
	ClassDB::bind_method(D_METHOD("raycast", "from", "dir"), &ForgeSolid::raycast);
	ClassDB::bind_method(D_METHOD("convex_hulls", "max_hulls", "max_verts", "resolution", "time_ms"), &ForgeSolid::convex_hulls);
	ClassDB::bind_method(D_METHOD("to_stl"), &ForgeSolid::to_stl);
	ClassDB::bind_method(D_METHOD("pack_mesh"), &ForgeSolid::pack_mesh);
	ClassDB::bind_method(D_METHOD("content_hash"), &ForgeSolid::content_hash);
}

} // namespace godot
