import Foundation

let appGroupID = "group.com.gabrielpalmyro.revenuebar"

/// Um projeto do RevenueCat (cada app tem o seu project_id e a sua chave secreta v2).
struct RCProject: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var projectID: String   // ex: proj1ab2c3d4
    var apiKey: String      // chave secreta v2 (sk_...)
}

struct RCMetrics: Codable, Hashable {
    /// últimos ~28 dias fechados, uma série por chart
    var series: [String: [Double]] = [:]
    var fetchedAt: Date = Date()

    func last(_ k: String) -> Double? { series[k]?.last }
    func sum(_ k: String) -> Double? { series[k].map { $0.reduce(0, +) } }
    var mrr: Double? { last("mrr") }
    var activeSubscriptions: Double? { last("actives") }
    var activeTrials: Double? { last("trials") }
    var revenue28: Double? { sum("revenue") }
    var newCustomers28: Double? { sum("customers_new") }
    var activeCustomers: Double? { last("customers_active") }
}

struct ProjectSnapshot: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var metrics: RCMetrics?
    var error: String?
}

// MARK: - Armazenamento (config + último snapshot, compartilhado entre app e widget)

enum Store {
    static var dir: URL {
        // home real (fora do container do sandbox), compartilhada por app e widget via exceção de entitlement
        let home = URL(fileURLWithPath: String(cString: getpwuid(getuid()).pointee.pw_dir), isDirectory: true)
        let d = home.appendingPathComponent("Library/Application Support/RevenueBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static var configURL: URL { dir.appendingPathComponent("projects.json") }
    private static var snapURL: URL { dir.appendingPathComponent("snapshot.json") }

    static func loadProjects() -> [RCProject] {
        guard let d = try? Data(contentsOf: configURL) else { return [] }
        return (try? JSONDecoder().decode([RCProject].self, from: d)) ?? []
    }
    static func saveProjects(_ p: [RCProject]) {
        guard let d = try? JSONEncoder().encode(p) else { return }
        try? d.write(to: configURL, options: [.atomic, .completeFileProtection])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configURL.path)
    }
    static func loadSnapshots() -> [ProjectSnapshot] {
        guard let d = try? Data(contentsOf: snapURL) else { return [] }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([ProjectSnapshot].self, from: d)) ?? []
    }
    static func saveSnapshots(_ s: [ProjectSnapshot]) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(s) { try? d.write(to: snapURL, options: .atomic) }
    }
}

// MARK: - Cliente da API v2 (charts)

enum RCClient {
    static let charts = ["mrr", "actives", "trials", "revenue", "customers_new", "customers_active"]

    private struct Chart: Decodable {
        struct V: Decodable { let cohort: Double; let measure: Int?; let value: Double?; let incomplete: Bool? }
        let values: [V]
    }

    static func fetchChart(_ p: RCProject, _ name: String) async throws -> [Double] {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
        let start = f.string(from: Date().addingTimeInterval(-40 * 86400))
        let url = URL(string: "https://api.revenuecat.com/v2/projects/\(p.projectID)/charts/\(name)?start_date=\(start)&resolution=day")!
        var req = URLRequest(url: url)
        req.setValue("Bearer \(p.apiKey)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 25
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw APIError(code: code) }
        let c = try JSONDecoder().decode(Chart.self, from: data)
        let pts = c.values.filter { ($0.measure ?? 0) == 0 && $0.incomplete != true }
            .sorted { $0.cohort < $1.cohort }
            .map { $0.value ?? 0 }
        return Array(pts.suffix(28))
    }
    struct APIError: Error { let code: Int }

    static func fetch(_ p: RCProject) async -> ProjectSnapshot {
        var snap = ProjectSnapshot(id: p.id, name: p.name)
        var m = RCMetrics()
        do {
            for name in charts { m.series[name] = try await fetchChart(p, name) }
            snap.metrics = m
        } catch let e as APIError {
            snap.error = e.code == 401 ? "chave inválida (401)" : e.code == 403 ? "chave sem permissão de charts (403)" : e.code == 429 ? "limite de requisições (429)" : "HTTP \(e.code)"
        } catch { snap.error = "falha de rede" }
        return snap
    }

    static func fetchAll(_ projects: [RCProject]) async -> [ProjectSnapshot] {
        var out: [ProjectSnapshot] = []
        for p in projects { out.append(await fetch(p)) }   // em série: 25 req/min por projeto
        return out
    }
}

/// Soma as séries de vários projetos (alinhadas pelo fim).
func combine(_ snaps: [ProjectSnapshot]) -> RCMetrics? {
    let ms = snaps.compactMap { $0.metrics }
    guard !ms.isEmpty else { return nil }
    var out = RCMetrics()
    for k in RCClient.charts {
        let all = ms.compactMap { $0.series[k] }
        let n = all.map(\.count).max() ?? 0
        out.series[k] = (0..<n).map { i in all.reduce(0) { $0 + ($1.count - n + i >= 0 ? $1[$1.count - n + i] : 0) } }
    }
    return out
}

func money(_ v: Double?) -> String {
    guard let v else { return "–" }
    return v.formatted(.currency(code: "USD").precision(.fractionLength(v >= 1000 ? 0 : 2)))
}
func count(_ v: Double?) -> String { v.map { String(Int($0)) } ?? "–" }
