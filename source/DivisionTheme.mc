import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Math;
import Toybox.ActivityMonitor;

//! Division 2 theme. By day (06:00..18:00) the orange SHD HUD with a honeycomb background and the SHD logo.
//! By night the Rogue Agent: everything red, a broken agent ring, the whole skull in a five-part ring, slanted step blades and a status plate.
//! The night geometry is given in 454 px units and multiplied by _scale.
class DivisionTheme extends ThemeBase {

    // Division 2 color palette
    private const COLOR_SHD_ORANGE    = 0xFF6B00;
    private const COLOR_SHD_AMBER     = 0xCC4400;
    private const COLOR_SHD_RUST      = 0x882200;
    private const COLOR_SHD_HEX_MID   = 0x331000;
    private const COLOR_SHD_HEX_OUTER = 0x1A0800;
    private const COLOR_SHD_DIM       = 0x220800;
    private const COLOR_SHD_SEMI      = 0xBB5500;

    // Rogue Agent palette
    private const COLOR_ROGUE        = 0xFF1F2E;
    private const COLOR_ROGUE_MID    = 0xB80F1E;
    private const COLOR_ROGUE_DARK   = 0x5E0A12;
    private const COLOR_ROGUE_HI     = 0xFFD0CC;
    private const COLOR_ROGUE_TEXT   = 0xFF6A6A;
    private const COLOR_ROGUE_OFF    = 0x38080F;
    private const COLOR_ROGUE_BG     = 0x050103;
    // Agent ring: from / to (clock angles) / radial offset of the segments knocked out of line
    private const ROGUE_RING = [-55, -17, 0, -13, 21, 0, 26, 55, 0, 65, 104, 0, 109, 127, -4, 132, 175, 0, 185, 222, 0, 227, 243, -4, 248, 295, 0];
    private const BLADES     = 30;      // step meter, from the lower left to the lower right
    private const EMBLEM_Y   = 126;
    private const FONT_EM_TO_SIZE = 1.172;   // RobotoCondensedBold: vector font size (line height) per em

    private var _night as Boolean = false;
    private var _lit   as Number = -1;       // step blades lit in the static buffer (night only)
    private var _fNightTime  as Graphics.VectorFont or Null = null;   // 88 px
    private var _fNightSmall as Graphics.VectorFont or Null = null;   // 24 px
    private var _fNightPlate as Graphics.VectorFont or Null = null;   // 20 px

    private var _shdLogo as Graphics.BitmapType or Null = null;
    private var _timeFont as Graphics.VectorFont or Null = null;
    private var _smallFont as Graphics.VectorFont or Null = null;

    public function initialize() {
        ThemeBase.initialize();
        _colorPrimary   = COLOR_SHD_ORANGE;
        _colorSecondary = COLOR_SHD_AMBER;
        _colorAccent    = 0x00E5FF;
        _colorDim       = COLOR_SHD_RUST;
        _colorAlert     = 0xFF1E27;
        _colorTime      = COLOR_SHD_SEMI;
        _radialFontScale = 1.2;
    }

    public function init(dc as Graphics.Dc) as Void {
        ThemeBase.init(dc);
        if (Graphics has :getVectorFont) {
            try {
                var h = dc.getFontHeight(Graphics.FONT_NUMBER_HOT);
                _timeFont = Graphics.getVectorFont({
                    :face => ["RobotoCondensedBold", "Swiss721Regular", "RobotoRegular"],
                    :size => (h * 0.6).toNumber()
                });
            } catch (e) { _timeFont = null; }
            try {
                var h2 = dc.getFontHeight(Graphics.FONT_XTINY);
                _smallFont = Graphics.getVectorFont({
                    :face => ["RobotoCondensedBold", "Swiss721Regular", "RobotoRegular"],
                    :size => (h2 * 1.25).toNumber()
                });
            } catch (e) { _smallFont = null; }
        }
    }

    protected function getTimeFont() {
        return (_timeFont != null) ? _timeFont : Graphics.FONT_NUMBER_HOT;
    }

    protected function getSmallFont() {
        return (_smallFont != null) ? _smallFont : Graphics.FONT_XTINY;
    }

