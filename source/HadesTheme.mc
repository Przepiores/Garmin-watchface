import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! Hades theme (the first game), "Zagreus": a huge hour on the left, the minutes in a gold obol on the right.
//!  - the step meter is a laurel branch up the left edge: 15 stations with two leaves each, lit gold in turn (each station = 1/15 of the goal);
//!  - the battery is Zagreus' HP bar on the right edge: ten red segments on a dark track in a gold frame, filled from the bottom;
//!  - a red gem rides around the obol on the current minute;
//!  - the background is a flat, cel-shaded Underworld: stepped sky, two rock ridges, a Greek temple with a lit door, a lava lake and embers.
//!    It lives in resources/json/hades_bg.json as ordered draw ops (rectangles, convex polygon pieces, polylines).
//! Geometry is given in 454 px units and multiplied by _scale.
class HadesTheme extends ThemeBase {

    // ── Palette ──────────────────────────────────────────────────────
    private const COLOR_RED       = 0xE0323F;
    private const COLOR_RED_HI    = 0xFF8088;
    private const COLOR_RED_M     = 0x9E1B27;   // blood: the hour's shadow
    private const COLOR_RED_DD    = 0x230A0E;   // HP track
    private const HOUR_DEPTH      = [0x4D0C14, 0x5E0F18, 0x75141F, 0x8A1824, 0x9E1B27];   // extruded side of the hour, back to front
    private const COLOR_GOLD      = 0xE8B551;
    private const COLOR_GOLD_HI   = 0xFFE3A0;   // beads and shine of the obol
    private const COLOR_GOLD_SH   = 0xB98527;   // shaded half of the leaves and of the obol
    private const COLOR_GOLD_M    = 0xB8862F;
    private const COLOR_GOLD_D    = 0x6B4E1C;
    private const COLOR_CREAM     = 0xF6EAD0;
    private const COLOR_INK       = 0x1E0E08;
    private const COLOR_LEAF_OFF  = 0x4A1A20;
    private const COLOR_LEAF_OFF_SH = 0x34110F;
    private const COLOR_AOD_HOUR  = 0x8A7C66;
    private const COLOR_AOD_RING  = 0x8A6A28;
    private const COLOR_AOD_MIN   = 0xA27C2C;
    private const COLOR_AOD_LAUR  = 0x4A3610;
    private const COLOR_AOD_HP    = 0x5A1B20;
    private const COLOR_AOD_LAUR_ON = 0xA27C2C;   // reached part of the laurel in the AOD
    private const COLOR_AOD_HP_ON   = 0xB02A36;   // filled part of the HP bar in the AOD

    // ── Layout, 454 px units ─────────────────────────────────────────
    private const LAUREL_R        = 196;
    private const LAUREL_N        = 15;
    private const LAUREL_A0       = 262;   // first station (bottom), watch angle: 0 = 3 o'clock, counter-clockwise
    private const LAUREL_A1       = 118;   // last station (top left)
    private const HP_R            = 204;
    private const HP_FROM         = 314;   // -46 degrees
    private const HP_TO           = 46;
    private const HOUR_X          = 160;
    private const HOUR_BASELINE   = 262;
    private const OBOL_X          = 330;
    private const OBOL_Y          = 262;
    private const AOD_SCALE       = 0.9;   // smaller in AOD so the burn-in shift never pushes the ring off screen
    private const EM_PRIDI        = 1.35;  // vector font size (line height) per em, measured on the simulator
    private const EM_CONDENSED    = 1.172;
    private const EM_SWISS        = 1.0;

    private var _fHour as Graphics.VectorFont or Null = null;   // Pridi, 156 em
    private var _fMin  as Graphics.VectorFont or Null = null;   // Roboto Condensed Bold, 56 em
    private var _fVal  as Graphics.VectorFont or Null = null;   // 30 em, upper fields
    private var _fVal2 as Graphics.VectorFont or Null = null;   // 27 em, lower fields
    private var _fLab  as Graphics.VectorFont or Null = null;   // 15 em
    private var _fSm   as Graphics.VectorFont or Null = null;   // 17 em, bold

