import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! Dawnwalker theme: an eclipse by day (06:00..18:00) and a moon by night.
//!  - the rim is one slim band of 24 hours: the day on the upper half (06:00 left, noon on top, 18:00 right), the night on the lower half;
//!    the current half is lit up to now, where a white bead stands, the other one is dimmed;
//!  - 72 rays around the disc are the step meter (from the top, clockwise): flames by day, needles and stars by night;
//!  - a bead on the limb of the disc shows the minute;
//!  - the four data fields run along arcs between the rays and the rim, in the Pridi vector font;
//!  - in the disc: a STEPS tag, the time in a bitmap font (digits only, resources/fonts), the date and the battery as five rounded cells.
//! Geometry is given in 454 px units and multiplied by _scale.
class DawnwalkerTheme extends ThemeBase {

    // ── Palettes, by index: 0 background, 1 fields, 2 time, 3 time shadow, 4 steps tag, 5 date, 6 empty battery cell, 7 full battery cell ──
    private const DAY   = [0x0A0608, 0xF0E4C8, 0xFFDF9C, 0x7A3512, 0xFF9A3C, 0xDCCFAE, 0x3A2416, 0xFFB347];
    private const NIGHT = [0x070910, 0xE3E8F2, 0xEEF2FA, 0x34405E, 0xA9BDE6, 0xC3CBDC, 0x222C46, 0xA9C4FF];
    private const COLOR_BAT_LOW   = 0xFF4A3D;   // battery cells at 20% and below
    private const COLOR_AOD_DAY   = 0xA87420;
    private const COLOR_AOD_NIGHT = 0x7F8DB0;

    // Rim colours from the horizon to noon / midnight
    private const BAND_DAY   = [0xD9542B, 0xEE7F33, 0xF8A63F, 0xFFC653, 0xFFDC7A];
    private const BAND_NIGHT = [0x5B3FA0, 0x4C4BB8, 0x4463CF, 0x5C86E4, 0x8FB4F7];
    private const BAND_N     = 58;      // slices in one half of the band
    private const BAND_GAP   = 4.2;     // degrees left free at each end of a half
    private const BAND_R     = 214;
    private const BAND_W     = 9;

    // ── Layout, 454 px units ─────────────────────────────────────────
    private const RAYS            = 72;
    private const TAG_BASELINE    = 163;
    private const TIME_BASELINE   = 251;
    private const DATE_BASELINE   = 295;
    private const BAT_BASELINE    = 335;
    private const ARC_R_TOP       = 177;   // radial text radius of the two top fields (clockwise)
    private const ARC_R_BOTTOM    = 191;   // ... of the two bottom fields (counter-clockwise)
    private const AOD_SCALE       = 0.9;   // smaller in AOD so the burn-in shift never pushes the rim off screen
    private const FONT_EM_TO_SIZE = 1.35;  // Pridi: vector font size (line height) per em, measured on the simulator

    private var _fTime   = null;                                         // bitmap font (digits and colon) or the Pridi vector font, 90 px
    private var _fTag    as Graphics.VectorFont or Null = null;          // 20 px
    private var _fDate   as Graphics.VectorFont or Null = null;          // 24 px
    private var _fBat    as Graphics.VectorFont or Null = null;          // 17 px

    private var _steps   as Number = 0;
    private var _goal    as Number = 10000;
    private var _litRays as Number = -1;       // rays lit in the static buffer
    private var _band    as Number = -1;       // slices of the current half of the rim lit in the static buffer
    private var _night   as Boolean = false;

    public function initialize() {
        ThemeBase.initialize();
        _colorPrimary   = DAY[1];
        _colorSecondary = COLOR_AOD_DAY;
        _colorAccent    = DAY[4];
        _colorDim       = DAY[3];
        _colorAlert     = COLOR_BAT_LOW;
        _colorTime      = DAY[2];
    }

    //! The arc text of the data fields uses Pridi instead of the default radial font.
    public function init(dc as Graphics.Dc) as Void {
        ThemeBase.init(dc);
        var f = makeFont(20);
        if (f != null) { _radialFont = f; }
    }

    // ================================================================
    //  RESOURCES - fonts exist only while the theme is active
    // ================================================================

