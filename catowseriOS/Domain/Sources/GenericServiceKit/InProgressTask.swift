//
//  InProgressTask.swift
//  GenericServiceKit
//
//  Created by Andrey Ermoshin on 28.11.2026.
//  Copyright © 2026 Cotton (Catowser). All rights reserved.
//

/// A shared in-flight command task whose failure is always a domain error `E`.
///
/// Swift only exposes throwing `Task` initializers when `Failure == Error`,
/// so the task is stored with an untyped failure and errors are narrowed to `E` on read.
public struct InProgressTask<Output: Sendable, E: DataServiceKitError>: Sendable {
    private let task: Task<Output, Error>

    public init(_ operation: @escaping @Sendable () async throws -> Output) {
        task = Task {
            try await operation()
        }
    }

    /// Awaits the shared result. Errors other than `E` surface as `E(zombyInstance: true)`.
    ///
    /// Cancelling the awaiting task does not cancel the shared task.
    public var value: Output {
        get async throws(E) {
            do {
                return try await task.value
            } catch let error as E {
                throw error
            } catch {
                throw E(zombyInstance: true)
            }
        }
    }
}
