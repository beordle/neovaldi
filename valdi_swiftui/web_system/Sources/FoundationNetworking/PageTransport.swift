internal import CWebSystem
import Dispatch
import Foundation

// The page does the transfers: `fetch` and `WebSocket` in place of a library of its own. What a page may not do, this may
// not either: the server has to allow the page's origin, and the page's rules on plain HTTP hold.

/// What is under way, by the number that the page knows it by.
private enum Transfers {
    nonisolated(unsafe) static var last: Int32 = 0
    nonisolated(unsafe) static var open: [Int32: any Transfer] = [:]
    static func add(_ transfer: any Transfer) -> Int32 {
        last += 1
        open[last] = transfer
        return last
    }
}
private protocol Transfer: AnyObject {
    func heard(_ event: Int32, code: Int32, _ data: Data)
}

/// How the page tells what happened to a transfer. The bytes are in memory from `web_transfer_allocate`, which this frees.
@_expose(wasm, "web_transfer_event") @_cdecl("web_transfer_event")
public func webTransferEvent(_ number: Int32, _ event: Int32, _ code: Int32, _ bytes: UnsafeMutableRawPointer, _ size: Int32) {
    let data = Data(bytesNoCopy: bytes, count: Int(size), deallocator: .free)
    // Not on the page's own stack: a handler may do anything.
    DispatchQueue.main.async { Transfers.open[number]?.heard(event, code: code, data) }
}
@_expose(wasm, "web_transfer_allocate") @_cdecl("web_transfer_allocate")
public func webTransferAllocate(_ size: Int32) -> UnsafeMutableRawPointer { malloc(Int(max(size, 1)))! }

internal class _NativeProtocol: URLProtocol, @unchecked Sendable {
    fileprivate var number: Int32?
    func canCache(_ response: CachedURLResponse) -> Bool { false }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    fileprivate func fail(_ code: Int, _ description: String) {
        end()
        var details: [String: Any] = [NSLocalizedDescriptionKey: description]
        if let url = request.url {
            details[NSURLErrorFailingURLErrorKey] = url
            details[NSURLErrorFailingURLStringErrorKey] = url.absoluteString
        }
        let error = URLError(_nsError: NSError(domain: NSURLErrorDomain, code: code, userInfo: details))
        guard let task else { return }
        task.error = error
        client?.urlProtocol(self, didFailWithError: error)
    }
    fileprivate func end() {
        guard let number else { return }
        Transfers.open[number] = nil
        self.number = nil
    }
    override func stopLoading() {
        guard let number else { return }
        web_system_close(number, 1000, "", 0)
        end()
    }
}

internal class _HTTPURLProtocol: _NativeProtocol, Transfer, @unchecked Sendable {
    /// The lines of a response's head, for the code that reads its challenges.
    struct _ResponseHeaderLines { let lines: [String] }

    private var received = Data()
    private var temporaryFile: FileHandle?
    private var timeout: DispatchWorkItem?

    required init(task: URLSessionTask, cachedResponse: CachedURLResponse?, client: URLProtocolClient?) {
        super.init(request: task.currentRequest!, cachedResponse: cachedResponse, client: client)
        self.task = task
    }
    required init(request: URLRequest, cachedResponse: CachedURLResponse?, client: URLProtocolClient?) {
        super.init(request: request, cachedResponse: cachedResponse, client: client)
    }
    override class func canInit(with request: URLRequest) -> Bool { ["http", "https"].contains(request.url?.scheme?.lowercased()) }

