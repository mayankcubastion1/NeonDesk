import AppKit
import Foundation

// Dependency-free checks, compiled with the app sources by scripts/test.sh.

let args = CommandLine.arguments
if args.count == 3, args[1] == "--child-write" {
    var settings = UserSettings()
    try settings.setDisplayName(args[2])
    settings.setupCompleted = true
    try SettingsStore.shared.save(settings)
    exit(0)
}
if args.count == 2, args[1] == "--child-read" {
    print(SettingsStore.shared.load().effectiveName)
    exit(0)
}

guard LocalPaths.isIsolated else {
    print("Run through scripts/test.sh so real settings are untouched.")
    exit(2)
}

var passed = 0
var failed = 0
func check(_ condition: @autoclosure () throws -> Bool, _ label: String, line: Int = #line) {
    if (try? condition()) == true {
        passed += 1
    } else {
        failed += 1
        print("FAIL (line \(line)): \(label)")
    }
}
func rejects(_ label: String, line: Int = #line, _ body: () throws -> Void) {
    do {
        try body()
        check(false, label, line: line)
    } catch {
        check(true, label, line: line)
    }
}

func freshStore() -> SettingsStore {
    SettingsStore(directory: LocalPaths.home.appendingPathComponent(UUID().uuidString, isDirectory: true))
}

func profile(_ name: String, place: WeatherLocation? = nil) -> UserSettings {
    var settings = UserSettings.reset
    try! settings.setDisplayName(name)
    settings.weatherLocation = place
    return settings
}

final class Recorder: @unchecked Sendable {
    var urls: [URL] = []
    var body = #"{"current":{"temperature_2m":21.4,"weather_code":0}}"#
    var transport: WeatherService.Transport {
        { url in
            self.urls.append(url)
            return Data(self.body.utf8)
        }
    }
}

func render(_ scene: RenderScene, size: CGSize = CGSize(width: 640, height: 400)) -> Data {
    LEDRenderer.image(size: size, scale: 1, scene: scene).tiffRepresentation!
}

func panel(_ draw: (CGContext, CGRect) -> Void) -> Data {
    let ctx = CGContext(data: nil, width: 200, height: 60, bitsPerComponent: 8, bytesPerRow: 800,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: 60)
    ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    draw(ctx, CGRect(x: 0, y: 0, width: 200, height: 60))
    NSGraphicsContext.current = nil
    return Data(bytes: ctx.data!, count: 800 * 60)
}

func child(_ arguments: [String], home: URL = LocalPaths.home) -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: args[0])
    process.arguments = arguments
    process.environment = [LocalPaths.overrideKey: home.path]
    let pipe = Pipe()
    process.standardOutput = pipe
    try! process.run()
    let out = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

let lisbon = try WeatherLocation(name: "Lisbon", latitude: 38.72, longitude: -9.14, timeZone: "Europe/Lisbon")
let oslo = try WeatherLocation(name: "Oslo", latitude: 59.91, longitude: 10.75)
let noon = Calendar.current.date(from: DateComponents(year: 2030, month: 6, day: 15, hour: 12))!

_ = NSApplication.shared

// Fresh install
do {
    let store = freshStore()
    let fresh = store.load()
    check(fresh == .neutral, "fresh install is neutral")
    check(fresh.effectiveName == "NeonDesk" && fresh.needsSetup, "neutral name and setup pending")
    check(!fresh.weatherEnabled && !fresh.spotifyEnabled && !fresh.cursorReminderEnabled && !fresh.transitEnabled, "all optional features off")
    check(!FileManager.default.fileExists(atPath: store.fileURL.path), "reading creates no file")

    var reads = 0
    let recorder = Recorder()
    let model = DeskModel(store: store, weatherTransport: recorder.transport,
                          spotifyReader: { reads += 1; return nil },
                          reminderReader: { reads += 1; return "Private chat" }, writesStills: false)
    model.loadOptionalSources()
    await model.refreshWeather()
    check(reads == 0 && model.taskTitle == nil && model.transit == nil, "private sources untouched by default")
    check(recorder.urls.isEmpty && model.weather == nil, "no weather request by default")

    let form = SettingsWindowController(model: model, transport: recorder.transport)
    form.prepare(firstLaunch: true)
    check(form.cancelButton.title == "Skip", "first launch offers Skip")
    form.nameField.stringValue = "Ignored"
    form.cancelClicked()
    check(!store.load().needsSetup && store.load().displayName == nil, "Skip keeps defaults and is remembered")
}

