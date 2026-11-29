# fgsubtitle.nas
# Renders real-time audio subtitles in the bottom-right corner using screen.window.

if (!contains(globals, "aircraft_sound")) {
    io.load_nasal("Nasal/aircraft_sound.nas", "aircraft_sound");
}

var FGSubtitle = {
    UPDATE_INTERVAL: 0.1,
    MIN_PITCH: 0.1,
    MAX_PITCH: 10.0,
    DIR_THRESHOLD: 0.1,

    # Initializes the subtitle manager. Set dev_mode = 1 (true) to append volume and pitch values.
    new: func(dev_mode = 0, xml_path = nil) {
        var inst = { parents: [FGSubtitle] };
        inst.dev_mode = dev_mode ? 1 : 0;
        inst.sound_mgr = aircraft_sound.AircraftSound.new(xml_path);
        inst.window = nil;
        inst.timer = nil;
        inst._shown = 0;
        return inst;
    },

    # Creates the screen.window (if needed) and starts the update timer.
    show_subtitle: func() {
        if (me.window == nil) {
            # Negative x = from right edge; positive y = from bottom edge; autoscroll = 0
            me.window = screen.window.new(-20, 20, 10, 0);
            me.window.align = "center";
            me.window.bg = [0.0, 0.0, 0.0, 0.9];
            me.window.fg = [1.0, 1.0, 1.0, 1.0];
        }

        if (me.timer == nil) {
            var self = me;
            me.timer = maketimer(me.UPDATE_INTERVAL, func {
                self._update();
            });
        }
        me._shown = 1;
        me.timer.start();
        me._update();
    },

    # Stops the update timer and closes the subtitle window.
    hide_subtitle: func() {
        me._shown = 0;
        if (me.timer != nil) {
            me.timer.stop();
        }
        if (me.window != nil) {
            me.window.writebuffer = [];
            me.window.lines = [];
            if (me.window.dialog != nil) {
                me.window.close();
                me.window.dialog = nil;
            }
        }
    },

    # Returns 1 if subtitles are currently shown, 0 otherwise.
    is_subtitle_shown: func() {
        return me._shown;
    },

    # Dynamically enables or disables development mode (volume/pitch readout).
    set_devmode: func(enabled) {
        me.dev_mode = enabled ? 1 : 0;
        if (me._shown) {
            me._update();
        }
    },

    # Stops and destroys the timer and releases UI/sound references.
    on_destroy: func() {
        me.hide_subtitle();
        if (me.timer != nil) {
            me.timer.stop();
            me.timer = nil;
        }
        if (me.window != nil) {
            me.window.namenode = nil;
            me.window = nil;
        }
        me.sound_mgr = nil;
    },

    # Removes the Aircraft/.../Sounds/ (or Sounds/) prefix while keeping the file extension.
    _stripPrefix: func(path) {
        var idx = find("Sounds/", path);
        if (idx == 0 or (idx > 0 and path[idx - 1] == `/`)) {
            return substr(path, idx + 7);
        }

        # Fallback: strip up to the last slash if no Sounds/ segment exists
        var last_slash = -1;
        for (var i = 0; i < size(path); i += 1) {
            if (path[i] == `/`) last_slash = i;
        }
        if (last_slash >= 0 and last_slash + 1 < size(path)) {
            return substr(path, last_slash + 1);
        }
        return path;
    },

    # Maps pitch on a log10 scale from 0.1 (red) -> 1.0 (white) -> 10.0 (blue).
    _pitchToColor: func(pitch) {
        var p = math.clamp(pitch, me.MIN_PITCH, me.MAX_PITCH);
        var t = (math.log10(p) + 1.0) * 0.5; # Maps [0.1, 10.0] to [0.0, 1.0]

        if (t < 0.5) {
            var k = t * 2.0;
            return [1.0, k, k];
        }
        var k = (t - 0.5) * 2.0;
        return [1.0 - k, 1.0 - k, 1.0];
    },

    # Maps volume [0.0, 1.0] to alpha non-linearly to keep quiet sounds legible.
    _volumeToAlpha: func(volume) {
        if (me.dev_mode) {
            return 1.0;
        }
        var v = math.clamp(volume, 0.0, 1.0);
        if (v <= 0.0) return 0.0;
        return math.pow(v, 0.4);
    },

    # Determines whether a sound is to the left ("<") or right (">") of the camera view.
    _getSideMarkers: func(snd_pos, cam_pos) {
        var vx = snd_pos[0] - cam_pos[0]; # +X aft
        var vy = snd_pos[1] - cam_pos[1]; # +Y left
        var horiz_dist = math.sqrt(vx * vx + vy * vy);
        if (horiz_dist <= 0.01) {
            return { left: "", right: "" };
        }

        var heading_off = (getprop("/sim/current-view/heading-offset-deg") ?? 0.0) * D2R;
        var left_proj = vx * math.sin(heading_off) + vy * math.cos(heading_off);
        var lateral = left_proj / horiz_dist;

        if (lateral > me.DIR_THRESHOLD) {
            return { left: "< ", right: "" };
        } elsif (lateral < -me.DIR_THRESHOLD) {
            return { left: "", right: " >" };
        }
        return { left: "", right: "" };
    },

    # Fetches active sounds and refreshes the screen.window lines.
    _update: func() {
        if (!me._shown or me.window == nil or me.sound_mgr == nil) return;

        var sounds = me.sound_mgr.getSounds();
        var key_list = keys(sounds);

        if (size(key_list) == 0) {
            me.window.writebuffer = [];
            me.window.lines = [];
            if (me.window.dialog != nil) {
                me.window.close();
                me.window.dialog = nil;
            }
            return;
        }

        # Sort by volume descending (tie-break by path) to keep line order stable
        key_list = sort(key_list, func(a, b) {
            var va = sounds[a].volume;
            var vb = sounds[b].volume;
            if (va != vb) return va > vb ? -1 : 1;
            return cmp(a, b);
        });

        var cam_pos = me.sound_mgr._getCameraPos();

        # Reset displayed lines without triggering an empty intermediate show()
        me.window.lines = [];
        me.window.writebuffer = [];

        foreach (var k; key_list) {
            var snd = sounds[k];
            var filename = me._stripPrefix(snd.path);
            var markers = me._getSideMarkers(snd.position, cam_pos);

            var label = markers.left ~ filename;
            if (me.dev_mode) {
                label ~= sprintf(" (vol: %.3f, pitch: %.2f)", snd.volume, snd.pitch);
            }
            label ~= markers.right;

            var rgb = me._pitchToColor(snd.pitch);
            var alpha = me._volumeToAlpha(snd.volume);
            me.window.write(label, rgb[0], rgb[1], rgb[2], alpha);
        }
    },
};
