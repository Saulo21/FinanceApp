import AppIntents
import Foundation

struct CategoryEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Categoría"
    static let defaultQuery = CategoryQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", synonyms: (SpokenExpense.synonyms[name] ?? []).map { "\($0)" })
    }
}

struct CategoryQuery: EntityStringQuery {
    @MainActor
    private func all() throws -> [CategoryEntity] {
        try Store.shared.categories().map { CategoryEntity(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [UUID]) async throws -> [CategoryEntity] {
        try await all().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [CategoryEntity] {
        try await all().filter { category in
            ([category.name] + (SpokenExpense.synonyms[category.name] ?? [])).contains {
                $0.localizedStandardContains(string) || string.localizedStandardContains($0)
            }
        }
    }

    func suggestedEntities() async throws -> [CategoryEntity] { try await all() }
}
