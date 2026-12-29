import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UIKit

public enum AsyncImagePhase: Sendable {
    /// Nothing has come yet.
    case empty
    case success(Image)
    case failure(any Error)
    public var image: Image? { if case .success(let image) = self { image } else { nil } }
    public var error: (any Error)? { if case .failure(let error) = self { error } else { nil } }
}
private enum AsyncImageSessionKey: EnvironmentKey { static var defaultValue: URLSession { .shared } }
extension EnvironmentValues { fileprivate var asyncImageSession: URLSession { get { self[AsyncImageSessionKey.self] } set { self[AsyncImageSessionKey.self] = newValue } } }
extension View { nonisolated public func asyncImageURLSession(_ urlSession: URLSession) -> some View { environment(\.asyncImageSession, urlSession) } }

/// A picture from an address, shown when it has come.
public struct AsyncImage<Content: View>: View {
    private let request: URLRequest?
    private let scale: CGFloat
    private nonisolated(unsafe) let transaction: Transaction
    /// Nothing where only a picture can be shown and there is none.
    private nonisolated(unsafe) let content: (AsyncImagePhase) -> Content?
    @State private var phase = AsyncImagePhase.empty
    @Environment(\.asyncImageSession) private var session

    nonisolated private init(_ request: URLRequest?, _ scale: CGFloat, _ transaction: Transaction, made content: @escaping (AsyncImagePhase) -> Content?) {
        (self.request, self.scale, self.transaction, self.content) = (request, scale, transaction, content)
    }
    @MainActor @preconcurrency public var body: some View {
        let content = content(phase)
        Group { if let content { content } else { Color.fill } }.task(id: request) {
            // Another address begins again.
            if case .empty = phase {} else { phase = .empty }
            guard let request, let url = request.url else { return }
            let new: AsyncImagePhase
            do {
                let data = url.isFileURL ? try Data(contentsOf: url) : try await Self.load(request, session)
                guard let picture = UIImage(data: data)?.cgImage else { throw URLError(.cannotDecodeContentData) }
                new = .success(Image(decorative: picture, scale: scale))
            } catch { new = .failure(error) }
            if Task.isCancelled { return }
            withTransaction(transaction) { phase = new }
        }
    }
    private static func load(_ request: URLRequest, _ session: URLSession) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) { throw URLError(.badServerResponse) }
        return data
    }
}
public typealias _AsyncImageConditionalContent<TrueContent, FalseContent> = _ConditionalContent<TrueContent, FalseContent>
extension AsyncImage {
    nonisolated public init(url: URL?, scale: CGFloat = 1) where Content == Image { self.init(url.map { URLRequest(url: $0) }, scale, Transaction()) { $0.image } }
    nonisolated public init<I: View, P: View>(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I, @ViewBuilder placeholder: @escaping () -> P) where Content == _ConditionalContent<I, P> {
        self.init(request: url.map { URLRequest(url: $0) }, scale: scale, content: content, placeholder: placeholder)
    }
    nonisolated public init(url: URL?, scale: CGFloat = 1, transaction: Transaction = Transaction(), @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.init(url.map { URLRequest(url: $0) }, scale, transaction, made: content)
    }
    nonisolated public init(request: URLRequest, scale: CGFloat = 1) where Content == Image { self.init(request, scale, Transaction()) { $0.image } }
    nonisolated public init<I: View, P: View>(request: URLRequest?, scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I, @ViewBuilder placeholder: @escaping () -> P)
    where Content == _AsyncImageConditionalContent<I, P> {
        self.init(request, scale, Transaction()) { if let image = $0.image { _ConditionalContent(.yes(content(image))) } else { _ConditionalContent(.no(placeholder())) } }
    }
    nonisolated public init(request: URLRequest?, scale: CGFloat = 1, transaction: Transaction = Transaction(), @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.init(request, scale, transaction, made: content)
    }
}
