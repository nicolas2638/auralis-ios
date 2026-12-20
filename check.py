"""Contrôles de livraison de la version FR sans compte Apple ni réseau."""
import hashlib,io,sys,stat,struct,zipfile,plistlib,posixpath,re
from pathlib import Path
from zipfile import ZipFile

def scan(z,inner=False):
    assert z.testzip() is None
    files=z.namelist()
    assert len(files)==len(set(files))
    for f in files:
        assert not f.startswith('/') and '..' not in f.split('/') and '\\' not in f
        assert not f.lower().endswith(('.p12','.pfx','.mobileprovision','.mobiledevicepairing','.key','.p8','.keychain','.pem','.cer')), f
        assert not posixpath.basename(f).lower().startswith(('pairingfile_lockdown','pairingfile_remoterp')), f
    infos=[p for p in files if re.fullmatch('Payload/[^/]+[.]app/Info[.]plist',p)]
    assert len(infos)==1,infos
    prefix=posixpath.dirname(infos[0])+'/'
    meta=plistlib.loads(z.read(infos[0]))
    exe=prefix+meta['CFBundleExecutable']
    data=z.read(exe)
    print(meta.get('CFBundleIdentifier'),meta.get('CFBundleShortVersionString'),meta.get('MinimumOSVersion'),len(data))
    assert data[:4]==b'\xcf\xfa\xed\xfe' and struct.unpack_from('<I',data,4)[0]==0x100000c
    assert (z.getinfo(exe).external_attr>>16) & 0o111
    if inner: return
    assert meta.get('CFBundleDisplayName')=='SideStore' and meta['CFBundleIdentifier']=='com.SideStore.SideStore'
    assert meta.get('SignatureFREdition')=='1.0' and meta.get('SignatureFRBase')=='613382511840fe3a8bcbb604eeb16edee492ce8e'
    assert meta['UIFileSharingEnabled'] and meta['LSSupportsOpeningDocumentsInPlace']
    assert 1 in meta['UIDeviceFamily'] and meta['CFBundleSupportedPlatforms']==['iPhoneOS']
    assert int(meta['MinimumOSVersion'].split('.')[0])<=27
    assert b'fr.signature.ouvrir' in data
    assert b'ResignedApps' in data and b'LocalDevVPN' in data
    assert any('Main.storyboardc/' in p for p in files)
    assert any('AltWidgetExtension.appex/Info.plist' in p for p in files)
    assert 'ipa' in str(meta.get('UTExportedTypeDeclarations')) or 'ipa' in str(meta.get('UTImportedTypeDeclarations'))
    with ZipFile(io.BytesIO(z.read(prefix+'SideBackup.ipa'))) as innerzip:
        scan(innerzip,True)
    print(f'{len(files)} entrées vérifiées. Version FR pour iPhone, sans profil personnel.')
if __name__=='__main__':
    source=Path(sys.argv[1])
    with ZipFile(source) as ipa: scan(ipa)
    print(hashlib.sha256(source.read_bytes()).hexdigest(),source.name)
