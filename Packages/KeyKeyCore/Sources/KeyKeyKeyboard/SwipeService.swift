import Foundation
import KeyKeyCore
import SwipeTypeKit

/// Loads swipe vocabularies and keeps one ``SwipeDecoder`` per vocabulary, matched to
/// the keyboard's current geometry.
final class SwipeService {
    private let lexiconDirectory: URL?
    private var decoders: [InputMode.SwipeVocabulary: SwipeDecoder] = [:]
    private var loading: Set<InputMode.SwipeVocabulary> = []
    private let queue = DispatchQueue(label: "keykey.swipe.lexicon", qos: .userInitiated)

    init(lexiconDirectory: URL?) {
        self.lexiconDirectory = lexiconDirectory
    }

    static func fileName(for vocabulary: InputMode.SwipeVocabulary) -> String? {
        switch vocabulary {
        case .none: nil
        case .cantonese: "yue.tsv"
        case .english: "en.tsv"
        }
    }

    func vocabularyURL(for vocabulary: InputMode.SwipeVocabulary) -> URL? {
        SwipeService.fileName(for: vocabulary).flatMap { lexiconDirectory?.appendingPathComponent($0) }
    }

    /// Starts loading a vocabulary in the background so the first swipe is instant.
    func prepare(_ vocabulary: InputMode.SwipeVocabulary, layout: SwipeKeyboardLayout) {
        guard decoders[vocabulary] == nil, !loading.contains(vocabulary),
              let name = SwipeService.fileName(for: vocabulary),
              let url = lexiconDirectory?.appendingPathComponent(name)
        else { return }
        loading.insert(vocabulary)
        queue.async { [weak self] in
            let decoder = (try? SwipeLexicon(contentsOf: url)).map { SwipeDecoder(layout: layout, lexicon: $0) }
            DispatchQueue.main.async {
                self?.loading.remove(vocabulary)
                if let decoder, decoder.wordCount > 0 {
                    self?.decoders[vocabulary] = decoder
                }
            }
        }
    }

    func decode(
        _ path: [CGPoint], vocabulary: InputMode.SwipeVocabulary, layout: SwipeKeyboardLayout, limit: Int
    ) -> [SwipeCandidate] {
        if decoders[vocabulary] == nil {
            // The background load has not finished (or never started). The files are
            // small, so load now rather than throw the user's first swipe away.
            prepareSynchronously(vocabulary, layout: layout)
        }
        guard var decoder = decoders[vocabulary] else { return [] }
        if decoder.layout != layout {
            decoder = decoder.with(layout: layout)
            decoders[vocabulary] = decoder
        }
        return decoder.decode(path, limit: limit)
    }

    /// Keeps only the vocabulary in use.
    func trim(keeping vocabulary: InputMode.SwipeVocabulary) {
        decoders = decoders.filter { $0.key == vocabulary }
    }

    /// Loads a vocabulary on the calling thread (tests).
    func prepareSynchronously(_ vocabulary: InputMode.SwipeVocabulary, layout: SwipeKeyboardLayout) {
        guard decoders[vocabulary] == nil, let name = SwipeService.fileName(for: vocabulary),
              let url = lexiconDirectory?.appendingPathComponent(name),
              let lexicon = try? SwipeLexicon(contentsOf: url)
        else { return }
        decoders[vocabulary] = SwipeDecoder(layout: layout, lexicon: lexicon)
    }
}
