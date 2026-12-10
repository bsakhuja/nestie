import Foundation
import Testing
@testable import NestieCore

@Suite("AppMode")
struct AppModeTests {
    @Test func pregnancyShowsPrenatalFeaturesOnly() {
        let shown = Feature.allCases.filter { AppMode.pregnancy.includes($0) }
        #expect(Set(shown) == [.contractions, .bloodPressure, .appointments, .symptoms])
    }

    @Test func afterBirthShowsPostnatalFeaturesOnly() {
        let shown = Feature.allCases.filter { AppMode.afterBirth.includes($0) }
        #expect(Set(shown) == [.feed, .diapers, .sleep, .milestones, .appointments])
    }

    @Test func bothShowsEverything() {
        for feature in Feature.allCases {
            #expect(AppMode.both.includes(feature))
        }
    }

    @Test func bothIsSupersetOfEachMode() {
        for mode in [AppMode.pregnancy, .afterBirth] {
            for feature in Feature.allCases where mode.includes(feature) {
                #expect(AppMode.both.includes(feature))
            }
        }
    }

    @Test func everyFeatureBelongsToAtLeastOneSingleMode() {
        for feature in Feature.allCases {
            #expect(AppMode.pregnancy.includes(feature) || AppMode.afterBirth.includes(feature))
        }
    }

    @Test func defaultKeepsTheShippedContractionTimerVisible() {
        #expect(AppMode.default.includes(.contractions))
    }

    @Test func persistedRawValuesAreStable() {
        #expect(AppMode.pregnancy.rawValue == "pregnancy")
        #expect(AppMode.afterBirth.rawValue == "afterBirth")
        #expect(AppMode.both.rawValue == "both")
        #expect(AppMode(rawValue: "garbage") == nil)
    }
}
