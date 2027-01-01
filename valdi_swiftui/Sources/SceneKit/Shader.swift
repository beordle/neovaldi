import Foundation

/// The program that a material is drawn with, in WebGPU's language.
///
/// All materials share one, in which the lighting model is a number; a material with modifiers has its own,
/// where they stand in the places that SceneKit gives them.
final class Shader: @unchecked Sendable {
    let onRenderer = _RendererThing()
    var id: UInt32 { onRenderer.id }
    let source: String
    /// The names of the modifiers' uniforms, in the order of `Draw.custom`.
    let uniforms: [String]

    private static let lock = NSLock()
    private nonisolated(unsafe) static var known: [[SCNShaderModifierEntryPoint: String]: Shader] = [:]
    /// Materials with the same modifiers share a program.
    static func of(_ modifiers: [SCNShaderModifierEntryPoint: String]) -> Shader {
        let modifiers = modifiers.filter { !$0.value.isEmpty }
        return lock.withLock {
            if let known = known[modifiers] { return known }
            let made = Shader(modifiers)
            known[modifiers] = made
            return made
        }
    }

    private init(_ modifiers: [SCNShaderModifierEntryPoint: String]) {
        let surface = Snippet(modifiers[.surface] ?? ""), fragment = Snippet(modifiers[.fragment] ?? "")
        var names: [String] = []
        for name in surface.uniforms + fragment.uniforms where !names.contains(name) { names.append(name) }
        precondition(names.count <= 16, "Shader modifiers have at most 16 uniforms")
        uniforms = names
        let values = names.enumerated().map { "  let \($1) = u_draw.custom[\($0 / 4)][\($0 % 4)];\n" }.joined()
        let columns = _DisplayP3.fromSRGB.map { "vec3<f32>(\($0.x), \($0.y), \($0.z))" }.joined(separator: ", ")
        source = Self.program.replacingOccurrences(of: "//UNIFORMS", with: values)
            .replacingOccurrences(of: "SRGB_TO_DISPLAY_P3", with: "mat3x3<f32>(\(columns))")
            .replacingOccurrences(of: "//SURFACE", with: surface.body.isEmpty ? "" : "{\n" + surface.body + "\n}")
            .replacingOccurrences(of: "//FRAGMENT", with: fragment.body.isEmpty ? "" : "{\n" + fragment.body + "\n}")
    }

    /// The bytes of `Draw` below.
    static let drawSize = 256

    private static let program = """
    struct Light { direction: vec4<f32>, color: vec4<f32> }
    struct Frame {
      view_projection: mat4x4<f32>,
      viewTransform: mat4x4<f32>,
      inverseViewTransform: mat4x4<f32>,
      ambient: vec4<f32>,
      lights: array<Light, 4>,
      projectionTransform: mat4x4<f32>,
    }
    struct Draw {
      model: mat4x4<f32>,
      normals: mat3x3<f32>,
      diffuse: vec4<f32>,
      emission: vec4<f32>,
      specular: vec4<f32>,
      // roughness, metalness, shininess, opacity
      surface: vec4<f32>,
      custom: array<vec4<f32>, 4>,
      // lighting model, whether it has a picture
      kind: vec4<f32>,
    }
    @group(0) @binding(0) var<uniform> scn_frame: Frame;
    @group(0) @binding(1) var<uniform> u_draw: Draw;
    @group(0) @binding(2) var s_picture: sampler;
    @group(0) @binding(3) var t_picture: texture_2d<f32>;

    struct Corner {
      @builtin(position) place: vec4<f32>,
      @location(0) eye: vec3<f32>,
      @location(1) normal: vec3<f32>,
      @location(2) color: vec4<f32>,
      @location(3) uv: vec2<f32>,
    }
    @vertex fn vertex_main(
      @location(0) position: vec3<f32>, @location(1) normal: vec3<f32>, @location(2) color: vec4<f32>, @location(3) uv: vec2<f32>
    ) -> Corner {
      let world = u_draw.model * vec4<f32>(position, 1.0);
      var out: Corner;
      out.place = scn_frame.view_projection * world;
      out.eye = (scn_frame.viewTransform * world).xyz;
      out.normal = (scn_frame.viewTransform * vec4<f32>(u_draw.normals * normal, 0.0)).xyz;
      out.color = color;
      out.uv = uv;
      return out;
    }

    struct Surface {
      position: vec3<f32>, normal: vec3<f32>, view: vec3<f32>,
      diffuse: vec4<f32>, emission: vec4<f32>, specular: vec4<f32>,
      roughness: f32, metalness: f32, shininess: f32,
      diffuseTexcoord: vec2<f32>,
    }
    struct Output { color: vec4<f32> }

    fn lit(s: Surface, model: i32) -> vec3<f32> {
      if (model == 0) { return s.diffuse.rgb; }
      let is_physical = model == 3;
      let base = mix(vec3<f32>(0.04), s.diffuse.rgb, s.metalness);
      let matte = select(s.diffuse.rgb, s.diffuse.rgb * (1.0 - s.metalness), is_physical);
      let n_v = max(dot(s.normal, s.view), 0.001);
      let a = max(s.roughness * s.roughness, 0.01);
      // Light from all around: what a metal has no matte part for, it mirrors.
      var sum = scn_frame.ambient.rgb * (matte + select(vec3<f32>(0.0), base * (1.0 - 0.5 * s.roughness), is_physical));
      for (var i = 0; i < i32(scn_frame.ambient.w); i++) {
        let l = -scn_frame.lights[i].direction.xyz;
        let n_l = max(dot(s.normal, l), 0.0);
        let h = normalize(l + s.view);
        let n_h = max(dot(s.normal, h), 0.0);
        var shine = vec3<f32>(0.0);
        if (is_physical) {
          let k = n_h * n_h * (a * a - 1.0) + 1.0;
          let spread = a * a / (k * k);
          let r = (a + 1.0) * (a + 1.0) / 8.0;
          let hidden = 1.0 / ((n_v * (1.0 - r) + r) * (n_l * (1.0 - r) + r) * 4.0);
          let edge = base + (1.0 - base) * pow(1.0 - max(dot(s.view, h), 0.0), 5.0);
          shine = edge * spread * hidden * n_l;
        } else if (model == 2 && n_l > 0.0) {
          shine = s.specular.rgb * pow(n_h, max(s.shininess * 128.0, 1.0));
        }
        sum += scn_frame.lights[i].color.rgb * (matte * n_l + shine);
      }
      return sum;
    }

    @fragment fn fragment_main(in: Corner, @builtin(front_facing) is_front: bool) -> @location(0) vec4<f32> {
      let sampled = textureSample(t_picture, s_picture, in.uv);
    //UNIFORMS
      var _surface: Surface;
      _surface.position = in.eye;
      _surface.normal = normalize(in.normal) * select(-1.0, 1.0, is_front);
      // Without perspective, all of it is seen from the same side.
      _surface.view = select(normalize(-in.eye), vec3<f32>(0.0, 0.0, 1.0), scn_frame.projectionTransform[3][3] == 1.0);
      _surface.diffuse = u_draw.diffuse * in.color * mix(vec4<f32>(1.0), sampled, u_draw.kind.y);
      _surface.emission = u_draw.emission;
      _surface.specular = u_draw.specular;
      _surface.roughness = u_draw.surface.x;
      _surface.metalness = u_draw.surface.y;
      _surface.shininess = u_draw.surface.z;
      _surface.diffuseTexcoord = in.uv;
    //SURFACE
      var _output: Output;
      _output.color = vec4<f32>(lit(_surface, i32(u_draw.kind.x)) + _surface.emission.rgb, _surface.diffuse.a);
    //FRAGMENT
      let alpha = _output.color.a * u_draw.surface.w;
      // Everything above is in sRGB's light; the picture is in that of Display P3, as the app around it.
      let rgb = SRGB_TO_DISPLAY_P3 * clamp(_output.color.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
      return vec4<f32>(rgb * alpha, alpha);
    }
    """
}

