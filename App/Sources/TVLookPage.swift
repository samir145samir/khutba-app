import SwiftUI

/// How the connected TV looks: size of the letters and one or two languages.
/// The same can be set on the TV itself (backend/public/assets/live.js); the
/// later change counts. Sizes in % of the height, each number of languages has
/// its own; 0: the TV finds it by itself.
struct TVLook: Codable, Equatable {
    var lang: String
    var second = ""
    var one = 0.0
    var two = 0.0

    /// The same steps as on the TV.
    static let steps = [2.8, 3.3, 3.8, 4.5, 5.2, 6, 7, 8]

    var size: Double { second.isEmpty ? (one == 0 ? 8 : one) : (two == 0 ? 4.5 : two) }

    var step: Double {
        get { Double(Self.steps.lastIndex { $0 <= size + 0.01 } ?? 0) }
        set {
            let new = Self.steps[min(max(Int(newValue.rounded()), 0), Self.steps.count - 1)]
            // The largest with one language: as large as the text allows.
            if second.isEmpty { one = new == Self.steps.last ? 0 : new } else { two = new }
        }
    }
}

struct TVLookPage: View {
    /// Connects one more TV; also when this phone is not connected any more.
    let another: () -> Void

    @State private var look: TVLook?
    /// What the server knows.
    @State private var saved: TVLook?
    @State private var problem = false
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("TV in the mosque")
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    Circle().fill(Theme.accent).frame(width: 9, height: 9)
                    Text("This phone is connected").foregroundStyle(Theme.secondary)
                }
                .padding(.top, 6)
                if let look { settings(look).padding(.top, 24) }
                if problem {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Could not reach the server. Check your internet connection.").foregroundStyle(Theme.text)
                        Button("Try again") { problem = false; attempt += 1 }.fontWeight(.semibold).frame(minHeight: 44)
                    }
                    .padding(.top, 20)
                } else if look == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 44)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button("Connect another TV", action: another)
                .font(.headline)
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: 54)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Theme.background)
        }
        .task(id: Change(look: look, attempt: attempt)) { await sync() }
        // Closed right after the last change: it still goes out.
        .onDisappear {
            guard let look, look != saved else { return }
            Task { _ = try? await Directory.tvLook(ServerConfig.current(), change: look) }
        }
    }

    private struct Change: Equatable { let look: TVLook?, attempt: Int }

    /// Reads once, then sends every change as soon as the finger rests.
    private func sync() async {
        do {
            if let look {
                guard look != saved else { return }
                try await Task.sleep(for: .milliseconds(300))
                let answer = try await Directory.tvLook(ServerConfig.current(), change: look)
                guard !Task.isCancelled else { return }
                saved = look
                problem = false
                // The server keeps what makes sense, for example never one language twice.
                if let answer, answer != look { saved = answer; self.look = answer }
            } else {
                let now = try await Directory.tvLook(ServerConfig.current(), change: nil)
                    ?? TVLook(lang: Languages.currentTarget)   // the TV has not told yet
                guard !Task.isCancelled else { return }
                saved = now
                look = now
            }
        } catch Directory.TVProblem.notConnected {
            PairedTV.isPaired = false
            another()
        } catch { if !Task.isCancelled { problem = true } }
    }

    // MARK: The settings

    @ViewBuilder private func settings(_ now: TVLook) -> some View {
        TVPreview(look: now)
        HStack(spacing: 14) {
            Text(verbatim: "A").font(.system(size: 15, weight: .semibold))
            Slider(value: set(\.step), in: 0...Double(TVLook.steps.count - 1), step: 1) { Text("Text size") }
                .accessibilityIdentifier("tv-size")
            Text(verbatim: "A").font(.system(size: 28, weight: .semibold))
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 20)
        .frame(height: 64)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.top, 20)
        Text("Smaller letters show more text, and it stays longer.")
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 20)
            .padding(.top, 8)
        VStack(spacing: 0) {
            LanguageRow(title: String(localized: "Language"), languages: Languages.targets, selection: lang, color: Theme.secondary)
            Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 20)
            LanguageRow(title: String(localized: "Second language"),
                        languages: [AppLanguage(code: "", name: String(localized: "None"), english: "None")] + Languages.targets,
                        selection: second, color: Theme.secondary)
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.top, 20)
    }

    private func set<V>(_ key: WritableKeyPath<TVLook, V>) -> Binding<V> where V: Equatable {
        // Only shown while there is a look.
        Binding { (look ?? TVLook(lang: "en"))[keyPath: key] } set: { if look?[keyPath: key] != $0 { look?[keyPath: key] = $0 } }
    }

    /// The same language twice makes no sense: then there is only one.
    private var lang: Binding<String> {
        Binding { look?.lang ?? "en" } set: { new in
            guard var l = look else { return }
            l.lang = new
            if l.second == new { l.second = "" }
            look = l
        }
    }

    private var second: Binding<String> {
        Binding { look?.second ?? "" } set: { new in look?.second = new == look?.lang ? "" : new }
    }
}

