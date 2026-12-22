//
//  CallWindow.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// How long, in seconds of real time, a test waits for a call it expects. It is long because a
/// busy runner can hold up the whole suite for most of a minute; a wait ends as soon as the call
/// comes, so only a test that fails takes this long. A wait for a call that must not come keeps a
/// short time of its own.
let callWindow = 60.0
