import SwiftUI

struct ContentView: View {
    @State private var hasToken = Keychain.accessToken != nil
    @StateObject private var viewModel = ReposViewModel()

    var body: some View {
        Group {
            if hasToken {
                RepoListView(viewModel: viewModel) {
                    hasToken = Keychain.accessToken != nil
                }
            } else {
                SettingsView(onSaved: {
                    hasToken = Keychain.accessToken != nil
                    viewModel.start()
                })
            }
        }
        .onAppear {
            if hasToken { viewModel.start() }
        }
        .onDisappear {
            viewModel.stop()
        }
    }
}

struct RepoListView: View {
    @ObservedObject var viewModel: ReposViewModel
    var onSignOut: () -> Void
    @State private var searchText = ""
    @State private var showingCreate = false
    @State private var showingSettings = false

    private var filtered: [Repository] {
        if searchText.isEmpty { return viewModel.repositories }
        return viewModel.repositories.filter {
            $0.fullName.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let error = viewModel.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
                ForEach(filtered) { repo in
                    NavigationLink(value: repo) {
                        RepoRow(repository: repo)
                    }
                }
            }
            .navigationTitle("Repositories")
            .navigationDestination(for: Repository.self) { repo in
                RepoDetailView(repository: repo)
            }
            .searchable(text: $searchText, prompt: "Search repositories")
            .refreshable {
                await viewModel.refresh()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingCreate = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if let last = viewModel.lastUpdated {
                    AutoUpdateBadge(date: last)
                        .padding(.bottom, 8)
                }
            }
            .sheet(isPresented: $showingCreate) {
                CreateRepoView { name, description, isPrivate in
                    await viewModel.createRepository(name: name, description: description, isPrivate: isPrivate)
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(onSaved: {}, onSignOut: onSignOut)
            }
        }
    }
}

struct RepoRow: View {
    let repository: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(repository.name)
                    .font(.headline)
                if repository.isPrivate {
                    Label("Private", systemImage: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            if let description = repository.description, !description.isEmpty {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Text("Updated \(repository.updatedAt.formatted(date: .abbreviated, time: .shortened)) · \(repository.defaultBranch)")
                .font(.caption)
                .foregroundStyle(.gray)
        }
        .padding(.vertical, 4)
    }
}

struct AutoUpdateBadge: View {
    let date: Date

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(.green)
                .frame(width: 7, height: 7)
            Text("Auto-updated \(date.formatted(date: .omitted, time: .standard))")
                .font(.caption2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

struct CreateRepoView: View {
    var onCreate: (String, String, Bool) async -> Bool
    @Environment(\ .dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var isPrivate = false
    @State private var isCreating = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("New repository") {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Description (optional)", text: $description)
                    Toggle("Private", isOn: $isPrivate)
                }
                if let error = errorMessage {
                    Section {
                        Text(error).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Create repository")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task {
                            guard !name.trimmingCharacters(in: .whitespaces).isEmpty else {
                                errorMessage = "Name is required."
                                return
                            }
                            isCreating = true
                            let success = await onCreate(
                                name.trimmingCharacters(in: .whitespaces),
                                description,
                                isPrivate
                            )
                            isCreating = false
                            if success { dismiss() }
                            else { errorMessage = "Could not create the repository. Check the name is unique." }
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || isCreating)
                }
            }
        }
    }
}

struct SettingsView: View {
    var onSaved: () -> Void
    var onSignOut: (() -> Void)? = nil
    @Environment(\ .dismiss) private var dismiss
    @State private var token = Keychain.accessToken ?? ""
    @State private var message: String?
    @State private var saved = false

    var body: some View {
        NavigationStack {
            Form {
                Section("GitHub Personal Access Token") {
                    SecureField("ghp_…", text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text("Required scopes: repo, workflow, actions:read. The token is stored in the iPhone Keychain only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let message {
                    Section {
                        Text(message).foregroundStyle(saved ? .green : .red)
                    }
                }
                if let onSignOut {
                    Section {
                        Button("Sign out", role: .destructive) {
                            Task {
                                await GitHubAPI.shared.setToken(nil)
                                onSignOut()
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
                            await GitHubAPI.shared.setToken(trimmed.isEmpty ? nil : trimmed)
                            saved = true
                            message = trimmed.isEmpty ? "Token removed." : "Token saved to Keychain."
                            onSaved()
                        }
                    }
                }
            }
        }
    }
}
