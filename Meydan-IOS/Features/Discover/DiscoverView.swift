import SwiftUI
import Combine
import UIKit

// PreferenceKey to collect frames of each item
fileprivate struct ItemFramePreferenceKey: @preconcurrency PreferenceKey {
    @MainActor static var defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct DiscoverView: View {
    @ObservedObject private var blockedUsers = BlockedUsersStore.shared
    @ObservedObject private var pushManager = PushNotificationManager.shared
    private var visiblePosts: [DiscoverPost] {
        viewModel.filteredPosts.filter { blockedUsers.allows(userId: $0.creatorUserId, username: $0.creatorUsername) }
    }

    
    @StateObject private var viewModel: DiscoverViewModel

    // Navigation
    @Binding private var navigationPath: NavigationPath
    @State private var showFavorites = false

    // Popup States
    @State private var showOptions = false
    @State private var showReportSheet = false
    @State private var selectedPost: DiscoverPost? = nil
    @State private var searchText = ""
    @State private var isSearchActive = false
    @State private var selectedSearchFilter: SearchFilterType = .people
    @State private var chatDestination: ChatDestination? = nil
    @State private var roomAccessError: String?
    @State private var roomAccessMessage: String?
    @StateObject private var searchViewModel = SearchViewModel()
    
    // Auto-scroll
    @State private var currentIndex = 0
    // keep a work item-based scheduler instead of Timer to avoid race conditions
    @State private var timerSubscription: Cancellable? = nil
    @State private var autoScrollWorkItem: DispatchWorkItem? = nil
    @State private var isAutoScrolling: Bool = false
    @State private var isUserDragging: Bool = false
    
    // ScrollView'da hedeflenen kartın ID'sini takip eder
    @State private var scrolledID: UUID? = nil
    // frames captured via preferences
    @State private var itemFrames: [UUID: CGRect] = [:]
    // viewport frame in global coordinates
    @State private var viewportFrame: CGRect = .zero
    // ignore preference updates while auto-scrolling
    @State private var ignorePreferenceUpdatesWhileAutoScrolling: Bool = false
    
    // debug flag controlling automatic scrolling; default set from initializer
    @State private var debugDisableAutoScroll: Bool = false
    
    // allow injecting a view model for previews/tests and toggling auto-scroll
    // default startWithAutoScroll = true so auto-paging is enabled unless caller opts out
    init(
        navigationPath: Binding<NavigationPath> = .constant(NavigationPath()),
        viewModel: DiscoverViewModel? = nil,
        startWithAutoScroll: Bool = true
    ) {
        _navigationPath = navigationPath
        _viewModel = StateObject(wrappedValue: viewModel ?? DiscoverViewModel())
        // debugDisableAutoScroll is true when startWithAutoScroll == false
        _debugDisableAutoScroll = State(initialValue: !startWithAutoScroll)
    }
    
    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                
                VStack(spacing: 8) {
                    headerView

                    if !isSearchActive {
                        categoryView
                    }
                }
                .padding(.bottom, 8)

                if isSearchActive {
                    SearchResultsView(
                        searchText: searchText,
                        people: searchViewModel.people,
                        rooms: searchViewModel.rooms,
                        selectedFilter: $selectedSearchFilter,
                        isLoading: searchViewModel.isLoading,
                        errorMessage: searchViewModel.errorMessage,
                        onPersonProfileTap: { person in
                            navigationPath.append(
                                ProfileNavigation.otherProfile(
                                    userId: person.id,
                                    name: person.name,
                                    username: person.username
                                )
                            )
                        },
                        onRoomJoinTap: { room in
                            openChatIfPossible(ChatDestination(room: room))
                        },
                        onRoomProfileTap: { room in
                            navigationPath.append(
                                ProfileNavigation.otherProfile(
                                    userId: room.creatorUserId,
                                    name: room.creatorFullName,
                                    username: room.creatorUsername
                                )
                            )
                        },
                        onRoomOptionsTap: { room in
                            selectedPost = DiscoverPost(
                                roomId: room.roomId,
                                creatorUserId: room.creatorUserId,
                                imageName: room.imageUrl,
                                roomImage: room.imageUrl,
                                title: room.title,
                                creatorName: room.creatorFullName,
                                creatorUsername: room.creatorUsername,
                                creatorImageName: room.creatorImageName,
                                viewersCount: room.viewersCount,
                                status: room.lifecycleStatus.code,
                                isVerified: false
                            )
                            withAnimation { showOptions = true }
                        }
                    )
                } else if viewModel.isLoading && viewModel.posts.isEmpty {
                    Spacer(minLength: 0)
                    ProgressView()
                        .tint(.white)
                    Spacer(minLength: 0)
                } else if let errorMessage = viewModel.errorMessage, viewModel.posts.isEmpty {
                    DiscoverRoomsErrorView(message: errorMessage) {
                        viewModel.fetchExploreData()
                        viewModel.fetchCategories()
                    }
                    .padding(.horizontal, 16)
                } else {
                    scrollViewArea
                }
            }
            .background(Color.background.ignoresSafeArea(edges: .bottom))
            .onChange(of: searchText) { newValue in
                guard isSearchActive else { return }
                searchViewModel.search(query: newValue)
            }
            .onChange(of: isSearchActive) { isActive in
                if isActive {
                    searchViewModel.search(query: searchText)
                } else {
                    searchViewModel.reset()
                }
            }
            .navigationDestination(for: String.self) { destination in
                if destination == "Favorites" {
                    FavoriteStreamersView()
                }
            }
            .navigationBarHidden(true)
            .overlay(alignment: .top) {
                if let roomAccessMessage {
                    TransientToastView(message: roomAccessMessage)
                        .padding(.top, 12)
                }
            }
            .alert("Sohbete Katılamıyorsunuz", isPresented: Binding(
                get: { roomAccessError != nil },
                set: { isPresented in
                    if !isPresented {
                        roomAccessError = nil
                    }
                }
            )) {
                Button("Tamam", role: .cancel) { roomAccessError = nil }
            } message: {
                Text(roomAccessError ?? "")
            }
            .alert("Bildirim Açılamadı", isPresented: Binding(
                get: { viewModel.roomNotificationError != nil },
                set: { isPresented in
                    if !isPresented {
                        viewModel.roomNotificationError = nil
                        viewModel.shouldOpenNotificationSettings = false
                    }
                }
            )) {
                if viewModel.shouldOpenNotificationSettings {
                    Button("Ayarları Aç") {
                        viewModel.roomNotificationError = nil
                        viewModel.shouldOpenNotificationSettings = false
                        Task { await PushNotificationManager.shared.openAppNotificationSettings() }
                    }
                }
                Button("Tamam", role: .cancel) {
                    viewModel.roomNotificationError = nil
                    viewModel.shouldOpenNotificationSettings = false
                }
            } message: {
                Text(viewModel.roomNotificationError ?? "")
            }
            .fullScreenCover(item: $chatDestination) { destination in
                ChatView(
                    roomId: destination.roomId,
                    roomTitle: destination.roomTitle,
                    roomOwnerUsername: destination.roomOwnerUsername,
                    roomOwnerUserId: destination.roomOwnerUserId,
                    roomOwnerAvatarURL: destination.roomOwnerAvatarURL
                )
            }
            .navigationDestination(for: ProfileNavigation.self) { destination in
                switch destination {
                case .otherProfile(let userId, let name, let username):
                    OtherUserProfileView(userId: userId, name: name, username: username)
                case .followers(let userId):
                    FollowRelationsView(viewModel: FollowRelationsViewModel(type: .followers, userId: userId))
                case .following(let userId):
                    FollowRelationsView(viewModel: FollowRelationsViewModel(type: .following, userId: userId))
                default:
                    EmptyView()
                }
            }
            .overlay {
                if showOptions {
                    ZStack {
                        Color.black.opacity(0.58)
                            .ignoresSafeArea()
                            .onTapGesture {
                                withAnimation { showOptions = false }
                            }
                        
                        RoomOptionsPopUp(
                            onDismiss: { withAnimation { showOptions = false } },
                            onShare: {
                                withAnimation { showOptions = false }
                                if let roomId = selectedPost?.roomId {
                                    viewModel.fetchShareURL(roomId: roomId)
                                }
                            },
                            onReport: {
                                withAnimation {
                                    showOptions = false
                                    showReportSheet = true
                                }
                            }
                        )
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
            }
            .overlay {
                if showReportSheet, let post = selectedPost {
                    ZStack {
                        Color.black.opacity(0.55)
                            .ignoresSafeArea()
                            .onTapGesture {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                    showReportSheet = false
                                }
                            }
                        
                        VStack {
                            ReportView(viewModel: ReportViewModel(context: .stream(roomId: post.roomId, ownerUsername: post.creatorUsername, streamTitle: post.title)), onDismiss: {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                    showReportSheet = false
                                }
                            })
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .padding(.top, 60)
                            
                            Spacer()
                        }
                    }
                    .zIndex(100)
                }
            }
            .sheet(isPresented: $viewModel.showShareSheet) {
                if let url = viewModel.shareURL {
                    ShareActivityView(items: [ShareMessage.room(title: selectedPost?.title ?? "", url: url)])
                }
            }
        }
        
    }
    
    private var headerView: some View {
        MainHeaderView(
            searchText: $searchText,
            isSearchActive: $isSearchActive,
            onFavoritesTapped: {
                navigationPath.append("Favorites")
            }
        )
    }

    private var categoryView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(viewModel.categories) { category in
                    CategoryButton(
                        category: category,
                        isSelected: viewModel.selectedCategory?.id == category.id
                    ) {
                        withAnimation {
                            if viewModel.selectedCategory?.id == category.id {
                                viewModel.selectedCategory = nil
                            } else {
                                viewModel.selectedCategory = category
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var scrollViewArea: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    scrollViewContent(geometry: geometry)
                }
                .pullToRefresh {
                    await viewModel.refreshExploreData()
                    await viewModel.fetchCategories()
                }
                .scrollPositionCompat(id: $scrolledID)
                .scrollDisabled(visiblePosts.isEmpty && !viewModel.hasMorePages)
                .pagingScrollCompat()
            }
        }
    }
    
    private func scrollViewContent(geometry: GeometryProxy) -> some View {
        let availableHeight = geometry.size.height
        let horizontalMargin: CGFloat = 16
        let cardWidth = geometry.size.width - horizontalMargin * 2
        // Kart yüksekliğini biraz daha küçülterek alt ve üstten pay bırakıyoruz
        let cardHeight = availableHeight * 0.88
        
        return LazyVStack(spacing: 0) {
            if visiblePosts.isEmpty {
                Text("Bu kategoride yayın bulunamadı")
                    .font(.manrope(.medium, size: 14))
                    .foregroundColor(.grayLight)
                    .frame(width: geometry.size.width, height: availableHeight)
            } else {
                ForEach(visiblePosts) { post in
                    ZStack {
                        DiscoverCardContent(
                            post: post,
                            onProfileTap: {
                                navigationPath.append(
                                    ProfileNavigation.otherProfile(
                                        userId: post.creatorUserId,
                                        name: post.creatorName,
                                        username: post.creatorUsername
                                    )
                                )
                            },
                            onJoinTap: {
                                selectedPost = post
                                openChatIfPossible(ChatDestination(post: post))
                            },
                            isNotificationSubscribed: pushManager.isSubscribedToRoom(post.roomId),
                            onNotificationTap: {
                                viewModel.toggleRoomNotification(roomId: post.roomId)
                            },
                            onOptionsTap: {
                                selectedPost = post
                                withAnimation { showOptions = true }
                            }
                        )
                            .frame(width: cardWidth, height: cardHeight)
                            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                    }
                    .frame(width: geometry.size.width, height: availableHeight)
                    .id(post.id)
                }
            }
            if viewModel.hasMorePages {
                VStack(spacing: 12) {
                    if let error = viewModel.loadMoreError {
                        Text(error).foregroundColor(.red)
                        Button("Tekrar Dene") { Task { await viewModel.loadNextPage() } }
                    } else {
                        ProgressView().tint(.white)
                            .task(id: viewModel.pagination?.page) { await viewModel.loadNextPage() }
                    }
                }
                .frame(width: geometry.size.width, height: availableHeight)
            }
        }
    }

    private func openChatIfPossible(_ destination: ChatDestination) {
        Task {
            do {
                let access = try await RoomAccessHelper.validateAccess(
                    roomId: destination.roomId,
                    roomOwnerUserId: destination.roomOwnerUserId
                )
                await showAccessMessageIfNeeded(access?.message)
                chatDestination = destination
            } catch {
                roomAccessError = error.localizedDescription
            }
        }
    }

    private func showAccessMessageIfNeeded(_ message: String?) async {
        guard let message = message?.trimmingCharacters(in: .whitespacesAndNewlines),
              !message.isEmpty else { return }

        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            roomAccessMessage = message
        }

        try? await Task.sleep(nanoseconds: 700_000_000)

        withAnimation(.easeOut(duration: 0.2)) {
            roomAccessMessage = nil
        }
    }
}

