//
//  RichText.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 12.11.2024.
//

import SwiftUI
import RichTextKit

public typealias URLTapHandler = (URL) -> Void
public typealias QuoteHandler = (String) -> Void

public struct RichText: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State public var text: NSAttributedString
    public let isSelectable: Bool
    public let font: Font?
    public let foregroundStyle: Color?
    public var onUrlTap: URLTapHandler?
    public var onQuote: QuoteHandler?
    public let configuration: (any RichTextViewComponent) -> Void
    @State private var delegate: TextViewDelegate
    @State private var refreshId = UUID()
    
    // TODO: Deprecated
    public init(
        text: NSAttributedString,
        isSelectable: Bool = true,
        font: Font? = nil,
        foregroundStyle: Color? = nil,
        captureUrlTaps: Bool = false,
        onUrlTap: URLTapHandler? = nil,
        onQuote: QuoteHandler? = nil,
        configuration: @escaping (any RichTextViewComponent) -> Void = { _ in }
    ) {
        self.text = text
        self.isSelectable = isSelectable
        self.font = font
        self.foregroundStyle = foregroundStyle
        self.onUrlTap = onUrlTap
        self.onQuote = onQuote
        self.configuration = configuration
        
        self.delegate = TextViewDelegate(onUrlTap: onUrlTap, onQuote: onQuote)
    }
    
    public init(
        text: AttributedString,
        isSelectable: Bool = true,
        font: Font? = nil,
        foregroundStyle: Color? = nil,
        captureUrlTaps: Bool = false,
        onUrlTap: URLTapHandler? = nil,
        onQuote: QuoteHandler? = nil,
        configuration: @escaping (any RichTextViewComponent) -> Void = { _ in }
    ) {
        self.text = NSAttributedString(text)
        self.isSelectable = isSelectable
        self.font = font
        self.foregroundStyle = foregroundStyle
        self.onUrlTap = onUrlTap
        self.onQuote = onQuote
        self.configuration = configuration
        
        self.delegate = TextViewDelegate(onUrlTap: onUrlTap, onQuote: onQuote)
        
        let attributedString = NSAttributedString(text)
        let range = NSRange(location: 0, length: attributedString.length)
        attributedString.enumerateAttribute(.attachment, in: range, options: []) { value, effectiveRange, _ in
            guard let foundAttachment = value as? AsyncTextAttachment else {
                return
            }
            foundAttachment.delegate = delegate
//            print("Found attachment: \(foundAttachment)")
        }
    }
    
    public var body: some View {
        Group {
            if #available(iOS 17, *) {
                editor
                    .modifier(SmilePlayback(play: playSmileys))
            } else {
                editor
                    .task(id: reduceMotion) {
                        if !reduceMotion { await playSmileys() }
                    }
            }
        }
        .id(refreshId)
    }

    private func playSmileys() async {
        guard let textView = delegate.textView else { return }
        await SmileAttachment.playAll(in: textView)
    }

    private var editor: some View {
        CopyableRichTextEditor(text: $text) { textView in
            textView.backgroundColor = .clear
            textView.isEditable = false
            textView.isSelectable = isSelectable
            textView.isScrollEnabled = false
            textView.textDragInteraction?.isEnabled = false
            textView.adjustsFontForContentSizeCategory = true
            
            if let font {
                textView.font = UIFont.preferredFont(from: font)
            }
            
            if let foregroundStyle {
                textView.textColor = UIColor(foregroundStyle)
            }
            
//            textView?.linkTextAttributes = [
//                .font: UIFont.preferredFont(forTextStyle: .callout), // TODO: BBFont?
//                .foregroundColor: UIColor(resource: .Labels.primary),
//                .underlineColor: UIColor(resource: .Theme.primary),
//                .underlineStyle: NSUnderlineStyle.single.rawValue
//            ]
            
            if onUrlTap != nil || onQuote != nil {
                textView.delegate = delegate
            }
            delegate.textView = textView
            delegate.setRefresh($refreshId)
            
            configuration(textView)
        }
    }
}

@available(iOS 17, *)
private struct SmilePlayback: ViewModifier {
    @Environment(\.accessibilityPlayAnimatedImages) private var playAnimatedImages
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let play: @MainActor () async -> Void

    func body(content: Content) -> some View {
        let allowsPlayback = playAnimatedImages && !reduceMotion
        content.task(id: allowsPlayback) {
            if allowsPlayback { await play() }
        }
    }
}

private extension UIFont {
    static func preferredFont(from font: Font) -> UIFont {
        switch font {
        case .largeTitle:   return UIFont.preferredFont(forTextStyle: .largeTitle)
        case .title:        return UIFont.preferredFont(forTextStyle: .title1)
        case .title2:       return UIFont.preferredFont(forTextStyle: .title2)
        case .title3:       return UIFont.preferredFont(forTextStyle: .title3)
        case .headline:     return UIFont.preferredFont(forTextStyle: .headline)
        case .subheadline:  return UIFont.preferredFont(forTextStyle: .subheadline)
        case .callout:      return UIFont.preferredFont(forTextStyle: .callout)
        case .caption:      return UIFont.preferredFont(forTextStyle: .caption1)
        case .caption2:     return UIFont.preferredFont(forTextStyle: .caption2)
        case .footnote:     return UIFont.preferredFont(forTextStyle: .footnote)
        case .body:         fallthrough
        default:            return UIFont.preferredFont(forTextStyle: .body)
        }
    }
}

private class TextViewDelegate: NSObject, UITextViewDelegate, @preconcurrency AsyncTextAttachmentDelegate {
    
    @Binding var refreshId: UUID
    private let onUrlTap: URLTapHandler?
    private let onQuote: QuoteHandler?
//    @Binding var text: NSAttributedString?
    weak var textView: UITextView?
    
    init(
        refreshId: Binding<UUID> = .constant(UUID()),
        onUrlTap: URLTapHandler? = nil,
        onQuote: QuoteHandler? = nil
    ) {
        self._refreshId = refreshId
        self.onUrlTap = onUrlTap
        self.onQuote = onQuote
    }
    
    func setRefresh(_ refreshId: Binding<UUID>) {
        self._refreshId = refreshId
    }
    
    func textView(_ textView: UITextView, shouldInteractWith URL: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
        print("Intercepted URL tap: \(URL)") // TODO: Remove after tests
        if let onUrlTap {
            onUrlTap(URL)
            return false
        } else {
            return true
        }
    }
    
    func textView(_ textView: UITextView, shouldInteractWith textAttachment: NSTextAttachment, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
        if let url = (textAttachment as? AsyncTextAttachment)?.link {
            onUrlTap?(url)
        } else {
            print("[ERROR] Couldn't extract postId from AsyncTextAttachment")
        }
        return false
    }
    
    func textAttachmentDidLoadImage(textAttachment: AsyncTextAttachment, displaySizeChanged: Bool) {
        // print("Delegate called \(displaySizeChanged) \(textAttachment)")
        refreshId = UUID()
    }
    
    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard let onQuote else {
            return UIMenu(children: suggestedActions)
        }
        
        let title = String(localized: "Quote", bundle: .module)
        let quoteAction = UIAction(title: title) { [weak self] _ in
            guard let self,
                  let textView = self.textView,
                  let attributedText = textView.attributedText,
                  range.location + range.length <= attributedText.length
            else {
                return
            }
            
            let selectedText = attributedText.attributedSubstring(from: range).string
            
            onQuote(selectedText)
        }
        
        var actions = suggestedActions
        actions.insert(quoteAction, at: 0)
        return UIMenu(children: actions)
    }
}
