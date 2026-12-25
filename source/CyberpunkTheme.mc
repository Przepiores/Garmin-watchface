import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! Cyberpunk theme: the yellow cover-art face.
//!  - towers in a slightly darker yellow stand on both sides, so they never run under the time;
//!  - a readout plate with the four data fields sits above the time, which is black with a cyan shadow and has no glitch;
//!  - the step meter is the city skyline: 24 buildings, black with lit windows up to the progress, pink for the next one, with a STEPS flag above it;
//!  - the battery notches and the word POWER on the black base are the only glitched elements: slabs of them are shifted over pink and
//!    cyan ghosts. The percentage stays whole so that it can be read.
//! Geometry is given in 454 px units (the approved preview) and multiplied by _scale.
class CyberpunkTheme extends ThemeBase {

    // ── Palette: cover-art yellow, blue-black, cyan and pink neon ───
    private const COLOR_YELLOW    = 0xFCF604;
    private const COLOR_BLACK     = 0x000211;   // the blue-black of the cover art bar
    private const COLOR_CYAN      = 0x19C9DD;
    private const COLOR_PINK      = 0xF0286E;
    private const COLOR_BEAM      = 0xF6EC00;   // wide diagonal light beam
    private const COLOR_FAR       = 0xE8DB00;   // far tower fill
    private const COLOR_NEAR      = 0xD8CA00;   // near tower fill
    private const COLOR_NEAR_DARK = 0xBFB100;   // shaded side of the near towers, antennas
    private const COLOR_UNBUILT   = 0xC9BD00;   // skyline buildings not reached yet
    private const COLOR_RAIL      = 0x0F7E8A;   // dividers
    private const COLOR_NOTCH_OFF = 0x23304A;
    private const COLOR_AOD       = 0xA8A200;
    private const COLOR_AOD_ARC   = 0x5A5600;

    // Background towers, x / top / width
    private const FAR_TOWERS  = [18, 226, 34, 52, 186, 26, 92, 256, 16, 366, 250, 16, 386, 190, 28, 418, 234, 26];
    // x / top / width / roof: 0 flat, 1 stepped crown, 2 flat with an antenna, 3 slanted
    private const NEAR_TOWERS = [20, 268, 24, 0, 46, 196, 26, 2, 74, 288, 22, 1, 358, 292, 22, 1, 382, 184, 28, 2, 412, 262, 20, 3];
    private const GROUND = 394;   // baseline of the towers and the skyline
    private const HEIGHTS = [30, 41, 28, 51, 35, 46, 56, 33, 43, 28, 48, 38, 54, 30, 46, 35, 51, 28, 43, 56, 33, 41, 48, 30];

    private const FONT_EM_TO_SIZE = 1.172;   // RobotoCondensedBold: vector font size (line height) per em

    // Layout, 454 px units
    private const CELL_X = 106;     // centre of the first cell of the plate
    private const CELL_W = 79.5;
    // Glitch of the battery row: y / height / shift / ghost offset of every slab. The bar covers y 405..417, the text the rest.
    private const BAR_SLABS  = [402, 7, 0, 1.6, 409, 4, 9, 4, 413, 6, 0, 1.6];
    private const TEXT_SLABS = [419, 8, 0, 1.6, 427, 3, -6, 3, 430, 16, 0, 1.6];

    private var _fTime  as Graphics.VectorFont or Null = null;   // 124 px
    private var _fValue as Graphics.VectorFont or Null = null;   // 23 px
    private var _fLabel as Graphics.VectorFont or Null = null;   // 14 px
    private var _fTitle as Graphics.VectorFont or Null = null;   // 19 px
    private var _fSmall as Graphics.VectorFont or Null = null;   // 18 px
    private var _fPower as Graphics.VectorFont or Null = null;   // 22 px

    private var _steps    as Number = 0;
    private var _goal     as Number = 10000;
    private var _litCount as Number = -1;   // skyline buildings currently black in the static buffer
    private var _bat      as Number = -1;   // battery percentage in the static buffer

