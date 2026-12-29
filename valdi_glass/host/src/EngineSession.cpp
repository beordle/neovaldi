#include "valdi_glass_host/EngineSession.hpp"

#include "valdi/jsbridge/JavaScriptBridge.hpp"
#include "valdi/runtime/Context/ViewManagerContext.hpp"
#include "valdi/runtime/Context/ViewNode.hpp"
#include "valdi/runtime/Context/ViewNodeTree.hpp"
#include "valdi/runtime/IRuntimeListener.hpp"
#include "valdi/runtime/Interfaces/IDiskCache.hpp"
#include "valdi/runtime/Interfaces/IResourceLoader.hpp"
#include "valdi/runtime/Interfaces/IViewTransaction.hpp"
#include "valdi/runtime/Rendering/RenderRequest.hpp"
#include "valdi/runtime/Resources/AssetLoaderManager.hpp"
#include "valdi/runtime/Resources/ZStdUtils.hpp"
#include "valdi/runtime/Runtime.hpp"
#include "valdi/runtime/RuntimeManager.hpp"
#include "valdi/runtime/Views/ViewTransactionScope.hpp"
#include "valdi/standalone_runtime/BridgeModules/DeviceModule.hpp"
#include "valdi/standalone_runtime/InMemoryDiskCache.hpp"
#include "valdi_core/cpp/Interfaces/IBitmap.hpp"
#include "valdi_core/cpp/Utils/ValueTypedArray.hpp"
#include "valdi_core/cpp/Resources/StaticResourceRegistry.hpp"
#include "valdi_core/cpp/Threading/DispatchQueue.hpp"
#include "valdi_core/cpp/Utils/DiskUtils.hpp"
#include "valdi_core/cpp/Utils/FlatMap.hpp"
#include "valdi_core/cpp/Utils/LoggerUtils.hpp"
#include "valdi_core/cpp/Utils/Mutex.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunction.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"
#include "valdi_core/ModuleFactory.hpp"

#include "snap_drawing/cpp/Layers/EditableTextLayer.hpp"
#include "snap_drawing/cpp/Layers/Interfaces/ITextInputHost.hpp"
#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Resources.hpp"
#include "snap_drawing/cpp/Touches/GesturesConfiguration.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Utils/SVGUtils.hpp"
#include "snap_drawing/cpp/Text/GlassFontManager.hpp"
#include "snap_drawing/cpp/Touches/TouchEvent.hpp"
#include "snap_drawing/cpp/Utils/Image.hpp"
#include "valdi/snap_drawing/ImageLoading/ImageLoader.hpp"
#include "valdi/snap_drawing/SnapDrawingViewManager.hpp"
#include "valdi/snap_drawing/Utils/ValdiUtils.hpp"

#include <atomic>
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <unordered_map>
#include <utility>

namespace valdi_glass::host {

namespace {

// The modules the build embedded in the binary.
class StaticModuleResourceLoader final : public Valdi::IResourceLoader {
public:
    StaticModuleResourceLoader() {
        for (const auto& res : Valdi::StaticResourceRegistry::sharedInstance().getResources()) {
            auto key = Valdi::StringCache::getGlobal().makeString(std::string_view(res.path));
            _resources.try_emplace(key, res);
        }
    }

    size_t size() const {
        return _resources.size();
    }

    Valdi::Result<Valdi::BytesView> loadModuleContent(const Valdi::StringBox& module) override {
        auto it = _resources.find(module);
        if (it == _resources.end()) {
            return Valdi::Error("Module not found in StaticResourceRegistry");
        }
        const auto& res = it->second;
        if (res.requiresDecompression) {
            auto dec = Valdi::ZStdUtils::decompress(res.bytes, res.length);
            if (!dec) {
                return dec.moveError();
            }
            return dec.value()->toBytesView();
        }
        return Valdi::BytesView(nullptr, res.bytes, res.length);
    }

    Valdi::StringBox resolveLocalAssetURL(const Valdi::StringBox&, const Valdi::StringBox&) override {
        return Valdi::StringBox();
    }

private:
    Valdi::FlatMap<Valdi::StringBox, Valdi::StaticResourceRegistry::Resource> _resources;
};

snap::drawing::TouchEvent makeTouchEvent(snap::drawing::TouchEventType type,
                                         float x,
                                         float y,
                                         float dx,
                                         float dy,
                                         snap::drawing::TimePoint time) {
    const auto location = snap::drawing::Point::make(x, y);
    snap::drawing::TouchEvent::PointerLocations pointers;
    pointers.emplace_back(location);
    return snap::drawing::TouchEvent(type,
                                     location,
                                     location,
                                     snap::drawing::Vector::make(dx, dy),
                                     1,
                                     0,
                                     pointers,
                                     time,
                                     snap::drawing::Duration(0.0),
                                     nullptr);
}

// How long before a synthetic press lifts its finger went down: a tap, not a long press. Valdi's
// Android accessibility delegate presses the same way (EVENT_DELAY_TAP).
constexpr double kSyntheticTapSeconds = 0.05;
// The accessibility tree is walked at most this often while the app keeps rendering or the
// screen keeps changing.
constexpr double kAccessibilityWalkIntervalSeconds = 0.12;
// While a scroll moves, the walk waits until it has been still for this long: a walk is the work of
// many frames, and one under the finger is a frame the finger waits for, to say where things were
// in passing.
constexpr double kScrollStillSeconds = 0.12;
// But a scroll that never comes to rest, one that runs by itself say, puts it off no longer.
constexpr double kAccessibilityMostWaitSeconds = 3.0;
// The most elements a walk hands out. A screen with more is cut short, not walked for longer.
constexpr size_t kMaxAccessibilityNodes = 800;
// How many controls without a name are logged before the session stops saying so.
constexpr size_t kMaxNamelessReports = 32;

const char* keyName(Key key) {
    switch (key) {
        case Key::Tab:
            return "Tab";
        case Key::Enter:
            return "Enter";
        case Key::Space:
            return "Space";
        case Key::Escape:
            return "Escape";
        case Key::ArrowLeft:
            return "ArrowLeft";
        case Key::ArrowRight:
            return "ArrowRight";
        case Key::ArrowUp:
            return "ArrowUp";
        case Key::ArrowDown:
            return "ArrowDown";
        case Key::Home:
            return "Home";
        case Key::End:
            return "End";
        case Key::Text:
            return "Text";
    }
    return "";
}

std::string utf8Of(char32_t codePoint) {
    if (codePoint == 0 || codePoint > 0x10FFFF || (codePoint >= 0xD800 && codePoint <= 0xDFFF)) {
        return {};
    }
    std::string out;
    if (codePoint < 0x80) {
        out += static_cast<char>(codePoint);
    } else if (codePoint < 0x800) {
        out += static_cast<char>(0xC0 | (codePoint >> 6));
        out += static_cast<char>(0x80 | (codePoint & 0x3F));
    } else if (codePoint < 0x10000) {
        out += static_cast<char>(0xE0 | (codePoint >> 12));
        out += static_cast<char>(0x80 | ((codePoint >> 6) & 0x3F));
        out += static_cast<char>(0x80 | (codePoint & 0x3F));
    } else {
        out += static_cast<char>(0xF0 | (codePoint >> 18));
        out += static_cast<char>(0x80 | ((codePoint >> 12) & 0x3F));
        out += static_cast<char>(0x80 | ((codePoint >> 6) & 0x3F));
        out += static_cast<char>(0x80 | (codePoint & 0x3F));
    }
    return out;
}

// Whether an element of this class edits text: Valdi's own text field and text view, under the
// names every platform's class resolves to in this backend (EditableTextLayerClass).
bool isTextInputClass(const Valdi::StringBox& className) {
    const auto name = className.toStringView();
    return name == "SCValdiTextField" || name == "SCValdiTextView" || name == "com.snap.valdi.views.ValdiEditText" ||
           name == "com.snap.valdi.views.ValdiEditTextMultiline";
}

AccessibilityRole roleOf(Valdi::ViewNode& node) {
    const auto category = node.getAccessibilityCategory();
    if (category < Valdi::AccessibilityCategoryView || category > Valdi::AccessibilityCategoryScroll) {
        return AccessibilityRole::View;
    }
    if (category == Valdi::AccessibilityCategoryInput && !isTextInputClass(node.getViewClassName())) {
        // An input that edits no text holds a value some other way: a slider.
        return AccessibilityRole::Slider;
    }
    return static_cast<AccessibilityRole>(category);
}

// Whether a press on the element does something now: it is an element of the tree a screen
// reader stops at, of a role that acts, and in use.
bool isPressable(Valdi::ViewNode& node) {
    return node.isAccessibilityFocusable() && isInteractiveRole(roleOf(node)) &&
           !node.getAccessibilityStateDisabled();
}

// Whether keyboard focus that is on this element stays on it. It does while the element is a
// control, in use or not: a control that goes out of use under the focus keeps it, as a button
// does in a browser, so that the keys of its control still arrive (a stepper's half at the end
// of its range is stepped back with the arrows) and Tab goes on from where it is. Nothing
// presses it meanwhile, and focus is never moved onto one.
bool holdsFocus(Valdi::ViewNode& node) {
    return node.isAccessibilityFocusable() && isInteractiveRole(roleOf(node));
}

// Where `node` shows on the surface now, in points from its top left: what the focus ring and a
// synthetic press go by. A node with a view is where its layer is, which has every scroll offset
// and transform on the way up, rotation too, and a frame that is being animated as far as it
// has come. One without a view has only its layout to go by.
//
// The accessibility tree does not use this: it says where an element settles, from
// computeVisualFrameInRoot, so that an animation does not send a stream of trees.
Valdi::Frame visualFrameInRoot(const Valdi::ViewNode& node) {
    if (auto layer = snap::drawing::valdiViewToLayer(node.getView()); layer != nullptr && layer->getRoot() != nullptr) {
        const auto frame = layer->getAbsoluteVisualFrame();
        return Valdi::Frame(frame.x(), frame.y(), frame.width(), frame.height());
    }
    return node.computeVisualFrameInRoot();
}

Valdi::Frame clippedTo(const Valdi::Frame& frame, float width, float height) {
    const float left = std::max(frame.x, 0.0f);
    const float top = std::max(frame.y, 0.0f);
    const float right = std::min(frame.x + frame.width, width);
    const float bottom = std::min(frame.y + frame.height, height);
    return Valdi::Frame(left, top, std::max(0.0f, right - left), std::max(0.0f, bottom - top));
}

} // namespace

// Listeners and queued tasks can outlive the session (the runtime holds its listener, a queue
// holds its tasks), so they hold this instead of the session. Read and cleared on the engine
// thread only.
struct EngineSession::Link {
    EngineSession* session = nullptr;
};

// The runtime's and the drawing library's log, sent to the platform. It keeps the platform
// alive, as the runtime's threads may log after the session is gone.
class EngineSession::LoggerAdapter final : public Valdi::ILogger {
public:
    explicit LoggerAdapter(std::shared_ptr<IHostPlatform> platform) : _platform(std::move(platform)) {}

    bool isEnabledForType(Valdi::LogType type) override {
        return _platform->isLogEnabled(type);
    }
    void log(Valdi::LogType type, std::string message) override {
        _platform->log(type, message);
    }

private:
    std::shared_ptr<IHostPlatform> _platform;
};

class EngineSession::LayerListener final : public snap::drawing::LayerRootListener {
public:
    explicit LayerListener(std::shared_ptr<Link> link) : _link(std::move(link)) {}

    void onNeedsProcessFrame(snap::drawing::LayerRoot&) override {
        if (auto* session = _link->session) {
            session->onNeedsProcessFrame();
        }
    }
    void onDidDraw(snap::drawing::LayerRoot&,
                   const Valdi::Ref<snap::drawing::DisplayList>&,
                   const snap::drawing::CompositorPlaneList*) override {}

private:
    std::shared_ptr<Link> _link;
};

class EngineSession::RuntimeListener final : public Valdi::IRuntimeListener {
public:
    explicit RuntimeListener(std::shared_ptr<Link> link) : _link(std::move(link)) {}

