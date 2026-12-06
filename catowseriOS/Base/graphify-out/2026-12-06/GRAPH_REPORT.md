# Graph Report - Base  (2026-12-06)

## Corpus Check
- 108 files · ~34,310 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1062 nodes · 1847 edges · 73 communities (63 shown, 5 thin omitted)
- Extraction: 98% EXTRACTED · 2% INFERRED · 0% AMBIGUOUS · INFERRED: 37 edges (avg confidence: 0.84)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `7794feb0`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- InstagramHandler
- RxObserverVoidWrapper
- ResponseHandlingApi
- DownloadError
- .makeAuthorizedRequestProducer
- ResponseType
- Token
- DnsError
- CottonPluginError
- CottonBase
- HttpError
- .resolvedDomainName
- DnsRR
- Foundation
- Downloadable.swift
- Sendable
- RequestInterfaces.swift
- Scanner
- ComponentValue
- LogCategory
- InstagramVideoNode
- CapturingLogBackend
- AlamofireHTTPAdaptee
- Character
- LogLevel
- RestClient
- ClosureWrapper
- MockedReachabilityAdaptee
- ResponseVoidHandlingApi
- LogCategory
- AnyObject
- package.json
- HandlablePlugin
- ig.js
- ClosureVoidWrapper
- .makeRxRequest
- LoggerConfiguration
- HttpClientTests
- CottonLogger
- BaseJSHandler
- AlamofireReachabilityAdaptee
- .makeRequest
- WKUserContentController
- JSPluginsBuilder
- CottonRestKit/Extensions/HttpKotlinTypes+Extensions.swift
- Combine+Extensions.swift
- URL
- AutoMockable.swift
- GoogleDNSEndpointError
- Parser
- .init
- BaseTests.swift
- .makeRequestProducer
- .accept
- GoogleDNSOverJSONResponse
- README.md
- GDNSRequestParams
- Package.swift
- .init
- HashType
- NumberType
- MessageKey
- .makeRequestFuture
- RxObserverWrapper.swift
- .init
- BasePlugin
- JavaScriptPlugin.swift
- .newSend

## God Nodes (most connected - your core abstractions)
1. `HttpError` - 59 edges
2. `CottonBase` - 53 edges
3. `Token` - 53 edges
4. `RestClient` - 51 edges
5. `Scanner` - 27 edges
6. `ResponseHandlingApi` - 24 edges
7. `CottonRestKit` - 22 edges
8. `LogCategory` - 22 edges
9. `Character` - 21 edges
10. `LogCategory` - 20 edges

## Surprising Connections (you probably didn't know these)
- `CottonLogger` --references--> `LogCategory`  [EXTRACTED]
  catowseriOS/Base/Sources/CottonLoggerKit/CottonLogger.swift → Sources/CottonLoggerKit/LogCategory.swift
- `Record` --references--> `LogCategory`  [EXTRACTED]
  catowseriOS/Base/Tests/CottonLoggerKitTests/CottonLoggerKitTests.swift → Sources/CottonLoggerKit/LogCategory.swift
- `.jsProgram` --calls--> `JSPluginsProgramImpl`  [INFERRED]
  catowseriOS/Base/Sources/CottonPlugins/JSPluginsBuilder.swift → catowseriOS/Base/Sources/CottonPlugins/JSPluginsProgramImpl.swift
- `.mainPosterURL` --calls--> `CSSBackgroundImage`  [INFERRED]
  catowseriOS/Base/Sources/CottonPlugins/Models/HTMLContentMessage.swift → catowseriOS/Base/Sources/CottonPlugins/Models/CSSModels/CSSBackgroundImage.swift
- `.mainPosterURL` --references--> `Document`  [INFERRED]
  catowseriOS/Base/Sources/CottonPlugins/Models/HTMLContentMessage.swift → catowseriOS/Base/Sources/CottonPlugins/Models/HTMLVideoTagsContainer.swift

## Import Cycles
- None detected.

