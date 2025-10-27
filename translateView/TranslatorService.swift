import Foundation
import MLKitTranslate
import MLKitLanguageID

/// What we return to UI after a translation attempt.
/// - text: final translated output (or the original if no translation was needed)
/// - resolvedSourceUI: human-readable source language ("English", "Spanish", etc.)
struct TranslationResult {
    let text: String
    let resolvedSourceUI: String
}

final class TranslatorService {
    
    // MARK: - Public API
    
    /// Translate `text` from `fromUI` -> `toUI`.
    /// If `fromUI` == "Auto-detect", we detect source language first.
    /// We ALWAYS call completion. We never leave the caller "hanging".
    func translate(
        text: String,
        from fromUI: String,
        to toUI: String,
        completion: @escaping (Result<TranslationResult, Error>) -> Void
    ) {
        // Resolve target language enum from UI string like "Spanish"
        guard let target = toLanguage(from: toUI) else {
            return completion(.failure(
                makeError(code: -1, msg: "Unsupported target language '\(toUI)'")
            ))
        }
        
        // CASE A: Auto-detect source
        if fromUI == "Auto-detect" {
            detectLanguage(for: text) { detectResult in
                switch detectResult {
                case .success(let detectedLang):
                    
                    // If detected == target, just echo original text.
                    if detectedLang == target {
                        let uiName = self.toUIString(from: detectedLang)
                        return completion(.success(
                            TranslationResult(
                                text: text,
                                resolvedSourceUI: uiName
                            )
                        ))
                    }
                    
                    // Otherwise perform translation: detectedLang -> target
                    self.runTranslate(
                        text: text,
                        source: detectedLang,
                        target: target
                    ) { runResult in
                        switch runResult {
                        case .success(let translatedText):
                            let uiName = self.toUIString(from: detectedLang)
                            completion(.success(
                                TranslationResult(
                                    text: translatedText,
                                    resolvedSourceUI: uiName
                                )
                            ))
                        case .failure(let err):
                            completion(.failure(err))
                        }
                    }
                    
                case .failure(let err):
                    completion(.failure(err))
                }
            }
            return
        }
        
        // CASE B: User explicitly picked source language
        guard let source = toLanguage(from: fromUI) else {
            return completion(.failure(
                makeError(code: -3, msg: "Unsupported source language '\(fromUI)'")
            ))
        }
        
        // If source == target, skip translation and just return original text
        if source == target {
            return completion(.success(
                TranslationResult(
                    text: text,
                    resolvedSourceUI: fromUI
                )
            ))
        }
        
        // Perform translation: source -> target
        runTranslate(text: text, source: source, target: target) { runResult in
            switch runResult {
            case .success(let translatedText):
                completion(.success(
                    TranslationResult(
                        text: translatedText,
                        resolvedSourceUI: fromUI
                    )
                ))
            case .failure(let err):
                completion(.failure(err))
            }
        }
    }
    
    
    // MARK: - Live Language Identification (for UI updates)
    //
    // This gives us a human-readable language label (e.g. "Spanish"),
    // so the UI can update the "From" chip in real-time as the user edits text.
    // We do NOT fail this with .failure because it's just informational.
    // Instead we return:
    // - "English", "Spanish", etc. if supported
    // - "Unsupported" if it's a real language but not in our whitelist
    // - "Auto-detect" if we can't figure it out
    func identifySourceUI(
        for text: String,
        completion: @escaping (String) -> Void
    ) {
        let id = LanguageIdentification.languageIdentification()
        
        id.identifyPossibleLanguages(for: text) { candidates, error in
            // fallback if the API chokes
            if error != nil {
                completion("Auto-detect")
                return
            }
            
            guard let candidates = candidates, !candidates.isEmpty else {
                completion("Auto-detect")
                return
            }
            
            // MLKit returns (languageTag, confidence) sorted by most confident first.
            // We'll pick the first "good enough" candidate that's also supported by us,
            // with special handling to avoid weak English guesses.
            var best = candidates[0]
            
            // Heuristic: ML Kit often says "en" with low confidence
            // even if text is actually Spanish or something else.
            if best.languageTag == "en", best.confidence < 0.5 {
                if let alt = candidates.dropFirst().first(where: { alt in
                    alt.confidence > 0.3 &&
                    self.isSupportedLanguage(TranslateLanguage(rawValue: alt.languageTag))
                }) {
                    best = alt
                }
            }
            
            let detectedEnum = TranslateLanguage(rawValue: best.languageTag)
            
            // If it's not in our whitelist => "Unsupported"
            guard self.isSupportedLanguage(detectedEnum) else {
                completion("Unsupported")
                return
            }
            
            // Convert enum -> nice UI label
            let readable = self.toUIString(from: detectedEnum)
            completion(readable)
        }
    }
    
    
    // MARK: - Core Language Detection for Translation
    //
    // This version is used in translate(...) to drive actual translation.
    // It returns a TranslateLanguage or an error.
    private func detectLanguage(
        for text: String,
        completion: @escaping (Result<TranslateLanguage, Error>) -> Void
    ) {
        let id = LanguageIdentification.languageIdentification()
        
        id.identifyPossibleLanguages(for: text) { candidates, error in
            if let error = error {
                return completion(.failure(error))
            }
            
            guard let candidates = candidates, !candidates.isEmpty else {
                return completion(.failure(
                    self.makeError(code: -2, msg: "Could not detect language")
                ))
            }
            
            var best = candidates[0]
            
            // Same English-confidence heuristic
            if best.languageTag == "en", best.confidence < 0.5 {
                if let alt = candidates.dropFirst().first(where: { alt in
                    alt.confidence > 0.3 &&
                    self.isSupportedLanguage(TranslateLanguage(rawValue: alt.languageTag))
                }) {
                    best = alt
                }
            }
            
            let detected = TranslateLanguage(rawValue: best.languageTag)
            
            guard self.isSupportedLanguage(detected) else {
                return completion(.failure(
                    self.makeError(
                        code: -4,
                        msg: "Detected language '\(best.languageTag)' is not supported for translation"
                    )
                ))
            }
            
            completion(.success(detected))
        }
    }
    
    
    // MARK: - Mapping helpers
    
