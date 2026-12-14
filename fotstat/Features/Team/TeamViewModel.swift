import Foundation
import Combine

@MainActor
final class TeamViewModel: LoadableViewModel {
    @Published var teams: [Team] = []

    func fetchTeams() async {
        guard let userId = AuthManager.shared.currentUser?.id else { return }
        await withLoading {
            let resp = try await APIClient.shared.request(
                .teams(userId: userId),
                responseType: ItemsResponse<Team>.self
            )
            self.teams = resp.items ?? []
        }
    }

    func createTeam(name: String) async {
        guard let userId = AuthManager.shared.currentUser?.id else { return }
        await mutate {
            try await APIClient.shared.send(.createTeam(userId: userId, name: name))
            await self.fetchTeams()
        }
    }

    func updateTeam(id: Int, name: String, duration: Int? = nil) async {
        guard let userId = AuthManager.shared.currentUser?.id else { return }
        await mutate {
            try await APIClient.shared.send(
                .updateTeam(id: id, userId: userId, name: name, duration: duration)
            )
            await self.fetchTeams()
        }
    }

    func deleteTeam(id: Int) async {
        await withDeleting(id) {
            try await APIClient.shared.send(.deleteTeam(id: id))
            self.teams.removeAll { $0.id == id }
        }
    }
}
