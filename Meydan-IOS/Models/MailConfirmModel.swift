struct ConfirmMailRequest: Encodable {
    let email: String
    let code: Int
}

struct ConfirmMailResponse: Decodable {
    let status: String?
    let success: Bool?
    let message: String?

    var isSuccess: Bool { success ?? (status?.lowercased() == "ok") }
}

struct ResendConfirmMailRequest: Encodable {
    let email: String
}

struct ResendConfirmMailResponse: Decodable {
    let success: Bool?
    let status: String?
    let message: String?

    var isSuccess: Bool {
        success ?? (status?.lowercased() == "ok" || status?.lowercased() == "success")
    }
}
