import Foundation

/// Optional, user-supplied windows. NeonDesk ships with none.
enum TransitCalendar {
    struct Window: Codable {
        var start: String
        var end: String
        var label: String
    }

    static func current(on date: Date = Date(), settings: UserSettings, store: SettingsStore = .shared) -> TransitEvent? {
        guard settings.transitEnabled, let data = store.readOwned(store.transitURL),
              let windows = try? JSONDecoder().decode([Window].self, from: data)
        else { return nil }
        let iso = DateFormatter()
        iso.calendar = Calendar(identifier: .gregorian)
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.timeZone = .current
        iso.dateFormat = "yyyy-MM-dd"
        for window in windows {
            guard let start = iso.date(from: window.start), let end = iso.date(from: window.end),
                  date >= start && date <= end,
                  let label = try? DisplayText.validate(window.label), !label.isEmpty
            else { continue }
            return TransitEvent(label: label)
        }
        return nil
    }
}