/// The TV in small, with letters as large as they will be there.
private struct TVPreview: View {
    let look: TVLook

    var body: some View {
        Color.black
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let h = geo.size.height
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top, spacing: h * 0.02) {
                            Circle().fill(Theme.accent).frame(width: h * 0.02, height: h * 0.02).padding(.top, h * 0.014)
                            Text(verbatim: "Open Khutbah").font(.system(size: h * 0.032, weight: .semibold)).foregroundStyle(.white)
                            Spacer()
                            Image(systemName: "qrcode").resizable().frame(width: h * 0.1, height: h * 0.1).foregroundStyle(.white)
                        }
                        .frame(height: h * 0.12, alignment: .top)
                        half(look.lang, h)
                        if !look.second.isEmpty {
                            Rectangle().fill(.white.opacity(0.25)).frame(height: 0.5).padding(.vertical, h * 0.015)
                            half(look.second, h)
                        }
                    }
                    .padding(.horizontal, h * 0.05)
                    .padding(.vertical, h * 0.03)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1) }
            .environment(\.layoutDirection, .leftToRight)
            .environment(\.colorScheme, .dark)
            .accessibilityHidden(true)
    }

    private func half(_ code: String, _ h: CGFloat) -> some View {
        let right = Languages.targets.first { $0.code == code }?.isRTL == true && Self.samples[code] != nil
        return VStack(alignment: .leading, spacing: h * 0.008) {
            if !look.second.isEmpty {
                Text(verbatim: Languages.targets.first { $0.code == code }?.name ?? code)
                    .font(.system(size: h * 0.026, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            // As many paragraphs as fit, the newest at the bottom.
            ViewThatFits(in: .vertical) {
                ForEach((1...9).reversed(), id: \.self) { paragraphs($0, code, h) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
        }
        .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    private func paragraphs(_ count: Int, _ code: String, _ h: CGFloat) -> some View {
        let text = Self.samples[code] ?? Self.samples["en"]!
        return VStack(alignment: .leading, spacing: h * look.size / 250) {
            ForEach(0..<count, id: \.self) { i in
                // Counted from the newest, so that the last one stays the same.
                Text(verbatim: text[(9 - count + i) % text.count])
                    .font(.system(size: h * look.size / 100, weight: i == count - 1 ? .semibold : .medium))
                    .foregroundStyle(.white.opacity(i == count - 1 ? 1 : 0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The same words as on the TV; other languages show the English ones.
    private static let samples: [String: [String]] = [
        "en": ["This is how large the text will be during the khutbah.", "Go to the very back once and see whether you can read everything.", "Smaller letters show more text, and it stays longer."],
        "de": ["So groß steht der Text während der Khutba hier.", "Geh einmal ganz nach hinten und schau, ob du alles lesen kannst.", "Kleinere Schrift zeigt mehr Text, und er bleibt länger stehen."],
        "tr": ["Hutbe sırasında metin burada bu büyüklükte görünür.", "Bir kez en arkaya git ve her şeyi okuyabiliyor musun diye bak.", "Yazı küçülünce daha çok metin sığar ve daha uzun süre kalır."],
        "pl": ["Tak duży będzie tutaj tekst podczas chutby.", "Przejdź na sam koniec sali i sprawdź, czy wszystko da się przeczytać.", "Mniejsze litery pokazują więcej tekstu, który dłużej zostaje na ekranie."],
        "ar": ["هكذا يظهر حجم النص هنا أثناء الخطبة.", "اذهب إلى آخر المكان وتأكد من أنك تستطيع قراءة كل شيء.", "الخط الأصغر يعرض نصًا أكثر ويبقى مدة أطول."],
    ]
}