    public function loadResources() as Void {
        _night = isNight();
        loadHalf();
        ThemeBase.loadResources();
    }

    public function unloadResources() as Void {
        ThemeBase.unloadResources();
        dropHalf();
        _lit = -1;
    }

    //! Resources of the current half of the day only: the logo bitmap by day, three fonts by night.
    private function loadHalf() as Void {
        if (_night) {
            _lit = litBlades();
            _fNightTime  = makeFont(88);
            _fNightSmall = makeFont(24);
            _fNightPlate = makeFont(20);
        } else {
            _shdLogo = WatchUi.loadResource(Rez.Drawables.ShdLogo) as Graphics.BitmapType;
        }
    }

    private function dropHalf() as Void {
        _shdLogo = null;
        _fNightTime = null;
        _fNightSmall = null;
        _fNightPlate = null;
    }

    private function makeFont(px as Number) as Graphics.VectorFont or Null {
        if (Graphics has :getVectorFont) {
            try {
                return Graphics.getVectorFont({
                    :face => ["RobotoCondensedBold", "Swiss721Regular", "RobotoRegular"],
                    :size => (px * FONT_EM_TO_SIZE * _scale + 0.5).toNumber()
                });
            } catch (e) {}
        }
        return null;
    }

    private function litBlades() as Number {
        var info = ActivityMonitor.getInfo();
        var steps = 0;
        var goal = 10000;
        if (info != null) {
            if (info.steps != null) { steps = info.steps; }
            if (info.stepGoal != null) { goal = info.stepGoal; }
        }
        if (goal <= 0) { goal = 10000; }
        var n = steps * BLADES / goal;
        return (n > BLADES) ? BLADES : n;
    }

    //! Re-render the static buffer when day turns into night or back and, by night, when another step blade lights up.
    public function drawStaticLayer(dc as Graphics.Dc) as Void {
        var night = isNight();
        if (night != _night) {
            _night = night;
            dropHalf();
            loadHalf();
            renderStaticBuffer();
        } else if (_night) {
            var lit = litBlades();
            if (lit != _lit) {
                _lit = lit;
                renderStaticBuffer();
            }
        }
        ThemeBase.drawStaticLayer(dc);
    }

    // ================================================================
    //  STEP GOAL PROGRESS ARC — accent-colored on completion
    // ================================================================

