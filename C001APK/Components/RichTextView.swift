import SwiftUI
import UIKit

public struct ZoomableRichTextView: View {
    public let html: String
    public var fontSize: CGFloat = 16
    public var textColor: UIColor = .label
    public var maxLines: Int = 0
    public var showEmoji: Bool = true
    public var isSelectableText: Bool = true
    public var onLinkTap: (String, String?) -> Void
    public var onCopyLink: ((String) -> Void)?
    public var onCardTap: (() -> Void)?

    @Environment(\.zoomNamespace) private var zoomNamespace
    @State private var transitionSeed = UUID().uuidString
    @State private var activeLinkRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)

    public init(
        html: String,
        fontSize: CGFloat = 16,
        textColor: UIColor = .label,
        maxLines: Int = 0,
        showEmoji: Bool = true,
        isSelectableText: Bool = true,
        onLinkTap: @escaping (String, String?) -> Void,
        onCopyLink: ((String) -> Void)? = nil,
        onCardTap: (() -> Void)? = nil
    ) {
        self.html = html
        self.fontSize = fontSize
        self.textColor = textColor
        self.maxLines = maxLines
        self.showEmoji = showEmoji
        self.isSelectableText = isSelectableText
        self.onLinkTap = onLinkTap
        self.onCopyLink = onCopyLink
        self.onCardTap = onCardTap
    }

    public var body: some View {
        let linkSourceID = "rtlink-\(transitionSeed)"
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: max(1, activeLinkRect.width), height: max(1, activeLinkRect.height))
                .offset(x: activeLinkRect.minX, y: activeLinkRect.minY)
                .allowsHitTesting(false)
                .applyZoomSource(id: linkSourceID, in: zoomNamespace, cornerRadius: 6)

            RichTextView(
                html: html,
                fontSize: fontSize,
                textColor: textColor,
                maxLines: maxLines,
                showEmoji: showEmoji,
                isSelectableText: isSelectableText,
                onLinkTapWithRect: { link, rect in
                    activeLinkRect = rect
                    DispatchQueue.main.async {
                        onLinkTap(link, linkSourceID)
                    }
                },
                onCopyLink: onCopyLink,
                onCardTap: onCardTap
            )
        }
    }
}

public struct RichTextView: UIViewRepresentable {
    public let html: String
    public var fontSize: CGFloat = 16
    public var textColor: UIColor = .label
    public var maxLines: Int = 0
    public var showEmoji: Bool = true
    public var isSelectableText: Bool = true
    public var onLinkTap: ((String) -> Void)?
    public var onLinkTapWithRect: ((String, CGRect) -> Void)?
    public var onCopyLink: ((String) -> Void)?
    public var onCardTap: (() -> Void)?

    public init(
        html: String,
        fontSize: CGFloat = 16,
        textColor: UIColor = .label,
        maxLines: Int = 0,
        showEmoji: Bool = true,
        isSelectableText: Bool = true,
        onLinkTap: ((String) -> Void)? = nil,
        onLinkTapWithRect: ((String, CGRect) -> Void)? = nil,
        onCopyLink: ((String) -> Void)? = nil,
        onCardTap: (() -> Void)? = nil
    ) {
        self.html = html
        self.fontSize = fontSize
        self.textColor = textColor
        self.maxLines = maxLines
        self.showEmoji = showEmoji
        self.isSelectableText = isSelectableText
        self.onLinkTap = onLinkTap
        self.onLinkTapWithRect = onLinkTapWithRect
        self.onCopyLink = onCopyLink
        self.onCardTap = onCardTap
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(
            onLinkTap: onLinkTap,
            onLinkTapWithRect: onLinkTapWithRect,
            onCopyLink: onCopyLink,
            onCardTap: onCardTap
        )
    }

