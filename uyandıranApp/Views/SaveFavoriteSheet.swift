import SwiftUI

/// Modal sheet to name and pick an icon when saving a destination as a favorite stop.
struct SaveFavoriteSheet: View {
    let target: AlarmTarget
    let radius: Double
    var onSave: (_ name: String, _ iconName: String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var selectedIcon: FavoriteStopIcon = .transit

    init(target: AlarmTarget, radius: Double, onSave: @escaping (_ name: String, _ iconName: String) -> Void) {
        self.target = target
        self.radius = radius
        self.onSave = onSave
        _name = State(initialValue: target.title)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Durak Adı") {
                    TextField("Örn: Ev, İş, Kadıköy İskele", text: $name)
                        .autocorrectionDisabled()
                }

                Section("Simge") {
                    HStack(spacing: 10) {
                        ForEach(FavoriteStopIcon.allCases) { icon in
                            let isSelected = selectedIcon == icon
                            Button {
                                selectedIcon = icon
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: icon.rawValue)
                                        .font(.title3)
                                    Text(icon.label)
                                        .font(.caption2.weight(.medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    isSelected ? Color.indigo : Color(.tertiarySystemFill),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .foregroundStyle(isSelected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    HStack {
                        Text("Kayıtlı Yarıçap")
                        Spacer()
                        Text(DistanceFormatter.format(radius))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Favori Durak Ekle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(trimmed.isEmpty ? target.title : trimmed, selectedIcon.rawValue)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