// Validation
do {
    check(try DisplayText.validate("  Ada   Lovelace \n") == "Ada Lovelace", "whitespace normalized")
    check(try DisplayText.validate("Q") == "Q", "single character")
    for name in ["Zoë", "李小龍", "अनन्या", "محمد", "Ольга", "Ελένη", "👩‍🚀 Sam", "O'Neil-Smith"] {
        check(try DisplayText.validate(name) == name.precomposedStringWithCanonicalMapping, "unicode \(name)")
    }
    let limit = String(repeating: "界", count: DisplayText.nameLimit)
    check(try DisplayText.validate(limit) == limit, "limit counts characters")
    rejects("too long") { _ = try DisplayText.validate(limit + "a") }
    rejects("control") { _ = try DisplayText.validate("a\u{7}b") }
    rejects("bidi override") { _ = try DisplayText.validate("a\u{202E}b") }
    rejects("invisible") { _ = try DisplayText.validate("\u{200D}") }
    rejects("stacked marks") { _ = try DisplayText.validate("a" + String(repeating: "\u{301}", count: 20)) }
    check(UserSettings.neutral.nameParts == ("NEON", "DESK"), "default split")
    check(profile("Cher").nameParts == ("CHER", ""), "single name")
    check(profile("Ada Lovelace").nameParts == ("ADA", "LOVELACE"), "two-part name")
}

// Fit
do {
    let names = ["", "Q", "Ada Lovelace", String(repeating: "W", count: 40),
                 "Alexandria Montgomery-Fitzwilliam Smith", String(repeating: "鬱", count: 40),
                 "अनन्या श्रीवास्तव", "محمد عبد الله", "👩‍🚀 Sam"]
    let sizes = [CGSize(width: 2560, height: 1664), CGSize(width: 1280, height: 800),
                 CGSize(width: 1080, height: 1920), CGSize(width: 296, height: 184)]
    for size in sizes {
        let rect = CGRect(origin: .zero, size: size)
        for name in names {
            let scene = RenderScene.still(date: noon, themeID: .neon, settings: profile(name))
            let led = NameLayout.led(first: scene.firstName, second: scene.lastName, in: rect)
            check(rect.contains(led.bounds), "LED fits '\(name)' at \(size)")
            let type = NameLayout.type(scene.displayName, in: rect)
            check(rect.contains(type.bounds), "type fits '\(name)' at \(size)")
            for line in type.lines {
                check(NameLayout.measure(line.text, size: type.fontSize).width <= line.rect.width, "type width '\(name)' at \(size)")
            }
        }
    }
    let original = NameLayout.led(first: "ABCDEF", second: "GHIJKL", in: CGRect(x: 0, y: 0, width: 2560, height: 1664))
    check(original.pitch == 17 && !original.stacked, "original LED geometry kept")
    check(!NameLayout.usesLED(.still(themeID: .neon, settings: profile("李小龍"))), "unsupported LED glyphs fall back to type")
}

// Every surface uses the same settings
do {
    let a = profile("Ada Lovelace", place: lisbon)
    let b = profile("Grace Hopper", place: oslo)
    for id in ThemeID.allCases {
        let one = render(.still(date: noon, themeID: id, settings: a))
        check(one != render(.still(date: noon, themeID: id, settings: b)), "\(id) renders the name")
    }
    let store = freshStore()
    try store.save(a)
    let model = DeskModel(store: store, weatherTransport: Recorder().transport, writesStills: false)
    check(model.scene().settings == a && model.stillScene().settings == a, "wallpaper and still scenes")
    let saver = RenderScene.screensaver(now: noon, elapsed: 6, themeID: .paper, settings: SettingsObserver(store: store).current())
    check(saver.settings == a, "screensaver scene")
    let companion = CompanionScene.screensaver(for: saver, look: 0)
    check(companion.settings == a && companion.cloudText.contains("Ada Lovelace"), "screensaver companion")
    model.pokeCompanion()
    check(model.companionPokeText?.contains("Ada Lovelace") == true, "companion greeting")
    check(UserSettings.neutral.companionGreeting(weather: nil, at: noon) == "AFTERNOON", "neutral companion unchanged")

    let theme = Theme.palette(.neon)
    let blank = panel { _, _ in }
    let off = panel { LEDRenderer.drawWeatherPanel(in: $0, rect: $1, weather: nil, settings: .neutral, theme: theme) }
    let onA = panel { LEDRenderer.drawWeatherPanel(in: $0, rect: $1, weather: nil, settings: a, theme: theme) }
    let onB = panel { LEDRenderer.drawWeatherPanel(in: $0, rect: $1, weather: nil, settings: b, theme: theme) }
    check(off == blank && onA != blank && onA != onB, "weather widget follows settings")
}

