import Foundation
import Network

/// Tiny HTTP endpoint on 127.0.0.1 so the Claude connector (MCP) can read and change tasks
/// without touching Tick's protected App Group folder. Loopback only — nothing outside this Mac can reach it.
///   GET /tasks   → the tasks file
///   PUT /tasks   → replace all tasks (body: {"version":1,"tasks":[…]})
/// Every request must carry "X-Tick: 1". Web pages can't add that header without a CORS
/// preflight, which this server never answers, so websites can't poke it.
final class LocalServer {
    static let shared = LocalServer()
    static let port: UInt16 = 47321

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "tick.localserver")

    private struct Request {
        let method: String
        let path: String
        let headers: [String: String]
        let body: Data
    }

    private struct TasksFile: Decodable {
        var tasks: [TaskItem]
    }

    func start() {
        guard listener == nil, let port = NWEndpoint.Port(rawValue: Self.port) else { return }
        do {
            let params = NWParameters.tcp
            params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: port)
            params.allowLocalEndpointReuse = true
            let l = try NWListener(using: params)
            l.newConnectionHandler = { [weak self] c in self?.accept(c) }
            l.start(queue: queue)
            listener = l
        } catch {
            NSLog("Tick: local server could not start: \(error)")
        }
    }

    private func accept(_ c: NWConnection) {
        c.start(queue: queue)
        receive(c, buffer: Data())
    }

    private func receive(_ c: NWConnection, buffer: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, done, err in
            guard let self else { return }
            var buf = buffer
            if let data { buf.append(data) }
            if let req = Self.parse(buf) {
                self.respond(c, req)
            } else if done || err != nil || buf.count > (8 << 20) {
                c.cancel()
            } else {
                self.receive(c, buffer: buf)
            }
        }
    }

    private static func parse(_ d: Data) -> Request? {
        guard let end = d.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: d[d.startIndex..<end.lowerBound], as: UTF8.self)
        var lines = head.components(separatedBy: "\r\n")
        guard !lines.isEmpty else { return nil }
        let first = lines.removeFirst().split(separator: " ")
        guard first.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for l in lines {
            guard let i = l.firstIndex(of: ":") else { continue }
            let key = String(l[l.startIndex..<i]).lowercased()
            headers[key] = String(l[l.index(after: i)...]).trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = end.upperBound
        guard d.endIndex - bodyStart >= length else { return nil }
        let body = Data(d[bodyStart..<(bodyStart + length)])
        return Request(method: String(first[0]), path: String(first[1]), headers: headers, body: body)
    }

    private func respond(_ c: NWConnection, _ r: Request) {
        guard r.headers["x-tick"] == "1" else {
            send(c, 403, Data(#"{"error":"forbidden"}"#.utf8))
            return
        }
        switch (r.method, r.path) {
        case ("GET", "/tasks"):
            let data = (try? Data(contentsOf: TaskStore.shared.url)) ?? Data(#"{"version":1,"tasks":[]}"#.utf8)
            send(c, 200, data)
        case ("PUT", "/tasks"):
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            guard let file = try? dec.decode(TasksFile.self, from: r.body) else {
                send(c, 400, Data(#"{"error":"bad tasks json"}"#.utf8))
                return
            }
            DispatchQueue.main.sync { AppModel.shared.replaceAll(file.tasks) }
            send(c, 200, Data(#"{"ok":true}"#.utf8))
        default:
            send(c, 404, Data(#"{"error":"not found"}"#.utf8))
        }
    }

    private func send(_ c: NWConnection, _ code: Int, _ body: Data) {
        let reason = [200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found"][code] ?? "OK"
        let head = "HTTP/1.1 \(code) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        c.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in c.cancel() })
    }
}
