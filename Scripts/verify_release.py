#!/usr/bin/env python3
import pathlib, plistlib, subprocess, sys, re, xml.etree.ElementTree as ET
app,dmg,feed=map(pathlib.Path,sys.argv[1:])
with (app/'Contents/Info.plist').open('rb') as f: info=plistlib.load(f)
assert info['LSMinimumSystemVersion']=='14.0'
assert info['CFBundleIdentifier']=='com.notchi.Notchi'
assert not info.get('NotchiProfilingBuild'), 'Never distribute a profiling copy'
entitlements=subprocess.check_output(['codesign','-d','--entitlements',':-',str(app)],stderr=subprocess.DEVNULL)
assert not plistlib.loads(entitlements).get('com.apple.security.get-task-allow'), 'Release must not be debuggable'
for path in [app/'Contents/MacOS/Notchi',app/'Contents/Resources/ffmpeg',app/'Contents/Resources/ffprobe']:
    archs=subprocess.check_output(['lipo','-archs',str(path)],text=True).split()
    assert {'arm64','x86_64'}<=set(archs),f'Not universal: {path.name}'
    for arch in ['arm64','x86_64']:
        load=subprocess.check_output(['xcrun','vtool','-show-build','-arch',arch,str(path)],text=True)
        match=re.search(r'^\s*minos\s+(\d+(?:\.\d+)*)',load,re.M)
        assert match and tuple(map(int,match.group(1).split('.'))) <= (14,0), f'Mach-O minimum exceeds macOS 14: {path.name} {arch}'
subprocess.run(['codesign','--verify','--deep','--strict',str(app)],check=True)
sparkle='{http://www.andymatuschak.org/xml-namespaces/sparkle}'
items=ET.parse(feed).getroot().findall('./channel/item')
item=next(i for i in items if i.find('enclosure').get('url','').endswith('/'+dmg.name))
e=item.find('enclosure')
release=info.get('NotchiReleaseVersion',info['CFBundleShortVersionString'])
assert dmg.stem == 'Notchi-'+release, 'DMG release label mismatch'
assert info['CFBundleShortVersionString']==release.split('-')[0], 'Invalid numeric bundle version'
assert item.findtext(sparkle+'shortVersionString')==release, 'Appcast display version mismatch'
assert item.findtext(sparkle+'version')==info['CFBundleVersion'], 'Appcast build mismatch'
assert item.findtext('title')=='Version '+release, 'Appcast title mismatch'
assert e.get(sparkle+'edSignature'), 'Unsigned update'
subprocess.run(['xcrun','swift',str(pathlib.Path(__file__).resolve().parent/'verify_update.swift'),
                info['SUPublicEDKey'],e.get(sparkle+'edSignature'),str(dmg)],check=True)
assert int(e.get('length'))==dmg.stat().st_size
assert item.findtext(sparkle+'minimumSystemVersion')=='14.0'
subprocess.run(['hdiutil','verify',str(dmg)],check=True,stdout=subprocess.DEVNULL)
print('Verified minimum OS, universal engines/app, signatures, DMG and signed appcast.')
