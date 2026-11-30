namespace Astrolabio.Core.Astronomy;

/// <summary>Vector de 3 componentes (km) para la geometría de los tránsitos.</summary>
public readonly record struct V3(double X, double Y, double Z)
{
    public static V3 operator +(V3 a, V3 b) => new(a.X + b.X, a.Y + b.Y, a.Z + b.Z);
    public static V3 operator -(V3 a, V3 b) => new(a.X - b.X, a.Y - b.Y, a.Z - b.Z);
    public static V3 operator *(double k, V3 a) => new(k * a.X, k * a.Y, k * a.Z);
    public static V3 operator /(V3 a, double k) => new(a.X / k, a.Y / k, a.Z / k);
    public double Dot(V3 b) => X * b.X + Y * b.Y + Z * b.Z;
    public V3 Cross(V3 b) => new(Y * b.Z - Z * b.Y, Z * b.X - X * b.Z, X * b.Y - Y * b.X);
    public double Length => Math.Sqrt(Dot(this));
    /// <summary>Ángulo entre dos vectores (rad); atan2 es más preciso que acos para ángulos pequeños.</summary>
    public double Angle(V3 b) => Math.Atan2(Cross(b).Length, Dot(b));
}

/// <summary>Sol (Meeus, cap. 25) y Luna (Meeus, cap. 47) con precisión de segundos de arco, para los tránsitos.
/// Comparadas con JPL DE421 (2026-2029): Luna &lt; 10″, Sol &lt; 35″. Aparentes, geocéntricas, ecuador y equinoccio de la fecha.</summary>
public static class PreciseSunMoon
{
    /// <summary>TT − UTC (s).</summary>
    public const double DeltaT = 69.2;

    // D, M, M′, F, Σl (1e-6 °), Σr (0,001 km)
    private static readonly (double, double, double, double, double, double)[] Lr =
    [
            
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
    ];

    // D, M, M′, F, Σb (1e-6 °)
    private static readonly (double, double, double, double, double)[] Lb =
    [
            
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
    ];

    public static double CenturiesTT(DateTime utc) => (Astro.JulianDay(utc) + DeltaT / 86400 - 2451545.0) / 36525;

    public static (double Dpsi, double Eps) Nutation(double t)
    {
        double om = (125.04452 - 1934.136261 * t) * Astro.Deg, l = (280.4665 + 36000.7698 * t) * Astro.Deg;
        var lp = (218.3165 + 481267.8813 * t) * Astro.Deg;
        var dpsi = (-17.20 * Math.Sin(om) - 1.32 * Math.Sin(2 * l) - 0.23 * Math.Sin(2 * lp) + 0.21 * Math.Sin(2 * om)) / 3600;
        var deps = (9.20 * Math.Cos(om) + 0.57 * Math.Cos(2 * l) + 0.10 * Math.Cos(2 * lp) - 0.09 * Math.Cos(2 * om)) / 3600;
        var eps0 = 23.43929111 - (46.8150 * t + 0.00059 * t * t - 0.001813 * t * t * t) / 3600;
        return (dpsi, eps0 + deps);
    }

    private static (double Ra, double Dec) Equatorial(double lambda, double beta, double eps)
    {
        double l = lambda * Astro.Deg, b = beta * Astro.Deg, e = eps * Astro.Deg;
        var ra = Math.Atan2(Math.Sin(l) * Math.Cos(e) - Math.Tan(b) * Math.Sin(e), Math.Cos(l));
        var dec = Math.Asin(Math.Sin(b) * Math.Cos(e) + Math.Cos(b) * Math.Sin(e) * Math.Sin(l));
        return (Astro.Norm360(ra * Astro.Rad), dec * Astro.Rad);
    }