    public function initialize() {
        ThemeBase.initialize();
        _colorPrimary   = COLOR_BLACK;
        _colorSecondary = COLOR_AOD;
        _colorAccent    = COLOR_CYAN;
        _colorDim       = COLOR_AOD_ARC;
        _colorAlert     = COLOR_PINK;
        _colorTime      = COLOR_BLACK;
    }

    // ================================================================
    //  RESOURCES - fonts exist only while the theme is active
    // ================================================================

    public function loadResources() as Void {
        readSteps();
        _litCount = litBuildings();
        _bat = readBattery();
        _fTime  = makeFont(124);
        _fValue = makeFont(23);
        _fLabel = makeFont(14);
        _fTitle = makeFont(19);
        _fSmall = makeFont(18);
        _fPower = makeFont(22);
        ThemeBase.loadResources();
    }

    public function unloadResources() as Void {
        ThemeBase.unloadResources();
        _fTime = null;
        _fValue = null;
        _fLabel = null;
        _fTitle = null;
        _fSmall = null;
        _fPower = null;
        _litCount = -1;
        _bat = -1;
    }

    //! px is the em size of the preview font; a Garmin vector font is sized by line height, which for Roboto is 1.172 em.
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

    // ================================================================
    //  STEP METER - the number of black buildings lives in the static buffer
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

    private function litBuildings() as Number {
        var n = _steps * HEIGHTS.size() / _goal;
        return (n > HEIGHTS.size()) ? HEIGHTS.size() : n;
    }

    private function readBattery() as Number {
        var stats = System.getSystemStats();
        if (stats != null && stats.battery != null) { return stats.battery.toNumber(); }
        return 0;
    }

    //! Re-render the static buffer only when the number of black buildings or the battery percentage changes.
    public function drawStaticLayer(dc as Graphics.Dc) as Void {
        readSteps();
        var lit = litBuildings();
        var bat = readBattery();
        if (lit != _litCount || bat != _bat) {
            _litCount = lit;
            _bat = bat;
            renderStaticBuffer();
        }
        ThemeBase.drawStaticLayer(dc);
    }

    //! The skyline replaces the progress arc of ThemeBase.
    public function drawProgressArc(dc as Graphics.Dc) as Void {}

    // ================================================================
    //  STATIC LAYER - yellow face, towers, readout plate, skyline, battery row
    // ================================================================

    public function drawBackground(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        dc.setColor(COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(_centerX, _centerY, _screenWidth / 2);

        dc.setColor(COLOR_BEAM, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[s(0), s(300)], [s(454), s(210)], [s(454), s(404)], [s(0), s(404)]]);
        dc.setColor(COLOR_FAR, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < FAR_TOWERS.size(); i += 3) {
            dc.fillRectangle(s(FAR_TOWERS[i]), s(FAR_TOWERS[i + 1]), s(FAR_TOWERS[i + 2]), s(GROUND - FAR_TOWERS[i + 1]));
        }
        for (var i = 0; i < NEAR_TOWERS.size(); i += 4) {
            drawTower(dc, i / 4, NEAR_TOWERS[i], NEAR_TOWERS[i + 1], NEAR_TOWERS[i + 2], NEAR_TOWERS[i + 3]);
        }

        drawTitle(dc);
        drawPlate(dc);
        drawSkyline(dc);
        drawPower(dc);
    }

    private function s(v as Numeric) as Number {
        return (v * _scale + 0.5).toNumber();
    }

