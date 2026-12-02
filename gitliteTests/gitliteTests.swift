import XCTest
@testable import gitlite

final class gitliteTests: XCTestCase {

    func testRepositoryDecoding() throws {
        let json = """
        {
            "id": 123,
            "name": "gitlite",
            "full_name": "ddr-ai/gitlite",
            "description": "GitHub client",
            "private": false,
            "html_url": "https://github.com/ddr-ai/gitlite",
            "default_branch": "main",
            "updated_at": "2024-05-01T12:30:00Z",
            "pushed_at": "2024-05-01T12:00:00Z",
            "open_issues_count": 3,
            "owner": { "login": "ddr-ai", "avatar_url": "https://avatars.githubusercontent.com/u/1" }
        }
        """.data(using: .utf8)!
        let repo = try JSONDecoder.gitHub.decode(Repository.self, from: json)
        XCTAssertEqual(repo.id, 123)
        XCTAssertEqual(repo.fullName, "ddr-ai/gitlite")
        XCTAssertFalse(repo.isPrivate)
        XCTAssertEqual(repo.defaultBranch, "main")
        XCTAssertEqual(repo.owner.login, "ddr-ai")
        XCTAssertEqual(repo.openIssuesCount, 3)
    }

    func testPrivateRepositoryDecoding() throws {
        let json = """
        { "id": 1, "name": "secret", "full_name": "me/secret", "private": true,
          "html_url": "https://github.com/me/secret", "default_branch": "main",
          "updated_at": "2024-01-01T00:00:00Z", "open_issues_count": 0,
          "owner": { "login": "me" } }
        """.data(using: .utf8)!
        let repo = try JSONDecoder.gitHub.decode(Repository.self, from: json)
        XCTAssertTrue(repo.isPrivate)
    }

    func testWorkflowRunDecoding() throws {
        let json = """
        {
            "total_count": 1,
            "workflow_runs": [{
                "id": 42,
                "name": "Build IPA",
                "display_title": "Build IPA",
                "head_branch": "main",
                "head_sha": "abc123",
                "status": "completed",
                "conclusion": "failure",
                "event": "push",
                "html_url": "https://github.com/ddr-ai/gitlite/actions/runs/42",
                "created_at": "2024-05-01T10:00:00Z",
                "run_started_at": "2024-05-01T10:00:05Z",
                "updated_at": "2024-05-01T10:05:00Z"
            }]
        }
        """.data(using: .utf8)!
        let response = try JSONDecoder.gitHub.decode(WorkflowRunsResponse.self, from: json)
        let run = try XCTUnwrap(response.workflowRuns.first)
        XCTAssertEqual(run.id, 42)
        XCTAssertEqual(run.conclusion, "failure")
        XCTAssertFalse(run.isInProgress)
    }

    func testInProgressRunDetection() throws {
        let json = """
        { "id": 7, "display_title": "x", "head_branch": "main", "head_sha": "s",
          "status": "in_progress", "conclusion": null, "event": "workflow_dispatch",
          "html_url": "https://example.com", "created_at": "2024-05-01T10:00:00Z",
          "updated_at": "2024-05-01T10:01:00Z" }
        """.data(using: .utf8)!
        let run = try JSONDecoder.gitHub.decode(WorkflowRun.self, from: json)
        XCTAssertTrue(run.isInProgress)
    }

    func testArtifactDecoding() throws {
        let json = """
        {
            "total_count": 1,
            "artifacts": [{
                "id": 99,
                "name": "gitlite-ipa",
                "size_in_bytes": 1048576,
                "expired": false,
                "created_at": "2024-05-01T11:00:00Z",
                "archive_download_url": "https://api.github.com/repos/ddr-ai/gitlite/actions/artifacts/99/zip"
            }]
        }
        """.data(using: .utf8)!
        let list = try JSONDecoder.gitHub.decode(ArtifactList.self, from: json)
        let artifact = try XCTUnwrap(list.artifacts.first)
        XCTAssertEqual(artifact.name, "gitlite-ipa")
        XCTAssertEqual(artifact.sizeInBytes, 1048576)
    }

    func testJobDecoding() throws {
        let json = """
        {
            "total_count": 1,
            "jobs": [{
                "id": 500,
                "run_id": 42,
                "name": "build",
                "status": "completed",
                "conclusion": "success",
                "started_at": "2024-05-01T10:00:05Z",
                "completed_at": "2024-05-01T10:04:00Z",
                "html_url": "https://github.com/ddr-ai/gitlite/actions/jobs/500"
            }]
        }
        """.data(using: .utf8)!
        let response = try JSONDecoder.gitHub.decode(JobsResponse.self, from: json)
        let job = try XCTUnwrap(response.jobs.first)
        XCTAssertEqual(job.runId, 42)
        XCTAssertEqual(job.conclusion, "success")
    }
}
