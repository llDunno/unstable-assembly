#pragma once
// ForgeSolid: a closed triangle-mesh solid (Manifold) with the operations the Forge recipe needs.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/aabb.hpp>
#include <manifold/manifold.h>

namespace godot {

class ForgeSolid : public RefCounted {
	GDCLASS(ForgeSolid, RefCounted)
public:
	manifold::Manifold m;
	String err;

	static Ref<ForgeSolid> wrap(const manifold::Manifold &p_m, const String &p_err = String());
	static Ref<ForgeSolid> fail(const String &p_err);

	// budgets: a deadline for all kernel work on the calling thread
	static void begin_budget(int p_ms);
	static void end_budget();

	// constructors
	static Ref<ForgeSolid> box(Vector3 p_size, bool p_center);
	static Ref<ForgeSolid> cylinder(double p_height, double p_r_low, double p_r_high, int p_segments, bool p_center);
	static Ref<ForgeSolid> sphere(double p_radius, int p_segments);
	static Ref<ForgeSolid> extrude(const Array &p_contours, double p_height, int p_divisions, double p_twist_deg, Vector2 p_scale_top);
	static Ref<ForgeSolid> revolve(const Array &p_contours, int p_segments, double p_degrees);
	static Ref<ForgeSolid> from_mesh(const PackedVector3Array &p_vertices, const PackedInt32Array &p_indices);
	static Ref<ForgeSolid> hull_points(const PackedVector3Array &p_points);
	static Ref<ForgeSolid> unite_all(const Array &p_solids);

	// operations
	Ref<ForgeSolid> transformed(const Transform3D &p_xf) const;
	Ref<ForgeSolid> mirrored(Vector3 p_normal) const;
	Ref<ForgeSolid> unite(const Ref<ForgeSolid> &p_o) const;
	Ref<ForgeSolid> subtract(const Ref<ForgeSolid> &p_o) const;
	Ref<ForgeSolid> intersect(const Ref<ForgeSolid> &p_o) const;
	Ref<ForgeSolid> hull() const;
	Ref<ForgeSolid> minkowski_sum(const Ref<ForgeSolid> &p_o) const;
	Ref<ForgeSolid> minkowski_diff(const Ref<ForgeSolid> &p_o) const;
	Ref<ForgeSolid> trim_by_plane(Vector3 p_normal, double p_offset) const;
	Ref<ForgeSolid> simplified(double p_tolerance) const;
	Ref<ForgeSolid> decimated(int p_max_tris) const;
	Ref<ForgeSolid> refined(int p_n) const;
	Array slice(double p_height) const;
	Array project() const;

	// queries
	bool is_valid() const;
	bool is_empty() const;
	String get_error() const { return err; }
	int tri_count() const;
	int vert_count() const;
	double volume() const;
	double surface_area() const;
	int genus() const;
	AABB bounds() const;
	Dictionary mass_properties(double p_density) const;
	Dictionary mesh_arrays(double p_patch_deg, const PackedColorArray &p_group_colors) const;
	Dictionary raw_mesh() const;
	Dictionary patches(double p_patch_deg) const;
	Array patch_edges(double p_patch_deg) const;
	Dictionary raycast(Vector3 p_from, Vector3 p_dir) const;
	Array convex_hulls(int p_max_hulls, int p_max_verts, int p_resolution, int p_time_ms) const;
	PackedByteArray to_stl() const;
	PackedByteArray pack_mesh() const;
	static Dictionary unpack_mesh(const PackedByteArray &p_bytes, double p_patch_deg, const PackedColorArray &p_group_colors);
	static Ref<ForgeSolid> from_packed(const PackedByteArray &p_bytes);
	int64_t content_hash() const;

protected:
	static void _bind_methods();
};

} // namespace godot
