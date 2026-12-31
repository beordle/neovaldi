#pragma once

#include <cstdint>
#include <array>
#include <vector>

#include "valdi_glass/scene.hpp"
#include "valdi_glass/tilt.hpp"

namespace valdi_glass {

// Whether `next`, the step after `step`, blurs another part of the same picture. All such steps in a row
// are one pass: what a pass leaves of its target outside of what it draws is not to be read, and a pass
// costs a phone something however little it draws. (A pyramid's own levels keep what is outside: they
// are only targets where a pass can be held to a part of one.)
inline bool goes_on_with_pass(const FramePlanStep& step, const FramePlanStep& next) {
    const bool blurs = step.kind == static_cast<uint32_t>(FrameStepKind::BlurDown) || step.kind == static_cast<uint32_t>(FrameStepKind::BlurUp);
    const auto dst = static_cast<FrameTarget>(step.dst);
    const bool is_level = dst == FrameTarget::PyramidLevel1 || dst == FrameTarget::PyramidLevel2 ||
                          dst == FrameTarget::PyramidLevel3 || dst == FrameTarget::PyramidLevel4;
    return blurs && !is_level && next.kind == step.kind && next.src == step.src && next.dst == step.dst &&
           next.pyramid == step.pyramid && next.blur_offset == step.blur_offset;
}

// Whether `next`, the step after `step`, copies another part of the same capture.
inline bool goes_on_with_capture(const FramePlanStep& step, const FramePlanStep& next) {
    return step.kind == static_cast<uint32_t>(FrameStepKind::CopyToPyramid) && next.kind == step.kind &&
           next.src == step.src && next.pyramid == step.pyramid && next.level == step.level;
}

// What a renderer tells the planner about itself before each frame.
struct FramePlanInputs {
    // kFrameLost* bits: what the renderer no longer holds of the frames it executed before.
    uint32_t lost = 0;
    // The renderer's backdrop pyramids are built by downsampling alone: levels 1..3 are the
    // Half, Quarter and Eighth targets themselves, without the two upsampling passes that
    // smooth levels 1 and 2. A capture is then three blur passes instead of five, and its
    // levels 1 and 2 are less blurred and blockier. A capability of the renderer (the native
    // renderer's RGBA8 profile on Android), stated here so that the plan, not the renderer,
    // holds the chain and its reach.
    bool down_only_pyramid = false;
    // The renderer has the Content and Composite targets (FrameTarget) and keeps them from frame
    // to frame. The plan then draws the Background and Content layers into Content and the
    // Overlay layer over a copy of it in Composite, redraws only the parts of each that changed,
    // and says which part of what it presents changed. Without it the plan draws every frame in
    // full into the scene target. Like the other capability it may change from one plan to the
    // next; nothing is kept across the change.
    bool retained_layers = false;
    // The renderer has a pipeline for quads of one plain colour (QuadVariant::Simple). A Quad
    // batch that can be drawn by it then says so in its step; without it every Quad batch is
    // QuadVariant::Full. The two pipelines draw such a batch alike.
    bool simple_quad_pipeline = false;
    // The renderer can draw into the Quarter target and scale it up over a whole target. A
    // frame whose first draw is a wallpaper (one mesh gradient of the Background layer over the
    // whole screen, without rounded corners) then starts from that gradient drawn at a quarter
    // of the resolution (FrameStepKind::DrawBatchQuarterRes) instead of a clear and a draw: a
    // sixteenth of the fragments, and a softer picture. The background is what the renderer
    // drew, so a plan made with this and one made without are different frames.
    bool quarter_res_wallpaper = false;
    // With down_only_pyramid: the renderer's blur passes can render straight into levels 1..3
    // of a pyramid (FrameTarget::PyramidLevel1..3). A capture is then the copy of level 0 and
    // three passes, without the Half, Quarter and Eighth targets and the three copies out of
    // them.
    bool pyramid_levels_are_targets = false;
    // Damage is redrawn, copied and reported in rectangles whose edges are multiples of this
    // many pixels (grown outwards, held to the target), for a GPU that renders in tiles and
    // loads and stores whole ones. 0 or 1: as it is. There is no measured value yet.
    uint32_t damage_tile_px = 0;
};

struct FrameTargetSize {
    uint32_t w = 1;
    uint32_t h = 1;
};

// Decides how a scene becomes a frame, once, for every renderer: the order its batches are drawn
// in, when what has been drawn is captured as the backdrop of what follows and over which part
// of the screen, which blur passes build that capture and how far each reaches, which batches
// read which capture, which fragment variant a glass batch is drawn with, whether the
// background is drawn or taken from the frame before, and which JFA distance fields are built.
//
// The result is a flat list of steps (FramePlanStep and FrameStepKind, in abi/scene_abi.json).
// A renderer holds the GPU resources the steps name and executes them in order. It makes none
// of those decisions itself, so two renderers cannot come to differ in them.
//
// What cannot draw is not planned: a batch none of whose instances reaches the target (as far as
// its vertex stage draws, the k*DrawPad* numbers below) has no step, a JFA glass that does not has
// neither a draw nor a field, and a capture is planned only where something that is drawn reads
// it. The same goes for what something opaque lies over: the page behind a sheet that fills the
// window (find_what_is_hidden). A batch that is not drawn still counts in every other decision exactly as if it were
// (which capture the batches after it read, whether a glass lies over an earlier one), so the
// frame is the same picture with or without it.
//
// A capture is one or a few rectangles (PixelRegion): a bar at the top and one at the bottom, not
// all that is between them.
//
// The planner remembers what the frames it planned left behind in the renderer (the background
// pyramid, the JFA fields, and for a renderer with retained layers the Content and Composite
// targets and the capture the overlay reads), so each plan must be executed, once, before the
// next is asked for, and a renderer that loses any of it says so in FramePlanInputs::lost.
//
// Retained layers (FramePlanInputs::retained_layers). What is kept, and when it is used again:
//   - The Content target holds the Background and Content layers. It is kept as it is while
//     background_hash() and content_layer_hash() are what they were. When they are not, the
//     instances of the layers are compared with those they were drawn from, in paint order, and
//     the damage is where an instance that changed, came or went can draw. Each damaged
//     rectangle is started again from the background and every content batch that reaches it is
//     drawn into it, clipped to it. The layers are drawn whole instead when the damage is most
//     of the screen, and when a content glass or blur reads a capture of the content beneath it (an
//     overlapping glass, or in a scene of ColorModel::Display anything that lies on content): such a capture cannot be taken from a target that already holds what
//     is drawn above it.
//   - A damaged rectangle starts from the Background pyramid while that holds this background,
//     and otherwise from the Background layer drawn again inside it, which takes an opaque
//     instance beneath all of the rectangle: nothing else would clear what was there. A page
//     is mostly Background layer (GlassScene::active_layer: what comes before the first glass),
//     so this is what keeps a page with one thing moving in it from being drawn whole.
//   - The Background pyramid is a capture of the whole background only when that has held still
//     for a frame. Of one that changed, only what is read of it is captured
//     (held_background_region_).
//   - When most of the content changes from one frame to the next, as under a scroll, nothing of
//     it will be used again, and keeping it apart from the overlay would only cost the copy: the
//     overlay is then drawn straight over it, in the Content target, which is held no longer
//     (drawn_through_). The first frame that changes less draws both whole and keeps them.
//   - The Composite target holds Content with the Overlay layer over it. Its damage is the
//     content's damage, where an overlay instance changed, and every overlay instance that
//     reads the backdrop within reach of the content's damage: a pixel of the capture depends
//     on the content up to capture_reach_px() away, so glass shows a change beneath it well
//     outside the rectangle that changed. Each damaged rectangle is copied from Content and
//     every overlay batch that reaches it is drawn into it, clipped to it.
//   - The Local pyramid holds the capture of Content the overlay reads. It is taken again
//     only where the content changed, grown by the same reach, and whole when the overlay
//     reads beyond what was captured.
//   - The plan ends with one Damage step for each rectangle of what it presents that changed,
//     then Present. A plan for a scene in which nothing changed is that Present alone: the
//     renderer still has to show the frame it was asked for, but a host that knows the scene
//     did not change (GlassScene::content_hash) need not ask for one.
// A scene whose batches are not in layer order (Background, then Content, then Overlay) is
// planned without retained layers, whole into the scene target.
class FramePlanner {
public:
    // The size of the scene target, in pixels, for a scene's viewport and scale factor.
    static FrameTargetSize target_size(const GlassScene& scene);

