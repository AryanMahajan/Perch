import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Converts images and PDFs. Always writes new files and never changes the original.
nonisolated enum FileConverter {
    enum Format: String, CaseIterable, Sendable {
        case png = "PNG", jpeg = "JPEG", heic = "HEIC", pdf = "PDF"

        var type: UTType {
            switch self {
            case .png: .png
            case .jpeg: .jpeg
            case .heic: .heic
            case .pdf: .pdf
            }
        }
        var fileExtension: String { self == .jpeg ? "jpg" : rawValue.lowercased() }
    }

    enum Failure: Error { case unreadable, couldNotWrite }

    private static let maxPagePixels: CGFloat = 8000

    /// Formats this file can become. Empty if it can't be converted.
    static func formats(for url: URL) -> [Format] {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return [] }
        if type.conforms(to: .pdf) { return [.png, .jpeg] }
        guard type.conforms(to: .image), !type.conforms(to: .svg) else { return [] }
        return Format.allCases.filter { !type.conforms(to: $0.type) }
    }

    /// Saves next to the original, or in Downloads if that folder is read-only. A PDF gives one image per page.
    @concurrent static func convert(_ url: URL, to format: Format) async throws -> [URL] {
        var folder = url.deletingLastPathComponent()
        if !FileManager.default.isWritableFile(atPath: folder.path) { folder = .downloadsDirectory }
        let name = url.deletingPathExtension().lastPathComponent

        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true {
            return try convertPDF(url, to: format, folder: folder, name: name)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = uprightImage(source) else { throw Failure.unreadable }
        let destination = unusedURL(folder: folder, name: name, fileExtension: format.fileExtension)
        if format == .pdf {
            try writePDF(image, to: destination)
        } else {
            try write(image, to: destination, format: format)
        }
        return [destination]
    }

    /// Full size, with the camera's rotation applied to the pixels.
    private static func uprightImage(_ source: CGImageSource) -> CGImage? {
        guard let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, let height = info[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
        ] as CFDictionary)
    }

    private static func write(_ image: CGImage, to url: URL, format: Format) throws {
        // JPEG has no transparency. Without a white background, clear areas would turn black.
        let hasAlpha = ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let image = format == .jpeg && hasAlpha ? try onWhite(width: image.width, height: image.height) {
            $0.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        } : image
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, format.type.identifier as CFString, 1, nil) else { throw Failure.couldNotWrite }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Failure.couldNotWrite }
    }

    private static func writePDF(_ image: CGImage, to url: URL) throws {
        var box = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { throw Failure.couldNotWrite }
        context.beginPDFPage(nil)
        context.draw(image, in: box)
        context.endPDFPage()
        context.closePDF()
    }

    private static func convertPDF(_ url: URL, to format: Format, folder: URL, name: String) throws -> [URL] {
        guard let document = CGPDFDocument(url as CFURL), document.isUnlocked, document.numberOfPages > 0 else { throw Failure.unreadable }
        return try (1...document.numberOfPages).map { number in
            guard let page = document.page(at: number) else { throw Failure.unreadable }
            let box = page.getBoxRect(.cropBox)
            let isSideways = page.rotationAngle % 180 != 0
            let size = isSideways ? CGSize(width: box.height, height: box.width) : box.size
            guard size.width > 0, size.height > 0 else { throw Failure.unreadable }
            // Twice the PDF's own size is sharp on a Retina screen.
            let scale = min(2, maxPagePixels / max(size.width, size.height))
            let image = try onWhite(width: Int(size.width * scale), height: Int(size.height * scale)) { context in
                context.scaleBy(x: scale, y: scale)
                context.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true))
                context.drawPDFPage(page)
            }
            let pageName = document.numberOfPages == 1 ? name : "\(name) page \(number)"
            let destination = unusedURL(folder: folder, name: pageName, fileExtension: format.fileExtension)
            try write(image, to: destination, format: format)
            return destination
        }
    }

    private static func onWhite(width: Int, height: Int, draw: (CGContext) -> Void) throws -> CGImage {
        guard let context = CGContext(data: nil, width: max(width, 1), height: max(height, 1), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Failure.couldNotWrite }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        draw(context)
        guard let image = context.makeImage() else { throw Failure.couldNotWrite }
        return image
    }

    /// Never overwrites: adds a number if the name is taken.
    private static func unusedURL(folder: URL, name: String, fileExtension: String) -> URL {
        var url = folder.appending(path: "\(name).\(fileExtension)")
        var number = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appending(path: "\(name) \(number).\(fileExtension)")
            number += 1
        }
        return url
    }
}
