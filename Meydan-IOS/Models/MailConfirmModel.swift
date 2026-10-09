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
