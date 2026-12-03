#!/usr/bin/env python3
"""Submits an uploaded iOS build for App Store review, through the App Store
Connect API, with release type MANUAL: once Apple approves, the version waits
for a person to release it. Used by the release workflow's `submit-app-store`
job after `testflight` uploaded the build. See docs/releasing.md → Store
submission.

Steps (https://developer.apple.com/documentation/appstoreconnectapi):
  1. GET   /v1/apps?filter[bundleId]=…                the app (and its content rights answer)
  2. GET   /v1/apps/<id>/appStoreVersions             already submitted? then stop here
  3. GET   /v1/builds?filter[version]=<build>…        wait until the build is processed (VALID)
  4. PATCH /v1/builds/<id>                            export compliance, from Info.plist, if unanswered
  5. POST or PATCH /v1/appStoreVersions               the version X.Y.Z, release type MANUAL
  6. POST or PATCH /v1/appStoreVersionLocalizations   What's new, en-US and ar-SA
  7. PATCH /v1/appStoreVersions/<id>/relationships/build
  8. POST  /v1/reviewSubmissions (or reuse a draft one), POST /v1/reviewSubmissionItems,
     PATCH /v1/reviewSubmissions/<id> submitted=true

A version already waiting for review, in review, approved or live says so and
changes nothing, so a re-run is harmless. Only one version can be edited at a
time: one still being prepared under another number is renamed to X.Y.Z, as
App Store Connect itself does.

Usage:
  tool/appstore_submit.py --version 1.2.0 --build-number 263371530 \
    --notes en-US=en.txt --notes ar-SA=ar.txt [--bundle-id app.balsm.health] \
    [--info-plist app/ios/Runner/Info.plist] [--content-rights DOES_NOT_USE_THIRD_PARTY_CONTENT] \
    [--wait-minutes 90] [--dry-run]

Environment:
  ASC_KEY_ID, ASC_ISSUER_ID     App Store Connect API key (role App Manager)
  ASC_PRIVATE_KEY               the AuthKey_<id>.p8 text (or ASC_PRIVATE_KEY_FILE: its path)
  ASC_CONTENT_RIGHTS            default for --content-rights

Export compliance comes from ITSAppUsesNonExemptEncryption in Info.plist; it
must be present and false, or the script stops (a person answers it in App
Store Connect). Content rights are read from the app; when the app has no
answer yet, --content-rights gives it, and without one the script stops.

--dry-run checks the notes and Info.plist and prints the requests; it touches
no network and needs no key. Standard library and the openssl CLI only (the
API token is an ES256 JWT signed with `openssl dgst`).
"""
import argparse
import base64
import json
import os
import plistlib
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

API = 'https://api.appstoreconnect.apple.com'
LIMIT = 4000  # whatsNew, characters
GH = bool(os.environ.get('GITHUB_ACTIONS'))

# appVersionState (appStoreState on older answers) of a version that went to
# review already: nothing to do.
SUBMITTED = {
    'WAITING_FOR_REVIEW', 'IN_REVIEW', 'PENDING_DEVELOPER_RELEASE', 'PENDING_APPLE_RELEASE',
    'PROCESSING_FOR_DISTRIBUTION', 'PROCESSING_FOR_APP_STORE', 'READY_FOR_DISTRIBUTION',
    'READY_FOR_SALE', 'ACCEPTED', 'WAITING_FOR_EXPORT_COMPLIANCE', 'PREORDER_READY_FOR_SALE',
    'REPLACED_WITH_NEW_VERSION', 'REMOVED_FROM_SALE', 'DEVELOPER_REMOVED_FROM_SALE',
}
# Still editable: can take a build and be submitted.
EDITABLE = {
    'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW', 'DEVELOPER_REJECTED', 'REJECTED',
    'METADATA_REJECTED', 'INVALID_BINARY',
}


def fail(msg):
    print(f'::error::appstore: {msg}' if GH else f'appstore: error: {msg}', file=sys.stderr)
    sys.exit(1)


