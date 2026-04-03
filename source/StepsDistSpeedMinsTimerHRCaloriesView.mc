// Steps Dist Speed Mins + Timer Heart Rate Calories - Combined Data Field
//
// Rendering model:
// - Top half (full-screen mode): reuse TimerHRCaloriesField's "TOP SLOT" layout,
//   but draw both halves in one app by splitting the full height into two equal halves.
// - Bottom half (full-screen mode): reuse StepsDistSpeedMinsField's "BOTTOM SLOT" layout.
//
// Heart Rate tweak:
// - The original two-app (top/bottom) split prevented Heart Rate from visually centering.
//   In the combined app we shift Heart Rate label + value down by ~12px (+HR_SHIFT_PX).

import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;
import Toybox.WatchUi;

class StepsDistSpeedMinsTimerHRCaloriesView extends WatchUi.DataField {

    private const HR_SHIFT_PX = 12;

    // ── Render-mode state ────────────────────────────────────────────────
    private var _fullMode   as Boolean; // dc height large => full-screen rendering
    private var _renderTimer as Boolean;
    private var _renderSteps as Boolean;

    // ── Timer / HR / Calories (top half) ─────────────────────────────────
    private var _hrZones        as Array<Number> or Null;
    private var _currentHR      as Number or Null;
    private var _avgHR          as Number or Null;
    private var _maxHR          as Number or Null;
    private var _sessionCals    as Number or Null;
    private var _dailyCals      as Number or Null;
    private var _timerMs        as Number or Long or Null;
    private var _dailyActMins   as Number or Null;

    private var _historicalActiveSecs as Number;
    private var _historyCounter       as Number;

    // Layout positions (centre + side columns for the Timer section)
    private var _xCenter     as Number;
    private var _xLeft       as Number;
    private var _xRight      as Number;
    private var _xInnerLeft  as Number;
    private var _xInnerRight as Number;

    private var _yHRVal      as Number;
    private var _yHRLabel    as Number;
    private var _yTimerVal   as Number;
    private var _yTimerLabel as Number;
    private var _yDlyMinsVal as Number;
    private var _yDlyMinsLbl as Number;

    private var _ySideOuterVal as Number;
    private var _ySideOuterLbl as Number;
    private var _ySideInnerVal as Number;
    private var _ySideInnerLbl as Number;

    // ── Steps / Distance / Speed / Intensity mins (bottom half) ─────────
    private var _timeStr    as String;
    private var _stepsStr   as String;
    private var _actSteps   as String;
    private var _distNum    as String;
    private var _speedNum   as String;

    private var _baselineSteps  as Number;
    private var _baselineDistCm as Number;
    private var _modMin     as String;
    private var _vigMin     as String;
    private var _totMin     as String;
    private var _weekMinsStr as String;

    private var _imBaselineSet  as Boolean;
    private var _imBaseMod      as Number;
    private var _imBaseVig      as Number;

    private var _prevMod           as Number;
    private var _prevVig           as Number;
    private var _totColor          as Number;
    private var _lastAwardedMs     as Number;
    private const TOT_TIMEOUT_MS   = 120000;   // 2 minutes in milliseconds

    private var _speedSamples   as Array<Dictionary<Symbol, Number>>;
    private const SPEED_WINDOW_MS  = 15000;  // 15-second rolling window
    private const MAX_SPEED_SAMPLES = 20;

    // Steps layout positions (triangle peaks/bases + header row), absolute Y
    private var _steps_xLeftPeak  as Number;
    private var _steps_xRightPeak as Number;
    private var _steps_xSpread    as Number;
    private var _steps_xLeftA     as Number;
    private var _steps_xLeftB     as Number;
    private var _steps_xRightA    as Number;
    private var _steps_xRightB    as Number;
    private var _steps_yTime       as Number;
    private var _steps_yDailySteps as Number;
    private var _steps_yWeekMins   as Number;
    private var _steps_yPeak       as Number;
    private var _steps_yBase       as Number;
    private var _steps_labelOff    as Number;

