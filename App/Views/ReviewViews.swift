import SwiftUI

/// A review with its stars, and the developer's answer below it if there is one. Tapping "Answer" opens the editor.
struct ReviewRow: View {
    let review: Review
    let app: StoreApp?
    let icon: URL?
    @State private var answering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if let app { AppIcon(app: app, url: icon, size: 22) }
                Text(String(repeating: "★", count: review.rating) + String(repeating: "☆", count: max(0, 5 - review.rating)))
                    .foregroundStyle(Color.sales)
                    .accessibilityLabel(Text("\(review.rating) of 5 stars"))
                Spacer()
                Text(review.date.formatted(.dateTime.day().month(.abbreviated)))
                    .font(.caption).foregroundStyle(Color.muted)
            }
            if !review.title.isEmpty { Text(review.title).font(.body.weight(.semibold)) }
            if !review.body.isEmpty { Text(review.body).font(.callout) }
            HStack {
                // Apple names the storefront with three letters, e.g. DEU or USA.
                Text(verbatim: "\(review.nickname) · \(review.territory)")
                    .font(.caption).foregroundStyle(Color.muted)
                Spacer()
                if review.response == nil {
                    Button("Answer") { answering = true }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                }
            }

            if let response = review.response {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("Your answer").font(.caption.weight(.semibold))
                        if response.state != "PUBLISHED" {
                            Text("Waiting for Apple").font(.caption).foregroundStyle(Color.muted)
                        }
                    }
                    Text(response.body).font(.callout).foregroundStyle(Color.ink.opacity(0.85))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 14))
                .contentShape(.rect(cornerRadius: 14))
                .onTapGesture { answering = true }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(Text("Edit answer"))
                .padding(.top, 4)
            }
        }
        .sheet(isPresented: $answering) { AnswerSheet(review: review) }
    }
}

/// Writes, replaces or removes the public answer to a review. Apple checks it before it shows in the store.
struct AnswerSheet: View {
    let review: Review
    @Environment(Dashboard.self) private var dashboard
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isSending = false
    @State private var error: String?
    @FocusState private var focused: Bool

    /// Apple's limit for an answer.
    private static let limit = 5970

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(repeating: "★", count: review.rating)).foregroundStyle(Color.sales)
                        if !review.title.isEmpty { Text(review.title).font(.body.weight(.semibold)) }
                        if !review.body.isEmpty { Text(review.body).font(.callout).foregroundStyle(Color.muted) }
                    }
                }
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 160)
                        .focused($focused)
                } footer: {
                    Text("Shown under the review in the App Store, after Apple has checked it, usually within a day. A review has one answer; a new one replaces it.")
                }
                if let error {
                    Section { Text(error).font(.footnote).foregroundStyle(.red) }
                }
                if let response = review.response {
                    Section {
                        Button("Remove answer", role: .destructive) { Task { await remove(response) } }
                            .disabled(isSending)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .backdrop()
            .navigationTitle(review.response == nil ? "Answer" : "Edit answer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending {
                        ProgressView()
                    } else {
                        Button("Send", systemImage: "paperplane", role: .confirm) { Task { await send() } }
                            .disabled(trimmed.isEmpty || trimmed.count > Self.limit || trimmed == review.response?.body)
                    }
                }
            }
            .onAppear {
                text = review.response?.body ?? ""
                focused = true
            }
        }
        .presentationDetents([.large])
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func send() async {
        isSending = true
        defer { isSending = false }
        do {
            let response: ReviewResponse
            if dashboard.isDemo {
                response = ReviewResponse(id: "demo-" + review.id, body: trimmed, state: "PENDING_PUBLISH", date: .now)
            } else {
                guard let account = dashboard.account else { return }
                response = try await Client(key: account.key).respond(to: review.id, with: trimmed)
            }
            dashboard.setResponse(response, forReview: review.id)
            dismiss()
        } catch {
            self.error = ErrorText.short(error)
        }
    }

    private func remove(_ response: ReviewResponse) async {
        isSending = true
        defer { isSending = false }
        do {
            if !dashboard.isDemo, let account = dashboard.account {
                try await Client(key: account.key).deleteResponse(response.id)
            }
            dashboard.setResponse(nil, forReview: review.id)
            dismiss()
        } catch {
            self.error = ErrorText.short(error)
        }
    }
}
