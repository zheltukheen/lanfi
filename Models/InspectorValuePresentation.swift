import Foundation

/// Inspector values distinguish a missing field from a measured negative
/// value. A `nil` capability is "Unknown", never "No" or a dash that reads like
/// a measurement.
enum InspectorValuePresentation {
    static var unknown: String { String(localized: "Unknown") }

    static func channel(_ network: NetworkModel) -> String {
        network.channel > 0 ? "\(network.channel)" : unknown
    }

    static func channelWidth(_ network: NetworkModel) -> String {
        network.channelWidthMHz > 0 ? "\(network.channelWidthMHz) MHz" : unknown
    }

    static func generation(_ network: NetworkModel) -> String {
        network.generation == .unknown ? unknown : network.generationLabel
    }

    static func wps(_ network: NetworkModel) -> String {
        guard let wps = network.wps, !wps.isEmpty, wps != "N/A" else { return unknown }
        return wps
    }

    static func maxRate(_ network: NetworkModel) -> String {
        guard let rate = network.maxRate, rate > 0 else { return unknown }
        return "\(network.maxRateLabel) Mbit/s"
    }

    static func streams(_ network: NetworkModel) -> String {
        network.streams.map(String.init) ?? unknown
    }

    static func protectionMode(_ network: NetworkModel) -> String {
        guard let mode = network.protectionMode, !mode.isEmpty else { return unknown }
        return mode
    }

    static func fastTransition(_ value: Bool?) -> String {
        guard let value else { return unknown }
        return value ? String(localized: "Yes") : String(localized: "No")
    }

    static func country(_ code: String?) -> String {
        guard let code = code?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty
        else { return unknown }
        return code
    }
}
