import AppKit
import LanFiCore

/// Paints the signal and quality bars beside their numbers.
///
/// Only those two columns may use it; see the product rule on
/// `TableMicroVisual`. Drawing is a single `NSBezierPath` fill per cell, so
/// scrolling stays cheap.
final class TableMicroVisualView: NSView {
    private var shape: TableMicroVisual.Shape = .bar(fraction: 0)
    private var tint: MicroVisualTint = .warning

    override var isFlipped: Bool { true }

    func configure(visual: TableMicroVisual?) {
        guard let visual else {
            isHidden = true
            return
        }
        isHidden = false
        shape = visual.shape
        tint = visual.tint
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let color = Self.color(for: tint) else { return }
        switch shape {
        case .bar(let fraction):
            let trackRect = bounds
            guard trackRect.height > 1, trackRect.width > 1 else { return }
            NSBezierPath(
                roundedRect: trackRect, xRadius: trackRect.height / 2, yRadius: trackRect.height / 2
            ).applyFill(color.withAlphaComponent(0.16))

            let width = max(0, min(1, fraction)) * trackRect.width
            guard width > 1.5 else { return }
            let fillRect = NSRect(
                x: trackRect.minX, y: trackRect.minY, width: width, height: trackRect.height)
            NSBezierPath(
                roundedRect: fillRect, xRadius: trackRect.height / 2, yRadius: trackRect.height / 2
            ).applyFill(color.withAlphaComponent(0.7))
        }
    }

    static func color(for tint: MicroVisualTint) -> NSColor? {
        switch tint {
        case .ok: return NSColor(AppPalette.ok)
        case .warning: return NSColor(AppPalette.warning)
        case .danger: return NSColor(AppPalette.danger)
        }
    }
}

extension NSBezierPath {
    fileprivate func applyFill(_ color: NSColor) {
        color.setFill()
        fill()
    }
}

enum TableCellStyle {
    case standard
    case secondary
}

final class WiFiTableCellView: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("WiFiTextCell")

    private var edgeConstraint: NSLayoutConstraint?
    private var iconConstraint: NSLayoutConstraint?

    private let vendorIcon: NSImageView = {
        let view = NSImageView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.imageScaling = .scaleProportionallyDown
        view.isHidden = true
        return view
    }()

    private let textFieldLabel: NSTextField = {
        let tf = NSTextField()
        tf.isEditable = false
        tf.isSelectable = true
        tf.isBordered = false
        tf.drawsBackground = false
        tf.lineBreakMode = .byTruncatingTail
        tf.translatesAutoresizingMaskIntoConstraints = false
        return tf
    }()

    private let microVisualView: TableMicroVisualView = {
        let view = TableMicroVisualView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isHidden = true
        return view
    }()

    /// Bar sits in its own gutter to the left of the number, never under it.
    private var barConstraints: [NSLayoutConstraint] = []
    private var barWidthConstraint: NSLayoutConstraint?
    private var textAfterBarConstraint: NSLayoutConstraint?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    private func setupUI() {
        addSubview(vendorIcon)
        addSubview(microVisualView)
        addSubview(textFieldLabel)
        textField = textFieldLabel

        edgeConstraint = textFieldLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6)
        iconConstraint = textFieldLabel.leadingAnchor.constraint(equalTo: vendorIcon.trailingAnchor, constant: 5)
        textAfterBarConstraint = textFieldLabel.leadingAnchor.constraint(
            equalTo: microVisualView.trailingAnchor, constant: 6)
        let barWidth = microVisualView.widthAnchor.constraint(equalToConstant: 34)
        barWidthConstraint = barWidth
        barConstraints = [
            microVisualView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            barWidth,
            microVisualView.heightAnchor.constraint(equalToConstant: 6),
            microVisualView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ]
        // The bar keeps its own gutter at all times; only its leading text rule
        // is toggled. Leaving it unconstrained while hidden would make the cell
        // layout ambiguous.
        NSLayoutConstraint.activate(barConstraints)
        NSLayoutConstraint.activate([
            vendorIcon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            vendorIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
            vendorIcon.widthAnchor.constraint(equalToConstant: 15),
            vendorIcon.heightAnchor.constraint(equalToConstant: 15),
            textFieldLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            edgeConstraint!,
            textFieldLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
        ])
    }

    func configure(
        text: String,
        isConnected: Bool,
        alignment: NSTextAlignment,
        highlightConnected: Bool,
        style: TableCellStyle = .standard,
        vendor: String? = nil,
        visual: TableMicroVisual? = nil,
        columnWidth: CGFloat? = nil,
        fontSize: CGFloat = NSFont.systemFontSize
    ) {
        if visual == nil, let symbol = VendorIconProvider.symbol(for: vendor) {
            vendorIcon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: vendor)
            vendorIcon.contentTintColor = .secondaryLabelColor
            vendorIcon.isHidden = false
        } else {
            vendorIcon.isHidden = true
        }
        textFieldLabel.stringValue = text
        textFieldLabel.toolTip = text
        textFieldLabel.setAccessibilityLabel(text)
        // A right-aligned number would drift away from its bar in a wide
        // column, leaving a visual gap. Bar cells keep the number directly
        // after the bar and leave the slack on the right.
        textFieldLabel.alignment = visual == nil ? alignment : .left

        let baseFont = NSFont.systemFont(ofSize: fontSize)
        let baseColor = (style == .secondary) ? NSColor.secondaryLabelColor : NSColor.labelColor
        textFieldLabel.font = baseFont
        textFieldLabel.textColor = baseColor

        if highlightConnected && isConnected {
            textFieldLabel.font = NSFont.boldSystemFont(ofSize: fontSize)
            textFieldLabel.textColor = NSColor(AppPalette.info)
        }

        if let columnWidth {
            // Measure the drawn text, not `intrinsicContentSize`: that property
            // returns -1 or the untruncated width for a constrained label, which
            // collapsed the bar or let it run under the number.
            let measured = Self.textWidth(of: textFieldLabel.stringValue, font: textFieldLabel.font)
            let width = SignalBarMetrics.barWidth(
                columnWidth: Double(columnWidth), textWidth: Double(measured))
            barWidthConstraint?.constant = CGFloat(width)
        }

        apply(visual: visual)
    }

    /// Width of the string as AppKit will draw it, rounded up to whole points.
    private static func textWidth(of string: String, font: NSFont?) -> CGFloat {
        guard !string.isEmpty, let font else { return 0 }
        let width = (string as NSString).size(withAttributes: [.font: font]).width
        return width.isFinite ? ceil(width) : 0
    }

    /// Exactly one leading rule is active at a time so a reused cell never
    /// accumulates conflicting constraints.
    private func apply(visual: TableMicroVisual?) {
        microVisualView.configure(visual: visual)
        guard visual != nil else {
            textAfterBarConstraint?.isActive = false
            if vendorIcon.isHidden {
                iconConstraint?.isActive = false
                edgeConstraint?.isActive = true
            } else {
                edgeConstraint?.isActive = false
                iconConstraint?.isActive = true
            }
            return
        }
        edgeConstraint?.isActive = false
        iconConstraint?.isActive = false
        textAfterBarConstraint?.isActive = true
    }
}