    public function initialize() {
        DataField.initialize();

        // Timer section
        _hrZones      = null;
        _currentHR    = null;
        _avgHR        = null;
        _maxHR        = null;
        _sessionCals  = null;
        _dailyCals    = null;
        _timerMs      = null;
        _dailyActMins = null;
        _historicalActiveSecs = 0;
        _historyCounter       = 60; // trigger immediate refresh on first compute()

        _xCenter     = 0;
        _xLeft       = 0;
        _xRight      = 0;
        _xInnerLeft  = 0;
        _xInnerRight = 0;

        _yHRVal      = 0;
        _yHRLabel    = 0;
        _yTimerVal   = 0;
        _yTimerLabel = 0;
        _yDlyMinsVal = 0;
        _yDlyMinsLbl = 0;

        _ySideOuterVal = 0;
        _ySideOuterLbl = 0;
        _ySideInnerVal = 0;
        _ySideInnerLbl = 0;

        // Steps section
        _timeStr    = "--:--";
        _stepsStr   = "---";
        _actSteps   = "0";
        _distNum    = "0.00";
        _speedNum   = "0.0";

        _baselineSteps  = 0;
        _baselineDistCm = 0;
        _modMin      = "0";
        _vigMin      = "0";
        _totMin      = "0";
        _weekMinsStr = "0/150m";

        _imBaselineSet  = false;
        _imBaseMod      = 0;
        _imBaseVig      = 0;

        _prevMod       = 0;
        _prevVig       = 0;
        _totColor      = Graphics.COLOR_WHITE;
        _lastAwardedMs = 0;

        _speedSamples   = [] as Array<Dictionary<Symbol, Number>>;

        // Layout placeholders
        _fullMode = false;
        _renderTimer = false;
        _renderSteps = false;

        _steps_xLeftPeak  = 0;
        _steps_xRightPeak = 0;
        _steps_xSpread    = 0;
        _steps_xLeftA     = 0;
        _steps_xLeftB     = 0;
        _steps_xRightA    = 0;
        _steps_xRightB    = 0;

        _steps_yTime       = 0;
        _steps_yDailySteps = 0;
        _steps_yWeekMins   = 0;
        _steps_yPeak       = 0;
        _steps_yBase       = 0;
        _steps_labelOff    = 0;
    }

