//
//  QMSAttachmentViews.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import NukeUI
import SFSafeSymbols
import SharedUI
import SwiftUI

// MARK: - Image

struct QMSImageView: View {

    let image: QMSChatImage
    let onTap: (URL) -> Void

    private let maxWidth: CGFloat = 240
    private let maxHeight: CGFloat = 320

    var body: some View {
        LazyImage(url: image.url) { state in
            if let container = state.imageContainer, container.type == .gif,
               let gif = GifView(container: container) {
                gif
            } else if let picture = state.image {
                picture.resizable().scaledToFit()
            } else {
                Color(.Background.quaternary)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: 12))
        .contentShape(.rect)
        .onTapGesture {
            onTap(image.url)
        }
    }

    // Size is known before loading, so the feed doesn't jump when the image arrives
    private var size: CGSize {
        guard image.width > 0, image.height > 0 else {
            return CGSize(width: maxWidth, height: maxWidth * 3 / 4)
        }
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let scale = min(maxWidth / width, maxHeight / height, 1)
        return CGSize(width: max(width * scale, 60), height: max(height * scale, 60))
    }
}

// MARK: - File

struct QMSFileView: View {

    let file: QMSChatFile
    let onTap: (URL) -> Void

    var body: some View {
        Button {
            if let url = file.url { onTap(url) }
        } label: {
            HStack(spacing: 10) {
                Image(systemSymbol: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color(.Theme.primary), in: .rect(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color(.Labels.primary))
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.leading)

                    Text(details)
                        .font(.caption)
                        .foregroundStyle(Color(.systemGray))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Image(systemSymbol: .arrowDownCircle)
                    .font(.title3)
                    .foregroundStyle(Color(.Theme.primary))
            }
            .padding(8)
            .frame(width: 240)
            .background(Color(.systemGray).opacity(0.12), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var details: String {
        [file.fileExtension.isEmpty ? nil : file.fileExtension, file.size]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private var symbol: SFSymbol {
        switch file.fileExtension.lowercased() {
        case "zip", "rar", "7z", "tar", "gz", "bz2", "xz":
            return .docZipper
        case "pdf", "doc", "docx", "rtf", "odt":
            return .docRichtext
        case "txt", "log", "md", "json", "xml", "ini", "cfg":
            return .docPlaintext
        case "apk", "ipa", "exe", "dmg", "deb", "msi":
            return .shippingbox
        case "mp3", "wav", "flac", "m4a", "ogg", "aac":
            return .musicNote
        case "mp4", "mov", "avi", "mkv", "webm":
            return .film
        case "jpg", "jpeg", "png", "gif", "webp", "heic", "bmp":
            return .photo
        default:
            return .doc
        }
    }
}