    private var _lit   as Number = -1;   // laurel stations lit in the static buffer

    public function initialize() {
        ThemeBase.initialize();
        _colorPrimary   = COLOR_GOLD_M;
        _colorSecondary = COLOR_CREAM;
        _colorAccent    = COLOR_GOLD;
        _colorDim       = COLOR_GOLD_D;
        _colorAlert     = COLOR_RED;
        _colorTime      = COLOR_CREAM;
    }

    // ================================================================
    //  RESOURCES - fonts exist only while the theme is active
    // ================================================================

    public function loadResources() as Void {
        refreshState();
        _fHour = makeFont(156, ["PridiRegularGarmin", "RobotoCondensedBold"], EM_PRIDI);
        _fMin  = makeFont(56, ["RobotoCondensedBold", "Swiss721Bold"], EM_CONDENSED);
        _fVal  = makeFont(30, ["Swiss721Regular", "RobotoCondensedBold"], EM_SWISS);
        _fLab  = makeFont(15, ["Swiss721Regular", "RobotoCondensedBold"], EM_SWISS);
        _fVal2 = makeFont(27, ["Swiss721Regular", "RobotoCondensedBold"], EM_SWISS);
        _fSm   = makeFont(17, ["Swiss721Bold", "Swiss721Regular", "RobotoCondensedBold"], EM_SWISS);
        ThemeBase.loadResources();
    }

    public function unloadResources() as Void {
        ThemeBase.unloadResources();
        _fHour = null;
        _fMin = null;
        _fVal = null;
        _fVal2 = null;
        _fLab = null;
        _fSm = null;
        _lit = -1;
    }

    //! px is the em size; a Garmin vector font is sized by line height, which is `factor` em for the face.
    private function makeFont(px as Number, faces as Array, factor as Float) as Graphics.VectorFont or Null {
        if (Graphics has :getVectorFont) {
            try {
                return Graphics.getVectorFont({
                    :face => faces,
                    :size => (px * factor * _scale + 0.5).toNumber()
                });
            } catch (e) {}
        }
        return null;
    }

    // ================================================================
    //  STEP METER - the number of lit laurel stations lives in the static buffer
    // ================================================================

    private function refreshState() as Void {
        _lit = stationsNow();
    }

    //! Laurel stations reached for the steps right now (0..LAUREL_N). Read-only, so the AOD can use it without touching _lit,
    //! which tells drawStaticLayer whether the buffer is stale.
    private function stationsNow() as Number {
        var steps = 0;
        var goal = 10000;
        var info = ActivityMonitor.getInfo();
        if (info != null) {
            if (info.steps != null) { steps = info.steps; }
            if (info.stepGoal != null) { goal = info.stepGoal; }
        }
        if (goal <= 0) { goal = 10000; }
        var stations = (steps * LAUREL_N + goal / 2) / goal;
        return (stations > LAUREL_N) ? LAUREL_N : stations;
    }

    private function batteryPct() as Number {
        var stats = System.getSystemStats();
        return (stats != null && stats.battery != null) ? stats.battery.toNumber() : 0;
    }

    //! Re-render the static buffer only when the number of lit stations changes (at most 15 times a day).
    public function drawStaticLayer(dc as Graphics.Dc) as Void {
        var previous = _lit;
        refreshState();
        if (_lit != previous) {
            renderStaticBuffer();
        }
        ThemeBase.drawStaticLayer(dc);
    }

    //! The laurel replaces the progress arc of ThemeBase.
    public function drawProgressArc(dc as Graphics.Dc) as Void {}

    // ================================================================
    //  STATIC LAYER - Underworld backdrop, laurel, HP frame, obol
    // ================================================================

    public function drawBackground(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        drawBackdrop(dc);
        drawLaurel(dc);
        drawHpFrame(dc);
        drawObol(dc);
    }

