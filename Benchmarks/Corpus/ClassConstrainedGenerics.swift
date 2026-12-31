//
//  ClassConstrainedGenerics.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Understudy

/// A class a generic parameter is constrained to.
class Screen { }

/// Generic parameters held to a class, by inheritance and by `AnyObject`.
@GenerateSpies
protocol Router {
    func show<Destination: Screen>(_ destination: Destination) -> Destination
    func watch<Observer: AnyObject>(_ observer: Observer)
}
