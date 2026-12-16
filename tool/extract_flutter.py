"""Extracts the parts of the Flutter SDK tarball needed to build this app.

Reads the .tar.xz stream from stdin. Keeps the Dart SDK, the flutter_tools
snapshot, framework packages and bin scripts; skips prebuilt engine artifacts
(Gradle/Android downloads them on demand) and the SDK git history, which keeps
the cache small enough for this workspace.
"""
import sys
import tarfile

root = sys.argv[1].rstrip('/') + '/'
prefixes = (
    'flutter/bin/cache/dart-sdk',
    'flutter/bin/cache/flutter_tools.snapshot',
    'flutter/bin/cache/pkg',
    'flutter/bin/internal',
    'flutter/packages',
    'flutter/bin/flutter',
    'flutter/bin/dart',
)
files = {
    'flutter/LICENSE',
    'flutter/README.md',
    'flutter/version',
    'flutter/bin/cache/flutter.version.json',
    'flutter/bin/cache/engine_stamp.json',
    'flutter/bin/cache/material_fonts.stamp',
    'flutter/bin/cache/gradle_wrapper.stamp',
    'flutter/bin/cache/LICENSE.dart_sdk_archive.md',
}

count = 0
with tarfile.open(fileobj=sys.stdin.buffer, mode='r|xz') as tar:
    for member in tar:
        if not (member.name.startswith(prefixes) or member.name in files):
            continue
        tar.extract(member, root)
        count += 1
print(f'extracted {count} entries', file=sys.stderr)
