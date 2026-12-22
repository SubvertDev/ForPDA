//
//  ForField.swift
//  ForPDA
//
//  Created by Xialtal on 25.11.25.
//

import SwiftUI

public struct Field<T: Hashable, BBPanel: View>: View {
    
    // MARK: - Properties
    
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    @FocusState.Binding var focus: T?
    
    var content: Binding<String>
    let placeholder: LocalizedStringResource
    let focusEqual: T
    let characterLimit: Int?
    let minHeight: CGFloat?
    var selection: Binding<NSRange?>
    let bbPanel: () -> BBPanel
    
    // MARK: - Init
    
    public init(
        content: Binding<String>,
        placeholder: LocalizedStringResource,
        focusEqual: T,
        focus: FocusState<T?>.Binding,
        characterLimit: Int? = nil,
        minHeight: CGFloat? = nil,
        selection: Binding<NSRange?> = .constant(nil),
        @ViewBuilder bbPanel: @escaping () -> BBPanel = { EmptyView() }
    ) {
        self.content = content
        self.placeholder = placeholder
        self.focusEqual = focusEqual
        self.characterLimit = characterLimit
        self.minHeight = minHeight
        self.selection = selection
        self.bbPanel = bbPanel
        
        self._focus = focus
    }
    
    // MARK: - Body
    
    public var body: some View {
        VStack {
            SelectableTextView(
                content: content,
                selection: selection,
                placeholder: placeholder,
                characterLimit: characterLimit
            )
            
            if BBPanel.self != EmptyView.self {
                Spacer()
            }
            
            bbPanel()
        }
        .padding(.vertical, 15)
        .padding(.horizontal, 12)
        .focused($focus, equals: focusEqual)
        .foregroundStyle(Color(.Labels.primary))
        .frame(minHeight: minHeight, alignment: .top)
        .background {
            RoundedRectangle(cornerRadius: isLiquidGlass ? 28 : 14)
                .fill(backgroundColors.tertiary)
        }
        .overlay {
            RoundedRectangle(cornerRadius: isLiquidGlass ? 28 : 14)
                .stroke($focus.wrappedValue == focusEqual ? tintColor : Color(.Separator.primary), lineWidth: 1)
        }
        .onTapGesture {
            focus = focusEqual
        }
    }
}

// MARK: - Single Line Field

public struct SingleLineField<F: Hashable>: View {
    
    // MARK: - Properties
    
    @FocusState.Binding var focus: F?
    
    var content: Binding<String>
    let placeholder: LocalizedStringResource
    let focusEqual: F
    let keyboardType: UIKeyboardType
    let characterLimit: Int?
    
    // MARK: - Init
    
    public init(
        content: Binding<String>,
        placeholder: LocalizedStringResource,
        focusEqual: F,
        focus: FocusState<F?>.Binding,
        keyboardType: UIKeyboardType,
        characterLimit: Int?
    ) {
        self.content = content
        self.placeholder = placeholder
        self.focusEqual = focusEqual
        self.keyboardType = keyboardType
        self.characterLimit = characterLimit
        
        self._focus = focus
    }
    
    // MARK: - Body
    
    public var body: some View {
        FieldContainer(focus: $focus, focusEqual: focusEqual) {
            TextField(text: content, axis: .horizontal) {
                Text(placeholder)
                    .font(.body)
                    .foregroundStyle(Color(.Labels.quaternary))
            }
            .onChange(of: content.wrappedValue) { newValue in
                if let limit = characterLimit, newValue.count > limit {
                    content.wrappedValue = String(newValue.prefix(limit))
                }
            }
            .keyboardType(keyboardType)
            .frame(minHeight: nil, alignment: .top)
        }
    }
}

// MARK: - Field Container

public struct FieldContainer<F: Hashable, Content: View>: View {
    
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    @FocusState.Binding public var focus: F?
    
    let focusEqual: F
    let content: () -> Content
    
    public init(
        focus: FocusState<F?>.Binding,
        focusEqual: F,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.focusEqual = focusEqual
        self.content = content
        
        self._focus = focus
    }
    
    public var body: some View {
        VStack {
            content()
        }
        .padding(.vertical, 15)
        .padding(.horizontal, 12)
        .focused($focus, equals: focusEqual)
        .foregroundStyle(Color(.Labels.primary))
        .background {
            RoundedRectangle(cornerRadius: isLiquidGlass ? 28 : 14)
                .fill(backgroundColors.tertiary)
        }
        .overlay {
            RoundedRectangle(cornerRadius: isLiquidGlass ? 28 : 14)
                .stroke($focus.wrappedValue == focusEqual ? tintColor : Color(.Separator.primary), lineWidth: 1)
        }
        .onTapGesture {
            focus = focusEqual
        }
    }
}