    // The steps that render `scene`. The list is the planner's and lasts until the next call.
    const std::vector<FramePlanStep>& plan(const GlassScene& scene, const FramePlanInputs& inputs = {});

    // How far around a glass, JFA glass or variable blur the backdrop is read (refraction,
    // shadow), in points, at the least. It covers the shadow (drawn up to kGlassDrawPadYPts from
    // the glass and read 6 points further) and the refraction of a glass whose refract_strength
    // is below about 25.
    static constexpr double kBackdropReadPadPts = 40.0;
    // How far a glass reads the backdrop beyond its rectangle for each unit of refract_strength,
    // in points: glass_fs displaces a fragment inside the glass by at most
    // refract_strength * 1.22 (press pulse) * 1.15 (outer bend) * 1.08 (dispersion), jfa_comp_fs
    // by refract_strength * 1.11. Nothing bounds refract_strength, so the pad follows it.
    static constexpr double kGlassRefractReachPerStrength = 1.22 * 1.15 * 1.08;
    static constexpr double kJfaRefractReachPerStrength = 1.11;
    static constexpr double kRefractReachSlackPts = 1.0;
    // The pad of one glass: kBackdropReadPadPts, or what its refraction reaches when that is more.
    static double backdrop_read_pad(const GlassInstance& glass);
    static double backdrop_read_pad(const JfaGlassInstance& glass);

