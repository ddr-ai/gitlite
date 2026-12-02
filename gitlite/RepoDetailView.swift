import SwiftUI

struct RepoDetailView: View {
    @StateObject private var viewModel: RepoDetailViewModel
    @Environment(\ .dismiss) private var dismiss
    @State private var tab = 0
    @State private var showDeleteConfirm = false

    init(repository: Repository) {
        _viewModel = StateObject(wrappedValue: RepoDetailViewModel(repository: repository))
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $tab) {
                Text("Artifacts").tag(0)
                Text("Actions").tag(1)
            }
            .pickerStyle(.segmented)
            .padding()

            if tab == 0 {
                ArtifactsView(viewModel: viewModel)
            } else {
                WorkflowRunsView(repository: viewModel.repository)
            }
        }
        .navigationTitle(viewModel.repository.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .confirmationDialog(
            "Delete \(viewModel.repository.fullName)?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete repository", role: .destructive) {
                Task {
                    if await viewModel.deleteRepository() {
                        dismiss()
                    }
                }
            }
        }
        .onAppear { viewModel.start() }
        .onDisappear { viewModel.stop() }
        .sheet(item: $viewModel.shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .alert("Error", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct ArtifactsView: View {
    @ObservedObject var viewModel: RepoDetailViewModel

    var body: some View {
        List {
            if let message = viewModel.downloadMessage {
                Section {
                    Label(message, systemImage: "checkmark.circle")
                        .foregroundStyle(.green)
                }
            }
            Section("Workflow artifacts") {
                if viewModel.isLoadingArtifacts && viewModel.artifacts.isEmpty {
                    ProgressView()
                }
                if viewModel.artifacts.isEmpty && !viewModel.isLoadingArtifacts {
                    Text("No artifacts. Artifacts appear here after GitHub Actions runs upload them (for example the IPA build).")
                        .foregroundStyle(.secondary)
                }
                ForEach(viewModel.artifacts) { artifact in
                    ArtifactRow(artifact: artifact) {
                        Task { await viewModel.download(artifact: artifact) }
                    }
                }
            }
            Section("Release assets") {
                ForEach(viewModel.releases) { release in
                    ForEach(release.assets) { asset in
                        ArtifactRow(
                            name: asset.name,
                            detail: "\(release.tagName) · \(ByteCountFormatter.string(fromByteCount: Int64(asset.size), countStyle: .file))"
                        ) {
                            Task { await viewModel.download(asset: asset) }
                        }
                    }
                }
            }
        }
        .refreshable {
            await viewModel.loadArtifacts()
        }
        .overlay {
            if viewModel.isDownloading {
                ProgressView("Downloading…")
                    .padding()
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}

struct ArtifactRow: View {
    let name: String
    let detail: String
    var onDownload: () -> Void

    init(artifact: Artifact, onDownload: @escaping () -> Void) {
        self.name = artifact.name
        self.detail = "\(ByteCountFormatter.string(fromByteCount: Int64(artifact.sizeInBytes), countStyle: .file)) · \(artifact.createdAt.formatted(date: .abbreviated, time: .shortened))"
        self.onDownload = onDownload
    }

    init(name: String, detail: String, onDownload: @escaping () -> Void) {
        self.name = name
        self.detail = detail
        self.onDownload = onDownload
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline).fontWeight(.medium)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                onDownload()
            } label: {
                Image(systemName: "square.and.arrow.down")
            }
            .buttonStyle(.bordered)
        }
    }
}

struct WorkflowRunsView: View {
    let repository: Repository
    @StateObject private var viewModel = RunsListViewModel()

    var body: some View {
        List {
            ForEach(viewModel.runs) { run in
                NavigationLink(value: run) {
                    RunRow(run: run)
                }
            }
            if viewModel.isLoading && viewModel.runs.isEmpty {
                ProgressView()
            }
        }
        .navigationDestination(for: WorkflowRun.self) { run in
            JobsView(repository: repository, run: run)
        }
        .refreshable {
            await viewModel.load(repository: repository)
        }
        .onAppear {
            Task { await viewModel.load(repository: repository) }
        }
    }
}

@MainActor
final class RunsListViewModel: ObservableObject {
    @Published var runs: [WorkflowRun] = []
    @Published var isLoading = false

    func load(repository: Repository) async {
        isLoading = runs.isEmpty
        defer { isLoading = false }
        do {
            runs = try await GitHubAPI.shared.fetchWorkflowRuns(
                owner: repository.owner.login,
                repo: repository.name
            )
        } catch { /* surfaced via parent */ }
    }
}

struct RunRow: View {
    let run: WorkflowRun

    private var icon: (String, Color) {
        if run.isInProgress { return ("arrow.triangle.2.circlepath.circle.fill", .blue) }
        switch run.conclusion {
        case "success": return ("checkmark.circle.fill", .green)
        case "failure", "cancelled", "timed_out": return ("xmark.circle.fill", .red)
        default: return ("minus.circle.fill", .gray)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon.0)
                .foregroundStyle(icon.1)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(run.displayTitle)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text("\(run.name ?? "workflow") · \(run.headBranch) · \(run.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct JobsView: View {
    let repository: Repository
    let run: WorkflowRun
    @StateObject private var viewModel = JobsViewModel()

    var body: some View {
        List {
            ForEach(viewModel.jobs) { job in
                NavigationLink(value: job) {
                    JobRow(job: job)
                }
            }
            if viewModel.isLoading {
                ProgressView()
            }
            if let error = viewModel.errorMessage {
                Text(error).foregroundStyle(.red)
            }
        }
        .navigationTitle("Run #\(run.id)")
        .navigationDestination(for: WorkflowJob.self) { job in
            JobLogView(repository: repository, job: job)
        }
        .refreshable {
            await viewModel.load(owner: repository.owner.login, repo: repository.name, runId: run.id)
        }
        .onAppear {
            Task { await viewModel.load(owner: repository.owner.login, repo: repository.name, runId: run.id) }
        }
    }
}

struct JobRow: View {
    let job: WorkflowJob

    private var icon: (String, Color) {
        switch job.conclusion ?? job.status {
        case "success": return ("checkmark.circle.fill", .green)
        case "failure", "cancelled", "timed_out": return ("xmark.circle.fill", .red)
        case "in_progress", "queued": return ("arrow.triangle.2.circlepath.circle.fill", .blue)
        default: return ("minus.circle.fill", .gray)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon.0)
                .foregroundStyle(icon.1)
            Text(job.name)
                .font(.subheadline)
        }
    }
}

struct JobLogView: View {
    let repository: Repository
    let job: WorkflowJob
    @StateObject private var viewModel = JobLogViewModel()
    @State private var searchText = ""

    private var lines: [String] {
        var result = logLines
        if !searchText.isEmpty {
            result = result.filter { $0.localizedCaseInsensitiveContains(searchText) }
        }
        return result
    }

    private var logLines: [String] {
        viewModel.log.split(separator: "\n").map(String.init)
    }

    private func isError(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.contains("::error") || lower.contains("error:") || lower.contains("failed") || lower.contains("fatal:")
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if viewModel.isLoading {
                    ProgressView().padding()
                }
                if let error = viewModel.errorMessage {
                    Text(error).foregroundStyle(.red).padding()
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(isError(line) ? .red : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(8)
        }
        .searchable(text: $searchText, prompt: "Search log")
        .navigationTitle(job.name)
        .refreshable {
            await viewModel.load(owner: repository.owner.login, repo: repository.name, jobId: job.id)
        }
        .onAppear {
            Task { await viewModel.load(owner: repository.owner.login, repo: repository.name, jobId: job.id) }
        }
    }
}