## Communities (73 total, 5 thin omitted)

### Community 0 - "InstagramHandler"
Cohesion: 0.24
Nodes (8): NSObject, InstagramHandler, Self, InstagramContentDelegate, InstagramContentPlugin, Bool, String, WKScriptMessageHandler

### Community 1 - "RxObserverVoidWrapper"
Cohesion: 0.06
Nodes (34): RR, HTTPRxAdapter, Endpoint, Response, Server, Signal, Void, Lifetime (+26 more)

### Community 2 - "ResponseHandlingApi"
Cohesion: 0.06
Nodes (40): ResponseApi, AlamofireHTTPRxAdaptee, Endpoint, Future, Int, ObserverWrapper, Response, Result (+32 more)

### Community 3 - "DownloadError"
Cohesion: 0.12
Nodes (15): DownloadError, .errorDescription, failedCreateFileProviderFolder, failedExcludeFromBackup, networkError, noAppGroupDirectory, noContentLengthHeader, noCorrectDownloadDestination (+7 more)

### Community 4 - ".makeAuthorizedRequestProducer"
Cohesion: 0.26
Nodes (11): RxSub, B, Endpoint, ResponseFuture, RX, RxProducer, RxSubscriber, Server (+3 more)

### Community 5 - "ResponseType"
Cohesion: 0.05
Nodes (31): CGSearchPublisher, DDGoSuggestionsClientRxSubscriber, DDGoSuggestionsClientSubscriber, DDGoSuggestionsEndpoint, DDGoSuggestionsProducer, DDGoSuggestionsPublisher, GSearchClientRxSubscriber, GSearchClientSubscriber (+23 more)

### Community 6 - "Token"
Cohesion: 0.05
Nodes (36): Double, Int, String, Token, atKeyword, badString, badUrl, cdc (+28 more)

### Community 7 - "DnsError"
Cohesion: 0.10
Nodes (21): ResolvedURLPublisher, DnsError, .errorDescription, failToGetUrlFromComponents, hostIsNotIpAddress, httpError, noHost, notHttpScheme (+13 more)

### Community 8 - "CottonPluginError"
Cohesion: 0.07
Nodes (26): Error, CottonPluginError, emptyHtml, .errorDescription, jsEvaluationIsNotString, jsEvaluationIsNotURL, jsFileNotFound, nilJSEvaluationResult (+18 more)

### Community 9 - "CottonBase"
Cohesion: 0.20
Nodes (9): Alamofire, Combine, CottonBase, CottonReactiveRestKit, CottonRestKit, Network, ReactiveSwift, Security (+1 more)

### Community 10 - "HttpError"
Cohesion: 0.08
Nodes (25): HttpError, emptyQueryParam, failedConstructRequestParameters, failedEncodeEncodable, failedKotlinRequestConstruct, httpFailure, invalidDomainName, invalidURL (+17 more)

### Community 11 - ".resolvedDomainName"
Cohesion: 0.16
Nodes (10): GDNSJsonClientRxSubscriber, GDNSJsonClientSubscriber, GDNSjsonEndpoint, GDNSjsonProducer, GDNSjsonPublisher, Endpoint, AnyPublisher, ResolvedURLProducer (+2 more)

### Community 12 - "DnsRR"
Cohesion: 0.24
Nodes (9): RawRepresentable, DNSRecordType, addressRecord, canonicalName, .knownCase, DnsRR, String, UInt32 (+1 more)

### Community 13 - "Foundation"
Cohesion: 0.13
Nodes (11): CottonLogs, Foundation, String, JSPluginsProgram, CottonBase.Host, String, CottonBase.ServerDescription, String (+3 more)

### Community 14 - "Downloadable.swift"
Cohesion: 0.13
Nodes (18): CryptoKit, DownloadRequest, FileDownloadProducer, Progress, RemoteFileInfoProducer, download(), Downloadable, .excludeFromBackup (+10 more)

