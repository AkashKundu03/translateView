import Foundation
import MLKitTranslate
import MLKitLanguageID

final class TranslatorService {
    
    func translate(text: String,
                   from fromUI: String,
                   to toUI: String,
                   completion: @escaping (Result<String, Error>) -> Void) {
        
        // 1. Resolve TARGET language
        guard let target = toLanguage(from: toUI) else {
            return completion(.failure(
                NSError(domain: "Translate",
                        code: -1,
                        userInfo: [NSLocalizedDescriptionKey: "Unsupported target language '\(toUI)'"])
            ))
        }
        
        if fromUI == "Auto-detect" {
            let id = LanguageIdentification.languageIdentification()
            id.identifyLanguage(for: text) { code, err in
                if let err = err {
                    return completion(.failure(err))
                }
                
                guard let code = code, code != "und" else {
                    return completion(.failure(
                        NSError(domain: "Translate",
                                code: -2,
                                userInfo: [NSLocalizedDescriptionKey: "Could not detect language"])
                    ))
                }
                
                // MLKit gives us a BCP-47 like "en", "es", "hi"
                let detected = TranslateLanguage(rawValue: code)
                
                // Validate that this detected lang is actually one we know how to handle
                guard self.isSupportedLanguage(detected) else {
                    return completion(.failure(
                        NSError(domain: "Translate",
                                code: -4,
                                userInfo: [NSLocalizedDescriptionKey: "Detected language '\(code)' is not supported for translation"])
                    ))
                }
                
                self.runTranslate(
                    text: text,
                    source: detected,
                    target: target,
                    completion: completion
                )
            }
        } else {
            // Manual source from picker
            guard let src = toLanguage(from: fromUI) else {
                return completion(.failure(
                    NSError(domain: "Translate",
                            code: -3,
                            userInfo: [NSLocalizedDescriptionKey: "Unsupported source language '\(fromUI)'"])
                ))
            }
            
            runTranslate(
                text: text,
                source: src,
                target: target,
                completion: completion
            )
        }
    }
    
    // MARK: - Helpers
    
    /// Map a UI label -> MLKit TranslateLanguage
    /// NOTE: keep this in sync with your UI menu!
    fileprivate func toLanguage(from ui: String) -> TranslateLanguage? {
        switch ui {
        case "English":      return .english
        case "Spanish":      return .spanish
        case "French":       return .french
        case "German":       return .german
        case "Italian":      return .italian
        case "Hindi":        return .hindi
        case "Japanese":     return .japanese
        case "Polish":       return .polish
        case "Portuguese":   return .portuguese
        case "Auto-detect":  return nil
        default:
            // fallback if you ever pass raw codes like "en"
            return TranslateLanguage(rawValue: ui.lowercased())
        }
    }
    
    /// Our whitelist of supported languages.
    /// (This matches the picker options except Auto-detect.)
    private func isSupportedLanguage(_ lang: TranslateLanguage) -> Bool {
        let supported: [TranslateLanguage] = [
            .english,
            .spanish,
            .french,
            .german,
            .italian,
            .hindi,
            .japanese,
            .polish,
            .portuguese
        ]
        return supported.contains(lang)
    }
    
    /// Downloads models if needed, then runs the translation.
    fileprivate func runTranslate(text: String,
                                  source: TranslateLanguage,
                                  target: TranslateLanguage,
                                  completion: @escaping (Result<String, Error>) -> Void) {
        
        let options = TranslatorOptions(sourceLanguage: source,
                                        targetLanguage: target)
        let translator = Translator.translator(options: options)
        
        let conds = ModelDownloadConditions(
            allowsCellularAccess: true,
            allowsBackgroundDownloading: true
        )
        
        translator.downloadModelIfNeeded(with: conds) { error in
            if let error = error {
                print("downloadModelIfNeeded error:", error)
                return completion(.failure(error))
            }
            
            translator.translate(text) { out, err in
                if let err = err {
                    print("translator.translate error:", err)
                    return completion(.failure(err))
                }
                
                completion(.success(out ?? ""))
            }
        }
    }
}
