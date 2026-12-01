import SwiftUI
import MapKit
import CoreLocation
import UIKit

/// Floating glassmorphic search button shown over the map; tapping opens the modal search sheet.
struct SearchTriggerButton: View {
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.secondary)

                Text("Durak, istasyon veya adres ara...")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Durak, istasyon veya adres ara")
    }
}

/// Modal search sheet powered by a native UIKit UITextField so typing never drops characters over MapKit.
struct PlaceSearchSheet: View {
    @Bindable var searchManager: PlaceSearchManager
    var onSelect: (CLLocationCoordinate2D, String, String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isResolving = false
    @State private var clearTrigger = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.secondary)

                    NativeSearchTextField(
                        placeholder: "Durak, istasyon veya adres ara...",
                        clearTrigger: clearTrigger,
                        onTextChange: { text in
                            searchManager.query = text
                            searchManager.onQueryChanged(text)
                        },
                        onSubmit: {
                            submitSearch()
                        }
                    )
                    .frame(height: 24)

                    if isResolving || searchManager.isSearching {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)

                Divider()

                if let errorMessage = searchManager.errorMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                if searchManager.suggestions.isEmpty {
                    emptyOrHintState
                } else {
                    List(searchManager.suggestions) { suggestion in
                        Button {
                            selectSuggestion(suggestion.completion)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.indigo)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(suggestion.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)

                                    if !suggestion.subtitle.isEmpty {
                                        Text(suggestion.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Hedef Ara")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") {
                        searchManager.clear()
                        clearTrigger += 1
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onDisappear {
            searchManager.clear()
        }
    }

    @ViewBuilder
    private var emptyOrHintState: some View {
        let trimmed = searchManager.query.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: trimmed.isEmpty ? "tram.fill" : "magnifyingglass")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)

            Text(
                trimmed.isEmpty
                    ? "İnmek istediğiniz durağı, metro istasyonunu veya adresi yazın."
                    : (searchManager.isSearching
                        ? "Aranıyor..."
                        : "Öneri bulunamadı. Klavyeden 'Ara' tuşuna basarak doğrudan arayabilirsiniz.")
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func selectSuggestion(_ completion: MKLocalSearchCompletion) {
        isResolving = true
        Task {
            let resolved = await searchManager.resolve(completion)
            isResolving = false
            if let resolved {
                searchManager.clear()
                clearTrigger += 1
                dismiss()
                onSelect(resolved.coordinate, resolved.title, resolved.subtitle)
            }
        }
    }

    private func submitSearch() {
        let trimmed = searchManager.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let firstSuggestion = searchManager.suggestions.first {
            selectSuggestion(firstSuggestion.completion)
            return
        }

        isResolving = true
        Task {
            let resolved = await searchManager.searchDirect(trimmed)
            isResolving = false
            if let resolved {
                searchManager.clear()
                clearTrigger += 1
                dismiss()
                onSelect(resolved.coordinate, resolved.title, resolved.subtitle)
            }
        }
    }
}

/// Native UIKit UITextField wrapper whose text buffer is owned by UIKit during active editing.
private struct NativeSearchTextField: UIViewRepresentable {
    let placeholder: String
    let clearTrigger: Int
    let onTextChange: (String) -> Void
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTextChange: onTextChange, onSubmit: onSubmit)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.placeholder = placeholder
        field.returnKeyType = .search
        field.clearButtonMode = .whileEditing
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.enablesReturnKeyAutomatically = true
        field.font = .preferredFont(forTextStyle: .body)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = context.coordinator
        field.addTarget(
            context.coordinator,
            action: #selector(Coordinator.textDidChange(_:)),
            for: .editingChanged
        )

        context.coordinator.scheduleInitialFocus(for: field)
        return field
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        context.coordinator.onTextChange = onTextChange
        context.coordinator.onSubmit = onSubmit

        if context.coordinator.lastClearTrigger != clearTrigger {
            context.coordinator.lastClearTrigger = clearTrigger
            if uiView.text?.isEmpty == false {
                uiView.text = ""
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var onTextChange: (String) -> Void
        var onSubmit: () -> Void
        var lastClearTrigger = 0
        private var hasAutoFocused = false

        init(onTextChange: @escaping (String) -> Void, onSubmit: @escaping () -> Void) {
            self.onTextChange = onTextChange
            self.onSubmit = onSubmit
        }

        func scheduleInitialFocus(for textField: UITextField) {
            guard !hasAutoFocused else { return }
            hasAutoFocused = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak textField] in
                textField?.becomeFirstResponder()
            }
        }

        @objc func textDidChange(_ sender: UITextField) {
            onTextChange(sender.text ?? "")
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            onSubmit()
            return true
        }
    }
}
