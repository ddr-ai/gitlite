import Foundation

@MainActor
final class ReposViewModel: ObservableObject {
    @Published var repositories: [Repository] = []
    @Published var isLoading = false
    @Published var isRefreshing = false
    @Published var errorMessage: String?
    @Published var lastUpdated: Date?
    @Published var currentUser: GitHubUser?

    private var refreshTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?

    let autoRefreshInterval: TimeInterval = 30

    func start() {
        Task { await loadUser() }
        Task { await refresh() }
        timerTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(autoRefreshInterval * 1_000_000_000))
                guard !Task.isCancelled else { return }
                await silentRefresh()
            }
        }
    }

    func stop() {
        timerTask?.cancel()
        timerTask = nil
        refreshTask?.cancel()
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await loadRepositories()
    }

    private func silentRefresh() async {
        guard !isRefreshing else { return }
        await loadRepositories()
    }

    private func loadUser() async {
        do {
            currentUser = try await GitHubAPI.shared.fetchAuthenticatedUser()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadRepositories() async {
        isLoading = repositories.isEmpty
        errorMessage = nil
        do {
            repositories = try await GitHubAPI.shared.fetchRepositories()
            lastUpdated = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func createRepository(name: String, description: String, isPrivate: Bool) async -> Bool {
        errorMessage = nil
        do {
            _ = try await GitHubAPI.shared.createRepository(name: name, description: description, isPrivate: isPrivate)
            await loadRepositories()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
