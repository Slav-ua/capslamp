import Foundation

/// Pressing Esc ends a turn without a Stop event. The session log then ends with
/// a fixed marker, and only that marker is looked for here.
enum Transcript {
    static func endsWithInterrupt(_ path: String) -> Bool {
        guard let file = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? file.close() }
        let size = (try? file.seekToEnd()) ?? 0
        try? file.seek(toOffset: size > 65_536 ? size - 65_536 : 0)
        guard let data = try? file.readToEnd() else { return false }
        for line in data.split(separator: UInt8(ascii: "\n")).reversed() {
            guard let json = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  let type = json["type"] as? String, type == "user" || type == "assistant" else { continue }
            guard type == "user", let message = json["message"] as? [String: Any] else { return false }
            let text = message["content"] as? String
                ?? (message["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.first ?? ""
            return text.hasPrefix("[Request interrupted by user")
        }
        return false
    }
}
