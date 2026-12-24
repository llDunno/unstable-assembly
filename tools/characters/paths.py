"""Shared paths of the character pipeline. Import with: sys.path.insert(0, <this folder>); import paths."""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))          # worktree root (contains game/ and tools/)
OUT = os.path.join(REPO, "game", "assets", "humans")   # processed game files


def _find_quaternius():
    """The raw packs live outside git, in <main checkout>/.tools/dl/quaternius. Override with QUATERNIUS=<dir>."""
    env = os.environ.get("QUATERNIUS")
    if env:
        return env
    p = REPO
    for _ in range(6):
        for cand in (os.path.join(p, ".tools", "dl", "quaternius"), os.path.join(p, "dl", "quaternius")):
            if os.path.isdir(cand):
                return cand
        p = os.path.dirname(p)
    raise RuntimeError("raw Quaternius packs not found; set QUATERNIUS")


QUAT = _find_quaternius()
BASE = os.path.join(QUAT, "x_universal-base-characters", "Universal Base Characters[Standard]")
BODY_DIR = os.path.join(BASE, "Base Characters", "Godot - UE")
HAIR_DIR = os.path.join(BASE, "Hairstyles", "Rigged to Head Bone", "glTF (Godot -Unreal)")
TEX_DIR = os.path.join(BASE, "Base Characters", "Textures")
UAL1 = os.path.join(QUAT, "x_universal-animation-library", "Universal Animation Library[Standard]", "Unreal-Godot", "UAL1_Standard.glb")
UAL2 = os.path.join(QUAT, "x_universal-animation-library-2", "Universal Animation Library 2[Standard]", "Unreal-Godot", "UAL2_Standard.glb")

SEXES = {"m": "Superhero_Male_FullBody.gltf", "f": "Superhero_Female_FullBody.gltf"}