    override func startLoading() {
        guard let task, let session = task.session as? URLSession else { return }
        task.countOfBytesExpectedToReceive = NSURLSessionTransferSizeUnknown
        let request = task.authRequest ?? self.request
        if case .file(let url)? = task.knownBody, let content = try? Data(contentsOf: url) { return start(request, content, session) }
        if case .data(let content)? = task.knownBody { return start(request, Data(content), session) }
        start(request, request.httpBody ?? Data(), session)
    }
    private func start(_ request: URLRequest, _ body: Data, _ session: URLSession) {
        guard let url = request.url else { return fail(NSURLErrorBadURL, "No address") }
        var fields = session.configuration.httpAdditionalHeaders?.reduce(into: [String: String]()) { $0["\($1.key)"] = "\($1.value)" } ?? [:]
        for (name, value) in request.allHTTPHeaderFields ?? [:] { fields[name] = value }
        let number = Transfers.add(self)
        self.number = number
        // Who wants to be asked about a redirect cannot be: the page tells nobody where one leads.
        let follows = !((task?.delegate ?? session.delegate) is URLSessionTaskDelegate)
        let lines = fields.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        body.withUnsafeBytes {
            web_system_fetch(number, url.absoluteString, Int32(url.absoluteString.utf8.count), request.httpMethod ?? "GET", lines,
                             Int32(lines.utf8.count), $0.baseAddress, Int32($0.count), follows ? 1 : 0)
        }
        task?.countOfBytesSent = Int64(body.count)
        restartTimeout()
    }
    /// The time without anything new, as the request has it.
    private func restartTimeout() {
        timeout?.cancel()
        let seconds = request.timeoutInterval
        guard seconds > 0, seconds < 1e7 else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self, let number = self.number else { return }
            web_system_close(number, 1000, "", 0)
            self.fail(NSURLErrorTimedOut, "The request timed out.")
        }
        timeout = item
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
    }
    override func fail(_ code: Int, _ description: String) { timeout?.cancel(); super.fail(code, description) }
    override func stopLoading() { timeout?.cancel(); super.stopLoading() }

    fileprivate func heard(_ event: Int32, code: Int32, _ data: Data) {
        guard let task, let url = request.url else { return }
        restartTimeout()
        switch event {
        case WEB_TRANSFER_HEAD:
            // The address that answered, and then the fields.
            let lines = String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
            var fields: [String: String] = [:]
            for line in lines.dropFirst() {
                guard let colon = line.firstIndex(of: ":") else { continue }
                fields[String(line[..<colon])] = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            }
            let response = HTTPURLResponse(url: URL(string: lines[0]) ?? url, statusCode: Int(code), httpVersion: "HTTP/1.1", headerFields: fields)!
            // Compressed ones are told as they came over the line, and the bytes come unpacked.
            if fields.keys.contains(where: { $0.lowercased() == "content-encoding" }) == false { task.countOfBytesExpectedToReceive = response.expectedContentLength }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        case WEB_TRANSFER_DATA:
            task.countOfBytesReceived += Int64(data.count)
            receive(data, task)
        case WEB_TRANSFER_END:
            timeout?.cancel()
            end()
            if task is URLSessionDownloadTask {
                if temporaryFile == nil { openTemporaryFile() }
                temporaryFile?.closeFile()
            } else {
                properties[.responseData] = received
            }
            client?.urlProtocolDidFinishLoading(self)
        default:
            fail(code == 1 ? NSURLErrorHTTPTooManyRedirects : NSURLErrorCannotConnectToHost, String(decoding: data, as: UTF8.self))
        }
    }
    private func receive(_ data: Data, _ task: URLSessionTask) {
        guard let session = task.session as? URLSession else { return }
        if let task = task as? URLSessionDownloadTask {
            if temporaryFile == nil { openTemporaryFile() }
            temporaryFile?.write(data)
            guard let delegate = (task.delegate ?? session.delegate) as? URLSessionDownloadDelegate else { return }
            let (written, total) = (task.countOfBytesReceived, task.countOfBytesExpectedToReceive)
            session.delegateQueue.addOperation {
                delegate.urlSession(session, downloadTask: task, didWriteData: Int64(data.count), totalBytesWritten: written, totalBytesExpectedToWrite: total)
            }
        } else if case .taskDelegate = session.behaviour(for: task) {
            client?.urlProtocol(self, didLoad: data)
        } else {
            received.append(data)
        }
    }
    private func openTemporaryFile() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).download")
        _ = FileManager.default.createFile(atPath: url.path, contents: nil)
        temporaryFile = try? FileHandle(forWritingTo: url)
        properties[.temporaryFileURL] = url
    }
}

internal final class _WebSocketURLProtocol: _NativeProtocol, Transfer, @unchecked Sendable {
    required init(task: URLSessionTask, cachedResponse: CachedURLResponse?, client: URLProtocolClient?) {
        super.init(request: task.currentRequest!, cachedResponse: nil, client: client)
        self.task = task
    }
    required init(request: URLRequest, cachedResponse: CachedURLResponse?, client: URLProtocolClient?) {
        super.init(request: request, cachedResponse: nil, client: client)
    }
    override class func canInit(with request: URLRequest) -> Bool { ["ws", "wss"].contains(request.url?.scheme?.lowercased()) }

    override func startLoading() {
        guard let url = request.url?.absoluteString else { return fail(NSURLErrorBadURL, "No address") }
        let number = Transfers.add(self)
        self.number = number
        let protocols = request.value(forHTTPHeaderField: "Sec-WebSocket-Protocol") ?? ""
        web_system_open_socket(number, url, Int32(url.utf8.count), protocols, Int32(protocols.utf8.count))
    }
    func sendWebSocketData(_ data: Data, flags: WebSocketFlags) throws {
        guard let number else { throw URLError(.networkConnectionLost) }
        if flags.contains(.close) {
            let code = data.count >= 2 ? Int32(data[data.startIndex]) << 8 | Int32(data[data.startIndex + 1]) : 1000
            data.dropFirst(2).withUnsafeBytes { web_system_close(number, code, $0.baseAddress, Int32($0.count)) }
            end()
        } else if flags.contains(.ping) {
            // The browser does its own, and tells nobody.
            throw URLError(.unsupportedURL)
        } else {
            data.withUnsafeBytes { web_system_send(number, $0.baseAddress, Int32($0.count), flags.contains(.text) ? 1 : 0) }
        }
    }
    fileprivate func heard(_ event: Int32, code: Int32, _ data: Data) {
        guard let task = task as? URLSessionWebSocketTask, let url = request.url else { return }
        switch event {
        case WEB_TRANSFER_HEAD:
            let name = String(decoding: data, as: UTF8.self)
            task.protocolPicked = name.isEmpty ? nil : name
            task.handshakeCompleted = true
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 101, httpVersion: "HTTP/1.1", headerFields: [:])!, cacheStoragePolicy: .notAllowed)
            task.connected()
        case WEB_TRANSFER_TEXT: task.appendReceivedMessage(.string(String(decoding: data, as: UTF8.self)))
        case WEB_TRANSFER_DATA: task.appendReceivedMessage(.data(data))
        case WEB_TRANSFER_END where task.handshakeCompleted:
            end()
            task.close(code: .init(rawValue: Int(code)) ?? .unsupportedData, reason: data)
            client?.urlProtocolDidFinishLoading(self)
        default: fail(NSURLErrorCannotConnectToHost, "The WebSocket was not opened")
        }
    }
}
struct WebSocketFlags: OptionSet {
    let rawValue: Int
    static let text = WebSocketFlags(rawValue: 1), binary = WebSocketFlags(rawValue: 2)
    static let close = WebSocketFlags(rawValue: 4), ping = WebSocketFlags(rawValue: 8)
}
