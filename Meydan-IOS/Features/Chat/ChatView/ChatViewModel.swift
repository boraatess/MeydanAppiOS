import Foundation
import FirebaseCore
import FirebaseDatabase
import FirebaseAuth

@MainActor
class ChatViewModel: ObservableObject {
    static let maxPollOptionCount = 5
    // list of messages
    @Published var messages: [Message] = []
    // current message text in the text field
    static let maxMessageCharacterLimit = ChatMessageValidation.characterLimit
    @Published var currentMessageText: String = ""

    var messageLengthWarning: String? {
        ChatMessageValidation.lengthWarning(for: currentMessageText)
    }

    var canSendMessage: Bool {
        isJoinedToRoom && !showRoomEndedInfo && messageLengthWarning == nil
            && !currentMessageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    @Published var messageValidationError: String?
    @Published var pollValidationError: String?

    // RTDB properties
    private var messagesHandle: DatabaseHandle?
    private var roomStatusHandle: DatabaseHandle?
    private var pollHandle: DatabaseHandle?
    private var ownVoteHandle: DatabaseHandle?
    private var ownVoteReference: DatabaseReference?
    private var pollExpiryTimer: Timer?
    @Published private(set) var realtimePoll: RealtimePoll?
    @Published private(set) var pollSyncError: String?
    @Published private(set) var pollVoteSyncError: String?
    @Published private(set) var isOwnPollVoteLoaded = false
    @Published private(set) var hasVotedInActivePoll = false
    @Published private(set) var isPollDeadlineReached = false
    private var locallyVotedPollCreatedAt: Double?
    var allowsMultiplePollAnswers: Bool { realtimePoll?.allowMultiple ?? false }
    var isActivePollExpired: Bool {
        guard let poll = realtimePoll, poll.isActive, let expiresAt = poll.expiresAt else { return false }
        return isPollDeadlineReached || Date().timeIntervalSince1970 * 1000 >= expiresAt
    }
    private var connectionTask: Task<Void, Never>?
    @Published var joinRoomError: String?
    @Published private(set) var isJoiningRoom = false
    @Published private(set) var isJoinedToRoom = false
    private var currentUserId = ""
    @Published private var currentUsername = ""
    private var currentUserAvatar: String?
    private var currentUserTask: Task<Void, Never>?
    private var hasJoinedRoomViewers = false
    private var hasLeftRoomViewers = false
    private var isLeavingRoomViewers = false
    private var hasScheduledRoomClosure = false
    let roomId: String

    private var dbRef: DatabaseReference? {
        guard !RuntimeEnvironment.isSwiftUIPreview,
              FirebaseApp.app() != nil else {
            return nil
        }

        return Database.database().reference()
    }
    
    // Basılı tutularak seçilen mesajı saklar.
    @Published var selectedMessage: Message?
    
    // Mesajlara basılı tutunca açılan aksiyon menüsünün görünürlüğünü kontrol eder.
    @Published var showMessageActions = false
    
    // Sağ üstteki "Daha Fazla" menüsünün görünürlüğünü kontrol eder.
    @Published var showMoreOptionsMenu = false
    
    // "Davet Et" ekranının (sheet) gösterilip gösterilmeyeceğini belirler.
    @Published var showInviteSheet = false
    @Published var isInvitingUser = false
    @Published var inviteErrorMessage: String?
    @Published var inviteSuccessMessage: String?
    @Published var shareURL: URL?
    @Published var showShareSheet = false
    
    // "Katılımcıları Gör" ekranının gösterilip gösterilmeyeceğini belirler.
    @Published var showParticipantsSheet = false
    @Published var participants: [Participant] = []
    @Published var isLoadingParticipants = false
    @Published var participantsErrorMessage: String?
    
    // "Anket Oluştur" ekranının gösterilip gösterilmeyeceğini belirler.
    @Published var showCreatePollSheet = false

    // MARK: - Poll Properties
    enum PollState {
        case none
        case active
        case ended
    }
    
    @Published private(set) var isCreatingPoll = false
    @Published private(set) var isVoting = false
    private var isEndingPoll = false
    @Published var pollState: PollState = .none
    @Published var activePollQuestion: String = ""
    @Published var activePollOptions: [String] = []
    @Published var showPollVoteSheet = false
    @Published var showPollResultsSheet = false

    @Published var showReportSheet = false
    @Published var reportIsStream: Bool = false
    @Published var reportUserName: String? = nil
    @Published var reportUserId: String? = nil
    
    // Çıkış onayı popup'ının görünürlüğünü kontrol eder.
    @Published var showExitConfirmation = false
    @Published var isEndingRoom = false
    @Published var roomActionError: String?
    @Published var roomActionSuccess: String?
    @Published private(set) var isBanningUser = false
    @Published private(set) var isBlockingUser = false
    @Published var isExplicitEndRequested = false
    
    // Yayından çıkarılma alert'inin görünürlüğünü kontrol eder.
    @Published var showKickAlert = false

    // Oda sonlandığında kullanıcıya gösterilecek bilgilendirme ekranı.
    @Published var showRoomEndedInfo = false
    @Published var isRoomClosing = false
    @Published var closingCountdownText: String?
    @Published var roomClosedByUsername: String?

    private var closingCountdownTimer: Timer?
    
    // MARK: - Poll Actions
    @discardableResult
    func startPoll(question: String, options: [String], thisMultiple: Bool = false) async -> Bool {
        guard !isCreatingPoll, !isVoting, !isEndingPoll, pollState != .active else { return false }
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let filteredOptions = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        pollValidationError = ([trimmedQuestion] + filteredOptions).compactMap { ContentFilter.warning(for: $0) }.first
        guard pollValidationError == nil else { return false }
        guard filteredOptions.count <= Self.maxPollOptionCount else {
            pollValidationError = "Ankette en fazla \(Self.maxPollOptionCount) seçenek olabilir."
            return false
        }
        guard !trimmedQuestion.isEmpty, filteredOptions.count >= 2 else {
            pollValidationError = "Lütfen anket sorusunu ve en az iki seçeneği girin."
            return false
        }
        isCreatingPoll = true
        defer { isCreatingPoll = false }
        do {
            let request = CreatePollRequest(
                roomId: roomId,
                question: trimmedQuestion,
                options: filteredOptions,
                thisMultiple: thisMultiple
            )
            let response = try await RoomService.shared.createPoll(request: request)
            guard !response.indicatesFailure else {
                throw NetworkError.serverError(message: response.message ?? "Anket oluşturulamadı.")
            }
            showCreatePollSheet = false
            return true
        } catch {
            pollValidationError = error.localizedDescription
            return false
        }
    }

    func vote(optionIndices: Set<Int>) {
        guard pollState == .active, let poll = realtimePoll, poll.isOpen(), pollSyncError == nil, isOwnPollVoteLoaded, pollVoteSyncError == nil,
              !optionIndices.isEmpty, optionIndices.allSatisfy({ poll.options.indices.contains($0) }),
              (poll.allowMultiple || optionIndices.count == 1),
              !isVoting, !isEndingPoll, !hasVotedInActivePoll else { return }
        let optionIDs = optionIndices.sorted().map { poll.options[$0].id }
        isVoting = true
        Task {
            defer { isVoting = false }
            do {
                let request = VotePollRequest(roomId: roomId, optionIds: optionIDs)
                let response = try await RoomService.shared.votePoll(request: request)
                guard !response.indicatesFailure else {
                    throw NetworkError.serverError(message: response.message ?? "Oy gönderilemedi.")
                }
                guard realtimePoll?.createdAt == poll.createdAt else { return }
                locallyVotedPollCreatedAt = poll.createdAt
                hasVotedInActivePoll = true
                showPollVoteSheet = false
                showPollResultsSheet = false
                // Counts only change when the server's RTDB snapshot arrives.
            } catch {
                roomActionError = error.localizedDescription
            }
        }
    }

    func endPoll() {
        guard isCurrentUserRoomOwner, pollState == .active, !isEndingPoll, !isVoting else { return }
        isEndingPoll = true
        let pollCreatedAt = realtimePoll?.createdAt
        Task {
            defer { isEndingPoll = false }
            do {
                let response = try await RoomService.shared.endPoll(roomId: roomId)
                guard !response.indicatesFailure else {
                    throw NetworkError.serverError(message: response.message ?? "Anket sonlandırılamadı.")
                }
                guard realtimePoll?.createdAt == pollCreatedAt else { return }
                pollState = .ended
                showCreatePollSheet = false
                showPollVoteSheet = false
                showPollResultsSheet = true
            } catch {
                roomActionError = error.localizedDescription
            }
        }
    }
    
    func getTotalVotes() -> Int { realtimePoll?.totalVotes ?? 0 }

    func getPercentage(for index: Int) -> Int { realtimePoll?.percentage(at: index) ?? 0 }

    // Chat odasına ait bilgiler (başlık ve sahibi), header ile uyumlu tutulur
    let roomTitle: String
    let roomOwnerUsername: String
    let roomOwnerUserId: String

    var isCurrentUserRoomOwner: Bool {
        !currentUserId.isEmpty
            && !roomOwnerUserId.isEmpty
            && currentUserId == roomOwnerUserId
    }

    private var hasValidRoomId: Bool {
        !roomId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var exitConfirmationMessage: String {
        isCurrentUserRoomOwner
            ? "Odayı sonlandırmak istediğinizden\nemin misiniz?"
            : "Sohbetten çıkmak istediğinize\nemin misiniz?"
    }
    
    init(
        roomId: String = "test_room_123",
        roomTitle: String = "Türkiye - İspanya Maçı",
        roomOwnerUsername: String = "rumeysasacak",
        roomOwnerUserId: String = ""
    ) {
        self.roomId = roomId
        self.roomTitle = roomTitle
        self.roomOwnerUsername = roomOwnerUsername
        self.roomOwnerUserId = roomOwnerUserId
        // loadMockMessages()
    }

    func handleBackTapped() {
        isExplicitEndRequested = false
        Task {
            await loadCurrentUserIfNeeded()
            showExitConfirmation = true
        }
    }

    func endRoomIfNeededBeforeExit() async -> Bool {
        guard !isEndingRoom else { return false }
        roomActionError = nil

        isEndingRoom = true
        defer { isEndingRoom = false }

        await loadCurrentUserIfNeeded()
        guard hasValidRoomId else {
            roomActionError = "Oda bilgisi bulunamadı."
            return false
        }

        guard !currentUserId.isEmpty else {
            roomActionError = "Kullanıcı bilgileriniz doğrulanamadı. Lütfen tekrar deneyin."
            return false
        }
        if isCurrentUserRoomOwner && !showRoomEndedInfo && !hasScheduledRoomClosure {
            do {
                if isExplicitEndRequested {
                    RoomClosureManager.shared.cancelScheduledClosure(for: roomId)
                    _ = try await RoomService.shared.endRoom(id: roomId)
                } else {
                    RoomClosureManager.shared.scheduleRoomClosure(roomId: roomId, hostUsername: roomOwnerUsername)
                }
                hasScheduledRoomClosure = true
                // The closure succeeded. Viewer cleanup must not trap the host
                // in a room that is already closing or closed.
                if hasJoinedRoomViewers && !hasLeftRoomViewers {
                    _ = try? await RoomService.shared.leaveRoomViewers(id: roomId)
                }
                hasLeftRoomViewers = true
                hasJoinedRoomViewers = false
                isJoinedToRoom = false
                return true
            } catch {
                roomActionError = error.localizedDescription
                return false
            }
        }

        return await leaveRoomViewersIfNeeded(reason: "confirmed_exit")
    }
    
    func connectToWebSocket() {
        print("RTDB listener başlatılıyor...")
        guard hasValidRoomId else {
            print("DEBUG: Chat bağlantısı başlatılmadı; roomId boş. roomId=\(roomId)")
            return
        }

        guard !RuntimeEnvironment.isSwiftUIPreview,
              FirebaseApp.app() != nil else {
            print("DEBUG: Firebase yapılandırılmadığı için RTDB listener başlatılmadı.")
            return
        }

        print("DEBUG: Firebase Auth current uid: \(Auth.auth().currentUser?.uid ?? "nil")")
        guard dbRef != nil else {
            print("DEBUG: Firebase RTDB reference oluşturulamadı.")
            return
        }

        guard connectionTask == nil, !isJoinedToRoom || messagesHandle == nil || roomStatusHandle == nil || pollHandle == nil || ownVoteHandle == nil else { return }
        joinRoomError = nil
        connectionTask = Task {
            defer { connectionTask = nil }
            await loadCurrentUserIfNeeded()
            guard !Task.isCancelled else { return }
            do {
                try await FirebaseAuthSessionManager.validateChatSession()
            } catch {
                joinRoomError = error.localizedDescription
                return
            }
            guard !Task.isCancelled else { return }
            // Keep status updates available even if the join request is rejected for a closed room.
            if self.isCurrentUserRoomOwner {
                RoomClosureManager.shared.cancelScheduledClosure(for: self.roomId)
            }
            if roomStatusHandle == nil { listenForRoomStatus() }
            if !isJoinedToRoom {
                guard await joinRoomViewers() else { return }
            }
            guard !Task.isCancelled else { return }
            if messagesHandle == nil { listenForMessages() }
            if pollHandle == nil { listenForPoll() }
            else if ownVoteHandle == nil, let poll = realtimePoll { listenForOwnVote(pollCreatedAt: poll.createdAt) }
        }
    }

    private func joinRoomViewers() async -> Bool {
        guard hasValidRoomId else {
            joinRoomError = "Oda bilgisi bulunamadı."
            return false
        }

        isJoiningRoom = true
        defer { isJoiningRoom = false }
        do {
            print("DEBUG: join-room-viewers çağrılıyor. roomId=\(roomId)")
            _ = try await RoomService.shared.joinRoomViewers(id: roomId)
            hasJoinedRoomViewers = true
            hasLeftRoomViewers = false
            isJoinedToRoom = true
            if Task.isCancelled {
                await leaveRoomViewersIfNeeded(reason: "cancelled_join")
                return false
            }
            return true
        } catch {
            if !Task.isCancelled && !showRoomEndedInfo { joinRoomError = error.localizedDescription }
            return false
        }
    }

    @discardableResult
    func leaveRoomViewersIfNeeded(reason: String) async -> Bool {
        guard hasValidRoomId else {
            roomActionError = "Oda bilgisi bulunamadı."
            return false
        }

        guard hasJoinedRoomViewers, !hasLeftRoomViewers else { return true }
        guard !isLeavingRoomViewers else { return false }
        isLeavingRoomViewers = true
        defer { isLeavingRoomViewers = false }

        do {
            print("DEBUG: leave-room-viewers çağrılıyor. reason=\(reason), roomId=\(roomId), joined=\(hasJoinedRoomViewers)")
            _ = try await RoomService.shared.leaveRoomViewers(id: roomId)
            hasLeftRoomViewers = true
            hasJoinedRoomViewers = false
            isJoinedToRoom = false
            return true
        } catch {
            roomActionError = error.localizedDescription
            return false
        }
    }
    
    func disconnectFromWebSocket() {
        print("RTDB listener kapatılıyor...")
        connectionTask?.cancel()
        isJoinedToRoom = false
        guard let dbRef else { return }

        if let handle = messagesHandle {
            dbRef.child("rooms").child(roomId).child("messages").removeObserver(withHandle: handle)
        }
        if let handle = roomStatusHandle {
            dbRef.child("rooms").child(roomId).child("status").removeObserver(withHandle: handle)
        }

        if let pollHandle {
            dbRef.child("rooms").child(roomId).child("polls").child("current").removeObserver(withHandle: pollHandle)
        }
        stopOwnVoteListener()
        pollHandle = nil
        pollExpiryTimer?.invalidate()
        pollExpiryTimer = nil
        messagesHandle = nil
        roomStatusHandle = nil
        stopClosingCountdown()
    }
    
    private func listenForMessages() {
        guard let dbRef, hasValidRoomId else { return }

        let roomMessagesRef = dbRef.child("rooms").child(roomId).child("messages")
        
        messagesHandle = roomMessagesRef.queryOrdered(byChild: "createdAt").observe(.value, with: { [weak self] snapshot in
            guard let self = self else { return }
            
            var newMessages: [Message] = []
            
            for child in snapshot.children {
                if let childSnapshot = child as? DataSnapshot,
                   let dict = childSnapshot.value as? [String: Any] {
                    
                    do {
                        let jsonData = try JSONSerialization.data(withJSONObject: dict)
                        var message = try JSONDecoder().decode(Message.self, from: jsonData)
                        message.id = childSnapshot.key // RTDB auto-id'sini atıyoruz
                        message.isCurrentUser = !self.currentUserId.isEmpty
                            && message.senderId == self.currentUserId
                        newMessages.append(message)
                    } catch {
                        print("Mesaj çözümlenemedi: \(error)")
                    }
                }
            }
            
            self.messages = newMessages
        }, withCancel: { [weak self] error in
            Task { @MainActor [weak self] in
                self?.messagesHandle = nil
                self?.joinRoomError = "Sohbet verilerine erişilemedi: " + error.localizedDescription
            }
        })
        
    }

    private func listenForPoll() {
        guard let dbRef, hasValidRoomId else { return }
        pollHandle = dbRef.child("rooms").child(roomId).child("polls").child("current").observe(.value, with: { [weak self] snapshot in
            guard let self else { return }
            guard snapshot.exists() else {
                self.realtimePoll = nil
                self.activePollQuestion = ""
                self.activePollOptions = []
                self.pollState = .none
                self.hasVotedInActivePoll = false
                self.isPollDeadlineReached = false
                self.showPollVoteSheet = false
                self.showPollResultsSheet = false
                self.pollSyncError = nil
                self.stopOwnVoteListener()
                return
            }
            do {
                let data = try JSONSerialization.data(withJSONObject: snapshot.value as Any)
                let poll = try JSONDecoder().decode(RealtimePoll.self, from: data)
                let isNewPoll = self.realtimePoll?.createdAt != poll.createdAt
                self.realtimePoll = poll
                self.activePollQuestion = poll.question
                self.activePollOptions = poll.options.map(\.text)
                // The backend is authoritative about whether a poll has ended.
                // expiresAt only closes voting locally while the backend processes expiry.
                self.pollState = poll.isActive ? .active : .ended
                self.pollSyncError = nil
                if isNewPoll {
                    self.showPollVoteSheet = false
                    self.showPollResultsSheet = false
                    self.hasVotedInActivePoll = false
                    self.isPollDeadlineReached = false
                }
                if isNewPoll || self.ownVoteHandle == nil {
                    self.listenForOwnVote(pollCreatedAt: poll.createdAt)
                }
                if self.pollState == .ended && self.showPollVoteSheet {
                    self.showPollVoteSheet = false
                    self.showPollResultsSheet = true
                }
                self.schedulePollDeadline(poll)
            } catch {
                self.pollSyncError = "Anket verileri okunamadı. Lütfen odaya tekrar girin."
            }
        }, withCancel: { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollHandle = nil
                self?.pollSyncError = "Anket sonuçlarına erişilemedi. Lütfen odaya tekrar girin."
            }
        })
    }

    private func listenForOwnVote(pollCreatedAt: Double) {
        stopOwnVoteListener()
        isOwnPollVoteLoaded = false
        pollVoteSyncError = nil
        guard let dbRef, !currentUserId.isEmpty else { return }
        let reference = dbRef.child("messages").child(roomId).child("poll_votes").child(currentUserId)
        ownVoteReference = reference
        ownVoteHandle = reference.observe(.value, with: { [weak self] snapshot in
            guard let self, self.realtimePoll?.createdAt == pollCreatedAt else { return }
            // Legacy vote records are room-scoped and may belong to a previous poll.
            // Only trust server records carrying this poll's identity; this-session
            // successful votes are tracked locally until the next poll is created.
            self.hasVotedInActivePoll = self.locallyVotedPollCreatedAt == pollCreatedAt
                || Self.voteSnapshot(snapshot, belongsToPollCreatedAt: pollCreatedAt)
            self.isOwnPollVoteLoaded = true
            self.pollVoteSyncError = nil
        }, withCancel: { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.ownVoteHandle = nil
                self?.isOwnPollVoteLoaded = false
                self?.pollVoteSyncError = "Oy bilgisine erişilemedi. Lütfen odaya tekrar girin."
            }
        })
    }

