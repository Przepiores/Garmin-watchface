import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! Dune theme: a sandworm travels around the rim of a desert face, by day in warm sand colours, by night (18:00..06:00) in violet with two moons.
//!  - the rim is a trench in the sand, as wide as the worm and with the same ring rhythm; the worm is the step meter (72 steps of the goal)
//!    and tears the sand open in front of its head;
//!  - the dunes and the Fremen are replayed from resources/json/dune_bg_*.json, whose colours are indexes into PALETTE_DAY / PALETTE_NIGHT;
//!  - time is stacked, the hour is a diamond and the minute a blue spark on the inner track;
//!  - the battery is five water drops filled from the bottom.
//! Geometry is given in 454 px units (the approved preview) and multiplied by _scale.
class DuneTheme extends ThemeBase {

    // ── Palettes ─────────────────────────────────────────────────────
    // 0..9 sky bands, 10..19 dunes from far to near (shade, lit face), 20 base, 21 shadow, 22..23 stillsuit and cloak of the Fremen,
    // 24 crest line, 25 face, 26 lit parts of the suit and the head wrap, 27 eyes
    private const PALETTE_DAY = [
        0xEDA85A, 0xEFB066, 0xF1B872, 0xF3C07E, 0xF5C88A, 0xF7D097, 0xF8D7A4, 0xF9DEB1, 0xFAE3BB, 0xFBE7C3,
        0xE8B978, 0xF6D7A2, 0xDCA463, 0xF0C78A, 0xCF9150, 0xE9B571, 0xB56C33, 0xF0C587, 0x8F4C1D, 0xF0B868,
        0x6B3414, 0x6B3414, 0x1E1614, 0xE0B074, 0xF8DCAA, 0xB87C52, 0x43393A, 0x4FB4FF];
    private const PALETTE_NIGHT = [
        0x060817, 0x080B1D, 0x0B0E24, 0x0F122B, 0x141632, 0x1B1A3A, 0x231F42, 0x2C2549, 0x362B4F, 0x403154,
        0x2F2A4C, 0x4D466E, 0x28233F, 0x453D63, 0x211C35, 0x3D3558, 0x1A162B, 0x5A5078, 0x241A2A, 0x8D7FA8,
        0x130D18, 0x0D0A16, 0x07060D, 0x85749C, 0x8D82AD, 0xA88C8C, 0x4E4972, 0x5FC0FF];

    // Indexes into the ink arrays below
    private const INK_HOUR = 0;
    private const INK_MIN = 1;
    private const INK_LABEL = 2;
    private const INK_TAG = 3;
    private const INK_VALUE = 4;
    private const INK_TICK = 5;
    private const INK_HAND = 6;
    private const INK_DROP_OFF = 7;
    private const INK_DROP_ON = 8;
    private const INK_DROP_HI = 9;
    private const INK_PCT = 10;
    private const INK_DISC_OUT = 11;   // sun by day, a faint glow behind the hours by night
    private const INK_DISC_IN = 12;
    private const INKS_DAY = [0x2A1206, 0x93290A, 0x64230A, 0x6E260B, 0x2A1206, 0x4A1F0A, 0x2A1206, 0x83441C, 0xE4F6FF, 0x6DB9E6, 0xFFF0D6,
        0xF9D79F, 0xFDEAC2];
    private const INKS_NIGHT = [0xF4EAD8, 0xF2A24C, 0xC9A98C, 0xE0B27E, 0xF4EAD8, 0x8D82AD, 0xF4EAD8, 0x322A48, 0xD8EFFF, 0x5FA9DC, 0xE9E2F2,
        0x121631, 0x181C3D];

    // Rim: trench, its lit inner part, ripples, inner bank, edges, then the torn sand from dark to light
    private const RIM_DAY   = [0xB06A30, 0xC98544, 0x8D4D1E, 0xF6D6A0, 0x7A3E18, 0xC98544, 0xE3AB68, 0xF6D6A0];
    private const RIM_NIGHT = [0x1C1626, 0x292038, 0x3D3150, 0x74688F, 0x0A0710, 0x382C48, 0x5B4E70, 0x8D7FA8];
    // Worm: belly, body, back, highlight, ring seams
    private const WORM_DAY   = [0x5E2408, 0x97471A, 0xC8742F, 0xF0B670, 0x4C1C06];
    private const WORM_NIGHT = [0x34160F, 0x6B3520, 0xA5633A, 0xE8B987, 0x260E09];

