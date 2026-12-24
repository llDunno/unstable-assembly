// V-HACD (BSD-3, Khaled Mamou) wrapper. The header-only implementation is compiled here once.
#define ENABLE_VHACD_IMPLEMENTATION 1
#include "VHACD.h"
#include "forge_vhacd.h"
#include <chrono>
#include <thread>

namespace forge {
bool decompose(const TriMesh &m, int max_hulls, int max_verts, int resolution, int time_ms, std::vector<std::vector<V3>> &out) {
	out.clear();
	if (m.tris() == 0 || m.tris() > 200000) return false;
	std::vector<double> pts; pts.reserve(m.v.size() * 3);
	for (auto &p : m.v) { pts.push_back(p.x); pts.push_back(p.y); pts.push_back(p.z); }
	VHACD::IVHACD::Parameters prm;
	prm.m_maxConvexHulls = (uint32_t)max_hulls;
	prm.m_resolution = (uint32_t)resolution;
	prm.m_maxNumVerticesPerCH = (uint32_t)max_verts;
	prm.m_asyncACD = true;
	prm.m_minimumVolumePercentErrorAllowed = 2.0;
	prm.m_maxRecursionDepth = 8;
	prm.m_shrinkWrap = true;
	prm.m_findBestPlane = false;
	VHACD::IVHACD *iface = VHACD::CreateVHACD_ASYNC();
	bool started = iface->Compute(pts.data(), (uint32_t)m.v.size(), m.t.data(), (uint32_t)m.tris(), prm);
	if (!started) { iface->Release(); return false; }
	auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(time_ms);
	bool timeout = false;
	while (!iface->IsReady()) {
		if (std::chrono::steady_clock::now() > deadline) { iface->Cancel(); timeout = true; break; }
		std::this_thread::sleep_for(std::chrono::milliseconds(2));
	}
	if (timeout) {
		while (!iface->IsReady()) std::this_thread::sleep_for(std::chrono::milliseconds(2));
		iface->Release();
		return false;
	}
	uint32_t n = iface->GetNConvexHulls();
	for (uint32_t i = 0; i < n; i++) {
		VHACD::IVHACD::ConvexHull ch;
		iface->GetConvexHull(i, ch);
		std::vector<V3> hp;
		for (auto &p : ch.m_points) hp.push_back(V3(p.mX, p.mY, p.mZ));
		if (hp.size() >= 4) out.push_back(std::move(hp));
	}
	iface->Release();
	return !out.empty();
}
} // namespace forge