    /// <summary>Luna: AR (°), declinación (°) y distancia al centro de la Tierra (km).</summary>
    public static (double Ra, double Dec, double DistanceKm) Moon(DateTime utc)
    {
        var t = CenturiesTT(utc); double t2 = t * t, t3 = t2 * t, t4 = t3 * t;
        var lp = 218.3164477 + 481267.88123421 * t - 0.0015786 * t2 + t3 / 538841 - t4 / 65194000;
        var d = 297.8501921 + 445267.1114034 * t - 0.0018819 * t2 + t3 / 545868 - t4 / 113065000;
        var m = 357.5291092 + 35999.0502909 * t - 0.0001536 * t2 + t3 / 24490000;
        var mp = 134.9633964 + 477198.8675055 * t + 0.0087414 * t2 + t3 / 69699 - t4 / 14712000;
        var f = 93.2720950 + 483202.0175233 * t - 0.0036539 * t2 - t3 / 3526000 + t4 / 863310000;
        double a1 = 119.75 + 131.849 * t, a2 = 53.09 + 479264.290 * t, a3 = 313.45 + 481266.484 * t;
        var e = 1 - 0.002516 * t - 0.0000074 * t2;
        double sl = 0, sr = 0, sb = 0;
        foreach (var (cd, cm, cmp, cf, l, r) in Lr)
        {
            var arg = (cd * d + cm * m + cmp * mp + cf * f) * Astro.Deg;
            var k = cm == 0 ? 1 : (Math.Abs(cm) == 1 ? e : e * e);
            sl += l * k * Math.Sin(arg); sr += r * k * Math.Cos(arg);
        }
        foreach (var (cd, cm, cmp, cf, b) in Lb)
        {
            var k = cm == 0 ? 1 : (Math.Abs(cm) == 1 ? e : e * e);
            sb += b * k * Math.Sin((cd * d + cm * m + cmp * mp + cf * f) * Astro.Deg);
        }
        sl += 3958 * Math.Sin(a1 * Astro.Deg) + 1962 * Math.Sin((lp - f) * Astro.Deg) + 318 * Math.Sin(a2 * Astro.Deg);
        sb += -2235 * Math.Sin(lp * Astro.Deg) + 382 * Math.Sin(a3 * Astro.Deg) + 175 * Math.Sin((a1 - f) * Astro.Deg)
              + 175 * Math.Sin((a1 + f) * Astro.Deg) + 127 * Math.Sin((lp - mp) * Astro.Deg) - 115 * Math.Sin((lp + mp) * Astro.Deg);
        var nut = Nutation(t);
        var eq = Equatorial(lp + sl / 1e6 + nut.Dpsi, sb / 1e6, nut.Eps);
        return (eq.Ra, eq.Dec, 385000.56 + sr / 1000);
    }

    /// <summary>Sol: AR (°), declinación (°) y distancia (km).</summary>
    public static (double Ra, double Dec, double DistanceKm) Sun(DateTime utc)
    {
        var t = CenturiesTT(utc); var t2 = t * t;
        var l0 = 280.46646 + 36000.76983 * t + 0.0003032 * t2;
        var m = 357.52911 + 35999.05029 * t - 0.0001537 * t2;
        var e = 0.016708634 - 0.000042037 * t - 0.0000001267 * t2;
        var c = (1.914602 - 0.004817 * t - 0.000014 * t2) * Math.Sin(m * Astro.Deg) + (0.019993 - 0.000101 * t) * Math.Sin(2 * m * Astro.Deg)
                + 0.000289 * Math.Sin(3 * m * Astro.Deg);
        var au = 1.000001018 * (1 - e * e) / (1 + e * Math.Cos((m + c) * Astro.Deg));
        var om = (125.04 - 1934.136 * t) * Astro.Deg;
        var eq = Equatorial(l0 + c - 0.00569 - 0.00478 * Math.Sin(om), 0, Nutation(t).Eps);
        return (eq.Ra, eq.Dec, au * 149_597_870.7);
    }

    /// <summary>Tiempo sidéreo aparente de Greenwich (rad).</summary>
    public static double Gast(DateTime utc)
    {
        var n = Nutation(CenturiesTT(utc));
        return Satellites.Gmst(Astro.JulianDay(utc)) + n.Dpsi * Math.Cos(n.Eps * Astro.Deg) * Astro.Deg;
    }

