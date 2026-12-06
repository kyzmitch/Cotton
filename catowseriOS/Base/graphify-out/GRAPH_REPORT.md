# Graph Report - Base  (2026-12-06)

## Corpus Check
- 107 files · ~34,285 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1060 nodes · 1840 edges · 78 communities (68 shown, 5 thin omitted)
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
- .makeRequestFuture
- ResponseType
- Token
- DnsError
- CottonPluginError
- CottonRestKit
- HttpError
- .resolvedDomainName
- DnsRR
- CottonLogs
- Downloadable.swift
- JavaScriptEvaluateble
- AutoMockable
- Scanner
- ComponentValue
- LogCategory
- InstagramVideoNode
- CapturingLogBackend
- CottonBase
- Character
- LogLevel
- RestClient
- ClosureWrapper
- HttpClientTests
- ResponseVoidHandlingApi
- LogCategory
- NetworkReachabilityAdapter
- package.json
- HandlablePlugin
- ig.js
- ClosureVoidWrapper
- .makeRxRequest
- LoggerConfiguration
- CSSBackgroundImage
- CottonLogger
- BaseJSHandler
- AlamofireReachabilityAdaptee
- .makeRequest
- WKUserContentController
- Foundation
- CottonRestKit/Extensions/HttpKotlinTypes+Extensions.swift
- .failure
- URL
- AutoMockable.swift
- GoogleDNSEndpointError
- Parser
- .init
- BaseTests.swift
- .makeRequestProducer
- Sendable
- GoogleDNSOverJSONResponse
- README.md
- GDNSRequestParams
- Package.swift
- .init
- HashType
- NumberType
- MessageKey
- MockedHTTPAdapteeWithFail
- Signal.Observer
- AnyObject
- BasePlugin
- NetworkReachabilityStatus
- DummyRxType
- .transferToRxState
- .encodeRequest
- Combine+Extensions.swift
- Category
- InstagramContentPlugin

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

## Communities (78 total, 5 thin omitted)

### Community 0 - "InstagramHandler"
Cohesion: 0.21
Nodes (10): InstagramHandler, MessageKey, log, singleVideoNode, videoNodes, WKScriptMessage, InstagramContentDelegate, PluginHandlerDelegateType (+2 more)

### Community 1 - "RxObserverVoidWrapper"
Cohesion: 0.17
Nodes (16): RR, Lifetime, RxObserverVoidWrapper, .lifetime, .observer, RxObserverWrapper, .lifetime, .observer (+8 more)

### Community 2 - "ResponseHandlingApi"
Cohesion: 0.06
Nodes (41): ResponseApi, AlamofireHTTPAdaptee, Endpoint, Future, Int, Response, Result, RxFreeDummy (+33 more)

### Community 3 - "DownloadError"
Cohesion: 0.12
Nodes (15): DownloadError, .errorDescription, failedCreateFileProviderFolder, failedExcludeFromBackup, networkError, noAppGroupDirectory, noContentLengthHeader, noCorrectDownloadDestination (+7 more)

### Community 4 - ".makeRequestFuture"
Cohesion: 0.15
Nodes (18): RxSub, B, Endpoint, ResponseFuture, RX, RxProducer, RxSubscriber, Server (+10 more)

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

### Community 9 - "CottonRestKit"
Cohesion: 0.18
Nodes (4): Alamofire, CottonReactiveRestKit, CottonRestKit, ReactiveSwift

### Community 10 - "HttpError"
Cohesion: 0.08
Nodes (25): HttpError, emptyQueryParam, failedConstructRequestParameters, failedEncodeEncodable, failedKotlinRequestConstruct, httpFailure, invalidDomainName, invalidURL (+17 more)

### Community 11 - ".resolvedDomainName"
Cohesion: 0.16
Nodes (10): GDNSJsonClientRxSubscriber, GDNSJsonClientSubscriber, GDNSjsonEndpoint, GDNSjsonProducer, GDNSjsonPublisher, Endpoint, AnyPublisher, ResolvedURLProducer (+2 more)

