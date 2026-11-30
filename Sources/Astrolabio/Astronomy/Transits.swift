import Foundation

enum TransitBody: String, Codable, CaseIterable, Identifiable {
    case sun, moon
    var id: String { rawValue }
    var radiusKm: Double { self == .sun ? 695_700 : 1737.4 }
}

/// Paso de un satélite por delante del Sol o de la Luna, visto desde el lugar de observación
/// (o un casi tránsito cuya línea central pasa cerca).
struct TransitEvent: Identifiable, Equatable {
    var id: String { "\(norad)|\(body.rawValue)|\(Int(time.timeIntervalSince1970))" }
    let satellite: String
    let norad: Int
    let body: TransitBody
    /// Instante de máximo acercamiento al centro del disco, visto desde el lugar.
    let time: Date
    /// Distancia mínima entre el satélite y el centro del disco (°).
    let separation: Double
    /// Radio aparente del disco (°).
    let bodyRadius: Double
    let bodyAltitude: Double
    let bodyAzimuth: Double
    let rangeKm: Double
    /// Tamaño aparente del satélite (″), si se conoce su tamaño.
    let satelliteArcsec: Double?
    /// Duración vista desde el lugar (s); nil si desde aquí no cruza el disco.
    let durationHere: Double?
    /// Duración en la línea central (s).
    let durationCentral: Double
    /// Distancia a la línea central (km) y dirección en la que está (acimut, °).
    let centerLineKm: Double
    let centerLineAzimuth: Double
    /// Hora del tránsito en la línea central (si desde aquí no se ve, es la que cuenta al desplazarse).
    let centerLineTime: Date
    /// Media anchura de la franja desde la que se ve el tránsito (km).
    let stripHalfWidthKm: Double
    /// Fracción iluminada de la Luna y si el satélite pasa por la parte iluminada.
    let moonIllumination: Double?
    let crossesLitPart: Bool?
    /// Antigüedad de los elementos orbitales en el momento del tránsito (días).
    let elementsAgeDays: Double

    var visibleHere: Bool { separation < bodyRadius }
    /// 0 = por el centro, 1 = rozando el borde.
    var offCenter: Double { separation / bodyRadius }
}

enum Transits {
    /// Tamaño máximo (m) de los satélites conocidos, por número NORAD.
    static let knownSizes: [Int: Double] = [25544: 109, 48274: 55, 20580: 13.2]
    /// Satélites que se buscan siempre: ISS, Tiangong y Hubble.
    static let defaultSatellites = [25544, 48274, 20580]

    private static let deg = Double.pi / 180

    private struct Geometry {
        let obs: SIMD3<Double>, east: SIMD3<Double>, north: SIMD3<Double>, up: SIMD3<Double>
        init(lat: Double, lon: Double, heightKm: Double) {
            obs = Satellites.observer(lat: lat, lon: lon, heightKm: heightKm)
            let p = lat * Double.pi / 180, l = lon * Double.pi / 180
            east = SIMD3(-sin(l), cos(l), 0)
            north = SIMD3(-sin(p) * cos(l), -sin(p) * sin(l), cos(p))
            up = SIMD3(cos(p) * cos(l), cos(p) * sin(l), sin(p))
        }
        func altAz(_ v: SIMD3<Double>) -> (alt: Double, az: Double) {
            let n = len(v)
            var az = atan2(dot(v, east), dot(v, north)) / Transits.deg
            if az < 0 { az += 360 }
            return (asin(dot(v, up) / n) / Transits.deg, az)
        }
    }

