"""Applique les changements à une copie dédiée de SideStore. AGPL-3.0."""
from pathlib import Path
from xml.sax.saxutils import escape
from html import unescape
import sys, json, re, plistlib
import xml.etree.ElementTree as ET

base=Path(__file__).resolve().parent
root=Path(sys.argv[1]).resolve()
fr=json.loads((base/"fr.json").read_text())
hits=set()
def tr(key):
    if key in fr:
        hits.add(key)
        return fr[key]
    return key

for en,translated in fr.items():
    for pattern in [r'%(?:\d+\$)?[@duifsg]',r'\\\([^)]*\)']:
        assert re.findall(pattern,en)==re.findall(pattern,translated), en
    assert '"' not in translated and '\n' not in translated

def want(path, old, new, n=1):
    p=root/path
    s=p.read_text()
    if s.count(old)!=n:
        raise ValueError(f"{path} expected {n}, found {s.count(old)} occurrences of {old[:80]}")
    p.write_text(s.replace(old,new))

# Garder les identifiants internes, délégués, actions, formats et clés système intacts.
localized=re.compile(r'(NSLocalizedString\(\s*)"((?:[^"\\]|\\.)*)"')
direct=re.compile(r'(\b(?:Text|Button|Label|navigationTitle|alert|Picker|Toggle|Section)\(\s*|\b(?:title|message|subtitle|placeholder|header|footer):\s*|\breturn\s+)"((?:[^"\\]|\\.)*)"')
def match_text(m):
    return m[1]+'"'+tr(m[2])+'"'
def ib(m):
    value=unescape(m[2]).replace('\n',r'\n')
    if value not in fr: return m[0]
    return m[1]+escape(tr(value),{'"':'&quot;'}).replace(r'\n','&#10;')+m[3]

written=0
for folder in ('AltStore','SideStore','Shared','AltWidget'):
    for path in sorted((root/folder).rglob('*')):
        if not path.is_file() or 'tvOS' in path.parts: continue
        if path.suffix not in {'.swift','.storyboard','.xib'}: continue
        s=path.read_text()
        if path.suffix=='.swift':
            t=localized.sub(match_text,s)
            # Laisser intacts les noms de services, valeurs d'énumérations et identifiants.
            if path.name in {'OperationError.swift','InstallAppDialog.swift','SettingsViewController.swift',
                             'UserCustomizationsView.swift','PairingFileManagementView.swift',
                             'HealthCheckView.swift','ActiveCertSectionView.swift','ThemePickerView.swift',
                             'AppInfoView.swift','PairingViewController.swift','AccountVerificationRow.swift',
                             'CustomAppIDAlertViewController.swift','AppIDsListView.swift'}:
                t=direct.sub(match_text,t)
        else:
            t=re.sub(r'(\b(?:text|headerTitle|footerTitle|title|placeholder|accessibilityLabel|label|prompt)=")([^"]*)(")',ib,s)
            t=re.sub(r'(<string key="(?:text|title|footerTitle|headerTitle|placeholder)">)([^<]*)(</string>)',ib,t)
            ET.fromstring(t)
        if t!=s:
            path.write_text(t)
            written+=1
print(f'{len(hits)} libellés français dans {written} fichiers')
assert len(hits)>=524,sorted(fr.keys()-hits)[:12]
assert {'My Apps','Install App','Choose from Files','Pairing File','Sign In with Apple ID','Refresh All','Resign','Settings'}<=hits
vc='AltStore/My Apps/MyAppsViewController.swift'
tab='AltStore/TabBarController.swift'
want(tab, 'self.sourcesViewController = sourcesNavigationController.viewControllers.first as? SourcesViewController',
     '''self.sourcesViewController = sourcesNavigationController.viewControllers.first as? SourcesViewController
        #if os(iOS)
        self.selectedIndex = Tab.myApps.rawValue
        #endif''')
want(vc, '        // Allows us to intercept delegate callbacks.',
     '''        #if os(iOS)
        let signer = UIBarButtonItem(title: "Signer", style: .done, target: self, action: #selector(ouvrirSignatureFR(_:)))
        signer.accessibilityLabel = "Signer un IPA"
        signer.accessibilityIdentifier = "fr.signature.ouvrir"
        self.navigationItem.leftBarButtonItem = signer
        #endif
        // Allows us to intercept delegate callbacks.''')
with (root/vc).open('a') as f:
    f.write('\n'+(base/'SignatureFR.swift').read_text())
