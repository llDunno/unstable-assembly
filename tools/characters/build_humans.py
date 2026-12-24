"""Builds the processed human bodies, eyes, hair and garments for the game from the raw Quaternius pack (CC0).
Run (no window):
    .tools/blender/blender-4.5.18-windows-x64/blender.exe -b -P tools/characters/build_humans.py -- [--sex m|f] [--skip-hair] [--garments-only] [--hair-only]

Outputs (all under game/assets/humans/, see tools/characters/README.md):
    body_<m|f>.glb            skeleton (65 Quaternius bones + handslot_l/r + wp_<point>), body mesh in three levels of detail
                              (body_lod0..2), each split into one surface per REGION, plus eyes_lod0/1 and brows_lod0/1.
                              Every body mesh has a morph target "plain" (the less muscular shape).
    hair_<style>_<m|f>.glb    hair meshes rigged to the Head bone
    garments/<id>_<m|f>.glb   one glb per garment and body, made from tools/characters/garments/<id>.json (meshes lod0..2)
Nothing here touches the raw packs.
"""
import bpy, bmesh, sys, os, math, json
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import paths
import humanlib as H

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
only_sex = argv[argv.index("--sex") + 1] if "--sex" in argv else None
skip_hair = "--skip-hair" in argv
only_garments = "--garments-only" in argv
only_hair = "--hair-only" in argv

for sex in ("m", "f"):
    if only_sex and sex != only_sex:
        continue
    print("=== building", sex)
    if only_hair:
        import hairlib
        hairlib.build_hair_styles(sex)
        for style in H.HAIR[sex]:
            H.build_hair(style, sex)
        continue
    H.build_sex(sex, skip_hair=skip_hair, garments_only=only_garments)
print("DONE")
