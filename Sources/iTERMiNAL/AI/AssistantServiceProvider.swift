import Foundation

enum AssistantServiceProvider {
    @MainActor
    static func service(
        for workspaceID: UUID?,
        in store: WorkspaceStore = .shared,
        validateContext: @escaping () throws -> Void = {},
        onApproval: @escaping (AssistantRequest) throws -> Void = { _ in }
    ) -> OpenAICompatibleAssistant {
        let settings = AppSettings.shared
        return OpenAICompatibleAssistant(review: { draft in
            let approved = try await AssistantRequestReview.shared.review(draft)
            try onApproval(approved)
            return approved
        }, scope: { access in
            guard let workspace = store.workspaces.first(where: { $0.id == workspaceID }) else { return nil }
            return access.localOnly ? "\(workspace.name) · Local-only AI" : workspace.name
        }, recordUsage: { usage in
            if let workspaceID { settings.assistantLastUsage[workspaceID] = usage }
        }) {
            guard let workspaceID, store.workspaces.contains(where: { $0.id == workspaceID }) else {
                throw AssistantError.workspaceUnavailable
            }
            try validateContext()
            if let policy = try settings.assistantWorkspacePolicy(for: workspaceID) {
                return try policy.access()
            }
            return try AssistantAccess(baseURL: settings.assistantBaseURL, model: settings.assistantModel)
        }
    }
}
