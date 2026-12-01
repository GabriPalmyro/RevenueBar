import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Escolha do app no widget

struct ProjectEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "App"
    static var defaultQuery = ProjectQuery()
    var id: String
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ProjectQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ProjectEntity] {
        all().filter { identifiers.contains($0.id) }
    }
    func suggestedEntities() async throws -> [ProjectEntity] { all() }
    private func all() -> [ProjectEntity] {
        Store.loadProjects().map { ProjectEntity(id: $0.id.uuidString, name: $0.name) }
    }
}

struct SelectProjectIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "App"
    static var description = IntentDescription("Escolha um app, ou deixe vazio para somar todos.")
    @Parameter(title: "App") var project: ProjectEntity?
}

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let title: String
    let metrics: RCMetrics?
    let error: String?
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        var m = RCMetrics()
        let wave = (0..<28).map { 50 + 20 * sin(Double($0) / 3) + Double($0) }
        for k in RCClient.charts { m.series[k] = wave.map { $0 * 20 } }
        return Entry(date: .now, title: "Todos os apps", metrics: m, error: nil)
    }
    func snapshot(for configuration: SelectProjectIntent, in context: Context) async -> Entry {
        context.isPreview ? placeholder(in: context) : entry(for: configuration, snaps: Store.loadSnapshots())
    }
    func timeline(for configuration: SelectProjectIntent, in context: Context) async -> Timeline<Entry> {
        var snaps = Store.loadSnapshots()
        let stale = snaps.isEmpty || snaps.contains { ($0.metrics?.fetchedAt ?? .distantPast) < Date().addingTimeInterval(-10 * 60) }
        let projects = Store.loadProjects().filter { !$0.projectID.isEmpty && !$0.apiKey.isEmpty }
        if stale && !projects.isEmpty {
            let fresh = await RCClient.fetchAll(projects)
            snaps = fresh.map { f in
                if f.metrics == nil, let old = snaps.first(where: { $0.id == f.id })?.metrics {
                    return ProjectSnapshot(id: f.id, name: f.name, metrics: old, error: nil)
                }
                return f
            }
            Store.saveSnapshots(snaps)
        }
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: .now)!
        return Timeline(entries: [entry(for: configuration, snaps: snaps)], policy: .after(next))
    }

    private func entry(for c: SelectProjectIntent, snaps: [ProjectSnapshot]) -> Entry {
        if let sel = c.project, let s = snaps.first(where: { $0.id.uuidString == sel.id }) {
            return Entry(date: .now, title: s.name, metrics: s.metrics, error: s.error)
        }
        let err = snaps.isEmpty ? "Abra o RevenueBar e adicione um projeto" : snaps.compactMap(\.error).first
        return Entry(date: .now, title: "Todos os apps", metrics: combine(snaps), error: combine(snaps) == nil ? err : nil)
    }
}

// MARK: - Views

struct Sparkline: View {
    let values: [Double]
    let color: Color
    var body: some View {
        GeometryReader { g in
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let span = max(hi - lo, 0.0001)
            let pts: [CGPoint] = values.enumerated().map { i, v in
                CGPoint(x: g.size.width * CGFloat(i) / CGFloat(max(values.count - 1, 1)),
                        y: g.size.height * (1 - CGFloat((v - lo) / span) * 0.85) - 2)
            }
            ZStack {
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: CGPoint(x: f.x, y: g.size.height))
                    pts.forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: pts.last!.x, y: g.size.height)); p.closeSubpath()
                }.fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: f); pts.dropFirst().forEach { p.addLine(to: $0) }
                }.stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

struct Card: View {
    let title: String, value: String, caption: String
    let values: [Double], color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            Text(value).font(.system(size: 22, weight: .bold, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
            Text(caption).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
            Sparkline(values: values, color: color).padding(.top, 4)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(.primary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.primary.opacity(0.08)))
    }
}

struct WidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) var family

    func cards(_ m: RCMetrics) -> [Card] {
        let green = Color.green, orange = Color.orange, blue = Color(red: 0.4, green: 0.45, blue: 1)
        return [
            Card(title: "MRR", value: money(m.mrr), caption: "Monthly Recurring Revenue", values: m.series["mrr"] ?? [], color: green),
            Card(title: "Active Subscriptions", value: count(m.activeSubscriptions), caption: "In total", values: m.series["actives"] ?? [], color: green),
            Card(title: "Revenue", value: money(m.revenue28), caption: "Last 28 days", values: m.series["revenue"] ?? [], color: green),
            Card(title: "Active Trials", value: count(m.activeTrials), caption: "In total", values: m.series["trials"] ?? [], color: orange),
            Card(title: "New Customers", value: count(m.newCustomers28), caption: "Last 28 days", values: m.series["customers_new"] ?? [], color: blue),
            Card(title: "Active Customers", value: count(m.activeCustomers), caption: "Last day", values: m.series["customers_active"] ?? [], color: blue),
        ]
    }

    var body: some View {
        if let m = entry.metrics {
            let cs = cards(m)
            VStack(alignment: .leading, spacing: 6) {
                if family != .systemSmall {
                    HStack {
                        Text(entry.title).font(.caption.bold())
                        Spacer()
                        Text(entry.date, style: .time).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                switch family {
                case .systemSmall:
                    cs[0]
                case .systemMedium:
                    HStack(spacing: 6) { cs[0]; cs[1]; cs[2] }
                default:
                    Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                        GridRow { cs[0]; cs[1] }
                        GridRow { cs[2]; cs[3] }
                        GridRow { cs[4]; cs[5] }
                    }
                }
            }
        } else {
            Text(entry.error ?? "Sem dados").font(.caption).foregroundStyle(.secondary)
        }
    }
}

@main
struct RevenueWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "RevenueWidgetV2", intent: SelectProjectIntent.self, provider: Provider()) { entry in
            WidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Receita (gráficos)")
        .description("MRR, assinaturas, trials e clientes dos seus apps no RevenueCat.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