    // Stars: x, y, radius
    private const STARS = [160, 62, 1.6, 186, 46, 1.1, 262, 50, 1.5, 296, 66, 1.1, 148, 84, 1.0, 288, 104, 1.2, 168, 104, 1.1];

    private const COLOR_HEAD_EDGE = 0x5A2A0E;
    private const COLOR_HEAD_LIP  = 0xC97A2E;
    private const COLOR_HEAD_FLAP = 0xEFB060;
    private const COLOR_HEAD_MAW  = 0x1B0E06;
    private const COLOR_HEAD_CORE = 0xA8401A;
    private const COLOR_TEETH     = 0xF6EAD0;
    private const COLOR_SPARK_OUT = 0x0E2F52;
    private const COLOR_SPARK_MID = 0x2C8CE0;
    private const COLOR_SPARK_IN  = 0xEAF6FF;
    private const COLOR_AOD_HOUR  = 0xC9C2A8;
    private const COLOR_AOD_MIN   = 0xB0762A;
    private const COLOR_AOD_TICK  = 0x5A4A38;

    private const SLOTS = 72;
    private const WORM_R = 210.5;     // middle of the trench
    private const WORM_W = 32.0;      // full width of the body, equal to the head
    private const WORM_SPAN = 350.0;  // degrees covered by the worm when the goal is reached
    // Colour bands of the body (belly, body, back, highlight): outer and inner edge as fractions of the width, + is outwards
    private const BAND_OUT = [0.5, 0.44, 0.44, 0.36];
    private const BAND_IN  = [-0.5, -0.24, 0.0, 0.24];
    private const FONT_EM_TO_SIZE = 1.0;   // Swiss721 vector font: size = em, measured on the simulator (see the Hades theme)

    private var _fTime  as Graphics.VectorFont or Null = null;   // 120 px
    private var _fValue as Graphics.VectorFont or Null = null;   // 24 px
    private var _fLabel as Graphics.VectorFont or Null = null;   // 15 px
    private var _fPct   as Graphics.VectorFont or Null = null;   // 16 px

    private var _steps    as Number = 0;
    private var _goal     as Number = 10000;
    private var _litCount as Number = -1;   // worm slots currently lit in the static buffer
    private var _night    as Boolean = false;

    public function initialize() {
        ThemeBase.initialize();
        _colorPrimary   = INKS_DAY[INK_HOUR];
        _colorSecondary = COLOR_AOD_MIN;
        _colorAccent    = INKS_DAY[INK_MIN];
        _colorDim       = COLOR_AOD_TICK;
        _colorAlert     = INKS_DAY[INK_MIN];
        _colorTime      = INKS_DAY[INK_HOUR];
    }

    // ================================================================
    //  RESOURCES - fonts exist only while the theme is active
    // ================================================================

    public function loadResources() as Void {
        readSteps();
        _litCount = litSlots();
        _night = isNight();
        _fTime  = makeFont(120);
        _fValue = makeFont(24);
        _fLabel = makeFont(15);
        _fPct   = makeFont(16);
        ThemeBase.loadResources();
    }

    public function unloadResources() as Void {
        ThemeBase.unloadResources();
        _fTime = null;
        _fValue = null;
        _fLabel = null;
        _fPct = null;
        _litCount = -1;
    }

    private function makeFont(px as Number) as Graphics.VectorFont or Null {
        if (Graphics has :getVectorFont) {
            try {
                return Graphics.getVectorFont({
                    :face => ["Swiss721Bold", "Swiss721Regular", "RobotoCondensedBold"],
                    :size => (px * FONT_EM_TO_SIZE * _scale + 0.5).toNumber()
                });
            } catch (e) {}
        }
        return null;
    }

    // ================================================================
    //  STEP METER - the number of lit slots lives in the static buffer
    // ================================================================

    private function readSteps() as Void {
        var info = ActivityMonitor.getInfo();
        _steps = 0;
        _goal = 10000;
        if (info != null) {
            if (info.steps != null) { _steps = info.steps; }
            if (info.stepGoal != null) { _goal = info.stepGoal; }
        }
        if (_goal <= 0) { _goal = 10000; }
    }

    private function litSlots() as Number {
        var n = _steps * SLOTS / _goal;
        return (n > SLOTS) ? SLOTS : n;
    }

