public protocol LogBackend: Sendable {
    func log(
        _ level: LogLevel,
        category: String,
        message: String,
        file: String,
        function: String,
        line: Int
    )
}