    public static V3 EarthFixed(double raDeg, double decDeg, double distanceKm, DateTime utc)
    {
        double a = raDeg * Astro.Deg - Gast(utc), d = decDeg * Astro.Deg;
        return distanceKm * new V3(Math.Cos(d) * Math.Cos(a), Math.Cos(d) * Math.Sin(a), Math.Sin(d));
    }
}

public enum TransitBody { Sun, Moon }

/// <summary>Paso de un satélite por delante del Sol o de la Luna visto desde el lugar (o casi tránsito cercano).</summary>
public sealed record TransitEvent(
    string Satellite, int Norad, TransitBody Body,
    /// <summary>Máximo acercamiento al centro del disco visto desde el lugar (UTC).</summary>
    DateTime Time,
    double Separation, double BodyRadius, double BodyAltitude, double BodyAzimuth, double RangeKm,
    double? SatelliteArcsec, double? DurationHere, double DurationCentral,
    double CenterLineKm, double CenterLineAzimuth, DateTime CenterLineTime, double StripHalfWidthKm,
    double? MoonIllumination, bool? CrossesLitPart, double ElementsAgeDays)
{
    public string Id => $"{Norad}|{Body}|{(long)(Time - DateTime.UnixEpoch).TotalSeconds}";
    public bool VisibleHere => Separation < BodyRadius;
    /// <summary>0 = por el centro, 1 = rozando el borde.</summary>
    public double OffCenter => Separation / BodyRadius;
}

public static class Transits
{
    /// <summary>Tamaño máximo (m) de los satélites conocidos, por número NORAD.</summary>
    public static readonly Dictionary<int, double> KnownSizes = new() { [25544] = 109, [48274] = 55, [20580] = 13.2 };
    /// <summary>ISS, Tiangong y Hubble.</summary>
    public static readonly int[] DefaultSatellites = [25544, 48274, 20580];

    public static double RadiusKm(TransitBody b) => b == TransitBody.Sun ? 695_700 : 1737.4;

    private sealed class Geometry
    {
        public readonly V3 Obs, East, North, Up;
        public Geometry(double lat, double lon, double heightKm)
        {
            var o = Satellites.Observer(lat, lon, heightKm); Obs = new V3(o.X, o.Y, o.Z);
            double p = lat * Astro.Deg, l = lon * Astro.Deg;
            East = new V3(-Math.Sin(l), Math.Cos(l), 0);
            North = new V3(-Math.Sin(p) * Math.Cos(l), -Math.Sin(p) * Math.Sin(l), Math.Cos(p));
            Up = new V3(Math.Cos(p) * Math.Cos(l), Math.Cos(p) * Math.Sin(l), Math.Sin(p));
        }
        public (double Alt, double Az) AltAz(V3 v)
        {
            var az = Math.Atan2(v.Dot(East), v.Dot(North)) * Astro.Rad; if (az < 0) az += 360;
            return (Math.Asin(v.Dot(Up) / v.Length) * Astro.Rad, az);
        }
    }

    public static V3 SatelliteEarthFixed((double X, double Y, double Z) r, DateTime utc)
    {
        var g = Satellites.Gmst(Astro.JulianDay(utc));
        return new V3(r.X * Math.Cos(g) + r.Y * Math.Sin(g), -r.X * Math.Sin(g) + r.Y * Math.Cos(g), r.Z);
    }

    public static V3 BodyEarthFixed(TransitBody body, DateTime utc)
    {
        var p = body == TransitBody.Sun ? PreciseSunMoon.Sun(utc) : PreciseSunMoon.Moon(utc);
        return PreciseSunMoon.EarthFixed(p.Ra, p.Dec, p.DistanceKm, utc);
    }

    public static int? Norad(Tle tle) => tle.Line1.Length > 7 && int.TryParse(tle.Line1[2..7].Trim(), out var n) ? n : null;