# Le programme d’installation utilise le nom et l’identifiant d’origine pour trouver le jumelage.
info=root/'AltStore/Info.plist'
meta=plistlib.loads(info.read_bytes())
meta['CFBundleDisplayName']='SideStore'
meta['SignatureFREdition']='1.0'
meta['SignatureFRBase']='613382511840fe3a8bcbb604eeb16edee492ce8e'
meta['NSLocalNetworkUsageDescription']='SideStore peut détecter les services Bonjour du réseau local. Cette autorisation est facultative pour les fonctions de base.'
for k in ('NSLocationWhenInUseUsageDescription','NSLocationAlwaysAndWhenInUseUsageDescription'):
    if k in meta: meta[k]='SideStore peut utiliser la localisation pour maintenir les tâches en arrière-plan.'
assert meta.get('UIFileSharingEnabled') and meta.get('LSSupportsOpeningDocumentsInPlace')
info.write_bytes(plistlib.dumps(meta,sort_keys=False))

# La signature utilise les identités gérées par SideStore et le trousseau.
# Ne pas recopier le conteneur de clé privée comme ressource dans les apps.
ops='SideStore/Core/Operations/PipelineOperations/'
embed=root/ops/'EmbedSigningCertOperation.swift'
data=embed.read_text()
mark=data.index('        // 1. Resolve the certificate')
assert 'CertificateManager.convert(' in data[mark:]
embed.write_text(data[:mark]+'''        // Édition FR : contrôle de présence uniquement. Le moteur de signature
        // obtient le certificat du contexte, sans copier sa clé dans le paquet.
        guard self.context.targetSigningCertificate != nil else {
            throw OperationError.invalidParameters("Certificat de signature manquant.")
        }
        self.setProgress(100)
    }
}
''')
resign=ops+'ResignAppOperation.swift'
want(resign,'''                let certURL = appBundle.fileURL.appendingPathComponent("ALTCertificate.p12")
                try activeCert.p12Data.write(to: certURL, options: .atomic)''',
             '''                // Le certificat actif reste dans le trousseau, y compris au renouvellement de SideStore.''')
want(resign,'        let infoDictionary = appBundle.infoPlist',
    '''        // Retirer une ancienne copie éventuelle dans la zone temporaire de signature.
        let staged = appBundleURL.resolvingSymlinksInPath().standardizedFileURL
        let work = self.context.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        guard staged.deletingLastPathComponent().path == work.path else {
            throw OperationError.invalidParameters("Emplacement de préparation invalide.")
        }
        let oldP12 = staged.appendingPathComponent("ALTCertificate.p12")
        if FileManager.default.fileExists(atPath: oldP12.path) {
            let resource = try oldP12.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard resource.isRegularFile == true, resource.isSymbolicLink != true else {
                throw OperationError.invalidParameters("Ressource de certificat non valide.")
            }
            try FileManager.default.removeItem(at: oldP12)
        }
        let infoDictionary = appBundle.infoPlist''')
export=root/ops/'ExportResignedIpaOperation.swift'
s=export.read_text()
a=s.index('        let destPath = ')
b=s.index('        self.setProgress(100)',a)
export.write_text(s[:a]+'''        guard !isSideBackup, !resignedAppBundle.isAltStoreApp else {
            self.setProgress(100)
            return sourceURL
        }
        let folder = resignedAppsURL.resolvingSymlinksInPath().standardizedFileURL
        guard folder.deletingLastPathComponent().path == documentsURL.resolvingSymlinksInPath().standardizedFileURL.path else {
            throw OperationError.invalidParameters("Dossier d’export invalide.")
        }
        let safe = String(resignedAppBundle.name.unicodeScalars.prefix(46).map {
            CharacterSet.alphanumerics.contains($0) ? Character(String($0)) : "-"
        })
        let fileName = (safe.isEmpty ? "App" : safe) + "-" + String(UUID().uuidString.prefix(8)) + ".ipa"
        let destinationURL = folder.appendingPathComponent(String(fileName))
        self.setProgress(70)
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
''' +s[b:])
for file in (embed, root/resign):
    assert 'p12Data.write' not in file.read_text()
assert 'try await self.resignAppBundle' in (root/resign).read_text() or 'try await resignAppBundle' in (root/resign).read_text()
assert 'targetSigningCertificate' in (root/resign).read_text()
assert 'isExportResignedAppEnabled): false' in (root/'AltStore/Core/Extensions/UserDefaults+AltStore.swift').read_text()
assert 'Signer un IPA' in (root/vc).read_text()
assert 'Mes apps' in (root/'AltStore/iOS/Main.storyboard').read_text()
print("Accès rapide, jumelage, signature et export facultatif prêts.")
