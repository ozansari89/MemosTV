import SwiftUI

struct SettingsView: View {
    var onSave: () -> Void
    var onDismiss: (() -> Void)? = nil

    @State private var serverURL: String = AppConfig.serverURL ?? ""
    @State private var token: String = AppConfig.token ?? ""
    @State private var status: String?
    @State private var isChecking = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(white: 0.18), Color(white: 0.05)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 36) {
            Text("Memos Bağlantısı")
                .font(.system(size: 52, weight: .bold))

            Text("Sunucu adresi ve erişim tokenını gir. Token, Memos'ta Ayarlar > Erişim Tokenları bölümünden alınır.")
                .font(.title3)
                .foregroundStyle(.secondary)

            TextField("Sunucu adresi (örn. http://192.168.1.10:5230)", text: $serverURL)
                .textContentType(.URL)
                .autocorrectionDisabled()

            SecureField("Erişim tokenı", text: $token)

            if let status {
                Text(status)
                    .font(.headline)
                    .foregroundStyle(status.hasPrefix("Bağlandı") ? .green : .red)
            }

            HStack(spacing: 30) {
                Button(isChecking ? "Kontrol ediliyor..." : "Kaydet ve bağlan") {
                    Task { await save() }
                }
                .disabled(isChecking)

                if let onDismiss {
                    Button("Kapat", action: onDismiss)
                }
            }
        }
            .padding(120)
        }
        .foregroundStyle(.white)
    }

    private func save() async {
        let address = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let tok = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty, !tok.isEmpty else {
            status = "Adres ve token boş olamaz."
            return
        }

        isChecking = true
        defer { isChecking = false }

        do {
            // Check the connection before saving anything.
            let client = try MemosClient(serverURL: address, token: tok)
            _ = try await client.fetchPage(pageSize: 1)

            AppConfig.serverURL = address
            AppConfig.token = tok
            status = "Bağlandı."
            onSave()
            onDismiss?()
        } catch {
            status = "Bağlanılamadı: \(error.localizedDescription)"
        }
    }
}
