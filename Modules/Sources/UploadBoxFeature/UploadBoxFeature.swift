//
//  UploadBoxFeature.swift
//  ForPDA
//
//  Created by Xialtal on 2.01.26.
//

import SwiftUI
import ComposableArchitecture
import APIClient

@Reducer
public struct UploadBoxFeature: Reducer, Sendable {
    
    public init() {}
    
    // MARK: - Helpers
    
    var isPreview: Bool {
        return ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }
    
    // MARK: - Localization
    
    public enum Localization {
        static let badFileSize = LocalizedStringResource("Incorrect size", bundle: .module)
        static let fileSizeTooBig = LocalizedStringResource("File size too big", bundle: .module)
        static let badFileExtension = LocalizedStringResource("Sorry, this format is not supported", bundle: .module)
        static let unknownUploadError = LocalizedStringResource("Sorry, unknown error occured", bundle: .module)
        static let selectAnotherFile = LocalizedStringResource("Select another file. If there are already files in the queue, it will be uploaded last", bundle: .module)
    }
    
    // MARK: - Destination
    
    @Reducer
    public enum Destination {
        case confirmationDialog(ConfirmationDialogState<Dialog>)
        case fileImporter
        case photosPicker
        case alert(AlertState<Alert>)
        
        @CasePathable
        public enum Alert: Equatable {
            case removeFile(UUID)
            case reuploadFile(UUID)
            
            case selectFileFromFiles(oldFile: UUID?)
            case selectFileFromGallery(oldFile: UUID?)
        }
        
        @CasePathable
        public enum Dialog {
            case gallery, files
        }
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        @Presents public var destination: Destination.State?
        
        let type: UploadBoxType
        public var allowedExtensions: [String]
        public var files: [UploadBoxFile]
        public var isQms: Bool
        
        var uploadQueue: [UploadBoxFile.FileSource] = []
        public var isAnyFileUploading = false
        
        public var filesCount: Int {
            return files.count
        }
        
        public init(
            type: UploadBoxType,
            allowedExtensions: [String] = [],
            files: [UploadBoxFile] = [],
            isQms: Bool = false
        ) {
            self.type = type
            self.allowedExtensions = allowedExtensions
            self.files = files
            self.isQms = isQms
        }
    }
    
    // MARK: - Actions
    
    public enum Action: BindableAction, ViewAction {
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)

        case view(View)
        public enum View {
            case fileButtonTapped(_ serverId: Int, _ name: String)
            case fileWithErrorButtonTapped(_ id: UUID)
            case selectFilesButtonTapped
            case removeFileButtonTapped(UploadBoxFile)
            case photosPickerPhotosSelected([UploadBoxFile.FileSource])
            case fileImporterURLsRecieved([URL])
            case fileImporterURLsRecievingFailure
            case fileImporterDismissed
            case presentFileImporter
            case presentPhotosPicker
            
            case fileUploadCanceled(UUID?, UploadBoxFile.UploadErrorType)
        }
        
        case `internal`(Internal)
        public enum Internal {
            case startNextUpload
            case uploadFile(UploadBoxFile, URL)
            case uploadFileFinished(index: Int, Int)
            case updateFileUploadStatus(UUID, UploadProgressStatus)
        }
        
        case delegate(Delegate)
        public enum Delegate {
            case someFileUploading
            case allFilesAreUploaded
            case fileHasBeenRemoved(Int)
            case fileHasBeenUploaded(Int)
            