// Weather
do {
    let store = freshStore()
    let recorder = Recorder()
    let model = DeskModel(store: store, weatherTransport: recorder.transport, writesStills: false)
    let lookup = Recorder()
    lookup.body = #"{"results":[{"name":"Springfield","latitude":39.8,"longitude":-89.6,"admin1":"Illinois","timezone":"America/Chicago"},{"name":"Springfield","latitude":44.0,"longitude":-123.0,"admin1":"Oregon","timezone":"America/Los_Angeles"}]}"#
    let form = SettingsWindowController(model: model, transport: lookup.transport)
    form.prepare(firstLaunch: false)
    form.nameField.stringValue = String(repeating: "x", count: 41)
    let rejected = await !form.save()
    check(rejected && !form.message.stringValue.isEmpty, "form rejects long name")
    form.nameField.stringValue = "Sam"
    form.locationField.stringValue = "Springfield, Oregon"
    let saved = await form.save()
    check(saved, "form saves")
    check(store.load().weatherLocation?.timeZone == "America/Los_Angeles", "qualifier selects place")
    await model.refreshWeather()
    check(model.weather == WeatherSnapshot(celsius: 21, label: "CLEAR"), "configured weather loads")
    let query = recorder.urls.last?.query ?? ""
    check(query.contains("latitude=44.0") && query.contains("America/Los_Angeles"), "request uses configured place")
    check(WeatherService.forecastURL(for: oslo)?.query?.contains("timezone=auto") == true, "auto timezone")

    let offline = Recorder()
    let coords = try await WeatherService.resolve("10.5, -20", transport: offline.transport)
    check(coords.longitude == -20 && offline.urls.isEmpty, "coordinates resolve offline")
    rejects("bad coordinates") { _ = try WeatherLocation.parseCoordinates("95, 10") }
    offline.body = "{}"
    do {
        _ = try await WeatherService.resolve("Nowhere", transport: offline.transport)
        check(false, "unknown place")
    } catch { check(error as? SettingsError == .locationNotFound, "unknown place") }

    form.prepare(firstLaunch: false)
    form.locationField.stringValue = ""
    let cleared = await form.save()
    check(cleared, "clear location")
    let before = recorder.urls.count
    await model.refreshWeather()
    check(model.weather == nil && recorder.urls.count == before && !store.load().weatherEnabled, "weather disabled again")
}

