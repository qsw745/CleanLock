import SwiftUI
import AppKit
import CleanLockCore

/// 顶部吉祥物与气泡提示横幅（还原参考软件的轻松氛围，点击气泡可切换提示语）
struct MascotHeroBanner: View {
    @ObservedObject var coordinator: CleanupCoordinator
    @State private var tipIndex = 0
    @State private var isHoveringMascot = false

    private var currentTip: String {
        let tips = coordinator.l10n.mascotTips
        guard !tips.isEmpty else { return "" }
        return tips[tipIndex % tips.count]
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor).opacity(0.65),
                    Color(red: 0.84, green: 0.85, blue: 0.87).opacity(0.55)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            HStack(alignment: .center, spacing: 14) {
                mascotArtwork
                    .frame(width: 148, height: 148)
                    .scaleEffect(isHoveringMascot ? 1.04 : 1.0)
                    .animation(.spring(response: 0.35, dampingFraction: 0.7), value: isHoveringMascot)
                    .onHover { hovering in
                        isHoveringMascot = hovering
                    }
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            tipIndex += 1
                        }
                    }

                speechBubble
                    .padding(.top, 16)
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            tipIndex += 1
                        }
                    }
            }
            .padding(.horizontal, 22)
            .padding(.top, 30)
            .padding(.bottom, 16)

            languageMenu
                .padding(.top, 10)
                .padding(.trailing, 14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 196)
    }

    @ViewBuilder
    private var mascotArtwork: some View {
        if let imageURL = Bundle.module.url(forResource: "mascot", withExtension: "png"),
           let nsImage = NSImage(contentsOf: imageURL) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 6)
        } else {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.08, green: 0.54, blue: 1.0), Color(red: 0.20, green: 0.78, blue: 0.96)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 108, height: 108)
                Image(systemName: "sparkles")
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
    }

    private var speechBubble: some View {
        Text(currentTip)
            .font(.system(size: 14.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.02, green: 0.56, blue: 1.0),
                                Color(red: 0.0, green: 0.46, blue: 0.96)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: Color(red: 0.0, green: 0.48, blue: 1.0).opacity(0.28), radius: 8, x: 0, y: 4)
            )
            .help(coordinator.resolvedLanguage == .simplifiedChinese ? "点击切换提示" : "Click for next tip")
    }

    private var languageMenu: some View {
        Menu {
            ForEach(AppLanguage.allCases) { lang in
                Button {
                    coordinator.languagePreference = lang
                } label: {
                    HStack {
                        Text(lang.pickerTitle)
                        if coordinator.languagePreference == lang {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .medium))
                Text(coordinator.resolvedLanguage == .simplifiedChinese ? "中" : "EN")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}
