import Foundation

/// Sol (Meeus, cap. 25) y Luna (Meeus, cap. 47, ELP-2000/82 truncada) con precisión de segundos de arco,
/// para los tránsitos. Comparadas con las efemérides JPL DE421 (2026-2029): Luna < 10″, Sol < 35″.
/// Las posiciones son aparentes, geocéntricas y referidas al ecuador y equinoccio verdaderos de la fecha.
enum PreciseSunMoon {
    /// TT − UTC en segundos (ΔT). Su error solo desplaza unos metros las posiciones.
    static let deltaT = 69.2

    private static let deg = Double.pi / 180

    // D, M, M′, F, Σl (1e-6 °), Σr (0,001 km)
    private static let lr: [(Double, Double, Double, Double, Double, Double)] = [
        (0, 0, 1, 0, 6288774, -20905355), (2, 0, -1, 0, 1274027, -3699111), (2, 0, 0, 0, 658314, -2955968),
        (0, 0, 2, 0, 213618, -569925), (0, 1, 0, 0, -185116, 48888), (0, 0, 0, 2, -114332, -3149),
        (2, 0, -2, 0, 58793, 246158), (2, -1, -1, 0, 57066, -152138), (2, 0, 1, 0, 53322, -170733),
        (2, -1, 0, 0, 45758, -204586), (0, 1, -1, 0, -40923, -129620), (1, 0, 0, 0, -34720, 108743),
        (0, 1, 1, 0, -30383, 104755), (2, 0, 0, -2, 15327, 10321), (0, 0, 1, 2, -12528, 0),
        (0, 0, 1, -2, 10980, 79661), (4, 0, -1, 0, 10675, -34782), (0, 0, 3, 0, 10034, -23210),
        (4, 0, -2, 0, 8548, -21636), (2, 1, -1, 0, -7888, 24208), (2, 1, 0, 0, -6766, 30824),
        (1, 0, -1, 0, -5163, -8379), (1, 1, 0, 0, 4987, -16675), (2, -1, 1, 0, 4036, -12831),
        (2, 0, 2, 0, 3994, -10445), (4, 0, 0, 0, 3861, -11650), (2, 0, -3, 0, 3665, 14403),
        (0, 1, -2, 0, -2689, -7003), (2, 0, -1, 2, -2602, 0), (2, -1, -2, 0, 2390, 10056),
        (1, 0, 1, 0, -2348, 6322), (2, -2, 0, 0, 2236, -9884), (0, 1, 2, 0, -2120, 5751),
        (0, 2, 0, 0, -2069, 0), (2, -2, -1, 0, 2048, -4950), (2, 0, 1, -2, -1773, 4130),
        (2, 0, 0, 2, -1595, 0), (4, -1, -1, 0, 1215, -3958), (0, 0, 2, 2, -1110, 0),
        (3, 0, -1, 0, -892, 3258), (2, 1, 1, 0, -810, 2616), (4, -1, -2, 0, 759, -1897),
        (0, 2, -1, 0, -713, -2117), (2, 2, -1, 0, -700, 2354), (2, 1, -2, 0, 691, 0),
        (2, -1, 0, -2, 596, 0), (4, 0, 1, 0, 549, -1423), (0, 0, 4, 0, 537, -1117),
        (4, -1, 0, 0, 520, -1571), (1, 0, -2, 0, -487, -1739), (2, 1, 0, -2, -399, 0),
        (0, 0, 2, -2, -381, -4421), (1, 1, 1, 0, 351, 0), (3, 0, -2, 0, -340, 0),
        (4, 0, -3, 0, 330, 0), (2, -1, 2, 0, 327, 0), (0, 2, 1, 0, -323, 1165),
        (1, 1, -1, 0, 299, 0), (2, 0, 3, 0, 294, 0), (2, 0, -1, -2, 0, 8752),
    ]

