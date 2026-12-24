// ForgeSolver: a small 2D sketch constraint solver (our own code, no external solver library).
// Unknowns are one flat vector u (point x,y pairs and radii). A constraint is {type, slots[], value}; the slots
// are indices into u (see the layout comment per type). Damped Gauss-Newton (Levenberg-Marquardt) with a
// numeric Jacobian. Rank analysis of the Jacobian gives the degrees of freedom, which slots are still free,
// and which constraints are redundant or conflicting.
#include "forge_solver.h"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <vector>
#include <array>

using namespace godot;

namespace {
constexpr int MAX_SLOTS = 600, MAX_CONS = 800;
const double PI = 3.14159265358979323846;

struct Con { int type; int n; int s[8]; double v; };

int nres(int t) {
	switch (t) {
		case ForgeSolver::COINCIDENT: case ForgeSolver::SYMMETRIC: case ForgeSolver::MIDPOINT: return 2;
		default: return 1;
	}
}
int nslots(int t) {
	switch (t) {
		case ForgeSolver::COINCIDENT: case ForgeSolver::HORIZONTAL: case ForgeSolver::VERTICAL: case ForgeSolver::DISTANCE:
		case ForgeSolver::HDIST: case ForgeSolver::VDIST: case ForgeSolver::ANGLE_X: return 4;
		case ForgeSolver::EQUAL_SLOTS: return 2;
		case ForgeSolver::VALUE: return 1;
		case ForgeSolver::POINT_ON_LINE: case ForgeSolver::MIDPOINT: case ForgeSolver::TANGENT_CIRCLES: case ForgeSolver::POINT_LINE_DIST: case ForgeSolver::ARC_ENDS: return 6;
		case ForgeSolver::POINT_ON_CIRCLE: return 5;
		case ForgeSolver::TANGENT_LINE_CIRCLE: return 7;
		case ForgeSolver::PARALLEL: case ForgeSolver::PERPENDICULAR: case ForgeSolver::EQUAL_LENGTH: case ForgeSolver::ANGLE: case ForgeSolver::SYMMETRIC: return 8;
	}
	return 0;
}

double wrap_pi(double a) { while (a > PI) a -= 2 * PI; while (a < -PI) a += 2 * PI; return a; }

void eval(const Con &c, const std::vector<double> &u, double *r) {
	const int *s = c.s;
	auto U = [&](int i) { return u[(size_t)s[i]]; };
	auto line_dir = [&](int o, double &dx, double &dy, double &l) { dx = U(o + 2) - U(o); dy = U(o + 3) - U(o + 1); l = std::max(std::hypot(dx, dy), 1e-9); };
	switch (c.type) {
		case ForgeSolver::COINCIDENT: r[0] = U(0) - U(2); r[1] = U(1) - U(3); break;
		case ForgeSolver::POINT_ON_LINE: { // p(0,1) a(2,3) b(4,5)
			double dx = U(4) - U(2), dy = U(5) - U(3), l = std::max(std::hypot(dx, dy), 1e-9);
			r[0] = ((U(0) - U(2)) * dy - (U(1) - U(3)) * dx) / l; break; }
		case ForgeSolver::POINT_ON_CIRCLE: r[0] = std::hypot(U(0) - U(2), U(1) - U(3)) - U(4); break; // p, center, radius
		case ForgeSolver::HORIZONTAL: r[0] = U(1) - U(3); break; // a(0,1) b(2,3)
		case ForgeSolver::VERTICAL: r[0] = U(0) - U(2); break;
		case ForgeSolver::PARALLEL: { double ax, ay, al, bx, by, bl; line_dir(0, ax, ay, al); line_dir(4, bx, by, bl); r[0] = (ax * by - ay * bx) / (al * bl); break; }
		case ForgeSolver::PERPENDICULAR: { double ax, ay, al, bx, by, bl; line_dir(0, ax, ay, al); line_dir(4, bx, by, bl); r[0] = (ax * bx + ay * by) / (al * bl); break; }
		case ForgeSolver::EQUAL_LENGTH: { double ax, ay, al, bx, by, bl; line_dir(0, ax, ay, al); line_dir(4, bx, by, bl); r[0] = al - bl; break; }
		case ForgeSolver::EQUAL_SLOTS: r[0] = U(0) - U(1); break;
		case ForgeSolver::DISTANCE: r[0] = std::hypot(U(2) - U(0), U(3) - U(1)) - c.v; break;
		case ForgeSolver::HDIST: r[0] = (U(2) - U(0)) - c.v; break;
		case ForgeSolver::VDIST: r[0] = (U(3) - U(1)) - c.v; break;
		case ForgeSolver::VALUE: r[0] = U(0) - c.v; break;
		case ForgeSolver::ANGLE: { double ax, ay, al, bx, by, bl; line_dir(0, ax, ay, al); line_dir(4, bx, by, bl);
			r[0] = wrap_pi(std::atan2(ax * by - ay * bx, ax * bx + ay * by) - c.v * PI / 180.0); break; }
		case ForgeSolver::ANGLE_X: r[0] = wrap_pi(std::atan2(U(3) - U(1), U(2) - U(0)) - c.v * PI / 180.0); break;
		case ForgeSolver::SYMMETRIC: { // p(0,1) q(2,3) about line a(4,5) b(6,7)
			double dx = U(6) - U(4), dy = U(7) - U(5), l = std::max(std::hypot(dx, dy), 1e-9);
			double mx = (U(0) + U(2)) * 0.5, my = (U(1) + U(3)) * 0.5;
			r[0] = ((mx - U(4)) * dy - (my - U(5)) * dx) / l;
			r[1] = ((U(2) - U(0)) * dx + (U(3) - U(1)) * dy) / l; break; }
		case ForgeSolver::MIDPOINT: r[0] = U(0) - (U(2) + U(4)) * 0.5; r[1] = U(1) - (U(3) + U(5)) * 0.5; break; // p a b
		case ForgeSolver::TANGENT_LINE_CIRCLE: { // a(0,1) b(2,3) center(4,5) r(6)
			double dx = U(2) - U(0), dy = U(3) - U(1), l = std::max(std::hypot(dx, dy), 1e-9);
			r[0] = std::fabs(((U(4) - U(0)) * dy - (U(5) - U(1)) * dx) / l) - U(6); break; }
		case ForgeSolver::TANGENT_CIRCLES: { // c1(0,1) r1(2) c2(3,4) r2(5)
			double d = std::hypot(U(3) - U(0), U(4) - U(1));
			r[0] = c.v > 0.5 ? d - std::fabs(U(2) - U(5)) : d - (U(2) + U(5)); break; }
		case ForgeSolver::POINT_LINE_DIST: { // p(0,1) a(2,3) b(4,5)
			double dx = U(4) - U(2), dy = U(5) - U(3), l = std::max(std::hypot(dx, dy), 1e-9);
			r[0] = std::fabs(((U(0) - U(2)) * dy - (U(1) - U(3)) * dx) / l) - c.v; break; }
		case ForgeSolver::ARC_ENDS: r[0] = std::hypot(U(2) - U(0), U(3) - U(1)) - std::hypot(U(4) - U(0), U(5) - U(1)); break; // center(0,1) start(2,3) end(4,5)
	}
}

struct Sys {
	std::vector<Con> cons; std::vector<std::array<double, 3>> drags; // slot, target, weight
	int n = 0, m = 0;
	std::vector<int> row0; // first residual row per constraint
	void residual(const std::vector<double> &u, std::vector<double> &r) const {
		r.assign((size_t)m, 0.0);
		for (size_t i = 0; i < cons.size(); i++) eval(cons[i], u, &r[(size_t)row0[i]]);
		size_t k = (size_t)row0.back();
		for (auto &d : drags) r[k++] = (u[(size_t)d[0]] - d[1]) * d[2];
	}
	void jacobian(const std::vector<double> &u, const std::vector<double> &r0, std::vector<double> &J) const {
		J.assign((size_t)m * (size_t)n, 0.0);
		std::vector<double> uu = u, rr;
		for (int j = 0; j < n; j++) {
			double h = 1e-7 * (1.0 + std::fabs(u[(size_t)j]));
			uu[(size_t)j] = u[(size_t)j] + h; residual(uu, rr);
			for (int i = 0; i < m; i++) J[(size_t)i * n + j] = (rr[(size_t)i] - r0[(size_t)i]) / h;
			uu[(size_t)j] = u[(size_t)j];
		}
	}
};

// solve (A) x = b for symmetric positive definite A (n x n) by Cholesky; false when not SPD
bool cholesky(std::vector<double> &A, std::vector<double> &b, int n) {
	for (int i = 0; i < n; i++) {
		for (int j = 0; j <= i; j++) {
			double s = A[(size_t)i * n + j];
			for (int k = 0; k < j; k++) s -= A[(size_t)i * n + k] * A[(size_t)j * n + k];
			if (i == j) { if (s <= 1e-18) return false; A[(size_t)i * n + i] = std::sqrt(s); }
			else A[(size_t)i * n + j] = s / A[(size_t)j * n + j];
		}
	}
	for (int i = 0; i < n; i++) { double s = b[(size_t)i]; for (int k = 0; k < i; k++) s -= A[(size_t)i * n + k] * b[(size_t)k]; b[(size_t)i] = s / A[(size_t)i * n + i]; }
	for (int i = n - 1; i >= 0; i--) { double s = b[(size_t)i]; for (int k = i + 1; k < n; k++) s -= A[(size_t)k * n + i] * b[(size_t)k]; b[(size_t)i] = s / A[(size_t)i * n + i]; }
	return true;
}
} // namespace

