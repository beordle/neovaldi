@testable import AVKit
import Foundation
import HostServices
@testable import QuickLook
@testable import SwiftUI
import Testing
import UIKit

private func state(_ what: String = "changed", duration: Double? = 90, size: (Int, Int) = (320, 180), moves: Bool = false) -> [String: Any] {
    ["what": what, "isReady": true, "duration": duration as Any? ?? NSNull(), "width": size.0, "height": size.1, "loaded": [[0, duration ?? 0]], "seekable": [], "isMoving": moves, "isRefused": false]
}
private let film = URL(string: "https://example.com/film.mp4")!
@MainActor @Observable private final class Model {
    var player: AVPlayer?
    var isShown = true
    var looked: URL?
    init(_ player: AVPlayer?) { self.player = player }
}
private struct Film: View {
    let model: Model
    var body: some View { VStack { if model.isShown { VideoPlayer(player: model.player) { Text(verbatim: "over") }.frame(width: 200, height: 300) } } }
}
extension Screen {
    /// What a screen reader names.
    fileprivate var names: [String] { all.compactMap { $0.attributes["accessibilityLabel"] as? String } }
}

extension SystemModules {
    @MainActor @Suite struct PlayerViewTests {
        private func start(time: @escaping () -> Double = { 0 }) -> (FakePage, AVPlayer) {
            let page = FakePage()
            page.known["player.time"] = time
            page.known["player.play"] = { true }
            page.known["player.seek"] = { ["time": 0] }
            return (page, AVPlayer(url: film))
        }
        private func update(_ screen: Screen) async {
            for _ in 0..<5 { try? await Task.sleep(for: .milliseconds(5)); screen.session.update() }
        }

        @Test func aVideoShowsItsPicturesInItsShape() async {
            let (page, player) = start(), model = Model(player)
            let screen = Screen { Film(model: model) }
            #expect(screen.texts.contains("over") && page.asked("player.open").count == 1)
            page.tell("player.open", state())
            await update(screen)
            page.tell("player.pictures", picture: CGImage(_heldByHost: 3, width: 320, height: 180))
            screen.session.update()
            let shown = screen.all.first { $0.name == "ExternalTextureView" }!
            #expect(shown.place.size == CGSize(width: 200, height: 112.5) && shown.place.midY == 200)
            // The picture is not asked for any more when the view goes, and the player is the app's.
            let pictures = page.asked("player.pictures").last!.number
            model.isShown = false
            screen.session.update()
            #expect(page.cancelled.contains(pictures) && !page.cancelled.contains(page.asked("player.open")[0].number))
        }
        @Test func theControlsSayWhatThePlayerDoes() async {
            var time = 0.0
            let (page, player) = start { time }
            let screen = Screen { VideoPlayer(player: player).frame(width: 200, height: 300) }
            #expect(screen.names.contains("播放") && !screen.names.contains("播放位置"))
            page.tell("player.open", state())
            await update(screen)
            #expect(Set(["视频", "播放", "后退 10 秒", "前进 10 秒", "全屏", "静音", "播放位置", "已播放 0:00", "剩余 1:30", "播放速度"]).subtracting(screen.names).isEmpty)
            screen.send("onTap", toNamed: "播放")
            #expect(player.rate == 1)
            page.tell("player.open", state(moves: true))
            await update(screen)
            #expect(screen.names.contains("暂停"))
            screen.send("onTap", toNamed: "静音")
            await update(screen)
            #expect(player.isMuted && screen.names.contains("取消静音"))
            time = 65
            screen.send("onTap", toNamed: "前进 10 秒")
            // Not over the end.
            #expect(page.asked("player.seek").last?.values["time"] as? Double == 10)
            // A touch hides them while it plays, and brings them back.
            screen.send("onTap", toNamed: "视频")
            #expect(!screen.names.contains("暂停") && screen.names.contains("视频"))
            screen.send("onTap", toNamed: "视频")
            #expect(screen.names.contains("暂停"))
            screen.send("onTap", toNamed: "暂停")
            await update(screen)
            #expect(player.rate == 0 && screen.names.contains("播放"))
        }
        @Test func theyFollowAnotherPlayer() async {
            let (page, player) = start(), model = Model(player)
            let screen = Screen { Film(model: model) }
            page.tell("player.open", state())
            await update(screen)
            model.player = nil
            await update(screen)
            #expect(screen.names.contains("没有视频") && !screen.names.contains("播放位置"))
            let other = AVPlayer(url: film)
            model.player = other
            await update(screen)
            page.fail("player.open", "NotSupportedError")
            await update(screen)
            #expect(screen.texts.contains("不能播放") && !screen.names.contains("播放"))
        }
        @Test func theUserLooksForAPlaceWhileItStands() async {
            let (page, player) = start(), state = PlayerState()
            state.follow(player) {} ended: {}
            page.tell("player.open", SystemModuleTests.state(moves: true))
            player.play()
            await soon { state.isPlaying }
            state.scrub(true, nil)
            #expect(player.rate == 0 && state.scrubbed == 0)
            state.scrubbed = 40
            state.scrub(false, 1.5)
            #expect(player.rate == 1.5 && state.scrubbed == nil && page.asked("player.seek").last?.values["time"] as? Double == 40)
            state.leave()
            #expect(player.rate == 1.5)
        }
        @Test func oneOfTwoShowsIt() async {
            let (page, player) = start()
            let screen = Screen { VideoPlayer(player: player) { Text(verbatim: "over") }.frame(width: 200, height: 200) }
            page.tell("player.open", state())
            await update(screen)
            screen.send("onTap", toNamed: "全屏")
            await update(screen)
            #expect(screen.names.contains("关闭") && screen.texts.filter { $0 == "over" }.count == 1)
            screen.send("onTap", toNamed: "关闭")
            await update(screen)
            #expect(!screen.names.contains("关闭") && screen.names.contains("全屏") && screen.texts.filter { $0 == "over" }.count == 1)
        }