            case fileHasBeenTapped(Int, String)
        }
    }
    
    // MARK: - Dependencies
    
    @Dependency(\.apiClient) private var apiClient
    
    // MARK: - Cancellable
    
    private enum CancelID: Hashable { case uploading }
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Reduce<State, Action> { state, action in
            switch action {
            case .binding:
                break
                
            case .delegate:
                break
                
            case .destination(.presented(.confirmationDialog(.files))):
                if isPreview {
                    return .send(.view(.fileImporterURLsRecieved([])))
                }
                // Two-phase presentation: first let SwiftUI process the dialog's
                // dismissal, then present the system picker on the next runloop
                // hop. Swapping them in a single state change leaves SwiftUI's
                // presentation tracking inconsistent, and the picker then fails
                // to close after the user taps "Open".
                state.destination = nil
                return .run { send in
                    await send(.view(.presentFileImporter))
                }
                
            case .destination(.presented(.confirmationDialog(.gallery))):
                if isPreview {
                    return .send(.view(.photosPickerPhotosSelected(
                        [.image(url: URL(string: "")!, ext: nil)]
                    )))
                }
                state.destination = nil
                return .run { send in
                    await send(.view(.presentPhotosPicker))
                }
                
            case .view(.presentFileImporter):
                print("[UploadBox] presentFileImporter")
                state.destination = .fileImporter
                
            case .view(.presentPhotosPicker):
                state.destination = .photosPicker
                
            case let .destination(.presented(.alert(.selectFileFromFiles(oldFileId)))):
                if let oldFileId = oldFileId,
                   let oldIndex = state.files.firstIndex(where: { $0.id == oldFileId }) {
                    return .run { [oldFile = state.files[oldIndex]] send in
                        await send(.view(.removeFileButtonTapped(oldFile)))
                        await send(.destination(.presented(.confirmationDialog(.files))))
                    }
                }
                return .send(.destination(.presented(.confirmationDialog(.files))))
                
            case let .destination(.presented(.alert(.selectFileFromGallery(oldFileId)))):
                if let oldFileId = oldFileId,
                   let oldIndex = state.files.firstIndex(where: { $0.id == oldFileId }) {
                    return .run { [oldFile = state.files[oldIndex]] send in
                        await send(.view(.removeFileButtonTapped(oldFile)))
                        await send(.destination(.presented(.confirmationDialog(.gallery))))
                    }
                }
                return .send(.destination(.presented(.confirmationDialog(.gallery))))
                
            case let .destination(.presented(.alert(.removeFile(id)))):
                if let index = state.files.firstIndex(where: { $0.id == id }) {
                    return .send(.view(.removeFileButtonTapped(state.files[index])))
                }
                
            case let .destination(.presented(.alert(.reuploadFile(id)))):
                if let index = state.files.firstIndex(where: { $0.id == id }),
                   let fileSource = state.files[index].fileSource {
                    state.uploadQueue.append(fileSource)
                    if !state.isAnyFileUploading && state.uploadQueue.count == 1 {
                        return .run { [file = state.files[index]] send in
                            await send(.view(.removeFileButtonTapped(file)))
                            await send(.internal(.startNextUpload))
                        }
                    }
                    return .send(.view(.removeFileButtonTapped(state.files[index])))
                }
                
            case .destination:
                break
                
            case let .view(.fileButtonTapped(id, name)):
                return .send(.delegate(.fileHasBeenTapped(id, name)))
                
            case let .view(.fileWithErrorButtonTapped(id)):
                if let index = state.files.firstIndex(where: { $0.id == id }),
                   let error = state.files[index].uploadingError {
                    return .send(.view(.fileUploadCanceled(id, error)))
                }
                
            case .view(.selectFilesButtonTapped):
                let dialogState = ConfirmationDialogState<Destination.Dialog>(
                    title: { TextState(verbatim: "") },
                    actions: {
                        ButtonState(action: .gallery) {
                            TextState("Choose from Gallery", bundle: .module)
                        }
                        ButtonState(action: .files) {
                            TextState("Choose from Files", bundle: .module)
                        }
                    }
                )
                state.destination = .confirmationDialog(dialogState)
                
            case let .view(.removeFileButtonTapped(file)):
                state.files.removeAll(where: { $0.id == file.id })
                if file.isUploading {
                    return .run { send in
                        await send(.internal(.startNextUpload))
                        // no need to send delegate .fileHasBeenRemoved,
                        // cause file at level upper not exists (cause not uploaded)
                    }
                    .cancellable(id: CancelID.uploading, cancelInFlight: true)
                }
                if let serverId = file.serverId { // file already uploaded
                    return .send(.delegate(.fileHasBeenRemoved(serverId)))
                }
                
            case let .view(.photosPickerPhotosSelected(images)):
                // Explicitly dismiss the gallery picker (same skipped write-back
                // issue as the file picker above).
                if case .some(.photosPicker) = state.destination {
                    state.destination = nil
                }
                if isPreview {
                    state.files.append(.mockImage)
                    return .send(.delegate(.fileHasBeenUploaded(0)))
                }
                if !images.isEmpty {
                    state.uploadQueue.append(contentsOf: images)
                    return .send(.internal(.startNextUpload))
                }
                
            case let .view(.fileImporterURLsRecieved(urls)):
                print("[UploadBox] fileImporterURLsRecieved: \(urls)")
                // Explicitly dismiss the picker: SwiftUI's binding write-back may be
                // skipped (known SwiftUI bugs), leaving destination stuck and the
                // system picker presented.
                if case .some(.fileImporter) = state.destination {
                    state.destination = nil
                }
                if isPreview {
                    state.files.append(.mockFile)
                    return .send(.delegate(.fileHasBeenUploaded(0)))
                }
                state.uploadQueue.append(contentsOf: urls.map { .file(url: $0) })
                return .send(.internal(.startNextUpload))
                
            case .view(.fileImporterDismissed):
                print("[UploadBox] fileImporterDismissed")
                if case .some(.fileImporter) = state.destination {
                    state.destination = nil
                }
                
            case .view(.fileImporterURLsRecievingFailure):
                state.destination = .alert(.fileImportFailed)
                
            case let .view(.fileUploadCanceled(id, reason)):
                // Mark the file as failed so it doesn't spin forever: the upload
                // chain has already moved on (startNextUpload is sent right after).
                if let id, let index = state.files.firstIndex(where: { $0.id == id }) {
                    state.files[index].isUploading = false
                    state.files[index].uploadingError = reason
                }
                switch reason {
                case .sizeTooBig:
                    state.destination = .alert(.criticalFileConfirmation(
                        fileId: id,
                        title: TextState(Localization.fileSizeTooBig),
                        message: TextState(Localization.selectAnotherFile)
                    ))
                case .badExtension:
                    state.destination = .alert(.criticalFileConfirmation(
                        fileId: id,
                        title: TextState(Localization.badFileExtension),
                        message: TextState(Localization.selectAnotherFile)
                    ))
                case .emptyFileData:
                    state.destination = .alert(.criticalFileConfirmation(
                        fileId: id,
                        title: TextState(Localization.badFileSize),
                        message: TextState(Localization.selectAnotherFile)
                    ))
                case .other(let error):
                    state.destination = .alert(.criticalFileConfirmation(
                        fileId: id,
                        title: TextState(Localization.unknownUploadError),
                        message: TextState(verbatim: error.description)
                    ))
                case .uploadFailure:
                    if let id {
                        state.destination = .alert(.reuploadFileConfirmation(id: id))
                    }
                case .noAccessToSSR:
                    state.destination = .alert(.noAccessToSecurityScopedResource)
                }
                
            case .internal(.startNextUpload):
                guard let item = state.uploadQueue.first else {
                    state.isAnyFileUploading = false
                    return .send(.delegate(.allFilesAreUploaded))
                }
                
                state.isAnyFileUploading = true
                state.uploadQueue.removeFirst()
                
                let url: URL
                let name: String
                let uploadType: UploadBoxFile.FileType
                let fileExtension: String?
                
                switch item {
                case .file(let u):
                    url = u
                    name = url.lastPathComponent
                    uploadType = .file
                    fileExtension = url.pathExtension
                case .image(let u, let ext):
                    url = u
                    uploadType = .image
                    fileExtension = ext
                    name = "\(UUID().uuidString).\(fileExtension ?? "bin")"
                }
                
                guard let ext = fileExtension, !ext.isEmpty, fileExtensionAllowed(ext, state.allowedExtensions) else {
                    return .run { send in
                        await send(.view(.fileUploadCanceled(nil, .badExtension)))
                        await send(.internal(.startNextUpload))
                    }
                }
                
                let file = UploadBoxFile(
                    name: name,
                    type: uploadType,
                    isUploading: true,
                    fileSource: item
                )
                state.files.append(file)
                
                return .send(.internal(.uploadFile(file, url)))
                
            case let .internal(.uploadFile(file, url)):
                state.isAnyFileUploading = true
                
                return .run(priority: .userInitiated, name: file.name) { [isQms = state.isQms] send in
                    // The document picker imports files as copies into the app
                    // sandbox (asCopy: true): such URLs don't need — and don't
                    // allow — security-scoped access, and startAccessing returns
                    // false for them. Try to take a scoped lock for original
                    // file-provider URLs, but a failed attempt is not an error
                    // by itself; only an unreadable file is.
                    let hasScopedAccess = file.type == .file
                        && url.startAccessingSecurityScopedResource()
                    
                    let data = try? Data(contentsOf: url)
                    
                    if hasScopedAccess {
                        url.stopAccessingSecurityScopedResource()
                    }
                    
                    guard let data else {
                        await send(.view(.fileUploadCanceled(
                            file.id,
                            hasScopedAccess ? .emptyFileData : .noAccessToSSR
                        )))
                        await send(.internal(.startNextUpload))
                        return
                    }
                    
                    let request = UploadRequest(fileName: file.name, fileData: data, isQms: isQms)
                    
                    await send(.delegate(.someFileUploading))
                    
                    for try await status in await apiClient.upload(request) {
                        await send(.internal(.updateFileUploadStatus(file.id, status)))
                    }
                }
                .cancellable(id: CancelID.uploading)
                
            case let .internal(.updateFileUploadStatus(id, status)):
                guard let index = state.files.firstIndex(where: { $0.id == id }) else { break }
                switch status {
                case let .done(response):
                    guard let fileId = Int(response.replacingOccurrences(of: "[", with: "")
                        .replacingOccurrences(of: "]", with: "")
                        .components(separatedBy: ",")[2]) else {
                        state.files[index].isUploading = false
                        state.files[index].uploadingError = .other(NSError(domain: response, code: 0))
                        return .send(.internal(.startNextUpload))
                    }
                    return .send(.internal(.uploadFileFinished(index: index, fileId)))
                    
                case .uploading:
                    break
                    
                case let .initialized(md5, _):
                    guard (state.files.firstIndex(where: { !$0.isUploading && $0.md5 == md5 }) == nil) else {
                        // file already uploaded - remove this duplicate
                        return .send(.view(.removeFileButtonTapped(state.files[index])))
                    }
                    state.files[index].md5 = md5
                    
                case let .error(error):
                    state.files[index].uploadingError = switch error {
                    case .serverDenied: .uploadFailure
                    case .fileSizeTooBig: .sizeTooBig
                    case .fileNotAllowed, .fileTypeNotAllowed: .badExtension
                    case .responseStatus: .uploadFailure
                    case .other(let error): .other(error as NSError)
                    @unknown default: .uploadFailure
                    }
                    state.files[index].isUploading = false
                    return .send(.internal(.startNextUpload))
                    
                @unknown default:
                    print("UNKNOWN DEFAULT ERROR! \(id), \(status)")
                    state.files[index].isUploading = false
                    state.files[index].uploadingError = .uploadFailure
                    return .send(.internal(.startNextUpload))
                }
                
            case let .internal(.uploadFileFinished(index, responseFileId)):
                state.files[index].serverId = responseFileId
                state.files[index].fileSource = nil
                state.files[index].isUploading = false
                return .run { send in
                    await send(.delegate(.fileHasBeenUploaded(responseFileId)))
                    await send(.internal(.startNextUpload))
                }
            }
            
            return .none
        }
        .ifLet(\.$destination, action: \.destination)
    }
}