namespace godot {

Dictionary ForgeSolver::solve(const PackedFloat64Array &p_u, const Array &p_cons, const Array &p_drags, int p_max_ms) const {
	Dictionary out; out["ok"] = false;
	Sys sys;
	sys.n = (int)p_u.size();
	if (sys.n <= 0 || sys.n > MAX_SLOTS || p_cons.size() > MAX_CONS) { out["error"] = "sketch too large"; return out; }
	std::vector<double> u((size_t)sys.n);
	for (int i = 0; i < sys.n; i++) { u[(size_t)i] = p_u[i]; if (!std::isfinite(u[(size_t)i])) { out["error"] = "bad value"; return out; } }
	std::vector<int> con_index; // index into the caller's array
	for (int i = 0; i < p_cons.size(); i++) {
		Array a = p_cons[i];
		if (a.size() < 3) continue;
		Con c; c.type = (int)a[0];
		PackedInt32Array sl = a[1]; c.v = (double)a[2];
		if (c.type < 0 || c.type >= TYPE_COUNT || sl.size() != nslots(c.type) || !std::isfinite(c.v)) { out["error"] = "bad constraint " + itos(i); return out; }
		c.n = sl.size();
		for (int k = 0; k < c.n; k++) { if (sl[k] < 0 || sl[k] >= sys.n) { out["error"] = "bad slot"; return out; } c.s[k] = sl[k]; }
		sys.cons.push_back(c); con_index.push_back(i);
	}
	int m = 0;
	for (auto &c : sys.cons) { sys.row0.push_back(m); m += nres(c.type); }
	sys.row0.push_back(m);
	int ncon_rows = m;
	for (int i = 0; i < p_drags.size(); i++) {
		Array d = p_drags[i];
		if (d.size() < 2) continue;
		int s = (int)d[0]; double t = (double)d[1];
		if (s < 0 || s >= sys.n || !std::isfinite(t)) continue;
		sys.drags.push_back({(double)s, t, 0.05}); m++;
	}
	sys.m = m;
	auto t0 = std::chrono::steady_clock::now();
	std::vector<double> r, J, rn;
	sys.residual(u, r);
	double lambda = 1e-3;
	auto norm = [](const std::vector<double> &v, int cnt) { double s = 0; for (int i = 0; i < cnt; i++) s += v[(size_t)i] * v[(size_t)i]; return std::sqrt(s); };
	int it = 0;
	double cost = norm(r, m);
	for (; it < 120; it++) {
		if (norm(r, ncon_rows) < 1e-10 && (sys.drags.empty() || it > 3)) break;
		if (std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - t0).count() > std::clamp(p_max_ms, 5, 2000)) break;
		sys.jacobian(u, r, J);
		int n = sys.n;
		std::vector<double> A((size_t)n * n, 0.0), g((size_t)n, 0.0);
		for (int i = 0; i < m; i++) for (int a = 0; a < n; a++) { double ja = J[(size_t)i * n + a]; if (ja == 0.0) continue; g[(size_t)a] += ja * r[(size_t)i]; for (int b = 0; b <= a; b++) A[(size_t)a * n + b] += ja * J[(size_t)i * n + b]; }
		for (int a = 0; a < n; a++) for (int b = a + 1; b < n; b++) A[(size_t)a * n + b] = A[(size_t)b * n + a];
		bool improved = false;
		for (int tries = 0; tries < 12; tries++) {
			std::vector<double> M = A, d(g);
			for (int a = 0; a < n; a++) { M[(size_t)a * n + a] += lambda * (1.0 + A[(size_t)a * n + a]); d[(size_t)a] = -g[(size_t)a]; }
			if (!cholesky(M, d, n)) { lambda *= 10; continue; }
			std::vector<double> un = u; bool fin = true;
			for (int a = 0; a < n; a++) { un[(size_t)a] += d[(size_t)a]; if (!std::isfinite(un[(size_t)a])) fin = false; }
			if (!fin) { lambda *= 10; continue; }
			sys.residual(un, rn);
			double c2 = norm(rn, m);
			if (c2 < cost) { u = un; r = rn; cost = c2; lambda = std::max(lambda * 0.3, 1e-12); improved = true; break; }
			lambda *= 5;
		}
		if (!improved) break;
	}
	double res = norm(r, ncon_rows);
	bool converged = res < 1e-7;
	// rank analysis on the constraint rows only (drags excluded)
	int n = sys.n;
	std::vector<double> J2;
	{ Sys s2 = sys; s2.drags.clear(); s2.m = ncon_rows; std::vector<double> r2; s2.residual(u, r2); s2.jacobian(u, r2, J2); }
	// Gram-Schmidt over rows in constraint order to find redundant constraints and the rank
	std::vector<std::vector<double>> basis;
	PackedInt32Array redundant;
	for (size_t ci = 0; ci < sys.cons.size(); ci++) {
		bool all_dep = true;
		for (int k = 0; k < nres(sys.cons[ci].type); k++) {
			std::vector<double> row((size_t)n);
			double rn0 = 0;
			for (int j = 0; j < n; j++) { row[(size_t)j] = J2[(size_t)(sys.row0[ci] + k) * n + j]; rn0 += row[(size_t)j] * row[(size_t)j]; }
			rn0 = std::sqrt(rn0);
			if (rn0 < 1e-9) continue;
			for (auto &b : basis) { double dp = 0; for (int j = 0; j < n; j++) dp += row[(size_t)j] * b[(size_t)j]; for (int j = 0; j < n; j++) row[(size_t)j] -= dp * b[(size_t)j]; }
			double rem = 0; for (int j = 0; j < n; j++) rem += row[(size_t)j] * row[(size_t)j];
			rem = std::sqrt(rem);
			if (rem > 1e-6 * std::max(1.0, rn0)) { for (int j = 0; j < n; j++) row[(size_t)j] /= rem; basis.push_back(row); all_dep = false; }
		}
		if (all_dep) redundant.push_back(con_index[ci]);
	}
	int rank = (int)basis.size();
	// free slots: a slot is free when the null space (orthogonal complement of the basis) has weight on it
	PackedByteArray freeb; freeb.resize(n);
	for (int j = 0; j < n; j++) {
		double w = 1.0; for (auto &b : basis) w -= b[(size_t)j] * b[(size_t)j];
		freeb[j] = w > 1e-6 ? 1 : 0;
	}
	PackedInt32Array conflicts;
	if (!converged) for (size_t ci = 0; ci < sys.cons.size(); ci++) {
		double rr[2] = {0, 0}; eval(sys.cons[ci], u, rr);
		if (std::fabs(rr[0]) > 1e-5 || std::fabs(rr[1]) > 1e-5) conflicts.push_back(con_index[ci]);
	}
	PackedFloat64Array uo; uo.resize(n);
	for (int i = 0; i < n; i++) uo[i] = u[(size_t)i];
	out["ok"] = converged; out["residual"] = res; out["u"] = uo; out["dof"] = n - rank; out["free"] = freeb;
	out["redundant"] = redundant; out["conflicts"] = conflicts; out["iterations"] = it;
	return out;
}

