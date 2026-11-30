import Testing
import Foundation
@testable import Astrolabio

/// Tránsitos: Sol y Luna de precisión, búsqueda de tránsitos y valoración. Los valores de referencia
/// se comprobaron con Skyfield y las efemérides JPL DE421 (diferencias: < 10 ms y < 5″).
@MainActor
struct TransitTests {
    // Órbitas de CelesTrak del 30-11-2026.
    static let iss = TLE.parse(name: "ISS (ZARYA)",
        line1: "1 25544U 98067A   26334.10394021  .00004567  00000+0  88986-4 0  9992",
        line2: "2 25544  51.6306 198.9932 0007434  79.6878 280.4949 15.49657432597471")!
    static let css = TLE.parse(name: "CSS (TIANHE)",
        line1: "1 48274U 21035A   26334.50299391  .00013447  00000+0  16604-3 0  9990",
        line2: "2 48274  41.4710  31.2381 0009306 324.7165  35.3057 15.59862325319145")!
    static let start = Date(timeIntervalSince1970: 1796072400)   // 2026-11-30 21:00 UTC
    static let alcala = (lat: 40.4818, lon: -3.3643, h: 0.6)

    /// Fecha UTC cuyo instante TT es el dado (para comparar con los ejemplos de Meeus, en TD).
    private func td(_ y: Int, _ m: Int, _ d: Int) -> Date {
        var c = DateComponents(); c.year = y; c.month = m; c.day = d
        c.timeZone = TimeZone(identifier: "UTC")
        return Calendar(identifier: .gregorian).date(from: c)!.addingTimeInterval(-PreciseSunMoon.deltaT)
    }

    @Test func testMoonMatchesMeeusExample() {
        // Meeus, ejemplo 47.a: 12-04-1992 0h TD → α = 134,688470°, δ = 13,768368°, Δ = 368 409,7 km.
        let m = PreciseSunMoon.moon(td(1992, 4, 12))
        #expect(abs(m.ra - 134.688470) < 0.002)
        #expect(abs(m.dec - 13.768368) < 0.002)
        #expect(abs(m.distanceKm - 368409.7) < 5)
    }

    @Test func testSunMatchesMeeusExample() {
        // Meeus, ejemplo 25.a: 13-10-1992 0h TD → α = 198,38083°, δ = −7,78507°.
        let s = PreciseSunMoon.sun(td(1992, 10, 13))
        #expect(abs(s.ra - 198.38083) < 0.003)
        #expect(abs(s.dec + 7.78507) < 0.003)
    }

    @Test func testIssSolarNearTransitMatchesJPL() throws {
        let events = Transits.find(Self.iss, from: Self.start, days: 14, lat: Self.alcala.lat, lon: Self.alcala.lon,
                                   heightKm: Self.alcala.h, nearKm: 50)
        let e = try #require(events.first { $0.body == .sun && abs($0.time.timeIntervalSince1970 - 1796916064.71) < 1 })
        // Skyfield + DE421: mínimo 0,001 s antes, a 1138,7″ del centro del Sol.
        #expect(abs(e.time.timeIntervalSince1970 - 1796916064.709) < 0.05)
        #expect(abs(e.separation * 3600 - 1138.7) < 10)
        #expect(!e.visibleHere)
        #expect(abs(e.centerLineKm - 35.2) < 0.5)
        #expect(Transits.compass(e.centerLineAzimuth) == tr("NE"))
        #expect(abs(e.bodyAltitude - 12.07) < 0.1)
        #expect(e.durationCentral > 1.5 && e.durationCentral < 2)
    }