    void onContextCreated(Valdi::Runtime&, const Valdi::SharedContext&) override {}
    void onContextDestroyed(Valdi::Runtime&, Valdi::Context&) override {}
    void onAllContextsDestroyed(Valdi::Runtime&) override {}
    void onContextRendered(Valdi::Runtime&, const Valdi::SharedContext&) override {
        if (auto* session = _link->session) {
            session->onContextRendered();
        }
    }
    void onContextLayoutBecameDirty(Valdi::Runtime&, const Valdi::SharedContext&) override {
        if (auto* session = _link->session) {
            session->onContextLayoutBecameDirty();
        }
    }

private:
    std::shared_ptr<Link> _link;
};

// Gives the focused field the platform's input method. One field edits at a time.
class EngineSession::TextInputAdapter final : public snap::drawing::ITextInputHost {
public:
    TextInputAdapter(IHostPlatform* platform, std::shared_ptr<Link> link) : _platform(platform), _link(std::move(link)) {}

    void beginTextInput(const Valdi::Ref<snap::drawing::TextInputSession>& session) override {
        if (_session != nullptr && _session != session) {
            auto previous = std::move(_session);
            previous->cancel();
        }
        _session = session;
        _began = true;
        editedFieldChanged();
        if (_platform != nullptr) {
            const auto selection = session->getInitialSelection();
            _platform->beginTextInput(
                session->getInitialText(), {selection.start, selection.end}, fieldOf(*session));
        }
    }

    void endTextInput(const Valdi::Ref<snap::drawing::TextInputSession>& session) override {
        if (_session != session) {
            return;
        }
        _session = nullptr;
        editedFieldChanged();
        if (_platform != nullptr) {
            _platform->endTextInput();
        }
    }

    void setSelection(const Valdi::Ref<snap::drawing::TextInputSession>& session,
                      snap::drawing::TextInputRange selection) override {
        if (_session == session && _platform != nullptr) {
            _platform->setTextInputSelection({selection.start, selection.end});
        }
    }

    void setText(const Valdi::Ref<snap::drawing::TextInputSession>& session,
                 const Valdi::StringBox& text,
                 snap::drawing::TextInputRange selection) override {
        if (_session == session && _platform != nullptr) {
            _platform->setTextInputText(text, {selection.start, selection.end});
        }
    }

    void setTraits(const Valdi::Ref<snap::drawing::TextInputSession>& session) override {
        if (_session == session && _platform != nullptr) {
            _platform->setTextInputField(fieldOf(*session));
        }
    }

    const Valdi::Ref<snap::drawing::TextInputSession>& session() const {
        return _session;
    }

    // Whether a field began editing since this was last asked.
    bool takeBegan() {
        return std::exchange(_began, false);
    }

    // The engine is going away: the platform's input method is dismissed, and the field, which
    // goes with the tree, is not told.
    void detach() {
        if (_session != nullptr && _platform != nullptr) {
            _platform->endTextInput();
        }
        _session = nullptr;
        _platform = nullptr;
    }

private:
    static TextInputField fieldOf(const snap::drawing::TextInputSession& session) {
        const auto& traits = session.getTraits();
        const auto kind = traits.isSecure()      ? TextInputKind::Password :
                          session.isMultiline() ? TextInputKind::Multiline :
                                                  TextInputKind::SingleLine;
        return {kind, traits};
    }

    // Which field is edited is part of the metrics (SurfaceMetrics::editingFieldBottom). They
    // are not touched from here, inside the field's own call: the next step works them out.
    void editedFieldChanged() {
        if (auto* session = _link->session) {
            session->onNeedsProcessFrame();
        }
    }

    IHostPlatform* _platform;
    std::shared_ptr<Link> _link;
    Valdi::Ref<snap::drawing::TextInputSession> _session;
    bool _began = false;
};

// What the kit asks of whichever host runs it, as the native module `glass_kit/src/GlassHostBridge`:
// to be told of the keys the session did not act on itself, of where the focus ring goes, and of
// whether the system is set to show less motion; to read the colours of an image; to have the
// person choose one, where the platform can; and to be told which screen is up. The
// kit registers one observer for each; the session calls them from the engine thread, never
// synchronously across threads. It outlives the session, as the runtime holds it.
class EngineSession::HostBridge final : public Valdi::SharedPtrRefCountable, public snap::valdi_core::ModuleFactory {
public:
    Valdi::StringBox getModulePath() override {
        return STRING_LITERAL("glass_kit/src/GlassHostBridge");
    }

    Valdi::Value loadModule() override {
        Valdi::Value module;
        module.setMapValue("observeKeys", observerSetter(&HostBridge::_keyObserver));
        module.setMapValue("observeFocusIndicator",
                           observerSetter(&HostBridge::_focusObserver));
        module.setMapValue("observeReducedMotion", observerSetter(&HostBridge::_reducedMotionObserver));
        module.setMapValue("claimKeysWhileEditing",
                           Valdi::Value(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
                               [weakSelf = Valdi::weakRef(this)](
                                   const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
                                   if (auto self = weakSelf.lock(); self != nullptr) {
                                       self->_claimsKeysWhileEditing = callContext.getParameter(0).toBool();
                                   }
                                   return Valdi::Value();
                               })));
        module.setMapValue("moveFocus",
                           Valdi::Value(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
                               [weakSelf = Valdi::weakRef(this)](
                                   const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
                                   if (auto self = weakSelf.lock(); self != nullptr) {
                                       std::lock_guard<Valdi::Mutex> guard(self->_mutex);
                                       if (self->_focusMover) {
                                           self->_focusMover(callContext.getParameter(0).toInt());
                                       }
                                   }
                                   return Valdi::Value();
                               })));
        module.setMapValue("announcePlace",
                           Valdi::Value(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
                               [weakSelf = Valdi::weakRef(this)](
                                   const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
                                   if (auto self = weakSelf.lock(); self != nullptr) {
                                       std::lock_guard<Valdi::Mutex> guard(self->_mutex);
                                       if (self->_placeListener) {
                                           self->_placeListener(callContext.getParameter(0).toStringBox());
                                       }
                                   }
                                   return Valdi::Value();
                               })));
        module.setMapValue("sampleImage",
                           Valdi::Value(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
                               [weakSelf = Valdi::weakRef(this)](
                                   const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
                                   auto done = callContext.getParameter(2).getFunctionRef();
                                   auto self = weakSelf.lock();
                                   if (self == nullptr || done == nullptr) {
                                       return Valdi::Value();
                                   }
                                   std::lock_guard<Valdi::Mutex> guard(self->_mutex);
                                   if (self->_imageSampler) {
                                       self->_imageSampler(callContext.getParameter(0).getTypedRef<snap::drawing::Image>(),
                                                           callContext.getParameter(1).toInt(),
                                                           done);
                                   }
                                   return Valdi::Value();
                               })));
        if (std::lock_guard<Valdi::Mutex> guard(_mutex); _imagePicker) {
            // Left out where the platform cannot: the app then offers no way to choose.
            module.setMapValue("pickImage",
                               Valdi::Value(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
                                   [weakSelf = Valdi::weakRef(this)](
                                       const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
                                       auto done = callContext.getParameter(0).getFunctionRef();
                                       auto self = weakSelf.lock();
                                       if (self == nullptr || done == nullptr) {
                                           return Valdi::Value();
                                       }
                                       std::lock_guard<Valdi::Mutex> guard(self->_mutex);
                                       if (self->_imagePicker) {
                                           self->_imagePicker(done);
                                       }
                                       return Valdi::Value();
                                   })));
        }
        return module;
    }

    // What `moveFocus` hands the element it is given to, called on whichever thread the app runs on.
    void setFocusMover(Valdi::Function<void(int32_t)>&& mover) {
        std::lock_guard<Valdi::Mutex> guard(_mutex);
        _focusMover = std::move(mover);
    }

    // What `announcePlace` hands the name of the screen, called on whichever thread the app runs on.
    void setPlaceListener(Valdi::Function<void(const Valdi::StringBox&)>&& listener) {
        std::lock_guard<Valdi::Mutex> guard(_mutex);
        _placeListener = std::move(listener);
    }

    // What `sampleImage` hands an image, a side in pixels and who is told, called on whichever thread
    // the app runs on. The image is null when what the app gave is none.
    using ImageSampler =
        Valdi::Function<void(const Valdi::Ref<snap::drawing::Image>&, int32_t, const Valdi::Ref<Valdi::ValueFunction>&)>;
    void setImageSampler(ImageSampler&& sampler) {
        std::lock_guard<Valdi::Mutex> guard(_mutex);
        _imageSampler = std::move(sampler);
    }

    // What `pickImage` hands who is told, called on whichever thread the app runs on. Set before the
    // app loads this module, or the app finds no `pickImage`.
    using ImagePicker = Valdi::Function<void(const Valdi::Ref<Valdi::ValueFunction>&)>;
    void setImagePicker(ImagePicker&& picker) {
        std::lock_guard<Valdi::Mutex> guard(_mutex);
        _imagePicker = std::move(picker);
    }

    // Whether something of the kit acts on the vertical arrows while a field is edited.
    bool claimsKeysWhileEditing() const {
        return _claimsKeysWhileEditing;
    }

    // `focusId` is the element that has keyboard focus, and `rightToLeft` how it is laid out;
    // with no focus the observer is given neither.
    void sendKey(const KeyEvent& event, std::optional<int32_t> focusId, bool rightToLeft, bool editing) {
        if (auto keyObserver = observer(&HostBridge::_keyObserver); keyObserver != nullptr) {
            (*keyObserver)(Valdi::ValueFunctionFlagsNeverCallSync,
                        {Valdi::Value(STRING_LITERAL(keyName(event.key))),
                         Valdi::Value(event.shift),
                         Valdi::Value(event.modified),
                         focusId.has_value() ? Valdi::Value(static_cast<double>(*focusId)) : Valdi::Value(),
                         focusId.has_value() ? Valdi::Value(rightToLeft) : Valdi::Value(),
                         event.key == Key::Text ?
                             Valdi::Value(Valdi::StringCache::getGlobal().makeString(utf8Of(event.character))) :
                             Valdi::Value(),
                         Valdi::Value(editing)});
        }
    }

    void sendFocusIndicator(const FocusIndicator& indicator) {
        {
            std::lock_guard<Valdi::Mutex> guard(_mutex);
            _indicator = indicator;
        }
        if (auto focusObserver = observer(&HostBridge::_focusObserver); focusObserver != nullptr) {
            callFocusObserver(*focusObserver, indicator);
        }
    }

    void sendReducedMotion(bool reduced) {
        {
            std::lock_guard<Valdi::Mutex> guard(_mutex);
            if (_reducedMotion == reduced) {
                return;
            }
            _reducedMotion = reduced;
        }
        if (auto motionObserver = observer(&HostBridge::_reducedMotionObserver); motionObserver != nullptr) {
            (*motionObserver)(Valdi::ValueFunctionFlagsNeverCallSync, {Valdi::Value(reduced)});
        }
    }

