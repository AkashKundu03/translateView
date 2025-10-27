import SwiftUI
import UIKit

struct TranslateWorkspaceView: View {
    // Fixed layout so height never jumps
    private let pillHeight: CGFloat = 28
    private let editorHeight: CGFloat = 260
    
    // Language list (UI labels)
    private let allLangs = ["Auto-detect","English","Spanish","French","German","Italian","Hindi","Japanese","Polish","Portuguese"]
    private let quickLangs = ["Spanish","French","German","Italian","Hindi","Japanese","Polish"]
    
    // Initial text (Summary + Key Points or anything you pass)
    private let initialText: String
    
    // State
    @State private var fromLang: String = "Auto-detect"
    @State private var toLang: String = "Spanish"
    @State private var originalText: String
    @State private var translatedText: String = ""
    @State private var mode: Mode = .original
    @State private var isTranslating = false
    private let translator = TranslatorService()   // ML Kit wrapper
    
    init(initialText: String = DemoText.combined) {
        self.initialText = initialText
        _originalText = State(initialValue: initialText)
    }
    
    // Binding switches the editor between Original / Translated
    private var activeBinding: Binding<String> {
        mode == .original ? $originalText : $translatedText
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    
                    // From / Swap / To
                    HStack(spacing: 10) {
                        LangMenu(title: "From", selection: $fromLang, langs: allLangs)
                        SwapButton { swap(&fromLang, &toLang) }
                        LangMenu(title: "To", selection: $toLang, langs: allLangs.filter { $0 != "Auto-detect" })
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    
                    // Quick target chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(quickLangs, id: \.self) { l in
                                Chip(title: l, isSelected: l == toLang) { toLang = l }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    
                    // Header row above the single editor
                    HStack(spacing: 10) {
                        Text(mode == .original ? "CONTENT" : "TRANSLATED (\(toLang))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        
                        Spacer()
                        
                        if !translatedText.isEmpty {
                            ModePill(mode: $mode, fixedHeight: pillHeight)
                                .frame(height: pillHeight)
                        }
                        
                        if mode == .translated && !translatedText.isEmpty {
                            Button {
                                UIPasteboard.general.string = translatedText
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Copy translated")
                        }
                    }
                    .padding(.horizontal, 20)
                    
                   
                    // Single, fixed-height, scrollable editor.
                    // We render different TextEditors for original vs translated.
                    // This avoids SwiftUI briefly producing invalid layout values
                    // when we hot-swap the Binding.
                    Card {
                        if mode == .original {
                            TextEditor(text: $originalText)
                                .frame(height: editorHeight)
                                .scrollContentBackground(.hidden)
                                .textInputAutocapitalization(.sentences)
                                .disableAutocorrection(false)
                        } else {
                            TextEditor(text: $translatedText)
                                .frame(height: editorHeight)
                                .scrollContentBackground(.hidden)
                                .textInputAutocapitalization(.sentences)
                                .disableAutocorrection(false)
                        }
                    }
                    .padding(.horizontal, 20)

                    
                    // Translate button
                    Button {
                        translateNow()
                    } label: {
                        Text(isTranslating ? "Translating…" : "Translate")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.accentColor))
                            .foregroundStyle(.white)
                    }
                    .disabled(originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isTranslating)
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 24)
            }
            .navigationTitle("Translate")
        }
    }
    
    private func translateNow() {
        isTranslating = true
        let src = originalText.trimmingCharacters(in: .whitespacesAndNewlines)
        
        translator.translate(text: src, from: fromLang, to: toLang) { result in
            DispatchQueue.main.async {
                isTranslating = false
                switch result {
                case .success(let out):
                    translatedText = out
                    mode = .translated
                case .failure(let err):
                    // Fallback so UI stays responsive
                    translatedText = "[\(toLang)] " + src
                    print("Translate error full:", err)
                    print("Translate error localized:", err.localizedDescription)
                    mode = .translated

                }
            }
        }
    }

    
    // MARK: Small types/components
    enum Mode { case original, translated }
    
    private struct ModePill: View {
        @Binding var mode: Mode
        var fixedHeight: CGFloat
        var body: some View {
            HStack(spacing: 0) {
                Button("Original") { mode = .original }
                    .font(.caption.weight(.semibold))
                    .frame(height: fixedHeight - 4)
                    .padding(.horizontal, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(mode == .original ? Color.white : .clear))
                
                Button("Translated") { mode = .translated }
                    .font(.caption.weight(.semibold))
                    .frame(height: fixedHeight - 4)
                    .padding(.horizontal, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(mode == .translated ? Color.white : .clear))
            }
            .padding(2)
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
    
    private struct LangMenu: View {
        let title: String
        @Binding var selection: String
        let langs: [String]
        var body: some View {
            Menu {
                ForEach(langs, id: \.self) { l in
                    Button(l) { selection = l }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(title).font(.caption).foregroundStyle(.secondary)
                    Text(selection).font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray6)))
            }
        }
    }
    
    private struct SwapButton: View {
        let action: () -> Void
        var body: some View {
            Button(action: action) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }
    
    private struct Chip: View {
        let title: String
        var isSelected: Bool = false
        var tap: () -> Void
        var body: some View {
            Button(action: tap) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.15) : Color(.systemGray6))
                    )
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
            }
            .buttonStyle(.plain)
        }
    }
    
    private struct Card<Content: View>: View {
        @ViewBuilder var content: Content
        var body: some View {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color(.systemGray6)))
        }
    }
    
    private enum DemoText {
        static let combined = """
SUMMARY
I am discussing the issue with the timing of Prata delivery, which is causing problems now.

KEY POINTS
• There is a problem related to the timing of Prata delivery.
• The issue concerns delivery from top to bottom.
• The problem is current and ongoing.
"""
    }
}
