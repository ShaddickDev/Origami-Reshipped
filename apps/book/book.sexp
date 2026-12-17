(author "luke")
(why "Starter app")

(mount Std)

(add
  (module App
    (fn (program) main
      (doc "Origami — The Book of Aesthetics.")
      ((args (Std.Array String)))
      (returns Std.Exit)
      (effects
        Std.Gpu.Service
        Std.Files.Read.Service
        Std.Files.Write.Service
        Std.Env.Service
        Std.Net.Unix.Service)
      (errors)
      (match (Origami.run args)
        (_ Std.Exit.Success)
        ((error (:unavailable _m)) (Std.Exit.Failure 2))
        ((error (:window.events _m)) (Std.Exit.Failure 2))
        ((error (:gpu_error m)) (do (Sys.log_error m) (Std.Exit.Failure 3)))
        ((error (:shader_compile _m)) (Std.Exit.Failure 4))
        ((error :surface_lost) (Std.Exit.Failure 5))
        ((error (:font.invalid _m)) (Std.Exit.Failure 6))
        ((error :fs.not_found) (Std.Exit.Failure 7))
        ((error :fs.permission_denied) (Std.Exit.Failure 7))
        ((error :fs.is_directory) (Std.Exit.Failure 7))
        ((error :fs.escapes_root) (Std.Exit.Failure 7))
        ((error (:fs.io _m)) (Std.Exit.Failure 7))))

    (test "starter smoke test"
      (#expect (== (main []) Std.Exit.Success))))

  (module Ink
    (doc "Glyph atlas: rasterizes TrueType fonts with Std.Font into one R8 coverage texture.")
    (type Glyph
      (doc "One glyph's atlas cell and metrics in raster pixels.")
      (record (.x Int) (.w Int) (.h Int) (.left Int) (.top Int) (.adv Std.Float)))

    (type Face
      (doc "A rasterized font: its glyphs and the atlas row band it occupies.")
      (record (.glyphs (Std.Array Glyph)) (.row Int)))

    (type Atlas
      (doc "All faces packed into one coverage bitmap.")
      (record (.faces (Std.Array Face)) (.width Int) (.height Int) (.pixels Std.Bytes)))

    (let raster_size (doc "Pixels per em used when rasterizing.") 64.0)
    (let band (doc "Atlas row band height per face.") 96)
    (let baseline (doc "Baseline offset inside a band.") 76)

    (let extras
      (doc "Non-ASCII codepoints the book uses.")
      [183 8212 8211 8594 8592 8599 9646 215 8226 176 9679 9675 10003 8230])

    (fn codes
      (doc "Every codepoint in the atlas, in slot order.")
      () (returns (Std.Array Int)) (effects) (errors)
      (do
        (let b (Std.Array.Buf.new))
        (let (mut c) 32)
        (while (< c 127) (do (Std.Array.Buf.push b c) (set c (+ c 1))))
        (for (e extras) (Std.Array.Buf.push b e))
        (Std.Array.Buf.freeze b)))

    (fn slot
      (doc "Atlas slot for a codepoint, or the space slot.")
      ((code Int)) (returns Int) (effects) (errors)
      (if (&& (>= code 32) (< code 127))
        (- code 32)
        (do
          (let (mut found) 0)
          (let (mut i) 0)
          (for (e extras) (do (if (== e code) (set found (+ 95 i)) ()) (set i (+ i 1))))
          found)))

    (fn build
      (doc "Rasterize every face and pack the atlas.")
      ((fonts (Std.Array Std.Font))) (returns Atlas) (effects) (errors (:font.invalid String))
      (do
        (let cs (codes))
        (let bms (Std.Array.Buf.new))
        (let faces (Std.Array.Buf.new))
        (let (mut width) 0)
        (let (mut row) 0)
        (for (font fonts)
          (do
            (let upem (Std.Float.from_int (.units_per_em (Std.Font.metrics font))))
            (let gl (Std.Array.Buf.new))
            (let bl (Std.Array.Buf.new))
            (let (mut x) 1)
            (for (c cs)
              (match (Std.Font.glyph_for_codepoint font c)
                (Std.Option.None
                  (do
                    (Std.Array.Buf.push
                      gl
                      (Glyph .x x .w 0 .h 0 .left 0 .top 0 .adv (* raster_size 0.3)))
                    (Std.Array.Buf.push bl Std.Font.Bitmap.empty)))
                ((Std.Option.Some gid)
                  (do
                    (let bm (Std.Font.rasterize font gid raster_size))
                    (let adv
                      (match (Std.Font.advance font gid)
                        (Std.Option.None 0.0)
                        ((Std.Option.Some a)
                          (/ (* (Std.Float.from_int (.advance_width a)) raster_size) upem))))
                    (Std.Array.Buf.push
                      gl
                      (Glyph
                        .x x
                        .w (.width bm)
                        .h (.height bm)
                        .left (.left bm)
                        .top (.top bm)
                        .adv adv))
                    (Std.Array.Buf.push bl bm)
                    (set x (+ x (+ (.width bm) 2)))))))
            (if (> x width) (set width x) ())
            (Std.Array.Buf.push faces (Face .glyphs (Std.Array.Buf.freeze gl) .row (* row band)))
            (Std.Array.Buf.push bms (Std.Array.Buf.freeze bl))
            (set row (+ row 1))))
        (let height (* row band))
        (let fa (Std.Array.Buf.freeze faces))
        (let ba (Std.Array.Buf.freeze bms))
        (let px (Std.Bytes.Buf.new (?capacity (* width height))))
        (let zero (Std.Byte.from_int 0))
        (let (mut y) 0)
        (while (< y height)
          (do
            (let f (/ y band))
            (let ly (- y (* f band)))
            (let face (Std.Array.at fa f))
            (let bmarr (Std.Array.at ba f))
            (let n (Std.Array.len bmarr))
            (let (mut cx) 0)
            (let (mut i) 0)
            (while (< i n)
              (do
                (let g (Std.Array.at (.glyphs face) i))
                (let bm (Std.Array.at bmarr i))
                (while (< cx (.x g)) (do (Std.Bytes.Buf.push_byte px zero) (set cx (+ cx 1))))
                (let gy (- ly (- baseline (.top g))))
                (let (mut gx) 0)
                (while (< gx (.w g))
                  (do
                    (Std.Bytes.Buf.push_byte
                      px
                      (Std.Byte.from_int (Std.Font.Bitmap.coverage bm gx gy)))
                    (set gx (+ gx 1))))
                (set cx (+ cx (.w g)))
                (set i (+ i 1))))
            (while (< cx width) (do (Std.Bytes.Buf.push_byte px zero) (set cx (+ cx 1))))
            (set y (+ y 1))))
        (Atlas .faces fa .width width .height height .pixels (Std.Bytes.Buf.freeze px)))))

  (module Paint
    (doc "2D page painter: solid quads, lines, glyph runs and textured paper, emitted as NDC vertices for the page pipeline.")
    (type Rgba
      (doc "Linear-ish colour with alpha, 0..1.")
      (record (.r Std.Float) (.g Std.Float) (.b Std.Float) (.a Std.Float)))

    (type Canvas
      (doc "A page-sized vertex sink.")
      (record (.buf Std.Bytes.Buf) (.w Std.Float) (.h Std.Float)))

    (let solid (doc "Mode: flat colour.") 0.0)
    (let glyph (doc "Mode: atlas coverage tinted by colour.") 1.0)
    (let paper (doc "Mode: paper grain tinted by colour.") 2.0)
    (let leather (doc "Mode: pebbled leather grain.") 3.0)
    (let brass (doc "Mode: brushed brass.") 4.0)

    (fn rgb
      (doc "Colour from 0..255 sRGB channels, decoded to linear light.")
      ((r Int) (g Int) (b Int)) (returns Rgba) (effects) (errors)
      (Rgba .r (lin r) .g (lin g) .b (lin b) .a 1.0))

    (fn alpha
      (doc "Same colour, new alpha.")
      ((c Rgba) (a Std.Float)) (returns Rgba) (effects) (errors)
      (with c .a a))

    (fn mix
      (doc "Blend two colours.")
      ((x Rgba) (y Rgba) (t Std.Float)) (returns Rgba) (effects) (errors)
      (Rgba
        .r (+ (.r x) (* t (- (.r y) (.r x))))
        .g (+ (.g x) (* t (- (.g y) (.g x))))
        .b (+ (.b x) (* t (- (.b y) (.b x))))
        .a (+ (.a x) (* t (- (.a y) (.a x))))))

    (fn canvas
      (doc "A fresh canvas of w by h page pixels.")
      ((w Std.Float) (h Std.Float)) (returns Canvas) (effects) (errors)
      (Canvas .buf (Std.Bytes.Buf.new) .w w .h h))

    (fn vert
      (doc "Push one vertex: page px position, uv, colour, mode.")
      ((cv Canvas) (x Std.Float) (y Std.Float) (u Std.Float) (v Std.Float) (c Rgba) (m Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (let b (.buf cv))
        (Std.Bytes.Buf.push_f32_le b (- (* (/ x (.w cv)) 2.0) 1.0))
        (Std.Bytes.Buf.push_f32_le b (- 1.0 (* (/ y (.h cv)) 2.0)))
        (Std.Bytes.Buf.push_f32_le b u)
        (Std.Bytes.Buf.push_f32_le b v)
        (Std.Bytes.Buf.push_f32_le b (.r c))
        (Std.Bytes.Buf.push_f32_le b (.g c))
        (Std.Bytes.Buf.push_f32_le b (.b c))
        (Std.Bytes.Buf.push_f32_le b (.a c))
        (Std.Bytes.Buf.push_f32_le b m)))

    (fn quad
      (doc "Push a general quad p0 p1 p2 p3 (clockwise from top-left) with uvs.")
      ((cv Canvas)
        (x0 Std.Float)
        (y0 Std.Float)
        (x1 Std.Float)
        (y1 Std.Float)
        (x2 Std.Float)
        (y2 Std.Float)
        (x3 Std.Float)
        (y3 Std.Float)
        (u0 Std.Float)
        (v0 Std.Float)
        (u1 Std.Float)
        (v1 Std.Float)
        (c Rgba)
        (m Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (vert cv x0 y0 u0 v0 c m)
        (vert cv x1 y1 u1 v0 c m)
        (vert cv x2 y2 u1 v1 c m)
        (vert cv x0 y0 u0 v0 c m)
        (vert cv x2 y2 u1 v1 c m)
        (vert cv x3 y3 u0 v1 c m)))

    (fn rect_uv
      (doc "Axis-aligned rect with uvs and mode.")
      ((cv Canvas)
        (x Std.Float)
        (y Std.Float)
        (w Std.Float)
        (h Std.Float)
        (u0 Std.Float)
        (v0 Std.Float)
        (u1 Std.Float)
        (v1 Std.Float)
        (c Rgba)
        (m Std.Float))
      (returns Unit) (effects) (errors)
      (quad cv x y (+ x w) y (+ x w) (+ y h) x (+ y h) u0 v0 u1 v1 c m))

    (fn rect
      (doc "Solid rect.")
      ((cv Canvas) (x Std.Float) (y Std.Float) (w Std.Float) (h Std.Float) (c Rgba))
      (returns Unit) (effects) (errors)
      (rect_uv cv x y w h 0.0 0.0 1.0 1.0 c solid))

    (fn textured
      (doc "Rect whose uv spans page coordinates, for grain modes.")
      ((cv Canvas) (x Std.Float) (y Std.Float) (w Std.Float) (h Std.Float) (c Rgba) (m Std.Float))
      (returns Unit) (effects) (errors)
      (rect_uv cv x y w h (/ x (.w cv)) (/ y (.h cv)) (/ (+ x w) (.w cv)) (/ (+ y h) (.h cv)) c m))

    (fn line
      (doc "A stroke from (x0,y0) to (x1,y1).")
      ((cv Canvas)
        (x0 Std.Float)
        (y0 Std.Float)
        (x1 Std.Float)
        (y1 Std.Float)
        (t Std.Float)
        (c Rgba))
      (returns Unit) (effects) (errors)
      (do
        (let dx (- x1 x0))
        (let dy (- y1 y0))
        (let len (Std.Float.sqrt (+ (* dx dx) (* dy dy))))
        (let l (if (< len 0.0001) 1.0 len))
        (let nx (* (/ (- 0.0 dy) l) (* t 0.5)))
        (let ny (* (/ dx l) (* t 0.5)))
        (quad
          cv
          (+ x0 nx)
          (+ y0 ny)
          (+ x1 nx)
          (+ y1 ny)
          (- x1 nx)
          (- y1 ny)
          (- x0 nx)
          (- y0 ny)
          0.0
          0.0
          1.0
          1.0
          c
          solid)))

    (fn frame
      (doc "Rect outline.")
      ((cv Canvas) (x Std.Float) (y Std.Float) (w Std.Float) (h Std.Float) (t Std.Float) (c Rgba))
      (returns Unit) (effects) (errors)
      (do
        (rect cv x y w t c)
        (rect cv x (- (+ y h) t) w t c)
        (rect cv x y t h c)
        (rect cv (- (+ x w) t) y t h c)))

    (fn dashed
      (doc "Dashed rect outline, like stitching.")
      ((cv Canvas)
        (x Std.Float)
        (y Std.Float)
        (w Std.Float)
        (h Std.Float)
        (t Std.Float)
        (dash Std.Float)
        (c Rgba))
      (returns Unit) (effects) (errors)
      (do
        (let (mut p) 0.0)
        (while (< p w)
          (do
            (let seg (if (< dash (- w p)) dash (- w p)))
            (rect cv (+ x p) y seg t c)
            (rect cv (+ x p) (- (+ y h) t) seg t c)
            (set p (+ p (* dash 2.0)))))
        (set p 0.0)
        (while (< p h)
          (do
            (let seg (if (< dash (- h p)) dash (- h p)))
            (rect cv x (+ y p) t seg c)
            (rect cv (- (+ x w) t) (+ y p) t seg c)
            (set p (+ p (* dash 2.0)))))))

    (fn text_width
      (doc "Width in page px of s set in face at size.")
      ((at Ink.Atlas) (face Int) (size Std.Float) (s String)) (returns Std.Float) (effects) (errors)
      (do
        (let k (/ size Ink.raster_size))
        (let (mut w) 0.0)
        (for (ch (Std.String.chars s))
          (do
            (let code (Std.Char.code ch))
            (let f (Std.Array.at (.faces at) (face_for face code)))
            (set w (+ w (* k (.adv (Std.Array.at (.glyphs f) (Ink.slot code))))))))
        w))

    (fn text
      (doc "Set s with its baseline at (x, y); returns the pen x after it.")
      ((cv Canvas)
        (at Ink.Atlas)
        (face Int)
        (x Std.Float)
        (y Std.Float)
        (size Std.Float)
        (c Rgba)
        (s String))
      (returns Std.Float) (effects) (errors)
      (do
        (let k (/ size Ink.raster_size))
        (let aw (Std.Float.from_int (.width at)))
        (let ah (Std.Float.from_int (.height at)))
        (let (mut pen) x)
        (for (ch (Std.String.chars s))
          (do
            (let code (Std.Char.code ch))
            (let f (Std.Array.at (.faces at) (face_for face code)))
            (let g (Std.Array.at (.glyphs f) (Ink.slot code)))
            (if (> (.w g) 0)
              (do
                (let gx (+ pen (* k (Std.Float.from_int (.left g)))))
                (let gy (- y (* k (Std.Float.from_int (.top g)))))
                (let gw (* k (Std.Float.from_int (.w g))))
                (let gh (* k (Std.Float.from_int (.h g))))
                (let u0 (/ (Std.Float.from_int (.x g)) aw))
                (let v0 (/ (Std.Float.from_int (- (+ (.row f) Ink.baseline) (.top g))) ah))
                (let u1 (/ (Std.Float.from_int (+ (.x g) (.w g))) aw))
                (let v1
                  (/ (Std.Float.from_int (+ (- (+ (.row f) Ink.baseline) (.top g)) (.h g))) ah))
                (rect_uv cv gx gy gw gh u0 v0 u1 v1 c glyph))
              ())
            (set pen (+ pen (* k (.adv g))))))
        pen))

    (fn text_center
      (doc "Centre s horizontally on cx.")
      ((cv Canvas)
        (at Ink.Atlas)
        (face Int)
        (cx Std.Float)
        (y Std.Float)
        (size Std.Float)
        (c Rgba)
        (s String))
      (returns Std.Float) (effects) (errors)
      (text cv at face (- cx (* 0.5 (text_width at face size s))) y size c s))

    (fn text_right
      (doc "Right-align s to rx.")
      ((cv Canvas)
        (at Ink.Atlas)
        (face Int)
        (rx Std.Float)
        (y Std.Float)
        (size Std.Float)
        (c Rgba)
        (s String))
      (returns Std.Float) (effects) (errors)
      (text cv at face (- rx (text_width at face size s)) y size c s))

    (fn vertex_count
      (doc "Vertices pushed so far.")
      ((cv Canvas)) (returns Int) (effects) (errors)
      (/ (Std.Bytes.Buf.len (.buf cv)) 36))

    (fn lin
      (doc "sRGB 0..255 channel to linear light.")
      ((c Int)) (returns Std.Float) (effects) (errors)
      (if (<= c 0) 0.0 (Std.Float.exp (* 2.2 (Std.Float.ln (/ (Std.Float.from_int c) 255.0))))))

    (fn face_for
      (doc "Face used for a codepoint: arrows and block glyphs fall back to the mono face, which has them.")
      ((face Int) (code Int)) (returns Int) (effects) (errors)
      (if (>= code 8500) 2 face))

    (let rounded (doc "Mode: quarter-disc corner fill.") 5.0)
    (let grid (doc "Mode: paper grain with a 24 px grid.") 7.0)

    (fn rrect
      (doc "Filled rect with rounded corners of radius r.")
      ((cv Canvas) (x Std.Float) (y Std.Float) (w Std.Float) (h Std.Float) (r Std.Float) (c Rgba))
      (returns Unit) (effects) (errors)
      (do
        (rect cv (+ x r) y (- w (* 2.0 r)) h c)
        (rect cv x (+ y r) r (- h (* 2.0 r)) c)
        (rect cv (- (+ x w) r) (+ y r) r (- h (* 2.0 r)) c)
        (rect_uv cv x y r r 1.0 1.0 0.0 0.0 c rounded)
        (rect_uv cv (- (+ x w) r) y r r 0.0 1.0 1.0 0.0 c rounded)
        (rect_uv cv x (- (+ y h) r) r r 1.0 0.0 0.0 1.0 c rounded)
        (rect_uv cv (- (+ x w) r) (- (+ y h) r) r r 0.0 0.0 1.0 1.0 c rounded)))

    (fn rframe
      (doc "Rounded rect outline, t thick, corner radius r.")
      ((cv Canvas)
        (x Std.Float)
        (y Std.Float)
        (w Std.Float)
        (h Std.Float)
        (r Std.Float)
        (t Std.Float)
        (c Rgba))
      (returns Unit) (effects) (errors)
      (do
        (let m (+ 6.0 (/ t r)))
        (rect cv (+ x r) y (- w (* 2.0 r)) t c)
        (rect cv (+ x r) (- (+ y h) t) (- w (* 2.0 r)) t c)
        (rect cv x (+ y r) t (- h (* 2.0 r)) c)
        (rect cv (- (+ x w) t) (+ y r) t (- h (* 2.0 r)) c)
        (rect_uv cv x y r r 1.0 1.0 0.0 0.0 c m)
        (rect_uv cv (- (+ x w) r) y r r 0.0 1.0 1.0 0.0 c m)
        (rect_uv cv x (- (+ y h) r) r r 1.0 0.0 0.0 1.0 c m)
        (rect_uv cv (- (+ x w) r) (- (+ y h) r) r r 0.0 0.0 1.0 1.0 c m)))

    (fn dotted
      (doc "Dotted horizontal rule.")
      ((cv Canvas) (x Std.Float) (y Std.Float) (w Std.Float) (t Std.Float) (c Rgba))
      (returns Unit) (effects) (errors)
      (do
        (let (mut p) 0.0)
        (while (< p w) (do (rect cv (+ x p) y (* 2.0 t) t c) (set p (+ p (* 4.0 t))))))))

  (module Shaders
    (doc "WGSL for the two pipelines: the page painter (2D, into page textures) and the book scene (3D).")
    (let page
      (doc "Page painter: flat ink, glyph coverage, paper grain, leather grain, brass, rounded-corner fill (5) and ring (6 + thickness/radius), grid paper (7).")
      "struct VIn { @location(0) p: vec2<f32>, @location(1) uv: vec2<f32>, @location(2) c: vec4<f32>, @location(3) m: f32 };\nstruct VOut { @builtin(position) pos: vec4<f32>, @location(0) uv: vec2<f32>, @location(1) c: vec4<f32>, @location(2) m: f32 };\n@group(0) @binding(0) var atlas: texture_2d<f32>;\n@group(0) @binding(1) var samp: sampler;\nfn hash2(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453); }\nfn vnoise(p: vec2<f32>) -> f32 {\n  let i = floor(p); let f = fract(p); let u = f * f * (vec2<f32>(3.0, 3.0) - 2.0 * f);\n  let a = hash2(i); let b = hash2(i + vec2<f32>(1.0, 0.0)); let c = hash2(i + vec2<f32>(0.0, 1.0)); let d = hash2(i + vec2<f32>(1.0, 1.0));\n  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);\n}\n@vertex fn vs_main(v: VIn) -> VOut { var o: VOut; o.pos = vec4<f32>(v.p, 0.0, 1.0); o.uv = v.uv; o.c = v.c; o.m = v.m; return o; }\n@fragment fn fs_main(i: VOut) -> @location(0) vec4<f32> {\n  let cov = textureSample(atlas, samp, i.uv).r;\n  if (i.m < 0.5) { return i.c; }\n  if (i.m < 1.5) { return vec4<f32>(i.c.rgb, i.c.a * cov); }\n  if (i.m < 2.5) {\n    let q = i.uv * vec2<f32>(900.0, 1240.0);\n    let fib = vnoise(q * vec2<f32>(0.08, 0.5)) * 0.5 + vnoise(q * 0.35) * 0.3 + hash2(q) * 0.2;\n    let blot = vnoise(i.uv * 6.0);\n    let k = 0.94 + 0.07 * fib - 0.03 * blot;\n    return vec4<f32>(i.c.rgb * k, i.c.a);\n  }\n  if (i.m < 3.5) {\n    let q = i.uv * vec2<f32>(260.0, 360.0);\n    let pebble = vnoise(q) * 0.6 + vnoise(q * 2.7) * 0.3 + hash2(q * 3.0) * 0.1;\n    let crease = smoothstep(0.42, 0.5, vnoise(q * 0.5)) * 0.08;\n    let k = 0.78 + 0.32 * pebble - crease;\n    return vec4<f32>(i.c.rgb * k, i.c.a);\n  }\n  if (i.m > 4.5 && i.m < 5.5) {\n    let r = length(i.uv);\n    let aa = max(fwidth(r), 0.0001);\n    return vec4<f32>(i.c.rgb, i.c.a * (1.0 - smoothstep(1.0 - aa, 1.0, r)));\n  }\n  if (i.m > 5.5 && i.m < 6.5) {\n    let k = i.m - 6.0;\n    let r = length(i.uv);\n    let aa = max(fwidth(r), 0.0001);\n    let outer = 1.0 - smoothstep(1.0 - aa, 1.0, r);\n    let inner = smoothstep(1.0 - k - aa, 1.0 - k, r);\n    return vec4<f32>(i.c.rgb, i.c.a * outer * inner);\n  }\n  if (i.m > 6.5 && i.m < 7.5) {\n    let q = i.uv * vec2<f32>(900.0, 1240.0);\n    let fib = vnoise(q * vec2<f32>(0.08, 0.5)) * 0.5 + vnoise(q * 0.35) * 0.3 + hash2(q) * 0.2;\n    let k = 0.95 + 0.06 * fib - 0.03 * vnoise(i.uv * 6.0);\n    let g = i.uv * vec2<f32>(768.0, 1056.0) / 24.0;\n    let fw = max(fwidth(g), vec2<f32>(0.0001, 0.0001));\n    let d = abs(fract(g - 0.5) - 0.5) / fw;\n    let line = 1.0 - min(min(d.x, d.y), 1.0);\n    let lum = dot(i.c.rgb, vec3<f32>(0.3, 0.59, 0.11));\n    let tint = select(vec3<f32>(0.10, 0.18, 0.32), vec3<f32>(0.75, 0.82, 0.95), lum < 0.3);\n    let col = mix(i.c.rgb * k, tint, line * select(0.10, 0.045, lum < 0.3));\n    return vec4<f32>(col, i.c.a);\n  }\n  let brush = vnoise(i.uv * vec2<f32>(6.0, 300.0)) * 0.25;\n  return vec4<f32>(i.c.rgb * (0.85 + brush), i.c.a);\n}")

    (let scene
      (doc "Book scene (kind 6 is the book's own vermilion ink cursor): two-sided paper with UV-locked front/back textures, leather, page edges, no desk: a premultiplied shadow cast onto the desktop behind, offset and blurred so the book reads as lifted off it.")
      "struct U { r0: vec4<f32>, r1: vec4<f32>, r2: vec4<f32>, r3: vec4<f32>, light: vec4<f32>, leather: vec4<f32>, paper: vec4<f32>, desk: vec4<f32>, edge: vec4<f32>, book: vec4<f32> };\n@group(0) @binding(0) var<uniform> u: U;\n@group(0) @binding(1) var tfront: texture_2d<f32>;\n@group(0) @binding(2) var tback: texture_2d<f32>;\n@group(0) @binding(3) var samp: sampler;\nstruct VIn { @location(0) p: vec3<f32>, @location(1) n: vec3<f32>, @location(2) uv: vec2<f32>, @location(3) k: f32 };\nstruct VOut { @builtin(position) pos: vec4<f32>, @location(0) wp: vec3<f32>, @location(1) n: vec3<f32>, @location(2) uv: vec2<f32>, @location(3) k: f32 };\nstruct FIn { @builtin(position) pos: vec4<f32>, @builtin(front_facing) ff: bool, @location(0) wp: vec3<f32>, @location(1) n: vec3<f32>, @location(2) uv: vec2<f32>, @location(3) k: f32 };\nfn hash2(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453); }\nfn vnoise(p: vec2<f32>) -> f32 {\n  let i = floor(p); let f = fract(p); let w = f * f * (vec2<f32>(3.0, 3.0) - 2.0 * f);\n  return mix(mix(hash2(i), hash2(i + vec2<f32>(1.0, 0.0)), w.x), mix(hash2(i + vec2<f32>(0.0, 1.0)), hash2(i + vec2<f32>(1.0, 1.0)), w.x), w.y);\n}\nfn sd_tri(p: vec2<f32>, p0: vec2<f32>, p1: vec2<f32>, p2: vec2<f32>) -> f32 {\n  let e0 = p1 - p0; let e1 = p2 - p1; let e2 = p0 - p2;\n  let v0 = p - p0; let v1 = p - p1; let v2 = p - p2;\n  let pq0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);\n  let pq1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);\n  let pq2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);\n  let s = sign(e0.x * e2.y - e0.y * e2.x);\n  let d = min(min(vec2<f32>(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)), vec2<f32>(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))), vec2<f32>(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));\n  return -sqrt(d.x) * sign(d.y);\n}\nfn seg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {\n  let pa = p - a; let ba = b - a;\n  let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);\n  return length(pa - ba * h);\n}\nfn tap4(t: texture_2d<f32>, uv: vec2<f32>, dx: vec2<f32>, dy: vec2<f32>) -> vec4<f32> {\n  return 0.25 * (textureSample(t, samp, uv - 0.125 * dx - 0.375 * dy) + textureSample(t, samp, uv + 0.375 * dx - 0.125 * dy) + textureSample(t, samp, uv + 0.125 * dx + 0.375 * dy) + textureSample(t, samp, uv - 0.375 * dx + 0.125 * dy));\n}\n@vertex fn vs_main(v: VIn) -> VOut {\n  var o: VOut;\n  let p = vec4<f32>(v.p, 1.0);\n  o.pos = vec4<f32>(dot(u.r0, p), dot(u.r1, p), dot(u.r2, p), dot(u.r3, p));\n  o.wp = v.p; o.n = v.n; o.uv = v.uv; o.k = v.k;\n  return o;\n}\n@fragment fn fs_main(i: FIn) -> @location(0) vec4<f32> {\n  let dx = dpdx(i.uv); let dy = dpdy(i.uv);\n  let fa = tap4(tfront, i.uv, dx, dy);\n  let fb = tap4(tback, vec2<f32>(1.0 - i.uv.x, i.uv.y), vec2<f32>(-dx.x, dx.y), vec2<f32>(-dy.x, dy.y));\n  let fc = tap4(tback, i.uv, dx, dy);\n  if (i.k > 5.5 && i.k < 6.5) {\n    let q = vec2<f32>(i.uv.x * 0.8, i.uv.y);\n    let ax = normalize(vec2<f32>(0.5, 0.86));\n    let t = dot(q, ax);\n    let sn = q.x * ax.y - q.y * ax.x;\n    let nn = abs(sn);\n    let hw = select(0.085, 0.078 * clamp(t / 0.24, 0.0, 1.0), t < 0.24);\n    let ring = 0.012 * clamp(t / 0.06, 0.25, 1.0);\n    if (t < -0.01 || t > 0.97 || nn > hw + 2.0 * ring) { discard; }\n    var col = u.paper.rgb;\n    if (nn < hw + ring) { col = vec3<f32>(0.05, 0.04, 0.04); }\n    if (nn < hw) {\n      if (t < 0.24) {\n        col = mix(vec3<f32>(0.55, 0.53, 0.5), vec3<f32>(0.86, 0.84, 0.8), smoothstep(-hw, hw, sn));\n        if (nn < 0.005 && t > 0.06 && t < 0.2) { col = vec3<f32>(0.08, 0.07, 0.07); }\n      } else if (t < 0.31) {\n        col = vec3<f32>(0.86, 0.66, 0.3) * (0.8 + 0.3 * smoothstep(-hw, hw, sn));\n      } else {\n        col = vec3<f32>(0.62, 0.06, 0.03) * (0.75 + 0.5 * smoothstep(-hw, hw * 0.6, sn));\n      }\n    }\n    return vec4<f32>(col, 1.0);\n  }\n  var n = normalize(i.n);\n  let up_side = !i.ff;\n  if (!up_side) { n = -n; }\n  let l = normalize(u.light.xyz);\n  let dif = max(dot(n, l), 0.0);\n  var base = vec3<f32>(1.0, 0.0, 1.0);\n  var spec = 0.0;\n  var amb = 0.46;\n  var kd = 0.68;\n  if (i.k < 0.5) {\n    if (up_side) { base = fa.rgb; } else { base = fb.rgb; }\n    amb = 0.84; kd = 0.2;\n  } else if (i.k < 1.5) {\n    let q = i.wp.xz * 90.0;\n    base = u.leather.rgb * (0.8 + 0.3 * vnoise(q) + 0.1 * hash2(q));\n    let h = normalize(l + normalize(vec3<f32>(0.0, 3.0, 2.5) - i.wp));\n    spec = pow(max(dot(n, h), 0.0), 24.0) * 0.18;\n  } else if (i.k < 2.5) {\n    let s = fract(i.wp.y * 700.0 + vnoise(i.wp.xz * 40.0) * 0.6);\n    base = u.edge.rgb * (0.9 + 0.1 * smoothstep(0.2, 0.8, s));\n    if (abs(i.n.y) < 0.5) {\n      let lf = fract((i.wp.y - 0.03) / 0.014);\n      base = base * (1.0 - 0.5 * (1.0 - smoothstep(0.0, 0.16, lf)));\n    } else {\n      let st = fract((abs(i.wp.x) - 1.0) / 0.009);\n      base = base * (0.7 + 0.4 * smoothstep(0.0, 0.7, st));\n    }\n  } else if (i.k < 3.5) {\n    let dx = max(max(u.book.x - i.wp.x, i.wp.x - u.book.y), 0.0);\n    let dz = max(max(u.book.z - i.wp.z, i.wp.z - u.book.w), 0.0);\n    let contact = 0.26 * exp(-sqrt(dx * dx + dz * dz) * 45.0);\n    let q = i.wp.xz - vec2<f32>(0.05, 0.11);\n    let ex = max(max(u.book.x + 0.03 - q.x, q.x - u.book.y + 0.03), 0.0);\n    let ez = max(max(u.book.z + 0.03 - q.y, q.y - u.book.w + 0.03), 0.0);\n    let e = sqrt(ex * ex + ez * ez);\n    let lifted = 0.3 * exp(-e * 20.0);\n    let sh = 1.0 - (1.0 - contact) * (1.0 - lifted) + (hash2(i.pos.xy) - 0.5) / 255.0;\n    if (sh < 0.012) { discard; }\n    return vec4<f32>(0.0, 0.0, 0.0, sh);\n  } else if (i.k > 8.5) {\n    let ch = i32(floor(i.uv.x + 0.0005));\n    var cols = array<vec3<f32>, 7>(vec3<f32>(0.9, 0.85, 0.7), vec3<f32>(0.93, 0.80, 0.36), vec3<f32>(0.90, 0.62, 0.66), vec3<f32>(0.55, 0.78, 0.64), vec3<f32>(0.50, 0.68, 0.86), vec3<f32>(0.84, 0.40, 0.30), vec3<f32>(0.40, 0.50, 0.78));\n    base = cols[clamp(ch, 0, 6)];\n    let p = vec2<f32>((fract(i.uv.x) - 0.5) * 0.045, (i.uv.y - 0.5) * 0.17);\n    let gh = 0.032;\n    var syms = array<i32, 3>(0, 0, 0);\n    var ns = 0;\n    if (ch == 1) { syms[0] = 1; ns = 1; }\n    if (ch == 2) { syms[0] = 1; syms[1] = 1; ns = 2; }\n    if (ch == 3) { syms[0] = 1; syms[1] = 1; syms[2] = 1; ns = 3; }\n    if (ch == 4) { syms[0] = 1; syms[1] = 5; ns = 2; }\n    if (ch == 5) { syms[0] = 5; ns = 1; }\n    if (ch == 6) { syms[0] = 5; syms[1] = 1; ns = 2; }\n    var total = 0.0;\n    for (var m = 0; m < ns; m++) { if (syms[m] == 5) { total += 0.016; } if (m > 0) { total += 0.008; } }\n    var x = -0.5 * total;\n    var dd = 1.0;\n    for (var m = 0; m < ns; m++) {\n      if (m > 0) { x += 0.008; }\n      if (syms[m] == 1) { dd = min(dd, seg(p, vec2<f32>(x, -0.5 * gh), vec2<f32>(x, 0.5 * gh))); }\n      else { dd = min(dd, min(seg(p, vec2<f32>(x, -0.5 * gh), vec2<f32>(x + 0.008, 0.5 * gh)), seg(p, vec2<f32>(x + 0.008, 0.5 * gh), vec2<f32>(x + 0.016, -0.5 * gh)))); x += 0.016; }\n    }\n    let aa = max(fwidth(p.x), 0.0004);\n    let ink = 1.0 - smoothstep(0.0022 - aa, 0.0022 + aa, dd);\n    let rim = smoothstep(0.0, 0.003, min(min(0.0225 - abs(p.x), 0.085 - abs(p.y)), 1.0));\n    base = mix(base * 0.72, base, rim);\n    base = mix(base, vec3<f32>(0.13, 0.11, 0.1), ink);\n    amb = 0.78; kd = 0.3;\n  } else if (i.k > 7.5) {\n    base = fa.rgb; amb = 0.58; kd = 0.6;\n  } else if (i.k > 6.5) {\n    base = vec3<f32>(0.6, 0.07, 0.04) * (0.86 + 0.14 * sin(i.uv.x * 60.0 + i.wp.z * 30.0));\n    let hs = normalize(l + normalize(vec3<f32>(0.0, 3.0, 2.5) - i.wp));\n    spec = pow(max(dot(n, hs), 0.0), 18.0) * 0.3;\n    amb = 0.55;\n  } else if (i.k < 4.5) {\n    base = fa.rgb; amb = 0.84; kd = 0.2;\n  } else {\n    base = fc.rgb; amb = 0.84; kd = 0.2;\n  }\n  var gutter = 1.0;\n  if (i.k < 0.5 || (i.k > 1.5 && i.k < 2.5) || (i.k > 3.5 && i.k < 5.5)) { let gx = abs(i.wp.x); gutter = 1.0 - 0.42 * exp(-gx * 15.0) - 0.18 * exp(-gx * 60.0) + 0.035 * exp(-pow((gx - 0.11) / 0.05, 2.0)); }\n  let lit = base * (amb + kd * dif) * gutter + vec3<f32>(spec, spec, spec);\n  return vec4<f32>(lit, 1.0);\n}"))

  (module Theme
    (doc "The four Origami paper stocks: leather, paper, card, two fountain-pen inks and the sticky-note colours.")
    (type Palette
      (doc "Every colour a stock defines.")
      (record
        (.name String)
        (.blurb String)
        (.dark Bool)
        (.cover Paint.Rgba)
        (.paper Paint.Rgba)
        (.card Paint.Rgba)
        (.ink Paint.Rgba)
        (.blue Paint.Rgba)
        (.red Paint.Rgba)
        (.gold Paint.Rgba)
        (.desk Paint.Rgba)
        (.edge Paint.Rgba)
        (.faint Paint.Rgba)
        (.canary Paint.Rgba)
        (.sakura Paint.Rgba)
        (.mint Paint.Rgba)
        (.sky Paint.Rgba)))

    (let count (doc "Number of stocks.") 4)

    (fn stock
      (doc "Palette for stock index 0..3.")
      ((i Int)) (returns Palette) (effects) (errors)
      (match i
        (0
          (Palette
            .name "Washi & Hanko"
            .blurb "warm mulberry rag"
            .dark false
            .cover (Paint.rgb 112 44 36)
            .paper (Paint.rgb 244 236 220)
            .card (Paint.rgb 251 246 234)
            .ink (Paint.rgb 46 38 33)
            .blue (Paint.rgb 38 74 128)
            .red (Paint.rgb 205 62 40)
            .gold (Paint.rgb 201 160 84)
            .desk (Paint.rgb 58 46 40)
            .edge (Paint.rgb 226 214 192)
            .faint (Paint.rgb 214 202 182)
            .canary (Paint.rgb 247 228 120)
            .sakura (Paint.rgb 246 190 200)
            .mint (Paint.rgb 186 228 202)
            .sky (Paint.rgb 182 216 242)))
        (1
          (Palette
            .name "Kobune Paper Boat"
            .blurb "sailcloth & sea ink"
            .dark false
            .cover (Paint.rgb 40 70 92)
            .paper (Paint.rgb 238 233 218)
            .card (Paint.rgb 248 245 236)
            .ink (Paint.rgb 34 40 48)
            .blue (Paint.rgb 30 90 140)
            .red (Paint.rgb 210 74 90)
            .gold (Paint.rgb 214 182 112)
            .desk (Paint.rgb 44 52 58)
            .edge (Paint.rgb 222 216 200)
            .faint (Paint.rgb 206 200 186)
            .canary (Paint.rgb 245 226 130)
            .sakura (Paint.rgb 244 196 204)
            .mint (Paint.rgb 190 228 210)
            .sky (Paint.rgb 176 214 240)))
        (2
          (Palette
            .name "Sumi Charcoal"
            .blurb "matte sumi ink"
            .dark true
            .cover (Paint.rgb 30 29 31)
            .paper (Paint.rgb 44 42 40)
            .card (Paint.rgb 56 53 50)
            .ink (Paint.rgb 232 226 214)
            .blue (Paint.rgb 146 182 222)
            .red (Paint.rgb 236 118 92)
            .gold (Paint.rgb 190 160 100)
            .desk (Paint.rgb 18 18 20)
            .edge (Paint.rgb 70 66 62)
            .faint (Paint.rgb 84 80 76)
            .canary (Paint.rgb 214 196 110)
            .sakura (Paint.rgb 214 160 170)
            .mint (Paint.rgb 150 196 168)
            .sky (Paint.rgb 146 182 210)))
        (_
          (Palette
            .name "Aizome Blueprint"
            .blurb "indigo cyanotype"
            .dark true
            .cover (Paint.rgb 20 32 62)
            .paper (Paint.rgb 28 48 92)
            .card (Paint.rgb 36 60 110)
            .ink (Paint.rgb 228 236 252)
            .blue (Paint.rgb 206 226 255)
            .red (Paint.rgb 255 128 96)
            .gold (Paint.rgb 220 196 130)
            .desk (Paint.rgb 12 18 32)
            .edge (Paint.rgb 60 80 120)
            .faint (Paint.rgb 70 94 140)
            .canary (Paint.rgb 226 208 120)
            .sakura (Paint.rgb 226 170 186)
            .mint (Paint.rgb 150 210 186)
            .sky (Paint.rgb 150 196 236))))))

  (module Kami
    (doc "Live book state: every control in the book dispatches an action here (the KamiEvent), producing the next state.")
    (type State
      (doc "All settings the book edits.")
      (record
        (.stock Int)
        (.bar Int)
        (.modules Int)
        (.drawers Int)
        (.gaps_out Int)
        (.gaps_in Int)
        (.radius Int)
        (.glass Int)
        (.tiling Int)
        (.snap Int)
        (.ffm Bool)
        (.dock Int)
        (.scale Int)
        (.fullscreen Bool)
        (.battery Int)
        (.lock Int)
        (.reduced Bool)
        (.pause Bool)
        (.plugins Int)
        (.saved Int)
        (.favorites Int)
        (.spotlight Bool)
        (.flyout Int)
        (.curve Int)
        (.events Int)
        (.kami Bool)
        (.dsel Int)
        (.disp String)))

    (let initial
      (doc "Factory state.")
      (State
        .stock 0
        .bar 0
        .modules 95
        .drawers 1
        .gaps_out 10
        .gaps_in 5
        .radius 8
        .glass 0
        .tiling 0
        .snap 1
        .ffm true
        .dock 0
        .scale 1
        .fullscreen false
        .battery 1
        .lock 0
        .reduced false
        .pause true
        .plugins 5
        .saved 4
        .favorites 7
        .spotlight true
        .flyout 0
        .curve 1
        .events 0
        .kami true
        .dsel 0
        .disp ""))

    (fn bit
      (doc "Is bit i set in mask?")
      ((mask Int) (i Int)) (returns Bool) (effects) (errors)
      (== (Std.Int.remainder (/ mask (pow2 i)) 2) 1))

    (fn pow2
      (doc "2 to the i.")
      ((i Int)) (returns Int) (effects) (errors)
      (do (let (mut r) 1) (let (mut k) 0) (while (< k i) (do (set r (* r 2)) (set k (+ k 1)))) r))

    (fn flip
      (doc "Toggle bit i.")
      ((mask Int) (i Int)) (returns Int) (effects) (errors)
      (if (bit mask i) (- mask (pow2 i)) (+ mask (pow2 i))))

    (fn clampi
      (doc "Clamp an Int.")
      ((v Int) (lo Int) (hi Int)) (returns Int) (effects) (errors)
      (if (< v lo) lo (if (> v hi) hi v)))

    (fn apply
      (doc "Dispatch one action code to the state.")
      ((s State) (a Int)) (returns State) (effects) (errors)
      (do
        (let g (/ a 100))
        (let i (- a (* g 100)))
        (let n (with s .events (+ (.events s) 1)))
        (match g
          (1 (with n .stock i))
          (2 (with n .bar i))
          (3 (with n .modules (flip (.modules s) i)))
          (4
            (match i
              (0 (with n .gaps_out (clampi (- (.gaps_out s) 2) 0 40)))
              (1 (with n .gaps_out (clampi (+ (.gaps_out s) 2) 0 40)))
              (2 (with n .gaps_in (clampi (- (.gaps_in s) 1) 0 20)))
              (3 (with n .gaps_in (clampi (+ (.gaps_in s) 1) 0 20)))
              (4 (with n .radius (clampi (- (.radius s) 2) 0 24)))
              (_ (with n .radius (clampi (+ (.radius s) 2) 0 24)))))
          (5 (with n .glass i))
          (6 (with n .tiling i))
          (7 (with n .scale i))
          (8 (with n .battery i))
          (9 (with n .reduced (Std.Bool.not (.reduced s))))
          (10 (with n .plugins (flip (.plugins s) i)))
          (13
            (with n
              .saved (if (bit (.saved s) (.stock s)) (.saved s) (+ (.saved s) (pow2 (.stock s))))))
          (14 (with n .stock i))
          (15 (with n .lock i))
          (16 (with n .dock i))
          (17 (with n .fullscreen (Std.Bool.not (.fullscreen s))))
          (18 (with n .snap i))
          (19 (with n .ffm (Std.Bool.not (.ffm s))))
          (12 (with n .stock (if (== i 0) 0 2)))
          (20 (with n .drawers (flip (.drawers s) i)))
          (21 (with n .favorites (flip (.favorites s) i)))
          (22 (with n .spotlight (Std.Bool.not (.spotlight s))))
          (23 (with n .flyout i))
          (24 (with n .curve i))
          (25 (with n .pause (Std.Bool.not (.pause s))))
          (26 (with n .kami (Std.Bool.not (.kami s))))
          (_ s))))

    (test "actions update state"
      (#expect (== (.stock (apply initial 102)) 2))
      (#expect (== (.gaps_out (apply initial 401)) 12))
      (#expect (== (bit (.modules (apply initial 300)) 0) false))
      (#expect (== (.reduced (apply initial 900)) true)))

    (fn encode
      (doc "The state as a Ship s-expression, as kami persists it.")
      ((s State)) (returns String) (effects) (errors)
      (do
        (let i
          (fn ((k String) (v Int))
            (Std.String.join ["  (" k " " (Std.Int.to_string v) ")\n"] (~sep ""))))
        (let b
          (fn ((k String) (v Bool))
            (Std.String.join ["  (" k " " (if v "true" "false") ")\n"] (~sep ""))))
        (Std.String.join
          [
            "(kami-state\n"
            (i "stock" (.stock s))
            (i "bar" (.bar s))
            (i "modules" (.modules s))
            (i "drawers" (.drawers s))
            (i "gaps_out" (.gaps_out s))
            (i "gaps_in" (.gaps_in s))
            (i "radius" (.radius s))
            (i "glass" (.glass s))
            (i "tiling" (.tiling s))
            (i "snap" (.snap s))
            (b "ffm" (.ffm s))
            (i "dock" (.dock s))
            (i "scale" (.scale s))
            (b "fullscreen" (.fullscreen s))
            (i "battery" (.battery s))
            (i "lock" (.lock s))
            (b "reduced" (.reduced s))
            (b "pause" (.pause s))
            (i "plugins" (.plugins s))
            (i "saved" (.saved s))
            (i "favorites" (.favorites s))
            (b "spotlight" (.spotlight s))
            (i "flyout" (.flyout s))
            (i "curve" (.curve s))
            (i "events" (.events s))
            (b "kami" (.kami s))
            (i "dsel" (.dsel s))
            (Std.String.join [" (disp " (if (== (.disp s) "") "-" (.disp s)) ")\n"] (~sep ""))
            ")\n"
          ]
          (~sep ""))))

    (fn slide
      (doc "Set a slider-backed value from a track fraction f in 0..1: 1 outer gap 0–40, 2 inner gap 0–20, 3 corner radius 0–24.")
      ((s State) (id Int) (f Std.Float)) (returns State) (effects) (errors)
      (do
        (let g (if (< f 0.0) 0.0 (if (> f 1.0) 1.0 f)))
        (let pick
          (fn ((hi Int))
            (Std.Float.whole_to_int (Std.Float.floored (+ (* g (Std.Float.from_int hi)) 0.5)))))
        (let n (with s .events (+ (.events s) 1)))
        (match id
          (1 (with n .gaps_out (pick 40)))
          (2 (with n .gaps_in (pick 20)))
          (_ (with n .radius (pick 24))))))

    (fn decode
      (doc "Read state back from its encoding: unknown or malformed fields keep their initial values.")
      ((text String)) (returns State) (effects) (errors)
      (do
        (let ws (Std.String.words text))
        (let (mut s) initial)
        (let (mut i) 0)
        (let n (Std.Array.len ws))
        (while (< (+ i 1) n)
          (do
            (let k (Std.String.trim_prefix (Std.Array.at ws i) (~prefix "(")))
            (let raw (Std.String.replace (Std.Array.at ws (+ i 1)) (~from ")") (~to "")))
            (let b (== raw "true"))
            (let v
              (match (Std.String.to_int raw)
                ((Std.Option.Some x) x)
                (_ -1)))
            (let pair
              (&&
                (Std.String.starts_with (Std.Array.at ws i) (~prefix "("))
                (Std.String.ends_with (Std.Array.at ws (+ i 1)) (~suffix ")"))))
            (if (&& pair (>= v 0))
              (set s
                (match k
                  ("stock" (with s .stock (clampi v 0 3)))
                  ("bar" (with s .bar v))
                  ("modules" (with s .modules v))
                  ("drawers" (with s .drawers v))
                  ("gaps_out" (with s .gaps_out (clampi v 0 40)))
                  ("gaps_in" (with s .gaps_in (clampi v 0 20)))
                  ("radius" (with s .radius (clampi v 0 24)))
                  ("glass" (with s .glass v))
                  ("tiling" (with s .tiling (clampi v 0 2)))
                  ("snap" (with s .snap v))
                  ("dock" (with s .dock v))
                  ("scale" (with s .scale v))
                  ("battery" (with s .battery v))
                  ("lock" (with s .lock v))
                  ("plugins" (with s .plugins v))
                  ("saved" (with s .saved v))
                  ("favorites" (with s .favorites v))
                  ("flyout" (with s .flyout v))
                  ("curve" (with s .curve v))
                  ("events" (with s .events v))
                  ("dsel" (with s .dsel (clampi v 0 9)))
                  (_ s)))
              (if (&& pair (|| (== raw "true") (== raw "false")))
                (set s
                  (match k
                    ("ffm" (with s .ffm b))
                    ("fullscreen" (with s .fullscreen b))
                    ("reduced" (with s .reduced b))
                    ("pause" (with s .pause b))
                    ("spotlight" (with s .spotlight b))
                    ("kami" (with s .kami b))
                    (_ s)))
                ()))
            (if (&& pair (== k "disp")) (set s (with s .disp (if (== raw "-") "" raw))) ())
            (if (&& pair (== k "disp")) (set s (with s .disp (if (== raw "-") "" raw))) ())
            (set i (+ i (if pair 2 1)))))
        s))

    (test "kami state survives encode and decode"
      (do
        (let s (with initial .stock 2 .gaps_out 17 .ffm false .radius 3 .events 9))
        (#expect (== (encode (decode (encode s))) (encode s))))))

  (module Ui
    (doc "Page widgets in two fountain-pen inks: blue for information, red (vermilion) for anything you can press.")
    (type Hit
      (doc "A pressable region on a page, in page pixels.")
      (record (.x Std.Float) (.y Std.Float) (.w Std.Float) (.h Std.Float) (.action Int)))

    (type Ctx
      (doc "Everything a page painter needs.")
      (record
        (.cv Paint.Canvas)
        (.at Ink.Atlas)
        (.pal Theme.Palette)
        (.hits (Std.Array.Buf Hit))
        (.st Kami.State)
        (.found (Std.Array String))
        (.keys (Std.Array String))
        (.rss_kb Int)
        (.time Std.Float)
        (.mons (Std.Array Disp.Mon))
        (.dfit String)
        (.dleft Int)
        (.bat String)))

    (let serif (doc "Body face.") 0)
    (let ital (doc "Display italic face, the pen hand.") 1)
    (let mono (doc "Mono face for readouts and glyph arrows.") 2)
    (let bold (doc "Bold serif face.") 3)
    (let pw (doc "Page width in px.") 768.0)
    (let ph (doc "Page height in px.") 1056.0)
    (let margin (doc "Page margin in px.") 44.0)

    (fn hit
      (doc "Register a pressable region.")
      ((c Ctx) (x Std.Float) (y Std.Float) (w Std.Float) (h Std.Float) (action Int))
      (returns Unit) (effects) (errors)
      (Std.Array.Buf.push (.hits c) (Hit .x x .y y .w w .h h .action action)))

    (fn txt
      (doc "Set text.")
      ((c Ctx) (face Int) (x Std.Float) (y Std.Float) (size Std.Float) (col Paint.Rgba) (s String))
      (returns Std.Float) (effects) (errors)
      (Paint.text (.cv c) (.at c) face x y size col s))

    (fn width
      (doc "Measure text.")
      ((c Ctx) (face Int) (size Std.Float) (s String)) (returns Std.Float) (effects) (errors)
      (Paint.text_width (.at c) face size s))

    (fn base
      (doc "Grid-paper ground with a deckled darker edge.")
      ((c Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (Paint.rect_uv (.cv c) 0.0 0.0 pw ph 0.0 0.0 1.0 1.0 (.paper p) Paint.grid)
        (Paint.rect (.cv c) 0.0 0.0 pw 5.0 (Paint.alpha (.edge p) 0.5))
        (Paint.rect (.cv c) 0.0 (- ph 5.0) pw 5.0 (Paint.alpha (.edge p) 0.5))))

    (fn header
      (doc "Mono running head with a dotted rule, and a footer with page navigation: the left page goes back (or closes the cover), the right page goes on (or closes the book at the end).")
      ((c Ctx) (chapter String) (files String) (n Int) (verso Bool))
      (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let head (.blue p))
        (let _a (txt c mono margin 50.0 15.0 head chapter))
        (let qw (+ (width c mono 17.0 "× Close") 28.0))
        (let _b
          (Paint.text_right
            (.cv c)
            (.at c)
            mono
            (if verso (- pw margin) (- (- (- pw margin) qw) 16.0))
            50.0
            15.0
            head
            (Std.String.join ["P. " (two n)] (~sep ""))))
        (if verso () (do (let _q (pill c (- (- pw margin) qw) 20.0 "× Close" false 1199)) ()))
        (Paint.dotted (.cv c) margin 64.0 (- pw (* 2.0 margin)) 1.4 (Paint.alpha (.blue p) 0.55))
        (let fy (- ph 92.0))
        (Paint.dotted (.cv c) margin fy (- pw (* 2.0 margin)) 1.4 (Paint.alpha (.blue p) 0.55))
        (let by (+ fy 22.0))
        (if verso
          (do
            (let _w
              (pill
                c
                margin
                by
                (if (== n 1) "← Close Cover" "← Previous")
                false
                (if (== n 1) 1101 1103)))
            (let _f
              (Paint.text_right
                (.cv c)
                (.at c)
                mono
                (- pw margin)
                (+ by 25.0)
                15.0
                (.blue p)
                files))
            ())
          (do
            (let _f
              (txt
                c
                mono
                margin
                (+ by 25.0)
                15.0
                (.blue p)
                (Std.String.join ["pp. " (two (- n 1)) "–" (two n) " of 12"] (~sep ""))))
            (let _k (switch c 236.0 (+ by 4.0) "KAMI" (.kami (.st c)) 2600))
            (let lbl (if (>= n 12) "Close Book ▮" "Next Page →"))
            (let w (+ (width c mono 17.0 lbl) 28.0))
            (let _w (pill c (- (- pw margin) w) by lbl false (if (>= n 12) 1101 1102)))
            ()))))

    (fn title
      (doc "Pen-hand page title.")
      ((c Ctx) (y Std.Float) (s String)) (returns Unit) (effects) (errors)
      (do (let _t (txt c ital margin y 40.0 (.ink (.pal c)) s)) ()))

    (fn h2
      (doc "Mono section label with a dotted rule.")
      ((c Ctx) (x Std.Float) (y Std.Float) (s String)) (returns Unit) (effects) (errors)
      (do
        (let e (txt c mono x y 16.0 (.ink (.pal c)) s))
        (Paint.dotted (.cv c) (+ e 10.0) (- y 5.0) 48.0 1.2 (Paint.alpha (.blue (.pal c)) 0.5))
        ()))

    (fn body
      (doc "Body copy in sumi ink.")
      ((c Ctx) (x Std.Float) (y Std.Float) (s String)) (returns Unit) (effects) (errors)
      (do (let _t (txt c serif x y 21.0 (.ink (.pal c)) s)) ()))

    (fn note
      (doc "Blue informational readout.")
      ((c Ctx) (x Std.Float) (y Std.Float) (s String)) (returns Unit) (effects) (errors)
      (do (let _t (txt c mono x y 18.0 (.blue (.pal c)) s)) ()))

    (fn pill
      (doc "A red-ink button; filled when active. Returns its width.")
      ((c Ctx) (x Std.Float) (y Std.Float) (label String) (active Bool) (action Int))
      (returns Std.Float) (effects) (errors)
      (pill_in c x y label active action (.red (.pal c)) (.paper (.pal c))))

    (fn pills
      (doc "A row of exclusive choices; returns the y below the row.")
      ((c Ctx) (x Std.Float) (y Std.Float) (labels (Std.Array String)) (selected Int) (base Int))
      (returns Std.Float) (effects) (errors)
      (do
        (let (mut px) x)
        (let (mut py) y)
        (let (mut i) 0)
        (for (l labels)
          (do
            (let w (+ (width c mono 17.0 l) 28.0))
            (if (> (+ px w) (- pw (+ margin 16.0))) (do (set px x) (set py (+ py 48.0))) ())
            (let _w (pill c px py l (== i selected) (+ base i)))
            (set px (+ px (+ w 8.0)))
            (set i (+ i 1))))
        (+ py 54.0)))

    (fn toggle
      (doc "Rounded red check box with a mono label and ON/OFF readout.")
      ((c Ctx) (x Std.Float) (y Std.Float) (label String) (on Bool) (action Int))
      (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (if on
          (Paint.rrect (.cv c) x y 24.0 24.0 5.0 (.red p))
          (Paint.rframe (.cv c) x y 24.0 24.0 5.0 1.6 (.red p)))
        (if on
          (do
            (Paint.line (.cv c) (+ x 6.0) (+ y 12.0) (+ x 10.5) (+ y 17.0) 2.4 (.paper p))
            (Paint.line (.cv c) (+ x 10.5) (+ y 17.0) (+ x 18.0) (+ y 7.0) 2.4 (.paper p)))
          ())
        (let e (txt c mono (+ x 36.0) (+ y 19.0) 18.0 (.ink p) label))
        (let _o
          (txt
            c
            mono
            (+ e 10.0)
            (+ y 18.0)
            14.0
            (if on (.red p) (Paint.alpha (.blue p) 0.7))
            (if on "ON" "OFF")))
        (hit c (- x 4.0) (- y 4.0) (+ (- e x) 44.0) 32.0 action)))

    (fn stepper
      (doc "Blue label, red − value + controls.")
      ((c Ctx) (x Std.Float) (y Std.Float) (label String) (value String) (dec Int) (inc Int))
      (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let _l (txt c serif x (+ y 22.0) 18.0 (.ink p) label))
        (let bx (+ x 190.0))
        (Paint.frame (.cv c) bx y 32.0 32.0 1.6 (.red p))
        (let _m (Paint.text_center (.cv c) (.at c) mono (+ bx 16.0) (+ y 22.0) 18.0 (.red p) "-"))
        (hit c bx y 32.0 32.0 dec)
        (let _v
          (Paint.text_center (.cv c) (.at c) mono (+ bx 72.0) (+ y 22.0) 16.0 (.blue p) value))
        (Paint.frame (.cv c) (+ bx 112.0) y 32.0 32.0 1.6 (.red p))
        (let _pl (Paint.text_center (.cv c) (.at c) mono (+ bx 128.0) (+ y 22.0) 18.0 (.red p) "+"))
        (hit c (+ bx 112.0) y 32.0 32.0 inc)))

    (fn sticky
      (doc "Adhesive note: lifted shadow, darker glue band, mono title and tag. Content starts 52 px down.")
      ((c Ctx)
        (x Std.Float)
        (y Std.Float)
        (w Std.Float)
        (h Std.Float)
        (col Paint.Rgba)
        (title String)
        (tag String))
      (returns Unit) (effects) (errors)
      (do
        (let shadow (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.07))
        (Paint.rrect (.cv c) (+ x 3.0) (+ y 9.0) w h 4.0 shadow)
        (Paint.rrect (.cv c) (+ x 1.0) (+ y 4.0) w h 4.0 shadow)
        (Paint.textured (.cv c) x y w h col Paint.paper)
        (Paint.rect (.cv c) x y w 6.0 (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.09))
        (let ink (on_note c))
        (let _t (txt c mono (+ x 16.0) (+ y 34.0) 17.0 ink title))
        (let _g
          (Paint.text_right
            (.cv c)
            (.at c)
            mono
            (- (+ x w) 16.0)
            (+ y 34.0)
            14.0
            (Paint.alpha ink 0.6)
            tag))
        ()))

    (fn on_note
      (doc "Dark ink for text sitting on a sticky note.")
      ((c Ctx)) (returns Paint.Rgba) (effects) (errors)
      (Paint.rgb 46 38 33))

    (fn swatch
      (doc "Rounded colour chip with a mono caption.")
      ((c Ctx) (x Std.Float) (y Std.Float) (s Std.Float) (col Paint.Rgba) (label String))
      (returns Unit) (effects) (errors)
      (do
        (Paint.rrect (.cv c) (+ x 2.0) (+ y 4.0) s s 8.0 (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.1))
        (Paint.rrect (.cv c) x y s s 8.0 col)
        (Paint.rframe (.cv c) x y s s 8.0 1.0 (Paint.alpha (.ink (.pal c)) 0.25))
        (let _t
          (Paint.text_center
            (.cv c)
            (.at c)
            mono
            (+ x (* 0.5 s))
            (+ y (+ s 22.0))
            13.0
            (.blue (.pal c))
            label))
        ()))

    (fn meter
      (doc "Rounded blue readout bar.")
      ((c Ctx) (x Std.Float) (y Std.Float) (w Std.Float) (frac Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (Paint.rrect (.cv c) x y w 16.0 8.0 (Paint.alpha (.blue (.pal c)) 0.15))
        (Paint.rrect (.cv c) x y (* w frac) 16.0 8.0 (Paint.alpha (.blue (.pal c)) 0.85))))

    (fn ifs
      (doc "Int to string.")
      ((v Int)) (returns String) (effects) (errors)
      (Std.Int.to_string v))

    (fn pill_in
      (doc "A rounded mono button in a given ink; filled when active. Returns its width.")
      ((c Ctx)
        (x Std.Float)
        (y Std.Float)
        (label String)
        (active Bool)
        (action Int)
        (ink Paint.Rgba)
        (ground Paint.Rgba))
      (returns Std.Float) (effects) (errors)
      (do
        (let w (+ (width c mono 17.0 label) 28.0))
        (let h 38.0)
        (if active
          (Paint.rrect (.cv c) x y w h 6.0 ink)
          (do
            (Paint.rrect (.cv c) x y w h 6.0 (Paint.alpha ground 0.55))
            (Paint.rframe (.cv c) x y w h 6.0 1.5 ink)))
        (let _t (txt c mono (+ x 14.0) (+ y 26.0) 17.0 (if active ground ink) label))
        (hit c x y w h action)
        w))

    (fn slider
      (doc "Ink slider for a sticky note: mono label, blue value, red filled track and knob. Its hit spans the track plus 10 px each side; Book drags it.")
      ((c Ctx)
        (x Std.Float)
        (y Std.Float)
        (w Std.Float)
        (label String)
        (v Int)
        (lo Int)
        (hi Int)
        (unit String)
        (action Int))
      (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let _l (txt c mono x (+ y 16.0) 18.0 (.ink p) label))
        (let _v
          (Paint.text_right
            (.cv c)
            (.at c)
            mono
            (+ x w)
            (+ y 16.0)
            18.0
            (.blue p)
            (Std.String.join [(ifs v) unit] (~sep ""))))
        (let f (/ (Std.Float.from_int (- v lo)) (Std.Float.from_int (if (> hi lo) (- hi lo) 1))))
        (let ty (+ y 36.0))
        (Paint.rect (.cv c) x (- ty 3.0) w 6.0 (Paint.alpha (.ink p) 0.16))
        (Paint.rect (.cv c) x (- ty 3.0) (* w f) 6.0 (.red p))
        (let kx (+ x (* w f)))
        (Paint.rect (.cv c) (- kx 11.0) (- ty 11.0) 22.0 22.0 (.red p))
        (Paint.rect (.cv c) (- kx 4.0) (- ty 4.0) 8.0 8.0 (.paper p))
        (hit c (- x 10.0) (- ty 18.0) (+ w 20.0) 36.0 action)))

    (fn two
      (doc "Two-digit page number.")
      ((n Int)) (returns String) (effects) (errors)
      (if (< n 10) (Std.String.join ["0" (ifs n)] (~sep "")) (ifs n)))

    (fn card
      (doc "A bordered panel with a mono title and an optional tag on the right; returns where its content starts.")
      ((c Ctx) (x Std.Float) (y Std.Float) (w Std.Float) (h Std.Float) (title String) (tag String))
      (returns Std.Float) (effects) (errors)
      (do
        (let p (.pal c))
        (Paint.rrect (.cv c) x y w h 10.0 (Paint.mix (.paper p) (.edge p) 0.55))
        (Paint.rframe (.cv c) x y w h 10.0 1.5 (Paint.alpha (.blue p) 0.75))
        (let _t (txt c mono (+ x 16.0) (+ y 32.0) 17.0 (.ink p) title))
        (let _g
          (Paint.text_right (.cv c) (.at c) mono (- (+ x w) 16.0) (+ y 32.0) 15.0 (.blue p) tag))
        (+ y 54.0)))

    (fn switch
      (doc "An on/off switch: a rounded track with a sliding knob, a mono label and the state in words. Returns the x after it.")
      ((c Ctx) (x Std.Float) (y Std.Float) (label String) (on Bool) (action Int))
      (returns Std.Float) (effects) (errors)
      (do
        (let p (.pal c))
        (let tw 52.0)
        (let th 30.0)
        (if on
          (Paint.rrect (.cv c) x y tw th 15.0 (.red p))
          (do
            (Paint.rrect (.cv c) x y tw th 15.0 (Paint.alpha (.ink p) 0.18))
            (Paint.rframe (.cv c) x y tw th 15.0 1.4 (Paint.alpha (.ink p) 0.45))))
        (let kx (if on (+ x 25.0) (+ x 3.0)))
        (Paint.rrect (.cv c) kx (+ y 3.0) 24.0 24.0 12.0 (.paper p))
        (let e (txt c mono (+ x 64.0) (+ y 21.0) 17.0 (.ink p) label))
        (let e2
          (txt
            c
            mono
            (+ e 10.0)
            (+ y 21.0)
            17.0
            (if on (.red p) (Paint.alpha (.ink p) 0.6))
            (if on "ON" "OFF")))
        (hit c (- x 4.0) (- y 4.0) (+ (- e2 x) 8.0) (+ th 8.0) action)
        e2))

    (fn on_paper
      (doc "The context for drawing on a sticky note: the light Washi palette, so a note reads the same, dark ink on bright paper, on every stock.")
      ((c Ctx)) (returns Ctx) (effects) (errors)
      (with c .pal (Theme.stock 0))))

  (module Pages
    (doc "What is printed on every page. Texture slots: 0 cover, 1 front endpaper, 2 contents, 3..14 pp. 01-12, 15 back endpaper.")
    (let slots (doc "Number of page textures.") 16)

    (fn cat
      (doc "Concatenate strings.")
      ((parts (Std.Array String))) (returns String) (effects) (errors)
      (Std.String.join parts (~sep "")))

    (fn ch
      (doc "Running header text for chapter n.")
      ((n Int)) (returns String) (effects) (errors)
      (match n
        (1 "CH. I · DISPLAY & WINDOW MANAGEMENT")
        (2 "CH. II · USER INTERFACE & SYSTEM BAR")
        (3 "CH. III · THEMES & MOODBOARD")
        (4 "CH. IV · APPLICATIONS & INPUT")
        (5 "CH. V · POWER & ACCESSIBILITY")
        (_ "CH. VI · DEVELOPMENT & COLOPHON")))

    (fn files
      (doc "Module files behind chapter n.")
      ((n Int)) (returns String) (effects) (errors)
      (match n
        (1 "display.ship · windows.ship")
        (2 "bar_tanzaku.ship · island_kado.ship")
        (3 "themes.ship · moodboard.ship")
        (4 "apps.ship · input.ship")
        (5 "power.ship · accessibility.ship")
        (_ "dev_tools.ship · plugins.ship")))

    (fn folio
      (doc "Folio label for page n.")
      ((n Int)) (returns String) (effects) (errors)
      (if (< n 10) (cat ["p. 0" (Std.Int.to_string n)]) (cat ["p. " (Std.Int.to_string n)])))

    (fn paint
      (doc "Paint texture slot i.")
      ((c Ui.Ctx) (i Int)) (returns Unit) (effects) (errors)
      (match i
        (0 (cover c))
        (1 (endpaper c true))
        (2 (contents c))
        (15 (endpaper c false))
        (_
          (do
            (let n (- i 2))
            (Ui.base c)
            (Ui.header c (ch (/ (+ n 1) 2)) (files (/ (+ n 1) 2)) n (== (Std.Int.remainder n 2) 1))
            (match n
              (1 (p01 c))
              (2 (p02 c))
              (3 (p03 c))
              (4 (p04 c))
              (5 (p05 c))
              (6 (p06 c))
              (7 (p07 c))
              (8 (p08 c))
              (9 (p09 c))
              (10 (p10 c))
              (11 (p11 c))
              (_ (p12 c)))))))

    (fn cover
      (doc "The cover art of a bound hardcover. Its left 90 px are the spine (gold bands and a spine label), which the 3D spine wears. The front board shows the rest: the hinge groove, blind-tooled and gold fillets, a sunken title panel with the foil title, the turning fold emblem, riveted brass corners, and the stock and open controls stamped in foil.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let cv (.cv c))
        (let w Ui.pw)
        (let h Ui.ph)
        (let gold (.gold p))
        (let dark (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.3))
        (let lit (Paint.Rgba .r 1.0 .g 1.0 .b 1.0 .a 0.08))
        (Paint.textured cv 0.0 0.0 w h (.cover p) Paint.leather)
        (Paint.rect cv 0.0 0.0 90.0 h (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.16))
        (Paint.rect cv 0.0 0.0 10.0 h (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.18))
        (Paint.rect cv 28.0 0.0 36.0 h (Paint.Rgba .r 1.0 .g 1.0 .b 1.0 .a 0.018))
        (band c 70.0)
        (band c 250.0)
        (band c 806.0)
        (band c 986.0)
        (Paint.rrect cv 14.0 104.0 62.0 112.0 4.0 (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.28))
        (Paint.rframe cv 14.0 104.0 62.0 112.0 4.0 1.2 (Paint.alpha gold 0.8))
        (let _sp (Paint.text_center cv (.at c) Ui.serif 45.0 152.0 22.0 gold "O"))
        (let _sv
          (Paint.text_center cv (.at c) Ui.mono 45.0 190.0 11.0 (Paint.alpha gold 0.85) "VOL. I"))
        ()
        ()
        (Paint.rect cv 88.0 0.0 5.0 h (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.42))
        (Paint.rect cv 93.0 0.0 2.0 h (Paint.Rgba .r 1.0 .g 1.0 .b 1.0 .a 0.1))
        (Paint.rect cv 98.0 0.0 1.0 h (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.18))
        (let fx 122.0)
        (let fw (- w 152.0))
        (Paint.frame cv fx 34.0 fw (- h 68.0) 1.0 dark)
        (Paint.frame cv (+ fx 1.0) 35.0 fw (- h 68.0) 1.0 lit)
        (Paint.frame cv (+ fx 12.0) 46.0 (- fw 24.0) (- h 92.0) 1.6 (Paint.alpha gold 0.75))
        (Paint.dashed cv (+ fx 20.0) 54.0 (- fw 40.0) (- h 108.0) 1.5 8.0 (Paint.alpha gold 0.4))
        (corner c w 0.0 -1.0 1.0)
        (corner c w h -1.0 -1.0)
        (let cx (+ fx (* 0.5 fw)))
        (let px (- cx 230.0))
        (Paint.rrect cv px 150.0 460.0 210.0 6.0 (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.2))
        (Paint.rect cv px 150.0 460.0 4.0 (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.35))
        (Paint.rect cv px 150.0 4.0 210.0 (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.25))
        (Paint.rect cv px 357.0 460.0 3.0 (Paint.Rgba .r 1.0 .g 1.0 .b 1.0 .a 0.1))
        (Paint.rect cv (+ px 457.0) 150.0 3.0 210.0 (Paint.Rgba .r 1.0 .g 1.0 .b 1.0 .a 0.07))
        (Paint.rframe cv (+ px 10.0) 160.0 440.0 190.0 4.0 1.4 (Paint.alpha gold 0.8))
        (let _s1
          (Paint.text_center
            cv
            (.at c)
            Ui.bold
            (+ cx 2.0)
            255.0
            70.0
            (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.5)
            "ORIGAMI"))
        (let _h1
          (Paint.text_center
            cv
            (.at c)
            Ui.bold
            (- cx 1.0)
            251.0
            70.0
            (Paint.Rgba .r 1.0 .g 0.95 .b 0.8 .a 0.35)
            "ORIGAMI"))
        (let _t1 (Paint.text_center cv (.at c) Ui.bold cx 253.0 70.0 gold "ORIGAMI"))
        (Paint.rect cv (- cx 80.0) 280.0 160.0 1.5 (Paint.alpha gold 0.7))
        (let _t2
          (Paint.text_center
            cv
            (.at c)
            Ui.ital
            cx
            322.0
            32.0
            (Paint.alpha gold 0.92)
            "The Book of Aesthetics"))
        (prism c cx 580.0 140.0 (.time c))
        (let _f
          (Paint.text_center
            cv
            (.at c)
            Ui.mono
            cx
            800.0
            15.0
            (Paint.alpha gold 0.8)
            (cat ["ACTIVE FOLD · " (.name p)])))
        (Paint.rect cv (- cx 200.0) 826.0 400.0 1.0 (Paint.alpha gold 0.4))
        (Paint.rect cv (- cx 200.0) 900.0 400.0 1.0 (Paint.alpha gold 0.4))
        (let lw (Ui.width c Ui.mono 19.0 "LIGHT"))
        (let dw (Ui.width c Ui.mono 19.0 "DARK"))
        (let ow (Ui.width c Ui.mono 19.0 "OPEN"))
        (let uw (Ui.width c Ui.mono 19.0 "UNFOLD STOCK"))
        (let gap 30.0)
        (let total (+ (+ (+ lw dw) (+ ow uw)) (* 3.0 gap)))
        (let x0 (- cx (* 0.5 total)))
        (let _l (foil c x0 870.0 "LIGHT" (Std.Bool.not (.dark p)) 1200))
        (let x1 (+ x0 (+ lw gap)))
        (let _d (foil c x1 870.0 "DARK" (.dark p) 1201))
        (let x2 (+ x1 (+ dw gap)))
        (let _o (foil c x2 870.0 "OPEN" false 1100))
        (let x3 (+ x2 (+ ow gap)))
        (let _u (foil c x3 870.0 "UNFOLD STOCK" false 1105))
        (Paint.rect cv (- x1 (* 0.5 gap)) 858.0 1.0 18.0 (Paint.alpha gold 0.45))
        (Paint.rect cv (- x2 (* 0.5 gap)) 858.0 1.0 18.0 (Paint.alpha gold 0.45))
        (Paint.rect cv (- x3 (* 0.5 gap)) 858.0 1.0 18.0 (Paint.alpha gold 0.45))
        (let _v
          (Paint.text_center
            cv
            (.at c)
            Ui.mono
            cx
            968.0
            11.0
            (Paint.alpha gold 0.5)
            "hand-bound in pure ship-lang"))
        ()))

    (fn corner
      (doc "Brass corner guard at (x,y) pointing inward by (sx,sy): a folded metal triangle with a lit edge and a rivet.")
      ((c Ui.Ctx) (x Std.Float) (y Std.Float) (sx Std.Float) (sy Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (let k 74.0)
        (let cv (.cv c))
        (Paint.quad
          cv
          (+ x (* sx 3.0))
          (+ y (* sy 3.0))
          (+ x (* sx (+ k 3.0)))
          (+ y (* sy 3.0))
          (+ x (* sx 3.0))
          (+ y (* sy (+ k 3.0)))
          (+ x (* sx 3.0))
          (+ y (* sy (+ k 3.0)))
          0.0
          0.0
          1.0
          1.0
          (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.35)
          Paint.brass)
        (Paint.quad
          cv
          x
          y
          (+ x (* sx k))
          y
          x
          (+ y (* sy k))
          x
          (+ y (* sy k))
          0.0
          0.0
          1.0
          1.0
          (.gold (.pal c))
          Paint.brass)
        (Paint.line
          cv
          (+ x (* sx k))
          y
          x
          (+ y (* sy k))
          2.5
          (Paint.Rgba .r 1.0 .g 0.95 .b 0.75 .a 0.45))
        (Paint.rrect
          cv
          (- (+ x (* sx 20.0)) 4.0)
          (- (+ y (* sy 20.0)) 4.0)
          8.0
          8.0
          4.0
          (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.35))
        (Paint.rrect
          cv
          (- (+ x (* sx 20.0)) 3.0)
          (- (+ y (* sy 20.0)) 3.5)
          6.0
          6.0
          3.0
          (Paint.Rgba .r 1.0 .g 0.93 .b 0.7 .a 0.8))))

    (fn prism
      (doc "Wireframe diamond prism, rotated by time.")
      ((c Ui.Ctx) (cx Std.Float) (cy Std.Float) (r Std.Float) (t Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (let col (Paint.alpha (.gold (.pal c)) 0.85))
        (let tilt 0.35)
        (let top_y (- cy (* r 1.15)))
        (let bot_y (+ cy (* r 1.25)))
        (let (mut i) 0)
        (while (< i 6)
          (do
            (let a0 (+ (* t 0.6) (* (Std.Float.from_int i) 1.0471976)))
            (let a1 (+ a0 1.0471976))
            (let x0 (+ cx (* r (Std.Float.cos a0))))
            (let y0 (+ (- cy (* r 0.25)) (* r (* tilt (Std.Float.sin a0)))))
            (let x1 (+ cx (* r (Std.Float.cos a1))))
            (let y1 (+ (- cy (* r 0.25)) (* r (* tilt (Std.Float.sin a1)))))
            (let front (> (Std.Float.sin a0) -0.2))
            (let lc (if front col (Paint.alpha col 0.3)))
            (Paint.line (.cv c) x0 y0 x1 y1 1.6 lc)
            (Paint.line (.cv c) x0 y0 cx top_y 1.2 lc)
            (Paint.line (.cv c) x0 y0 cx bot_y 1.2 lc)
            (set i (+ i 1))))
        (Paint.rect (.cv c) (- cx 3.0) (- top_y 3.0) 6.0 6.0 col)))

    (fn endpaper
      (doc "Patterned endpaper: a lattice of folded cranes' diamonds.")
      ((c Ui.Ctx) (front Bool)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (Paint.textured
          (.cv c)
          0.0
          0.0
          Ui.pw
          Ui.ph
          (Paint.mix (.card p) (.cover p) 0.12)
          Paint.paper)
        (let col (Paint.alpha (.cover p) 0.22))
        (let (mut y) 30.0)
        (let (mut row) 0)
        (while (< y Ui.ph)
          (do
            (let (mut x) (if (== (Std.Int.remainder row 2) 0) 30.0 78.0))
            (while (< x Ui.pw)
              (do
                (Paint.line (.cv c) x (- y 14.0) (+ x 14.0) y 1.4 col)
                (Paint.line (.cv c) (+ x 14.0) y x (+ y 14.0) 1.4 col)
                (Paint.line (.cv c) x (+ y 14.0) (- x 14.0) y 1.4 col)
                (Paint.line (.cv c) (- x 14.0) y x (- y 14.0) 1.4 col)
                (set x (+ x 96.0))))
            (set y (+ y 48.0))
            (set row (+ row 1))))
        (if front
          (do
            (Paint.rect (.cv c) 214.0 380.0 340.0 220.0 (.card p))
            (Paint.frame (.cv c) 226.0 392.0 316.0 196.0 1.2 (Paint.alpha (.red p) 0.7))
            (let _a
              (Paint.text_center (.cv c) (.at c) Ui.mono 384.0 440.0 13.0 (.blue p) "EX LIBRIS"))
            (let _b (Paint.text_center (.cv c) (.at c) Ui.ital 384.0 500.0 40.0 (.ink p) "Origami"))
            (let _d
              (Paint.text_center
                (.cv c)
                (.at c)
                Ui.serif
                384.0
                548.0
                15.0
                (.blue p)
                "a desktop, folded by hand"))
            ())
          (do
            (Paint.rect (.cv c) 284.0 470.0 200.0 110.0 (.card p))
            (let _f (Paint.text_center (.cv c) (.at c) Ui.ital 384.0 540.0 40.0 (.ink p) "Fin."))
            ()))))

    (fn contents
      (doc "Contents page; every chapter is a red link.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (Ui.base c)
        (let _h (Ui.txt c Ui.serif Ui.margin 58.0 15.0 (.blue p) "THE BOOK OF AESTHETICS"))
        (Paint.rect
          (.cv c)
          Ui.margin
          70.0
          (- Ui.pw (* 2.0 Ui.margin))
          1.2
          (Paint.alpha (.blue p) 0.55))
        (Ui.title c 160.0 "Contents")
        (let names
          [
            "Display & Window Management"
            "User Interface & System Bar"
            "Theme Customization & Moodboard"
            "Application Management & Interaction"
            (if (== (.bat c) "") "Lock, Motion & Accessibility" "Power, Battery & Accessibility")
            "Development, Plugins & Colophon"
          ])
        (let numerals ["I" "II" "III" "IV" "V" "VI"])
        (let (mut i) 0)
        (for (nm names)
          (do
            (let y (+ 250.0 (* (Std.Float.from_int i) 104.0)))
            (let _r (Ui.txt c Ui.ital Ui.margin (+ y 6.0) 30.0 (.blue p) (Std.Array.at numerals i)))
            (let _n (Ui.txt c Ui.serif (+ Ui.margin 70.0) y 21.0 (.ink p) nm))
            (let pp (cat ["pp. " (folio2 (+ (* i 2) 1)) "–" (folio2 (+ (* i 2) 2))]))
            (let _p
              (Ui.txt
                c
                Ui.mono
                (+ Ui.margin 70.0)
                (+ y 28.0)
                13.0
                (.blue p)
                (cat [pp "   ·   " (files (+ i 1))])))
            (let _g (Ui.pill c (- Ui.pw 150.0) (- y 24.0) "Turn →" false (+ 1111 i)))
            (Paint.rect
              (.cv c)
              (+ Ui.margin 70.0)
              (+ y 46.0)
              (- Ui.pw (+ (* 2.0 Ui.margin) 70.0))
              0.8
              (.faint p))
            (set i (+ i 1))))
        (do
          (let _cc (Ui.pill c Ui.margin (- Ui.ph 70.0) "← Close Cover" false 1101))
          (let _cq
            (Ui.pill
              c
              (- (- Ui.pw Ui.margin) (+ (Ui.width c Ui.mono 17.0 "× Close") 28.0))
              (- Ui.ph 70.0)
              "× Close"
              false
              1199))
          (let _nt
            (Ui.txt
              c
              Ui.mono
              (+ Ui.margin 190.0)
              (- Ui.ph 45.0)
              15.0
              (.blue (.pal c))
              "Arrow keys turn  ·  Esc closes"))
          ())))

    (fn folio2
      (doc "Two-digit page number.")
      ((n Int)) (returns String) (effects) (errors)
      (if (< n 10) (cat ["0" (Std.Int.to_string n)]) (Std.Int.to_string n)))

    (fn p01
      (doc "The display matrix: every connected display drawn to scale where it sits on a grid, dragged to rearrange (snapping edge to edge), and the selected one's resolution, refresh rate, whole-pixel scale and rotation. kami applies each change live; the book then asks to keep it and reverts after 12 s.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (let cv (.cv c))
        (Ui.title c 118.0 "Display")
        (let outs (Disp.layout (.disp st) (.mons c)))
        (let n (Std.Array.len outs))
        (let _c1
          (Ui.card
            c
            m
            146.0
            680.0
            350.0
            "DISPLAY MATRIX"
            (if (.kami st)
              (cat [(Std.Int.to_string n) (if (== n 1) " display · live" " displays · live")])
              "kami off · preview")))
        (Paint.rrect cv Disp.bx Disp.by Disp.bw Disp.bh 6.0 (Paint.alpha (.ink p) 0.035))
        (let (mut gx) (+ Disp.bx 24.0))
        (while (< gx (+ Disp.bx Disp.bw))
          (do
            (Paint.rect cv gx Disp.by 1.0 Disp.bh (Paint.alpha (.blue p) 0.12))
            (set gx (+ gx 24.0))))
        (let (mut gy) (+ Disp.by 24.0))
        (while (< gy (+ Disp.by Disp.bh))
          (do
            (Paint.rect cv Disp.bx gy Disp.bw 1.0 (Paint.alpha (.blue p) 0.12))
            (set gy (+ gy 24.0))))
        (let fit (Disp.fit (Disp.layout (.dfit c) (.mons c))))
        (let ox (Std.Array.at fit 0))
        (let oy (Std.Array.at fit 1))
        (let k (Std.Array.at fit 2))
        (let sel (Disp.clampi (.dsel st) 0 (if (> n 0) (- n 1) 0)))
        (let (mut j) 0)
        (for (o outs)
          (do
            (let s (Disp.size o))
            (let tx (+ ox (* k (Std.Float.from_int (.x o)))))
            (let ty (+ oy (* k (Std.Float.from_int (.y o)))))
            (let tw (* k (Std.Float.from_int (Std.Array.at s 0))))
            (let th (* k (Std.Float.from_int (Std.Array.at s 1))))
            (let on (== j sel))
            (let ink (if on (.red p) (.blue p)))
            (Paint.rrect
              cv
              (+ tx 2.0)
              (+ ty 2.0)
              (- tw 4.0)
              (- th 4.0)
              5.0
              (Paint.mix (.paper p) ink 0.12))
            (Paint.rframe cv (+ tx 2.0) (+ ty 2.0) (- tw 4.0) (- th 4.0) 5.0 (if on 3.0 1.5) ink)
            (let si (Disp.step_of (.sc o)))
            (let _a (Ui.txt c Ui.mono (+ tx 12.0) (+ ty 28.0) 16.0 ink (.name o)))
            (let _b
              (Ui.txt
                c
                Ui.mono
                (+ tx 12.0)
                (+ ty 50.0)
                14.0
                (.ink p)
                (cat [(Std.Int.to_string (.w o)) "×" (Std.Int.to_string (.h o))])))
            (let _d
              (Ui.txt
                c
                Ui.mono
                (+ tx 12.0)
                (+ ty 70.0)
                14.0
                (.ink p)
                (cat
                  [
                    (Std.Int.to_string (Disp.round (Disp.num (.hz o))))
                    " Hz · "
                    (if (< si 0) (.sc o) (Std.Array.at Disp.scale_labels si))
                  ])))
            (let _r
              (if (> (.tf o) 0)
                (Ui.txt
                  c
                  Ui.mono
                  (+ tx 12.0)
                  (+ ty 90.0)
                  14.0
                  ink
                  (cat [(Std.Int.to_string (* 90 (.tf o))) "°"]))
                0.0))
            (Ui.hit c tx ty tw th (+ 2700 j))
            (set j (+ j 1))))
        (if (== n 0)
          (Ui.note c (+ Disp.bx 24.0) (+ Disp.by 120.0) "Hyprland reported no displays.")
          ())
        (Ui.note c x 470.0 "Drag a display to move it; it snaps edge to edge.")
        (if (== n 0)
          ()
          (do
            (let o (Std.Array.at outs sel))
            (let modes (Disp.modes_of (.mons c) (.name o)))
            (let res (cat [(Std.Int.to_string (.w o)) "x" (Std.Int.to_string (.h o))]))
            (let yc
              (Ui.card c m 512.0 680.0 372.0 (cat [(.name o) " · MODE"]) "whole-pixel scales"))
            (let lx x)
            (let px (+ x 128.0))
            (let lab
              (fn ((y Std.Float) (s String)) (Ui.txt c Ui.mono lx (+ y 26.0) 14.0 (.ink p) s)))
            (let rs (Disp.resolutions modes))
            (let rl (Std.Array.Buf.new))
            (let (mut rsel) -1)
            (let (mut i) 0)
            (for (r rs)
              (do
                (Std.Array.Buf.push rl (Std.String.replace r (~from "x") (~to "×")))
                (if (== r res) (set rsel i) ())
                (set i (+ i 1))))
            (let _l1 (lab yc "RESOLUTION"))
            (let y2 (Ui.pills c px yc (Std.Array.Buf.freeze rl) rsel 2800))
            (let hs (Disp.rates modes res))
            (let hl (Std.Array.Buf.new))
            (let (mut hsel) -1)
            (set i 0)
            (for (h hs)
              (do
                (Std.Array.Buf.push hl (cat [(Std.Int.to_string (Disp.round (Disp.num h))) " Hz"]))
                (if (== (Disp.round (Disp.num h)) (Disp.round (Disp.num (.hz o)))) (set hsel i) ())
                (set i (+ i 1))))
            (let _l2 (lab y2 "REFRESH"))
            (let y3 (Ui.pills c px y2 (Std.Array.Buf.freeze hl) hsel 2900))
            (let _l3 (lab y3 "SCALE"))
            (let cur (Disp.step_of (.sc o)))
            (let (mut sx) px)
            (let (mut sy) y3)
            (set i 0)
            (for (l Disp.scale_labels)
              (do
                (if (Disp.whole (.w o) (.h o) i)
                  (do
                    (let w (+ (Ui.width c Ui.mono 17.0 l) 28.0))
                    (if (> (+ sx w) (- Ui.pw (+ m 16.0))) (do (set sx px) (set sy (+ sy 48.0))) ())
                    (let _w (Ui.pill c sx sy l (== i cur) (+ 3000 i)))
                    (set sx (+ sx (+ w 8.0))))
                  ())
                (set i (+ i 1))))
            (let y4 (+ sy 54.0))
            (let _l4 (lab y4 "ROTATION"))
            (let _y5 (Ui.pills c px y4 ["0°" "90°" "180°" "270°"] (.tf o) 3100))
            ()))
        (if (> (.dleft c) 0)
          (do
            (Paint.rrect cv m 896.0 680.0 56.0 8.0 (Paint.mix (.paper p) (.red p) 0.16))
            (Paint.rframe cv m 896.0 680.0 56.0 8.0 2.0 (.red p))
            (let _k
              (Ui.txt
                c
                Ui.mono
                x
                930.0
                16.0
                (.ink p)
                (cat ["Keep these display settings? " (Std.Int.to_string (.dleft c)) " s"])))
            (let _p1 (Ui.pill c 520.0 905.0 "Keep" true 3200))
            (let _p2 (Ui.pill c 606.0 905.0 "Revert" false 3201))
            ())
          (Ui.note c x 926.0 "Live through kami, in RAM; hyprctl reload restores."))))

    (fn p02
      (doc "Tiling, snapping, focus, and the live gaps sticky.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Windows")
        (let y0 (Ui.card c m 146.0 680.0 300.0 "LAYOUT & SNAPPING" "this workspace · live"))
        (let y1 (Ui.pills c x y0 ["Tiling" "Scrolling" "Floating"] (.tiling st) 600))
        (let g (* 0.6 (Std.Float.from_int (.gaps_in st))))
        (let go (* 0.6 (Std.Float.from_int (.gaps_out st))))
        (let fw 290.0)
        (let fh 150.0)
        (let bx (+ x go))
        (let by (+ y1 go))
        (let bw (- fw (* 2.0 go)))
        (let bh (- fh (* 2.0 go)))
        (let r (* 0.5 (Std.Float.from_int (.radius st))))
        (Paint.rframe (.cv c) x y1 fw fh 6.0 1.2 (Paint.alpha (.ink p) 0.35))
        (let win (Paint.alpha (.blue p) 0.2))
        (let box
          (fn ((bx2 Std.Float) (by2 Std.Float) (w2 Std.Float) (h2 Std.Float))
            (if (> r 0.5)
              (Paint.rrect (.cv c) bx2 by2 w2 h2 r win)
              (Paint.rect (.cv c) bx2 by2 w2 h2 win))))
        (match (.tiling st)
          (0
            (do
              (box bx by (- (* 0.5 bw) g) bh)
              (box (+ bx (+ (* 0.5 bw) g)) by (- (* 0.5 bw) g) (- (* 0.5 bh) g))
              (box
                (+ bx (+ (* 0.5 bw) g))
                (+ by (+ (* 0.5 bh) g))
                (- (* 0.5 bw) g)
                (- (* 0.5 bh) g))))
          (1
            (do
              (box bx by (- (* 0.46 bw) g) bh)
              (box (+ bx (+ (* 0.46 bw) g)) by (- (* 0.46 bw) g) bh)
              (box (+ bx (+ (* 0.92 bw) (* 2.0 g))) by (- (* 0.08 bw) (* 2.0 g)) bh)))
          (_
            (do
              (box (+ bx 16.0) (+ by 12.0) (* 0.55 bw) (* 0.6 bh))
              (Paint.rrect
                (.cv c)
                (+ bx (* 0.4 bw))
                (+ by (* 0.35 bh))
                (* 0.5 bw)
                (* 0.55 bh)
                4.0
                (Paint.alpha (.red p) 0.22)))))
        (Ui.h2 c 372.0 (+ y1 14.0) "SNAP")
        (let _s (Ui.pills c 372.0 (+ y1 30.0) ["Halves" "Thirds" "Quarters" "Off"] (.snap st) 1800))
        (let y3 (Ui.card c m 462.0 680.0 120.0 "FOCUS, SELECT, RESIZE & MOVE" "live"))
        (Ui.toggle c x y3 "Focus follows mouse" (.ffm st) 1900)
        (Ui.note c x (+ y3 52.0) "SUPER + drag: move · SUPER + right-drag: resize")
        (let sy 600.0)
        (let n (Ui.on_paper c))
        (Ui.sticky n m sy 680.0 236.0 (.mint (.pal n)) "STICKY 03 · GAPS & CORNERS" "LIVE · KAMI")
        (Ui.slider n x (+ sy 50.0) 646.0 "Outer gap" (.gaps_out st) 0 40 " px" 5101)
        (Ui.slider n x (+ sy 108.0) 646.0 "Inner gap" (.gaps_in st) 0 20 " px" 5102)
        (Ui.slider n x (+ sy 166.0) 646.0 "Corner radius" (.radius st) 0 24 " px" 5103)
        (Paint.rrect (.cv c) m 856.0 680.0 84.0 10.0 (Paint.alpha (.card p) 0.7))
        (Paint.rframe (.cv c) m 856.0 680.0 84.0 10.0 1.4 (Paint.alpha (.blue p) 0.75))
        (let _n1
          (Ui.txt
            c
            Ui.serif
            x
            890.0
            18.0
            (.ink p)
            "kami actions these on your desktop, in RAM only;"))
        (let _n2
          (Ui.txt
            c
            Ui.serif
            x
            918.0
            18.0
            (.ink p)
            "~/.config is never touched. hyprctl reload restores."))
        ()))

    (fn bar_preview
      (doc "A real-looking bar for the selected profile over a sketch of the desktop: the workspaces, the clock and the status modules switched on in sticky 02, laid out the way that profile lays them out (ruler, floating, split pills or kado island).")
      ((c Ui.Ctx) (x Std.Float) (y Std.Float) (w Std.Float)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let cv (.cv c))
        (let md (.modules (.st c)))
        (let prof (.bar (.st c)))
        (let bg (Paint.Rgba .r 0.1 .g 0.1 .b 0.12 .a 0.95))
        (let fg (Paint.Rgba .r 0.93 .g 0.91 .b 0.87 .a 1.0))
        (Paint.rrect cv x y w 120.0 6.0 (Paint.mix (.blue p) (.ink p) 0.45))
        (let bh (if (== prof 0) 26.0 28.0))
        (let by (if (== prof 0) y (+ y 8.0)))
        (let ty (+ by 18.0))
        (let wy (+ (+ by bh) 8.0))
        (let wh (- (+ y 112.0) wy))
        (Paint.rrect cv (+ x 10.0) wy (- (* 0.55 w) 15.0) wh 4.0 (Paint.alpha (.card p) 0.92))
        (Paint.rframe cv (+ x 10.0) wy (- (* 0.55 w) 15.0) wh 4.0 1.6 (.red p))
        (Paint.rrect
          cv
          (+ (+ x (* 0.55 w)) 5.0)
          wy
          (- (* 0.45 w) 15.0)
          wh
          4.0
          (Paint.alpha (.card p) 0.7))
        (let ws (Kami.bit md 0))
        (let wsw (if ws (bar_ws c 0.0 0.0 false) 0.0))
        (let clk "15:42")
        (let cw (if (Kami.bit md 1) (Ui.width c Ui.mono 12.0 clk) 0.0))
        (let sw (bar_status c 0.0 0.0 false))
        (let cx (+ x (* 0.5 w)))
        (match prof
          (0
            (do
              (Paint.rect cv x by w bh bg)
              (let _a (bar_ws c (+ x 10.0) ty ws))
              (if (> cw 0.0)
                (do (let _k (Paint.text_center cv (.at c) Ui.mono cx ty 12.0 fg clk)) ())
                ())
              (let _b (bar_status c (- (- (+ x w) 10.0) sw) ty true))
              ()))
          (1
            (do
              (Paint.rrect cv (+ x 12.0) by (- w 24.0) bh 8.0 bg)
              (let _a (bar_ws c (+ x 22.0) ty ws))
              (if (> cw 0.0)
                (do (let _k (Paint.text_center cv (.at c) Ui.mono cx ty 12.0 fg clk)) ())
                ())
              (let _b (bar_status c (- (- (+ x w) 22.0) sw) ty true))
              ()))
          (2
            (do
              (if (> wsw 0.0) (Paint.rrect cv (+ x 12.0) by (+ wsw 16.0) bh 14.0 bg) ())
              (let _a (bar_ws c (+ x 20.0) ty ws))
              (if (> cw 0.0)
                (do
                  (Paint.rrect cv (- cx (+ (* 0.5 cw) 12.0)) by (+ cw 24.0) bh 14.0 bg)
                  (let _k (Paint.text_center cv (.at c) Ui.mono cx ty 12.0 fg clk))
                  ())
                ())
              (if (> sw 0.0)
                (Paint.rrect cv (- (- (+ x w) 12.0) (+ sw 20.0)) by (+ sw 20.0) bh 14.0 bg)
                ())
              (let _b (bar_status c (- (- (+ x w) 22.0) sw) ty true))
              ()))
          (_
            (do
              (let gw (+ (+ wsw cw) sw))
              (let iw (+ gw 64.0))
              (let ix (- cx (* 0.5 iw)))
              (Paint.rrect cv ix by iw 30.0 15.0 bg)
              (let _a (bar_ws c (+ ix 14.0) ty ws))
              (let kx (+ (+ ix 14.0) (+ wsw 18.0)))
              (if (> cw 0.0) (do (let _k (Paint.text cv (.at c) Ui.mono kx ty 12.0 fg clk)) ()) ())
              (let _b (bar_status c (+ kx (+ cw 18.0)) ty true))
              ())))))

    (fn p03
      (doc "Bar profiles and live modules stickies.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "The Bar")
        (let s1 146.0)
        (let n (Ui.on_paper c))
        (Ui.sticky
          n
          m
          s1
          680.0
          330.0
          (.canary (.pal n))
          "STICKY 01 · BAR & ISLAND PROFILES"
          "tanzaku")
        (let y1
          (Ui.pills n x (+ s1 52.0) ["Ruler" "Floating" "Split Pills" "kado Island"] (.bar st) 200))
        (bar_preview n x y1 646.0)
        (Ui.note
          n
          x
          (+ y1 150.0)
          (match (.bar st)
            (0 "tanzaku · ruler · 26px flat")
            (1 "tanzaku · floating · inset 12px")
            (2 "tanzaku · split pills · 3 groups")
            (_ "kado · clock-first island")))
        (let s2 500.0)
        (Ui.sticky n m s2 680.0 436.0 (.sakura (.pal n)) "STICKY 02 · MODULES & DRAWERS" "kado")
        (let mods
          (if (== (.bat c) "")
            ["Workspaces" "Clock" "Recorder" "CPU" "Network" "Audio"]
            ["Workspaces" "Clock" "Recorder" "CPU" "Network" "Audio" "Battery"]))
        (let (mut i) 0)
        (for (nm mods)
          (do
            (Ui.toggle
              n
              (+ x (* (Std.Float.from_int (Std.Int.remainder i 2)) 330.0))
              (+ (+ s2 58.0) (* (Std.Float.from_int (/ i 2)) 44.0))
              nm
              (Kami.bit (.modules st) i)
              (+ 300 i))
            (set i (+ i 1))))
        (Ui.h2 n x (+ s2 258.0) "KADO DRAWERS")
        (let dr ["Weather drawer" "Calendar drawer" "System drawer"])
        (set i 0)
        (for (nm dr)
          (do
            (Ui.toggle
              n
              x
              (+ (+ s2 280.0) (* (Std.Float.from_int i) 44.0))
              nm
              (Kami.bit (.drawers st) i)
              (+ 2000 i))
            (set i (+ i 1))))))

    (fn p04
      (doc "Glass effects and corner radius.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Glass & Corners")
        (let y0 (Ui.card c m 146.0 680.0 440.0 "GLASS EFFECTS" "live · blur & opacity"))
        (let y1 (Ui.pills c x y0 ["Matte Paper" "Frosted Glass" "Liquid"] (.glass st) 500))
        (let w 648.0)
        (let h 300.0)
        (Paint.textured (.cv c) x y1 w h (.cover p) Paint.leather)
        (let r (Std.Float.from_int (.radius st)))
        (let cx (+ x 124.0))
        (let cy (+ y1 60.0))
        (let cw 400.0)
        (let chh 180.0)
        (let rr (if (< r 1.0) 1.0 r))
        (match (.glass st)
          (0 (Paint.rrect (.cv c) cx cy cw chh rr (.card p)))
          (1
            (do
              (Paint.rrect (.cv c) cx cy cw chh rr (Paint.alpha (.card p) 0.55))
              (Paint.rect
                (.cv c)
                (+ cx rr)
                cy
                (- cw (* 2.0 rr))
                2.0
                (Paint.Rgba .r 1.0 .g 1.0 .b 1.0 .a 0.5))))
          (_
            (do
              (Paint.rrect (.cv c) cx cy cw chh rr (Paint.alpha (.card p) 0.35))
              (Paint.rect
                (.cv c)
                (+ cx rr)
                (- (+ cy chh) 3.0)
                (- cw (* 2.0 rr))
                3.0
                (Paint.alpha (.blue p) 0.6)))))
        (let _l
          (Paint.text_center
            (.cv c)
            (.at c)
            Ui.ital
            (+ cx (* 0.5 cw))
            (+ cy 104.0)
            28.0
            (.ink p)
            (match (.glass st)
              (0 "matte paper")
              (1 "frosted glass")
              (_ "liquid refraction"))))
        (let y2 (Ui.card c m 602.0 680.0 150.0 "CORNER RADIUS" "live"))
        (Ui.slider c x y2 646.0 "Window corners" (.radius st) 0 24 " px" 5103)
        (Ui.note c x (+ y2 74.0) "windows, tanzaku pills and kado drawers")))

    (fn p05
      (doc "Stock picker with zero-footprint Try.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (Ui.title c 118.0 "Paper Stocks")
        (let (mut i) 0)
        (while (< i Theme.count)
          (do
            (let s (Theme.stock i))
            (let y (+ 146.0 (* (Std.Float.from_int i) 184.0)))
            (let worn (== i (.stock st)))
            (Paint.rrect
              (.cv c)
              (+ m 2.0)
              (+ y 5.0)
              680.0
              166.0
              10.0
              (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.08))
            (Paint.rrect (.cv c) m y 680.0 166.0 10.0 (.paper s))
            (Paint.textured (.cv c) (+ m 8.0) (+ y 8.0) 110.0 150.0 (.cover s) Paint.leather)
            (Paint.rframe
              (.cv c)
              m
              y
              680.0
              166.0
              10.0
              (if worn 2.4 1.2)
              (if worn (.red p) (Paint.alpha (.blue p) 0.6)))
            (let _n (Ui.txt c Ui.ital (+ m 136.0) (+ y 46.0) 30.0 (.ink s) (.name s)))
            (let _b
              (Ui.txt
                c
                Ui.mono
                (+ m 136.0)
                (+ y 78.0)
                14.0
                (.blue s)
                (cat [(.blurb s) " · " (if (.dark s) "DARK" "LIGHT")])))
            (Paint.rrect (.cv c) (+ m 136.0) (+ y 106.0) 34.0 34.0 6.0 (.blue s))
            (Paint.rrect (.cv c) (+ m 178.0) (+ y 106.0) 34.0 34.0 6.0 (.red s))
            (Paint.rrect (.cv c) (+ m 220.0) (+ y 106.0) 34.0 34.0 6.0 (.card s))
            (let _t
              (Ui.pill_in
                c
                (+ m (if worn 570.0 590.0))
                (+ y 106.0)
                (if worn "Worn" "Try")
                worn
                (+ 100 i)
                (.red s)
                (.paper s)))
            (set i (+ i 1))))
        (Ui.note c m 898.0 "Try a stock: kami recolours borders live.")))

    (fn p06
      (doc "Active swatches and saved shelf.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Active Stock")
        (let y0 (Ui.card c m 146.0 680.0 340.0 "SWATCHES" (.name p)))
        (Ui.swatch c x (+ y0 6.0) 104.0 (.cover p) "Cover")
        (Ui.swatch c (+ x 132.0) (+ y0 6.0) 104.0 (.paper p) "Paper")
        (Ui.swatch c (+ x 264.0) (+ y0 6.0) 104.0 (.card p) "Card")
        (Ui.swatch c (+ x 396.0) (+ y0 6.0) 104.0 (.blue p) "Blue")
        (Ui.swatch c (+ x 528.0) (+ y0 6.0) 104.0 (.red p) "Red")
        (Ui.swatch c x (+ y0 162.0) 76.0 (.canary p) "Canary")
        (Ui.swatch c (+ x 132.0) (+ y0 162.0) 76.0 (.sakura p) "Sakura")
        (Ui.swatch c (+ x 264.0) (+ y0 162.0) 76.0 (.mint p) "Mint")
        (Ui.swatch c (+ x 396.0) (+ y0 162.0) 76.0 (.sky p) "Sky")
        (Ui.swatch c (+ x 528.0) (+ y0 162.0) 76.0 (.gold p) "Foil")
        (let y1 (Ui.card c m 502.0 680.0 430.0 "SAVED THEMES SHELF" "tmpfs"))
        (let _s (Ui.pill c x y1 "+ Save Current" false 1300))
        (let (mut i) 0)
        (let (mut row) 0)
        (while (< i Theme.count)
          (do
            (if (Kami.bit (.saved st) i)
              (do
                (let s (Theme.stock i))
                (let y (+ (+ y1 52.0) (* (Std.Float.from_int row) 70.0)))
                (Paint.rrect (.cv c) x y 646.0 58.0 8.0 (Paint.alpha (.paper p) 0.8))
                (Paint.textured (.cv c) (+ x 6.0) (+ y 6.0) 46.0 46.0 (.cover s) Paint.leather)
                (Paint.rrect (.cv c) (+ x 62.0) (+ y 14.0) 30.0 30.0 6.0 (.paper s))
                (let _a (Ui.txt c Ui.mono (+ x 108.0) (+ y 36.0) 16.0 (.ink p) (.name s)))
                (let _b (Ui.pill c (+ x 540.0) (+ y 12.0) "Apply" (== i (.stock st)) (+ 1400 i)))
                (set row (+ row 1)))
              ())
            (set i (+ i 1))))))

    (fn p07
      (doc "Launcher favourites and colour propagation.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Applications")
        (let y0 (Ui.card c m 146.0 680.0 196.0 "LAUNCHER FAVOURITES" "SUPER + SPACE"))
        (let apps ["Terminal · foot" "Editor · nvim" "Browser" "Files" "Monitor · btop" "Music"])
        (let (mut i) 0)
        (for (a apps)
          (do
            (Ui.toggle
              c
              (+ x (* (Std.Float.from_int (Std.Int.remainder i 2)) 330.0))
              (+ y0 (* (Std.Float.from_int (/ i 2)) 44.0))
              a
              (Kami.bit (.favorites st) i)
              (+ 2100 i))
            (set i (+ i 1))))
        (let y1 (Ui.card c m 358.0 680.0 410.0 "APPLICATION COLOURS" "follows the worn stock"))
        (let targets ["foot" "nvim" "btop" "gtk4" "hyprland borders"])
        (set i 0)
        (for (t targets)
          (do
            (let y (+ y1 (* (Std.Float.from_int i) 68.0)))
            (let _t (Ui.txt c Ui.mono x (+ y 26.0) 16.0 (.ink p) t))
            (Paint.rrect (.cv c) (+ x 230.0) (+ y 6.0) 28.0 28.0 6.0 (.paper p))
            (Paint.rrect (.cv c) (+ x 264.0) (+ y 6.0) 28.0 28.0 6.0 (.ink p))
            (Paint.rrect (.cv c) (+ x 298.0) (+ y 6.0) 28.0 28.0 6.0 (.blue p))
            (Paint.rrect (.cv c) (+ x 332.0) (+ y 6.0) 28.0 28.0 6.0 (.red p))
            (let _s
              (Paint.text_right
                (.cv c)
                (.at c)
                Ui.mono
                (+ x 646.0)
                (+ y 26.0)
                14.0
                (.blue p)
                "synced"))
            (if (< i 4)
              (Paint.dotted (.cv c) x (+ y 52.0) 646.0 1.0 (Paint.alpha (.blue p) 0.35))
              ())
            (set i (+ i 1))))
        ()))

    (fn p08
      (doc "Your real Hyprland key bindings, read when the book opens; spotlight and flyout preferences (recorded).")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Input")
        (let live (> (Std.Array.len (.keys c)) 0))
        (let keys
          (if live
            (.keys c)
            ["SUPER + RETURN" "Terminal" "SUPER + ALT + SPACE" "Apps" "SUPER + SPACE" "Omarchy menu"
              "SUPER + ESC" "System menu" "SUPER + F" "Full screen" "SUPER + W" "Close window"]))
        (let y0 (Ui.card c m 146.0 680.0 456.0 "HOTKEY DECK" (if live "from Hyprland" "sample")))
        (let (mut i) 0)
        (while (&& (< (+ i 1) (Std.Array.len keys)) (< i 14))
          (do
            (let y (+ y0 (* (Std.Float.from_int (/ i 2)) 54.0)))
            (Paint.rrect (.cv c) x y 300.0 42.0 7.0 (Paint.alpha (.paper p) 0.9))
            (Paint.rframe (.cv c) x y 300.0 42.0 7.0 1.4 (Paint.alpha (.ink p) 0.5))
            (let _a (Ui.txt c Ui.mono (+ x 14.0) (+ y 28.0) 17.0 (.ink p) (Std.Array.at keys i)))
            (let _b
              (Ui.txt c Ui.mono (+ x 320.0) (+ y 28.0) 17.0 (.blue p) (Std.Array.at keys (+ i 1))))
            (set i (+ i 2))))
        (let y1 (Ui.card c m 618.0 680.0 120.0 "SPOTLIGHT" "recorded"))
        (Ui.toggle c x y1 "Fuzzy search & launch overlay" (.spotlight st) 2200)
        (let y2 (Ui.card c m 754.0 680.0 130.0 "FLYOUT PICKER" "recorded"))
        (let _y (Ui.pills c x y2 ["Apps" "Files" "Stocks"] (.flyout st) 2300))
        ()))

    (fn p09
      (doc "Battery: the indicator style for the bar, drawn with this machine's real charge, and the battery's state as /sys reports it; a machine on mains power says so.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (if (== (.bat c) "")
        (desk09 c)
        (do
          (let p (.pal c))
          (let st (.st c))
          (let m Ui.margin)
          (let x0 (+ m 16.0))
          (Ui.title c 118.0 "Battery")
          (let parts (Std.String.split (.bat c) (~on "|")))
          (let has (Std.Bool.not (== (.bat c) "")))
          (let cap (if has (Std.Array.at parts 0) "82"))
          (let status (if (&& has (> (Std.Array.len parts) 1)) (Std.Array.at parts 1) ""))
          (let frac (/ (Std.Float.from_int (Disp.clampi (Disp.int cap) 0 100)) 100.0))
          (let y0
            (Ui.card
              c
              m
              146.0
              680.0
              420.0
              "INDICATOR STYLE"
              (if has "bar · kado" "preview · sample charge")))
          (let y1 (Ui.pills c x0 y0 ["Minimal" "Washi Card" "Stamp"] (.battery st) 800))
          (let x (+ m 190.0))
          (let y (+ y1 20.0))
          (match (.battery st)
            (0
              (do
                (Paint.rframe (.cv c) x (+ y 40.0) 280.0 120.0 12.0 3.0 (.ink p))
                (Paint.rrect (.cv c) (+ x 282.0) (+ y 80.0) 14.0 40.0 4.0 (.ink p))
                (Paint.rrect (.cv c) (+ x 12.0) (+ y 52.0) (* 256.0 frac) 96.0 6.0 (.blue p))))
            (1
              (do
                (let n (Ui.on_paper c))
                (Ui.sticky
                  n
                  (- x 20.0)
                  y
                  340.0
                  230.0
                  (.sky (.pal n))
                  "WASHI"
                  (if has "BATTERY" "SAMPLE"))
                (let _a
                  (Ui.txt
                    n
                    Ui.ital
                    (+ x 14.0)
                    (+ y 170.0)
                    84.0
                    (.ink (.pal n))
                    (Std.String.join [cap "%"] (~sep ""))))
                ()))
            (_
              (do
                (Paint.rframe (.cv c) (+ x 30.0) y 220.0 220.0 14.0 6.0 (.red p))
                (Paint.rframe (.cv c) (+ x 44.0) (+ y 14.0) 192.0 192.0 10.0 2.0 (.red p))
                (let _a
                  (Paint.text_center
                    (.cv c)
                    (.at c)
                    Ui.bold
                    (+ x 140.0)
                    (+ y 132.0)
                    64.0
                    (.red p)
                    cap))
                ())))
          (let y2
            (Ui.card
              c
              m
              582.0
              680.0
              140.0
              (if has "THIS MACHINE" "POWER")
              (if has (Std.String.ascii_lowercase status) "mains")))
          (if has
            (do
              (Ui.note c x0 (+ y2 8.0) (Std.String.join [cap "% · " status] (~sep "")))
              (Ui.meter c x0 (+ y2 32.0) 646.0 frac))
            (Ui.note c x0 (+ y2 8.0) "No battery found: this machine runs on mains.")))))

    (fn p10
      (doc "Lock screen and motion.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (if (== (.bat c) "")
        (desk10 c)
        (do
          (let p (.pal c))
          (let st (.st c))
          (let m Ui.margin)
          (let x (+ m 16.0))
          (Ui.title c 118.0 "Lock & Motion")
          (let y0 (Ui.card c m 146.0 680.0 370.0 "LOCK SCREEN STYLE" "hyprlock"))
          (let y1 (Ui.pills c x y0 ["Hanko Seal" "Paper Fold" "Plain Sumi"] (.lock st) 1500))
          (let pw2 646.0)
          (Paint.rrect
            (.cv c)
            x
            y1
            pw2
            230.0
            8.0
            (match (.lock st)
              (0 (.card p))
              (1 (.paper p))
              (_ (.ink p))))
          (match (.lock st)
            (0
              (do
                (Paint.rframe
                  (.cv c)
                  (- (+ x (* 0.5 pw2)) 60.0)
                  (+ y1 54.0)
                  120.0
                  120.0
                  12.0
                  5.0
                  (.red p))
                (let _a
                  (Paint.text_center
                    (.cv c)
                    (.at c)
                    Ui.bold
                    (+ x (* 0.5 pw2))
                    (+ y1 130.0)
                    40.0
                    (.red p)
                    "ORI"))
                ()))
            (1
              (do
                (Paint.line (.cv c) x y1 (+ x pw2) (+ y1 230.0) 1.2 (.faint p))
                (Paint.line (.cv c) (+ x pw2) y1 x (+ y1 230.0) 1.2 (.faint p))))
            (_
              (do
                (let _b
                  (Paint.text_center
                    (.cv c)
                    (.at c)
                    Ui.ital
                    (+ x (* 0.5 pw2))
                    (+ y1 136.0)
                    48.0
                    (.paper p)
                    "15:42"))
                ())))
          (let y2 (Ui.card c m 532.0 680.0 210.0 "MOTION & PAUSE" "live · animations"))
          (let y3 (Ui.pills c x y2 ["Linear" "Paper Ease" "Spring"] (.curve st) 2400))
          (Ui.toggle c x y3 "Reduced motion (fast page turns)" (.reduced st) 900)
          (Ui.toggle c x (+ y3 44.0) "Pause animations on battery" (.pause st) 2500))))

    (fn p11
      (doc "Workshop: prompter, snippets, detected plugins, live readout.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Workshop")
        (let y0 (Ui.card c m 146.0 680.0 116.0 "AI PROMPTER" "not built yet"))
        (Paint.rrect (.cv c) x y0 646.0 46.0 8.0 (Paint.alpha (.paper p) 0.85))
        (Paint.rframe (.cv c) x y0 646.0 46.0 8.0 1.4 (.blue p))
        (let _a
          (Ui.txt
            c
            Ui.mono
            (+ x 16.0)
            (+ y0 30.0)
            15.0
            (Paint.alpha (.blue p) 0.7)
            "A prompt box for your Ship-Lang desktop, coming later"))
        (let y1 (Ui.card c m 278.0 680.0 116.0 "KAMI COMMANDS" "terminal"))
        (Ui.note c x (+ y1 8.0) "kami status  ·  what kami last applied")
        (Ui.note c x (+ y1 36.0) "kami sync  ·  update from Origami-Reshipped")
        (let y2
          (Ui.card c m 410.0 680.0 300.0 "DETECTED OMARCHY PLUGINS" "~/.config/omarchy/plugins"))
        (let (mut i) 0)
        (for (nm (.found c))
          (if (< i 5)
            (do
              (let y (+ y2 (* (Std.Float.from_int i) 46.0)))
              (Ui.toggle c x y nm (Kami.bit (.plugins st) i) (+ 1000 i))
              (let _s
                (Paint.text_right
                  (.cv c)
                  (.at c)
                  Ui.mono
                  (+ x 646.0)
                  (+ y 18.0)
                  13.0
                  (.blue p)
                  "palette sync"))
              (set i (+ i 1)))
            ()))
        (if (== i 0) (Ui.note c x (+ y2 10.0) "no plugins found") ())
        (let y3 (Ui.card c m 718.0 680.0 196.0 "KAMI" "applies saved settings"))
        (let mib (/ (Std.Float.from_int (.rss_kb c)) 1024.0))
        (let tenths (Std.Float.whole_to_int (Std.Float.floored (* mib 10.0))))
        (let rs
          (cat [(Ui.ifs (/ tenths 10)) "." (Ui.ifs (Std.Int.remainder tenths 10)) " MiB RSS"]))
        (Ui.note c x (+ y3 8.0) (cat ["this book uses " rs]))
        (Ui.note c x (+ y3 36.0) "kami runs only when a setting is saved")
        (let _k (Ui.switch c x (+ y3 66.0) "Apply settings to the desktop" (.kami st) 2600))
        ()))

    (fn p12
      (doc "Colophon with the book's only signature.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Colophon")
        (let _a (Ui.txt c Ui.ital m 156.0 22.0 (.blue p) "Hand-bound in 100% pure Ship-Lang"))
        (let y0 (Ui.card c m 184.0 680.0 116.0 "LANGUAGE & TOOLCHAIN" "ship-lang.dev"))
        (Ui.body c x (+ y0 24.0) "Ship-Lang, by teej_tv, creator of Ship-Lang")
        (let y1 (Ui.card c m 316.0 680.0 96.0 "PLATFORM & ECOSYSTEM" ""))
        (Ui.body c x (+ y1 24.0) "Built for Omarchy")
        (let y2 (Ui.card c m 428.0 680.0 96.0 "AUTHOR & DESIGN" ""))
        (Ui.body c x (+ y2 24.0) "@ShaddickDev")
        (let ink (Paint.mix (.ink p) (.blue p) 0.55))
        (let e (Ui.txt c Ui.ital (+ m 40.0) 680.0 80.0 ink "@ShaddickDev"))
        (Paint.line (.cv c) (+ m 30.0) 702.0 (- e 20.0) 692.0 2.2 ink)
        (Paint.line (.cv c) (- e 20.0) 692.0 (+ e 30.0) 672.0 1.6 ink)
        ()))

    (fn foil
      (doc "A foil-stamped word on the cover that acts like a button: full gold and underlined when active, dimmer when not. Returns its width.")
      ((c Ui.Ctx) (x Std.Float) (y Std.Float) (label String) (active Bool) (action Int))
      (returns Std.Float) (effects) (errors)
      (do
        (let gold (.gold (.pal c)))
        (let w (Ui.width c Ui.mono 19.0 label))
        (let _s
          (Ui.txt
            c
            Ui.mono
            (+ x 1.0)
            (+ y 1.5)
            19.0
            (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.4)
            label))
        (let _t (Ui.txt c Ui.mono x y 19.0 (if active gold (Paint.alpha gold 0.7)) label))
        (if active (Paint.rect (.cv c) x (+ y 7.0) w 1.5 gold) ())
        (Ui.hit c (- x 10.0) (- y 24.0) (+ w 20.0) 38.0 action)
        w))

    (fn band
      (doc "A raised gold band across the spine at y: the cord under the leather, lit from above.")
      ((c Ui.Ctx) (y Std.Float)) (returns Unit) (effects) (errors)
      (do
        (let cv (.cv c))
        (let gold (.gold (.pal c)))
        (Paint.rect cv 6.0 (- y 9.0) 78.0 18.0 (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.22))
        (Paint.rect cv 6.0 (- y 8.0) 78.0 7.0 (Paint.Rgba .r 1.0 .g 1.0 .b 1.0 .a 0.1))
        (Paint.rect cv 6.0 (- y 4.0) 78.0 2.0 (Paint.alpha gold 0.95))
        (Paint.rect cv 6.0 (+ y 2.0) 78.0 2.0 (Paint.alpha gold 0.95))
        (Paint.rect cv 6.0 (+ y 8.0) 78.0 2.0 (Paint.Rgba .r 0.0 .g 0.0 .b 0.0 .a 0.35))))

    (fn bar_ws
      (doc "Workspace numbers 1–5 from x at text baseline y, the first one active; draws only when draw is true. Returns their width.")
      ((c Ui.Ctx) (x Std.Float) (y Std.Float) (draw Bool)) (returns Std.Float) (effects) (errors)
      (do
        (if draw
          (do
            (let (mut k) 0)
            (while (< k 5)
              (do
                (let cx (+ x (* (Std.Float.from_int k) 18.0)))
                (if (== k 0) (Paint.rrect (.cv c) cx (- y 12.0) 15.0 16.0 3.0 (.red (.pal c))) ())
                (let _t
                  (Paint.text_center
                    (.cv c)
                    (.at c)
                    Ui.mono
                    (+ cx 7.5)
                    y
                    11.0
                    (if (== k 0)
                      (Paint.Rgba .r 1.0 .g 1.0 .b 1.0 .a 1.0)
                      (Paint.Rgba .r 0.93 .g 0.91 .b 0.87 .a 0.6))
                    (Std.Int.to_string (+ k 1))))
                (set k (+ k 1)))))
          ())
        87.0))

    (fn bar_status
      (doc "The status modules switched on in sticky 02 (recorder, CPU, network, audio, and battery when this machine has one), set from x at text baseline y; draws only when draw is true. Returns their width.")
      ((c Ui.Ctx) (x Std.Float) (y Std.Float) (draw Bool)) (returns Std.Float) (effects) (errors)
      (do
        (let cv (.cv c))
        (let md (.modules (.st c)))
        (let fg (Paint.Rgba .r 0.93 .g 0.91 .b 0.87 .a 1.0))
        (let red (Paint.Rgba .r 0.92 .g 0.32 .b 0.26 .a 1.0))
        (let gap 12.0)
        (let (mut cx) x)
        (if (Kami.bit md 2)
          (do
            (if draw
              (do
                (Paint.rrect cv cx (- y 9.0) 9.0 9.0 4.5 red)
                (let _r (Paint.text cv (.at c) Ui.mono (+ cx 13.0) y 11.0 red "REC"))
                ())
              ())
            (set cx (+ cx (+ (+ 13.0 (Ui.width c Ui.mono 11.0 "REC")) gap))))
          ())
        (if (Kami.bit md 3)
          (do
            (if draw (do (let _c (Paint.text cv (.at c) Ui.mono cx y 11.0 fg "CPU 12%")) ()) ())
            (set cx (+ cx (+ (Ui.width c Ui.mono 11.0 "CPU 12%") gap))))
          ())
        (if (Kami.bit md 4)
          (do
            (if draw
              (do
                (Paint.rect cv cx (- y 4.0) 3.0 4.0 fg)
                (Paint.rect cv (+ cx 5.0) (- y 7.0) 3.0 7.0 fg)
                (Paint.rect cv (+ cx 10.0) (- y 10.0) 3.0 10.0 fg))
              ())
            (set cx (+ cx (+ 13.0 gap))))
          ())
        (if (Kami.bit md 5)
          (do
            (if draw
              (do
                (Paint.rect cv cx (- y 7.0) 4.0 5.0 fg)
                (Paint.line cv (+ cx 4.0) (- y 7.0) (+ cx 9.0) (- y 11.0) 1.6 fg)
                (Paint.line cv (+ cx 4.0) (- y 2.0) (+ cx 9.0) (+ y 2.0) 1.6 fg)
                (Paint.line cv (+ cx 9.0) (- y 11.0) (+ cx 9.0) (+ y 2.0) 1.6 fg)
                (let _v (Paint.text cv (.at c) Ui.mono (+ cx 14.0) y 11.0 fg "60%"))
                ())
              ())
            (set cx (+ cx (+ (+ 14.0 (Ui.width c Ui.mono 11.0 "60%")) gap))))
          ())
        (if (&& (Std.Bool.not (== (.bat c) "")) (Kami.bit md 6))
          (do
            (let cap
              (Disp.clampi (Disp.int (Std.Array.at (Std.String.split (.bat c) (~on "|")) 0)) 0 100))
            (if draw
              (do
                (Paint.rframe cv cx (- y 10.0) 22.0 11.0 2.0 1.4 fg)
                (Paint.rect cv (+ cx 22.0) (- y 7.0) 2.0 5.0 fg)
                (Paint.rect
                  cv
                  (+ cx 2.0)
                  (- y 8.0)
                  (* 18.0 (/ (Std.Float.from_int cap) 100.0))
                  7.0
                  fg)
                (let _b
                  (Paint.text
                    cv
                    (.at c)
                    Ui.mono
                    (+ cx 29.0)
                    y
                    11.0
                    fg
                    (Std.String.join [(Std.Int.to_string cap) "%"] (~sep ""))))
                ())
              ())
            (set cx (+ cx (+ (+ 29.0 (Ui.width c Ui.mono 11.0 "100%")) gap))))
          ())
        (if (> cx x) (- (- cx x) gap) 0.0)))

    (fn desk09
      (doc "Page 9 on a machine with no battery: the lock screen, full page, and a note that the battery pages are hidden.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let p (.pal c))
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Lock Screen")
        (let y0 (Ui.card c m 146.0 680.0 480.0 "LOCK SCREEN STYLE" "hyprlock"))
        (let y1 (Ui.pills c x y0 ["Hanko Seal" "Paper Fold" "Plain Sumi"] (.lock st) 1500))
        (let pw2 646.0)
        (let ph2 340.0)
        (Paint.rrect
          (.cv c)
          x
          y1
          pw2
          ph2
          8.0
          (match (.lock st)
            (0 (.card p))
            (1 (.paper p))
            (_ (.ink p))))
        (match (.lock st)
          (0
            (do
              (Paint.rframe
                (.cv c)
                (- (+ x (* 0.5 pw2)) 70.0)
                (+ y1 100.0)
                140.0
                140.0
                14.0
                6.0
                (.red p))
              (let _a
                (Paint.text_center
                  (.cv c)
                  (.at c)
                  Ui.bold
                  (+ x (* 0.5 pw2))
                  (+ y1 186.0)
                  46.0
                  (.red p)
                  "ORI"))
              ()))
          (1
            (do
              (Paint.line (.cv c) x y1 (+ x pw2) (+ y1 ph2) 1.2 (.faint p))
              (Paint.line (.cv c) (+ x pw2) y1 x (+ y1 ph2) 1.2 (.faint p))))
          (_
            (do
              (let _b
                (Paint.text_center
                  (.cv c)
                  (.at c)
                  Ui.ital
                  (+ x (* 0.5 pw2))
                  (+ y1 196.0)
                  60.0
                  (.paper p)
                  "15:42"))
              ())))
        (let y2 (Ui.card c m 644.0 680.0 100.0 "POWER" "mains"))
        (Ui.body c x (+ y2 24.0) "No battery here, so the battery pages are hidden.")))

    (fn desk10
      (doc "Page 10 on a machine with no battery: motion, without the pause on battery.")
      ((c Ui.Ctx)) (returns Unit) (effects) (errors)
      (do
        (let st (.st c))
        (let m Ui.margin)
        (let x (+ m 16.0))
        (Ui.title c 118.0 "Motion")
        (let y2 (Ui.card c m 146.0 680.0 170.0 "PAGE MOTION" "live · animations"))
        (let y3 (Ui.pills c x y2 ["Linear" "Paper Ease" "Spring"] (.curve st) 2400))
        (Ui.toggle c x y3 "Reduced motion (fast page turns)" (.reduced st) 900))))

  (module Geo
    (doc "Vectors, camera, and mesh emission. One shared 3D space: spine on the z axis at x = 0, y up, reader at +z.")
    (type V3 (doc "A point or direction.") (record (.x Std.Float) (.y Std.Float) (.z Std.Float)))

    (fn v
      (doc "Make a vector.")
      ((x Std.Float) (y Std.Float) (z Std.Float)) (returns V3) (effects) (errors)
      (V3 .x x .y y .z z))

    (fn add
      (doc "a + b")
      ((a V3) (b V3)) (returns V3) (effects) (errors)
      (v (+ (.x a) (.x b)) (+ (.y a) (.y b)) (+ (.z a) (.z b))))

    (fn sub
      (doc "a - b")
      ((a V3) (b V3)) (returns V3) (effects) (errors)
      (v (- (.x a) (.x b)) (- (.y a) (.y b)) (- (.z a) (.z b))))

    (fn scale
      (doc "a * k")
      ((a V3) (k Std.Float)) (returns V3) (effects) (errors)
      (v (* (.x a) k) (* (.y a) k) (* (.z a) k)))

    (fn dot
      (doc "a · b")
      ((a V3) (b V3)) (returns Std.Float) (effects) (errors)
      (+ (* (.x a) (.x b)) (+ (* (.y a) (.y b)) (* (.z a) (.z b)))))

    (fn cross
      (doc "a × b")
      ((a V3) (b V3)) (returns V3) (effects) (errors)
      (v
        (- (* (.y a) (.z b)) (* (.z a) (.y b)))
        (- (* (.z a) (.x b)) (* (.x a) (.z b)))
        (- (* (.x a) (.y b)) (* (.y a) (.x b)))))

    (fn norm
      (doc "Unit vector.")
      ((a V3)) (returns V3) (effects) (errors)
      (scale a (/ 1.0 (Std.Float.sqrt (dot a a)))))

    (type Cam
      (doc "A perspective camera: basis, eye, and the clip matrix rows.")
      (record
        (.eye V3)
        (.f V3)
        (.r V3)
        (.u V3)
        (.tan Std.Float)
        (.aspect Std.Float)
        (.rows (Std.Array Std.Float))))

    (fn camera
      (doc "Look from eye at target with vertical fov (radians); clip z in 0..1.")
      ((eye V3) (target V3) (fov Std.Float) (aspect Std.Float)) (returns Cam) (effects) (errors)
      (do
        (let f (norm (sub target eye)))
        (let r (norm (cross f (v 0.0 0.0 -1.0))))
        (let u (cross r f))
        (let tn (/ (Std.Float.sin (* 0.5 fov)) (Std.Float.cos (* 0.5 fov))))
        (let sy (/ 1.0 tn))
        (let sx (/ sy aspect))
        (let near 0.1)
        (let far 40.0)
        (let a (/ far (- near far)))
        (let b (/ (* near far) (- near far)))
        (let dr (- 0.0 (dot r eye)))
        (let du (- 0.0 (dot u eye)))
        (let df (dot f eye))
        (Cam
          .eye eye
          .f f
          .r r
          .u u
          .tan tn
          .aspect aspect
          .rows [
            (* sx (.x r))
            (* sx (.y r))
            (* sx (.z r))
            (* sx dr)
            (* sy (.x u))
            (* sy (.y u))
            (* sy (.z u))
            (* sy du)
            (* a (- 0.0 (.x f)))
            (* a (- 0.0 (.y f)))
            (* a (- 0.0 (.z f)))
            (+ (* a df) b)
            (.x f)
            (.y f)
            (.z f)
            (- 0.0 df)
          ])))

    (fn ray
      (doc "World ray direction through NDC (nx, ny).")
      ((c Cam) (nx Std.Float) (ny Std.Float)) (returns V3) (effects) (errors)
      (norm
        (add
          (.f c)
          (add (scale (.r c) (* nx (* (.tan c) (.aspect c)))) (scale (.u c) (* ny (.tan c)))))))

    (fn hit_plane_y
      (doc "Where the ray from the eye meets the plane y = h.")
      ((c Cam) (d V3) (h Std.Float)) (returns V3) (effects) (errors)
      (do
        (let t (/ (- h (.y (.eye c))) (if (> (Std.Float.abs (.y d)) 0.00001) (.y d) 0.00001)))
        (add (.eye c) (scale d t))))

    (fn vert
      (doc "Emit one scene vertex: position, normal, uv, kind.")
      ((b Std.Bytes.Buf) (p V3) (n V3) (uu Std.Float) (vv Std.Float) (k Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (Std.Bytes.Buf.push_f32_le b (.x p))
        (Std.Bytes.Buf.push_f32_le b (.y p))
        (Std.Bytes.Buf.push_f32_le b (.z p))
        (Std.Bytes.Buf.push_f32_le b (.x n))
        (Std.Bytes.Buf.push_f32_le b (.y n))
        (Std.Bytes.Buf.push_f32_le b (.z n))
        (Std.Bytes.Buf.push_f32_le b uu)
        (Std.Bytes.Buf.push_f32_le b vv)
        (Std.Bytes.Buf.push_f32_le b k)))

    (fn quad
      (doc "Two triangles a b c, a c d with uv (u0,v0) at a and (u1,v1) at c.")
      ((bf Std.Bytes.Buf)
        (a V3)
        (b V3)
        (c V3)
        (d V3)
        (n V3)
        (u0 Std.Float)
        (v0 Std.Float)
        (u1 Std.Float)
        (v1 Std.Float)
        (k Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (vert bf a n u0 v0 k)
        (vert bf b n u1 v0 k)
        (vert bf c n u1 v1 k)
        (vert bf a n u0 v0 k)
        (vert bf c n u1 v1 k)
        (vert bf d n u0 v1 k)))

    (fn box_sides
      (doc "Axis-aligned box: four sides and bottom, kind k; top only when with_top.")
      ((bf Std.Bytes.Buf)
        (x0 Std.Float)
        (y0 Std.Float)
        (z0 Std.Float)
        (x1 Std.Float)
        (y1 Std.Float)
        (z1 Std.Float)
        (k Std.Float)
        (with_top Bool))
      (returns Unit) (effects) (errors)
      (do
        (quad
          bf
          (v x0 y1 z1)
          (v x1 y1 z1)
          (v x1 y0 z1)
          (v x0 y0 z1)
          (v 0.0 0.0 1.0)
          0.0
          0.0
          1.0
          1.0
          k)
        (quad
          bf
          (v x1 y1 z0)
          (v x0 y1 z0)
          (v x0 y0 z0)
          (v x1 y0 z0)
          (v 0.0 0.0 -1.0)
          0.0
          0.0
          1.0
          1.0
          k)
        (quad
          bf
          (v x1 y1 z1)
          (v x1 y1 z0)
          (v x1 y0 z0)
          (v x1 y0 z1)
          (v 1.0 0.0 0.0)
          0.0
          0.0
          1.0
          1.0
          k)
        (quad
          bf
          (v x0 y1 z0)
          (v x0 y1 z1)
          (v x0 y0 z1)
          (v x0 y0 z0)
          (v -1.0 0.0 0.0)
          0.0
          0.0
          1.0
          1.0
          k)
        (if with_top
          (quad
            bf
            (v x0 y1 z0)
            (v x1 y1 z0)
            (v x1 y1 z1)
            (v x0 y1 z1)
            (v 0.0 1.0 0.0)
            0.0
            0.0
            1.0
            1.0
            k)
          ())))

    (fn top
      (doc "Upward page face over [x0,x1]×[z0,z1] at height y, uv u0..u1 across x, v 0..1 across z.")
      ((bf Std.Bytes.Buf)
        (x0 Std.Float)
        (x1 Std.Float)
        (y Std.Float)
        (z0 Std.Float)
        (z1 Std.Float)
        (u0 Std.Float)
        (u1 Std.Float)
        (k Std.Float))
      (returns Unit) (effects) (errors)
      (quad bf (v x0 y z0) (v x1 y z0) (v x1 y z1) (v x0 y z1) (v 0.0 1.0 0.0) u0 0.0 u1 1.0 k))

    (fn rot
      (doc "Rotate local (x, y) about the spine axis by a, then lift by ya; z unchanged.")
      ((x Std.Float) (y Std.Float) (z Std.Float) (a Std.Float) (ya Std.Float))
      (returns V3) (effects) (errors)
      (do
        (let c (Std.Float.cos a))
        (let s (Std.Float.sin a))
        (v (- (* x c) (* y s)) (+ (+ (* x s) (* y c)) ya) z)))

    (fn project
      (doc "Project a world point to window pixels (x right, y down); z holds clip w.")
      ((c Cam) (p V3) (w Std.Float) (h Std.Float)) (returns V3) (effects) (errors)
      (do
        (let m (.rows c))
        (let row
          (fn ((i Int))
            (+
              (+ (* (Std.Array.at m (* i 4)) (.x p)) (* (Std.Array.at m (+ (* i 4) 1)) (.y p)))
              (+ (* (Std.Array.at m (+ (* i 4) 2)) (.z p)) (Std.Array.at m (+ (* i 4) 3))))))
        (let cw (row 3))
        (let iw (if (> cw 0.0001) (/ 1.0 cw) 10000.0))
        (v (* (* 0.5 (+ (* (row 0) iw) 1.0)) w) (* (* 0.5 (- 1.0 (* (row 1) iw))) h) cw))))

  (module BinderHinge3D
    (doc "The mechanical book: leather boards, page blocks, a rigid cover on the spine axis, and the 10-strip UV-locked paper turn.")
    (let pw (doc "Page width.") 1.0)
    (let ph (doc "Page height.") 1.375)
    (let bw (doc "Board width.") 1.02)
    (let bh (doc "Board height.") 1.405)
    (let bt (doc "Board thickness.") 0.03)
    (let lt (doc "Leaf thickness.") 0.014)
    (let leaves (doc "Page leaves between the boards.") 7)
    (let strips (doc "Strips per turning sheet.") 10)
    (let lag (doc "How far the fore-edge leads the spine side during a turn.") 0.7)
    (let pi (doc "π") 3.14159265)

    (fn smooth
      (doc "Clamped smoothstep 0..1.")
      ((x Std.Float)) (returns Std.Float) (effects) (errors)
      (do (let c (if (< x 0.0) 0.0 (if (> x 1.0) 1.0 x))) (* (* c c) (- 3.0 (* 2.0 c)))))

    (fn strip_angle
      (doc "Angle of the sheet at distance s (0 spine .. 1 fore-edge) when the turn is q complete.")
      ((s Std.Float) (q Std.Float)) (returns Std.Float) (effects) (errors)
      (* pi (smooth (- (* q (+ 1.0 lag)) (* lag (- 1.0 s))))))

    (fn front
      (doc "Texture slot on the recto of leaf j (leaf 0 is the cover).")
      ((j Int)) (returns Int) (effects) (errors)
      (* 2 j))

    (fn back
      (doc "Texture slot on the verso of leaf j.")
      ((j Int)) (returns Int) (effects) (errors)
      (+ (* 2 j) 1))

    (type Layout
      (doc "What the book looks like this frame.")
      (record
        (.right Int)
        (.left Int)
        (.right_slot Int)
        (.left_slot Int)
        (.cover_a Std.Float)
        (.leaf Int)
        (.q Std.Float)))

    (fn layout
      (doc "Resolve rest spread t (leaves turned, cover counts) and an optional turning leaf at progress q.")
      ((t Int) (leaf Int) (q Std.Float)) (returns Layout) (effects) (errors)
      (if (< leaf 0)
        (Layout
          .right (if (== t 0) leaves (- leaves (- t 1)))
          .left (if (== t 0) 0 (- t 1))
          .right_slot (front (if (== t 0) 1 t))
          .left_slot (back (- t 1))
          .cover_a (if (== t 0) 0.0 pi)
          .leaf -1
          .q 0.0)
        (if (== leaf 0)
          (Layout
            .right leaves
            .left 0
            .right_slot (front 1)
            .left_slot 1
            .cover_a (* pi (smooth q))
            .leaf -1
            .q q)
          (Layout
            .right (- leaves leaf)
            .left (- leaf 1)
            .right_slot (front (+ leaf 1))
            .left_slot (back (- leaf 1))
            .cover_a pi
            .leaf leaf
            .q q))))

    (type Meshes
      (doc "Vertex data for each draw (each binds different textures).")
      (record
        (.base Std.Bytes)
        (.right Std.Bytes)
        (.left Std.Bytes)
        (.cover Std.Bytes)
        (.leaf Std.Bytes)))

    (fn build
      (doc "Emit every mesh for a layout.")
      ((lay Layout)) (returns Meshes) (effects) (errors)
      (do
        (let z0 (* -0.5 ph))
        (let z1 (* 0.5 ph))
        (let bz0 (* -0.5 bh))
        (let bz1 (* 0.5 bh))
        (let htot (* (Std.Float.from_int leaves) lt))
        (let base (Std.Bytes.Buf.new))
        (Geo.top base -6.0 6.0 -0.002 -5.0 4.0 0.0 1.0 3.0)
        (Geo.box_sides base 0.0 0.0 bz0 bw bt bz1 1.0 true)
        (Geo.box_sides base -0.03 -0.001 bz0 0.03 (* 0.6 bt) bz1 1.0 true)
        (let hr (* (Std.Float.from_int (.right lay)) lt))
        (let hl (* (Std.Float.from_int (.left lay)) lt))
        ()
        ()
        ()
        (tabs base lay)
        (let right (Std.Bytes.Buf.new))
        (if (> (.right lay) 0) (page_block right 1.0 bt (+ bt hr) z0 z1 0.006 1.0) ())
        (let left (Std.Bytes.Buf.new))
        (if (> (.left lay) 0) (page_block left -1.0 bt (+ bt hl) z0 z1 0.0 0.994) ())
        (let cover (Std.Bytes.Buf.new))
        (spine
          cover
          (/ (.cover_a lay) pi)
          (+ (+ bt (if (> hr hl) hr hl)) (* bt (- 1.0 (/ (.cover_a lay) pi))))
          bz0
          bz1)
        (let a (.cover_a lay))
        (let ya (+ bt (* 0.5 htot)))
        (let d (* 0.5 htot))
        (let up (Geo.rot 0.0 1.0 0.0 a 0.0))
        (let down (Geo.scale up -1.0))
        (Geo.quad
          cover
          (Geo.rot 0.0 (+ d bt) bz0 a ya)
          (Geo.rot bw (+ d bt) bz0 a ya)
          (Geo.rot bw (+ d bt) bz1 a ya)
          (Geo.rot 0.0 (+ d bt) bz1 a ya)
          up
          spine_art
          0.0
          1.0
          1.0
          4.0)
        (Geo.quad
          cover
          (Geo.rot bw d bz0 a ya)
          (Geo.rot 0.0 d bz0 a ya)
          (Geo.rot 0.0 d bz1 a ya)
          (Geo.rot bw d bz1 a ya)
          down
          0.0
          0.0
          1.0
          1.0
          5.0)
        (let out (Geo.rot 1.0 0.0 0.0 a 0.0))
        (Geo.quad
          cover
          (Geo.rot bw (+ d bt) bz0 a ya)
          (Geo.rot bw (+ d bt) bz1 a ya)
          (Geo.rot bw d bz1 a ya)
          (Geo.rot bw d bz0 a ya)
          out
          0.0
          0.0
          1.0
          1.0
          1.0)
        (Geo.quad
          cover
          (Geo.rot 0.0 (+ d bt) bz1 a ya)
          (Geo.rot bw (+ d bt) bz1 a ya)
          (Geo.rot bw d bz1 a ya)
          (Geo.rot 0.0 d bz1 a ya)
          (Geo.v 0.0 0.0 1.0)
          0.0
          0.0
          1.0
          1.0
          1.0)
        (Geo.quad
          cover
          (Geo.rot bw (+ d bt) bz0 a ya)
          (Geo.rot 0.0 (+ d bt) bz0 a ya)
          (Geo.rot 0.0 d bz0 a ya)
          (Geo.rot bw d bz0 a ya)
          (Geo.v 0.0 0.0 -1.0)
          0.0
          0.0
          1.0
          1.0
          1.0)
        (let leaf (Std.Bytes.Buf.new))
        (if (>= (.leaf lay) 1) (solve_real_paper_turn leaf (.leaf lay) (.q lay)) ())
        (Meshes
          .base (Std.Bytes.Buf.freeze base)
          .right (Std.Bytes.Buf.freeze right)
          .left (Std.Bytes.Buf.freeze left)
          .cover (Std.Bytes.Buf.freeze cover)
          .leaf (Std.Bytes.Buf.freeze leaf))))

    (fn solve_real_paper_turn
      (doc "Chain 10 UV-locked strips from the spine; the fore-edge leads, so the sheet curls as it lifts and lands.")
      ((bf Std.Bytes.Buf) (k Int) (q Std.Float)) (returns Unit) (effects) (errors)
      (do
        (let z0 (* -0.5 ph))
        (let z1 (* 0.5 ph))
        (let y_from (+ bt (* (Std.Float.from_int (+ (- leaves k) 1)) lt)))
        (let y_to (+ bt (* (Std.Float.from_int k) lt)))
        (let e (smooth q))
        (let lift (* 0.02 (Std.Float.sin (* pi q))))
        (let (mut px) 0.0)
        (let (mut py) (+ (+ y_from (* e (- y_to y_from))) lift))
        (let seg (/ pw (Std.Float.from_int strips)))
        (let n (Std.Float.from_int strips))
        (let (mut j) 0)
        (while (< j strips)
          (do
            (let sj (Std.Float.from_int j))
            (let s0 (/ sj n))
            (let s1 (/ (+ sj 1.0) n))
            (let a (strip_angle (/ (+ sj 0.5) n) q))
            (let a0 (strip_angle s0 q))
            (let a1 (strip_angle s1 q))
            (let nx (+ px (* seg (Std.Float.cos a))))
            (let ny (+ py (* seg (Std.Float.sin a))))
            (let n0 (Geo.v (- 0.0 (Std.Float.sin a0)) (Std.Float.cos a0) 0.0))
            (let n1 (Geo.v (- 0.0 (Std.Float.sin a1)) (Std.Float.cos a1) 0.0))
            (let pa (Geo.v px py z0))
            (let pb (Geo.v nx ny z0))
            (let pc (Geo.v nx ny z1))
            (let pd (Geo.v px py z1))
            (Geo.vert bf pa n0 s0 0.0 0.0)
            (Geo.vert bf pb n1 s1 0.0 0.0)
            (Geo.vert bf pc n1 s1 1.0 0.0)
            (Geo.vert bf pa n0 s0 0.0 0.0)
            (Geo.vert bf pc n1 s1 1.0 0.0)
            (Geo.vert bf pd n0 s0 1.0 0.0)
            (set px nx)
            (set py ny)
            (set j (+ j 1))))))

    (fn sag
      (doc "How far a resting page sinks into the gutter at distance x from the spine, for a stack of height h: the paper curls down into the binding over the first fifth of the page, like a real open book. A thin stack dips less, so a page never sinks into the board.")
      ((x Std.Float) (h Std.Float)) (returns Std.Float) (effects) (errors)
      (do
        (let g 0.1)
        (let s (/ (Std.Float.abs x) g))
        (let depth 0.008)
        (if (>= s 1.0) 0.0 (* depth (* (- 1.0 s) (- 1.0 s))))))

    (fn page_block
      (doc "A resting stack of pages on one side of the spine: a top face that curls down into the gutter (UV-locked, kind 4), and head, tail and fore-edge faces that follow that curve, plus the gutter face where it meets the binding, and at the fore-edge each leaf below the top reaches a little further out (fan), so every sheet shows as its own edge (kind 2, the striped page edges). side is 1.0 for the right-hand stack, -1.0 for the left.")
      ((bf Std.Bytes.Buf)
        (side Std.Float)
        (y0 Std.Float)
        (y1 Std.Float)
        (z0 Std.Float)
        (z1 Std.Float)
        (u0 Std.Float)
        (u1 Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (let n 24)
        (let x_in 0.0015)
        (let (mut i) 0)
        (while (< i n)
          (do
            (let fa (/ (Std.Float.from_int i) (Std.Float.from_int n)))
            (let fb (/ (Std.Float.from_int (+ i 1)) (Std.Float.from_int n)))
            (let da (+ x_in (* fa (- pw x_in))))
            (let db (+ x_in (* fb (- pw x_in))))
            (let ya (- y1 (sag da (- y1 y0))))
            (let yb (- y1 (sag db (- y1 y0))))
            (let xa (* side da))
            (let xb (* side db))
            (let ua (if (> side 0.0) (+ u0 (* fa (- u1 u0))) (- u1 (* fa (- u1 u0)))))
            (let ub (if (> side 0.0) (+ u0 (* fb (- u1 u0))) (- u1 (* fb (- u1 u0)))))
            (let slope (/ (- yb ya) (- db da)))
            (let nl (Std.Float.sqrt (+ 1.0 (* slope slope))))
            (let nrm (Geo.v (/ (* (- 0.0 slope) side) nl) (/ 1.0 nl) 0.0))
            (if (> side 0.0)
              (Geo.quad
                bf
                (Geo.v xa ya z0)
                (Geo.v xb yb z0)
                (Geo.v xb yb z1)
                (Geo.v xa ya z1)
                nrm
                ua
                0.0
                ub
                1.0
                4.0)
              (Geo.quad
                bf
                (Geo.v xb yb z0)
                (Geo.v xa ya z0)
                (Geo.v xa ya z1)
                (Geo.v xb yb z1)
                nrm
                ub
                0.0
                ua
                1.0
                4.0))
            (if (> side 0.0)
              (do
                (Geo.quad
                  bf
                  (Geo.v xa ya z1)
                  (Geo.v xb yb z1)
                  (Geo.v xb y0 z1)
                  (Geo.v xa y0 z1)
                  (Geo.v 0.0 0.0 1.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)
                (Geo.quad
                  bf
                  (Geo.v xb yb z0)
                  (Geo.v xa ya z0)
                  (Geo.v xa y0 z0)
                  (Geo.v xb y0 z0)
                  (Geo.v 0.0 0.0 -1.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0))
              (do
                (Geo.quad
                  bf
                  (Geo.v xb yb z1)
                  (Geo.v xa ya z1)
                  (Geo.v xa y0 z1)
                  (Geo.v xb y0 z1)
                  (Geo.v 0.0 0.0 1.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)
                (Geo.quad
                  bf
                  (Geo.v xa ya z0)
                  (Geo.v xb yb z0)
                  (Geo.v xb y0 z0)
                  (Geo.v xa y0 z0)
                  (Geo.v 0.0 0.0 -1.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)))
            (set i (+ i 1))))
        (let xf (* side pw))
        (if (> side 0.0)
          (Geo.quad
            bf
            (Geo.v xf y1 z1)
            (Geo.v xf y1 z0)
            (Geo.v xf y0 z0)
            (Geo.v xf y0 z1)
            (Geo.v 1.0 0.0 0.0)
            0.0
            0.0
            1.0
            1.0
            2.0)
          (Geo.quad
            bf
            (Geo.v xf y1 z0)
            (Geo.v xf y1 z1)
            (Geo.v xf y0 z1)
            (Geo.v xf y0 z0)
            (Geo.v -1.0 0.0 0.0)
            0.0
            0.0
            1.0
            1.0
            2.0))
        (let yg (- y1 (sag x_in (- y1 y0))))
        (let xg (* side x_in))
        (if (> side 0.0)
          (Geo.quad
            bf
            (Geo.v xg yg z0)
            (Geo.v xg yg z1)
            (Geo.v xg y0 z1)
            (Geo.v xg y0 z0)
            (Geo.v -1.0 0.0 0.0)
            0.0
            0.0
            1.0
            1.0
            2.0)
          (Geo.quad
            bf
            (Geo.v xg yg z1)
            (Geo.v xg yg z0)
            (Geo.v xg y0 z0)
            (Geo.v xg y0 z1)
            (Geo.v 1.0 0.0 0.0)
            0.0
            0.0
            1.0
            1.0
            2.0))
        (let nl (Std.Float.whole_to_int (Std.Float.floored (+ (/ (- y1 y0) lt) 0.5))))
        (let (mut k) 1)
        (while (< k nl)
          (do
            (let yk (- y1 (* (Std.Float.from_int k) lt)))
            (let xp (* side (+ pw (* (Std.Float.from_int (- k 1)) fan))))
            (let xs (* side (+ pw (* (Std.Float.from_int k) fan))))
            (if (> side 0.0)
              (do
                (Geo.quad
                  bf
                  (Geo.v xp yk z0)
                  (Geo.v xs yk z0)
                  (Geo.v xs yk z1)
                  (Geo.v xp yk z1)
                  (Geo.v 0.0 1.0 0.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)
                (Geo.quad
                  bf
                  (Geo.v xs yk z1)
                  (Geo.v xs yk z0)
                  (Geo.v xs y0 z0)
                  (Geo.v xs y0 z1)
                  (Geo.v 1.0 0.0 0.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)
                (Geo.quad
                  bf
                  (Geo.v xp yk z1)
                  (Geo.v xs yk z1)
                  (Geo.v xs y0 z1)
                  (Geo.v xp y0 z1)
                  (Geo.v 0.0 0.0 1.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0))
              (do
                (Geo.quad
                  bf
                  (Geo.v xs yk z0)
                  (Geo.v xp yk z0)
                  (Geo.v xp yk z1)
                  (Geo.v xs yk z1)
                  (Geo.v 0.0 1.0 0.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)
                (Geo.quad
                  bf
                  (Geo.v xs yk z0)
                  (Geo.v xs yk z1)
                  (Geo.v xs y0 z1)
                  (Geo.v xs y0 z0)
                  (Geo.v -1.0 0.0 0.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)
                (Geo.quad
                  bf
                  (Geo.v xs yk z1)
                  (Geo.v xp yk z1)
                  (Geo.v xp y0 z1)
                  (Geo.v xs y0 z1)
                  (Geo.v 0.0 0.0 1.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)))
            (set k (+ k 1))))))

    (fn spine
      (doc "The rounded leather spine on the binding edge. Its round (kind 8) wears the spine strip of the cover art, bands and label; its ends are plain leather (kind 1). It bulges out fully when the book is shut and flattens away as the cover opens, so it never pokes through the gutter of an open book.")
      ((bf Std.Bytes.Buf) (open Std.Float) (thick Std.Float) (z0 Std.Float) (z1 Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (let r (* 0.5 thick))
        (let shut (- 1.0 open))
        (let bulge (* r (* 0.5 (* shut (* shut shut)))))
        (if (< bulge 0.002)
          ()
          (do
            (let n 12)
            (let (mut i) 0)
            (while (< i n)
              (do
                (let aa (+ (* 0.5 pi) (* pi (/ (Std.Float.from_int i) (Std.Float.from_int n)))))
                (let ab
                  (+ (* 0.5 pi) (* pi (/ (Std.Float.from_int (+ i 1)) (Std.Float.from_int n)))))
                (let pa (Geo.v (* bulge (Std.Float.cos aa)) (+ r (* r (Std.Float.sin aa))) 0.0))
                (let pb (Geo.v (* bulge (Std.Float.cos ab)) (+ r (* r (Std.Float.sin ab))) 0.0))
                (let nm
                  (Geo.v (Std.Float.cos (* 0.5 (+ aa ab))) (Std.Float.sin (* 0.5 (+ aa ab))) 0.0))
                (Geo.quad
                  bf
                  (Geo.v (.x pa) (.y pa) z1)
                  (Geo.v (.x pb) (.y pb) z1)
                  (Geo.v (.x pb) (.y pb) z0)
                  (Geo.v (.x pa) (.y pa) z0)
                  nm
                  (* spine_art (- 1.0 (/ (Std.Float.from_int i) (Std.Float.from_int n))))
                  1.0
                  (* spine_art (- 1.0 (/ (Std.Float.from_int (+ i 1)) (Std.Float.from_int n))))
                  0.0
                  8.0)
                (Geo.quad
                  bf
                  (Geo.v 0.0 r z1)
                  (Geo.v (.x pa) (.y pa) z1)
                  (Geo.v (.x pb) (.y pb) z1)
                  (Geo.v 0.0 r z1)
                  (Geo.v 0.0 0.0 1.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  1.0)
                (set i (+ i 1))))))))

    (fn ribbon
      (doc "The satin bookmark (kind 7): it comes out of the gutter at the tail of the book and hangs over the edge. Nothing of it lies on the page.")
      ((bf Std.Bytes.Buf) (y Std.Float) (h Std.Float) (z0 Std.Float) (z1 Std.Float))
      (returns Unit) (effects) (errors)
      (do
        (let xa 0.004)
        (let xb 0.026)
        (let ya (+ (- y (sag xa h)) 0.0015))
        (let yb (+ (- y (sag xb h)) 0.0015))
        (Geo.quad
          bf
          (Geo.v xa ya (- z1 0.025))
          (Geo.v xb yb (- z1 0.025))
          (Geo.v xb yb (+ z1 0.012))
          (Geo.v xa ya (+ z1 0.012))
          (Geo.v 0.0 1.0 0.0)
          0.0
          0.0
          1.0
          1.0
          7.0)
        (Geo.quad
          bf
          (Geo.v xa ya (+ z1 0.012))
          (Geo.v xb yb (+ z1 0.012))
          (Geo.v (+ xb 0.006) (- yb 0.06) (+ z1 0.05))
          (Geo.v (+ xa 0.006) (- ya 0.06) (+ z1 0.05))
          (Geo.v 0.0 0.6 0.8)
          0.0
          0.0
          1.0
          1.0
          7.0)
        (Geo.quad
          bf
          (Geo.v (+ xa 0.006) (- ya 0.06) (+ z1 0.05))
          (Geo.v (+ xb 0.006) (- yb 0.06) (+ z1 0.05))
          (Geo.v (+ xb 0.02) (- yb 0.14) (+ z1 0.066))
          (Geo.v (+ xa 0.012) (- ya 0.13) (+ z1 0.066))
          (Geo.v 0.0 0.2 1.0)
          0.0
          0.0
          1.0
          1.0
          7.0)))

    (let spine_art
      (doc "Width of the spine strip at the left of the cover art, as a fraction of the cover texture (90 of 768 px). The 3D spine wears this strip; the front board shows the rest.")
      0.1171875)

    (let fan
      (doc "How far each leaf of a resting stack reaches past the leaf above it at the fore-edge, so every sheet shows from above.")
      0.009)

    (let tab_w (doc "How far a chapter tab sticks out past its leaf.") 0.045)

    (fn tab_z0
      (doc "Head-side z of chapter c's tab: the six tabs step down the fore-edge from head to tail.")
      ((c Int)) (returns Std.Float) (effects) (errors)
      (+ (* -0.5 ph) (+ 0.1 (* (Std.Float.from_int (- c 1)) 0.2))))

    (fn tab_at
      (doc "Where leaf j rests: x is its side (1 right, -1 left, 0 while it turns), y the top of the leaf, z how many leaves lie on it.")
      ((lay Layout) (j Int)) (returns Geo.V3) (effects) (errors)
      (do
        (let l (.left lay))
        (let r (.right lay))
        (let first (+ (- leaves r) 1))
        (if (&& (>= j 1) (<= j l))
          (Geo.v -1.0 (+ bt (* (Std.Float.from_int j) lt)) (Std.Float.from_int (- l j)))
          (if (&& (> r 0) (&& (>= j first) (<= j leaves)))
            (Geo.v
              1.0
              (- (+ bt (* (Std.Float.from_int r) lt)) (* (Std.Float.from_int (- j first)) lt))
              (Std.Float.from_int (- j first)))
            (Geo.v 0.0 0.0 0.0)))))

    (fn tabs
      (doc "Chapter tabs (kind 9) on the fore-edges: chapter c is a tab on leaf c, so it travels with that leaf and shows on whichever side the leaf rests. The u of a tab carries its chapter number for the numeral.")
      ((bf Std.Bytes.Buf) (lay Layout)) (returns Unit) (effects) (errors)
      (do
        (let (mut c) 1)
        (while (<= c 6)
          (do
            (let p (tab_at lay c))
            (if (== (.x p) 0.0)
              ()
              (do
                (let s (.x p))
                (let y (+ (.y p) 0.0008))
                (let e (+ pw (* (.z p) fan)))
                (let xa (* s e))
                (let xb (* s (+ e tab_w)))
                (let x0 (if (> s 0.0) xa xb))
                (let x1 (if (> s 0.0) xb xa))
                (let za (tab_z0 c))
                (let zb (+ za 0.17))
                (let cu (Std.Float.from_int c))
                (Geo.quad
                  bf
                  (Geo.v x0 y za)
                  (Geo.v x1 y za)
                  (Geo.v x1 y zb)
                  (Geo.v x0 y zb)
                  (Geo.v 0.0 1.0 0.0)
                  cu
                  0.0
                  (+ cu 0.999)
                  1.0
                  9.0)
                (Geo.quad
                  bf
                  (Geo.v x0 y zb)
                  (Geo.v x1 y zb)
                  (Geo.v x1 (- y 0.006) zb)
                  (Geo.v x0 (- y 0.006) zb)
                  (Geo.v 0.0 0.0 1.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)
                (Geo.quad
                  bf
                  (Geo.v xb y za)
                  (Geo.v xb y zb)
                  (Geo.v xb (- y 0.006) zb)
                  (Geo.v xb (- y 0.006) za)
                  (Geo.v s 0.0 0.0)
                  0.0
                  0.0
                  1.0
                  1.0
                  2.0)))
            (set c (+ c 1)))))))

  (module Sys
    (doc "Host reads that never fail the book: environment, files, plugin discovery, live RSS.")
    (fn env
      (doc "Environment variable or fallback.")
      ((name String) (fallback String)) (returns String) (effects Std.Env.Service) (errors)
      (match (Std.Env.Service.get name)
        ((error :not_found) fallback)
        ((error (:invalid_utf8 _m)) fallback)
        (v v)))

    (fn read_text
      (doc "File contents as text, or empty.")
      ((path String)) (returns String) (effects Std.Files.Read.Service) (errors)
      (match (Std.Files.Read.Service.read_bytes path)
        ((error :fs.not_found) "")
        ((error :fs.permission_denied) "")
        ((error :fs.is_directory) "")
        ((error :fs.escapes_root) "")
        ((error (:fs.io _m)) "")
        (b
          (match (Std.Bytes.to_utf8 b)
            ((Std.Option.Some t) t)
            (Std.Option.None "")))))

    (fn rss_kb
      (doc "Resident set size of this process in KiB, from /proc/self/statm.")
      () (returns Int) (effects Std.Files.Read.Service) (errors)
      (do
        (let parts (Std.String.words (read_text "/proc/self/statm")))
        (if (< (Std.Array.len parts) 2)
          0
          (match (Std.String.to_int (Std.Array.at parts 1))
            ((Std.Option.Some pages) (* pages 4))
            (Std.Option.None 0)))))

    (fn plugins
      (doc "Names of installed Omarchy shell plugins.")
      ((home String)) (returns (Std.Array String)) (effects Std.Files.Read.Service) (errors)
      (do
        (let dir (Std.String.join [home "/.config/omarchy/plugins"] (~sep "")))
        (match (Std.Files.Read.Service.list_dir_raw dir)
          ((error :fs.not_found) [])
          ((error :fs.permission_denied) [])
          ((error :fs.not_directory) [])
          ((error :fs.escapes_root) [])
          ((error (:fs.io _m)) [])
          (raw
            (do
              (let b (Std.Array.Buf.new))
              (match (Std.Files.DirWire.decode_entries raw)
                ((error (:fs.io _m)) ())
                (es (for (e es) (if (.is_dir e) (Std.Array.Buf.push b (.name e)) ()))))
              (Std.Array.Buf.freeze b))))))

    (fn font
      (doc "Load and parse a TrueType font.")
      ((path String))
      (returns Std.Font)
      (effects Std.Files.Read.Service)
      (errors
        (:font.invalid String)
        :fs.not_found
        :fs.permission_denied
        :fs.is_directory
        :fs.escapes_root
        (:fs.io String))
      (Std.Font.parse (Std.Files.Read.Service.read_bytes path)))

    (fn save_state
      (doc "Persist kami state to $XDG_RUNTIME_DIR/kami/state.ship (tmpfs; never ~/.config). Failures are ignored.")
      ((runtime String) (s Kami.State)) (returns Unit) (effects Std.Files.Write.Service) (errors)
      (do
        (let dir (Std.String.join [runtime "/kami"] (~sep "")))
        (match (Std.Files.Write.Service.create_dir_all dir)
          ((error :fs.permission_denied) ())
          ((error :fs.not_directory) ())
          ((error :fs.already_exists) ())
          ((error :fs.escapes_root) ())
          ((error (:fs.io _m)) ())
          (_ ()))
        (match (Std.Files.Write.Service.write_bytes
            (Std.String.join [dir "/state.ship"] (~sep ""))
            (Std.String.to_bytes (Kami.encode s)))
          ((error :fs.not_found) ())
          ((error :fs.permission_denied) ())
          ((error :fs.is_directory) ())
          ((error :fs.not_directory) ())
          ((error :fs.escapes_root) ())
          ((error (:fs.io _m)) ())
          (_ ()))))

    (fn log_error
      (doc "Record a fatal error in $XDG_RUNTIME_DIR/kami/last_error so a failed launch can be diagnosed.")
      ((msg String)) (returns Unit) (effects Std.Env.Service Std.Files.Write.Service) (errors)
      (do
        (let dir (Std.String.join [(env "XDG_RUNTIME_DIR" "/tmp") "/kami"] (~sep "")))
        (match (Std.Files.Write.Service.create_dir_all dir)
          ((error :fs.permission_denied) ())
          ((error :fs.not_directory) ())
          ((error :fs.already_exists) ())
          ((error :fs.escapes_root) ())
          ((error (:fs.io _m)) ())
          (_ ()))
        (match (Std.Files.Write.Service.write_bytes
            (Std.String.join [dir "/last_error"] (~sep ""))
            (Std.String.to_bytes msg))
          ((error :fs.not_found) ())
          ((error :fs.permission_denied) ())
          ((error :fs.is_directory) ())
          ((error :fs.not_directory) ())
          ((error :fs.escapes_root) ())
          ((error (:fs.io _m)) ())
          (_ ()))))

    (fn hypr_socket
      (doc "Path of the running Hyprland instance's IPC socket, or empty outside Hyprland.")
      () (returns String) (effects Std.Env.Service) (errors)
      (do
        (let sig (env "HYPRLAND_INSTANCE_SIGNATURE" ""))
        (if (== sig "")
          ""
          (Std.String.join
            [(env "XDG_RUNTIME_DIR" "/tmp") "/hypr/" sig "/.socket.sock"]
            (~sep "")))))

    (fn load_state
      (doc "The last persisted kami state, or the initial one.")
      ((runtime String)) (returns Kami.State) (effects Std.Files.Read.Service) (errors)
      (do
        (let t (read_text (Std.String.join [runtime "/kami/state.ship"] (~sep ""))))
        (if (== t "") Kami.initial (Kami.decode t))))

    (fn battery
      (doc "The machine's battery as \"capacity|status\" (\"82|Discharging\"), read from /sys/class/power_supply; empty when there is none.")
      () (returns String) (effects Std.Files.Read.Service) (errors)
      (do
        (let root "/sys/class/power_supply/")
        (let pick
          (fn ((n String))
            (Std.String.trim (read_text (Std.String.join [root n "/capacity"] (~sep ""))))))
        (let name
          (if (Std.Bool.not (== (pick "BAT0") ""))
            "BAT0"
            (if (Std.Bool.not (== (pick "BAT1") "")) "BAT1" "")))
        (if (== name "")
          ""
          (Std.String.join
            [
              (pick name)
              "|"
              (Std.String.trim (read_text (Std.String.join [root name "/status"] (~sep ""))))
            ]
            (~sep ""))))))

  (module Book
    (doc "The open book on the desk: GPU resources, page textures, the frame loop, turning, and picking clicks on the 3D pages.")
    (type G
      (doc "GPU handles.")
      (record
        (.s Std.Gpu.Surface)
        (.scene Std.Gpu.RawPipeline)
        (.page Std.Gpu.RawPipeline)
        (.ubuf Std.Gpu.RawBuffer)
        (.dyn (Std.Array Std.Gpu.RawBuffer))
        (.tex (Std.Array Std.Gpu.Texture))
        (.atlas Ink.Atlas)
        (.atex Std.Gpu.Texture)))

    (type A
      (doc "Everything the book remembers between frames.")
      (record
        (.g G)
        (.st Kami.State)
        (.found (Std.Array String))
        (.keys (Std.Array String))
        (.hits (Std.Array (Std.Array Ui.Hit)))
        (.pvb (Std.Array Std.Gpu.RawBuffer))
        (.t Int)
        (.leaf Int)
        (.p Std.Float)
        (.dir Int)
        (.goal Int)
        (.time Std.Float)
        (.w Int)
        (.h Int)
        (.dirty Bool)
        (.cam Geo.Cam)
        (.rss Int)
        (.runtime String)
        (.hypr String)
        (.sent Kami.State)
        (.mx Std.Float)
        (.my Std.Float)
        (.inside Bool)
        (.drag Int)
        (.dside Int)
        (.mons (Std.Array Disp.Mon))
        (.dgrab String)
        (.dgx Std.Float)
        (.dgy Std.Float)
        (.dprev String)
        (.ddead Std.Float)
        (.dsec Int)
        (.bat String)
        (.quit Bool)))

    (type SlotOut
      (doc "A painted page: its render pass, hit regions and vertex buffer.")
      (record (.pass Std.Gpu.RenderPassDesc) (.hits (Std.Array Ui.Hit)) (.vb Std.Gpu.RawBuffer)))

    (let tex_w (doc "Page texture width: 1.25x the page layout, for sharper type.") 960)
    (let tex_h (doc "Page texture height: 1.25x the page layout.") 1320)
    (let dyn_size (doc "Bytes per dynamic scene buffer.") 32768)

    (fn page_attrs
      (doc "Page painter vertex layout.")
      () (returns (Std.Array Std.Gpu.VertexAttr)) (effects) (errors)
      [
        (Std.Gpu.VertexAttr .location 0 .format Std.Gpu.VertexFormat.Vec2 .offset 0)
        (Std.Gpu.VertexAttr .location 1 .format Std.Gpu.VertexFormat.Vec2 .offset 8)
        (Std.Gpu.VertexAttr .location 2 .format Std.Gpu.VertexFormat.Vec4 .offset 16)
        (Std.Gpu.VertexAttr .location 3 .format Std.Gpu.VertexFormat.F32 .offset 32)
      ])

    (fn scene_attrs
      (doc "Scene vertex layout.")
      () (returns (Std.Array Std.Gpu.VertexAttr)) (effects) (errors)
      [
        (Std.Gpu.VertexAttr .location 0 .format Std.Gpu.VertexFormat.Vec3 .offset 0)
        (Std.Gpu.VertexAttr .location 1 .format Std.Gpu.VertexFormat.Vec3 .offset 12)
        (Std.Gpu.VertexAttr .location 2 .format Std.Gpu.VertexFormat.Vec2 .offset 24)
        (Std.Gpu.VertexAttr .location 3 .format Std.Gpu.VertexFormat.F32 .offset 32)
      ])

    (fn f32
      (doc "Float to GPU f32.")
      ((x Std.Float)) (returns Std.Gpu.F32) (effects) (errors)
      (Std.Gpu.F32.of x))

    (fn init
      (doc "Create pipelines, the glyph atlas texture, 16 page textures and scene buffers.")
      ((s Std.Gpu.Surface)
        (fonts (Std.Array Std.Font))
        (found (Std.Array String))
        (runtime String)
        (hypr String))
      (returns A)
      (effects Std.Gpu.Service)
      (errors (:gpu_error String) (:shader_compile String) (:font.invalid String))
      (do
        (let at (Ink.build fonts))
        (let atex
          (Std.Gpu.create_texture
            s
            (.width at)
            (.height at)
            Std.Gpu.TextureFormat.R8Unorm
            (Std.Gpu.TextureUsage.combine
              Std.Gpu.TextureUsage.sampled
              Std.Gpu.TextureUsage.copy_dst)))
        (Std.Gpu.write_texture atex (.width at) (.height at) (.pixels at))
        (let scene
          (Std.Gpu.create_pipeline_desc
            s
            (Std.Gpu.PipelineDesc
              .wgsl Shaders.scene
              .vertex_stride 36
              .vertex_attrs (scene_attrs)
              .depth_test true
              .depth_write true)))
        (let page
          (Std.Gpu.create_pipeline_desc
            s
            (Std.Gpu.PipelineDesc
              .wgsl Shaders.page
              .vertex_stride 36
              .vertex_attrs (page_attrs)
              .blend Std.Gpu.BlendMode.Alpha
              .target_format Std.Gpu.TargetFormat.Rgba8UnormSrgb)))
        (let tb (Std.Array.Buf.new))
        (let hb (Std.Array.Buf.new))
        (let (mut i) 0)
        (while (< i Pages.slots)
          (do
            (Std.Array.Buf.push
              tb
              (Std.Gpu.create_texture
                s
                tex_w
                tex_h
                Std.Gpu.TextureFormat.Rgba8UnormSrgb
                (Std.Gpu.TextureUsage.combine
                  Std.Gpu.TextureUsage.sampled
                  Std.Gpu.TextureUsage.render_attachment)))
            (Std.Array.Buf.push hb [])
            (set i (+ i 1))))
        (let db (Std.Array.Buf.new))
        (set i 0)
        (while (< i 6)
          (do
            (Std.Array.Buf.push
              db
              (Std.Gpu.create_buffer_raw s dyn_size Std.Gpu.BufferUsage.vertex))
            (set i (+ i 1))))
        (let g
          (G
            .s s
            .scene scene
            .page page
            .ubuf (Std.Gpu.create_buffer_raw s 160 Std.Gpu.BufferUsage.uniform)
            .dyn (Std.Array.Buf.freeze db)
            .tex (Std.Array.Buf.freeze tb)
            .atlas at
            .atex atex))
        (A
          .g g
          .st Kami.initial
          .found found
          .keys []
          .hits (Std.Array.Buf.freeze hb)
          .pvb []
          .t 0
          .leaf -1
          .p 0.0
          .dir 1
          .goal 0
          .time 0.0
          .w 1600
          .h 1000
          .dirty true
          .cam (Geo.camera (Geo.v 0.0 3.0 2.0) (Geo.v 0.0 0.0 0.0) 0.6 1.6)
          .rss 0
          .runtime runtime
          .hypr hypr
          .sent Kami.initial
          .mx 0.0
          .my 0.0
          .inside false
          .drag 0
          .dside 0
          .mons Disp.sample
          .dgrab ""
          .dgx 0.0
          .dgy 0.0
          .dprev ""
          .ddead 0.0
          .dsec 0
          .bat ""
          .quit false)))

    (fn tex
      (doc "Page texture for a slot.")
      ((a A) (slot Int)) (returns Std.Gpu.Texture) (effects) (errors)
      (Std.Array.at (.tex (.g a)) slot))

    (fn paint
      (doc "Paint one page slot into its texture.")
      ((a A) (slot Int)) (returns SlotOut) (effects Std.Gpu.Service) (errors (:gpu_error String))
      (do
        (let cv (Paint.canvas Ui.pw Ui.ph))
        (let hb (Std.Array.Buf.new))
        (let c
          (Ui.Ctx
            .cv cv
            .at (.atlas (.g a))
            .pal (Theme.stock (.stock (.st a)))
            .hits hb
            .st (.st a)
            .found (.found a)
            .keys (.keys a)
            .rss_kb (.rss a)
            .time (.time a)
            .mons (.mons a)
            .dfit (if (&& (>= (.drag a) 2700) (<= (.drag a) 2709)) (.dgrab a) (.disp (.st a)))
            .dleft (if (== (.dprev a) "") 0 (.dsec a))
            .bat (.bat a)))
        (Pages.paint c slot)
        (let data (Std.Bytes.Buf.freeze (.buf cv)))
        (let vb
          (Std.Gpu.create_buffer_raw (.s (.g a)) (Std.Bytes.len data) Std.Gpu.BufferUsage.vertex))
        (Std.Gpu.write_buffer_raw vb data)
        (SlotOut
          .pass (Std.Gpu.RenderPassDesc
            .target (Std.Option.Some (tex a slot))
            .clear_color (Std.Option.Some
              (Std.Gpu.Vec4.make (f32 0.0) (f32 0.0) (f32 0.0) (f32 1.0)))
            .draws [
              (Std.Gpu.DrawCall
                .pipeline (.page (.g a))
                .vertex_buffer (Std.Option.Some vb)
                .vertex_count (Paint.vertex_count cv)
                .bindings [
                  (Std.Gpu.ResourceBinding
                    .binding 0
                    .resource (Std.Gpu.BoundResource.Texture (Std.Gpu.Texture.raw (.atex (.g a)))))
                  (Std.Gpu.ResourceBinding
                    .binding 1
                    .resource (Std.Gpu.BoundResource.Sampler Std.Gpu.SamplerKind.Linear))
                ])
            ])
          .hits (Std.Array.Buf.freeze hb)
          .vb vb)))

    (fn step
      (doc "Advance the turn animation toward the goal spread.")
      ((a A) (dt Std.Float)) (returns A) (effects) (errors)
      (if (< (.leaf a) 0)
        (if (== (.goal a) (.t a))
          a
          (if (> (.goal a) (.t a))
            (with a .leaf (.t a) .dir 1 .p 0.0)
            (with a .leaf (- (.t a) 1) .dir -1 .p 0.0)))
        (do
          (let gap (- (.goal a) (.t a)))
          (let far (|| (> gap 1) (< gap -1)))
          (let dur (if (.reduced (.st a)) 0.18 (if far 0.42 (if (== (.leaf a) 0) 1.1 0.95))))
          (let p (+ (.p a) (/ dt dur)))
          (if (>= p 1.0) (with a .t (+ (.t a) (.dir a)) .leaf -1 .p 0.0) (with a .p p)))))

    (fn go
      (doc "Set the spread to turn to.")
      ((a A) (g Int)) (returns A) (effects) (errors)
      (with a .goal (Kami.clampi g 0 7)))

    (fn layout
      (doc "Layout for the current frame.")
      ((a A)) (returns BinderHinge3D.Layout) (effects) (errors)
      (BinderHinge3D.layout (.t a) (.leaf a) (if (> (.dir a) 0) (.p a) (- 1.0 (.p a)))))

    (fn find_hit
      (doc "Action under page pixel (x, y), or -1.")
      ((hs (Std.Array Ui.Hit)) (x Std.Float) (y Std.Float)) (returns Int) (effects) (errors)
      (do
        (let (mut r) -1)
        (for (h hs)
          (if (&&
              (&& (>= x (.x h)) (<= x (+ (.x h) (.w h))))
              (&& (>= y (.y h)) (<= y (+ (.y h) (.h h)))))
            (set r (.action h))
            ()))
        r))

    (fn act
      (doc "Dispatch a page action.")
      ((a A) (code Int)) (returns A) (effects) (errors)
      (match code
        (1100 (go a 1))
        (1199 (with a .quit true))
        (1101 (go a 0))
        (1102 (go a (+ (.t a) 1)))
        (1103 (go a (- (.t a) 1)))
        (1105 (go a 4))
        (3200 (keep a))
        (3201 (revert a))
        (_
          (if (&& (>= code 2700) (<= code 3199))
            (with a .st (Disp.act (.st a) (.mons a) code) .dirty true)
            (if (&& (>= code 1111) (<= code 1116))
              (go a (+ (- code 1111) 2))
              (with a .st (Kami.apply (.st a) code) .dirty true))))))

    (fn click
      (doc "Cast the pointer ray onto whichever page surface is under it and press the control there; a chapter tab on the fore-edge turns straight to that chapter. A click anywhere else does nothing.")
      ((a A) (x Std.Float) (y Std.Float)) (returns A) (effects) (errors)
      (if (>= (.leaf a) 0)
        a
        (do
          (let nx (- (* 2.0 (/ x (Std.Float.from_int (.w a)))) 1.0))
          (let ny (- 1.0 (* 2.0 (/ y (Std.Float.from_int (.h a))))))
          (let d (Geo.ray (.cam a) nx ny))
          (let lay (layout a))
          (let bt BinderHinge3D.bt)
          (let lt BinderHinge3D.lt)
          (let hz (* 0.5 BinderHinge3D.ph))
          (let tw Ui.pw)
          (let th Ui.ph)
          (let tc (tab_hit (.cam a) d lay))
          (if (> tc 0)
            (go a (+ tc 1))
            (if (== (.t a) 0)
              (do
                (let top (+ (+ bt (* (Std.Float.from_int BinderHinge3D.leaves) lt)) bt))
                (let p (Geo.hit_plane_y (.cam a) d top))
                (let bz (* 0.5 BinderHinge3D.bh))
                (if (&&
                    (&& (>= (.x p) 0.0) (<= (.x p) BinderHinge3D.bw))
                    (<= (Std.Float.abs (.z p)) bz))
                  (do
                    (let code
                      (find_hit
                        (Std.Array.at (.hits a) 0)
                        (*
                          tw
                          (+
                            BinderHinge3D.spine_art
                            (* (- 1.0 BinderHinge3D.spine_art) (/ (.x p) BinderHinge3D.bw))))
                        (* th (/ (+ (.z p) bz) BinderHinge3D.bh))))
                    (if (>= code 0) (press a 0 0 code x y) a))
                  a))
              (do
                (let yr (+ bt (* (Std.Float.from_int (.right lay)) lt)))
                (let pr0 (Geo.hit_plane_y (.cam a) d yr))
                (let pr1 (Geo.hit_plane_y (.cam a) d (- yr (BinderHinge3D.sag (.x pr0) (- yr bt)))))
                (let pr (Geo.hit_plane_y (.cam a) d (- yr (BinderHinge3D.sag (.x pr1) (- yr bt)))))
                (if (&&
                    (> (.x pr) 0.0)
                    (&& (<= (.x pr) BinderHinge3D.pw) (<= (Std.Float.abs (.z pr)) hz)))
                  (do
                    (let code
                      (find_hit
                        (Std.Array.at (.hits a) (.right_slot lay))
                        (* tw (/ (.x pr) BinderHinge3D.pw))
                        (* th (/ (+ (.z pr) hz) BinderHinge3D.ph))))
                    (if (>= code 0) (press a (.right_slot lay) 1 code x y) a))
                  (do
                    (let yl (+ bt (* (Std.Float.from_int (.left lay)) lt)))
                    (let pl0 (Geo.hit_plane_y (.cam a) d yl))
                    (let pl1
                      (Geo.hit_plane_y (.cam a) d (- yl (BinderHinge3D.sag (.x pl0) (- yl bt)))))
                    (let pl
                      (Geo.hit_plane_y (.cam a) d (- yl (BinderHinge3D.sag (.x pl1) (- yl bt)))))
                    (if (&&
                        (< (.x pl) 0.0)
                        (&& (>= (.x pl) (- 0.0 BinderHinge3D.pw)) (<= (Std.Float.abs (.z pl)) hz)))
                      (do
                        (let slot (if (> (.left lay) 0) (.left_slot lay) 1))
                        (let code
                          (find_hit
                            (Std.Array.at (.hits a) slot)
                            (* tw (/ (+ (.x pl) BinderHinge3D.pw) BinderHinge3D.pw))
                            (* th (/ (+ (.z pl) hz) BinderHinge3D.ph))))
                        (if (>= code 0) (press a slot 2 code x y) a))
                      a)))))))))

    (fn draw
      (doc "A scene draw binding the uniform block and two page textures.")
      ((a A) (vb Std.Gpu.RawBuffer) (bytes Int) (front Int) (back Int))
      (returns Std.Gpu.DrawCall) (effects) (errors)
      (Std.Gpu.DrawCall
        .pipeline (.scene (.g a))
        .vertex_buffer (Std.Option.Some vb)
        .vertex_count (/ bytes 36)
        .bindings [
          (Std.Gpu.ResourceBinding
            .binding 0
            .resource (Std.Gpu.BoundResource.Uniform (Std.Gpu.RawBuffer.raw (.ubuf (.g a)))))
          (Std.Gpu.ResourceBinding
            .binding 1
            .resource (Std.Gpu.BoundResource.Texture (Std.Gpu.Texture.raw (tex a front))))
          (Std.Gpu.ResourceBinding
            .binding 2
            .resource (Std.Gpu.BoundResource.Texture (Std.Gpu.Texture.raw (tex a back))))
          (Std.Gpu.ResourceBinding
            .binding 3
            .resource (Std.Gpu.BoundResource.Sampler Std.Gpu.SamplerKind.Linear))
        ]))

    (fn push4
      (doc "Push an rgb colour and w.")
      ((b Std.Bytes.Buf) (c Paint.Rgba) (w Std.Float)) (returns Unit) (effects) (errors)
      (do
        (Std.Bytes.Buf.push_f32_le b (.r c))
        (Std.Bytes.Buf.push_f32_le b (.g c))
        (Std.Bytes.Buf.push_f32_le b (.b c))
        (Std.Bytes.Buf.push_f32_le b w)))

    (fn frame
      (doc "Advance, repaint dirty pages, solve the hinge, and present one frame.")
      ((a0 A) (dt Std.Float) (w Int) (h Int))
      (returns A)
      (effects Std.Gpu.Service Std.Files.Read.Service Std.Files.Write.Service Std.Net.Unix.Service)
      (errors (:gpu_error String) :surface_lost)
      (do
        (let a1 (tick (commit (step (with a0 .time (+ (.time a0) dt) .w w .h h) dt))))
        (let lay (layout a1))
        (let pal (Theme.stock (.stock (.st a1))))
        (let passes (Std.Array.Buf.new))
        (let a2
          (if (.dirty a1)
            (do
              (let a1r (with a1 .rss (Sys.rss_kb)))
              ()
              ()
              (for (vb (.pvb a1r)) (Std.Gpu.destroy_buffer_raw vb))
              (let hb (Std.Array.Buf.new))
              (let vbs (Std.Array.Buf.new))
              (let (mut i) 0)
              (while (< i Pages.slots)
                (do
                  (let o (paint a1r i))
                  (Std.Array.Buf.push passes (.pass o))
                  (Std.Array.Buf.push hb (.hits o))
                  (Std.Array.Buf.push vbs (.vb o))
                  (set i (+ i 1))))
              (with a1r
                .hits (Std.Array.Buf.freeze hb)
                .pvb (Std.Array.Buf.freeze vbs)
                .dirty false))
            (if (< (.cover_a lay) 3.14)
              (do
                (let o (paint a1 0))
                (Std.Array.Buf.push passes (.pass o))
                (Std.Gpu.destroy_buffer_raw (Std.Array.at (.pvb a1) 0))
                (let hb (Std.Array.Buf.new))
                (let vbs (Std.Array.Buf.new))
                (let (mut i) 0)
                (while (< i Pages.slots)
                  (do
                    (Std.Array.Buf.push hb (if (== i 0) (.hits o) (Std.Array.at (.hits a1) i)))
                    (Std.Array.Buf.push vbs (if (== i 0) (.vb o) (Std.Array.at (.pvb a1) i)))
                    (set i (+ i 1))))
                (with a1 .hits (Std.Array.Buf.freeze hb) .pvb (Std.Array.Buf.freeze vbs)))
              a1)))
        (let open (/ (.cover_a lay) BinderHinge3D.pi))
        (let aspect (/ (Std.Float.from_int w) (Std.Float.from_int (if (> h 0) h 1))))
        (let fit (* (if (< aspect 1.55) (/ 1.55 aspect) 1.0) (if (> w 1700) 0.88 1.0)))
        (let tx (* 0.52 (- 1.0 open)))
        (let target (Geo.v tx 0.0 0.1))
        (let eye (Geo.v tx (* 3.3 fit) (+ 0.1 (* 0.55 fit))))
        (let cam (Geo.camera eye target 0.62 aspect))
        (let moving (if (>= (.leaf lay) 0) true (if (> open 0.01) (< open 0.99) false)))
        (let _in
          (input_rect
            cam
            (- (* (- 0.0 BinderHinge3D.bw) open) 0.12)
            (+ BinderHinge3D.bw 0.12)
            (if moving 1.15 0.15)
            w
            h))
        (let m (BinderHinge3D.build lay))
        (let dyn (.dyn (.g a2)))
        (Std.Gpu.write_buffer_raw (Std.Array.at dyn 0) (.base m))
        (Std.Gpu.write_buffer_raw (Std.Array.at dyn 1) (.right m))
        (Std.Gpu.write_buffer_raw (Std.Array.at dyn 2) (.left m))
        (Std.Gpu.write_buffer_raw (Std.Array.at dyn 3) (.cover m))
        (Std.Gpu.write_buffer_raw (Std.Array.at dyn 4) (.leaf m))
        (let ub (Std.Bytes.Buf.new))
        (for (r (.rows cam)) (Std.Bytes.Buf.push_f32_le ub r))
        (Std.Bytes.Buf.push_f32_le ub -0.45)
        (Std.Bytes.Buf.push_f32_le ub 1.0)
        (Std.Bytes.Buf.push_f32_le ub 0.6)
        (Std.Bytes.Buf.push_f32_le ub 0.0)
        (push4 ub (.cover pal) 0.0)
        (push4 ub (.paper pal) 0.0)
        (push4 ub (.desk pal) 0.0)
        (push4 ub (.edge pal) 0.0)
        (Std.Bytes.Buf.push_f32_le ub (* (- 0.0 BinderHinge3D.bw) open))
        (Std.Bytes.Buf.push_f32_le ub BinderHinge3D.bw)
        (Std.Bytes.Buf.push_f32_le ub (* -0.5 BinderHinge3D.bh))
        (Std.Bytes.Buf.push_f32_le ub (* 0.5 BinderHinge3D.bh))
        (Std.Gpu.write_buffer_raw (.ubuf (.g a2)) (Std.Bytes.Buf.freeze ub))
        (let draws (Std.Array.Buf.new))
        (Std.Array.Buf.push draws (draw a2 (Std.Array.at dyn 0) (Std.Bytes.len (.base m)) 1 1))
        (if (> (Std.Bytes.len (.right m)) 0)
          (Std.Array.Buf.push
            draws
            (draw
              a2
              (Std.Array.at dyn 1)
              (Std.Bytes.len (.right m))
              (.right_slot lay)
              (.right_slot lay)))
          ())
        (if (> (Std.Bytes.len (.left m)) 0)
          (Std.Array.Buf.push
            draws
            (draw
              a2
              (Std.Array.at dyn 2)
              (Std.Bytes.len (.left m))
              (.left_slot lay)
              (.left_slot lay)))
          ())
        (Std.Array.Buf.push draws (draw a2 (Std.Array.at dyn 3) (Std.Bytes.len (.cover m)) 0 1))
        (if (> (Std.Bytes.len (.leaf m)) 0)
          (Std.Array.Buf.push
            draws
            (draw
              a2
              (Std.Array.at dyn 4)
              (Std.Bytes.len (.leaf m))
              (BinderHinge3D.front (.leaf lay))
              (BinderHinge3D.back (.leaf lay))))
          ())
        (if (.inside a2)
          (do
            (let cm (cursor_mesh cam a2))
            (Std.Gpu.write_buffer_raw (Std.Array.at dyn 5) cm)
            (Std.Array.Buf.push draws (draw a2 (Std.Array.at dyn 5) (Std.Bytes.len cm) 1 1)))
          ())
        (let dk (.desk pal))
        (Std.Array.Buf.push
          passes
          (Std.Gpu.RenderPassDesc
            .clear_color (Std.Option.Some
              (Std.Gpu.Vec4.make (f32 0.0) (f32 0.0) (f32 0.0) (f32 0.0)))
            .clear_depth (Std.Option.Some (f32 1.0))
            .draws (Std.Array.Buf.freeze draws)))
        (let _n (Std.Gpu.submit_frame (.s (.g a2)) (Std.Array.Buf.freeze passes)))
        (with a2 .cam cam)))

    (fn input_rect
      (doc "Screen rect around the book (boards, block and any lifted leaf or cover), so the rest of the desktop stays clickable.")
      ((cam Geo.Cam) (x0 Std.Float) (x1 Std.Float) (lift Std.Float) (w Int) (h Int))
      (returns Int) (effects) (errors)
      (do
        (let fw (Std.Float.from_int w))
        (let fh (Std.Float.from_int h))
        (let z0 (* -0.5 BinderHinge3D.bh))
        (let z1 (* 0.5 BinderHinge3D.bh))
        (let pts
          [
            (Geo.v x0 0.0 z0)
            (Geo.v x1 0.0 z0)
            (Geo.v x0 0.0 z1)
            (Geo.v x1 0.0 z1)
            (Geo.v x0 lift z0)
            (Geo.v x1 lift z0)
            (Geo.v x0 lift z1)
            (Geo.v x1 lift z1)
          ])
        (let (mut minx) fw)
        (let (mut miny) fh)
        (let (mut maxx) 0.0)
        (let (mut maxy) 0.0)
        (for (p pts)
          (let q (Geo.project cam p fw fh))
          (set minx (if (< (.x q) minx) (.x q) minx))
          (set miny (if (< (.y q) miny) (.y q) miny))
          (set maxx (if (> (.x q) maxx) (.x q) maxx))
          (set maxy (if (> (.y q) maxy) (.y q) maxy)))
        (let pad 12.0)
        (let ax (if (< (- minx pad) 0.0) 0.0 (- minx pad)))
        (let ay (if (< (- miny pad) 0.0) 0.0 (- miny pad)))
        (let bx (if (> (+ maxx pad) fw) fw (+ maxx pad)))
        (let by (if (> (+ maxy pad) fh) fh (+ maxy pad)))
        (Surface.input
          (Std.Float.whole_to_int (Std.Float.floored ax))
          (Std.Float.whole_to_int (Std.Float.floored ay))
          (Std.Float.whole_to_int (Std.Float.floored (- bx ax)))
          (Std.Float.whole_to_int (Std.Float.floored (- by ay))))))

    (fn page_x
      (doc "Page-layout x under window pixel (sx, sy) on one side of the book: 0 the closed cover, 1 the right page, 2 the left page.")
      ((a A) (side Int) (sx Std.Float) (sy Std.Float)) (returns Std.Float) (effects) (errors)
      (do
        (let nx (- (* 2.0 (/ sx (Std.Float.from_int (.w a)))) 1.0))
        (let ny (- 1.0 (* 2.0 (/ sy (Std.Float.from_int (.h a))))))
        (let d (Geo.ray (.cam a) nx ny))
        (let lay (layout a))
        (let bt BinderHinge3D.bt)
        (let lt BinderHinge3D.lt)
        (match side
          (0
            (do
              (let top (+ (+ bt (* (Std.Float.from_int BinderHinge3D.leaves) lt)) bt))
              (*
                Ui.pw
                (+
                  BinderHinge3D.spine_art
                  (*
                    (- 1.0 BinderHinge3D.spine_art)
                    (/ (.x (Geo.hit_plane_y (.cam a) d top)) BinderHinge3D.bw))))))
          (1
            (*
              Ui.pw
              (/
                (.x (curl_hit (.cam a) d (+ bt (* (Std.Float.from_int (.right lay)) lt))))
                BinderHinge3D.pw)))
          (_
            (*
              Ui.pw
              (/
                (+
                  (.x (curl_hit (.cam a) d (+ bt (* (Std.Float.from_int (.left lay)) lt))))
                  BinderHinge3D.pw)
                BinderHinge3D.pw))))))

    (fn slide_to
      (doc "Move the held slider (a.drag, on a.dside = side*100 + slot) to the pointer.")
      ((a A) (sx Std.Float) (sy Std.Float)) (returns A) (effects) (errors)
      (if (<= (.drag a) 0)
        a
        (if (&& (>= (.drag a) 2700) (<= (.drag a) 2709))
          (move_tile a sx sy)
          (do
            (let side (/ (.dside a) 100))
            (let slot (- (.dside a) (* side 100)))
            (let px (page_x a side sx sy))
            (let (mut tx) 0.0)
            (let (mut tw) 1.0)
            (for (h (Std.Array.at (.hits a) slot))
              (if (== (.action h) (.drag a))
                (do (set tx (+ (.x h) 10.0)) (set tw (- (.w h) 20.0)))
                ()))
            (with a .st (Kami.slide (.st a) (- (.drag a) 5100) (/ (- px tx) tw)) .dirty true)))))

    (fn press
      (doc "A press on an action: sliders (5101–5103) are grabbed for dragging, everything else acts at once.")
      ((a A) (slot Int) (side Int) (code Int) (sx Std.Float) (sy Std.Float))
      (returns A) (effects) (errors)
      (if (&& (>= code 5101) (<= code 5103))
        (slide_to (with a .drag code .dside (+ (* side 100) slot)) sx sy)
        (if (&& (>= code 2700) (<= code 2709)) (grab a slot side code sx sy) (act a code))))

    (fn pointer
      (doc "Track the pointer for the book's own cursor; press, drag and release controls.")
      ((a A) (ph Std.Window.Phase) (x Std.Float) (y Std.Float) (b Int))
      (returns A) (effects) (errors)
      (do
        (let here (with a .mx x .my y .inside true))
        (match ph
          (Std.Window.Phase.Down (if (== b 0) (click here x y) here))
          (Std.Window.Phase.Move (slide_to here x y))
          (Std.Window.Phase.Up (with here .drag 0))
          (Std.Window.Phase.Cancel (with here .drag 0))
          (Std.Window.Phase.Leave (with a .inside false .drag 0)))))

    (fn cursor_mesh
      (doc "The book's own pointer: a small pen facing the camera, its nib where the pointer meets the page, kept a constant size on screen.")
      ((cam Geo.Cam) (a A)) (returns Std.Bytes) (effects) (errors)
      (do
        (let nx (- (* 2.0 (/ (.mx a) (Std.Float.from_int (.w a)))) 1.0))
        (let ny (- 1.0 (* 2.0 (/ (.my a) (Std.Float.from_int (.h a))))))
        (let hit (Geo.hit_plane_y cam (Geo.ray cam nx ny) 0.14))
        (let back (Geo.sub (.eye cam) hit))
        (let dist (Std.Float.sqrt (Geo.dot back back)))
        (let p (Geo.add hit (Geo.scale back 0.05)))
        (let s (* 0.024 dist))
        (let r (Geo.scale (.r cam) (* 0.8 s)))
        (let dn (Geo.scale (.u cam) (- 0.0 s)))
        (let bf (Std.Bytes.Buf.new))
        (Geo.quad
          bf
          p
          (Geo.add p r)
          (Geo.add (Geo.add p r) dn)
          (Geo.add p dn)
          (Geo.scale (.f cam) -1.0)
          0.0
          0.0
          1.0
          1.0
          6.0)
        (Std.Bytes.Buf.freeze bf)))

    (fn commit
      (doc "Save the settings once they have changed and no control is being dragged; a slider saves on release. Saving is what wakes kami (systemd kami.path). Offscreen shots (no Hyprland) never save.")
      ((a A)) (returns A) (effects Std.Files.Write.Service) (errors)
      (if (&&
          (== (.drag a) 0)
          (&&
            (Std.Bool.not (== (.hypr a) ""))
            (Std.Bool.not (== (Kami.encode (.st a)) (Kami.encode (.sent a))))))
        (do (Sys.save_state (.runtime a) (.st a)) (watch (with a .sent (.st a)) (.disp (.sent a))))
        a))

    (fn curl_hit
      (doc "Where a pointer ray meets a resting page whose top is at yt, following the paper as it curls into the gutter.")
      ((cam Geo.Cam) (d Geo.V3) (yt Std.Float)) (returns Geo.V3) (effects) (errors)
      (do
        (let h (- yt BinderHinge3D.bt))
        (let p0 (Geo.hit_plane_y cam d yt))
        (let p1 (Geo.hit_plane_y cam d (- yt (BinderHinge3D.sag (.x p0) h))))
        (Geo.hit_plane_y cam d (- yt (BinderHinge3D.sag (.x p1) h)))))

    (fn page_pt
      (doc "Page-layout point (x, page y in z) under window pixel (sx, sy) on a resting page: side 1 the right page, 2 the left.")
      ((a A) (side Int) (sx Std.Float) (sy Std.Float)) (returns Geo.V3) (effects) (errors)
      (do
        (let nx (- (* 2.0 (/ sx (Std.Float.from_int (.w a)))) 1.0))
        (let ny (- 1.0 (* 2.0 (/ sy (Std.Float.from_int (.h a))))))
        (let d (Geo.ray (.cam a) nx ny))
        (let lay (layout a))
        (let hz (* 0.5 BinderHinge3D.ph))
        (let right (== side 1))
        (let p
          (curl_hit
            (.cam a)
            d
            (+
              BinderHinge3D.bt
              (* (Std.Float.from_int (if right (.right lay) (.left lay))) BinderHinge3D.lt))))
        (Geo.v
          (* Ui.pw (/ (if right (.x p) (+ (.x p) BinderHinge3D.pw)) BinderHinge3D.pw))
          0.0
          (* Ui.ph (/ (+ (.z p) hz) BinderHinge3D.ph)))))

    (fn grab
      (doc "Pick up display tile code − 2700 on page slot (side*100 + slot): select it and remember the layout and pointer at the press.")
      ((a A) (slot Int) (side Int) (code Int) (sx Std.Float) (sy Std.Float))
      (returns A) (effects) (errors)
      (do
        (let pt (page_pt a side sx sy))
        (let st (with (.st a) .dsel (- code 2700) .events (+ (.events (.st a)) 1)))
        (with a
          .st st
          .drag code
          .dside (+ (* side 100) slot)
          .dgrab (Disp.encode (Disp.layout (.disp st) (.mons a)))
          .dgx (.x pt)
          .dgy (.z pt)
          .dirty true)))

    (fn move_tile
      (doc "Drag the held display tile: follow the pointer in layout pixels (the matrix keeps the scale it had at the press) and snap it edge to edge.")
      ((a A) (sx Std.Float) (sy Std.Float)) (returns A) (effects) (errors)
      (do
        (let side (/ (.dside a) 100))
        (let pt (page_pt a side sx sy))
        (let outs (Disp.decode (.dgrab a)))
        (let i (- (.drag a) 2700))
        (if (>= i (Std.Array.len outs))
          a
          (do
            (let k (Std.Array.at (Disp.fit outs) 2))
            (let dx (- (.x pt) (.dgx a)))
            (let dy (- (.z pt) (.dgy a)))
            (if (< (+ (Std.Float.abs dx) (Std.Float.abs dy)) 4.0)
              a
              (do
                (let o (Std.Array.at outs i))
                (let p
                  (Disp.snap
                    outs
                    i
                    (+ (.x o) (Disp.round (/ dx k)))
                    (+ (.y o) (Disp.round (/ dy k)))))
                (with a
                  .st (with (.st a)
                    .disp (Disp.encode (Disp.place outs i (Std.Array.at p 0) (Std.Array.at p 1))))
                  .dirty true)))))))

    (fn keep
      (doc "Keep the display settings just applied: stop the countdown.")
      ((a A)) (returns A) (effects) (errors)
      (with a .dprev "" .ddead 0.0 .dsec 0 .dirty true))

    (fn revert
      (doc "Put the displays back as they were before the change; kami applies that without asking again.")
      ((a A)) (returns A) (effects) (errors)
      (if (== (.dprev a) "")
        a
        (with a
          .st (with (.st a) .disp (.dprev a) .events (+ (.events (.st a)) 1))
          .dprev ""
          .ddead (if (== (.dprev a) (.disp (.sent a))) 0.0 -1.0)
          .dsec 0
          .dirty true)))

    (fn watch
      (doc "Just saved: if the displays changed (and kami is on to apply them), ask to keep them, reverting in 12 s unless kept; a revert itself is not asked about.")
      ((a A) (old String)) (returns A) (effects) (errors)
      (if (|| (== old (.disp (.st a))) (Std.Bool.not (.kami (.st a))))
        a
        (if (< (.ddead a) 0.0)
          (with a .ddead 0.0)
          (with a
            .dprev (if (== (.dprev a) "") old (.dprev a))
            .ddead (+ (.time a) 12.0)
            .dsec 12
            .dirty true))))

    (fn tick
      (doc "Run the keep-or-revert countdown: repaint as each second passes, revert when it runs out.")
      ((a A)) (returns A) (effects) (errors)
      (if (|| (== (.dprev a) "") (<= (.ddead a) 0.0))
        a
        (if (>= (.time a) (.ddead a))
          (revert a)
          (do
            (let s (+ (Std.Float.whole_to_int (Std.Float.floored (- (.ddead a) (.time a)))) 1))
            (if (== s (.dsec a)) a (with a .dsec s .dirty true))))))

    (fn tab_hit
      (doc "Chapter (1–6) whose fore-edge tab is under the pointer ray d, or 0.")
      ((cam Geo.Cam) (d Geo.V3) (lay BinderHinge3D.Layout)) (returns Int) (effects) (errors)
      (do
        (let (mut r) 0)
        (let (mut c) 1)
        (while (<= c 6)
          (do
            (let p (BinderHinge3D.tab_at lay c))
            (if (== (.x p) 0.0)
              ()
              (do
                (let h (Geo.hit_plane_y cam d (+ (.y p) 0.0008)))
                (let e (+ BinderHinge3D.pw (* (.z p) BinderHinge3D.fan)))
                (let ax (* (.x p) (.x h)))
                (let za (BinderHinge3D.tab_z0 c))
                (if (&&
                    (&& (>= ax (- e 0.004)) (<= ax (+ e BinderHinge3D.tab_w)))
                    (&& (>= (.z h) za) (<= (.z h) (+ za 0.17))))
                  (set r c)
                  ())))
            (set c (+ c 1))))
        r)))

  (module Origami
    (doc "Entry: load the fonts, discover plugins, then open the book in a window or render test shots offscreen.")
    (fn fonts
      (doc "The four faces the book is set in.")
      ()
      (returns (Std.Array Std.Font))
      (effects Std.Files.Read.Service)
      (errors
        (:font.invalid String)
        :fs.not_found
        :fs.permission_denied
        :fs.is_directory
        :fs.escapes_root
        (:fs.io String))
      [
        (Sys.font "/usr/share/fonts/noto/NotoSerif-Medium.ttf")
        (Sys.font "/usr/share/fonts/noto/NotoSerifDisplay-Italic.ttf")
        (Sys.font "/usr/share/fonts/noto/NotoSansMono-Medium.ttf")
        (Sys.font "/usr/share/fonts/noto/NotoSerif-Bold.ttf")
      ])

    (fn shot
      (doc "Pose the book, draw one frame offscreen, save it.")
      ((a Book.A) (dir String) (name String) (t Int) (leaf Int) (p Std.Float) (stock Int))
      (returns Book.A)
      (effects Std.Gpu.Service Std.Files.Read.Service Std.Files.Write.Service Std.Net.Unix.Service)
      (errors (:gpu_error String) :surface_lost)
      (do
        (let posed
          (with a
            .t t
            .leaf leaf
            .p p
            .dir 1
            .goal (if (>= leaf 0) (+ t 1) t)
            .st (with (.st a) .stock stock)
            .dirty true))
        (let drawn (Book.frame posed 0.0 1600 1000))
        (Std.Gpu.save_png (.s (.g drawn)) (Std.String.join [dir "/" name ".png"] (~sep "")))
        drawn))

    (fn shots
      (doc "Render the test poses to dir.")
      ((dir String) (fs (Std.Array Std.Font)) (found (Std.Array String)) (runtime String))
      (returns Unit)
      (effects Std.Gpu.Service Std.Files.Read.Service Std.Files.Write.Service Std.Net.Unix.Service)
      (errors
        (:unavailable String)
        (:gpu_error String)
        (:shader_compile String)
        (:font.invalid String)
        :surface_lost)
      (do
        (let s (Std.Gpu.open_offscreen 1600 1000 Std.Window.SurfaceFormat.Rgba8UnormSrgb))
        (let a0 (Book.init s fs found runtime ""))
        (let a1 (shot a0 dir "01-closed" 0 -1 0.0 0))
        (let a2 (shot a1 dir "02-cover-opening" 0 0 0.45 0))
        (let a2b (shot a2 dir "02b-cover-late-dark" 0 0 0.8 2))
        (let a3 (shot (with a2b .st Kami.initial) dir "03-contents" 1 -1 0.0 0))
        (let a4 (shot a3 dir "04-turn-early" 2 2 0.3 0))
        (let a5 (shot a4 dir "05-turn-late" 2 2 0.7 0))
        (let a6 (shot a5 dir "06-chapter-two" 3 -1 0.0 1))
        (let a7 (shot a6 dir "07-sumi" 4 -1 0.0 2))
        (let a8 (shot a7 dir "08-aizome" 6 -1 0.0 3))
        (let a9 (shot a8 dir "09-colophon" 7 -1 0.0 0))
        (let a10 (click_shot a9 dir "10-click-try-aizome" 4 695.0 640.0))
        (let a11 (click_shot (with a10 .st Kami.initial) dir "11-slider-outer-gap" 2 1060.0 572.0))
        (let _sp (spreads (with a11 .st Kami.initial .inside false) dir "s" 0))
        (let _sd (spreads (with a11 .st Kami.initial .inside false) dir "d" 2))
        (let _au (audit (with a11 .st Kami.initial .inside false) dir))
        (Std.Gpu.close s)))

    (fn on_key
      (doc "Keyboard: arrows/space turn, Home/End jump, Esc or q quits.")
      ((a Book.A) (k Std.Window.Key)) (returns (Std.Window.Step Book.A)) (effects) (errors)
      (do
        (let next
          (Std.Window.Step .state (Book.go a (+ (.goal a) 1)) .control Std.Window.Control.Continue))
        (let prev
          (Std.Window.Step .state (Book.go a (- (.goal a) 1)) .control Std.Window.Control.Continue))
        (let stay (Std.Window.Step .state a .control Std.Window.Control.Continue))
        (match k
          (Std.Window.Key.Right next)
          (Std.Window.Key.PageDown next)
          (Std.Window.Key.Space next)
          (Std.Window.Key.Down next)
          (Std.Window.Key.Left prev)
          (Std.Window.Key.PageUp prev)
          (Std.Window.Key.Backspace prev)
          (Std.Window.Key.Up prev)
          (Std.Window.Key.Home
            (Std.Window.Step .state (Book.go a 0) .control Std.Window.Control.Continue))
          (Std.Window.Key.End
            (Std.Window.Step .state (Book.go a 7) .control Std.Window.Control.Continue))
          (Std.Window.Key.Escape (Std.Window.Step .state a .control Std.Window.Control.Exit))
          ((Std.Window.Key.Char c)
            (if (== (Std.Char.code c) 113)
              (Std.Window.Step .state a .control Std.Window.Control.Exit)
              stay))
          (_ stay))))

    (fn window
      (doc "Open the book in a native window.")
      ((fs (Std.Array Std.Font))
        (found (Std.Array String))
        (runtime String)
        (hypr String)
        (st0 Kami.State)
        (keys0 (Std.Array String))
        (mons0 (Std.Array Disp.Mon)))
      (returns Unit)
      (effects Std.Gpu.Service Std.Files.Read.Service Std.Files.Write.Service Std.Net.Unix.Service)
      (errors
        (:unavailable String)
        (:window.events String)
        (:gpu_error String)
        (:shader_compile String)
        (:font.invalid String)
        :surface_lost)
      (Std.Gpu.run_window
        (Std.Window.Config
          .title "Origami — The Book of Aesthetics"
          .width 1600
          .height 1000
          .vsync true
          .format Std.Window.SurfaceFormat.Rgba8UnormSrgb)
        (fn ((s Std.Gpu.Surface))
          (with (Book.init s fs found runtime hypr)
            .st (Disp.adopt st0 mons0)
            .sent (Disp.adopt st0 mons0)
            .keys keys0
            .mons mons0
            .bat (Sys.battery)))
        (fn ((a Book.A) (_s Std.Gpu.Surface) (ev Std.Window.Event) (_m Std.Time.Mark))
          (match ev
            ((Std.Window.Event.Frame .dt dt .width w .height h ..)
              (Std.Window.Step .state (Book.frame a dt w h) .control Std.Window.Control.Continue))
            ((Std.Window.Event.Pointer .phase ph .x x .y y .button b ..)
              (do
                (let a2 (Book.pointer a ph x y b))
                (Std.Window.Step
                  .state a2
                  .control (if (.quit a2) Std.Window.Control.Exit Std.Window.Control.Continue))))
            ((Std.Window.Event.Key .key k .phase kp ..)
              (if (matches kp Std.Window.KeyPhase.Up)
                (Std.Window.Step .state a .control Std.Window.Control.Continue)
                (on_key a k)))
            (Std.Window.Event.CloseRequested
              (Std.Window.Step .state a .control Std.Window.Control.Exit))
            (_ (Std.Window.Step .state a .control Std.Window.Control.Continue))))))

    (fn run
      (doc "Load assets and dispatch on the command line.")
      ((args (Std.Array String)))
      (returns Unit)
      (effects
        Std.Gpu.Service
        Std.Files.Read.Service
        Std.Files.Write.Service
        Std.Env.Service
        Std.Net.Unix.Service)
      (errors
        (:unavailable String)
        (:window.events String)
        (:gpu_error String)
        (:shader_compile String)
        (:font.invalid String)
        :surface_lost
        :fs.not_found
        :fs.permission_denied
        :fs.is_directory
        :fs.escapes_root
        (:fs.io String))
      (do
        (let fs (fonts))
        (let found (Sys.plugins (Sys.env "HOME" "/root")))
        (if (&&
            (>= (Std.Array.len args) 2)
            (|| (== (Std.Array.at args 0) "--shot") (== (Std.Array.at args 0) "--flip")))
          (if (== (Std.Array.at args 0) "--flip")
            (flip (Std.Array.at args 1) fs found (Sys.env "XDG_RUNTIME_DIR" "/tmp"))
            (shots (Std.Array.at args 1) fs found (Sys.env "XDG_RUNTIME_DIR" "/tmp")))
          (window
            fs
            found
            (Sys.env "XDG_RUNTIME_DIR" "/tmp")
            (Sys.hypr_socket)
            (Sys.load_state (Sys.env "XDG_RUNTIME_DIR" "/tmp"))
            (Hypr.binds (Sys.hypr_socket))
            (Disp.parse (Hypr.read_all (Sys.hypr_socket) "monitors"))))))

    (fn click_shot
      (doc "Pose spread t, click at window pixel (x, y), draw and save: proves 3D picking reaches the page controls.")
      ((a Book.A) (dir String) (name String) (t Int) (x Std.Float) (y Std.Float))
      (returns Book.A)
      (effects Std.Gpu.Service Std.Files.Read.Service Std.Files.Write.Service Std.Net.Unix.Service)
      (errors (:gpu_error String) :surface_lost)
      (do
        (let posed
          (Book.frame
            (with a .t t .leaf -1 .p 0.0 .goal t .st Kami.initial .dirty true)
            0.0
            1600
            1000))
        (let clicked (with (Book.click posed x y) .mx x .my y .inside true))
        (let drawn (Book.frame clicked 0.0 1600 1000))
        (Std.Gpu.save_png (.s (.g drawn)) (Std.String.join [dir "/" name ".png"] (~sep "")))
        drawn))

    (fn spreads
      (doc "Render every open spread (t = 1..7) flat on one paper stock, as TAG1..TAG7, for checking page layouts.")
      ((a Book.A) (dir String) (tag String) (stock Int))
      (returns Book.A)
      (effects Std.Gpu.Service Std.Files.Read.Service Std.Files.Write.Service Std.Net.Unix.Service)
      (errors (:gpu_error String) :surface_lost)
      (do
        (let (mut b) a)
        (let (mut t) 1)
        (while (< t 8)
          (do
            (set b
              (shot b dir (Std.String.join [tag (Std.Int.to_string t)] (~sep "")) t -1 0.0 stock))
            (set t (+ t 1))))
        b))

    (fn audit
      (doc "Click every control on every open spread through the real 3D path (project its centre to the screen, then Book.click) and check the expected thing happens. Writes DIR/audit.txt and returns the number of failures.")
      ((a Book.A) (dir String))
      (returns Int)
      (effects Std.Gpu.Service Std.Files.Read.Service Std.Files.Write.Service Std.Net.Unix.Service)
      (errors (:gpu_error String) :surface_lost)
      (do
        (let lines (Std.Array.Buf.new))
        (let (mut fails) 0)
        (let (mut total) 0)
        (let (mut b) a)
        (let (mut t) 1)
        (let calm (fn ((s Kami.State)) (Kami.encode (with s .events 0))))
        (set b (shot b dir "a0" 0 -1 0.0 0))
        (let ctop
          (+
            (+ BinderHinge3D.bt (* (Std.Float.from_int BinderHinge3D.leaves) BinderHinge3D.lt))
            BinderHinge3D.bt))
        (let cbz (* 0.5 BinderHinge3D.bh))
        (for (h (Std.Array.at (.hits b) 0))
          (do
            (let cx (+ (.x h) (* 0.5 (.w h))))
            (let cy (+ (.y h) (* 0.5 (.h h))))
            (let wx
              (*
                BinderHinge3D.bw
                (/ (- (/ cx Ui.pw) BinderHinge3D.spine_art) (- 1.0 BinderHinge3D.spine_art))))
            (let wz (- (* BinderHinge3D.bh (/ cy Ui.ph)) cbz))
            (let s
              (Geo.project
                (.cam b)
                (Geo.v wx ctop wz)
                (Std.Float.from_int (.w b))
                (Std.Float.from_int (.h b))))
            (let after (Book.click b (.x s) (.y s)))
            (let code (.action h))
            (let ok
              (if (== code 1100)
                (Std.Bool.not (== (.goal after) (.goal b)))
                (== (calm (.st after)) (calm (.st (Book.act b code))))))
            (set total (+ total 1))
            (if ok () (set fails (+ fails 1)))
            (Std.Array.Buf.push
              lines
              (Std.String.join
                [
                  (if ok "ok " "FAIL ")
                  "cover "
                  (Std.Int.to_string code)
                  " at page ("
                  (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored cx)))
                  ","
                  (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored cy)))
                  ") screen ("
                  (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored (.x s))))
                  ","
                  (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored (.y s))))
                  ")\n"
                ]
                (~sep "")))))
        (while (< t 8)
          (do
            (set b (shot b dir (Std.String.join ["a" (Std.Int.to_string t)] (~sep "")) t -1 0.0 0))
            (let lay (Book.layout b))
            (let (mut c) 1)
            (while (<= c 6)
              (do
                (let tp (BinderHinge3D.tab_at lay c))
                (if (== (.x tp) 0.0)
                  ()
                  (do
                    (let e (+ BinderHinge3D.pw (* (.z tp) BinderHinge3D.fan)))
                    (let tx (* (.x tp) (+ e (* 0.5 BinderHinge3D.tab_w))))
                    (let tz (+ (BinderHinge3D.tab_z0 c) 0.085))
                    (let s
                      (Geo.project
                        (.cam b)
                        (Geo.v tx (+ (.y tp) 0.0008) tz)
                        (Std.Float.from_int (.w b))
                        (Std.Float.from_int (.h b))))
                    (let after (Book.click b (.x s) (.y s)))
                    (let ok (== (.goal after) (+ c 1)))
                    (set total (+ total 1))
                    (if ok () (set fails (+ fails 1)))
                    (Std.Array.Buf.push
                      lines
                      (Std.String.join
                        [
                          (if ok "ok " "FAIL ")
                          "spread "
                          (Std.Int.to_string t)
                          " tab "
                          (Std.Int.to_string c)
                          " screen ("
                          (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored (.x s))))
                          ","
                          (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored (.y s))))
                          ")\n"
                        ]
                        (~sep "")))))
                (set c (+ c 1))))
            (let hz (* 0.5 BinderHinge3D.ph))
            (let (mut side) 0)
            (while (< side 2)
              (do
                (let right (== side 1))
                (let slot (if right (.right_slot lay) (if (> (.left lay) 0) (.left_slot lay) 1)))
                (let yp
                  (+
                    BinderHinge3D.bt
                    (* (Std.Float.from_int (if right (.right lay) (.left lay))) BinderHinge3D.lt)))
                (for (h (Std.Array.at (.hits b) slot))
                  (do
                    (let cx (+ (.x h) (* 0.5 (.w h))))
                    (let cy (+ (.y h) (* 0.5 (.h h))))
                    (let wx
                      (if right
                        (* BinderHinge3D.pw (/ cx Ui.pw))
                        (- (* BinderHinge3D.pw (/ cx Ui.pw)) BinderHinge3D.pw)))
                    (let wz (- (* BinderHinge3D.ph (/ cy Ui.ph)) hz))
                    (let s
                      (Geo.project
                        (.cam b)
                        (Geo.v wx (- yp (BinderHinge3D.sag wx (- yp BinderHinge3D.bt))) wz)
                        (Std.Float.from_int (.w b))
                        (Std.Float.from_int (.h b))))
                    (let after (Book.click b (.x s) (.y s)))
                    (let code (.action h))
                    (let ok
                      (if (&& (>= code 1101) (<= code 1103))
                        (Std.Bool.not (== (.goal after) (.goal b)))
                        (if (&& (>= code 5101) (<= code 5103))
                          (== (.drag after) code)
                          (if (&& (>= code 2700) (<= code 2709))
                            (== (.drag after) code)
                            (== (calm (.st after)) (calm (.st (Book.act b code))))))))
                    (set total (+ total 1))
                    (if ok () (set fails (+ fails 1)))
                    (Std.Array.Buf.push
                      lines
                      (Std.String.join
                        [
                          (if ok "ok   " "FAIL ")
                          "spread "
                          (Std.Int.to_string t)
                          (if right " right " " left  ")
                          (Std.Int.to_string code)
                          " at page ("
                          (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored cx)))
                          ","
                          (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored cy)))
                          ")"
                          " screen ("
                          (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored (.x s))))
                          ","
                          (Std.Int.to_string (Std.Float.whole_to_int (Std.Float.floored (.y s))))
                          ")\n"
                        ]
                        (~sep "")))))
                (set side (+ side 1))))
            (set t (+ t 1))))
        (Std.Array.Buf.push
          lines
          (Std.String.join
            [(Std.Int.to_string fails) " failed of " (Std.Int.to_string total) " controls\n"]
            (~sep "")))
        (match (Std.Files.Write.Service.write_bytes
            (Std.String.join [dir "/audit.txt"] (~sep ""))
            (Std.String.to_bytes (Std.String.join (Std.Array.Buf.freeze lines) (~sep ""))))
          ((error :fs.not_found) ())
          ((error :fs.permission_denied) ())
          ((error :fs.is_directory) ())
          ((error :fs.not_directory) ())
          ((error :fs.escapes_root) ())
          ((error (:fs.io _m)) ())
          (_ ()))
        fails))

    (fn flip
      (doc "Render the book opening and flicking through every spread, one numbered PNG per frame (DIR/f000.png on), for the README GIF.")
      ((dir String) (fs (Std.Array Std.Font)) (found (Std.Array String)) (runtime String))
      (returns Unit)
      (effects Std.Gpu.Service Std.Files.Read.Service Std.Files.Write.Service Std.Net.Unix.Service)
      (errors
        (:unavailable String)
        (:gpu_error String)
        (:shader_compile String)
        (:font.invalid String)
        :surface_lost)
      (do
        (let s (Std.Gpu.open_offscreen 1600 1000 Std.Window.SurfaceFormat.Rgba8UnormSrgb))
        (let (mut b) (with (Book.init s fs found runtime "") .st Kami.initial))
        (let (mut n) 0)
        (let name
          (fn ((i Int))
            (Std.String.join
              ["f" (if (< i 10) "00" (if (< i 100) "0" "")) (Std.Int.to_string i)]
              (~sep ""))))
        (let (mut k) 0)
        (while (< k 8)
          (do (set b (shot b dir (name n) 0 -1 0.0 1)) (set n (+ n 1)) (set k (+ k 1))))
        (set k 0)
        (while (<= k 16)
          (do
            (set b (shot b dir (name n) 0 0 (/ (Std.Float.from_int k) 16.0) 1))
            (set n (+ n 1))
            (set k (+ k 1))))
        (let (mut t) 1)
        (while (< t 7)
          (do
            (set k 0)
            (while (< k 10)
              (do (set b (shot b dir (name n) t -1 0.0 1)) (set n (+ n 1)) (set k (+ k 1))))
            (set k 1)
            (while (< k 14)
              (do
                (set b (shot b dir (name n) t t (/ (Std.Float.from_int k) 14.0) 1))
                (set n (+ n 1))
                (set k (+ k 1))))
            (set t (+ t 1))))
        (set k 0)
        (while (< k 16)
          (do (set b (shot b dir (name n) 7 -1 0.0 1)) (set n (+ n 1)) (set k (+ k 1))))
        (Std.Gpu.close s))))

  (module (foreign "C")
    Surface
    (doc "Bridge to the patched runtime: where the frameless desktop layer accepts pointer input.")
    (link (c_source "apps/book/surface_bridge.c"))
    (fn input
      (doc "Accept pointer input only inside this rect (buffer pixels); everything else passes to the desktop. Returns 1 when applied.")
      ((x Int) (y Int) (w Int) (h Int)) (returns Int) (effects) (errors)
      (foreign "origami_surface_input")))

  (module Hypr
    (doc "Live, non-destructive preview over Hyprland's own IPC socket (no hyprctl, no ~/.config writes). A `hyprctl reload` restores the saved config.")
    (fn send
      (doc "Send one request to Hyprland and wait for its reply, so it is not dropped; failures are ignored.")
      ((sock String) (cmd String)) (returns Unit) (effects Std.Net.Unix.Service) (errors)
      (do (let _r (request sock cmd)) ()))

    (fn sync
      (doc "Action on Hyprland, in RAM only, every book setting that changed since the last sync: gaps, corner radius, workspace layout, snapping, focus-follows-mouse, glass (blur and opacity), reduced motion (animations), the worn stock's border colours, and each display whose mode, position, scale or rotation changed (hl.monitor). hyprctl reload restores the config values.")
      ((sock String) (was Kami.State) (now Kami.State))
      (returns Unit) (effects Std.Net.Unix.Service) (errors)
      (do
        (if (== (.gaps_out was) (.gaps_out now))
          ()
          (option sock "general" "gaps_out" (.gaps_out now)))
        (if (== (.gaps_in was) (.gaps_in now)) () (option sock "general" "gaps_in" (.gaps_in now)))
        (if (== (.radius was) (.radius now)) () (option sock "decoration" "rounding" (.radius now)))
        (if (== (.tiling was) (.tiling now))
          ()
          (do
            (let id (workspace sock))
            (if (== id "")
              ()
              (lua
                sock
                (Std.String.join
                  [
                    "o.workspace_mode({ workspace = \""
                    id
                    "\", mode = \""
                    (match (.tiling now)
                      (0 "dwindle")
                      (1 "scrolling")
                      (_ "floating"))
                    "\" })"
                  ]
                  (~sep ""))))))
        (if (== (.snap was) (.snap now))
          ()
          (lua
            sock
            (if (== (.snap now) 3)
              "hl.config({ general = { snap = { enabled = false } } })"
              "hl.config({ general = { snap = { enabled = true } } })")))
        (if (== (.ffm was) (.ffm now)) () (option sock "input" "follow_mouse" (if (.ffm now) 1 0)))
        (if (== (.glass was) (.glass now))
          ()
          (lua
            sock
            (match (.glass now)
              (0
                "hl.config({ decoration = { blur = { enabled = false }, active_opacity = 1.0, inactive_opacity = 1.0 } })")
              (1
                "hl.config({ decoration = { blur = { enabled = true }, active_opacity = 1.0, inactive_opacity = 0.92 } })")
              (_
                "hl.config({ decoration = { blur = { enabled = true }, active_opacity = 0.9, inactive_opacity = 0.82 } })"))))
        (if (== (.reduced was) (.reduced now))
          ()
          (lua
            sock
            (if (.reduced now)
              "hl.config({ animations = { enabled = false } })"
              "hl.config({ animations = { enabled = true } })")))
        (if (== (.stock was) (.stock now))
          ()
          (do
            (let p (Theme.stock (.stock now)))
            (lua
              sock
              (Std.String.join
                [
                  "hl.config({ general = { col = { active_border = \""
                  (hex (.red p) 238)
                  "\", inactive_border = \""
                  (hex (.faint p) 170)
                  "\" } } })"
                ]
                (~sep "")))))
        (if (|| (== (.disp was) (.disp now)) (== (.disp now) ""))
          ()
          (do
            (let old (Std.String.split (.disp was) (~on "|")))
            (for (o (Disp.decode (.disp now)))
              (do
                (let e (Disp.entry o))
                (let (mut same) false)
                (for (x old) (if (== x e) (set same true) ()))
                (if (|| same (Std.Bool.not (Disp.safe o))) () (lua sock (Disp.lua o)))))))))

    (fn option
      (doc "Lua `hl.config` for one option, as Omarchy's own scripts send it.")
      ((sock String) (section String) (key String) (v Int))
      (returns Unit) (effects Std.Net.Unix.Service) (errors)
      (send
        sock
        (Std.String.join
          ["eval hl.config({ " section " = { " key " = " (Std.Int.to_string v) " } })"]
          (~sep ""))))

    (fn lua
      (doc "Evaluate one Lua statement in Hyprland, in RAM only.")
      ((sock String) (code String)) (returns Unit) (effects Std.Net.Unix.Service) (errors)
      (send sock (Std.String.join ["eval " code] (~sep ""))))

    (fn workspace
      (doc "The focused workspace's numeric id, or empty (named workspaces report negative ids, which Hyprland would misread).")
      ((sock String)) (returns String) (effects Std.Net.Unix.Service) (errors)
      (do
        (let ws (Std.String.words (request sock "activeworkspace")))
        (let (mut i) 0)
        (let (mut id) "")
        (while (< (+ i 1) (Std.Array.len ws))
          (do
            (if (&& (== id "") (== (Std.Array.at ws i) "ID")) (set id (Std.Array.at ws (+ i 1))) ())
            (set i (+ i 1))))
        (if (Std.String.starts_with id (~prefix "-")) "" id)))

    (fn hex
      (doc "A linear colour as Hyprland's rgba(rrggbbaa), re-encoded to sRGB.")
      ((c Paint.Rgba) (alpha Int)) (returns String) (effects) (errors)
      (do
        (let digits ["0" "1" "2" "3" "4" "5" "6" "7" "8" "9" "a" "b" "c" "d" "e" "f"])
        (let byte
          (fn ((v Int))
            (Std.String.join
              [(Std.Array.at digits (/ v 16)) (Std.Array.at digits (Std.Int.remainder v 16))]
              (~sep ""))))
        (let ch
          (fn ((l Std.Float))
            (do
              (let s (if (<= l 0.0) 0.0 (Std.Float.exp (/ (Std.Float.ln l) 2.2))))
              (let v (Std.Float.whole_to_int (Std.Float.floored (+ (* s 255.0) 0.5))))
              (if (> v 255) 255 (if (< v 0) 0 v)))))
        (Std.String.join
          ["rgba(" (byte (ch (.r c))) (byte (ch (.g c))) (byte (ch (.b c))) (byte alpha) ")"]
          (~sep ""))))

    (fn request
      (doc "Send one request to Hyprland's socket and return the first chunk of its reply (empty on failure).")
      ((sock String) (cmd String)) (returns String) (effects Std.Net.Unix.Service) (errors)
      (if (== sock "")
        ""
        (match (Std.Net.Unix.Service.connect_raw sock)
          ((error (:io _m)) "")
          (st
            (do
              (let (mut tries) 0)
              (let (mut sent) false)
              (while (&& (Std.Bool.not sent) (< tries 200000))
                (do
                  (match (Std.Net.Unix.Service.try_write_raw st (Std.String.to_bytes cmd))
                    ((error :would_block) ())
                    ((error (:io _e)) (set tries 200000))
                    (n (set sent (> n 0))))
                  (set tries (+ tries 1))))
              (let (mut got) false)
              (let (mut out) "")
              (set tries 0)
              (while (&& sent (&& (Std.Bool.not got) (< tries 200000)))
                (do
                  (match (Std.Net.Unix.Service.try_read_raw st 256)
                    ((error :would_block) ())
                    ((error (:io _e)) (set got true))
                    (b
                      (do
                        (set got true)
                        (set out
                          (match (Std.Bytes.to_utf8 b)
                            ((Std.Option.Some s) s)
                            (_ ""))))))
                  (set tries (+ tries 1))))
              (Std.Net.Unix.Service.close_stream_raw st)
              out)))))

    (fn read_all
      (doc "Send one request to Hyprland and return its whole reply (empty on failure).")
      ((sock String) (cmd String)) (returns String) (effects Std.Net.Unix.Service) (errors)
      (if (== sock "")
        ""
        (match (Std.Net.Unix.Service.connect_raw sock)
          ((error (:io _m)) "")
          (st
            (do
              (let (mut tries) 0)
              (let (mut sent) false)
              (while (&& (Std.Bool.not sent) (< tries 200000))
                (do
                  (match (Std.Net.Unix.Service.try_write_raw st (Std.String.to_bytes cmd))
                    ((error :would_block) ())
                    ((error (:io _e)) (set tries 200000))
                    (n (set sent (> n 0))))
                  (set tries (+ tries 1))))
              (let parts (Std.Array.Buf.new))
              (let (mut done) (Std.Bool.not sent))
              (set tries 0)
              (while (&& (Std.Bool.not done) (< tries 2000000))
                (do
                  (match (Std.Net.Unix.Service.try_read_raw st 65536)
                    ((error :would_block) ())
                    ((error (:io _e)) (set done true))
                    (b
                      (if (== (Std.Bytes.len b) 0)
                        (set done true)
                        (Std.Array.Buf.push
                          parts
                          (match (Std.Bytes.to_utf8 b)
                            ((Std.Option.Some s) s)
                            (_ ""))))))
                  (set tries (+ tries 1))))
              (Std.Net.Unix.Service.close_stream_raw st)
              (Std.String.join (Std.Array.Buf.freeze parts) (~sep "")))))))

    (fn binds
      (doc "Real key bindings for the hotkey deck, read from Hyprland: alternating key label and description. Empty when Hyprland is not reachable.")
      ((sock String)) (returns (Std.Array String)) (effects Std.Net.Unix.Service) (errors)
      (do
        (let seen (Std.Array.Buf.new))
        (let (mut md) "")
        (let (mut ky) "")
        (let (mut ds) "")
        (for (raw (Std.String.lines (read_all sock "binds")))
          (do
            (let l (Std.String.trim raw))
            (if (Std.String.starts_with l (~prefix "modmask: "))
              (set md (Std.String.trim_prefix l (~prefix "modmask: ")))
              ())
            (if (Std.String.starts_with l (~prefix "key: "))
              (set ky (Std.String.trim_prefix l (~prefix "key: ")))
              ())
            (if (Std.String.starts_with l (~prefix "description: "))
              (set ds (Std.String.trim_prefix l (~prefix "description: ")))
              ())
            (if (== l "bind") (do (set md "") (set ky "") (set ds "")) ())
            (if (&& (Std.String.starts_with l (~prefix "dispatcher:")) (Std.Bool.not (== ds "")))
              (Std.Array.Buf.push seen (Std.String.join [md " " ky "\t" ds] (~sep "")))
              ())))
        (let all (Std.Array.Buf.freeze seen))
        (let out (Std.Array.Buf.new))
        (for (w
            [
              ["64 RETURN" "SUPER + RETURN"]
              ["72 SPACE" "SUPER + ALT + SPACE"]
              ["64 SPACE" "SUPER + SPACE"]
              ["64 ESCAPE" "SUPER + ESC"]
              ["64 F" "SUPER + F"]
              ["64 T" "SUPER + T"]
              ["64 W" "SUPER + W"]
              ["64 K" "SUPER + K"]
            ])
          (do
            (let pre (Std.String.join [(Std.Array.at w 0) "\t"] (~sep "")))
            (let (mut hit) "")
            (for (e all)
              (if (&& (== hit "") (Std.String.starts_with e (~prefix pre)))
                (set hit (Std.String.trim_prefix e (~prefix pre)))
                ()))
            (if (== hit "")
              ()
              (do (Std.Array.Buf.push out (Std.Array.at w 1)) (Std.Array.Buf.push out hit)))))
        (Std.Array.Buf.freeze out))))

  (module KamiD
    (doc "kami: the small state daemon behind the book. It owns Kami.State, persists it to $XDG_RUNTIME_DIR/kami/state.ship (tmpfs), applies live changes to Hyprland over its IPC socket, and answers on $XDG_RUNTIME_DIR/kami/kami.sock: `get`, `put` + encoded state, `status`. Runs as the systemd user service kami.service.")
    (fn dir
      (doc "kami's runtime directory.")
      () (returns String) (effects Std.Env.Service) (errors)
      (Std.String.join [(Sys.env "XDG_RUNTIME_DIR" "/tmp") "/kami"] (~sep "")))

    (fn apply
      (doc "Apply the saved book settings unless the book has switched kami off: diff state.ship against applied.ship (what kami last actioned), send only the changes to Hyprland, record them, exit. Started by systemd's kami.path when the book saves.")
      ()
      (returns Std.Exit)
      (effects
        Std.Env.Service
        Std.Files.Read.Service
        Std.Files.Write.Service
        Std.Net.Unix.Service
        Std.Console.Service)
      (errors)
      (do
        (let d (dir))
        (let saved (Sys.read_text (Std.String.join [d "/state.ship"] (~sep ""))))
        (if (== saved "")
          (do (Std.Console.Service.print "kami: no saved settings") Std.Exit.Success)
          (do
            (let now (Kami.decode saved))
            (let rec (Sys.read_text (Std.String.join [d "/applied.ship"] (~sep ""))))
            (let was (if (== rec "") Kami.initial (Kami.decode rec)))
            (if (Std.Bool.not (.kami now))
              (do
                (Std.Console.Service.print
                  "kami: switched off in the book; saved settings not applied")
                Std.Exit.Success)
              (if (==
                  (Kami.encode (with was .kami true .events 0 .dsel 0))
                  (Kami.encode (with now .kami true .events 0 .dsel 0)))
                (do (Std.Console.Service.print "kami: settings unchanged") Std.Exit.Success)
                (do
                  (Hypr.sync (Sys.hypr_socket) was now)
                  (match (Std.Files.Write.Service.write_bytes
                      (Std.String.join [d "/applied.ship"] (~sep ""))
                      (Std.String.to_bytes (Kami.encode now)))
                    ((error :fs.not_found) ())
                    ((error :fs.permission_denied) ())
                    ((error :fs.is_directory) ())
                    ((error :fs.not_directory) ())
                    ((error :fs.escapes_root) ())
                    ((error (:fs.io _m)) ())
                    (_ ()))
                  (Std.Console.Service.print "kami: applied saved settings")
                  Std.Exit.Success)))))))

    (fn status
      (doc "What kami last applied, from applied.ship.")
      () (returns String) (effects Std.Env.Service Std.Files.Read.Service) (errors)
      (do
        (let rec (Sys.read_text (Std.String.join [(dir) "/applied.ship"] (~sep ""))))
        (if (== rec "")
          "kami · nothing applied yet"
          (do
            (let s (Kami.decode rec))
            (Std.String.join
              [
                "kami · last applied\n"
                "  stock      "
                (.name (Theme.stock (.stock s)))
                "\n"
                "  layout     "
                (match (.tiling s)
                  (0 "tiling")
                  (1 "scrolling")
                  (_ "floating"))
                "\n"
                "  gaps       out "
                (Std.Int.to_string (.gaps_out s))
                " px · in "
                (Std.Int.to_string (.gaps_in s))
                " px\n"
                "  radius     "
                (Std.Int.to_string (.radius s))
                " px\n"
                "  glass      "
                (match (.glass s)
                  (0 "matte")
                  (1 "frosted")
                  (_ "liquid"))
                "\n"
                "  ffm        "
                (if (.ffm s) "on" "off")
                "\n"
                "  motion     "
                (if (.reduced s) "reduced" "full")
              ]
              (~sep ""))))))

    (fn (program) kami
      (doc "kami: `kami` or `kami apply` applies the book's saved settings once and exits; `kami status` shows what was last applied; `kami get` prints the saved settings; `kami sync` updates the installed app from Origami-Reshipped on GitHub (run hourly by kami-sync.timer).")
      ((args (Std.Array String)))
      (returns Std.Exit)
      (effects
        Std.Env.Service
        Std.Files.Read.Service
        Std.Files.Write.Service
        Std.Net.Unix.Service
        Std.Console.Service
        Std.Process.Service)
      (errors)
      (do
        (let cmd (if (> (Std.Array.len args) 0) (Std.Array.at args 0) "apply"))
        (if (== cmd "apply")
          (apply)
          (if (== cmd "sync")
            (sync)
            (if (== cmd "status")
              (do (Std.Console.Service.print (status)) Std.Exit.Success)
              (if (== cmd "get")
                (do
                  (Std.Console.Service.print
                    (Std.String.trim_end
                      (Sys.read_text (Std.String.join [(dir) "/state.ship"] (~sep "")))))
                  Std.Exit.Success)
                (do
                  (Std.Console.Service.print "usage: kami [apply|status|get|sync]")
                  (Std.Exit.Failure 2))))))))

    (let repo
      (doc "Where kami sync takes Origami from.")
      "https://github.com/ShaddickDev/Origami-Reshipped.git")

    (fn src
      (doc "kami sync's own clone of Origami-Reshipped, apart from any working copy.")
      () (returns String) (effects Std.Env.Service) (errors)
      (Std.String.join [(Sys.env "HOME" "/root") "/.local/share/origami-reshipped/src"] (~sep "")))

    (fn run_in
      (doc "Run prog with args in dir (\"\" for here), output to the journal; its exit code, or -1 when it could not start.")
      ((dir String) (prog String) (args (Std.Array String)))
      (returns Int) (effects Std.Process.Service) (errors)
      (match (Std.Process.run
          (Std.Process.Command
            .program prog
            .args args
            .cwd (if (== dir "") Std.Option.None (Std.Option.Some dir))
            .clear_env false
            .env_set (Std.Array.empty)
            .env_remove (Std.Array.empty)
            .stdin Std.Process.Stdio.Null
            .stdout Std.Process.Stdio.Inherit
            .stderr Std.Process.Stdio.Inherit
            .new_process_group false))
        ((error (:io_error _m)) -1)
        ((error (:not_found _m)) -1)
        ((error (:permission_denied _m)) -1)
        (st
          (match st
            ((Std.Process.ExitStatus.Exited c) c)
            (_ -1)))))

    (fn sync
      (doc "Keep the installed app in step with Origami-Reshipped: clone it the first time, then fetch main; when GitHub has a newer commit, fast-forward, build and install it. A failed build leaves the installed app as it was. Run by kami-sync.timer.")
      ()
      (returns Std.Exit)
      (effects Std.Env.Service Std.Files.Read.Service Std.Process.Service Std.Console.Service)
      (errors)
      (do
        (let d (src))
        (let say (fn ((s String)) (do (Std.Console.Service.print s) Std.Exit.Success)))
        (let install
          (fn ()
            (if (== (run_in d "./install.sh" []) 0)
              (say "kami: synced with Origami-Reshipped and installed it")
              (do
                (Std.Console.Service.print
                  "kami: the new version did not build; the installed app is unchanged")
                (Std.Exit.Failure 1)))))
        (if (== (Sys.read_text (Std.String.join [d "/.git/HEAD"] (~sep ""))) "")
          (if (== (run_in "" "git" ["clone" "--quiet" "--branch" "main" repo d]) 0)
            (install)
            (say "kami: could not clone Origami-Reshipped; will try again later"))
          (if (Std.Bool.not (== (run_in d "git" ["fetch" "--quiet" "origin" "main"]) 0))
            (say "kami: could not reach Origami-Reshipped; will try again later")
            (if (== (run_in d "git" ["merge-base" "--is-ancestor" "origin/main" "HEAD"]) 0)
              (say "kami: Origami is up to date")
              (if (== (run_in d "git" ["merge" "--ff-only" "--quiet" "origin/main"]) 0)
                (install)
                (say "kami: the sync clone has diverged from GitHub; not updating"))))))))

  (module Disp
    (type Out
      (doc "One display as the book arranges it: connector name, mode (w×h at hz), top-left in layout pixels, scale as Hyprland takes it, and rotation in quarter turns (0–3).")
      (record
        (.name String)
        (.w Int)
        (.h Int)
        (.hz String)
        (.x Int)
        (.y Int)
        (.sc String)
        (.tf Int)))

    (type Mon
      (doc "One connected display as Hyprland reports it: how it is set now, and every mode it offers (\"WxH@hz\").")
      (record (.out Out) (.modes (Std.Array String))))

    (let scales
      (doc "The scale steps offered, written as Hyprland takes them; only those that give whole logical pixels are shown for a mode.")
      ["1" "1.25" "1.333333" "1.5" "1.6" "1.666667" "1.75" "2" "2.5" "3"])

    (let scale_labels
      (doc "How each scale step reads on the page.")
      ["1×" "1.25×" "1.33×" "1.5×" "1.6×" "1.67×" "1.75×" "2×" "2.5×" "3×"])

    (fn factor
      (doc "The exact value of scale step i, so thirds stay thirds.")
      ((i Int)) (returns Std.Float) (effects) (errors)
      (match i
        (0 1.0)
        (1 1.25)
        (2 (/ 4.0 3.0))
        (3 1.5)
        (4 1.6)
        (5 (/ 5.0 3.0))
        (6 1.75)
        (7 2.0)
        (8 2.5)
        (_ 3.0)))

    (fn int
      (doc "A whole number from text, 0 when it is not one.")
      ((s String)) (returns Int) (effects) (errors)
      (match (Std.String.to_int (Std.String.trim s))
        ((Std.Option.Some v) v)
        (_ 0)))

    (fn num
      (doc "A plain decimal (\"1.25\", \"143.98\") as a float; 0 when it is not one.")
      ((s String)) (returns Std.Float) (effects) (errors)
      (do
        (let parts (Std.String.split (Std.String.trim s) (~on ".")))
        (let ip (Std.Float.from_int (int (Std.Array.at parts 0))))
        (if (< (Std.Array.len parts) 2)
          ip
          (do
            (let fs (Std.Array.at parts 1))
            (let (mut d) 1.0)
            (let (mut i) 0)
            (while (< i (Std.String.byte_len fs)) (do (set d (* d 10.0)) (set i (+ i 1))))
            (+ ip (/ (Std.Float.from_int (int fs)) d))))))

    (fn round
      (doc "Nearest whole number.")
      ((f Std.Float)) (returns Int) (effects) (errors)
      (Std.Float.whole_to_int (Std.Float.floored (+ f 0.5))))

    (fn step_of
      (doc "Which scale step a scale is, or -1 when it is none of them.")
      ((sc String)) (returns Int) (effects) (errors)
      (do
        (let f (num sc))
        (let (mut r) -1)
        (let (mut i) 0)
        (while (< i (Std.Array.len scales))
          (do
            (if (&& (< r 0) (< (Std.Float.abs (- f (factor i))) 0.01)) (set r i) ())
            (set i (+ i 1))))
        r))

    (fn whole
      (doc "Whether scale step i turns a w×h mode into whole logical pixels, as Hyprland requires.")
      ((w Int) (h Int) (i Int)) (returns Bool) (effects) (errors)
      (do
        (let f (factor i))
        (let lw (/ (Std.Float.from_int w) f))
        (let lh (/ (Std.Float.from_int h) f))
        (&&
          (< (Std.Float.abs (- lw (Std.Float.from_int (round lw)))) 0.01)
          (< (Std.Float.abs (- lh (Std.Float.from_int (round lh)))) 0.01))))

    (fn size
      (doc "How much of the layout a display covers, [w h] in layout pixels: its mode over its scale, turned on its side for 90° and 270°.")
      ((o Out)) (returns (Std.Array Int)) (effects) (errors)
      (do
        (let f (num (.sc o)))
        (let k (if (> f 0.0) f 1.0))
        (let lw (round (/ (Std.Float.from_int (.w o)) k)))
        (let lh (round (/ (Std.Float.from_int (.h o)) k)))
        (if (== (- (.tf o) (* (/ (.tf o) 2) 2)) 1) [lh lw] [lw lh])))

    (fn hz2
      (doc "A refresh rate written with two decimals, as the mode list writes it (\"143.98000\" → \"143.98\").")
      ((s String)) (returns String) (effects) (errors)
      (do
        (let v (round (* (num (Std.String.trim_suffix (Std.String.trim s) (~suffix "Hz"))) 100.0)))
        (let fp (- v (* (/ v 100) 100)))
        (Std.String.join
          [(Std.Int.to_string (/ v 100)) "." (if (< fp 10) "0" "") (Std.Int.to_string fp)]
          (~sep ""))))

    (fn parse
      (doc "The enabled displays in hyprctl's `monitors` text, in order.")
      ((text String)) (returns (Std.Array Mon)) (effects) (errors)
      (do
        (let out (Std.Array.Buf.new))
        (let blank (Out .name "" .w 0 .h 0 .hz "60" .x 0 .y 0 .sc "1" .tf 0))
        (let (mut cur) blank)
        (let (mut modes) [])
        (let (mut live) false)
        (for (raw (Std.String.lines text))
          (do
            (let l (Std.String.trim raw))
            (let ws (Std.String.words l))
            (let n (Std.Array.len ws))
            (if (&& (Std.String.starts_with l (~prefix "Monitor ")) (>= n 2))
              (do
                (if live (Std.Array.Buf.push out (Mon .out cur .modes modes)) ())
                (set cur (with blank .name (Std.Array.at ws 1)))
                (set modes [])
                (set live true))
              (if (&& (== n 3) (&& (== (Std.Array.at ws 1) "at") (== (.w cur) 0)))
                (do
                  (let m (Std.String.split (Std.Array.at ws 0) (~on "@")))
                  (let wh (Std.String.split (Std.Array.at m 0) (~on "x")))
                  (let xy (Std.String.split (Std.Array.at ws 2) (~on "x")))
                  (if (&&
                      (== (Std.Array.len m) 2)
                      (&& (== (Std.Array.len wh) 2) (== (Std.Array.len xy) 2)))
                    (set cur
                      (with cur
                        .w (int (Std.Array.at wh 0))
                        .h (int (Std.Array.at wh 1))
                        .hz (hz2 (Std.Array.at m 1))
                        .x (int (Std.Array.at xy 0))
                        .y (int (Std.Array.at xy 1))))
                    ()))
                (if (&& (Std.String.starts_with l (~prefix "scale:")) (== n 2))
                  (set cur
                    (with cur
                      .sc (do
                        (let i (step_of (Std.Array.at ws 1)))
                        (if (< i 0) (Std.Array.at ws 1) (Std.Array.at scales i)))))
                  (if (&& (Std.String.starts_with l (~prefix "transform:")) (== n 2))
                    (set cur (with cur .tf (int (Std.Array.at ws 1))))
                    (if (== l "disabled: true")
                      (set live false)
                      (if (Std.String.starts_with l (~prefix "availableModes:"))
                        (do
                          (let mb (Std.Array.Buf.new))
                          (let (mut i) 1)
                          (while (< i n)
                            (do
                              (Std.Array.Buf.push
                                mb
                                (Std.String.trim_suffix (Std.Array.at ws i) (~suffix "Hz")))
                              (set i (+ i 1))))
                          (set modes (Std.Array.Buf.freeze mb)))
                        ()))))))))
        (if live (Std.Array.Buf.push out (Mon .out cur .modes modes)) ())
        (Std.Array.Buf.freeze out)))

    (fn entry
      (doc "One display in the layout spec: name,WxH@hz,XxY,scale,rotation.")
      ((o Out)) (returns String) (effects) (errors)
      (Std.String.join
        [
          (.name o)
          ","
          (Std.Int.to_string (.w o))
          "x"
          (Std.Int.to_string (.h o))
          "@"
          (.hz o)
          ","
          (Std.Int.to_string (.x o))
          "x"
          (Std.Int.to_string (.y o))
          ","
          (.sc o)
          ","
          (Std.Int.to_string (.tf o))
        ]
        (~sep "")))

    (fn encode
      (doc "The layout spec kami carries: every display's entry joined with |, no spaces or parentheses, so it is one word in state.ship.")
      ((outs (Std.Array Out))) (returns String) (effects) (errors)
      (do
        (let b (Std.Array.Buf.new))
        (for (o outs) (Std.Array.Buf.push b (entry o)))
        (Std.String.join (Std.Array.Buf.freeze b) (~sep "|"))))

    (fn decode
      (doc "Read a layout spec back; malformed entries are dropped.")
      ((spec String)) (returns (Std.Array Out)) (effects) (errors)
      (do
        (let b (Std.Array.Buf.new))
        (if (== spec "")
          ()
          (for (e (Std.String.split spec (~on "|")))
            (do
              (let f (Std.String.split e (~on ",")))
              (if (== (Std.Array.len f) 5)
                (do
                  (let m (Std.String.split (Std.Array.at f 1) (~on "@")))
                  (let wh (Std.String.split (Std.Array.at m 0) (~on "x")))
                  (let xy (Std.String.split (Std.Array.at f 2) (~on "x")))
                  (if (&&
                      (== (Std.Array.len m) 2)
                      (&& (== (Std.Array.len wh) 2) (== (Std.Array.len xy) 2)))
                    (Std.Array.Buf.push
                      b
                      (Out
                        .name (Std.Array.at f 0)
                        .w (int (Std.Array.at wh 0))
                        .h (int (Std.Array.at wh 1))
                        .hz (Std.Array.at m 1)
                        .x (int (Std.Array.at xy 0))
                        .y (int (Std.Array.at xy 1))
                        .sc (Std.Array.at f 3)
                        .tf (int (Std.Array.at f 4))))
                    ()))
                ()))))
        (Std.Array.Buf.freeze b)))

    (fn layout
      (doc "The arrangement the book shows: the saved spec, or the displays as Hyprland has them when nothing is saved.")
      ((spec String) (mons (Std.Array Mon))) (returns (Std.Array Out)) (effects) (errors)
      (if (== spec "")
        (do
          (let b (Std.Array.Buf.new))
          (for (m mons) (Std.Array.Buf.push b (.out m)))
          (Std.Array.Buf.freeze b))
        (decode spec)))

    (let sample
      (doc "Two displays for offscreen renders, where there is no Hyprland to ask.")
      [
        (Mon
          .out (Out .name "DP-1" .w 2560 .h 1440 .hz "143.97" .x 0 .y 0 .sc "1.25" .tf 0)
          .modes ["2560x1440@143.97" "2560x1440@120.00" "2560x1440@59.95" "1920x1080@143.97"
            "1920x1080@60.00" "1280x720@60.00"])
        (Mon
          .out (Out .name "HDMI-A-1" .w 1920 .h 1080 .hz "60.00" .x 2048 .y 72 .sc "1" .tf 0)
          .modes ["1920x1080@60.00" "1920x1080@50.00" "1680x1050@59.95" "1280x1024@60.02"
            "1280x720@60.00"])
      ])

    (fn modes_of
      (doc "The modes Hyprland offers the display called name.")
      ((mons (Std.Array Mon)) (name String)) (returns (Std.Array String)) (effects) (errors)
      (do (let (mut r) []) (for (m mons) (if (== (.name (.out m)) name) (set r (.modes m)) ())) r))

    (fn resolutions
      (doc "The distinct resolutions in a mode list, in Hyprland's order (preferred first), at most six.")
      ((modes (Std.Array String))) (returns (Std.Array String)) (effects) (errors)
      (do
        (let b (Std.Array.Buf.new))
        (let (mut seen) [])
        (for (m modes)
          (do
            (let r (Std.Array.at (Std.String.split m (~on "@")) 0))
            (let (mut dup) false)
            (for (s seen) (if (== s r) (set dup true) ()))
            (if (|| dup (>= (Std.Array.len seen) 6))
              ()
              (do (Std.Array.Buf.push b r) (set seen (Std.Array.Buf.freeze b))))))
        seen))

    (fn rates
      (doc "The refresh rates offered at one resolution, exact as Hyprland writes them, one per whole hertz, fastest first.")
      ((modes (Std.Array String)) (res String)) (returns (Std.Array String)) (effects) (errors)
      (do
        (let all (Std.Array.Buf.new))
        (for (m modes)
          (do
            (let p (Std.String.split m (~on "@")))
            (if (&& (== (Std.Array.len p) 2) (== (Std.Array.at p 0) res))
              (Std.Array.Buf.push all (Std.Array.at p 1))
              ())))
        (let hs (Std.Array.Buf.freeze all))
        (let out (Std.Array.Buf.new))
        (let (mut taken) [])
        (let (mut k) 0)
        (while (< k 6)
          (do
            (let (mut best) "")
            (let (mut bv) -1)
            (for (h hs)
              (do
                (let v (round (num h)))
                (let (mut dup) false)
                (for (t taken) (if (== (round (num t)) v) (set dup true) ()))
                (if (&& (Std.Bool.not dup) (> v bv)) (do (set bv v) (set best h)) ())))
            (if (< bv 0)
              (set k 6)
              (do
                (Std.Array.Buf.push out best)
                (set taken (Std.Array.Buf.freeze out))
                (set k (+ k 1))))))
        taken))

    (fn overlaps
      (doc "Whether a w×h display at (x, y) would cover any display but the i-th.")
      ((outs (Std.Array Out)) (i Int) (x Int) (y Int) (w Int) (h Int))
      (returns Bool) (effects) (errors)
      (do
        (let (mut r) false)
        (let (mut j) 0)
        (for (o outs)
          (do
            (if (== j i)
              ()
              (do
                (let s (size o))
                (if (&&
                    (&& (< x (+ (.x o) (Std.Array.at s 0))) (< (.x o) (+ x w)))
                    (&& (< y (+ (.y o) (Std.Array.at s 1))) (< (.y o) (+ y h))))
                  (set r true)
                  ())))
            (set j (+ j 1))))
        r))

    (fn align
      (doc "v moved onto the nearest mark within reach, else v.")
      ((v Int) (marks (Std.Array Int)) (reach Int)) (returns Int) (effects) (errors)
      (do
        (let (mut best) v)
        (let (mut r) reach)
        (for (m marks)
          (do (let d (if (> v m) (- v m) (- m v))) (if (<= d r) (do (set best m) (set r d)) ())))
        best))

    (fn clampi
      (doc "v held to lo..hi.")
      ((v Int) (lo Int) (hi Int)) (returns Int) (effects) (errors)
      (if (< v lo) lo (if (> v hi) hi v)))

    (fn snap
      (doc "Where display i lands when dropped near (ax, ay): touching a side of another display, slid along it, edges lining up when they come close, never covering one; the nearest such spot wins. Alone it sits at the origin. Returns [x y].")
      ((outs (Std.Array Out)) (i Int) (ax Int) (ay Int))
      (returns (Std.Array Int)) (effects) (errors)
      (do
        (let me (Std.Array.at outs i))
        (let sz (size me))
        (let w (Std.Array.at sz 0))
        (let h (Std.Array.at sz 1))
        (let rx (if (> (/ w 12) 16) (/ w 12) 16))
        (let ry (if (> (/ h 12) 16) (/ h 12) 16))
        (let (mut bx) (.x me))
        (let (mut by) (.y me))
        (let (mut best) -1)
        (let (mut any) false)
        (let (mut j) 0)
        (for (o outs)
          (do
            (if (== j i)
              ()
              (do
                (set any true)
                (let os (size o))
                (let ox (.x o))
                (let oy (.y o))
                (let ow (Std.Array.at os 0))
                (let oh (Std.Array.at os 1))
                (let sy
                  (align
                    (clampi ay (+ (- oy h) 1) (- (+ oy oh) 1))
                    [oy (- (+ oy oh) h) (+ oy (/ (- oh h) 2))]
                    ry))
                (let sx
                  (align
                    (clampi ax (+ (- ox w) 1) (- (+ ox ow) 1))
                    [ox (- (+ ox ow) w) (+ ox (/ (- ow w) 2))]
                    rx))
                (for (p [[(+ ox ow) sy] [(- ox w) sy] [sx (+ oy oh)] [sx (- oy h)]])
                  (do
                    (let px (Std.Array.at p 0))
                    (let py (Std.Array.at p 1))
                    (if (overlaps outs i px py w h)
                      ()
                      (do
                        (let dx (- px ax))
                        (let dy (- py ay))
                        (let d (+ (* dx dx) (* dy dy)))
                        (if (|| (< best 0) (< d best))
                          (do (set best d) (set bx px) (set by py))
                          ())))))))
            (set j (+ j 1))))
        (if any [bx by] [0 0])))

    (fn place
      (doc "Move display i to (x, y), then shift the whole layout so it starts at the origin, as Hyprland expects.")
      ((outs (Std.Array Out)) (i Int) (x Int) (y Int)) (returns (Std.Array Out)) (effects) (errors)
      (do
        (let b (Std.Array.Buf.new))
        (let (mut j) 0)
        (for (o outs)
          (do (Std.Array.Buf.push b (if (== j i) (with o .x x .y y) o)) (set j (+ j 1))))
        (let moved (Std.Array.Buf.freeze b))
        (let (mut mx) 1000000)
        (let (mut my) 1000000)
        (for (o moved)
          (do (if (< (.x o) mx) (set mx (.x o)) ()) (if (< (.y o) my) (set my (.y o)) ())))
        (let c (Std.Array.Buf.new))
        (for (o moved) (Std.Array.Buf.push c (with o .x (- (.x o) mx) .y (- (.y o) my))))
        (Std.Array.Buf.freeze c)))

    (fn resnap
      (doc "Display i changed size: put it back against its neighbours from where it was.")
      ((outs (Std.Array Out)) (i Int)) (returns (Std.Array Out)) (effects) (errors)
      (do
        (let o (Std.Array.at outs i))
        (let p (snap outs i (.x o) (.y o)))
        (place outs i (Std.Array.at p 0) (Std.Array.at p 1))))

    (fn change
      (doc "Replace display i with o, then resnap it.")
      ((outs (Std.Array Out)) (i Int) (o Out)) (returns (Std.Array Out)) (effects) (errors)
      (do
        (let b (Std.Array.Buf.new))
        (let (mut j) 0)
        (for (x outs) (do (Std.Array.Buf.push b (if (== j i) o x)) (set j (+ j 1))))
        (resnap (Std.Array.Buf.freeze b) i)))

    (fn act
      (doc "A display action on the state: 2700+i select display i, 2800+i its i-th resolution (fastest rate, scale kept when it stays whole), 2900+i its i-th refresh rate, 3000+i scale step i, 3100+i rotation i quarter turns. A changed display is snapped back against its neighbours.")
      ((st Kami.State) (mons (Std.Array Mon)) (code Int)) (returns Kami.State) (effects) (errors)
      (do
        (let outs (layout (.disp st) mons))
        (let n (Std.Array.len outs))
        (let g (/ code 100))
        (let k (- code (* g 100)))
        (if (== n 0)
          st
          (if (== g 27)
            (with st .dsel (clampi k 0 (- n 1)) .events (+ (.events st) 1))
            (do
              (let i (clampi (.dsel st) 0 (- n 1)))
              (let o (Std.Array.at outs i))
              (let modes (modes_of mons (.name o)))
              (let o2
                (match g
                  (28
                    (do
                      (let rs (resolutions modes))
                      (if (>= k (Std.Array.len rs))
                        o
                        (do
                          (let r (Std.Array.at rs k))
                          (let wh (Std.String.split r (~on "x")))
                          (let w (int (Std.Array.at wh 0)))
                          (let h (int (Std.Array.at wh 1)))
                          (let hs (rates modes r))
                          (let si (step_of (.sc o)))
                          (with o
                            .w w
                            .h h
                            .hz (if (> (Std.Array.len hs) 0) (Std.Array.at hs 0) (.hz o))
                            .sc (if (&& (>= si 0) (whole w h si)) (.sc o) "1"))))))
                  (29
                    (do
                      (let hs
                        (rates
                          modes
                          (Std.String.join
                            [(Std.Int.to_string (.w o)) "x" (Std.Int.to_string (.h o))]
                            (~sep ""))))
                      (if (>= k (Std.Array.len hs)) o (with o .hz (Std.Array.at hs k)))))
                  (30
                    (if (&& (< k (Std.Array.len scales)) (whole (.w o) (.h o) k))
                      (with o .sc (Std.Array.at scales k))
                      o))
                  (31 (with o .tf (clampi k 0 3)))
                  (_ o)))
              (with st .disp (encode (change outs i o2)) .events (+ (.events st) 1)))))))

    (fn lua
      (doc "The Lua that sets one display in Hyprland, in RAM only (the same hl.monitor Omarchy's scaling command sends).")
      ((o Out)) (returns String) (effects) (errors)
      (Std.String.join
        [
          "hl.monitor({ output = \""
          (.name o)
          "\", mode = \""
          (Std.Int.to_string (.w o))
          "x"
          (Std.Int.to_string (.h o))
          "@"
          (.hz o)
          "\", position = \""
          (Std.Int.to_string (.x o))
          "x"
          (Std.Int.to_string (.y o))
          "\", scale = "
          (.sc o)
          ", transform = "
          (Std.Int.to_string (.tf o))
          " })"
        ]
        (~sep "")))

    (fn safe
      (doc "Whether a display's fields are plain enough to write into Lua: a connector name of letters, digits, - and _, and numeric rate and scale.")
      ((o Out)) (returns Bool) (effects) (errors)
      (do
        (let name_ok
          (fn ((ch Std.Char))
            (||
              (Std.Char.is_ascii_alphanumeric ch)
              (|| (== (Std.Char.code ch) 45) (== (Std.Char.code ch) 95)))))
        (let num_ok
          (fn ((ch Std.Char)) (|| (Std.Char.is_ascii_digit ch) (== (Std.Char.code ch) 46))))
        (&&
          (&& (> (Std.String.byte_len (.name o)) 0) (Std.String.all_chars (.name o) (~f name_ok)))
          (&&
            (&& (> (Std.String.byte_len (.hz o)) 0) (Std.String.all_chars (.hz o) (~f num_ok)))
            (&& (> (Std.String.byte_len (.sc o)) 0) (Std.String.all_chars (.sc o) (~f num_ok)))))))

    (test "displays parse, scale to whole pixels and snap edge to edge"
      (do
        (let ms
          (parse
            "Monitor DP-2 (ID 0):\n\t1920x1080@143.98000 at 0x180\n\tscale: 1\n\ttransform: 0\n\tdisabled: false\n\tavailableModes: 1920x1080@60.00Hz 1920x1080@143.98Hz 1920x1080@119.98Hz 1680x1050@59.95Hz\nMonitor DP-4 (ID 1):\n\t2560x1440@279.96100 at 1920x0\n\tscale: 1.25\n\ttransform: 1\n\tavailableModes: 2560x1440@279.96Hz\n"))
        (#expect (== (Std.Array.len ms) 2))
        (let a (.out (Std.Array.at ms 0)))
        (let b (.out (Std.Array.at ms 1)))
        (#expect (== (entry a) "DP-2,1920x1080@143.98,0x180,1,0"))
        (#expect (== (entry b) "DP-4,2560x1440@279.96,1920x0,1.25,1"))
        (#expect (== (Std.Array.at (size b) 0) 1152))
        (#expect (== (encode (decode (encode [a b]))) (encode [a b])))
        (#expect (== (Std.Array.len (rates (.modes (Std.Array.at ms 0)) "1920x1080")) 3))
        (#expect (== (Std.Array.at (rates (.modes (Std.Array.at ms 0)) "1920x1080") 0) "143.98"))
        (#expect (whole 1920 1080 2))
        (#expect (== (whole 1920 1080 6) false))
        (let p (snap [a b] 0 2000 10))
        (#expect (== (Std.Array.at p 0) 3072))
        (#expect (== (overlaps [a b] 0 (Std.Array.at p 0) (Std.Array.at p 1) 1920 1080) false))
        (let st (act (with Kami.initial .dsel 0) ms 3002))
        (#expect (== (.sc (Std.Array.at (decode (.disp st)) 0)) "1.333333"))
        (#expect (safe a))
        (#expect (== (safe (with a .name "x\") os")) false))))

    (let bx (doc "Left edge of the matrix box on the page, in page px.") 60.0)
    (let by (doc "Top of the matrix box.") 200.0)
    (let bw (doc "Width of the matrix box.") 648.0)
    (let bh (doc "Height of the matrix box.") 236.0)

    (fn fit
      (doc "How the layout sits in the matrix box: [ox oy k], page px = o + k × layout px, the whole arrangement centred with a little air.")
      ((outs (Std.Array Out))) (returns (Std.Array Std.Float)) (effects) (errors)
      (if (== (Std.Array.len outs) 0)
        [bx by 0.1]
        (do
          (let (mut x0) 1000000)
          (let (mut y0) 1000000)
          (let (mut x1) -1000000)
          (let (mut y1) -1000000)
          (for (o outs)
            (do
              (let s (size o))
              (if (< (.x o) x0) (set x0 (.x o)) ())
              (if (< (.y o) y0) (set y0 (.y o)) ())
              (if (> (+ (.x o) (Std.Array.at s 0)) x1) (set x1 (+ (.x o) (Std.Array.at s 0))) ())
              (if (> (+ (.y o) (Std.Array.at s 1)) y1) (set y1 (+ (.y o) (Std.Array.at s 1))) ())))
          (let lw (Std.Float.from_int (if (> (- x1 x0) 1) (- x1 x0) 1)))
          (let lh (Std.Float.from_int (if (> (- y1 y0) 1) (- y1 y0) 1)))
          (let kx (/ (- bw 40.0) lw))
          (let ky (/ (- bh 32.0) lh))
          (let k (if (< kx ky) kx ky))
          [
            (- (+ bx (* 0.5 (- bw (* k lw)))) (* k (Std.Float.from_int x0)))
            (- (+ by (* 0.5 (- bh (* k lh)))) (* k (Std.Float.from_int y0)))
            k
          ])))

    (fn adopt
      (doc "The state with the displays as Hyprland has them right now, so the book opens on the truth.")
      ((st Kami.State) (mons (Std.Array Mon))) (returns Kami.State) (effects) (errors)
      (if (== (Std.Array.len mons) 0)
        st
        (with st
          .disp (encode (layout "" mons))
          .dsel (clampi (.dsel st) 0 (- (Std.Array.len mons) 1)))))))