def notice(msg):
    print(f'::notice::appstore: {msg}' if GH else f'appstore: {msg}')


def step(msg):
    print(f'==> {msg}', flush=True)


def result(value):
    out = os.environ.get('GITHUB_OUTPUT')
    if out:
        with open(out, 'a', encoding='utf-8') as f:
            f.write(f'APPSTORE_RESULT={value}\n')


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode()


def der_to_raw(der):
    """ECDSA signature: DER SEQUENCE{r, s} → the 64-byte r‖s a JWT carries."""
    if der[0] != 0x30:
        raise ValueError('not a DER sequence')
    i = 2 + (der[1] & 0x7F if der[1] & 0x80 else 0)
    parts = []
    for _ in range(2):
        if der[i] != 0x02:
            raise ValueError('not a DER integer')
        n = der[i + 1]
        parts.append(der[i + 2:i + 2 + n].lstrip(b'\0').rjust(32, b'\0'))
        i += 2 + n
    return parts[0] + parts[1]


class Client:
    def __init__(self, key_id, issuer, key_file):
        self.key_id, self.issuer, self.key_file = key_id, issuer, key_file
        self._token, self._made = None, 0

    def token(self):
        # Apple accepts at most 20 minutes; make a new one well before that.
        now = int(time.time())
        if self._token and now - self._made < 600:
            return self._token
        header = b64url(json.dumps({'alg': 'ES256', 'kid': self.key_id, 'typ': 'JWT'}).encode())
        claims = b64url(json.dumps({'iss': self.issuer, 'iat': now, 'exp': now + 1200,
                                    'aud': 'appstoreconnect-v1'}).encode())
        signing_input = f'{header}.{claims}'.encode()
        der = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', self.key_file],
                             input=signing_input, capture_output=True, check=True).stdout
        self._token, self._made = f'{header}.{claims}.{b64url(der_to_raw(der))}', now
        return self._token

    def call(self, method, path, body=None, params=None, ok404=False):
        url = API + path + ('?' + urllib.parse.urlencode(params) if params else '')
        data = json.dumps(body).encode() if body is not None else None
        for attempt in range(5):
            req = urllib.request.Request(url, data=data, method=method, headers={
                'Authorization': f'Bearer {self.token()}', 'Content-Type': 'application/json'})
            try:
                with urllib.request.urlopen(req, timeout=120) as r:
                    raw = r.read()
                    return json.loads(raw) if raw else {}
            except urllib.error.HTTPError as e:
                raw = e.read().decode(errors='replace')
                if e.code == 404 and ok404:
                    return None
                if e.code in (429, 500, 502, 503, 504) and attempt < 4:
                    time.sleep(10 * (attempt + 1))
                    continue
                try:
                    errs = json.loads(raw).get('errors', [])
                    detail = '; '.join(f"{x.get('title', '')}: {x.get('detail', '')}" for x in errs) or raw
                except ValueError:
                    detail = raw
                fail(f'{method} {path} → HTTP {e.code}: {detail[:1500]}')
            except urllib.error.URLError as e:
                if attempt < 4:
                    time.sleep(10 * (attempt + 1))
                    continue
                fail(f'{method} {path}: {e.reason}')
        fail(f'{method} {path}: gave up')


def state_of(version):
    a = version['attributes']
    return a.get('appVersionState') or a.get('appStoreState') or ''


def read_notes(pairs):
    notes = {}
    for p in pairs:
        if '=' not in p:
            fail(f'--notes takes LOCALE=FILE, not {p!r}')
        locale, path = p.split('=', 1)
        try:
            text = Path(path).read_text(encoding='utf-8').strip()
        except OSError as e:
            fail(f'--notes {locale}: {e}')
        if not text:
            fail(f'--notes {locale}: {path} is empty')
        if len(text) > LIMIT:
            fail(f'--notes {locale}: {path} is {len(text)} characters; the App Store takes {LIMIT}')
        notes[locale] = text
    return notes


