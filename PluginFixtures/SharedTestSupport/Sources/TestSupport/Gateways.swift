//
//  Gateways.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Domain

/// A gateway spy that answers every charge with `receipt`, shared by the test targets.
public func approvingGateway(receipt: String) -> PaymentGatewaySpy {
    PaymentGatewaySpy(charge: receipt)
}
