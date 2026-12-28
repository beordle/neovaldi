import Foundation
import XCTest

/// The web page with the app, through `tools/ui_test_page.mjs`. A UI test waits for each answer, as with Apple's.
@MainActor final class Page {
    struct Node: Decodable, Equatable {
        let node: String
        /// The `node` of what it is in.
        let container: String?
        let role, id, name, value: String
        let selected, disabled, hittable: Bool
        let x, y, w, h: Double
    }
    struct Size: Decodable { let w, h: Double }
    struct Logs: Decodable { let all, bad: [String] }
    struct Problem: Error, CustomStringConvertible { let description: String }

    static let shared = Page()

    private var commands: FileHandle?
    private var answers: FileHandle?
    private var process: Process?
    private var unread = Data()

    /// The page is at `UI_TEST_PAGE`. `UI_TEST_NODE` is Node, if it is not the one on the path.
    private func start() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let address = environment["UI_TEST_PAGE"] else { throw Problem(description: "UI_TEST_PAGE does not say where the app's page is") }
        let tool = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../tools/ui_test_page.mjs").standardized
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [environment["UI_TEST_NODE"] ?? "node", tool.path, address]
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        XCTestObservationCenter.shared.addTestObserver(LastFailure.shared)
        (self.process, commands, answers) = (process, input.fileHandleForWriting, output.fileHandleForReading)
    }

    @discardableResult
    func ask<Answer: Decodable>(_ name: String, _ given: [String: Any] = [:], as: Answer.Type = Empty.self) throws -> Answer {
        if process == nil { try start() }
        // JSONSerialization knows no CGFloat.
        let numbers = given.mapValues { ($0 as? CGFloat).map(Double.init) ?? $0 }
        var line = try JSONSerialization.data(withJSONObject: numbers.merging(["do": name]) { $1 })
        line.append(UInt8(ascii: "\n"))
        try commands!.write(contentsOf: line)
        while true {
            if let end = unread.firstIndex(of: UInt8(ascii: "\n")) {
                let answer = Data(unread[unread.startIndex..<end])
                unread = Data(unread[(end + 1)...])
                let decoded = try JSONDecoder().decode(Reply<Answer>.self, from: answer)
                if let error = decoded.error { throw Problem(description: "\(name): \(error)") }
                return try decoded.value ?? JSONDecoder().decode(Answer.self, from: Data("{}".utf8))
            }
            let more = answers!.availableData
            guard !more.isEmpty else { throw Problem(description: "The browser is gone") }
            unread.append(more)
        }
    }
    struct Empty: Decodable {}
    private struct Reply<Value: Decodable>: Decodable { let value: Value?; let error: String? }

    /// Empty while the app does not run.
    var tree: [Node] { (try? ask("tree", as: [Node].self)) ?? [] }
}

/// UI tests set `continueAfterFailure = false`: a step that failed makes the next ones meaningless. XCTest knows no such thing on
/// this system (it says `true` whatever is set), so the first failure ends the process. Run each test in one of its own.
final class LastFailure: NSObject, XCTestObservation {
    static let shared = LastFailure()
    func testCase(_ testCase: XCTestCase, didFailWithDescription description: String, inFile filePath: String?, atLine lineNumber: Int) {
        print("\(filePath ?? ""):\(lineNumber): error: \(testCase.name) : \(description)")
        testCase.add({
            let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screen.name = "Failure"
            return screen
        }())
        MainActor.assumeIsolated { print(XCUIApplication().debugDescription, XCUIApplication().problems.joined(separator: "\n"), separator: "\n") }
        exit(1)
    }
}