### Community 15 - "Sendable"
Cohesion: 0.06
Nodes (32): SecTrust, Sendable, ServerDescription, SignalProducer, Alamofire.NetworkReachabilityManager.NetworkReachabilityStatus, Alamofire.NetworkReachabilityManager.NetworkReachabilityStatus.ConnectionType, .httpKitValue, .httpKitValue (+24 more)

### Community 16 - "RequestInterfaces.swift"
Cohesion: 0.15
Nodes (11): JSONEncoding, Any, String, URLRequest, JSONRequestEncodable, URLRequest, URLRequestCreatable, MockedGoodJSONEncoding (+3 more)

### Community 17 - "Scanner"
Cohesion: 0.23
Nodes (7): Scanner, .currentText, .isAtEnd, .peek1, .peek2, .peek3, String

### Community 18 - "ComponentValue"
Cohesion: 0.23
Nodes (15): AtRule, ComponentValue, function, preservedToken, simpleBlock, Declaration, Function, QualifiedRule (+7 more)

### Community 19 - "LogCategory"
Cohesion: 0.10
Nodes (18): LogCategory, coordinator, custom, downloads, featureFlags, general, networking, .osLogCategory (+10 more)

### Community 20 - "InstagramVideoNode"
Cohesion: 0.05
Nodes (44): CGSize, CodingKey, Decodable, Element, Data, CottonDummyDecodable, CodingKeys, hostname (+36 more)

### Community 21 - "CapturingLogBackend"
Cohesion: 0.24
Nodes (9): CottonLogger, CottonLoggerKit, T, CapturingLogBackend, CottonLoggerKitTests, messageWithSideEffect(), Record, Int (+1 more)

### Community 22 - "AlamofireHTTPAdaptee"
Cohesion: 0.23
Nodes (10): AlamofireHTTPAdaptee, Endpoint, Future, Int, Response, Result, RxFreeDummy, Server (+2 more)

### Community 23 - "Character"
Cohesion: 0.13
Nodes (14): Character, .isDigit, .isHexDigit, .isLetter, .isLowercase, .isMaximumAllowed, .isName, .isNameStart (+6 more)

### Community 24 - "LogLevel"
Cohesion: 0.14
Nodes (13): Comparable, Int, OSLog, OSLogType, LogLevel, debug, error, fault (+5 more)

### Community 25 - "RestClient"
Cohesion: 0.13
Nodes (9): E, String, URL, RestClient, Encoder, R, S, Server (+1 more)

### Community 26 - "ClosureWrapper"
Cohesion: 0.31
Nodes (9): ClosureWrapper, CombinePromiseWrapper, Endpoint, Future, Hasher, Response, Result, Server (+1 more)

### Community 27 - "MockedReachabilityAdaptee"
Cohesion: 0.22
Nodes (5): MockedReachabilityAdaptee, Bool, DispatchQueue, Listener, Server

### Community 28 - "ResponseVoidHandlingApi"
Cohesion: 0.07
Nodes (26): AlamofireHTTPRxVoidAdaptee, Endpoint, Future, Int, ObserverWrapper, Result, Server, URLRequest (+18 more)

### Community 29 - "LogCategory"
Cohesion: 0.11
Nodes (18): Equatable, LogCategory, coordinator, custom, downloads, featureFlags, general, networking (+10 more)

### Community 30 - "AnyObject"
Cohesion: 0.20
Nodes (9): AnyObject, AutoMockable, RestClientContext, HTTPAdapter, NetworkReachabilityAdapter, Server, RxAnyObserver, RxInterface (+1 more)

### Community 31 - "package.json"
Cohesion: 0.15
Nodes (12): eslint, author, description, devDependencies, eslint, license, main, name (+4 more)

### Community 32 - "HandlablePlugin"
Cohesion: 0.33
Nodes (6): .jsProgram, HandlablePlugin, WKScriptMessageHandler, JSPluginsProgramImpl, Bool, JavaScriptPlugin