    public function onLayout(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();

        // Centre + side cols for Timer section (same x math as TimerHRCaloriesView)
        _xCenter     = w / 2;
        _xLeft       = (w * 27) / 100;
        _xRight      = (w * 73) / 100;
        _xInnerLeft  = (w * 18) / 100;
        _xInnerRight = (w * 82) / 100;

        // Detect whether the SDK gives us full-screen height or half-screen height.
        // Empirically Venu 3 half-slot is ~227px; full-screen is roughly double.
        _fullMode = h > 350;

        var flags     = getObscurityFlags();
        var inBotSlot = (flags & OBSCURE_BOTTOM) != 0;

        if (_fullMode) {
            _renderTimer = true;
            _renderSteps = true;

            var halfH = h / 2;

            // Timer section uses TimerHRCaloriesView's TOP SLOT branch,
            // but calculated for the top half height.
            _yDlyMinsLbl   = (halfH *  5) / 100;
            _yDlyMinsVal   = (halfH * 15) / 100;
            _yTimerLabel   = (halfH * 34) / 100;
            _yTimerVal     = (halfH * 46) / 100;
            _yHRLabel      = (halfH * 61) / 100 + HR_SHIFT_PX; // shifted down
            _yHRVal        = (halfH * 68) / 100 + HR_SHIFT_PX; // shifted down

            _ySideOuterLbl = (halfH * 36) / 100;
            _ySideOuterVal = (halfH * 47) / 100;

            _ySideInnerLbl = (halfH * 68) / 100;
            _ySideInnerVal = (halfH * 80) / 100;

            // Steps section uses StepsDistSpeedMinsView's BOTTOM SLOT branch.
            // Convert from "slot-local" y to "full-screen" y by adding the top-half offset.
            _steps_xLeftPeak  = (w * 27) / 100 - 9;
            _steps_xRightPeak = (w * 73) / 100 + 9;
            _steps_xSpread    = (w * 11) / 100;
            _steps_xLeftA     = _steps_xLeftPeak  - _steps_xSpread;
            _steps_xLeftB     = _steps_xLeftPeak  + _steps_xSpread;
            _steps_xRightA    = _steps_xRightPeak - _steps_xSpread;
            _steps_xRightB    = _steps_xRightPeak + _steps_xSpread;

            var bottomLocalYTime       = (halfH * 76) / 100 - 10;
            var bottomLocalYDailySteps = (halfH * 61) / 100 - 17;
            var bottomLocalYPeak       = (halfH * 40) / 100 - 25;
            var bottomLocalYBase       = (halfH * 13) / 100 - 35;
            var labelOff               = 36;
            var bottomLocalYWeekMins  = bottomLocalYDailySteps - 41;

            // Absolute Y positions
            _steps_yTime       = halfH + bottomLocalYTime;
            _steps_yDailySteps = halfH + bottomLocalYDailySteps;
            _steps_yWeekMins   = halfH + bottomLocalYWeekMins;
            _steps_yPeak       = halfH + bottomLocalYPeak;
            _steps_yBase       = halfH + bottomLocalYBase;
            _steps_labelOff    = labelOff;

        } else {
            // Fallback: we can only render within the half that the SDK gives us.
            _renderTimer = !inBotSlot;
            _renderSteps = inBotSlot;

            if (_renderTimer) {
                // Timer section TOP layout within this half.
                _yDlyMinsLbl   = (h *  5) / 100;
                _yDlyMinsVal   = (h * 15) / 100;
                _yTimerLabel   = (h * 34) / 100;
                _yTimerVal     = (h * 46) / 100;
                _yHRLabel      = (h * 61) / 100 + HR_SHIFT_PX;
                _yHRVal        = (h * 68) / 100 + HR_SHIFT_PX;

                _ySideOuterLbl = (h * 36) / 100;
                _ySideOuterVal = (h * 47) / 100;

                _ySideInnerLbl = (h * 68) / 100;
                _ySideInnerVal = (h * 80) / 100;
            }

            if (_renderSteps) {
                // Steps section BOTTOM slot layout within this half.
                _steps_xLeftPeak  = (w * 27) / 100 - 9;
                _steps_xRightPeak = (w * 73) / 100 + 9;
                _steps_xSpread    = (w * 11) / 100;
                _steps_xLeftA     = _steps_xLeftPeak  - _steps_xSpread;
                _steps_xLeftB     = _steps_xLeftPeak  + _steps_xSpread;
                _steps_xRightA    = _steps_xRightPeak - _steps_xSpread;
                _steps_xRightB    = _steps_xRightPeak + _steps_xSpread;

                _steps_yTime       = (h * 76) / 100 - 10;
                _steps_yDailySteps = (h * 61) / 100 - 17;
                _steps_yPeak       = (h * 40) / 100 - 25;
                _steps_yBase       = (h * 13) / 100 - 35;
                _steps_labelOff    = 36;
                _steps_yWeekMins   = _steps_yDailySteps - 41;
            }
        }
    }

