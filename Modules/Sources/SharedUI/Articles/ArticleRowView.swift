//
//  ArticleRowView.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 21.03.2024.
//

import SwiftUI
import SkeletonUI
import NukeUI

public struct ArticleRowView: View {
    
    // MARK: - Enums
    
    public enum ContextAction {
        case shareLink, copyLink, openInBrowser, addToBookmarks
    }
    
    // MARK: - Properties
    
    @Namespace private var namespace
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    @Environment(\.displayScale) private var displayScale

    private static let compactImageSide: CGFloat = 90
    
    public let state: State
    public let rowType: RowType
    public let bundle: Bundle
    public let isContextMenuSupported: Bool // used for search
    public let isBookmarkSupported: Bool
    public let action: (ContextAction) -> Void
    
    private var isShort: Bool {
        return rowType == .short
    }
    
    private var id: String {
        return String(state.id)
    }
    
    // MARK: - Init
    
    public init(
        state: State,
        rowType: RowType,
        bundle: Bundle,
        isContextMenuSupported: Bool = true,
        isBookmarkSupported: Bool = false,
        action: @escaping (ContextAction) -> Void
    ) {
        self.state = state
        self.rowType = rowType
        self.bundle = bundle
        self.isContextMenuSupported = isContextMenuSupported
        self.isBookmarkSupported = isBookmarkSupported
        self.action = action
    }
    
    // MARK: - Body
    
    public var body: some View {
        Group {
            switch rowType {
            case .normal:
                NormalRow()
            case .short:
                ShortRow()
            }
        }
        .contextMenu {
            if isContextMenuSupported {
                ContextMenu()
            }
        }
    }
    
    // MARK: - Normal Row
    
    @ViewBuilder
    private func NormalRow() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ArticleImage()
                .padding(.bottom, 12)
            
            VStack(alignment: .leading, spacing: 0) {
                Description()
                
                Separator()
                    .padding(.bottom, 17)
                
                Footer()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .background(
            backgroundColors.primary
//                .matchedGeometryEffect(id: "background\(id)", in: namespace)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color(.Separator.primary), lineWidth: isShort ? 0 : 0.67)
        )
    }
    
    // MARK: - Short Row
    
    @ViewBuilder
    private func ShortRow() -> some View {
        VStack(spacing: 0) {
            Separator()
                .padding(.bottom, 12)
            
            HStack(alignment: .top, spacing: 12) {
                ArticleImage()
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .frame(width: Self.compactImageSide, height: Self.compactImageSide)
                
                VStack(spacing: 0) {
                    Description()
                    
                    Spacer(minLength: 0)
                    
                    Footer()
                }
            }
        }
        .background(
            backgroundColors.primary
        )
    }
    
    // MARK: - Image

    private var imageRequest: ImageRequest {
        let url = state.imageUrl
        var request = ImageRequest(url: url)
        let fileExtension = url.pathExtension.lowercased()
        if isShort, fileExtension == "jpg" || fileExtension == "jpeg" {
            let pixelSide = (Self.compactImageSide * displayScale).rounded(.up)
            request.thumbnail = .init(size: CGSize(width: pixelSide, height: pixelSide), unit: .pixels)
        }
        return request
    }
    
    @ViewBuilder
    private func ArticleImage() -> some View {
        LazyImage(request: imageRequest) { state in
            Group {
                if let image = state.image {
                    Color.clear
                        .overlay { image.resizable().scaledToFill() }
                        .clipped()
                        .contentShape(Rectangle())
                } else {
                    backgroundColors.tertiary
                        .frame(maxHeight: .infinity)
                }
            }
            .skeleton(with: state.isLoading, shape: .rectangle)
            .aspectRatio(isShort ? 1 : 21/9, contentMode: .fit)
        }
        .clipShape(
            .rect(topLeadingRadius: 16, bottomLeadingRadius: isShort ? 16 : 0, bottomTrailingRadius: isShort ? 16 : 0, topTrailingRadius: 16)
        )
    }
    
    // MARK: - Description
    
