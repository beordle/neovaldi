#pragma once

#include "snap_drawing/cpp/Layers/Interfaces/ITextInputHost.hpp"
#include "valdi_core/HTTPRequestManager.hpp"
#include "valdi_core/JavaScriptEngineType.hpp"
#include "valdi_core/cpp/Context/PlatformType.hpp"
#include "valdi_core/cpp/Interfaces/ILogger.hpp"
#include "valdi_core/cpp/Interfaces/IMainThreadDispatcher.hpp"
#include "valdi_core/cpp/Utils/Bytes.hpp"
#include "valdi_core/cpp/Utils/Function.hpp"
#include "valdi_core/cpp/Utils/Result.hpp"
#include "valdi_core/cpp/Utils/Shared.hpp"
#include "valdi_core/cpp/Utils/StringBox.hpp"
#include "valdi_core/cpp/Utils/TimePoint.hpp"

#include "valdi_glass/emoji_sprites.hpp"
#include "valdi_glass_host/InputTypes.hpp"

#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>
#include <string_view>
#include <vector>

namespace valdi_glass::host {

// A range of a field's text in UTF-16 code units. With start == end it is a caret.
struct TextRange {
    int32_t start = 0;
    int32_t end = 0;
};

// What a field that begins editing holds.
enum class TextInputKind : uint8_t {
    SingleLine = 0,
    // Hidden as it is typed. Always on a single line.
    Password = 1,
    // Wraps, and may hold newlines.
    Multiline = 2,
};

// The field being edited, for the platform to pick its control and keyboard by.
struct TextInputField {
    TextInputKind kind = TextInputKind::SingleLine;
    snap::drawing::TextInputTraits traits;
};

// What an EngineSession needs from the platform it runs on, and nothing more: presenting a
// frame, the surface and the event sources stay with the host. Every call comes from the
// engine thread, the one that created the session, except isLogEnabled() and log(): the runtime
// logs from its own threads too, so those two can be called from any thread, at any time; and
// except rasterizeEmoji(), which comes from whichever thread lays text out.
class IHostPlatform {
public:
    virtual ~IHostPlatform() = default;

    // --- The engine thread's queue ---------------------------------------------------------

    // How the runtime's other threads get work onto the engine thread. Asked for once.
    virtual Valdi::Ref<Valdi::IMainThreadDispatcher> mainThreadDispatcher() = 0;
    // Runs what is queued for the engine thread now and returns how many tasks ran. A platform
    // without threads also runs the runtime's own queues here. The session calls this until it
    // returns zero.
    virtual size_t drain() = 0;
    // The session is gone: the queue takes no more work and drops what it holds.
    virtual void shutdownDispatcher() = 0;

    // --- What the runtime is created with ---------------------------------------------------

    virtual snap::valdi_core::JavaScriptEngineType javaScriptEngine() const = 0;
    // Which platform's view classes, scroll physics and module variants the runtime uses.
    virtual Valdi::PlatformType platformType() const = 0;

    // What the pixels that rasterizeEmoji() and decodeImage() give mean: sRGB, or Display P3 under
    // ColorModel::Display. Told once, before either is asked. A platform that has not taken this up
    // gives sRGB, which under Display shows a little stronger than it is.
    virtual void setColorModel(ColorModel /*colorModel*/) {}

    // --- Clock and log ----------------------------------------------------------------------

    // The clock pointer events are placed on and the layer tree is stepped by.
    virtual Valdi::TimePoint now() const {
        return Valdi::TimePoint::now();
    }
    // Called from any thread, like log().
    virtual bool isLogEnabled(Valdi::LogType /*type*/) const {
        return true;
    }
    virtual void log(Valdi::LogType type, const std::string& message) = 0;

    // --- The platform's input method --------------------------------------------------------
    // One field edits at a time; the session keeps track of which. What the input method then
    // holds comes back through EngineSession::textInputUpdate / Commit / Cancel.

    virtual void beginTextInput(const Valdi::StringBox& text, TextRange selection, const TextInputField& field) = 0;
    // The field changed while it is being edited, as one that shows its password does. The text
    // and the selection stay.
    virtual void setTextInputField(const TextInputField& /*field*/) {}
    virtual void endTextInput() = 0;
    // The field moved its selection itself.
    virtual void setTextInputSelection(TextRange selection) = 0;
    // The field's owner replaced its text while it was being edited.
    virtual void setTextInputText(const Valdi::StringBox& text, TextRange selection) = 0;

