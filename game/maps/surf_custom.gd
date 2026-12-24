extends SurfBase
class_name SurfCustom
## OWNER S. A course from the ramp editor: the program in SLab.active (set by the Sandbox lab's "test run"), or a saved course
## named by the server option surf_course (a file in user://surf_courses/), or the newest saved course, or a demo chute.
## Clients that join receive the course from the server (SurfMsg.COURSE).
func title() -> String: return "Custom Course"
func description() -> String: return "Slipstream on a course built in the Sandbox ramp editor."
func level() -> String: return "custom"
func accent() -> Color: return Color(0.55, 0.9, 0.5)

func course() -> SCourse:
	if Net.is_remote_client(): return _placeholder()
	var prog: Dictionary = SLab.active
	if prog.is_empty():
		var name := str(Config.sv("surf_course", ""))
		var files := SLab.list_files()
		if name != "":
			for f in files: if f.get_file().get_basename() == name.validate_filename().replace(" ", "_"): prog = SLab.load_file(f)
		elif not files.is_empty(): prog = SLab.load_file(files[files.size() - 1])
	if prog.is_empty(): prog = SLab.demo()
	SLab.active = prog
	var c := SLab.build(prog)
	if c == null: c = SLab.build(SLab.demo())
	c.accent = accent()
	return c

func _placeholder() -> SCourse:
	var c := SLab.build(SLab.demo())
	c.accent = accent()
	return c

func build_decor(parent: Node3D) -> void:
	if not Net.is_remote_client(): super(parent)   # remote clients build it when the server sends the course