### Community 33 - "ig.js"
Cohesion: 0.36
Nodes (12): cottonFindTitleFromNode(), cottonHandleHtml(), cottonHandleHttpResponseText(), cottonIsIgEnabled(), cottonLog(), cottonNativeAppSendSingleNode(), cottonSearchAdditionalData(), cottonSearchSharedData() (+4 more)

### Community 34 - "ClosureVoidWrapper"
Cohesion: 0.27
Nodes (10): Hashable, ClosureVoidWrapper, CombinePromiseVoidWrapper, Endpoint, Future, Hasher, Result, Server (+2 more)

### Community 35 - ".makeRxRequest"
Cohesion: 0.57
Nodes (4): B, Endpoint, Server, String

### Community 36 - "LoggerConfiguration"
Cohesion: 0.20
Nodes (7): os, LogBackend, LoggerConfiguration, .backend, .defaultMinimumLevel, .minimumLevel, SystemLogBackend

### Community 37 - "HttpClientTests"
Cohesion: 0.14
Nodes (10): CottonPlugins, CssParser, MockedGoodEndpoint, CSSBackgroundImage, .firstURL, URL, CSSBackgroundImageTests, HttpClientTests (+2 more)

### Community 38 - "CottonLogger"
Cohesion: 0.24
Nodes (7): CottonLogger, Int, String, Any, WKScriptMessage, WKScriptMessage, .mainPosterURL

### Community 39 - "BaseJSHandler"
Cohesion: 0.43
Nodes (4): BaseJSHandler, Any, Bool, BasePluginContentDelegate

### Community 40 - "AlamofireReachabilityAdaptee"
Cohesion: 0.25
Nodes (6): NetworkReachabilityManager, AlamofireReachabilityAdaptee, Bool, DispatchQueue, Listener, Server

### Community 41 - ".makeRequest"
Cohesion: 0.56
Nodes (5): B, Endpoint, Server, String, T

### Community 42 - "WKUserContentController"
Cohesion: 0.36
Nodes (5): Bool, String, WKScriptMessageHandler, WKUserScript, WKUserContentController

### Community 43 - "JSPluginsBuilder"
Cohesion: 0.33
Nodes (3): Program, JSPluginsBuilder, JSPluginsSource

### Community 44 - "CottonRestKit/Extensions/HttpKotlinTypes+Extensions.swift"
Cohesion: 0.15
Nodes (11): Array, .kotlinArray, HTTPRequestInfo, .urlRequest, KotlinArray, .empty, Set, .dictionary (+3 more)

### Community 45 - "Combine+Extensions.swift"
Cohesion: 0.27
Nodes (6): DeferredPublisher, Failure, Output, Combine.Deferred, Combine.Future, Future

### Community 46 - "URL"
Cohesion: 0.33
Nodes (5): HostProducer, ResolvedURLProducer, String, URL, .rxHttpHost

### Community 47 - "AutoMockable.swift"
Cohesion: 0.33
Nodes (5): AutoHashable, AutoMockable, ProcessInfo, .unitTesting, Bool

### Community 48 - "GoogleDNSEndpointError"
Cohesion: 0.17
Nodes (10): LocalizedError, GoogleDNSEndpointError, dnsStatusError, emptyAnswers, .errorDescription, recordTypeParsing, Int32, String (+2 more)

### Community 49 - "Parser"
Cohesion: 0.33
Nodes (3): Parser, .current, .next

### Community 50 - ".init"
Cohesion: 0.40
Nodes (4): Reachability, Encoder, Server, TimeInterval

### Community 52 - ".makeRequestProducer"
Cohesion: 0.23
Nodes (10): RxVoidProducer, RxVoidSubscriber, B, Endpoint, RX, RxProducer, RxSubscriber, Server (+2 more)

### Community 53 - ".accept"
Cohesion: 0.40
Nodes (3): Bool, WKScriptMessageHandler, JavaScriptPluginVisitor

