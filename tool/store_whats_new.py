#!/usr/bin/env python3
"""The "What's new" text each store shows for a version, in English and Arabic.

Used by the store-submission jobs in .github/workflows/release.yml (and runnable
by hand) to write one file per store and language, each within that store's
limit. See docs/releasing.md → Store submission.

Where the text comes from, for version X.Y.Z:

  English  docs/store/whats-new/X.Y.Z.en.txt  when it exists (written for the
           stores, like the listing copy), otherwise the `## [X.Y.Z]` section
           of CHANGELOG.md, one bullet per entry, links and ticket references
           removed.
  Arabic   docs/store/whats-new/X.Y.Z.ar.txt, required: there is no Arabic
           changelog to fall back on.

Limits (characters): App Store 4000, Google Play 500, AppGallery 500. A
written file over a limit fails: a person chose those words and should choose
which to cut. Text taken from CHANGELOG.md keeps as many whole entries as fit,
with a warning.

Writes <out>/<store>.<locale>.txt:
  appstore.en-US.txt  appstore.ar-SA.txt
  play.en-US.txt      play.ar.txt
  appgallery.en.txt   appgallery.ar.txt

Usage:
  tool/store_whats_new.py --version 1.2.0 --out DIR [--stores appstore,play,appgallery]
  tool/store_whats_new.py --version 1.2.0 --dry-run     # print the text, write nothing

Standard library only; run with `python3 -I`.
"""
import argparse
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHANGELOG = ROOT / 'CHANGELOG.md'
WHATS_NEW = ROOT / 'docs' / 'store' / 'whats-new'

# store → (limit, {language: store locale})
STORES = {
    'appstore': (4000, {'en': 'en-US', 'ar': 'ar-SA'}),
    'play': (500, {'en': 'en-US', 'ar': 'ar'}),
    'appgallery': (500, {'en': 'en', 'ar': 'ar'}),
}
GH = bool(os.environ.get('GITHUB_ACTIONS'))


def fail(msg):
    print(f'::error::{msg}' if GH else f'whats-new: error: {msg}', file=sys.stderr)
    sys.exit(1)


def warn(msg):
    print(f'::warning::{msg}' if GH else f'whats-new: warning: {msg}', file=sys.stderr)


def changelog_entries(version):
    """The entries of CHANGELOG.md's `## [version]` section, as plain text."""
    if not CHANGELOG.is_file():
        return None
    lines = CHANGELOG.read_text(encoding='utf-8').splitlines()
    start = None
    for i, line in enumerate(lines):
        if re.match(r'^## \[' + re.escape(version) + r'\]', line):
            start = i + 1
            break
    if start is None:
        return None
    entries, cur = [], None
    for line in lines[start:]:
        if line.startswith('## '):
            break
        if line.startswith('### '):
            continue
        if line.startswith('- '):
            if cur is not None:
                entries.append(cur)
            cur = line[2:].strip()
        elif line.startswith('  ') and cur is not None:
            cur += ' ' + line.strip()
        elif not line.strip() and cur is not None:
            entries.append(cur)
            cur = None
    if cur is not None:
        entries.append(cur)
    return [plain(e) for e in entries if plain(e)]


def plain(text):
    """Markdown → store text: no ticket references, links, emphasis or code."""
    text = re.sub(r'\s*\((\[#\d+\]\([^)]*\)(, )?)+\)\s*$', '', text)  # ([#12](…))
    text = re.sub(r'\[([^\]]+)\]\([^)]*\)', r'\1', text)             # [t](u) → t
    text = re.sub(r'(\*\*|__|`)', '', text)
    return re.sub(r'\s+', ' ', text).strip()


def fit(entries, limit):
    """Whole entries, as bullets, within limit. (text, entries dropped)."""
    kept = []
    for e in entries:
        candidate = '\n'.join(f'• {x}' for x in kept + [e])
        if len(candidate) > limit:
            break
        kept.append(e)
    return '\n'.join(f'• {x}' for x in kept), len(entries) - len(kept)


def read_written(version, lang):
    path = WHATS_NEW / f'{version}.{lang}.txt'
    if not path.is_file():
        return None, path
    text = path.read_text(encoding='utf-8').strip()
    if not text:
        fail(f'{path.relative_to(ROOT)} is empty')
    return text, path


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--version', required=True, help='X.Y.Z, the version being submitted')
    ap.add_argument('--out', help='directory to write <store>.<locale>.txt into')
    ap.add_argument('--stores', default=','.join(STORES), help='comma-separated: appstore,play,appgallery')
    ap.add_argument('--dry-run', action='store_true', help='print the text, write nothing')
    args = ap.parse_args()

    if not re.fullmatch(r'\d+\.\d+\.\d+', args.version):
        fail(f'--version must be X.Y.Z, not {args.version!r}')
    stores = [s for s in args.stores.split(',') if s]
    for s in stores:
        if s not in STORES:
            fail(f'unknown store {s!r} (appstore, play, appgallery)')
    if not args.dry_run and not args.out:
        fail('--out is required (or --dry-run)')

    en, en_path = read_written(args.version, 'en')
    ar, ar_path = read_written(args.version, 'ar')
    entries = None
    if en is None:
        entries = changelog_entries(args.version)
        if not entries:
            fail(f'no English "What\'s new" for {args.version}: neither '
                 f'{en_path.relative_to(ROOT)} nor a `## [{args.version}]` section with entries in CHANGELOG.md')
    if ar is None:
        fail(f'no Arabic "What\'s new" for {args.version}: add {ar_path.relative_to(ROOT)} '
             f'(the stores show it to Arabic users; see docs/releasing.md → Store submission)')

    out = {}
    for store in stores:
        limit, locales = STORES[store]
        if en is not None:
            if len(en) > limit:
                fail(f'{en_path.relative_to(ROOT)} is {len(en)} characters; {store} takes {limit}')
            en_text = en
        else:
            en_text, dropped = fit(entries, limit)
            if not en_text:
                fail(f'the first CHANGELOG.md entry of {args.version} alone is over {store}\'s {limit} characters; '
                     f'write {en_path.relative_to(ROOT)}')
            if dropped:
                warn(f'{store}: {dropped} of {len(entries)} CHANGELOG.md entries for {args.version} do not fit '
                     f'in {limit} characters and were left out; write {en_path.relative_to(ROOT)} to choose')
        if len(ar) > limit:
            fail(f'{ar_path.relative_to(ROOT)} is {len(ar)} characters; {store} takes {limit}')
        out[f'{store}.{locales["en"]}.txt'] = en_text
        out[f'{store}.{locales["ar"]}.txt'] = ar

    src_en = en_path.relative_to(ROOT) if en is not None else f'CHANGELOG.md [{args.version}]'
    print(f'English from {src_en}; Arabic from {ar_path.relative_to(ROOT)}')
    if args.dry_run:
        for name, text in out.items():
            print(f'\n--- {name} ({len(text)} characters)\n{text}')
        return
    d = Path(args.out)
    d.mkdir(parents=True, exist_ok=True)
    for name, text in out.items():
        (d / name).write_text(text + '\n', encoding='utf-8')
        print(f'wrote {d / name} ({len(text)} characters)')


if __name__ == '__main__':
    main()
