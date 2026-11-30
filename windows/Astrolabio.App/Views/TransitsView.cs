using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Astrolabio.Core;
using Astrolabio.Core.Astronomy;
using Astrolabio.Core.Protocol;
using Astrolabio.Core.Services;

namespace Astrolabio.App.Views;

/// <summary>Tránsitos de la ISS y otros satélites por delante del Sol y de la Luna (14 días).</summary>
public sealed class TransitsView : UserControl
{
    private readonly StackPanel _sun = new() { Spacing = 10 };
    private readonly StackPanel _moon = new() { Spacing = 10 };
    private readonly WrapPanel _sats = new();
    private readonly TextBlock _info = Ui.Caption("", false);
    private readonly TextBlock _addError = Ui.Text("", 11, color: Ui.Warn);
    private List<TransitEvent> _events = [];
    private bool _computing;

    public TransitsView()
    {
        var s = AppState.Instance.Settings;
        double[] radii = [5, 15, 30, 50];
        var near = new ComboBox
        {
            ItemsSource = radii.Select(k => Ui.T("%@ km de la línea central", Transits.Num(k, 0))).ToList(),
            SelectedIndex = Math.Max(0, Array.IndexOf(radii, s.TransitNearKm)), MinWidth = 240,
        };
        near.SelectionChanged += (_, _) => { if (near.SelectedIndex >= 0) { s.TransitNearKm = radii[near.SelectedIndex]; s.Save(); _ = Compute(); } };
        var refresh = Ui.Button(Ui.T("Actualizar órbitas"), async () => { await SatelliteStore.Shared.RefreshIfNeeded(true); await Compute(); });
        var norad = new TextBox { Watermark = Ui.T("Número NORAD (p. ej. 25544)"), Width = 220 };
        var add = Ui.Button(Ui.T("Añadir"), async () =>
        {
            _addError.Text = "";
            if (!int.TryParse(norad.Text?.Trim(), out var id)) return;
            if (!Ids().Contains(id))
            {
                if (await SatelliteStore.Shared.Fetch(id) is null) { _addError.Text = Ui.T("No se encontró ese satélite en CelesTrak."); return; }
                s.TransitExtraNorad.Add(id); s.Save();
            }
            norad.Text = "";
            await Compute();
        });
        var safety = new Border
        {
            Background = new SolidColorBrush(Color.FromArgb(30, 255, 115, 115)), BorderBrush = Ui.Bad, BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(12), Padding = new Thickness(14),
            Child = Ui.V(Ui.Text("⚠ " + Ui.T("Peligro: el Sol"), 15, FontWeight.Bold, Ui.Bad),
                         Ui.Text(Ui.T("Nunca mires al Sol ni apuntes el Seestar hacia él sin el filtro solar puesto: daña la vista y el sensor. Astrolabio nunca apunta al Sol; para un tránsito solar usa la app oficial con el filtro solar."), 13, wrap: true)),
        };
        Content = Ui.Scroll(Ui.V(
            Ui.H(Ui.Text(Ui.T("Cuándo pasa la ISS u otro satélite por delante del Sol o de la Luna en los próximos 14 días. Cada tránsito solo se ve desde una franja de pocos kilómetros, así que también se muestran los que pasan cerca y hacia dónde ir."), 13, color: Ui.Secondary, wrap: true), refresh),
            Ui.H(_info, Ui.Text(Ui.T("Mostrar hasta"), 12), near),
            safety,
            Ui.Card("☀ " + Ui.T("Por delante del Sol"), _sun),
            Ui.Card("☾ " + Ui.T("Por delante de la Luna"), _moon),
            Ui.Card(Ui.T("Satélites"), _sats, Ui.H(norad, add, _addError),
                Ui.Caption(Ui.T("El número NORAD de cada satélite está en CelesTrak o en Heavens-Above. Los satélites pequeños apenas ocupan unos píxeles."))),
            Ui.Caption(Ui.T("La hora se calcula con SGP4 y las órbitas de CelesTrak, y el Sol y la Luna con precisión de segundos de arco. Las órbitas cambian (la ISS hace maniobras): vuelve a comprobarlo el mismo día del tránsito. Con órbitas de más de 3 días la hora puede variar varios segundos y la línea central, kilómetros."))));
        Fill();
        _ = Start();
    }

