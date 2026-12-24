class_name BlueprintLibrary
extends RefCounted
## The blueprints saved on this computer: user://blueprints/<name>.byb (the blueprint) and <name>.png (its picture).
## A file in that folder shows up here, so a friend's file can simply be copied in.
const DIR := "user://blueprints"
var _cache := {}   ## slug -> {stamp, entry}

static func dir() -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	return DIR

static func slugify(s: String) -> String:
	var out := ""
	for c in s.strip_edges().to_lower():
		if c in "abcdefghijklmnopqrstuvwxyz0123456789_-": out += c
		elif c == " ": out += "_"
	return out.substr(0, 28)

func path_of(slug: String) -> String: return dir().path_join(slug + ".byb")

## Puts the blueprints that come with the game (StockBlueprints) into the folder once; a marker file keeps deleted ones from coming back.
## `into` is another folder (tests). Returns how many were written.
func seed_stock(into := "") -> int:
	var d := into if into != "" else dir()
	DirAccess.make_dir_recursive_absolute(d)
	var marker := d.path_join(".stock_v1")
	var done := {}   # slugs seeded before: a deleted one does not come back, a new stock one is added once
	if FileAccess.file_exists(marker):
		var lines := FileAccess.get_file_as_string(marker).split("\n", false)
		for line in lines: done[line.strip_edges()] = true
		if lines.size() > 0 and lines[0].strip_edges() == "stock blueprints were added once":
			# a library from before the zoo: the robots were seeded then (and may have been deleted since), only the new ones are added
			for e: Dictionary in StockBlueprints.all():
				if not str(e.slug).begins_with("zoo_"): done[str(e.slug)] = true
	var n := 0
	for e: Dictionary in StockBlueprints.all():
		var slug := str(e.slug)
		if done.has(slug): continue
		done[slug] = true
		var path := d.path_join(slug + ".byb")
		if FileAccess.file_exists(path): continue
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null: continue
		f.store_buffer(Blueprint.encode(e.bp)); f.close(); n += 1
	if n == 0 and FileAccess.file_exists(marker): return 0
	var m := FileAccess.open(marker, FileAccess.WRITE)
	if m != null:
		m.store_string("stock blueprints that were added once, one per line\n" + "\n".join(done.keys()) + "\n"); m.close()
	return n

## The player's own blueprints newest first, then the stock ones (StockBlueprints) newest first: [{slug, name, summary, author, size, thumb, stamp}].
func list() -> Array[Dictionary]:
	seed_stock()
	var out: Array[Dictionary] = []
	for f in DirAccess.get_files_at(dir()):
		if not f.ends_with(".byb"): continue
		var slug := f.get_basename()
		var path := path_of(slug)
		var stamp := FileAccess.get_modified_time(path)
		var cached: Variant = _cache.get(slug)
		if cached != null and cached.stamp == stamp:
			out.append(cached.entry); continue
		var bytes := FileAccess.get_file_as_bytes(path)
		var r := Blueprint.parse(bytes)
		var entry := {"slug": slug, "name": slug, "summary": "damaged file", "author": "", "size": bytes.size(), "stamp": stamp, "thumb": null}
		if r.ok:
			entry.name = str(r.bp.name) if str(r.bp.name) != "" else slug
			entry.summary = Blueprint.summary(r.bp); entry.author = r.bp.author
		var png := dir().path_join(slug + ".png")
		if FileAccess.file_exists(png):
			var img := Image.load_from_file(png)
			if img != null: entry["thumb"] = ImageTexture.create_from_image(img)
		_cache[slug] = {"stamp": stamp, "entry": entry}
		out.append(entry)
	order(out)
	return out

## Sorts entries ({slug, stamp, ...}) in place: the player's own newest first, the stock ones after them.
static func order(entries: Array) -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := StockBlueprints.is_stock_slug(str(a.slug)); var sb := StockBlueprints.is_stock_slug(str(b.slug))
		if sa != sb: return sb
		return int(a.stamp) > int(b.stamp))

func _free_slug(name: String) -> String:
	var base := slugify(name)
	if base == "": base = "blueprint"
	var slug := base
	var n := 2
	while FileAccess.file_exists(path_of(slug)):
		slug = "%s_%d" % [base, n]; n += 1
	return slug

## Saves bytes (already a valid blueprint) under a new name. Returns the slug, or "" on failure.
func save_bytes(bytes: PackedByteArray, name: String, picture: Image = null) -> String:
	var r := Blueprint.parse(bytes)
	if not r.ok: return ""
	r.bp["name"] = name.strip_edges().substr(0, 32)
	var slug := _free_slug(name)
	var f := FileAccess.open(path_of(slug), FileAccess.WRITE)
	if f == null: return ""
	f.store_buffer(Blueprint.encode(r.bp)); f.close()
	if picture != null: picture.save_png(dir().path_join(slug + ".png"))
	return slug

func load_bytes(slug: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path_of(slug)) if FileAccess.file_exists(path_of(slug)) else PackedByteArray()

func delete(slug: String) -> void:
	for ext in [".byb", ".png"]:
		var p := dir().path_join(slug + ext)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_cache.erase(slug)

func rename(slug: String, name: String) -> void:
	var r := Blueprint.parse(load_bytes(slug))
	if not r.ok: return
	r.bp["name"] = name.strip_edges().substr(0, 32)
	var f := FileAccess.open(path_of(slug), FileAccess.WRITE)
	if f: f.store_buffer(Blueprint.encode(r.bp))
