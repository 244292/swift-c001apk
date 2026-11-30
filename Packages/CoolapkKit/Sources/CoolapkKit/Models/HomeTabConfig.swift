import Foundation

public enum HomeTabType: String, CaseIterable, Codable, Identifiable, Sendable {
    case follow
    case app
    case feed
    case hot
    case topic
    case product
    case dyh
    case coolpic
    case headline
    case question
    case goods
    case secondHand
    case review
    case game
    case none

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .follow: return "关注"
        case .app: return "应用"
        case .feed: return "动态"
        case .hot: return "热门"
        case .topic: return "话题"
        case .product: return "数码"
        case .dyh: return "看看号"
        case .coolpic: return "酷图"
        case .headline: return "头条"
        case .question: return "问答"
        case .goods: return "好物"
        case .secondHand: return "二手"
        case .review: return "评测"
        case .game: return "游戏"
        case .none: return "其他"
        }
    }
}

public struct HomeTabConfiguration: Codable, Equatable, Sendable {
    public static let defaultOrder: [HomeTabType] = [
        .feed,
        .hot,
        .headline,
        .topic,
        .product,
        .dyh,
        .secondHand,
        .review,
        .coolpic,
        .question,
        .goods,
        .app,
        .game
    ]

    public var order: [HomeTabType]
    public var hidden: Set<HomeTabType>
    public var serverTabs: [ServerHomeTab]
    public var hiddenServerTabIDs: Set<String>
    public var didAutoFetchServerTabs: Bool

    enum CodingKeys: String, CodingKey {
        case order, hidden, serverTabs, hiddenServerTabIDs, didAutoFetchServerTabs
    }

