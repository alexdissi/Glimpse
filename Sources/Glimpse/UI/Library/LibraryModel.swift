import AppKit
import GlimpseCore
import Observation

enum LibraryScope: Hashable {
    case all
    case today
    case week
    case scrolling
    case app(String)
    case cleanup
}

struct DaySection: Identifiable {
    let id: Date
    let title: String
    let shots: [Shot]
}

@MainActor
@Observable
final class LibraryModel {
    @ObservationIgnored private unowned let app: AppModel
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var pendingReveal: Int64?

    var scope: LibraryScope = .all { didSet { if scope != oldValue { reload() } } }
    var queryText = "" { didSet { if queryText != oldValue { scheduleReload() } } }
    private(set) var shots: [Shot] = []
    private(set) var sections: [DaySection] = []
    private(set) var apps: [AppCount] = []
    private(set) var query = SearchQuery()
    private(set) var loaded = false
    var selection: Set<Int64> = []
    var anchor: Int64?
    var inspectorShown = true
    var tileSize: Double = 210
    var quickLookURL: URL?
    var scrollTarget: Int64?

    init(app: AppModel) {
        self.app = app
    }

    var focusedShot: Shot? {
        if let anchor, selection.contains(anchor), let shot = shots.first(where: { $0.id == anchor }) { return shot }
        return shots.first { selection.contains($0.id) }
    }

    var selectedShots: [Shot] {
        shots.filter { selection.contains($0.id) }
    }

    func scheduleReload() {
        loadTask?.cancel()
        loadTask = Task {
            try? await Task.sleep(for: .milliseconds(110))
            guard !Task.isCancelled else { return }
            await load()
        }
    }

    func reload() {
        loadTask?.cancel()
        loadTask = Task { await load() }
    }

    func load() async {
        guard let store = app.store else { return }
        var query = SearchQuery.parse(queryText)
        switch scope {
        case .today: query.dateRange = query.dateRange ?? SearchQuery.parse("today").dateRange
        case .week: query.dateRange = query.dateRange ?? SearchQuery.parse("this week").dateRange
        case .scrolling: query.source = .scroll
        case .app(let name): query.app = name
        case .all, .cleanup: break
        }
        let results = (try? await store.search(query)) ?? []
        let apps = (try? await store.apps()) ?? []
        guard !Task.isCancelled else { return }
        self.query = query
        self.shots = results
        self.sections = query.hasText ? [] : Self.group(results)
        self.apps = apps
        loaded = true
        let ids = Set(results.map(\.id))
        if let reveal = pendingReveal, ids.contains(reveal) {
            selection = [reveal]
            anchor = reveal
            scrollTarget = reveal
            pendingReveal = nil
        } else {
            selection.formIntersection(ids)
        }
        if selection.isEmpty, let first = results.first, inspectorShown {
            selection = [first.id]
            anchor = first.id
        }
    }

    func reveal(_ shot: Shot) {
        pendingReveal = shot.id
        if scope != .all || !queryText.isEmpty {
            queryText = ""
            scope = .all
        }
        reload()
    }

    func click(_ shot: Shot) {
        let event = NSApp.currentEvent
        let modifiers = event?.modifierFlags ?? []
        if event?.clickCount == 2 {
            app.openEditor(shot)
            return
        }
        if modifiers.contains(.command) {
            if selection.contains(shot.id) { selection.remove(shot.id) } else { selection.insert(shot.id) }
            anchor = shot.id
        } else if modifiers.contains(.shift), let anchor, let start = shots.firstIndex(where: { $0.id == anchor }),
                  let end = shots.firstIndex(where: { $0.id == shot.id }) {
            selection = Set(shots[min(start, end)...max(start, end)].map(\.id))
        } else {
            selection = [shot.id]
            anchor = shot.id
        }
    }

    func moveSelection(by offset: Int) {
        guard !shots.isEmpty else { return }
        let current = anchor.flatMap { id in shots.firstIndex { $0.id == id } } ?? -1
        let next = min(max(current + offset, 0), shots.count - 1)
        selection = [shots[next].id]
        anchor = shots[next].id
        scrollTarget = shots[next].id
        if quickLookURL != nil { quickLookURL = shots[next].url }
    }

    func toggleQuickLook() {
        quickLookURL = quickLookURL == nil ? focusedShot?.url : nil
    }

    private static func group(_ shots: [Shot]) -> [DaySection] {
        let calendar = Calendar.current
        var sections: [DaySection] = []
        var current: [Shot] = []
        var currentDay: Date?
        for shot in shots {
            let day = calendar.startOfDay(for: shot.created)
            if day != currentDay, let currentDay {
                sections.append(DaySection(id: currentDay, title: title(for: currentDay), shots: current))
                current = []
            }
            currentDay = day
            current.append(shot)
        }
        if let currentDay { sections.append(DaySection(id: currentDay, title: title(for: currentDay), shots: current)) }
        return sections
    }

    private static func title(for day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        if let days = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: Date())).day, days < 7 {
            return day.formatted(.dateTime.weekday(.wide))
        }
        let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: Date())
        return sameYear
            ? day.formatted(.dateTime.weekday(.wide).day().month(.wide))
            : day.formatted(.dateTime.day().month(.wide).year())
    }
}
