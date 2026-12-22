#include "snap_drawing/cpp/Text/SkFontMgrSingleton.hpp"

namespace snap::snap_drawing {

sk_sp<SkFontMgr> getSkFontMgrSingleton() {
    static sk_sp<SkFontMgr> kFontMgr = SkFontMgr::MakeSkipSystemFontMgr();
    return kFontMgr;
}

} // namespace snap::snap_drawing