        private struct Controller: UIViewControllerRepresentable {
            let make: () -> AVPlayerViewController
            func makeUIViewController(context: Context) -> AVPlayerViewController { make() }
            func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
        }
        @Test func aControllerShowsWhatItsAppAllows() async {
            let (page, player) = start(), controller = AVPlayerViewController(), ofTheApp = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 20))
            ofTheApp.backgroundColor = .red
            controller.player = player
            controller.requiresLinearPlayback = true
            controller.contentOverlayView?.addSubview(ofTheApp)
            let screen = Screen { Controller { controller } }
            page.tell("player.open", state())
            await update(screen)
            #expect(screen.boxes(Color(uiColor: .red)).count == 1 && screen.names.contains("播放") && !screen.names.contains("前进 10 秒") && !screen.names.contains("播放位置") && !screen.names.contains("播放速度"))
            page.tell("player.pictures", picture: CGImage(_heldByHost: 3, width: 320, height: 180))
            #expect(controller.isReadyForDisplay && controller.videoBounds.width == 200 && controller.videoBounds.height == 112.5)
            controller.requiresLinearPlayback = false
            controller.speeds = [AVPlaybackSpeed(rate: 1, localizedName: "one"), AVPlaybackSpeed(rate: 2, localizedName: "two")]
            controller.selectSpeed(controller.speeds[1])
            await update(screen)
            #expect(controller.selectedSpeed === controller.speeds[1] && player.defaultRate == 2 && screen.names.contains("播放位置"))
            controller.showsPlaybackControls = false
            await update(screen)
            #expect(!screen.names.contains("播放") && screen.boxes(Color(uiColor: .red)).count == 1)
        }
    }

    @MainActor @Suite struct QuickLookTests {
        private func files(_ contents: [(String, Data)]) -> [URL] {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return contents.map { name, data in
                try! data.write(to: folder.appendingPathComponent(name))
                return folder.appendingPathComponent(name)
            }
        }
        private func update(_ screen: Screen) { for _ in 0..<4 { screen.settle(); screen.session.update() } }

        @Test func theUserGoesFromFileToFile() {
            let page = FakePage(), model = Model(nil)
            let all = files([("notes.md", Data("one, 二".utf8)), ("old.txt", Data([0xE9])), ("page.html", Data("<p>".utf8)), ("dot.png", onePixel), ("part.gcode2", Data(count: 1500))])
            let screen = Screen { Text(verbatim: "app").quickLookPreview(Bindable(model).looked, in: all) }
            #expect(!screen.names.contains("下一个"))
            model.looked = all[0]
            update(screen)
            #expect(screen.texts.contains("one, 二") && screen.texts.contains("notes") && screen.texts.contains("第 1 个，共 5 个"))
            screen.send("onTap", toNamed: "下一个")
            update(screen)
            #expect(model.looked == all[1] && screen.texts.contains("é"))
            screen.send("onTap", toNamed: "下一个")
            update(screen)
            let shown = page.asked("document.show")[0].values
            #expect(shown["path"] as? String == all[2].path && shown["type"] as? String == "text/html" && (shown["place"] as! [Double])[2] == 200)
            screen.send("onTap", toNamed: "下一个")
            update(screen)
            #expect(page.cancelled.contains(page.asked("document.show")[0].number) && screen.names.contains("dot"))
            model.looked = all[4]
            update(screen)
            #expect(screen.texts.contains("part.gcode2") && screen.texts.contains("这里不能显示这种文件。"))
            screen.send("onTap", to: "完成")
            update(screen)
            #expect(model.looked == nil && !screen.names.contains("上一个"))
        }
        @Test func aFileThatIsNotThereIsSaidTo() {
            _ = FakePage()
            let model = Model(nil), screen = Screen { Text(verbatim: "app").quickLookPreview(Bindable(model).looked) }
            model.looked = URL(fileURLWithPath: "/nothing/here.txt")
            update(screen)
            #expect(screen.texts.contains("找不到此文件。") && screen.texts.contains("here.txt"))
        }
        @Test func aSoundIsPlayedAndLeft() {
            let page = FakePage(), model = Model(nil), all = files([("tone.wav", onePixel)])
            page.known["player.time"] = { 0 }
            let screen = Screen { Text(verbatim: "app").quickLookPreview(Bindable(model).looked) }
            model.looked = all[0]
            update(screen)
            #expect(page.asked("player.open")[0].values["path"] as? String == all[0].path && screen.names.contains("播放"))
            model.looked = nil
            update(screen)
            #expect(page.cancelled.contains(page.asked("player.open")[0].number))
        }

        private final class Source: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
            final class Item: NSObject, QLPreviewItem {
                let previewItemURL: URL?
                var previewItemTitle: String? { "a title" }
                init(_ url: URL) { previewItemURL = url }
            }
            var items: [any QLPreviewItem] = []
            func numberOfPreviewItems(in controller: QLPreviewController) -> Int { items.count }
            func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { items[index] }
        }
        private struct Controller: UIViewControllerRepresentable {
            let controller: QLPreviewController
            func makeUIViewController(context: Context) -> QLPreviewController { controller }
            func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
        }
        @Test func aControllerAsksItsSource() {
            _ = FakePage()
            let all = files([("a.txt", Data("first".utf8)), ("b.txt", Data("second".utf8))]), source = Source(), controller = QLPreviewController()
            source.items = [Source.Item(all[0]), all[1] as NSURL]
            controller.dataSource = source
            let screen = Screen { Controller(controller: controller) }
            update(screen)
            #expect(screen.texts.contains("first") && screen.texts.contains("a title") && !screen.texts.contains("完成"))
            controller.currentPreviewItemIndex = 1
            update(screen)
            #expect(screen.texts.contains("second") && screen.texts.contains("b") && controller.currentPreviewItem?.previewItemURL == all[1])
            #expect(QLPreviewController.canPreview(all[0] as NSURL) && !QLPreviewController.canPreview(URL(fileURLWithPath: "/a.zip") as NSURL))
        }
    }
}
