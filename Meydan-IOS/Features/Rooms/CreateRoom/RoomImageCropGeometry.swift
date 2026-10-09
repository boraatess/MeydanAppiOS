import Foundation
import CoreGraphics

/// Coordinates shared by the crop preview and the exported image.
enum RoomImageCropGeometry {
    static func cropSize(in canvas: CGSize, aspectRatio: CGFloat) -> CGSize {
        let width = max(1, canvas.width - 48)
        let height = max(1, canvas.height - 24)
        let fittedWidth = min(width, height * aspectRatio)
        return CGSize(width: fittedWidth, height: fittedWidth / aspectRatio)
    }

    static func imageScale(image: CGSize, crop: CGSize, zoom: CGFloat) -> CGFloat {
        max(crop.width / image.width, crop.height / image.height) * max(1, zoom)
    }

    static func constrainedOffset(_ offset: CGSize, image: CGSize, crop: CGSize, zoom: CGFloat) -> CGSize {
        let scale = imageScale(image: image, crop: crop, zoom: zoom)
        let x = max(0, (image.width * scale - crop.width) / 2)
        let y = max(0, (image.height * scale - crop.height) / 2)
        return CGSize(width: min(max(offset.width, -x), x), height: min(max(offset.height, -y), y))
    }

    static func sourceRect(image: CGSize, crop: CGSize, zoom: CGFloat, offset: CGSize) -> CGRect {
        let scale = imageScale(image: image, crop: crop, zoom: zoom)
        let offset = constrainedOffset(offset, image: image, crop: crop, zoom: zoom)
        let size = CGSize(width: crop.width / scale, height: crop.height / scale)
        let centerX: CGFloat = (image.width - size.width) / 2
        let centerY: CGFloat = (image.height - size.height) / 2
        let origin = CGPoint(x: centerX - offset.width / scale, y: centerY - offset.height / scale)
        return CGRect(origin: origin, size: size)
    }
}
