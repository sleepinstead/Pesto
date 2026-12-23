import Testing
import Foundation
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif
@testable import PestoCore

/// Pesto's own ask for Picture in Picture on a page whose player said no (`disablePictureInPicture`):
/// Netflix's does, so its video never opened (WebKit pages, bug-585).
@Suite struct PictureInPictureRequestTests {

    @Test func answersAsThePageGaveThem() {
        #expect(PictureInPictureRequest.Answer("ok") == .entered)
        #expect(PictureInPictureRequest.Answer("video") == .video)
        #expect(PictureInPictureRequest.Answer("none") == PictureInPictureRequest.Answer.none)
        #expect(PictureInPictureRequest.Answer(nil) == .lost)
        #expect(PictureInPictureRequest.Answer("NotAllowedError: denied") == .refused("NotAllowedError: denied"))
    }

    @Test func stepsAfterAnAnswer() {
        #expect(PictureInPictureRequest.step(after: .entered) == .done)
        // Only a page with a video is asked as a user gesture (bug-357).
        #expect(PictureInPictureRequest.step(after: .video) == .request)
        // A player in an iframe: the engine's request in every frame.
        #expect(PictureInPictureRequest.step(after: .none) == .frames)
        #expect(PictureInPictureRequest.step(after: .lost) == .frames)
        #expect(PictureInPictureRequest.step(after: .refused("NotAllowedError: denied")) == .report("NotAllowedError: denied"))
    }

    @Test(.bug(id: "bug-585"))
    func anAskThatOpensNothingSaysWhy() {
        // The user's ask on Netflix did nothing and the log had no line of it.
        #expect(PictureInPictureRequest.logLine(.none, automatic: false) == "has no video for Picture in Picture")
        #expect(PictureInPictureRequest.logLine(.lost, automatic: false) == "did not answer the Picture in Picture request")
        #expect(PictureInPictureRequest.logLine(.refused("InvalidStateError: no"), automatic: true) == "refuses Picture in Picture: InvalidStateError: no")
        // Leaving a tab without a video is every tab switch: nothing to say.
        #expect(PictureInPictureRequest.logLine(.none, automatic: true) == nil)
        #expect(PictureInPictureRequest.logLine(.lost, automatic: true) == nil)
        #expect(PictureInPictureRequest.logLine(.entered, automatic: false) == nil)
        #expect(PictureInPictureRequest.logLine(.video, automatic: false) == nil)
    }

    #if canImport(JavaScriptCore)
    /// A page with these videos (JavaScript object literals), and what `script` answers there.
    /// `asked` then holds what each video was asked: "std" (requestPictureInPicture) or "webkit"
    /// (webkitSetPresentationMode).
    private func run(_ script: String, videos: String, inPictureInPicture: Bool = false) -> (answer: String, asked: String) {
        let context = JSContext()!
        context.evaluateScript("""
        var asked = [], answer = 'pending';
        const video = o => Object.assign({
          disablePictureInPicture: false, readyState: 4, paused: false, ended: false, muted: false, volume: 1, videoWidth: 1920,
          width: 1280, height: 720, refuses: null, webkit: true,
          getBoundingClientRect() { return { width: this.width, height: this.height }; },
          requestPictureInPicture() {
            asked.push('std:' + this.name);
            return this.refuses ? Promise.reject({ name: this.refuses, message: 'no' }) : Promise.resolve({});
          },
          webkitSupportsPresentationMode(mode) { return this.webkit && mode === 'picture-in-picture'; },
          webkitSetPresentationMode(mode) { asked.push('webkit:' + this.name + ':' + mode); },
        }, o);
        const videos = (\(videos)).map(video);
        var document = { pictureInPictureElement: \(inPictureInPicture ? "videos[0]" : "null"), querySelectorAll: () => videos };
        """)
        context.evaluateScript("Promise.resolve(\(script)).then(v => { answer = v; });")
        return (context.evaluateScript("answer").toString(), context.evaluateScript("asked.join()").toString())
    }

    /// The playing video first, then the largest; one without a picture yet, or none, isn't asked.
    @Test func picksThePlayingThenTheLargestVideo() {
        let ask = PictureInPictureRequest.script(automatic: false, request: true)
        let videos = "[{ name: 'paused', paused: true, width: 1920, height: 1080 }, { name: 'small', width: 320, height: 180 }, { name: 'large' }]"
        #expect(run(ask, videos: videos) == ("ok", "std:large"))
        #expect(run(ask, videos: "[{ name: 'unloaded', readyState: 0 }]") == ("none", ""))
        #expect(run(ask, videos: "[]") == ("none", ""))
        // Already out: nothing is asked again.
        #expect(run(ask, videos: "[{ name: 'film' }]", inPictureInPicture: true) == ("ok", ""))
    }

    @Test func leavingATabTakesOnlyAVideoPlayingAloud() {
        let look = PictureInPictureRequest.script(automatic: true, request: false)
        #expect(run(look, videos: "[{ name: 'film' }]") == ("video", ""))
        for quiet in ["muted: true", "volume: 0", "paused: true", "ended: true", "videoWidth: 0", "width: 160, height: 90"] {
            #expect(run(look, videos: "[{ name: 'preview', \(quiet) }]") == ("none", ""), "\(quiet)")
        }
    }

    /// Chromium would refuse it, so it isn't a video to ask.
    @Test func optedOutVideoIsLeftAlone() {
        for automatic in [false, true] {
            for request in [false, true] {
                #expect(run(PictureInPictureRequest.script(automatic: automatic, request: request),
                            videos: "[{ name: 'film', disablePictureInPicture: true }]") == ("none", ""))
            }
        }
    }
    #endif
}