private:
    using Observer = Valdi::Ref<Valdi::ValueFunction>;

    static void callFocusObserver(Valdi::ValueFunction& observer, const FocusIndicator& indicator) {
        observer(Valdi::ValueFunctionFlagsNeverCallSync,
                 {Valdi::Value(indicator.visible),
                  Valdi::Value(static_cast<double>(indicator.x)),
                  Valdi::Value(static_cast<double>(indicator.y)),
                  Valdi::Value(static_cast<double>(indicator.width)),
                  Valdi::Value(static_cast<double>(indicator.height)),
                  Valdi::Value(static_cast<double>(indicator.cornerRadius))});
    }

    Observer observer(Observer HostBridge::*slot) {
        std::lock_guard<Valdi::Mutex> guard(_mutex);
        return this->*slot;
    }

    // The exported function that sets, or with no function clears, one of the observers.
    Valdi::Value observerSetter(Observer HostBridge::*slot) {
        return Valdi::Value(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
            [weakSelf = Valdi::weakRef(this), slot](
                const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
                auto self = weakSelf.lock();
                if (self == nullptr) {
                    return Valdi::Value();
                }
                const auto& parameter = callContext.getParameter(0);
                Observer next = parameter.isFunction() ? parameter.getFunctionRef() : nullptr;
                FocusIndicator indicator;
                bool reducedMotion = false;
                {
                    std::lock_guard<Valdi::Mutex> guard(self->_mutex);
                    self.get()->*slot = next;
                    indicator = self->_indicator;
                    reducedMotion = self->_reducedMotion;
                }
                // A ring that mounts while something is focused draws at once.
                if (next != nullptr && slot == &HostBridge::_focusObserver && indicator.visible) {
                    callFocusObserver(*next, indicator);
                }
                if (next != nullptr && slot == &HostBridge::_reducedMotionObserver && reducedMotion) {
                    (*next)(Valdi::ValueFunctionFlagsNeverCallSync, {Valdi::Value(true)});
                }
                return Valdi::Value();
            }));
    }

    Valdi::Mutex _mutex;
    Observer _keyObserver;
    Observer _focusObserver;
    Observer _reducedMotionObserver;
    FocusIndicator _indicator;
    bool _reducedMotion = false;
    Valdi::Function<void(int32_t)> _focusMover;
    Valdi::Function<void(const Valdi::StringBox&)> _placeListener;
    ImageSampler _imageSampler;
    ImagePicker _imagePicker;
    std::atomic<bool> _claimsKeysWhileEditing = false;
};

namespace {

// The most the decoded images nothing on screen uses may take, together with those that are used.
constexpr size_t kImageCacheBytes = 64u * 1024u * 1024u;
// How long an image nothing uses is kept.
constexpr size_t kUnusedImageSeconds = 120;

// What a `file://` URL reads: a file of the session, which the runtime unpacked from a module, or
// else one of the device. What the loader downloads is offered here to be kept, and is not: the
// image cache has the decoded image, which is bounded.
class ReadableFiles final : public Valdi::IDiskCache {
public:
    explicit ReadableFiles(Valdi::Ref<Valdi::IDiskCache> sessionFiles) : _sessionFiles(std::move(sessionFiles)) {}

    bool exists(const Valdi::Path& path) override {
        return _sessionFiles->exists(path) || Valdi::DiskUtils::isFile(path);
    }
    Valdi::Result<Valdi::BytesView> load(const Valdi::Path& path) override {
        if (_sessionFiles->exists(path)) {
            return _sessionFiles->load(path);
        }
        if (!path.isAbsolute()) {
            return Valdi::Error("No such file");
        }
        return Valdi::DiskUtils::load(path);
    }
    Valdi::Result<Valdi::BytesView> loadForAbsoluteURL(const Valdi::StringBox& url) override {
        return _sessionFiles->loadForAbsoluteURL(url);
    }
    Valdi::Result<Valdi::Void> store(const Valdi::Path& /*path*/, const Valdi::BytesView& /*bytes*/) override {
        return Valdi::Void();
    }
    Valdi::Ref<Valdi::IDiskCache> scopedCache(const Valdi::Path& path, bool allowsReadOutsideOfScope) const override {
        return Valdi::makeShared<ReadableFiles>(_sessionFiles->scopedCache(path, allowsReadOutsideOfScope));
    }
    std::vector<Valdi::Path> list(const Valdi::Path& path) const override {
        return _sessionFiles->list(path);
    }
    bool remove(const Valdi::Path& /*path*/) override {
        return false;
    }
    Valdi::Path getRootPath() const override {
        return _sessionFiles->getRootPath();
    }
    Valdi::StringBox getAbsoluteURL(const Valdi::Path& path) const override {
        return _sessionFiles->getAbsoluteURL(path);
    }

private:
    Valdi::Ref<Valdi::IDiskCache> _sessionFiles;
};

Valdi::Result<Valdi::Ref<snap::drawing::Image>> imageFromPixels(IHostPlatform::DecodedImage decoded) {
    const size_t rowBytes = static_cast<size_t>(decoded.width) * 4u;
    if (decoded.width == 0 || decoded.height == 0 || decoded.rgba.size() != rowBytes * decoded.height) {
        return Valdi::Error("The platform decoded an image to pixels that do not match its size");
    }
    auto pixels = Valdi::makeShared<Valdi::Bytes>();
    pixels->assignVec(std::move(decoded.rgba));
    const Valdi::BitmapInfo info(static_cast<int>(decoded.width),
                                 static_cast<int>(decoded.height),
                                 Valdi::ColorType::ColorTypeRGBA8888,
                                 Valdi::AlphaType::AlphaTypeUnpremul,
                                 rowBytes);
    return snap::drawing::Image::makeFromPixelsData(info, Valdi::BytesView(pixels), /* shouldCopy */ false);
}

// The most pixels each way an app may ask to read an image as: it is for an image's colours.
constexpr int32_t kMaxSampleSide = 256;

// `image` squeezed into `side` by `side` pixels, as a Uint8Array of RGBA; undefined when it has none.
Valdi::Value sampledPixels(snap::drawing::Image* image, int32_t side) {
    if (image == nullptr || side <= 0) {
        return Valdi::Value::undefined();
    }
    side = std::min(side, kMaxSampleSide);
    const size_t rowBytes = static_cast<size_t>(side) * 4u;
    auto bitmap = image->toConvertedBitmap(Valdi::BitmapInfo(
        side, side, Valdi::ColorType::ColorTypeRGBA8888, Valdi::AlphaType::AlphaTypeUnpremul, rowBytes));
    const auto* from = bitmap != nullptr ? static_cast<const Valdi::Byte*>(bitmap->lockBytes()) : nullptr;
    if (from == nullptr) {
        return Valdi::Value::undefined();
    }
    const size_t fromRowBytes = bitmap->getInfo().rowBytes;
    std::vector<Valdi::Byte> rgba;
    rgba.reserve(rowBytes * static_cast<size_t>(side));
    for (int32_t row = 0; row < side; row++) {
        const auto* line = from + static_cast<size_t>(row) * fromRowBytes;
        rgba.insert(rgba.end(), line, line + rowBytes);
    }
    bitmap->unlockBytes();
    auto bytes = Valdi::makeShared<Valdi::Bytes>();
    bytes->assignVec(std::move(rgba));
    return Valdi::Value(Valdi::makeShared<Valdi::ValueTypedArray>(Valdi::TypedArrayType::Uint8Array, Valdi::BytesView(bytes)));
}

} // namespace

// How the cache of emoji pictures asks the platform to draw one.
class EngineSession::EmojiAdapter final : public EmojiRasterizer {
public:
    explicit EmojiAdapter(IHostPlatform* platform) : _platform(platform) {}

    bool rasterize_emoji(std::string_view utf8Cluster, float pixelSize, EmojiBitmap& out) override {
        return _platform->rasterizeEmoji(utf8Cluster, pixelSize, out);
    }

private:
    IHostPlatform* _platform;
};

std::unique_ptr<EngineSession> EngineSession::create(std::shared_ptr<IHostPlatform> platform,
                                                     RootSpec root,
                                                     const SurfaceMetrics& metrics) {
    std::unique_ptr<EngineSession> session(new EngineSession(std::move(platform), std::move(root), metrics));
    if (!session->boot()) {
        return nullptr;
    }
    return session;
}

EngineSession::EngineSession(std::shared_ptr<IHostPlatform> platform, RootSpec root, const SurfaceMetrics& metrics)
    : _platform(std::move(platform)),
      _root(std::move(root)),
      _metrics(metrics.sanitized()),
      _engineThread(std::this_thread::get_id()),
      _link(std::make_shared<Link>()) {
    _link->session = this;
    // An app that builds its own tree is composited as its platform's interfaces are.
    _scene.color_model = _root.isNative() ? ColorModel::Display : ColorModel::Light;
    _platform->setColorModel(_scene.color_model);
}

EngineSession::~EngineSession() {
    teardown();
}

// Not an assert: a build without them is the one a wrong thread would corrupt silently, since
// nothing in the session is locked. On a platform with one thread this never fails.
void EngineSession::assertEngineThread() const {
    if (std::this_thread::get_id() != _engineThread) [[unlikely]] {
        static const char kMessage[] =
            "valdi_glass::host::EngineSession was called from a thread other than the one that created it";
        std::fprintf(stderr, "%s\n", kMessage);
        if (_platform != nullptr) {
            _platform->log(Valdi::LogTypeError, kMessage);
        }
        std::abort();
    }
}

bool EngineSession::boot() {
    _logger = Valdi::makeShared<LoggerAdapter>(_platform);
    _dispatcher = _platform->mainThreadDispatcher();

    auto resourceLoader = Valdi::makeShared<StaticModuleResourceLoader>();
    _platform->log(Valdi::LogTypeInfo,
                   "Registered " + std::to_string(resourceLoader->size()) + " embedded .valdimodule resources");
    _resourceLoader = resourceLoader;

    auto* jsBridge = Valdi::JavaScriptBridge::get(_platform->javaScriptEngine());
    if (jsBridge == nullptr) {
        _platform->log(Valdi::LogTypeError, "The platform's JavaScript engine is not linked in");
        return false;
    }

    // Emoji: the platform draws them, text layouts find them through the font manager and the
    // scene builder draws them from the same cache.
    _emojiAdapter = std::make_unique<EmojiAdapter>(_platform.get());
    _emojiSprites = std::make_shared<EmojiSprites>();
    _emojiSprites->set_rasterizer(_emojiAdapter.get());
    _sceneBuilder.setEmojiSprites(_emojiSprites);
    _fontManager = Valdi::makeShared<snap::drawing::GlassFontManager>(
        *_logger, /*enableTextShaperCache=*/true, _emojiSprites);
    _fontManager->load();
    // A press is a tap however long it is held, as it is for a system button.
    auto gestures = snap::drawing::GesturesConfiguration::getDefault();
    gestures.singleTapTimeout = std::nullopt;
    _resources = Valdi::makeShared<snap::drawing::Resources>(_fontManager, _metrics.density, gestures, *_logger);
    _viewManager =
        Valdi::makeShared<snap::drawing::SnapDrawingViewManager>(_resources, _platform->platformType());
    _layerRoot = snap::drawing::makeLayer<snap::drawing::LayerRoot>(_resources);
    _layerListener = std::make_unique<LayerListener>(_link);
    _layerRoot->setListener(_layerListener.get());
    _textInput = Valdi::makeShared<TextInputAdapter>(_platform.get(), _link);
    _layerRoot->setTextInputHost(_textInput);
    _layerRoot->setSize(snap::drawing::Size::make(_metrics.widthPts, _metrics.heightPts), _metrics.density);

    _runtimeListener = std::make_shared<RuntimeListener>(_link);

    auto diskCache = Valdi::makeShared<Valdi::InMemoryDiskCache>();
    _runtimeManager = Valdi::makeShared<Valdi::RuntimeManager>(_dispatcher,
                                                               jsBridge,
                                                               diskCache,
                                                               nullptr,
                                                               nullptr,
                                                               _viewManager->getPlatformType(),
                                                               Valdi::ThreadQoSClassMax,
                                                               Valdi::Ref<Valdi::ILogger>(_logger),
                                                               /* enableDebuggerService */ false,
                                                               /* disableHotReloader */ true,
                                                               /* isStandalone */ true,
                                                               std::nullopt);
    _runtimeManager->postInit();
    registerImageLoading(diskCache);

    _viewManagerContext = _runtimeManager->createViewManagerContext(*_viewManager, false);
    // The runtime uses this only to choose among the density variants of a module's images, once
    // per module, and has no way to change it. Everything drawn at the surface's density follows
    // apply() instead; see relayoutForDensity().
    _runtime = _runtimeManager->createRuntime(_resourceLoader, static_cast<double>(_metrics.density));
    _runtime->setListener(_runtimeListener);
    // Before the root mounts: the kit imports the bridge as it loads.
    _hostBridge = Valdi::makeShared<HostBridge>();
    _hostBridge->setFocusMover([dispatcher = _dispatcher, link = _link](int32_t nodeId) {
        // Kept for the next step or key instead of done here: the app may be in the middle of a render.
        dispatcher->dispatch(new Valdi::DispatchFunction([link, nodeId]() {
                                 if (auto* session = link->session) {
                                     session->_focusRequest = nodeId;
                                     session->onNeedsProcessFrame();
                                 }
                             }),
                             false);
    });
    _hostBridge->setPlaceListener([dispatcher = _dispatcher, link = _link](const Valdi::StringBox& place) {
        dispatcher->dispatch(new Valdi::DispatchFunction([link, place]() {
                                 if (auto* session = link->session) {
                                     session->_platform->onPlaceChanged(place);
                                 }
                             }),
                             false);
    });
    _hostBridge->setImageSampler([queue = _imageQueue](const Valdi::Ref<snap::drawing::Image>& image,
                                                       int32_t side,
                                                       const Valdi::Ref<Valdi::ValueFunction>& done) {
        queue->async([image, side, done]() {
            (*done)(Valdi::ValueFunctionFlagsNeverCallSync, {sampledPixels(image.get(), side)});
        });
    });
    if (_platform->canPickImage()) {
        _hostBridge->setImagePicker([dispatcher = _dispatcher, link = _link](const Valdi::Ref<Valdi::ValueFunction>& done) {
            dispatcher->dispatch(new Valdi::DispatchFunction([link, done]() {
                                     if (auto* session = link->session) {
                                         session->_platform->pickImage([link, done](const Valdi::StringBox& url) {
                                             if (link->session != nullptr) {
                                                 (*done)(Valdi::ValueFunctionFlagsNeverCallSync,
                                                         {url.isEmpty() ? Valdi::Value::undefined() : Valdi::Value(url)});
                                             }
                                         });
                                     }
                                 }),
                                 false);
        });
    }
    _runtime->registerNativeModuleFactory(_hostBridge.toShared());
    // `valdi_core/src/Device`: this host has no platform integration to supply it, so it is
    // upstream's own module for such hosts, told the surface's size as it changes.
    _deviceModule = Valdi::makeShared<Valdi::DeviceModule>();
    syncDeviceModule();
    _runtime->registerNativeModuleFactory(_deviceModule.toShared());
    if (_runtime->getJavaScriptRuntime() != nullptr) {
        _runtime->getJavaScriptRuntime()->setDefaultViewManagerContext(_viewManagerContext);
    }
    _runtimeManager->applicationDidResume();
    mountRoot();
    return true;
}

