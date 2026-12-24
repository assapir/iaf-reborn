extends RefCounted
## Ours, the F-15C Baz's display, radar, radio, IFF and navigation controls in its 3D cockpit (f15c_controls.json rows
## whose system begins "f15c_"; modern-iaf/docs/research/f15baz.md §11.5): each one's position from the system behind it
## and the system set from its position. The logic is the systems' own (IafUfc.panel, f15_iff_switch, radar.gd, ews.gd).

const Radar := preload("res://shared/weapons/radar.gd")
## The steering mode knob's positions NAV, TCN, ILS/NAV, ILS/TCN as cockpit.gd's hsi_mode.
const STEER := [4, 0, 3, 1]
## The radar panel's EL SCAN bars and AZ SCAN half widths (deg) by position, the knobs' three marks from the least.
const BARS := [1, 2, 4]
const AZ := [10, 30, 60]


## System `name`'s state as its control's position (`now` its own); NAN: it keeps its own.
static func state(tv: Object, name: String, now: float) -> float:
	var c = tv.get("cockpit")
	if c == null or c.ufc == null or c.displays.is_empty():
		return NAN
	name = name.trim_prefix("f15c_")
	var p := int(c.ufc.panel(name.trim_suffix("_slide")))
	if p >= 0:
		return p / 19.0 if name.ends_with("_slide") else float(p)
	if name.begins_with("iff_"):
		return float(c.ufc.f15_iff_state(name.trim_prefix("iff_")))
	var real: Dictionary = c.radar.get("real", {})
	match name:
		"steer":
			return float(STEER.find(4 if c.hsi_mode == 2 else c.hsi_mode))
		"hsi_hdg":
			return c.hsi_hdg / 360.0
		"hsi_crs":
			return c.hsi_crs / 360.0
		"brt":
			return float(c.ufc.comms_state().brt)
		"aai":
			return NAN if tv.weapons.ews == null else (maxf(now, 1.0) if tv.weapons.ews.aiff else 0.0)
		"rdr_range":
			return clampf(float(c.radar.get("idx", 2)) - 2.0, 0.0, 4.0)
		"rdr_el":
			return float(maxi(BARS.find(int(real.bars)), 0)) if real.has("bars") and _searching(c) == 4 else NAN
		"rdr_az":
			return float(maxi(AZ.find(int(real.half)), 0)) if real.has("half") and _searching(c) == 4 else NAN
		"rdr_frame":
			var n: PackedInt64Array = real.get("cntl", PackedInt64Array())
			return minf(float(n[6]), 2.0) if n.size() > 6 else NAN
		"rdr_mode":
			var m := _searching(c)
			return NAN if m < 0 else (2.0 if bool(real.get("vsr", false)) else float(m - 4))
	return NAN


## The radar's search mode (4 RWS, 5 TWS), -1 in another one.
static func _searching(c: Object) -> int:
	var m := int(c.radar.get("mode", 0))
	return m if m in [4, 5] and not c.radar.get("real", {}).is_empty() else -1


## Control of system `name` moved to `v`.
static func put(tv: Object, name: String, v: float) -> void:
	var c = tv.get("cockpit")
	if c == null or c.ufc == null or c.displays.is_empty():
		return
	name = name.trim_prefix("f15c_")
	var at := roundi(v)
	if name.begins_with("key_"):  # a key of the up-front control display: command 250 with its number
		if at > 0:
			tv._press([250, int(name.trim_prefix("key_")), 0])
		return
	if name.ends_with("_slide"):
		c.ufc.set_panel(name.trim_suffix("_slide"), roundi(v * 19.0))
		return
	if name.begins_with("iff_"):
		c.ufc.f15_iff_switch(name.trim_prefix("iff_"), at)
		return
	if c.ufc.set_panel(name, at):
		return
	match name:
		"steer":
			c.hsi_mode = STEER[clampi(at, 0, 3)]
		"adi":  # the ADI master mode: the N key's
			if at > 0:
				tv._press([98, 0, 0])
		"vi":
			if at > 0:
				vi(tv)
		"hsi_hdg":
			c.hsi_hdg = fposmod(v * 360.0, 360.0)
		"hsi_crs":
			c.hsi_crs = fposmod(v * 360.0, 360.0)
		"cm_push":  # the countermeasures program, the CMS forward
			if at > 0 and tv.weapons.ews != null:
				tv._press([261, 0, 0])
		"brt":
			c.ufc.set_level("brt", v)
		"dsply":
			tv.cockpit_3d.ufcd_lit(at > 0)
		"aai":
			if tv.weapons.ews != null:
				tv.weapons.ews.aiff = at > 0
		_:
			if name.begins_with("rdr_"):
				_radar(tv.weapons, c, name, at)


## The VI master mode in, from any mode, and out to the A/A mode it is one of.
static func vi(tv: Object) -> void:
	var c = tv.cockpit
	c.hud_vi = not c.hud_vi
	if c.hud_vi and int(c.mpd.state(0).master) != 1:
		tv._press([62, 0, 0])


## A radar panel knob: the radar stepped by its own keys' events until it is at the knob's position.
static func _radar(w: Object, c: Object, name: String, at: int) -> void:
	var r = w.radar
	var step := func(ev: int, arg, reached: Callable) -> void:
		for k in 6:
			if reached.call():
				return
			w.radar_event(ev, arg)
	match name:
		"rdr_range":
			var d: int = at + 2 - int(c.radar.get("idx", 2))
			for k in absi(d):
				w.radar_event(0x21 if d > 0 else 0x22)
		"rdr_el":
			step.call(Radar.EV_BARS, null, func() -> bool: return int(r.real.get("bars", 0)) == BARS[clampi(at, 0, 2)])
		"rdr_az":
			step.call(Radar.EV_AZIMUTH, null, func() -> bool: return int(r.real.get("half", 0)) == AZ[clampi(at, 0, 2)])
		"rdr_frame":
			step.call(Radar.EV_CNTL, 18, func() -> bool: return int(Array(r.real.get("cntl", range(7)))[6]) == at)
		"rdr_mode":
			step.call(
				Radar.EV_SUBMODE,
				null,
				func() -> bool: return not r.mode in [4, 5] or (2 if r.real.vsr else r.mode - 4) == at
			)
