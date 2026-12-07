import Foundation

/// One third-party component or data file shipped inside the app bundle.
struct OpenSourceComponent: Identifiable, Equatable {
    let id: String
    let name: String
    let version: String
    /// The licence as the component states it, e.g. `MIT`, `ISC`.
    let licence: String
    let source: URL?
    /// What the component is and how it is used, in one sentence.
    let notice: String
    /// The full licence text where the component asks for one to be
    /// redistributed with it.
    let licenceText: String?
    /// Bundle resource names this entry accounts for (`oui`,
    /// `regulatory-db.txt`). Empty for linked frameworks.
    let bundledFiles: [String]
}

/// Everything redistributed in the shipped bundle, with its licence.
///
/// The list is the shipped set, not a wish list: the vendor database, the
/// regulatory table, Sparkle and LanFi itself. Apple frameworks and SF Symbols
/// come from macOS and are not redistributed, so they are listed separately as
/// provided-by-the-system rather than as bundled components.
enum OpenSourceLicenseCatalog {
    /// Data files copied into the bundle as resources. `OpenSourceLicenseTests`
    /// fails when a resource appears here without a component that names it.
    static let bundledDataFiles = ["oui", "regulatory-db.txt"]

    static let components: [OpenSourceComponent] = [
        OpenSourceComponent(
            id: "lanfi",
            name: "LanFi",
            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-",
            licence: "FSL-1.1-ALv2",
            source: URL(string: "https://github.com/zheltukheen/lanfi"),
            notice: "The application itself: Functional Source License 1.1 with an Apache 2.0 future licence.",
            licenceText: nil,
            bundledFiles: []
        ),
        OpenSourceComponent(
            id: "sparkle",
            name: "Sparkle",
            version: "2.10.1",
            licence: "MIT",
            source: URL(string: "https://github.com/sparkle-project/Sparkle"),
            notice: "The updater framework that checks the appcast and installs signed updates.",
            licenceText: """
                Copyright (c) 2006-2025 Andy Matuschak, Kornel Lesiński and Sparkle contributors

                Permission is hereby granted, free of charge, to any person obtaining a copy of this software and \
                associated documentation files (the "Software"), to deal in the Software without restriction, \
                including without limitation the rights to use, copy, modify, merge, publish, distribute, \
                sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is \
                furnished to do so, subject to the following conditions:

                The above copyright notice and this permission notice shall be included in all copies or \
                substantial portions of the Software.

                THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT \
                NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND \
                NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, \
                DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, \
                OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
                """,
            bundledFiles: []
        ),
        OpenSourceComponent(
            id: "wireless-regdb",
            name: "wireless-regdb",
            version: "bundled table",
            licence: "ISC",
            source: URL(string: "https://git.kernel.org/pub/scm/linux/kernel/git/wireless/wireless-regdb.git"),
            notice:
                "Country channel and DFS rules, shipped as Resources/regulatory-db.txt and used when the controller and the Country IE do not answer.",
            licenceText: """
                Copyright (c) 2008-2011 Luis R. Rodriguez and wireless-regdb contributors

                Permission to use, copy, modify, and/or distribute this software for any purpose with or without \
                fee is hereby granted, provided that the above copyright notice and this permission notice appear \
                in all copies.

                THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS \
                SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE \
                AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES \
                WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, \
                NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE \
                OF THIS SOFTWARE.
                """,
            bundledFiles: ["regulatory-db.txt"]
        ),
        OpenSourceComponent(
            id: "oui",
            name: "OUI vendor database",
            version: "generated",
            licence: "IEEE registry data; Wireshark manuf (GPL-2.0)",
            source: URL(string: "https://standards-oui.ieee.org/"),
            notice:
                "MAC prefix to vendor names, shipped as Resources/oui and generated from the IEEE MA-L/MA-M/MA-S registries plus the Wireshark manuf file.",
            licenceText: nil,
            bundledFiles: ["oui"]
        ),
    ]

    /// What ships with macOS rather than in the bundle.
    static let systemComponents: [OpenSourceComponent] = [
        OpenSourceComponent(
            id: "apple-frameworks",
            name: "Apple frameworks and SF Symbols",
            version: "macOS",
            licence: "Apple SDK terms",
            source: URL(string: "https://developer.apple.com/terms/"),
            notice:
                "CoreWLAN, Network, SwiftUI, AppKit and SF Symbols are provided by macOS and are not redistributed.",
            licenceText: nil,
            bundledFiles: []
        )
    ]
}
