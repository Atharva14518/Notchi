#!/usr/bin/env python3
"""Read-only verification of the app and install help actually inside a DMG."""
import argparse
import json
import os
import pathlib
import plistlib
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument('dmg', type=pathlib.Path)
parser.add_argument('--version', required=True)
parser.add_argument('--build', required=True)
args = parser.parse_args()
with tempfile.TemporaryDirectory(prefix='notchi-dmg-check-') as directory:
    mounted = False
    try:
        subprocess.run(['hdiutil', 'attach', '-readonly', '-nobrowse', '-mountpoint', directory,
                        str(args.dmg.resolve())], check=True, stdout=subprocess.DEVNULL)
        mounted = True
        root = pathlib.Path(directory)
        app = root / 'Notchi.app'
        with (app / 'Contents/Info.plist').open('rb') as stream:
            info = plistlib.load(stream)
        assert info['NotchiReleaseVersion'] == args.version
        assert info['CFBundleShortVersionString'] == args.version.split('-')[0]
        assert info['CFBundleVersion'] == args.build
        assert info['LSMinimumSystemVersion'] == '14.0'
        subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
        architectures = {}
        for relative in ['Contents/MacOS/Notchi', 'Contents/Resources/ffmpeg', 'Contents/Resources/ffprobe']:
            slices = subprocess.check_output(['lipo', '-archs', str(app / relative)], text=True).split()
            assert {'arm64', 'x86_64'} <= set(slices), relative
            architectures[pathlib.Path(relative).name] = slices
        help_file = root / 'If macOS blocks it.txt'
        expected_help = pathlib.Path(__file__).resolve().parent.parent / 'Release/If macOS blocks it.txt'
        assert help_file.read_bytes() == expected_help.read_bytes()
        text = help_file.read_text()
        assert 'Open Anyway' in text
        assert 'xattr -dr com.apple.quarantine /Applications/Notchi.app' in text
        assert (root / 'Applications').is_symlink()
        assert os.readlink(root / 'Applications') == '/Applications'
        print(json.dumps({'release': args.version, 'build': args.build, 'minimum_macOS': '14.0',
                          'signature': 'codesign --verify --deep --strict passed',
                          'architectures': architectures, 'install_help': 'present; exact source match',
                          'applications_link': '/Applications'}, indent=2))
    finally:
        if mounted:
            subprocess.run(['hdiutil', 'detach', directory], check=True, stdout=subprocess.DEVNULL)