    // D, M, M′, F, Σb (1e-6 °)
    private static let lb: [(Double, Double, Double, Double, Double)] = [
        (0, 0, 0, 1, 5128122), (0, 0, 1, 1, 280602), (0, 0, 1, -1, 277693), (2, 0, 0, -1, 173237),
        (2, 0, -1, 1, 55413), (2, 0, -1, -1, 46271), (2, 0, 0, 1, 32573), (0, 0, 2, 1, 17198),
        (2, 0, 1, -1, 9266), (0, 0, 2, -1, 8822), (2, -1, 0, -1, 8216), (2, 0, -2, -1, 4324),
        (2, 0, 1, 1, 4200), (2, 1, 0, -1, -3359), (2, -1, -1, 1, 2463), (2, -1, 0, 1, 2211),
        (2, -1, -1, -1, 2065), (0, 1, -1, -1, -1870), (4, 0, -1, -1, 1828), (0, 1, 0, 1, -1794),
        (0, 0, 0, 3, -1749), (0, 1, -1, 1, -1565), (1, 0, 0, 1, -1491), (0, 1, 1, 1, -1475),
        (0, 1, 1, -1, -1410), (0, 1, 0, -1, -1344), (1, 0, 0, -1, -1335), (0, 0, 3, 1, 1107),
        (4, 0, 0, -1, 1021), (4, 0, -1, 1, 833), (0, 0, 1, -3, 777), (4, 0, -2, 1, 671),
        (2, 0, 0, -3, 607), (2, 0, 2, -1, 596), (2, -1, 1, -1, 491), (2, 0, -2, 1, -451),
        (0, 0, 3, -1, 439), (2, 0, 2, 1, 422), (2, 0, -3, -1, 421), (2, 1, -1, 1, -366),
        (2, 1, 0, 1, -351), (4, 0, 0, 1, 331), (2, -1, 1, 1, 315), (2, -2, 0, -1, 302),
        (0, 0, 1, 3, -283), (2, 1, 1, -1, -229), (1, 1, 0, -1, 223), (1, 1, 0, 1, 223),
        (0, 1, -2, -1, -220), (2, 1, -1, -1, -220), (1, 0, 1, 1, -185), (2, -1, -2, -1, 181),
        (0, 1, 2, 1, -177), (4, 0, -2, -1, 176), (4, -1, -1, -1, 166), (1, 0, 1, -1, -164),
        (4, 0, 1, -1, 132), (1, 0, -1, -1, -119), (4, -1, 0, -1, 115), (2, -2, 0, 1, 107),
    ]

    /// Siglos julianos TT desde J2000.
    static func centuriesTT(_ date: Date) -> Double {
        (Astro.julianDay(date) + deltaT / 86400 - 2451545.0) / 36525
    }

    /// Nutación en longitud (°) y oblicuidad verdadera (°).
    static func nutation(_ t: Double) -> (dpsi: Double, eps: Double) {
        let om = (125.04452 - 1934.136261 * t) * deg, l = (280.4665 + 36000.7698 * t) * deg
        let lp = (218.3165 + 481267.8813 * t) * deg
        let dpsi = (-17.20 * sin(om) - 1.32 * sin(2 * l) - 0.23 * sin(2 * lp) + 0.21 * sin(2 * om)) / 3600
        let deps = (9.20 * cos(om) + 0.57 * cos(2 * l) + 0.10 * cos(2 * lp) - 0.09 * cos(2 * om)) / 3600
        let eps0 = 23.43929111 - (46.8150 * t + 0.00059 * t * t - 0.001813 * t * t * t) / 3600
        return (dpsi, eps0 + deps)
    }

    private static func equatorial(lambda: Double, beta: Double, eps: Double) -> (ra: Double, dec: Double) {
        let l = lambda * deg, b = beta * deg, e = eps * deg
        let ra = atan2(sin(l) * cos(e) - tan(b) * sin(e), cos(l))
        let dec = asin(sin(b) * cos(e) + cos(b) * sin(e) * sin(l))
        return (Astro.norm360(ra / deg), dec / deg)
    }

