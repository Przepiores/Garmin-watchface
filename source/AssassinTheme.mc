import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! Assassin's Creed theme, "Animus": a hexagonal bezel, a stacked time, a DNA strand and a column of data.
//!  - the bezel is 36 cut-glass hexagons; the step meter lights them from the top, clockwise (each cell = 1/36 of the goal), the next one is red;
//!  - a red dot rides the hairline inside the bezel on the current minute and a cyan one on the hour position, shards of the simulation float nearby;
//!  - inside is a honeycomb pattern, the Brotherhood insignia on top, the time stacked on the left (hours white, minutes cyan),
//!    a vertical DNA double helix that lights from the bottom with the steps, and the four data fields as a column on the right;
//!  - the battery is the ANIMUS row of ten small hexagons at the bottom.
//! Geometry is given in 454 px units and multiplied by _scale.
class AssassinTheme extends ThemeBase {

    // ── Palette ──────────────────────────────────────────────────────
    private const COLOR_WHITE      = 0xEAF6FF;
    private const COLOR_CYAN       = 0x7FD0FF;
    private const COLOR_RED        = 0xC21F38;
    private const COLOR_RED_HI     = 0xFF4D66;
    private const COLOR_RED_OFF    = 0x2A121A;
    private const COLOR_MUTED      = 0x5E7F96;
    // Bezel cells from the edge to the core: lit, next, not yet reached
    private const COLOR_HEX_LIT    = [0x7FD0FF, 0x0F3850, 0xBFE8FF];   // every third core is COLOR_WHITE
    private const COLOR_HEX_NEXT   = [0xFF4D66, 0xC21F38, 0xFFD5DB];
    private const COLOR_HEX_NEXT_GLOW = 0x5A1020;
    private const COLOR_HEX_OFF    = [0x2C5169, 0x050A0F, 0x0E202C];
    private const COLOR_CELL_IN    = 0x12293A;   // honeycomb lines, quiet in the middle and brighter toward the rim, where the cells are filled
    private const COLOR_CELL_OUT   = 0x23455D;
    private const COLOR_CELL_FACE  = 0x050D14;
    private const COLOR_HAIR       = 0x2A4F68;
    private const COLOR_ROW_LINE   = 0x1E3D55;
    // DNA: front and back strand, rungs of the cyan and of the red half; lit and not
    private const COLOR_DNA_FRONT_OFF = 0x3A667F;
    private const COLOR_DNA_BACK_ON   = 0x3F89AD;
    private const COLOR_DNA_BACK_OFF  = 0x1A3547;
    private const COLOR_RUNG_ON    = 0x5AA6CC;
    private const COLOR_RUNG_OFF   = 0x1E3A4F;
    private const COLOR_RUNG2_OFF  = 0x33202B;
    private const COLOR_NODE_GLOW  = 0x1B4A66;
    private const COLOR_DOT_RING   = 0x000000;
    private const COLOR_AOD_RING   = 0x1C3345;
    private const COLOR_AOD_TIME   = 0x6B8CA3;

    // ── Layout, 454 px units ─────────────────────────────────────────
    private const BEZEL_R         = 207;   // centres of the 36 bezel cells
    private const HEX_R           = 16.6;  // bezel cell circumradius, a vertex points along the radius
    private const HAIR_R          = 187;   // hairline closing the honeycomb, with the hour and minute dots
    private const HONEY_R         = 30;    // honeycomb cell circumradius; cells centred between HONEY_MIN and HONEY_MAX are drawn
    private const HONEY_MIN       = 74;
    private const HONEY_MAX       = 156;
    private const HONEY_OUT       = 128;   // from here on the cells are filled and brighter
    private const LOGO_Y          = 84;    // centre of the insignia
    private const LOGO_H_PX       = 54;    // insignia height
    private const TIME_X          = 158;   // centre of the stacked time
    private const HOUR_BASELINE   = 214;
    private const MIN_BASELINE    = 324;
    private const DNA_X           = 243;
    private const DNA_Y0          = 128;
    private const DNA_Y1          = 328;
    private const DNA_AMP         = 11;
    private const DNA_PERIOD      = 50;
    private const DNA_SEGS        = 40;    // segments of 5 px in one strand
    private const COL_X           = 268;   // left edge of the data column
    private const ROW_LABEL_Y     = [138, 188, 238, 288];   // label baselines; the value baseline is 27 below
    private const BAT_BASELINE    = 356;
    private const BAT_CELLS_Y     = 370;
    private const AOD_SCALE       = 0.9;   // smaller in AOD so the burn-in shift never pushes the ring off screen
    private const FONT_EM_TO_SIZE = 1.0;   // Swiss721 (the face that resolves here): vector font size equals the em, measured on the simulator

