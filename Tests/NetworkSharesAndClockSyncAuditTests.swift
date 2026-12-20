import XCTest

final class NetworkSharesAndClockSyncAuditTests: XCTestCase {
    func testSMBSharesJSONParserReadsSigningEncryptionAndLegacyDialect() {
        let json = """
            [
              {"share_name":"smb_acl","SERVER_NAME":"truenas._smb._tcp.local","USER_ID":501,
               "SMB_VERSION":"SMB_3.1.1","SMB_CURR_ENCRYPT_ALGORITHM":null,
               "SMB_CURR_SIGN_ALGORITHM":"AES-128-GMAC","SIGNING_ON":true,"ENCRYPTION_REQUIRED":true},
              {"share_name":"old","SERVER_NAME":"fileserver.example.com","USER_ID":502,
               "SMB_VERSION":"SMB_1","SMB_CURR_ENCRYPT_ALGORITHM":"OFF","SIGNING_ON":false,
               "ENCRYPTION_REQUIRED":false}
            ]
            """
        let sessions = SMBSharesParser.parse(json: json)
        XCTAssertEqual(sessions?.count, 2)
        let first = sessions?[0]
        XCTAssertEqual(first?.version, "SMB_3.1.1")
        XCTAssertEqual(first?.signingActive, true)
        XCTAssertEqual(first?.encryptionActive, "OFF")
        XCTAssertEqual(first?.isLegacyDialect, false)
        let second = sessions?[1]
        XCTAssertEqual(second?.signingActive, false)
        XCTAssertEqual(second?.encryptionOff, true)
        XCTAssertEqual(second?.isLegacyDialect, true)
    }

    func testSMBSharesParserReturnsNilOnUnparseableOutputAndEmptyArrayIsZeroShares() {
        XCTAssertNil(SMBSharesParser.parse(json: "smbutil: Invalid parameter"))
        XCTAssertNil(SMBSharesParser.parse(json: "   "))
        XCTAssertEqual(SMBSharesParser.parse(json: "[]")?.count, 0)
        let report = NetworkSharesAnalyzer.report(
            mounts: [], smbSessions: [], nfsSessions: [])
        XCTAssertTrue(report.smbReadable)
        XCTAssertTrue(report.findings.contains { $0.kind == .noShares })
    }

    func testMountTableParserHandlesSpacesAndRightSideSplit() {
        let text = """
            /dev/disk3s1 on / (apfs, sealed, local, read-only, journaled)
            map -hosts on /net (autofs, nosuid, automounted, nobrowse)
            //GUEST:@meredith.local/music on /Volumes/music (smbfs, nodev, nosuid, mounted by werner)
            afp_4dskZR4jbiYw4tTvjg2EIbez-2.2d000004 on /Volumes/Work in Progress (afpfs, nodev, mounted by foto5)
            https://cloud.example.com/dav/ on /Volumes/cloud (webdav, nodev, mounted by alice)
            10.0.1.150:/mnt/pool/nfs on /Users/vic/nfs (nfs, nodev, mounted by vic)
            """
        let mounts = MountTableParser.parse(text)
        let network = mounts.filter(\.isNetwork)
        XCTAssertEqual(network.count, 4)
        XCTAssertTrue(network.contains { $0.mountPoint == "/Volumes/Work in Progress" })
        XCTAssertTrue(network.contains { $0.fsType == "webdav" && $0.mountedBy == "alice" })
        XCTAssertEqual(network.first { $0.mountPoint == "/Volumes/music" }?.mountedBy, "werner")
    }

    func testNFSStatParserUsesCurrentParametersOnly() {
        let text = """
            /Users/vic/nfs from 10.0.1.150:/mnt/pool/nfs
              -- Original mount options:
                 NFS parameters: vers=4,rsize=131072,wsize=131072
              -- Current mount parameters:
                 General mount flags: 0x4000000 multilabel
                 NFS parameters: vers=4.0,tcp,port=2049,hard,sec=sys
                 File system locations:
                   /mnt/pool/nfs @ 10.0.1.150 (10.0.1.150)
                 Status flags: 0x0
            """
        let mounts = NFSStatParser.parse(text)
        XCTAssertEqual(mounts.count, 1)
        XCTAssertEqual(mounts.first?.version, "4.0")
        XCTAssertEqual(mounts.first?.server, "10.0.1.150")
        XCTAssertEqual(mounts.first?.exportPath, "/mnt/pool/nfs")
        XCTAssertEqual(mounts.first?.security, "sys")
        XCTAssertEqual(mounts.first?.isHard, true)
        XCTAssertEqual(mounts.first?.usesSystemAuth, true)
    }

