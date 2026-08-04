import 'dart:math' as math;

class LunarCalculator {
  static const double _lunarTz = 7.0;

  static (int, int, int) parseDDMMYYYY(String dateStr) {
    final parts = dateStr.split('/').map((p) => int.tryParse(p) ?? 0).toList();
    if (parts.length >= 3) {
      return (parts[0], parts[1], parts[2]);
    }
    return (0, 0, 0);
  }

  static String weekdayAbbr(String dateStr) {
    final (d, m, y) = parseDDMMYYYY(dateStr);
    if (d == 0 || m == 0 || y == 0) return '';

    int mm = m;
    int yy = y;
    if (mm < 3) {
      mm += 12;
      yy -= 1;
    }
    final k = yy % 100;
    final j = yy ~/ 100;
    final h = (d + (13 * (mm + 1)) ~/ 5 + k + k ~/ 4 + j ~/ 4 + 5 * j) % 7;
    const days = ['sat', 'sun', 'mon', 'tue', 'wed', 'thu', 'fri'];
    return days[h];
  }

  static int _jdFromDate(int dd, int mm, int yy) {
    final a = (14 - mm) ~/ 12;
    final y = yy + 4800 - a;
    final m = mm + 12 * a - 3;
    var jd = dd + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - y ~/ 100 + y ~/ 400 - 32045;
    if (jd < 2299161) {
      jd = dd + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - 32083;
    }
    return jd;
  }

  static double _newMoon(double k) {
    final t = k / 1236.85;
    final t2 = t * t;
    final t3 = t2 * t;
    final dr = math.pi / 180.0;
    var jd1 = 2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3;
    jd1 += 0.00033 * math.sin((166.56 + 132.87 * t - 0.009173 * t2) * dr);
    final m = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3;
    final mpr = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3;
    final f = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3;
    var c1 = (0.1734 - 0.000393 * t) * math.sin(m * dr) + 0.0021 * math.sin(2.0 * dr * m);
    c1 = c1 - 0.4068 * math.sin(mpr * dr) + 0.0161 * math.sin(dr * 2.0 * mpr);
    c1 -= 0.0004 * math.sin(dr * 3.0 * mpr);
    c1 = c1 + 0.0104 * math.sin(dr * 2.0 * f) - 0.0051 * math.sin(dr * (m + mpr));
    c1 = c1 - 0.0074 * math.sin(dr * (m - mpr)) + 0.0004 * math.sin(dr * (2.0 * f + m));
    c1 = c1 - 0.0004 * math.sin(dr * (2.0 * f - m)) - 0.0006 * math.sin(dr * (2.0 * f + mpr));
    c1 = c1 + 0.0010 * math.sin(dr * (2.0 * f - mpr)) + 0.0005 * math.sin(dr * (2.0 * mpr + m));
    final deltat = t < -11.0
        ? 0.001 + 0.000839 * t + 0.0002261 * t2 - 0.00000845 * t3 - 0.000000081 * t * t3
        : -0.000278 + 0.000265 * t + 0.000262 * t2;
    return jd1 + c1 - deltat;
  }

  static double _sunLongitude(double jdn) {
    final t = (jdn - 2451545.0) / 36525.0;
    final t2 = t * t;
    final dr = math.pi / 180.0;
    final m = 357.5291 + 35999.0503 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
    final l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
    var dl = (1.9146 - 0.004817 * t - 0.000014 * t2) * math.sin(dr * m);
    dl = dl + (0.019993 - 0.000101 * t) * math.sin(dr * 2.0 * m) + 0.00029 * math.sin(dr * 3.0 * m);
    var l = (l0 + dl) * dr;
    l -= math.pi * 2.0 * (l / (math.pi * 2.0)).floor();
    return l;
  }

  static int _getSunLongitude(int dayNumber, double timeZone) {
    return (_sunLongitude(dayNumber.toDouble() - 0.5 - timeZone / 24.0) / math.pi * 6.0).floor();
  }

  static int _getNewMoonDay(int k, double timeZone) {
    return (_newMoon(k.toDouble()) + 0.5 + timeZone / 24.0).floor();
  }

  static int _getLunarMonth11(int yy, double timeZone) {
    final off = _jdFromDate(31, 12, yy) - 2415021;
    final k = (off / 29.530588853).floor();
    var nm = _getNewMoonDay(k, timeZone);
    if (_getSunLongitude(nm, timeZone) >= 9) {
      nm = _getNewMoonDay(k - 1, timeZone);
    }
    return nm;
  }

  static int _getLeapMonthOffset(int a11, double timeZone) {
    final k = ((a11 - 2415021.076998695) / 29.530588853 + 0.5).floor();
    var i = 1;
    var arc = _getSunLongitude(_getNewMoonDay(k + i, timeZone), timeZone);
    while (true) {
      final last = arc;
      i += 1;
      arc = _getSunLongitude(_getNewMoonDay(k + i, timeZone), timeZone);
      if (arc == last || i >= 14) break;
    }
    return i - 1;
  }

  static (int, int, int, bool) solarToLunar(int dd, int mm, int yy) {
    const tz = _lunarTz;
    final dayNumber = _jdFromDate(dd, mm, yy);
    final k = ((dayNumber - 2415021.076998695) / 29.530588853).floor();
    var monthStart = _getNewMoonDay(k + 1, tz);
    if (monthStart > dayNumber) {
      monthStart = _getNewMoonDay(k, tz);
    }
    var a11 = _getLunarMonth11(yy, tz);
    var b11 = a11;
    var lunarYear = yy;
    if (a11 >= monthStart) {
      lunarYear = yy;
      a11 = _getLunarMonth11(yy - 1, tz);
    } else {
      lunarYear = yy + 1;
      b11 = _getLunarMonth11(yy + 1, tz);
    }
    final lunarDay = dayNumber - monthStart + 1;
    final diff = (monthStart - a11) ~/ 29;
    var lunarLeap = false;
    var lunarMonth = diff + 11;
    if (b11 - a11 > 365) {
      final leapMonthDiff = _getLeapMonthOffset(a11, tz);
      if (diff >= leapMonthDiff) {
        lunarMonth = diff + 10;
        if (diff == leapMonthDiff) {
          lunarLeap = true;
        }
      }
    }
    if (lunarMonth > 12) {
      lunarMonth -= 12;
    }
    if (lunarMonth >= 11 && diff < 4) {
      lunarYear -= 1;
    }
    return (lunarDay, lunarMonth, lunarYear, lunarLeap);
  }

  static String lunarTag(String dateStr) {
    final (d, m, y) = parseDDMMYYYY(dateStr);
    if (d == 0 || m == 0 || y == 0) return '';
    final (ld, lm, ly, leap) = solarToLunar(d, m, y);
    final ldStr = ld.toString().padLeft(2, '0');
    final lmStr = lm.toString().padLeft(2, '0');
    final leapStr = leap ? 'a!' : 'al';
    return '($ldStr/$lmStr/$ly$leapStr)';
  }
}
