## FGSubtitle

A FlightGear add-on that displays active aircraft sound events as real-time on-screen subtitles in the bottom-right corner.

### Features

- **Real-Time Sound Parsing:** Reads the aircraft's XML sound configuration (`/sim/sound/path`) and evaluates active `<condition>`, `<property>`, `<volume>`, and `<pitch>` blocks (including `SGExpression` elements).
- **Camera-Relative Audio Metrics:** Computes volume using OpenAL-style distance attenuation (`AL_INVERSE_DISTANCE_CLAMPED` with `max-dist` cutoff) and directional audio cones, and estimates pitch with radial Doppler shift.
- **Directional Indicators:** Displays `<` on the left or `>` on the right when a sound source is off-center relative to the current camera view.
- **Visual Encoding:**
  - **Opacity (Alpha):** Reflects the volume at the camera position.
  - **Color:** Maps pitch logarithmically from `0.1` (red) through `1.0` (white) to `10.0` (blue).
- **Development Mode:** Optionally appends exact `vol` and `pitch` values next to each audio filename.

### Installation

You can download the addon from the [latest release](https://github.com/container32/FGSubtitle/releases/latest). For installation, see [wiki.flightgear.org/Addon#Installing_an_addon](https://wiki.flightgear.org/Addon#Installing_an_addon) for the steps.

### Usage

Once loaded, an **FGSubtitle** menu appears in the FlightGear menu bar with the following items:

- **Show/Hide Subtitles:** Toggles the subtitle overlay on or off.
- **Toggle Development Mode:** Enables or disables numeric `(vol: ..., pitch: ...)` readouts next to each filename.
- **About:** Displays add-on information.

### Gallery

C172P:

![](images/c172.png)

A320 family:

![](images/a320.png)

#### Development Mode

A320 family:

![](images/a320_2.png)

### License

This project is licensed under the MIT License.