    public function drawProgressArc(dc as Graphics.Dc) as Void {
        if (_night) {
            drawMinuteMarker(dc);
            return;
        }
        var monInfo = ActivityMonitor.getInfo();
        var steps = 0;
        var stepGoal = 10000;

        if (monInfo != null) {
            if (monInfo.steps != null) { steps = monInfo.steps; }
            if (monInfo.stepGoal != null) { stepGoal = monInfo.stepGoal; }
        }
        if (stepGoal == 0) { stepGoal = 10000; }

        var progress = steps.toFloat() / stepGoal.toFloat();
        if (progress > 1.0) { progress = 1.0; }

        var arcRadius = 201.0 * _scale;
        var startAngle = 210;
        var totalArcDeg = 120;

        // Container arc
        dc.setColor(_colorPrimary, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawArc(_centerX, _centerY, arcRadius,
            Graphics.ARC_COUNTER_CLOCKWISE, startAngle, startAngle + totalArcDeg);

        // End ticks
        var r1 = arcRadius - 5 * _scale;
        var r2 = arcRadius + 5 * _scale;

        var radStart = startAngle * Math.PI / 180.0;
        dc.drawLine(_centerX + r1 * Math.cos(radStart), _centerY - r1 * Math.sin(radStart),
                    _centerX + r2 * Math.cos(radStart), _centerY - r2 * Math.sin(radStart));

        var radEnd = (startAngle + totalArcDeg) * Math.PI / 180.0;
        dc.drawLine(_centerX + r1 * Math.cos(radEnd), _centerY - r1 * Math.sin(radEnd),
                    _centerX + r2 * Math.cos(radEnd), _centerY - r2 * Math.sin(radEnd));

        // Progress fill
        var progressDeg = (totalArcDeg * progress).toNumber();
        if (progressDeg > 0) {
            if (progress >= 1.0) {
                dc.setColor(_colorAccent, Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(_colorPrimary, Graphics.COLOR_TRANSPARENT);
            }
            dc.setPenWidth(6);
            dc.drawArc(_centerX, _centerY, arcRadius,
                Graphics.ARC_COUNTER_CLOCKWISE, startAngle, startAngle + progressDeg);
        }
    }

    // ================================================================
    //  HONEYCOMB BACKGROUND
    // ================================================================

    public function drawBackground(dc as Graphics.Dc) as Void {
        if (_night) {
            drawRogueField(dc);
            return;
        }
        dc.setPenWidth(1);

        var hexRadius = 22.0 * _scale;
        var hexWidth = Math.sqrt(3.0) * hexRadius;
        var rowSpacing = hexRadius * 1.5;

        var hexOffsets = new [6];
        for (var i = 0; i < 6; i++) {
            var angle = i * Math.PI / 3.0 + (Math.PI / 6.0);
            hexOffsets[i] = [hexRadius * Math.cos(angle), hexRadius * Math.sin(angle)];
        }

        var innerBandSq = (90.0 * _scale) * (90.0 * _scale);
        var midBandSq   = (140.0 * _scale) * (140.0 * _scale);
        var outerLimitSq = (225.0 * _scale) * (225.0 * _scale);

        var extent = 225.0 * _scale;
        var row = 0;
        for (var cy = _centerY - extent; cy <= _centerY + extent; cy += rowSpacing) {
            var xOffset = (row % 2 == 0) ? 0.0 : (hexWidth / 2.0);
            for (var cx = _centerX - extent + xOffset; cx <= _centerX + extent; cx += hexWidth) {
                var dx = cx - _centerX;
                var dy = cy - _centerY;
                var distSq = dx * dx + dy * dy;

                if (distSq >= innerBandSq && distSq <= outerLimitSq) {
                    if (distSq >= midBandSq) {
                        dc.setColor(COLOR_SHD_HEX_OUTER, Graphics.COLOR_TRANSPARENT);
                    } else {
                        dc.setColor(COLOR_SHD_HEX_MID, Graphics.COLOR_TRANSPARENT);
                    }
                    // Draw hex inline for performance
                    for (var h = 0; h < 6; h++) {
                        var p1 = hexOffsets[h];
                        var p2 = hexOffsets[(h + 1) % 6];
                        dc.drawLine(cx + p1[0], cy + p1[1], cx + p2[0], cy + p2[1]);
                    }
                }
            }
            row++;
        }
    }

    // ================================================================
    //  OUTER RING — 3 segmented arcs + tick marks
    // ================================================================

    public function drawOuterRing(dc as Graphics.Dc) as Void {
        if (_night) {
            drawRogueRing(dc);
            drawBlades(dc);
            drawRogueEmblem(dc);
            drawPlate(dc);
            return;
        }
        var outerR = 224.0 * _scale;
        var innerAccentR = 211.0 * _scale;

        // Main outer ring — 3 segments with gaps
        dc.setColor(COLOR_SHD_ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(6);
        dc.drawArc(_centerX, _centerY, outerR, Graphics.ARC_COUNTER_CLOCKWISE, 35, 145);
        dc.drawArc(_centerX, _centerY, outerR, Graphics.ARC_COUNTER_CLOCKWISE, 155, 265);
        dc.drawArc(_centerX, _centerY, outerR, Graphics.ARC_COUNTER_CLOCKWISE, 275, 25);

        // Inner accent circle
        dc.setColor(COLOR_SHD_RUST, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawCircle(_centerX, _centerY, innerAccentR);

        // 60 tick marks
        for (var i = 0; i < 60; i++) {
            var angle = (i * 6.0 - 90.0) * Math.PI / 180.0;
            var isMajor = (i % 5 == 0);
            var isCardinal = (i == 0 || i == 15 || i == 30 || i == 45);

            var tickInnerR = isMajor ? innerAccentR : (218.0 * _scale);
            var tickOuterR = outerR;

            var x1 = _centerX + tickInnerR * Math.cos(angle);
            var y1 = _centerY + tickInnerR * Math.sin(angle);
            var x2 = _centerX + tickOuterR * Math.cos(angle);
            var y2 = _centerY + tickOuterR * Math.sin(angle);

            if (isCardinal) {
                dc.setColor(COLOR_SHD_ORANGE, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(3);
            } else if (isMajor) {
                dc.setColor(COLOR_SHD_AMBER, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(2);
            } else {
                dc.setColor(COLOR_SHD_RUST, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(1);
            }
            dc.drawLine(x1, y1, x2, y2);
        }
    }

    // ================================================================
    //  SHD LOGO — centered upper area
    // ================================================================

    public function drawCenterElement(dc as Graphics.Dc) as Void {
        if (_shdLogo != null) {
            var logoSize = 200;
            var logoX = _centerX - logoSize / 2;
            var logoY = 30 * _scale;
            dc.drawBitmap(logoX.toNumber(), logoY.toNumber(), _shdLogo);
        }
    }

    // ================================================================
    //  NIGHT, STATIC LAYER - burnt honeycomb, broken ring, step blades, skull, status plate
    // ================================================================

    private function sc(v as Numeric) as Float {
        return v * _scale;
    }

    //! A pen width in 454 px units as device pixels, never below 1.
    private function pen(v as Numeric) as Number {
        var p = (v * _scale + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

    private function disc(dc as Graphics.Dc, y as Numeric, r as Numeric, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(_centerX, sc(y), sc(r));
    }

    //! Honeycomb: discs in the line colours (darker toward the middle) and one slightly smaller polygon per cell, so the lines are the gaps between them.
    //! A few cells are alarmed.
    private function drawRogueField(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        disc(dc, 227, 227, 0x4D0A14);
        disc(dc, 227, 140, 0x300610);
        disc(dc, 227, 100, 0x1C0308);
        var k = _scale;
        var hh = 21.4 * k;          // circumradius of a cell, its half, and half its width
        var h2 = hh / 2;
        var hw = 18.53 * k;
        var row = 0;
        for (var y = 2; y <= 452; y += 33) {
            var col = 0;
            for (var x = ((row % 2 == 0) ? 2.0 : 21.05); x <= 470; x += 38.105) {
                var dx = x - 227;
                var dy = y - 227;
                var q = dx * dx + dy * dy;
                var ey = y - EMBLEM_Y;
                var alarm = (row * 7 + col * 11) % 13 == 3;
                col++;
                if (q > 57600 || dx * dx + ey * ey < 5600) { continue; }   // off the screen, or under the emblem
                var color = COLOR_ROGUE_BG;
                if (q >= 3600 && q <= 42025) {
                    color = (q > 12100 && alarm) ? 0x3A0610 : ((q > 22500) ? 0x120206 : 0x080103);
                }
                dc.setColor(color, Graphics.COLOR_TRANSPARENT);
                var cx = x * k;
                var cy = y * k;
                dc.fillPolygon([[cx, cy - hh], [cx + hw, cy - h2], [cx + hw, cy + h2], [cx, cy + hh], [cx - hw, cy + h2], [cx - hw, cy - h2]]);
            }
            row++;
        }
    }

    //! The agent ring torn into nine segments with slanted ends, two of them knocked inwards, and the 60 ticks.
    private function drawRogueRing(dc as Graphics.Dc) as Void {
        dc.setColor(COLOR_ROGUE_BG, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen(24));
        dc.drawCircle(_centerX, _centerY, sc(216));
        for (var i = 0; i < ROGUE_RING.size(); i += 3) {
            var a = ROGUE_RING[i];
            var b = ROGUE_RING[i + 1];
            var o = ROGUE_RING[i + 2];
            dc.setColor((o == 0) ? COLOR_ROGUE : COLOR_ROGUE_HI, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(pen(6.5));
            clockArc(dc, 223.75 + o, a, b - 1.6);
            var e0 = (b - 1.8) * Math.PI / 180.0;
            var e1 = b * Math.PI / 180.0;
            dc.fillPolygon([[_centerX + sc(227 + o) * Math.sin(e0), _centerY - sc(227 + o) * Math.cos(e0)],
                [_centerX + sc(227 + o) * Math.sin(e1), _centerY - sc(227 + o) * Math.cos(e1)],
                [_centerX + sc(220.5 + o) * Math.sin(e0), _centerY - sc(220.5 + o) * Math.cos(e0)]]);
            dc.setColor((o == 0) ? COLOR_ROGUE_DARK : COLOR_ROGUE_MID, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(pen(1.5));
            clockArc(dc, 216 + o, a + 2.5, b - 2.5);
        }
        for (var i = 0; i < 60; i++) {
            var major = (i % 5 == 0);
            var t = i * Math.PI / 30.0;
            var ux = sc(Math.sin(t));
            var uy = -sc(Math.cos(t));
            var r0 = major ? 206 : 211;
            dc.setColor((i % 15 == 0) ? COLOR_ROGUE : (major ? COLOR_ROGUE_MID : COLOR_ROGUE_DARK), Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(pen((i % 15 == 0) ? 4 : (major ? 2.4 : 1.4)));
            dc.drawLine(_centerX + r0 * ux, _centerY + r0 * uy, _centerX + 214.5 * ux, _centerY + 214.5 * uy);
        }
    }

    //! Arc between two clock angles (0 = 12 o'clock, clockwise) with the current colour and pen. Dc arcs count from 3 o'clock, counter-clockwise.
    private function clockArc(dc as Graphics.Dc, r as Numeric, a0 as Numeric, a1 as Numeric) as Void {
        var g0 = 90.0 - a1;
        var g1 = 90.0 - a0;
        if (g0 < 0) { g0 += 360.0; }
        if (g1 < 0) { g1 += 360.0; }
        dc.drawArc(_centerX, _centerY, sc(r), Graphics.ARC_COUNTER_CLOCKWISE, g0, g1);
    }

    //! Step meter: 30 slanted blades along the bottom, the newest lit one is the brightest.
    private function drawBlades(dc as Graphics.Dc) as Void {
        for (var i = 0; i < BLADES; i++) {
            // One sine and cosine for the middle of the blade; its corners are radii and small offsets across them
            var t = (237.8 - 4 * i) * Math.PI / 180.0;
            var sn = sc(Math.sin(t));
            var cs = sc(Math.cos(t));
            var ox = _centerX + 205 * sn;
            var oy = _centerY - 205 * cs;
            var ix = _centerX + 196 * sn;
            var iy = _centerY - 196 * cs;
            dc.setColor((i < _lit) ? ((i == _lit - 1) ? COLOR_ROGUE_HI : COLOR_ROGUE) : COLOR_ROGUE_OFF, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[ox + 6.44 * cs, oy + 6.44 * sn], [ox - 3.58 * cs, oy - 3.58 * sn], [ix - 6.16 * cs, iy - 6.16 * sn], [ix + 3.42 * cs, iy + 3.42 * sn]]);
        }
    }

    //! Rogue Agent emblem: the whole skull in a five-part red ring. rogue_logo.json holds its convex pieces, ten units per pixel, centred on 0, 0.
    private function drawRogueEmblem(dc as Graphics.Dc) as Void {
        disc(dc, EMBLEM_Y, 98.9, Graphics.COLOR_BLACK);
        dc.setColor(COLOR_ROGUE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen(21.6));
        for (var i = 0; i < 5; i++) {
            var mid = 90.0 - 72 * i;
            if (mid < 0) { mid += 360.0; }
            var from = mid - 28.3;
            if (from < 0) { from += 360.0; }
            dc.drawArc(_centerX, sc(EMBLEM_Y), sc(80.1), Graphics.ARC_COUNTER_CLOCKWISE, from, (mid + 28.3 >= 360) ? mid + 28.3 - 360 : mid + 28.3);
        }
        var data = WatchUi.loadResource(Rez.JsonData.RogueLogo) as Dictionary;
        // The anti-aliased edges of neighbouring pieces leave faint seams; drawing the pieces twice closes them
        drawPieces(dc, data["bone"] as Array, Graphics.COLOR_WHITE);
        drawPieces(dc, data["bone"] as Array, Graphics.COLOR_WHITE);
        drawPieces(dc, data["holes"] as Array, Graphics.COLOR_BLACK);
        drawPieces(dc, data["holes"] as Array, Graphics.COLOR_BLACK);
    }

    private function drawPieces(dc as Graphics.Dc, pieces as Array, color as Number) as Void {
        var k = 0.103 * _scale;
        var cy = sc(EMBLEM_Y);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < pieces.size(); i++) {
            var flat = pieces[i] as Array<Number>;
            var pts = [];
            for (var j = 0; j + 1 < flat.size(); j += 2) {
                pts.add([_centerX + flat[j] * k, cy + flat[j + 1] * k]);
            }
            dc.fillPolygon(pts);
        }
    }

    //! ROGUE AGENT on a slanted plate with a stripe on each side, and the brackets around the time.
    private function drawPlate(dc as Graphics.Dc) as Void {
        slab(dc, 148, 298, COLOR_ROGUE);
        slab(dc, 134, 142, COLOR_ROGUE_MID);
        slab(dc, 304, 312, COLOR_ROGUE_MID);
        dc.setColor(0x140204, Graphics.COLOR_TRANSPARENT);
        spacedText(dc, 227, 359, (_fNightPlate != null) ? _fNightPlate : Graphics.FONT_XTINY, "ROGUE AGENT", 2);
        dc.setColor(COLOR_ROGUE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen(2.4));
        for (var i = 0; i < 2; i++) {
            var x = (i == 0) ? 112 : 342;
            var x1 = (i == 0) ? 121 : 333;
            dc.drawLine(sc(x1), sc(231), sc(x), sc(231));
            dc.drawLine(sc(x), sc(231), sc(x), sc(295));
            dc.drawLine(sc(x), sc(295), sc(x1), sc(295));
        }
    }

    private function slab(dc as Graphics.Dc, x0 as Number, x1 as Number, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[sc(x0 + 8), sc(340)], [sc(x1 + 8), sc(340)], [sc(x1), sc(364)], [sc(x0), sc(364)]]);
    }

    //! Text centred on x with its baseline at `baseline` and extra pixels between the glyphs (Dc has no letter-spacing).
    private function spacedText(dc as Graphics.Dc, x as Number, baseline as Number, font, text as String, spacing as Number) as Void {
        var step = pen(spacing);
        var n = text.length();
        var total = step * (n - 1);
        for (var i = 0; i < n; i++) { total += dc.getTextWidthInPixels(text.substring(i, i + 1), font); }
        var left = sc(x) - total * 0.5;
        var y = sc(baseline) - Graphics.getFontAscent(font);
        for (var i = 0; i < n; i++) {
            var ch = text.substring(i, i + 1);
            dc.drawText(left, y, font, ch, Graphics.TEXT_JUSTIFY_LEFT);
            left += dc.getTextWidthInPixels(ch, font) + step;
        }
    }

    // ================================================================
    //  NIGHT, DYNAMIC LAYER - minute marker, time, fields, battery
    // ================================================================

    private function drawMinuteMarker(dc as Graphics.Dc) as Void {
        var t = System.getClockTime().min * Math.PI / 30.0;
        var sn = sc(Math.sin(t));
        var cs = sc(Math.cos(t));
        var x = _centerX + 216 * sn;
        var y = _centerY - 216 * cs;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[_centerX + 201 * sn, _centerY - 201 * cs], [x - 10.5 * cs, y - 10.5 * sn], [x + 10.5 * cs, y + 10.5 * sn]]);
    }

    private function baseText(dc as Graphics.Dc, x as Numeric, baseline as Numeric, font, text as String, justify as Number, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(sc(x), sc(baseline) - Graphics.getFontAscent(font), font, text, justify);
    }

    public function drawTime(dc as Graphics.Dc) as Void {
        if (!_night) {
            ThemeBase.drawTime(dc);
            return;
        }
        var time = System.getClockTime();
        var timeStr = Lang.format("$1$:$2$", [time.hour.format("%02d"), time.min.format("%02d")]);
        var font = (_fNightTime != null) ? _fNightTime : Graphics.FONT_NUMBER_HOT;
        baseText(dc, 229, 296, font, timeStr, Graphics.TEXT_JUSTIFY_CENTER, 0x6B0A14);
        baseText(dc, 227, 294, font, timeStr, Graphics.TEXT_JUSTIFY_CENTER, 0xFFF1EF);
    }

    public function drawDataFields(dc as Graphics.Dc) as Void {
        if (!_night) {
            ThemeBase.drawDataFields(dc);
            return;
        }
        arcField(dc, _fieldTopLeft, 142.0, -1, 180);
        arcField(dc, _fieldTopRight, 38.0, -1, 180);
        arcField(dc, _fieldBottomLeft, 237.0, 1, 187);
        arcField(dc, _fieldBottomRight, 303.0, 1, 187);
    }

    private function arcField(dc as Graphics.Dc, type as Number, angle as Float, direction as Number, radius as Number) as Void {
        if (type == FIELD_OFF) { return; }
        var data = getFieldDataStr(type);
        var value = data[1] as String;
        if (value.length() == 0) { return; }
        var label = data[0] as String;
        drawTextAlongArc(dc, (label.length() > 0) ? label + " " + value : value, sc(radius), angle, direction, COLOR_ROGUE_TEXT, Graphics.FONT_XTINY);
    }

    //! Weekday, eight slanted battery cells and the percentage in one row under the time.
    public function drawBatteryRow(dc as Graphics.Dc) as Void {
        if (!_night) {
            ThemeBase.drawBatteryRow(dc);
            return;
        }
        var bat = 0;
        var stats = System.getSystemStats();
        if (stats != null && stats.battery != null) { bat = stats.battery.toNumber(); }
        var font = (_fNightSmall != null) ? _fNightSmall : Graphics.FONT_XTINY;
        baseText(dc, 140, 327, font, Gregorian.info(Time.now(), Time.FORMAT_MEDIUM).day_of_week.toUpper(), Graphics.TEXT_JUSTIFY_LEFT, COLOR_ROGUE);
        baseText(dc, 314, 327, font, bat.toString() + "%", Graphics.TEXT_JUSTIFY_RIGHT, COLOR_ROGUE);
        var w = (bat > 99) ? 8.25 : 9.5;    // 100% is wider and leaves less room
        var filled = (bat / 12.5 + 0.5).toNumber();
        for (var i = 0; i < 8; i++) {
            var x = 190 + i * w;
            dc.setColor((i < filled) ? COLOR_ROGUE_HI : COLOR_ROGUE_OFF, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[sc(x + 3), sc(311)], [sc(x + w + 0.6), sc(311)], [sc(x + w - 2.4), sc(326)], [sc(x), sc(326)]]);
        }
    }

    // ================================================================
    //  AOD — Division amber time with rust arcs, red for the Rogue Agent
    // ================================================================

    public function drawAOD(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        var night = isNight();

        var shiftX = (time.min % 5) * 5 - 10;
        var shiftY = (time.min % 7) * 5 - 15;
        var aodCenterX = _centerX + shiftX;
        var aodCenterY = _centerY + shiftY;

        dc.setColor(night ? COLOR_ROGUE_DARK : COLOR_SHD_RUST, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        var aodOuterR = 224 * _scale;
        dc.drawArc(aodCenterX, aodCenterY, aodOuterR, Graphics.ARC_COUNTER_CLOCKWISE, 35, 145);
        dc.drawArc(aodCenterX, aodCenterY, aodOuterR, Graphics.ARC_COUNTER_CLOCKWISE, 155, 265);
        dc.drawArc(aodCenterX, aodCenterY, aodOuterR, Graphics.ARC_COUNTER_CLOCKWISE, 275, 25);

        var timeStr = Lang.format("$1$:$2$", [time.hour.format("%02d"), time.min.format("%02d")]);
        dc.setColor(night ? COLOR_ROGUE_MID : COLOR_SHD_AMBER, Graphics.COLOR_TRANSPARENT);
        dc.drawText(aodCenterX, aodCenterY, Graphics.FONT_NUMBER_HOT, timeStr,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
