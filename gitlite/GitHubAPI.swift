import Foundation

actor GitHubAPI {
    static let shared = GitHubAPI()

    private let baseURL = URL(string: "https://api.github.com")!
    private let session: URLSession
    private var token: String?

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: configuration)
        self.token = Keychain.accessToken
    }

    func setToken(_ token: String?) {
        self.token = token
        Keychain.accessToken = token
    }

    var isAuthenticated: Bool {
        token != nil && !(token?.isEmpty ?? true)
    }

    // MARK: - Repositories

    func fetchAuthenticatedUser() async throws -> GitHubUser {
        try await request(path: "/user", method: "GET")
    }

    func fetchRepositories() async throws -> [Repository] {
        var all: [Repository] = []
        var page = 1
        while true {
            let repos: [Repository] = try await request(
                path: "/user/repos?per_page=100&page=\(page)&sort=updated&affiliation=owner,collaborator,organization_member",
                method: "GET"
            )
            all.append(contentsOf: repos)
            if repos.count < 100 { break }
            page += 1
        }
        return all
    }

    func createRepository(name: String, description: String, isPrivate: Bool) async throws -> Repository {
        let body: [String: Any] = [
            "name": name,
            "description": description,
            "private": isPrivate,
            "auto_init": true,
        ]
        return try await request(path: "/user/repos", method: "POST", body: body)
    }

    func deleteRepository(owner: String, repo: String) async throws {
        let (data, response) = try await send(path: "/repos/\(owner)/\(repo)", method: "DELETE")
        guard let http = response as? HTTPURLResponse, http.statusCode == 204 else {
            throw await Self.makeError(from: response, data: data)
        }
    }

    // MARK: - Artifacts & releases

    func fetchArtifacts(owner: String, repo: String) async throws -> [Artifact] {
        let list: ArtifactList = try await request(
            path: "/repos/\(owner)/\(repo)/actions/artifacts?per_page=100",
            method: "GET"
        )
        return list.artifacts
    }

    func fetchReleases(owner: String, repo: String) async throws -> [Release] {
        try await request(path: "/repos/\(owner)/\(repo)/releases?per_page=30", method: "GET")
    }

    /// Downloads a workflow artifact zip to a temporary file and returns its URL.
    func downloadArtifact(owner: String, repo: String, artifact: Artifact) async throws -> URL {
        let url = baseURL.appendingPathComponent("repos/\(owner)/\(repo)/actions/artifacts/\(artifact.id)/zip")
        var request = URLRequest(url: url)
        applyHeaders(to: &request)
        let (tempURL, response) = try await session.download(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw await Self.makeError(from: response, data: nil)
        }
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(artifact.name).zip")
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: tempURL, to: destination)
        return destination
    }

    /// Downloads a release asset to a temporary file and returns its URL.
    func downloadReleaseAsset(asset: ReleaseAsset) async throws -> URL {
        var request = URLRequest(url: asset.browserDownloadUrl)
        applyHeaders(to: &request)
        let (tempURL, response) = try await session.download(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw await Self.makeError(from: response, data: nil)
        }
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent(asset.name)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: tempURL, to: destination)
        return destination
    }

    // MARK: - Actions

    func fetchWorkflowRuns(owner: String, repo: String) async throws -> [WorkflowRun] {
        let response: WorkflowRunsResponse = try await request(
            path: "/repos/\(owner)/\(repo)/actions/runs?per_page=50",
            method: "GET"
        )
        return response.workflowRuns
    }

    func fetchJobs(owner: String, repo: String, runId: Int64) async throws -> [WorkflowJob] {
        let response: JobsResponse = try await request(
            path: "/repos/\(owner)/\(repo)/actions/runs/\(runId)/jobs?per_page=100",
            method: "GET"
        )
        return response.jobs
    }

    /// Fetches the raw log text for a job. Returns an empty string when no log exists yet.
    func fetchJobLog(owner: String, repo: String, jobId: Int64) async throws -> String {
        let url = baseURL.appendingPathComponent("repos/\(owner)/\(repo)/actions/jobs/\(jobId)/logs")
        var request = URLRequest(url: url)
        applyHeaders(to: &request)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubError.noData
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 404 { return "" }
            throw await Self.makeError(from: response, data: data)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Request plumbing

    private func applyHeaders(to request: inout URLRequest) {
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("gitlite-ios/1.0", forHTTPHeaderField: "User-Agent")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    private func request<T: Decodable>(path: String, method: String, body: [String: Any]? = nil) async throws -> T {
        let (data, response) = try await send(path: path, method: method, body: body)
        guard let http = response as? HTTPURLResponse else { throw GitHubError.noData }
        guard (200...299).contains(http.statusCode) else {
            throw await Self.makeError(from: response, data: data)
        }
        do {
            return try JSONDecoder.gitHub.decode(T.self, from: data)
        } catch {
            throw GitHubError.decodingError(error.localizedDescription)
        }
    }

    private func send(path: String, method: String, body: [String: Any]? = nil) async throws -> (Data, URLResponse) {
        guard isAuthenticated else { throw GitHubError.notAuthenticated }
        guard let url = URL(string: baseURL.absoluteString + path) else { throw GitHubError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = method
        applyHeaders(to: &request)
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return try await session.data(for: request)
    }

    private static func makeError(from response: URLResponse, data: Data?) async -> GitHubError {
        guard let http = response as? HTTPURLResponse else { return .noData }
        if let data,
           let apiError = try? JSONDecoder.gitHub.decode(GitHubErrorResponse.self, from: data),
           !apiError.message.isEmpty {
            return .httpError(status: http.statusCode, message: apiError.message)
        }
        return .httpError(status: http.statusCode, message: "Request failed (HTTP \(http.statusCode)).")
    }
}
