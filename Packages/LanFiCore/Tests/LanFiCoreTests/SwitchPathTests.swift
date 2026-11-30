import XCTest

@testable import LanFiCore

/// G15 follow-up: a MAC learned on an uplink port is behind another switch, so
/// the path has to follow the LLDP neighbour and stop at the edge port — or say
/// plainly that it stopped.
final class SwitchPathTests: XCTestCase {
    private func bind(_ oid: String, _ value: SNMPRawValue) -> SNMPVarBind {
        SNMPVarBind(oid: oid, value: value)
    }

    /// AA:22:56:78:90:01 is learned on Gi1/0/24 (bridge port 24, ifIndex 124) in
    /// VLAN 20, and LLDP names access-sw-1 on that port, reachable at 10.0.0.12.
    private func upstreamRows() -> [SNMPVarBind] {
        [
            bind("1.3.6.1.2.1.17.1.4.1.2.24", .integer(124)),
            bind("1.3.6.1.2.1.31.1.1.1.1.124", .text("Gi1/0/24")),
            bind("1.3.6.1.2.1.17.7.1.2.2.1.2.20.170.34.86.120.144.1", .integer(24)),
            bind("1.3.6.1.2.1.17.7.1.4.2.1.10.20", .integer(20)),
            bind("1.3.6.1.2.1.17.7.1.4.2.1.3.20", .text("office")),
            bind("1.0.8802.1.1.2.1.4.1.1.9.131.124.1", .text("access-sw-1")),
            bind("1.0.8802.1.1.2.1.4.1.1.7.131.124.1", .text("Gi0/49")),
            bind("1.0.8802.1.1.2.1.4.1.1.5.131.124.1", .text("00:11:22:33:44:55")),
            // LldpManAddress: family 1 (IPv4) followed by 10.0.0.12.
            bind("1.0.8802.1.1.2.1.4.2.1.2.131.124.1.1.10.0.0.12", .octets([1, 10, 0, 0, 12])),
        ]
    }

    /// The same MAC on the far side: learned on Gi0/7, nothing behind it.
    private func downstreamRows() -> [SNMPVarBind] {
        [
            bind("1.3.6.1.2.1.17.1.4.1.2.7", .integer(107)),
            bind("1.3.6.1.2.1.31.1.1.1.1.107", .text("Gi0/7")),
            bind("1.3.6.1.2.1.17.4.3.1.2.170.34.86.120.144.1", .integer(7)),
        ]
    }

    private func upstream() -> SwitchInventory {
        let rows = upstreamRows()
        return SwitchInventory(bridge: BridgeMIB.decode(rows), neighbours: LLDP.decode(rows))
    }

    func testManagementAddressIsDecodedFromLLDP() throws {
        let neighbour = try XCTUnwrap(
            LLDP.decode(upstreamRows()).first { $0.localPort == 124 })
        XCTAssertEqual(neighbour.systemName, "access-sw-1")
        XCTAssertEqual(neighbour.portID, "Gi0/49")
        XCTAssertEqual(neighbour.managementAddress, "10.0.0.12")
    }

    func testUnknownAddressFamilyIsNotGuessed() {
        let rows = [
            // Family 6 would be IPv6, which the resolver does not offer as a host
            // to type in, so it must stay nil.
            bind(
                "1.0.8802.1.1.2.1.4.2.1.2.131.124.1.6.254.128.0.0.0.0.0.0.1",
                .octets([6, 254, 128]))
        ]
        XCTAssertNil(LLDP.decode(rows).first?.managementAddress)
    }

    func testUplinkPortLeadsToTheNextSwitch() throws {
        let step = try XCTUnwrap(
            SwitchPathResolver.step(mac: "aa:22:56:78:90:01", in: upstream(), host: "10.0.0.2"))

        XCTAssertEqual(step.portLabel, "Gi1/0/24")
        XCTAssertEqual(step.vlan, 20)
        XCTAssertEqual(step.vlanName, "office")
        XCTAssertEqual(step.vlanLabel, "VLAN 20 · office")
        XCTAssertTrue(step.leadsOnward)
        XCTAssertEqual(step.nextHop?.systemName, "access-sw-1")
        XCTAssertEqual(SwitchPathResolver.nextHost(for: step), "10.0.0.12")
    }

    func testEdgePortResolvesOnTheFirstSwitch() throws {
        // A different MAC learned on a port without a neighbour is the edge.
        let rows =
            upstreamRows()
            + [bind("1.3.6.1.2.1.17.4.3.1.2.170.34.86.120.144.9", .integer(9))]
        let inventory = SwitchInventory(
            bridge: BridgeMIB.decode(rows), neighbours: LLDP.decode(rows))
        let step = try XCTUnwrap(
            SwitchPathResolver.step(mac: "AA:22:56:78:90:09", in: inventory, host: "10.0.0.2"))

        XCTAssertFalse(step.leadsOnward)
        XCTAssertNil(SwitchPathResolver.nextHost(for: step))
        let path = SwitchPath(mac: "AA:22:56:78:90:09").appending(step)
        XCTAssertTrue(path.isResolved)
    }

    func testTwoSwitchAnswersChainIntoOnePath() throws {
        let mac = "AA:22:56:78:90:01"

        let first = try XCTUnwrap(
            SwitchPathResolver.step(mac: mac, in: upstream(), host: "10.0.0.2"))
        var path = SwitchPath(mac: mac).appending(first)
        XCTAssertFalse(path.isResolved)
        XCTAssertEqual(path.pendingHop?.managementAddress, "10.0.0.12")

        let downstream = SwitchInventory(bridge: BridgeMIB.decode(downstreamRows()))
        let second = try XCTUnwrap(
            SwitchPathResolver.step(mac: mac, in: downstream, host: "10.0.0.12"))
        path = path.appending(second)

        XCTAssertTrue(path.isResolved)
        XCTAssertEqual(path.text, "access-sw-1 · Gi1/0/24 · VLAN 20 · office → 10.0.0.12 · Gi0/7")
    }

    func testUnknownMACLeavesThePathUnresolved() throws {
        let mac = "AA:22:56:78:90:01"
        let first = try XCTUnwrap(
            SwitchPathResolver.step(mac: mac, in: upstream(), host: "10.0.0.2"))
        let path = SwitchPath(mac: mac).appending(first)

        // The next switch answered, but never learned this address.
        let downstream = SwitchInventory(bridge: BridgeMIB.decode(downstreamRows()))
        XCTAssertNil(SwitchPathResolver.step(mac: "AA:22:56:78:90:77", in: downstream, host: "x"))
        XCTAssertFalse(path.isResolved)
        XCTAssertEqual(path.pendingHop?.managementAddress, "10.0.0.12")
    }

    func testUnknownMACIsNotPlacedOnAPort() {
        XCTAssertNil(SwitchPathResolver.step(mac: "AA:22:56:78:90:FF", in: upstream(), host: nil))
    }
}
