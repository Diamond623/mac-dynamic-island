import Foundation
import SQLite3

/// Account-free NetEase catalog lookup. The desktop app does not need to
/// expose its window or its account data for MacDynamicIsland to use the same catalog.
enum NetEaseLyrics {
    static let playerID = "netease"
    static let bundleID = "com.netease.163music"

    private struct Search: Decodable {
        let code: Int?
        struct Results: Decodable { let songs: [Song]? }
        struct Song: Decodable {
            struct Name: Decodable { let name: String }
            let id: Int64
            let name: String
            let duration: Double
            let artists: [Name]
            let album: Name?

            private enum CodingKeys: String, CodingKey { case id, name, duration, artists, album }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                if let numeric = try? values.decode(Int64.self, forKey: .id) {
                    id = numeric
                } else {
                    let stored = try values.decode(String.self, forKey: .id)
                    guard let numeric = Int64(stored) else {
                        throw DecodingError.dataCorruptedError(forKey: .id, in: values,
                                                               debugDescription: "Expected a numeric song identifier")
                    }
                    id = numeric
                }
                name = try values.decode(String.self, forKey: .name)
                duration = try values.decode(Double.self, forKey: .duration)
                artists = try values.decode([Name].self, forKey: .artists)
                album = try values.decodeIfPresent(Name.self, forKey: .album)
            }
        }
        let result: Results?
    }

    private struct Response: Decodable {
        struct Entry: Decodable { let lyric: String? }
        let lrc: Entry?
        let yrc: Entry?
        let tlyric: Entry?
        let ytlrc: Entry?
    }

    private struct CreditRecord: Decodable {
        struct Part: Decodable { let tx: String }
        let t: Double
        let c: [Part]
    }

    static func lookUp(_ identity: LocalTrackIdentity) async throws -> LyricTimeline? {
        if let localTrack = match(cachedTracks(title: identity.title), to: identity),
           let timeline = try await lyrics(id: localTrack.id) {
            return timeline
        }

        let search: Search = try await request("/api/search/get/web", [
            "s": [identity.title, identity.artist].filter { !$0.isEmpty }.joined(separator: " "),
            "type": "1", "limit": "12"
        ])
        guard search.code == nil || search.code == 200 else { throw URLError(.badServerResponse) }
        guard let song = match(search.result?.songs ?? [], to: identity) else { return nil }
        return try await lyrics(id: song.id)
    }

    // NetEase's desktop catalog caches public song metadata separately from
    // account data. Only rows with the current title are read, in read-only mode.
    private static func cachedTracks(title: String) -> [Search.Song] {
        let path = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/\(bundleID)/Data/Documents/storage/sqlite_storage.sqlite3")
        guard FileManager.default.isReadableFile(atPath: path.path) else { return [] }
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(path.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return [] }
        let query = """
            SELECT jsonStr FROM dbTrack
            WHERE CASE WHEN json_valid(jsonStr) THEN json_extract(jsonStr, '$.name') END = ? COLLATE NOCASE
            LIMIT 50
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, query, -1, &statement, nil) == SQLITE_OK else { return [] }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(statement, 1, title, -1, transient) == SQLITE_OK else { return [] }
        var tracks: [Search.Song] = []
        let decoder = JSONDecoder()
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let bytes = sqlite3_column_text(statement, 0) else { continue }
            let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0)))
            if let song = try? decoder.decode(Search.Song.self, from: data) { tracks.append(song) }
        }
        return tracks
    }

    private static func match(_ candidates: [Search.Song], to identity: LocalTrackIdentity) -> Search.Song? {
        let title = normalized(identity.title)
        // Media sessions sometimes report a slash-delimited artist list.
        let artists = Set(identity.artist.split(separator: "/").map { normalized(String($0)) })
        let album = normalized(identity.album)
        return candidates.filter { candidate in
            normalized(candidate.name) == title
                && abs(candidate.duration / 1000 - identity.duration) <= 2
                && (artists.isEmpty || candidate.artists.contains { artists.contains(normalized($0.name)) })
        }.min { a, b in
            let aMatches = !album.isEmpty && a.album.map { normalized($0.name) } == album
            let bMatches = !album.isEmpty && b.album.map { normalized($0.name) } == album
            if aMatches != bMatches { return aMatches }
            return abs(a.duration / 1000 - identity.duration) < abs(b.duration / 1000 - identity.duration)
        }
    }

    private static func lyrics(id: Int64) async throws -> LyricTimeline? {
        let response: Response = try await request("/api/song/lyric/v1", [
            "id": String(id), "lv": "-1", "yv": "-1", "tv": "-1", "ytv": "-1"
        ])
        let lrc = response.lrc?.lyric
        let yrc = response.yrc?.lyric
        let ordinary = lrcLines(lrc)
        let words = wordLines(yrc)
        let structured = creditRecords(lrc) + creditRecords(yrc)
        let credits = (ordinary + words).flatMap { line in
            line.text.split(whereSeparator: \.isNewline).compactMap { row -> LyricsStore.Line? in
                let text = String(row)
                guard isCredit(text) else { return nil }
                return LyricsStore.Line(at: line.at, text: text, isCredit: true)
            }
        } + structured

        let timedTranslation = lrcLines(response.ytlrc?.lyric)
        let translations = timedTranslation.isEmpty ? lrcLines(response.tlyric?.lyric) : timedTranslation
        let sung = (words.isEmpty ? ordinary : words).compactMap { line -> LyricsStore.Line? in
            guard let original = line.text.split(whereSeparator: \.isNewline).first,
                  !isCredit(String(original)) else { return nil }
            var line = line
            line.text = String(original)
            if let translated = translations.min(by: { abs($0.at - line.at) < abs($1.at - line.at) }),
               abs(translated.at - line.at) <= 0.3, !isCredit(translated.text),
               translated.text != line.text {
                line.text += "\n" + translated.text
            }
            return line
        }
        let lines = mergeCredits(credits, with: sung)
        guard !lines.isEmpty else { return nil }
        return LyricTimeline(lines: lines, granularity: lines.contains { !$0.words.isEmpty } ? .word : .line)
    }

    private static func isCredit(_ text: String) -> Bool {
        let label = text.trimmingCharacters(in: .whitespaces)
        return label.firstMatch(of: #/^(作[词詞曲]|[编編]曲|[编編]配|[词詞]曲|制作人?|製作人?|混音|母[带帶]|[录錄]音|和[声聲]|[监監]制|吉他|[钢鋼]琴|鼓手?|[贝貝]斯|弦[乐樂]|出品|发行|發行|OP|SP|lyrics by|composed by|arranged by|produced by|producer|mixed by|mastered by)\s*[:：]/#) != nil
    }

    private static func creditRecords(_ raw: String?) -> [LyricsStore.Line] {
        guard let raw else { return [] }
        let decoder = JSONDecoder()
        return raw.split(whereSeparator: \.isNewline).compactMap { row in
            guard row.first == "{",
                  let credit = try? decoder.decode(CreditRecord.self, from: Data(row.utf8)),
                  credit.t >= 0 else { return nil }
            let text = credit.c.map(\.tx).joined().trimmingCharacters(in: .whitespaces)
            guard isCredit(text) else { return nil }
            return LyricsStore.Line(at: credit.t / 1000, text: text, isCredit: true)
        }
    }

    /// Preserve every credit, including multiple credits sharing one stamp.
    /// Give a group its own slots in the time before the next supplied row.
    private static func mergeCredits(_ credits: [LyricsStore.Line], with sung: [LyricsStore.Line]) -> [LyricsStore.Line] {
        var seen = Set<String>()
        let groups = Dictionary(grouping: credits.filter { seen.insert($0.text).inserted }, by: \.at)
        let times = Set(groups.keys).union(sung.map(\.at)).sorted()
        let songsByTime = Dictionary(grouping: sung, by: \.at)
        var result: [LyricsStore.Line] = []
        for (index, time) in times.enumerated() {
            let rows = groups[time, default: []]
            let lyrics = songsByTime[time, default: []]
            let next = index + 1 < times.count ? times[index + 1] : time + 3 * Double(rows.count)
            // If credits and a sung line share a stamp, retain the sung time
            // and place the credits in the gap before the next row.
            result.append(contentsOf: lyrics)
            let slots = rows.count + (lyrics.isEmpty ? 0 : 1)
            let step = slots == 0 ? 0 : min(3, (next - time) / Double(slots))
            for (offset, credit) in rows.enumerated() {
                var row = credit
                row.at = time + Double(offset + (lyrics.isEmpty ? 0 : 1)) * step
                result.append(row)
            }
        }
        return result
    }

    private static func lrcLines(_ lrc: String?) -> [LyricsStore.Line] {
        guard let lrc else { return [] }
        return LocalLyricsDocument.parseRepairing(lrc)?.timeline(documentID: nil).lines ?? []
    }

    private static func wordLines(_ yrc: String?) -> [LyricsStore.Line] {
        guard let yrc else { return [] }
        let linePattern = #/^\[(\d+),(\d+)\](.*)$/#
        let wordPattern = #/\((\d+),(\d+),\d+\)([^\(]*(?:\((?!\d+,\d+,\d+\))[^\(]*)*)/#
        return yrc.split(whereSeparator: \.isNewline).compactMap { row in
            guard let line = row.wholeMatch(of: linePattern),
                  let start = Double(line.1), let duration = Double(line.2) else { return nil }
            let words = line.3.matches(of: wordPattern).compactMap { piece -> LyricWord? in
                guard let at = Double(piece.1), let length = Double(piece.2), !piece.3.isEmpty else { return nil }
                return LyricWord(at: at / 1000, text: String(piece.3), end: (at + length) / 1000)
            }
            guard !words.isEmpty else { return nil }
            return LyricsStore.Line(at: start / 1000, text: words.map(\.text).joined(),
                                    words: words, end: (start + duration) / 1000)
        }.sorted { $0.at < $1.at }
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func request<Value: Decodable>(_ path: String, _ query: [String: String]) async throws -> Value {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "music.163.com"
        components.path = path
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 5))
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(Value.self, from: data)
    }
}