/// A modifier's snippet, put from Metal's language into WebGPU's. It knows what snippets are made of (declarations,
/// assignments, conditions and calls on floats, vectors and matrices of floats); what it does not know stays as it
/// is, and the GPU's compiler says where.
struct Snippet {
    private(set) var uniforms: [String] = []
    private(set) var body = ""

    init(_ metal: String) {
        var lines: [String] = []
        for line in Self.withoutComments(metal).split(separator: "\n", omittingEmptySubsequences: true).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("#pragma") { continue }
            if let match = line.wholeMatch(of: #/uniform\s+float\s+(\w+)\s*;/#) { uniforms.append(String(match.1)) } else { lines.append(line) }
        }
        var text = lines.joined(separator: "\n")
        let types = ["float2": "vec2<f32>", "float3": "vec3<f32>", "float4": "vec4<f32>", "float4x4": "mat4x4<f32>", "float3x3": "mat3x3<f32>",
                     "float": "f32", "int": "i32", "bool": "bool"]
        // A declaration names its type at the start of a statement; everywhere else a type makes a value.
        text = text.replacing(#/(^|[;{}(\n])(\s*)(?:const\s+)?(float[234]?(?:x[34])?|int|bool)\s+(\w+)\s*=/#) { "\($0.1)\($0.2)var \($0.4): \(types[String($0.3)] ?? String($0.3)) =" }
        text = text.replacing(#/\b(float[234](?:x[34])?|float|int)\s*\(/#) { "\(types[String($0.1)] ?? String($0.1))(" }
        text = text.replacing(#/\bdiscard_fragment\s*\(\s*\)/#) { _ in "discard" }
        // Several parts of a vector cannot be assigned to in one: `v.rgb = x` is `v = vec4(x, v.a)`.
        text = text.replacing(#/([\w.]+)\.(rgb|xyz)\s*([-+*/]?)=(?!=)\s*([^;]+);/#) { match in
            let (vector, parts, sign, value) = (match.1, match.2, match.3, match.4)
            let new = sign.isEmpty ? "vec3<f32>(\(value))" : "\(vector).\(parts) \(sign) (\(value))"
            // The parts of a surface that have three have no fourth.
            return ["position", "normal", "view"].contains { vector.hasSuffix("." + $0) } ? "\(vector) = \(new);" : "\(vector) = vec4<f32>(\(new), \(vector).a);"
        }
        body = text
    }

    private static func withoutComments(_ text: String) -> String {
        text.replacing(#///[^\n]*/#) { _ in "" }.replacing(#//\*[\s\S]*?\*//#) { _ in "" }
    }
}