    @inline(__always) private static func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }
    @inline(__always) private static func len(_ a: SIMD3<Double>) -> Double { dot(a, a).squareRoot() }
    @inline(__always) private static func angle(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        // atan2 es más preciso que acos para ángulos pequeños.
        let c = SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
        return atan2(len(c), dot(a, b))
    }

    /// Satélite en coordenadas terrestres (km) a partir de su posición TEME.
    static func satelliteEarthFixed(_ r: SIMD3<Double>, _ date: Date) -> SIMD3<Double> {
        let g = Satellites.gmst(Astro.julianDay(date))
        return SIMD3(r.x * cos(g) + r.y * sin(g), -r.x * sin(g) + r.y * cos(g), r.z)
    }

    static func bodyEarthFixed(_ body: TransitBody, _ date: Date) -> SIMD3<Double> {
        let p = body == .sun ? PreciseSunMoon.sun(date) : PreciseSunMoon.moon(date)
        return PreciseSunMoon.earthFixed(raDeg: p.ra, decDeg: p.dec, distanceKm: p.distanceKm, date: date)
    }

    /// Número NORAD de un TLE (columnas 3-7 de la primera línea).
    static func norad(_ tle: TLE) -> Int? {
        let c = Array(tle.line1)
        guard c.count > 7 else { return nil }
        return Int(String(c[2..<7]).trimmingCharacters(in: .whitespaces))
    }

    /// Tránsitos y casi tránsitos (línea central a menos de `nearKm`) en los próximos `days` días.
    static func find(_ tle: TLE, from start: Date = Date(), days: Double = 14, lat: Double, lon: Double,
                     heightKm: Double = 0.6, nearKm: Double = 15, minBodyAltitude: Double = 5) -> [TransitEvent] {
        guard let sgp = SGP4(tle), let id = norad(tle) else { return [] }
        let geo = Geometry(lat: lat, lon: lon, heightKm: heightKm)
        let end = start.addingTimeInterval(days * 86400)
        func sat(_ t: Date) -> SIMD3<Double>? { sgp.position(at: t).map { satelliteEarthFixed($0, t) - geo.obs } }
        func sep(_ body: TransitBody, _ t: Date) -> Double? {
            guard let s = sat(t) else { return nil }
            return angle(s, bodyEarthFixed(body, t) - geo.obs) / deg
        }

        // Separación máxima que puede corresponder a una línea central a menos de `nearKm` (satélites a ≥ 350 km).
        let maxSep = nearKm / 350 / deg + 0.3
        var out: [TransitEvent] = []
        var history: [TransitBody: [(t: Date, sep: Double)]] = [:]
        var t = start
        while t < end {
            guard let s = sat(t) else { break }
            let satAlt = geo.altAz(s).alt
            if satAlt < -2 {
                history = [:]
                t = t.addingTimeInterval(satAlt < -30 ? 90 : 20)
                continue
            }
            var closest = 180.0
            for body in TransitBody.allCases {
                let b = bodyEarthFixed(body, t) - geo.obs
                if geo.altAz(b).alt < minBodyAltitude - 1 { history[body] = nil; continue }
                let d = angle(s, b) / deg
                closest = min(closest, d)
                var h = history[body] ?? []
                h.append((t, d))
                if h.count > 3 { h.removeFirst() }
                history[body] = h
                // Mínimo local de la separación: se afina entre la muestra anterior y la actual.
                if h.count == 3, h[1].sep <= h[0].sep, h[1].sep <= h[2].sep, h[1].sep < maxSep,
                   let tm = refine(lo: h[0].t, hi: h[2].t, { sep(body, $0) ?? 180 }),
                   var ev = event(sgp: sgp, tle: tle, norad: id, body: body, at: tm, geo: geo),
                   ev.bodyAltitude >= minBodyAltitude, ev.visibleHere || ev.centerLineKm <= nearKm * 2 {
                    if !ev.visibleHere { ev = refineCenterLine(ev, sgp: sgp, tle: tle, lat: lat, lon: lon, heightKm: heightKm) }
                    guard ev.visibleHere || ev.centerLineKm <= nearKm else { continue }
                    if !out.contains(where: { $0.body == body && abs($0.time.timeIntervalSince(ev.time)) < 5 }) { out.append(ev) }
                }
            }
            // El satélite recorre como mucho ~1,5 °/s: con este paso nunca se salta el mínimo.
            t = t.addingTimeInterval(min(20, max(0.02, closest * 0.3)))
        }
        return out
    }

    /// Afina la línea central: la estimación lineal se aleja con la distancia, así que se va al punto
    /// estimado, se recalcula desde allí y se repite hasta que el satélite pasa por el centro.
    private static func refineCenterLine(_ ev: TransitEvent, sgp: SGP4, tle: TLE, lat: Double, lon: Double,
                                         heightKm: Double) -> TransitEvent {
        var p = (lat: lat, lon: lon), t = ev.time
        var last: TransitEvent?
        for _ in 0..<6 {
            let cur = last ?? ev
            if last != nil && cur.centerLineKm < 0.02 { break }
            p = destination(p.lat, p.lon, km: cur.centerLineKm, azimuth: cur.centerLineAzimuth)
            let geo = Geometry(lat: p.lat, lon: p.lon, heightKm: heightKm)
            let f = { (d: Date) -> Double in
                guard let r = sgp.position(at: d) else { return 180 }
                return angle(satelliteEarthFixed(r, d) - geo.obs, bodyEarthFixed(ev.body, d) - geo.obs)
            }
            guard let tm = refine(lo: t.addingTimeInterval(-15), hi: t.addingTimeInterval(15), f),
                  let e = event(sgp: sgp, tle: tle, norad: ev.norad, body: ev.body, at: tm, geo: geo) else { return ev }
            t = tm; last = e
        }
        guard let c = last else { return ev }
        // Punto de la línea central más cercano: distancia y rumbo desde el lugar de observación.
        let (km, az) = distanceAzimuth(lat, lon, p.lat, p.lon)
        return TransitEvent(satellite: ev.satellite, norad: ev.norad, body: ev.body, time: ev.time, separation: ev.separation,
                            bodyRadius: ev.bodyRadius, bodyAltitude: ev.bodyAltitude, bodyAzimuth: ev.bodyAzimuth,
                            rangeKm: ev.rangeKm, satelliteArcsec: ev.satelliteArcsec, durationHere: ev.durationHere,
                            durationCentral: c.durationCentral, centerLineKm: km, centerLineAzimuth: az,
                            centerLineTime: c.time, stripHalfWidthKm: c.stripHalfWidthKm, moonIllumination: ev.moonIllumination,
                            crossesLitPart: c.crossesLitPart, elementsAgeDays: ev.elementsAgeDays)
    }

    /// Punto a `km` en la dirección `azimuth` (esfera de 6371 km; error despreciable a estas distancias).
    static func destination(_ lat: Double, _ lon: Double, km: Double, azimuth: Double) -> (lat: Double, lon: Double) {
        let d = km / 6371.0, la = lat * deg, lo = lon * deg, a = azimuth * deg
        let la2 = asin(sin(la) * cos(d) + cos(la) * sin(d) * cos(a))
        let lo2 = lo + atan2(sin(a) * sin(d) * cos(la), cos(d) - sin(la) * sin(la2))
        return (la2 / deg, lo2 / deg)
    }

    static func distanceAzimuth(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> (km: Double, az: Double) {
        let p1 = lat1 * deg, p2 = lat2 * deg, dl = (lon2 - lon1) * deg
        let h = pow(sin((p2 - p1) / 2), 2) + cos(p1) * cos(p2) * pow(sin(dl / 2), 2)
        let km = 2 * 6371.0 * asin(min(1, h.squareRoot()))
        let az = atan2(sin(dl) * cos(p2), cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)) / deg
        return (km, Astro.norm360(az))
    }

    /// Mínimo de una función unimodal por sección áurea (precisión de 1 ms).
    private static func refine(lo: Date, hi: Date, _ f: (Date) -> Double) -> Date? {
        var a = lo.timeIntervalSince1970, b = hi.timeIntervalSince1970
        let g = (sqrt(5.0) - 1) / 2
        var c = b - g * (b - a), d = a + g * (b - a)
        var fc = f(Date(timeIntervalSince1970: c)), fd = f(Date(timeIntervalSince1970: d))
        while b - a > 0.001 {
            if fc < fd { b = d; d = c; fd = fc; c = b - g * (b - a); fc = f(Date(timeIntervalSince1970: c)) }
            else { a = c; c = d; fc = fd; d = a + g * (b - a); fd = f(Date(timeIntervalSince1970: d)) }
        }
        return Date(timeIntervalSince1970: (a + b) / 2)
    }

    private static func event(sgp: SGP4, tle: TLE, norad id: Int, body: TransitBody, at t: Date, geo: Geometry) -> TransitEvent? {
        func dirs(_ d: Date) -> (s: SIMD3<Double>, b: SIMD3<Double>)? {
            guard let r = sgp.position(at: d) else { return nil }
            return (satelliteEarthFixed(r, d) - geo.obs, bodyEarthFixed(body, d) - geo.obs)
        }
        guard let now = dirs(t), let before = dirs(t.addingTimeInterval(-0.05)), let after = dirs(t.addingTimeInterval(0.05)) else { return nil }
        let s = now.s, b = now.b
        let range = len(s), sHat = s / range, bHat = b / len(b)
        let sepRad = angle(s, b)
        let radiusRad = asin(min(1, body.radiusKm / len(b)))
        // Movimiento aparente del satélite respecto al disco (rad/s).
        let rel = (after.s / len(after.s) - before.s / len(before.s)) - (after.b / len(after.b) - before.b / len(before.b))
        let rate = len(rel) / 0.1
        guard rate > 0 else { return nil }
        // Desplazamiento del satélite respecto al centro del disco, en el plano del cielo.
        // En el mínimo, el desplazamiento es perpendicular al movimiento aparente: se usa esa dirección
        // (bien definida aunque pase justo por el centro), con el signo del lado por el que pasa.
        let off = sHat - dot(sHat, bHat) * bHat
        let cross = SIMD3(bHat.y * rel.z - bHat.z * rel.y, bHat.z * rel.x - bHat.x * rel.z, bHat.x * rel.y - bHat.y * rel.x)
        let c = cross / len(cross)
        let n = dot(off, c) >= 0 ? c : -c
        // Moverse Δ en horizontal desplaza el satélite −Δ⊥/distancia en el cielo: la línea central queda
        // en la dirección de la componente horizontal de n, a sep·distancia/|n_h|.
        let ne = dot(n, geo.east), nn = dot(n, geo.north)
        let nh = max(1e-6, (ne * ne + nn * nn).squareRoot())
        var az = atan2(ne, nn) / deg
        if az < 0 { az += 360 }
        let aa = geo.altAz(b)
        var illum: Double?, lit: Bool?
        if body == .moon {
            // Fracción iluminada vista desde el lugar: k = (1 + cos i) / 2, con i el ángulo de fase.
            let sunV = bodyEarthFixed(.sun, t) - geo.obs
            let k = (1 - dot(bHat, (sunV - b) / len(sunV - b))) / 2
            illum = k
            // Punto del disco por el que pasa (en radios): x hacia el Sol, y perpendicular. Si desde aquí no
            // cruza, se mira la línea central (por el centro del disco). Está iluminado si x ≥ (1 − 2k)·√(1 − y²).
            var toSun = sunV / len(sunV) - dot(sunV / len(sunV), bHat) * bHat
            if len(toSun) > 1e-9 { toSun /= len(toSun) }
            let p = sepRad < radiusRad ? sepRad / radiusRad : 0
            let x = p * dot(n, toSun), y2 = max(0, p * p - x * x)
            lit = x >= (1 - 2 * k) * (max(0, 1 - y2)).squareRoot()
        }
        let size = knownSizes[id].map { $0 / 1000 / range / deg * 3600 }
        return TransitEvent(
            satellite: displayName(tle.name), norad: id, body: body, time: t,
            separation: sepRad / deg, bodyRadius: radiusRad / deg, bodyAltitude: aa.alt, bodyAzimuth: aa.az,
            rangeKm: range, satelliteArcsec: size,
            durationHere: sepRad < radiusRad ? 2 * (radiusRad * radiusRad - sepRad * sepRad).squareRoot() / rate : nil,
            durationCentral: 2 * radiusRad / rate,
            centerLineKm: sepRad * range / nh, centerLineAzimuth: az, centerLineTime: t, stripHalfWidthKm: radiusRad * range / nh,
            moonIllumination: illum, crossesLitPart: lit,
            elementsAgeDays: Astro.julianDay(t) - tle.epochJD)
    }

    /// Nombre corto: «ISS», «Tiangong», «Hubble» o el de CelesTrak.
    static func displayName(_ name: String) -> String {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.hasPrefix("ISS") { return "ISS" }
        if n.hasPrefix("CSS") || n.uppercased().hasPrefix("TIANGONG") { return "Tiangong" }
        if n == "HST" { return "Hubble" }
        return n
    }

    /// Número con los decimales y el separador del idioma de la app («1,75»).
    static func num(_ x: Double, _ digits: Int) -> String {
        x.formatted(.number.precision(.fractionLength(digits)).locale(Loc.shared.locale))
    }

    /// Punto cardinal (16 rumbos) de un acimut.
    static func compass(_ az: Double) -> String {
        let names = [tr("N"), tr("NNE"), tr("NE"), tr("ENE"), tr("E"), tr("ESE"), tr("SE"), tr("SSE"),
                     tr("S"), tr("SSO"), tr("SO"), tr("OSO"), tr("O"), tr("ONO"), tr("NO"), tr("NNO")]
        return names[Int((Astro.norm360(az) + 11.25) / 22.5) % 16]
    }
}

