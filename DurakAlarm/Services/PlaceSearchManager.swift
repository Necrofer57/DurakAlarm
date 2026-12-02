import Foundation
import MapKit
import CoreLocation
import Observation

/// Identifiable wrapper around an autocomplete search result for stable SwiftUI list rendering.
struct SearchSuggestion: Identifiable {
    let id: String
    let completion: MKLocalSearchCompletion

    var title: String { completion.title }
    var subtitle: String { completion.subtitle }
}

/// Provides debounced autocomplete suggestions and coordinate resolution for stops, stations, and addresses.
@Observable
final class PlaceSearchManager {
    var query: String = ""
    var suggestions: [SearchSuggestion] = []
    var isSearching: Bool = false
    var errorMessage: String?

    @ObservationIgnored private let completer = MKLocalSearchCompleter()
    @ObservationIgnored private let delegateProxy = CompleterDelegateProxy()
    @ObservationIgnored private var searchRegion: MKCoordinateRegion?
    @ObservationIgnored private var debounceTask: Task<Void, Never>?

    init() {
        completer.resultTypes = [.pointOfInterest, .address]
        delegateProxy.onUpdate = { [weak self] results in
            guard let self else { return }
            let trimmed = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                self.suggestions = []
                self.isSearching = false
                return
            }
            self.isSearching = false
            self.suggestions = results.prefix(6).enumerated().map { index, item in
                SearchSuggestion(
                    id: "\(item.title)|\(item.subtitle)|\(index)",
                    completion: item
                )
            }
        }
        delegateProxy.onFail = { [weak self] in
            self?.isSearching = false
        }
        completer.delegate = delegateProxy
    }

    /// Stores the latest visible map region to bias upcoming autocomplete queries.
    func updateRegion(_ region: MKCoordinateRegion) {
        searchRegion = region
    }

    /// Handles user typing with a short debounce so SwiftUI TextField bindings never stutter.
    func onQueryChanged(_ newValue: String) {
        debounceTask?.cancel()
        errorMessage = nil

        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            suggestions = []
            isSearching = false
            completer.queryFragment = ""
            return
        }

        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled, let self else { return }
            let currentTrimmed = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard currentTrimmed == trimmed, !currentTrimmed.isEmpty else { return }

            if let searchRegion = self.searchRegion {
                self.completer.region = searchRegion
            }
            self.isSearching = true
            self.completer.queryFragment = currentTrimmed
        }
    }

    /// Resolves a selected autocomplete suggestion into coordinates and display metadata.
    func resolve(_ completion: MKLocalSearchCompletion) async -> (coordinate: CLLocationCoordinate2D, title: String, subtitle: String?)? {
        errorMessage = nil
        let request = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: request)
        do {
            let response = try await search.start()
            guard let mapItem = response.mapItems.first else {
                errorMessage = "Konum bulunamadı. İnternet bağlantınızı kontrol edip tekrar deneyin."
                return nil
            }
            let coordinate = mapItem.placemark.coordinate
            let title = completion.title.isEmpty ? (mapItem.name ?? "Seçilen Konum") : completion.title
            let subtitle = completion.subtitle.isEmpty ? mapItem.placemark.locality : completion.subtitle
            return (coordinate, title, subtitle)
        } catch {
            errorMessage = "Konum bulunamadı. İnternet bağlantınızı kontrol edip tekrar deneyin."
            return nil
        }
    }

    /// Resolves a free-text query directly when the user taps the keyboard Search button.
    func searchDirect(_ text: String) async -> (coordinate: CLLocationCoordinate2D, title: String, subtitle: String?)? {
        errorMessage = nil
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        if let searchRegion {
            request.region = searchRegion
        }

        let search = MKLocalSearch(request: request)
        do {
            let response = try await search.start()
            guard let mapItem = response.mapItems.first else {
                errorMessage = "Konum bulunamadı. İnternet bağlantınızı kontrol edip tekrar deneyin."
                return nil
            }
            let coordinate = mapItem.placemark.coordinate
            let title = mapItem.name ?? trimmed
            let subtitle = [mapItem.placemark.subLocality, mapItem.placemark.locality]
                .compactMap { $0 }
                .filter { $0 != title }
                .joined(separator: ", ")
            return (coordinate, title, subtitle.isEmpty ? nil : subtitle)
        } catch {
            errorMessage = "Konum bulunamadı. İnternet bağlantınızı kontrol edip tekrar deneyin."
            return nil
        }
    }

    func clear() {
        debounceTask?.cancel()
        query = ""
        suggestions = []
        isSearching = false
        errorMessage = nil
        completer.queryFragment = ""
    }
}

private final class CompleterDelegateProxy: NSObject, MKLocalSearchCompleterDelegate, @unchecked Sendable {
    var onUpdate: (@MainActor ([MKLocalSearchCompletion]) -> Void)?
    var onFail: (@MainActor () -> Void)?

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        Task { @MainActor [weak self] in
            self?.onUpdate?(results)
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.onFail?()
        }
    }
}
