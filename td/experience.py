"""Experience flow for the vertical "digital mirror" installation.

Runs every frame as the Execute DAT /project1/experience (file-synced).
Reads   /project1/presence_cols : how much of each screen column the silhouette mask covers
Writes  /project1/exp_state     : values the shaders read (deposit, decay, idle, crop ...)

Flow (when controls > Experience > Auto is on):
  IDLE     nobody there      -> screen drains, then slow drops fall from the top, backlight breathes
  APPEAR   someone steps in  -> body shows up solid for Hold Time
  MELT     keeps standing    -> over Melt Time the body loosens and melts away (solidity -> Solid End)
  LEAVE    they step away    -> remaining liquid drains faster; after Idle Delay -> IDLE
Single person: only the largest connected group of occupied columns is kept (others are cropped).
"""

PHASES = {0: 'idle', 1: 'appear', 2: 'melt', 3: 'leave'}


def _c(name):
    return getattr(op('controls').par, name).eval()


def _smoothstep(a, b, x):
    t = min(max((x - a) / max(b - a, 1e-6), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def _state():
    st = me.fetch('st', None)
    if st is None:
        st = dict(present=False, pending=0.0, t_in=0.0, t_out=999.0, idle=1.0,
                  x0=0.0, x1=1.0, run=None)
        me.store('st', st)
    return st


def _runs(vals, thr, gap=2):
    """Contiguous column groups above thr; gaps of <= gap columns are bridged (arms, legs)."""
    runs, start, mass, last = [], None, 0.0, -10
    for i, v in enumerate(vals):
        if v > thr:
            if start is None or i - last > gap + 1:
                if start is not None:
                    runs.append([start, last, mass])
                start, mass = i, 0.0
            mass += v
            last = i
    if start is not None:
        runs.append([start, last, mass])
    return runs


def onFrameStart(frame):
    st = _state()
    dt = min(absTime.stepSeconds or (1.0 / 60.0), 0.1)

    chop = op('presence_cols')
    vals = list(chop['r'].vals) if chop is not None and chop.numChans else []
    n = max(len(vals), 1)

    # ---- pick one person: biggest column group, favouring the one we already follow
    best, best_score = None, 0.0
    for r in _runs(vals, _c('Colthresh')):
        score = r[2]
        prev = st['run']
        if prev and not (r[1] < prev[0] or r[0] > prev[1]):
            score *= 1.6
        if score > best_score:
            best, best_score = r, score
    st['run'] = best
    coverage = (best[2] / n) if best else 0.0

    # ---- presence with debounce
    raw = coverage > _c('Presence')
    if raw != st['present']:
        st['pending'] += dt
        if st['pending'] > (_c('Enterdelay') if raw else _c('Leavedelay')):
            st['present'] = raw
            st['pending'] = 0.0
            if raw:
                st['t_in'] = 0.0
            else:
                st['t_out'] = 0.0
    else:
        st['pending'] = 0.0
    if st['present']:
        st['t_in'] += dt
    else:
        st['t_out'] += dt

    # ---- crop window around the chosen person (smoothed)
    margin = _c('Cropmargin')
    if best:
        tx0, tx1 = best[0] / n - margin, (best[1] + 1) / n + margin
        k = min(1.0, dt * 6.0)
        st['x0'] += (tx0 - st['x0']) * k
        st['x1'] += (tx1 - st['x1']) * k

    # ---- drive the melt
    if _c('Auto'):
        if st['present']:
            hold = _c('Holdtime')
            k = _smoothstep(hold, hold + _c('Melttime'), st['t_in'])
            deposit = _c('Solidstart') + (_c('Solidend') - _c('Solidstart')) * k
            speedmul = 0.6 + 0.8 * k
            decay = _c('Decay')
            phase = 1 if st['t_in'] < hold else 2
            idle_target = 0.0
        else:
            deposit = 0.0
            speedmul = 1.4
            decay = _c('Draindecay')
            idle_target = 1.0 if st['t_out'] > _c('Idledelay') else 0.0
            phase = 0 if idle_target else 3
    else:
        deposit, speedmul, decay = _c('Deposit'), 1.0, _c('Decay')
        idle_target, phase = 0.0, 2

    st['idle'] += (idle_target - st['idle']) * min(1.0, dt / 1.5)
    if _c('Auto') and not st['present']:
        # once idle, relax the fast drain so the idle drips can run down the screen
        decay = decay + (0.994 - decay) * st['idle']
        speedmul = 1.4 - 0.4 * st['idle']
    crop_on = 1.0 if (_c('Singleperson') and best) else 0.0

    out = op('exp_state')
    values = dict(deposit=deposit, speedmul=speedmul, decay=decay, idle=st['idle'],
                  crop0=st['x0'], crop1=st['x1'], cropon=crop_on,
                  present=float(st['present']), phase=float(phase), tin=st['t_in'],
                  coverage=coverage)
    for i in range(out.seq.const.numBlocks):
        name = getattr(out.par, 'const%dname' % i).eval()
        if name in values:
            getattr(out.par, 'const%dvalue' % i).val = values[name]
    return
