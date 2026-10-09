import Foundation
import CoreGraphics

@main
struct RoomImageCropGeometryTests {
    static func main() {
        for image in [CGSize(width: 4000, height: 2000), CGSize(width: 2000, height: 4000), CGSize(width: 100, height: 100)] {
            for canvas in [CGSize(width: 390, height: 580), CGSize(width: 320, height: 330), CGSize(width: 900, height: 600)] {
                for ratio: CGFloat in [3 / 2, 9 / 16] {
                    let crop = RoomImageCropGeometry.cropSize(in: canvas, aspectRatio: ratio)
                    assert(abs(crop.width / crop.height - ratio) < 0.0001)
                    assert(crop.width <= canvas.width && crop.height <= canvas.height)
                    for zoom: CGFloat in [1, 2, 6] {
                        for offset in [CGSize.zero, CGSize(width: -10000, height: 10000), CGSize(width: 10000, height: -10000)] {
                            let rect = RoomImageCropGeometry.sourceRect(image: image, crop: crop, zoom: zoom, offset: offset)
                            assert(rect.minX >= -0.0001 && rect.minY >= -0.0001)
                            assert(rect.maxX <= image.width + 0.0001 && rect.maxY <= image.height + 0.0001)
                            assert(abs(rect.width / rect.height - ratio) < 0.0001)
                        }
                    }
                }
            }
        }
        let image = CGSize(width: 1000, height: 1000)
        let crop = CGSize(width: 300, height: 200)
        let centered = RoomImageCropGeometry.sourceRect(image: image, crop: crop, zoom: 1, offset: .zero)
        let dragged = RoomImageCropGeometry.sourceRect(image: image, crop: crop, zoom: 1, offset: CGSize(width: 0, height: 30))
        assert(abs(centered.midY - 500) < 0.0001)
        assert(dragged.minY < centered.minY)
        print("Room crop geometry tests passed")
    }
}
