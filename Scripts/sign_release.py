#!/usr/bin/env python3
"""Sign inside out, preserving helper entitlements; never codesign --deep."""
import argparse, pathlib, subprocess, tempfile, secrets, contextlib, plistlib
p=argparse.ArgumentParser(); p.add_argument('app', type=pathlib.Path); p.add_argument('--identity', required=True)
p.add_argument('--mode', choices=['selfsigned','developerid'], required=True); p.add_argument('--fingerprint')
p.add_argument('--profiling-copy', action='store_true')
a=p.parse_args(); root=pathlib.Path(__file__).resolve().parent.parent
app=a.app.resolve()
assert (app/'Contents/Info.plist').is_file(), 'Expected an application bundle'
profile_entitlements = None
if a.profiling_copy:
    with (app/'Contents/Info.plist').open('rb') as stream: profile_info=plistlib.load(stream)
    assert a.mode=='selfsigned' and profile_info.get('NotchiProfilingBuild'), 'Only tagged local profiling copies may be debuggable'
    with (root/'Release/selfsigned.entitlements').open('rb') as stream: entitlements=plistlib.load(stream)
    entitlements['com.apple.security.get-task-allow']=True
    profile_entitlements=app.parent/'profiling.entitlements'
    with profile_entitlements.open('wb') as stream: plistlib.dump(entitlements,stream)

@contextlib.contextmanager
def signing_keychain():
    if a.mode != 'selfsigned':
        yield None
        return
    # Dedicated ephemeral keychain: never set the default keychain or change the ACLs of unrelated login identities. Keep the same leaf key.
    with tempfile.TemporaryDirectory(prefix='notchi-codesign-') as temp:
        keychain=str(pathlib.Path(temp)/'release.keychain-db')
        password=secrets.token_urlsafe(48)
        def private_run(args):
            result=subprocess.run(args,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            if result.returncode: raise RuntimeError('Could not prepare isolated signing keychain')
        try:
            private_run(['security','create-keychain','-p',password,keychain])
            private_run(['security','set-keychain-settings','-lut','3600',keychain])
            private_run(['security','unlock-keychain','-p',password,keychain])
            for path in [root/'.release-secrets/notchi-signing.key',root/'.release-secrets/notchi-signing.crt']:
                private_run(['security','import',str(path),'-k',keychain,'-T','/usr/bin/codesign'])
            private_run(['security','set-key-partition-list','-S','apple-tool:,apple:,codesign:',
                         '-s','-k',password,keychain])
            yield keychain
        finally:
            subprocess.run(['security','delete-keychain',keychain],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)

def sign(path, outer=False):
    cmd=['/usr/bin/codesign','--force','--sign',a.identity,'--options','runtime',
         '--timestamp' if a.mode=='developerid' else '--timestamp=none']
    if active_keychain: cmd+=['--keychain',active_keychain]
    if outer:
        if a.mode=='selfsigned':
            assert a.fingerprint and len(a.fingerprint)==40
            cmd+=['--entitlements',str(profile_entitlements or root/'Release/selfsigned.entitlements'),'-r',
                  f'=designated => identifier "com.notchi.Notchi" and certificate leaf = H"{a.fingerprint}"']
    else:
        cmd+=['--preserve-metadata=identifier,entitlements']
    subprocess.run(cmd+[str(path)],check=True)
with signing_keychain() as active_keychain:
    # Sign only real Mach-O files, deepest first. Never follow framework symlinks.
    for path in sorted(app.rglob('*'), key=lambda p:len(p.parts), reverse=True):
        if path.is_symlink(): continue
        if path.is_file():
            with path.open('rb') as stream: magic=stream.read(4)
            if magic in [bytes.fromhex(x) for x in ['cafebabe','bebafeca','cffaedfe','feedfacf','cefaedfe','feedface']]: sign(path)
        elif path.suffix in ['.app','.xpc','.framework','.bundle']:
            sign(path)
    sign(app, outer=True)
subprocess.run(['/usr/bin/codesign','--verify','--deep','--strict','--verbose=2',str(app)],check=True)
print('All nested signatures verified.')
