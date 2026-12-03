import SwiftUI

private enum BioTextMeasure: Hashable {
    case collapsed
    case full
}

private struct BioTextHeightsKey: PreferenceKey {
    static let defaultValue: [BioTextMeasure: CGFloat] = [:]

    static func reduce(
        value: inout [BioTextMeasure: CGFloat],
        nextValue: () -> [BioTextMeasure: CGFloat]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct ExpandableBioView: View {
    let text: String
    let font: Font
    let foregroundColor: Color

    @State private var isExpanded = false
    @State private var shouldShowMore = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
                .font(font)
                .foregroundColor(foregroundColor)
                .multilineTextAlignment(.leading)
                .lineSpacing(2)
                .lineLimit(isExpanded ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(measuredText(lineLimit: 3, measure: .collapsed))
                .overlay(alignment: .topLeading) {
                    measuredText(lineLimit: nil, measure: .full)
                }

            if shouldShowMore {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Text(isExpanded ? "Daha az göster" : "Daha fazla göster")
                        .font(.manrope(.medium, size: 13))
                        .foregroundColor(.branding)
                }
                .buttonStyle(.plain)
            }
        }
        .onPreferenceChange(BioTextHeightsKey.self) { heights in
            guard let collapsedHeight = heights[.collapsed], let fullHeight = heights[.full] else { return }
            shouldShowMore = fullHeight > collapsedHeight + 1
        }
    }

    private func measuredText(lineLimit: Int?, measure: BioTextMeasure) -> some View {
        Text(text)
            .font(font)
            .lineSpacing(2)
            .lineLimit(lineLimit)
            .fixedSize(horizontal: false, vertical: true)
            .hidden()
            .accessibilityHidden(true)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: BioTextHeightsKey.self,
                        value: [measure: geometry.size.height]
                    )
                }
            }
    }
}