    // The blur passes of a capture (shaders/valdi_glass.wgsl, blur_down_fs and blur_up_fs). The
    // plan gives each pass its sample offset; the shape of each kernel is the shader's, and
    // tests/scene_test.cpp checks that the shader still has the shape written here.
    static constexpr float kBlurOffsetHalf = 1.5f;
    static constexpr float kBlurOffsetQuarter = 2.2f;
    static constexpr float kBlurOffsetEighth = 2.5f;
    static constexpr float kBlurOffsetSixteenth = 2.5f;
    // Level 4 is Sixteenth smoothed at its own size, a blur of about 12 points on a screen of three
    // pixels a point: fitted to what a phone shows through a menu.
    static constexpr float kBlurOffsetBlur4 = 1.8f;
    static constexpr float kBlurOffsetBlur2 = 2.2f;
    static constexpr float kBlurOffsetBlur1 = 1.4f;
    // blur_down_fs: from this offset on, five taps, the far ones `offset` source texels from the
    // centre; below it thirteen, the far ones 2 * kBlurDownWideTapScale * offset away.
    static constexpr double kBlurDownNarrowFromOffset = 1.8;
    static constexpr double kBlurDownWideTapScale = 0.65;
    // blur_up_fs: nine taps about the source texel centre at or before the sample, the far ones
    // kBlurUpFarTap * offset source texels from it.
    static constexpr double kBlurUpFarTap = 2.0;
    // How far a downsampling pass reads its source from the centre of a texel it renders, in
    // whole source texels: that centre is on a texel edge, the far tap is `tap` away and the
    // linear filter takes the texel beyond it.
    static constexpr uint32_t blur_down_reach(double offset) {
        const double tap = offset >= kBlurDownNarrowFromOffset ? offset : 2.0 * kBlurDownWideTapScale * offset;
        return static_cast<uint32_t>(tap + 0.5) + 1u;
    }
    // The pad a pass's source needs, in its own texels, for the pass to render `pad` texels
    // beyond the region: twice the pad and the reach for a downsampling pass (its source has
    // twice the texels). For an upsampling pass, half the pad, the far tap rounded up to a whole
    // texel, and one for the texel centre the taps are counted from and the filter.
    static constexpr uint32_t blur_down_source_pad(uint32_t pad, double offset) { return 2u * pad + blur_down_reach(offset); }
    static constexpr uint32_t blur_up_source_pad(uint32_t pad, double offset) {
        const double tap = kBlurUpFarTap * offset;
        const uint32_t whole = static_cast<uint32_t>(tap);
        return (pad + 1u) / 2u + (static_cast<double>(whole) < tap ? whole + 1u : whole) + 1u;
    }