    // Insignia: resources/json/assassin_logo.json holds the convex pieces as flat x, y pairs on a 348 x 408 grid
    // (the A body with its flared feet, then the crescent). fillPolygon drops the vertices of long polygons, hence the small pieces.
    private const LOGO_W = 348;
    private const LOGO_H = 408;

    private var _fTime as Graphics.VectorFont or Null = null;   // 122 em
    private var _fAod  as Graphics.VectorFont or Null = null;   // 88 em
    private var _fVal  as Graphics.VectorFont or Null = null;   // 28 em
    private var _fLab  as Graphics.VectorFont or Null = null;   // 14 em, bold

    private var _steps as Number = 0;
    private var _goal  as Number = 10000;
    private var _lit   as Number = -1;   // bezel cells lit in the static buffer

    public function initialize() {
        ThemeBase.initialize();
        _colorPrimary   = COLOR_CYAN;
        _colorSecondary = COLOR_WHITE;
        _colorAccent    = COLOR_CYAN;
        _colorDim       = COLOR_MUTED;
        _colorAlert     = COLOR_RED;
        _colorTime      = COLOR_WHITE;
    }

    // ================================================================
    //  RESOURCES - fonts exist only while the theme is active
    // ================================================================

    public function loadResources() as Void {
        refreshState();
        _fTime = makeFont(122, 0);
        _fAod  = makeFont(88, 0);
        _fVal  = makeFont(28, 1);
        _fLab  = makeFont(14, 2);
        ThemeBase.loadResources();
    }

    public function unloadResources() as Void {
        ThemeBase.unloadResources();
        _fTime = null;
        _fAod = null;
        _fVal = null;
        _fLab = null;
        _lit = -1;
    }

    //! px is the em size; cut 0 asks for the light cut first (the time), 1 for the regular and 2 for the bold one. The first face that exists wins.
    private function makeFont(px as Number, cut as Number) as Graphics.VectorFont or Null {
        if (Graphics has :getVectorFont) {
            var faces = ["Swiss721Regular", "RobotoRegular"];
            if (cut == 0) { faces = ["Swiss721Light", "Swiss721Regular", "RobotoRegular"]; }
            if (cut == 2) { faces = ["Swiss721Bold", "Swiss721Regular", "RobotoRegular"]; }
            try {
                return Graphics.getVectorFont({
                    :face => faces,
                    :size => (px * FONT_EM_TO_SIZE * _scale + 0.5).toNumber()
                });
            } catch (e) {}
        }
        return null;
    }

