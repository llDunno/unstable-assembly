class_name PixelBuffer
extends RefCounted
## The picture of one pixel screen: a small grid of 16 colours. Drawing, a text font, and the compact packets that carry
## it over the network (a full picture as nibbles, or only the runs of pixels that changed since the last send).
const PALETTE: Array[Color] = [
	Color("101018"), Color("1b2a5c"), Color("6b2a6b"), Color("12703c"), Color("8a4b2a"), Color("4a4f5c"), Color("b8bcc8"), Color("f5f5f0"),
	Color("e8383d"), Color("f58a1f"), Color("fbd733"), Color("6fd43a"), Color("3fb7f2"), Color("6f6ff0"), Color("f26aa8"), Color("f7c9a0")]
const NAMES := ["black", "navy", "plum", "green", "brown", "slate", "silver", "white", "red", "orange", "yellow", "lime", "sky", "indigo", "pink", "peach"]
const MAX_RUN := 255
const GAP := 3                 ## unchanged pixels between two changed runs that are still sent as one run

var w := 32
var h := 32
var px := PackedByteArray()
var dirty := true
var drawn := false             ## a chip has drawn on it (until then it shows the idle card)

func _init(width := 32, height := 32) -> void:
	w = width; h = height
	px.resize(w * h)
	idle()

## The card of a screen nobody drives yet.
func idle() -> void:
	px.fill(0)
	drawn = false
	frame(0, 0, w, h, 5)
	var cx := w / 2
	text(cx - PixelFont.text_width("NO") / 2, h / 2 - 7, "NO", 6)
	text(cx - PixelFont.text_width("SIGNAL") / 2, h / 2 - 1, "SIGNAL", 6)
	for i in range(4, w - 4, 2): px[(h - 6) * w + i] = 1
	dirty = true
	drawn = false

func inside(x: int, y: int) -> bool: return x >= 0 and y >= 0 and x < w and y < h

func clear(c: int) -> void:
	px.fill(c & 15); dirty = true; drawn = true

func set_px(x: int, y: int, c: int) -> void:
	if inside(x, y): px[y * w + x] = c & 15
	dirty = true; drawn = true

func get_px(x: int, y: int) -> int: return px[y * w + x] if inside(x, y) else 0

## Filled rectangle, clipped to the screen. Returns the pixels written.
func rect(x: int, y: int, rw: int, rh: int, c: int) -> int:
	var x0 := maxi(x, 0); var y0 := maxi(y, 0); var x1 := mini(x + rw, w); var y1 := mini(y + rh, h)
	if x1 <= x0 or y1 <= y0: return 0
	var col := c & 15
	for yy in range(y0, y1):
		var o := yy * w
		for xx in range(x0, x1): px[o + xx] = col
	dirty = true; drawn = true
	return (x1 - x0) * (y1 - y0)

func frame(x: int, y: int, fw: int, fh: int, c: int) -> void:
	rect(x, y, fw, 1, c); rect(x, y + fh - 1, fw, 1, c); rect(x, y, 1, fh, c); rect(x + fw - 1, y, 1, fh, c)

func line(x0: int, y0: int, x1: int, y1: int, c: int) -> int:
	var dx := absi(x1 - x0); var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1; var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var n := 0
	while n < 512:
		if inside(x0, y0): px[y0 * w + x0] = c & 15
		n += 1
		if x0 == x1 and y0 == y1: break
		var e2 := 2 * err
		if e2 >= dy: err += dy; x0 += sx
		if e2 <= dx: err += dx; y0 += sy
	dirty = true; drawn = true
	return n

func disc(cx: int, cy: int, r: int, c: int) -> int:
	var n := 0
	var rr := mini(r, 64)
	for yy in range(-rr, rr + 1):
		for xx in range(-rr, rr + 1):
			if xx * xx + yy * yy <= rr * rr + rr:
				if inside(cx + xx, cy + yy): px[(cy + yy) * w + cx + xx] = c & 15
				n += 1
	dirty = true; drawn = true
	return n

## Draws text with the 3x5 font; returns the width in pixels.
func text(x: int, y: int, s: String, c: int) -> int:
	var col := c & 15
	var cx := x
	for i in mini(s.length(), 64):
		var g := PixelFont.glyph(s[i])
		for r in PixelFont.H:
			var row := g[r]
			if row == 0: continue
			for k in 3:
				if row & (4 >> k) != 0 and inside(cx + k, y + r): px[(y + r) * w + cx + k] = col
		cx += PixelFont.ADVANCE
	dirty = true; drawn = true
	return maxi(0, cx - x - 1)

## Draws a picture: `rows` is width*height characters, row after row. "0".."9" and "a".."f" are colours, any other character
## (a dot, a space) is transparent. Returns the pixels it looked at.
func image(x: int, y: int, iw: int, rows: String) -> int:
	if iw < 1: return 0
	var n := mini(rows.length(), 4096)
	for i in n:
		var ch := rows.unicode_at(i)
		var c := -1
		if ch >= 48 and ch <= 57: c = ch - 48
		elif ch >= 97 and ch <= 102: c = ch - 87
		elif ch >= 65 and ch <= 70: c = ch - 55
		if c < 0: continue
		var xx := x + i % iw; var yy := y + i / iw
		if inside(xx, yy): px[yy * w + xx] = c
	dirty = true; drawn = true
	return n

# --- packets ---------------------------------------------------------------------------------------
## Two pixels to a byte.
func pack_full() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize((px.size() + 1) / 2)
	for i in out.size():
		out[i] = px[i * 2] | ((px[i * 2 + 1] << 4) if i * 2 + 1 < px.size() else 0)
	return out

func load_full(bytes: PackedByteArray) -> bool:
	if bytes.size() != (px.size() + 1) / 2: return false
	for i in bytes.size():
		px[i * 2] = bytes[i] & 15
		if i * 2 + 1 < px.size(): px[i * 2 + 1] = bytes[i] >> 4
	dirty = true; drawn = true
	return true

## The runs of pixels that differ from `old` (same size): per run a u16 position, a u8 length, then that many colours.
## Empty when nothing changed.
func delta_from(old: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	var n := px.size()
	var i := 0
	while i < n:
		if px[i] == old[i]: i += 1; continue
		var start := i
		var last := i
		var j := i + 1
		while j < n and j - last <= GAP and j - start < MAX_RUN:
			if px[j] != old[j]: last = j
			j += 1
		var len := last - start + 1
		out.append(start & 255); out.append(start >> 8); out.append(len)
		for k in len: out.append(px[start + k])
		i = start + len
	return out

## Applies a packet made by delta_from. False for a damaged one (nothing is applied past the damage).
func apply_delta(bytes: PackedByteArray) -> bool:
	var i := 0
	while i < bytes.size():
		if i + 3 > bytes.size(): return false
		var start: int = bytes[i] | (bytes[i + 1] << 8)
		var len: int = bytes[i + 2]
		i += 3
		if len == 0 or i + len > bytes.size() or start + len > px.size(): return false
		for k in len: px[start + k] = bytes[i + k] & 15
		i += len
	dirty = true; drawn = true
	return true
