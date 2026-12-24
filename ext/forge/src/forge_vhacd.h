#pragma once
#include "forge_mesh.h"
namespace forge {
// Convex decomposition with V-HACD under a wall-clock budget. Returns false on failure or time-out.
bool decompose(const TriMesh &m, int max_hulls, int max_verts, int resolution, int time_ms, std::vector<std::vector<V3>> &out);
} // namespace forge