    // --- Colour emoji -----------------------------------------------------------------------
    // The engine's fonts have no colour glyphs. A platform that has an emoji font draws each
    // emoji cluster once, off screen, and the engine keeps the picture in its colour atlas and
    // draws it itself from then on, as a sprite like any other: no platform text is on screen.

    // Draws the emoji `utf8Cluster` (one grapheme cluster: a single emoji, a flag, a joined
    // sequence, a keycap) with the platform's emoji font at `pixelSize` pixels per em, cropped
    // to what was drawn. `out` takes the picture as straight-alpha sRGB RGBA8, rows top to
    // bottom, with the advance and where the picture lies from the pen position on the
    // baseline, all in pixels; see valdi_glass::EmojiBitmap. A platform whose bitmaps are
    // premultiplied divides the colour by the alpha first.
    //
    // Returns false when the platform has no colour picture for the cluster: no emoji font, a
    // glyph it would draw as a box, or one it draws in a single colour as text. The engine then
    // treats the cluster as ordinary text, as it does on a platform that does not override this.
    // Asked once per cluster and size; called synchronously while text is laid out or drawn, on
    // the thread doing so, which on a platform with threads need not be the engine thread.
    virtual bool rasterizeEmoji(std::string_view /*utf8Cluster*/, float /*pixelSize*/, EmojiBitmap& /*out*/) {
        return false;
    }

    // --- Images and requests ------------------------------------------------------------------
    // Both optional. The engine itself decodes PNG, and has nothing for SVG.

    // Pixels as straight-alpha sRGB RGBA8, rows top to bottom with nothing between them, turned
    // the way the image's metadata says it is to be seen.
    struct DecodedImage {
        uint32_t width = 0;
        uint32_t height = 0;
        std::vector<uint8_t> rgba;
    };

    // Decodes an image (JPEG, WebP, HEIF, AVIF: whatever the operating system has a codec for),
    // reduced to fit within `maxSide` pixels each way. Called on the queue images are loaded on,
    // which may be kept busy with it; `completion` is called once, from any thread. It may be
    // called after the session is gone.
    virtual void decodeImage(const Valdi::BytesView& /*bytes*/,
                             uint32_t /*maxSide*/,
                             Valdi::Function<void(Valdi::Result<DecodedImage>)> completion) {
        completion(Valdi::Error("This platform decodes no image formats of its own"));
    }

    // What makes the runtime's HTTP requests: remote images, and the app's own through the
    // `valdi_http` module. Null for none. Asked for once. It bounds how many it makes at a time,
    // and must not make its owner wait for one that is under way when it is destroyed.
    virtual std::shared_ptr<snap::valdi_core::HTTPRequestManager> httpRequestManager() {
        return nullptr;
    }

    // --- Choosing an image ----------------------------------------------------------------------
    // Optional, both or neither. How a person chooses, from which library, and what they are asked
    // for first is the platform's.

    // Whether the platform lets the person choose an image. Asked for once, when a session starts.
    virtual bool canPickImage() const {
        return false;
    }
    // Lets the person choose one. `completion` is called on the engine thread with a URL an `<image>`
    // can show (`file://` or `data:`), which stays good while the app runs, or with an empty string
    // when they chose none. A platform that cannot tell that they gave up may leave it uncalled;
    // it may be called after the session is gone.
    virtual void pickImage(Valdi::Function<void(Valdi::StringBox)> completion) {
        completion(Valdi::StringBox());
    }

    // --- Where the app is ---------------------------------------------------------------------
    // The app went to another of its screens, by the name the root is started with. For a platform
    // that shows or keeps an address; called on the engine thread.
    virtual void onPlaceChanged(const Valdi::StringBox& /*place*/) {}

    // --- Pointer and accessibility ------------------------------------------------------------
    // Both optional: a platform without a pointer, or one that has not yet connected its
    // accessibility service, leaves them as they are and loses nothing else.

    // The pointer hovers over something of another kind: the platform shows this shape. Called
    // only when the shape changes.
    virtual void setCursor(CursorShape /*shape*/) {}
    // The accessibility tree (EngineSession::accessibility()) is no longer the one the platform
    // was last told of. Called only while the platform has asked for the tree
    // (EngineSession::setAccessibilityObserved), and at most a few times a second, never per
    // frame: the platform brings its own mirror of the tree up to date from it.
    virtual void accessibilityChanged() {}

    // --- Optional ---------------------------------------------------------------------------

    // Something changed: a host that does not render continuously schedules a frame. Such a host
    // stops when EngineSession::needsFrame() says so after a step, and starts again here.
    virtual void requestFrame() {}
};

} // namespace valdi_glass::host
