import Foundation

@MainActor
final class RepoDetailViewModel: ObservableObject {
    let repository: Repository

    @Published var artifacts: [Artifact] = []
    @Published var releases: [Release] = []
    @Published var workflowRuns: [WorkflowRun] = []
    @Published var isLoadingArtifacts = false
    @Published var isLoadingRuns = false
    @Published var errorMessage: String?
    @Published var downloadMessage: String?
    @Published var isDownloading = false
    @Published var shareItem: IdentifiableURL?
    @Published var deleted = false

    private var timerTask: Task<Void, Never>?

    var owner: String { repository.owner.login }
    var repo: String { repository.name }

    init(repository: Repository) {
        self.repository = repository
    }

    func start() {
        Task { await loadArtifacts() }
        Task { await loadRuns() }
        timerTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15 * 1_000_000_000)
                guard !Task.isCancelled else { return }
                await loadRuns()
                if workflowRuns.allSatisfy({ !$0.isInProgress }) {
                    return
                }
            }
        }
    }

    func stop() {
        timerTask?.cancel()
        timerTask = nil
    }

    func loadArtifacts() async {
        isLoadingArtifacts = true
        errorMessage = nil
        defer { isLoadingArtifacts = false }
        do {
            async let artifactsResult = GitHubAPI.shared.fetchArtifacts(owner: owner, repo: repo)
            async let releasesResult = GitHubAPI.shared.fetchReleases(owner: owner, repo: repo)
            artifacts = try await artifactsResult
            releases = try await releasesResult
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadRuns() async {
        isLoadingRuns = workflowRuns.isEmpty
        defer { isLoadingRuns = false }
        do {
            workflowRuns = try await GitHubAPI.shared.fetchWorkflowRuns(owner: owner, repo: repo)
        } catch {
            if errorMessage == nil {
                errorMessage = error.localizedDescription
            }
        }
    }

    func download(artifact: Artifact) async {
        await performDownload {
            try await GitHubAPI.shared.downloadArtifact(owner: self.owner, repo: self.repo, artifact: artifact)
        }
    }

    func download(asset: ReleaseAsset) async {
        await performDownload {
            try await GitHubAPI.shared.downloadReleaseAsset(asset: asset)
        }
    }

    private func performDownload(_ operation: @escaping () async throws -> URL) async {
        guard !isDownloading else { return }
        isDownloading = true
        downloadMessage = nil
        defer { isDownloading = false }
        do {
            let url = try await operation()
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let destination = documents.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: url, to: destination)
            shareItem = IdentifiableURL(url: url)
            downloadMessage = "Saved to Files: \(destination.lastPathComponent) (visible in the Files app under gitlite)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteRepository() async -> Bool {
        errorMessage = nil
        do {
            try await GitHubAPI.shared.deleteRepository(owner: owner, repo: repo)
            deleted = true
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

@MainActor
final class JobsViewModel: ObservableObject {
    @Published var jobs: [WorkflowJob] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func load(owner: String, repo: String, runId: Int64) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            jobs = try await GitHubAPI.shared.fetchJobs(owner: owner, repo: repo, runId: runId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

@MainActor
final class JobLogViewModel: ObservableObject {
    @Published var log: String = ""
    @Published var isLoading = false
    @Published var errorMessage: String?

    func load(owner: String, repo: String, jobId: Int64) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            log = try await GitHubAPI.shared.fetchJobLog(owner: owner, repo: repo, jobId: jobId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct IdentifiableURL: Identifiable {
    let id = UUID()
    let url: URL
}