    public function loadResources() as Void {
        refreshState();
        // The bitmap font is rasterised for the 454 px face and does not scale: smaller screens get the Pridi vector font instead
        _fTime = null;
        if (_scale > 0.99) {
            try {
                _fTime = WatchUi.loadResource(Rez.Fonts.DawnTime);
            } catch (e) {
                _fTime = null;
            }
        }
        if (_fTime == null) { _fTime = makeFont(74); }
        _fTag  = makeFont(20);
        _fDate = makeFont(24);
        _fBat  = makeFont(17);
        ThemeBase.loadResources();
    }

    public function unloadResources() as Void {
        ThemeBase.unloadResources();
        _fTime = null;
        _fTag = null;
        _fDate = null;
        _fBat = null;
        _litRays = -1;
        _band = -1;
    }

    //! px is the em size; a Garmin vector font is sized by line height, which is 1.35 em for Pridi.
    private function makeFont(px as Number) as Graphics.VectorFont or Null {
        if (Graphics has :getVectorFont) {
            try {
                return Graphics.getVectorFont({
                    :face => ["PridiRegularGarmin", "RobotoCondensedBold"],
                    :size => (px * FONT_EM_TO_SIZE * _scale + 0.5).toNumber()
                });
            } catch (e) {}
        }
        return null;
    }

    // ================================================================
    //  STEP METER - the number of lit rays lives in the static buffer
    // ================================================================

    private function refreshState() as Void {
        var info = ActivityMonitor.getInfo();
        _steps = 0;
        _goal = 10000;
        if (info != null) {
            if (info.steps != null) { _steps = info.steps; }
            if (info.stepGoal != null) { _goal = info.stepGoal; }
        }
        if (_goal <= 0) { _goal = 10000; }
        var rays = _steps * RAYS / _goal;
        _litRays = (rays > RAYS) ? RAYS : rays;
        _night = isNight();
        // Slices of the current half already behind us: a half is 12 h = 180 degrees
        var deg = (hourAngle() + 90.0) - (_night ? 180.0 : 0.0);
        if (deg >= 360.0) { deg -= 360.0; }
        if (deg >= 360.0) { deg -= 360.0; }
        var n = ((deg - BAND_GAP) * BAND_N / (180.0 - 2 * BAND_GAP) + 0.5).toNumber();
        _band = (n < 0) ? 0 : ((n > BAND_N) ? BAND_N : n);
    }

    //! Clock angle of the time of day on the rim: midnight at the bottom (180), noon on top (360).
    private function hourAngle() as Float {
        var t = System.getClockTime();
        return 180.0 + (t.hour * 60 + t.min) / 4.0;
    }

    //! Re-render the static buffer only when a ray or a slice of the rim lights up (at most 72 + 116 times a day) or day turns into night.
    public function drawStaticLayer(dc as Graphics.Dc) as Void {
        var previous = _litRays;
        var previousBand = _band;
        var previousNight = _night;
        refreshState();
        if (_litRays != previous || _band != previousBand || _night != previousNight) {
            renderStaticBuffer();
        }
        ThemeBase.drawStaticLayer(dc);
    }

    //! The rays replace the bottom progress arc of ThemeBase.
    public function drawProgressArc(dc as Graphics.Dc) as Void {}

    // ================================================================
    //  STATIC LAYER - rays around the disc, rim
    // ================================================================

    public function drawBackground(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        disc(dc, 227, 227, 227, _night ? NIGHT[0] : DAY[0]);
        if (_night) {
            drawMoonlight(dc);
        } else {
            drawFlames(dc);
        }
    }

