// Édition indépendante, 20 décembre 2026. Licence AGPL-3.0.
// Intégré dans MyAppsViewController.swift, dans la cible iOS uniquement.
#if os(iOS)
@MainActor
private struct SignatureFR: SwiftUI.View {
    enum Choice { case files, link, renew, close }
    let choose: @MainActor (Choice) -> Void
    init(choose: @escaping @MainActor (Choice) -> Void) { self.choose = choose }
    @Environment(\.scenePhase) private var phase
    @State private var pairing = PairingFileManager.shared.hasPairingFile()
    @State private var account = AuthManager.shared.isAuthenticated
    @State private var connected: Bool?
    @State private var keepCopy = UserDefaults.standard.isExportResignedAppEnabled
    @State private var showRenew = false
    @State private var showVPNHelp = false
    @State private var busy = false

    private func finish(_ choice: Choice) {
        guard !busy else { return }
        busy = true
        choose(choice)
    }

    private func status(_ title: String, _ detail: String, _ ok: Bool?) -> some SwiftUI.View {
        HStack(spacing: 12) {
            Image(systemName: ok == true ? "checkmark.circle.fill" : ok == false ? "exclamationmark.circle" : "clock")
                .foregroundColor(ok == true ? .green : ok == false ? .orange : .secondary)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            Text(detail).font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.trailing)
        }.accessibilityElement(children: .combine)
    }

    private func enableVPN() {
        guard let link = URL(string: "localdevvpn://enable?scheme=sidestore") else { return }
        UIApplication.shared.open(link, options: [:]) { success in
            if !success { showVPNHelp = true }
        }
    }

    private var sourceSection: some SwiftUI.View {
        SwiftUI.Section {
            SwiftUI.Button(action: { finish(.files) }) {
                HStack(spacing: 12) {
                    Image(systemName: "folder.fill").font(.title2).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Choisir un IPA").font(.headline)
                        Text("Sur mon iPhone ou iCloud Drive").font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                }.padding(.vertical, 7).contentShape(Rectangle())
            }
            SwiftUI.Button(action: { finish(.link) }) {
                SwiftUI.Label("Utiliser un lien direct", systemImage: "link")
            }
        } footer: {
            Text("Vérifie la provenance du fichier. Une signature permet l’installation sans garantir la sécurité de l’app.")
        }
    }

    private var stateSection: some SwiftUI.View {
        SwiftUI.Section {
            status("Compte Apple", account ? "Connecté" : "À connecter", account)
            status("Jumelage", pairing ? "Fichier présent" : "Fichier absent", pairing)
            status("Accès à l’iPhone", connected == nil ? "Vérification…" : connected == true ? "Disponible" : "À vérifier", connected)
            SwiftUI.Button(action: enableVPN) {
                SwiftUI.Label("Activer LocalDevVPN", systemImage: "network")
            }
        } header: {
            Text("Avant de signer")
        } footer: {
            if !pairing {
                Text("Sur le PC, dans iloader, ouvre Gérer le fichier de jumelage et clique sur Placer à côté de SideStore. Rouvre ensuite l’app.")
            } else if !account {
                Text("Ouvre Réglages dans SideStore et connecte-toi au même compte Apple que dans iloader.")
            } else {
                Text("Garde le Wi-Fi et LocalDevVPN actifs pendant la signature. Au premier lancement, renouvelle SideStore avant d’ajouter une app.")
            }
        }
    }

    private var storageSection: some SwiftUI.View {
        SwiftUI.Section {
            Toggle("Garder les IPA signés", isOn: $keepCopy)
                .onChange(of: keepCopy) { value in UserDefaults.standard.isExportResignedAppEnabled = value }
        } footer: {
            if keepCopy {
                Text("Les prochaines copies privées iront dans Fichiers › Sur mon iPhone › SideStore › ResignedApps. Elles contiennent un profil lié à ton appareil. Ne les partage pas.")
            } else {
                Text("Optionnel. Une copie de chaque nouvelle signature occupe de l’espace sur ton iPhone. Les copies existantes sont conservées.")
            }
        }
    }

    private var refreshSection: some SwiftUI.View {
        SwiftUI.Section {
            SwiftUI.Button(action: { showRenew = true }) {
                SwiftUI.Label("Tout renouveler", systemImage: "arrow.triangle.2.circlepath")
            }
        } footer: {
            Text("Compte gratuit · 3 apps actives, SideStore compris. Renouvelle avant 7 jours. Dans Mes apps, touche le compteur pour renouveler une seule app.")
        }
    }

    var body: some SwiftUI.View {
        NavigationView {
            List {
                sourceSection
                stateSection
                storageSection
                refreshSection
                SwiftUI.Section {
                    Link(destination: URL(string: "https://github.com/nicolas2638/auralis-ios/tree/signature-ipa-fr")!) {
                        SwiftUI.Label("Code source de cette édition", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                } footer: {
                    Text("SideStore FR · Édition indépendante 1.0\nProjet SideStore et contributeurs · AGPLv3")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Signer un IPA")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SwiftUI.Button("Fermer") { finish(.close) }
                }
            }
            .disabled(busy)
            .alert("Renouveler les apps actives ?", isPresented: $showRenew) {
                SwiftUI.Button("Tout renouveler") { finish(.renew) }
                SwiftUI.Button("Annuler", role: .cancel) {}
            } message: {
                Text("Pendant son propre renouvellement, SideStore peut se fermer. Rouvre-le une fois l’installation terminée.")
            }
            .alert("LocalDevVPN est indisponible", isPresented: $showVPNHelp) {
                SwiftUI.Button("Voir sur l’App Store") {
                    if let url = URL(string: "https://apps.apple.com/app/id6755608044") {
                        UIApplication.shared.open(url)
                    }
                }
                SwiftUI.Button("Fermer", role: .cancel) {}
            }
            .task(id: phase) {
                guard phase == .active else { return }
                pairing = PairingFileManager.shared.hasPairingFile()
                account = AuthManager.shared.isAuthenticated
                connected = nil
                let result = await isMinimuxerReady()
                guard !Task.isCancelled else { return }
                if case .success(true) = result { connected = true } else { connected = false }
            }
        }.navigationViewStyle(.stack)
    }
}

private extension MyAppsViewController {
    @objc func ouvrirSignatureFR(_ sender: UIBarButtonItem) {
        guard presentedViewController == nil else { return }
        let screen = SignatureFR { [weak self] choice in
            guard let self else { return }
            self.dismiss(animated: true) { [weak self] in
                guard let self else { return }
                switch choice {
                case .files:
                    self.presentDocumentPicker()
                case .link:
                    InstallAppDialog.presentSourceSelection(
                        from: self, barButtonItem: sender, mode: .url,
                        onChooseFiles: { [weak self] in self?.presentDocumentPicker() },
                        onConfirm: { [weak self] url in self?.sideloadApp(at: url) { _ in } }
                    )
                case .renew:
                    if !self.isRefreshingAllApps { self.refreshAllApps(sender) }
                case .close:
                    break
                }
            }
        }
        let controller = UIHostingController(rootView: screen)
        controller.modalPresentationStyle = .pageSheet
        controller.sheetPresentationController?.prefersGrabberVisible = true
        self.present(controller, animated: true)
    }
}
#endif
