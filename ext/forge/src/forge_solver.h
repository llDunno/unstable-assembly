#pragma once
// ForgeSolver: 2D sketch constraint solver. See forge_solver.cpp.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>

namespace godot {
class ForgeSolver : public RefCounted {
	GDCLASS(ForgeSolver, RefCounted)
public:
	enum Type {
		COINCIDENT, POINT_ON_LINE, POINT_ON_CIRCLE, HORIZONTAL, VERTICAL, PARALLEL, PERPENDICULAR, EQUAL_LENGTH,
		EQUAL_SLOTS, DISTANCE, HDIST, VDIST, VALUE, ANGLE, ANGLE_X, SYMMETRIC, MIDPOINT, TANGENT_LINE_CIRCLE,
		TANGENT_CIRCLES, POINT_LINE_DIST, ARC_ENDS, TYPE_COUNT
	};
	Dictionary solve(const PackedFloat64Array &p_u, const Array &p_constraints, const Array &p_drags, int p_max_ms) const;
protected:
	static void _bind_methods();
};
} // namespace godot
VARIANT_ENUM_CAST(ForgeSolver::Type);