// `<image>` sources: the app's own files, `file://`, `data:` and, where the platform makes requests,
// `http(s)://`. Upstream's loader does the work on a queue of its own and keeps what it decoded
// within a bound.
void EngineSession::registerImageLoading(const Valdi::Ref<Valdi::IDiskCache>& sessionFiles) {
    _runtimeManager->setRequestManager(_platform->httpRequestManager());
    _runtimeManager->registerBytesAssetLoader(Valdi::makeShared<ReadableFiles>(sessionFiles));

    _imageQueue = Valdi::DispatchQueue::create(STRING_LITERAL("NeoValdi Images"), Valdi::ThreadQoSClassNormal);
    auto imageLoader = Valdi::makeShared<snap::drawing::ImageLoader>(
        _imageQueue,
        *_logger,
        kImageCacheBytes,
        /* decodesOnLoad */ false,
        [platform = _platform](const Valdi::BytesView& bytes,
                               Valdi::Function<void(Valdi::Result<Valdi::Ref<snap::drawing::Image>>)> completion) {
            if (snap::drawing::Image::isSVG(bytes)) {
                int svgW = 0;
                int svgH = 0;
                if (auto sz = snap::drawing::getSVGSize(bytes); sz && sz.value().first > 0 && sz.value().second > 0) {
                    const int maxSide = std::max(sz.value().first, sz.value().second);
                    const int mul = (maxSide <= 128) ? 3 : (maxSide <= 256 ? 2 : 1);
                    svgW = sz.value().first * mul;
                    svgH = sz.value().second * mul;
                }
                completion(snap::drawing::Image::makeFromSVG(bytes, svgW, svgH));
                return;
            }
            platform->decodeImage(
                bytes,
                ImageTextures::kMaxSide,
                [completion = std::move(completion)](Valdi::Result<IHostPlatform::DecodedImage> decoded) {
                    if (decoded) {
                        completion(imageFromPixels(decoded.moveValue()));
                    } else {
                        completion(decoded.moveError());
                    }
                });
        });
    imageLoader->setReclamationInterval(kUnusedImageSeconds);
    _runtimeManager->getAssetLoaderManager()->registerAssetLoaderFactory(imageLoader);
}

void EngineSession::teardown() {
    if (_tornDown) {
        return;
    }
    assertEngineThread();
    _tornDown = true;

    // Stop listening: nothing the runtime or a queued task does from here on reaches the session.
    _link->session = nullptr;
    if (_runtime != nullptr) {
        _runtime->setListener(nullptr);
    }
    if (_layerRoot != nullptr) {
        _layerRoot->setListener(nullptr);
    }
    if (_textInput != nullptr) {
        _textInput->detach();
    }
    if (_hostBridge != nullptr) {
        _hostBridge->setFocusMover({});
        _hostBridge->setImageSampler({});
        _hostBridge->setImagePicker({});
    }
    if (_cursor != CursorShape::Default) {
        _cursor = CursorShape::Default;
        _platform->setCursor(_cursor);
    }

    // Run what is already queued while everything it may touch is still alive.
    drain();

    if (_layerRoot != nullptr) {
        _layerRoot->destroy();
    }
    // Before the runtime, whose teardown waits for its threads: one of them may itself be waiting
    // for this one.
    _platform->shutdownDispatcher();
    if (_runtimeManager != nullptr) {
        _runtimeManager->fullTeardown();
    }
    if (_imageQueue != nullptr) {
        _imageQueue->fullTeardown();
    }
    // A text layout that outlives the session finds no platform to draw emoji with.
    if (_emojiSprites != nullptr) {
        _emojiSprites->set_rasterizer(nullptr);
    }

    _viewNodeTree = nullptr;
    _hostBridge = nullptr;
    _deviceModule = nullptr;
    _runtime = nullptr;
    _runtimeListener = nullptr;
    _viewManagerContext = nullptr;
    _runtimeManager = nullptr;
    _layerRoot = nullptr;
    _layerListener = nullptr;
    _textInput = nullptr;
    _viewManager = nullptr;
    _resources = nullptr;
    _fontManager = nullptr;
    _resourceLoader = nullptr;
    _dispatcher = nullptr;
}

void EngineSession::drain() {
    for (int round = 0; round < 24; ++round) {
        if (_platform->drain() == 0) {
            break;
        }
    }
}

// The app rendered, or the tree was laid out again: elements may have come, gone or changed what
// they say, whether or not a pixel of the next frame differs. Off screen they still count: a
// screen reader reads the row a list built below its fold, and the state of a control that looks
// the same either way.
void EngineSession::markDirty() {
    _treeDirty = true;
    _accessibilityStale = true;
    wantFrame();
}

// Something changed that the next frame is to show. A host may be drawing none until it is asked.
void EngineSession::wantFrame() {
    _frameDirty = true;
    _platform->requestFrame();
}

void EngineSession::ensureRootLayerAttached() {
    if (_viewNodeTree == nullptr || _layerRoot == nullptr) {
        return;
    }
    auto rootView = _viewNodeTree->getRootView();
    auto rootLayer = snap::drawing::valdiViewToLayer(rootView);
    if (rootLayer != nullptr && _layerRoot->getContentLayer() != rootLayer) {
        _layerRoot->setContentLayer(rootLayer, snap::drawing::ContentLayerSizingModeMatchSize);
        _layerRoot->setSize(snap::drawing::Size::make(_metrics.widthPts, _metrics.heightPts), _metrics.density);
        _rootAttached = true;
        _frameDirty = true;
    }
}

void EngineSession::syncDeviceModule() {
    if (_deviceModule == nullptr) {
        return;
    }
    _deviceModule->setDisplaySize(static_cast<double>(_metrics.widthPts),
                                  static_cast<double>(_metrics.heightPts),
                                  static_cast<double>(_metrics.density));
    _deviceModule->setWindowSize(static_cast<double>(_metrics.widthPts), static_cast<double>(_metrics.heightPts));
}

void EngineSession::layoutTree() {
    syncDeviceModule();
    _viewNodeTree->setViewport(Valdi::Frame(0.0f, 0.0f, _metrics.widthPts, _metrics.heightPts));
    _viewNodeTree->setLayoutSpecs(Valdi::Size(_metrics.widthPts, _metrics.heightPts), Valdi::LayoutDirectionLTR);
}

void EngineSession::mountRoot() {
    _rootAttached = false;
    if (_viewNodeTree != nullptr && _layerRoot != nullptr) {
        _layerRoot->setContentLayer(nullptr, snap::drawing::ContentLayerSizingModeMatchSize);
    }
    if (_root.isNative()) {
        auto context = _runtime->getContextManager().createContext(
            /* handler */ nullptr, _viewManagerContext, /* deferRender */ false, STRING_LITERAL("native"));
        context->onCreate();
        _viewNodeTree = _runtime->createViewNodeTree(context);
    } else {
        auto viewModel = _root.makeViewModel(_metrics);
        _rootViewModel = viewModel != nullptr ? viewModel->toValue() : Valdi::Value();
        _viewNodeTree = _runtime->createViewNodeTreeAndContext(_viewManagerContext, _root.componentPath, viewModel);
    }
    _viewNodeTree->setRootViewWithDefaultViewClass();
    // The surface has the size it has, so the tree lays itself out whenever its layout changes.
    // Without this it asks to be given its size again, and says so to the listener only for a
    // change made inside one of its own updates: text typed into a field changes the size of its
    // element outside of any, and nothing would be laid out from then on.
    _viewNodeTree->setRetainsLayoutSpecsOnInvalidateLayout(true);
    layoutTree();
    drain();
    layoutTree();
    ensureRootLayerAttached();
    markDirty();
}

// Gives the root component the view model of the metrics in force, if it is not the one it has.
bool EngineSession::syncRootViewModel() {
    if (_viewNodeTree == nullptr || _viewNodeTree->getContext() == nullptr) {
        mountRoot();
        return true;
    }
    if (_root.isNative()) {
        // The app is told of the surface by its own host.
        return false;
    }
    auto viewModel = _root.makeViewModel(_metrics);
    auto value = viewModel != nullptr ? viewModel->toValue() : Valdi::Value();
    if (value == _rootViewModel) {
        return false;
    }
    _rootViewModel = std::move(value);
    _viewNodeTree->getContext()->setViewModel(viewModel);
    drain();
    markDirty();
    return true;
}

bool EngineSession::submitNativeEdits(const uint8_t* data, size_t size) {
    assertEngineThread();
    if (_tornDown || !_root.isNative() || _viewNodeTree == nullptr) {
        return false;
    }
    // Through the link: a callback may be called by a gesture or an animation that outlives the session.
    auto request = decodeNativeEdits(data,
                                     size,
                                     _runtime->getAttributeIds(),
                                     _viewManager->getPlatformType() == Valdi::PlatformTypeAndroid,
                                     [link = _link](uint32_t element, std::string_view name, std::string_view arguments) {
                                         if (link->session != nullptr) {
                                             link->session->_root.nativeEvents(element, name, arguments);
                                         }
                                     });
    if (!request) {
        _platform->log(Valdi::LogTypeError, request.error().toString());
        return false;
    }
    request.value()->setContextId(_viewNodeTree->getContext()->getContextId());
    _runtime->processRenderRequest(request.value());
    drain();
    ensureRootLayerAttached();
    markDirty();
    return true;
}

