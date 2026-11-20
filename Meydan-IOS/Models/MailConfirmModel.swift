struct ConfirmMailRequest: Encodable {
    let email: String
    let code: Int
}

struct ConfirmMailResponse: Decodable {
    let status: String?
    let success: Bool?
    let message: String?

    var isSuccess: Bool {
        success ?? ["ok", "success", "verified", "confirmed"].contains(status?.lowercased() ?? "")
    }

    private enum CodingKeys: String, CodingKey { case status, success, message, data }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let data = try? container.decode(ConfirmMailResponsePayload.self, forKey: .data)
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? data?.status
        success = try container.decodeIfPresent(Bool.self, forKey: .success) ?? data?.success
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? data?.message
    }
}

private struct ConfirmMailResponsePayload: Decodable {
    let status: String?
    let success: Bool?
    let message: String?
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