    public init(
        order: [HomeTabType] = HomeTabConfiguration.defaultOrder,
        hidden: Set<HomeTabType> = [],
        serverTabs: [ServerHomeTab] = [],
        hiddenServerTabIDs: Set<String> = [],
        didAutoFetchServerTabs: Bool = false
    ) {
        var resolved: [HomeTabType] = []
        for tab in order where Self.defaultOrder.contains(tab) && !resolved.contains(tab) {
            resolved.append(tab)
        }
        for tab in Self.defaultOrder where !resolved.contains(tab) {
            resolved.append(tab)
        }
        self.order = resolved
        // Keep `.feed` always visible so Home never ends up empty.
        self.hidden = hidden.subtracting([.feed])
        var uniqueServer: [ServerHomeTab] = []
        var seenIDs = Set<String>()
        for tab in serverTabs where !tab.title.isEmpty && !tab.url.isEmpty && seenIDs.insert(tab.id).inserted {
            uniqueServer.append(tab)
        }
        self.serverTabs = uniqueServer
        self.hiddenServerTabIDs = hiddenServerTabIDs
        self.didAutoFetchServerTabs = didAutoFetchServerTabs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let order = try c.decodeIfPresent([HomeTabType].self, forKey: .order) ?? Self.defaultOrder
        let hidden = try c.decodeIfPresent(Set<HomeTabType>.self, forKey: .hidden) ?? []
        let serverTabs = try c.decodeIfPresent([ServerHomeTab].self, forKey: .serverTabs) ?? []
        let hiddenServerTabIDs = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenServerTabIDs) ?? []
        let didAutoFetchServerTabs = try c.decodeIfPresent(Bool.self, forKey: .didAutoFetchServerTabs) ?? false
        self.init(
            order: order,
            hidden: hidden,
            serverTabs: serverTabs,
            hiddenServerTabIDs: hiddenServerTabIDs,
            didAutoFetchServerTabs: didAutoFetchServerTabs
        )
    }

    public static let builtinEntryKeys: Set<String> = [
        "main/indexv8", "main/index", "v9_home_tab_feed",
        "v9_home_tab_ranking",
        "main/headline",
        "v11_vertical_topic",
        "product/categorylist",
        "user/dyhsubscribe",
        "v11_find_good_goods_home",
        "board/数码测评", "数码测评",
        "v11_find_coolpic",
        "v9_home_tab_wenda", "v11_find_question", "feed/questionlist",
        "v11_find_goods", "v11_find_good_things", "goodslist/list", "goods/feedlist",
        "apk/index?apktype=1",
        "apk/index?apktype=2",
        "v9_home_tab_follow"
    ]

    public static func canonicalEntryKey(for rawURL: String) -> String {
        var s = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["coolapk://", "coolmarket://", "c001apk://"] {
            if s.lowercased().hasPrefix(prefix) {
                s = String(s.dropFirst(prefix.count))
                break
            }
        }
        if s.hasPrefix("#") { s.removeFirst() }
        if s.hasPrefix("/#/") { s = String(s.dropFirst(2)) }
        let lower = s.lowercased()
        if lower.hasPrefix("/page?") || lower.hasPrefix("page?") || lower.hasPrefix("/page/datalist?") {
            let normalized = s.hasPrefix("/") ? s : "/" + s
            if let comp = URLComponents(string: normalized) ?? normalized.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).flatMap(URLComponents.init(string:)),
               let urlVal = comp.queryItems?.first(where: { $0.name.caseInsensitiveCompare("url") == .orderedSame })?.value,
               !urlVal.isEmpty {
                s = urlVal.replacingOccurrences(of: "#", with: "")
            }
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        if s.hasPrefix("v6/") {
            s = String(s.dropFirst(3))
        }
        return s
    }

    public struct ServerTabMergeResult: Equatable, Sendable {
        public let addedCount: Int
        public let updatedCount: Int
        public var hasChanges: Bool { addedCount > 0 || updatedCount > 0 }

        public init(addedCount: Int, updatedCount: Int) {
            self.addedCount = addedCount
            self.updatedCount = updatedCount
        }
    }

    public static func mergeServerTabs(
        _ fetched: [ServerHomeTab],
        into existingServerTabs: inout [ServerHomeTab],
        hiddenIDs: inout Set<String>,
        defaultHidden: Bool
    ) -> ServerTabMergeResult {
        let builtinLabels = Set(HomeTabType.allCases.map { $0.label.trimmingCharacters(in: .whitespacesAndNewlines) })
        var seenFetchedKeys = Set<String>()
        var addedCount = 0
        var updatedCount = 0

        for tab in fetched {
            let rawTitle = tab.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanURL = tab.url.trimmingCharacters(in: .whitespacesAndNewlines)
            let entryKey = canonicalEntryKey(for: cleanURL)
            guard !rawTitle.isEmpty, !entryKey.isEmpty else { continue }
            guard !builtinEntryKeys.contains(entryKey) else { continue }
            guard seenFetchedKeys.insert(entryKey).inserted else { continue }

            let finalTitle = builtinLabels.contains(rawTitle) ? "*\(rawTitle)" : rawTitle

            if let matchIndex = existingServerTabs.firstIndex(where: {
                canonicalEntryKey(for: $0.url) == entryKey || $0.title == finalTitle
            }) {
                let existing = existingServerTabs[matchIndex]
                if existing.title != finalTitle || existing.url != cleanURL {
                    existingServerTabs[matchIndex] = ServerHomeTab(
                        id: existing.id,
                        title: finalTitle,
                        url: cleanURL
                    )
                    updatedCount += 1
                }
            } else {
                let resolvedTab = ServerHomeTab(title: finalTitle, url: cleanURL)
                existingServerTabs.append(resolvedTab)
                if defaultHidden {
                    hiddenIDs.insert(resolvedTab.id)
                }
                addedCount += 1
            }
        }
        return ServerTabMergeResult(addedCount: addedCount, updatedCount: updatedCount)
    }

    public var visibleTabs: [HomeTabType] {
        order.filter { !hidden.contains($0) }
    }

    public var visibleServerTabs: [ServerHomeTab] {
        serverTabs.filter { !hiddenServerTabIDs.contains($0.id) }
    }
}

public struct ServerHomeTab: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let url: String

    public init(id: String? = nil, title: String, url: String) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = cleanTitle
        self.url = cleanURL
        self.id = id ?? "srv-\(cleanTitle)-\(cleanURL)"
    }
}

public enum HomeDisplayTab: Identifiable, Hashable, Sendable {
    case builtin(HomeTabType)
    case server(ServerHomeTab)

    public var id: String {
        switch self {
        case let .builtin(tab): return "builtin-\(tab.rawValue)"
        case let .server(tab): return "server-\(tab.id)"
        }
    }

    public var title: String {
        switch self {
        case let .builtin(tab): return tab.label
        case let .server(tab): return tab.title
        }
    }
}
