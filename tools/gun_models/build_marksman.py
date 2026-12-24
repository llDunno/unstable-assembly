import os, sys, runpy
os.environ['GUN_VARIANT'] = 'marksman'
runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'build_rifle.py'))