    //! Near tower: body, shaded side, an irregular pattern of lit windows and, for roof 2, the antenna.
    private function drawTower(dc as Graphics.Dc, index as Number, x as Number, top as Number, w as Number, roof as Number) as Void {
        dc.setColor(COLOR_NEAR, Graphics.COLOR_TRANSPARENT);
        if (roof == 1) {
            dc.fillRectangle(s(x), s(top + 10), s(w), s(GROUND - top - 10));
            dc.fillRectangle(s(x + w * 0.2), s(top), s(w * 0.6), s(11));
        } else if (roof == 3) {
            dc.fillPolygon([[s(x), s(GROUND)], [s(x), s(top + 8)], [s(x + w), s(top)], [s(x + w), s(GROUND)]]);
        } else {
            dc.fillRectangle(s(x), s(top), s(w), s(GROUND - top));
        }
        dc.setColor(COLOR_NEAR_DARK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(s(x + w * 0.6), s(top + 10), s(w * 0.4), s(GROUND - top - 10));
        if (roof == 2) {
            var ax = x + w / 2.0;
            dc.setPenWidth(px(2.4));
            dc.drawLine(s(ax), s(top), s(ax), s(top - 18));
            dc.setColor(COLOR_PINK, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(s(ax), s(top - 18), 3.2 * _scale);
        }
        dc.setColor(COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        for (var y = top + 18; y < GROUND - 6; y += 13) {
            for (var i = 0; i < 3; i++) {
                if ((y * 7 + i * 5 + index * 3) % 5 < 3) {
                    dc.fillRectangle(s(x + 4 + i * (w - 8) / 3.0), s(y), px(3.6), px(5));
                }
            }
        }
    }

    //! NIGHT CITY between two slanted bars, above the plate.
    private function drawTitle(dc as Graphics.Dc) as Void {
        dc.setColor(COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, 80 * _scale, pick(_fTitle, Graphics.FONT_XTINY), "NIGHT CITY", Graphics.TEXT_JUSTIFY_CENTER, 5);
        dc.fillPolygon([[s(108), s(70)], [s(144), s(70)], [s(140), s(76)], [s(108), s(76)]]);
        dc.fillPolygon([[s(314), s(70)], [s(346), s(70)], [s(346), s(76)], [s(310), s(76)]]);
    }

    //! The black plate with two cut corners over its cyan shadow, and the dividers between the four cells.
    private function drawPlate(dc as Graphics.Dc) as Void {
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[s(78), s(98)], [s(385), s(98)], [s(385), s(142)], [s(371), s(156)], [s(69), s(156)], [s(69), s(107)]]);
        dc.setColor(COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[s(76), s(93)], [s(385), s(93)], [s(385), s(137)], [s(371), s(151)], [s(65), s(151)], [s(65), s(104)]]);
        dc.setColor(COLOR_RAIL, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(1.5));
        for (var i = 1; i < 4; i++) {
            var dx = s(CELL_X + CELL_W * i - 39.7);
            dc.drawLine(dx, s(102), dx, s(142));
        }
    }

