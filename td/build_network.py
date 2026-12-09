"""Build the liquid-silhouette melt network inside /project1.

Run inside TouchDesigner (e.g. via the TouchDesigner MCP execute_python_script):
    exec(open(project.folder + '/td/build_network.py').read())

Loads /project1/MediaPipe and /project1/image_segmentation from
td/mediapipe/toxes (torinmb/mediapipe-touchdesigner v0.6.1) if they are missing.
Re-running deletes and rebuilds only the nodes this script owns; current
control values are kept across rebuilds.

Chain:
  MediaPipe mask -> mask_lag (temporal smoothing) -> person_glsl (dye-filled silhouette)
  -> melt_sim (feedback drip) -> melt_blur / melt_blur_wide -> liquid_look (chrome shading)
  -> bloom -> grade (background, tonemap, vignette, grain) -> out1
"""

P = op('/project1')
SHADERS = 'td/shaders/'
W, H = 1280, 720

# keep user-tuned control values across rebuilds
_saved = {}
if P.op('controls'):
    _saved = {p.name: p.eval() for p in P.op('controls').customPars if not p.isPulse}

GLSL_NODES = ['mask_lag', 'person_glsl', 'melt_sim', 'liquid_look', 'grade']
OWNED = ['controls', 'video', 'mask', 'mask_fb', 'person', 'melt_fb', 'melt_blur',
         'melt_blur_wide', 'bloom', 'out1'] + GLSL_NODES + [g + '_pixel' for g in GLSL_NODES]
for n in OWNED:
    o = P.op(n)
    if o:
        for d in o.docked:          # GLSL TOPs auto-create docked info/compute/pixel DATs
            d.destroy()
        o.destroy()
# leftovers of auto-created GLSL helper DATs (e.g. melt_sim_pixel1, grade_info)
for o in P.findChildren(depth=1, type=DAT):
    if any(o.name.startswith(g + '_') for g in GLSL_NODES):
        o.destroy()                 # our own *_pixel DATs are recreated below


def place(o, x, y):
    o.nodeX, o.nodeY = x, y
    return o


# ---------------------------------------------------------------- MediaPipe (load if missing)
MP_TOXES = project.folder + '/td/mediapipe/toxes/'
if not P.op('MediaPipe'):
    m = P.loadTox(MP_TOXES + 'MediaPipe.tox')
    m.name = 'MediaPipe'
    m.par.Webcam = m.par.Webcam.menuNames[0]
    for n in ['Detectfacelandmarks', 'Detectgestures', 'Detectposes', 'Detectobjects',
              'Detectfaces', 'Detectimages', 'Detectimageembeddings', 'Showoverlays']:
        setattr(m.par, n, False)
    m.par.Detectsegments = True
    m.par.Reset.pulse()
if not P.op('image_segmentation'):
    s = P.loadTox(MP_TOXES + 'image_segmentation.tox')
    s.name = 'image_segmentation'
    mpo = P.op('MediaPipe')
    mpo.outputConnectors[0].connect(s.inputConnectors[0])   # realTime
    mpo.outputConnectors[8].connect(s.inputConnectors[1])   # video
    mpo.outputConnectors[9].connect(s.inputConnectors[3])   # segmentation
place(P.op('MediaPipe'), 0, 100)
place(P.op('image_segmentation'), 300, 0)
if P.op('mcp_webserver_base'):
    place(P.op('mcp_webserver_base'), 0, 650)