    // How the picture of a group is blurred. The more it spreads the smaller it is made first, with a small
    // blur each time, so that few texels are left to weigh for each pixel in the end.
    struct GroupBlur {
        static constexpr uint32_t kMostLevels = 4; // As small as Sixteenth.
        static constexpr float kDownOffset = 2.0f;
        static constexpr double kMostRadius = 4.0;
        uint32_t levels = 0;  // How many times it is halved.
        double radius = 0.0;  // Two standard deviations of what is left to do, in texels of what it is then.
        double reach = 0.0;   // How far a pixel reads, in pixels of the target.
        // `spread`: two standard deviations in pixels of the target.
        static GroupBlur of(double spread);
        // How far around a pixel the picture halved `level` times is read.
        double reach_into(uint32_t level) const;
    };

    // The same for an upsampling kernel over a source with texels of the target's own size.
    static constexpr uint32_t blur_level_source_pad(uint32_t pad, double offset) { return pad + blur_up_source_pad(0, offset); }

    // How far beyond the region being captured each blur pass renders, in texels of its own
    // target. A pass clears its target, so it must only ever read texels the pass before it
    // rendered. Working back from the last pass, with each kernel's reach in texels of its
    // source: Blur1 is kept 2 texels beyond the region; it reaches 5 into Blur2 (so 6); Blur2
    // reaches 6 into Eighth (so 9); Eighth reaches 4 into Quarter, Quarter and Half reach 3 into
    // their sources, plus one texel for rounding between levels (so 23 and 50). Inside the
    // region the result is therefore the same as a capture of the whole screen.
    static constexpr uint32_t kPadLevel0 = 16;
    static constexpr uint32_t kPadHalf = 50;
    static constexpr uint32_t kPadQuarter = 23;
    static constexpr uint32_t kPadEighth = 9;
    static constexpr uint32_t kPadBlur2 = 6;
    static constexpr uint32_t kPadBlur1 = 2;
    // A glass that blurs past this level makes every capture of its frame one level deeper, and
    // each pass reach further. Blur4 is kept 2 texels beyond the region; it reaches 5 into
    // Sixteenth, which has texels of the same size (7), Sixteenth 4 into Eighth (2 * 7 + 4, plus one
    // for rounding: 19), Eighth 4 into Quarter (43) and Quarter 3 into Half (90).
    static constexpr float kUsualBlurLod = 3.0f;
    static constexpr uint32_t kPadWideHalf = 90;
    static constexpr uint32_t kPadWideQuarter = 43;
    static constexpr uint32_t kPadWideEighth = 19;
    static constexpr uint32_t kPadSixteenth = 7;
    static constexpr uint32_t kPadBlur4 = 2;
    // The same for a pyramid that is only downsampled (FramePlanInputs::down_only_pyramid),
    // where Eighth, Quarter and Half are the levels that are read: Eighth is kept 2 texels
    // beyond the region; it reaches 4 into Quarter (2 * 2 + 4, plus one for rounding: 9); Quarter
    // reaches 3 into Half (2 * 9 + 3 + 1: 22).
    static constexpr uint32_t kPadDownOnlyHalf = 22;
    static constexpr uint32_t kPadDownOnlyQuarter = 9;
    static constexpr uint32_t kPadDownOnlyEighth = 2;

    // How far from a pixel of the scene a texel of a capture of it can depend on that pixel, in
    // scene pixels: the capture of a region is exact given the Half target kPadHalf texels
    // around it (above), and a texel of Half covers two scene pixels and reaches 3 beyond them;
    // the rest is for rounding.
    static constexpr uint32_t capture_reach_px(bool down_only_pyramid, bool wide_blur = false) {
        return 2u * (wide_blur ? kPadWideHalf : down_only_pyramid ? kPadDownOnlyHalf : kPadHalf) + 8u;
    }

