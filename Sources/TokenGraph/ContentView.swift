import Charts
import AppKit
import SwiftUI
import TokenGraphCore
import os

public struct ContentView: View {
    @Bindable var store: UsageStore
    @Environment(\.scenePhase) private var scenePhase

    public init(store: UsageStore) {
        self.store = store
    }

    public var body: some View {
        NavigationSplitView {
            SidebarView(store: store)
                .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 400)
        } detail: {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        DiscoveryCard(store: store)
                        ForEach($store.panels) { $panel in
                            PanelCard(store: store, panel: $panel)
                                .id(panel.id)
                        }
                    }
                    .padding(12)
                    .id(store.redrawToken)
                }
                .background(store.settings.theme.background)
                .navigationTitle("TokenGraph")
                .onChange(of: store.lastAddedPanelID) { _, newID in
                    guard let newID else { return }
                    withAnimation(.snappy) {
                        proxy.scrollTo(newID, anchor: .top)
                    }
                }
            }
        }
        .background(store.settings.theme.background)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .modifier(HideSystemTitle())
        .toolbar {
            ToolbarItem(placement: .principal) {
                TitleStatusView(store: store)
            }
            ToolbarItem(placement: .navigation) {
                Button {
                    store.undo()
                } label: {
                    Label("Desfazer", systemImage: "arrow.uturn.backward")
                }
                .disabled(!store.canUndo)
                .help("Desfazer")
            }
            ToolbarItem(placement: .navigation) {
                Button {
                    store.redo()
                } label: {
                    Label("Refazer", systemImage: "arrow.uturn.forward")
                }
                .disabled(!store.canRedo)
                .help("Refazer")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await store.refreshFromDisk(force: false, refreshRemote: true) }
                } label: {
                    if store.isRefreshingDisk {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Atualizar dados", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .disabled(store.isRefreshingDisk)
                .help("Atualizar dados")
                .contextMenu {
                    Button("Reler todas as fontes") {
                        Task { await store.refreshFromDisk(force: true, refreshRemote: true) }
                    }
                    .help("Ignora o cache e reconstrói os dados a partir de todas as fontes. Pode demorar.")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Recolher todos") { store.setPanelsCollapsed(true) }
                        .disabled(store.panels.isEmpty)
                    Button("Expandir todos") { store.setPanelsCollapsed(false) }
                        .disabled(store.panels.isEmpty)
                    Divider()
                    Button("Organizar painéis") { store.organizePanels() }
                        .disabled(store.panels.isEmpty)
                    Button("Abrir gráficos principais") { store.openMainPanels() }
                } label: {
                    Label("Painéis", systemImage: "rectangle.stack")
                }
                .help("Organiza, recolhe ou expande os painéis")
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    ForEach(ChartKind.allCases) { kind in
                        Button(kind.title) { store.addPanelOnce(kind: kind) }
                    }
                    Divider()
                    Menu("Reabrir") {
                        ForEach(store.closedPanelsInOrganizationOrder) { closed in
                            Button(closed.title) { store.reopenPanel(closed.id) }
                        }
                    }
                    .disabled(store.closedPanels.isEmpty)
                } label: {
                    Label("Novo painel", systemImage: "plus")
                }
                .help("Novo painel: escolha o tipo de gráfico")
            }
        }
        .task {
            store.startBackgroundRefresh()
            store.startBackupSchedule()
            await varreduraDeExportSePedida()
        }
        .task(id: store.settings.autoRefreshMinutes) {
            // Atualizacao automatica leve: recarga por stamps em intervalo
            // configuravel (piso 10 min; adaptativo pela duracao medida).
            while !Task.isCancelled {
                guard let minutes = store.effectiveAutoRefreshMinutes else { return }
                do { try await Task.sleep(for: .seconds(minutes * 60)) } catch { return }
                guard !Task.isCancelled else { return }
                await store.runAutoRefresh()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // Grava o layout pendente antes de a janela perder o primeiro plano,
            // para o debounce nao perder a ultima edicao ao encerrar.
            if phase != .active {
                store.flushPanelLayout()
                store.flushSettings()
            } else {
                // "Hoje"/"Mes atual"/"Ano atual" reancoram ao voltar para o
                // primeiro plano: o getter de periodo e puro, entao a virada do
                // dia so entra aqui ou na proxima recarga.
                store.slideCurrentPeriodIfNeeded()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            // Encerrar pelo menu (Cmd+Q) nao passa por scenePhase: grava o que
            // estiver pendente do debounce antes do processo terminar.
            store.flushPanelLayout()
            store.flushSettings()
            UsageStore.waitForDiscoveryWrites()
        }
        .sheet(isPresented: $store.showingAbout) {
            AboutView()
        }
    }
}

extension ContentView {
    /// Varredura de conferencia: com TG_VARREDURA_EXPORT=<pasta> ao abrir o app,
    /// exporta os paineis em todos os periodos (com e sem tema) depois da primeira
    /// carga e grava `<pasta>/.pronto`. Sem a variavel, nada acontece.
    func varreduraDeExportSePedida() async {
        guard let caminho = ProcessInfo.processInfo.environment["TG_VARREDURA_EXPORT"] else { return }
        // Espera a primeira carga, no maximo 10 min; cancelada, sai (sem laco ocioso).
        for _ in 0..<600 where store.isRefreshingDisk || store.events.isEmpty {
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
        }
        let base = URL(fileURLWithPath: caminho, isDirectory: true)
        do {
            if ProcessInfo.processInfo.environment["TG_VARREDURA_TEMAS"] == "1" {
                // Todos os temas, renderizados fora da tela, no periodo atual.
                try await ExportAllCharts.exportar(
                    store: store, base: base, todosOsTemas: true, nomePasta: "todos-os-temas")
            } else {
                try await ExportAllCharts.varrerPeriodos(store: store, base: base)
            }
            FileManager.default.createFile(atPath: base.appendingPathComponent(".pronto").path, contents: nil)
        } catch {
            Logger(subsystem: "br.menon.tokengraph", category: "export").error(
                "varredura de export: \(error.localizedDescription, privacy: .public)")
        }
    }
}
