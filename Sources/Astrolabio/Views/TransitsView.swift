import SwiftUI

/// Cálculo de los tránsitos en segundo plano (14 días, varios satélites).
@MainActor
final class TransitModel: ObservableObject {
    static let shared = TransitModel()
    @Published private(set) var events: [TransitEvent] = []
    @Published private(set) var computing = false
    @Published private(set) var computedAt: Date?
    private var key = ""

    func update(tles: [TLE], lat: Double, lon: Double, elevation: Double, nearKm: Double, force: Bool = false) async {
        let k = "\(lat),\(lon),\(elevation),\(nearKm),\(tles.map(\.line1).joined()),\(Int(Date().timeIntervalSince1970 / 3600))"
        guard force || k != key, !tles.isEmpty else { return }
        key = k
        computing = true
        defer { computing = false }
        let h = elevation / 1000
        events = await Task.detached(priority: .userInitiated) {
            tles.flatMap { Transits.find($0, lat: lat, lon: lon, heightKm: h, nearKm: nearKm) }.sorted { $0.time < $1.time }
        }.value
        computedAt = Date()
    }
}

@MainActor
struct TransitsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var client: SeestarClient
    @EnvironmentObject var sky: SkyStore
    @ObservedObject private var store = SatelliteStore.shared
    @ObservedObject private var model = TransitModel.shared
    @State private var newNorad = ""
    @State private var adding = false
    @State private var addError: String?

    private var noradIDs: [Int] { Transits.defaultSatellites + settings.transitExtraNorad.filter { !Transits.defaultSatellites.contains($0) } }
    private var tles: [TLE] { noradIDs.compactMap { id in store.tles.first { Transits.norad($0) == id } } }
    /// Escala del Seestar (″/píxel): campo de visión entre las 1080 filas del sensor.
    private var pixelArcsec: Double { min(settings.fovWidthDeg, settings.fovHeightDeg) * 3600 / 1080 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                safetyCard
                list(.sun, title: tr("Por delante del Sol"), icon: "sun.max")
                list(.moon, title: tr("Por delante de la Luna"), icon: "moon")
                satellitesCard
                Text(tr("La hora se calcula con SGP4 y las órbitas de CelesTrak, y el Sol y la Luna con precisión de segundos de arco. Las órbitas cambian (la ISS hace maniobras): vuelve a comprobarlo el mismo día del tránsito. Con órbitas de más de 3 días la hora puede variar varios segundos y la línea central, kilómetros."))
                    .font(.caption).foregroundStyle(.tertiary)
            }
            .padding(20)
        }
        .navigationTitle(tr("Tránsitos"))
        .task {
            await store.refreshIfNeeded()
            await recompute()
        }
        .onChange(of: settings.transitNearKm) { _, _ in Task { await recompute() } }
        .onChange(of: settings.transitExtraNorad) { _, _ in Task { await recompute() } }
        .onChange(of: store.tles.count) { _, _ in Task { await recompute() } }
    }

    private func recompute(force: Bool = false) async {
        await model.update(tles: tles, lat: settings.latitude, lon: settings.longitude, elevation: settings.elevation,
                           nearKm: settings.transitNearKm, force: force)
    }

    // MARK: Cabecera

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("Cuándo pasa la ISS u otro satélite por delante del Sol o de la Luna en los próximos 14 días. Cada tránsito solo se ve desde una franja de pocos kilómetros, así que también se muestran los que pasan cerca y hacia dónde ir."))
                    .foregroundStyle(.secondary)
                Spacer()
                if model.computing { ProgressView().controlSize(.small) }
                Button(tr("Actualizar órbitas")) { Task { await store.refreshIfNeeded(force: true); await recompute(force: true) } }
            }
            HStack(spacing: 12) {
                Text(tr("Desde %@ (%@°, %@°, %@ m)", settings.siteName, String(format: "%.4f", settings.latitude),
                        String(format: "%.4f", settings.longitude), Transits.num(settings.elevation, 0)))
                    .font(.caption).foregroundStyle(.secondary)
                if let u = store.updated {
                    Text(tr("Órbitas de CelesTrak del %@", u.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Loc.shared.locale))))
                        .font(.caption).foregroundStyle(Date().timeIntervalSince(u) > 3 * 86400 ? Theme.warn : .secondary)
                }
                if let e = store.error { Text(e).font(.caption).foregroundStyle(Theme.warn) }
                Spacer()
                Picker(tr("Mostrar hasta"), selection: $settings.transitNearKm) {
                    ForEach([5.0, 15, 30, 50], id: \.self) { km in Text(tr("%@ km de la línea central", Transits.num(km, 0))).tag(km) }
                }
                .frame(maxWidth: 300)
            }
        }
    }

    private var safetyCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.title2).foregroundStyle(Theme.bad)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Peligro: el Sol")).font(.headline).foregroundStyle(Theme.bad)
                Text(tr("Nunca mires al Sol ni apuntes el Seestar hacia él sin el filtro solar puesto: daña la vista y el sensor. Astrolabio nunca apunta al Sol; para un tránsito solar usa la app oficial con el filtro solar."))
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.bad.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.bad.opacity(0.5)))
    }

    // MARK: Listas

    private func list(_ body: TransitBody, title: String, icon: String) -> some View {
        let items = model.events.filter { $0.body == body && $0.time > Date().addingTimeInterval(-60) }
        return Card(title: title, systemImage: icon) {
            if items.isEmpty {
                Text(store.tles.isEmpty ? tr("Descargando las órbitas…") : (model.computing ? tr("Calculando…") :
                     tr("Ningún tránsito en 14 días a menos de %@ km. Es normal: cada uno solo se ve en una franja estrecha.", Transits.num(settings.transitNearKm, 0))))
                    .foregroundStyle(.secondary)
            }
            ForEach(items) { e in
                TransitRow(event: e, rating: e.rating(pixelArcsec: pixelArcsec, minAltitude: settings.gotoMinAltitude,
                                                      cloudCover: WeatherService.cloudCover(at: e.time, in: sky.hours)))
                if e.id != items.last?.id { Divider().overlay(Theme.cardStroke) }
            }
        }
    }

    // MARK: Satélites

    private var satellitesCard: some View {
        Card(title: tr("Satélites"), systemImage: "airplane") {
            HStack(spacing: 8) {
                ForEach(noradIDs, id: \.self) { id in
                    let name = store.tles.first { Transits.norad($0) == id }.map { Transits.displayName($0.name) } ?? "#\(id)"
                    HStack(spacing: 4) {
                        Text(name)
                        if !Transits.defaultSatellites.contains(id) {
                            Button { settings.transitExtraNorad.removeAll { $0 == id } } label: { Image(systemName: "xmark.circle.fill") }
                                .buttonStyle(.plain).help(tr("Quitar"))
                        }
                    }
                    .font(.callout)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(Theme.accent.opacity(0.15)))
                }
            }
            HStack {
                TextField(tr("Número NORAD (p. ej. 25544)"), text: $newNorad).frame(maxWidth: 220)
                Button(tr("Añadir")) { Task { await add() } }.disabled(Int(newNorad.trimmingCharacters(in: .whitespaces)) == nil || adding)
                if adding { ProgressView().controlSize(.small) }
                if let addError { Text(addError).font(.caption).foregroundStyle(Theme.warn) }
            }
            Text(tr("El número NORAD de cada satélite está en CelesTrak o en Heavens-Above. Los satélites pequeños apenas ocupan unos píxeles."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func add() async {
        guard let id = Int(newNorad.trimmingCharacters(in: .whitespaces)) else { return }
        adding = true; addError = nil
        defer { adding = false }
        if noradIDs.contains(id) { newNorad = ""; return }
        if await store.fetch(norad: id) != nil {
            settings.transitExtraNorad.append(id)
            newNorad = ""
        } else {
            addError = tr("No se encontró ese satélite en CelesTrak.")
        }
    }
}

/// Un tránsito: hora exacta, dónde se ve, valoración y detalles.
@MainActor
struct TransitRow: View {
    let event: TransitEvent
    let rating: TransitRating
    @EnvironmentObject var client: SeestarClient

    var body: some View {
        let e = event
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    // Si desde aquí no se ve, la hora que importa es la de la línea central.
                    let t = e.visibleHere ? e.time : e.centerLineTime
                    Text(Self.preciseTime(t)).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                    Text(t.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(Loc.shared.locale))
                         + (e.visibleHere ? "" : " · " + tr("en la línea central")))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(minWidth: 140, alignment: .leading)
                Text(e.satellite).font(.headline)
                if e.visibleHere {
                    Pill(text: tr("Se ve desde aquí"), systemImage: "checkmark.circle", color: Theme.good)
                } else {
                    Pill(text: tr("A %@ km al %@", Transits.num(e.centerLineKm, 1), Transits.compass(e.centerLineAzimuth)),
                         systemImage: "location.north.line", color: Theme.warn)
                }
                Pill(text: rating.level.label, systemImage: ratingIcon, color: ratingColor)
                if e.elementsAgeDays > 3 {
                    Pill(text: tr("Previsión a %@ días: menos fiable", Transits.num(e.elementsAgeDays, 0)), systemImage: "clock.badge.exclamationmark", color: Theme.warn)
                }
                Spacer()
                if e.body == .moon, client.isConnected, e.time.timeIntervalSinceNow < 7200, e.time.timeIntervalSinceNow > 0 {
                    Button(tr("Modo Luna del Seestar")) {
                        ActionRunner.run(client, tr("Modo Luna")) { try await client.startMoonView() }
                    }
                    .help(tr("Apunta a la Luna y la sigue. Graba el vídeo del tránsito con la app oficial."))
                }
            }
            Text(details).font(.callout).foregroundStyle(.secondary)
            ForEach(Array(rating.factors.enumerated()), id: \.offset) { _, f in
                Label { Text(f.text) } icon: { Image(systemName: icon(f.level)).foregroundStyle(color(f.level)) }
                    .font(.caption)
            }
        }
        .padding(.vertical, 4)
    }

    private var details: String {
        let e = event
        let bodyName = e.body == .sun ? tr("Sol") : tr("Luna")
        var parts = [tr("Duración %@ s", Transits.num(e.durationHere ?? e.durationCentral, 2)),
                     tr("%@ a %@° de altura, acimut %@° (%@)", bodyName, Transits.num(e.bodyAltitude, 0),
                        Transits.num(e.bodyAzimuth, 0), Transits.compass(e.bodyAzimuth))]
        if e.visibleHere {
            parts.append(e.offCenter < 0.7 ? tr("por el centro") : tr("cerca del borde"))
        } else {
            parts.append(tr("franja de %@ km de ancho", Transits.num(e.stripHalfWidthKm * 2, 1)))
        }
        parts.append(tr("%@ a %@ km", e.satellite, Transits.num(e.rangeKm, 0)))
        if let k = e.moonIllumination { parts.append(tr("Luna al %@ %%", Transits.num(k * 100, 0))) }
        return parts.joined(separator: " · ")
    }

    private var ratingColor: Color { [Theme.bad, Theme.warn, Theme.good][rating.level.rawValue] }
    private var ratingIcon: String { ["xmark.octagon", "questionmark.circle", "star.fill"][rating.level.rawValue] }
    private func color(_ l: TransitRating.Level?) -> Color { l.map { [Theme.bad, Theme.warn, Theme.good][$0.rawValue] } ?? Theme.accentSoft }
    private func icon(_ l: TransitRating.Level?) -> String {
        l.map { ["xmark.circle", "exclamationmark.circle", "checkmark.circle"][$0.rawValue] } ?? "info.circle"
    }

    /// Hora local con décimas de segundo («15:21:04,7»).
    static func preciseTime(_ date: Date) -> String {
        let rounded = Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 10).rounded() / 10)
        let c = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: rounded)
        let tenth = Int((Double(c.nanosecond ?? 0) / 1e8).rounded()) % 10
        let sep = Loc.shared.locale.decimalSeparator ?? ","
        return String(format: "%02d:%02d:%02d%@%d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0, sep, tenth)
    }
}
