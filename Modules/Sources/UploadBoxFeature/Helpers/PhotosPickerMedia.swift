//
//  PhotosPickerMedia.swift
//  ForPDA
//
//  Created by Xialtal on 25.02.26.
//

import SwiftUI

struct PhotosPickerMedia: Transferable {
    let url: URL
    
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .item) { media in
            SentTransferredFile(media.url)
        } importing: { received in
            return try await PhotosPickerMedia(
                url: loadFileToTempDirectory(received.file)
            )
        }
    }
    
    private static func loadFileToTempDirectory(_ url: URL) async throws -> URL {
        try await Task.detached(priority: .utility) {
            // Dedicated subdirectory: other code that cleans loose files in
            // the temporary directory root must not delete pending uploads.
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("qms-upload-media", isDirectory: true)
            try? FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            let fileURL = directory.appendingPathComponent("\(UUID().uuidString)")

            try FileManager.default.copyItem(at: url, to: fileURL)

            return fileURL
        }.value
    }
}

