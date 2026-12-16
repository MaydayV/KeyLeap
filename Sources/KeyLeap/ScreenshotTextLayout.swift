import AppKit
import KeyLeapCore

/// 文字输入、命中和导出共用的换行与边界布局。
enum ScreenshotTextLayout {
    static let horizontalPadding: CGFloat = 8
    static let verticalPadding: CGFloat = 5
    static let drawingOptions: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]

    static func font(
        size: CGFloat,
        family: ScreenshotTextFontFamily = .sans,
        isBold: Bool = true
    ) -> NSFont {
        let weight: NSFont.Weight = isBold ? .semibold : .regular
        switch family {
        case .sans:
            return NSFont.systemFont(ofSize: size, weight: weight)
        case .mono:
            return NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .serif:
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            if let descriptor = base.fontDescriptor.withDesign(.serif),
               let serif = NSFont(descriptor: descriptor, size: size) {
                return serif
            }
            return NSFont(name: isBold ? "Times New Roman Bold" : "Times New Roman", size: size) ?? base
        }
    }

    /// 编号占据首列，后续行与正文左侧对齐。
    static func attributedText(
        _ text: String,
        sequenceNumber: Int?,
        fontSize: CGFloat,
        fontFamily: ScreenshotTextFontFamily = .sans,
        isBold: Bool = true,
        color: NSColor = .textColor
    ) -> NSAttributedString {
        let font = Self.font(size: fontSize, family: fontFamily, isBold: isBold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        if let sequenceNumber {
            let prefix = ScreenshotAnnotation.sequenceLabel(for: sequenceNumber) + " "
            paragraph.headIndent = (prefix as NSString).size(withAttributes: [.font: font]).width
        }
        return NSAttributedString(
            string: ScreenshotAnnotation.displayText(text: text, sequenceNumber: sequenceNumber),
            attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        )
    }

    /// 靠近右边时预留输入空间，文字增高时向上避让截图边界。
    static func frame(
        text: String,
        sequenceNumber: Int?,
        fontSize: CGFloat,
        fontFamily: ScreenshotTextFontFamily = .sans,
        isBold: Bool = true,
        anchor: CGPoint,
        selectionSize: CGSize,
        isEditing: Bool = false
    ) -> CGRect {
        let maximumWidth = max(1, selectionSize.width - horizontalPadding * 2)
        let prefixWidth = sequenceNumber.map {
            attributedText("", sequenceNumber: $0, fontSize: fontSize, fontFamily: fontFamily, isBold: isBold).size().width
        } ?? 0
        let minimumWidth = min(maximumWidth, max(120, ceil(prefixWidth + fontSize * 2)))
        let availableWidth = min(maximumWidth, max(minimumWidth, selectionSize.width - anchor.x - horizontalPadding))
        let attributed = attributedText(
            text.isEmpty ? L("说明", "Note") : text,
            sequenceNumber: sequenceNumber,
            fontSize: fontSize,
            fontFamily: fontFamily,
            isBold: isBold
        )
        let contentWidth = ceil(attributed.size().width) + (isEditing ? fontSize : 1)
        let width = min(availableWidth, max(isEditing ? minimumWidth : 28, contentWidth))
        let measured = attributed.boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: drawingOptions
        )
        let height = ceil(measured.height)
        return CGRect(
            x: max(horizontalPadding, min(anchor.x, selectionSize.width - horizontalPadding - max(minimumWidth, width))),
            y: max(verticalPadding, min(anchor.y, selectionSize.height - verticalPadding - height)),
            width: width,
            height: height
        )
    }
}