EngineSession::TextSize EngineSession::measureText(
    std::string_view text, std::string_view font, float maxWidthPts, int maxLines, float letterSpacingPts) {
    assertEngineThread();
    if (_tornDown) {
        return {};
    }
    constexpr float kUnbounded = 1e7f;
    const auto scale = _resources->getDisplayScale();
    auto& strings = Valdi::StringCache::getGlobal();
    auto resolved = _fontManager->getFontForName(strings.makeString(font), scale);
    if (!resolved) {
        _platform->log(Valdi::LogTypeError, resolved.error().toString());
        return {};
    }
    // In whole pixels, as the frame that the text gets will be.
    const float maxWidth = std::isfinite(maxWidthPts) ? std::round(std::max(0.0f, maxWidthPts) * scale) : kUnbounded;
    // As TextLayerClass::measureText measures a label for the layout of a TSX app.
    auto layout = snap::drawing::TextLayer::makeTextLayout(snap::drawing::Size::make(maxWidth, kUnbounded),
                                                           strings.makeString(text),
                                                           nullptr,
                                                           resolved.value(),
                                                           snap::drawing::TextAlignLeft,
                                                           snap::drawing::TextDecorationNone,
                                                           snap::drawing::TextOverflowEllipsis,
                                                           maxLines,
                                                           snap::drawing::TextLayoutLineHeight::multiple(1.0f),
                                                           letterSpacingPts,
                                                           /* isRightToLeft */ false,
                                                           /* adjustsFontSizeToFitWidth */ false,
                                                           /* minimumScaleFactor */ 0.0,
                                                           _resources->getRespectDynamicType(),
                                                           /* includeTextBlob */ false,
                                                           scale,
                                                           _resources->getDynamicTypeScale(),
                                                           _fontManager,
                                                           std::nullopt,
                                                           snap::drawing::TextEditingLayoutOptions());
    const auto size = layout->getBounds().size();
    TextSize measured;
    // A pixel more than its glyphs take, as a label is given: a frame rounded to whole pixels
    // would otherwise wrap a line that fits.
    measured.widthPts = size.width > 0 ? std::ceil(size.width + 1.0f) / scale : 0.0f;
    measured.heightPts = std::ceil(size.height) / scale;
    measured.baselinePts = -resolved.value()->metrics().ascent / scale;
    return measured;
}

void EngineSession::apply(const SurfaceMetrics& metrics) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    const SurfaceMetrics next = metrics.sanitized();
    const bool surfaceChanged = !next.sameSurface(_metrics);
    const bool densityChanged = next.density != _metrics.density;
    _metrics = next;

    if (surfaceChanged) {
        _resources->setDisplayScale(_metrics.density);
        _resources->setPixelsPerScreenPixel(_metrics.pixelsPerScreenPixel);
        _layerRoot->setSize(snap::drawing::Size::make(_metrics.widthPts, _metrics.heightPts), _metrics.density);
    }
    const bool hadRoot = _viewNodeTree != nullptr && _viewNodeTree->getContext() != nullptr;
    syncRootViewModel();
    if (!hadRoot) {
        // Mounting laid the tree out already.
        return;
    }
    if (densityChanged) {
        relayoutForDensity();
    }
    if (surfaceChanged) {
        layoutTree();
        drain();
        ensureRootLayerAttached();
        markDirty();
    }
    if (densityChanged) {
        placeViewsOnPixelGrid();
    }
}

// Has everything measured or resolved in pixels done again at the density in force, by the layout
// that follows: text is measured with fonts of whole pixels, and a text shadow is kept in pixels.
// Glyphs and emoji need nothing: both are kept by the pixel size they were drawn at, so the new
// density asks for new ones.
void EngineSession::relayoutForDensity() {
    static const std::vector<Valdi::StringBox> kResolvedInPixels = {STRING_LITERAL("textShadow")};
    _viewNodeTree->scheduleReapplyAttributesRecursive(kResolvedInPixels, /* invalidateMeasure */ true);
}

namespace {

// Gives the view of every node under `parent` its frame again. The rules are those by which the
// runtime itself hands a view its frame.
void placeViews(Valdi::ViewNode& parent, Valdi::ViewTransactionScope& scope) {
    for (auto* child : parent) {
        if (child->hasView() && !child->parentManagesChildFrames()) {
            scope.transaction().setViewFrame(
                child->getView(), child->getViewFrame(), child->isRightToLeft(), nullptr);
        }
        placeViews(*child, scope);
    }
}

} // namespace

// A view's frame is rounded to whole pixels when it is given to the view, and the runtime gives
// it again only when the layout changed, which another density alone does not do: an edge that
// was on a pixel would stay between two. A frame being animated goes to where it was headed.
void EngineSession::placeViewsOnPixelGrid() {
    _viewNodeTree->scheduleExclusiveUpdate([this]() {
        auto root = _viewNodeTree->getRootViewNode();
        if (root != nullptr) {
            placeViews(*root, _viewNodeTree->getCurrentViewTransactionScope());
        }
    });
    drain();
    markDirty();
}

void EngineSession::setReducedMotion(bool reduced) {
    assertEngineThread();
    if (!_tornDown) {
        _hostBridge->sendReducedMotion(reduced);
    }
}

void EngineSession::setDarkMode(bool dark) {
    assertEngineThread();
    if (_tornDown || _deviceModule == nullptr) {
        return;
    }
    auto* jsRuntime = _runtime->getJavaScriptRuntime();
    if (jsRuntime == nullptr) {
        _deviceModule->setDarkMode(dark);
        return;
    }
    // On the JavaScript queue, as upstream's standalone runtime does it: the app subscribes and
    // cancels there, so one that has cancelled by then is not called.
    jsRuntime->getJsDispatchQueue()->async([device = Valdi::weakRef(_deviceModule.get()), dark]() {
        if (auto module = device.lock()) {
            module->setDarkMode(dark);
        }
    });
    _platform->requestFrame();
}

void EngineSession::setKeyboardInset(float bottomPts) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    // Only noted. A platform reports its keyboard from wherever it learns of it, which can be
    // inside the session's own call to it (beginTextInput), where apply() would re-enter the
    // runtime; and the field's place is not final before the step lays the tree out.
    _pendingKeyboardInset = std::max(0.0f, bottomPts);
    wantFrame();
}

// Brings the keyboard part of the metrics up to date: the inset last reported, and the bottom of
// what has to stay clear of it in the field being edited, as it is laid out now. Run by every
// step, so the bottom follows the field when the page scrolls or is laid out again, the caret in
// a field too tall to show whole, and another field that takes over. The metrics are applied only
// when one of the two changed.
void EngineSession::syncKeyboardMetrics() {
    SurfaceMetrics next = _metrics;
    if (_pendingKeyboardInset.has_value()) {
        next.keyboardInset = *_pendingKeyboardInset;
        _pendingKeyboardInset.reset();
    }
    const auto& editing = _textInput->session();
    next.editingFieldBottom = 0.0f;
    if (next.keyboardInset > 0.0f && editing != nullptr) {
        const auto field = editing->getFieldLayoutFrame();
        next.editingFieldBottom = bottomToKeepClear(
            next, field.height(), field.bottom, editing->getCaretLayoutFrame().bottom);
    }
    if (!(next == _metrics)) {
        apply(next);
    }
}

void EngineSession::pointer(PointerAction action, float xPts, float yPts, double eventTimeMs) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    wantFrame();
    ensureRootLayerAttached();

    const bool startsGesture = action == PointerAction::Down;
    const auto wallNow = _platform->now();
    auto touchNow = wallNow;
    if (eventTimeMs > 0.0) {
        touchNow = snap::drawing::TimePoint::fromSeconds(
            _pointerTimeline.engineSeconds(wallNow.getTime(), eventTimeMs, startsGesture));
    }

    if (action == PointerAction::Cancel) {
        _layerRoot->cancelTouches();
        drain();
        return;
    }

    auto type = snap::drawing::TouchEventTypeMoved;
    if (action == PointerAction::Down) {
        type = snap::drawing::TouchEventTypeDown;
    } else if (action == PointerAction::Up) {
        type = snap::drawing::TouchEventTypeUp;
    }
    if (action == PointerAction::Down) {
        onPointerDown(xPts, yPts);
    }
    const auto delta = _pointerTimeline.advance(xPts, yPts, startsGesture);
    const auto event =
        makeTouchEvent(type, xPts, yPts, delta.dx, delta.dy, _layerRoot->resolveTouchTime(touchNow));
    _layerRoot->dispatchTouchEvent(event);
    drain();
}

void EngineSession::pointerPair(PairAction action, const PointerPair& pair, size_t index, double eventTimeMs) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    wantFrame();
    ensureRootLayerAttached();

    const auto wallNow = _platform->now();
    auto touchNow = wallNow;
    if (eventTimeMs > 0.0) {
        touchNow = snap::drawing::TimePoint::fromSeconds(
            _pointerTimeline.engineSeconds(wallNow.getTime(), eventTimeMs, /*startsGesture=*/false));
    }
    auto type = snap::drawing::TouchEventTypeMoved;
    if (action == PairAction::Added) {
        type = snap::drawing::TouchEventTypePointerDown;
    } else if (action == PairAction::Removed) {
        type = snap::drawing::TouchEventTypePointerUp;
    }
    // Where one finger goes on alone, its next move is counted from where it is now.
    const bool firstLifts = action == PairAction::Removed && index == 0;
    _pointerTimeline.advance(firstLifts ? pair.x1 : pair.x0, firstLifts ? pair.y1 : pair.y0, /*startsGesture=*/true);

    const auto first = snap::drawing::Point::make(pair.x0, pair.y0);
    snap::drawing::TouchEvent::PointerLocations pointers;
    pointers.emplace_back(first);
    pointers.emplace_back(snap::drawing::Point::make(pair.x1, pair.y1));
    // With two fingers the direction is the way from one to the other: pinches and turns are read from it.
    _layerRoot->dispatchTouchEvent(
        snap::drawing::TouchEvent(type,
                                  first,
                                  first,
                                  snap::drawing::Vector::make(pair.x1 - pair.x0, pair.y1 - pair.y0),
                                  2,
                                  index,
                                  pointers,
                                  _layerRoot->resolveTouchTime(touchNow),
                                  snap::drawing::Duration(0.0),
                                  nullptr));
    drain();
}

void EngineSession::wheel(float xPts, float yPts, float dxPts, float dyPts, double eventTimeMs) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    ensureRootLayerAttached();

    const auto wallNow = _platform->now();
    auto touchNow = wallNow;
    if (eventTimeMs > 0.0) {
        touchNow = snap::drawing::TimePoint::fromSeconds(
            _pointerTimeline.engineSeconds(wallNow.getTime(), eventTimeMs, /*startsGesture=*/false));
    }
    const auto event = makeTouchEvent(
        snap::drawing::TouchEventTypeWheel, xPts, yPts, dxPts, dyPts, _layerRoot->resolveTouchTime(touchNow));
    _layerRoot->dispatchTouchEvent(event);
    drain();
    wantFrame();
}

void EngineSession::hover(float u, float v) {
    assertEngineThread();
    _lightU = u;
    _lightV = v;
    wantFrame();
}

void EngineSession::pointerHover(float xPts, float yPts) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    ensureRootLayerAttached();
    _hoverPoint = snap::drawing::Point::make(xPts, yPts);
    // The light stays where the last press left it: a pointer passing over moves nothing.
    _layerRoot->dispatchHoverEvent(_hoverPoint);
    drain();
    updateCursor();
    wantFrame();
}

void EngineSession::pointerLeft() {
    assertEngineThread();
    if (_tornDown || !_hoverPoint.has_value()) {
        return;
    }
    _hoverPoint.reset();
    _layerRoot->dispatchHoverEvent(std::nullopt);
    drain();
    updateCursor();
    wantFrame();
}