    // How far beyond its rectangle an instance can draw, in points; the numbers of the vertex
    // stages of shaders/valdi_glass.wgsl (quad_vs, shadow_vs, glass_vs, glass_fg_vs,
    // jfa_comp_vs). A sprite, mesh gradient or variable blur stays inside its rectangle.
    static constexpr double kQuadDrawPadPts = 1.5;
    static constexpr double kQuadGlowDrawPadPts = 2.0;   // Plus the glow: edge_width.
    static constexpr double kShadowDrawPadPts = 4.0;     // Plus 2.5 times the blur.
    static constexpr double kGlassDrawPadXPts = 18.0;    // A frosted glass and its shadow; 3 for the others.
    static constexpr double kGlassDrawPadYPts = 24.0;
    static constexpr double kJfaDrawPadPts = 32.0;

    // Damage is redrawn as at most this many rectangles; rectangles nearer than
    // kDamageMergeGapPts are redrawn as one. Damage of three quarters of the target or more
    // is redrawn as the whole of it.
    static constexpr size_t kMaxDamageRects = 4;
    static constexpr double kDamageMergeGapPts = 24.0;
    // More changed rectangles than this are first gathered by where they lie, into the cells of a
    // grid of kDamageGridSide by kDamageGridSide over the target (the rectangles whose centre is
    // in a cell become one), so that merging never works on more than this many: a scroll that
    // moves a thousand instances costs one pass over them.
    static constexpr size_t kDamageGridSide = 8;
    static constexpr size_t kMaxDamageRectsToMerge = kDamageGridSide * kDamageGridSide;
    // How many pairs of rectangles the last plan compared while merging damage. For tests.
    size_t damage_comparisons() const { return damage_comparisons_; }

    // Whether every quad of a Quad batch can be drawn by the pipeline that has no gradient,
    // glow border or keycap shading (QuadVariant::Simple). A gradient is one of colour or of
    // alpha alone. The plan of a renderer with that pipeline says which each batch is drawn
    // with (FramePlanStep::variant); a renderer does not ask this itself.
    static bool quad_batch_is_simple(const GlassScene& scene, const DrawBatch& batch);

private:
    // A region of the scene target in pixels, x1 and y1 exclusive; `any` is false when there
    // is none.
    struct PixelRect {
        uint32_t x0 = 0, y0 = 0, x1 = 0, y1 = 0;
        bool any = false;
    };

    // Where the backdrop is read, or a pyramid holds a capture: a few rectangles that are captured one
    // by one. Glass at the top of the screen and glass at its bottom do not make it all be blurred.
    struct PixelRegion {
        static constexpr size_t kMost = 4;
        std::array<PixelRect, kMost> rects;
        size_t count = 0;
        bool any() const { return count != 0; }
        const PixelRect* begin() const { return rects.data(); }
        const PixelRect* end() const { return rects.data() + count; }
        bool contains(const PixelRect& rect) const;
        bool contains(const PixelRegion& region) const;
    };

    // What a JFA distance field depends on: for a glyph mask, where the glyph is in the atlas
    // and which of the glyphs that have been there it is; for a procedural shape, its kind alone.
    struct JfaFieldKey {
        uint32_t shape_kind = 0;
        uint32_t atlas_serial = 0;
        float uv[4] = {0.0f, 0.0f, 0.0f, 0.0f};
        bool operator==(const JfaFieldKey& o) const;
    };
    struct JfaField {
        JfaFieldKey key;
        uint32_t slot = 0;
        // A glass of the plan being made is drawn with it.
        bool used = false;
    };
    // A rectangle in points, in double.
    struct RectD {
        double x, y, w, h;
    };
    // Where a step draws: the target, and the part of it the step is held to (none: all of it).
    struct DrawInto {
        FrameTarget target = FrameTarget::Scene;
        PixelRect rect;
    };
    // One thing a layer draws, as far as damage goes: an instance, or a whole glass batch (whose
    // glasses are drawn by one variant chosen for all of them).
    struct LayerItem {
        // What it is drawn from; two items with the same key draw the same pixels.
        uint64_t key = 0;
        // Never the same as the frame before: it shows an external texture.
        bool changes_always = false;
        // The batch of the scene being planned it belongs to.
        uint32_t batch = 0;
        // Where it can draw, and where it reads the backdrop (none when it does not).
        PixelRect bounds;
        PixelRect reads;
    };

