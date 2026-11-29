# aircraft_sound.nas
# Parses FlightGear XML sound configuration and computes active sound instances at camera position.

if (!contains(globals, "property_evaluator")) {
    io.load_nasal("Nasal/property_evaluator.nas", "property_evaluator");
}

var AircraftSound = {
    MAX_PROP: 5,
    SPEED_OF_SOUND: 343.3,
    EARTH_RADIUS_M: 6378137.0,

    # Loads the sound XML specified by /sim/sound/path (or an explicit path) into a property node.
    new: func(xml_path = nil) {
        var inst = { parents: [AircraftSound] };
        inst.sound_root = nil;
        inst.fx_node = nil;
        inst._states = {};
        inst._prev_time = nil;

        var sound_path = xml_path ?? getprop("/sim/sound/path");
        if (sound_path != nil and sound_path != "") {
            inst.sound_root = io.read_properties(sound_path);
            if (inst.sound_root == nil) {
                var fg_root = getprop("/sim/fg-root");
                if (fg_root != nil) {
                    inst.sound_root = io.read_properties(fg_root ~ "/" ~ sound_path);
                }
            }
            if (inst.sound_root == nil) {
                var ac_dir = getprop("/sim/aircraft-dir");
                if (ac_dir != nil) {
                    inst.sound_root = io.read_properties(ac_dir ~ "/" ~ sound_path);
                }
            }
            if (inst.sound_root != nil) {
                inst.fx_node = inst.sound_root.getNode("fx");
            }
        }

        return inst;
    },

    # Applies the sound <type> shaping function matching xmlsound.cxx.
    _applySoundFn: func(type_str, v) {
        if (type_str == "inv") {
            return v == 0 ? 1e99 : 1.0 / v;
        } elsif (type_str == "abs") {
            return v >= 0 ? v : -v;
        } elsif (type_str == "sqrt") {
            return math.sqrt(math.abs(v));
        } elsif (type_str == "log") {
            return math.log10(math.abs(v) + 1e-9);
        } elsif (type_str == "ln") {
            return math.ln(math.abs(v) + 1e-9);
        }
        return v;
    },

    # Evaluates a <volume> or <pitch> block's value source (first child node).
    _evalBlockValue: func(block, state, expr_active) {
        var children = block.getChildren();
        if (size(children) == 0) return { val: 1.0, is_expr: 0, skip: 0 };

        var first = children[0];
        var fname = first.getName();

        if (fname == "expression") {
            return { val: property_evaluator.evalExpr(first), is_expr: 1, skip: 0 };
        }
        if (fname == "property" and expr_active) {
            return { val: 1.0, is_expr: 0, skip: 1 };
        }
        if (fname == "internal") {
            var iname = first.getValue();
            if (iname == "dt_play") return { val: state.dt_play, is_expr: 0, skip: 0 };
            if (iname == "dt_stop") return { val: state.dt_stop, is_expr: 0, skip: 0 };
            return { val: 0.0, is_expr: 0, skip: 0 };
        }
        if (fname == "factor" or fname == "offset" or fname == "min" or
            fname == "max" or fname == "type" or fname == "random" or fname == "delay-sec") {
            return { val: 1.0, is_expr: 0, skip: 0 };
        }

        return { val: property_evaluator.evalExpr(first), is_expr: 0, skip: 0 };
    },

    # Computes base volume before 3D distance/cone attenuation.
    _calcBaseVolume: func(ev, state) {
        var blocks = ev.getChildren("volume");
        var limit = size(blocks) < me.MAX_PROP ? size(blocks) : me.MAX_PROP;
        var volume = 1.0;
        var volume_offset = 0.0;
        var expr = 0;

        for (var i = 0; i < limit; i += 1) {
            var b = blocks[i];
            var res = me._evalBlockValue(b, state, expr);
            if (res.is_expr) {
                if (res.val >= 0) volume *= res.val;
                expr = 1;
                continue;
            }
            if (res.skip) continue;

            var v = res.val;
            var type_str = b.getValue("type") ?? "lin";
            v = me._applySoundFn(type_str, v);

            var factor = num(b.getValue("factor")) ?? 1.0;
            var subtract = 0;
            if (factor < 0.0) {
                factor = -factor;
                subtract = 1;
            }
            v *= factor;

            var min_v = num(b.getValue("min")) ?? 0.0;
            if (min_v < 0.0) min_v = 0.0;
            var max_v = num(b.getValue("max")) ?? 0.0;
            if (max_v > 0.0 and v > max_v) {
                v = max_v;
            } elsif (v < min_v) {
                v = min_v;
            }

            var offset = num(b.getValue("offset")) ?? 0.0;
            if (subtract) {
                v = v + offset;
                if (v >= 0) volume *= v;
            } else {
                if (v >= 0) {
                    volume_offset += offset;
                    volume *= v;
                }
            }
        }

        var vol = volume_offset + volume;
        return vol > 1.0 ? 1.0 : (vol < 0.0 ? 0.0 : vol);
    },

    # Computes base pitch before Doppler shift.
    _calcBasePitch: func(ev, state) {
        var blocks = ev.getChildren("pitch");
        var limit = size(blocks) < me.MAX_PROP ? size(blocks) : me.MAX_PROP;
        var pitch = 1.0;
        var pitch_offset = 0.0;
        var expr = 0;

        for (var i = 0; i < limit; i += 1) {
            var b = blocks[i];
            var res = me._evalBlockValue(b, state, expr);
            if (res.is_expr) {
                pitch *= res.val;
                expr = 1;
                continue;
            }
            if (res.skip) continue;

            var p = res.val;
            var type_str = b.getValue("type") ?? "lin";
            p = me._applySoundFn(type_str, p);

            var factor = num(b.getValue("factor")) ?? 1.0;
            var subtract = 0;
            if (factor < 0.0) {
                factor = -factor;
                subtract = 1;
            }
            p *= factor;

            var min_p = num(b.getValue("min")) ?? 0.0;
            if (min_p < 0.0) min_p = 0.0;
            var max_p = num(b.getValue("max")) ?? 0.0;
            if (max_p > 0.0 and p > max_p) {
                p = max_p;
            } elsif (p < min_p) {
                p = min_p;
            }

            var randomness = num(b.getValue("random")) ?? 0.0;
            var offset = (num(b.getValue("offset")) ?? 1.0) + randomness * rand();

            if (subtract) {
                pitch = offset - p;
            } else {
                pitch_offset += offset;
                pitch *= p;
            }
        }

        return pitch_offset + pitch;
    },

    # Reads a 3D vector node (<x>, <y>, <z>), supporting either literals or nested <property>.
    _readVec3: func(node) {
        if (node == nil) return [0.0, 0.0, 0.0];
        var axes = ["x", "y", "z"];
        var vec = [0.0, 0.0, 0.0];

        for (var i = 0; i < 3; i += 1) {
            var axis_node = node.getNode(axes[i]);
            if (axis_node == nil) continue;
            var prop_node = axis_node.getNode("property");
            if (prop_node != nil) {
                vec[i] = num(getprop(prop_node.getValue())) ?? 0.0;
            } else {
                vec[i] = num(axis_node.getValue()) ?? 0.0;
            }
        }
        return vec;
    },

    # Returns the camera position in README.xmlsound coordinates (+X aft, +Y left, +Z up).
    _getCameraPos: func() {
        var v_lat = getprop("/sim/current-view/viewer-lat-deg");
        var v_lon = getprop("/sim/current-view/viewer-lon-deg");
        var v_elev = getprop("/sim/current-view/viewer-elev-ft");
        var a_lat = getprop("/position/latitude-deg");
        var a_lon = getprop("/position/longitude-deg");
        var a_alt = getprop("/position/altitude-ft");

        if (v_lat != nil and v_lon != nil and v_elev != nil and
            a_lat != nil and a_lon != nil and a_alt != nil) {
            var dN = (v_lat - a_lat) * D2R * me.EARTH_RADIUS_M;
            var dE = (v_lon - a_lon) * D2R * me.EARTH_RADIUS_M * math.cos(a_lat * D2R);
            var dD = -(v_elev - a_alt) * FT2M;

            var psi = (getprop("/orientation/heading-deg") ?? 0.0) * D2R;
            var theta = (getprop("/orientation/pitch-deg") ?? 0.0) * D2R;
            var phi = (getprop("/orientation/roll-deg") ?? 0.0) * D2R;

            # Yaw (NED -> heading frame)
            var x1 =  dN * math.cos(psi) + dE * math.sin(psi);
            var y1 = -dN * math.sin(psi) + dE * math.cos(psi);
            var z1 =  dD;

            # Pitch
            var x2 = x1 * math.cos(theta) - z1 * math.sin(theta);
            var y2 = y1;
            var z2 = x1 * math.sin(theta) + z1 * math.cos(theta);

            # Roll (gives aerospace body frame: +X fwd, +Y right, +Z down)
            var xb =  x2;
            var yb =  y2 * math.cos(phi) + z2 * math.sin(phi);
            var zb = -y2 * math.sin(phi) + z2 * math.cos(phi);

            return [-xb, -yb, -zb];
        }

        # Fallback to view offset coordinates (+X right, +Y up, +Z aft)
        var ox = getprop("/sim/current-view/x-offset-m") ?? 0.0;
        var oy = getprop("/sim/current-view/y-offset-m") ?? 0.0;
        var oz = getprop("/sim/current-view/z-offset-m") ?? 0.0;
        return [oz, -ox, oy];
    },

    # Checks whether a sound event is triggered and updates its timing state.
    _updateEventState: func(ev, key, mode, now) {
        if (!contains(me._states, key)) {
            me._states[key] = {
                active: 0,
                prev_val: 0.0,
                start_time: 0.0,
                stop_time: 0.0,
                dt_play: 0.0,
                dt_stop: 0.0,
                prev_dist: nil,
            };
        }
        var st = me._states[key];
        var triggered = 0;

        var cond_node = ev.getNode("condition");
        if (cond_node != nil) {
            triggered = property_evaluator.evalCond(cond_node);
        } else {
            var prop_node = ev.getNode("property");
            if (prop_node != nil) {
                var val = num(getprop(prop_node.getValue())) ?? 0.0;
                if (mode == "in-transit") {
                    triggered = (val != st.prev_val) ? 1 : 0;
                } else {
                    triggered = (val != 0.0) ? 1 : 0;
                }
                st.prev_val = val;
            }
        }

        if (triggered and !st.active) {
            st.active = 1;
            st.start_time = now;
            st.dt_play = 0.0;
            st.dt_stop = 0.0;
        } elsif (!triggered and st.active) {
            st.active = 0;
            st.stop_time = now;
            st.dt_stop = 0.0;
        } elsif (st.active) {
            st.dt_play = now - st.start_time;
        } else {
            st.dt_stop = st.stop_time > 0.0 ? (now - st.stop_time) : 0.0;
        }

        return st;
    },

    # Returns a hash of all currently active sound instances with camera-space volume and pitch.
    getSounds: func() {
        var result = {};
        if (me.fx_node == nil) return result;

        var now = systime();
        var dt = me._prev_time != nil ? (now - me._prev_time) : 0.0;
        var cam_pos = me._getCameraPos();
        var events = me.fx_node.getChildren();

        for (var i = 0; i < size(events); i += 1) {
            var ev = events[i];
            var path = ev.getValue("path");
            if (path == nil or path == "") continue;

            var name = ev.getValue("name") ?? ev.getName();
            var mode = ev.getValue("mode") ?? "once";
            var snd_type = ev.getValue("type") ?? "fx";
            var state_key = i ~ ":" ~ name ~ ":" ~ path;

            var st = me._updateEventState(ev, state_key, mode, now);
            if (!st.active) {
                st.prev_dist = nil;
                continue;
            }

            var delay = num(ev.getValue("delay-sec")) ?? 0.0;
            if (delay > 0.0 and st.dt_play < delay) continue;

            var pos = me._readVec3(ev.getNode("position"));
            var ref_dist = num(ev.getValue("reference-dist")) ?? 60.0;
            var max_dist = num(ev.getValue("max-dist")) ?? 6000.0;

            var volume = me._calcBaseVolume(ev, st);
            var pitch = me._calcBasePitch(ev, st);

            if (snd_type != "avionics") {
                var dx = cam_pos[0] - pos[0];
                var dy = cam_pos[1] - pos[1];
                var dz = cam_pos[2] - pos[2];
                var dist = math.sqrt(dx * dx + dy * dy + dz * dz);

                # Distance attenuation (OpenAL AL_INVERSE_DISTANCE_CLAMPED + max-dist cutoff)
                var dist_gain = 1.0;
                if (max_dist > 0.0 and dist > max_dist) {
                    dist_gain = 0.0;
                } elsif (ref_dist > 0.0) {
                    var clamped = dist < ref_dist ? ref_dist : dist;
                    if (max_dist > 0.0 and clamped > max_dist) clamped = max_dist;
                    dist_gain = ref_dist / clamped;
                }

                # Directional audio cone attenuation
                var cone_gain = 1.0;
                var ori_node = ev.getNode("orientation");
                if (ori_node != nil and dist > 0.0) {
                    var ori = me._readVec3(ori_node);
                    var olen = math.sqrt(ori[0] * ori[0] + ori[1] * ori[1] + ori[2] * ori[2]);
                    if (olen > 0.0) {
                        var dot = (ori[0] * dx + ori[1] * dy + ori[2] * dz) / (olen * dist);
                        var angle_deg = math.acos(math.clamp(dot, -1.0, 1.0)) * R2D;
                        var inner_half = (num(ori_node.getValue("inner-angle")) ?? 360.0) * 0.5;
                        var outer_half = (num(ori_node.getValue("outer-angle")) ?? 360.0) * 0.5;
                        var outer_gain = num(ori_node.getValue("outer-gain")) ?? 0.0;

                        if (angle_deg <= inner_half) {
                            cone_gain = 1.0;
                        } elsif (angle_deg >= outer_half) {
                            cone_gain = outer_gain;
                        } else {
                            var span = outer_half - inner_half;
                            var t = span > 0.0 ? (angle_deg - inner_half) / span : 0.0;
                            cone_gain = 1.0 + t * (outer_gain - 1.0);
                        }
                    }
                }

                volume = math.clamp(volume * dist_gain * cone_gain, 0.0, 1.0);

                # Doppler shift based on radial velocity relative to camera
                if (st.prev_dist != nil and dt > 0.0) {
                    var v_rel = (dist - st.prev_dist) / dt;
                    var denom = me.SPEED_OF_SOUND + v_rel;
                    if (denom < 1.0) denom = 1.0;
                    pitch *= me.SPEED_OF_SOUND / denom;
                }
                st.prev_dist = dist;
            }

            if (volume <= 0.0) continue;

            result[path] = {
                name: name,
                mode: mode,
                path: path,
                position: pos,
                volume: volume,
                pitch: pitch,
                reference_dist: ref_dist,
                max_dist: max_dist,
            };
        }

        me._prev_time = now;
        return result;
    },
};
