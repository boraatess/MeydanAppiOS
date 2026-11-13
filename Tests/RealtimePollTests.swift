import Foundation

@main
struct RealtimePollTests {
    static func main() throws {
        let json = #"{"allowMultiple":false,"createdAt":1791154644848,"expiresAt":1791155544848,"isActive":false,"options":[{"id":0,"text":"Redis","votes":1},{"id":1,"text":"Docker","votes":0},{"id":2,"text":"Postgres","votes":0}],"question":"Sıradaki konu?"}"#
        func decode(_ source: String) throws -> RealtimePoll {
            try JSONDecoder().decode(RealtimePoll.self, from: Data(source.utf8))
        }
        let ended = try decode(json)
        precondition(ended.totalVotes == 1)
        precondition((0..<3).map { ended.percentage(at: $0) } == [100, 0, 0])
        precondition(!ended.isOpen(at: Date(timeIntervalSince1970: 0)))
        let empty = try decode(json.replacingOccurrences(of: #""votes":1"#, with: #""votes":0"#))
        precondition(empty.totalVotes == 0 && (0..<3).allSatisfy { empty.percentage(at: $0) == 0 })
        let active = try decode(json.replacingOccurrences(of: #""isActive":false"#, with: #""isActive":true"#))
        precondition(active.isOpen(at: Date(timeIntervalSince1970: 1791155544)))
        precondition(!active.isOpen(at: Date(timeIntervalSince1970: 1791155545)))
        let sparse = try decode(#"{"allowMultiple":true,"createdAt":1,"isActive":true,"options":{"8":{"id":8,"text":"B","votes":3},"2":{"id":2,"text":"A","votes":1}},"question":"Q"}"#)
        let current = try decode(#"{"allowMultiple":false,"createdAt":1793902002073,"duration":900000,"expiresAt":1793902902073,"isActive":true,"options":[{"id":0,"text":"Mavi","votes":0},{"id":1,"text":"Yeşil","votes":0},{"id":2,"text":"Sarı","votes":0},{"id":3,"text":"Kırmızı","votes":0}],"question":"Hangi Renk"}"#)
        precondition(current.question == "Hangi Renk" && current.options.count == 4)
        precondition(current.isOpen(at: Date(timeIntervalSince1970: 1793902003)))
        precondition(!current.isOpen(at: Date(timeIntervalSince1970: 1793902903)))
        precondition(sparse.options.map(\.id) == [2, 8])
        precondition(sparse.allowMultiple && sparse.totalVotes == 4)
        precondition(sparse.percentage(at: 0) == 25 && sparse.percentage(at: 1) == 75)
        precondition(sparse.percentage(at: -1) == 0 && sparse.percentage(at: 99) == 0)
        for bad in [json.replacingOccurrences(of: #""votes":1"#, with: #""votes":-1"#),
                    json.replacingOccurrences(of: #""id":1"#, with: #""id":0"#),
                    json.replacingOccurrences(of: #""votes":1"#, with: #""unknown":1"#)] {
            do { _ = try decode(bad); fatalError("Malformed result accepted") }
            catch is DecodingError { }
        }
        print("Realtime poll checks passed: zero votes, server totals, expiry, IDs, multi-select and malformed data.")
    }
}
