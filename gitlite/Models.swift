import Foundation

struct GitHubUser: Codable, Identifiable {
    let id: Int64
    let login: String
    let avatarUrl: URL?

    enum CodingKeys: String, CodingKey {
        case id
        case login
        case avatarUrl = "avatar_url"
    }
}

struct Repository: Codable, Identifiable, Hashable {
    let id: Int64
    let name: String
    let fullName: String
    let description: String?
    let isPrivate: Bool
    let htmlUrl: URL
    let defaultBranch: String
    let updatedAt: Date
    let pushedAt: Date?
    let owner: Owner
    let openIssuesCount: Int

    struct Owner: Codable, Hashable {
        let login: String
        let avatarUrl: URL?

        enum CodingKeys: String, CodingKey {
            case login
            case avatarUrl = "avatar_url"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case fullName = "full_name"
        case description
        case isPrivate = "private"
        case htmlUrl = "html_url"
        case defaultBranch = "default_branch"
        case updatedAt = "updated_at"
        case pushedAt = "pushed_at"
        case owner
        case openIssuesCount = "open_issues_count"
    }
}

struct ArtifactList: Codable {
    let totalCount: Int
    let artifacts: [Artifact]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case artifacts
    }
}

struct Artifact: Codable, Identifiable, Hashable {
    let id: Int64
    let name: String
    let sizeInBytes: Int
    let expired: Bool
    let createdAt: Date
    let archiveDownloadUrl: URL

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case sizeInBytes = "size_in_bytes"
        case expired
        case createdAt = "created_at"
        case archiveDownloadUrl = "archive_download_url"
    }
}

struct Release: Codable, Identifiable {
    let id: Int64
    let tagName: String
    let name: String?
    let body: String?
    let publishedAt: Date?
    let htmlUrl: URL
    let assets: [ReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case id
        case tagName = "tag_name"
        case name
        case body
        case publishedAt = "published_at"
        case htmlUrl = "html_url"
        case assets
    }
}

struct ReleaseAsset: Codable, Identifiable, Hashable {
    let id: Int64
    let name: String
    let size: Int
    let contentType: String
    let browserDownloadUrl: URL

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case size
        case contentType = "content_type"
        case browserDownloadUrl = "browser_download_url"
    }
}

struct WorkflowRunsResponse: Codable {
    let totalCount: Int
    let workflowRuns: [WorkflowRun]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case workflowRuns = "workflow_runs"
    }
}

struct WorkflowRun: Codable, Identifiable, Hashable {
    let id: Int64
    let name: String?
    let displayTitle: String
    let headBranch: String
    let headSha: String
    let status: String
    let conclusion: String?
    let event: String
    let htmlUrl: URL
    let createdAt: Date
    let runStartedAt: Date?
    let updatedAt: Date

    var isInProgress: Bool {
        status == "queued" || status == "in_progress" || status == "waiting" || status == "requested" || status == "pending"
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case displayTitle = "display_title"
        case headBranch = "head_branch"
        case headSha = "head_sha"
        case status
        case conclusion
        case event
        case htmlUrl = "html_url"
        case createdAt = "created_at"
        case runStartedAt = "run_started_at"
        case updatedAt = "updated_at"
    }
}

struct JobsResponse: Codable {
    let totalCount: Int
    let jobs: [WorkflowJob]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case jobs
    }
}

struct WorkflowJob: Codable, Identifiable, Hashable {
    let id: Int64
    let runId: Int64
    let name: String
    let status: String
    let conclusion: String?
    let startedAt: Date?
    let completedAt: Date?
    let htmlUrl: URL

    enum CodingKeys: String, CodingKey {
        case id
        case runId = "run_id"
        case name
        case status
        case conclusion
        case startedAt = "started_at"
        case completedAt = "completed_at"
        case htmlUrl = "html_url"
    }
}

struct GitHubErrorResponse: Codable {
    let message: String
    let documentationUrl: String?

    enum CodingKeys: String, CodingKey {
        case message
        case documentationUrl = "documentation_url"
    }
}

enum GitHubError: LocalizedError {
    case notAuthenticated
    case httpError(status: Int, message: String)
    case decodingError(String)
    case invalidURL
    case noData

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "Not authenticated. Add a GitHub Personal Access Token in Settings."
        case .httpError(let status, let message):
            return "GitHub API error (HTTP \(status)): \(message)"
        case .decodingError(let detail):
            return "Failed to parse GitHub response: \(detail)"
        case .invalidURL:
            return "Invalid URL."
        case .noData:
            return "No data received from GitHub."
        }
    }
}

extension JSONDecoder {
    static var gitHub: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
