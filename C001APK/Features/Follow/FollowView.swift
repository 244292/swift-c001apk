import CoolapkKit
import SwiftUI

public struct FollowView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel = FollowViewModel()
    @State private var scrolledSegment: FollowSegment? = .all

    public init() {}

    public var body: some View {
        let allSegs = FollowSegment.allCases
        let activeSegIdx = allSegs.firstIndex(of: viewModel.segment) ?? 0
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(allSegs.enumerated()), id: \.element.id) { segIdx, seg in
                        Group {
                            if abs(segIdx - activeSegIdx) <= 1 {
                                FollowSegmentPageView(viewModel: viewModel, seg: seg)
                            } else {
                                Color.clear
                            }
                        }
                        .containerRelativeFrame(.horizontal)
                        .frame(maxHeight: .infinity)
                        .id(seg)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $scrolledSegment)
            .scrollClipDisabled()
            .c001PageBackground()
            .safeAreaBar(edge: .top, spacing: 0) {
                floatingSegmentStrip
            }
            .navigationTitle("关注")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        appState.push(.localFollowList())
                    } label: {
                        Label("关注名单", systemImage: "person.badge.shield.checkmark")
                    }
                }
            }
            .onChange(of: scrolledSegment) { _, newSeg in
                if let newSeg, newSeg != viewModel.segment {
                    viewModel.segment = newSeg
                }
            }
            .onChange(of: viewModel.segment) { _, newSeg in
                if scrolledSegment != newSeg {
                    withAnimation(.snappy(duration: 0.24)) {
                        scrolledSegment = newSeg
                    }
                }
            }
            .task(id: "\(appState.isSessionBootstrapped)|\(appState.sessionVersion)|\(appState.settings.enableCloudFollowLoad)|\(viewModel.segment.rawValue)") {
                guard appState.isSessionBootstrapped else { return }
                await viewModel.loadInitial(segment: viewModel.segment, appState: appState)
            }
            .onChange(of: appState.followDoubleTapTrigger) { _, _ in
                withAnimation(.snappy) {
                    proxy.scrollTo("follow-top-\(viewModel.segment.rawValue)", anchor: .top)
                }
                Task {
                    await viewModel.loadInitial(segment: viewModel.segment, appState: appState, force: true)
                }
            }
        }
    }

    private var floatingSegmentStrip: some View {
        FloatingTabStrip(
            items: FollowSegment.allCases,
            selection: viewModel.segment,
            titleProvider: { $0.rawValue },
            onSelect: { seg in
                viewModel.segment = seg
            }
        )
    }
}

public struct FollowSegmentPageView: View {
    @Environment(AppState.self) private var appState
    let viewModel: FollowViewModel
    let seg: FollowSegment
    var scrollAnchorStore: TabScrollAnchorStore? = nil
    var scrollPageKey: String = ""
    var onScrollDelta: ((CGFloat, CGFloat) -> Void)? = nil

