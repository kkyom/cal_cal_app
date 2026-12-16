# Android 아이콘을 벡터 드로어블로 만든다. 같은 좌표로 미리보기용 SVG도 만든다.
# 사용법(저장소 루트에서): python3 tool/app_icon/android_icon.py launcher|notification android/app/src/main/res <미리보기 폴더>
#   launcher     → drawable/ic_launcher_{background,foreground,monochrome}.xml + mipmap-anydpi-v26/ic_launcher.xml
#   notification → drawable/ic_notification.xml (흰 실루엣, 얼굴은 구멍)
# 미리보기 SVG는 qlmanage -t -s 768 <파일>로 PNG를 뽑아 볼 수 있다.
# 좌표는 ios_icon.py와 같고, 얼굴·숟가락 수치는 flame_face.py(공용)에서 가져온다. 적응형 아이콘은 108dp 캔버스 = 1536 단위이고,
# 가운데 72dp(1024 단위)가 iOS 아이콘 한 장과 같은 영역이 된다.

import math, os, sys

from flame_face import EYES, EYE_R, SMILE, SMILE_W, SPOON, to_flame, xform

FLAME_D = ('M512 800 C392 800 300 722 300 616 C300 544 334 496 384 456 C388 500 408 526 440 536 '
           'C436 452 474 372 560 300 C556 372 604 416 660 468 C702 508 724 556 724 616 C724 722 632 800 512 800 Z')
BG, CORAL, RING, ORANGE, INK = '#F5F7FB', '#FF6B81', '#8E7CFF', '#FFA93A', '#2A2550'
COLORS = {'ink': INK, 'white': '#FFFFFF', 'orange': ORANGE}


def f(v):
    s = f'{v:.2f}'.rstrip('0').rstrip('.')
    return '0' if s == '-0' else s


def pt(p):
    return f'{f(p[0])},{f(p[1])}'


class T:
    """불꽃 좌표(가운데 512,550)를 캔버스 좌표로 옮긴다."""
    def __init__(self, cx, cy, s):
        self.cx, self.cy, self.s = cx, cy, s

    def __call__(self, x, y):
        return (self.cx + self.s * (x - 512), self.cy + self.s * (y - 550))


def flame_path(t):
    tok = FLAME_D.replace('M', ' M ').replace('C', ' C ').replace('Z', ' Z ').split()
    out, i = [], 0
    while i < len(tok):
        c = tok[i]; i += 1
        if c == 'Z':
            out.append('Z'); continue
        n = 1 if c == 'M' else 3
        pts = [t(float(tok[i + 2 * k]), float(tok[i + 2 * k + 1])) for k in range(n)]
        i += 2 * n
        out.append(c + ' '.join(pt(p) for p in pts))
    return ' '.join(out)


def ellipse(t, cx, cy, rx, ry):
    x, y = t(cx, cy); rx, ry = rx * t.s, ry * t.s
    return (f'M{pt((x - rx, y))} A{f(rx)},{f(ry)} 0 1 1 {pt((x + rx, y))} '
            f'A{f(rx)},{f(ry)} 0 1 1 {pt((x - rx, y))} Z')


def capsule(x, y, w, h):
    r = w / 2
    return (f'M{pt((x + r, y))} A{f(r)},{f(r)} 0 0 1 {pt((x + w, y + r))} V{f(y + h - r)} '
            f'A{f(r)},{f(r)} 0 0 1 {pt((x, y + h - r))} V{f(y + r)} A{f(r)},{f(r)} 0 0 1 {pt((x + r, y))} Z')


def smile_stroke(t):
    a, c, b = (t(*p) for p in SMILE)
    return f'M{pt(a)} Q{pt(c)} {pt(b)}'


def smile_outline(t, n=20):
    """둥근 끝을 가진 굵은 곡선의 바깥선. 실루엣에 구멍을 뚫을 때 쓴다(획은 구멍을 못 뚫는다)."""
    a, c, b = (t(*p) for p in SMILE)
    h = SMILE_W * t.s / 2
    def at(u):
        x = (1 - u) ** 2 * a[0] + 2 * (1 - u) * u * c[0] + u ** 2 * b[0]
        y = (1 - u) ** 2 * a[1] + 2 * (1 - u) * u * c[1] + u ** 2 * b[1]
        dx = 2 * (1 - u) * (c[0] - a[0]) + 2 * u * (b[0] - c[0])
        dy = 2 * (1 - u) * (c[1] - a[1]) + 2 * u * (b[1] - c[1])
        L = math.hypot(dx, dy)
        return (x, y), (-dy / L, dx / L)
    left, right = [], []
    for i in range(n + 1):
        (x, y), (nx, ny) = at(i / n)
        left.append((x + h * nx, y + h * ny)); right.append((x - h * nx, y - h * ny))
    # 끝(오른쪽)에서 반원으로 돌아 반대편으로, 시작(왼쪽)에서 다시 반원으로 닫는다
    d = f'M{pt(left[0])} ' + ' '.join(f'L{pt(p)}' for p in left[1:])
    # 화면 좌표(y 아래로)에서 sweep 0 = 반시계 → 반원이 바깥으로 볼록
    d += f' A{f(h)},{f(h)} 0 0 0 {pt(right[-1])} '
    d += ' '.join(f'L{pt(p)}' for p in reversed(right[:-1]))
    d += f' A{f(h)},{f(h)} 0 0 0 {pt(left[0])} Z'
    return d