    /// Convert UI string ("Spanish") -> MLKit enum (.spanish)
    private func toLanguage(from ui: String) -> TranslateLanguage? {
        switch ui {
        case "English":    return .english
        case "Dutch":      return .dutch
        case "French":     return .french
        case "German":     return .german
        case "Italian":    return .italian
        case "Polish":     return .polish
        case "Spanish":    return .spanish
        case "Swedish":    return .swedish
        case "Danish":     return .danish
        case "Russian":    return .russian
        case "Japanese":   return .japanese
        case "Portuguese": return .portuguese
        case "Auto-detect":
            return nil // handled by detectLanguage()
        default:
            // fallback if anything like "en", "es" sneaks in
            return TranslateLanguage(rawValue: ui.lowercased())
        }
    }
    
    /// Convert MLKit enum -> UI string ("Spanish")
    private func toUIString(from lang: TranslateLanguage) -> String {
        switch lang {
        case .english:    return "English"
        case .dutch:      return "Dutch"
        case .french:     return "French"
        case .german:     return "German"
        case .italian:    return "Italian"
        case .polish:     return "Polish"
        case .spanish:    return "Spanish"
        case .swedish:    return "Swedish"
        case .danish:     return "Danish"
        case .russian:    return "Russian"
        case .japanese:   return "Japanese"
        case .portuguese: return "Portuguese"
        default:          return "Unknown"
        }
    }
    
    /// Which languages we actually support in this build
    private func isSupportedLanguage(_ lang: TranslateLanguage) -> Bool {
        [
            .english,
            .dutch,
            .french,
            .german,
            .italian,
            .polish,
            .spanish,
            .swedish,
            .danish,
            .russian,
            .japanese,
            .portuguese
        ].contains(lang)
    }
    
    
    // MARK: - Core translation work
    
    /// Downloads the on-device models if needed, then runs translation.
    /// Returns .success(translatedText) or .failure(error).
    private func runTranslate(
        text: String,
        source: TranslateLanguage,
        target: TranslateLanguage,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        let opts = TranslatorOptions(
            sourceLanguage: source,
            targetLanguage: target
        )
        let translator = Translator.translator(options: opts)
        
        let conds = ModelDownloadConditions(
            allowsCellularAccess: true,
            allowsBackgroundDownloading: true
        )
        
        translator.downloadModelIfNeeded(with: conds) { downloadError in
            if let downloadError = downloadError {
                print("⚠️ Model download error:", downloadError)
                return completion(.failure(downloadError))
            }
            
            translator.translate(text) { out, translateError in
                if let translateError = translateError {
                    print("⚠️ Translation error:", translateError)
                    return completion(.failure(translateError))
                }
                
                completion(.success(out ?? ""))
            }
        }
    }
    
    
    // MARK: - Small util
    
    private func makeError(code: Int, msg: String) -> NSError {
        NSError(
            domain: "Translate",
            code: code,
            userInfo: [NSLocalizedDescriptionKey: msg]
        )
    }
}
