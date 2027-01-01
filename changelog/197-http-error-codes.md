### Changed

- **Breaking:** `OAuthErrorCode` is a struct with static values, as `HTTPMethod` is, so a test can answer with a code another standard defines: `.oauthError(OAuthErrorCode(rawValue: "authorization_pending"))`. `.oauthError(.invalidGrant)` and the like stay as they are. A `switch` over a code needs a `default`, and `init(rawValue:)` no longer gives an optional, so drop the `if let`. A code printed in a string reads as it is sent, `invalid_grant`, where it read `invalidGrant`.
- **Breaking:** `BearerTokenError` is now `BearerErrorCode`, and a struct in the same way. It never was a Swift `Error`. `.unauthorized(.invalidToken)` and the like stay as they are; where the type's name is written out, Xcode offers the new one. A code with no static value is served with status 401.