### Community 54 - "GoogleDNSOverJSONResponse"
Cohesion: 0.21
Nodes (12): Answer, CodingKeys, answer, ipAddress, name, status, type, GoogleDNSOverJSONResponse (+4 more)

### Community 55 - "README.md"
Cohesion: 0.50
Nodes (3): Initial setup was, Intallation, JavaScript info

### Community 56 - "GDNSRequestParams"
Cohesion: 0.22
Nodes (8): GSearchEndpoint, Endpoint, GDNSRequestParams, .urlQueryItems, Bool, DomainName, String, URLQueryItem

### Community 60 - "HashType"
Cohesion: 0.67
Nodes (3): HashType, id, unrestricted

### Community 61 - "NumberType"
Cohesion: 0.67
Nodes (3): NumberType, integer, number

### Community 62 - "MessageKey"
Cohesion: 0.22
Nodes (9): MessageKey, DOMVideoTags, html, log, MessageKey, log, singleVideoNode, videoNodes (+1 more)

### Community 67 - ".makeRequestFuture"
Cohesion: 0.25
Nodes (7): B, Endpoint, ResponseFuture, Server, String, T, Subscriber

### Community 69 - ".init"
Cohesion: 0.50
Nodes (3): Client, HttpKitRxSubscriber, HttpKitSubscriber

### Community 70 - "BasePlugin"
Cohesion: 0.83
Nodes (3): BasePlugin, Bool, String

### Community 71 - "JavaScriptPlugin.swift"
Cohesion: 0.50
Nodes (3): PluginHandlerDelegateType, base, instagram

## Knowledge Gaps
- **263 isolated node(s):** `PackageDescription`, `String`, `AutoMockable`, `AutoHashable`, `.unitTesting` (+258 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 476 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **5 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `HttpError` connect `HttpError` to `RxObserverVoidWrapper`, `ResponseHandlingApi`, `ClosureVoidWrapper`, `HttpClientTests`, `DnsError`, `.newSend`, `.resolvedDomainName`, `Foundation`, `GoogleDNSEndpointError`, `AlamofireHTTPAdaptee`, `ClosureWrapper`, `ResponseVoidHandlingApi`, `LogCategory`?**
  _High betweenness centrality (0.185) - this node is a cross-community bridge._
- **Why does `RestClient` connect `RestClient` to `.makeRequestFuture`, `.makeAuthorizedRequestProducer`, `ResponseType`, `.makeRxRequest`, `HttpClientTests`, `CottonBase`, `.makeRequest`, `.resolvedDomainName`, `Foundation`, `Sendable`, `.makeRequestProducer`, `AnyObject`?**
  _High betweenness centrality (0.174) - this node is a cross-community bridge._
- **Why does `CottonBase` connect `CottonBase` to `RxObserverVoidWrapper`, `DnsError`, `Foundation`, `Downloadable.swift`, `Sendable`, `RequestInterfaces.swift`, `InstagramVideoNode`, `RestClient`, `MockedReachabilityAdaptee`, `ResponseVoidHandlingApi`, `AnyObject`, `HandlablePlugin`, `WKUserContentController`, `CottonRestKit/Extensions/HttpKotlinTypes+Extensions.swift`, `.accept`, `GoogleDNSOverJSONResponse`, `GDNSRequestParams`, `RxObserverWrapper.swift`, `JavaScriptPlugin.swift`?**
  _High betweenness centrality (0.174) - this node is a cross-community bridge._
- **What connects `PackageDescription`, `String`, `AutoMockable` to the rest of the system?**
  _263 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `RxObserverVoidWrapper` be split into smaller, more focused modules?**
  _Cohesion score 0.0647342995169082 - nodes in this community are weakly interconnected._
- **Should `ResponseHandlingApi` be split into smaller, more focused modules?**
  _Cohesion score 0.05795918367346939 - nodes in this community are weakly interconnected._
- **Should `DownloadError` be split into smaller, more focused modules?**
  _Cohesion score 0.125 - nodes in this community are weakly interconnected._