    //! Circle in 454 px units.
    private function disc(dc as Graphics.Dc, x as Numeric, y as Numeric, r as Numeric, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x * _scale, y * _scale, r * _scale);
    }

    //! Point at radius r (454 px units) and clock angle a (degrees, 0 = 12 o'clock, clockwise) around the centre, in 454 px units.
    private function at(r as Numeric, a as Numeric) as [Float, Float] {
        var rad = a * Math.PI / 180.0;
        return [227 + r * Math.sin(rad), 227 - r * Math.cos(rad)] as [Float, Float];
    }

    //! The same point in device pixels.
    private function pt(r as Numeric, a as Numeric) as [Float, Float] {
        var p = at(r, a);
        return [p[0] * _scale, p[1] * _scale] as [Float, Float];
    }

    //! Day: glow behind the disc and 72 curved flames, every 6th the longest; each is one bent polygon, lit ones get a bright core.
    private function drawFlames(dc as Graphics.Dc) as Void {
        disc(dc, 227, 227, 149, 0x180A06);
        disc(dc, 227, 227, 144, 0x331407);
        disc(dc, 227, 227, 139, 0x6B2C0E);
        for (var i = 0; i < RAYS; i++) {
            var a = 5 * i;
            var len = (i % 6 == 0) ? 34 : ((i % 3 == 0) ? 25 : ((i % 2 == 0) ? 12 : 17));
            var h = (i % 6 == 0) ? 2.2 : 1.5;
            var bend = (i % 2 == 0) ? -1.6 : 1.6;
            var lit = (i < _litRays);
            drawFlame(dc, a, h, bend, len, lit ? 0xE0691C : 0x351B10);
            if (lit) { drawFlame(dc, a, h * 0.5, bend * 0.7, len * 0.55, 0xFFD27A); }
        }
    }

    //! The flame spans a few degrees only, so one sine and cosine are enough: its points are a radius along the ray and an offset across it.
    private function drawFlame(dc as Graphics.Dc, a as Number, h as Float, bend as Float, len as Numeric, color as Number) as Void {
        var rad = a * Math.PI / 180.0;
        var sn = Math.sin(rad) * _scale;
        var cs = Math.cos(rad) * _scale;
        var x0 = _centerX + 136 * sn;
        var y0 = _centerY - 136 * cs;
        var t0 = 2.3736 * h;                       // 136 * PI / 180
        var rm = 139 + len * 0.45;
        var xm = _centerX + rm * sn;
        var ym = _centerY - rm * cs;
        var tm = rm * 0.0174533;
        var ta = tm * (bend * 0.5 - h * 0.55);
        var tb = tm * (bend * 0.5 + h * 0.55);
        var rt = 141 + len;
        var tt = rt * 0.0087266 * bend;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x0 - t0 * cs, y0 - t0 * sn], [xm + ta * cs, ym + ta * sn], [_centerX + rt * sn + tt * cs, _centerY - rt * cs + tt * sn],
            [xm + tb * cs, ym + tb * sn], [x0 + t0 * cs, y0 + t0 * sn]]);
    }

    //! Night: a cold glow, slim needles with a star at every 6th place, and the moon as a crescent around the black disc.
    private function drawMoonlight(dc as Graphics.Dc) as Void {
        disc(dc, 227, 227, 156, 0x0B101D);
        disc(dc, 227, 227, 149, 0x121A2D);
        disc(dc, 227, 227, 143, 0x202C48);
        for (var i = 0; i < RAYS; i++) {
            var a = 5 * i;
            var lit = (i < _litRays);
            if (i % 6 == 0) {
                var p = pt(163, a);
                dc.setColor(lit ? 0xFFFFFF : 0x2B3650, Graphics.COLOR_TRANSPARENT);
                fillStar(dc, p[0], p[1], 4, lit ? 10 : 7, lit ? 2.6 : 2, a * Math.PI / 180.0);
            } else {
                var mid = (i % 3 == 0);
                dc.setColor(lit ? (mid ? 0xDFE8FB : 0x93A9D8) : 0x232D45, Graphics.COLOR_TRANSPARENT);
                var rad = a * Math.PI / 180.0;
                var sn = Math.sin(rad) * _scale;
                var cs = Math.cos(rad) * _scale;
                var x0 = _centerX + 146 * sn;
                var y0 = _centerY - 146 * cs;
                var tip = mid ? 166 : 157;
                dc.fillPolygon([[x0 - 2.04 * cs, y0 - 2.04 * sn], [_centerX + tip * sn, _centerY - tip * cs], [x0 + 2.04 * cs, y0 + 2.04 * sn]]);
            }
        }
        disc(dc, 227, 227, 138, 0x8D9CBC);
        disc(dc, 227, 227, 136.4, 0xE9EDF6);
        clockArc(dc, 131, 165, 285, 9, 0xCFD7E6);
        var craters = [205, 129, 4.4, 219, 130, 3, 232, 128, 5, 246, 130.5, 2.6, 190, 131, 2.6, 259, 131, 3.2];
        for (var i = 0; i < craters.size(); i += 3) {
            var p = at(craters[i + 1], craters[i]);
            disc(dc, p[0], p[1], craters[i + 2], 0xAEB9CF);
            disc(dc, p[0] + 1, p[1] + 1, craters[i + 2] * 0.62, 0xC3CCDD);
        }
        disc(dc, 232.6, 222.4, 127.6, Graphics.COLOR_BLACK);
    }

    //! Arc between two clock angles (clockwise). Dc arcs count from 3 o'clock, counter-clockwise.
    private function clockArc(dc as Graphics.Dc, r as Numeric, a0 as Numeric, a1 as Numeric, w as Numeric, color as Number) as Void {
        var g0 = 90.0 - a1;
        var g1 = 90.0 - a0;
        while (g0 < 0) { g0 += 360.0; }
        while (g1 < 0) { g1 += 360.0; }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(w));
        dc.drawArc(_centerX, _centerY, r * _scale, Graphics.ARC_COUNTER_CLOCKWISE, g0, g1);
    }

    public function drawOuterRing(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        drawHalf(dc, 270.0, BAND_DAY, _night ? -1 : _band);
        drawHalf(dc, 90.0, BAND_NIGHT, _night ? _band : -1);

        // Hour ticks inside the band, brighter lines at 06:00 and 18:00
        for (var i = 0; i < 24; i++) {
            if (i % 6 == 0) { continue; }
            var top = (i < 6 || i > 18);
            tick(dc, 15 * i, (i % 3 == 0) ? 198 : 200.5, 203.5, (i % 3 == 0) ? 2.2 : 1.4, top ? 0xA87A3A : 0x5A6BA8);
        }
        tick(dc, 90, 199, 224, 2, 0xF0E4C8);
        tick(dc, 270, 199, 224, 2, 0xF0E4C8);

        // Noon sun and midnight moon; the one of the current half is bright
        var bg = _night ? NIGHT[0] : DAY[0];
        disc(dc, 227, 15, 15, bg);
        dc.setColor(_night ? 0x8A6A35 : 0xFFC45A, Graphics.COLOR_TRANSPARENT);
        fillStar(dc, 227 * _scale, 15 * _scale, 8, 12, 7.4, 0.0);
        disc(dc, 227, 15, 5.6, _night ? 0xB99A58 : 0xFFF0C4);
        disc(dc, 227, 439, 15, bg);
        disc(dc, 227, 439, 10.4, _night ? 0xEEF3FF : 0x6D7BAB);
        disc(dc, 222.4, 436.6, 8.8, bg);
    }

    private function tick(dc as Graphics.Dc, a as Numeric, r0 as Numeric, r1 as Numeric, w as Numeric, color as Number) as Void {
        var p0 = pt(r0, a);
        var p1 = pt(r1, a);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(w));
        dc.drawLine(p0[0], p0[1], p1[0], p1[1]);
    }

    //! One half of the band from the clock angle `from`: a gradient from the horizon to the middle and back, with round ends.
    //! lit = slices already behind us, -1 when this is not the current half (all dimmed).
    private function drawHalf(dc as Graphics.Dc, from as Float, colors as Array<Number>, lit as Number) as Void {
        var bg = _night ? NIGHT[0] : DAY[0];
        var dim = (lit >= 0) ? 0.58 : 0.66;
        var w = (180.0 - 2 * BAND_GAP) / BAND_N;
        var c0 = at(BAND_R, from + BAND_GAP);
        var c1 = at(BAND_R, from + 180.0 - BAND_GAP);
        disc(dc, c0[0], c0[1], BAND_W / 2.0, (lit > 0) ? colors[0] : mixColor(colors[0], bg, dim));
        disc(dc, c1[0], c1[1], BAND_W / 2.0, (lit >= BAND_N) ? colors[0] : mixColor(colors[0], bg, dim));
        // Both ends share their colours, so every colour is mixed once and drawn on both sides
        dc.setPenWidth(px(BAND_W));
        var r = BAND_R * _scale;
        var top = 450.0 - from - BAND_GAP;   // Dc angle of the first slice; Dc arcs count from 3 o'clock, counter-clockwise
        for (var i = 0; i < BAND_N / 2; i++) {
            var x = i * 4.0 / (BAND_N / 2 - 1);
            var j = x.toNumber();
            if (j > 3) { j = 3; }
            var k = BAND_N - 1 - i;
            var bright = mixColor(colors[j], colors[j + 1], x - j);
            var dark = (k < lit) ? bright : mixColor(bright, bg, dim);
            var g = top - i * w;
            dc.setColor((i < lit) ? bright : dark, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(_centerX, _centerY, r, Graphics.ARC_COUNTER_CLOCKWISE, g - w - 0.3, g);
            g = top - k * w;
            dc.setColor(dark, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(_centerX, _centerY, r, Graphics.ARC_COUNTER_CLOCKWISE, g - w - 0.3, g);
        }
    }

    //! Filled star with n long points (2n vertices); radii in 454 px units, rot in radians clockwise from the top.
    private function fillStar(dc as Graphics.Dc, x as Numeric, y as Numeric, n as Number, ro as Numeric, ri as Numeric,
            rot as Numeric) as Void {
        var pts = [];
        for (var i = 0; i < 2 * n; i++) {
            var r = ((i % 2 == 0) ? ro : ri) * _scale;
            var a = rot + i * Math.PI / n;
            pts.add([x + r * Math.sin(a), y - r * Math.cos(a)]);
        }
        dc.fillPolygon(pts);
    }

    //! A length in 454 px units as device pixels, never below 1.
    private function px(v as Numeric) as Number {
        var p = (v * _scale + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

    // ================================================================
    //  DYNAMIC LAYER - fields on arcs, tag, time, date, battery cells
    // ================================================================

    //! The four fields run along arcs: top ones clockwise at 140 and 40 degrees, bottom ones counter-clockwise at 240 and 300.
    public function drawDataFields(dc as Graphics.Dc) as Void {
        drawArcField(dc, _fieldTopLeft, 140.0, -1, ARC_R_TOP);
        drawArcField(dc, _fieldTopRight, 40.0, -1, ARC_R_TOP);
        drawArcField(dc, _fieldBottomLeft, 240.0, 1, ARC_R_BOTTOM);
        drawArcField(dc, _fieldBottomRight, 300.0, 1, ARC_R_BOTTOM);
    }

    private function drawArcField(dc as Graphics.Dc, type as Number, angle as Float, direction as Number, radius as Number) as Void {
        if (type == FIELD_OFF) { return; }
        var data = getFieldDataStr(type);
        var value = data[1] as String;
        if (value.length() == 0) { return; }
        var label = data[0] as String;
        var text = (label.length() > 0) ? label + " " + value : value;
        drawTextAlongArc(dc, text, radius * _scale, angle, direction, (_night ? NIGHT : DAY)[1], Graphics.FONT_XTINY);
    }

    //! The bead of the hour on the rim, the limb with the bead of the minute, and the STEPS tag.
    public function drawCenterElement(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        var c = _night ? NIGHT : DAY;
        var na = hourAngle();
        // Close to noon or midnight the sun or the moon gets a white outline instead of the bead that would cover it
        var fromNoon = (na > 360.0) ? na - 360.0 : 360.0 - na;
        var fromMidnight = (na > 360.0) ? 540.0 - na : na - 180.0;
        if (fromNoon < 5.4 || fromMidnight < 5.4) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(px(2.2));
            dc.drawCircle(227 * _scale, ((fromNoon < 5.4) ? 15 : 439) * _scale, 13.6 * _scale);
        } else {
            var b = at(BAND_R, na);
            disc(dc, b[0], b[1], 9.4, c[0]);
            disc(dc, b[0], b[1], 6.8, Graphics.COLOR_WHITE);
            disc(dc, b[0], b[1], 3.2, _night ? 0x4463CF : 0xF08A2C);
        }

        var ma = 6 * time.min;
        if (!_night) {
            // The eclipse leans away from the minute, so the limb is thickest next to its bead
            var rad = ma * Math.PI / 180.0;
            var ox = 3.2 * Math.sin(rad);
            var oy = -3.2 * Math.cos(rad);
            disc(dc, 227, 227, 134, 0xFF9F38);
            disc(dc, 227 + ox * 0.5, 227 + oy * 0.5, 133.4, 0xFFE0A0);
            disc(dc, 227 - ox, 227 - oy, 129.4, Graphics.COLOR_BLACK);
        }
        var m = at(133, ma);
        disc(dc, m[0], m[1], 7.4, _night ? 0x5F78B4 : 0xFFE0A0);
        disc(dc, m[0], m[1], 4.6, Graphics.COLOR_WHITE);

        var pct = _steps * 100 / _goal;
        if (pct > 999) { pct = 999; }   // keeps the text inside the disc
        var text = (WatchUi.loadResource(Rez.Strings.LabelSteps) as String) + " " + pct.toString() + "%";
        dc.setColor(c[4], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, TAG_BASELINE * _scale, pick(_fTag, Graphics.FONT_XTINY), text,
            Graphics.TEXT_JUSTIFY_CENTER, 1);
    }

    public function drawTime(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        var timeStr = Lang.format("$1$:$2$", [time.hour.format("%02d"), time.min.format("%02d")]);
        var font = pick(_fTime, Graphics.FONT_NUMBER_HOT);
        var base = TIME_BASELINE * _scale;
        var c = _night ? NIGHT : DAY;
        var x = _centerX + (_night ? 4 * _scale : 0);   // the crescent takes room on the left
        dc.setColor(c[3], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, x + 3 * _scale, base + 3 * _scale, font, timeStr, Graphics.TEXT_JUSTIFY_CENTER, 0);
        dc.setColor(c[2], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, x, base, font, timeStr, Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    //! Date (day of week and day) and the battery: five rounded cells of 20% each with the percentage below.
    public function drawBatteryRow(dc as Graphics.Dc) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var dateStr = info.day_of_week.toUpper() + " " + info.day.format("%d");
        var c = _night ? NIGHT : DAY;
        dc.setColor(c[5], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, DATE_BASELINE * _scale, pick(_fDate, Graphics.FONT_XTINY), dateStr,
            Graphics.TEXT_JUSTIFY_CENTER, 2);

        var bat = 0;
        var stats = System.getSystemStats();
        if (stats != null && stats.battery != null) {
            bat = stats.battery.toNumber();
        }
        var full = (bat <= 20) ? COLOR_BAT_LOW : c[7];
        for (var i = 0; i < 5; i++) {
            var part = bat / 20.0 - i;
            drawCell(dc, 175 + 21.4 * i, 18.4, c[6]);
            if (part > 0.08) { drawCell(dc, 175 + 21.4 * i, 18.4 * ((part > 1) ? 1.0 : part), full); }
        }
        dc.setColor(c[1], Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, BAT_BASELINE * _scale, pick(_fBat, Graphics.FONT_XTINY), bat.toString() + "%",
            Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    private function drawCell(dc as Graphics.Dc, x as Numeric, w as Numeric, color as Number) as Void {
        var pw = px(w);
        var ph = px(7);
        var r = ((pw < ph) ? pw : ph) / 2;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (r < 1) {
            dc.fillRectangle(px(x), px(307), pw, ph);
        } else {
            dc.fillRoundedRectangle(px(x), px(307), pw, ph, r);
        }
    }

    // ================================================================
    //  AOD - the two halves of the rim as thin arcs and the time, shifted every minute against burn-in
    // ================================================================

    public function drawAOD(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        var time = System.getClockTime();
        var cx = _centerX + (time.min % 5) * 5 - 10;
        var cy = _centerY + (time.min % 7) * 5 - 15;
        var k  = AOD_SCALE * _scale;

        var night = isNight();
        dc.setPenWidth(px(2));
        dc.setColor(night ? 0x3A2A14 : 0x7A5420, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, BAND_R * k, Graphics.ARC_COUNTER_CLOCKWISE, 5, 175);
        dc.setColor(night ? 0x44568C : 0x1E2640, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, BAND_R * k, Graphics.ARC_COUNTER_CLOCKWISE, 185, 355);

        var timeStr = Lang.format("$1$:$2$", [time.hour.format("%02d"), time.min.format("%02d")]);
        dc.setColor(night ? COLOR_AOD_NIGHT : COLOR_AOD_DAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, pick(_fTime, Graphics.FONT_NUMBER_HOT), timeStr,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ================================================================
    //  TEXT HELPERS (same as in CyberpunkTheme)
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