    //! Replays the ops of hades_bg.json: [type, colour, pen width, ...coordinates]; type 0 = rectangle (x, y, w, h), 1 = convex polygon,
    //! 2 = polyline. Shapes run past the screen edge on purpose; the display clips them.
    private function drawBackdrop(dc as Graphics.Dc) as Void {
        var s = _scale;
        var data = WatchUi.loadResource(Rez.JsonData.HadesBg) as Dictionary;
        var ops = data["ops"] as Array;
        for (var i = 0; i < ops.size(); i++) {
            var op = ops[i] as Array<Numeric>;
            var type = op[0];
            dc.setColor(op[1] as Number, Graphics.COLOR_TRANSPARENT);
            if (type == 0) {
                dc.fillRectangle(op[3] * s, op[4] * s, op[5] * s, op[6] * s);
            } else if (type == 1) {
                var pts = [];
                for (var j = 3; j + 1 < op.size(); j += 2) {
                    pts.add([op[j] * s, op[j + 1] * s]);
                }
                dc.fillPolygon(pts);
            } else {
                dc.setPenWidth(px(op[2]));
                for (var j = 3; j + 3 < op.size(); j += 2) {
                    dc.drawLine(op[j] * s, op[j + 1] * s, op[j + 2] * s, op[j + 3] * s);
                }
            }
        }
    }

