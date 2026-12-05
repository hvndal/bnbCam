import AVFoundation
import CoreLocation
import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0
    @StateObject private var location = LocationProvider()

    var body: some View {
        ZStack {
            BC.Color.bgPrimary.ignoresSafeArea()
            TabView(selection: $page) {
                welcome.tag(0)
                privacy.tag(1)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
        }
    }

    private var welcome: some View {
        VStack(spacing: BC.Space.lg) {
            Spacer(minLength: 0)
            Image("IllustrationCapture")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 300)
                .accessibilityHidden(true)
            Text("onboarding.welcome.title")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("onboarding.welcome.body")
                .font(.body)
                .foregroundStyle(BC.Color.labelSecondary)
                .multilineTextAlignment(.center)
            Text("onboarding.welcome.audience")
                .font(.footnote)
                .foregroundStyle(BC.Color.labelTertiary)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            Button("onboarding.continue") { withAnimation { page = 1 } }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.bottom, 48)
        }
        .padding(.horizontal, BC.Space.xl)
    }

    private var privacy: some View {
        VStack(spacing: BC.Space.lg) {
            Spacer(minLength: 0)
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(BC.Color.brand)
                    .frame(width: 72, height: 72)
                Image(systemName: "lock.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
            Text("onboarding.private.title")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text("onboarding.private.body")
                .foregroundStyle(BC.Color.labelSecondary)
                .multilineTextAlignment(.center)

            VStack(spacing: BC.Space.xs) {
                PermissionRow(symbol: "camera", title: "permission.camera.title", detail: "permission.camera.detail", tag: "permission.required", tone: .brand)
                PermissionRow(symbol: "location", title: "meta.location", detail: "permission.location.detail", tag: "permission.recommended", tone: .sealed)
                PermissionRow(symbol: "photo.on.rectangle", title: "permission.photos.title", detail: "permission.photos.detail", tag: "permission.optional", tone: .neutral)
            }
            Spacer(minLength: 0)
            Button("onboarding.start") {
                Task {
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                    location.requestPermission()
                    onFinish()
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.bottom, 48)
        }
        .padding(.horizontal, BC.Space.xl)
    }
}

private struct PermissionRow: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let tag: LocalizedStringKey
    let tone: StatusPill.Tone

    var body: some View {
        HStack(alignment: .top, spacing: BC.Space.sm) {
            Image(systemName: symbol)
                .foregroundStyle(BC.Color.brand)
                .frame(width: 32, height: 32)
                .background(BC.Color.brandSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.subheadline.weight(.semibold))
                    StatusPill(text: tag, tone: tone)
                }
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(BC.Color.labelSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(BC.Space.sm)
        .surfaceCard()
    }
}
