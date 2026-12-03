import SwiftUI

struct SearchResultsView: View {
    @ObservedObject private var blockedUsers = BlockedUsersStore.shared
    private var visiblePeople: [FavoriteStreamer] {
        people.filter { blockedUsers.allows(userId: $0.id, username: $0.username) }
    }
    private var visibleRooms: [Room] {
        rooms.filter { blockedUsers.allows(userId: $0.creatorUserId, username: $0.creatorUsername) }
    }

    let searchText: String
    let people: [FavoriteStreamer]
    let rooms: [Room]
    @Binding var selectedFilter: SearchFilterType
    var isLoading: Bool = false
    var errorMessage: String? = nil
    var onPersonProfileTap: (FavoriteStreamer) -> Void
    var onRoomJoinTap: (Room) -> Void
    var onRoomProfileTap: (Room) -> Void
    var onRoomOptionsTap: (Room) -> Void
    var horizontalPadding: CGFloat = 28

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if SearchDataHelper.normalizeQuery(searchText).isEmpty {
                    Text("Aramak istediğin kelimeyi yaz")
                        .font(.manrope(.medium, size: 14))
                        .foregroundColor(.grayLight)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 40)
                } else if isLoading {
                    ProgressView()
                        .tint(.white)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 40)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.manrope(.medium, size: 14))
                        .foregroundColor(.grayLight)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 40)
                } else {
                    SearchFilterChipsView(
                        selectedFilter: $selectedFilter,
                        horizontalPadding: 0
                    )

                    switch selectedFilter {
                    case .people:
                        peopleContent
                    case .chats:
                        chatsContent
                    }
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.bottom)
        }
    }

    @ViewBuilder
    private var chatsContent: some View {
        if visibleRooms.isEmpty {
            emptyResultsView
        } else {
            VStack(spacing: 12) {
                ForEach(visibleRooms) { room in
                    SearchRoomRow(
                        room: room,
                        onProfileTap: { onRoomProfileTap(room) },
                        onJoinTap: { onRoomJoinTap(room) },
                        onOptionsTap: { onRoomOptionsTap(room) }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var peopleContent: some View {
        if visiblePeople.isEmpty {
            emptyResultsView
        } else {
            VStack(spacing: 12) {
                ForEach(visiblePeople) { person in
                    Button {
                        onPersonProfileTap(person)
                    } label: {
                        SearchPersonRow(person: person)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var emptyResultsView: some View {
        Text("Sonuç bulunamadı")
            .font(.manrope(.medium, size: 14))
            .foregroundColor(.grayLight)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 40)
    }
}

private struct SearchRoomRow: View {
    let room: Room
    let onProfileTap: () -> Void
    let onJoinTap: () -> Void
    let onOptionsTap: () -> Void

    var body: some View {
        ZStack {
            RemoteOrAssetImage(source: room.imageUrl, fallbackSystemImage: "photo")
            LinearGradient(colors: [.clear, .black.opacity(0.95)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 14, height: 14)
                    Text(room.lifecycleStatus.displayTitle)
                        .font(.manrope(.medium, size: 14))
                    Spacer()
                    Button(action: onOptionsTap) {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .font(.system(size: 18, weight: .bold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Oda seçenekleri")
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button(action: onProfileTap) {
                        SearchPersonAvatar(source: room.creatorImageName)
                            .frame(width: 36, height: 36)
                            .clipShape(Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("\(room.creatorFullName) profilini aç")
                    Button(action: room.isLive ? onJoinTap : onProfileTap) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(room.title)
                                .font(.manrope(.bold, size: 20))
                                .lineLimit(1)
                            Text(room.creatorUsername.hasPrefix("@") ? room.creatorUsername : "@\(room.creatorUsername)")
                                .font(.manrope(.medium, size: 12))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                }
                if room.isLive {
                    Button(action: onJoinTap) {
                        Text("Sohbete Katıl")
                            .font(.manrope(.semiBold, size: 16))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Color.branding)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(room.roomId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else if room.lifecycleStatus == .planned {
                    Text(scheduledLabel)
                        .font(.manrope(.medium, size: 16))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color(hex: "1B1B1B"))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.1)))
                } else {
                    Text(room.lifecycleStatus.displayTitle)
                        .font(.manrope(.medium, size: 16))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color(hex: "1B1B1B"))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            .padding(12)
        }
        .foregroundColor(.white)
        .buttonStyle(.plain)
        .frame(height: 228)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var scheduledLabel: String {
        guard let date = room.scheduledDate else { return room.scheduledText ?? "Planlandı" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "dd.MM.yy HH.mm"
        return formatter.string(from: date)
    }

    private var statusColor: Color {
        switch room.lifecycleStatus {
        case .planned: return .yellow
        case .live: return .red
        case .closing, .ended, .unknown: return .gray
        }
    }
}

private struct SearchPersonRow: View {
    let person: FavoriteStreamer

    var body: some View {
        HStack(spacing: 10) {
            SearchPersonAvatar(source: person.imageName)
                .frame(width: 48, height: 48)
                .clipShape(Circle())
                .overlay(Circle().stroke(person.isLive ? Color.branding : .clear, lineWidth: 1))

            VStack(alignment: .leading, spacing: 4) {
                if person.isLive {
                    Text(person.title ?? "Canlı Yayın")
                        .font(.manrope(.bold, size: 18))
                        .foregroundColor(.branding)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(person.name)
                            .font(.manrope(.semiBold, size: 14))
                        Text(person.username)
                            .font(.manrope(.medium, size: 12))
                    }
                    .lineLimit(1)
                } else {
                    Text(person.name)
                        .font(.manrope(.bold, size: 18))
                        .lineLimit(1)
                    Text(person.username)
                        .font(.manrope(.medium, size: 14))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if person.isLive {
                Text("Canlı")
                    .font(.manrope(.medium, size: 10))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(hex: "B72618"))
                    .clipShape(Capsule())
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color(hex: "1B1B1B"))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

private struct SearchPersonAvatar: View {
    let source: String

    var body: some View {
        if let url = URL(string: source), url.scheme != nil {
            ReliableAsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .empty:
                    placeholder
                case .failure:
                    placeholder
                @unknown default:
                    placeholder
                }
            }
        } else if UIImage(named: source) != nil {
            Image(source)
                .resizable()
                .scaledToFill()
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.12))
            Image(systemName: "person.fill")
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(.grayLight)
        }
    }
}