extension UploadBoxFeature.Destination.State: Equatable {}

// MARK: - Alert Extension

extension AlertState where Action == UploadBoxFeature.Destination.Alert {
    
    nonisolated static func reuploadFileConfirmation(id: UUID) -> AlertState {
        return AlertState(
            title: { TextState("An error occurred while uploading the file", bundle: .module) },
            actions: {
                ButtonState(action: .reuploadFile(id)) {
                    TextState("Try Again", bundle: .module)
                }
                ButtonState(role: .destructive, action: .removeFile(id)) {
                    TextState("Delete", bundle: .module)
                }
                ButtonState(role: .cancel) {
                    TextState("Cancel", bundle: .module)
                }
            },
            message: {
                TextState("You can try uploading it again. If there are already files in the queue, it will be uploaded last", bundle: .module)
            }
        )
    }
    
    nonisolated static func criticalFileConfirmation(fileId: UUID?, title: TextState, message: TextState) -> AlertState {
        return AlertState(
            title: { title },
            actions: {
                ButtonState(action: .selectFileFromGallery(oldFile: fileId)) {
                    TextState("Choose from Gallery", bundle: .module)
                }
                ButtonState(action: .selectFileFromFiles(oldFile: fileId)) {
                    TextState("Choose from Files", bundle: .module)
                }
                ButtonState(role: .cancel) {
                    TextState("Cancel", bundle: .module)
                }
            },
            message: { message }
        )
    }
    
    nonisolated(unsafe) static let fileImportFailed = AlertState {
        TextState("File import failed. Please, try again", bundle: .module)
    } actions: {
        ButtonState {
            TextState("OK")
        }
    }
    
    nonisolated(unsafe) static let noAccessToSecurityScopedResource = AlertState {
        TextState("Unable to access security scoped resource")
    } actions: {
        ButtonState {
            TextState("OK")
        }
    }
}

// MARK: - Helpers

private extension UploadBoxFeature {
    func fileExtensionAllowed(_ ext: String?, _ allowed: [String]) -> Bool {
        guard let fileExtension = ext else { return false }
        guard !allowed.isEmpty else { return true }
        for allowedExtension in allowed {
            if fileExtension.lowercased() == allowedExtension.lowercased() {
                return true
            }
        }
        return false
    }
}