    /// <summary>Tránsitos y casi tránsitos (línea central a menos de <paramref name="nearKm"/>) en los próximos días.</summary>
    public static List<TransitEvent> Find(Tle tle, DateTime startUtc, double days, double lat, double lon,
                                          double heightKm = 0.6, double nearKm = 15, double minBodyAltitude = 5)
    {
        var outList = new List<TransitEvent>();
        if (Sgp4.Create(tle) is not { } sgp || Norad(tle) is not int id) return outList;
        var geo = new Geometry(lat, lon, heightKm);
        var end = startUtc.AddDays(days);
        V3? Sat(DateTime t) => sgp.Position(t) is { } r ? SatelliteEarthFixed(r, t) - geo.Obs : null;
        double Sep(TransitBody b, DateTime t) => Sat(t) is V3 s ? s.Angle(BodyEarthFixed(b, t) - geo.Obs) * Astro.Rad : 180;
        // Separación máxima que puede dar una línea central a menos de nearKm (satélites a ≥ 350 km).
        var maxSep = nearKm / 350 * Astro.Rad + 0.3;
        var history = new Dictionary<TransitBody, List<(DateTime T, double Sep)>>();
        var t = startUtc;
        while (t < end)
        {
            if (Sat(t) is not V3 s) break;
            var satAlt = geo.AltAz(s).Alt;
            if (satAlt < -2) { history.Clear(); t = t.AddSeconds(satAlt < -30 ? 90 : 20); continue; }
            var closest = 180.0;
            foreach (var body in new[] { TransitBody.Sun, TransitBody.Moon })
            {
                var b = BodyEarthFixed(body, t) - geo.Obs;
                if (geo.AltAz(b).Alt < minBodyAltitude - 1) { history.Remove(body); continue; }
                var d = s.Angle(b) * Astro.Rad;
                closest = Math.Min(closest, d);
                if (!history.TryGetValue(body, out var h)) history[body] = h = [];
                h.Add((t, d)); if (h.Count > 3) h.RemoveAt(0);
                // Mínimo local de la separación: se afina entre la muestra anterior y la actual.
                if (h.Count == 3 && h[1].Sep <= h[0].Sep && h[1].Sep <= h[2].Sep && h[1].Sep < maxSep)
                {
                    var tm = Refine(h[0].T, h[2].T, x => Sep(body, x));
                    if (Event(sgp, tle, id, body, tm, geo) is not { } ev || ev.BodyAltitude < minBodyAltitude) continue;
                    if (!ev.VisibleHere && ev.CenterLineKm > nearKm * 2) continue;
                    if (!ev.VisibleHere) ev = RefineCenterLine(ev, sgp, tle, lat, lon, heightKm);
                    if (!ev.VisibleHere && ev.CenterLineKm > nearKm) continue;
                    if (!outList.Any(o => o.Body == body && Math.Abs((o.Time - ev.Time).TotalSeconds) < 5)) outList.Add(ev);
                }
            }
            // El satélite recorre como mucho ~1,5 °/s: con este paso nunca se salta el mínimo.
            t = t.AddSeconds(Math.Min(20, Math.Max(0.02, closest * 0.3)));
        }
        return outList;
    }

    /// <summary>Mínimo de una función unimodal por sección áurea (precisión de 1 ms).</summary>
    private static DateTime Refine(DateTime lo, DateTime hi, Func<DateTime, double> f)
    {
        double a = 0, b = (hi - lo).TotalSeconds, g = (Math.Sqrt(5) - 1) / 2;
        double F(double x) => f(lo.AddTicks((long)(x * TimeSpan.TicksPerSecond)));
        double c = b - g * (b - a), d = a + g * (b - a), fc = F(c), fd = F(d);
        while (b - a > 0.001)
        {
            if (fc < fd) { b = d; d = c; fd = fc; c = b - g * (b - a); fc = F(c); }
            else { a = c; c = d; fc = fd; d = a + g * (b - a); fd = F(d); }
        }
        return lo.AddTicks((long)((a + b) / 2 * TimeSpan.TicksPerSecond));
    }