    PixelRegion backdrop_read_region(const GlassScene& scene, size_t first, size_t end, CompositorLayer layer, bool background_only = false) const;
    void add_to(PixelRegion& region, const PixelRect& rect) const;
    PixelRegion to_capture(const PixelRegion& reads, const PixelRegion& held, const PixelRect& stale) const;
    uint64_t capture_cost(const PixelRect& rect) const;
    size_t overlap_span_end(const GlassScene& scene, size_t first) const;
    bool overlaps_content_seen_through_glass(const GlassScene& scene, size_t batch_index) const;
    bool lies_on_content(const GlassScene& scene, size_t batch_index) const;
    void note_content_seen_through_glass(const GlassScene& scene, const DrawBatch& batch);
    void capture(FramePyramid pyramid, const PixelRegion& region, FrameTarget src);
    void draw_glass(const GlassScene& scene, uint32_t batch_index, FramePyramid backdrop, const DrawInto& into);
    void draw_jfa(const GlassScene& scene, const DrawBatch& batch, FramePyramid backdrop, const DrawInto& into);
    bool draw_batch(const GlassScene& scene, uint32_t batch_index, FramePyramid backdrop, const DrawInto& into);
    // Batches [first, end), which are one group's, and where its picture is.
    struct GroupRun {
        size_t first = 0;
        size_t end = 0;
        PixelRect bounds; // Where it is something.
        PixelRect read;   // What putting it on what is beneath reads.
    };
    // Of the batches being drawn in order: up to where their groups are in the Groups target of a level, and
    // up to where they have been put on what they are on. The runs are kept for their storage only.
    struct GroupsDrawn {
        size_t held_end = 0;
        size_t drawn_end = 0;
        std::vector<GroupRun> runs;
        void forget() { held_end = drawn_end = 0; }
    };
    bool draw_grouped(const GlassScene& scene, size_t batch_index, size_t end, uint32_t level, const DrawInto& into);
    PixelRect spread(PixelRect rect, double pad) const;
    static PixelRect clipped(const GlassScene& scene, const GroupLook& look, PixelRect rect);
    static PixelRect held_to(PixelRect rect, const PixelRect& held);
    PixelRect group_bounds(const GlassScene& scene, size_t first, size_t end, uint32_t level, const DrawInto& into) const;
    PixelRect instance_bounds(const GlassScene& scene, BatchKind kind, uint32_t index) const;
    bool batch_reaches_target(const GlassScene& scene, const DrawBatch& batch) const;
    void find_batches_that_draw(const GlassScene& scene);
    void find_what_is_hidden(const GlassScene& scene);
    void find_own_captures(const GlassScene& scene);
    void add_covers(const GlassScene& scene, size_t batch_index);
    PixelRect opaque_part(const GlassScene& scene, const RectD& r, float radius, float squircle_n, uint32_t clip_id, bool wide) const;
    bool is_hidden(size_t batch_index, uint32_t k) const { return !hidden_.empty() && hidden_[hidden_first_[batch_index] + k] != 0; }
    bool is_quarter_res_wallpaper(const GlassScene& scene, const DrawBatch& batch) const;
    uint32_t jfa_slot_for(const JfaFieldKey& key, bool& build);
    bool draw_in_order(const GlassScene& scene, const FramePlanInputs& inputs, size_t end, FrameTarget target, uint64_t background,
                       const PixelRegion& background_reads);

