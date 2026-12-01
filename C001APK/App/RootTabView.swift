import CoolapkKit
import SwiftUI

public struct RootTabView: View {
    @Environment(AppState.self) private var appState
    @Namespace private var appZoomNamespace
    @State private var startupRelease: AppReleaseInfo?
    @State private var showStartupUpdateAlert = false
    @State private var didRunStartupUpdateCheck = false
    @State private var activeFeedAccessory: FeedDetailAccessoryPayload?

    public init() {}

    private enum RootBottomAccessoryMode {
        case none
        case homePublish
        case feedDetail(FeedDetailAccessoryPayload)
    }

    private var bottomAccessoryMode: RootBottomAccessoryMode {
        if case let .feed(fid, _, _, _) = appState.activeTopRoute {
            if let payload = activeFeedAccessory,
               payload.feed.id == fid || payload.feed.effectiveFeedID == fid {
                return .feedDetail(payload)
            }
            if let activeFeedAccessory {
                return .feedDetail(activeFeedAccessory)
            }
            return .none
        }
        if appState.selectedTab == .home,
           appState.homeNavigationPath.isEmpty,
           !appState.settings.hideHomePublishButton {
            return .homePublish
        }
        return .none
    }

    private var bottomAccessoryEnabled: Bool {
        if case .none = bottomAccessoryMode { return false }
        return true
    }