    private static TransitEvent? Event(Sgp4 sgp, Tle tle, int id, TransitBody body, DateTime t, Geometry geo)
    {
        (V3 S, V3 B)? Dirs(DateTime d) => sgp.Position(d) is { } r ? (SatelliteEarthFixed(r, d) - geo.Obs, BodyEarthFixed(body, d) - geo.Obs) : null;
        if (Dirs(t) is not { } now || Dirs(t.AddMilliseconds(-50)) is not { } before || Dirs(t.AddMilliseconds(50)) is not { } after) return null;
        V3 s = now.S, b = now.B;
        var range = s.Length; V3 sHat = s / range, bHat = b / b.Length;
        var sepRad = s.Angle(b);
        var radiusRad = Math.Asin(Math.Min(1, RadiusKm(body) / b.Length));
        // Movimiento aparente del satélite respecto al disco (rad/s).
        var rel = (after.S / after.S.Length - before.S / before.S.Length) - (after.B / after.B.Length - before.B / before.B.Length);
        var rate = rel.Length / 0.1;
        if (rate <= 0) return null;
        // En el mínimo, el desplazamiento es perpendicular al movimiento aparente: se usa esa dirección
        // (bien definida aunque pase justo por el centro), con el signo del lado por el que pasa.
        var off = sHat - sHat.Dot(bHat) * bHat;
        var cr = bHat.Cross(rel); var c = cr / cr.Length;
        var n = off.Dot(c) >= 0 ? c : -1 * c;
        // Moverse Δ en horizontal desplaza el satélite −Δ⊥/distancia en el cielo: la línea central queda
        // en la dirección de la componente horizontal de n, a sep·distancia/|n_h|.
        double ne = n.Dot(geo.East), nn = n.Dot(geo.North), nh = Math.Max(1e-6, Math.Sqrt(ne * ne + nn * nn));
        var az = Math.Atan2(ne, nn) * Astro.Rad; if (az < 0) az += 360;
        var aa = geo.AltAz(b);
        double? illum = null; bool? lit = null;
        if (body == TransitBody.Moon)
        {
            // Fracción iluminada vista desde el lugar y punto del disco por el que pasa (x hacia el Sol).
            var sunV = BodyEarthFixed(TransitBody.Sun, t) - geo.Obs;
            var k = (1 - bHat.Dot((sunV - b) / (sunV - b).Length)) / 2;
            illum = k;
            var toSun = sunV / sunV.Length - (sunV / sunV.Length).Dot(bHat) * bHat;
            if (toSun.Length > 1e-9) toSun /= toSun.Length;
            var p = sepRad < radiusRad ? sepRad / radiusRad : 0;
            double x = p * n.Dot(toSun), y2 = Math.Max(0, p * p - x * x);
            lit = x >= (1 - 2 * k) * Math.Sqrt(Math.Max(0, 1 - y2));
        }
        double? size = KnownSizes.TryGetValue(id, out var m) ? m / 1000 / range * Astro.Rad * 3600 : null;
        return new TransitEvent(DisplayName(tle.Name), id, body, t, sepRad * Astro.Rad, radiusRad * Astro.Rad, aa.Alt, aa.Az, range, size,
            sepRad < radiusRad ? 2 * Math.Sqrt(radiusRad * radiusRad - sepRad * sepRad) / rate : null, 2 * radiusRad / rate,
            sepRad * range / nh, az, t, radiusRad * range / nh, illum, lit, Astro.JulianDay(t) - tle.EpochJD);
    }