def silhouette(t):
    """불꽃 실루엣 + 눈·입 구멍 (evenOdd). 숟가락은 손·몸통과 겹쳐 evenOdd에서 구멍이 나므로 넣지 않는다."""
    return ' '.join([flame_path(t)] + [ellipse(t, x, y, EYE_R, EYE_R) for x, y in EYES] + [smile_outline(t)])


def face_layers(t):
    """몸통 → 눈·입 → 숟가락·손. 숟가락은 캔버스 좌표라 불꽃 좌표를 거쳐 t로 옮긴다."""
    spoon = [dict(d=xform(d, lambda x, y: t(*to_flame(x, y)), f), fill=COLORS[c]) for c, d in SPOON]
    return ([dict(d=flame_path(t), fill=ORANGE)]
            + [dict(d=ellipse(t, x, y, EYE_R, EYE_R), fill=INK) for x, y in EYES]
            + [dict(d=smile_stroke(t), stroke=INK, width=SMILE_W * t.s)]
            + spoon)


def vector_xml(note, size_dp, view, paths):
    lines = ['<?xml version="1.0" encoding="utf-8"?>', f'<!-- {note} -->',
             '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
             f'    android:width="{size_dp}dp"', f'    android:height="{size_dp}dp"',
             f'    android:viewportWidth="{view}"', f'    android:viewportHeight="{view}">']
    for p in paths:
        attrs = []
        if 'fill' in p:
            attrs.append(f'android:fillColor="{p["fill"]}"')
            if p.get('evenodd'):
                attrs.append('android:fillType="evenOdd"')
        if 'stroke' in p:
            attrs += [f'android:strokeColor="{p["stroke"]}"', f'android:strokeWidth="{f(p["width"])}"',
                      'android:strokeLineCap="round"']
        attrs.append(f'android:pathData="{p["d"]}"')
        lines.append('    <path\n        ' + '\n        '.join(attrs) + ' />')
    lines.append('</vector>')
    return '\n'.join(lines) + '\n'


def svg(view, paths, bg=None, px=None):
    body = [f'<rect width="{view}" height="{view}" fill="{bg}"/>'] if bg else []
    for p in paths:
        if 'stroke' in p:
            body.append(f'<path d="{p["d"]}" fill="none" stroke="{p["stroke"]}" stroke-width="{f(p["width"])}" stroke-linecap="round"/>')
        else:
            rule = ' fill-rule="evenodd"' if p.get('evenodd') else ''
            body.append(f'<path d="{p["d"]}" fill="{p["fill"]}"{rule}/>')
    px = px or view
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {view} {view}" width="{px}" height="{px}">'
            + ''.join(body) + '</svg>\n')


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, 'w').write(text)


def launcher(res, prev):
    V, O = 1536, 256  # 108dp 캔버스, iOS 1024 영역의 시작점
    background = [dict(d=f'M0,0 H{V} V{V} H0 Z', fill=BG), dict(d=f'M0,0 H{V} V{O + 236} H0 Z', fill=CORAL)]
    foreground = ([dict(d=capsule(cx - 38 + O, 120 + O, 76, 176), fill=RING) for cx in (330, 694)]
                  + face_layers(T(512 + O, 652 + O, 1.04)))
    # 테마 아이콘(Android 13+)은 알파만 쓴다. 달력 띠가 없으니 불꽃만 가운데에 조금 크게 둔다
    mono = [dict(d=silhouette(T(V / 2, V / 2, 1.2)), fill='#000000', evenodd=True)]
    write(f'{res}/drawable/ic_launcher_background.xml', vector_xml('적응형 아이콘 배경: 밝은 바탕 + 코랄 띠', 108, V, background))
    write(f'{res}/drawable/ic_launcher_foreground.xml', vector_xml('적응형 아이콘 앞: 달력 고리 + 숟가락 든 불꽃이', 108, V, foreground))
    write(f'{res}/drawable/ic_launcher_monochrome.xml', vector_xml('테마 아이콘용 단색 불꽃이(알파만 쓰인다)', 108, V, mono))
    write(f'{res}/mipmap-anydpi-v26/ic_launcher.xml', '\n'.join([
        '<?xml version="1.0" encoding="utf-8"?>',
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">',
        '    <background android:drawable="@drawable/ic_launcher_background" />',
        '    <foreground android:drawable="@drawable/ic_launcher_foreground" />',
        '    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />',
        '</adaptive-icon>']) + '\n')
    write(f'{prev}/adaptive_full.svg', svg(V, background + foreground))
    write(f'{prev}/themed_light.svg', svg(V, [dict(mono[0], fill='#3B4A7A')], bg='#DCE2F9'))
    write(f'{prev}/themed_dark.svg', svg(V, [dict(mono[0], fill='#C9D3F7')], bg='#202740'))


def notification(res, prev):
    # 24dp, 가장자리 2dp 여백 → 불꽃 높이 20dp
    icon = [dict(d=silhouette(T(12, 12, 0.04)), fill='#FFFFFF', evenodd=True)]
    write(f'{res}/drawable/ic_notification.xml', vector_xml('알림 작은 아이콘: 흰 불꽃이 실루엣(얼굴은 구멍)', 24, 24, icon))
    write(f'{prev}/notification_dark.svg', svg(24, icon, bg='#1F1F1F', px=768))
    write(f'{prev}/notification_light.svg', svg(24, [dict(icon[0], fill='#444444')], bg='#F2F2F2', px=768))


if __name__ == '__main__':
    kind, res, prev = sys.argv[1:4]
    {'launcher': launcher, 'notification': notification}[kind](res, prev)
    print('ok', kind)
