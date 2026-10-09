"""Validate service URL/method pairs against the published Postman routing snapshot.
Does not send requests or expose credentials. Run: python3 Tests/APIRoutingTests.py
"""
import json
import pathlib
import plistlib
import re

root = pathlib.Path(__file__).resolve().parents[1]
contract = json.loads((root / 'Tests/Fixtures/postman-v1-routes.json').read_text())
with (root / 'Meydan-IOS/Core/Config/Config.plist').open('rb') as source:
    assert plistlib.load(source)['APIBaseURL'] == contract['baseURL']
routes = {(r['method'], r['path']) for r in contract['routes']}
# Explicitly unresolved, not silently accepted as v1-compatible.
pending = {
    ('AuthService', 'updateEmail'), ('AuthService', 'requestEmailUpdate'),
    ('AuthService', 'verifyEmailUpdate'), ('UserService', 'updateEmail'),
    ('UserService', 'fetchUserShareURL'),
    ('RoomService', 'scheduleRoomClosure'), ('RoomService', 'checkRoomAccess'),
    ('RoomService', 'fetchRoomShareURL'), ('RoomService', 'fetchRoomViewers'),
    ('NotificationService', 'markAsRead'),
}
checked = 0
seen_pending = set()
for file in (root / 'Meydan-IOS/Services').glob('*.swift'):
    text = file.read_text()
    class_start = text.find('class ')
    if class_start < 0:
        continue
    text = text[class_start:]
    for match in re.finditer(r'    func (\w+)\([^\n]*', text):
        end = text.find('\n    }', match.end())
        if end == -1:
            continue
        body = text[match.start():end]
        url_match = re.search(r'let url = "\\\(baseURL\)(/[^"\n]+)"', body)
        if not url_match:
            continue
        name = match.group(1)
        key = file.stem, name
        if key in pending:
            seen_pending.add(key)
            continue
        method_match = re.search(r'method: \.(get|post|put|patch|delete)', body)
        method = method_match.group(1).upper() if method_match else ('GET' if 'performQueryRequest(' in body else None)
        assert method, f'Method missing for {key}'
        path = url_match.group(1).split('?')[0]
        path = re.sub(r'\\\([^)]*\)', ':id', path)
        pair = method, path
        assert pair in routes, f'{key}: {pair} is absent from the published v1 contract'
        checked += 1
assert seen_pending == pending, f'Review unresolved list: {pending - seen_pending}'
assert checked >= 35, f'Unexpectedly few routes checked: {checked}'
print(f'{checked} service routes and base URL match Postman v1; {len(pending)} service methods explicitly pending.')
