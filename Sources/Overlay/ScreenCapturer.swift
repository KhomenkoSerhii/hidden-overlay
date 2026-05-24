import AppKit
import ScreenCaptureKit

final class ScreenCapturer {
    func capture(selectionRect: CGRect?, screenFrame: CGRect, scaleFactor: CGFloat) async -> Data? {
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            return nil
        }
        try? await Task.sleep(nanoseconds: 80_000_000) // wait for window hide animation
        return await captureAsJPEG(selectionRect: selectionRect, screenFrame: screenFrame, scaleFactor: scaleFactor)
    }

    private func captureAsJPEG(selectionRect: CGRect?, screenFrame: CGRect, scaleFactor: CGFloat) async -> Data? {
        if #available(macOS 14.0, *) {
            if let data = await captureWithScreenCaptureKit(
                selectionRect: selectionRect,
                screenFrame: screenFrame,
                scaleFactor: scaleFactor
            ) {
                return data
            }
        }
        return captureWithLegacyAPI(selectionRect: selectionRect, screenFrame: screenFrame, scaleFactor: scaleFactor)
    }

    @available(macOS 14.0, *)
    private func captureWithScreenCaptureKit(
        selectionRect: CGRect?,
        screenFrame: CGRect,
        scaleFactor: CGFloat
    ) async -> Data? {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)

            let displayID = displayID(for: screenFrame)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                print("Screen capture: no matching display found")
                return nil
            }

            let excludedApps = content.applications.filter {
                $0.processID == ProcessInfo.processInfo.processIdentifier
            }

            let filter = SCContentFilter(
                display: display,
                excludingApplications: excludedApps,
                exceptingWindows: []
            )

            let config = SCStreamConfiguration()
            config.pixelFormat = kCVPixelFormatType_32BGRA
            config.showsCursor = false

            if let rect = selectionRect, rect.width > 10, rect.height > 10 {
                // sourceRect is top-left origin, matching SwiftUI overlay coordinates
                config.sourceRect = rect
                config.width = Int(rect.width * scaleFactor)
                config.height = Int(rect.height * scaleFactor)
            } else {
                let pixelScale = CGFloat(filter.pointPixelScale)
                config.width = Int(filter.contentRect.width * pixelScale)
                config.height = Int(filter.contentRect.height * pixelScale)
            }

            let cgImage = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )

            let bitmap = scaledBitmap(from: cgImage, maxDimension: 1920)
            return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
        } catch {
            print("ScreenCaptureKit failed: \(error)")
            return nil
        }
    }

    private func captureWithLegacyAPI(
        selectionRect: CGRect?,
        screenFrame: CGRect,
        scaleFactor: CGFloat
    ) -> Data? {
        guard let cgImage = CGWindowListCreateImage(
            screenFrame,
            .optionOnScreenOnly,
            kCGNullWindowID,
            [.bestResolution, .boundsIgnoreFraming]
        ) else { return nil }

        let source: CGImage
        if let rect = selectionRect, rect.width > 10, rect.height > 10 {
            let scaleX = CGFloat(cgImage.width) / screenFrame.width
            let scaleY = CGFloat(cgImage.height) / screenFrame.height
            // CGImage cropping uses bottom-left origin; SwiftUI selection uses top-left
            let cropRect = CGRect(
                x: rect.minX * scaleX,
                y: CGFloat(cgImage.height) - (rect.maxY * scaleY),
                width: rect.width * scaleX,
                height: rect.height * scaleY
            )
            source = cgImage.cropping(to: cropRect) ?? cgImage
        } else {
            source = cgImage
        }

        let bitmap = scaledBitmap(from: source, maxDimension: 1920)
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }

    private func displayID(for screenFrame: CGRect) -> CGDirectDisplayID {
        if let screen = NSScreen.screens.first(where: { $0.frame == screenFrame }),
           let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
            return id
        }
        if let main = NSScreen.main,
           let id = main.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
            return id
        }
        return CGMainDisplayID()
    }

    private func scaledBitmap(from cgImage: CGImage, maxDimension: Int) -> NSBitmapImageRep {
        let w = cgImage.width
        let h = cgImage.height
        let scale = min(1.0, Double(maxDimension) / Double(max(w, h)))
        let targetW = max(1, Int(Double(w) * scale))
        let targetH = max(1, Int(Double(h) * scale))

        if targetW == w && targetH == h {
            return NSBitmapImageRep(cgImage: cgImage)
        }

        guard let context = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSBitmapImageRep(cgImage: cgImage)
        }

        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))

        guard let scaled = context.makeImage() else {
            return NSBitmapImageRep(cgImage: cgImage)
        }
        return NSBitmapImageRep(cgImage: scaled)
    }
}
