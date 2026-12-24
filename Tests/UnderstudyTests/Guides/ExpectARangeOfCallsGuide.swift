//
//  ExpectARangeOfCallsGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The examples of the "Expect a range of calls" guide, as the guide shows them.
@Suite("Guide: expect a range of calls")
struct ExpectARangeOfCallsGuide {
    private let analytics: GalleryAnalyticsSpy
    private let gallery: PhotoGallery
    private let payment: DebuggedPayment

    init() {
        analytics = GalleryAnalyticsSpy()
        gallery = PhotoGallery(analytics: analytics)
        payment = DebuggedPayment(analytics: analytics)
    }

    @Test("Browsing opens the gallery at least once, views one to five photos and closes it at most once")
    func browsingTracksARangeOfEvents() {
        analytics.trackSpy.expect("opened", times: 1...)
        analytics.trackSpy.expect(times: 1...5) { event in
            event.hasPrefix("view")
        }
        analytics.trackSpy.expect("closed", times: ...1)

        gallery.browse()

        analytics.trackSpy.verify()
    }

    @Test("Paying sends one payment event, whatever debug events come with it")
    func payingAllowsDebugEvents() {
        analytics.trackSpy.expect("paid")
        analytics.trackSpy.expect(times: 0...) { event in
            event.hasPrefix("debug")
        }

        payment.confirm()

        analytics.trackSpy.verify()
    }
}

/// Where the gallery sends the events it tracks.
///
/// Requirements:
/// - `Sendable`, so the suite can keep its spy.
@GenerateSpies
private protocol GalleryAnalytics: Sendable {
    func track(_ event: String)
}

/// A gallery that opens, shows three photos, and closes.
private struct PhotoGallery {
    let analytics: any GalleryAnalytics

    func browse() {
        analytics.track("opened")
        for photo in 1...3 {
            analytics.track("view photo \(photo)")
        }
        analytics.track("closed")
    }
}

/// A payment that tracks how it went, with debug events around it.
private struct DebuggedPayment {
    let analytics: any GalleryAnalytics

    func confirm() {
        analytics.track("debug: confirming")
        analytics.track("paid")
        analytics.track("debug: confirmed")
    }
}