    public init(
        viewModel: FollowViewModel,
        seg: FollowSegment,
        scrollAnchorStore: TabScrollAnchorStore? = nil,
        scrollPageKey: String = "",
        onScrollDelta: ((CGFloat, CGFloat) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.seg = seg
        self.scrollAnchorStore = scrollAnchorStore
        self.scrollPageKey = scrollPageKey
        self.onScrollDelta = onScrollDelta
    }

    public var body: some View {
        let segRows = viewModel.rowsBySegment[seg] ?? []
        let segLoading = viewModel.loadingSegments.contains(seg)
        let segHasLoaded = viewModel.loadedSegments.contains(seg)
        let segLoadingMore = viewModel.loadingMoreSegments.contains(seg)
        let segError = viewModel.errorBySegment[seg]

        if !appState.accounts.isLoggedIn && seg.requiresCloudLogin {
            ContentUnavailableView {
                Label("需要登录酷安账号", systemImage: "person.crop.circle.badge.exclamationmark")
            } description: {
                Text("登录后可查看已关注的\(seg.rawValue)；游客模式可切换到“全部”“关注用户”或“本机关注”浏览本地关注动态。")
            } actions: {
                Button("立即登录") { appState.showLoginSheet = true }
                    .buttonStyle(.borderedProminent)
            }
        } else if appState.accounts.isLoggedIn && !appState.settings.enableCloudFollowLoad && seg.requiresCloudLogin {
            ContentUnavailableView {
                Label("已关闭云端关注读取", systemImage: "eye.slash")
            } description: {
                Text("当前已在防风控设置中关闭“加载云端关注列表与动态”，开启后即可加载已关注的\(seg.rawValue)。")
            } actions: {
                Button("开启云端关注读取") {
                    appState.settings.enableCloudFollowLoad = true
                }
                .buttonStyle(.borderedProminent)
            }
        } else if segLoading && segRows.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let segError, segRows.isEmpty {
            ContentUnavailableView {
                Label("加载失败", systemImage: "wifi.exclamationmark")
            } description: {
                Text(segError)
            } actions: {
                Button("重试") { Task { await viewModel.loadInitial(segment: seg, appState: appState, force: true) } }
                    .buttonStyle(.borderedProminent)
            }
        } else if !segHasLoaded && segRows.isEmpty {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if segRows.isEmpty {
            ContentUnavailableView {
                Label("暂无\(seg.rawValue)内容", systemImage: emptyIcon(for: seg))
            } description: {
                Text(emptyDescription(for: seg))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { segProxy in
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0).id("follow-top-\(seg.rawValue)")
                    LazyVStack(spacing: 10) {
                        ForEach(Array(segRows.enumerated()), id: \.element.id) { index, row in
                            HomeRowRenderer(row: row)
                                .id(row.id)
                                .onAppear {
                                    scrollAnchorStore?.markVisible(index, rowID: row.id, rows: segRows, for: scrollPageKey)
                                    ImagePipeline.shared.preheatRows(segRows, from: index)
                                    if index >= segRows.count - 8 {
                                        Task { await viewModel.loadMore(segment: seg, appState: appState) }
                                    }
                                }
                                .onDisappear {
                                    scrollAnchorStore?.markInvisible(index, rows: segRows, for: scrollPageKey)
                                }
                        }

                        if segLoadingMore {
                            ProgressView()
                                .padding(.vertical, 16)
                        }
                    }
                    .padding(.top, 2)
                    .padding(.bottom, 16)
                }
            }
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top
            } action: { oldOffset, newOffset in
                if !scrollPageKey.isEmpty {
                    scrollAnchorStore?.recordOffset(newOffset, for: scrollPageKey)
                }
                onScrollDelta?(oldOffset, newOffset)
            }
            .onAppear {
                if !scrollPageKey.isEmpty,
                   let savedID = scrollAnchorStore?.anchorID(for: scrollPageKey),
                   segRows.contains(where: { $0.id == savedID }) {
                    var tx = Transaction(animation: nil)
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        segProxy.scrollTo(savedID, anchor: .top)
                    }
                }
            }
            .refreshable {
                if !scrollPageKey.isEmpty {
                    scrollAnchorStore?.clear(for: scrollPageKey)
                }
                await viewModel.loadInitial(segment: seg, appState: appState, force: true)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            }
        }
    }

    private func emptyIcon(for seg: FollowSegment) -> String {
        switch seg {
        case .all, .users: return "person.2"
        case .topics: return "number"
        case .forums: return "rectangle.stack"
        case .products: return "iphone"
        case .apps: return "app.badge.checkmark"
        case .dyh: return "newspaper"
        case .collections: return "folder.badge.person.crop"
        case .local: return "person.badge.shield.checkmark"
        }
    }

    private func emptyDescription(for seg: FollowSegment) -> String {
        switch seg {
        case .local:
            return "可在用户主页点击或长按关注按钮添加到本机关注。"
        case .users:
            return appState.accounts.isLoggedIn ? "暂未关注任何酷友，或所关注用户暂无最新动态。" : "登录后可查看关注的酷友动态。"
        case .topics:
            return "暂未关注任何话题，关注感兴趣的话题即可在这里查看。"
        case .forums:
            return "暂未关注任何板块，关注感兴趣的板块即可在这里查看。"
        case .products:
            return "暂未关注任何数码设备或机型吧。"
        case .apps:
            return "暂未关注任何应用或板块。"
        case .dyh:
            return "暂未订阅任何看看号。"
        case .collections:
            return "暂无已创建或关注的云端收藏夹。"
        case .all:
            return "关注更多酷友、话题或数码机型即可在这里查看最新动态。"
        }
    }
}
