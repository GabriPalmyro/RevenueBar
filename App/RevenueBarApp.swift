import SwiftUI
import WidgetKit

@main
struct RevenueBarApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
            .defaultSize(width: 560, height: 520)
    }
}

struct ContentView: View {
    @State private var projects = Store.loadProjects()
    @State private var snaps = Store.loadSnapshots()
    @State private var loading = false
    @State private var showHelp = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("RevenueBar").font(.title2.bold())
                Button { showHelp.toggle() } label: { Image(systemName: "info.circle") }
                    .buttonStyle(.borderless)
                    .help("Como pegar o Project ID e a API key")
                    .popover(isPresented: $showHelp, arrowEdge: .bottom) { HelpView() }
                Spacer()
                Button(loading ? "Atualizando…" : "Atualizar") { Task { await refresh() } }
                    .disabled(loading || projects.isEmpty)
            }

            List {
                ForEach($projects) { $p in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            TextField("Nome (ex: Heat Game)", text: $p.name).textFieldStyle(.roundedBorder)
                            Button(role: .destructive) { projects.removeAll { $0.id == p.id }; save() } label: {
                                Image(systemName: "trash")
                            }.buttonStyle(.borderless)
                        }
                        TextField("project_id (proj...)", text: $p.projectID).textFieldStyle(.roundedBorder)
                        SecureField("Chave secreta v2 (sk_...)", text: $p.apiKey).textFieldStyle(.roundedBorder)
                        if let s = snaps.first(where: { $0.id == p.id }) {
                            if let e = s.error { Text(e).foregroundStyle(.red).font(.caption) }
                            else if let m = s.metrics {
                                Text("MRR \(money(m.mrr))  ·  receita 28d \(money(m.revenue28))  ·  \(count(m.activeSubscriptions)) assinaturas")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }.padding(.vertical, 6)
                }
            }

            HStack {
                Button("Adicionar projeto") {
                    projects.append(RCProject(name: "", projectID: "", apiKey: ""))
                }
                Spacer()
                Button("Salvar e atualizar") { save(); Task { await refresh() } }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .onAppear { if !projects.isEmpty { Task { await refresh() } } }
    }

    func save() { Store.saveProjects(projects) }

    func refresh() async {
        loading = true
        save()
        let result = await RCClient.fetchAll(projects.filter { !$0.projectID.isEmpty && !$0.apiKey.isEmpty })
        Store.saveSnapshots(result)
        snaps = result
        WidgetCenter.shared.reloadAllTimelines()
        loading = false
    }
}


struct HelpView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Project ID").font(.headline)
            Text("Abra o projeto no dashboard do RevenueCat (app.revenuecat.com). O ID é o trecho que começa com proj na URL, por exemplo .../projects/proj1ab2c3d4/overview.")
            Text("API key").font(.headline)
            Text("No projeto: Project settings > API keys > + New secret API key. Escolha a versão V2, dê permissão de leitura para Charts & Metrics e copie a chave (começa com sk_). Ela só aparece uma vez.")
            Text("Uma chave por projeto. Ela fica só neste Mac.").foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 340)
    }
}