    public func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = isSelectableText
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.textContainer.lineBreakMode = .byTruncatingTail
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.delegate = context.coordinator
        if !isSelectableText {
            let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
            view.addGestureRecognizer(tap)
            context.coordinator.tapRecognizer = tap

            let contextMenu = UIContextMenuInteraction(delegate: context.coordinator)
            view.addInteraction(contextMenu)
            context.coordinator.contextMenuInteraction = contextMenu
        }
        return view
    }

    public func updateUIView(_ uiView: UITextView, context: Context) {
        uiView.isSelectable = isSelectableText
        context.coordinator.onLinkTap = onLinkTap
        context.coordinator.onLinkTapWithRect = onLinkTapWithRect
        context.coordinator.onCopyLink = onCopyLink
        context.coordinator.onCardTap = onCardTap
        let coord = context.coordinator
        let needsTextUpdate = coord.lastHTML != html
            || abs(coord.lastFontSize - fontSize) > 0.01
            || coord.lastShowEmoji != showEmoji
            || coord.lastMaxLines != maxLines
            || coord.lastTextColor != textColor
        if needsTextUpdate {
            coord.lastHTML = html
            coord.lastFontSize = fontSize
            coord.lastShowEmoji = showEmoji
            coord.lastMaxLines = maxLines
            coord.lastTextColor = textColor
            coord.cachedSizeWidth = 0
            coord.cachedSize = nil
            uiView.textContainer.maximumNumberOfLines = maxLines
            uiView.attributedText = RichTextRenderer.attributedString(
                html: html,
                fontSize: fontSize,
                textColor: textColor,
                showEmoji: showEmoji
            )
        }
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 340
        guard width > 0 else { return nil }
        let coord = context.coordinator
        if let cached = coord.cachedSize, abs(coord.cachedSizeWidth - width) < 0.5 {
            return cached
        }
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let result = CGSize(width: width, height: ceil(fitted.height))
        coord.cachedSizeWidth = width
        coord.cachedSize = result
        return result
    }

    public static func dismantleUIView(_ uiView: UITextView, coordinator: Coordinator) {
        uiView.delegate = nil
        uiView.attributedText = nil
        if let interaction = coordinator.contextMenuInteraction {
            uiView.removeInteraction(interaction)
        }
        coordinator.contextMenuInteraction = nil
        coordinator.onLinkTap = nil
        coordinator.onLinkTapWithRect = nil
        coordinator.onCopyLink = nil
        coordinator.onCardTap = nil
    }

    @MainActor
    public final class Coordinator: NSObject, UITextViewDelegate, UIContextMenuInteractionDelegate {
        var onLinkTap: ((String) -> Void)?
        var onLinkTapWithRect: ((String, CGRect) -> Void)?
        var onCopyLink: ((String) -> Void)?
        var onCardTap: (() -> Void)?
        weak var tapRecognizer: UITapGestureRecognizer?
        weak var contextMenuInteraction: UIContextMenuInteraction?
        weak var highlightedTextView: UITextView?
        var highlightedLinkRect: CGRect?
        var lastHTML: String = ""
        var lastFontSize: CGFloat = 0
        var lastShowEmoji: Bool = true
        var lastMaxLines: Int = -1
        var lastTextColor: UIColor?
        var cachedSizeWidth: CGFloat = 0
        var cachedSize: CGSize?

        init(
            onLinkTap: ((String) -> Void)?,
            onLinkTapWithRect: ((String, CGRect) -> Void)?,
            onCopyLink: ((String) -> Void)?,
            onCardTap: (() -> Void)?
        ) {
            self.onLinkTap = onLinkTap
            self.onLinkTapWithRect = onLinkTapWithRect
            self.onCopyLink = onCopyLink
            self.onCardTap = onCardTap
        }

        private func triggerLinkTap(_ raw: String, rect: CGRect) {
            if let onLinkTapWithRect {
                onLinkTapWithRect(raw, rect)
            } else {
                onLinkTap?(raw)
            }
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else {
                onCardTap?()
                return
            }
            let location = gesture.location(in: textView)
            if let (url, rect) = linkAndRectAt(point: location, in: textView) {
                triggerLinkTap(url.absoluteString, rect: rect)
            } else {
                onCardTap?()
            }
        }

        private func rectForRange(_ range: NSRange, in textView: UITextView) -> CGRect {
            guard range.location != NSNotFound,
                  let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                  let end = textView.position(from: start, offset: range.length),
                  let textRange = textView.textRange(from: start, to: end) else {
                return CGRect(x: textView.bounds.midX - 20, y: textView.bounds.midY - 10, width: 40, height: 20)
            }
            let rects = textView.selectionRects(for: textRange).map(\.rect).filter { !$0.isEmpty }
            if let first = rects.first {
                return rects.dropFirst().reduce(first) { $0.union($1) }
            }
            return CGRect(x: textView.bounds.midX - 20, y: textView.bounds.midY - 10, width: 40, height: 20)
        }

        private func linkAndRectAt(point: CGPoint, in textView: UITextView) -> (URL, CGRect)? {
            guard textView.attributedText.length > 0 else { return nil }
            let adjusted = CGPoint(
                x: point.x - textView.textContainerInset.left,
                y: point.y - textView.textContainerInset.top
            )
            if let position = textView.closestPosition(to: adjusted) {
                let offset = textView.offset(from: textView.beginningOfDocument, to: position)
                let candidates = [offset, max(0, offset - 1)]
                for idx in candidates where idx >= 0 && idx < textView.attributedText.length {
                    var effectiveRange = NSRange(location: 0, length: 0)
                    if let link = textView.attributedText.attribute(.link, at: idx, effectiveRange: &effectiveRange) {
                        let resolvedURL: URL?
                        if let url = link as? URL {
                            resolvedURL = url
                        } else if let str = link as? String {
                            resolvedURL = URL(string: str)
                        } else {
                            resolvedURL = nil
                        }
                        if let resolvedURL {
                            let rect = rectForRange(effectiveRange, in: textView)
                            return (resolvedURL, rect)
                        }
                    }
                }
            }
            return nil
        }

        private func makeLinkMenu(for url: URL, rect: CGRect) -> UIMenu {
            let raw = url.absoluteString
            var actions: [UIAction] = [
                UIAction(
                    title: "打开",
                    image: UIImage(systemName: "arrow.up.right.square")
                ) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.triggerLinkTap(raw, rect: rect)
                    }
                },
                UIAction(
                    title: "复制链接",
                    image: UIImage(systemName: "doc.on.doc")
                ) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        if let onCopyLink = self?.onCopyLink {
                            onCopyLink(raw)
                        } else {
                            UIPasteboard.general.string = raw
                        }
                    }
                }
            ]
            if url.scheme?.lowercased().hasPrefix("http") == true {
                actions.append(
                    UIAction(
                        title: "在系统浏览器中打开",
                        image: UIImage(systemName: "safari")
                    ) { _ in
                        UIApplication.shared.open(url)
                    }
                )
            }
            return UIMenu(title: "", children: actions)
        }

        // MARK: - UITextViewDelegate (Detail View selectable text)

        public func textView(
            _ textView: UITextView,
            primaryActionFor textItem: UITextItem,
            defaultAction: UIAction
        ) -> UIAction? {
            if case let .link(url) = textItem.content {
                let rect = rectForRange(textItem.range, in: textView)
                return UIAction { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.triggerLinkTap(url.absoluteString, rect: rect)
                    }
                }
            }
            return defaultAction
        }

        public func textView(
            _ textView: UITextView,
            menuConfigurationFor textItem: UITextItem,
            defaultMenu: UIMenu
        ) -> UITextView.MenuConfiguration? {
            if case let .link(url) = textItem.content {
                let rect = rectForRange(textItem.range, in: textView)
                return UITextView.MenuConfiguration(preview: .default) { [weak self] _ in
                    self?.makeLinkMenu(for: url, rect: rect) ?? defaultMenu
                }
            }
            return nil
        }

        // MARK: - UIContextMenuInteractionDelegate (Feed Card non-selectable text)

        public func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            configurationForMenuAtLocation location: CGPoint
        ) -> UIContextMenuConfiguration? {
            guard let textView = interaction.view as? UITextView,
                  let (url, rect) = linkAndRectAt(point: location, in: textView) else {
                return nil
            }
            highlightedTextView = textView
            highlightedLinkRect = rect
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                self?.makeLinkMenu(for: url, rect: rect)
            }
        }

        public func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration
        ) -> UITargetedPreview? {
            guard let textView = highlightedTextView, let rect = highlightedLinkRect else {
                return nil
            }
            let params = UIPreviewParameters()
            params.backgroundColor = .secondarySystemBackground
            params.visiblePath = UIBezierPath(roundedRect: rect.insetBy(dx: -4, dy: -2), cornerRadius: 6)
            return UITargetedPreview(view: textView, parameters: params)
        }

        public func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            willEndFor configuration: UIContextMenuConfiguration,
            animator: (any UIContextMenuInteractionAnimating)?
        ) {
            highlightedTextView = nil
            highlightedLinkRect = nil
        }
    }
}