    func testNetworkSharesAnalyzerReportsLegacySigningUnknownAndNFS() {
        let smb = SMBSessionInfo(
            id: "share", share: "share", server: "nas.local", userID: 501, version: "SMB_3.0.2",
            signingActive: nil, encryptionActive: "AES-128-GCM", encryptionRequired: false)
        let nfs = NFSSessionInfo(
            id: "nfs", mountPoint: "/Volumes/nfs", server: "10.0.1.150", exportPath: "/export",
            version: "3", security: "sys", isHard: true)
        let report = NetworkSharesAnalyzer.report(
            mounts: [], smbSessions: [smb], nfsSessions: [nfs])
        XCTAssertTrue(report.findings.contains { $0.kind == .smbSigningNotDetermined })
        XCTAssertTrue(report.findings.contains { $0.kind == .nfsSystemAuth })
        XCTAssertTrue(report.findings.contains { $0.kind == .nfsLegacyVersion })
        XCTAssertFalse(report.findings.contains { $0.kind == .smbSigningOff })
        XCTAssertFalse(report.findings.contains { $0.kind == .smbEncryptionOff })
    }

    func testSNTPParserReadsCurrentAndLegacyLinesAndSkipsBanner() {
        let modern = """
            +0.236213 +/- 0.000137 time.apple.com 17.253.116.253
            -0.002000 +/- 0.010000 time.apple.com 17.253.116.254
            """
        let samples = SNTPParser.parse(modern)
        XCTAssertEqual(samples.count, 2)
        XCTAssertEqual(SNTPParser.best(in: modern)?.offsetSeconds ?? 0, -0.002, accuracy: 0.0001)

        let legacy = """
            sntp 4.2.8p10@1.3728-o Tue Mar 21 14:36:42 UTC 2017 (136.200.1~2533)
            2018-09-29 19:42:41.448103 (-0200) +1087.742403 +/- 725.183462 pool.ntp.org 188.68.36.203 s2 no-leap
            """
        let old = SNTPParser.parse(legacy)
        XCTAssertEqual(old.count, 1)
        XCTAssertEqual(old.first?.offsetSeconds ?? 0, 1087.742403, accuracy: 0.0001)
        XCTAssertEqual(old.first?.host, "pool.ntp.org")
        XCTAssertEqual(old.first?.address, "188.68.36.203")
    }

    func testClockSyncAnalyzerThresholdsAndFailureClassification() {
        let aligned = ClockSyncAnalyzer.report(
            output: "+0.001824 +/- 0.015243 time.apple.com 17.253.144.10\n")
        XCTAssertEqual(aligned.verdict, .aligned)
        XCTAssertEqual(aligned.offsetText, "+0.002 s")
        XCTAssertNotNil(aligned.errorText)

        let off = ClockSyncAnalyzer.report(
            output: "+12.000000 +/- 0.020000 time.apple.com 17.253.144.10\n")
        XCTAssertEqual(off.verdict, .off)

        let farOff = ClockSyncAnalyzer.report(
            output: "+1087.742403 +/- 725.183462 pool.ntp.org 188.68.36.203\n")
        XCTAssertEqual(farOff.verdict, .farOff)

        let failed = ClockSyncAnalyzer.report(output: "", stderr: "sntp: Exchange failed: Timeout\n")
        XCTAssertEqual(failed.verdict, .notMeasured)
        XCTAssertEqual(failed.failure, .timeout)
        XCTAssertNil(failed.offsetText)

        let dns = ClockSyncAnalyzer.report(output: "sntp: Exchange failed: DNS lookup failure\n")
        XCTAssertEqual(dns.failure, .dnsLookup)

        let kod = ClockSyncAnalyzer.report(output: "sntp: Exchange failed: Kiss of death\n")
        XCTAssertEqual(kod.failure, .kissOfDeath)
    }
}