    @Test func testCenterLineReallyCrossesTheDisc() throws {
        let events = Transits.find(Self.css, from: Self.start, days: 3, lat: Self.alcala.lat, lon: Self.alcala.lon,
                                   heightKm: Self.alcala.h, nearKm: 50)
        let e = try #require(events.first { $0.body == .moon && abs($0.time.timeIntervalSince1970 - 1796185797.22) < 1 })
        #expect(abs(e.time.timeIntervalSince1970 - 1796185797.227) < 0.05)
        #expect(abs((e.moonIllumination ?? 0) - 0.396) < 0.01)
        #expect(e.crossesLitPart == false)        // 40 % iluminada: el centro del disco está a oscuras
        // Desde el punto de la línea central, el satélite pasa por el centro del disco.
        let p = Transits.destination(Self.alcala.lat, Self.alcala.lon, km: e.centerLineKm, azimuth: e.centerLineAzimuth)
        let there = Transits.find(Self.css, from: e.time.addingTimeInterval(-120), days: 240.0 / 86400,
                                  lat: p.lat, lon: p.lon, heightKm: Self.alcala.h, nearKm: 5)
        let c = try #require(there.first { $0.body == .moon })
        #expect(c.visibleHere)
        #expect(c.offCenter < 0.05)
        #expect(abs(c.time.timeIntervalSince(e.centerLineTime)) < 0.05)   // la hora mostrada para quien se desplaza
        #expect(abs(c.durationHere! - c.durationCentral) < 0.01)
    }

    @Test func testRatingTakesTheWorstFactor() {
        func ev(alt: Double, sep: Double, illum: Double?, lit: Bool?, dur: Double, body: TransitBody = .moon) -> TransitEvent {
            TransitEvent(satellite: "ISS", norad: 25544, body: body, time: Date(), separation: sep, bodyRadius: 0.25,
                         bodyAltitude: alt, bodyAzimuth: 180, rangeKm: 450, satelliteArcsec: 50, durationHere: dur,
                         durationCentral: dur, centerLineKm: 0.5, centerLineAzimuth: 0, centerLineTime: Date(), stripHalfWidthKm: 3,
                         moonIllumination: illum, crossesLitPart: lit, elementsAgeDays: 1)
        }
        let good = ev(alt: 50, sep: 0.05, illum: 0.9, lit: true, dur: 1.0).rating(pixelArcsec: 2.43, minAltitude: 15, cloudCover: 10)
        #expect(good.level == .good)
        #expect(ev(alt: 50, sep: 0.05, illum: 0.9, lit: true, dur: 1.0).rating(pixelArcsec: 2.43, minAltitude: 15, cloudCover: 50).level == .possible)
        #expect(ev(alt: 10, sep: 0.05, illum: 0.9, lit: true, dur: 1.0).rating(pixelArcsec: 2.43, minAltitude: 5, cloudCover: nil).level == .hard)
        #expect(ev(alt: 50, sep: 0.05, illum: 0.3, lit: false, dur: 1.0).rating(pixelArcsec: 2.43, minAltitude: 15, cloudCover: nil).level == .hard)
        #expect(ev(alt: 50, sep: 0.05, illum: 0.03, lit: true, dur: 1.0).rating(pixelArcsec: 2.43, minAltitude: 15, cloudCover: nil).level == .hard)
        #expect(ev(alt: 50, sep: 0.05, illum: 0.9, lit: true, dur: 0.2).rating(pixelArcsec: 2.43, minAltitude: 15, cloudCover: nil).level == .hard)
        let sun = ev(alt: 50, sep: 0.05, illum: nil, lit: nil, dur: 1.0, body: .sun).rating(pixelArcsec: 2.43, minAltitude: 15, cloudCover: nil)
        #expect(sun.level == .good)
        #expect(sun.factors.contains { $0.level == nil && $0.text == tr("Necesita el filtro solar del Seestar puesto.") })
    }

    @Test func testPreciseTimeShowsTenths() {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 10; c.hour = 16; c.minute = 21; c.second = 4
        let d = Calendar.current.date(from: c)!.addingTimeInterval(0.66)
        let s = TransitRow.preciseTime(d)
        #expect(s.hasPrefix("16:21:04"))
        #expect(s.hasSuffix("7"))
    }
}