    public function compute(info as Activity.Info) as Void {
        // ── Timer section ───────────────────────────────────────────────
        _currentHR   = info.currentHeartRate;
        _avgHR       = info.averageHeartRate;
        _maxHR       = info.maxHeartRate;
        _timerMs     = info.timerTime;
        _sessionCals = info.calories;

        var amInfo  = ActivityMonitor.getInfo();
        _dailyCals  = amInfo.calories;

        // Daily active minutes = sum(saved activity durations today) + current timer time.
        _historyCounter = _historyCounter + 1;
        if (_historyCounter >= 60) {
            _historyCounter = 0;
            _historicalActiveSecs = sumTodayActivitySecs();
        }

        var timerVal = _timerMs;
        var currentSecs = (timerVal != null) ? (timerVal / 1000).toNumber() : 0;
        _dailyActMins = (_historicalActiveSecs + currentSecs) / 60;

        // HR zones for colouring.
        _hrZones = UserProfile.getHeartRateZones(UserProfile.getCurrentSport());

        // ── Steps section ───────────────────────────────────────────────

        // Time of day
        var clock   = System.getClockTime();
        var hour    = clock.hour;
        var minute  = clock.min;
        var devSet  = System.getDeviceSettings();
        if (!devSet.is24Hour) {
            var ampm = "AM";
            if (hour >= 12) {
                ampm = "PM";
                if (hour > 12) { hour = hour - 12; }
            }
            if (hour == 0) { hour = 12; }
            _timeStr = hour.format("%d") + ":" + minute.format("%02d") + " " + ampm;
        } else {
            _timeStr = hour.format("%02d") + ":" + minute.format("%02d");
        }

        // Daily steps / step goal
        var dailySteps = 0;
        var stepGoal   = 0;
        if (amInfo.steps != null) { dailySteps = amInfo.steps; }
        if (amInfo.stepGoal != null) { stepGoal = amInfo.stepGoal; }

        var goalK = (stepGoal / 1000).format("%d") + "k";
        _stepsStr = dailySteps.format("%d") + "/" + goalK;

        // Weekly intensity minutes total vs goal
        var weekMin     = amInfo.activeMinutesWeek;
        var weekMinsGoal = amInfo.activeMinutesWeekGoal;
        var weekTotal   = (weekMin     != null) ? weekMin.total : 0;
        var weekGoal    = (weekMinsGoal != null) ? weekMinsGoal : 150;
        _weekMinsStr = weekTotal.format("%d") + "/" + weekGoal.format("%d") + "m";

        // Intensity-minutes delta from baseline
        var modDelta = 0;
        var vigDelta = 0;
        if (info.timerState != null && info.timerState == Activity.TIMER_STATE_ON) {
            if (weekMin != null) {
                modDelta = weekMin.moderate - _imBaseMod;
                vigDelta = weekMin.vigorous  - _imBaseVig;
                if (modDelta < 0) { modDelta = 0; }
                if (vigDelta < 0) { vigDelta = 0; }
            }
        }

        var totDelta = modDelta + (vigDelta * 2);
        _modMin = modDelta.format("%d");
        _vigMin = vigDelta.format("%d");
        _totMin = totDelta.format("%d");

        // Tot colour: detect which counter ticked up
        var nowForColor = System.getTimer();
        var vigTicked = (vigDelta > _prevVig);
        var modTicked = (modDelta > _prevMod);
        if (vigTicked) {
            _totColor      = Graphics.COLOR_RED;
            _lastAwardedMs = nowForColor;
        } else if (modTicked) {
            _totColor      = Graphics.COLOR_GREEN;
            _lastAwardedMs = nowForColor;
        } else if ((nowForColor - _lastAwardedMs) > TOT_TIMEOUT_MS) {
            _totColor = Graphics.COLOR_WHITE;
        }

        _prevMod = modDelta;
        _prevVig = vigDelta;

        // Activity steps + distance (baseline-subtracted)
        var currentSteps  = _baselineSteps;
        var currentDistCm = _baselineDistCm;
        if (amInfo.steps != null) { currentSteps  = amInfo.steps; }
        if (amInfo.distance != null) { currentDistCm = amInfo.distance; }

        var sessionSteps  = currentSteps  - _baselineSteps;
        var sessionDistCm = currentDistCm - _baselineDistCm;
        if (sessionSteps  < 0) { sessionSteps  = 0; }
        if (sessionDistCm < 0) { sessionDistCm = 0; }

        var distMiles = sessionDistCm.toFloat() / 160934.4f;
        _actSteps = sessionSteps.format("%d");
        _distNum  = distMiles.format("%.2f");

        // Rolling speed based on distance deltas (15 seconds)
        if (info.timerState != null && info.timerState == Activity.TIMER_STATE_ON) {
            var nowMs = System.getTimer();
            var sample = { :distCm => sessionDistCm, :time => nowMs };
            _speedSamples.add(sample);

            var cutoff = nowMs - SPEED_WINDOW_MS;
            while (_speedSamples.size() > 0) {
                var first = _speedSamples[0] as Dictionary<Symbol, Number>;
                if ((first[:time] as Number) >= cutoff) { break; }
                _speedSamples.remove(_speedSamples[0]);
            }

            while (_speedSamples.size() > MAX_SPEED_SAMPLES) {
                _speedSamples.remove(_speedSamples[0]);
            }

            var speedMph = 0.0f;
            if (_speedSamples.size() >= 2) {
                var oldest  = _speedSamples[0] as Dictionary<Symbol, Number>;
                var newest  = _speedSamples[_speedSamples.size() - 1] as Dictionary<Symbol, Number>;
                var deltaCm = (newest[:distCm] as Number) - (oldest[:distCm] as Number);
                var deltaMs = (newest[:time]   as Number) - (oldest[:time]   as Number);
                speedMph = (deltaCm.toFloat() / (deltaMs.toFloat() + 1.0f)) * (3600000.0f / 160934.4f);
            }
            if (speedMph >= 0.0f) { _speedNum = speedMph.format("%.1f"); }
        } else {
            _speedNum = "0.0";
        }
    }

