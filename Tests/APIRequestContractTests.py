"""Compile actual request structs and compare encoded JSON with Postman examples.
No credentials, network requests or writes to accounts. Requires macOS Swift tools.
"""
import json
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
examples = json.loads((ROOT / 'Tests/Fixtures/postman-v1-requests.json').read_text())
# Models often share a file with UI/response types; extract their complete declarations.
cases = [
 ('POST','/auth/register','RegisterRequest(fullName: "Test", username: "test", email: "test@example.com", password: "test", birthday: "2000-01-01")'),
 ('POST','/auth/confirm-mail','ConfirmMailRequest(email: "test@example.com", code: 1234)'),
 ('POST','/auth/resend-otp','ResendConfirmMailRequest(email: "test@example.com")'),
 ('POST','/auth/login','LoginRequest(identifier: "test", password: "test", fcmToken: "test")'),
 ('POST','/auth/social-login','SocialLoginRequest(idToken: "test", provider: "apple", fcmToken: "test", fullName: "Test")'),
 ('POST','/auth/forgot-password','ForgotPasswordRequest(email: "test@example.com")'),
 ('POST','/auth/verify-reset-code','VerifyResetCodeRequest(email: "test@example.com", code: "0123")'),
 ('POST','/auth/reset-password','ResetPasswordRequest(resetToken: "test", newPassword: "test")'),
 ('DELETE','/user/delete-account','DisableAccountRequest(ticket: "test")'),
 ('POST','/user/disable-account','DisableAccountRequest(ticket: "test")'),
 ('PATCH','/user/update','UpdateProfileRequest(username: nil, fullName: "Test", bio: "Test", avatar: nil, birthday: "2000-01-01")'),
 ('POST','/user/check-password','CheckPasswordRequest(password: "test")'),
 ('POST','/user/set-password','SetPasswordRequest(ticket: "test", newPass: "test", confirmPassword: "test")'),
 ('PUT','/user/set-hobbies','SetHobbiesRequest(hobbies: ["test"])'),
 ('POST','/support','SupportRequest(subject: "test", message: "test", images: ["https://example.com/image.jpg"])'),
 ('POST','/report','SendReportRequest(targetType: "User", targetId: "test", reason: "test", description: "test")'),
 ('POST','/notifications/subscribe','FCMSubscribeRequest(fcmToken: "test")'),
 ('PATCH','/notifications/mark-read','FCMSubscribeRequest(fcmToken: "test")'),
 ('POST','/rooms','CreateRoomRequest(title: "test", category: "test", date: "2026-10-08T12:00:00Z", coverImage: "portrait", croppedCoverImage: "landscape")'),
 ('PUT','/rooms/:id','UpdateRoomRequest(title: "test", category: "test", date: "2026-10-08T12:00:00Z", coverImage: "portrait", croppedCoverImage: "landscape")'),
 ('POST','/rooms/viewers/join','RoomViewersMutationRequest(roomId: "test")'),
 ('POST','/rooms/viewers/leave','RoomViewersMutationRequest(roomId: "test")'),
 ('POST','/rooms/ban','BanRoomUserRequest(roomId: "test", userIdToBan: "test")'),
 ('POST','/rooms/polls','CreatePollRequest(roomId: "test", question: "test", options: ["test"], thisMultiple: false)'),
 ('POST','/rooms/polls/vote','VotePollRequest(roomId: "test", optionIds: [0])'),
 ('POST','/rooms/invite','RoomInviteRequest(roomId: "test", targetUserId: "test")'),
 ('POST','/rooms/mention','RoomMentionNotificationRequest(roomId: "test", targetUserId: "test", messagePreview: "test")'),
]
sources = [p.read_text() for p in (ROOT / 'Meydan-IOS').rglob('*.swift')]
def declaration(name):
    start = f'struct {name}:'
    candidates = [s for s in sources if start in s]
    assert len(candidates) == 1, name
    source = candidates[0]
    begin = source.index(start)
    brace = source.index('{', begin)
    depth = 1
    end = brace + 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[begin:end]
names = {expr.split('(')[0] for _, _, expr in cases} | {'UpdateBirthDateRequest', 'CheckPasswordResponse'}
code = 'import Foundation\n' + '\n'.join(declaration(n) for n in sorted(names))
code += '\nfunc emit<T: Encodable>(_ value: T) throws { print(String(data: try JSONEncoder().encode(value), encoding: .utf8)!) }\n'
code += '\n'.join('try emit(' + expr + ')' for _, _, expr in cases)
code += '\ntry emit(UpdateBirthDateRequest(birthday: "2000-01-01"))\n'
code += '''
for json in [#"{"ticket":"permit"}"#, #"{"data":{"ticket":"permit"},"success":true}"#] {
    let response = try JSONDecoder().decode(CheckPasswordResponse.self, from: Data(json.utf8))
    precondition(response.isValid && response.ticket == "permit")
}
for json in [#"{"success":true}"#, #"{"ticket":"permit","success":false}"#] {
    let response = try JSONDecoder().decode(CheckPasswordResponse.self, from: Data(json.utf8))
    precondition(!response.isValid)
}
'''
with tempfile.TemporaryDirectory(prefix='meydan-contract-') as temp:
    path = pathlib.Path(temp)
    (path / 'main.swift').write_text(code)
    subprocess.run(['swiftc', '-module-cache-path', '/tmp/meydan-swift-cache', str(path / 'main.swift'), '-o', str(path / 'tests')], check=True)
    outputs = subprocess.check_output([str(path / 'tests')], text=True).splitlines()
def shape(value):
    if isinstance(value, bool): return 'boolean'
    if isinstance(value, str): return 'string'
    if isinstance(value, int): return 'number'
    if isinstance(value, list): return [shape(value[0])] if value else []
    return {k: shape(v) for k, v in value.items()}
for (method, path, _), output in zip(cases, outputs):
    actual = shape(json.loads(output))
    expected = [row['body'] for row in examples if row['method'] == method and row['path'] == path]
    assert actual in expected, (method, path, actual, expected)
assert json.loads(outputs[-1]) == {'birthday': '2000-01-01'}
print(f'{len(cases)} request bodies match Postman keys and value types; birthday patch verified.')