/// Valoración de si un tránsito se podrá ver y captar con el Seestar.
struct TransitRating: Equatable {
    enum Level: Int, Comparable {
        case hard, possible, good
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
        var label: String { [tr("Difícil"), tr("Posible"), tr("Buena")][rawValue] }
    }
    struct Factor: Equatable {
        /// nil: solo informa (no cuenta para la nota).
        let level: Level?
        let text: String
    }
    let level: Level
    let factors: [Factor]
}

extension TransitEvent {
    /// `pixelArcsec`: escala del Seestar (″/píxel, del campo y la resolución del sensor);
    /// `minAltitude`: altura mínima de apuntado; `cloudCover`: previsión de nubes a esa hora (%), si la hay.
    func rating(pixelArcsec: Double, minAltitude: Double, cloudCover: Double?) -> TransitRating {
        typealias F = TransitRating.Factor
        var f: [F] = []
        let alt = bodyAltitude
        if alt < minAltitude {
            f.append(F(level: .hard, text: tr("A %.0f° de altura, por debajo de la altura mínima de apuntado (%.0f°).", alt, minAltitude)))
        } else if alt < 15 {
            f.append(F(level: .hard, text: tr("Muy bajo (%.0f°): mucha turbulencia y posibles obstáculos.", alt)))
        } else if alt < 30 {
            f.append(F(level: .possible, text: tr("Bajo (%.0f°): algo de turbulencia.", alt)))
        } else {
            f.append(F(level: .good, text: tr("Buena altura (%.0f°).", alt)))
        }
        if !visibleHere {
            f.append(F(level: .possible, text: tr("Desde aquí no se ve: la línea central está a %@ km al %@.",
                                                  Transits.num(centerLineKm, 1), Transits.compass(centerLineAzimuth))))
        } else if offCenter < 0.7 {
            f.append(F(level: .good, text: tr("Pasa cerca del centro del disco.")))
        } else {
            f.append(F(level: .possible, text: tr("Pasa cerca del borde: el tránsito es más corto.")))
        }
        if body == .moon, let k = moonIllumination {
            if k < 0.08 {
                f.append(F(level: .hard, text: tr("Luna casi nueva: el disco apenas se ve.")))
            } else if crossesLitPart == false {
                f.append(F(level: .hard, text: tr("Cruza la parte oscura de la Luna (%.0f %% iluminada).", k * 100)))
            } else if k < 0.3 {
                f.append(F(level: .possible, text: tr("Luna fina (%.0f %% iluminada).", k * 100)))
            } else {
                f.append(F(level: .good, text: tr("Pasa por la parte iluminada (%.0f %% iluminada).", k * 100)))
            }
        }
        if let size = satelliteArcsec {
            let px = size / pixelArcsec
            let s = String(format: "%.0f″ ≈ %.0f px", size, px)
            if px >= 12 { f.append(F(level: .good, text: tr("Tamaño %@: se distinguirá su forma.", s))) }
            else if px >= 4 { f.append(F(level: .possible, text: tr("Tamaño %@: una silueta pequeña.", s))) }
            else { f.append(F(level: .hard, text: tr("Tamaño %@: apenas unos píxeles.", s))) }
        } else {
            f.append(F(level: .possible, text: tr("Tamaño del satélite desconocido.")))
        }
        let dur = durationHere ?? durationCentral
        let ds = Transits.num(dur, 2)
        if dur >= 0.8 { f.append(F(level: .good, text: tr("Dura %@ s: graba vídeo (no apiles).", ds))) }
        else if dur >= 0.3 { f.append(F(level: .possible, text: tr("Dura solo %@ s: empieza a grabar vídeo antes.", ds))) }
        else { f.append(F(level: .hard, text: tr("Dura %@ s: muy pocos fotogramas de vídeo.", ds))) }
        if let c = cloudCover {
            let lv: TransitRating.Level = c < 30 ? .good : (c <= 70 ? .possible : .hard)
            f.append(F(level: lv, text: tr("Nubes previstas: %.0f %%.", c)))
        } else {
            f.append(F(level: nil, text: tr("Todavía no hay previsión de nubes para ese momento.")))
        }
        if body == .sun {
            f.append(F(level: nil, text: tr("Necesita el filtro solar del Seestar puesto.")))
        }
        let level = f.compactMap(\.level).min() ?? .possible
        return TransitRating(level: level, factors: f)
    }
}
