public protocol LogCategorizing: Sendable, Equatable {
    var osLogCategory: String { get }
}