# ---------------------------------------------------------------- controls
ctl = place(P.create(baseCOMP, 'controls'), 0, 400)
PAGES = {
    'Melt': [
        # name, label, default, min, max
        ('Speed', 'Fall Speed', 0.004, 0.0, 0.02),
        ('Drip', 'Drip Variation', 0.85, 0.0, 1.0),
        ('Wobble', 'Wobble (px)', 1.5, 0.0, 8.0),
        ('Strands', 'Strand Frequency', 90.0, 10.0, 400.0),
        ('Decay', 'Decay', 0.995, 0.9, 1.0),
        ('Deposit', 'Body Solidity', 0.25, 0.0, 1.0),
        ('Viscosity', 'Viscosity', 0.45, 0.0, 1.0),
        ('Gravity', 'Gravity Bias', 1.2, 0.0, 4.0),
        ('Masklow', 'Mask Low', 0.35, 0.0, 1.0),
        ('Maskhigh', 'Mask High', 0.65, 0.0, 1.0),
        ('Masklag', 'Mask Smoothing', 0.5, 0.0, 0.95),
    ],
    'Surface': [
        ('Blur', 'Goo Blur', 10.0, 0.0, 30.0),
        ('Wideblur', 'Volume Blur', 40.0, 0.0, 120.0),
        ('Threshold', 'Edge Threshold', 0.28, 0.0, 1.0),
        ('Softness', 'Edge Softness', 0.06, 0.0, 0.5),
        ('Normal', 'Normal Strength', 13.0, 0.0, 80.0),
        ('Smooth', 'Surface Smoothness (px)', 5.0, 1.0, 12.0),
        ('Volume', 'Volume (Bulge)', 1.2, 0.0, 3.0),
        ('Ripple', 'Surface Ripple', 0.06, 0.0, 2.0),
        ('Dyescale', 'Dye Pattern Scale', 5.0, 0.5, 30.0),
        ('Dyecontrast', 'Dye Contrast', 0.9, 0.0, 5.0),
        ('Photomix', 'Photo Mix (real image)', 0.0, 0.0, 1.0),
    ],
    'Material': [
        ('Reflect', 'Reflection Intensity', 1.3, 0.0, 3.0),
        ('Metal', 'Metalness (F0)', 0.22, 0.0, 1.0),
        ('Sharp', 'Softbox Sharpness', 0.6, 0.0, 1.0),
        ('Lightrot', 'Light Rotation', 0.0, -3.14, 3.14),
        ('Iridescence', 'Iridescence', 0.25, 0.0, 1.0),
    ],
    'Post': [
        ('Exposure', 'Exposure', 1.0, 0.0, 4.0),
        ('Bloom', 'Bloom', 0.35, 0.0, 2.0),
        ('Vignette', 'Vignette', 0.45, 0.0, 1.0),
        ('Grain', 'Film Grain', 0.025, 0.0, 0.15),
        ('Chroma', 'Chromatic Aberration (px)', 1.2, 0.0, 8.0),
        ('Backlight', 'Backlight Glow', 0.25, 0.0, 1.0),
    ],
}
COLORS = {
    'Material': [
        ('Cola', 'Liquid Body', (0.05, 0.06, 0.09)),
        ('Colb', 'Reflection Tint', (0.92, 0.95, 1.0)),
    ],
    'Post': [
        ('Bgtop', 'Background Top', (0.035, 0.04, 0.055)),
        ('Bgbot', 'Background Bottom', (0.004, 0.004, 0.006)),
    ],
}
pages = {}
for pname, specs in PAGES.items():
    pg = pages[pname] = ctl.appendCustomPage(pname)
    for name, label, d, lo, hi in specs:
        p = pg.appendFloat(name, label=label)[0]
        p.default = d
        p.normMin, p.normMax = lo, hi
        p.val = _saved.get(name, d)
for pname, specs in COLORS.items():
    for name, label, rgb in specs:
        for p, v in zip(pages[pname].appendRGB(name, label=label), rgb):
            p.default = v
            p.val = _saved.get(p.name, v)
pages['Melt'].appendPulse('Reset', label='Reset Melt')


def C(name):
    return "op('controls').par.%s" % name


# ---------------------------------------------------------------- helpers
def text_dat(name, file, x, y):
    t = place(P.create(textDAT, name), x, y)
    t.par.file = SHADERS + file
    t.par.syncfile = True
    return t


def glsl(name, pixel_file, x, y, inputs, fmt='rgba16float'):
    g = place(P.create(glslTOP, name), x, y)
    for d in g.docked:              # drop auto-created helper DATs; we use our own file-synced DAT
        d.destroy()
    pix = text_dat(name + '_pixel', pixel_file, x, y - 200)
    g.par.pixeldat = pix.name
    g.par.format = fmt
    g.par.outputresolution = 'custom'
    g.par.resolutionw, g.par.resolutionh = W, H
    for i, src in enumerate(inputs):
        g.inputConnectors[i].connect(src)
    return g


def set_uniforms(g, uniforms):
    g.seq.vec.numBlocks = len(uniforms)
    for i, (name, vals) in enumerate(uniforms):
        setattr(g.par, 'vec%dname' % i, name)
        for comp, v in zip('xyzw', vals):
            par = getattr(g.par, 'vec%dvalue%s' % (i, comp))
            if isinstance(v, str):
                par.expr = v
            else:
                par.val = v