    /// <summary>Afina la línea central yendo al punto estimado y recalculando desde allí hasta que pasa por el centro.</summary>
    private static TransitEvent RefineCenterLine(TransitEvent ev, Sgp4 sgp, Tle tle, double lat, double lon, double heightKm)
    {
        var p = (Lat: lat, Lon: lon); var t = ev.Time;
        TransitEvent? last = null;
        for (var i = 0; i < 6; i++)
        {
            var cur = last ?? ev;
            if (last is not null && cur.CenterLineKm < 0.02) break;
            p = Destination(p.Lat, p.Lon, cur.CenterLineKm, cur.CenterLineAzimuth);
            var geo = new Geometry(p.Lat, p.Lon, heightKm);
            double F(DateTime d) => sgp.Position(d) is { } r ? (SatelliteEarthFixed(r, d) - geo.Obs).Angle(BodyEarthFixed(ev.Body, d) - geo.Obs) : 180;
            var tm = Refine(t.AddSeconds(-15), t.AddSeconds(15), F);
            if (Event(sgp, tle, ev.Norad, ev.Body, tm, geo) is not { } e) return ev;
            t = tm; last = e;
        }
        if (last is null) return ev;
        var (km, az) = DistanceAzimuth(lat, lon, p.Lat, p.Lon);
        return ev with { DurationCentral = last.DurationCentral, CenterLineKm = km, CenterLineAzimuth = az, CenterLineTime = last.Time,
                         StripHalfWidthKm = last.StripHalfWidthKm, CrossesLitPart = last.CrossesLitPart };
    }

    public static (double Lat, double Lon) Destination(double lat, double lon, double km, double azimuth)
    {
        double d = km / 6371.0, la = lat * Astro.Deg, lo = lon * Astro.Deg, a = azimuth * Astro.Deg;
        var la2 = Math.Asin(Math.Sin(la) * Math.Cos(d) + Math.Cos(la) * Math.Sin(d) * Math.Cos(a));
        var lo2 = lo + Math.Atan2(Math.Sin(a) * Math.Sin(d) * Math.Cos(la), Math.Cos(d) - Math.Sin(la) * Math.Sin(la2));
        return (la2 * Astro.Rad, lo2 * Astro.Rad);
    }

    public static (double Km, double Az) DistanceAzimuth(double lat1, double lon1, double lat2, double lon2)
    {
        double p1 = lat1 * Astro.Deg, p2 = lat2 * Astro.Deg, dl = (lon2 - lon1) * Astro.Deg;
        var h = Math.Pow(Math.Sin((p2 - p1) / 2), 2) + Math.Cos(p1) * Math.Cos(p2) * Math.Pow(Math.Sin(dl / 2), 2);
        var km = 2 * 6371.0 * Math.Asin(Math.Min(1, Math.Sqrt(h)));
        var az = Math.Atan2(Math.Sin(dl) * Math.Cos(p2), Math.Cos(p1) * Math.Sin(p2) - Math.Sin(p1) * Math.Cos(p2) * Math.Cos(dl)) * Astro.Rad;
        return (km, Astro.Norm360(az));
    }

    public static string DisplayName(string name)
    {
        var n = name.Trim();
        if (n.StartsWith("ISS")) return "ISS";
        if (n.StartsWith("CSS") || n.ToUpperInvariant().StartsWith("TIANGONG")) return "Tiangong";
        return n == "HST" ? "Hubble" : n;
    }

    public static string Num(double x, int digits) => x.ToString("F" + digits, Strings.Culture);

    /// <summary>Punto cardinal (16 rumbos).</summary>
    public static string Compass(double az)
    {
        string[] n = [Strings.T("N"), Strings.T("NNE"), Strings.T("NE"), Strings.T("ENE"), Strings.T("E"), Strings.T("ESE"), Strings.T("SE"), Strings.T("SSE"),
                      Strings.T("S"), Strings.T("SSO"), Strings.T("SO"), Strings.T("OSO"), Strings.T("O"), Strings.T("ONO"), Strings.T("NO"), Strings.T("NNO")];
        return n[(int)((Astro.Norm360(az) + 11.25) / 22.5) % 16];
    }
}

/// <summary>Valoración de si un tránsito se podrá ver y captar con el Seestar.</summary>
public sealed record TransitRating(TransitRating.Level Rating, List<TransitRating.Factor> Factors)
{
    public enum Level { Hard, Possible, Good }
    /// <summary>Level null: solo informa.</summary>
    public sealed record Factor(Level? Level, string Text);
    public static string Label(Level l) => l switch { Level.Good => Strings.T("Buena"), Level.Possible => Strings.T("Posible"), _ => Strings.T("Difícil") };