    private static List<int> Ids()
    {
        var s = AppState.Instance.Settings;
        return Transits.DefaultSatellites.Concat(s.TransitExtraNorad.Where(n => !Transits.DefaultSatellites.Contains(n))).ToList();
    }

    private async Task Start()
    {
        await SatelliteStore.Shared.RefreshIfNeeded();
        await Compute();
    }

    private async Task Compute()
    {
        var s = AppState.Instance.Settings;
        var tles = Ids().Select(id => SatelliteStore.Shared.Tles.FirstOrDefault(t => Transits.Norad(t) == id)).OfType<Tle>().ToList();
        if (tles.Count == 0) { Fill(); return; }
        _computing = true; Fill();
        double lat = s.Latitude, lon = s.Longitude, h = s.Elevation / 1000, near = s.TransitNearKm;
        var now = DateTime.UtcNow;
        _events = await Task.Run(() => tles.SelectMany(t => Transits.Find(t, now, 14, lat, lon, h, near)).OrderBy(e => e.Time).ToList());
        _computing = false; Fill();
    }

    private void Fill()
    {
        var st = AppState.Instance; var s = st.Settings; var store = SatelliteStore.Shared;
        var info = Ui.T("Desde %@ (%@°, %@°, %@ m)", s.SiteName, s.Latitude.ToString("F4", System.Globalization.CultureInfo.InvariantCulture),
                        s.Longitude.ToString("F4", System.Globalization.CultureInfo.InvariantCulture), Transits.Num(s.Elevation, 0));
        if (store.Updated is DateTime u) info += "   " + Ui.T("Órbitas de CelesTrak del %@", u.ToString("d MMM HH:mm", Strings.Culture));
        if (store.Error is { } err) info += "   " + err;
        _info.Text = info;
        foreach (var (panel, body) in new[] { (_sun, TransitBody.Sun), (_moon, TransitBody.Moon) })
        {
            panel.Children.Clear();
            var items = _events.Where(e => e.Body == body && e.Time > DateTime.UtcNow.AddMinutes(-1)).ToList();
            if (items.Count == 0)
                panel.Children.Add(Ui.Caption(store.Tles.Count == 0 ? Ui.T("Descargando las órbitas…") : _computing ? Ui.T("Calculando…")
                    : Ui.T("Ningún tránsito en 14 días a menos de %@ km. Es normal: cada uno solo se ve en una franja estrecha.", Transits.Num(s.TransitNearKm, 0))));
            var pixel = Math.Min(s.FovWidthDeg, s.FovHeightDeg) * 3600 / 1080;
            foreach (var e in items)
                panel.Children.Add(Row(e, TransitRating.For(e, pixel, s.GotoMinAltitude, WeatherService.CloudCover(e.Time, st.Weather))));
        }
        _sats.Children.Clear();
        foreach (var id in Ids())
        {
            var name = store.Tles.FirstOrDefault(t => Transits.Norad(t) == id) is { } t ? Transits.DisplayName(t.Name) : $"#{id}";
            var chip = Ui.H(Ui.Text(name, 12));
            if (!Transits.DefaultSatellites.Contains(id))
                chip.Children.Add(Ui.Button("✕", async () => { s.TransitExtraNorad.Remove(id); s.Save(); await Compute(); }));
            _sats.Children.Add(new Border { Child = chip, Background = Ui.CardBg, CornerRadius = new CornerRadius(12), Padding = new Thickness(10, 3), Margin = new Thickness(0, 0, 8, 8) });
        }
    }

