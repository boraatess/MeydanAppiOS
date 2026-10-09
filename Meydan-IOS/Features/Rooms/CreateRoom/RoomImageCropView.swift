import SwiftUI

struct RoomCropSource: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct RoomImageCrops {
    let landscape: UIImage
    let portrait: UIImage
}

/// Both crops use the original photo, so the second step retains all its detail.
struct RoomImageCropView: View {
    let image: UIImage
    let onCancel: () -> Void
    let onComplete: (RoomImageCrops) -> Void

    @State private var isPortrait = false
    @State private var landscapeTransform = CropTransform()
    @State private var portraitTransform = CropTransform()
    @State private var landscape: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GeometryReader { proxy in
                    let crop = RoomImageCropGeometry.cropSize(in: proxy.size, aspectRatio: isPortrait ? 9 / 16 : 3 / 2)
                    CropCanvas(image: image, crop: crop,
                               transform: isPortrait ? $portraitTransform : $landscapeTransform)
                        .id(isPortrait)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .overlay {
                            Color.clear
                                .preference(key: CropSizeKey.self, value: crop)
                                .allowsHitTesting(false)
                        }
                }
                .onPreferenceChange(CropSizeKey.self) { cropSize = $0 }
                .clipped()
                cropButton
            }
            .foregroundColor(.white)
            .background(Color.black.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        if isPortrait { isPortrait = false } else { onCancel() }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(isPortrait ? "Yatay kırpmaya dön" : "Kırpmayı iptal et")
                }
                ToolbarItem(placement: .principal) {
                    Text("Görseli Kırp")
                        .font(.manrope(.semiBold, size: 18))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
    }

    private var cropButton: some View {
        Button {
            let transform = isPortrait ? portraitTransform : landscapeTransform
            let cropped = export(crop: cropSize, transform: transform)
            if isPortrait, let landscape {
                onComplete(RoomImageCrops(landscape: landscape, portrait: cropped))
            } else {
                landscape = cropped
                isPortrait = true
            }
        } label: {
            Text(isPortrait ? "Kırp" : "İleri")
                .font(.manrope(.bold, size: 17))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color(hex: "#FF5C5C"), in: RoundedRectangle(cornerRadius: 16))
        }
        .disabled(cropSize.width <= 0)
        .padding(.horizontal, 32)
        .padding(.vertical, 20)
    }

    @State private var cropSize: CGSize = .zero

    private func export(crop: CGSize, transform: CropTransform) -> UIImage {
        let rect = RoomImageCropGeometry.sourceRect(image: image.size, crop: crop,
                                                    zoom: transform.zoom, offset: transform.offset)
        let scale = min(image.scale, 1600 / max(rect.width, rect.height))
        let size = CGSize(width: rect.width * scale, height: rect.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(x: -rect.minX * scale, y: -rect.minY * scale,
                                  width: image.size.width * scale, height: image.size.height * scale))
        }
    }
}

private struct CropTransform {
    var zoom: CGFloat = 1
    var offset: CGSize = .zero
}

private struct CropSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

private struct CropCanvas: View {
    let image: UIImage
    let crop: CGSize
    @Binding var transform: CropTransform
    @GestureState private var drag: CGSize = .zero
    @GestureState private var magnification: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            let zoom = min(max(transform.zoom * magnification, 1), 6)
            let offset = RoomImageCropGeometry.constrainedOffset(
                CGSize(width: transform.offset.width + drag.width, height: transform.offset.height + drag.height),
                image: image.size, crop: crop, zoom: zoom)
            let scale = RoomImageCropGeometry.imageScale(image: image.size, crop: crop, zoom: zoom)
            let frame = CGRect(x: (proxy.size.width - crop.width) / 2,
                               y: (proxy.size.height - crop.height) / 2,
                               width: crop.width, height: crop.height)
            ZStack {
                Color.black
                Image(uiImage: image)
                    .resizable()
                    .frame(width: image.size.width * scale, height: image.size.height * scale)
                    .position(x: proxy.size.width / 2 + offset.width, y: proxy.size.height / 2 + offset.height)
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: proxy.size))
                    path.addRect(frame)
                }
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
                CropGrid(frame: frame)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(DragGesture()
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { value in
                    transform.offset = RoomImageCropGeometry.constrainedOffset(
                        CGSize(width: transform.offset.width + value.translation.width,
                               height: transform.offset.height + value.translation.height),
                        image: image.size, crop: crop, zoom: transform.zoom)
                }
                .simultaneously(with: MagnificationGesture()
                    .updating($magnification) { value, state, _ in state = value }
                    .onEnded { value in
                        transform.zoom = min(max(transform.zoom * value, 1), 6)
                        transform.offset = RoomImageCropGeometry.constrainedOffset(
                            transform.offset, image: image.size, crop: crop, zoom: transform.zoom)
                    }))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Görsel kırpma alanı")
            .accessibilityHint("Görseli sürükleyerek konumlandırın, iki parmakla yakınlaştırın.")
            .accessibilityAdjustableAction { direction in
                transform.zoom = min(max(transform.zoom + (direction == .increment ? 0.25 : -0.25), 1), 6)
                transform.offset = RoomImageCropGeometry.constrainedOffset(
                    transform.offset, image: image.size, crop: crop, zoom: transform.zoom)
            }
        }
    }
}

private struct CropGrid: View {
    let frame: CGRect
    var body: some View {
        ZStack {
            Path { path in
                path.addRect(frame)
                for index in 1...2 {
                    let fraction = CGFloat(index) / 3
                    path.move(to: CGPoint(x: frame.minX + frame.width * fraction, y: frame.minY))
                    path.addLine(to: CGPoint(x: frame.minX + frame.width * fraction, y: frame.maxY))
                    path.move(to: CGPoint(x: frame.minX, y: frame.minY + frame.height * fraction))
                    path.addLine(to: CGPoint(x: frame.maxX, y: frame.minY + frame.height * fraction))
                }
            }
            .stroke(Color.white.opacity(0.5), lineWidth: 1)
            Path { path in
                for x in [frame.minX, frame.maxX] {
                    for y in [frame.minY, frame.maxY] {
                        let dx: CGFloat = x == frame.minX ? 9 : -9
                        let dy: CGFloat = y == frame.minY ? 9 : -9
                        path.move(to: CGPoint(x: x + dx, y: y))
                        path.addLine(to: CGPoint(x: x, y: y))
                        path.addLine(to: CGPoint(x: x, y: y + dy))
                    }
                }
            }
            .stroke(.white, lineWidth: 2)
        }
        .allowsHitTesting(false)
    }
}
