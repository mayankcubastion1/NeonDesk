import Foundation

/// Per-user locations shared by the app, the stills writer and the screensaver.
public enum LocalPaths {
    /// Test hook: points every NeonDesk path at an isolated directory.
    public static let overrideKey = "NEONDESK_HOME"

    public static var isIsolated: Bool {
        !(ProcessInfo.processInfo.environment[overrideKey] ?? "").isEmpty
    }

    /// The account's real home. Inside the sandboxed screensaver host,
    /// `homeDirectoryForCurrentUser` points at the host's container instead.
    public static let home: URL = {
        if let override = ProcessInfo.processInfo.environment[overrideKey], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true).standardizedFileURL
        }
        let sandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
        if sandboxed, let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }()

    /// Existing theme, companion and backup state.
    public static var legacyState: URL {
        home.appendingPathComponent("NeonDesk/state", isDirectory: true)
    }

    public static var settingsDirectory: URL {
        home.appendingPathComponent("Library/Application Support/NeonDesk", isDirectory: true)
    }
}

public enum SettingsError: Error, Equatable, LocalizedError {
    case tooLong(limit: Int)
    case invalidCharacters
    case noVisibleText
    case invalidCoordinates
    case locationNotFound
    case lookupFailed
    case unsafePath

    public var errorDescription: String? {
        switch self {
        case .tooLong(let limit): return "Use \(limit) characters or fewer."
        case .invalidCharacters: return "That text contains unsupported control or combining characters."
        case .noVisibleText: return "Include at least one visible character."
        case .invalidCoordinates: return "Latitude must be between -90 and 90 and longitude between -180 and 180."
        case .locationNotFound: return "No matching place found. Try another city or enter \"latitude, longitude\"."
        case .lookupFailed: return "Could not reach the location lookup. Check your connection or enter \"latitude, longitude\"."
        case .unsafePath: return "The settings location is not owned by this user."
        }
    }
}

public enum DisplayText {
    public static let nameLimit = 40
    public static let locationLimit = 60

    /// Normalizes user text. Returns "" for blank input.
    public static func validate(_ raw: String, limit: Int = nameLimit) throws -> String {
        guard raw.utf8.count <= limit * 64 else { throw SettingsError.tooLong(limit: limit) }
        var scalars = String.UnicodeScalarView()
        for scalar in raw.precomposedStringWithCanonicalMapping.unicodeScalars {
            if scalar.properties.isWhitespace {
                scalars.append(" ")
                continue
            }
            switch scalar.properties.generalCategory {
            case .control, .surrogate, .unassigned:
                throw SettingsError.invalidCharacters
            case .format:
                // Keep joiners needed by emoji and several scripts; drop bidi overrides and other invisibles.
                let keep = scalar.value == 0x200C || scalar.value == 0x200D || (0xE0020...0xE007F).contains(scalar.value)
                guard keep else { throw SettingsError.invalidCharacters }
            default:
                break
            }
            scalars.append(scalar)
        }
        let text = String(scalars).split(separator: " ").joined(separator: " ")
        if text.isEmpty { return "" }
        guard text.count <= limit else { throw SettingsError.tooLong(limit: limit) }
        guard text.allSatisfy({ $0.unicodeScalars.count <= 12 }) else { throw SettingsError.invalidCharacters }
        let visible = text.unicodeScalars.contains { scalar in
            if scalar.properties.isDefaultIgnorableCodePoint || scalar.value == 0x2800 { return false }
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .enclosingMark, .spacingMark, .format, .spaceSeparator: return false
            default: return true
            }
        }
        guard visible else { throw SettingsError.noVisibleText }
        return text
    }
}

public struct WeatherLocation: Codable, Sendable, Equatable {
    public var name: String
    public var latitude: Double
    public var longitude: Double
    /// IANA identifier, or nil to let the provider pick from the coordinates.
    public var timeZone: String?

    public init(name: String, latitude: Double, longitude: Double, timeZone: String? = nil) throws {
        guard latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude)
        else { throw SettingsError.invalidCoordinates }
        let clean = try DisplayText.validate(name, limit: DisplayText.locationLimit)
        guard !clean.isEmpty else { throw SettingsError.noVisibleText }
        self.name = clean
        self.latitude = latitude
        self.longitude = longitude
        self.timeZone = timeZone.flatMap { TimeZone(identifier: $0) == nil ? nil : $0 }
    }

    /// Parses "latitude, longitude". Returns nil when the text is not coordinate-shaped.
    public static func parseCoordinates(_ raw: String) throws -> WeatherLocation? {
        let parts = raw.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]) else { return nil }
        return try WeatherLocation(name: String(format: "%.2f, %.2f", lat, lon), latitude: lat, longitude: lon)
    }

    func validated() -> WeatherLocation? {
        try? WeatherLocation(name: name, latitude: latitude, longitude: longitude, timeZone: timeZone)
    }
}

public struct UserSettings: Codable, Sendable, Equatable {
    public static let defaultName = "NeonDesk"
    public static let neutral = UserSettings()

    /// Custom display name; nil means the neutral default.
    public var displayName: String?
    /// nil means weather is off.
    public var weatherLocation: WeatherLocation?
    public var spotifyEnabled = false
    public var cursorReminderEnabled = false
    public var transitEnabled = false
    public var setupCompleted = false

    public init() {}

    public var effectiveName: String { displayName ?? Self.defaultName }
    public var hasCustomName: Bool { displayName != nil }
    public var weatherEnabled: Bool { weatherLocation != nil }
    public var needsSetup: Bool { !setupCompleted }

