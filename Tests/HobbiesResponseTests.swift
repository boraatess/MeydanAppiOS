import Foundation

@main
struct HobbiesResponseTests {
    static func main() throws {
        let decoder = JSONDecoder()
        let response = try decoder.decode(HobbiesResponse.self, from: Data(#"{"success":true,"message":"Hobiler listelendi.","data":{"hobbies":[{"_id":"hobby-1","name":"yerli dizi","order":1},{"_id":"hobby-2","name":"spor","order":5}]}}"#.utf8))
        precondition(response.hobbies.count == 2)
        precondition(response.hobbies[0]._id == "hobby-1" && response.hobbies[0].name == "yerli dizi")
        precondition(response.hobbies[0].order == 1 && response.hobbies[1].order == 5)
        let legacy = try decoder.decode(HobbiesResponse.self, from: Data(#"{"message":"OK","hobbies":[{"_id":"old","name":"spor"}]}"#.utf8))
        precondition(legacy.hobbies[0].order == nil)
        let empty = try decoder.decode(HobbiesResponse.self, from: Data(#"{"data":{"hobbies":[]}}"#.utf8))
        precondition(empty.hobbies.isEmpty)
        do {
            _ = try decoder.decode(HobbiesResponse.self, from: Data(#"{"data":{}}"#.utf8))
            fatalError("Missing list must not be treated as empty")
        } catch is DecodingError { }
        print("Hobbies response checks passed.")
    }
}
