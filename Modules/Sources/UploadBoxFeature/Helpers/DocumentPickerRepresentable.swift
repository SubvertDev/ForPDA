//
//  DocumentPickerRepresentable.swift
//  ForPDA
//
//  Created by Xialtal on 17.12.26.
//

import SwiftUI
import UniformTypeIdentifiers

/// UIKit-backed document picker.
///
/// SwiftUI's `.fileImporter` has known issues where tapping "Open" does
/// nothing: the completion handler never fires and the binding is never
/// reset, leaving the picker on screen forever (confirmed Apple bug with
/// several open reports). The UIKit delegate, on the other hand, is called
/// reliably, and with `asCopy: true` the picked file lands in the app
/// sandbox as a plain URL that needs no security-scoped access.
struct DocumentPickerRepresentable: UIViewControllerRepresentable {
    var onPicked: ([URL]) -> Void
    var onCancel: () -> Void
    
    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked, onCancel: onCancel)
    }
    
    func makeUIViewController(context: Context) -> PickerHost {
        let host = PickerHost()
        host.coordinator = context.coordinator
        return host
    }
    
    func updateUIViewController(_ uiViewController: PickerHost, context: Context) {}
    
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPicked: ([URL]) -> Void
        let onCancel: () -> Void
        
        init(onPicked: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
            self.onPicked = onPicked
            self.onCancel = onCancel
        }
        
        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            print("[UploadBox] documentPicker didPick: \(urls)")
            controller.dismiss(animated: true) {
                self.onPicked(urls)
            }
        }
        
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            print("[UploadBox] documentPicker cancelled")
            controller.dismiss(animated: true) {
                self.onCancel()
            }
        }
    }
    
    /// Hosts the picker and presents it once fully on screen, giving any
    /// previously shown dialog time to finish its dismissal animation.
    final class PickerHost: UIViewController {
        weak var coordinator: Coordinator?
        private var didPresent = false
        
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard !didPresent else { return }
            didPresent = true
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, self.view.window != nil, self.coordinator != nil else { return }
                let picker = UIDocumentPickerViewController(
                    forOpeningContentTypes: [.item],
                    asCopy: true
                )
                picker.delegate = self.coordinator
                picker.allowsMultipleSelection = true
                self.present(picker, animated: true)
            }
        }
    }
}
