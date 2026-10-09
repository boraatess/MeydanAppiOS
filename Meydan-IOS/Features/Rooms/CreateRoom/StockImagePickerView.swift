import SwiftUI

private struct StockImageOption: Identifiable {
    let assetName: String
    let title: String
    var id: String { assetName }

    static let all: [StockImageOption] = [
        .init(assetName: "dizi", title: "dizi"),
        .init(assetName: "film", title: "film"),
        .init(assetName: "spor", title: "spor"),
        .init(assetName: "yarışma", title: "yarışma"),
        .init(assetName: "haber", title: "haber"),
        .init(assetName: "magazin", title: "magazin"),
        .init(assetName: "belgesel", title: "belgesel"),
        .init(assetName: "diger", title: "diğer")
    ]
}

struct StockImagePickerView: View {
    let onSelect: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID: String?
    @State private var errorMessage: String?

    var body: some View {
        GeometryReader { geometry in
            let panelHeight = min(geometry.size.height - 32, 690)
            ZStack {
                Color(hex: "#0C0C0C").ignoresSafeArea()
                VStack(spacing: 16) {
                    Text("Stok Görseller")
                        .font(.manrope(.semiBold, size: 18))
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .trailing) {
                            Button { dismiss() } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .medium))
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Stok görselleri kapat")
                        }

                    ScrollView(showsIndicators: false) {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                            ForEach(StockImageOption.all) { option in
                                tile(option)
                            }
                        }
                        .padding(1)
                    }
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.manrope(.medium, size: 13))
                            .foregroundColor(Color(hex: "#FF5C5C"))
                    }
                    Button {
                        guard let selectedID, let image = UIImage(named: selectedID) else {
                            errorMessage = "Görsel açılamadı. Lütfen başka bir görsel seçin."
                            return
                        }
                        onSelect(image)
                        dismiss()
                    } label: {
                        Text("Görseli Seç")
                            .font(.manrope(.semiBold, size: 18))
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(selectedID == nil ? Color(hex: "#363636") : Color(hex: "#FF5C5C"),
                                        in: RoundedRectangle(cornerRadius: 18))
                    }
                    .disabled(selectedID == nil)
                }
                .padding(14)
                .frame(maxWidth: 390)
                .frame(height: max(240, panelHeight))
                .background(Color(hex: "#1C1C1C"), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.1), lineWidth: 1))
                .padding(.horizontal, 28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundColor(.white)
        .buttonStyle(.plain)
        .preferredColorScheme(.dark)
    }

    private func tile(_ option: StockImageOption) -> some View {
        let isSelected = selectedID == option.id
        return Button {
            selectedID = option.id
            errorMessage = nil
        } label: {
            Color.clear
                .aspectRatio(1.45, contentMode: .fit)
                .overlay {
                    GeometryReader { geometry in
                        Image(option.assetName)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                    }
                }
                .overlay {
                    LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .bottomLeading) {
                    Text(option.title)
                        .font(.manrope(.semiBold, size: 14))
                        .padding(10)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20)
                    .stroke(isSelected ? Color(hex: "#FF5C5C") : .clear, lineWidth: 1.5))
        }
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
