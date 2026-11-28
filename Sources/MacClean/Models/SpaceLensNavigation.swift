import Foundation

struct SpaceLensNavigation: Equatable {
    private(set) var breadcrumbs: [URL]
    private var backHistory: [[URL]] = []
    private var forwardHistory: [[URL]] = []

    init(root: URL) {
        breadcrumbs = [root]
    }

    var root: URL { breadcrumbs.first! }
    var current: URL { breadcrumbs.last! }
    var canGoUp: Bool { breadcrumbs.count > 1 }
    var canGoBack: Bool { !backHistory.isEmpty }
    var canGoForward: Bool { !forwardHistory.isEmpty }

    mutating func reset(to newRoot: URL) {
        breadcrumbs = [newRoot]
        backHistory = []
        forwardHistory = []
    }

    mutating func drillInto(_ url: URL) {
        guard url != current else { return }
        pushHistory()
        breadcrumbs.append(url)
    }

    mutating func up() {
        guard breadcrumbs.count > 1 else { return }
        pushHistory()
        breadcrumbs.removeLast()
    }

    mutating func home() {
        guard breadcrumbs.count > 1, let root = breadcrumbs.first else { return }
        pushHistory()
        breadcrumbs = [root]
    }

    mutating func navigate(to url: URL) {
        guard let index = breadcrumbs.firstIndex(of: url), index < breadcrumbs.count - 1 else { return }
        pushHistory()
        breadcrumbs = Array(breadcrumbs.prefix(through: index))
    }

    mutating func goBack() {
        guard let previous = backHistory.popLast() else { return }
        forwardHistory.append(breadcrumbs)
        breadcrumbs = previous
    }

    mutating func goForward() {
        guard let next = forwardHistory.popLast() else { return }
        backHistory.append(breadcrumbs)
        breadcrumbs = next
    }

    private mutating func pushHistory() {
        backHistory.append(breadcrumbs)
        if backHistory.count > 50 {
            backHistory.removeFirst()
        }
        forwardHistory.removeAll()
    }
}