def blur(name, src, size_expr, x, y):
    b = place(P.create(blurTOP, name), x, y)
    b.inputConnectors[0].connect(src)
    b.par.size.expr = size_expr
    b.par.format = 'rgba16float'
    return b


# ---------------------------------------------------------------- inputs
mp = P.op('MediaPipe')
seg = P.op('image_segmentation')

video = place(P.create(nullTOP, 'video'), 700, 200)
video.inputConnectors[0].connect(mp.outputConnectors[8])   # MediaPipe video out
mask = place(P.create(nullTOP, 'mask'), 700, 0)
mask.inputConnectors[0].connect(seg.outputConnectors[1])    # selfie_mask

# temporal mask smoothing (feedback)
mask_fb = place(P.create(feedbackTOP, 'mask_fb'), 900, -150)
mask_fb.inputConnectors[0].connect(mask)
mask_lag = glsl('mask_lag', 'mask_lag.glsl', 1000, 0, [mask_fb, mask], fmt='r16float')
mask_fb.par.top = mask_lag.name
set_uniforms(mask_lag, [('uLag', [C('Masklag'), 0, 0, 0])])

# ---------------------------------------------------------------- dye-filled silhouette
person_glsl = glsl('person_glsl', 'person_premult.glsl', 1200, 100, [video, mask_lag])
set_uniforms(person_glsl, [
    ('uMask', [C('Masklow'), C('Maskhigh'), 0, 0]),
    ('uDye', [C('Dyescale'), 'absTime.seconds', C('Photomix'), C('Dyecontrast')]),
])
person = place(P.create(nullTOP, 'person'), 1400, 100)
person.inputConnectors[0].connect(person_glsl)

# ---------------------------------------------------------------- melt feedback loop
fb = place(P.create(feedbackTOP, 'melt_fb'), 1600, 250)
fb.inputConnectors[0].connect(person)
sim = glsl('melt_sim', 'melt_sim.glsl', 1800, 100, [fb, person])
fb.par.top = sim.name
fb.par.format = 'rgba16float'
fb.par.reset.expr = C('Reset')
set_uniforms(sim, [
    ('uTime', ['absTime.seconds', 0, 0, 0]),
    ('uFlow', [C('Speed'), C('Drip'), C('Wobble'), C('Strands')]),
    ('uLife', [C('Decay'), C('Deposit'), C('Viscosity'), C('Gravity')]),
])

# ---------------------------------------------------------------- liquid shading
blur_s = blur('melt_blur', sim, C('Blur'), 2000, 250)
blur_w = blur('melt_blur_wide', sim, C('Wideblur'), 2000, 450)
blur_w.par.preshrink = 2            # wide blur at 1/4 res: keeps 60fps on a GTX 980

look = glsl('liquid_look', 'liquid_look.glsl', 2200, 100, [sim, blur_s, blur_w])
set_uniforms(look, [
    ('uEdge', [C('Threshold'), C('Softness'), C('Normal'), C('Smooth')]),
    ('uShape', [C('Volume'), C('Ripple'), C('Iridescence'), C('Photomix')]),
    ('uEnv', [C('Reflect'), C('Sharp'), C('Lightrot'), C('Metal')]),
    ('uColA', [C('Colar'), C('Colag'), C('Colab'), 0]),
    ('uColB', [C('Colbr'), C('Colbg'), C('Colbb'), 0]),
])

# ---------------------------------------------------------------- post
bloom = place(P.create(bloomTOP, 'bloom'), 2400, 250)
bloom.inputConnectors[0].connect(look)
bloom.par.output = 'bloom'          # bloom only; grade.glsl adds it on top
bloom.par.preblacklevel = 0.8

grade = glsl('grade', 'grade.glsl', 2600, 100, [look, bloom], fmt='rgba8fixed')
set_uniforms(grade, [
    ('uBgTop', [C('Bgtopr'), C('Bgtopg'), C('Bgtopb'), 0]),
    ('uBgBot', [C('Bgbotr'), C('Bgbotg'), C('Bgbotb'), C('Backlight')]),
    ('uPost', [C('Exposure'), C('Bloom'), C('Vignette'), C('Grain')]),
    ('uMisc', [C('Chroma'), 'absTime.seconds', 0, 0]),
])

out = place(P.create(nullTOP, 'out1'), 2800, 100)
out.inputConnectors[0].connect(grade)
out.viewer = True
out.display = True