    //! Re-render the static buffer only when the worm grows (at most 72 times a day) or day turns into night.
    public function drawStaticLayer(dc as Graphics.Dc) as Void {
        readSteps();
        var lit = litSlots();
        var night = isNight();
        if (lit != _litCount || night != _night) {
            _litCount = lit;
            _night = night;
            renderStaticBuffer();
        }
        ThemeBase.drawStaticLayer(dc);
    }

    //! The worm replaces the progress arc of ThemeBase.
    public function drawProgressArc(dc as Graphics.Dc) as Void {}

    // ================================================================
    //  STATIC LAYER - backdrop, worm, inner track
    // ================================================================

    public function drawBackground(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        drawSky(dc);
        // Two resources (back to front) so that only one half of the ops sits on the heap at a time
        replayOps(dc, Rez.JsonData.DuneBgA);
        replayOps(dc, Rez.JsonData.DuneBgB);
        drawTrench(dc);
        drawWorm(dc);
        drawTrack(dc);
    }

    private function inks() as Array<Number> {
        return _night ? INKS_NIGHT : INKS_DAY;
    }

    private function disc(dc as Graphics.Dc, x as Numeric, y as Numeric, r as Numeric, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x * _scale, y * _scale, r * _scale);
    }

    //! Ten sky bands with the sun behind the hours; at night a faint glow instead, stars and the two moons.
    private function drawSky(dc as Graphics.Dc) as Void {
        var palette = _night ? PALETTE_NIGHT : PALETTE_DAY;
        for (var i = 0; i < 10; i++) {
            dc.setColor(palette[i], Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(0, (21 * i * _scale).toNumber(), _screenWidth, (((i == 9) ? 60 : 22) * _scale + 1).toNumber());
        }
        var ink = inks();
        disc(dc, 227, 164, 104, ink[INK_DISC_OUT]);
        disc(dc, 227, 164, 88, ink[INK_DISC_IN]);
        if (!_night) { return; }
        for (var i = 0; i < STARS.size(); i += 3) {
            disc(dc, STARS[i], STARS[i + 1], STARS[i + 2], 0xDFE4FF);
        }
        disc(dc, 125, 114, 19, 0xE9DDC6);
        disc(dc, 118, 110, 4, 0xCDBDA2);
        disc(dc, 130, 121, 5, 0xCDBDA2);
        disc(dc, 129, 107, 2.4, 0xCDBDA2);
        disc(dc, 322, 98, 11, 0xD8A987);
        disc(dc, 319, 95, 2.6, 0xB98667);
        disc(dc, 325, 101, 2, 0xB98667);
    }

    //! Replays the ops of a dune_bg_*.json: [type, palette index, pen width, ...coordinates]; type 0 = dot (radius in place of the pen width), 1 = polygon,
    //! 2 = polyline. Shapes run past the screen edge on purpose.
    private function replayOps(dc as Graphics.Dc, resource as Lang.ResourceId) as Void {
        var s = _scale;
        var palette = _night ? PALETTE_NIGHT : PALETTE_DAY;
        var data = WatchUi.loadResource(resource) as Dictionary;
        var ops = data["ops"] as Array;
        for (var i = 0; i < ops.size(); i++) {
            var op = ops[i] as Array<Numeric>;
            dc.setColor(palette[op[1] as Number], Graphics.COLOR_TRANSPARENT);
            if (op[0] == 0) {
                dc.fillCircle(op[3] * s, op[4] * s, op[2] * s);
            } else if (op[0] == 1) {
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

    //! Point at radius r (454 px units) and clock angle a (degrees, 0 = 12 o'clock, clockwise) around (cx, cy).
    private function pt(r as Numeric, a as Numeric, cx as Numeric, cy as Numeric) as [Float, Float] {
        var rad = a * Math.PI / 180.0;
        return [cx + r * _scale * Math.sin(rad), cy - r * _scale * Math.cos(rad)] as [Float, Float];
    }

    //! Ring seam across a band of width w: a shallow V that points along the way of the worm.
    private function drawSeam(dc as Graphics.Dc, a as Numeric, w as Numeric) as Void {
        // One sine and cosine for the whole seam: the inner points stand 2 degrees further, sin and cos of 2 degrees are constants
        var rad = a * Math.PI / 180.0;
        var sn = Math.sin(rad) * _scale;
        var cs = Math.cos(rad) * _scale;
        var sn2 = sn * 0.999391 + cs * 0.034899;
        var cs2 = cs * 0.999391 - sn * 0.034899;
        var r0 = WORM_R + w * 0.5;
        var r1 = WORM_R + w * 0.2;
        var r2 = WORM_R - w * 0.2;
        var r3 = WORM_R - w * 0.5;
        var x1 = _centerX + r1 * sn2;
        var y1 = _centerY - r1 * cs2;
        var x2 = _centerX + r2 * sn2;
        var y2 = _centerY - r2 * cs2;
        dc.drawLine(_centerX + r0 * sn, _centerY - r0 * cs, x1, y1);
        dc.drawLine(x1, y1, x2, y2);
        dc.drawLine(x2, y2, _centerX + r3 * sn, _centerY - r3 * cs);
    }

    private function ring(dc as Graphics.Dc, r as Numeric, w as Numeric, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(w));
        dc.drawCircle(_centerX, _centerY, r * _scale);
    }

    //! Angle where the head stands.
    private function wormEnd() as Float {
        var end = WORM_SPAN * _litCount / SLOTS;
        return (end < 5.0) ? 5.0 : end;
    }

    //! The way still to go: a trench of the same width as the worm, then the sand torn up in front of the head.
    private function drawTrench(dc as Graphics.Dc) as Void {
        var c = _night ? RIM_NIGHT : RIM_DAY;
        ring(dc, 211.5, 32, c[0]);
        ring(dc, 205, 12, c[1]);
        ring(dc, 225.6, 3, c[4]);
        ring(dc, 195, 3, c[4]);
        ring(dc, 193.2, 2, c[3]);
        var end = wormEnd();
        dc.setColor(c[2], Graphics.COLOR_TRANSPARENT);
        for (var i = 1; i < 59; i++) {
            if (6 * i > end + 12) {
                dc.setPenWidth(px((i % 2 == 0) ? 2 : 1));
                drawSeam(dc, 6 * i, (i % 2 == 0) ? 25 : 20);
            }
        }
        // Three layers of torn sand, each a base and a row of spikes; squeezed when the head is close to its own tail
        var q = (360.0 - end) / 20.0;
        if (q > 1.0) { q = 1.0; }
        drawSpikes(dc, end, 9.0 * q, 18.0 * q, 195.5, 225.5, 5, c[5]);
        drawSpikes(dc, end, 6.5 * q, 13.5 * q, 197.0, 224.0, 5, c[6]);
        drawSpikes(dc, end, 4.5 * q, 10.0 * q, 199.0, 222.0, 4, c[7]);
        if (end < 330) {
            var cx = _centerX.toFloat();
            var cy = _centerY.toFloat();
            var grains = [21, 204, 1.5, 23, 212, 1.3, 20.5, 219, 1.4, 26, 207, 1, 18, 198.5, 1.2];
            for (var i = 0; i < grains.size(); i += 3) {
                var g = pt(grains[i + 1], end + grains[i], cx, cy);
                dc.fillCircle(g[0], g[1], grains[i + 2] * _scale);
            }
        }
    }

    //! A row of n spikes between the radii r0 and r1: valleys at end + low, tips at end + high (every other one shorter).
    private function drawSpikes(dc as Graphics.Dc, end as Float, low as Float, high as Float, r0 as Float, r1 as Float, n as Number, color as Number) as Void {
        var cx = _centerX.toFloat();
        var cy = _centerY.toFloat();
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var step = (r1 - r0) / n;
        for (var i = 0; i < n; i++) {
            var a = r0 + step * i;
            var b = a + step;
            var tip = (i % 2 == 0) ? high * 0.86 : high;
            dc.fillPolygon([pt(a, end - 3, cx, cy), pt(b, end - 3, cx, cy), pt(b, end + low, cx, cy), pt((a + b) / 2, end + tip, cx, cy), pt(a, end + low, cx, cy)]);
        }
    }

    //! Body: four bands of colour, then the ring seams and the head. The tail is made of slices of 6 degrees, the rest has a constant width
    //! and takes one arc per band.
    private function drawWorm(dc as Graphics.Dc) as Void {
        var cx = _centerX.toFloat();
        var cy = _centerY.toFloat();
        var c = _night ? WORM_NIGHT : WORM_DAY;
        var end = wormEnd();
        var tail = (end * 0.7 < 110.0) ? end * 0.7 : 110.0;
        var n = Math.ceil(tail / 6.0).toNumber();
        var a0 = 0.0;
        var w0 = 0.0;
        for (var i = 1; i <= n; i++) {
            var a1 = tail * i / n;
            var w1 = wormWidth(a1, tail);
            drawSlice(dc, a0, a1, w0, w1, c);
            a0 = a1;
            w0 = w1;
        }
        for (var i = 0; i < 4; i++) {
            bodyArc(dc, tail - 0.3, end, BAND_OUT[i], BAND_IN[i], c[i]);
        }
        dc.setColor(c[4], Graphics.COLOR_TRANSPARENT);
        for (var a = 6; a < end - 5; a += 6) {
            dc.setPenWidth(px((a % 12 == 0) ? 2 : 1));
            drawSeam(dc, a, wormWidth(a, tail));
        }
        var head = pt(WORM_R, end + 0.5, cx, cy);
        dc.setColor(c[0], Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(head[0], head[1], 18.6 * _scale);
        drawHead(dc, head[0], head[1], end);
    }

    private function wormWidth(a as Numeric, tail as Float) as Float {
        if (a >= tail) { return WORM_W; }
        return (WORM_W * Math.sin(a / tail * Math.PI / 2)).toFloat();
    }

    //! One colour band of the body between two clock angles, at full width; u and v are its edges as in BAND_OUT and BAND_IN.
    private function bodyArc(dc as Graphics.Dc, a0 as Float, a1 as Float, u as Float, v as Float, color as Number) as Void {
        var g0 = 90.0 - a1;
        var g1 = 90.0 - a0;
        if (g0 < 0) { g0 += 360.0; }
        if (g1 < 0) { g1 += 360.0; }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(WORM_W * (u - v)));
        dc.drawArc(_centerX, _centerY, (WORM_R + WORM_W * (u + v) / 2) * _scale, Graphics.ARC_COUNTER_CLOCKWISE, g0, g1);
    }

    //! Slice of the tail between the angles a0 and a1, where the body is w0 and w1 wide: all four colour bands.
    private function drawSlice(dc as Graphics.Dc, a0 as Float, a1 as Float, w0 as Float, w1 as Float, c as Array<Number>) as Void {
        var rad = a0 * Math.PI / 180.0;
        var s0 = Math.sin(rad) * _scale;
        var c0 = Math.cos(rad) * _scale;
        rad = (a1 + 0.3) * Math.PI / 180.0;   // a hair of overlap hides the seams between the slices
        var s1 = Math.sin(rad) * _scale;
        var c1 = Math.cos(rad) * _scale;
        for (var i = 0; i < 4; i++) {
            var r0 = WORM_R + w0 * BAND_OUT[i];
            var r1 = WORM_R + w1 * BAND_OUT[i];
            var r2 = WORM_R + w1 * BAND_IN[i];
            var r3 = WORM_R + w0 * BAND_IN[i];
            dc.setColor(c[i], Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[_centerX + r0 * s0, _centerY - r0 * c0], [_centerX + r1 * s1, _centerY - r1 * c1],
                [_centerX + r2 * s1, _centerY - r2 * c1], [_centerX + r3 * s0, _centerY - r3 * c0]]);
        }
    }

    //! Head seen from the front: three flaps around a black maw with sixteen teeth.
    private function drawHead(dc as Graphics.Dc, hx as Float, hy as Float, rot as Float) as Void {
        var s = _scale;
        dc.setColor(COLOR_HEAD_EDGE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(hx, hy, 17 * s);
        dc.setColor(COLOR_HEAD_LIP, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(hx, hy, 15.4 * s);
        dc.setPenWidth(px(2.4));
        for (var i = 0; i < 3; i++) {
            var a = rot + 120 * i;
            dc.setColor(COLOR_HEAD_FLAP, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([pt(15.4, a - 40, hx, hy), pt(16, a - 14, hx, hy), pt(16, a + 14, hx, hy), pt(15.4, a + 40, hx, hy), pt(8.5, a + 26, hx, hy), pt(8.5, a - 26, hx, hy)]);
            dc.setColor(COLOR_HEAD_EDGE, Graphics.COLOR_TRANSPARENT);
            var p0 = pt(16.5, a + 60, hx, hy);
            var p1 = pt(8.5, a + 60, hx, hy);
            dc.drawLine(p0[0], p0[1], p1[0], p1[1]);
        }
        dc.setColor(COLOR_HEAD_MAW, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(hx, hy, 11.2 * s);
        dc.setColor(COLOR_TEETH, Graphics.COLOR_TRANSPARENT);
        for (var j = 0; j < 16; j++) {
            var a = 22.5 * j;
            dc.fillPolygon([pt(11.2, a - 8, hx, hy), pt(11.2, a + 8, hx, hy), pt(6.1, a, hx, hy)]);
        }
        dc.setColor(COLOR_HEAD_CORE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(hx, hy, 3.4 * s);
    }

    //! The twelve hour ticks and the ARRAKIS tag above the hours.
    private function drawTrack(dc as Graphics.Dc) as Void {
        var cx = _centerX.toFloat();
        var cy = _centerY.toFloat();
        var ink = inks();
        dc.setColor(ink[INK_TICK], Graphics.COLOR_TRANSPARENT);
        for (var h = 0; h < 12; h++) {
            var major = (h % 3 == 0);
            dc.setPenWidth(px(major ? 3.4 : 1.6));
            var p0 = pt(major ? 177 : 181, 30 * h, cx, cy);
            var p1 = pt(187, 30 * h, cx, cy);
            dc.drawLine(p0[0], p0[1], p1[0], p1[1]);
        }
        dc.setColor(ink[INK_TAG], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, 92 * _scale, pick(_fLabel, Graphics.FONT_XTINY), "ARRAKIS", Graphics.TEXT_JUSTIFY_CENTER, 6);
    }

    // ================================================================
    //  DYNAMIC LAYER - hands, time, data fields, battery drops
    // ================================================================

    //! The hour is a diamond on the inner track, the minute a blue spark.
    public function drawCenterElement(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        var cx = _centerX.toFloat();
        var cy = _centerY.toFloat();
        var hA = (time.hour % 12 + time.min / 60.0) * 30;
        dc.setColor(inks()[INK_HAND], Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([pt(169, hA, cx, cy), pt(178, hA - 3.4, cx, cy), pt(187, hA, cx, cy), pt(178, hA + 3.4, cx, cy)]);
        // The spark leaves three embers behind
        dc.setColor(COLOR_SPARK_MID, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 3; i++) {
            var e = pt(182, 6 * time.min - 6 - 4 * i, cx, cy);
            dc.fillCircle(e[0], e[1], (2.4 - 0.6 * i) * _scale);
        }
        var sp = pt(182, 6 * time.min, cx, cy);
        dc.setColor(COLOR_SPARK_OUT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(sp[0], sp[1], 8.5 * _scale);
        dc.setColor(COLOR_SPARK_MID, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(sp[0], sp[1], 5 * _scale);
        dc.setColor(COLOR_SPARK_IN, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(sp[0], sp[1], 2 * _scale);
    }

    public function drawTime(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        var font = pick(_fTime, Graphics.FONT_NUMBER_HOT);
        var ink = inks();
        dc.setColor(ink[INK_HOUR], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, 204 * _scale, font, time.hour.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER, 0);
        dc.setColor(ink[INK_MIN], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, 318 * _scale, font, time.min.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    public function drawDataFields(dc as Graphics.Dc) as Void {
        drawField(dc, 109, 192, _fieldTopLeft);
        drawField(dc, 347, 192, _fieldTopRight);
        drawField(dc, 109, 292, _fieldBottomLeft);
        drawField(dc, 345, 292, _fieldBottomRight);
    }

    //! Label above the value, both centred on x; the value baseline is y. A date without a label gets the weekday; a short altitude gets the unit next to its label.
    private function drawField(dc as Graphics.Dc, x as Number, y as Number, type as Number) as Void {
        if (type == FIELD_OFF) { return; }
        var data = getFieldDataStr(type);
        var value = data[1] as String;
        if (value.length() == 0) { return; }
        var label = data[0] as String;
        if (label.length() == 0 && type == FIELD_DATE) {
            label = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM).day_of_week.toUpper();
        }
        var fValue = pick(_fValue, Graphics.FONT_SMALL);
        var fLabel = pick(_fLabel, Graphics.FONT_XTINY);

        if (type == FIELD_ALTITUDE && value.length() < 5) { label += " M"; }
        var ink = inks();
        if (label.length() > 0) {
            dc.setColor(ink[INK_LABEL], Graphics.COLOR_TRANSPARENT);
            drawBaselineText(dc, x * _scale, (y - 29) * _scale, fLabel, label, Graphics.TEXT_JUSTIFY_CENTER, 2);
        }
        dc.setColor(ink[INK_VALUE], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, x * _scale, y * _scale, fValue, value, Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    //! Battery as five water drops, filled from the bottom, and the percentage. "100%" ends inside the track of the hour diamond (radius 169).
    public function drawBatteryRow(dc as Graphics.Dc) as Void {
        var bat = 0;
        var stats = System.getSystemStats();
        if (stats != null && stats.battery != null) {
            bat = stats.battery.toNumber();
        }
        var level = bat / 100.0 * 5;
        for (var i = 0; i < 5; i++) {
            var p = level - i;
            drawDrop(dc, (206 + 17 * i) * _scale, 362 * _scale, (p > 1) ? 1.0 : ((p < 0) ? 0.0 : p));
        }
        dc.setColor(inks()[INK_PCT], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, 285 * _scale, 367 * _scale, pick(_fPct, Graphics.FONT_XTINY), bat.toString() + "%", Graphics.TEXT_JUSTIFY_LEFT, 0);
    }

    //! Drop of bulb radius 7: round bulb plus a pointed top. Partly filled drops are clipped to the part above the water line.
    private function drawDrop(dc as Graphics.Dc, cx as Float, cy as Float, p as Float) as Void {
        var r = 7 * _scale;
        var ink = inks();
        dc.setColor(ink[INK_DROP_OFF], Graphics.COLOR_TRANSPARENT);
        dropShape(dc, cx, cy, r);
        if (p <= 0) { return; }
        dc.setColor(ink[INK_DROP_ON], Graphics.COLOR_TRANSPARENT);
        if (p >= 1) {
            dropShape(dc, cx, cy, r);
            dc.setColor(ink[INK_DROP_HI], Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx + 2.4 * _scale, cy + 1.5 * _scale, 1.7 * _scale);
            return;
        }
        var bot = cy + r;
        var top = cy - 2.25 * r;
        var y = bot - p * (bot - top);
        dc.setClip((cx - r - 1).toNumber(), y.toNumber(), (2 * r + 2).toNumber(), (bot + 2 - y).toNumber());
        dropShape(dc, cx, cy, r);
        dc.clearClip();
    }

    private function dropShape(dc as Graphics.Dc, cx as Float, cy as Float, r as Float) as Void {
        dc.fillCircle(cx, cy, r);
        dc.fillPolygon([[cx, cy - 2.25 * r], [cx - 0.89583 * r, cy - 0.44444 * r], [cx + 0.89583 * r, cy - 0.44444 * r]]);
    }

    // ================================================================
    //  AOD - the stacked time and four hour ticks, shifted every minute against burn-in
    // ================================================================

    public function drawAOD(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        var time = System.getClockTime();
        var dx = (time.min % 5) * 5 - 10;
        var dy = (time.min % 7) * 5 - 15;
        var font = pick(_fTime, Graphics.FONT_NUMBER_HOT);
        dc.setColor(COLOR_AOD_HOUR, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX + dx, 204 * _scale + dy, font, time.hour.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER, 0);
        dc.setColor(COLOR_AOD_MIN, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX + dx, 318 * _scale + dy, font, time.min.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER, 0);
        dc.setColor(COLOR_AOD_TICK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(2));
        var cx = _centerX.toFloat() + dx;
        var cy = _centerY.toFloat() + dy;
        for (var h = 0; h < 4; h++) {
            var p0 = pt(181, 90 * h, cx, cy);
            var p1 = pt(191, 90 * h, cx, cy);
            dc.drawLine(p0[0], p0[1], p1[0], p1[1]);
        }
    }

    // ================================================================
    //  HELPERS
    // ================================================================

    private function px(v as Numeric) as Number {
        var p = (v * _scale + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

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
        var left = x.toNumber();
        var total = spacedWidth(dc, text, font, step);
        if (justify == Graphics.TEXT_JUSTIFY_CENTER) {
            left -= total / 2;
        } else if (justify == Graphics.TEXT_JUSTIFY_RIGHT) {
            left -= total;
        }
        var n = text.length();
        for (var i = 0; i < n; i++) {
            var ch = text.substring(i, i + 1);
            dc.drawText(left, y, font, ch, Graphics.TEXT_JUSTIFY_LEFT);
            left += dc.getTextWidthInPixels(ch, font) + step;
        }
    }
}
