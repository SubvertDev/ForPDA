//
//  PreviewSend.swift
//  ForPDA
//
//  Created by Xialtal on 27.02.26.
//

public enum PreviewSendResponse: Sendable {
    case success(PreviewSend)
    case failure(PreviewSendError)
}

public struct PreviewSend: Sendable {
    public let content: String
    public let attachments: [Attachment]
    
    public init(
        content: String,
        attachments: [Attachment]
    ) {
        self.content = content
        self.attachments = attachments
    }
}

public enum PreviewSendError: Sendable {
    case post(PostSendError, String?)
    case template(TemplateSend.TemplateSendError)
}