final class DisclosureTableCellView: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("DisclosureCell")

    /// A plain image, not a button: the row itself toggles the element, so the
    /// chevron only has to show state. As a button it consumed the click and
    /// made a 14 pt triangle the only usable target.
    private let disclosureImage: NSImageView = {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyDown
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let textFieldLabel: NSTextField = {
        let tf = NSTextField()
        tf.isEditable = false
        tf.isBordered = false
        tf.drawsBackground = false
        tf.lineBreakMode = .byTruncatingTail
        tf.translatesAutoresizingMaskIntoConstraints = false
        return tf
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    private func setupUI() {
        addSubview(disclosureImage)
        addSubview(textFieldLabel)
        textField = textFieldLabel

        NSLayoutConstraint.activate([
            disclosureImage.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            disclosureImage.centerYAnchor.constraint(equalTo: centerYAnchor),
            disclosureImage.widthAnchor.constraint(equalToConstant: 12),
            disclosureImage.heightAnchor.constraint(equalToConstant: 12),
            textFieldLabel.leadingAnchor.constraint(equalTo: disclosureImage.trailingAnchor, constant: 6),
            textFieldLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            textFieldLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
        ])
    }

    func configure(title: String, isExpanded: Bool) {
        textFieldLabel.stringValue = title
        textFieldLabel.toolTip = title
        disclosureImage.image = NSImage(
            systemSymbolName: isExpanded ? "chevron.down" : "chevron.right",
            accessibilityDescription: nil)
        disclosureImage.contentTintColor = .secondaryLabelColor
    }
}

final class PaddedHeaderCell: NSTableHeaderCell {
    private let horizontalPadding: CGFloat = 10

    override func cellSize(forBounds rect: NSRect) -> NSSize {
        var size = super.cellSize(forBounds: rect)
        size.width += horizontalPadding * 2
        return size
    }

    override func titleRect(forBounds rect: NSRect) -> NSRect {
        let base = super.titleRect(forBounds: rect)
        return base.insetBy(dx: horizontalPadding, dy: 0)
    }

    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
        super.drawInterior(withFrame: titleRect(forBounds: cellFrame), in: controlView)
    }
}

final class GroupTableCellView: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("GroupCell")

    private let titleLabel: NSTextField = {
        let label = NSTextField()
        label.isEditable = false
        label.isBordered = false
        label.drawsBackground = false
        label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        label.textColor = NSColor.secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private let countLabel: NSTextField = {
        let label = NSTextField()
        label.isEditable = false
        label.isBordered = false
        label.drawsBackground = false
        label.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        label.textColor = NSColor.tertiaryLabelColor
        label.alignment = .right
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        addSubview(titleLabel)
        addSubview(countLabel)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    func configure(group: NetworkGroup) {
        titleLabel.stringValue = "\(group.title.uppercased())   \(group.subtitle)"
        countLabel.stringValue = "\(group.networkCount)"
        toolTip = "\(group.title) — \(group.subtitle)"
    }
}

final class TintedRowView: NSTableRowView {
    var tint: NSColor?

    override func drawBackground(in dirtyRect: NSRect) {
        if let tint {
            let alpha: CGFloat =
                NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.26 : 0.20
            tint.withAlphaComponent(alpha).setFill()
            dirtyRect.fill()
        }
        super.drawBackground(in: dirtyRect)
    }
}
