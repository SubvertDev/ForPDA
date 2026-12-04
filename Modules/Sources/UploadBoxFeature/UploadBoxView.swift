//
//  UploadBoxView.swift
//  ForPDA
//
//  Created by Xialtal on 2.01.26.
//

import SwiftUI
import SharedUI
import ComposableArchitecture
import PhotosUI

@ViewAction(for: UploadBoxFeature.self)
public struct UploadBoxView: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<UploadBoxFeature>
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    
    @State private var pickerItems: [PhotosPickerItem] = []
    
    // MARK: - Init
    
    public init(store: StoreOf<UploadBoxFeature>) {
        self.store = store
    }
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            VStack(spacing: 6) {
                WithPerceptionTracking {
                    switch store.type {
                    case .bbPanel:
                        FilesGrid()
                    case .form:
                        if store.files.isEmpty {
                            FormUploadView()
                        } else {
                            FilesGrid()
                        }
                    }
                }
            }
            .alert($store.scope(\.destination?.alert, action: \.destination.alert))
            .confirmationDialog(
                $store.scope(
                    \.destination?.confirmationDialog,
                    action: \.destination.confirmationDialog
                )
            )
            .fileImporter(
                isPresented: Binding($store.destination.fileImporter),
                allowedContentTypes: [.item],
                allowsMultipleSelection: true,
                onCompletion: { result in
                    switch result {
                    case let .success(urls):
                        send(.fileImporterURLsRecieved(urls))
                    case let .failure(error):
                        if let error = error as? CocoaError, error.code == .userCancelled {
                            // canceled by user
                        } else {
                            send(.fileImporterURLsRecievingFailure)
                        }
                    }
                }
            )
            .photosPicker(
                isPresented: Binding($store.destination.photosPicker),
                selection: $pickerItems,
                maxSelectionCount: 10
            )
            .task(id: pickerItems) {
                var photos: [UploadBoxFile.FileSource] = []
                for item in pickerItems {
                    if let media = try? await item.loadTransferable(type: PhotosPickerMedia.self) {
                        let type = item.supportedContentTypes.first
                        photos.append(.image(url: media.url, ext: type?.preferredFilenameExtension))
                    }
                }
                pickerItems = []
                send(.photosPickerPhotosSelected(photos))
            }
            .tint(tintColor)
        }
    }
    
    // MARK: - Form Upload View
    
    @ViewBuilder
    private func FormUploadView() -> some View {
        Button {
            send(.selectFilesButtonTapped)
        } label: {
            VStack(spacing: 8) {
                Image(systemSymbol: .docBadgePlus)
                    .font(.title)
                    .frame(width: 48, height: 48)
                
                Text("Select files...", bundle: .module)
                    .font(.body)
                    .foregroundColor(Color(.Labels.quaternary))
            }
            .frame(maxWidth: .infinity, minHeight: 144)
            .background {
                RoundedRectangle(cornerRadius: 14)
                    .fill(backgroundColors.tertiary)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [8]))
            }
        }
        .disabled(store.isAnyFileUploading)
    }
    
    // MARK: - Files Grid
    
    private func FilesGrid() -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                Button {
                    send(.selectFilesButtonTapped)
                } label: {
                    Image(systemSymbol: .plus)
                        .font(.title)
                        .foregroundStyle(tintColor)
                        .frame(width: 48, height: 48)
                }
                .frame(minWidth: 48, maxWidth: 48, minHeight: 144)
                .padding(.horizontal, 12)
                .background(backgroundColors.tertiary)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .disabled(store.isAnyFileUploading)
                
                ForEach(store.files, id: \.id) { file in
                    FileView(file)
                }
                
                if store.files.isEmpty {
                    HStack {
                        Image(systemSymbol: .infoCircle)
                            .font(.body)
                            .foregroundStyle(Color(.Labels.teritary))
                        
                        Group {
                            if store.isQms {
                                Text("The selected files will be sent along with the message.", bundle: .module)
                            } else {
                                Text("The selected file will be inserted into the text as code wherever your cursor is located. Or it will also be automatically added to the end of the post.", bundle: .module)
                            }
                        }
                        .font(.footnote)
                            .foregroundStyle(Color(.Labels.teritary))
                    }
                    .padding(.leading, 6)
                    .padding(.vertical, 12)
                    .frame(width: 296)
                }
            }
        }
        .animation(.default, value: store.files)
    }
    
    // MARK: - File View
    
    @ViewBuilder
    private func FileView(_ file: UploadBoxFile) -> some View {
        VStack(spacing: 0) {
            if file.isUploading {
                ProgressView()
                    .frame(width: 28, height: 28)
            } else {
                if file.uploadingError == nil {
                    Image(systemSymbol: file.type == .file ? .doc : .photo)
                        .font(.title)
                        .foregroundColor(tintColor)
                        .frame(width: 48, height: 48)
                    
                } else {
                    Image(systemSymbol: .xmark)
                        .font(.title)
                        .foregroundColor(.red)
                        .frame(width: 48, height: 48)
                }
                
                Text(file.name)
                    .font(.footnote)
                    .foregroundStyle(Color(.Labels.primary))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .onTapGesture {
            if let serverId = file.serverId, file.uploadingError == nil {
                send(.fileButtonTapped(serverId, file.name))
            } else {
                send(.fileWithErrorButtonTapped(file.id))
            }
        }
        .padding(.horizontal, 12)
        .frame(minWidth: 144, maxWidth: 144, minHeight: 144)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(backgroundColors.tertiary)
        )
        .overlay(alignment: .topTrailing) {
            Button {
                send(.removeFileButtonTapped(file))
            } label: {
                Circle()
                    .fill(backgroundColors.tertiary)
                    .frame(width: 28, height: 28)
                    .overlay {
                        Image(systemSymbol: .xmark)
                            .font(.body)
                            .foregroundStyle(Color(.Labels.teritary))
                    }
                    .padding([.top, .trailing], 6)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Previews

#Preview("Form Upload Box (Empty)") {
    UploadBoxView(
        store: Store(
            initialState: UploadBoxFeature.State(
                type: .form,
                allowedExtensions: ["jpg", "jpeg", "gif", "png"]
            )
        ) {
            UploadBoxFeature()
        }
    )
    .padding(.horizontal, 16)
    .environment(\.tintColor, Color(.Theme.primary))
}

#Preview("Form Upload Box (Filled, 3)") {
    UploadBoxView(
        store: Store(
            initialState: UploadBoxFeature.State(
                type: .form,
                allowedExtensions: ["jpg", "jpeg", "gif", "png"],
                files: [.mockFile, .mockImage, .mockFile]
            )
        ) {
            UploadBoxFeature()
        }
    )
    .padding(.horizontal, 16)
    .environment(\.tintColor, Color(.Theme.primary))
}

#Preview("BBPanel Upload Box (Empty)") {
    UploadBoxView(
        store: Store(
            initialState: UploadBoxFeature.State(
                type: .bbPanel,
                allowedExtensions: ["jpg", "jpeg", "gif", "png"]
            )
        ) {
            UploadBoxFeature()
        }
    )
    .padding(.horizontal, 16)
    .environment(\.tintColor, Color(.Theme.primary))
}

#Preview("BBPanel Upload Box (Filled, 3)") {
    UploadBoxView(
        store: Store(
            initialState: UploadBoxFeature.State(
                type: .bbPanel,
                allowedExtensions: ["jpg", "jpeg", "gif", "png"],
                files: [.mockFile, .mockImage, .mockFile]
            )
        ) {
            UploadBoxFeature()
        }
    )
    .padding(.horizontal, 16)
    .environment(\.tintColor, Color(.Theme.primary))
}