    //! Laurel branch: a track along the left edge and, at each station, an outer and an inner leaf with a light and a shaded half; every third
    //! station has a berry. Lit stations are gold, the newest one is the brightest.
    private function drawLaurel(dc as Graphics.Dc) as Void {
        var s = _scale;
        var step = (LAUREL_A0 - LAUREL_A1) / (LAUREL_N - 1.0);
        dc.setPenWidth(px(2.4));
        dc.setColor(COLOR_GOLD_D, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_centerX, _centerY, LAUREL_R * s, Graphics.ARC_CLOCKWISE, 268, 112);
        if (_lit > 0) {
            dc.setColor(COLOR_GOLD_M, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(_centerX, _centerY, LAUREL_R * s, Graphics.ARC_CLOCKWISE, 268, LAUREL_A0 - (_lit - 1) * step);
        }
        var ca = 0.78801075;   // cos 38 degrees: the leaves leave the branch at 38 degrees
        var sa = 0.61566148;
        for (var k = 0; k < LAUREL_N; k++) {
            var ar = (LAUREL_A0 - k * step) * Math.PI / 180.0;
            var nx = Math.cos(ar);
            var ny = -Math.sin(ar);
            var x = _centerX + LAUREL_R * s * nx;
            var y = _centerY + LAUREL_R * s * ny;
            var tx = -ny;
            var ty = nx;
            var len = (31 - 9 * k / (LAUREL_N - 1.0)) * s;
            var wid = (14 - 3 * k / (LAUREL_N - 1.0)) * s;
            var on = (k < _lit);
            var light = COLOR_LEAF_OFF;
            var shade = COLOR_LEAF_OFF_SH;
            if (on) {
                light = (k == _lit - 1) ? 0xFFF0BD : 0xFFD57A;
                shade = (k == _lit - 1) ? 0xFFD982 : COLOR_GOLD_SH;
            }
            leaf(dc, x, y, tx * ca + nx * sa, ty * ca + ny * sa, len, wid, light, shade);
            leaf(dc, x, y, tx * ca - nx * sa, ty * ca - ny * sa, len, wid, shade, light);
            if (k % 3 == 1) {
                // 186 units from the centre, 5 degrees further along the branch
                dc.setColor(on ? COLOR_RED : COLOR_LEAF_OFF_SH, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(_centerX + 186 * s * (nx * 0.9961947 + tx * 0.0871557), _centerY + 186 * s * (ny * 0.9961947 + ty * 0.0871557), 3 * s);
            }
        }
    }

    //! Kite-shaped leaf from (x, y) along the unit vector (dx, dy): length len, width wid, one colour on each side of the midrib.
    private function leaf(dc as Graphics.Dc, x as Float, y as Float, dx as Float, dy as Float, len as Float, wid as Float,
            left as Number, right as Number) as Void {
        var qx = -dy * wid / 2;
        var qy = dx * wid / 2;
        var mx = x + dx * 0.42 * len;
        var my = y + dy * 0.42 * len;
        var ex = x + dx * len;
        var ey = y + dy * len;
        dc.setColor(left, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x, y], [mx - qx, my - qy], [ex, ey]]);
        dc.setColor(right, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x, y], [mx + qx, my + qy], [ex, ey]]);
    }

    //! HP bar frame on the right edge: dark track, two thin gold rails and a gem at each end. The red fill is dynamic.
    private function drawHpFrame(dc as Graphics.Dc) as Void {
        var s = _scale;
        dc.setPenWidth(px(13));
        dc.setColor(COLOR_RED_DD, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_centerX, _centerY, HP_R * s, Graphics.ARC_COUNTER_CLOCKWISE, HP_FROM, HP_TO);
        dc.setPenWidth(px(1.8));
        dc.setColor(COLOR_GOLD_M, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_centerX, _centerY, (HP_R + 8.4) * s, Graphics.ARC_COUNTER_CLOCKWISE, HP_FROM - 1.5, HP_TO + 1.5);
        dc.drawArc(_centerX, _centerY, (HP_R - 8.4) * s, Graphics.ARC_COUNTER_CLOCKWISE, HP_FROM - 1.5, HP_TO + 1.5);
        for (var i = 0; i < 2; i++) {
            var a = ((i == 0) ? -49 : 49) * Math.PI / 180.0;
            var x = _centerX + HP_R * s * Math.cos(a);
            var y = _centerY - HP_R * s * Math.sin(a);
            dc.setColor(COLOR_GOLD, Graphics.COLOR_TRANSPARENT);
            gem(dc, x, y, Math.cos(a), -Math.sin(a), 10, 6);
            dc.setColor(COLOR_RED_M, Graphics.COLOR_TRANSPARENT);
            gem(dc, x, y, Math.cos(a), -Math.sin(a), 5, 3);
        }
    }

    //! Rhombus around the device point (x, y): half axes l along the unit vector (dx, dy) and w across it, in 454 px units.
    private function gem(dc as Graphics.Dc, x as Numeric, y as Numeric, dx as Float, dy as Float, l as Numeric, w as Numeric) as Void {
        var ux = dx * l * _scale;
        var uy = dy * l * _scale;
        var vx = -dy * w * _scale;
        var vy = dx * w * _scale;
        dc.fillPolygon([[x + ux, y + uy], [x + vx, y + vy], [x - ux, y - uy], [x - vx, y - vy]]);
    }

    //! The gold obol that holds the minutes: rim with 28 beads, face with a shine and a shadow, and hour dots around it (none under the field below).
    private function drawObol(dc as Graphics.Dc) as Void {
        var s = _scale;
        var cx = OBOL_X * s;
        var cy = OBOL_Y * s;
        dc.setColor(COLOR_GOLD_D, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 55 * s);
        dc.setColor(COLOR_GOLD_M, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 53 * s);
        dc.setColor(COLOR_GOLD_HI, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 28; i++) {
            var a = i * Math.PI / 14;
            dc.fillCircle(cx + 49.4 * s * Math.sin(a), cy - 49.4 * s * Math.cos(a), 2.3 * s);
        }
        dc.setColor(COLOR_GOLD_D, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 46.3 * s);
        dc.setColor(COLOR_GOLD, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 44.7 * s);
        dc.setPenWidth(px(3));
        dc.setColor(COLOR_GOLD_HI, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, 41.5 * s, Graphics.ARC_COUNTER_CLOCKWISE, 45, 165);
        dc.setColor(COLOR_GOLD_SH, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, 41.5 * s, Graphics.ARC_COUNTER_CLOCKWISE, 225, 345);
        for (var i = 0; i < 12; i++) {
            if (i == 6) { continue; }
            var a = i * Math.PI / 6;
            var major = (i % 3 == 0);
            dc.setColor(major ? COLOR_GOLD_M : COLOR_GOLD_D, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx + 64 * s * Math.sin(a), cy - 64 * s * Math.cos(a), (major ? 2.6 : 1.6) * s);
        }
    }

    //! A length in 454 px units as device pixels, never below 1.
    private function px(v as Numeric) as Number {
        var p = (v * _scale + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

    // ================================================================
    //  DYNAMIC LAYER - time, fields, HP fill
    // ================================================================

    //! Hour on the left, extruded in blood red; minutes in the obol; a red gem beside the obol at the current minute.
    public function drawTime(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        var s = _scale;
        var hourStr = time.hour.format("%02d");
        var minStr = time.min.format("%02d");
        var font = pick(_fHour, Graphics.FONT_NUMBER_HOT);
        for (var i = 0; i < 5; i++) {
            dc.setColor(HOUR_DEPTH[i], Graphics.COLOR_TRANSPARENT);
            drawBaselineText(dc, (HOUR_X + 5 - i) * s, (HOUR_BASELINE + 5 - i) * s, font, hourStr, Graphics.TEXT_JUSTIFY_CENTER, 0);
        }
        dc.setColor(COLOR_CREAM, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, HOUR_X * s, HOUR_BASELINE * s, font, hourStr, Graphics.TEXT_JUSTIFY_CENTER, 0);

        dc.setColor(COLOR_INK, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, OBOL_X * s, (OBOL_Y + 19) * s, pick(_fMin, Graphics.FONT_NUMBER_MEDIUM), minStr, Graphics.TEXT_JUSTIFY_CENTER, 0);

        var a = 6 * time.min * Math.PI / 180.0;
        var dx = Math.sin(a);
        var dy = -Math.cos(a);
        var bx = (OBOL_X + 64 * dx) * s;
        var by = (OBOL_Y + 64 * dy) * s;
        dc.setColor(COLOR_GOLD, Graphics.COLOR_TRANSPARENT);
        gem(dc, bx, by, dx, dy, 11, 8);
        dc.setColor(COLOR_RED, Graphics.COLOR_TRANSPARENT);
        gem(dc, bx, by, dx, dy, 8, 5.6);
        dc.setColor(COLOR_RED_HI, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[bx, by], [bx + 8 * dx * s, by + 8 * dy * s], [bx + 5.6 * dy * s, by - 5.6 * dx * s]]);
    }

    //! The four fields: temperature and altitude on top, steps and date below.
    public function drawDataFields(dc as Graphics.Dc) as Void {
        drawField(dc, _fieldTopLeft, 126, 102);
        drawField(dc, _fieldTopRight, 318, 102);
        drawField(dc, _fieldBottomLeft, 145, 334);
        drawField(dc, _fieldBottomRight, 298, 334);
    }

    //! Icon and label side by side, centred on x at baseline y, with the value below; the lower fields are a little smaller to clear the temple.
    private function drawField(dc as Graphics.Dc, type as Number, x as Number, y as Number) as Void {
        if (type == FIELD_OFF) { return; }
        var data = getFieldDataStr(type);
        var value = data[1] as String;
        if (value.length() == 0) { return; }
        var label = data[0] as String;
        if (type == FIELD_DATE) {
            label = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM).day_of_week.toUpper();
        } else if (type == FIELD_ALTITUDE) {
            label += " M";
        }

        var s = _scale;
        var x0 = x - (22 + label.length() * 10.6) / 2;
        if (x > 227 && y > 227) { x0 -= 8; }   // makes way for the gem of the 30th minute
        drawIcon(dc, type, x0 + 8, y - 5);
        dc.setColor(COLOR_GOLD, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, (x0 + 22) * s, y * s, pick(_fLab, Graphics.FONT_XTINY), label, Graphics.TEXT_JUSTIFY_LEFT, 1);
        dc.setColor(COLOR_CREAM, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, x * s, (y + 28) * s, pick((y < 227) ? _fVal : _fVal2, Graphics.FONT_XTINY), value, Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    //! A 14 px icon centred on (x, y) in 454 px units: thermometer, mountains, footprints or calendar; any other field gets a dot.
    private function drawIcon(dc as Graphics.Dc, type as Number, x as Numeric, y as Numeric) as Void {
        var s = _scale;
        dc.setColor(COLOR_GOLD, Graphics.COLOR_TRANSPARENT);
        if (type == FIELD_WEATHER) {
            dc.setPenWidth(px(3.4));
            dc.drawLine(x * s, (y - 7) * s, x * s, (y + 1) * s);
            dc.fillCircle(x * s, (y + 4) * s, 3.8 * s);
        } else if (type == FIELD_ALTITUDE) {
            dc.fillPolygon([[(x - 9) * s, (y + 6) * s], [(x - 2) * s, (y - 6) * s], [(x + 4) * s, (y + 6) * s]]);
            dc.fillPolygon([[(x - 1) * s, (y + 6) * s], [(x + 4.5) * s, (y - 3) * s], [(x + 10) * s, (y + 6) * s]]);
        } else if (type == FIELD_STEPS) {
            dc.fillEllipse((x - 3.4) * s, (y - 2) * s, 2.6 * s, 4 * s);
            dc.fillEllipse((x + 3.6) * s, (y + 2) * s, 2.6 * s, 4 * s);
        } else if (type == FIELD_DATE) {
            dc.setPenWidth(px(1.8));
            dc.drawRectangle((x - 6) * s, (y - 5) * s, 12 * s, 11 * s);
            dc.fillRectangle((x - 6) * s, (y - 5) * s, 12 * s, 4 * s);
        } else {
            dc.fillCircle(x * s, y * s, 2.4 * s);
        }
    }

    //! The battery as Zagreus' HP: the red fill of the bar (from the bottom, shaded, cut into ten segments) and "HP 78%".
    public function drawBatteryRow(dc as Graphics.Dc) as Void {
        var bat = batteryPct();
        var s = _scale;
        if (bat > 1) {   // at 1% drawArc would see 314 to 314 whole degrees and draw a full circle
            var fill = -46 + 92 * bat / 100.0;
            var end = (fill < 0) ? fill + 360 : fill;
            dc.setPenWidth(px(11));
            dc.setColor(COLOR_RED, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(_centerX, _centerY, HP_R * s, Graphics.ARC_COUNTER_CLOCKWISE, HP_FROM, end);
            dc.setPenWidth(px(2.4));
            dc.setColor(COLOR_RED_HI, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(_centerX, _centerY, (HP_R + 3.2) * s, Graphics.ARC_COUNTER_CLOCKWISE, HP_FROM, end);
            dc.setColor(COLOR_RED_M, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(_centerX, _centerY, (HP_R - 4) * s, Graphics.ARC_COUNTER_CLOCKWISE, HP_FROM, end);
            dc.setPenWidth(px(2.4));
            dc.setColor(COLOR_RED_DD, Graphics.COLOR_TRANSPARENT);
            for (var i = 1; i < 10; i++) {
                var a = (-46 + 9.2 * i) * Math.PI / 180.0;
                var ux = Math.cos(a) * s;
                var uy = -Math.sin(a) * s;
                dc.drawLine(_centerX + 197 * ux, _centerY + 197 * uy, _centerX + 211 * ux, _centerY + 211 * uy);
            }
        }
        dc.setColor(COLOR_GOLD, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, 388 * s, 184 * s, pick(_fSm, Graphics.FONT_XTINY), "HP " + bat.toString() + "%", Graphics.TEXT_JUSTIFY_RIGHT, 1);
    }

    // ================================================================
    //  AOD - dim laurel and HP arcs, the hour and the obol outline, shifted every minute against burn-in
    // ================================================================

    public function drawAOD(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        var time = System.getClockTime();
        var cx = _centerX + (time.min % 5) * 5 - 10;
        var cy = _centerY + (time.min % 7) * 5 - 15;
        var k  = AOD_SCALE * _scale;

        // Track in a dim colour, the reached part over it in a brighter one: the same pixels, so the lit area does not grow.
        dc.setPenWidth(px(2));
        dc.setColor(COLOR_AOD_LAUR, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, LAUREL_R * k, Graphics.ARC_CLOCKWISE, LAUREL_A0, LAUREL_A1);
        dc.setColor(COLOR_AOD_HP, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, HP_R * k, Graphics.ARC_COUNTER_CLOCKWISE, HP_FROM, HP_TO);

        var stations = stationsNow();
        if (stations > 0) {
            var step = (LAUREL_A0 - LAUREL_A1) / (LAUREL_N - 1.0);
            dc.setColor(COLOR_AOD_LAUR_ON, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, LAUREL_R * k, Graphics.ARC_CLOCKWISE, LAUREL_A0 + 6, LAUREL_A0 - (stations - 1) * step);
        }
        var bat = batteryPct();
        if (bat > 1) {   // drawArc uses whole degrees: at 1% both ends are 314 and it would draw a full circle
            var fill = -46 + 92 * bat / 100.0;
            dc.setColor(COLOR_AOD_HP_ON, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, HP_R * k, Graphics.ARC_COUNTER_CLOCKWISE, HP_FROM, (fill < 0) ? fill + 360 : fill);
        }

        var hourX = cx + (HOUR_X - 227) * k;
        var baseY = cy + (HOUR_BASELINE - 227) * k;
        dc.setColor(COLOR_AOD_HOUR, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, hourX, baseY, pick(_fHour, Graphics.FONT_NUMBER_HOT), time.hour.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER, 0);

        var obolX = cx + (OBOL_X - 227) * k;
        var obolY = cy + (OBOL_Y - 227) * k;
        dc.setColor(COLOR_AOD_RING, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(obolX, obolY, 46 * k);
        dc.setColor(COLOR_AOD_MIN, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, obolX, obolY + 16 * k, pick(_fMin, Graphics.FONT_NUMBER_MEDIUM), time.min.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    // ================================================================
    //  TEXT HELPERS (same as in AssassinTheme)
    // ================================================================

    private function pick(font, fallback) {
        return (font != null) ? font : fallback;
    }

    //! Letter-spacing in device pixels: scaled like the layout but never below 1 px.
    private function spacingPx(spacing as Number) as Number {
        var p = (spacing * _scale + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

    //! Width of a string with `spacing` extra pixels between glyphs (spacing 0 = plain width).
    private function spacedWidth(dc as Graphics.Dc, text as String, font, spacing as Number) as Number {
        if (spacing == 0) { return dc.getTextWidthInPixels(text, font); }
        var n = text.length();
        var total = spacing * (n - 1);
        for (var i = 0; i < n; i++) {
            total += dc.getTextWidthInPixels(text.substring(i, i + 1), font);
        }
        return total;
    }

    //! Draw text with its baseline at `baseline`. spacing > 0 lays the glyphs out one by one (Dc has no letter-spacing).
    private function drawBaselineText(dc as Graphics.Dc, x as Numeric, baseline as Numeric, font, text as String,
            justify as Number, spacing as Number) as Void {
        var y = (baseline - Graphics.getFontAscent(font)).toNumber();
        if (spacing == 0) {
            dc.drawText(x.toNumber(), y, font, text, justify);
            return;
        }
        var step = spacingPx(spacing);
        var pxx = x.toNumber();
        var total = spacedWidth(dc, text, font, step);
        if (justify == Graphics.TEXT_JUSTIFY_CENTER) {
            pxx -= total / 2;
        } else if (justify == Graphics.TEXT_JUSTIFY_RIGHT) {
            pxx -= total;
        }
        var n = text.length();
        for (var i = 0; i < n; i++) {
            var ch = text.substring(i, i + 1);
            dc.drawText(pxx, y, font, ch, Graphics.TEXT_JUSTIFY_LEFT);
            pxx += dc.getTextWidthInPixels(ch, font) + step;
        }
    }
}