    //! Skyline: black with lit windows up to the progress, pink for the next one, darker yellow for the rest, then the black base.
    private function drawSkyline(dc as Graphics.Dc) as Void {
        for (var i = 0; i < HEIGHTS.size(); i++) {
            var x = 107 + 10 * i;
            var top = GROUND - HEIGHTS[i];
            var color = COLOR_UNBUILT;
            if (i < _litCount) {
                color = COLOR_BLACK;
            } else if (i == _litCount) {
                color = COLOR_PINK;
            }
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(s(x), s(top), px(9.2), s(HEIGHTS[i]));
            if (i < _litCount) {
                for (var y = top + 5; y < GROUND - 5; y += 7) {
                    dc.setColor((y % 3 != 0) ? COLOR_YELLOW : COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(s(x + 1.8), s(y), px(2), px(3));
                    if (y % 2 != 0) {
                        dc.setColor(COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
                        dc.fillRectangle(s(x + 5.4), s(y), px(2), px(3));
                    }
                }
            }
        }
        dc.setColor(COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, s(GROUND), _screenWidth, _screenHeight - s(GROUND));
        dc.setColor(COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, s(GROUND + 4), _screenWidth, px(2));
    }

    //! Battery: ten slanted notches and POWER with the percentage. Each slab of the notches and of the word is clipped
    //! and drawn as a pink ghost, a cyan ghost and the row itself.
    private function drawPower(dc as Graphics.Dc) as Void {
        for (var i = 0; i < BAR_SLABS.size(); i += 4) {
            clipSlab(dc, BAR_SLABS[i], BAR_SLABS[i + 1]);
            var dx = BAR_SLABS[i + 2];
            var g = BAR_SLABS[i + 3];
            drawNotches(dc, dx - g, COLOR_PINK, -1);
            drawNotches(dc, dx + g, COLOR_CYAN, -1);
            drawNotches(dc, dx, COLOR_YELLOW, COLOR_NOTCH_OFF);
        }
        var font = pick(_fPower, Graphics.FONT_XTINY);
        // Only the word is cut into slabs: shifted slabs made the digits unreadable (a 5 looked like a 3)
        var word = "POWER ";
        var value = _bat.toString() + "%";
        var step = spacingPx(1);
        var wordW = spacedWidth(dc, word, font, step) + step;
        var left = 227 * _scale - (wordW + spacedWidth(dc, value, font, step)) / 2;
        for (var i = 0; i < TEXT_SLABS.size(); i += 4) {
            clipSlab(dc, TEXT_SLABS[i], TEXT_SLABS[i + 1]);
            drawGhosted(dc, left + TEXT_SLABS[i + 2] * _scale, font, word, TEXT_SLABS[i + 3]);
        }
        dc.clearClip();
        drawGhosted(dc, left + wordW, font, value, 1);
        dc.setColor(COLOR_PINK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(s(106), s(410), s(18), px(3));
        dc.fillRectangle(s(304), s(433), s(14), px(3));
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(s(330), s(409), s(24), px(2));
        dc.fillRectangle(s(140), s(429), s(12), px(2));
    }

    //! Text of the battery row over a pink ghost on the left and a cyan one on the right, g units away.
    private function drawGhosted(dc as Graphics.Dc, x as Numeric, font, text as String, g as Numeric) as Void {
        dc.setColor(COLOR_PINK, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, x - g * _scale, 440 * _scale, font, text, Graphics.TEXT_JUSTIFY_LEFT, 1);
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, x + g * _scale, 440 * _scale, font, text, Graphics.TEXT_JUSTIFY_LEFT, 1);
        dc.setColor(COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, x, 440 * _scale, font, text, Graphics.TEXT_JUSTIFY_LEFT, 1);
    }

    private function clipSlab(dc as Graphics.Dc, y as Number, h as Number) as Void {
        dc.setClip(s(90), s(y), s(274), s(y + h) - s(y));
    }

    //! The ten notches shifted by dx. off = -1 leaves the empty ones out.
    private function drawNotches(dc as Graphics.Dc, dx as Numeric, on as Number, off as Number) as Void {
        var filled = (_bat + 5) / 10;
        for (var i = 0; i < 10; i++) {
            var color = (i < filled) ? on : off;
            if (color < 0) { continue; }
            var x = 17 * i + dx;
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[s(143 + x), s(405)], [s(158 + x), s(405)], [s(155 + x), s(417)], [s(140 + x), s(417)]]);
        }
    }

    // ================================================================
    //  DYNAMIC LAYER - steps flag, time, plate values
    // ================================================================

