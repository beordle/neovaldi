#pragma once

#include <cstdint>
#include <vector>

#include "valdi_glass/scene.hpp"

namespace valdi_glass {

// What a renderer tells the planner about itself before each frame.
struct FramePlanInputs {
    // TextAtlas::reset_epoch(): which packing of the glyph atlas the scene's atlas coordinates
    // are in. A field built from a glyph mask is only good for the packing it was built from.
    uint32_t atlas_epoch = 0;
    // kFrameLost* bits: what the renderer no longer holds of the frames it executed before.
    uint32_t lost = 0;
    // The renderer's backdrop pyramids are built by downsampling alone: levels 1..3 are the
    // Half, Quarter and Eighth targets themselves, without the two upsampling passes that
    // smooth levels 1 and 2. A capture is then three blur passes instead of five, and its
    // levels 1 and 2 are less blurred and blockier. A capability of the renderer (the native
    // renderer's RGBA8 profile on Android), stated here so that the plan, not the renderer,
    // holds the chain and its reach.
    bool down_only_pyramid = false;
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
// The planner remembers what the frames it planned left behind in the renderer (the background
// pyramid, the JFA fields), so each plan must be executed, once, before the next is asked for,
// and a renderer that loses any of it says so in FramePlanInputs::lost.
class FramePlanner {
public:
    // The size of the scene target, in pixels, for a scene's viewport and scale factor.
    static FrameTargetSize target_size(const GlassScene& scene);

    // The steps that render `scene`. The list is the planner's and lasts until the next call.
    const std::vector<FramePlanStep>& plan(const GlassScene& scene, const FramePlanInputs& inputs = {});

    // How far around a glass, JFA glass or variable blur the backdrop is read (refraction,
    // shadow), in points.
    static constexpr double kBackdropReadPadPts = 40.0;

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
    // The same for a pyramid that is only downsampled (FramePlanInputs::down_only_pyramid),
    // where Eighth, Quarter and Half are the levels that are read: Eighth is kept 2 texels
    // beyond the region; it reaches 4 into Quarter (2 * 2 + 4, plus one for rounding: 9); Quarter
    // reaches 3 into Half (2 * 9 + 3 + 1: 22).
    static constexpr uint32_t kPadDownOnlyHalf = 22;
    static constexpr uint32_t kPadDownOnlyQuarter = 9;
    static constexpr uint32_t kPadDownOnlyEighth = 2;

private:
    // A region of the scene target in pixels, x1 and y1 exclusive; `any` is false when there
    // is none.
    struct PixelRect {
        uint32_t x0 = 0, y0 = 0, x1 = 0, y1 = 0;
        bool any = false;
    };

    // What a JFA distance field depends on: for a glyph mask, where the glyph is in the atlas
    // and which packing of the atlas that is; for a procedural shape, its kind alone.
    struct JfaFieldKey {
        uint32_t shape_kind = 0;
        uint32_t atlas_epoch = 0;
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

    PixelRect backdrop_read_region(const GlassScene& scene, size_t first, size_t end, CompositorLayer layer) const;
    size_t overlap_span_end(const GlassScene& scene, size_t first) const;
    void capture(FramePyramid pyramid, const PixelRect* region);
    void draw_glass(const GlassScene& scene, uint32_t batch_index, FramePyramid backdrop);
    void draw_jfa(const GlassScene& scene, const DrawBatch& batch, FramePyramid backdrop, uint32_t atlas_epoch);
    uint32_t jfa_slot_for(const JfaFieldKey& key, bool& build);

    std::vector<FramePlanStep> steps_;
    FrameTargetSize target_;
    // FramePlanInputs::down_only_pyramid of the plan being made.
    bool down_only_pyramid_ = false;
    // The background_hash() of the scene whose background the renderer's Background pyramid
    // holds, or 0 when it holds none that can be reused.
    uint64_t held_background_ = 0;
    // The fields the renderer holds, least recently used first.
    std::vector<JfaField> jfa_fields_;
    // A plan with more distinct fields than there are slots builds those that do not fit into
    // one slot, one after the other, and that slot's field is not held afterwards: the slot,
    // and what the plan last built into it.
    bool jfa_spill_ = false;
    uint32_t jfa_spill_slot_ = 0;
    JfaFieldKey jfa_spill_key_;
    // The glasses the plan being made has drawn so far in the Content layer that are not nested
    // in another. Kept between plans for its storage only.
    std::vector<RectD> content_glasses_;
};

} // namespace valdi_glass
