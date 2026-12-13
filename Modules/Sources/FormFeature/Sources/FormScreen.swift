//
//  FormScreen.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 08.08.2025.
//

import ComposableArchitecture
import Models
import SharedUI
import SwiftUI
import AnalyticsClient

// MARK: - Form Screen

@ViewAction(for: FormFeature.self)
public struct FormScreen: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<FormFeature>
    @FocusState private var focusedField: Int?
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    
    // MARK: - Init
    
    public init(store: StoreOf<FormFeature>) {
        self.store = store
    }
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            ScrollView(.vertical) {
                VStack(spacing: 28) {
                    ForEach(store.scope(\.rows, action: \.rows)) { fieldStore in
                        FormFieldRow(store: fieldStore, focusedField: $focusedField)
                    }
                    
                    if store.inPostEditingMode {
                        EditReasonView(
                            id: 1,
                            text: $store.editReasonText,
                            isEditingReasonEnabled: $store.isEditingReasonEnabled,
                            isShowMarkEnabled: $store.isShowMarkEnabled,
                            focusedField: $focusedField,
                            canShowShowMark: store.canShowShowMark
                        )
                    }
                }
                .padding(.top, 16)
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .navigationTitle(Text(navigationTitleText(), bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .modifier(DestinationModifier(store: store)) // extracted to modifier, due to .alert() compilation error
            ._safeAreaBar(edge: .bottom) {
                PublishButton()
            }
            .onTapGesture {
                focusedField = nil
            }
            .overlay {
                if store.rows.isEmpty || store.isFormLoading {
                    PDALoader()
                        .frame(width: 24, height: 24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .toolbar {
                Toolbar()
            }
            .background(
                backgroundColors.primary
                    .opacity(isLiquidGlass && store.isSimplePost ? 0.5 : 1)
                    .ignoresSafeArea()
            )
            .disabled(store.isPublishing)
            .animation(.default, value: store.isPublishing)
            .bind($store.focusedField, to: $focusedField)
            .onAppear {
                send(.onAppear)
            }
        }
    }
    
    // MARK: - Publish Button
    
    @ViewBuilder
    private func PublishButton() -> some View {
        let isDisabled = store.isPublishButtonDisabled || store.isFormLocked

        Button {
            send(.publishButtonTapped)
        } label: {
            if store.isPublishing {
                ProgressView()
                    .progressViewStyle(.circular)
                    .frame(maxWidth: .infinity)
                    .padding(8)
            } else {
                Text("Publish", bundle: .module)
                    .frame(maxWidth: .infinity)
                    .padding(8)
            }
        }
        .buttonStyle(.borderedProminent)
        .tint(tintColor)
        .disabled(isDisabled)
        .background {
            if isDisabled && isLiquidGlass {
                Capsule()
                    .fill(Color(.Main.greyAlpha))
            }
        }
        .frame(height: 48)
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
        .simultaneousGesture(LongPressGesture().onEnded { _ in
            send(.publishButtonWithLongPressTapped)
        })
    }
    
    // MARK: - Toolbar
    
    @ToolbarContentBuilder
    private func Toolbar() -> some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button {
                send(.cancelButtonTapped)
            } label: {
                if isLiquidGlass {
                    Image(systemSymbol: .xmark)
                } else {
                    Text("Cancel", bundle: .module)
                }
            }
            .tint(tintColor)
            .disabled(store.isFormLocked)
        }
        
        ToolbarItem(placement: .navigationBarTrailing) {
            Button {
                send(.previewButtonTapped)
            } label: {
                Image(systemSymbol: .eye)
                    .font(.body)
                    .frame(width: 34, height: 22)
            }
            .tint(tintColor)
            .disabled(store.isPreviewButtonDisabled || store.isFormLocked)
        }
    }
    
    // MARK: - Helpers
    
    private func navigationTitleText() -> LocalizedStringKey {
        return switch store.type {
        case let .post(type, _, _):
            switch type {
            case .new:  "New post"
            case .edit: "Edit post"
            }
        case .topic:  "New topic"
        case .report: "Send report"
        case .note:   "New note"
        }
    }
}

// MARK: - Destination Modifier

struct DestinationModifier: ViewModifier {
    @Perception.Bindable private var store: StoreOf<FormFeature>
    
    init(store: StoreOf<FormFeature>) {
        self.store = store
    }
    
    func body(content: Content) -> some View {
        WithPerceptionTracking {
            content
                .alert($store.scope(\.$destination, action: \.destination).alert)
                .sheet(item: $store.scope(\.destination?.preview, action: \.destination.preview)) { store in
                    NavigationStack {
                        FormPreviewView(store: store)
                            .tracking(for: FormPreviewView.self)
                    }
                }
        }
    }
}

// MARK: - Previews

#Preview("Form (Simple, New)") {
    NavigationStack {
        FormScreen(
            store: Store(
                initialState: FormFeature.State(
                    type: .post(type: .new, topicId: 0, content: .simple("", []))
                )
            ) {
                FormFeature()
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}

#Preview("Form (Simple, Edit)") {
    @Shared(.userSession) var userSession = UserSession.mock(userId: 0)
    NavigationStack {
        FormScreen(
            store: Store(
                initialState: FormFeature.State(
                    type: .post(type: .edit(postId: 0), topicId: 0, content: .simple("", []))
                )
            ) {
                FormFeature()
            } withDependencies: {
                $0.cacheClient.getUser = { _ in
                    return .mock
                }
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}

#Preview("Form (Template)") {
    NavigationStack {
        FormScreen(
            store: Store(
                initialState: FormFeature.State(
                    type: .post(type: .new, topicId: 0, content: .template([]))
                )
            ) {
                FormFeature()
            } withDependencies: {
                $0.apiClient.getTemplate = { _, _ in
                    return [
                        .mockTitle,
                        .mockRequiredText,
                        .mockEditor,
                        .mockUploadBox,
                    ]
                }
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}

#Preview("Form (Report, Post)") {
    NavigationStack {
        FormScreen(
            store: Store(
                initialState: FormFeature.State(
                    type: .report(id: 0, type: .post)
                )
            ) {
                FormFeature()
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}
