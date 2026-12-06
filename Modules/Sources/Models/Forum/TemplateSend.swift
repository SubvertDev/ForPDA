//
//  TemplateSend.swift
//  ForPDA
//
//  Created by Xialtal on 6.06.25.
//

public enum TemplateSend: Sendable {
    case success(TemplateSendType)
    case failure(TemplateSendError)
    
    public enum TemplateSendType: Sendable {
        case topic(id: Int)
        case post(PostSend)
    }
    
    public enum TemplateSendError: Sendable {
        case badParam
        case sentToPremod
        case fieldsError([Int: String])
        case status(Int)
    }
    
    public var isError: Bool {
        return if case .failure = self {
            true
        } else { false }
    }
}
