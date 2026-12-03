import Foundation

struct RealtimePoll: Decodable {
    struct Option: Decodable {
        let id: Int
        let text: String
        let votes: Int
    }

    let question: String
    let options: [Option]
    let allowMultiple: Bool
    let isActive: Bool
    let createdAt: Double
    let expiresAt: Double?

    private enum CodingKeys: String, CodingKey {
        case question, options, allowMultiple, isActive, createdAt, expiresAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        question = try container.decode(String.self, forKey: .question)
        allowMultiple = try container.decode(Bool.self, forKey: .allowMultiple)
        isActive = try container.decode(Bool.self, forKey: .isActive)
        createdAt = try container.decode(Double.self, forKey: .createdAt)
        expiresAt = try container.decodeIfPresent(Double.self, forKey: .expiresAt)
        // RTDB can return a numeric-key object instead of an array for sparse keys.
        let decoded: [Option]
        if let array = try? container.decode([Option].self, forKey: .options) {
            decoded = array
        } else {
            decoded = Array(try container.decode([String: Option].self, forKey: .options).values)
        }
        guard decoded.count >= 2,
              Set(decoded.map(\.id)).count == decoded.count,
              decoded.allSatisfy({ $0.id >= 0 && $0.votes >= 0 }) else {
            throw DecodingError.dataCorruptedError(forKey: .options, in: container, debugDescription: "Invalid poll options")
        }
        options = decoded.sorted { $0.id < $1.id }
    }

    var totalVotes: Int { options.reduce(0) { $0 + $1.votes } }

    func percentage(at index: Int) -> Int {
        guard options.indices.contains(index), totalVotes > 0 else { return 0 }
        let exactPercentages = options.map { Double($0.votes) / Double(totalVotes) * 100 }
        var roundedPercentages = exactPercentages.map { Int($0.rounded(.down)) }
        let remainingPoints = 100 - roundedPercentages.reduce(0, +)
        let remainderOrder = exactPercentages.indices.sorted {
            let leftRemainder = exactPercentages[$0] - Double(roundedPercentages[$0])
            let rightRemainder = exactPercentages[$1] - Double(roundedPercentages[$1])
            return leftRemainder == rightRemainder ? $0 < $1 : leftRemainder > rightRemainder
        }
        for optionIndex in remainderOrder.prefix(remainingPoints) {
            roundedPercentages[optionIndex] += 1
        }
        return roundedPercentages[index]
    }

    func isOpen(at date: Date = Date()) -> Bool {
        isActive && (expiresAt.map { date.timeIntervalSince1970 * 1000 < $0 } ?? true)
    }
}
