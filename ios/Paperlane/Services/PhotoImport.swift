import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum PhotoImport {
    static let limit = 12
    private static let maxPixels = 2200

    enum Failure: Error { case unreadable }

    /// Keep picker order. A failed page must never silently disappear from a PDF.
    static func load(_ items: [PhotosPickerItem]) async throws -> [UIImage] {
        guard (1...limit).contains(items.count) else { throw Failure.unreadable }
        var images: [UIImage] = []
        for item in items {
            try Task.checkCancellation()
            guard let data = try await item.loadTransferable(type: Data.self) else { throw Failure.unreadable }
            try Task.checkCancellation()
            images.append(try autoreleasepool { try decode(data) })
        }
        return images
    }

    /// Downsample while decoding and apply EXIF orientation before OCR or cropping.
    static func decode(_ data: Data) throws -> UIImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(
                source, CGImageSourceGetPrimaryImageIndex(source), options as CFDictionary
              ) else {
            throw Failure.unreadable
        }
        let page = UIImage(cgImage: image)
        // Let the PDF renderer embed a compact JPEG for camera photos. Leave
        // screenshots and transparent images in their lossless representation.
        if let identifier = CGImageSourceGetType(source) as String?,
           let type = UTType(identifier),
           type.conforms(to: .jpeg) || type.conforms(to: .heic),
           [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo),
           let encoded = page.jpegData(compressionQuality: 0.88),
           let compact = UIImage(data: encoded) {
            return compact
        }
        return page
    }
}
