import SwiftUI

struct PollVoteView: View {
    @ObservedObject var viewModel: ChatViewModel
    @State private var selectedOptions: Set<Int> = []

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Anket")
                    .font(.manrope(.bold, size: 20))
                    .foregroundColor(.white)
                Spacer()
                Button(action: { 
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        viewModel.showPollVoteSheet = false 
                    }
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 14)
            .padding(.bottom, 22)
            
            VStack(alignment: .leading, spacing: 20) {
                Text(viewModel.activePollQuestion)
                    .font(.manrope(.medium, size: 20))
                    .foregroundColor(.white)

                if viewModel.isActivePollExpired {
                    Text("Anket süresi doldu. Sonuçlar sunucudan bekleniyor.")
                        .font(.footnote)
                        .foregroundColor(.white.opacity(0.7))
                }
                
                if let error = viewModel.pollSyncError ?? viewModel.pollVoteSyncError {
                    Text(error).font(.footnote).foregroundColor(.red)
                }
                VStack(spacing: 16) {
                    ForEach(0..<viewModel.activePollOptions.count, id: \.self) { index in
                        Button(action: {
                            guard !viewModel.isActivePollExpired else { return }
                            if viewModel.allowsMultiplePollAnswers {
                                if selectedOptions.contains(index) { selectedOptions.remove(index) }
                                else { selectedOptions.insert(index) }
                            } else {
                                selectedOptions = [index]
                            }
                        }) {
                            HStack {
                                Text(viewModel.activePollOptions[index])
                                    .font(.manrope(.medium, size: 16))
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 56)
                            .background(selectedOptions.contains(index) ? Color.branding.opacity(0.2) : Color(hex: "#363636"))
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(selectedOptions.contains(index) ? Color.branding : Color.clear, lineWidth: 1)
                            )
                            .foregroundColor(.white)
                        }
                        .disabled(viewModel.isActivePollExpired)
                    }
                }

                if viewModel.isCurrentUserRoomOwner {
                    Button(action: {
                        viewModel.endPoll()
                    }) {
                        Text("Anketi Sonlandır")
                            .font(.manrope(.bold, size: 18))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color(hex: "#FF5C5C"))
                            .cornerRadius(16)
                    }
                    .padding(.top, 8)
                }
                Button(action: {
                    viewModel.vote(optionIndices: selectedOptions)
                }) {
                    Text(viewModel.isVoting ? "Gönderiliyor…" : "Gönder")
                        .font(.manrope(.bold, size: 18))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(!selectedOptions.isEmpty ? Color.branding : Color.gray)
                        .cornerRadius(16)
                }
                .disabled(selectedOptions.isEmpty || viewModel.isActivePollExpired || viewModel.isVoting || viewModel.pollSyncError != nil || viewModel.hasVotedInActivePoll || !viewModel.isOwnPollVoteLoaded || viewModel.pollVoteSyncError != nil)
                .padding(.top, 8)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .padding(0)
        .background(Color(hex: "#1B1B1B"))
        .cornerRadius(18)
        .padding(.horizontal, 34)
    }
}
