import Foundation

public struct GeoIPReport: Equatable, Sendable {
    public let query: String
    public let ip: String
    public let type: String
    public let continent: String
    public let country: String
    public let countryCode: String
    public let flag: String
    public let region: String
    public let city: String
    public let latitude: Double
    public let longitude: Double
    public let asn: Int?
    public let organization: String
    public let isp: String
    public let timezone: String
    public let utcOffset: String

    public init(
        query: String, ip: String, type: String, continent: String, country: String,
        countryCode: String, flag: String, region: String, city: String, latitude: Double,
        longitude: Double, asn: Int?, organization: String, isp: String, timezone: String,
        utcOffset: String
    ) {
        self.query = query
        self.ip = ip
        self.type = type
        self.continent = continent
        self.country = country
        self.countryCode = countryCode
        self.flag = flag
        self.region = region
        self.city = city
        self.latitude = latitude
        self.longitude = longitude
        self.asn = asn
        self.organization = organization
        self.isp = isp
        self.timezone = timezone
        self.utcOffset = utcOffset
    }

    public var locationLine: String {
        [city, region, country].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    public var coordinateText: String {
        String(format: "%.4f, %.4f", latitude, longitude)
    }

    public var flagEmoji: String {
        let code = countryCode.uppercased()
        guard code.count == 2 else { return flag.isEmpty ? "🌐" : flag }
        let scalars = code.unicodeScalars.compactMap {
            UnicodeScalar(127397 + $0.value)
        }
        return scalars.isEmpty ? "🌐" : String(String.UnicodeScalarView(scalars))
    }
}

public enum GeoIPError: Error, Equatable, LocalizedError {
    case invalidTarget
    case httpStatus(Int)
    case invalidResponse
    case lookupFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidTarget:
            return "Enter an IP address or hostname."
        case .httpStatus(let status):
            return "GeoIP returned HTTP \(status)."
        case .invalidResponse:
            return "GeoIP returned an unexpected response."
        case .lookupFailed(let message):
            return message
        }
    }
}
