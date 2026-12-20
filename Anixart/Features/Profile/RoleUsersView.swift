import SwiftUI
import AnixartKit

/// «Пользователи с ролью»: everyone who carries the tapped role, each with all of
/// theirs.
@MainActor
struct RoleUsersView: View {
    @Environment(AppEnvironment.self) private var env
    let roleID: Int
    let roleName: String
    let viewer: ProfileViewerKey?
    @State private var paginator: Paginator<Profile>?
    @State private var opened: Profile?

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey, let paginator {
                PaginatedContent(paginator: paginator, emptyTitle: "Никого с этой ролью") { profile in
                    HStack(alignment: .top, spacing: 16) {
                        Avatar(url: AnixartURL.image(profile.avatar), size: 52)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Text(profile.displayLogin).font(.ax(.body, .medium)).lineLimit(1)
                                if profile.isVerified == true { VerifiedMark(size: 18) }
                                CommentAuthorBadge(url: profile.badgeUrl, type: profile.badgeType, name: profile.badgeName)
                            }
                            FlowRow(spacing: 8) {
                                ForEach((profile.roles ?? []).filter { !($0.name ?? "").isEmpty }) { role in
                                    ProfileRoleChip(name: role.name ?? "", hex: role.color)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { opened = profile }
                    .accessibilityAddTraits(.isButton)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text("Пользователи с ролью").font(.ax(.headline))
                    Text(roleName).font(.ax(.caption)).foregroundStyle(.secondary)
                }
            }
        }
        .navigationDestination(item: $opened) { ProfileView(profileID: $0.id, viewer: viewer) }
        .task {
            guard paginator == nil, let viewer, viewer == env.session.viewerKey else { return }
            let session = env.session
            let id = roleID
            let list = Paginator<Profile> { page in
                try await session.sendViewerRequest(ProfileEndpoints.roleMembers(roleID: id, page: page), for: viewer)
            }
            paginator = list
            await list.loadFirstPageIfNeeded()
        }
    }
}