    // ================================================================
    //  STEP METER - the number of lit cells lives in the static buffer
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
        var cells = _steps * 36 / _goal;
        _lit = (cells > 36) ? 36 : cells;
    }

    //! Re-render the static buffer only when the number of lit cells changes (at most 36 times a day).
    public function drawStaticLayer(dc as Graphics.Dc) as Void {
        var previous = _lit;
        refreshState();
        if (_lit != previous) {
            renderStaticBuffer();
        }
        ThemeBase.drawStaticLayer(dc);
    }

    // ================================================================
    //  STATIC LAYER - honeycomb, bezel, DNA strand, insignia
    // ================================================================

    public function drawBackground(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        drawHoneycomb(dc);
        drawBezel(dc);
        drawStrand(dc);
        drawLogo(dc);
    }

    //! Six vertices of a hexagon with circumradius r; a vertex points along rotDeg (90 = pointy top).
    private function hexPts(cx as Numeric, cy as Numeric, r as Numeric, rotDeg as Numeric) as Array {
        var a = rotDeg * Math.PI / 180.0;
        var c = r * Math.cos(a);
        var s = r * Math.sin(a);
        var pts = [];
        for (var i = 0; i < 6; i++) {
            pts.add([cx + c, cy - s]);
            var next = c * 0.5 - s * 0.8660254;   // rotate the vertex by 60 degrees: one sin/cos per hexagon instead of six
            s = s * 0.5 + c * 0.8660254;
            c = next;
        }
        return pts;
    }

    //! Honeycomb ring of pointy-top cells around the time, one cell of the grid on the centre; the outer cells are filled and have brighter lines.
    private function drawHoneycomb(dc as Graphics.Dc) as Void {
        var s = _scale;
        var w = 1.7320508 * HONEY_R * s;
        var rowH = 1.5 * HONEY_R * s;
        // Two passes: the brighter lines of the outer cells go over the quiet ones
        for (var pass = 0; pass < 2; pass++) {
            dc.setPenWidth(1);
            for (var row = -4; row <= 4; row++) {
                for (var col = -4; col <= 4; col++) {
                    var cx = _centerX + (col + (((row & 1) == 0) ? 0.0 : 0.5)) * w;
                    var cy = _centerY + row * rowH;
                    var ring = cellRing(cx, cy);
                    if (ring != pass) { continue; }
                    var pts = hexPts(cx, cy, HONEY_R * s, 90);
                    if (pass == 1) {
                        dc.setColor(COLOR_CELL_FACE, Graphics.COLOR_TRANSPARENT);
                        dc.fillPolygon(pts);
                    }
                    dc.setColor((pass == 0) ? COLOR_CELL_IN : COLOR_CELL_OUT, Graphics.COLOR_TRANSPARENT);
                    for (var i = 0; i < 6; i++) {
                        // A side shared with a cell of the same ring is drawn once, by the cell on the left or above
                        if (i < 3) {
                            var nx = (i == 1) ? cx - w : cx - w / 2;
                            var ny = (i == 0) ? cy - rowH : ((i == 1) ? cy : cy + rowH);
                            if (pass == 0 && cellRing(nx, ny) == pass) { continue; }
                        }
                        var p = pts[i] as Array;
                        var q = pts[(i + 1) % 6] as Array;
                        dc.drawLine(p[0], p[1], q[0], q[1]);
                    }
                }
            }
        }
        dc.setPenWidth(px(1.4));
        dc.setColor(COLOR_HAIR, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(_centerX, _centerY, HAIR_R * s);
        // Lines between the rows of the data column
        dc.setPenWidth(px(1.2));
        dc.setColor(COLOR_ROW_LINE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 3; i++) {
            dc.drawLine(COL_X * s, (ROW_LABEL_Y[i] + 34) * s, 346 * s, (ROW_LABEL_Y[i] + 34) * s);
        }
    }

    //! Ring of the honeycomb cell centred on (x, y): 0 = inner, 1 = outer, -1 = not drawn.
    private function cellRing(x as Float, y as Float) as Number {
        var dx = (x - _centerX) / _scale;
        var dy = (y - _centerY) / _scale;
        var q = dx * dx + dy * dy;
        if (q > HONEY_MAX * HONEY_MAX || q < HONEY_MIN * HONEY_MIN) { return -1; }
        return (q > HONEY_OUT * HONEY_OUT) ? 1 : 0;
    }

    //! 36 hexagonal cells of three nested hexagons; the step meter lights them from the top, clockwise. The next cell to fill is red and glows.
    private function drawBezel(dc as Graphics.Dc) as Void {
        var s = _scale;
        for (var k = 0; k < 36; k++) {
            var a = k * Math.PI / 18.0;
            var ux = Math.sin(a);
            var uy = -Math.cos(a);
            var x = _centerX + BEZEL_R * s * ux;
            var y = _centerY + BEZEL_R * s * uy;
            var colors = COLOR_HEX_OFF;
            var core = 7;
            if (k < _lit) {
                colors = COLOR_HEX_LIT;
                core = 11;
            } else if (k == _lit) {
                colors = COLOR_HEX_NEXT;
                fillHex(dc, x, y, ux, uy, 18, COLOR_HEX_NEXT_GLOW);
            }
            fillHex(dc, x, y, ux, uy, HEX_R, colors[0]);
            fillHex(dc, x, y, ux, uy, 14.4, colors[1]);
            fillHex(dc, x, y, ux, uy, core, (k < _lit && k % 3 == 0) ? COLOR_WHITE : colors[2]);
        }
    }

    //! Hexagon of circumradius r (454 px units) around the device point (x, y) with a vertex along the unit vector (ux, uy).
    private function fillHex(dc as Graphics.Dc, x as Numeric, y as Numeric, ux as Float, uy as Float, r as Numeric, color as Number) as Void {
        var ax = ux * r * _scale;
        var ay = uy * r * _scale;
        var bx = ax * 0.5 - ay * 0.8660254;   // the vertex turned by 60 degrees; the third one is b - a, the others are opposite
        var by = ay * 0.5 + ax * 0.8660254;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x + ax, y + ay], [x + bx, y + by], [x + bx - ax, y + by - ay], [x - ax, y - ay], [x - bx, y - by], [x + ax - bx, y + ay - by]]);
    }

    //! Vertical double helix: the strand behind, the rungs, then the strand in front; lit from the bottom in proportion to the steps, a node at the lit end.
    private function drawStrand(dc as Graphics.Dc) as Void {
        var s = _scale;
        var x0 = DNA_X * s;
        var litY = DNA_Y1 - _lit * (DNA_Y1 - DNA_Y0) / 36.0;
        // Offsets of the first strand every 5 px; one period is ten of them. The second strand is the mirror image.
        var wave = [];
        for (var i = 0; i < 10; i++) {
            wave.add(DNA_AMP * s * Math.sin(i * Math.PI / 5));
        }

        dc.setPenWidth(px(2.2));
        drawStrands(dc, wave, -1, litY, COLOR_DNA_BACK_ON, COLOR_DNA_BACK_OFF);
        dc.setPenWidth(px(1.6));
        for (var y = DNA_Y0 + 5.0; y < DNA_Y1; y += 7.2) {
            var a = DNA_AMP * s * Math.sin(2.0 * Math.PI * (y - DNA_Y0) / DNA_PERIOD);
            if (a.abs() > 3 * s) {
                dc.setColor((y > litY) ? COLOR_RUNG_ON : COLOR_RUNG_OFF, Graphics.COLOR_TRANSPARENT);
                dc.drawLine(x0 - a, y * s, x0, y * s);
                dc.setColor((y > litY) ? COLOR_RED_HI : COLOR_RUNG2_OFF, Graphics.COLOR_TRANSPARENT);
                dc.drawLine(x0, y * s, x0 + a, y * s);
            }
        }
        dc.setPenWidth(px(3.6));
        drawStrands(dc, wave, 1, litY, COLOR_WHITE, COLOR_DNA_FRONT_OFF);

        dc.setColor(COLOR_NODE_GLOW, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x0, litY * s, 8 * s);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x0, litY * s, 4.4 * s);
    }

    //! The parts of the helix in front (side 1) or behind (side -1). The first strand is in front for the first and last quarter of a period.
    private function drawStrands(dc as Graphics.Dc, wave as Array<Float>, side as Number, litY as Float, on as Number, off as Number) as Void {
        var s = _scale;
        for (var i = 0; i < DNA_SEGS; i++) {
            var k = i % 10;
            var sign = (k < 2 || k > 7) ? side : -side;
            var y = DNA_Y0 + 5 * i;
            // Around the turning points of the wave the strands swap sides in the middle of a segment
            dc.setColor((y >= litY) ? on : off, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(DNA_X * s + sign * wave[k], y * s, DNA_X * s + sign * wave[(k + 1) % 10], (y + 5.4) * s);
        }
    }

    //! The insignia, LOGO_H_PX tall (454 px units) and centred on (centre, LOGO_Y), and the shards: [red, x, y, ...] in 454 px units.
    private function drawLogo(dc as Graphics.Dc) as Void {
        var k  = LOGO_H_PX * _scale / LOGO_H;
        var x0 = _centerX - LOGO_W * k / 2;
        var y0 = LOGO_Y * _scale - LOGO_H * k / 2;
        var data = WatchUi.loadResource(Rez.JsonData.AssassinLogo) as Dictionary;
        var shards = data["shards"] as Array;
        for (var i = 0; i < shards.size(); i++) {
            var f = shards[i] as Array<Numeric>;
            dc.setColor((f[0] == 1) ? COLOR_RED_HI : COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[f[1] * _scale, f[2] * _scale], [f[3] * _scale, f[4] * _scale], [f[5] * _scale, f[6] * _scale], [f[7] * _scale, f[8] * _scale]]);
        }
        var polys = data["polys"] as Array;
        var shapes = [];
        for (var i = 0; i < polys.size(); i++) {
            var flat = polys[i] as Array<Number>;
            var pts = [];
            for (var j = 0; j + 1 < flat.size(); j += 2) {
                pts.add([x0 + flat[j] * k, y0 + flat[j + 1] * k]);
            }
            shapes.add(pts);
        }
        // The anti-aliased edges of neighbouring pieces leave faint seams; drawing the pieces twice closes them.
        dc.setColor(COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        for (var pass = 0; pass < 2; pass++) {
            for (var i = 0; i < shapes.size(); i++) {
                dc.fillPolygon(shapes[i]);
            }
        }
    }

    //! A length in 454 px units as device pixels, never below 1.
    private function px(v as Numeric) as Number {
        var p = (v * _scale + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

    // ================================================================
    //  DYNAMIC LAYER - minute and hour markers, time, data column, ANIMUS bar
    // ================================================================

    //! The step meter lives in the bezel, so this hook draws the two markers riding on the hairline: red = minute, cyan = hour.
    public function drawProgressArc(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        dot(dc, 90 - ((time.hour % 12) * 30 + time.min * 0.5), 4.4, COLOR_CYAN);
        dot(dc, 90 - 6 * time.min, 5.4, COLOR_RED_HI);
    }

    private function dot(dc as Graphics.Dc, deg as Numeric, r as Float, color as Number) as Void {
        var a = deg * Math.PI / 180.0;
        var x = _centerX + HAIR_R * _scale * Math.cos(a);
        var y = _centerY - HAIR_R * _scale * Math.sin(a);
        dc.setColor(COLOR_DOT_RING, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, (r + 2.4) * _scale);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, r * _scale);
    }

    //! Hours white on top, minutes cyan below, both centred on TIME_X.
    public function drawTime(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        var font = pick(_fTime, Graphics.FONT_NUMBER_HOT);
        dc.setColor(COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, TIME_X * _scale, HOUR_BASELINE * _scale, font, time.hour.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER, 0);
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, TIME_X * _scale, MIN_BASELINE * _scale, font, time.min.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    //! The four fields as a column, top to bottom: top left, top right, bottom left, bottom right.
    public function drawDataFields(dc as Graphics.Dc) as Void {
        drawRow(dc, _fieldTopLeft, ROW_LABEL_Y[0]);
        drawRow(dc, _fieldTopRight, ROW_LABEL_Y[1]);
        drawRow(dc, _fieldBottomLeft, ROW_LABEL_Y[2]);
        drawRow(dc, _fieldBottomRight, ROW_LABEL_Y[3]);
    }

    private function drawRow(dc as Graphics.Dc, type as Number, labelY as Number) as Void {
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
        drawIcon(dc, type, COL_X + 9, labelY - 4);
        if (label.length() > 0) {
            dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
            drawBaselineText(dc, (COL_X + 24) * s, labelY * s, pick(_fLab, Graphics.FONT_XTINY), label, Graphics.TEXT_JUSTIFY_LEFT, 2);
        }
        dc.setColor(COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, COL_X * s, (labelY + 27) * s, pick(_fVal, Graphics.FONT_XTINY), value, Graphics.TEXT_JUSTIFY_LEFT, 0);
    }

    //! A 14 px icon centred on (x, y) in 454 px units: thermometer, mountains, footprints or calendar; any other field gets a dot.
    private function drawIcon(dc as Graphics.Dc, type as Number, x as Number, y as Number) as Void {
        var s = _scale;
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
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

    //! The battery as the ANIMUS row: the percentage over ten small hexagons.
    public function drawBatteryRow(dc as Graphics.Dc) as Void {
        var bat = 0;
        var stats = System.getSystemStats();
        if (stats != null && stats.battery != null) {
            bat = stats.battery.toNumber();
        }
        var s = _scale;
        dc.setColor(COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, BAT_BASELINE * s, pick(_fLab, Graphics.FONT_XTINY),
            "ANIMUS " + bat.toString() + "%", Graphics.TEXT_JUSTIFY_CENTER, 2);

        var filled = (bat + 5) / 10;
        for (var i = 0; i < 10; i++) {
            fillHex(dc, (173 + 12 * i) * s, BAT_CELLS_Y * s, 0.0, -1.0, 6, (i < filled) ? COLOR_RED_HI : COLOR_RED_OFF);
        }
    }

    // ================================================================
    //  AOD - ring outline and the time, shifted every minute against burn-in
    // ================================================================

    public function drawAOD(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        var time = System.getClockTime();
        var cx = _centerX + (time.min % 5) * 5 - 10;
        var cy = _centerY + (time.min % 7) * 5 - 15;
        var k  = AOD_SCALE * _scale;

        dc.setColor(COLOR_AOD_RING, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawCircle(cx, cy, 224 * k);

        var timeStr = Lang.format("$1$:$2$", [time.hour.format("%02d"), time.min.format("%02d")]);
        dc.setColor(COLOR_AOD_TIME, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, pick(_fAod, Graphics.FONT_NUMBER_HOT), timeStr,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ================================================================
    //  TEXT HELPERS (same as in WarhammerTheme)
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
