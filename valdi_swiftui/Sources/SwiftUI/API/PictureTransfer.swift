import CoreTransferable
import Foundation
import UIKit

extension Image: Transferable {
    /// A picture goes and comes as the file that it is in, and one that the app has made as a PNG. A symbol is in none.
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .image) { image in
            guard let file = await image.file else { throw CocoaError(.fileReadUnsupportedScheme) }
            return file
        } importing: { data in
            guard let picture = CGImage(_file: data) else { throw CocoaError(.fileReadCorruptFile) }
            return Image(decorative: picture, scale: 1)
        }
    }
    private var file: Data? {
        let picture: CGImage? = switch content {
        case .symbol: nil
        case .picture(let picture, _, _): picture
        case .named(let name, let bundle): UIImage(named: name, in: bundle, compatibleWith: nil)?.cgImage
        case .image(let image): image.cgImage
        }
        return switch picture?._source {
        case .file(let data): data
        case .path(let path): FileManager.default.contents(atPath: path)
        case .steps, .held: picture.flatMap { UIImage(cgImage: $0).pngData() }
        case nil: nil
        }
    }
}
