//
//  LedgerEntries.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// What a ``Ledger`` keeps for a spy: its answers, its answers by argument, its expectations,
/// and what recording one call gives.
extension Ledger {
    /// How the ledger answers a call.
    enum Answer {
        /// The same value for every call.
        case value(Output)
        /// A value worked out from each call's input.
        case computed(@Sendable (Input) -> Output)
        /// A value worked out from each call's input, which it may also change: the call then
        /// writes the changed input back to its caller's `inout` argument.
        case changing(@Sendable (inout Input) -> Output)
        /// A value worked out by an async closure, which only an async call can wait for. It is
        /// called from the caller's isolation, with an input that is `Sendable`. A call that can't
        /// wait gets `instead`, which stops the test.
        case awaited(@Sendable (isolated (any Actor)?, Input) async -> Output, instead: @Sendable (Input) -> Output)
        /// None: the double passes the call on to the working fake it stands in front of. A double
        /// that asks for an answer all the same gets `instead`, which stops the test.
        case forwarded(instead: @Sendable (Input) -> Output)
    }

    /// What a call gets when no rule and no queued answer takes it.
    enum StandingAnswer {
        /// The answer the test scripted, or the spy started with.
        case scripted(Answer)
        /// A new stream for each call, made as the call is recorded, so its feed is there as soon
        /// as the test sees the call.
        case fed(() -> Output)

        /// The answer as a closure, when it is a value or a closure that runs at once, and `nil`
        /// when a call has more to do: change its input, wait, be passed on or get a stream.
        var output: ((Input) -> Output)? {
            switch self {
            case .scripted(.value(let output)):
                return { _ in output }
            case .scripted(.computed(let compute)):
                return compute
            case .scripted(.changing), .scripted(.awaited), .scripted(.forwarded), .fed:
                return nil
            }
        }

        /// The answer for one call, with a new stream made when the call gets one.
        func answerForNextCall() -> Answer {
            switch self {
            case .scripted(let answer):
                answer
            case .fed(let makeStream):
                .value(makeStream())
            }
        }
    }

    /// An answer for the calls a test names: the calls it matches, and what they get.
    struct Rule {
        /// Whether the rule answers a call. A test's own closure comes in `@Sendable`; the equality
        /// check captures only the scripted input, which is `Sendable` whenever the spy is.
        let matches: (Input) -> Bool
        /// What a call the rule matches gets.
        let answer: Output
    }

    /// One expectation: the calls it matches, how many it wants, how a report names them, and
    /// where the test set it.
    struct Expectation {
        /// Whether a call matches. A test's own closure comes in `@Sendable`; the equality check
        /// captures only the expected input, which is `Sendable` whenever the spy is.
        let matches: (Input) -> Bool
        /// How many matching calls it wants: an exact number, or a range.
        let count: CallCount
        /// How a report names the calls it matches.
        let description: String
        /// The `expect` call, where `.verifiesMocks` reports it when it isn't met.
        let site: ExpectationSite?
    }

    /// What recording one call gives: its answer, the watchers to run, and the hold the test set
    /// for it, if any.
    struct RecordedCall {
        /// The answer the call gets.
        let answer: Answer
        /// The watchers to run, outside the lock.
        let watching: [(Input) -> Void]
        /// The hold the test set for this call, for an async call.
        let hold: Hold?

        /// Whether the call waits for its answer: the test held it, or its answer awaits.
        var waits: Bool {
            guard case .awaited = answer else {
                return hold != nil
            }
            return true
        }
    }
}