    // Return zone colour for a given HR value.
    private function getZoneColor(hr as Number or Null, defaultColor as Number) as Number {
        if (hr == null) { return defaultColor; }
        var zones = _hrZones;
        if (zones == null) { return defaultColor; }
        if (hr < zones[0])  { return defaultColor; }           // below zone 1
        if (hr <= zones[1]) { return Graphics.COLOR_LT_GRAY; } // zone 1
        if (hr <= zones[2]) { return Graphics.COLOR_BLUE; }    // zone 2
        if (hr <= zones[3]) { return Graphics.COLOR_GREEN; }   // zone 3
        if (hr <= zones[4]) { return Graphics.COLOR_ORANGE; }  // zone 4
        return Graphics.COLOR_RED;                              // zone 5
    }

    // Timer format: H:MM:SS or M:SS
    private function fmtTimer(ms as Number or Long) as String {
        var s  = (ms / 1000).toNumber();
        var hh = s / 3600;
        var m  = (s % 3600) / 60;
        var ss = s % 60;
        if (hh > 0) {
            return hh.format("%d") + ":" + m.format("%02d") + ":" + ss.format("%02d");
        }
        return m.format("%d") + ":" + ss.format("%02d");
    }

    // Active Min format (no 'm' suffix).
    private function fmtMins(totalMinutes as Number) as String {
        var hh = totalMinutes / 60;
        var m  = totalMinutes % 60;
        if (hh > 0) {
            return hh.format("%d") + "h" + m.format("%02d");
        }
        return m.format("%d");
    }

    // Iterate all saved activities for today and return the total elapsed seconds.
    private function sumTodayActivitySecs() as Number {
        var currentOffset = System.getClockTime().timeZoneOffset;

        // Persist the minimum (most-negative = standard-time) offset.
        var storage = Application.Storage;
        var stored = storage.getValue("baseTzOffset");
        var baseOffset;
        if (stored == null || currentOffset < stored) {
            storage.setValue("baseTzOffset", currentOffset);
            baseOffset = currentOffset;
        } else {
            baseOffset = stored;
        }

        var todayDay = (Time.now().value() + baseOffset) / 86400;

        var total = 0;
        var iter  = UserProfile.getUserActivityHistory();
        var entry = iter.next();
        while (entry != null) {
            var st  = entry.startTime;
            var dur = entry.duration;
            if (st != null && dur != null) {
                var actDay = (st.value() + baseOffset) / 86400;
                if (actDay == todayDay) {
                    total = total + dur.value();
                }
            }
            entry = iter.next();
        }
        return total;
    }