    /// Luna: ascensión recta (°), declinación (°) y distancia al centro de la Tierra (km).
    static func moon(_ date: Date) -> (ra: Double, dec: Double, distanceKm: Double) {
        let t = centuriesTT(date), t2 = t * t, t3 = t2 * t, t4 = t3 * t
        let lp = 218.3164477 + 481267.88123421 * t - 0.0015786 * t2 + t3 / 538841 - t4 / 65194000
        let d = 297.8501921 + 445267.1114034 * t - 0.0018819 * t2 + t3 / 545868 - t4 / 113065000
        let m = 357.5291092 + 35999.0502909 * t - 0.0001536 * t2 + t3 / 24490000
        let mp = 134.9633964 + 477198.8675055 * t + 0.0087414 * t2 + t3 / 69699 - t4 / 14712000
        let f = 93.2720950 + 483202.0175233 * t - 0.0036539 * t2 - t3 / 3526000 + t4 / 863310000
        let a1 = 119.75 + 131.849 * t, a2 = 53.09 + 479264.290 * t, a3 = 313.45 + 481266.484 * t
        let e = 1 - 0.002516 * t - 0.0000074 * t2
        var sl = 0.0, sr = 0.0, sb = 0.0
        for (cd, cm, cmp, cf, l, r) in lr {
            let arg = (cd * d + cm * m + cmp * mp + cf * f) * deg
            let k = cm == 0 ? 1 : (abs(cm) == 1 ? e : e * e)
            sl += l * k * sin(arg)
            sr += r * k * cos(arg)
        }
        for (cd, cm, cmp, cf, b) in lb {
            let k = cm == 0 ? 1 : (abs(cm) == 1 ? e : e * e)
            sb += b * k * sin((cd * d + cm * m + cmp * mp + cf * f) * deg)
        }
        sl += 3958 * sin(a1 * deg) + 1962 * sin((lp - f) * deg) + 318 * sin(a2 * deg)
        sb += -2235 * sin(lp * deg) + 382 * sin(a3 * deg) + 175 * sin((a1 - f) * deg) + 175 * sin((a1 + f) * deg)
            + 127 * sin((lp - mp) * deg) - 115 * sin((lp + mp) * deg)
        let nut = nutation(t)
        let eq = equatorial(lambda: lp + sl / 1e6 + nut.dpsi, beta: sb / 1e6, eps: nut.eps)
        return (eq.ra, eq.dec, 385000.56 + sr / 1000)
    }

    /// Sol: ascensión recta (°), declinación (°) y distancia (km).
    static func sun(_ date: Date) -> (ra: Double, dec: Double, distanceKm: Double) {
        let t = centuriesTT(date), t2 = t * t
        let l0 = 280.46646 + 36000.76983 * t + 0.0003032 * t2
        let m = 357.52911 + 35999.05029 * t - 0.0001537 * t2
        let e = 0.016708634 - 0.000042037 * t - 0.0000001267 * t2
        let c = (1.914602 - 0.004817 * t - 0.000014 * t2) * sin(m * deg) + (0.019993 - 0.000101 * t) * sin(2 * m * deg)
            + 0.000289 * sin(3 * m * deg)
        let au = 1.000001018 * (1 - e * e) / (1 + e * cos((m + c) * deg))
        // Longitud aparente: aberración y nutación (Meeus 25.8).
        let om = (125.04 - 1934.136 * t) * deg
        let nut = nutation(t)
        let eq = equatorial(lambda: l0 + c - 0.00569 - 0.00478 * sin(om), beta: 0, eps: nut.eps)
        return (eq.ra, eq.dec, au * 149_597_870.7)
    }

    /// Tiempo sidéreo aparente de Greenwich (rad).
    static func gast(_ date: Date) -> Double {
        let n = nutation(centuriesTT(date))
        return Satellites.gmst(Astro.julianDay(date)) + n.dpsi * cos(n.eps * deg) * deg
    }

    /// Vector en coordenadas terrestres (km) de un astro dado en RA/Dec verdaderas de la fecha.
    static func earthFixed(raDeg: Double, decDeg: Double, distanceKm: Double, date: Date) -> SIMD3<Double> {
        let a = raDeg * deg - gast(date), d = decDeg * deg
        return distanceKm * SIMD3(cos(d) * cos(a), cos(d) * sin(a), sin(d))
    }
}