    // Retained layers.
    void plan_retained(const GlassScene& scene, const FramePlanInputs& inputs, size_t overlay_first);
    void forget_layers();
    PixelRect pixel_rect(const GlassScene& scene, const RectD& r, double pad_x, double pad_y) const;
    void collect_items(const GlassScene& scene, size_t first, size_t end, CompositorLayer layer, std::vector<LayerItem>& items) const;
    static bool diff_items(const std::vector<LayerItem>& before, const std::vector<LayerItem>& now, std::vector<PixelRect>& damage);
    bool merge_damage(const GlassScene& scene, std::vector<PixelRect>& damage);
    bool layer_draws(const GlassScene& scene, size_t first, size_t end, CompositorLayer layer) const;
    bool holds_background(uint64_t background, const PixelRegion& region) const;
    PixelRegion background_read_region(const GlassScene& scene, size_t overlay_first) const;
    bool background_cover(const GlassScene& scene, const PixelRect& rect, size_t end, size_t& batch) const;
    bool redraw_background_in_part(const GlassScene& scene, size_t overlay_first, uint64_t background);
    void redraw(const GlassScene& scene, const std::vector<LayerItem>& items, size_t first, size_t end, CompositorLayer layer,
                FramePyramid backdrop, const DrawInto& into);

    std::vector<FramePlanStep> steps_;
    FrameTargetSize target_;
    // The capabilities of the plan being made (FramePlanInputs).
    bool down_only_pyramid_ = false;
    // Whether the captures of the frame have a fourth level (kUsualBlurLod).
    bool wide_blur_ = false;
    bool simple_quad_pipeline_ = false;
    bool quarter_res_wallpaper_ = false;
    bool pyramid_levels_are_targets_ = false;
    uint32_t damage_tile_px_ = 0;
    // For each batch of the scene being planned, whether an instance of it can draw in the
    // target where it is seen.
    std::vector<uint8_t> batch_draws_;
    // For each instance of the scene being planned, whether opaque things drawn after it lie over all of
    // it, so that nothing of it is ever seen; and where the instances of each batch start in that. Empty
    // when nothing is hidden.
    std::vector<uint8_t> hidden_;
    std::vector<uint32_t> hidden_first_;
    // For each batch, whether it reads a capture of what a content glass lies on, not the background; and
    // whether it is a variable blur that reads one of what itself lies on.
    static constexpr uint8_t kBlurReadsOwnCapture = 2;
    std::vector<uint8_t> reads_own_capture_;
    // An opaque part of the layer being looked at, and the batch it is of.
    struct Cover {
        PixelRect rect;
        size_t batch = 0;
    };
    std::vector<Cover> covers_;
    // A capture that a glass of it may take, before that batch, and where it is read, as far as the blur carries.
    struct CaptureRead {
        size_t batch = 0;
        PixelRect rect;
    };
    std::vector<CaptureRead> capture_reads_;
    std::array<GroupsDrawn, kMaxGroupLevels> groups_drawn_;
    // The background_hash() of the scene whose background the renderer's Background pyramid
    // holds, or 0 when it holds none that can be reused.
    uint64_t held_background_ = 0;
    // The part of the target that pyramid is a capture of.
    PixelRegion held_background_region_;
    // The fields the renderer holds, least recently used first.
    std::vector<JfaField> jfa_fields_;
    // A plan with more distinct fields than there are slots builds those that do not fit into
    // one slot, one after the other, and that slot's field is not held afterwards: the slot,
    // and what the plan last built into it.
    bool jfa_spill_ = false;
    uint32_t jfa_spill_slot_ = 0;
    JfaFieldKey jfa_spill_key_;
    // The effects, and the glasses that are not nested in another, that the plan being made has drawn
    // so far in the Content layer. Kept between plans for its storage only.
    std::vector<Footprint> seen_through_glass_;