    public static TransitRating For(TransitEvent e, double pixelArcsec, double minAltitude, double? cloudCover)
    {
        var f = new List<Factor>();
        var alt = e.BodyAltitude;
        if (alt < minAltitude) f.Add(new(Level.Hard, Strings.T("A %.0f° de altura, por debajo de la altura mínima de apuntado (%.0f°).", alt, minAltitude)));
        else if (alt < 15) f.Add(new(Level.Hard, Strings.T("Muy bajo (%.0f°): mucha turbulencia y posibles obstáculos.", alt)));
        else if (alt < 30) f.Add(new(Level.Possible, Strings.T("Bajo (%.0f°): algo de turbulencia.", alt)));
        else f.Add(new(Level.Good, Strings.T("Buena altura (%.0f°).", alt)));
        if (!e.VisibleHere) f.Add(new(Level.Possible, Strings.T("Desde aquí no se ve: la línea central está a %@ km al %@.", Transits.Num(e.CenterLineKm, 1), Transits.Compass(e.CenterLineAzimuth))));
        else if (e.OffCenter < 0.7) f.Add(new(Level.Good, Strings.T("Pasa cerca del centro del disco.")));
        else f.Add(new(Level.Possible, Strings.T("Pasa cerca del borde: el tránsito es más corto.")));
        if (e.Body == TransitBody.Moon && e.MoonIllumination is double k)
        {
            if (k < 0.08) f.Add(new(Level.Hard, Strings.T("Luna casi nueva: el disco apenas se ve.")));
            else if (e.CrossesLitPart == false) f.Add(new(Level.Hard, Strings.T("Cruza la parte oscura de la Luna (%.0f %% iluminada).", k * 100)));
            else if (k < 0.3) f.Add(new(Level.Possible, Strings.T("Luna fina (%.0f %% iluminada).", k * 100)));
            else f.Add(new(Level.Good, Strings.T("Pasa por la parte iluminada (%.0f %% iluminada).", k * 100)));
        }
        if (e.SatelliteArcsec is double size)
        {
            var px = size / pixelArcsec;
            var s = string.Format(System.Globalization.CultureInfo.InvariantCulture, "{0:F0}″ ≈ {1:F0} px", size, px);
            if (px >= 12) f.Add(new(Level.Good, Strings.T("Tamaño %@: se distinguirá su forma.", s)));
            else if (px >= 4) f.Add(new(Level.Possible, Strings.T("Tamaño %@: una silueta pequeña.", s)));
            else f.Add(new(Level.Hard, Strings.T("Tamaño %@: apenas unos píxeles.", s)));
        }
        else f.Add(new(Level.Possible, Strings.T("Tamaño del satélite desconocido.")));
        var dur = e.DurationHere ?? e.DurationCentral;
        var ds = Transits.Num(dur, 2);
        if (dur >= 0.8) f.Add(new(Level.Good, Strings.T("Dura %@ s: graba vídeo (no apiles).", ds)));
        else if (dur >= 0.3) f.Add(new(Level.Possible, Strings.T("Dura solo %@ s: empieza a grabar vídeo antes.", ds)));
        else f.Add(new(Level.Hard, Strings.T("Dura %@ s: muy pocos fotogramas de vídeo.", ds)));
        if (cloudCover is double c) f.Add(new(c < 30 ? Level.Good : c <= 70 ? Level.Possible : Level.Hard, Strings.T("Nubes previstas: %.0f %%.", c)));
        else f.Add(new(null, Strings.T("Todavía no hay previsión de nubes para ese momento.")));
        if (e.Body == TransitBody.Sun) f.Add(new(null, Strings.T("Necesita el filtro solar del Seestar puesto.")));
        var levels = f.Where(x => x.Level is not null).Select(x => x.Level!.Value).ToList();
        return new(levels.Count == 0 ? Level.Possible : levels.Min(), f);
    }
}
