import SwiftUI

/// First launch: what the island does and how to reach Ajustes, in one screen. Stays until "Empezar"
/// (or until you pick a tab), so closing the island by moving away doesn't lose it.
struct WelcomeView: View {
    let model: IslandModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Te damos la bienvenida a Dynamic Notch", "Welcome to Dynamic Notch"))
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    model.openOnClick
                        ? tile("cursorarrow.click.2", .blue, tr("Haz clic", "Click"), tr("en el notch para abrirla", "the notch to open it"))
                        : tile("cursorarrow.rays", .blue, tr("Pasa el cursor", "Hover"), tr("por el notch para abrirla", "over the notch to open it"))
                    tile("tray.and.arrow.down.fill", .orange, tr("Arrastra archivos", "Drag files"), tr("al Estante o a AirDrop", "to the Shelf or AirDrop"))
                }
                GridRow {
                    tile("lock.fill", .green, tr("Tus datos, en tu Mac", "Your data stays here"), tr("permisos solo al usar algo", "permissions only when used"))
                    tile("gearshape.fill", .gray, tr("Ajustes", "Settings"), tr("en el engranaje de arriba", "in the gear at the top"))
                }
            }
            Toggle(isOn: Binding { model.updates.enabled } set: { model.updates.enabled = $0 }) {
                Text(tr("Avisarme cuando haya una versión nueva", "Tell me when there’s a new version"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(.green)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Button { model.finishWelcome() } label: {
                Text(tr("Empezar", "Get Started"))
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .foregroundStyle(.black)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(PressScale())
            .keyboardShortcut(.defaultAction)
        }
        .environment(\.colorScheme, .dark)
    }

    private func tile(_ icon: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.85), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