namespace {

// The element a press at `point` would act on: the nearest element at or above the layer that
// takes the touch there which is pressable. Null when the touch lands on nothing that is.
Valdi::Ref<Valdi::ViewNode> pressableAt(snap::drawing::LayerRoot& layerRoot, const snap::drawing::Point& point) {
    auto content = layerRoot.getContentLayer();
    if (content == nullptr) {
        return nullptr;
    }
    auto layer = content->getLayerAtPoint(point);
    while (layer != nullptr) {
        if (auto node = snap::drawing::valdiViewNodeFromLayer(*layer); node != nullptr && isPressable(*node)) {
            return node;
        }
        if (layer == content) {
            break;
        }
        layer = Valdi::castOrNull<snap::drawing::Layer>(layer->getParent());
    }
    return nullptr;
}

// Whether a press at `point` would act on something beside `field` in the element holding both.
bool pressesBeside(snap::drawing::LayerRoot& layerRoot,
                   const snap::drawing::Point& point,
                   const Valdi::Ref<snap::drawing::Layer>& field) {
    auto pressed = pressableAt(layerRoot, point);
    if (pressed == nullptr || field == nullptr) {
        return false;
    }
    const auto holder = Valdi::castOrNull<snap::drawing::Layer>(field->getParent());
    // From the layer touched up: the pressable one has to come before the holder.
    auto layer = layerRoot.getContentLayer()->getLayerAtPoint(point);
    auto passedPressable = false;
    while (layer != nullptr && layer != holder) {
        passedPressable = passedPressable || snap::drawing::valdiViewNodeFromLayer(*layer) == pressed;
        layer = Valdi::castOrNull<snap::drawing::Layer>(layer->getParent());
    }
    return layer != nullptr && passedPressable;
}

// Whether a touch at `point` lands on `target`, on something inside it, or on something beside
// it in the same parent: a control's own lens or thumb lying over one of its parts does not put
// the part out of reach, where a sheet or a scrim over the page does.
bool touchReaches(snap::drawing::LayerRoot& layerRoot,
                  const snap::drawing::Point& point,
                  const Valdi::Ref<snap::drawing::Layer>& target) {
    auto content = layerRoot.getContentLayer();
    if (content == nullptr || target == nullptr) {
        return false;
    }
    const auto targetParent = Valdi::castOrNull<snap::drawing::Layer>(target->getParent());
    auto layer = content->getLayerAtPoint(point);
    while (layer != nullptr) {
        if (layer == target || (layer == targetParent && targetParent != content)) {
            return true;
        }
        if (layer == content) {
            break;
        }
        layer = Valdi::castOrNull<snap::drawing::Layer>(layer->getParent());
    }
    return false;
}

} // namespace

void EngineSession::gravity(float x, float y, float z) {
    assertEngineThread();
    if (_tornDown || _layerRoot == nullptr) {
        return;
    }
    if (_deviceTilt.gravity(x, y, z)) {
        _layerRoot->setDeviceTilt(_deviceTilt.tilt());
    }
}

void EngineSession::gravityStopped() {
    assertEngineThread();
    _deviceTilt.forget();
    if (!_tornDown && _layerRoot != nullptr) {
        _layerRoot->setDeviceTilt(_deviceTilt.tilt());
    }
}

EngineSession::GravityWanted EngineSession::wantsGravity() const {
    if (_tornDown || _layerRoot == nullptr || !_layerRoot->sensesDeviceTilt()) {
        return GravityWanted::No;
    }
    return _layerRoot->isTouchedForDeviceTilt() ? GravityWanted::YesAndTouched : GravityWanted::Yes;
}

// The pointer's shape follows what is under it, as Valdi's macOS host has it follow the
// gestures under it: text where a press would edit, a hand where it would activate.
void EngineSession::updateCursor() {
    auto shape = CursorShape::Default;
    if (_hoverPoint.has_value() && _layerRoot != nullptr) {
        if (auto node = pressableAt(*_layerRoot, *_hoverPoint); node != nullptr) {
            shape = roleOf(*node) == AccessibilityRole::Input ? CursorShape::Text : CursorShape::Pointer;
        }
    }
    if (shape != _cursor) {
        _cursor = shape;
        _platform->setCursor(shape);
    }
}

// A press of the pointer moves focus to what it lands on, without showing it: the next Tab
// goes on from there, and a ring appears only once a key is used.
void EngineSession::onPointerDown(float xPts, float yPts) {
    _keysInUse = false;
    _focusRequest = std::nullopt;
    const auto point = snap::drawing::Point::make(xPts, yPts);
    // A press outside the field being edited ends the editing, and with it the on-screen keyboard.
    // One on a button in the same capsule, which clears the text or shows it, does not.
    if (const auto session = _textInput->session(); session != nullptr) {
        const auto fieldFrame = session->getFieldFrame();
        if (!fieldFrame.isEmpty() && !fieldFrame.contains(point) &&
            pressesBeside(*_layerRoot, point, session->getFieldLayer())) {
            // The field keeps the focus too: a platform's control that lost it would end the editing.
            return;
        }
        if (fieldFrame.isEmpty() || !fieldFrame.contains(point)) {
            session->cancel();
        }
    }
    auto node = pressableAt(*_layerRoot, point);
    if (node == nullptr) {
        clearFocus();
        return;
    }
    _focusId = static_cast<int32_t>(node->getRawId());
    _hasFocus = true;
    _focusIndicated = false;
    syncFocusIndicator();
}

// Moves focus where the app asked for it since the last step or key.
void EngineSession::applyFocusRequest() {
    if (auto nodeId = std::exchange(_focusRequest, std::nullopt); nodeId.has_value()) {
        setFocus(*nodeId, /*showIndicator=*/_keysInUse);
    }
}

void EngineSession::clearFocus() {
    _hasFocus = false;
    _focusIndicated = false;
    syncFocusIndicator();
}

// Tells the kit where the focus ring goes, when that is not where it last was. Run by every
// step, so the ring follows its element as the page scrolls or is laid out again.
void EngineSession::syncFocusIndicator() {
    FocusIndicator next;
    if (_hasFocus && _viewNodeTree != nullptr) {
        auto node = _viewNodeTree->getViewNode(_focusId);
        if ((node == nullptr || !holdsFocus(*node)) && refocusAfterRebuild()) {
            node = _viewNodeTree->getViewNode(_focusId);
        }
        if (node == nullptr || !holdsFocus(*node)) {
            // The element went away, or is no longer a control, with the focus on it.
            _hasFocus = false;
            _focusIndicated = false;
            _hasFocusMemory = false;
        } else if (!_hasFocusMemory || _focusMemory.id != _focusId) {
            rememberFocus();
        }
        if (_hasFocus && _focusIndicated && node != nullptr && roleOf(*node) != AccessibilityRole::Input) {
            // A text field shows that it is being edited itself.
            const auto frame = visualFrameInRoot(*node);
            next.visible = frame.width > 0.0f && frame.height > 0.0f;
            next.x = frame.x;
            next.y = frame.y;
            next.width = frame.width;
            next.height = frame.height;
            if (auto layer = snap::drawing::valdiViewToLayer(node->getView()); layer != nullptr) {
                next.cornerRadius =
                    std::min(layer->getBorderRadius().topLeft(), std::min(frame.width, frame.height) * 0.5f);
            }
        }
    }
    if (next == _focusIndicator) {
        return;
    }
    _focusIndicator = next;
    _hostBridge->sendFocusIndicator(next);
    wantFrame();
}

// Keeps what the tree says of the focused element, while it says anything of it.
void EngineSession::rememberFocus() {
    if (!_hasFocus) {
        return;
    }
    for (const auto& entry : _accessibility) {
        if (entry.id == _focusId) {
            _focusMemory = entry;
            _hasFocusMemory = true;
            return;
        }
    }
}

// The focused element is gone. If the app built the same control anew, the same role and name,
// focus goes to it, to the nearest of several: pressing a control does not cost it the focus
// because the press made the app render it again. Returns whether focus was moved.
bool EngineSession::refocusAfterRebuild() {
    if (!_hasFocusMemory || _focusMemory.id != _focusId) {
        return false;
    }
    const auto remembered = _focusMemory;
    refreshAccessibility();
    const AccessibilityNode* best = nullptr;
    float bestDistance = 0.0f;
    for (const auto& entry : _accessibility) {
        if (!entry.focusable || entry.role != remembered.role || entry.label != remembered.label) {
            continue;
        }
        const float dx = (entry.x + entry.width * 0.5f) - (remembered.x + remembered.width * 0.5f);
        const float dy = (entry.y + entry.height * 0.5f) - (remembered.y + remembered.height * 0.5f);
        const float distance = dx * dx + dy * dy;
        if (best == nullptr || distance < bestDistance) {
            best = &entry;
            bestDistance = distance;
        }
    }
    if (best == nullptr) {
        return false;
    }
    _focusId = best->id;
    _focusMemory = *best;
    return true;
}

void EngineSession::setFocus(int32_t nodeId, bool showIndicator) {
    if (_viewNodeTree == nullptr) {
        return;
    }
    auto node = _viewNodeTree->getViewNode(nodeId);
    if (node == nullptr || !isPressable(*node)) {
        return;
    }
    const bool moved = !_hasFocus || _focusId != nodeId;
    // The field being edited loses the keyboard with the focus.
    if (moved && _textInput->session() != nullptr) {
        _textInput->session()->cancel();
        drain();
    }
    _focusId = nodeId;
    _hasFocus = true;
    _focusIndicated = showIndicator;
    // As Valdi's own accessibility focus does on every platform: what is focused is on screen.
    const bool editsText = roleOf(*node) == AccessibilityRole::Input;
    _viewNodeTree->withLock([&]() {
        node->ensureFrameIsVisibleWithinParentScrolls(_viewNodeTree->getCurrentViewTransactionScope(), !editsText);
    });
    drain();
    if (editsText && moved) {
        // Focus on a text field is the caret in it.
        tapNode(nodeId);
    }
    syncFocusIndicator();
    wantFrame();
}

// Presses an element as a finger would, in the middle of what shows of it: touch down, touch up.
// This is how Valdi's Android accessibility delegate performs a click, and it is all a control
// needs to know of keys and screen readers: its own tap handler runs. Nothing is pressed when
// something else would take the touch there.
void EngineSession::tapNode(int32_t nodeId) {
    if (_viewNodeTree == nullptr || _layerRoot == nullptr) {
        return;
    }
    auto node = _viewNodeTree->getViewNode(nodeId);
    if (node == nullptr || !isPressable(*node)) {
        return;
    }
    ensureRootLayerAttached();
    if (roleOf(*node) == AccessibilityRole::Slider) {
        // A touch in its middle would set it there.
        return;
    }
    const auto visible = clippedTo(visualFrameInRoot(*node), _metrics.widthPts, _metrics.heightPts);
    if (visible.width <= 0.0f || visible.height <= 0.0f) {
        return;
    }
    const float x = visible.x + visible.width * 0.5f;
    const float y = visible.y + visible.height * 0.5f;
    const auto layer = snap::drawing::valdiViewToLayer(node->getView());
    if (!touchReaches(*_layerRoot, snap::drawing::Point::make(x, y), layer)) {
        return;
    }
    if (auto field = Valdi::castOrNull<snap::drawing::EditableTextLayer>(layer); field != nullptr) {
        // A finger puts the caret where it taps; this press is nowhere in the text, so the caret
        // stays where it was left.
        field->setFocused(true);
        drain();
        wantFrame();
        return;
    }
    const auto up = _layerRoot->resolveTouchTime(_platform->now());
    const auto down = snap::drawing::TimePoint::fromSeconds(up.getTime() - kSyntheticTapSeconds);
    _layerRoot->dispatchTouchEvent(makeTouchEvent(snap::drawing::TouchEventTypeDown, x, y, 0.0f, 0.0f, down));
    drain();
    _layerRoot->dispatchTouchEvent(makeTouchEvent(snap::drawing::TouchEventTypeUp, x, y, 0.0f, 0.0f, up));
    drain();
    wantFrame();
}