    public var body: some View {
        @Bindable var state = appState
        let visibleTabs = appState.settings.rootTabConfig.visibleTabs

        ZStack {
            TabView(selection: tabSelectionBinding) {
                ForEach(visibleTabs, id: \.rawValue) { tab in
                    Tab(
                        tab.title,
                        systemImage: tab.systemImage,
                        value: tab
                    ) {
                        tabNavigationStack(for: tab, state: $state)
                    }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            .tabBarMinimizeBehavior(.onScrollDown)
            .tabViewBottomAccessory(isEnabled: bottomAccessoryEnabled) {
                switch bottomAccessoryMode {
                case .none:
                    EmptyView()
                case .homePublish:
                    HomePublishBottomAccessory {
                        if appState.accounts.isLoggedIn {
                            appState.composeMode = .newFeed
                        } else {
                            appState.showLoginSheet = true
                        }
                    }
                case let .feedDetail(payload):
                    FeedDetailBottomAccessory(
                        payload: payload,
                        handlers: appState.feedAccessoryHandlers(for: payload.seed)
                    )
                }
            }
            .onPreferenceChange(FeedDetailAccessoryPreferenceKey.self) { payload in
                activeFeedAccessory = payload
            }
            .ignoresSafeArea(state.composeMode != nil ? .keyboard : [], edges: .bottom)
            .environment(\.zoomNamespace, appZoomNamespace)
            .environment(\.oledPureBlack, appState.settings.useOledPureBlackDarkMode)
            .onChange(of: appState.settings.rootTabConfig) { _, newConfig in
                let newTabs = newConfig.visibleTabs
                if !newTabs.contains(appState.selectedTab) {
                    appState.selectedTab = newTabs.first ?? .home
                }
            }
            .sheet(isPresented: $state.showOnboarding) {
                OnboardingView()
                    .interactiveDismissDisabled()
            }
            .sheet(isPresented: $state.showLoginSheet) {
                LoginSheet()
            }
            .sheet(isPresented: $state.showWebLoginSheet) {
                WebLoginSheet()
            }
            .sheet(item: $state.favoritePickerFeed) { feed in
                CollectionPickerSheet(feed: feed)
            }
            .sheet(item: $state.activeCaptchaRequest) { request in
                CaptchaWebViewSheet(challenge: request.challenge) { token in
                    appState.completeCaptcha(validateToken: token)
                }
            }
            .fullScreenCover(item: $state.mediaViewer) { presentation in
                MediaViewerView(presentation: presentation)
                    .environment(\.zoomNamespace, appZoomNamespace)
            }

            .fullScreenCover(item: $state.videoPlayer) { presentation in
                NativeVideoPlayerSheet(presentation: presentation)
                    .applyZoomTransition(sourceID: presentation.sourceID, in: appZoomNamespace)
            }

            ComposeFloatingOverlayHost(composeMode: $state.composeMode)
        }
        .overlay(alignment: .bottom) {
            if let toast = appState.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.22), value: appState.toastMessage)
        .alert("发现新版本 \(startupRelease?.tagName ?? "")", isPresented: $showStartupUpdateAlert) {
            if let directURL = startupRelease?.downloadURL ?? startupRelease?.htmlURL {
                Button("直接下载") {
                    UIApplication.shared.open(directURL)
                }
            }
            if let url = startupRelease?.htmlURL {
                Button("前往 GitHub 查看") {
                    UIApplication.shared.open(url)
                }
            }
            Button("暂不更新", role: .cancel) {}
        } message: {
            Text(startupRelease?.name ?? "")
        }
        .task(id: "\(appState.showOnboarding)|\(appState.settings.onboardingCompleted)") {
            guard !appState.showOnboarding,
                  appState.settings.onboardingCompleted,
                  !didRunStartupUpdateCheck else { return }
            didRunStartupUpdateCheck = true
            guard appState.settings.autoCheckUpdate else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !appState.showOnboarding else { return }
            if let release = try? await UpdateChecker.fetchLatestRelease(),
               UpdateChecker.isNewerThanCurrent(release.tagName) {
                startupRelease = release
                showStartupUpdateAlert = true
            }
        }
    }

    @ViewBuilder
    private func tabNavigationStack(for tab: RootTab, state: Bindable<AppState>) -> some View {
        switch tab {
        case .home:
            NavigationStack(path: state.homeNavigationPath) {
                HomeView()
                    .c001NativeTopBar()
                    .navigationDestination(for: AppRoute.self, destination: destinationView)
            }
        case .partition:
            NavigationStack(path: state.partitionNavigationPath) {
                PartitionHubView()
                    .c001NativeTopBar()
                    .navigationDestination(for: AppRoute.self, destination: destinationView)
            }
        case .follow:
            NavigationStack(path: state.followNavigationPath) {
                FollowView()
                    .c001NativeTopBar()
                    .navigationDestination(for: AppRoute.self, destination: destinationView)
            }
        case .swipe:
            NavigationStack(path: state.swipeNavigationPath) {
                SwipeDeckView()
                    .c001NativeTopBar()
                    .navigationDestination(for: AppRoute.self, destination: destinationView)
            }
        case .profile:
            NavigationStack(path: state.profileNavigationPath) {
                ProfileTabView()
                    .c001NativeTopBar()
                    .navigationDestination(for: AppRoute.self, destination: destinationView)
            }
        case .search:
            NavigationStack(path: state.searchNavigationPath) {
                SearchView()
                    .c001NativeTopBar()
                    .navigationDestination(for: AppRoute.self, destination: destinationView)
            }
        }
    }

    private var tabSelectionBinding: Binding<RootTab> {
        Binding(
            get: { appState.selectedTab },
            set: { newTab in
                if newTab == appState.selectedTab {
                    switch newTab {
                    case .home:
                        if !appState.homeNavigationPath.isEmpty {
                            appState.homeNavigationPath.removeAll()
                        } else {
                            appState.homeDoubleTapTrigger += 1
                        }
                    case .partition:
                        appState.partitionNavigationPath.removeAll()
                    case .follow:
                        if !appState.followNavigationPath.isEmpty {
                            appState.followNavigationPath.removeAll()
                        } else {
                            appState.followDoubleTapTrigger += 1
                        }
                    case .swipe:
                        if !appState.swipeNavigationPath.isEmpty {
                            appState.swipeNavigationPath.removeAll()
                        } else {
                            appState.swipeDoubleTapTrigger += 1
                        }
                    case .profile:
                        appState.profileNavigationPath.removeAll()
                    case .search:
                        appState.searchNavigationPath.removeAll()
                    }
                } else {
                    appState.selectedTab = newTab
                }
            }
        )
    }

    @ViewBuilder
    private func destinationView(for route: AppRoute) -> some View {
        AppRouteDestinationView(route: route, zoomNamespace: appZoomNamespace)
    }
}

public struct AppRouteDestinationView: View {
    public let route: AppRoute
    public let zoomNamespace: Namespace.ID?

    public init(route: AppRoute, zoomNamespace: Namespace.ID? = nil) {
        self.route = route
        self.zoomNamespace = zoomNamespace
    }