### Community 12 - "DnsRR"
Cohesion: 0.24
Nodes (9): RawRepresentable, DNSRecordType, addressRecord, canonicalName, .knownCase, DnsRR, String, UInt32 (+1 more)

### Community 13 - "CottonLogs"
Cohesion: 0.13
Nodes (9): CottonLogs, String, HTMLContentMessage, Decoder, URL, Document, .documentTitle, String (+1 more)

### Community 14 - "Downloadable.swift"
Cohesion: 0.13
Nodes (18): CryptoKit, DownloadRequest, FileDownloadProducer, Progress, RemoteFileInfoProducer, download(), Downloadable, .excludeFromBackup (+10 more)

### Community 15 - "JavaScriptEvaluateble"
Cohesion: 0.18
Nodes (12): SecTrust, SignalProducer, DefaultTrustEvaluator, Self, String, JavaScriptEvaluateble, Any, AnyPublisher (+4 more)

### Community 16 - "AutoMockable"
Cohesion: 0.36
Nodes (6): AutoMockable, JSONEncoding, JSONRequestEncodable, URLRequest, URLRequestCreatable, RestInterface

### Community 17 - "Scanner"
Cohesion: 0.23
Nodes (7): Scanner, .currentText, .isAtEnd, .peek1, .peek2, .peek3, String

### Community 18 - "ComponentValue"
Cohesion: 0.23
Nodes (15): AtRule, ComponentValue, function, preservedToken, simpleBlock, Declaration, Function, QualifiedRule (+7 more)

### Community 19 - "LogCategory"
Cohesion: 0.12
Nodes (15): LogCategory, coordinator, custom, downloads, featureFlags, general, networking, .osLogCategory (+7 more)

### Community 20 - "InstagramVideoNode"
Cohesion: 0.06
Nodes (38): CGSize, CodingKey, Decodable, Element, Data, CottonDummyDecodable, CodingKeys, hostname (+30 more)

### Community 21 - "CapturingLogBackend"
Cohesion: 0.25
Nodes (8): CottonLoggerKit, T, CapturingLogBackend, CottonLoggerKitTests, messageWithSideEffect(), Record, Int, String

### Community 22 - "CottonBase"
Cohesion: 0.15
Nodes (5): Combine, CottonBase, Network, HTTPRxVoidAdapter, String

### Community 23 - "Character"
Cohesion: 0.13
Nodes (14): Character, .isDigit, .isHexDigit, .isLetter, .isLowercase, .isMaximumAllowed, .isName, .isNameStart (+6 more)

### Community 24 - "LogLevel"
Cohesion: 0.14
Nodes (13): Comparable, Int, OSLog, OSLogType, LogLevel, debug, error, fault (+5 more)

### Community 25 - "RestClient"
Cohesion: 0.16
Nodes (9): E, String, URL, RestClient, Encoder, R, S, Server (+1 more)

### Community 26 - "ClosureWrapper"
Cohesion: 0.31
Nodes (9): ClosureWrapper, CombinePromiseWrapper, Endpoint, Future, Hasher, Response, Result, Server (+1 more)

### Community 27 - "HttpClientTests"
Cohesion: 0.12
Nodes (11): MockedGoodEndpoint, HttpClientTests, MockedGoodJSONEncoding, Any, String, URLRequest, MockedReachabilityAdaptee, Bool (+3 more)

### Community 28 - "ResponseVoidHandlingApi"
Cohesion: 0.08
Nodes (26): AlamofireHTTPRxVoidAdaptee, Endpoint, Future, Int, ObserverWrapper, Result, Server, URLRequest (+18 more)

### Community 29 - "LogCategory"
Cohesion: 0.11
Nodes (18): Equatable, LogCategorizing, LogCategory, coordinator, custom, downloads, featureFlags, general (+10 more)

### Community 31 - "package.json"
Cohesion: 0.15
Nodes (12): eslint, author, description, devDependencies, eslint, license, main, name (+4 more)

### Community 32 - "HandlablePlugin"
Cohesion: 0.22
Nodes (9): Program, JSPluginsBuilder, .jsProgram, HandlablePlugin, JSPluginsProgram, WKScriptMessageHandler, JSPluginsProgramImpl, Bool (+1 more)