    private static IBrush LevelBrush(TransitRating.Level? l) => l switch
    {
        TransitRating.Level.Good => Ui.Good, TransitRating.Level.Possible => Ui.Warn, TransitRating.Level.Hard => Ui.Bad, _ => Ui.AccentSoft,
    };

    private static Control Row(TransitEvent e, TransitRating r)
    {
        // Si desde aquí no se ve, la hora que importa es la de la línea central.
        var t = (e.VisibleHere ? e.Time : e.CenterLineTime).ToLocalTime();
        var rounded = new DateTime((long)Math.Round(t.Ticks / 1e6) * 1_000_000, t.Kind);
        var time = rounded.ToString("HH:mm:ss", Strings.Culture) + Strings.Culture.NumberFormat.NumberDecimalSeparator + rounded.Millisecond / 100;
        var date = rounded.ToString("dddd d MMM", Strings.Culture) + (e.VisibleHere ? "" : " · " + Ui.T("en la línea central"));
        var header = Ui.H(Ui.V(Ui.Text(time, 18, FontWeight.SemiBold), Ui.Caption(date, false)), Ui.Text(e.Satellite, 15, FontWeight.Bold),
            e.VisibleHere ? Ui.Pill("✓ " + Ui.T("Se ve desde aquí"), Ui.Good)
                          : Ui.Pill("➜ " + Ui.T("A %@ km al %@", Transits.Num(e.CenterLineKm, 1), Transits.Compass(e.CenterLineAzimuth)), Ui.Warn),
            Ui.Pill(TransitRating.Label(r.Rating), LevelBrush(r.Rating)));
        header.VerticalAlignment = VerticalAlignment.Center;
        if (e.ElementsAgeDays > 3) header.Children.Add(Ui.Pill(Ui.T("Previsión a %@ días: menos fiable", Transits.Num(e.ElementsAgeDays, 0)), Ui.Warn));
        var c = AppState.Instance.Client;
        var until = (e.Time - DateTime.UtcNow).TotalSeconds;
        if (e.Body == TransitBody.Moon && c.IsConnected && until is > 0 and < 7200)
        {
            var b = Ui.Button(Ui.T("Modo Luna del Seestar"), async () => await Ui.Run(Ui.T("Modo Luna"), c.StartMoonView));
            ToolTip.SetTip(b, Ui.T("Apunta a la Luna y la sigue. Graba el vídeo del tránsito con la app oficial."));
            header.Children.Add(b);
        }
        var bodyName = e.Body == TransitBody.Sun ? Ui.T("Sol") : Ui.T("Luna");
        var parts = new List<string>
        {
            Ui.T("Duración %@ s", Transits.Num(e.DurationHere ?? e.DurationCentral, 2)),
            Ui.T("%@ a %@° de altura, acimut %@° (%@)", bodyName, Transits.Num(e.BodyAltitude, 0), Transits.Num(e.BodyAzimuth, 0), Transits.Compass(e.BodyAzimuth)),
            e.VisibleHere ? (e.OffCenter < 0.7 ? Ui.T("por el centro") : Ui.T("cerca del borde")) : Ui.T("franja de %@ km de ancho", Transits.Num(e.StripHalfWidthKm * 2, 1)),
            Ui.T("%@ a %@ km", e.Satellite, Transits.Num(e.RangeKm, 0)),
        };
        if (e.MoonIllumination is double k) parts.Add(Ui.T("Luna al %@ %%", Transits.Num(k * 100, 0)));
        var v = Ui.V(header, Ui.Text(string.Join(" · ", parts), 12, color: Ui.Secondary, wrap: true));
        v.Spacing = 4;
        foreach (var f in r.Factors)
        {
            var icon = f.Level switch { TransitRating.Level.Good => "✓", TransitRating.Level.Possible => "!", TransitRating.Level.Hard => "✕", _ => "i" };
            v.Children.Add(Ui.H(Ui.Text(icon, 12, FontWeight.Bold, LevelBrush(f.Level)), Ui.Text(f.Text, 12, wrap: true)));
        }
        return v;
    }
}