    private static func voteSnapshot(_ snapshot: DataSnapshot, belongsToPollCreatedAt createdAt: Double) -> Bool {
        guard let record = snapshot.value as? [String: Any],
              let identity = record["pollCreatedAt"] ?? record["createdAt"] ?? record["pollId"] else {
            return false
        }
        let recordedCreatedAt: Double?
        if let number = identity as? NSNumber {
            recordedCreatedAt = number.doubleValue
        } else if let string = identity as? String {
            recordedCreatedAt = Double(string)
        } else {
            recordedCreatedAt = nil
        }
        guard let recordedCreatedAt else { return false }
        return abs(recordedCreatedAt - createdAt) < 1
    }

    private func stopOwnVoteListener() {
        isOwnPollVoteLoaded = false
        if let ownVoteHandle {
            ownVoteReference?.removeObserver(withHandle: ownVoteHandle)
        }
        ownVoteHandle = nil
        ownVoteReference = nil
    }

    private func schedulePollDeadline(_ poll: RealtimePoll) {
        pollExpiryTimer?.invalidate()
        pollExpiryTimer = nil
        guard poll.isActive, let expiresAt = poll.expiresAt else {
            isPollDeadlineReached = false
            return
        }
        let secondsRemaining = expiresAt / 1000 - Date().timeIntervalSince1970
        if secondsRemaining <= 0 {
            isPollDeadlineReached = true
            return
        }
        isPollDeadlineReached = false
        pollExpiryTimer = Timer.scheduledTimer(withTimeInterval: secondsRemaining, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.realtimePoll?.createdAt == poll.createdAt else { return }
                // Expiry closes voting locally; only the RTDB isActive flag ends the poll.
                self.isPollDeadlineReached = true
            }
        }
    }

    private func listenForRoomStatus() {
        guard let dbRef, hasValidRoomId else { return }

        roomStatusHandle = dbRef.child("rooms").child(roomId).child("status").observe(.value, with: { [weak self] snapshot in
            guard let self else { return }

            if let status = snapshot.value as? String {
                self.handleRoomStatus(state: status, closeDeadline: nil, closedBy: nil)
            } else if let status = snapshot.value as? Int,
                      status == 2 || status == 3 {
                self.handleRoomStatus(state: "closed", closeDeadline: nil, closedBy: nil)
            } else if let dict = snapshot.value as? [String: Any] {
                let state = (dict["state"] as? String)
                    ?? (dict["status"] as? String)
                    ?? ""
                let closeDeadline = (dict["closeDeadline"] as? TimeInterval)
                    ?? (dict["closeDeadline"] as? NSNumber)?.doubleValue
                    ?? (dict["deadline"] as? TimeInterval)
                    ?? (dict["deadline"] as? NSNumber)?.doubleValue
                let closedBy = (dict["closedBy"] as? String)
                    ?? (dict["closedByUsername"] as? String)
                    ?? (dict["hostUsername"] as? String)

                self.handleRoomStatus(state: state, closeDeadline: closeDeadline, closedBy: closedBy)
            }
        }, withCancel: { [weak self] error in
            Task { @MainActor [weak self] in
                self?.roomStatusHandle = nil
                self?.joinRoomError = "Sohbet verilerine erişilemedi: " + error.localizedDescription
            }
        })
    }

    private func handleRoomStatus(state: String, closeDeadline: TimeInterval?, closedBy: String?) {
        switch state.lowercased() {
        case "closing":
            showRoomEndedInfo = false
            roomClosedByUsername = closedBy
            isRoomClosing = true
            startClosingCountdown(deadlineMillis: closeDeadline)
        case "active":
            hasScheduledRoomClosure = false
            showRoomEndedInfo = false
            isRoomClosing = false
            roomClosedByUsername = nil
            stopClosingCountdown()
        case "closed", "ended", "finished":
            roomClosedByUsername = closedBy
            isRoomClosing = false
            stopClosingCountdown()
            showRoomEndedInfoIfNeeded()
        default:
            break
        }
    }

    private func startClosingCountdown(deadlineMillis: TimeInterval?) {
        stopClosingCountdown()
        updateClosingCountdown(deadlineMillis: deadlineMillis)

        guard let deadlineMillis else { return }
        closingCountdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateClosingCountdown(deadlineMillis: deadlineMillis)
            }
        }
    }

    private func updateClosingCountdown(deadlineMillis: TimeInterval?) {
        guard let deadlineMillis else {
            closingCountdownText = nil
            return
        }

        let remainingSeconds = max(Int(ceil((deadlineMillis - Date().timeIntervalSince1970 * 1000) / 1000)), 0)
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        closingCountdownText = String(format: "%02d:%02d", minutes, seconds)
    }

    private func stopClosingCountdown() {
        closingCountdownTimer?.invalidate()
        closingCountdownTimer = nil
        closingCountdownText = nil
    }

    private func showRoomEndedInfoIfNeeded() {
        joinRoomError = nil
        showInviteSheet = false
        showParticipantsSheet = false
        showCreatePollSheet = false
        showPollVoteSheet = false
        showPollResultsSheet = false
        showReportSheet = false
        showMoreOptionsMenu = false
        showExitConfirmation = false
        showRoomEndedInfo = true
    }
    
    // MARK: - User Actions
    
    func sendMessage() {
        if let warning = messageLengthWarning {
            messageValidationError = warning
            return
        }
        let messageText = currentMessageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !messageText.isEmpty, isJoinedToRoom, !showRoomEndedInfo else { return }
        messageValidationError = ContentFilter.warning(for: messageText)
        guard messageValidationError == nil else { return }
        currentMessageText = ""

        Task {
            await loadCurrentUserIfNeeded()
            do {
                try await FirebaseAuthSessionManager.validateChatSession()
                persistMessage(text: messageText)
            } catch {
                messageValidationError = error.localizedDescription
                if currentMessageText.isEmpty { currentMessageText = messageText }
            }
        }
    }

    private func persistMessage(text: String) {
        if let warning = ChatMessageValidation.lengthWarning(for: text) {
            messageValidationError = warning
            return
        }
        guard let dbRef else {
            print("DEBUG: Firebase yapılandırılmadığı için mesaj RTDB'ye yazılmadı.")
            return
        }

        guard hasValidRoomId else {
            print("DEBUG: Mesaj RTDB'ye yazılmadı; roomId boş. roomId=\(roomId)")
            return
        }
        
        // Şimdiki zamanı "HH:mm" formatında al
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let currentTimeString = formatter.string(from: Date())
        
        let newMessage = Message(
            id: nil,
            text: text,
            senderId: currentUserId.isEmpty ? nil : currentUserId,
            username: currentUsername.isEmpty ? nil : currentUsername,
            authorName: currentUsername.isEmpty ? nil : currentUsername,
            authorAvatar: currentUserAvatar,
            authorRole: .user,
            timestamp: currentTimeString,
            createdAt: nil,
            isCurrentUser: true
        )
        
        do {
            let encodedData = try JSONEncoder().encode(newMessage)
            if var dict = try JSONSerialization.jsonObject(with: encodedData, options: []) as? [String: Any] {
                // Sunucu saatini ekle (ServerValue.timestamp())
                dict["createdAt"] = ServerValue.timestamp()
                
                // AutoID ile yeni mesaj düğümü oluştur ve veriyi bas
                let roomMessagesRef = dbRef.child("rooms").child(roomId).child("messages").childByAutoId()
                roomMessagesRef.setValue(dict) { [weak self] error, _ in
                    guard let error else { return }
                    Task { @MainActor [weak self] in
                        self?.messageValidationError = "Mesaj gönderilemedi: " + error.localizedDescription
                        if self?.currentMessageText.isEmpty == true { self?.currentMessageText = text }
                    }
                }
            }
        } catch {
            print("Mesaj gönderilirken hata oluştu: \(error)")
        }
    }

    private func loadCurrentUserIfNeeded() async {
        guard currentUserId.isEmpty || currentUsername.isEmpty else { return }
        if let currentUserTask {
            await currentUserTask.value
            return
        }
        let task = Task { @MainActor in
            do {
                let response = try await AuthService.shared.getMe()
                currentUserId = response.user.resolvedId ?? ""
                currentUsername = response.user.username ?? ""
                currentUserAvatar = response.user.profile?.avatar
            } catch {
                print("DEBUG: Chat kullanıcı bilgisi alınamadı: \(error.localizedDescription)")
            }
        }
        currentUserTask = task
        await task.value
        currentUserTask = nil
    }

    // MARK: - Message Actions
    
    func handleLongPress(on message: Message) {
        // Zaten bir menü açıksa, tekrar basıldığında kapat
        if showMessageActions && selectedMessage?.id == message.id {
            dismissMessageActions()
        } else {
            selectedMessage = message
            showMessageActions = true
        }
    }
    
    func dismissMessageActions() {
        showMessageActions = false
        // Animasyonun bitmesi için küçük bir gecikme sonrası modeli temizle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.selectedMessage = nil
        }
    }
    
    func reactToMessage(with emoji: String, to message: Message) {
        print("Reacting with \(emoji) to message: \(message.text)")
        dismissMessageActions()
    }
    
    // Menüdeki her bir eylem için fonksiyonlar (şimdilik print yapacaklar)
    func replyToMessage(_ message: Message) { print("Replying to: \(message.text)") }
    func copyMessage(_ message: Message) { print("Copied: \(message.text)") }
    func editMessage(_ message: Message) { print("Editing: \(message.text)") }
    func deleteMessage(_ message: Message) { print("Deleting: \(message.text)") }
    
    func reportMessage(_ message: Message) {
        print("Reporting: \(message.text)")
        // Kullanıcı şikayeti için sheet aç
        reportIsStream = false
        reportUserName = message.resolvedUsername ?? "Bilinmeyen"
        reportUserId = message.senderId
        // Menü overlay'ini kapatıp ardından sheet'i göster
        dismissMessageActions()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            self.showReportSheet = true
        }
    }
    func blockUser(_ message: Message) async {
        guard !isBlockingUser else { return }
        isBlockingUser = true
        defer { isBlockingUser = false }
        roomActionError = nil
        roomActionSuccess = nil
        await loadCurrentUserIfNeeded()
        guard let targetId = message.senderId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !targetId.isEmpty, !currentUserId.isEmpty,
              targetId != currentUserId, !message.isCurrentUser else {
            roomActionError = "Bu kullanıcı engellenemiyor. Kullanıcı bilgilerini kontrol edin."
            return
        }
        do {
            _ = try await UserService.shared.blockUser(with: targetId)
            BlockedUsersStore.shared.setBlocked(true, userId: targetId, username: message.resolvedUsername)
            AppMemoryCache.shared.removeValue(forKey: "otherUserProfile.\(targetId)")
            AppMemoryCache.shared.removeValue(forKey: "favorites.streamers")
            roomActionSuccess = "Kullanıcı engellendi."
        } catch {
            roomActionError = error.localizedDescription
        }
    }

    func canBanUser(_ message: Message) -> Bool {
        guard isCurrentUserRoomOwner,
              let targetId = message.senderId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !targetId.isEmpty else { return false }
        return targetId != currentUserId && targetId != roomOwnerUserId && !message.isCurrentUser
    }

    func banUser(_ message: Message) async {
        guard !isBanningUser else { return }
        roomActionError = nil
        roomActionSuccess = nil
        guard canBanUser(message), hasValidRoomId, !showRoomEndedInfo,
              let targetId = message.senderId?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            roomActionError = "Bu kullanıcıyı odadan çıkaramazsınız. İşlemi yalnızca oda sahibi yapabilir."
            return
        }
        isBanningUser = true
        defer { isBanningUser = false }
        do {
            let response = try await RoomService.shared.banUser(
                request: BanRoomUserRequest(roomId: roomId, userIdToBan: targetId)
            )
            participants.removeAll { $0.userId == targetId }
            roomActionSuccess = response.message?.isEmpty == false
                ? response.message : "Kullanıcı odadan çıkarıldı ve odaya erişimi engellendi."
        } catch {
            roomActionError = error.localizedDescription
        }
    }

    func muteUser(author: String) { print("Muting user: \(author)") }
    
    func inviteUser(username: String) {
        guard !isInvitingUser else { return }
        let trimmedUsername = username
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "@", with: "")
        
        guard !trimmedUsername.isEmpty else {
            inviteErrorMessage = "Lütfen bir kullanıcı adı girin."
            inviteSuccessMessage = nil
            return
        }

        guard hasValidRoomId else {
            inviteErrorMessage = "Oda bilgisi bulunamadı."
            inviteSuccessMessage = nil
            print("DEBUG: Davet gönderilemedi; roomId boş. roomId=\(roomId)")
            return
        }
        
        isInvitingUser = true
        inviteErrorMessage = nil
        inviteSuccessMessage = nil
        
        Task {
            do {
                await loadCurrentUserIfNeeded()
                guard !currentUserId.isEmpty,
                      !currentUsername.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    isInvitingUser = false
                    inviteErrorMessage = "Kullanıcı bilgileriniz doğrulanamadı. Lütfen tekrar deneyin."
                    return
                }
                guard !isCurrentUser(username: trimmedUsername) else {
                    isInvitingUser = false
                    inviteErrorMessage = "Kendinizi odaya davet edemezsiniz."
                    return
                }

                let target = try await UserService.shared.getOtherUser(with: trimmedUsername)
                guard let targetId = target.user._id ?? target.user.id, !targetId.isEmpty else {
                    throw NetworkError.serverError(message: "Davet edilecek kullanıcı bulunamadı.")
                }
                let request = RoomInviteRequest(roomId: roomId, targetUserId: targetId)
                print("DEBUG: Davet isteği gönderiliyor. roomId=\(roomId), username=\(trimmedUsername)")
                _ = try await RoomService.shared.inviteUser(request: request)
                isInvitingUser = false
                inviteSuccessMessage = "@\(trimmedUsername) kullanıcısına davet gönderildi."
            } catch {
                isInvitingUser = false
                inviteErrorMessage = error.localizedDescription
            }
        }
    }
    
    func resetInviteState() {
        inviteErrorMessage = nil
        inviteSuccessMessage = nil
    }

    func canOpenParticipantProfile(_ participant: Participant) -> Bool {
        guard !currentUserId.isEmpty else { return false }
        return participant.userId != currentUserId && !isCurrentUser(username: participant.username)
    }

    func isCurrentUser(username: String) -> Bool {
        let lhs = username
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "@", with: "")
            .lowercased()
        let rhs = currentUsername
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "@", with: "")
            .lowercased()
        return !lhs.isEmpty && !rhs.isEmpty && lhs == rhs
    }

    var shareInviterUsername: String { currentUsername }

    func shareRoom() {
        guard hasValidRoomId else {
            inviteErrorMessage = "Oda bilgisi bulunamadı."
            return
        }

        Task {
            do {
                await loadCurrentUserIfNeeded()
                let response = try await RoomService.shared.fetchRoomShareURL(id: roomId)
                if let urlString = response.resolvedURL, let url = URL(string: urlString) {
                    shareURL = url
                } else {
                    shareURL = URL(string: "\(AppConfig.apiBaseURL)/rooms/share/\(roomId)")
                }
            } catch {
                print("DEBUG: Chat oda paylaşım linki alınamadı: \(error.localizedDescription)")
                shareURL = URL(string: "\(AppConfig.apiBaseURL)/rooms/share/\(roomId)")
            }

            showShareSheet = shareURL != nil
        }
    }
    
    func loadParticipants() {
        guard !isLoadingParticipants else { return }
        isLoadingParticipants = true
        participantsErrorMessage = nil
        
        Task {
            do {
                await loadCurrentUserIfNeeded()
                let response = try await RoomService.shared.fetchRoomViewers(id: roomId)
                participants = response.viewers.map { viewer in
                    let resolvedUserId = viewer._id
                    let resolvedName: String
                    if !viewer.fullName.isEmpty {
                        resolvedName = viewer.fullName
                    } else if !viewer.username.isEmpty {
                        resolvedName = viewer.username
                    } else {
                        resolvedName = "Kullanıcı"
                    }
                    
                    return Participant(
                        id: resolvedUserId.isEmpty ? "\(viewer.username)-\(UUID().uuidString)" : resolvedUserId,
                        userId: resolvedUserId,
                        name: resolvedName,
                        username: viewer.username,
                        avatar: viewer.profileAvatar
                    )
                }
                isLoadingParticipants = false
            } catch {
                isLoadingParticipants = false
                participantsErrorMessage = error.localizedDescription
            }
        }
    }
    
    func resetParticipantsState() {
        participants = []
        participantsErrorMessage = nil
        isLoadingParticipants = false
    }
    
    func reportCurrentStream() {
        // Yayını şikayet etmek için sheet açılır
        reportIsStream = true
        // Eğer başka menüler açıksa kapat
        showMoreOptionsMenu = false
        // Küçük bir gecikme sonrası sheet'i göster
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.showReportSheet = true
        }
    }
    
    // MARK: - Mentions
    @Published var filteredUsers: [String] = []
    @Published var showMentionList = false
    
    private var allParticipants: [String] {
        let store = BlockedUsersStore.shared
        let names = participants.filter { store.allows(userId: $0.userId, username: $0.username) }.map(\.username)
        let senders = messages.filter { store.allows(userId: $0.senderId, username: $0.resolvedUsername) }.compactMap(\.resolvedUsername)
        return Array(Set((names + senders).map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        }.filter { !$0.isEmpty })).sorted()
    }
    
    func handleTextChange(_ text: String) {
        if let lastWord = text.split(separator: " ").last, lastWord.hasPrefix("@") {
            let query = String(lastWord.dropFirst()).lowercased()
            if query.isEmpty {
                filteredUsers = allParticipants
            } else {
                filteredUsers = allParticipants.filter { $0.lowercased().contains(query) }
            }
            showMentionList = !filteredUsers.isEmpty
        } else {
            showMentionList = false
        }
    }
    
    func selectMention(username: String) {
        if let lastAtRange = currentMessageText.range(of: "@", options: .backwards) {
            let prefix = currentMessageText[..<lastAtRange.lowerBound]
            currentMessageText = String(prefix) + "@" + username + " "
        }
        showMentionList = false
    }
    
    // MARK: - Mock Data
    
    private func loadMockMessages() {
        self.messages = [
            Message(text: "Arda Güler harika oynuyor bu dünya kupasında.", authorName: "asliyilmaz", authorAvatar: "https://i.pravatar.cc/150?u=asli", authorRole: .user, timestamp: "19:31"),
            Message(text: "Sakatlanmaz umarım.", authorName: nil, authorAvatar: nil, authorRole: .moderator, timestamp: "19:31"),
            Message(text: "Harika bir şuttu direkten döndü.", authorName: "ahmetozturk", authorAvatar: "https://i.pravatar.cc/150?u=ahmet", authorRole: .user, timestamp: "19:32"),
            Message(text: "Harika bir şuttu direkten döndü.", authorName: nil, authorAvatar: nil, authorRole: .moderator, timestamp: "19:32"),
            Message(text: "Arda Güler harika oynuyor bu dünya kupasında.", authorName: "asliyilmaz", authorAvatar: "https://i.pravatar.cc/150?u=asli", authorRole: .user, timestamp: "19:33"),
            Message(text: "Hakem ofsayt kararı verdi.", authorName: "cicekece", authorAvatar: "", authorRole: .chatOwner, timestamp: "19:32"),
            Message(text: "Sakatlanmaz umarım.", authorName: "asliyilmaz", authorAvatar: "https://i.pravatar.cc/150?u=asli", authorRole: .user, timestamp: "19:33"),
            Message(text: "Buna nasıl kart çıkmaz?", authorName: nil, authorAvatar: nil, authorRole: .moderator, timestamp: "19:34"),
            Message(text: "Buna nasıl kart çıkmaz?", authorName: "asliyilmaz", authorAvatar: "https://i.pravatar.cc/150?u=asli", authorRole: .user, timestamp: "19:34"),
        ]
    }
}