// Opt-ins and reset
do {
    ThemeStore.save("neon")
    CompanionStore.save(enabled: true, keepFront: false, wander: false, x: 10, y: 20)
    let store = freshStore()
    try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
    try Data(#"[{"start":"2000-01-01","end":"2999-01-01","label":"TEST NOTE"}]"#.utf8).write(to: store.transitURL)
    let model = DeskModel(store: store, weatherTransport: Recorder().transport,
                          spotifyReader: { SpotifySnapshot(playing: false, artist: "", title: "") },
                          reminderReader: { "Draft" }, writesStills: false)
    model.loadOptionalSources()
    check(model.transit == nil, "transit file ignored until opted in")
    var on = profile("Sam", place: lisbon)
    on.spotifyEnabled = true
    on.cursorReminderEnabled = true
    on.transitEnabled = true
    try model.saveSettings(on)
    check(model.transit?.label == "TEST NOTE" && model.taskTitle == "Draft" && model.spotify != nil, "opt-ins take effect")
    try model.resetSettings()
    check(store.load() == .reset && model.settings == .reset, "reset persists")
    check(model.transit == nil && model.taskTitle == nil && model.spotify == nil && model.weather == nil, "reset clears live state")
    check(ThemeStore.load() == "neon" && !CompanionStore.load().wander, "existing preferences preserved")
    check(FileManager.default.fileExists(atPath: store.transitURL.path), "user transit file preserved")
}

// Isolation and robustness
do {
    let one = freshStore(), two = freshStore()
    try one.save(profile("Ada"))
    check(two.load() == .neutral, "separate users are isolated")
    let mode = try FileManager.default.attributesOfItem(atPath: one.fileURL.path)[.posixPermissions] as? Int
    check(mode == 0o600, "settings are owner-only")
    try FileManager.default.createDirectory(at: two.directory, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: two.fileURL, withDestinationURL: one.fileURL)
    check(two.load() == .neutral, "symlinked settings ignored")
    try FileManager.default.removeItem(at: two.fileURL)
    try Data("garbage".utf8).write(to: two.fileURL)
    check(two.load() == .neutral, "corrupt file falls back")
    try Data(#"{"displayName":"Ada","weatherLocation":{"name":"X","latitude":500,"longitude":0}}"#.utf8).write(to: two.fileURL)
    check(two.load().displayName == "Ada" && !two.load().weatherEnabled, "invalid stored location dropped")
}

// Cross-process
do {
    let model = DeskModel(store: .shared, weatherTransport: Recorder().transport, writesStills: false)
    _ = child(["--child-write", "Linus"])
    model.syncSettings()
    check(model.scene().displayName == "Linus", "model sees another process's write")
    check(RenderScene.still().displayName == "Linus", "default still reads shared settings")
    try model.resetSettings()
    check(child(["--child-read"]) == "NeonDesk", "other process sees reset")
    try SettingsStore.shared.save(profile("Linus"))
    check(child(["--child-read"], home: freshStore().directory) == "NeonDesk", "another home stays neutral")
}

// Desktop image paths change with content
do {
    let dir = freshStore().directory
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let still = dir.appendingPathComponent("wallpaper-1x1.png")
    try Data("one".utf8).write(to: still)
    let first = try WallpaperService.desktopCopy(of: still, in: dir)
    check(try WallpaperService.desktopCopy(of: still, in: dir) == first, "same image keeps its path")
    try Data("two".utf8).write(to: still)
    let second = try WallpaperService.desktopCopy(of: still, in: dir)
    check(second != first, "changed image gets a new path")
    WallpaperService.pruneDesktopCopies(keeping: [second], in: dir)
    let left = Set(try FileManager.default.contentsOfDirectory(atPath: dir.path))
    check(left == [still.lastPathComponent, second.lastPathComponent], "only superseded copies pruned")
}

// Wallpaper backup
do {
    let state = freshStore().directory
    let source = LocalPaths.home.appendingPathComponent("Index.plist")
    try Data("original".utf8).write(to: source)
    let original = URL(fileURLWithPath: "/tmp/original.png")
    WallpaperService.backupCurrent(to: state, store: source) { [original] }
    try Data("changed".utf8).write(to: source)
    WallpaperService.backupCurrent(to: state, store: source) { [URL(fileURLWithPath: "/tmp/other.png")] }
    check(try String(contentsOf: state.appendingPathComponent("backup/wallpaper-store.plist"), encoding: .utf8) == "original", "store backup written once")
    check(try String(contentsOf: state.appendingPathComponent("backup/wallpaper.txt"), encoding: .utf8) == "0\t/tmp/original.png\n", "path backup is newline terminated")
    let other = freshStore().directory
    WallpaperService.backupCurrent(to: other, store: source) { [WallpaperService.stillURL(for: CGSize(width: 10, height: 10))] }
    check(!FileManager.default.fileExists(atPath: other.path), "own still is never backed up")
}

// Two isolated homes, each in its own process
do {
    let a = freshStore().directory, b = freshStore().directory
    check(child(["--child-read"], home: a) == "NeonDesk" && child(["--child-read"], home: b) == "NeonDesk", "both homes start neutral")
    _ = child(["--child-write", "Ada Lovelace"], home: a)
    check(child(["--child-read"], home: b) == "NeonDesk", "second home unaffected")
    _ = child(["--child-write", "Grace Hopper"], home: b)
    check(child(["--child-read"], home: a) == "Ada Lovelace" && child(["--child-read"], home: b) == "Grace Hopper", "homes keep separate profiles")
}

// Lyrics network access requires opt-in
do {
    final class Counter: @unchecked Sendable { var count = 0 }
    let counter = Counter()
    let model = DeskModel(store: freshStore(), weatherTransport: Recorder().transport,
                          spotifyReader: { SpotifySnapshot(playing: true, artist: "Artist", title: "Song") },
                          reminderReader: { nil }, writesStills: false,
                          lyricsFetcher: { _ in counter.count += 1; return [] })
    model.loadOptionalSources()
    try await Task.sleep(nanoseconds: 200_000_000)
    check(counter.count == 0, "no lyrics request before opt-in")
    var on = UserSettings.reset
    on.spotifyEnabled = true
    try model.saveSettings(on)
    for _ in 0..<50 where counter.count == 0 { try await Task.sleep(nanoseconds: 20_000_000) }
    check(counter.count == 1, "lyrics requested after opt-in")
}

// No legacy identity in defaults
do {
    let scene = RenderScene.still(date: noon, settings: .neutral)
    let text = [scene.displayName, scene.firstName, scene.lastName, scene.reminder,
                String(decoding: try JSONEncoder().encode(UserSettings.neutral), as: UTF8.self)].joined(separator: " ").lowercased()
    for old in ["mayank", "sharma", "gurgaon", "gurugram", "kolkata"] {
        check(!text.contains(old), "defaults free of \(old)")
    }
}

print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
