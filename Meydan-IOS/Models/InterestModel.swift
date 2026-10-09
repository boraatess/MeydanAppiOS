import SwiftUI

// MARK: - Model
struct Interest: Identifiable, Hashable {
    let id: String
    let name: String
    let color: Color
}

extension Interest {
    static let colorPalette: [Color] = [
        .red, .orange, .yellow, .green, .mint, .teal, .cyan, .blue, .indigo, .purple, .pink, .brown, .gray
    ]
}

struct HobbiesResponse: Decodable {
    let message: String
    let hobbies: [Hobby]

    private enum CodingKeys: String, CodingKey { case message, data, hobbies }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
        if container.contains(.data) {
            let data = try container.nestedContainer(keyedBy: CodingKeys.self, forKey: .data)
            hobbies = try data.decode([Hobby].self, forKey: .hobbies)
        } else {
            hobbies = try container.decode([Hobby].self, forKey: .hobbies)
        }
    }
}

struct Hobby: Decodable {
    let _id: String
    let name: String
    let order: Int?
}
