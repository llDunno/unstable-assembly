#pragma once
// Plain triangle-mesh helpers shared by the Forge sources (no Godot types, so they are easy to test).
#include <cmath>
#include <cstdint>
#include <vector>
#include <array>

namespace forge {
struct V3 {
	double x = 0, y = 0, z = 0;
	V3() {}
	V3(double a, double b, double c) : x(a), y(b), z(c) {}
	V3 operator+(const V3 &o) const { return V3(x + o.x, y + o.y, z + o.z); }
	V3 operator-(const V3 &o) const { return V3(x - o.x, y - o.y, z - o.z); }
	V3 operator*(double s) const { return V3(x * s, y * s, z * s); }
	double dot(const V3 &o) const { return x * o.x + y * o.y + z * o.z; }
	V3 cross(const V3 &o) const { return V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x); }
	double len() const { return std::sqrt(dot(*this)); }
	V3 norm() const { double l = len(); return l > 1e-300 ? *this * (1.0 / l) : V3(0, 0, 1); }
};

struct TriMesh {
	std::vector<V3> v;
	std::vector<uint32_t> t; // 3 per triangle
	size_t tris() const { return t.size() / 3; }
};

// Connected patches: neighbours join when the dihedral angle is below patch_deg.
struct Patches {
	std::vector<int> tri_group; // per triangle
	int count = 0;
	std::vector<V3> normal, center;
	std::vector<double> area, offset;
	std::vector<bool> planar;
};

Patches build_patches(const TriMesh &m, double patch_deg);
} // namespace forge
