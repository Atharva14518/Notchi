#!/usr/bin/env python3
"""Keep Sparkle's display label and numeric update ordering in sync with the app.

The EdDSA signature covers the DMG bytes, not these appcast display fields.
CFBundleShortVersionString remains Apple's numeric major.minor.patch format.
"""
import pathlib
import plistlib
import sys
import xml.etree.ElementTree as ET

app, feed, dmg = map(pathlib.Path, sys.argv[1:])
with (app / 'Contents/Info.plist').open('rb') as stream:
    info = plistlib.load(stream)
namespace = 'http://www.andymatuschak.org/xml-namespaces/sparkle'
ET.register_namespace('sparkle', namespace)
ET.register_namespace('dc', 'http://purl.org/dc/elements/1.1/')
tree = ET.parse(feed)
item = next(item for item in tree.findall('./channel/item')
            if item.find('enclosure').get('url', '').endswith('/' + dmg.name))
def set_value(key, value):
    element = item.find(key)
    if element is None:
        element = ET.SubElement(item, key)
    element.text = value
release = info.get('NotchiReleaseVersion', info['CFBundleShortVersionString'])
set_value('title', 'Version ' + release)
set_value('{' + namespace + '}shortVersionString', release)
set_value('{' + namespace + '}version', info['CFBundleVersion'])
tree.write(feed, encoding='utf-8', xml_declaration=True)