def encryption_answer(plist_path):
    """ITSAppUsesNonExemptEncryption from Info.plist: False, or stop."""
    try:
        with open(plist_path, 'rb') as f:
            value = plistlib.load(f).get('ITSAppUsesNonExemptEncryption')
    except (OSError, plistlib.InvalidFileException) as e:
        fail(f'cannot read {plist_path}: {e}')
    if value is None:
        fail(f'{plist_path} has no ITSAppUsesNonExemptEncryption: add it (false when the app uses only '
             'exempt encryption such as HTTPS), or answer export compliance in App Store Connect')
    if value:
        fail(f'{plist_path} says the app uses non-exempt encryption: export compliance needs documents, '
             'which this script cannot give. Answer it in App Store Connect and submit there.')
    return False


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--version', required=True)
    ap.add_argument('--build-number', required=True)
    ap.add_argument('--bundle-id', default='app.balsm.health')
    ap.add_argument('--notes', action='append', default=[], help='LOCALE=FILE (en-US, ar-SA)')
    ap.add_argument('--info-plist', default='app/ios/Runner/Info.plist')
    ap.add_argument('--content-rights', default=os.environ.get('ASC_CONTENT_RIGHTS', ''),
                    choices=['', 'DOES_NOT_USE_THIRD_PARTY_CONTENT', 'USES_THIRD_PARTY_CONTENT'])
    ap.add_argument('--wait-minutes', type=int, default=90)
    ap.add_argument('--dry-run', action='store_true')
    a = ap.parse_args()

    ver, build = a.version, a.build_number
    if not all(x.isdigit() for x in ver.split('.')) or ver.count('.') != 2:
        fail(f'--version must be X.Y.Z, not {ver!r}')
    if not build.isdigit():
        fail(f'--build-number must be a number, not {build!r}')
    notes = read_notes(a.notes)
    if not notes:
        fail('give the What\'s new text with --notes en-US=FILE --notes ar-SA=FILE')
    uses_encryption = encryption_answer(a.info_plist)

    if a.dry_run:
        print('appstore: dry run, no network')
        step(f'GET   {API}/v1/apps?filter[bundleId]={a.bundle_id}  (content rights: the app\'s answer, '
             f'else {a.content_rights or "STOP"})')
        step(f'GET   {API}/v1/apps/<app>/appStoreVersions  (stop if {ver} is already submitted)')
        step(f'GET   {API}/v1/builds?filter[version]={build}&filter[preReleaseVersion.version]={ver}  '
             f'(until VALID, up to {a.wait_minutes} min)')
        step(f'PATCH {API}/v1/builds/<build>  (usesNonExemptEncryption={str(uses_encryption).lower()}, if unanswered)')
        step(f'POST/PATCH {API}/v1/appStoreVersions  ({ver}, platform IOS, releaseType MANUAL)')
        for locale, text in notes.items():
            step(f'POST/PATCH {API}/v1/appStoreVersionLocalizations  ({locale} whatsNew, {len(text)} characters)')
        step(f'PATCH {API}/v1/appStoreVersions/<version>/relationships/build  (build {build})')
        step(f'POST  {API}/v1/reviewSubmissions + /v1/reviewSubmissionItems, PATCH submitted=true')
        return

    key_id, issuer = os.environ.get('ASC_KEY_ID', ''), os.environ.get('ASC_ISSUER_ID', '')
    key_text, key_file = os.environ.get('ASC_PRIVATE_KEY', ''), os.environ.get('ASC_PRIVATE_KEY_FILE', '')
    if not (key_id and issuer and (key_text or key_file)):
        fail('set ASC_KEY_ID, ASC_ISSUER_ID and ASC_PRIVATE_KEY (or ASC_PRIVATE_KEY_FILE)')
    with tempfile.TemporaryDirectory() as tmp:
        if not key_file:
            key_file = os.path.join(tmp, 'key.p8')
            fd = os.open(key_file, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            with os.fdopen(fd, 'w') as f:
                f.write(key_text.strip() + '\n')
        submit(Client(key_id, issuer, key_file), a, ver, build, notes, uses_encryption)


def submit(c, a, ver, build, notes, uses_encryption):
    step(f'Finding {a.bundle_id}')
    apps = c.call('GET', '/v1/apps', params={'filter[bundleId]': a.bundle_id})['data']
    if not apps:
        fail(f'no app with bundle id {a.bundle_id} in App Store Connect')
    app = apps[0]
    app_id = app['id']

    step('Reading its App Store versions')
    versions = c.call('GET', f'/v1/apps/{app_id}/appStoreVersions',
                      params={'filter[platform]': 'IOS', 'limit': 200})['data']
    mine = next((v for v in versions if v['attributes'].get('versionString') == ver), None)
    if mine is not None:
        s = state_of(mine)
        print(f'    {ver} exists, {s}')
        if s in SUBMITTED:
            notice(f'{ver} is already {s}; nothing to submit.')
            result(f'already-{s}')
            return
        if s not in EDITABLE:
            fail(f'{ver} is {s}, which this script does not know how to handle; finish it in App Store Connect')

    if not app['attributes'].get('contentRightsDeclaration'):
        if not a.content_rights:
            fail('the app has no content rights answer (does it show third-party content?). Set the '
                 'ASC_CONTENT_RIGHTS variable to DOES_NOT_USE_THIRD_PARTY_CONTENT or USES_THIRD_PARTY_CONTENT, '
                 'or answer it in App Store Connect → App Information')
        step(f'Answering content rights: {a.content_rights}')
        c.call('PATCH', f'/v1/apps/{app_id}', {'data': {'type': 'apps', 'id': app_id, 'attributes': {
            'contentRightsDeclaration': a.content_rights}}})

    step(f'Waiting for build {build} ({ver}) to finish processing')
    deadline = time.time() + a.wait_minutes * 60
    while True:
        builds = c.call('GET', '/v1/builds', params={
            'filter[app]': app_id, 'filter[version]': build,
            'filter[preReleaseVersion.version]': ver, 'filter[preReleaseVersion.platform]': 'IOS'})['data']
        b = builds[0] if builds else None
        st = b['attributes'].get('processingState') if b else 'NOT_YET_VISIBLE'
        if st == 'VALID':
            break
        if st in ('FAILED', 'INVALID'):
            fail(f'build {build} is {st} in App Store Connect (Apple sends an email saying why)')
        if b and b['attributes'].get('expired'):
            fail(f'build {build} has expired')
        if time.time() > deadline:
            fail(f'build {build} is still {st} after {a.wait_minutes} minutes; run this job again later')
        print(f'    {st}; checking again in a minute', flush=True)
        time.sleep(60)
    build_id = b['id']
    print(f'    build {build} is VALID')

    answered = b['attributes'].get('usesNonExemptEncryption')
    if answered is None:
        step(f'Answering export compliance from Info.plist (usesNonExemptEncryption={str(uses_encryption).lower()})')
        c.call('PATCH', f'/v1/builds/{build_id}', {'data': {'type': 'builds', 'id': build_id, 'attributes': {
            'usesNonExemptEncryption': uses_encryption}}})
    elif answered:
        fail(f'build {build} is marked as using non-exempt encryption; answer export compliance in App Store Connect')

    if mine is not None:
        version_id = mine['id']
        step(f'Using version {ver}: release type MANUAL')
        c.call('PATCH', f'/v1/appStoreVersions/{version_id}', {'data': {
            'type': 'appStoreVersions', 'id': version_id, 'attributes': {'releaseType': 'MANUAL'}}})
    else:
        editable = next((v for v in versions if state_of(v) in EDITABLE), None)
        if editable is not None:
            version_id = editable['id']
            old = editable['attributes'].get('versionString')
            step(f'Renaming the version being prepared, {old}, to {ver}: release type MANUAL')
            c.call('PATCH', f'/v1/appStoreVersions/{version_id}', {'data': {
                'type': 'appStoreVersions', 'id': version_id,
                'attributes': {'versionString': ver, 'releaseType': 'MANUAL'}}})
        else:
            step(f'Creating version {ver}: release type MANUAL')
            version_id = c.call('POST', '/v1/appStoreVersions', {'data': {
                'type': 'appStoreVersions',
                'attributes': {'platform': 'IOS', 'versionString': ver, 'releaseType': 'MANUAL'},
                'relationships': {'app': {'data': {'type': 'apps', 'id': app_id}}}}})['data']['id']

    locs = c.call('GET', f'/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations',
                  params={'limit': 50})['data']
    by_locale = {x['attributes'].get('locale'): x['id'] for x in locs}
    for locale, text in notes.items():
        step(f"Setting What's new ({locale}, {len(text)} characters)")
        if locale in by_locale:
            lid = by_locale[locale]
            c.call('PATCH', f'/v1/appStoreVersionLocalizations/{lid}', {'data': {
                'type': 'appStoreVersionLocalizations', 'id': lid, 'attributes': {'whatsNew': text}}})
        else:
            c.call('POST', '/v1/appStoreVersionLocalizations', {'data': {
                'type': 'appStoreVersionLocalizations',
                'attributes': {'locale': locale, 'whatsNew': text},
                'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': version_id}}}}})

    step(f'Attaching build {build}')
    c.call('PATCH', f'/v1/appStoreVersions/{version_id}/relationships/build',
           {'data': {'type': 'builds', 'id': build_id}})

    step('Finding or making the review submission')
    subs = c.call('GET', '/v1/reviewSubmissions', params={
        'filter[app]': app_id, 'filter[platform]': 'IOS', 'limit': 50})['data']

    def items_of(sid):
        return c.call('GET', f'/v1/reviewSubmissions/{sid}/items', params={'include': 'appStoreVersion', 'limit': 50})['data']

    def has_version(items):
        for it in items:
            rel = it.get('relationships', {}).get('appStoreVersion', {}).get('data') or {}
            if rel.get('id') == version_id:
                return True
        return False

    sub_id = None
    for s in subs:
        st = s['attributes'].get('state')
        if st in ('WAITING_FOR_REVIEW', 'IN_REVIEW'):
            fail(f'another review submission is {st} ({s["id"]}); wait for it, or remove it from review in '
                 'App Store Connect, then run this job again')
        if st == 'UNRESOLVED_ISSUES' and has_version(items_of(s['id'])):
            print('    resubmitting the submission Apple returned with issues')
            sub_id = s['id']
    if sub_id is None:
        sub_id = next((s['id'] for s in subs if s['attributes'].get('state') == 'READY_FOR_REVIEW'), None)
    if sub_id is None:
        sub_id = c.call('POST', '/v1/reviewSubmissions', {'data': {
            'type': 'reviewSubmissions', 'attributes': {'platform': 'IOS'},
            'relationships': {'app': {'data': {'type': 'apps', 'id': app_id}}}}})['data']['id']
    if not has_version(items_of(sub_id)):
        c.call('POST', '/v1/reviewSubmissionItems', {'data': {
            'type': 'reviewSubmissionItems', 'relationships': {
                'reviewSubmission': {'data': {'type': 'reviewSubmissions', 'id': sub_id}},
                'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': version_id}}}}})

    step(f'Submitting {ver} (build {build}) for review')
    c.call('PATCH', f'/v1/reviewSubmissions/{sub_id}', {'data': {
        'type': 'reviewSubmissions', 'id': sub_id, 'attributes': {'submitted': True}}})
    print(f'appstore: {ver} (build {build}) submitted for review. Release type MANUAL: after approval it '
          'waits for a person to press Release in App Store Connect.')
    result('submitted')


if __name__ == '__main__':
    main()
