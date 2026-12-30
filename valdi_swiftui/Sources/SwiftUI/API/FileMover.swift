import Foundation
import HostServices

extension View {
    /// The user says where a file of the app's goes. It is no longer where it was then, but where the result says: an app on a web page cannot open the place that
    /// the user chose, so it gets the file as it was moved, until it is closed. A browser that does not let a page save by itself gives the file as a download.
    nonisolated public func fileMover(isPresented: Binding<Bool>, file: URL?, onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
        fileMover(isPresented: isPresented, file: file, onCompletion: onCompletion, onCancellation: {})
    }
    nonisolated public func fileMover(isPresented: Binding<Bool>, file: URL?, onCompletion: @escaping (Result<URL, any Error>) -> Void, onCancellation: @escaping () -> Void) -> some View {
        fileMover(isPresented: isPresented, files: file.map { [$0] } ?? [], onCompletion: { onCompletion($0.map { $0[0] }) }, onCancellation: onCancellation)
    }
    nonisolated public func fileMover<C: Collection>(isPresented: Binding<Bool>, files: C, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View where C.Element == URL {
        fileMover(isPresented: isPresented, files: files, onCompletion: onCompletion, onCancellation: {})
    }
    nonisolated public func fileMover<C: Collection>(isPresented: Binding<Bool>, files: C, onCompletion: @escaping (Result<[URL], any Error>) -> Void,
                                                     onCancellation: @escaping () -> Void) -> some View where C.Element == URL {
        let files = Array(files)
        return modifier(Asking(isPresented: isPresented) { _ in
            guard !files.isEmpty else { return }
            func finish(_ result: Result<[URL], any Error>) {
                isPresented.wrappedValue = false
                onCompletion(result)
            }
            // Before the user is asked: nothing can come of one that is not there.
            if let missing = files.first(where: { !FileManager.default.isReadableFile(atPath: $0.path) }) { return finish(.failure(CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: missing.path]))) }
            HostServices.call("files.move", ["paths": files.map(\.path)]) { answer in
                switch answer {
                case .failure(let failure): finish(.failure(failure))
                case .success(let answer):
                    guard (try? answer.read(Bool.self)) == true else {
                        isPresented.wrappedValue = false
                        return onCancellation()
                    }
                    finish(Result {
                        try files.map { file in
                            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                            let moved = folder.appendingPathComponent(file.lastPathComponent)
                            try FileManager.default.moveItem(at: file, to: moved)
                            return moved
                        }
                    })
                }
            }
        })
    }
}