    // Retained layers. All of it is forgotten by a plan made without them.
    // The Content target holds the Background and Content layers of a scene with this
    // background_hash() and content_layer_hash() (either may be 0), drawn from content_items_.
    bool content_held_ = false;
    uint64_t content_background_ = 0;
    uint64_t held_content_ = 0;
    std::vector<LayerItem> content_items_;
    // What the Background layer of the scene planned last was drawn from.
    std::vector<LayerItem> background_items_;
    // The two lists of items, and content_background_, are those of the scene planned last,
    // whether or not the Content target still holds it.
    bool items_known_ = false;
    // The scene planned last was drawn through: its overlay (held_overlay_) is in the Content
    // target too, over a scene of content_background_ and held_content_.
    bool drawn_through_ = false;
    // The Composite target holds Content with an Overlay layer of this overlay_layer_hash()
    // over it, drawn from overlay_items_.
    bool composite_held_ = false;
    uint64_t held_overlay_ = 0;
    std::vector<LayerItem> overlay_items_;
    // The part of the Local pyramid that is a capture of Content as it is now.
    PixelRegion local_capture_;
    // What the last plan presented: Content or Composite; Scene when neither can be built on.
    FrameTarget shown_ = FrameTarget::Scene;
    // The target size the kept layers were drawn with.
    FrameTargetSize layers_target_;
    // Storage of the plan being made.
    std::vector<LayerItem> items_scratch_;
    std::vector<LayerItem> background_items_scratch_;
    std::vector<PixelRect> background_damage_;
    std::vector<PixelRect> content_damage_;
    std::vector<PixelRect> composite_damage_;
    std::vector<PixelRect> damage_cells_;
    size_t damage_comparisons_ = 0;
};

// The planner's pads, checked against the kernels: each pass's source is rendered at least as
// far as the pass reads it. Changing an offset or a kernel without the pads fails here.
static_assert(FramePlanner::kPadBlur2 >= FramePlanner::blur_up_source_pad(FramePlanner::kPadBlur1, FramePlanner::kBlurOffsetBlur1));
static_assert(FramePlanner::kPadEighth >= FramePlanner::blur_up_source_pad(FramePlanner::kPadBlur2, FramePlanner::kBlurOffsetBlur2));
static_assert(FramePlanner::kPadSixteenth >= FramePlanner::blur_level_source_pad(FramePlanner::kPadBlur4, FramePlanner::kBlurOffsetBlur4));
static_assert(FramePlanner::kPadWideEighth >= FramePlanner::blur_down_source_pad(FramePlanner::kPadSixteenth, FramePlanner::kBlurOffsetSixteenth));
static_assert(FramePlanner::kPadWideQuarter >= FramePlanner::blur_down_source_pad(FramePlanner::kPadWideEighth, FramePlanner::kBlurOffsetEighth));
static_assert(FramePlanner::kPadWideHalf >= FramePlanner::blur_down_source_pad(FramePlanner::kPadWideQuarter, FramePlanner::kBlurOffsetQuarter));
static_assert(FramePlanner::capture_reach_px(true, true) >= FramePlanner::blur_down_source_pad(FramePlanner::kPadWideHalf, FramePlanner::kBlurOffsetHalf));
static_assert(FramePlanner::kPadQuarter >= FramePlanner::blur_down_source_pad(FramePlanner::kPadEighth, FramePlanner::kBlurOffsetEighth));
static_assert(FramePlanner::kPadHalf >= FramePlanner::blur_down_source_pad(FramePlanner::kPadQuarter, FramePlanner::kBlurOffsetQuarter));
static_assert(FramePlanner::kPadDownOnlyQuarter >= FramePlanner::blur_down_source_pad(FramePlanner::kPadDownOnlyEighth, FramePlanner::kBlurOffsetEighth));
static_assert(FramePlanner::kPadDownOnlyHalf >= FramePlanner::blur_down_source_pad(FramePlanner::kPadDownOnlyQuarter, FramePlanner::kBlurOffsetQuarter));
static_assert(FramePlanner::capture_reach_px(false) >= FramePlanner::blur_down_source_pad(FramePlanner::kPadHalf, FramePlanner::kBlurOffsetHalf));
static_assert(FramePlanner::capture_reach_px(true) >= FramePlanner::blur_down_source_pad(FramePlanner::kPadDownOnlyHalf, FramePlanner::kBlurOffsetHalf));

} // namespace valdi_glass
