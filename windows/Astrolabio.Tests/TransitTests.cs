using Astrolabio.Core;
using Astrolabio.Core.Astronomy;
using Xunit;

namespace Astrolabio.Tests;

/// <summary>Tránsitos: mismos valores de referencia que en macOS, comprobados con Skyfield y JPL DE421.</summary>
[Collection("Idioma")]
public class TransitTests
{
    private static readonly Tle Iss = Tle.Parse("ISS (ZARYA)",
        "1 25544U 98067A   26334.10394021  .00004567  00000+0  88986-4 0  9992",
        "2 25544  51.6306 198.9932 0007434  79.6878 280.4949 15.49657432597471")!;
    private static readonly Tle Css = Tle.Parse("CSS (TIANHE)",
        "1 48274U 21035A   26334.50299391  .00013447  00000+0  16604-3 0  9990",
        "2 48274  41.4710  31.2381 0009306 324.7165  35.3057 15.59862325319145")!;
    private static readonly DateTime Start = DateTime.UnixEpoch.AddSeconds(1796072400);   // 30-11-2026 21:00 UTC
    private const double Lat = 40.4818, Lon = -3.3643, H = 0.6;
    private static double Unix(DateTime t) => (t - DateTime.UnixEpoch).TotalSeconds;
    private static DateTime Td(int y, int m, int d) => new DateTime(y, m, d, 0, 0, 0, DateTimeKind.Utc).AddSeconds(-PreciseSunMoon.DeltaT);

    [Fact]
    public void MoonAndSunMatchMeeusExamples()
    {
        var m = PreciseSunMoon.Moon(Td(1992, 4, 12));
        Assert.InRange(m.Ra, 134.688470 - 0.002, 134.688470 + 0.002);
        Assert.InRange(m.Dec, 13.768368 - 0.002, 13.768368 + 0.002);
        Assert.InRange(m.DistanceKm, 368409.7 - 5, 368409.7 + 5);
        var s = PreciseSunMoon.Sun(Td(1992, 10, 13));
        Assert.InRange(s.Ra, 198.38083 - 0.003, 198.38083 + 0.003);
        Assert.InRange(s.Dec, -7.78507 - 0.003, -7.78507 + 0.003);
    }

    [Fact]
    public void IssSolarNearTransitMatchesJpl()
    {
        var e = Transits.Find(Iss, Start, 14, Lat, Lon, H, nearKm: 50)
            .Single(x => x.Body == TransitBody.Sun && Math.Abs(Unix(x.Time) - 1796916064.71) < 1);
        Assert.InRange(Unix(e.Time), 1796916064.709 - 0.05, 1796916064.709 + 0.05);
        Assert.InRange(e.Separation * 3600, 1138.7 - 10, 1138.7 + 10);
        Assert.False(e.VisibleHere);
        Assert.InRange(e.CenterLineKm, 34.7, 35.7);
        Assert.InRange(e.CenterLineAzimuth, 33.75, 56.25);   // NE
        Assert.InRange(e.BodyAltitude, 11.97, 12.17);
    }

    [Fact]
    public void CenterLineReallyCrossesTheDisc()
    {
        var e = Transits.Find(Css, Start, 3, Lat, Lon, H, nearKm: 50)
            .Single(x => x.Body == TransitBody.Moon && Math.Abs(Unix(x.Time) - 1796185797.22) < 1);
        Assert.InRange(Unix(e.Time), 1796185797.227 - 0.05, 1796185797.227 + 0.05);
        Assert.InRange(e.MoonIllumination!.Value, 0.386, 0.406);
        Assert.False(e.CrossesLitPart);
        var p = Transits.Destination(Lat, Lon, e.CenterLineKm, e.CenterLineAzimuth);
        var c = Transits.Find(Css, e.Time.AddSeconds(-120), 240.0 / 86400, p.Lat, p.Lon, H, nearKm: 5).Single(x => x.Body == TransitBody.Moon);
        Assert.True(c.VisibleHere);
        Assert.True(c.OffCenter < 0.05);
        Assert.InRange((c.Time - e.CenterLineTime).TotalSeconds, -0.05, 0.05);
    }

    [Fact]
    public void RatingTakesTheWorstFactor()
    {
        TransitEvent Ev(double alt, double? illum, bool? lit, double dur, TransitBody body = TransitBody.Moon) =>
            new("ISS", 25544, body, DateTime.UtcNow, 0.05, 0.25, alt, 180, 450, 50, dur, dur, 0.5, 0, DateTime.UtcNow, 3, illum, lit, 1);
        Assert.Equal(TransitRating.Level.Good, TransitRating.For(Ev(50, 0.9, true, 1), 2.43, 15, 10).Rating);
        Assert.Equal(TransitRating.Level.Possible, TransitRating.For(Ev(50, 0.9, true, 1), 2.43, 15, 50).Rating);
        Assert.Equal(TransitRating.Level.Hard, TransitRating.For(Ev(10, 0.9, true, 1), 2.43, 5, null).Rating);
        Assert.Equal(TransitRating.Level.Hard, TransitRating.For(Ev(50, 0.3, false, 1), 2.43, 15, null).Rating);
        Assert.Equal(TransitRating.Level.Hard, TransitRating.For(Ev(50, 0.03, true, 1), 2.43, 15, null).Rating);
        Assert.Equal(TransitRating.Level.Hard, TransitRating.For(Ev(50, 0.9, true, 0.2), 2.43, 15, null).Rating);
        var sun = TransitRating.For(Ev(50, null, null, 1, TransitBody.Sun), 2.43, 15, null);
        Assert.Equal(TransitRating.Level.Good, sun.Rating);
        Assert.Contains(sun.Factors, f => f.Level is null && f.Text == Strings.T("Necesita el filtro solar del Seestar puesto."));
    }
}