// A field began editing, by a tap or by focus: it is the focused element. Found by where the
// field is, since the field and the tree know nothing of each other.
void EngineSession::onTextInputBegan() {
    const auto& editing = _textInput->session();
    if (editing == nullptr || _layerRoot == nullptr) {
        return;
    }
    const auto frame = editing->getFieldFrame();
    auto node = pressableAt(*_layerRoot, snap::drawing::Point::make((frame.left + frame.right) * 0.5f, (frame.top + frame.bottom) * 0.5f));
    if (node != nullptr && roleOf(*node) == AccessibilityRole::Input) {
        _focusId = static_cast<int32_t>(node->getRawId());
        _hasFocus = true;
    }
}

// Whether the focused element can be used now: it is among what the accessibility tree offers,
// which leaves out what is under a modal surface or on a page that is away.
bool EngineSession::focusIsReached() {
    if (!_hasFocus) {
        return false;
    }
    refreshAccessibility();
    return offersFocusTo(_accessibility, _focusId);
}

bool EngineSession::key(const KeyEvent& event) {
    assertEngineThread();
    if (_tornDown || _viewNodeTree == nullptr) {
        return false;
    }
    drain();
    applyFocusRequest();
    _keysInUse = true;
    if (_textInput->takeBegan()) {
        onTextInputBegan();
    }
    const bool editing = _textInput->session() != nullptr;
    // Focus stays on a control that a modal surface has covered, to be there when the surface
    // goes, but no key acts on it meanwhile: the surface's own handlers are asked instead.
    const bool focusReached = !editing && focusIsReached();
    if (!event.modified) {
        switch (event.key) {
            case Key::Tab: {
                refreshAccessibility();
                const int index = nextFocusIndex(_accessibility, _focusId, _hasFocus, !event.shift);
                if (index < 0) {
                    break;
                }
                setFocus(_accessibility[static_cast<size_t>(index)].id, /*showIndicator=*/true);
                return true;
            }
            case Key::Enter:
            case Key::Space:
                // In a field these are text, and the input method's.
                if (focusReached) {
                    _focusIndicated = true;
                    auto focused = _viewNodeTree->getViewNode(_focusId);
                    if (focused != nullptr && !isPressedRole(roleOf(*focused))) {
                        // Nothing presses a slider: the key is its control's, with the rest.
                        syncFocusIndicator();
                        break;
                    }
                    tapNode(_focusId);
                    syncFocusIndicator();
                    return true;
                }
                break;
            case Key::ArrowLeft:
            case Key::ArrowRight:
            case Key::ArrowUp:
            case Key::ArrowDown:
            case Key::Home:
            case Key::End:
                // Among radios that share a parent, the arrows move the choice, as they do in a
                // group of radio buttons on every platform: focus goes to the neighbour and
                // presses it. At the end of the group the key does nothing, and is not the app's.
                if (focusReached) {
                    auto focused = _viewNodeTree->getViewNode(_focusId);
                    if (focused != nullptr && roleOf(*focused) == AccessibilityRole::Radio) {
                        refreshAccessibility();
                        const int index = radioNeighbourIndex(_accessibility, _focusId, event.key);
                        if (index >= 0) {
                            const auto id = _accessibility[static_cast<size_t>(index)].id;
                            setFocus(id, /*showIndicator=*/true);
                            tapNode(id);
                            syncFocusIndicator();
                        } else {
                            _focusIndicated = true;
                            syncFocusIndicator();
                        }
                        return true;
                    }
                    // A key used on the focused control shows where the focus is.
                    _focusIndicated = true;
                    syncFocusIndicator();
                }
                break;
            case Key::Escape:
                if (editing) {
                    textInputCancel();
                    return true;
                }
                break;
            default:
                break;
        }
    }
    // Not the session's: the app's, through the kit, with the element that has focus. The keys of
    // a field being edited are the field's, except for the vertical arrows when what is open says
    // it acts on them: a list that narrows as its field is typed in.
    const bool claimed = editing && !event.modified && !event.shift &&
                         (event.key == Key::ArrowUp || event.key == Key::ArrowDown) &&
                         _hostBridge->claimsKeysWhileEditing();
    if (!editing || claimed) {
        std::optional<int32_t> focusId;
        bool rightToLeft = false;
        if (focusReached || (editing && _hasFocus)) {
            if (auto focused = _viewNodeTree->getViewNode(_focusId); focused != nullptr) {
                focusId = _focusId;
                rightToLeft = focused->isRightToLeft();
            }
        }
        _hostBridge->sendKey(event, focusId, rightToLeft, editing);
        drain();
        wantFrame();
    }
    return claimed;
}

void EngineSession::accessibilityFocus(int32_t nodeId, bool showIndicator) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    drain();
    setFocus(nodeId, showIndicator);
}

void EngineSession::accessibilityActivate(int32_t nodeId) {
    assertEngineThread();
    if (_tornDown || _viewNodeTree == nullptr) {
        return;
    }
    drain();
    auto node = _viewNodeTree->getViewNode(nodeId);
    if (node == nullptr || !isPressable(*node)) {
        return;
    }
    // What is pressed is on screen first, where it stands at once: the press goes where it is.
    _viewNodeTree->withLock([&]() {
        node->ensureFrameIsVisibleWithinParentScrolls(_viewNodeTree->getCurrentViewTransactionScope(), false);
    });
    drain();
    _focusId = nodeId;
    _hasFocus = true;
    tapNode(nodeId);
    syncFocusIndicator();
}

void EngineSession::setAccessibilityObserved(bool observed) {
    assertEngineThread();
    _accessibilityObserved = observed;
    if (observed) {
        _accessibilityStale = true;
        wantFrame();
    }
}

namespace {

// Walks the runtime's accessibility tree under `parent`, in its own order, into `out`.
// `scrollReach` is whether a touch reaches the nearest scroll around `parent`, which is what
// puts an element that is scrolled out of view within reach.
struct AccessibilityWalk {
    snap::drawing::LayerRoot& layerRoot;
    float surfaceWidth;
    float surfaceHeight;
    std::vector<AccessibilityNode>& out;
    // What scrollReaches found of each element asked about: the rows of a list all ask the same.
    std::unordered_map<Valdi::ViewNode*, bool> reachedByScroll = {};

    // Whether a touch lands on what shows of `node`.
    bool touched(Valdi::ViewNode& node, const Valdi::Frame& frame) const {
        const auto visible = clippedTo(frame, surfaceWidth, surfaceHeight);
        if (visible.width <= 0.0f || visible.height <= 0.0f || !node.hasView()) {
            return false;
        }
        return touchReaches(layerRoot,
                            snap::drawing::Point::make(visible.x + visible.width * 0.5f,
                                                       visible.y + visible.height * 0.5f),
                            snap::drawing::valdiViewToLayer(node.getView()));
    }

    // Whether the nearest scroll around `node` can be reached by a touch, itself or by scrolling
    // the scrolls around it in turn. An element with no scroll around it is where it is.
    bool scrollReaches(Valdi::ViewNode& node) {
        const auto parent = node.getParent();
        if (parent == nullptr) {
            return false;
        }
        const auto known = reachedByScroll.find(parent.get());
        if (known != reachedByScroll.end()) {
            return known->second;
        }
        const bool scrolls = parent->getCanScrollDistance(Valdi::ScrollDirectionTopToBottom) > 0.0f ||
                             parent->getCanScrollDistance(Valdi::ScrollDirectionBottomToTop) > 0.0f ||
                             parent->getCanScrollDistance(Valdi::ScrollDirectionLeftToRight) > 0.0f ||
                             parent->getCanScrollDistance(Valdi::ScrollDirectionRightToLeft) > 0.0f;
        const bool reached =
            (scrolls && touched(*parent, parent->computeVisualFrameInRoot())) || scrollReaches(*parent);
        reachedByScroll.emplace(parent.get(), reached);
        return reached;
    }

    void walk(Valdi::ViewNode& parent, int32_t container = 0) {
        for (auto* child : parent.getAccessibilityChildrenRecursive()) {
            if (out.size() >= kMaxAccessibilityNodes) {
                return;
            }
            if (child->getAccessibilityNavigation() == Valdi::AccessibilityNavigationIgnored) {
                // An element with an id is in the runtime's tree even then, for automation.
                continue;
            }
            const bool isShown = emit(*child, container);
            // A group's children are its own to hand out; a passthrough's came with it.
            if (child->isAccessibilityContainer() && !child->isAccessibilityPassthrough()) {
                walk(*child, isShown ? static_cast<int32_t>(child->getRawId()) : container);
            }
        }
    }

    // What the labels inside `node` say, in their order: the name of a control that was given
    // none, as a button with a caption in it has that caption for a name.
    static void appendContent(Valdi::ViewNode& node, std::string& out, int depth) {
        if (depth > 6 || out.size() > 120) {
            return;
        }
        for (size_t i = 0, count = node.getChildCount(); i < count; ++i) {
            auto* child = node.getChildAt(i);
            if (child == nullptr) {
                continue;
            }
            if (roleOf(*child) == AccessibilityRole::Text) {
                auto text = child->getAccessibilityLabel().slowToString();
                if (text.empty()) {
                    text = child->getAccessibilityValue().slowToString();
                }
                if (!text.empty()) {
                    if (!out.empty()) {
                        out += ' ';
                    }
                    out += text;
                }
            } else {
                appendContent(*child, out, depth + 1);
            }
        }
    }

    // Whether `node` is an element of the tree: it is then added to it.
    bool emit(Valdi::ViewNode& node, int32_t container) {
        AccessibilityNode entry;
        entry.container = container;
        entry.role = roleOf(node);
        entry.label = node.getAccessibilityLabel().slowToString();
        entry.value = node.getAccessibilityValue().slowToString();
        if (entry.role == AccessibilityRole::Text && entry.label.empty()) {
            // A label says what it shows.
            entry.label = std::move(entry.value);
            entry.value.clear();
        }
        entry.identifier = node.getAccessibilityId().slowToString();
        if (entry.role == AccessibilityRole::View && entry.label.empty() && entry.identifier.empty()) {
            // Nothing to say, nothing to press and nobody who asks for it: structure only.
            return false;
        }
        const auto frame = node.computeVisualFrameInRoot();
        const bool interactive = isInteractiveRole(entry.role);
        const bool onSurface = clippedTo(frame, surfaceWidth, surfaceHeight).width > 0.0f &&
                               clippedTo(frame, surfaceWidth, surfaceHeight).height > 0.0f;
        entry.hittable = interactive ? touched(node, frame) : onSurface;
        const bool reached = entry.hittable || (interactive && scrollReaches(node));
        if (!reached) {
            // Not there for anyone: under a modal surface, off the edge.
            return false;
        }
        if (interactive && entry.label.empty()) {
            appendContent(node, entry.label, 0);
        }
        entry.id = static_cast<int32_t>(node.getRawId());
        if (auto parent = node.getParent(); parent != nullptr) {
            entry.group = static_cast<int32_t>(parent->getRawId());
        }
        entry.hint = node.getAccessibilityHint().slowToString();
        entry.disabled = node.getAccessibilityStateDisabled();
        entry.selected = node.getAccessibilityStateSelected();
        entry.liveRegion = node.getAccessibilityStateLiveRegion();
        entry.focusable = interactive && !entry.disabled && node.isAccessibilityFocusable();
        entry.x = frame.x;
        entry.y = frame.y;
        entry.width = frame.width;
        entry.height = frame.height;
        out.push_back(std::move(entry));
        return true;
    }
};

} // namespace

namespace {

const char* roleName(AccessibilityRole role) {
    switch (role) {
        case AccessibilityRole::Slider:
            return "slider";
        case AccessibilityRole::Input:
            return "text field";
        case AccessibilityRole::Link:
            return "link";
        case AccessibilityRole::CheckBox:
            return "checkbox";
        case AccessibilityRole::Radio:
            return "radio";
        case AccessibilityRole::KeyboardKey:
            return "key";
        default:
            return "button";
    }
}

} // namespace