    public var body: some View {
        switch route {
        case let .feed(id, initial, transitionID, scrollToComments):
            FeedDetailView(feedID: id, initialFeed: initial, scrollToComments: scrollToComments)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .user(uid, initialUsername, initialAvatar, transitionID, initialTab):
            UserDetailView(uid: uid, initialUsername: initialUsername, initialAvatar: initialAvatar, initialTab: initialTab)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .topic(tag, transitionID):
            TopicDetailView(tag: tag)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .product(id, initialTitle, transitionID):
            ProductDetailView(productID: id, initialTitle: initialTitle)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .app(id, initialTitle, transitionID):
            AppDetailView(appID: id, initialTitle: initialTitle)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .collection(id, initialTitle, transitionID):
            CollectionDetailView(collectionID: id, initialTitle: initialTitle)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .album(id, initialTitle, transitionID):
            AlbumDetailView(albumID: id, initialTitle: initialTitle)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .dyh(id, initialTitle, transitionID):
            DyhDetailView(dyhID: id, initialTitle: initialTitle)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .event(id, initial, transitionID):
            EventDetailView(eventID: id, initialEvent: initial)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .page(link, title, transitionID):
            PageFeedView(link: link, title: title)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .scopedSearch(context, _):
            ScopedSearchView(context: context)
                .c001NativeTopBar()
        case .partitionHub:
            PartitionHubView()
                .c001NativeTopBar()
        case let .followFeed(transitionID):
            FollowView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .productCategoryBrowser(initialCategory, transitionID):
            ProductCategoryBrowserView(initialCategory: initialCategory)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .coolpic(tag, transitionID):
            CoolPicView(initialTag: tag)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case .messages:
            MessagesView()
                .c001NativeTopBar()
                .toolbar(.hidden, for: .tabBar)
        case let .chat(ukey, uid, username, avatar, transitionID):
            ChatThreadView(ukey: ukey, peerUID: uid, peerName: username, peerAvatar: avatar)
                .c001NativeTopBar()
                .toolbar(.hidden, for: .tabBar)
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .history(transitionID):
            HistoryListView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .favorites(transitionID):
            FavoritesListView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .localFollowList(transitionID):
            LocalFollowListView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .myRecentVisits(transitionID):
            UserRecentVisitsView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .myLikes(transitionID):
            UserLikesListView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .myReplies(transitionID):
            UserRepliesListView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .accounts(transitionID):
            AccountsView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .settings(transitionID):
            SettingsView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .contentFilterSettings(transitionID):
            ContentFilterSettingsView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .blacklist(isTopic, transitionID):
            BlacklistView(isTopic: isTopic)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .deviceIdentity(transitionID):
            DeviceIdentityView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .protocolParams(transitionID):
            ProtocolParamsView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .about(transitionID):
            AboutView()
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        case let .web(url, transitionID):
            InAppWebView(url: url)
                .c001NativeTopBar()
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        }
    }
}

private struct HomePublishBottomAccessory: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let action: () -> Void

    var body: some View {
        let isInline = (placement == .inline)
        Button(action: action) {
            if isInline {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.pencil")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    Text("发布动态")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize()
                }
                .padding(.horizontal, 10)
                .frame(minHeight: 32)
                .contentShape(Capsule())
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.pencil")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    Text("发布动态")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 0)
                    Text("分享新鲜事…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Capsule())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("发布动态")
    }
}

private struct FeedDetailBottomAccessory: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let payload: FeedDetailAccessoryPayload
    let handlers: FeedDetailAccessoryHandlers?

    var body: some View {
        let isInline = (placement == .inline)
        HStack(spacing: isInline ? 4 : 8) {
            Button {
                handlers?.onComment()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.right")
                        .font(isInline ? .caption.weight(.semibold) : .subheadline)
                    Text("写评论…")
                        .font(isInline ? .caption.weight(.medium) : .subheadline)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, isInline ? 10 : 12)
                .frame(maxWidth: .infinity, minHeight: isInline ? 30 : 34, maxHeight: isInline ? 30 : 34)
                .background(Color.primary.opacity(0.06), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("写评论")

            Button {
                handlers?.onLike()
            } label: {
                Image(systemName: payload.feed.isLiked ? "hand.thumbsup.fill" : "hand.thumbsup")
                    .font(isInline ? .subheadline.weight(.semibold) : .body.weight(.semibold))
                    .foregroundStyle(payload.feed.isLiked ? Color.pink : Color.primary)
                    .frame(width: isInline ? 30 : 36, height: isInline ? 30 : 36)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: payload.feed.isLiked)
            .accessibilityLabel("点赞")

            Button {
                handlers?.onCollect()
            } label: {
                Image(systemName: payload.isBookmarked ? "star.fill" : "star")
                    .font(isInline ? .subheadline.weight(.semibold) : .body.weight(.semibold))
                    .foregroundStyle(payload.isBookmarked ? Color.orange : Color.primary)
                    .frame(width: isInline ? 30 : 36, height: isInline ? 30 : 36)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("收藏")

            Button {
                handlers?.onForward()
            } label: {
                Image(systemName: "arrowshape.turn.up.right")
                    .font(isInline ? .subheadline.weight(.semibold) : .body.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: isInline ? 30 : 36, height: isInline ? 30 : 36)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("转发")
        }
        .padding(.horizontal, isInline ? 8 : 12)
        .padding(.vertical, isInline ? 4 : 6)
    }
}