### Community 33 - "ig.js"
Cohesion: 0.36
Nodes (12): cottonFindTitleFromNode(), cottonHandleHtml(), cottonHandleHttpResponseText(), cottonIsIgEnabled(), cottonLog(), cottonNativeAppSendSingleNode(), cottonSearchAdditionalData(), cottonSearchSharedData() (+4 more)

### Community 34 - "ClosureVoidWrapper"
Cohesion: 0.25
Nodes (11): Hashable, ClosureVoidWrapper, CombinePromiseVoidWrapper, Endpoint, Future, Hasher, Result, Server (+3 more)

### Community 35 - ".makeRxRequest"
Cohesion: 0.57
Nodes (4): B, Endpoint, Server, String

### Community 36 - "LoggerConfiguration"
Cohesion: 0.20
Nodes (7): os, LogBackend, LoggerConfiguration, .backend, .defaultMinimumLevel, .minimumLevel, SystemLogBackend

### Community 37 - "CSSBackgroundImage"
Cohesion: 0.18
Nodes (8): CottonPlugins, CssParser, CSSBackgroundImage, .firstURL, URL, CSSBackgroundImageTests, XCTest, XCTestCase

### Community 38 - "CottonLogger"
Cohesion: 0.28
Nodes (6): CottonLogger, Int, String, Any, WKScriptMessage, .mainPosterURL

### Community 39 - "BaseJSHandler"
Cohesion: 0.27
Nodes (7): NSObject, BaseJSHandler, Any, Bool, Self, BasePluginContentDelegate, WKScriptMessageHandler

### Community 40 - "AlamofireReachabilityAdaptee"
Cohesion: 0.25
Nodes (6): NetworkReachabilityManager, AlamofireReachabilityAdaptee, Bool, DispatchQueue, Listener, Server

### Community 41 - ".makeRequest"
Cohesion: 0.56
Nodes (5): B, Endpoint, Server, String, T

### Community 42 - "WKUserContentController"
Cohesion: 0.21
Nodes (8): Bool, WKScriptMessageHandler, JavaScriptPluginVisitor, Bool, String, WKScriptMessageHandler, WKUserScript, WKUserContentController

### Community 43 - "Foundation"
Cohesion: 0.23
Nodes (4): Foundation, Security, String, WebKit

### Community 44 - "CottonRestKit/Extensions/HttpKotlinTypes+Extensions.swift"
Cohesion: 0.15
Nodes (11): Array, .kotlinArray, HTTPRequestInfo, .urlRequest, KotlinArray, .empty, Set, .dictionary (+3 more)

### Community 45 - ".failure"
Cohesion: 0.53
Nodes (4): Failure, Output, Combine.Future, Future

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

### Community 53 - "Sendable"
Cohesion: 0.14
Nodes (10): Sendable, ServerDescription, CottonBase.ServerDescription, DuckDuckGoServer, GoogleDnsServer, GoogleServer, CottonBase.Host, CottonBase.ServerDescription (+2 more)

### Community 54 - "GoogleDNSOverJSONResponse"
Cohesion: 0.21
Nodes (12): Answer, CodingKeys, answer, ipAddress, name, status, type, GoogleDNSOverJSONResponse (+4 more)

### Community 55 - "README.md"
Cohesion: 0.50
Nodes (3): Initial setup was, Intallation, JavaScript info

### Community 56 - "GDNSRequestParams"
Cohesion: 0.24
Nodes (8): GSearchEndpoint, Endpoint, GDNSRequestParams, .urlQueryItems, Bool, DomainName, String, URLQueryItem

### Community 60 - "HashType"
Cohesion: 0.67
Nodes (3): HashType, id, unrestricted

### Community 61 - "NumberType"
Cohesion: 0.67
Nodes (3): NumberType, integer, number

### Community 62 - "MessageKey"
Cohesion: 0.40
Nodes (5): MessageKey, DOMVideoTags, html, log, String

### Community 67 - "MockedHTTPAdapteeWithFail"
Cohesion: 0.22
Nodes (10): MockedHTTPAdapteeWithFail, Endpoint, Future, Int, ObserverWrapper, Response, Result, Server (+2 more)