// Logs each control of the tree that has nothing to be called by, once: neither a label of its
// own nor text inside it, so a screen reader can only say "button". Whoever wrote the control is
// told where it is; nothing else can tell them, since the name may come from the control's
// content and is known only here.
void EngineSession::reportNamelessControls() {
    for (const auto& node : _accessibility) {
        if (_namelessReported.size() >= kMaxNamelessReports) {
            return;
        }
        if (!isInteractiveRole(node.role) || !node.label.empty() ||
            std::find(_namelessReported.begin(), _namelessReported.end(), node.id) != _namelessReported.end()) {
            continue;
        }
        _namelessReported.push_back(node.id);
        char message[224];
        std::snprintf(message,
                      sizeof(message),
                      "Accessibility: the %s at (%.0f, %.0f), %.0f by %.0f points, has no name. Give it an "
                      "accessibilityLabel, or a label inside it.",
                      roleName(node.role),
                      static_cast<double>(node.x),
                      static_cast<double>(node.y),
                      static_cast<double>(node.width),
                      static_cast<double>(node.height));
        _platform->log(Valdi::LogTypeWarn, message);
    }
}

// Walks the tree now and, if it is not the one last handed out, hands it out.
void EngineSession::refreshAccessibility() {
    _accessibilityStale = false;
    _accessibilityWalkedAt = _platform->now().getTime();
    if (_viewNodeTree == nullptr || _layerRoot == nullptr || _viewNodeTree->getRootViewNode() == nullptr) {
        return;
    }
    std::vector<AccessibilityNode> nodes;
    nodes.reserve(_accessibility.size());
    AccessibilityWalk walk{*_layerRoot, _metrics.widthPts, _metrics.heightPts, nodes};
    walk.walk(*_viewNodeTree->getRootViewNode());
    if (nodes == _accessibility) {
        return;
    }
    _accessibility = std::move(nodes);
    ++_accessibilityRevision;
    reportNamelessControls();
    rememberFocus();
    if (_accessibilityObserved) {
        _platform->accessibilityChanged();
    }
}

// Keeps the tree a platform observes up to date: walked again once the app has rendered, the
// tree was laid out or the screen has changed, no more often than every
// kAccessibilityWalkIntervalSeconds however long that goes on, and not while a scroll moves. A
// step in which none of them happened walks nothing.
void EngineSession::syncAccessibility() {
    if (!_accessibilityObserved || !_accessibilityStale) {
        return;
    }
    const double now = _platform->now().getTime();
    const double sinceWalk = now - _accessibilityWalkedAt;
    const bool scrollMoves = now - _scrollMovedAt < kScrollStillSeconds && sinceWalk < kAccessibilityMostWaitSeconds;
    if (sinceWalk < kAccessibilityWalkIntervalSeconds || scrollMoves) {
        // Not yet: a host that draws on demand is asked for the frame that will.
        _platform->requestFrame();
        return;
    }
    refreshAccessibility();
}

void EngineSession::textInputUpdate(std::string_view utf8Text, TextRange selection, TextRange composing) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    if (auto session = _textInput->session(); session != nullptr) {
        session->update(Valdi::StringCache::getGlobal().makeString(utf8Text),
                        snap::drawing::TextInputRange{selection.start, selection.end},
                        snap::drawing::TextInputRange{composing.start, composing.end});
    }
    drain();
    markDirty();
}

bool EngineSession::textInputCommit() {
    assertEngineThread();
    if (_tornDown) {
        return false;
    }
    bool typesNewline = false;
    if (auto session = _textInput->session(); session != nullptr) {
        typesNewline = session->commit();
        // The app hears of the return key in the drain, and may end the editing there.
        drain();
        typesNewline = typesNewline && _textInput->session() == session;
    }
    drain();
    wantFrame();
    return typesNewline;
}

void EngineSession::textInputCancel() {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    if (auto session = _textInput->session(); session != nullptr) {
        session->cancel();
    }
    drain();
    wantFrame();
}

snap::drawing::Rect EngineSession::textInputFieldFrame() const {
    assertEngineThread();
    if (_tornDown || _textInput->session() == nullptr) {
        return snap::drawing::Rect::makeEmpty();
    }
    return _textInput->session()->getFieldFrame();
}

EngineSession::TextSelectionGeometry EngineSession::textInputSelectionGeometry() const {
    assertEngineThread();
    TextSelectionGeometry geom;
    if (_tornDown || _textInput->session() == nullptr) {
        return geom;
    }
    const auto session = _textInput->session();
    const auto field = session->getFieldLayer();
    if (field == nullptr) {
        return geom;
    }
    const auto frame = session->getFieldFrame();
    if (frame.isEmpty()) {
        return geom;
    }
    const auto sel = field->getSelection();
    geom.active = true;
    geom.hasSelection = !sel.isEmpty();
    geom.fieldFrame = frame;
    geom.selection = TextRange{sel.start, sel.end};

    const auto rects = field->getSelectionRects();
    if (!rects.empty()) {
        float minX = rects.front().left;
        float minY = rects.front().top;
        float maxX = rects.front().right;
        float maxY = rects.front().bottom;
        for (const auto& r : rects) {
            minX = std::min(minX, r.left);
            minY = std::min(minY, r.top);
            maxX = std::max(maxX, r.right);
            maxY = std::max(maxY, r.bottom);
        }
        geom.anchorRect = snap::drawing::Rect::makeLTRB(
            frame.left + minX, frame.top + minY, frame.left + maxX, frame.top + maxY);
        geom.startHandle = snap::drawing::Point::make(frame.left + rects.front().left, frame.top + rects.front().top);
        geom.endHandle = snap::drawing::Point::make(frame.left + rects.back().right, frame.top + rects.back().bottom);
    } else if (const auto caret = field->getCaretRect()) {
        geom.anchorRect = snap::drawing::Rect::makeLTRB(
            frame.left + caret->left, frame.top + caret->top, frame.left + caret->right, frame.top + caret->bottom);
    } else {
        geom.anchorRect = frame;
    }
    return geom;
}

int32_t EngineSession::textInputOffsetAt(float xPts, float yPts) const {
    assertEngineThread();
    if (_tornDown || _textInput->session() == nullptr) {
        return 0;
    }
    return _textInput->session()->getOffsetAtPoint(snap::drawing::Point::make(xPts, yPts));
}

int32_t EngineSession::textInputOffsetAfter(int32_t offset, snap::drawing::TextCaretMotion motion) const {
    assertEngineThread();
    if (_tornDown || _textInput->session() == nullptr) {
        return offset;
    }
    return _textInput->session()->getOffsetAfterMotion(offset, motion);
}

bool EngineSession::textInputScroll(float deltaXPts, float deltaYPts) {
    assertEngineThread();
    if (_tornDown || _textInput->session() == nullptr || !_textInput->session()->scrollBy(deltaXPts, deltaYPts)) {
        return false;
    }
    wantFrame();
    return true;
}

FrameResult EngineSession::stepAndBuild() {
    assertEngineThread();
    FrameResult result{false, &_scene, &_atlas, 0.0f};
    if (_tornDown) {
        return result;
    }

    const auto t0 = std::chrono::steady_clock::now();
    drain();
    ensureRootLayerAttached();
    if (!_rootAttached && _viewNodeTree != nullptr) {
        layoutTree();
        ensureRootLayerAttached();
    }
    // After what was queued has run and been laid out, so the field is where this frame has it.
    syncKeyboardMetrics();
    applyFocusRequest();
    if (_textInput->takeBegan()) {
        onTextInputBegan();
    }
    syncAccessibility();

    const bool animationPending = _layerRoot->needsProcessFrame();
    if (!_frameDirty && !_treeDirty && !animationPending) {
        return result;
    }
    _frameDirty = false;
    _treeDirty = false;

    _layerRoot->stepFrameDirect(_platform->now());
    drain();
    // The ring is told where its element is after the step moved it and before the scene is
    // built, so that the two are drawn together.
    const bool wasDirty = _frameDirty;
    syncFocusIndicator();
    if (_frameDirty && !wasDirty) {
        drain();
    }
    if (_layerRoot->needsProcessFrame()) {
        _frameDirty = true;
    }

    _atlas.begin_frame();
    _emojiSprites->begin_frame();
    _sceneBuilder.setPointerNormalized(_lightU, _lightV);
    _sceneBuilder.buildScene(
        *_layerRoot, _scene, _atlas, _metrics.widthPts, _metrics.heightPts, _metrics.density);
    // An emoji whose size is changing was drawn from the picture of another size: the scene is
    // built again next frame, until the platform has drawn the size it settles at.
    if (_emojiSprites->wants_frame()) {
        _frameDirty = true;
    }
    reportAtlasShortfall();

    // Many steps change nothing on screen: a finger resting on the glass, a gesture still being
    // recognised, a state change that renders the same tree. A host presents only a scene that
    // differs from the one it was last given, or whose glyphs still need uploading.
    const uint64_t sceneHash = _scene.content_hash();
    const bool atlasChanged = _atlas.is_dirty() || _atlas.is_color_dirty();
    const bool hashChanged = (_presentedSceneHash != sceneHash);
    if (!hashChanged && !atlasChanged) {
        return result;
    }
    _presentedSceneHash = sceneHash;
    // What is on screen changed with no render behind it, as under a scroll or an animation:
    // elements are elsewhere, and what is under a still pointer may have changed.
    _accessibilityStale = true;
    if (_sceneBuilder.scrollIsMoving()) {
        _scrollMovedAt = _platform->now().getTime();
    }
    updateCursor();

    result.changed = true;
    result.buildMs = static_cast<float>(
        std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
    return result;
}

bool EngineSession::needsFrame() const {
    if (_tornDown) {
        return false;
    }
    // The accessibility tree is brought up to date by the step after the one that made it stale.
    const bool accessibilityWaits = _accessibilityObserved && _accessibilityStale;
    return _frameDirty || _treeDirty || accessibilityWaits || (_layerRoot != nullptr && _layerRoot->needsProcessFrame());
}

// Says so when glyphs or images are missing from the frame just built because the atlas has no
// room for them; once, until there has been room for everything again.
void EngineSession::reportAtlasShortfall() {
    if (_atlas.wants_frame()) {
        // The atlas can put it right by packing again, which takes another frame.
        _frameDirty = true;
        return;
    }
    const AtlasShortfall& shortfall = _atlas.shortfall();
    if (shortfall.count != 0 && !_atlasShortfallReported) {
        VALDI_ERROR(*_logger,
                    "The sprite atlas is full: {} glyphs or images are missing from this frame, the largest {}x{} px",
                    shortfall.count, shortfall.width, shortfall.height);
    }
    _atlasShortfallReported = shortfall.count != 0;
}

const std::vector<FramePlanStep>& EngineSession::planFrame(const FramePlanInputs& inputs) {
    assertEngineThread();
    return _framePlanner.plan(_scene, inputs);
}

void EngineSession::invalidatePresentation() {
    assertEngineThread();
    _presentedSceneHash.reset();
    _atlas.mark_all_dirty();
    wantFrame();
}

void EngineSession::externalPictureChanged() {
    assertEngineThread();
    const auto shown = std::any_of(
        _scene.batches.begin(), _scene.batches.end(), [](const auto& batch) { return batch.texture_id != 0; });
    if (shown) {
        _presentedSceneHash.reset();
        wantFrame();
    }
}

void EngineSession::onContextRendered() {
    markDirty();
}

// The tree has laid itself out by now, in the transaction that created the views.
void EngineSession::onContextLayoutBecameDirty() {
    if (_viewNodeTree != nullptr) {
        ensureRootLayerAttached();
        markDirty();
    }
}

void EngineSession::onNeedsProcessFrame() {
    wantFrame();
}

} // namespace valdi_glass::host