// Card content: purely the visual content.
struct DiscoverCardContent: View {
    let post: DiscoverPost
    let onProfileTap: () -> Void
    let onJoinTap: () -> Void
    let isNotificationSubscribed: Bool
    let onNotificationTap: () -> Void
    let onOptionsTap: () -> Void
    
    private var coverPlaceholder: some View {
        ZStack {
            Color(hex: "#202020")
            Image(systemName: "photo")
                .font(.system(size: 40, weight: .light))
                .foregroundColor(.white.opacity(0.35))
        }
        .accessibilityLabel("Kapak görseli mevcut değil veya yüklenemedi")
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Background Image (Room Image from API)
            GeometryReader { geo in
                Group {
                    switch DiscoverCoverSource.resolve(post.roomImage, assetExists: { UIImage(named: $0) != nil }) {
                    case .remote(let url):
                        ReliableAsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            case .failure:
                                coverPlaceholder
                            case .empty:
                                Color.white.opacity(0.05)
                                    .overlay(ProgressView().tint(.white))
                            @unknown default:
                                coverPlaceholder
                            }
                        }
                    case .asset(let name):
                        Image(name).resizable().scaledToFill()
                    case .placeholder:
                        coverPlaceholder
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .clipped()
            }
            
            // Gradient Overlays
            LinearGradient(
                gradient: Gradient(colors: [.black.opacity(0.5), .clear, .black.opacity(0.9)]),
                startPoint: .top,
                endPoint: .bottom
            )
            
            // Top Badges
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(post.isLive ? Color.red : (post.isPlanned ? Color.yellow : Color.gray))
                        .frame(width: 16, height: 16)
                    Text(post.statusLabel)
                        .font(.manrope(.bold, size: 14))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.clear)
                .cornerRadius(20)
                