    public mutating func setDisplayName(_ raw: String) throws {
        let clean = try DisplayText.validate(raw)
        displayName = clean.isEmpty ? nil : clean
    }

    /// Back to neutral without showing first-launch setup again.
    public static var reset: UserSettings {
        var settings = UserSettings()
        settings.setupCompleted = true
        return settings
    }

    /// Two-tone split used by the LED theme.
    public var nameParts: (first: String, second: String) {
        guard let displayName else { return ("NEON", "DESK") }
        let words = displayName.uppercased().split(separator: " ").map(String.init)
        guard words.count > 1 else { return (words.first ?? "", "") }
        let total = words.reduce(0) { $0 + $1.count }
        var best = 1
        var bestScore = Int.max
        var left = 0
        for index in 1..<words.count {
            left += words[index - 1].count
            let score = abs(total - 2 * left)
            if score < bestScore {
                bestScore = score
                best = index
            }
        }
        return (words[..<best].joined(separator: " "), words[best...].joined(separator: " "))
    }

    /// What the companion says when clicked.
    public func companionGreeting(weather: WeatherSnapshot?, at date: Date) -> String {
        let detail = (weatherEnabled ? weather?.display : nil) ?? DayPart.label(for: date)
        guard let displayName else { return detail }
        return "Hi, \(displayName)\n\(detail)"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let raw = try? c.decodeIfPresent(String.self, forKey: .displayName) {
            try? setDisplayName(raw)
        }
        weatherLocation = (try? c.decodeIfPresent(WeatherLocation.self, forKey: .weatherLocation))?.validated()
        spotifyEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .spotifyEnabled)) ?? false
        cursorReminderEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .cursorReminderEnabled)) ?? false
        transitEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .transitEnabled)) ?? false
        setupCompleted = (try? c.decodeIfPresent(Bool.self, forKey: .setupCompleted)) ?? false
    }
}

public struct SettingsStore: Sendable {
    public static let shared = SettingsStore(directory: LocalPaths.settingsDirectory)
    public static let didChange = Notification.Name("NeonDesk.settingsDidChange")

    public let directory: URL
    public var fileURL: URL { directory.appendingPathComponent("settings.json") }
    public var transitURL: URL { directory.appendingPathComponent("transits.json") }

    public init(directory: URL) {
        self.directory = directory
    }

    /// Reads a regular file owned by the current user. Symlinks are not followed.
    func readOwned(_ url: URL) -> Data? {
        var dirInfo = stat()
        guard lstat(directory.path, &dirInfo) == 0, (dirInfo.st_mode & S_IFMT) == S_IFDIR, dirInfo.st_uid == getuid() else {
            return nil
        }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_uid == getuid(), info.st_size <= 256 * 1024 else {
            return nil
        }
        return (try? handle.readToEnd()) ?? Data()
    }

    static func decode(_ data: Data?) -> UserSettings {
        guard let data, let settings = try? JSONDecoder().decode(UserSettings.self, from: data) else { return .neutral }
        return settings
    }

    public func load() -> UserSettings {
        Self.decode(readOwned(fileURL))
    }

    public func save(_ settings: UserSettings) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var dirInfo = stat()
        guard lstat(directory.path, &dirInfo) == 0, (dirInfo.st_mode & S_IFMT) == S_IFDIR, dirInfo.st_uid == getuid() else {
            throw SettingsError.unsafePath
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings)
        // Write privately, then swap in atomically so other processes never see a partial file.
        let temp = directory.appendingPathComponent(".settings-\(UUID().uuidString).tmp")
        guard fm.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        guard rename(temp.path, fileURL.path) == 0 else {
            try? fm.removeItem(at: temp)
            throw CocoaError(.fileWriteUnknown)
        }
        // Carries no payload; receivers re-read their own file.
        DistributedNotificationCenter.default().postNotificationName(Self.didChange, object: nil, userInfo: nil, deliverImmediately: true)
    }

    @discardableResult
    public func reset() throws -> UserSettings {
        try save(.reset)
        return .reset
    }
}

/// Cached view of a store that picks up changes written by other processes.
public final class SettingsObserver {
    public let store: SettingsStore
    public private(set) var settings: UserSettings
    private var lastData: Data?
    private var lastCheck: TimeInterval = 0
    private var token: NSObjectProtocol?
    private var onChange: (() -> Void)?

    public init(store: SettingsStore = .shared) {
        self.store = store
        lastData = store.readOwned(store.fileURL)
        settings = SettingsStore.decode(lastData)
    }

    deinit {
        if let token { DistributedNotificationCenter.default().removeObserver(token) }
    }

    public func observe(_ handler: @escaping () -> Void) {
        onChange = handler
        if let token { DistributedNotificationCenter.default().removeObserver(token) }
        token = DistributedNotificationCenter.default().addObserver(forName: SettingsStore.didChange, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.refresh() else { return }
            self.onChange?()
        }
    }

    /// Re-reads the file. Returns true when the settings changed.
    @discardableResult
    public func refresh() -> Bool {
        lastCheck = ProcessInfo.processInfo.systemUptime
        let data = store.readOwned(store.fileURL)
        guard data != lastData else { return false }
        lastData = data
        let next = SettingsStore.decode(data)
        guard next != settings else { return false }
        settings = next
        return true
    }

    /// Throttled refresh for render loops.
    public func current(maxAge: TimeInterval = 1) -> UserSettings {
        if ProcessInfo.processInfo.systemUptime - lastCheck >= maxAge { refresh() }
        return settings
    }
}
