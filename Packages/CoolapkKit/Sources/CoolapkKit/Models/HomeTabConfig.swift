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

    enum CodingKeys: String, CodingKey {
        case order, hidden, serverTabs, hiddenServerTabIDs
    }

    public init(
        order: [HomeTabType] = HomeTabConfiguration.defaultOrder,
        hidden: Set<HomeTabType> = [],
        serverTabs: [ServerHomeTab] = [],
        hiddenServerTabIDs: Set<String> = []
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
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let order = try c.decodeIfPresent([HomeTabType].self, forKey: .order) ?? Self.defaultOrder
        let hidden = try c.decodeIfPresent(Set<HomeTabType>.self, forKey: .hidden) ?? []
        let serverTabs = try c.decodeIfPresent([ServerHomeTab].self, forKey: .serverTabs) ?? []
        let hiddenServerTabIDs = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenServerTabIDs) ?? []
        self.init(order: order, hidden: hidden, serverTabs: serverTabs, hiddenServerTabIDs: hiddenServerTabIDs)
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