void ForgeSolver::_bind_methods() {
	ClassDB::bind_method(D_METHOD("solve", "u", "constraints", "drags", "max_ms"), &ForgeSolver::solve, DEFVAL(Array()), DEFVAL(100));
	BIND_ENUM_CONSTANT(COINCIDENT); BIND_ENUM_CONSTANT(POINT_ON_LINE); BIND_ENUM_CONSTANT(POINT_ON_CIRCLE); BIND_ENUM_CONSTANT(HORIZONTAL);
	BIND_ENUM_CONSTANT(VERTICAL); BIND_ENUM_CONSTANT(PARALLEL); BIND_ENUM_CONSTANT(PERPENDICULAR); BIND_ENUM_CONSTANT(EQUAL_LENGTH);
	BIND_ENUM_CONSTANT(EQUAL_SLOTS); BIND_ENUM_CONSTANT(DISTANCE); BIND_ENUM_CONSTANT(HDIST); BIND_ENUM_CONSTANT(VDIST); BIND_ENUM_CONSTANT(VALUE);
	BIND_ENUM_CONSTANT(ANGLE); BIND_ENUM_CONSTANT(ANGLE_X); BIND_ENUM_CONSTANT(SYMMETRIC); BIND_ENUM_CONSTANT(MIDPOINT);
	BIND_ENUM_CONSTANT(TANGENT_LINE_CIRCLE); BIND_ENUM_CONSTANT(TANGENT_CIRCLES); BIND_ENUM_CONSTANT(POINT_LINE_DIST); BIND_ENUM_CONSTANT(ARC_ENDS);
}

} // namespace godot