// MARK: - Selectable Text View

public struct SelectableTextView: UIViewRepresentable {
    @Binding var content: String
    @Binding var selection: NSRange?
    let placeholder: LocalizedStringResource
    let characterLimit: Int?
    let maxHeight: CGFloat?
    let onFocusChange: ((Bool) -> Void)?
    
    static let placeholderColor = UIColor.lightGray
    
    public init(
        content: Binding<String>,
        selection: Binding<NSRange?> = .constant(nil),
        placeholder: LocalizedStringResource,
        characterLimit: Int? = nil,
        maxHeight: CGFloat? = nil,
        onFocusChange: ((Bool) -> Void)? = nil
    ) {
        self._content = content
        self._selection = selection
        self.placeholder = placeholder
        self.characterLimit = characterLimit
        self.maxHeight = maxHeight
        self.onFocusChange = onFocusChange
    }
    
    public func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.text = content.isEmpty ? String(localized: placeholder) : content
        view.textColor = content.isEmpty ? Self.placeholderColor : UIColor.label
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.textContainer.lineFragmentPadding = 0
        view.textContainerInset = .zero
        view.isScrollEnabled = false
        
        view.font = UIFont.preferredFont(forTextStyle: .body)
        
        return view
    }
    
    public func updateUIView(_ uiView: UITextView, context: Context) {
        if content.isEmpty {
            if uiView.isFirstResponder {
                // content was cleared externally while editing
                if !uiView.text.isEmpty {
                    uiView.text = ""
                }
                uiView.textColor = .label
            } else {
                let placeholderText = String(localized: placeholder)

                if uiView.text != placeholderText {
                    uiView.text = placeholderText
                }

                uiView.textColor = Self.placeholderColor
            }
        } else {
            if uiView.text != content {
                uiView.text = content
            }

            uiView.textColor = .label
        }

        // when range (selection binding) has been changed in external place
        if let externalSelection = selection,
           uiView.selectedRange != externalSelection {
            uiView.selectedRange = externalSelection
        }
    }
    
    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        let size = uiView.sizeThatFits(
            CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        )
        
        if let maxHeight, size.height > maxHeight {
            if !uiView.isScrollEnabled {
                uiView.isScrollEnabled = true
            }
            return CGSize(width: width, height: maxHeight)
        }
        
        if uiView.isScrollEnabled {
            uiView.isScrollEnabled = false
            uiView.contentOffset = .zero
        }
        
        return CGSize(width: width, height: ceil(size.height))
    }
    
    public func makeCoordinator() -> Coordinator {
        return Coordinator(
            content: $content,
            selection: $selection,
            characterLimit: characterLimit,
            placeholder: placeholder,
            onFocusChange: onFocusChange
        )
    }
    
    public final class Coordinator: NSObject, UITextViewDelegate {
        var content: Binding<String>
        var selection: Binding<NSRange?>
        let characterLimit: Int?
        let placeholder: LocalizedStringResource
        let onFocusChange: ((Bool) -> Void)?
        
        init(
            content: Binding<String>,
            selection: Binding<NSRange?>,
            characterLimit: Int?,
            placeholder: LocalizedStringResource,
            onFocusChange: ((Bool) -> Void)?
        ) {
            self.content = content
            self.selection = selection
            self.characterLimit = characterLimit
            self.placeholder = placeholder
            self.onFocusChange = onFocusChange
        }
        
        public func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText: String) -> Bool {
            if let characterLimit = characterLimit {
                return textView.text.count + replacementText.count <= characterLimit
            }
            return true
        }
        
        public func textViewDidChangeSelection(_ textView: UITextView) {
            selection.wrappedValue = textView.selectedRange
        }
        
        public func textViewDidChange(_ textView: UITextView) {
            content.wrappedValue = textView.text
        }
        
        public func textViewDidBeginEditing(_ textView: UITextView) {
            onFocusChange?(true)
            if textView.textColor == placeholderColor {
                textView.text = nil
                textView.textColor = UIColor.label
            }
        }
        
        public func textViewDidEndEditing(_ textView: UITextView) {
            onFocusChange?(false)
            if textView.text.isEmpty {
                textView.text = String(localized: placeholder)
                textView.textColor = placeholderColor
            }
        }
    }
}
