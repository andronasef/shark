import Foundation
import Testing
@testable import Shark

@MainActor
struct PaneLayoutTests {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let tmp = FileManager.default.temporaryDirectory

    @Test func splittingRightTwiceMakesOneRowOfThree() {
        let tab = WorkspaceTab(initialURL: home)
        let first = tab.primaryPane
        let second = tab.split(axis: .horizontal)
        let third = tab.split(axis: .horizontal)
        #expect(tab.panes.map(ObjectIdentifier.init) == [first, second, third].map(ObjectIdentifier.init))
        #expect(tab.layout.shape == .split(.horizontal, [.pane(0), .pane(1), .pane(2)]))
        #expect(tab.activeNavigationState === third)
        #expect(third.currentURL.standardizedFileURL == home.standardizedFileURL)
    }

    @Test func splittingDownNestsAColumnInTheRow() {
        let tab = WorkspaceTab(initialURL: home)
        tab.split(axis: .horizontal)
        tab.activeNavigationState = tab.primaryPane
        tab.split(axis: .vertical)
        #expect(tab.layout.shape == .split(.horizontal, [.split(.vertical, [.pane(0), .pane(1)]), .pane(2)]))
    }

    @Test func closingCollapsesAndMovesFocusToThePaneBefore() {
        let tab = WorkspaceTab(initialURL: home)
        let second = tab.split(axis: .horizontal)
        let third = tab.split(second, axis: .vertical)
        tab.close(third)
        #expect(tab.layout.shape == .split(.horizontal, [.pane(0), .pane(1)]))
        #expect(tab.activeNavigationState === second)
        tab.close(tab.primaryPane)
        #expect(!tab.isSplit && tab.primaryPane === second)
        tab.close() // the last pane stays
        #expect(tab.panes.count == 1)
    }

    @Test func nextPaneWrapsAround() {
        let tab = WorkspaceTab(initialURL: home)
        tab.split(axis: .horizontal)
        tab.split(axis: .vertical)
        let order = tab.panes
        tab.toggleActivePane()
        #expect(tab.activeNavigationState === order[0])
        tab.toggleActivePane()
        #expect(tab.activeNavigationState === order[1])
    }

    @Test func aLayoutOfFourSurvivesASessionRoundTrip() throws {
        let workspace = WorkspaceState(initialURL: home)
        let tab = workspace.activeTab
        tab.split(axis: .horizontal).navigateTo(tmp)
        tab.split(axis: .vertical)
        tab.activeNavigationState = tab.primaryPane
        tab.split(axis: .vertical)
        let shape = tab.layout.shape
        let data = try JSONEncoder().encode(workspace.snapshot())
        let restored = WorkspaceState(snapshot: try JSONDecoder().decode(WorkspaceSnapshot.self, from: data)).activeTab
        #expect(restored.layout.shape == shape)
        #expect(restored.panes.count == 4)
        #expect(restored.panes[2].currentURL.standardizedFileURL == tmp.standardizedFileURL)
        #expect(restored.activeNavigationState === restored.panes[1])
    }

    @Test func anOlderSessionWithoutALayoutStillSplits() throws {
        let workspace = WorkspaceState(initialURL: home)
        workspace.toggleSplit()
        var snapshot = workspace.snapshot()
        snapshot.tabs[0].layout = nil
        snapshot.tabs[0].panes = nil
        snapshot.tabs[0].activeIndex = nil
        let restored = WorkspaceState(snapshot: snapshot).activeTab
        #expect(restored.isSplit && restored.panes.count == 2)
    }

    @Test func f3AfterClosingTheFirstPaneOpensAFreshPane() {
        let tab = WorkspaceTab(initialURL: home)
        tab.toggleSplit()
        tab.close(tab.primaryPane)
        let left = tab.primaryPane
        tab.toggleSplit()
        #expect(tab.panes.count == 2)
        #expect(Set(tab.panes.map(ObjectIdentifier.init)).count == 2)
        #expect(tab.activeNavigationState === left)
        tab.close(tab.panes[1])
        #expect(tab.panes.count == 1)
    }

    @Test func theHiddenSecondPaneNeverBecomesActive() {
        let tab = WorkspaceTab(initialURL: home)
        let hidden = tab.secondaryPane
        tab.activePane = .secondary
        #expect(tab.activeNavigationState === tab.primaryPane)
        #expect(!tab.contains(hidden))
    }

    @Test func aTabGroupKeepsEveryPaneAndHowTheyAreSplit() {
        let service = TabGroupService(storageURL: tmp.appendingPathComponent("groups-\(UUID().uuidString).json"))
        let tab = WorkspaceTab(initialURL: home)
        tab.split(axis: .horizontal)
        tab.split(axis: .vertical).navigateTo(tmp)
        let group = service.saveGroup(name: "Three", tabs: [tab])
        let workspace = WorkspaceState()
        service.restore(group: group, into: workspace)
        let restored = workspace.tabs[0]
        #expect(restored.layout.shape == tab.layout.shape)
        #expect(restored.panes[2].currentURL.standardizedFileURL == tmp.standardizedFileURL)
    }

    @Test func aShapeThatDoesNotFitIsRefused() {
        let panes = [NavigationState(initialURL: home), NavigationState(initialURL: home)]
        #expect(PaneLayout(shape: .split(.horizontal, [.pane(0), .pane(5)]), panes: panes) == nil)
        #expect(PaneLayout(shape: .split(.horizontal, [.pane(0), .pane(0)]), panes: panes) == nil)
        #expect(PaneLayout(shape: .pane(0), panes: panes) == nil)
    }
}

@MainActor
struct PanePlanTests {
    let home = FileManager.default.homeDirectoryForCurrentUser

    @Test func aNewSplitSharesTheSpaceEqually() {
        let tab = WorkspaceTab(initialURL: home)
        tab.split(axis: .horizontal)
        tab.split(axis: .vertical)
        let plan = PanePlan(tab.layout, in: CGRect(x: 0, y: 0, width: 900, height: 600), weights: [:])
        let frames = tab.panes.map { plan.frames[ObjectIdentifier($0)]! }
        #expect(frames[0] == CGRect(x: 0, y: 0, width: 450, height: 600))
        #expect(frames[1] == CGRect(x: 450, y: 0, width: 450, height: 300))
        #expect(frames[2] == CGRect(x: 450, y: 300, width: 450, height: 300))
        #expect(plan.dividers.count == 2)
    }

    @Test func draggingADividerStopsAtTheMinimumPaneSize() {
        let tab = WorkspaceTab(initialURL: home)
        tab.split(axis: .horizontal)
        let rect = CGRect(x: 0, y: 0, width: 1000, height: 600)
        let divider = PanePlan(tab.layout, in: rect, weights: [:]).dividers[0]
        let moved = divider.dragged(by: 100)
        let plan = PanePlan(tab.layout, in: rect, weights: [divider.key: moved])
        #expect(plan.frames[ObjectIdentifier(tab.panes[0])]!.width == 600)
        let squeezed = PanePlan(tab.layout, in: rect, weights: [divider.key: divider.dragged(by: 5000)])
        #expect(squeezed.frames[ObjectIdentifier(tab.panes[1])]!.width == 200)
    }
}
