public struct CottonLogger<Category: LogCategorizing>: Sendable {
    public let category: Category

    public init(_ category: Category) {
        self.category = category
    }

    public func debug(
        _ message: @autoclosure () -> String,
        file: String = #fileID,
        function: String = #function,
        line: Int = #line
    ) {
        emit(.debug, message: message, file: file, function: function, line: line)
    }

    public func info(
        _ message: @autoclosure () -> String,
        file: String = #fileID,
        function: String = #function,
        line: Int = #line
    ) {
        emit(.info, message: message, file: file, function: function, line: line)
    }

    public func warning(
        _ message: @autoclosure () -> String,
        file: String = #fileID,
        function: String = #function,
        line: Int = #line
    ) {
        emit(.warning, message: message, file: file, function: function, line: line)
    }

    public func error(
        _ message: @autoclosure () -> String,
        file: String = #fileID,
        function: String = #function,
        line: Int = #line
    ) {
        emit(.error, message: message, file: file, function: function, line: line)
    }

    public func fault(
        _ message: @autoclosure () -> String,
        file: String = #fileID,
        function: String = #function,
        line: Int = #line
    ) {
        emit(.fault, message: message, file: file, function: function, line: line)
    }

    private func emit(
        _ level: LogLevel,
        message: () -> String,
        file: String,
        function: String,
        line: Int
    ) {
        guard level >= LoggerConfiguration.minimumLevel else {
            return
        }
        let resolvedMessage = message()
        LoggerConfiguration.backend.log(
            level,
            category: category.osLogCategory,
            message: resolvedMessage,
            file: file,
            function: function,
            line: line
        )
    }
}