    @ViewBuilder
    private func Description() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            switch state.title {
            case .plain(let title):
                Text(title)
                    .font(isShort ? .callout : .title3)
                    .fontWeight(.semibold)
                    .lineLimit(nil)
                    .foregroundStyle(Color(.Labels.primary))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, isShort ? 8 : 12)
            case .render(let attributedTitle):
                RichText(text: attributedTitle, isSelectable: false)
            }
        }
    }
    
    // MARK: - Footer
    
    @ViewBuilder
    private func Footer() -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 3) {
                Image(systemSymbol: .bubbleRight)
                Text(String(state.commentsAmount))
            }
            .font(.caption)
            .foregroundStyle(Color(.Labels.teritary))
            .padding(.trailing, 6)
            
            Text(String("·"))
                .font(.caption)
                .foregroundStyle(Color(.Labels.quaternary))
                .padding(.trailing, 6)
            
            Text(state.formattedDate, bundle: .module)
                .font(.caption)
                .foregroundStyle(Color(.Labels.quaternary))
            
            Spacer()
            
            if isContextMenuSupported {
                ContextMenuButton()
            }
        }
    }
    
    // MARK: - Separator
    
    @ViewBuilder
    private func Separator() -> some View {
        Rectangle()
            .foregroundStyle(Color(.Separator.primary))
            .frame(height: 0.33)
    }
    
    // MARK: - Context Menu
        
    @ViewBuilder
    private func ContextMenuButton() -> some View {
        Menu {
            ContextMenu()
        } label: {
            Image(systemSymbol: .ellipsis)
                .font(.body)
                .foregroundStyle(Color(.Labels.teritary))
                .padding(.horizontal, isShort ? 8 : 16) // Padding for tap area
                .padding(.vertical, isShort ? 11 : 22)
        }
        .onTapGesture {} // DO NOT DELETE, FIX FOR IOS 17
        .frame(width: 19, height: 22)
    }
    
    // MARK: - Row Context Menu
    
    @ViewBuilder
    private func ContextMenu() -> some View {
        VStack(spacing: 0) {
            // In the .render case, the title will contain BB-codes
            // This is used for searching
            if case .plain(let title) = state.title {
                Section {
                    Button {
                        action(.shareLink)
                    } label: {
                        Text(title)
                        Text(state.authorName)
                        Image(systemSymbol: .squareAndArrowUp)
                    }
                }
            }
            
            Section {
                ContextButton(text: LocalizedStringResource("Copy Link", bundle: .module), symbol: .docOnDoc) {
                    action(.copyLink)
                }
                ContextButton(text: LocalizedStringResource("Open In Browser", bundle: .module), symbol: .safari) {
                    action(.openInBrowser)
                }
            }
            
            if isBookmarkSupported {
                Section {
                    ContextButton(text: LocalizedStringResource("Add to bookmarks", bundle: .module), symbol: .bookmark) {
                        action(.addToBookmarks)
                    }
                }
            }
        }
    }
}

// MARK: - State Model

public extension ArticleRowView {
    struct State {
        public let id: Int
        public let title: UITitleType
        public let authorName: String
        public let imageUrl: URL
        public let commentsAmount: Int
        public let date: Date
        
        public init(id: Int, title: UITitleType, authorName: String, imageUrl: URL, commentsAmount: Int, date: Date) {
            self.id = id
            self.title = title
            self.authorName = authorName
            self.imageUrl = imageUrl
            self.commentsAmount = commentsAmount
            self.date = date
        }
        
        public var formattedDate: LocalizedStringKey {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"

            if Calendar.current.isDateInToday(date) {
                return LocalizedStringKey("Today, \(formatter.string(from: date))")
            } else if Calendar.current.isDateInYesterday(date) {
                return LocalizedStringKey("Yesterday, \(formatter.string(from: date))")
            } else {
                formatter.dateFormat = "dd MMM yyyy"
                return LocalizedStringKey(formatter.string(from: date))
            }
        }
    }
}

// MARK: - Row Type

public extension ArticleRowView {
    enum RowType: String, Sendable, Equatable, Codable {
        case normal
        case short
        
        public static func toggle(from state: RowType) -> RowType {
            if state == RowType.normal {
                return RowType.short
            } else {
                return RowType.normal
            }
        }
    }
}
