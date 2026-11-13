import SwiftUI

@MainActor
struct MainTabView: View {
    
    @State private var selectedTab: Tab = .home
    @State private var previousTab: Tab = .home
    @State private var navigationSession = UUID()
    @State private var profilePath: [ProfileNavigation] = []
    @State private var homePath = NavigationPath()
    @State private var discoverPath = NavigationPath()
    @ObservedObject private var notificationBadge = NotificationBadgeManager.shared
    
    init() {
        UITabBar.appearance().isHidden = true
    }
    
    @EnvironmentObject var appFlowState: AppFlowState
    
    private var showsTabBar: Bool {
        profilePath.isEmpty && homePath.isEmpty && discoverPath.isEmpty && selectedTab != .plus
    }

    private let tabBarReservedHeight: CGFloat = 76
    

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .home:
                    HomeView(navigationPath: $homePath)
                case .discover:
                    DiscoverView(navigationPath: $discoverPath)
                case .plus:
                    CreateRoomView {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            selectedTab = previousTab
                        }
                    }
                case .notification:
                    NotificationView()
                case .profile:
                    ProfileView(path: $profilePath)
                default:
                    Color.black.ignoresSafeArea()
                }
            }
            .id(navigationSession)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if showsTabBar {
                    Color.clear.frame(height: tabBarReservedHeight)
                }
            }

            if showsTabBar {
                CustomTabBar(
                    selectedTab: $selectedTab,
                    previousTab: $previousTab,
                    homePath: $homePath,
                    hasUnreadNotifications: notificationBadge.hasUnreadNotifications
                )
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: .roomClosedReturnHome)) { _ in
            homePath = NavigationPath()
            discoverPath = NavigationPath()
            profilePath = []
            previousTab = .home
            selectedTab = .home
            navigationSession = UUID()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openOwnProfile)) { _ in
            homePath = NavigationPath()
            discoverPath = NavigationPath()
            profilePath = []
            previousTab = .profile
            selectedTab = .profile
            navigationSession = UUID()
        }
        .task {
            await notificationBadge.refresh()
        }
        .onChange(of: appFlowState.deepLinkTarget) { target in
            if let target = target {
                switch target {
                case .otherProfile(let username):
                    selectedTab = .profile
                    profilePath = []
                    // Assuming you have an endpoint or logic that fetches ID from username, 
                    // or OtherUserProfileView can take just username. 
                    // Let's push to otherProfile navigation.
                    // For now, we will pass empty ID and Name, as OtherUserProfileView might need updates 
                    // to fetch user by username. We'll pass username for all fields or modify the enum.
                    profilePath.append(.otherProfile(userId: "", name: username, username: username))
                }
                // Reset target
                appFlowState.deepLinkTarget = nil
            }
        }
    }
}

private struct CustomTabBar: View {
    @Binding var selectedTab: Tab
    @Binding var previousTab: Tab
    @Binding var homePath: NavigationPath
    let hasUnreadNotifications: Bool
    private var validTabs: [Tab] {
        Tab.allCases.filter { $0 != .testChatRoom }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(validTabs, id: \.self) { tab in
                Button {
                    if selectedTab == tab, tab == .home {
                        homePath = NavigationPath()
                    }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if tab != .plus {
                            previousTab = tab
                        }
                        selectedTab = tab
                    }
                } label: {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(selectedTab == tab ? Color(hex: "333333") : .clear)

                        tabIcon(tab)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if selectedTab == tab {
                            Capsule()
                                .fill(Color.branding)
                                .frame(width: 24, height: 3)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tabLabel(tab))
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color(hex: "1B1B1B"), in: RoundedRectangle(cornerRadius: 20))
    }

    private func tabLabel(_ tab: Tab) -> String {
        switch tab {
        case .home: return "Ana Sayfa"
        case .discover: return "Keşfet"
        case .plus: return "Yayın Oluştur"
        case .notification: return "Bildirimler"
        case .profile: return "Profil"
        case .testChatRoom: return "Sohbet"
        }
    }

    private func tabIcon(_ tab: Tab) -> some View {
        Group {
            switch tab {
            case .discover:
                Image("mdi_movie-search-outline")
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
            default:
                Image(systemName: tabSymbol(tab))
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: 20, height: 20)
        .foregroundColor(.white)
        .overlay(alignment: .topTrailing) {
            if tab == .notification && hasUnreadNotifications {
                Circle()
                    .fill(Color.white)
                    .frame(width: 6, height: 6)
                    .overlay(Circle().stroke(Color(hex: "1B1B1B"), lineWidth: 1.5))
                    .offset(x: 2, y: -1)
            }
        }
    }

    private func tabSymbol(_ tab: Tab) -> String {
        switch tab {
        case .home: return "house.fill"
        case .discover: return "film"
        case .plus: return "plus.circle.fill"
        case .notification: return "bell.fill"
        case .profile: return "person.fill"
        case .testChatRoom: return "bubble.fill"
        }
    }
}


#Preview {
    MainTabView()
        .environmentObject(AuthenticationManager())
        .environmentObject(AppFlowState())
}
