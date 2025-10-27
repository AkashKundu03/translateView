import SwiftUI
import UIKit

struct TranslateWorkspaceView: View {
    // Layout constants
    private let pillHeight: CGFloat = 28
    private let editorHeight: CGFloat = 260
    
    // MARK: - Languages
    // Final supported language set
    private let allLangs = [
        "Auto-detect",
        "English",
        "Dutch",
        "French",
        "German",
        "Italian",
        "Polish",
        "Spanish",
        "Swedish",
        "Danish",
        "Russian",
        "Japanese",
        "Portuguese"
    ]
    
    // Quick target chips
    private let quickLangs = [
        "Spanish",
        "French",
        "German",
        "Italian",
        "Portuguese",
        "Russian",
        "Japanese",
        "Danish"
    ]
    
    // Initial text
    private let initialText: String
    
    // MARK: - State
    
    // User's chosen source in the picker ("Auto-detect", "English", etc.)
    @State private var fromLangSelection: String = "Auto-detect"
    
    // What we DISPLAY in the "From" pill. This updates live as we detect text.
    @State private var fromLangDisplay: String   = "Auto-detect"
    
    // Target language for translation
    @State private var toLang: String = "Spanish"
    
    // Editable source text
    @State private var originalText: String
    
    // Output text
    @State private var translatedText: String = ""
    
    // Which text editor is active in the card
    @State private var mode: Mode = .original
    
    // Show spinner state
    @State private var isTranslating = false
    
    // Track if last detect was supported
    @State private var lastDetectedSupported: Bool = true
    
    private let translator = TranslatorService()
    
    init(initialText: String = DemoText.combined) {
        self.initialText = initialText
        _originalText = State(initialValue: initialText)
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    
                    // From / Swap / To row
                    HStack(spacing: 10) {
                        LangMenu(
                            title: "From",
                            selection: $fromLangSelection,
                            langs: allLangs,
                            displayTextOverride: fromLangDisplay
                        )
                        
                        SwapButton {
                            swap(&fromLangSelection, &toLang)
                            swap(&fromLangDisplay, &toLang)
                        }
                        
                        LangMenu(
                            title: "To",
                            selection: $toLang,
                            langs: allLangs.filter { $0 != "Auto-detect" }
                        )
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    
                    // Quick target chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(quickLangs, id: \.self) { l in
                                Chip(
                                    title: l,
                                    isSelected: l == toLang
                                ) { toLang = l }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    
                    // Header row above editor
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
                    
                    // Main card with text editor
                    Card {
                        if mode == .original {
                            TextEditor(text: $originalText)
                                .frame(height: editorHeight)
                                .scrollContentBackground(.hidden)
                                .textInputAutocapitalization(.sentences)
                                .disableAutocorrection(false)
                                .onChange(of: originalText) { newValue in
                                    handleTextChanged(newValue)
                                }
                        } else {
                            TextEditor(text: $translatedText)
                                .frame(height: editorHeight)
                                .scrollContentBackground(.hidden)
                                .textInputAutocapitalization(.sentences)
                                .disableAutocorrection(false)
                        }
                    }
                    .padding(.horizontal, 20)
                    
                    // If unsupported language, surface message inline
                    if fromLangSelection == "Auto-detect" && lastDetectedSupported == false {
                        Text("This language is not supported for translation.")
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(.red)
                            .padding(.horizontal, 20)
                    }
                    
                    // Translate button
                    Button {
                        translateNow()
                    } label: {
                        Text(isTranslating ? "Translating…" : "Translate")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.accentColor)
                            )
                            .foregroundStyle(.white)
                    }
                    .disabled(
                        originalText
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .isEmpty
                        || isTranslating
                        || (fromLangSelection == "Auto-detect" && lastDetectedSupported == false)
                    )
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 24)
            }
            .navigationTitle("Translate")
        }
    }
    
    
    // MARK: - Actions
    
    private func handleTextChanged(_ newValue: String) {
        // Only auto-detect live if the user is currently in Auto-detect mode.
        guard fromLangSelection == "Auto-detect" else { return }
        
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            // Reset UI when text is cleared
            fromLangDisplay = "Auto-detect"
            lastDetectedSupported = true
            return
        }
        
        translator.identifySourceUI(for: trimmed) { detectedUI in
            DispatchQueue.main.async {
                if detectedUI == "Unsupported" {
                    fromLangDisplay = "Unsupported"
                    lastDetectedSupported = false
                } else {
                    fromLangDisplay = detectedUI   // e.g. "Spanish"
                    lastDetectedSupported = true
                }
            }
        }
    }
    
    private func translateNow() {
        isTranslating = true
        
        let src = originalText.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // If we already know it's unsupported, bail fast with message
        if fromLangSelection == "Auto-detect", lastDetectedSupported == false {
            isTranslating = false
            translatedText = "This language is not supported for translation."
            mode = .translated
            return
        }
        
        if fromLangSelection == "Auto-detect" {
            print("🔍 Detecting source language…")
        }
        
        translator.translate(
            text: src,
            from: fromLangSelection,
            to: toLang
        ) { result in
            DispatchQueue.main.async {
                isTranslating = false
                
                switch result {
                case .success(let translationResult):
                    translatedText = translationResult.text
                    mode = .translated
                    
                    // Update the displayed "From" label.
                    // We DO NOT change fromLangSelection unless the user taps the picker.
                    if fromLangSelection == "Auto-detect" {
                        fromLangDisplay = translationResult.resolvedSourceUI
                    } else {
                        fromLangDisplay = fromLangSelection
                    }
                    
                case .failure(let err):
                    translatedText = "[\(toLang)] " + src
                    print("⚠️ Translate error full:", err)
                    print("⚠️ Translate error localized:", err.localizedDescription)
                    mode = .translated
                }
            }
        }
    }
    
    
    // MARK: - Small types/components
    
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
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(mode == .original ? Color.white : .clear)
                    )
                
                Button("Translated") { mode = .translated }
                    .font(.caption.weight(.semibold))
                    .frame(height: fixedHeight - 4)
                    .padding(.horizontal, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(mode == .translated ? Color.white : .clear)
                    )
            }
            .padding(2)
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
    
    /// NOTE: this LangMenu now supports a `displayTextOverride`
    /// so we can show "Spanish" (detected) even if the logical selection
    /// is still "Auto-detect".
    private struct LangMenu: View {
        let title: String
        @Binding var selection: String
        let langs: [String]
        var displayTextOverride: String? = nil
        
        var body: some View {
            Menu {
                ForEach(langs, id: \.self) { lang in
                    Button(lang) {
                        selection = lang
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(displayTextOverride ?? selection)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemGray6))
                )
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
                            .fill(
                                isSelected
                                ? Color.accentColor.opacity(0.15)
                                : Color(.systemGray6)
                            )
                    )
                    .foregroundStyle(
                        isSelected
                        ? Color.accentColor
                        : .primary
                    )
            }
            .buttonStyle(.plain)
        }
    }
    
    private struct Card<Content: View>: View {
        @ViewBuilder var content: Content
        var body: some View {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(.systemGray6))
                )
        }
    }
    
    private enum DemoText {
        static let combined = """
SUMMARY
I am discussing the issue with the timing of new delivery, which is causing problems now.

KEY POINTS
• There is a problem related to the timing of Prata delivery.
• The issue concerns delivery from top to bottom.
• The problem is current and ongoing.
"""
    }
}