### Community 68 - "Signal.Observer"
Cohesion: 0.18
Nodes (7): Signal.Observer, Response, DummyRxObserver, Response, RxAnyObserver, RxAnyVoidObserver, Value

### Community 69 - "AnyObject"
Cohesion: 0.25
Nodes (6): AnyObject, Client, HttpKitRxSubscriber, HttpKitSubscriber, RestClientContext, JSPluginsSource

### Community 70 - "BasePlugin"
Cohesion: 0.83
Nodes (3): BasePlugin, Bool, String

### Community 71 - "NetworkReachabilityStatus"
Cohesion: 0.15
Nodes (13): Alamofire.NetworkReachabilityManager.NetworkReachabilityStatus, Alamofire.NetworkReachabilityManager.NetworkReachabilityStatus.ConnectionType, .httpKitValue, .httpKitValue, ConnectionType, cellular, ethernetOrWiFi, NetworkReachabilityStatus (+5 more)

### Community 72 - "DummyRxType"
Cohesion: 0.18
Nodes (10): DummyRxLifetime, DummyRxType, .endpoint, .lifetime, .observer, Endpoint, Hasher, RX (+2 more)

### Community 73 - ".transferToRxState"
Cohesion: 0.32
Nodes (6): HTTPRxAdapter, Endpoint, Response, Server, Signal, Void

### Community 74 - ".encodeRequest"
Cohesion: 0.50
Nodes (3): Any, String, URLRequest

### Community 76 - "Category"
Cohesion: 0.50
Nodes (3): Category, descriptor, property

### Community 77 - "InstagramContentPlugin"
Cohesion: 0.83
Nodes (3): InstagramContentPlugin, Bool, String

## Knowledge Gaps
- **263 isolated node(s):** `PackageDescription`, `String`, `AutoMockable`, `AutoHashable`, `.unitTesting` (+258 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 476 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **5 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `CottonBase` connect `CottonBase` to `HandlablePlugin`, `RxObserverVoidWrapper`, `DnsError`, `DummyRxType`, `CottonRestKit`, `WKUserContentController`, `Foundation`, `CottonRestKit/Extensions/HttpKotlinTypes+Extensions.swift`, `CottonLogs`, `Downloadable.swift`, `JavaScriptEvaluateble`, `AutoMockable`, `Sendable`, `RestClient`, `NetworkReachabilityAdapter`?**
  _High betweenness centrality (0.191) - this node is a cross-community bridge._
- **Why does `HttpError` connect `HttpError` to `RxObserverVoidWrapper`, `ResponseHandlingApi`, `ClosureVoidWrapper`, `Signal.Observer`, `MockedHTTPAdapteeWithFail`, `DnsError`, `.transferToRxState`, `.resolvedDomainName`, `GoogleDNSEndpointError`, `CottonBase`, `ClosureWrapper`, `HttpClientTests`, `ResponseVoidHandlingApi`, `LogCategory`?**
  _High betweenness centrality (0.190) - this node is a cross-community bridge._
- **Why does `Foundation` connect `Foundation` to `DownloadError`, `LoggerConfiguration`, `CSSBackgroundImage`, `ResponseType`, `CottonPluginError`, `CottonRestKit`, `Combine+Extensions.swift`, `DnsRR`, `CottonLogs`, `Downloadable.swift`, `AutoMockable.swift`, `GoogleDNSEndpointError`, `AutoMockable`, `InstagramVideoNode`, `CapturingLogBackend`, `CottonBase`?**
  _High betweenness centrality (0.176) - this node is a cross-community bridge._
- **What connects `PackageDescription`, `String`, `AutoMockable` to the rest of the system?**
  _263 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `ResponseHandlingApi` be split into smaller, more focused modules?**
  _Cohesion score 0.05805515239477504 - nodes in this community are weakly interconnected._
- **Should `DownloadError` be split into smaller, more focused modules?**
  _Cohesion score 0.125 - nodes in this community are weakly interconnected._
- **Should `.makeRequestFuture` be split into smaller, more focused modules?**
  _Cohesion score 0.14666666666666667 - nodes in this community are weakly interconnected._