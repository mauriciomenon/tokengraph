import Charts
import SwiftUI
import TokenGraphCore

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
                        ForEach($store.panels) { $panel in
                            PanelCard(
                                store: store,
                                panel: $panel,
                                showToolPicker: panel.id == store.panels.first(where: { !$0.isCollapsed })?.id
                            )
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
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.undo()
                } label: {
                    Label("Desfazer", systemImage: "arrow.uturn.backward")
                }
                .disabled(!store.canUndo)
                .help("Desfaz as últimas 5 alterações de painéis ou período")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.redraw()
                } label: {
                    if store.isRedrawing {
                        Label("Redesenhado", systemImage: "checkmark")
                    } else {
                        Text("Redesenhar")
                    }
                }
                .disabled(store.isRedrawing)
                .help("Redesenha os gráficos com os dados já em memória")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await store.refreshFromDisk(force: false, refreshRemote: true) }
                } label: {
                    if store.isRefreshingDisk {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Atualizar dados")
                    }
                }
                .disabled(store.isRefreshingDisk)
                .help(
                    """
                        Consulta Cursor e le somente fontes locais alteradas. A interface continua \
                        usavel enquanto carrega.
                        """
                )
                .contextMenu {
                    Button("Reler todas as fontes") {
                        Task { await store.refreshFromDisk(force: true, refreshRemote: true) }
                    }
                    .help("Ignora o cache e reconstrui os dados a partir de todas as fontes. Pode demorar.")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Paineis") {
                    Button("Recolher todos") { store.setPanelsCollapsed(true) }
                        .disabled(store.panels.isEmpty)
                    Button("Expandir todos") { store.setPanelsCollapsed(false) }
                        .disabled(store.panels.isEmpty)
                    Menu("Reabrir") {
                        ForEach(store.closedPanels) { closed in
                            Button(closed.title) { store.reopenPanel(closed.id) }
                        }
                    }
                    .disabled(store.closedPanels.isEmpty)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Novo painel") {
                    store.addPanel()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .task {
            await store.bootstrap()
        }
        .onChange(of: scenePhase) { _, phase in
            // Grava o layout pendente antes de a janela perder o primeiro plano,
            // para o debounce nao perder a ultima edicao ao encerrar.
            if phase != .active { store.flushPanelLayout() }
        }
        .sheet(isPresented: $store.showingAbout) {
            AboutView()
        }
    }
}
