import Foundation

/// G13: the purchase list a design implies — one line per distinct AP
/// configuration, because quantity is what a quote asks for. There is no product
/// catalogue behind it (LanFi has no AP model field), so a line names the band,
/// channel, antenna pattern and transmit power of the boxes to buy.
struct BillOfMaterialsLine: Identifiable, Equatable {
    let band: String
    let channel: Int
    let pattern: SurveyAntennaPattern
    let txPowerDbm: Int
    let quantity: Int

    var id: String { "\(band)/\(channel)/\(pattern.rawValue)/\(txPowerDbm)" }

    var title: String {
        String(
            format: String(localized: "%@ ch %lld · %@ · %lld dBm"), band, channel,
            pattern.title, txPowerDbm)
    }
}

enum SurveyBillOfMaterials {
    /// Groups by band, channel, pattern and rounded transmit power; sorted by
    /// band, then channel, so the sheet reads like a channel plan.
    static func lines(for accessPoints: [SurveyAccessPoint]) -> [BillOfMaterialsLine] {
        struct Key: Hashable {
            let band: String
            let channel: Int
            let pattern: SurveyAntennaPattern
            let txPowerDbm: Int
        }

        var counts: [Key: Int] = [:]
        for accessPoint in accessPoints {
            let key = Key(
                band: accessPoint.band, channel: accessPoint.channel,
                pattern: accessPoint.antennaPattern,
                txPowerDbm: Int(accessPoint.txPowerDbm.rounded()))
            counts[key, default: 0] += 1
        }

        return counts.map { key, quantity in
            BillOfMaterialsLine(
                band: key.band, channel: key.channel, pattern: key.pattern,
                txPowerDbm: key.txPowerDbm, quantity: quantity)
        }
        .sorted { first, second in
            let firstBand = bandOrder(first.band)
            let secondBand = bandOrder(second.band)
            if firstBand != secondBand { return firstBand < secondBand }
            if first.channel != second.channel { return first.channel < second.channel }
            if first.pattern != second.pattern { return first.pattern.rawValue < second.pattern.rawValue }
            return first.txPowerDbm < second.txPowerDbm
        }
    }

    static func total(_ lines: [BillOfMaterialsLine]) -> Int {
        lines.reduce(0) { $0 + $1.quantity }
    }

    private static func bandOrder(_ band: String) -> Int {
        if band.contains("2.4") { return 0 }
        if band.contains("6") { return 2 }
        return 1
    }
}
