//
//  iOS15Compat.swift
//  Reloc
//
//  Deployment-target compatibility layer for the iOS 15 build.
//  Every shim keeps the original iOS 16+ behaviour when the system supports it
//  and degrades gracefully on iOS 15 instead of failing to compile or launch.
//

import SwiftUI

// MARK: - Navigation container

/// `NavigationStack` is iOS 16+. On iOS 15 this falls back to `NavigationView`
/// with the stack style, so sheet + form layouts behave identically.
struct CompatNavigationStack<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    content
                }
            } else {
                NavigationView {
                    content
                }
                .navigationViewStyle(.stack)
            }
        }
    }
}

// MARK: - Sheet detents

extension View {
    /// `presentationDetents` and `presentationDragIndicator` are iOS 16+.
    /// On iOS 15 the sheet simply presents full height.
    @ViewBuilder
    func rlSheet(fractions: [Double], dragIndicator: Bool = true) -> some View {
        if #available(iOS 16.0, *) {
            self
                .presentationDetents(Set(fractions.map { PresentationDetent.fraction($0) }))
                .presentationDragIndicator(dragIndicator ? .visible : .automatic)
        } else {
            self
        }
    }
}

// MARK: - Fit-or-scroll container

/// `ViewThatFits` is iOS 16+. On iOS 15 the content is always wrapped in a
/// `ScrollView`, which is the graceful equivalent for the search dropdown.
struct CompatFitOrScroll<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                ViewThatFits(in: .vertical) {
                    content
                    ScrollView {
                        content
                    }
                }
            } else {
                ScrollView {
                    content
                }
            }
        }
    }
}

// MARK: - App Intents shim

/// `RelocAppIntents.swift` is excluded from the iOS 15 build: App Intents is an
/// iOS 16 framework and a strong link would fail dyld on iOS 15 devices.
/// This stub keeps the shared call sites in `RelocViewModel` and `RelocApp`
/// compiling without pulling the framework in.
enum RelocAppShortcuts {
    static func updateAppShortcutParameters() {}
}
