//
//  RedirectResponses.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

extension StubResponse {
    /// A redirect the session follows to `location`, a path such as `"/v2/profile"` or a whole
    /// URL, read against the request's URL. The session sends the new request to the same
    /// server, where the route that matches it answers it and records it, so a test reads both
    /// requests, each on its own route.
    ///
    /// ```swift
    /// server.route(.get, "/v1/profile").willReturn(.redirect(to: "/v2/profile", status: 308))
    /// server.route(.get, "/v2/profile").willReturn(try .json(Profile(name: "Ada")))
    /// ```
    ///
    /// The new request is the one a real session sends: 301 and 302 turn a `POST` into a `GET`
    /// with no body, 303 turns any method but `HEAD` into a `GET` with no body, and 307 and 308
    /// keep the method and body. A request turned into a `GET` loses the headers that describe its
    /// body, such as `Content-Type`, and a redirect to another scheme, host or port drops the
    /// `Authorization` and `Cookie` headers, as browsers do. A delegate's
    /// `urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)` is asked
    /// first: one that refuses gets this answer as a plain response, with its status and
    /// `Location`, and one that gives another request has that one sent. A new request no route
    /// matches, such as one to a host the server has no route for, fails as any unmatched request
    /// does and is reported at ``StubServer/verify()``.
    ///
    /// On Apple platforms the session follows it, with its own limit, unless a delegate has that
    /// method. Then, and always on Linux, where Foundation can't follow a redirect a
    /// `URLProtocol` asks for, the stub asks the delegate and follows the redirect as
    /// Foundation's own loader would. A redirect the stub follows differs in two ways: the task's
    /// `currentRequest` stays the first request, and a loop stops after 20 redirects with
    /// `URLError(.httpTooManyRedirects)`. On Linux, the delegate given to an async call such as
    /// `data(for:delegate:)` isn't asked, as Foundation's own loader doesn't ask it for a real
    /// server's redirect either.
    ///
    /// - Parameters:
    ///   - location: Where the session goes next, the response's `Location` header.
    ///   - status: 301, 302, 303, 307 or 308. Any other status, such as 300 or 304, isn't a
    ///     redirect a session follows, so it is served as a plain response, as `.status(_:)` is.
    public static func redirect(to location: String, status: Int = 302) -> Self {
        let noParts: [Data] = [Data()]
        return Self(
            status: status,
            headers: ["Location": location],
            parts: noParts,
            failure: nil,
            stream: nil,
            delay: nil,
            followsRedirect: followedRedirectStatuses.contains(status)
        )
    }
}

/// The statuses a session follows to their `Location`.
let followedRedirectStatuses: Set<Int> = [301, 302, 303, 307, 308]