    //! STEPS flag on a pink pole above the building being built; the flag stays between the side towers.
    public function drawCenterElement(dc as Graphics.Dc) as Void {
        var i = (_litCount < HEIGHTS.size()) ? _litCount : HEIGHTS.size() - 1;
        if (i < 0) { i = 0; }
        var pole = 111.6 + 10 * i;
        dc.setColor(COLOR_PINK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(2.4));
        dc.drawLine(s(pole), s(GROUND - HEIGHTS[i]), s(pole), s(318));

        var x = pole;
        if (x < 175) { x = 175; }
        if (x > 279) { x = 279; }
        dc.setColor(COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[s(x - 54), s(294)], [s(x + 60), s(294)], [s(x + 60), s(314)], [s(x + 52), s(322)], [s(x - 60), s(322)], [s(x - 60), s(300)]]);
        var pct = _steps * 100 / _goal;
        if (pct > 999) { pct = 999; }   // keeps the text inside the flag
        dc.setColor(COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, x * _scale, 314 * _scale, pick(_fSmall, Graphics.FONT_XTINY),
            (WatchUi.loadResource(Rez.Strings.LabelSteps) as String) + " " + pct.toString() + "%", Graphics.TEXT_JUSTIFY_CENTER, 1);
    }

    //! Black time with a cyan shadow 6 px right and 5 px down, like the shadow of the game logo.
    public function drawTime(dc as Graphics.Dc) as Void {
        var time = System.getClockTime();
        var timeStr = Lang.format("$1$:$2$", [time.hour.format("%02d"), time.min.format("%02d")]);
        var font = pick(_fTime, Graphics.FONT_NUMBER_HOT);
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX + 6 * _scale, 273 * _scale, font, timeStr, Graphics.TEXT_JUSTIFY_CENTER, 0);
        dc.setColor(COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, _centerX, 268 * _scale, font, timeStr, Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    public function drawDataFields(dc as Graphics.Dc) as Void {
        drawCell(dc, 0, _fieldTopLeft);
        drawCell(dc, 1, _fieldTopRight);
        drawCell(dc, 2, _fieldBottomLeft);
        drawCell(dc, 3, _fieldBottomRight);
    }

    //! One cell of the plate: the label (cyan) over the value (yellow), both centred. A date without a label gets the weekday.
    private function drawCell(dc as Graphics.Dc, index as Number, type as Number) as Void {
        if (type == FIELD_OFF) { return; }
        var data = getFieldDataStr(type);
        var value = data[1] as String;
        if (value.length() == 0) { return; }
        var label = data[0] as String;
        if (label.length() == 0 && type == FIELD_DATE) {
            label = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM).day_of_week.toUpper();
        }
        var cx = (CELL_X + CELL_W * index) * _scale;
        if (label.length() > 0) {
            dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
            drawBaselineText(dc, cx, 113 * _scale, pick(_fLabel, Graphics.FONT_XTINY), label, Graphics.TEXT_JUSTIFY_CENTER, 1);
        }
        dc.setColor(COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        drawBaselineText(dc, cx, ((label.length() > 0) ? 140 : 131) * _scale, pick(_fValue, Graphics.FONT_XTINY), value, Graphics.TEXT_JUSTIFY_CENTER, 0);
    }

    //! The battery row is part of the static layer (see drawPower()).
    public function drawBatteryRow(dc as Graphics.Dc) as Void {}

    // ================================================================
    //  AOD - a yellow face would burn in, so only the time and three rim arcs, shifted every minute
    // ================================================================

    public function drawAOD(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        var time = System.getClockTime();
        var cx = _centerX + (time.min % 5) * 5 - 10;
        var cy = _centerY + (time.min % 7) * 5 - 15;

        dc.setColor(COLOR_AOD_ARC, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(px(2));
        var r = 224 * _scale;
        dc.drawArc(cx, cy, r, Graphics.ARC_COUNTER_CLOCKWISE, 35, 145);
        dc.drawArc(cx, cy, r, Graphics.ARC_COUNTER_CLOCKWISE, 155, 265);
        dc.drawArc(cx, cy, r, Graphics.ARC_COUNTER_CLOCKWISE, 275, 25);

        var timeStr = Lang.format("$1$:$2$", [time.hour.format("%02d"), time.min.format("%02d")]);
        dc.setColor(COLOR_AOD, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, pick(_fTime, Graphics.FONT_NUMBER_HOT), timeStr, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ================================================================
    //  TEXT HELPERS
    // ================================================================

    private function px(v as Numeric) as Number {
        var p = (v * _scale + 0.5).toNumber();
        return (p < 1) ? 1 : p;
    }

    private function pick(font, fallback) {
        return (font != null) ? font : fallback;
    }

    //! Letter-spacing in device pixels: scaled like the layout but never below 1 px (0 would drop the spacing on small screens).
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