    public function onUpdate(dc as Dc) as Void {
        var bgColor = getBackgroundColor();
        var fgColor = (bgColor == Graphics.COLOR_WHITE) ? Graphics.COLOR_BLACK : Graphics.COLOR_WHITE;

        dc.setColor(fgColor, bgColor);
        dc.clear();
        dc.setColor(fgColor, Graphics.COLOR_TRANSPARENT);

        var C = Graphics.TEXT_JUSTIFY_CENTER;

        // ── Timer / HR / Calories (top half) ───────────────────────────────
        if (_renderTimer) {
            var hrColor  = getZoneColor(_currentHR, fgColor);
            var avgColor = getZoneColor(_avgHR,     fgColor);
            var maxColor = getZoneColor(_maxHR,     fgColor);

            var hrStr = (_currentHR != null) ? _currentHR.format("%d") : "--";
            dc.setColor(hrColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_xCenter, _yHRVal,   Graphics.FONT_NUMBER_MILD, hrStr,        C);
            dc.drawText(_xCenter, _yHRLabel, Graphics.FONT_XTINY,       "Heart Rate", C);

            var timerStr = (_timerMs != null) ? fmtTimer(_timerMs) : "0:00";
            dc.setColor(fgColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_xCenter, _yTimerVal,   Graphics.FONT_SMALL, timerStr,    C);
            dc.drawText(_xCenter, _yTimerLabel, Graphics.FONT_XTINY, "Timer",     C);

            var dlyStr = (_dailyActMins != null) ? fmtMins(_dailyActMins) : "--";
            dc.drawText(_xCenter, _yDlyMinsVal, Graphics.FONT_SMALL, dlyStr,       C);
            dc.drawText(_xCenter, _yDlyMinsLbl, Graphics.FONT_XTINY, "Active Min", C);

            var sesCalStr = (_sessionCals != null) ? _sessionCals.format("%d") : "--";
            dc.drawText(_xLeft, _ySideOuterVal, Graphics.FONT_SMALL, sesCalStr,  C);
            dc.drawText(_xLeft, _ySideOuterLbl, Graphics.FONT_XTINY, "Act Cals", C);

            var dlyCalStr = (_dailyCals != null) ? _dailyCals.format("%d") : "--";
            dc.drawText(_xInnerLeft, _ySideInnerVal, Graphics.FONT_SMALL, dlyCalStr,   C);
            dc.drawText(_xInnerLeft, _ySideInnerLbl, Graphics.FONT_XTINY, "Total Cal", C);

            var avgHRStr = (_avgHR != null) ? _avgHR.format("%d") : "--";
            dc.setColor(avgColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_xRight, _ySideOuterVal, Graphics.FONT_SMALL, avgHRStr, C);
            dc.drawText(_xRight, _ySideOuterLbl, Graphics.FONT_XTINY, "Avg Hr",  C);

            var maxHRStr = (_maxHR != null) ? _maxHR.format("%d") : "--";
            dc.setColor(maxColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(_xInnerRight, _ySideInnerVal, Graphics.FONT_SMALL, maxHRStr, C);
            dc.drawText(_xInnerRight, _ySideInnerLbl, Graphics.FONT_XTINY, "Max Hr",  C);
        }

        // ── Steps / Distance / Speed / Intensity mins (bottom half) ─────
        if (_renderSteps) {
            var totColor = _totColor;
            if (bgColor == Graphics.COLOR_WHITE && totColor == Graphics.COLOR_WHITE) {
                totColor = Graphics.COLOR_BLACK;
            }

            var xCenter = _xCenter; // same centre

            // Header
            dc.setColor(fgColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(xCenter, _steps_yTime, Graphics.FONT_SMALL, _timeStr, Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(xCenter, _steps_yDailySteps, Graphics.FONT_XTINY, _stepsStr, Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(xCenter, _steps_yWeekMins, Graphics.FONT_XTINY, _weekMinsStr, Graphics.TEXT_JUSTIFY_CENTER);

            // Left triangle (Steps/Dist/Speed)
            drawLabelValue(dc, _steps_xLeftPeak, _steps_yPeak, _steps_labelOff, "Steps", _actSteps);
            dc.drawText(_steps_xLeftA, _steps_yBase + _steps_labelOff, Graphics.FONT_XTINY, "Mi",      Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(_steps_xLeftA, _steps_yBase,                   Graphics.FONT_SMALL, _distNum,  Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(_steps_xLeftB, _steps_yBase + _steps_labelOff, Graphics.FONT_XTINY, "Mph",     Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(_steps_xLeftB, _steps_yBase,                   Graphics.FONT_SMALL, _speedNum, Graphics.TEXT_JUSTIFY_CENTER);

            // Right triangle (Tot/Mod/Vig)
            dc.setColor(totColor, Graphics.COLOR_TRANSPARENT);
            drawLabelValue(dc, _steps_xRightPeak, _steps_yPeak, _steps_labelOff, "Tot", _totMin);

            var modColor = fgColor;
            var vigColor = fgColor;
            if (totColor == Graphics.COLOR_GREEN) {
                modColor = Graphics.COLOR_GREEN;
                vigColor = fgColor;
            } else if (totColor == Graphics.COLOR_RED) {
                modColor = fgColor;
                vigColor = Graphics.COLOR_RED;
            }

            dc.setColor(modColor, Graphics.COLOR_TRANSPARENT);
            drawLabelValue(dc, _steps_xRightA, _steps_yBase, _steps_labelOff, "Mod", _modMin);

            dc.setColor(vigColor, Graphics.COLOR_TRANSPARENT);
            drawLabelValue(dc, _steps_xRightB, _steps_yBase, _steps_labelOff, "Vig", _vigMin);

            dc.setColor(fgColor, Graphics.COLOR_TRANSPARENT);
        }
    }

    // Helper: draw a label + value pair centered at (x, yValue)
    private function drawLabelValue(
            dc       as Dc,
            x        as Number,
            yValue   as Number,
            labelOff as Number,
            label    as String,
            value    as String) as Void {

        dc.drawText(x, yValue + labelOff, Graphics.FONT_XTINY,
                    label, Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(x, yValue, Graphics.FONT_SMALL,
                    value, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // ── Timer lifecycle hooks (needed for Steps baselines) ──────────────
    public function onTimerStart() as Void {
        var amInfo = ActivityMonitor.getInfo();

        _baselineSteps  = (amInfo.steps    != null) ? amInfo.steps    : 0;
        _baselineDistCm = (amInfo.distance != null) ? amInfo.distance : 0;

        // Capture intensity-minute baselines once per timer reset cycle.
        if (!_imBaselineSet) {
            var weekMin = amInfo.activeMinutesWeek;
            if (weekMin != null) {
                _imBaseMod = weekMin.moderate;
                _imBaseVig = weekMin.vigorous;
            }
            _imBaselineSet = true;
        }

        // Seed speed buffer (mirrors original app behaviour).
        var nowMs = System.getTimer();
        for (var i = 0; i < _speedSamples.size(); i++) {
            _speedSamples[i] = { :distCm => 0, :time => nowMs };
        }
    }

    public function onTimerReset() as Void {
        _baselineSteps  = 0;
        _baselineDistCm = 0;
        _imBaselineSet  = false;
        _imBaseMod      = 0;
        _imBaseVig      = 0;
        _speedSamples   = [] as Array<Dictionary<Symbol, Number>>;
    }

    public function onTimerStop()   as Void {}
    public function onTimerPause()  as Void {}
    public function onTimerResume() as Void {}
    public function onTimerLap()    as Void {}
}