                Spacer()
                
                if post.isLive {
                    HStack(spacing: 4) {
                        LiveViewerCountBadge(
                            roomId: post.roomId,
                            initialCount: post.viewersCount
                        )
                    }
                }
                
                Button(action: onOptionsTap) {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            
            // Bottom Info
            VStack(alignment: .leading, spacing: 12) {
                Spacer()
                
                Button(action: onProfileTap) {
                    HStack(spacing: 12) {
                        // Creator Avatar
                        Group {
                            if post.creatorImageName.starts(with: "http") {
                                ReliableAsyncImage(url: URL(string: post.creatorImageName)) { image in
                                    image
                                        .resizable()
                                        .scaledToFill()
                                } placeholder: {
                                    Image(systemName: "person.crop.circle.fill")
                                        .resizable()
                                        .foregroundColor(.gray)
                                }
                                .frame(width: 44, height: 44)
                            } else {
                                Image(systemName: "person.crop.circle.fill")
                                    .resizable()
                                    .foregroundColor(.gray)
                                    .frame(width: 44, height: 44)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.1))
                        .clipShape(Circle())
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(post.title)
                                .font(.manrope(.bold, size: 22))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            
                            HStack(spacing: 4) {
                                Text(post.creatorUsername)
                                    .font(.manrope(.medium, size: 14))
                                    .foregroundColor(.white.opacity(0.8))

                                if post.isVerified {
                                    Image(systemName: "checkmark.seal.fill")
                                        .foregroundColor(.white)
                                        .font(.system(size: 12))
                                }
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                
                if post.isLive {
                    Button(action: onJoinTap) {
                        Text("Sohbete Katıl")
                            .font(.manrope(.bold, size: 16))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Color.branding)
                            .cornerRadius(16)
                    }
                    .buttonStyle(.plain)
                    .contentShape(Rectangle())
                    .padding(.horizontal, 16)
                } else if post.isPlanned {
                    HStack(spacing: 12) {
                        HStack {
                            Text(post.scheduledText.isEmpty ? "Tarih belirtilmedi" : post.scheduledText)
                                .font(.manrope(.bold, size: 14))
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                        }
                        .background(Color(hex: "1B1B1B"))
                        .cornerRadius(16)

                        Button(action: onNotificationTap) {
                            Image(systemName: isNotificationSubscribed ? "bell.fill" : "bell")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 56, height: 56)
                                .background(Color(hex: "1B1B1B"))
                                .clipShape(RoundedRectangle(cornerRadius: 18))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .contentShape(Rectangle())
                        .accessibilityLabel(isNotificationSubscribed ? "Yayın hatırlatıcısını kapat" : "Yayın başlayınca bildir")
                    }
                    .padding(.horizontal, 16)
                } else {
                    Text(post.statusLabel)
                        .font(.manrope(.bold, size: 14))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(Color(hex: "1B1B1B"))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal, 16)
                }
                
            }
            .padding(8)
            .padding(.bottom, 16)
            
            
        }
    }
}

private struct DiscoverRoomsErrorView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        Spacer(minLength: 0)

        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 28))
                .foregroundColor(.branding)

            Text(message)
                .font(.manrope(.medium, size: 14))
                .foregroundColor(.grayLight)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Button("Tekrar Dene", action: onRetry)
                .font(.manrope(.bold, size: 14))
                .foregroundColor(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .frame(maxWidth: .infinity)

        Spacer(minLength: 0)
    }
}

private struct ScrollPositionCompatModifier<ID: Hashable>: ViewModifier {
    @Binding var id: ID?
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.scrollPosition(id: $id)
        } else {
            content
        }
    }
}

private struct PagingCompatModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.scrollTargetBehavior(.paging)
        } else {
            content
        }
    }
}

private extension View {
    func scrollPositionCompat<ID: Hashable>(id: Binding<ID?>) -> some View {
        self.modifier(ScrollPositionCompatModifier(id: id))
    }
    func pagingScrollCompat() -> some View {
        self.modifier(PagingCompatModifier())
    }
}



struct DiscoverView_Previews: PreviewProvider {
    static var previews: some View {
        DiscoverView(startWithAutoScroll: true)
    }
}
